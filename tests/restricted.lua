-- The restricted environment, run headless.
--
-- **What it runs is the recording, not a copy of it.** Every snippet body the addon handed to
-- `SecureHandlerExecute` or stored in an attribute is replayed here in the order it crossed --
-- login setup first, then the rebuild -- so the tables the click path reads are the ones the game
-- would have built. Writing the setup out here instead would be a second copy of it, and a second
-- copy is the one thing that can drift (`going-headless-outside-the-ui.md` §5).
--
-- **The binding driver's environment and `UnitWatch`'s, kept apart.** In the game each header
-- frame gets its own managed environment, and the click path lives entirely in the driver's --
-- what the flyout screen does reaches it through `SetUnit`, which is a driver attribute like any
-- other. `UnitWatch` is replayed alongside it because deciding a custom target happens there and
-- nowhere else, and it reaches the driver only as the unit it settled on. Every other frame's
-- bodies are not replayed, and the boundary is the game's own.
--
-- **This does not stand in for the sandbox.** What it cannot see is exactly §8's list: whether
-- `BuildRestrictedClosure` would accept the body at all (`tools/check-snippets.js` and the golden watch
-- that, and a body it accepts the game may still refuse), taint, combat lockdown, and what
-- `SecureActionButtonTemplate` does once an attribute is stamped. It answers one question --
-- **given these records and this world, which one wins** -- and that question had no answer
-- outside the game before.

local M = {};

local frames = require("wow_frames");

--- Compiles one body with the signature the game would give it.
local function compile(body, signature, env)
    local source = "return function(" .. signature .. ") " .. body .. "\nend";
    local chunk = assert(loadstring(source));
    setfenv(chunk, env);
    return chunk();
end

--- One event for the beat bench (`beatbench.lua`), when the interpreter is metering. Nothing
--- otherwise.
local function tally(interp, what, n)
    local meter = interp.meter;
    if (meter and meter.on) then
        meter.counts[what] = (meter.counts[what] or 0) + (n or 1);
    end
end

---------------------------------------------------------------------------
-- Metering, for the beat bench
---------------------------------------------------------------------------
--
-- **Counted, never timed.** What makes the restricted environment slow is the client's proxy tables
-- and ENV wrappers, which this file does not have, so a clock here would point the wrong way. The
-- bench counts what a body does -- global and table-field reads and writes, calls by name, parses
-- and the groups and words they judge, VM instructions in the body itself -- and multiplies by what each was
-- measured to cost in the client (`trimming-the-tail-key-beat.md` 7-1). Only an interpreter made
-- with `{ meter = true }` does any of this.

local BODY_CHUNK = "=restricted body";

--- The table a counting proxy stands for, or `t` itself.
local function backOf(interp, t)
    local meter = interp.meter;
    return (meter and meter.backs[t]) or t;
end

--- `newtable` under a meter: every field read and write through it is one event.
local function meterTable(interp)
    local back = {};
    local proxy = setmetatable({}, {
        __index = function(_, k)
            tally(interp, "field read");
            return back[k];
        end,
        __newindex = function(_, k, v)
            tally(interp, "field write");
            back[k] = v;
        end,
    });
    interp.meter.backs[proxy] = back;
    return proxy;
end

--- A frame's environment seen through a meter. A function read is tallied as a call by its name
--- when it is called, because that is how a call was measured (the lookup inside it); any other
--- read or write of a global is one event.
local function meteredEnv(interp, env)
    local meter = interp.meter;
    local proxy = meter.envs[env];
    if (proxy) then
        return proxy;
    end
    proxy = setmetatable({}, {
        __index = function(_, k)
            local v = env[k];
            if (type(v) == "function") then
                local wrapped = meter.wrapped[k];
                if (not wrapped or meter.wrappedOf[k] ~= v) then
                    wrapped = function(...)
                        tally(interp, "call " .. k);
                        return v(...);
                    end;
                    meter.wrapped[k], meter.wrappedOf[k] = wrapped, v;
                end
                return wrapped;
            end
            tally(interp, "global read");
            return v;
        end,
        __newindex = function(_, k, v)
            tally(interp, "global write");
            env[k] = v;
        end,
    });
    meter.envs[env] = proxy;
    return proxy;
end

--- Compiles a body for a meter. **`#t` is read through `BENCHLEN`**, because a counting proxy is
--- an empty table to the length operator and Lua 5.1 has no `__len` for tables; every `#` in a
--- body is a name or a field chain, which is all this rewrites. **A call's `+ 0` goes through
--- `BENCHCOERCE`**, since an operator never touches the environment the meter watches; it is the
--- coercion a numbered parse is read with.
local function compileMetered(body, signature, env)
    local rewritten = body:gsub("#([%a_][%w_%.]*)", "BENCHLEN(%1)"):gsub("%) %+ 0%f[^%w_%.]", ") + BENCHCOERCE()");
    local source = "return function(" .. signature .. ") " .. rewritten .. "\nend";
    local chunk = assert(loadstring(source, BODY_CHUNK));
    setfenv(chunk, env);
    return chunk();
end

---------------------------------------------------------------------------
-- Macro conditionals
---------------------------------------------------------------------------

--- One word of a group, `name` with its argument already split off, asked of `unit`.
---
--- **Every answer comes from the same place the API stand-ins answer from** -- `interp.state` and
--- the shim's unit functions -- so a body that parses and a body that calls the API agree here
--- exactly when they agree in the game for the words 7-1 measured. Where the client was measured
--- answering otherwise than its API, this answers the way the client did, and says so.
local function wordValue(interp, name, argument, unit)
    local state = interp.state;
    -- A spec can make the parse answer a word differently from the API stand-ins, which is the
    -- one way to see that a beat and a press reading the world two ways would part. `form` takes
    -- the number the parse sees instead.
    if (type(state.diverge[name]) == "boolean") then
        return state.diverge[name];
    end
    -- `bar:1/2` and the like: any one of the slash-separated values.
    local function anyOf(test)
        for value in (argument or ""):gmatch("[^/]+") do
            if (test(value)) then
                return true;
            end
        end
        return false;
    end

    if (name == "combat") then
        return state.combat;
    elseif (name == "stealth") then
        return state.stealth;
    elseif (name == "petbattle") then
        return state.petbattle;
    elseif (name == "mounted") then
        return state.mounted;
    elseif (name == "indoors") then
        return state.indoors;
    elseif (name == "outdoors") then
        return state.outdoors;
    elseif (name == "flyable") then
        return state.flyable;
    elseif (name == "advflyable") then
        return state.advflyable;
    elseif (name == "flying") then
        return state.flying;
    elseif (name == "channeling") then
        return state.channeling;
    elseif (name == "extrabar") then
        return state.extrabar;
    elseif (name == "overridebar") then
        return state.overridebar;
    elseif (name == "shapeshift") then
        return state.shapeshiftbar;
    -- A possession puts up the vehicle bar with `[possessbar]` true and `[vehicleui]` false
    -- (`legacy/dropping-the-game-fallback.md` §4-5), so the two split what `vehiclebar` holds.
    elseif (name == "vehicleui") then
        return state.vehiclebar and not state.possessbar;
    elseif (name == "possessbar") then
        return state.vehiclebar and state.possessbar;
    elseif (name == "group") then
        -- `[group:party]` is true in a raid as well (measured 2026-10-05).
        if (argument == nil) then
            return state.group ~= "none";
        end
        return anyOf(function(v)
            if (v == "raid") then
                return state.group == "raid";
            end
            return v == "party" and state.group ~= "none";
        end);
    elseif (name == "bonusbar") then
        -- Bare `[bonusbar]` never matched and `[bonusbar:0]` does not match offset 0; offset 0 is
        -- `[nobonusbar:1/2/3/4/5]` (measured 2026-10-05).
        return anyOf(function(v)
            local n = tonumber(v);
            return n ~= nil and n ~= 0 and n == state.bonusbar;
        end);
    elseif (name == "bar" or name == "actionbar") then
        return anyOf(function(v) return tonumber(v) == state.actionBarPage; end);
    elseif (name == "form" or name == "stance") then
        local form = state.diverge.form or state.form;
        if (argument == nil) then
            return (form or 0) ~= 0;
        end
        return anyOf(function(v) return tonumber(v) == form; end);
    elseif (name == "mod" or name == "modifier") then
        if (argument == nil) then
            return interp:modifierDown("ALT") or interp:modifierDown("CTRL") or interp:modifierDown("SHIFT");
        end
        return anyOf(function(v)
            return (v == "alt" or v == "ctrl" or v == "shift") and interp:modifierDown(v:upper());
        end);
    -- **The world's pet, not a state of its own.** The gate behind `[pet]` is the pet unit's row,
    -- so answering this from anywhere else would let a case pass with the two disagreeing.
    elseif (name == "pet") then
        return _G.UnitExists("pet") and true or false;
    elseif (name == "known") then
        return state.known[tonumber(argument) or argument] and true or false;
    elseif (name == "exists") then
        return _G.UnitExists(unit) and true or false;
    elseif (name == "help") then
        return _G.PlayerCanAssist(unit) and true or false;
    elseif (name == "harm") then
        return _G.PlayerCanAttack(unit) and true or false;
    elseif (name == "dead") then
        -- `[dead]` matched ghosts too (measured 2026-10-05), the same as the beat's two calls.
        return (_G.UnitIsDead(unit) or _G.UnitIsGhost(unit)) and true or false;
    elseif (name == "party") then
        -- The player is not in its own party to `[party]`, in a party or a raid (measured
        -- 2026-10-05), though `UnitPlayerOrPetInParty("player")` says it is.
        if (unit == "player") then
            return false;
        end
        return _G.UnitPlayerOrPetInParty(unit) and true or false;
    elseif (name == "raid") then
        if (unit == "player") then
            return state.group == "raid";
        end
        return _G.UnitPlayerOrPetInRaid(unit) and true or false;
    end
    error("the interpreter has no answer for the macro condition '" .. name .. "'", 0);
end

--- The words that ask about the group's unit and not the player (7-1's N, second run).
local UNIT_WORDS = { exists = true, help = true, harm = true, dead = true, party = true, raid = true };

--- One bracketed group: true when every word holds. `@unit` or `target=unit` names the unit the
--- unit words ask about, wherever it stands in the group; with neither, they ask about `target`.
local function groupMatches(interp, group)
    local unit = "target";
    local words = {};
    tally(interp, "parse group");
    for term in group:gmatch("[^,]+") do
        term = term:match("^%s*(.-)%s*$");
        if (term:sub(1, 1) == "@") then
            unit = term:sub(2);
            -- 7-1's N fits the price with `@unit` counted as a word.
            tally(interp, "parse word");
        elseif (term:sub(1, 7) == "target=") then
            unit = term:sub(8);
            tally(interp, "parse word");
        elseif (term ~= "") then
            words[#words + 1] = term;
        end
    end
    for i = 1, #words do
        local term = words[i];
        local negated = false;
        if (term:sub(1, 2) == "no") then
            negated, term = true, term:sub(3);
        end
        local name, argument = term:match("^([%w_]+):(.+)$");
        tally(interp, "parse word");
        -- `form:1/2/3`: each value past the first, which 7-1 has no price for.
        if (argument) then
            local _, slashes = argument:gsub("/", "");
            if (slashes > 0) then
                tally(interp, "parse word alternative", slashes);
            end
        end
        if ((name or term) == "flyable" or (name or term) == "advflyable" or (name or term) == "form") then
            tally(interp, "parse word " .. (name or term));
        end
        if (interp.meter and interp.meter.on and UNIT_WORDS[name or term] and unit ~= "player"
                and _G.UnitExists(unit)) then
            tally(interp, "parse word on another unit");
        end
        local value = wordValue(interp, name or term, argument, unit);
        if (negated) then
            value = not value;
        end
        if (not value) then
            return false;
        end
    end
    return true;
end

--- What `SecureCmdOptionParse` answers: the text of the first clause whose groups match, clauses
--- separated by `;`, a clause's groups OR'd and the words in a group AND'd. A clause with no group
--- matches unconditionally. `nil` when none matches.
---
--- **The empty string is a match.** A clause with no text after its groups answers `""`, which is
--- true in Lua, while one returning `false` where the client says `nil` is not the same. **`""` is
--- not interchangeable with `true` either**: the beat's watch ends in an empty clause and reads its
--- `""` as "no place held" (`BuildJudgeSnippet`), and turns any other answer into a number.
---
--- **Anything outside the grammar raises**, rather than being read as no match. A condition this
--- does not know is a spec measuring something other than what it says.
local function parseCondition(interp, expr)
    -- Counted before the early return, so an expression that is skipped and one that is answered
    -- trivially still read apart. `Interp:parseCount` is the reader.
    interp.parses[expr or ""] = (interp.parses[expr or ""] or 0) + 1;
    tally(interp, "parse");

    if (expr == nil or expr == "") then
        return "";
    end

    for clause in (expr .. ";"):gmatch("([^;]*);") do
        local rest = clause:match("^%s*(.-)%s*$");
        local sawGroup, matched = false, false;
        while (rest:sub(1, 1) == "[") do
            local group, after = rest:match("^%[([^%]]*)%]%s*(.*)$");
            if (not group) then
                error("the interpreter cannot read the macro conditional '" .. expr .. "'", 0);
            end
            sawGroup = true;
            if (not matched and groupMatches(interp, group)) then
                matched = true;
            end
            rest = after;
        end
        if (sawGroup and rest ~= "") then
            tally(interp, "parse clause value");
        end
        if (matched or not sawGroup) then
            return rest;
        end
    end
    return nil;
end

---------------------------------------------------------------------------
-- Frame handles
---------------------------------------------------------------------------

local handleMethods = {};
local handleMeta = {
    __index = function(_, key)
        local method = handleMethods[key];
        if (method) then
            return method;
        end
        error("the interpreter's frame handle has no " .. tostring(key)
            .. "; add it deliberately rather than letting a body find nothing", 0);
    end,
};

--- The handle a body sees as `self`, memoized so two bodies naming the same frame get the same
--- table -- `ccframes[button]` and `DelegateFrames[frame]` are keyed by it.
local function handleFor(interp, frame)
    if (not frame) then
        return nil;
    end
    local handle = interp.handles[frame];
    if (not handle) then
        handle = setmetatable({ __frame = frame, __interp = interp, __refs = {} }, handleMeta);
        interp.handles[frame] = handle;
    end
    return handle;
end
M.handleFor = handleFor;

local function constrained(frame)
    return frame:HasAccessConstraints() or frame:HasAnyForbiddenAspects();
end

--- `GetUnprotectedHandleFrame` (`RestrictedFrames.lua`): the frame whatever it is, and a note that this
--- execution touched it.
local function anyFrame(handle)
    local interp, frame = handle.__interp, handle.__frame;
    if (interp.depth > 0) then
        interp.referenced[frame] = true;
    end
    return frame;
end

--- `GetHandleFrame`, which nearly every handle method goes through. **In a fight a frame that is not
--- protected raises, and a constrained one takes down every frame the execution has touched so far**:
--- the client marks them all forbidden (`PropagateForbiddenToReferencedFrames`) before it raises.
local function handleFrame(handle)
    local interp, frame = handle.__interp, handle.__frame;
    if (interp.world.inCombat and not frame:IsProtected()) then
        error("Invalid frame handle", 0);
    end
    anyFrame(handle);
    if (constrained(frame)) then
        for referenced in pairs(interp.referenced) do
            referenced:SetForbidden();
        end
        interp.referenced = {};
        error("Invalid frame handle", 0);
    end
    return frame;
end

--- `GetFrameHandleFrame(handle, true, true)`: what `SetParent` and `SetAllPoints` take as the other frame.
local function explicitFrame(handle, what)
    if (getmetatable(handle) ~= handleMeta or not select(2, handle.__frame:IsProtected())) then
        error("Invalid frame handle for " .. what, 0);
    end
    return handle.__frame;
end

function handleMethods:GetName() return anyFrame(self):GetName(); end
function handleMethods:IsProtected() return anyFrame(self):IsProtected(); end
function handleMethods:IsObjectType(objectType) return anyFrame(self):IsObjectType(objectType); end
function handleMethods:IsForbidden() return false; end
function handleMethods:IsShown() return handleFrame(self):IsShown(); end
function handleMethods:Show() handleFrame(self):Show(); end
function handleMethods:Hide() handleFrame(self):Hide(); end
function handleMethods:GetFrameLevel() return handleFrame(self):GetFrameLevel(); end
function handleMethods:SetFrameLevel(level) handleFrame(self):SetFrameLevel(level); end
function handleMethods:ClearAllPoints() handleFrame(self):ClearAllPoints(); end
function handleMethods:SetAllPoints(over) handleFrame(self):SetAllPoints(explicitFrame(over, "SetAllPoints")); end
function handleMethods:SetParent(parent) handleFrame(self):SetParent(explicitFrame(parent, "SetParent")); end

--- Shown with everything above it, up to the shell's `UIParent`, which nobody shows.
function handleMethods:IsVisible()
    local frame = handleFrame(self);
    while (frame and frame ~= _G.UIParent) do
        if (not frame:IsShown()) then
            return false;
        end
        frame = frame:GetParent();
    end
    return true;
end

--- Whether the pointer is inside the frame's rectangle, which is all the client's answers. A spec writes
--- `__underMouse` on a frame, and one sized over it shares the answer.
function handleMethods:IsUnderMouse()
    local frame = handleFrame(self);
    while (frame) do
        if (frame.__underMouse) then
            return true;
        end
        frame = frame.__over;
    end
    return false;
end

--- **What the client hands out**: never a constrained frame, and in a fight only protected ones.
local function mayHandOut(interp, frame)
    return not constrained(frame) and (not interp.world.inCombat or (frame:IsProtected()) == true);
end

function handleMethods:GetChildList(list)
    local children = { handleFrame(self):GetChildren() };
    for i = 1, #children do
        if (mayHandOut(self.__interp, children[i])) then
            list[#list + 1] = handleFor(self.__interp, children[i]);
        end
    end
    return list;
end

function handleMethods:GetParent()
    local parent = handleFrame(self):GetParent();
    return parent and mayHandOut(self.__interp, parent) and handleFor(self.__interp, parent) or nil;
end

function handleMethods:GetAttribute(name)
    tally(self.__interp, "handle:GetAttribute");
    return handleFrame(self):GetAttribute(name);
end

--- `SecureButton_GetModifiedAttribute` without its modifiers and buttons: a frame with no value of its
--- own answers its parent's where `useparent-<name>` or `useparent*` says so.
function handleMethods:GetEffectiveAttribute(name)
    local frame = handleFrame(self);
    local value = frame:GetAttribute(name);
    while (not value and (frame:GetAttribute("useparent-" .. name) or frame:GetAttribute("useparent*"))) do
        frame = frame:GetParent();
        if (not frame) then
            return nil;
        end
        value = frame:GetAttribute(name);
    end
    return value;
end

--- **Setting an attribute is what drives the beat**, so this is where the handler fires. **It fires
--- on a write of the value already there as well**, as the client was measured to (`statehidden`
--- nil over nil and true over true, ten of ten, `trimming-the-tail-key-beat.md` 7-1). What skips an
--- unchanged value is the state driver's manager, before it writes at all.
---
--- `fromManager` is a write of Blizzard's manager (`Interp:beat`). It is a plain frame's
--- `SetAttribute` from ordinary Lua and not a body's, and the bench prices it inside the manager's
--- tick, so it is not tallied as a handle write.
local function setAttribute(handle, name, value, fromManager)
    local self = handle;
    local frame = self.__frame;
    frame.__attributes[name] = value;
    if (not fromManager) then
        tally(self.__interp, "handle:SetAttribute");
    end
    if (name:sub(1, 1) == "_") then
        return;
    end
    frames.groupHeaderTouched(frame, name);
    local body = frame:GetAttribute("_onattributechanged");
    if (body) then
        tally(self.__interp, "handler entry");
        if (frame == self.__interp.driver) then
            self.__interp.handlerRuns = self.__interp.handlerRuns + 1;
        end
        self.__interp:run(body, self, "self,name,value", self.__interp:envFor(frame), name, value);
    end
    self.__interp:attributeChanged(frame, name, value);
end

function handleMethods:SetAttribute(name, value)
    handleFrame(self);
    setAttribute(self, name, value, false);
end

function handleMethods:GetFrameRef(name)
    handleFrame(self);
    return self.__refs[name];
end

function handleMethods:RunAttribute(name, ...)
    local body = handleFrame(self):GetAttribute(name);
    if (type(body) ~= "string") then
        return;
    end
    if (name == "UpdateBindings") then
        self.__interp.rebuilds = self.__interp.rebuilds + 1;
    end
    tally(self.__interp, "handle:RunAttribute");
    return self.__interp:run(body, self, "self,...", self.__interp:envFor(self.__frame), ...);
end

function handleMethods:RunFor(other, body, ...)
    local owner = handleFrame(self);
    return self.__interp:runFor(owner, body, other, "self,...", self.__interp:envFor(owner), ...);
end

--- The one door out of the restricted environment, and the addon uses it for reporting only.
--- The methods are plain fields on the frame, so this is the same call the game makes.
function handleMethods:CallMethod(name, ...)
    local method = handleFrame(self)[name];
    if (type(method) == "function") then
        method(self.__frame, ...);
    end
end

--- What the state loop and the fixed-wiring branch use to take a key. In the game these reach
--- `SetOverrideBindingClick` on the header, so what they write is the override table itself
--- (`wow_frames.lua`) and not a record of having written -- which is what lets `GetBindingAction`
--- answer headless at all.
---
--- `owner` is the driver, because the header the restricted call runs on is what owns the override
--- in game. A rebuild's `ClearOverrideBindings(BindingDriver)` is what takes these back off.
--- `priority` is kept because it decides between two owners on one key, whatever order they were
--- set in (`handing-the-rest-of-a-key-to-the-game.md` §6, measured); this table holds one entry per
--- key and cannot stack them, so a spec reads the value we handed the client instead.
function handleMethods:SetBindingClick(priority, key, buttonName, mouseButton)
    tally(self.__interp, "handle:SetBindingClick");
    self.__interp.bindings[key] = {
        owner = self.__interp.driver, buttonName = buttonName, mouseButton = mouseButton,
        priority = priority,
    };
    self.__interp.writes[#self.__interp.writes + 1] = key;
end

function handleMethods:SetBinding(priority, key, command)
    tally(self.__interp, "handle:SetBinding");
    self.__interp.bindings[key] = { owner = self.__interp.driver, command = command, priority = priority };
    self.__interp.writes[#self.__interp.writes + 1] = key;
end

function handleMethods:ClearBinding(key)
    tally(self.__interp, "handle:ClearBinding");
    self.__interp.bindings[key] = nil;
    self.__interp.writes[#self.__interp.writes + 1] = key;
end

---------------------------------------------------------------------------
-- The environment
---------------------------------------------------------------------------

local function buildEnv(interp)
    local env = {};

    --- **The names come from Blizzard's own list**
    --- (`Blizzard_RestrictedAddOnEnvironment/RestrictedEnvironment.lua`), not from what happens to
    --- be handy: `RESTRICTED_FUNCTIONS_SCOPE` plus the table library that is bound in separately
    --- because a body may not write `{}`. What is here is the part of that list this addon
    --- reaches, and anything outside it raises rather than answering nil.
    -- Under a meter a body's tables are counting proxies, and every helper below that walks a table
    -- walks the one behind it (`backOf`). Without a meter `backOf` answers the table itself.
    local function B(t) return backOf(interp, t); end
    env.newtable = function()
        if (interp.meter) then
            return meterTable(interp);
        end
        return {};
    end
    env.wipe = function(t)
        local back = B(t);
        for k in pairs(back) do back[k] = nil; end
        return t;
    end
    env.pairs = function(t) return next, B(t), nil; end
    env.ipairs = function(t) return ipairs(B(t)); end
    env.next = function(t, k) return next(B(t), k); end
    env.BENCHLEN = function(t) return #B(t); end
    env.BENCHCOERCE = function() return 0; end
    env.rawtype = type;
    env.tostring = tostring;
    env.tonumber = tonumber;
    env.select = select;
    env.unpack = function(t, ...) return _G.unpack(B(t), ...); end
    env.tinsert = function(t, ...) return table.insert(B(t), ...); end
    env.tremove = function(t, ...) return table.remove(B(t), ...); end
    env.format = string.format;
    env.strsub = string.sub;
    env.strsplit = _G.strsplit;
    env.strtrim = function(s) return (s:gsub("^%s*(.-)%s*$", "%1")); end;
    env.strfind = string.find;
    env.strmatch = string.match;
    env.strlen = string.len;
    env.strjoin = function(sep, ...) return table.concat({ ... }, sep); end
    env.min = math.min;
    env.max = math.max;
    env.floor = math.floor;
    env.ceil = math.ceil;
    env.abs = math.abs;
    env.math = math;
    env.string = string;
    env.print = function() end;

    --- **`table` is bound in apart from the rest**, because a snippet cannot write `{}` -- the
    --- restricted one hands out proxies instead. What the bodies here use of it is `concat`, in
    --- the macro text rebuild and the watch.
    env.table = {
        -- **One argument, as the client's**: `RestrictedTable_concat(T)` joins the whole table and
        -- drops a separator or a range without a word, so a body that passes one runs a different
        -- join in the game than here. Raised on, so that body goes red headless.
        -- Tallied here, since the meter's environment sees only the read of `table`.
        concat = function(t, ...)
            if (select("#", ...) > 0) then
                error("the restricted environment's table.concat takes the table alone; a separator or range is dropped in the client", 2);
            end
            tally(interp, "call table.concat");
            return table.concat(B(t));
        end,
        insert = env.tinsert,
        remove = env.tremove,
        sort = function(t, ...) return table.sort(B(t), ...); end,
        newtable = env.newtable,
        wipe = env.wipe,
    };

    -- Substituted at bake time for the bodies that are baked, and left standing in the ones that
    -- are not, so the environment has to carry it either way.
    env.CONSTANTS = interp.Constants;

    local state = interp.state;

    --- **The restricted environment's own names for what the world is.** These are not the
    --- insecure API: `PlayerInCombat` exists only in here, which is half the reason the click
    --- path could not be measured from outside the game.
    env.PlayerInCombat = function() return state.combat; end
    env.IsStealthed = function() return state.stealth; end
    env.IsMounted = function() return state.mounted; end
    env.IsIndoors = function() return state.indoors; end
    env.IsFlyableArea = function() return state.flyable; end
    env.IsAdvancedFlyableArea = function() return state.advflyable; end
    env.IsFlying = function() return state.flying; end
    env.HasExtraActionBar = function() return state.extrabar; end
    env.HasVehicleActionBar = function() return state.vehiclebar; end
    env.HasOverrideActionBar = function() return state.overridebar; end
    env.HasTempShapeshiftActionBar = function() return state.shapeshiftbar; end
    env.HasBonusActionBar = function() return state.bonusactionbar; end
    env.GetActionBarPage = function() return state.actionBarPage; end
    -- The indices the probe read on retail (§4-5 of `dropping-the-game-fallback.md`).
    env.GetVehicleBarIndex = function() return 16; end
    env.GetTempShapeshiftBarIndex = function() return 17; end
    env.GetOverrideBarIndex = function() return 18; end
    env.GetBonusBarIndex = function() return state.bonusIndex; end
    env.GetActionInfo = function(slot)
        local action = state.actions[slot];
        if (type(action) == "table") then
            return action[1], action[2];
        end
        return action or "spell";
    end
    --- **The saved bindings, the same table the insecure side reads.** `GetBindingKey` is in the
    --- restricted environment (`RestrictedEnvironment.lua`), which is what lets a body ask what a
    --- command is bound to at the moment it runs rather than carry a baked answer.
    env.GetBindingKey = function(command) return _G.GetBindingKey(command); end
    env.GetShapeshiftForm = function() return state.form; end
    env.GetBonusBarOffset = function() return state.bonusbar; end
    env.PlayerIsChanneling = function() return state.channeling; end
    --- **The client answers, not a stand-in.** What the press asks is whether the spell it is
    --- about to cast is empowered, and the whole point of asking at the press is that a name
    --- resolves to whatever it names right now (`RestrictedEnvironment.lua` exposes this one).
    env.IsPressHoldReleaseSpell = function(identifier)
        return _G.C_Spell.IsPressHoldReleaseSpell(identifier);
    end
    --- **인자에 따라 다른 자리에서 답한다.** `conditions.groups`는 이 둘을 `"player"`로
    --- 물어서 읽는 자리라 인터프리터가 들고 있는 플레이어의 그룹 상태가 답이고, 유닛 소속
    --- 축은 남에 대해 묻는 것이라 세계가 답한다. 인자를 무시하던 동안은 후자를 가르는 스펙이
    --- 무엇을 넣어도 통과했다.
    env.UnitPlayerOrPetInRaid = function(unit)
        if (unit == nil or unit == "player") then
            return state.group == "raid";
        end
        return _G.UnitPlayerOrPetInRaid(unit);
    end
    env.UnitPlayerOrPetInParty = function(unit)
        if (unit == nil or unit == "player") then
            -- 공대에 있으면 자기 소그룹에도 있다. 남에 대해 참인 것과 같은 이유다.
            return state.group == "party" or state.group == "raid";
        end
        return _G.UnitPlayerOrPetInParty(unit);
    end
    env.IsAltKeyDown = function() return interp:modifierDown("ALT"); end
    env.IsControlKeyDown = function() return interp:modifierDown("CTRL"); end
    env.IsShiftKeyDown = function() return interp:modifierDown("SHIFT"); end
    --- **What the client answers is not what is held.** It hides the modifiers that are part of
    --- the binding a press arrived on (`implementing-focus-and-self-cast.md` §2-1), and it answers
    --- this one from the same keys as the three above (F7 of
    --- `picking-the-cast-tier-like-an-action-button.md`). Outside a press, a spec sets the answer
    --- for the name directly.
    ---
    --- **A press asking about a cast key on none of the three raises.** What the client answers there
    --- was never measured, and the rebuild settles it so a press never asks (`CastKeysOn`).
    env.IsModifiedClick = function(name)
        local visible = interp.visible;
        if (visible) then
            local mod = _G.GetModifiedClick(name);
            if (mod ~= "ALT" and mod ~= "CTRL" and mod ~= "SHIFT") then
                error("a press asked IsModifiedClick(" .. tostring(name) .. ") on " .. tostring(mod), 0);
            end
            return visible[mod] == true;
        end
        return state.modifiedClick[name] and true or false;
    end
    env.SecureCmdOptionParse = function(expr) return parseCondition(interp, expr); end

    --- The unit queries, **forwarded to the same functions the insecure side calls**. Blizzard's
    --- own list has them in `DIRECT_MACRO_CONDITIONAL_NAMES` for the same reason: they are the
    --- ones a macro conditional would ask, and the answer has to be one answer.
    --- **No `UnitIsUnit`.** The game's restricted environment does not carry it (owner, 2026-10-05),
    --- so a body leaning on it has to fail here rather than pass and go dead in the game.
    env.UnitExists = function(unit) return _G.UnitExists(unit); end
    env.UnitIsDead = function(unit) return _G.UnitIsDead(unit); end
    env.FindSpellBookSlotBySpellID = function(spellID) return _G.FindSpellBookSlotBySpellID(spellID); end
    env.UnitIsGhost = function(unit) return _G.UnitIsGhost(unit); end
    env.PlayerCanAssist = function(unit) return _G.PlayerCanAssist(unit); end
    env.PlayerCanAttack = function(unit) return _G.PlayerCanAttack(unit); end

    --- **Raise on anything else.** A body reaching for a name the environment does not carry
    --- would silently be reaching for nil, and the failure would land somewhere unrelated -- which
    --- is exactly how the restricted environment fails in the game and exactly what a harness is
    --- for avoiding.
    setmetatable(env, {
        __index = function(_, key)
            error("the restricted environment has no " .. tostring(key), 0);
        end,
    });

    return env;
end

---------------------------------------------------------------------------
-- The interpreter
---------------------------------------------------------------------------

local Interp = {};
Interp.__index = Interp;

--- The managed environment a frame's own bodies run in. The driver's is `self.env`, and every
--- other frame gets one of its own -- which is the game's shape, and the reason a body cannot see
--- another frame's globals.
function Interp:envFor(frame)
    if (frame == self.driver) then
        return self.env;
    end
    local env = self.envs[frame];
    if (not env) then
        env = buildEnv(self);
        self.envs[frame] = env;
    end
    return env;
end

--- Runs one body. `signature` is the game's, per caller: `self,...` for an execute or an attribute
--- and `self,name,value` for the attribute-changed handler.
---
--- **`env` is the body's owner's, not `selfHandle`'s.** `RunFor` hands one frame's body another
--- frame as `self` and the globals stay the owner's, so the caller says which environment this is
--- rather than it being read off the handle. Absent means the driver's.
function Interp:run(body, selfHandle, signature, env, ...)
    return self:runFor(selfHandle.__frame, body, selfHandle, signature, env, ...);
end

local function ranBody(interp, ok, ...)
    interp.depth = interp.depth - 1;
    if (interp.depth == 0) then
        interp.referenced = {};
    end
    if (not ok) then
        error((...), 0);
    end
    return ...;
end

--- `run` for a body whose owning frame is not the one it gets as `self`, which is `RunFor`'s. The owning
--- frame is the first one the execution touches (`CallRestrictedClosure`).
function Interp:runFor(owner, body, selfHandle, signature, env, ...)
    env = env or self.env;
    if (self.meter) then
        env = meteredEnv(self, env);
    end
    local perEnv = self.closures[env];
    if (not perEnv) then
        perEnv = {};
        self.closures[env] = perEnv;
    end
    local key = signature .. "\0" .. body;
    local closure = perEnv[key];
    if (not closure) then
        closure = (self.meter and compileMetered or compile)(body, signature, env);
        perEnv[key] = closure;
    end
    self.depth = self.depth + 1;
    self.referenced[owner] = true;
    return ranBody(self, pcall(closure, selfHandle, ...));
end

--- Starts counting (an interpreter made with `{ meter = true }`). VM instructions are counted only
--- inside bodies, by the chunk name `compileMetered` gives them.
function Interp:meterStart()
    local meter = assert(self.meter, "this interpreter was not made with a meter");
    meter.counts = {};
    meter.on = true;
    local counts = meter.counts;
    debug.sethook(function()
        local info = debug.getinfo(2, "S");
        if (info and info.source == BODY_CHUNK) then
            counts["vm instruction"] = (counts["vm instruction"] or 0) + 1;
        end
    end, "", 1);
end

--- Stops counting and hands back what was counted since `meterStart`.
function Interp:meterStop()
    debug.sethook();
    self.meter.on = false;
    return self.meter.counts;
end

--- Counts one body run on its own, for calibrating what an instruction is worth.
function Interp:meterBody(body)
    self:meterStart();
    self:run(body, self.driverHandle, "self,...");
    return self:meterStop();
end

--- Replays everything the driver and `UnitWatch` were handed, in order.
---
--- **Those two and nothing else.** Every frame has its own managed environment in the game, so a
--- body replayed into the wrong table would see globals it could not see there. `UnitWatch` earns
--- one because its `_onattributechanged` is where a custom target is decided, and that decision
--- reaches the driver only as the unit it settled on.
function Interp:replay(entries)
    local replayed = self.replayFrames;
    for i = 1, #entries do
        local entry = entries[i];
        --- **A frame ref is taken on any frame.** It is a name pointing at a frame and runs nothing,
        --- and a body reaches frames through it that are not ours to replay into: `UnitWatch` reads
        --- each custom header's children as `header:GetFrameRef("child" .. i)`.
        if (entry.kind == "SetFrameRef" and not replayed[entry.frame]) then
            handleFor(self, entry.frame).__refs[entry.name] = handleFor(self, entry.ref);
        end
        if (replayed[entry.frame]) then
            local handle = handleFor(self, entry.frame);
            if (entry.kind == "Execute") then
                self:run(entry.body, handle, "self,...", self:envFor(entry.frame));
            elseif (entry.kind == "SetFrameRef") then
                handle.__refs[entry.name] = handleFor(self, entry.ref);
            elseif (entry.kind == "ClearOverrideBindings") then
                --- **A rebuild's prologue, replayed in its place in the order.** Without it a key
                --- this rebuild stopped mentioning keeps the binding the last one gave it, and
                --- every "and then the key goes away again" reads as a pass.
                ClearOverrideBindings(entry.frame);
            elseif (entry.kind == "SetOverrideBinding") then
                --- **The insecure side sets as well as clears now**, for the keys a rebuild has
                --- settled on a command (`ApplyBindingPlan`). That call already wrote the override
                --- when it crossed, which is what the game does; here it has to be put back in its
                --- place in the order, because the prologue's clear above it is replayed and would
                --- otherwise land on top of a binding that was filed before it.
                SetOverrideBinding(entry.frame, true, entry.name, entry.body);
            end
        end
    end
end

--- Puts the world the restricted side answers for back to its opening state. A spec that leaves
--- combat on hands the next one a client in combat, and nothing in the pass would say so.
function Interp:resetState()
    local state = self.state;
    for key, value in pairs(state) do
        if (type(value) == "boolean") then
            state[key] = false;
        elseif (type(value) == "number") then
            state[key] = 0;
        elseif (type(value) == "table") then
            for k in pairs(value) do value[k] = nil; end
        end
    end
    state.group = "none";
    state.actionBarPage = 1;
end

--- The records this rebuild handed the click path for one key, or nil where it handed none.
function Interp:recordsFor(key)
    return self.env.ClickTimeKeys[self.Constants.CLICKTIME_BUTTON_PREFIX .. key];
end

--- Runs the click-time decision for a key and answers **which record won**, by index, plus the
--- button name it would click. nil where nothing matched.
---
--- This is `EvalClickTimeKey`, the same body the in-game kit drives -- the wrapper's prologue replaced
--- by an argument, with `EVAL_SNIPPET` itself untouched. What it cannot answer is that a real
--- press arrives and arrives under this button name; that half stays in the game (§8).
--- The button whose attributes fire, for a name the click path answered with.
---
--- **An action that sets one of the client's automatics goes out through a wrapped button** whose
--- `*macrotext-` puts the CVars where the action wants them around the real one
--- (`setting-the-clients-cast-automatics-per-action.md` §4). A spec asking "which spell went out"
--- wants the real one; a spec asking "did the wrapped route take" reads the name `evalKey`
--- answered with, which is the wrapper.
function Interp:actionButton(clickbutton)
    if (not clickbutton) then
        return nil;
    end
    return self.env.WrappedButtons[clickbutton] or clickbutton;
end

local CHORD_ORDER = { "ALT", "CTRL", "SHIFT", "META" };

--- The chord a press of `key` is with the cast keys `state.modifiedClick` holds down, spelled the
--- way the client spells a binding, and the key under its modifiers.
local function heldChord(key, held)
    local mods, rest = {}, key;
    while (true) do
        local mod, after = rest:match("^(%u+)%-(.+)$");
        if (not mod) then
            break;
        end
        mods[mod] = true;
        rest = after;
    end
    for name, on in pairs(held) do
        local mod = on and _G.GetModifiedClick(name);
        if (mod and mod ~= "NONE") then
            mods[mod] = true;
        end
    end
    return mods, rest;
end

local function joinChord(mods, base)
    local parts = {};
    for _, mod in ipairs(CHORD_ORDER) do
        if (mods[mod]) then
            parts[#parts + 1] = mod;
        end
    end
    parts[#parts + 1] = base;
    return table.concat(parts, "-");
end

--- The override entry bound to `chord`, `false` for a binding of the game's own, nil for none.
function Interp:directLanding(chord)
    if (self.bindings[chord]) then
        return self.bindings[chord], chord;
    end
    if (_G.GetBindingAction(chord) ~= "") then
        return false, chord;
    end
    return nil;
end

--- **Where the client sends a press of `chord`**: its own binding, the override first, and failing
--- that every chord with one modifier dropped, ALT, then CTRL, then SHIFT, before any with two
--- (measured, `handing-the-rest-of-a-key-to-the-game.md` §6-2). Answers the override entry,
--- `false` for a binding of the game's own, nil for nothing, and the name of the binding it found.
function Interp:landing(mods, base)
    local direct, name = self:directLanding(joinChord(mods, base));
    if (direct ~= nil) then
        return direct, name;
    end
    local dropped = {};
    for _, mod in ipairs(CHORD_ORDER) do
        if (mods[mod]) then
            local fewer = {};
            for other in pairs(mods) do
                if (other ~= mod) then
                    fewer[other] = true;
                end
            end
            dropped[#dropped + 1] = fewer;
        end
    end
    for _, fewer in ipairs(dropped) do
        local landing, found = self:directLanding(joinChord(fewer, base));
        if (landing ~= nil) then
            return landing, found;
        end
    end
    for _, fewer in ipairs(dropped) do
        local landing, found = self:landing(fewer, base);
        if (landing ~= nil) then
            return landing, found;
        end
    end
    return nil;
end

--- Whether a body sees `mod` down: what the edge being run shows (`seeing`), and outside a press
--- what the world holds (`world.modifiers`), which the insecure side's `IsShiftKeyDown` reads too:
--- one held key answers both, as in the client.
function Interp:modifierDown(mod)
    local visible = self.visible;
    if (visible) then
        return visible[mod] == true;
    end
    return self.world.modifiers[mod] == true;
end

--- **The modifiers the client shows on an edge**: the ones held, less those in the name of the
--- binding the press arrived on (F5 and F7 of `picking-the-cast-tier-like-an-action-button.md`).
local function visibleThrough(held, name)
    local named = heldChord(name, {});
    local visible = {};
    for mod in pairs(held) do
        if (not named[mod]) then
            visible[mod] = true;
        end
    end
    return visible;
end

local function pack(...)
    return { n = select("#", ...), ... };
end

--- Runs `fn` with the bodies seeing `visible` as the modifiers down, and puts the view back
--- however `fn` ends.
function Interp:seeing(visible, fn, ...)
    local saved = self.visible;
    self.visible = visible;
    local results = pack(pcall(fn, ...));
    self.visible = saved;
    if (not results[1]) then
        error(results[2], 0);
    end
    return unpack(results, 2, results.n);
end

--- **A press of `key` with the cast keys `state.modifiedClick` holds down, run the way the client
--- runs it**: the chord is looked up the way the client looks it up, and the decision runs under the
--- button name the binding it landed on carries, seeing what the client shows on that binding.
function Interp:evalKey(key)
    local mods, base = heldChord(key, self.state.modifiedClick);
    local entry, name = self:landing(mods, base);
    if (not entry or not entry.mouseButton) then
        return nil;
    end
    local button = entry.mouseButton;
    local clickbutton, index, unit = self:seeing(visibleThrough(mods, name), function()
        return self.driverHandle:RunAttribute("EvalClickTimeKey", button);
    end);
    if (not clickbutton) then
        return nil;
    end
    return index, clickbutton, index and self.env.ClickTimeKeys[button][index], unit;
end

--- **One press of `key` on both edges, the way the client delivers it**
--- (`picking-the-cast-tier-like-an-action-button.md` 7-1). `held.down` and `held.up` are the
--- modifiers held when the key goes down and when it comes up (`"ALT"`, `"CTRL"`, `"SHIFT"`);
--- `held.useKeyDown` is `ActionButtonUseKeyDown`, on by default as the client's is (F9).
---
--- - The binding is picked at the press, and the release comes on the same one (F7).
--- - The press shows what is held then, the release what was held at either edge, each less the
---   modifiers in that binding's name (F7, F8).
--- - The real `OnClick` wrapper runs on each edge, and Blizzard's gate stands where the frame's own
---   handler would (`SecureActionButton_OnClick`), ahead of the wrapper's post body that clears
---   what it reads.
---
--- Answers every edge the gate acted on, in order, as `{ edge = "down" | "up", kind = "click" |
--- "release", button, record, unit }` with `unit` the one the wrapper set; the binding the press
--- landed on: the override entry, `false`
--- for the game's own, nil for none; and that binding's name.
function Interp:press(key, held)
    local downMods, base = heldChord(key, {});
    for _, mod in ipairs(held.down or {}) do
        downMods[mod] = true;
    end
    local upMods = {};
    for mod in pairs(downMods) do
        upMods[mod] = true;
    end
    for _, mod in ipairs(held.up or {}) do
        upMods[mod] = true;
    end
    local useKeyDown = held.useKeyDown ~= false;

    local entry, name = self:landing(downMods, base);
    if (not entry or not entry.mouseButton) then
        return {}, entry, name;
    end
    local button = entry.mouseButton;
    local frame = self.Private.DefaultClickFrame;
    local fires = {};

    local function gate(clickbutton, down)
        local pressAndHold = frame:GetAttribute("pressAndHoldAction");
        local useOnKeyDown = frame:GetAttribute("useOnKeyDown");
        if (useOnKeyDown == nil) then
            useOnKeyDown = useKeyDown;
        end
        useOnKeyDown = useOnKeyDown or pressAndHold;
        local edge = down and "down" or "up";
        if ((down and useOnKeyDown) or (not down and not useOnKeyDown)) then
            -- **The unit is the one the wrapper put out**, on the cast frame for a wrapped button
            -- and on the click frame for any other: the twins click their original's button, so
            -- the unit is what tells the wrapper's tier apart. The record, which no attribute
            -- names, is the eval hook's answer on the same edge.
            local target = self.env.WrappedButtons[clickbutton] and self.Private.CastFrame or frame;
            local _, index = self.driverHandle:RunAttribute("EvalClickTimeKey", button);
            fires[#fires + 1] = { edge = edge, kind = "click", button = clickbutton,
                record = index and self.env.ClickTimeKeys[button][index], unit = target:GetAttribute("unit") };
        elseif (not down and (pressAndHold or held.useKeyHeldSpell)) then
            fires[#fires + 1] = { edge = edge, kind = "release", button = clickbutton };
        end
    end

    self.gate = gate;
    local ok, err = pcall(function()
        self:seeing(visibleThrough(downMods, name), self.runWrapped, self, frame, "OnClick", button, true);
        self:seeing(visibleThrough(upMods, name), self.runWrapped, self, frame, "OnClick", button, false);
    end);
    self.gate = nil;
    if (not ok) then
        error(err, 0);
    end
    return fires, entry, name;
end

--- **The decision for a bare key run under its own button name, whoever the key is bound to now.**
--- A tail key the loop let go reaches nothing of ours, so `evalKey` answers nil for it whatever the
--- press would have picked; this is what asks the press itself. Answers the winner's index and the
--- button it clicks, both nil where the winner has nothing to click.
function Interp:evalUnder(key)
    local clickbutton, index = self.driverHandle:RunAttribute("EvalClickTimeKey",
        self.Constants.CLICKTIME_BUTTON_PREFIX .. key);
    return clickbutton and index, clickbutton;
end

--- **The record that won a press of `key`, a BLOCK or a tail included**, which `evalKey` answers
--- nil for, and the record list it came from. False where the press reached no binding of ours.
function Interp:winningRecord(key)
    local mods, base = heldChord(key, self.state.modifiedClick);
    local entry, name = self:landing(mods, base);
    if (not entry or not entry.mouseButton) then
        return false;
    end
    local bindings = self.env.ClickTimeKeys[entry.mouseButton];
    local _, index = self:seeing(visibleThrough(mods, name), function()
        return self.driverHandle:RunAttribute("EvalClickTimeKey", entry.mouseButton);
    end);
    return index and bindings[index], bindings;
end

--- The same for a click that arrives on a unit frame. `n` is the mouse button number and `mod`
--- the modifier index, which is what the wrapper recovers the key from -- a click-cast click
--- carries no button name of its own.
function Interp:evalClickCast(frame, n, mod)
    return self.driverHandle:RunFor(handleFor(self, frame),
        self.driver:GetAttribute("EvalClickCastFrame"), n, mod);
end

--- Drives the real `OnClick` wrapper the way a click arriving on a registered unit frame does,
--- and answers the button name it hands back: `debind1` where one of our bindings took the click,
--- `debindnull` where the click was already spent, nil where the name is left alone and the click
--- carries on into the frame's own handler.
---
--- **The shipped body, not a stand-in for it.** `evalClickCast` above runs `EVAL_SNIPPET` with the
--- wrapper's prologue replaced by arguments, so the prologue is the one part of the click path it
--- cannot see -- and the prologue is where the edges are decided. Which edges even arrive is the
--- frame's state rather than ours, so getting that wrong leaves a key that raises nothing and does
--- nothing. `UnitFrameClickPre` is the baked body itself, kept where the re-wrap can reach it.
function Interp:clickFrame(frame, button, down)
    return self:run(self.Private.UnitFrameClickPre, handleFor(self, frame), "self, button, down", nil,
        button, down);
end

--- **One tick of Blizzard's manager on the driver**, as `resolveDriver` in `SecureStateDriver.lua`
--- does it for `state-visibility`: shown and written on every tick without a compare. With the
--- driver not registered there is no beat, and nothing is written.
function Interp:beat()
    local drivers = frames.attributeDrivers[self.driver];
    if (drivers and drivers["state-visibility"] == "show") then
        local handle = self.driverHandle;
        handle:Show();
        setAttribute(handle, "statehidden", nil, true);
    end
end

--- What the client's own `SecureCmdOptionParse` answers out on the insecure side, read off the same
--- state the restricted one reads (`wow_shim.lua`, `world.conditionals`).
function Interp:parse(expr)
    return parseCondition(self, expr);
end

--- The keys a restricted body wrote a binding for since the last call, in order, and starts the
--- list again. **Every write, a write of the value already there included**, which is the half
--- `bindings` cannot show: a key bound again to what it held reads the same either way.
function Interp:takeWrites()
    local writes = self.writes;
    self.writes = {};
    return writes;
end

--- Runs the bodies wrapped on a frame's `OnAttributeChanged`, outermost first (`Wrapped_Attribute`).
function Interp:attributeChanged(frame, name, value)
    local chain = frames.wrapperChain(frame, "OnAttributeChanged");
    for i = 1, chain and #chain or 0 do
        self:run(chain[i].pre, handleFor(self, frame), "self,name,value",
            self:envFor(chain[i].header), name, value);
    end
end

--- **One tick of the unit watch**, as `SecureStateDriverManager_UpdateUnitWatch` does it for a frame
--- watched as a state: `state-unitexists` is compared with whether the unit exists and written where the
--- two differ, so a value a body wrote itself is written over on the next tick. The client walks the
--- frames in no order anyone can rely on; they go here in the order of their units, or `backwards`.
function Interp:unitWatchTick(backwards)
    local watched = {};
    for frame, asState in pairs(frames.unitWatched) do
        if (asState) then
            watched[#watched + 1] = frame;
        end
    end
    table.sort(watched, function(a, b)
        a, b = a:GetAttribute("unit"), b:GetAttribute("unit");
        if (backwards) then
            a, b = b, a;
        end
        return a < b;
    end);
    for i = 1, #watched do
        local frame = watched[i];
        local exists = _G.UnitExists(frame:GetAttribute("unit")) and true or false;
        if (frame:GetAttribute("state-unitexists") ~= exists) then
            setAttribute(handleFor(self, frame), "state-unitexists", exists, true);
        end
    end
end

--- How many times the restricted `UpdateBindings` has run.
---
--- **Some questions are only about whether it ran at all.** A rebuild that re-decides every key
--- to the value it already held changes no binding, so `interp.bindings` answers the same either
--- way and the count is the only thing left to ask. Snapshot it, do the thing, compare.
function Interp:rebuildCount()
    return self.rebuilds;
end

--- How many times `SecureCmdOptionParse` has been handed this exact string.
---
--- **The state loop skipping a parse is not visible in any value it leaves behind** -- a switch
--- whose answer did not move reads the same whether the loop worked it out again or let it stand.
--- So the count is the only thing left to ask, the way `rebuildCount` is for a rebuild that
--- re-decided every key to what it already held. Snapshot it, poll, compare.
function Interp:parseCount(expr)
    return self.parses[expr] or 0;
end

--- Runs one frame's wrapped script the way `SecureHandlers.lua` does: every wrapper on it, in
--- order, outermost first, with the frame's own handler at the bottom.
---
--- **Three rules of the client's, and the leave one is why this exists at all.**
---
---   `OnEnter`   sets `_wrapentered` on the frame, then runs the pre body. `false` back from one
---               stops the descent and that wrapper's own post with it
---   `OnLeave`   runs the pre body **only while `_wrapentered` stands**, and clears it first. So
---               the outermost leave wrapper is the only one whose body runs, and everything
---               under it is dead the moment somebody wraps on top
---   `OnClick`   no flag. `false` cancels, and any other value returned replaces the button name
---               for everything below
---
--- A post body runs only where the pre answered with a second value, which is the client's
--- `message ~= nil`.
---
--- **The frame's own handler is not called.** A shell has none that does anything, and the
--- question every case here asks is which bodies ran and in what order. The one exception is a
--- `press`, which stands Blizzard's gate there for the click frame.
function Interp:runWrapped(frame, script, ...)
    local chain = frames.wrapperChain(frame, script);
    local n = chain and #chain or 0;
    local handle = handleFor(self, frame);

    --- **A motion script's own handler runs under the wrappers, and so do the hooks on it**
    --- (`HookScript`): the addon hooks a registered frame's enter and leave there. A hook put on over
    --- a wrapper runs after that wrapper's descent, for as long as the wrapper stands
    --- (`wow_frames.lua`, `HookScript`).
    local motion = script == "OnEnter" or script == "OnLeave";

    --- **The answer is the button name the last wrapper handed down.** The gate reads that name,
    --- so a spec asking where a press ended has to look at it. `nil` is a wrapper that cancelled
    --- the click.
    local function descend(i, button, down)
        if (i > n) then
            if (script == "OnClick" and self.gate and frame == self.Private.DefaultClickFrame) then
                self.gate(button, down);
            end
            if (motion and frame.__scripts[script]) then
                frame.__scripts[script](frame);
            end
            return button;
        end
        local entry = chain[i];
        local allow, message;

        if (script == "OnClick") then
            allow, message = self:run(entry.pre, handle, "self,button,down",
                self:envFor(entry.header), button, down);
            if (allow == false) then
                return;
            end
            if (allow) then
                button = tostring(allow);
            end
        else
            local run = script == "OnEnter";
            if (run) then
                -- **Written past the handle on purpose.** The client sets this from its own C
                -- side; going through `SetAttribute` here would file it in the recording, where
                -- it is not something the addon ever wrote.
                frame.__attributes["_wrapentered"] = true;
            elseif (frame.__attributes["_wrapentered"]) then
                frame.__attributes["_wrapentered"] = nil;
                run = true;
            end
            if (run) then
                allow, message = self:run(entry.pre, handle, "self", self:envFor(entry.header));
                if (allow == false) then
                    return;
                end
            end
        end

        local ended = descend(i + 1, button, down);

        if (entry.post and message ~= nil) then
            if (script == "OnClick") then
                self:run(entry.post, handle, "self,message,button,down",
                    self:envFor(entry.header), message, button, down);
            else
                self:run(entry.post, handle, "self,message", self:envFor(entry.header), message);
            end
        end
        for _, hook in ipairs(motion and entry.hooks or {}) do
            hook(frame);
        end

        return ended;
    end

    return descend(1, ...);
end

--- The cursor arriving on a frame. **Through the wrappers**, so what a spec measures is what the
--- client would have run and not the body we happen to have written.
---
--- The frame has to be one `RegisterFrame` took, or `ccframes` has no row for it and the body
--- has nothing to fill in.
function Interp:hoverEnter(frame)
    return self:runWrapped(frame, "OnEnter");
end

--- The cursor leaving it.
function Interp:hoverLeave(frame)
    return self:runWrapped(frame, "OnLeave");
end

--- Empties the hover slot without a cursor. **The body, not the chain**: this is a spec putting
--- the world back between cases, and `setup_onleave` clears whatever is in the slot whichever
--- frame it is asked on -- which is what makes it the cleanup for an `OnLeave` that never came.
function Interp:clearHoverSlot()
    return self.driverHandle:RunFor(self.driverHandle,
        self.driver:GetAttribute("setup_onleave"));
end

--- Writes a custom target the way the insecure side does, and answers the unit `UnitWatch` settled
--- on -- nil where it settled on none.
---
--- **The attribute, not the handler**, so the value goes through the same `_onattributechanged`
--- the game runs: trimming, the hover lookup, and the resolve that turns a name into a token.
function Interp:setCustomTarget(alias, value)
    self.unitWatchHandle:SetAttribute(alias, value);
    return self.env.UnitAliasMap[alias];
end

--- **A `SecureGroupHeaderTemplate` header's layout, for a header filtered by `nameList`.**
--- Transcribed from `SecureGroupHeader_Update` and the two functions under it
--- (`SecureGroupHeaders.lua`, the same on both clients): which members it takes and **the name it
--- compares each by** -- `GetRaidRosterInfo`'s in a raid, `UnitName`'s two returns joined by "-"
--- otherwise -- sorted by that name under `sortMethod = "NAME"`, then a unit written on every child
--- in index order, `nil` past the last one filled.
--- Each write runs the child's wrapped `OnAttributeChanged`, as the client's does.
---
--- A header filtered by group or role is left alone. Nothing headless asks one to lay out, and a
--- transcription of the half nobody reads is one nobody would notice going wrong.
function Interp:layoutGroupHeader(frame)
    local attrs = frame.__attributes;
    local nameList = attrs.nameList;
    if (not nameList or attrs.groupFilter or attrs.roleFilter) then
        return;
    end

    local kind, start, stop;
    if (IsInRaid() and attrs.showRaid) then
        kind = "RAID";
    elseif (IsInGroup() and attrs.showParty) then
        kind = "PARTY";
    elseif (attrs.showSolo) then
        kind = "SOLO";
    end
    local units = {};
    if (kind) then
        if (kind == "RAID") then
            start, stop = 1, GetNumGroupMembers();
        else
            start = (kind == "SOLO" or attrs.showPlayer) and 0 or 1;
            stop = GetNumSubgroupMembers();
        end
        local wanted = {};
        for entry in nameList:gmatch("[^,]+") do
            wanted[entry:match("^%s*(.-)%s*$")] = true;
        end
        local compared = {};
        for i = start, stop do
            local unit, name;
            if (kind == "RAID") then
                unit = "raid" .. i;
                name = GetRaidRosterInfo(i);
            else
                unit = i > 0 and ("party" .. i) or "player";
                if (UnitExists(unit)) then
                    local first, second = UnitName(unit);
                    name = (second and second ~= "") and (first .. "-" .. second) or first;
                end
            end
            if (name and wanted[name]) then
                units[#units + 1] = unit;
                compared[unit] = name;
            end
        end
        if (attrs.sortMethod == "NAME") then
            table.sort(units, function(a, b) return compared[a] < compared[b]; end);
        end
    end

    local shown = math.min(#units, attrs.unitsPerColumn or #units);
    local i = 1;
    while (attrs["child" .. i]) do
        local child = attrs["child" .. i];
        local unit = i <= shown and units[i] or nil;
        child.__attributes.unit = unit;
        self:attributeChanged(child, "unit", unit);
        i = i + 1;
    end
end

--- The group changing, as the client delivers it: `GROUP_ROSTER_UPDATE` lays out every header
--- that shows, and the roster watcher's child moving is what calls `UpdateGroupRoster`
--- (`UnitWatch.lua`). The headers go first, so a fix that leans on the watcher has to survive
--- the headers having already looked. What `UpdateGroupRoster` hands the restricted side is
--- replayed after it returns.
function Interp:rosterChanged()
    for _, header in pairs(self.Private.UnitWatchHeaders) do
        if (header:IsShown()) then
            self:layoutGroupHeader(header);
        end
    end
    local mark = frames.mark();
    self.Private.UnitWatch:UpdateGroupRoster();
    self:replay(frames.since(mark));
end

--- Stands an interpreter up on everything recorded so far.
---
--- `world` is the shim's, so the units the insecure side sees are the ones in here. `state` is the
--- restricted side's own -- combat, stealth, the bars -- which nothing outside the sandbox can
--- answer for.
function M.new(DebindPrivate, world, opts)
    local interp = setmetatable({}, Interp);
    -- Set up before anything replays, so the tables a rebuild hands over are counting proxies too.
    if (opts and opts.meter) then
        interp.meter = {
            on = false, counts = {}, envs = {}, wrapped = {}, wrappedOf = {},
            backs = setmetatable({}, { __mode = "k" }),
        };
    end

    interp.Constants = DebindPrivate.Constants;
    interp.Private = DebindPrivate;
    interp.world = world;
    interp.handles = {};
    interp.closures = {};
    --- How deep the running bodies are nested, and every frame they have touched since the outermost
    --- one started (`handleFrame`).
    interp.depth = 0;
    interp.referenced = {};
    --- **The override table itself, not a copy.** `GetBindingAction` reads the same one
    --- (`wow_frames.lua`), so a spec that asks the interpreter and a spec that asks the client
    --- cannot be told two different things about the same key.
    interp.bindings = frames.overrides;
    interp.writes = {};
    --- How many times the driver's `_onattributechanged` has run. **A handler entry is the cost a
    --- wake pays and leaves in no value**: one that runs the handler twice binds the same keys as one
    --- that runs it once.
    interp.handlerRuns = 0;
    interp.rebuilds = 0;
    interp.parses = {};
    interp.state = {
        combat = false,
        stealth = false,
        petbattle = false,
        extrabar = false,
        vehiclebar = false,
        --- Whether the vehicle bar is a possession's, which is what parts `[possessbar]` from
        --- `[vehicleui]`; `HasVehicleActionBar` answers true for both.
        possessbar = false,
        --- `[word] = answer` for a word the parse answers otherwise than the API does. Empty is
        --- the two agreeing, as 7-1 measured them to.
        diverge = {},
        overridebar = false,
        shapeshiftbar = false,
        bonusactionbar = false,
        actionBarPage = 1,
        bonusIndex = 0,
        --- What `GetActionInfo` answers per slot: a type, or `{ type, id }`. Empty is every slot
        --- holding a plain action.
        actions = {},
        mounted = false,
        indoors = false,
        outdoors = false,
        flyable = false,
        advflyable = false,
        flying = false,
        channeling = false,
        form = 0,
        bonusbar = 0,
        group = "none",
        known = {},
        modifiedClick = {},
    };

    interp.driver = DebindPrivate.BindingDriver;
    interp.envs = {};
    interp.env = buildEnv(interp);
    interp.driverHandle = handleFor(interp, interp.driver);
    interp.unitWatch = DebindPrivate.UnitWatch;
    interp.unitWatchHandle = handleFor(interp, interp.unitWatch);
    interp.replayFrames = { [interp.driver] = true, [interp.unitWatch] = true };

    interp:replay(frames.all());
    frames.layoutGroupHeader = function(frame) interp:layoutGroupHeader(frame); end

    --- **An insecure write on `UnitWatch` runs its handler on the spot**, as the client's does.
    --- `LoadCustomTargets` and `/deb custom1` set a custom target that way, and a replay after the
    --- call returns would run the handler after everything the same call did next.
    local shellSetAttribute = interp.unitWatch.SetAttribute;
    rawset(interp.unitWatch, "SetAttribute", function(frame, name, value)
        shellSetAttribute(frame, name, value);
        setAttribute(interp.unitWatchHandle, name, value, false);
    end);

    return interp;
end

return M;
