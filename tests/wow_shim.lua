-- 게임 없이 애드온 파일을 로드하기 위한 최소 WoW 환경.
-- Plain Lua 5.1, which is what the client and CI run. `run.lua` refuses anything newer.

local M = {};

local frames = require("wow_frames");
M.frames = frames;

--- The client facts the value-returning stand-ins answer from. A spec fills in what it needs and
--- everything else stays absent, which is not the same as a default -- see the comment on
--- `C_Spell` in `install`.
M.world = {
    cvars = {},
    --- `[addon name] = Enum.AddOnEnableState` for an addon a spec switches off; one that is not here is on
    --- (`C_AddOns.GetAddOnEnableState`).
    addOnStates = {},
    spells = {},
    spellbook = {},
    --- The ids in `spellbook` that `IsSpellBookItemLowRank` answers true for, in either world.
    lowRanks = {},
    --- `[spellID] = line` for an id in `spellbook` that sits on a line other than the first.
    --- Only the camelot world has more than one line.
    bookLines = {},
    baseSpells = {},
    overrideSpells = {},
    --- 이름으로 물었을 때 답할 주문 id. **비워 두면 `spells`에서 이름이 같은 것을 찾는다**,
    --- 그러니까 덮인 것이 없는 평범한 상태다.
    ---
    --- **오버라이드를 세우는 자리가 여기다.** 클라이언트는 이름을 그때그때 풀고, 덮인 주문이
    --- 있으면 그쪽을 답한다 - `GetSpellInfo("Celestial Alignment")`가
    --- `Incarnation: Chosen of Elune`를 낸다(2026-09-21, 소유자가 게임에서). 그래서 굽힌 이름
    --- 하나가 상황에 따라 다른 주문을 가리킨다.
    castNames = {},
    --- Which spell ids `[known:<id>]` answers true for. Empty is a character who knows none of
    --- them, which is what a spec that never mentions one gets.
    knownSpells = {},
    --- The talent configuration, empty for a character who has none.
    traits = {},
    pvpTalentSlots = {},
    pvpTalents = {},
    mounts = {},
    toys = {},
    bags = {},
    callPetSlots = {},
    flyouts = {},
    --- The ids in `flyouts` the spellbook holds, in book order. Only the retail book has them.
    bookFlyouts = {},
    inCombat = false,
    bindings = {},
    units = {},
    bindingContexts = {},
    activeBindingContexts = {},
    inPetBattle = false,
    macros = {},
    --- `[itemID] = { name = ..., icon = ... }`: the items the game has. An id left out is one it
    --- does not have.
    items = {},
    --- `[itemID] = true` for an item in `items` the cache does not hold yet: its name answers nil by id
    --- and it is not found by name, and its icon answers (measured 2026-10-21 with
    --- `/debbench itemload`, LoadProbe.lua).
    uncachedItems = {},
    --- `[spellID] = true` for a spell in `spells` the cache does not hold yet. Its name and icon answer
    --- and its subtext is "" until the load arrives, on camelot as well, where a held rank's subtext
    --- is what the load brings (measured 2026-10-21 with `/debbench spellload`, standard client and
    --- camelot 1.60.1.70450).
    uncachedSpells = {},
    --- Each load `Item:ContinueWithCancelOnItemLoad` or `Spell:ContinueWithCancelOnSpellLoad` was asked
    --- for, in order: `{ kind = "item" | "spell", id =, callback =, cancelled =, fails = }`. Nothing
    --- arrives by itself; a spec calls `callback`. The client calls it inside the request only for an
    --- id the cache holds (measured 2026-10-21), which the row never asks for. `fails` is an item the
    --- game does not have: the client asks the server, hears it failed and clears the callbacks, so
    --- its `callback` raises if a spec calls it.
    loads = {},
    --- `[itemID] = atlas` for a profession reagent: `GetItemReagentQualityInfo` answers
    --- `{ iconInventory = atlas }` for it and nil for any other item.
    reagentQualities = {},
    equipped = {},
    --- `{ name =, spells = { spellID… } }` per profession the character has, in `GetProfessions`
    --- order, with a flyout among its spells as `{ flyoutID = id }`. Its spells are not in
    --- `spellbook`: the client keeps them past every skill line.
    professions = {},
    --- `GetModifiedClick`'s answers, `[action] = "ALT" | "CTRL" | "SHIFT" | "NONE"`. Reset to
    --- SELFCAST on CTRL and FOCUSCAST on ALT: the game's own default puts both on ALT, where the
    --- focus tier has no chord at all, and a spec that wants that asks for it.
    modifiedClicks = {},
    --- What reached `geterrorhandler()`, in order. The runner fails a spec that leaves anything
    --- here, so a spec that means to cause one empties it after checking.
    reportedErrors = {},
    --- The modifiers held, `[ "ALT" | "CTRL" | "SHIFT" | "META" ] = true`, which `IsAltKeyDown` and the rest
    --- answer, and a body in the restricted environment too outside a press (`restricted.lua`'s
    --- `modifierDown`). A case sets them through `withModifiers`.
    modifiers = {},
    --- Each `PlaySound`, its sound kit id, in order.
    sounds = {},
    --- Each `PanelTemplates_SetTab`, `{ frame =, id = }`, in order.
    selectedTabs = {},
    --- `[specialization index] = icon` that `GetSpecializationInfo` answers, and
    --- `[skill line index] = icon` the retail book's `GetSpellBookSkillLineInfo` answers as `iconID`.
    --- An index left out answers no icon, which the client may also do.
    specIcons = {},
    skillLineIcons = {},
    --- `[template or frame type] = function() return frame end`: what a list view builds for a name its
    --- element factory gives, as that template's XML would. A name with none raises at Acquire.
    templates = {},
    --- The context menus `MenuUtil.CreateContextMenu` opened, oldest first (`install`).
    menus = {},
    --- The dialogs `StaticPopup_Show...` has up now, oldest first, and the frames the client reuses
    --- for them (`install`).
    popups = {},
    popupFrames = {},
    --- What the cursor holds, the values `GetCursorInfo` returns in order: `{ type, id, subType, spellID }`.
    --- Empty is an empty cursor.
    cursor = {},
};

--- Puts the world back to empty and reinstalls every stand-in over it.
---
--- **A spec that overwrites a global keeps it for the whole run otherwise**, and the next spec
--- inherits a client somebody else configured. That was not theoretical: `emit_fixture` never
--- installed a macro store and passed anyway, on whichever `_G.GetMacroInfo` the spec before it
--- had left behind, and reversing the spec list was what said so (§10-1).
---
--- `client` picks which client the stand-ins answer as: nil is retail, `"camelot"` is the camelot
--- client as the camelot probe measured it (`preparing-the-code-for-camelot.md` §4). **It has to
--- be chosen here, before the addon loads**, because files take client answers into upvalues as
--- they are read (`NUM_SPEC_LAYERS` in `Profile.lua`).
function M.resetWorld(client)
    for key, value in pairs(M.world) do
        if (type(value) == "table") then
            for k in pairs(value) do value[k] = nil; end
        end
    end
    M.world.inCombat = false;
    M.world.specIndex = nil;
    M.world.group = nil;
    M.world.conditionals = nil;
    M.world.spellLoadEventSilent = nil;
    M.world.modifiedClicks.SELFCAST = "CTRL";
    M.world.modifiedClicks.FOCUSCAST = "ALT";
    M.world.client = client;
    --- **The one global an addon instance leaves behind.** `ClickCastTable.lua` puts its own table
    --- under this name at file scope, and the next instance would meet it as a foreign holder and
    --- wrap its metatable, one more layer per spec (code review, 2026-09-08).
    _G.ClickCastFrames = nil;
    M.install();
end

--- Runs `fn` with the game's Self Cast Key on `self` and Focus Cast Key on `focus`, and puts back
--- what was there however `fn` ends: a case that fails would otherwise hand every case after it
--- its modifiers, and `resetWorld` comes only between specs.
function M.withCastKeys(self, focus, fn)
    local clicks = M.world.modifiedClicks;
    local savedSelf, savedFocus = clicks.SELFCAST, clicks.FOCUSCAST;
    clicks.SELFCAST, clicks.FOCUSCAST = self, focus;
    local ok, err = pcall(fn);
    clicks.SELFCAST, clicks.FOCUSCAST = savedSelf, savedFocus;
    if (not ok) then
        error(err, 0);
    end
end

--- A GameTooltip as far as DebindUI reaches it: the lines the `GameTooltip_*` stand-ins write into
--- `lines`, and its owner, anchor, minimum width and whether it shows. **Anything else it is asked is
--- a missing method**, so a call outside this surface fails here rather than being absorbed. Like the
--- client's, SetOwner clears the lines and Hide lets the owner go.
function M.newTooltip()
    local tooltip = { lines = {}, minimumWidth = 0, shown = false };
    function tooltip:SetOwner(owner, anchor)
        self.owner, self.anchor, self.lines = owner, anchor, {};
    end
    function tooltip:IsOwned(frame)
        return self.owner ~= nil and self.owner == frame;
    end
    function tooltip:GetOwner()
        return self.owner;
    end
    function tooltip:SetMinimumWidth(width, force)
        self.minimumWidth, self.minimumWidthForced = width, force;
    end
    -- GameTooltip:AddDoubleLine as the colour wrapper below calls it: the text of both sides in one line.
    function tooltip:AddDoubleLine(leftText, rightText, leftR, leftG, leftB, rightR, rightG, rightB, wrap, leftOffset)
        self.lines[#self.lines + 1] = { kind = "double", text = tostring(leftText) .. "\t" .. tostring(rightText), left = leftText,
            right = rightText, leftColor = { leftR, leftG, leftB }, rightColor = { rightR, rightG, rightB }, wrap = wrap, leftOffset = leftOffset };
    end
    function tooltip:Show()
        self.shown = true;
    end
    function tooltip:Hide()
        self.shown, self.owner = false, nil;
    end
    return tooltip;
end

--- Runs `fn` with exactly the modifiers in `held` down (`{ SHIFT = true }`), and puts back what was
--- held however `fn` ends, for the same reason `withCastKeys` does.
function M.withModifiers(held, fn)
    local modifiers = M.world.modifiers;
    local saved = {};
    for mod, down in pairs(modifiers) do
        saved[mod] = down;
        modifiers[mod] = nil;
    end
    for mod, down in pairs(held) do
        modifiers[mod] = down;
    end
    local ok, err = pcall(fn);
    for mod in pairs(modifiers) do
        modifiers[mod] = nil;
    end
    for mod, down in pairs(saved) do
        modifiers[mod] = down;
    end
    if (not ok) then
        error(err, 0);
    end
end

local MASK32 = 4294967296;

local function norm(x)
    x = x % MASK32;
    return x - x % 1;
end

local function band(a, b)
    a, b = norm(a), norm(b);
    local res, bitval = 0, 1;
    while a > 0 and b > 0 do
        if (a % 2 == 1 and b % 2 == 1) then
            res = res + bitval;
        end
        a = (a - a % 2) / 2;
        b = (b - b % 2) / 2;
        bitval = bitval * 2;
    end
    return res;
end

local function bor(a, b)
    a, b = norm(a), norm(b);
    local res, bitval = 0, 1;
    while a > 0 or b > 0 do
        if (a % 2 == 1 or b % 2 == 1) then
            res = res + bitval;
        end
        a = (a - a % 2) / 2;
        b = (b - b % 2) / 2;
        bitval = bitval * 2;
    end
    return res;
end

local function bxor(a, b)
    a, b = norm(a), norm(b);
    local res, bitval = 0, 1;
    while a > 0 or b > 0 do
        if (a % 2 ~= b % 2) then
            res = res + bitval;
        end
        a = (a - a % 2) / 2;
        b = (b - b % 2) / 2;
        bitval = bitval * 2;
    end
    return res;
end

-- WoW의 bit.bnot은 부호 있는 32비트를 돌려주지만, 이 코드베이스에서 bnot은
-- 항상 band의 인자로만 쓰이므로 부호 없는 보수로 동치.
local function bnot(a)
    return MASK32 - 1 - norm(a);
end

local function lshift(a, n)
    return norm(norm(a) * 2 ^ n);
end

local function rshift(a, n)
    local v = norm(a) / 2 ^ n;
    return v - v % 1;
end

--- `Blizzard_SharedXMLBase/TableUtil.lua`의 `CopyTable(settings, shallow)`와 같은 서명이다.
--- **두 번째 인자를 무시하면 안 된다** - 게임에서는 얕은 복사가 되는 자리가 여기서는 깊은
--- 복사가 되어, "원본을 안 건드린다"를 검사하는 테스트가 통과해버린다. 그 테스트는 옛
--- SavedVariables를 지키는 것이 전부라 통과하면 안 될 때 통과하는 것이 제일 나쁘다.
local function copyTable(src, shallow)
    local dest = {};
    for k, v in pairs(src) do
        if (type(v) == "table" and not shallow) then
            dest[k] = copyTable(v);
        else
            dest[k] = v;
        end
    end
    return dest;
end

-- Captured before `install()` swaps `string.format` out, and named so this function does not
-- depend on the WoW aliases it is itself installing.
local rawformat, strfind, strsub, strmatch = string.format, string.find, string.sub, string.match;

--- The client's `format` keeps Lua 4.0's **argument selection** (`%N$`), which 5.0 dropped. A
--- stock interpreter raises `invalid option '%$'` on a string the game formats fine, so this is
--- not a difference that quietly changes an answer: a spec that reaches one of those strings dies
--- on the format call rather than on what it measures. They are in `Debind/` and `!!DebindBench/`,
--- and every locale file carries some.
---
--- **A positional specifier moves the implicit counter.** The client's own documentation
--- (`https://wowpedia.fandom.com/wiki/API_format`) is
---
---     format("%2$d, %1$d, %d", 1, 2) == "2, 1, 2"
---
--- The trailing plain `%d` answers 2, not 1. `UpdateBindings.lua` rests on that reading: the
--- `SetSwitch` line names its first argument and lets the second follow as a plain `%s`.
---
--- **Only `%s`, `%d` and `%q` are covered**, which is every conversion this repo pairs with a
--- positional specifier (85, 18 and 19 of them). Anything else raises. A width or a float
--- formatted by guesswork would be a wrong answer coming out of the harness, and the harness
--- answering wrongly is the one failure this file exists to prevent.
---
--- Strings with no `%N$` in them never enter this path at all; they go to the real
--- `string.format` untouched, so everything else it can do still works.
local function positionalFormat(fmt, ...)
    if (type(fmt) ~= "string" or not strfind(fmt, "%%%d+%$")) then
        return rawformat(fmt, ...);
    end

    local args = { ... };
    local out, ordered, count = {}, {}, 0;
    local nextArg, i = 1, 1;

    while (true) do
        local at = strfind(fmt, "%", i, true);
        if (not at) then
            out[#out + 1] = strsub(fmt, i);
            break;
        end
        out[#out + 1] = strsub(fmt, i, at - 1);

        local pos, conv, after = strmatch(fmt, "^%%(%d+)%$([sdq])()", at);
        if (not pos) then
            conv, after = strmatch(fmt, "^%%([sdq%%])()", at);
        end
        if (not conv) then
            error("wow_shim: " .. strsub(fmt, at, at + 4)
                .. " is outside what the positional format stand-in covers (%s, %d, %q): " .. fmt, 2);
        end

        if (conv == "%") then
            out[#out + 1] = "%%";
        else
            local idx = pos and tonumber(pos) or nextArg;
            nextArg = idx + 1;
            count = count + 1;
            ordered[count] = args[idx];
            out[#out + 1] = "%" .. conv;
        end
        i = after;
    end

    return rawformat(table.concat(out), unpack(ordered, 1, count));
end

--- `secureexecuterange` and `securecallfunction`, which Blizzard's `CallbackRegistryMixin` sends
--- through (`blizzard/CallbackRegistry.lua`). Every rule a listener can trip over is the copy's own
--- but the two these keep:
---
--- **The order is not promised in the game** (`secureexecuterange` walks a hash), so each walk of a
--- table here goes in a different order from its last: a spec that comes to lean on an order fails
--- here before the game shows it. Counted per table, since one count for every walk lets a caller's
--- other walks step it in a fixed rhythm (the registry walks its empty closure table on every send),
--- and a table then comes up in the same order each time. An entry taken out before its turn is
--- skipped, as `next` over the live table skips it.
---
--- **A function that raises is reported and the caller goes on**, which is what `securecallfunction`
--- does with it in the game: measured there on a registry built as `Signals.lua` builds the core's, a
--- send went on past a listener that raised, and the error reached the error handler.
local walksOf = setmetatable({}, { __mode = "k" });

local function secureexecuterange(tbl, func, ...)
    local keys = {};
    for key in pairs(tbl) do
        keys[#keys + 1] = key;
    end
    table.sort(keys, function(lhs, rhs) return tostring(lhs) < tostring(rhs); end);
    -- Rotated by one each walk and turned round every `#keys` walks, so any two entries come in both
    -- orders within four walks in a row.
    local walks = (walksOf[tbl] or 0) + 1;
    walksOf[tbl] = walks;
    local count = #keys;
    if (count > 0 and math.floor(walks / count) % 2 == 1) then
        for i = 1, math.floor(count / 2) do
            keys[i], keys[count + 1 - i] = keys[count + 1 - i], keys[i];
        end
    end
    for i = 1, count do
        local key = keys[(i + walks - 1) % count + 1];
        local value = tbl[key];
        if (value ~= nil) then
            func(key, value, ...);
        end
    end
end

local function pack(...)
    return { n = select("#", ...), ... };
end

local function securecallfunction(fn, ...)
    local results = pack(pcall(fn, ...));
    if (not results[1]) then
        _G.geterrorhandler()(results[2]);
        return;
    end
    return unpack(results, 2, results.n);
end

--- The Blizzard files under `blizzard/`, loaded again at every `install` so each spec gets its own
--- registry and mixins.
local BLIZZARD_COPIES = { "CallbackRegistry.lua", "DataProvider.lua", "GlobalCallbackRegistry.lua", "BindingUtil.lua", "TabSystem.lua" };
local blizzardDir = debug.getinfo(1, "S").source:match("^@(.*[/\\])") .. "blizzard/";

--- **The game's `band`, `bor` and `bxor` take any number of arguments** (LuaBitOp). Taken two at a time,
--- the rest are dropped without a word: `UpdateBindings.lua`'s `LATE` came out without
--- `GAME_BINDINGS` here while the game had it.
local function folded(op)
    return function(a, b, ...)
        local res = op(a, b);
        for i = 1, select("#", ...) do
            res = op(res, (select(i, ...)));
        end
        return res;
    end
end

function M.install()
    _G.bit = { band = folded(band), bor = folded(bor), bxor = folded(bxor), bnot = bnot, lshift = lshift, rshift = rshift };
    _G.Mixin = function(object, ...)
        for i = 1, select("#", ...) do
            for k, v in pairs((select(i, ...))) do
                object[k] = v;
            end
        end
        return object;
    end
    _G.CreateFromMixins = function(...)
        return _G.Mixin({}, ...);
    end
    _G.wipe = function(t)
        for k in pairs(t) do t[k] = nil; end
        return t;
    end
    _G.tinsert = table.insert;
    _G.tremove = table.remove;
    _G.CopyTable = copyTable;
    _G.geterrorhandler = function()
        return function(err)
            M.world.reportedErrors[#M.world.reportedErrors + 1] = tostring(err);
        end;
    end;

    -- Copied verbatim from `Blizzard_SharedXMLBase/TableUtil.lua`. **Returns the stateless
    -- iterator triple, and stops at the first nil rather than at the upper bound** - a stand-in
    -- that differs from the real thing makes the tests lie.
    _G.CreateTableEnumerator = function(tbl, minIndex, maxIndex)
        minIndex = minIndex and (minIndex - 1) or 0;
        maxIndex = maxIndex or math.huge;

        local function Enumerator(t, index)
            index = index + 1;
            if (index <= maxIndex) then
                local value = t[index];
                if (value ~= nil) then
                    return index, value;
                end
            end
        end

        return Enumerator, tbl, minIndex;
    end

    -- What the copies under `blizzard/` call, copied verbatim from the client 12.1.0 (69933) files
    -- named beside each.
    -- Blizzard_SharedXMLBase/TableUtil.lua
    _G.tInvert = function(tbl)
        local inverted = {};
        for k, v in pairs(tbl) do
            inverted[v] = k;
        end
        return inverted;
    end
    _G.tIndexOf = function(tbl, item)
        for i, v in ipairs(tbl) do
            if item == v then
                return i;
            end
        end
    end
    _G.GetOrCreateTableEntry = function(table, key, defaultValue)
        local currentValue = table[key];
        local isNewValue = (currentValue == nil);
        if isNewValue then
            if defaultValue ~= nil then
                currentValue = defaultValue;
            else
                currentValue = {};
            end
            table[key] = currentValue;
        end

        return currentValue, isNewValue;
    end
    -- Blizzard_SharedXMLBase/EnumUtil.lua
    _G.EnumUtil = {
        MakeEnum = function(...)
            return _G.tInvert({...});
        end,
    };
    -- Blizzard_SharedXMLBase/MathUtil.lua
    _G.CreateCounter = function(initialCount, step)
        local count = initialCount or 0;
        step = step or 1;
        local counter = function()
            count = count + step;
            return count;
        end;
        return function()
            return _G.securecallfunction(counter);
        end;
    end
    -- Blizzard_SharedXMLBase/FunctionUtil.lua, but for one line: past five bound arguments the client
    -- reports through `assertsafe` and hands back nil, and this raises.
    local passThroughClosureGenerators = {
        function(f) return function(...) return f(...); end; end,
        function(f, a) return function(...) return f(a, ...); end; end,
        function(f, a, b) return function(...) return f(a, b, ...); end; end,
        function(f, a, b, c) return function(...) return f(a, b, c, ...); end; end,
        function(f, a, b, c, d) return function(...) return f(a, b, c, d, ...); end; end,
        function(f, a, b, c, d, e) return function(...) return f(a, b, c, d, e, ...); end; end,
    };
    _G.GenerateClosure = function(f, ...)
        local generator = passThroughClosureGenerators[select("#", ...) + 1];
        if (not generator) then
            error("Closure generation does not support more than "
                .. (#passThroughClosureGenerators - 1) .. " parameters", 2);
        end
        return generator(f, ...);
    end

    _G.format = positionalFormat;
    -- **The method form has to take the same path.** The client's own strings arrive as globals
    -- and are formatted with `SOME_GLOBAL:format(...)`, and a localized one carries `%N$` where
    -- the English one does not. In the game the C function itself is the one that knows about
    -- argument selection, so patching only the `format` global would leave those call sites on
    -- stock Lua.
    string.format = positionalFormat;
    _G.strmatch = string.match;
    _G.strsub = string.sub;
    _G.strfind = string.find;
    _G.strlower = string.lower;
    _G.strupper = string.upper;
    _G.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")); end
    -- The letters of a UTF-8 string: every byte that does not continue a letter starts one.
    _G.strlenutf8 = function(s) return (select(2, s:gsub("[^\128-\191]", ""))); end
    -- WoW's strsplit: **each character** of the first argument is a delimiter, and empty fields
    -- stay. `pieces` caps how many come back, the last one holding the rest unsplit, which is how
    -- `_onclick` keeps a mode apart from a name (`Switches.lua`).
    _G.strsplit = function(delims, s, pieces)
        local out, cur = {}, {};
        for i = 1, #s do
            local c = s:sub(i, i);
            if (delims:find(c, 1, true) and not (pieces and #out + 1 >= pieces)) then
                out[#out + 1] = table.concat(cur);
                cur = {};
            else
                cur[#cur + 1] = c;
            end
        end
        out[#out + 1] = table.concat(cur);
        return unpack(out, 1, #out);
    end
    _G.securecall = function(fn, ...) return fn(...); end
    _G.securecallfunction = securecallfunction;
    _G.secureexecuterange = secureexecuterange;
    _G.floor = math.floor;
    _G.abs = math.abs;
    _G.max = math.max;
    _G.min = math.min;
    _G.sort = table.sort;

    _G.MAX_PARTY_MEMBERS = 4;
    _G.MAX_RAID_MEMBERS = 40;
    _G.MAX_ARENA_ENEMIES = 5;

    _G.GetTime = function() return 0; end
    _G.debugprofilestop = function() return 0; end
    _G.GetLocale = function() return "enUS"; end
    _G.UnitClass = function() return "Druid", "DRUID", 11; end
    --- **The units that exist, and which of them are the same unit.** `M.world.units` is
    --- `[token] = { id = , raidIndex = , inParty = }`, and `id` is the identity two tokens share
    --- when `UnitIsUnit` says they are one unit -- which is the whole of what resolving a custom
    --- target rests on. It starts empty, which is a client where nothing exists.
    --- The macro store, answering out of the world like everything else here.
    ---
    --- **It starts empty, which is a character with no macros**, and that is a real answer rather
    --- than an absent function: `MacroTextEntryOf` and `GetBindingIssue` both ask, and a nil
    --- global made them raise in whichever spec had not been handed someone else's stub. Three
    --- specs stand up richer stores of their own over this one (`export`, `import`, `issue`).
    --- **Macros are by name here, and the list is by index.** `GetNumMacros` and `GetMacroInfo(index)`
    --- read the same store: the account's macros first (the character's carry `character = true`), each
    --- in the order of its `slot` and then its name, the character's from the index after the account's
    --- 120 slots (`Constants.MacroConsts`).
    local ACCOUNT_MACRO_SLOTS = 120;
    local function MacroNames(isCharacter)
        local names = {};
        for key, macro in pairs(M.world.macros) do
            if (type(key) == "string" and (macro.character == true) == isCharacter) then
                names[#names + 1] = key;
            end
        end
        table.sort(names, function(a, b)
            local slotA, slotB = M.world.macros[a].slot or 0, M.world.macros[b].slot or 0;
            if (slotA ~= slotB) then return slotA < slotB; end
            return a < b;
        end);
        return names;
    end
    _G.GetNumMacros = function()
        return #MacroNames(false), #MacroNames(true);
    end
    _G.GetMacroInfo = function(nameOrIndex)
        if (type(nameOrIndex) == "number") then
            local names = nameOrIndex > ACCOUNT_MACRO_SLOTS and MacroNames(true) or MacroNames(false);
            nameOrIndex = names[nameOrIndex > ACCOUNT_MACRO_SLOTS and nameOrIndex - ACCOUNT_MACRO_SLOTS or nameOrIndex];
        end
        local macro = M.world.macros[nameOrIndex];
        if (not macro) then return nil; end
        return macro.name or nameOrIndex, macro.icon, macro.body;
    end
    --- The cursor, answering out of `world.cursor`. `ClearCursor` empties it, as the client's does.
    _G.GetCursorInfo = function()
        local held = M.world.cursor;
        return held[1], held[2], held[3], held[4];
    end
    _G.ClearCursor = function()
        for k in pairs(M.world.cursor) do M.world.cursor[k] = nil; end
    end
    _G.GetMacroIndexByName = function(name)
        return M.world.macros[name] and 1 or 0;
    end
    --- Making and deleting one, so the store can move under a profile that names a macro.
    ---
    --- **Neither sends the event.** In the client `UPDATE_MACROS` follows, and what the addon has to
    --- get right is that it listens -- so a stand-in that fired it here would be answering the very
    --- question (`Events.lua`, `UPDATE_MACROS`). A spec sends it with `frames.fireEvent`.
    _G.CreateMacro = function(name, icon, body)
        M.world.macros[name] = { name = name, icon = icon, body = body };
        return 1;
    end
    _G.DeleteMacro = function(nameOrIndex)
        M.world.macros[nameOrIndex] = nil;
    end

    _G.UnitExists = function(token) return M.world.units[token] ~= nil; end
    _G.UnitIsUnit = function(a, b)
        local left, right = M.world.units[a], M.world.units[b];
        return left ~= nil and right ~= nil and left.id == right.id;
    end
    _G.UnitInRaid = function(token)
        local unit = M.world.units[token];
        return unit and unit.raidIndex;
    end
    _G.UnitInParty = function(token)
        local unit = M.world.units[token];
        return (unit and unit.inParty) and true or false;
    end
    --- **소환수까지 참인 쪽이라 위 둘보다 넓다** (`macro-conditionals.md` 3.1절). 제한 환경이
    --- 가진 것이 이쪽이고, 유닛 소속 축이 두 경로에서 부르는 것도 이쪽이다.
    ---
    --- 두 값이 겹치는 것을 세계가 그대로 들고 있어야 한다. 공대에서 같은 소그룹인 유닛은
    --- **둘 다 참**이다(2026-09-07 인게임 확인). 스텁이 하나를 거짓으로 만들면 그 칸을
    --- 가르는 스펙이 무엇을 넣어도 통과한다.
    _G.UnitPlayerOrPetInParty = function(token)
        local unit = M.world.units[token];
        return (unit and unit.inParty) and true or false;
    end
    _G.UnitPlayerOrPetInRaid = function(token)
        local unit = M.world.units[token];
        return (unit and unit.inRaid) and true or false;
    end

    --- The world the non-secure side asks about while it rebuilds. Every one of these is a value
    --- returning query, the cheap side to mock (§4 of
    --- `going-headless-outside-the-ui.md`), and the answers come out of `M.world` so a
    --- spec can put the client in a state rather than swapping the function out.
    _G.InCombatLockdown = function() return M.world.inCombat and true or false; end
    --- Read only into what DEBUG adds to an error of the window's store (`Store.lua`), and the
    --- shell has no stack to give.
    _G.debugstack = function() return ""; end
    --- **Life and reaction are answered here and nowhere else.** The restricted environment gets
    --- the same four functions (`RestrictedEnvironment.lua`), so a unit that is dead to the poll
    --- cannot be alive to the press -- which is the one disagreement the two sides could have that
    --- nothing below them would notice.
    _G.UnitIsDead = function(token)
        local unit = M.world.units[token];
        return (unit and unit.dead) and true or false;
    end
    _G.UnitIsGhost = function(token)
        local unit = M.world.units[token];
        return (unit and unit.ghost) and true or false;
    end
    _G.UnitIsPlayer = function(token)
        local unit = M.world.units[token];
        return (unit and unit.isPlayer) and true or false;
    end
    _G.PlayerCanAssist = function(token)
        local unit = M.world.units[token];
        return (unit and unit.reaction == "help") and true or false;
    end
    _G.PlayerCanAttack = function(token)
        local unit = M.world.units[token];
        return (unit and unit.reaction == "harm") and true or false;
    end

    _G.GetShapeshiftForm = function() return 0; end
    _G.GetBonusBarOffset = function() return 0; end
    _G.IsStealthed = function() return false; end
    _G.IsMounted = function() return false; end
    --- **The group is `M.world.group`**: nil alone, `"party"` or `"raid"`. Its members are the
    --- `partyN` / `raidN` entries of `M.world.units`, so a spec stands a group up by putting both
    --- down. A raid member's `rosterName` is what `GetRaidRosterInfo` answers for it, and in a raid
    --- the `partyN` entries are the reader's subgroup, as the client has them.
    ---
    --- **Counting the `raidN` entries is the highest index**, because the client numbers a raid
    --- from 1 with no gaps: a member leaving moves everyone above them down one.
    local function CountUnits(prefix, limit)
        local n = 0;
        for i = 1, limit do
            if (M.world.units[prefix .. i]) then
                n = n + 1;
            end
        end
        return n;
    end
    _G.IsInGroup = function() return M.world.group ~= nil; end
    _G.IsInRaid = function() return M.world.group == "raid"; end
    _G.GetNumSubgroupMembers = function()
        return M.world.group and CountUnits("party", 4) or 0;
    end
    _G.GetNumGroupMembers = function()
        if (M.world.group == "raid") then
            return CountUnits("raid", 40);
        elseif (M.world.group == "party") then
            return CountUnits("party", 4) + 1;
        end
        return 0;
    end
    _G.GetRaidRosterInfo = function(index)
        local unit = M.world.group == "raid" and M.world.units["raid" .. index];
        return unit and unit.rosterName or nil;
    end
    --- **The insecure side's copy, and it answers only `[known:]`.** That is the one conditional
    --- a rebuild hands this global (`KeyRecords.lua` settles a fixed `known` here); the
    --- restricted environment has its own reader with the whole grammar (`tests/restricted.lua`).
    --- Everything else keeps answering the empty string, which is a match.
    ---
    --- **A spec that stood an interpreter up can hand this its reader** (`M.world.conditionals`,
    --- `Interp:parse`), so that what the insecure side reads of the world is what the restricted
    --- side reads of it. The beat's watcher needs that: it asks out here what the beat asks in there.
    _G.SecureCmdOptionParse = function(expr)
        if (M.world.conditionals) then
            return M.world.conditionals(expr);
        end
        local argument = expr and expr:match("^%[known:(.+)%]$");
        if (argument) then
            local spellID = tonumber(argument);
            if (not spellID) then
                -- **A name answers for whichever id carries it.** The client reads the argument as
                -- a name when it is not a number, and a condition stores one
                -- (`making-known-a-spell-name.md`). Two ids sharing a name is the case
                -- this has to get right, and one of them being known is enough.
                for id, spell in pairs(M.world.spells) do
                    if (spell.name == argument and M.world.knownSpells[id]) then
                        return "";
                    end
                end
                return nil;
            end
            return M.world.knownSpells[spellID] and "" or nil;
        end
        return "";
    end

    --- The game's own binding table, which the addon reads and never writes: `BindingContexts.lua`
    --- walks the whole table to find the keys an open editor has claimed, and the restricted side
    --- asks what each `ACTIONBUTTON` sits on. `M.world.bindings` is a list of
    --- `{ action = , context = , keys = { ... } }` and starts empty, which is a client with
    --- nothing bound rather than a client that refuses to answer.
    _G.GetNumBindings = function() return #M.world.bindings; end
    _G.GetBinding = function(index)
        local entry = M.world.bindings[index];
        if (not entry) then return; end
        return entry.action, entry.category,
            unpack(entry.keys or {}, 1, #(entry.keys or {}));
    end
    _G.GetBindingKey = function(action)
        for i = 1, #M.world.bindings do
            local entry = M.world.bindings[i];
            if (entry.action == action) then
                return unpack(entry.keys or {}, 1, #(entry.keys or {}));
            end
        end
    end
    _G.GetBindingText = function(key) return key; end
    _G.GetModifiedClick = function(action) return M.world.modifiedClicks[action] or "NONE"; end
    _G.SetModifiedClick = function(action, key) M.world.modifiedClicks[action] = key; end
    --- **`checkOverride` is the whole of what this addon asks about.** Debind never touches the
    --- saved binding set; everything it does is an override on the driver, so a reader that
    --- ignored the second argument could only ever answer for the client's own bindings and the
    --- addon's own work was invisible to it (`wow_frames.lua`, `overrides`).
    ---
    --- An override wins outright where there is one, which is what the flag means: the client
    --- looks past the saved set while the key is held.
    _G.GetBindingAction = function(key, checkOverride)
        if (checkOverride) then
            local action = frames.overrideAction(key);
            if (action) then return action; end
        end
        for i = 1, #M.world.bindings do
            local entry = M.world.bindings[i];
            for _, bound in ipairs(entry.keys or {}) do
                if (bound == key) then return entry.action; end
            end
        end
        return "";
    end

    --- **12.0's binding contexts, and the shim answers "this client has none".** `Enum` carries
    --- the table so a value can be named, and `IsBindingContextActive` answers from
    --- `M.world.activeBindingContexts`, which is empty until a spec opens one. With none active,
    --- `BindingContexts.lua` yields nothing -- the state every client is in outside the housing
    --- editor.
    _G.Enum = {
        BindingContext = { None = 0, Housing = 1, HousingDecor = 2 },
        SpellBookSpellBank = { Player = 0, Pet = 1 },
        SpellBookItemType = { Spell = 1, Flyout = 2, PetAction = 3, FutureSpell = 4 },
        SpellBookSkillLineIndex = { Class = 2, General = 1 },
        ItemQuality = { Artifact = 6 },
    };
    _G.C_KeyBindings = {
        GetBindingContextForAction = function(action)
            return M.world.bindingContexts[action];
        end,
        IsBindingContextActive = function(context)
            return M.world.activeBindingContexts[context] and true or false;
        end,
    };
    -- The page numbers the probe read on retail (§4-5 of `dropping-the-game-fallback.md`),
    -- and a client whose slots hold nothing.
    _G.C_ActionBar = {
        GetExtraBarIndex = function() return 19; end,
        GetActionBarPage = function() return 1; end,
    };
    -- A character with no stances and no pet.
    _G.GetShapeshiftFormInfo = function() return nil; end
    -- The world markers' names, which `NameAndIconForAction` reads by number. Icon and colour are the
    -- client's and stay: a converted marker takes the name as it is (`MacroTextEntryOf`).
    _G.WORLD_MARKER1 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_6:14:14|t |cff0070ddBlue|r World Marker";
    _G.WORLD_MARKER2 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_4:14:14|t |cff1eff00Green|r World Marker";
    _G.WORLD_MARKER3 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14|t |cffa335eePurple|r World Marker";
    _G.WORLD_MARKER4 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:14:14|t |cffff2020Red|r World Marker";
    _G.WORLD_MARKER5 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14:14|t |cffffff00Yellow|r World Marker";
    _G.WORLD_MARKER6 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_2:14:14|t |cffff7f3fOrange|r World Marker";
    _G.WORLD_MARKER7 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_5:14:14|t |cffaaaaddSilver|r World Marker";
    _G.WORLD_MARKER8 = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:14:14|t |cffffffffWhite|r World Marker";

    -- What Profile.lua and Legacy.lua (the pre-rename SavedVariables import) need in order to
    -- load and run. The values are not arbitrary, they are **what the tests expect**: migration_spec
    -- uses `UnitGUID` as a key, and `GetClassInfo` mirrors how the import builds class names.
    _G.UnitGUID = function() return "Player-1-TESTGUID"; end
    _G.UnitLevel = function() return 80; end
    --- A unit in `M.world.units` that carries a `name` answers with it and its `second`.
    --- A token that names no unit answers nil, as the client does; `player` exists whether or not
    --- a spec put it in the world.
    _G.UnitName = function(token)
        local unit = M.world.units[token];
        if (unit and unit.name) then
            return unit.name, unit.second;
        end
        if (unit or token == "player") then
            return "Tester";
        end
        return nil;
    end
    --- What `UnitName` answers for a unit whose name the client has not loaded yet.
    _G.UNKNOWNOBJECT = "Unknown";
    _G.UnitRace = function() return "Human", "Human", 1; end
    _G.UnitSex = function() return 2; end
    _G.UnitFactionGroup = function() return "Alliance"; end
    _G.GetNormalizedRealmName = function() return "TestRealm"; end
    -- **Not the normalized one.** An entry made from a profile keeps the realm to say whose it is,
    -- and that is read by a person rather than matched against anything, so it is the name with its
    -- spaces in (`CreateEntry`).
    _G.GetRealmName = function() return "Test Realm"; end
    _G.time = function() return 1770000000; end
    -- The client's `date` is the C library's, as `os.date` is. What it prints depends on the time
    -- zone, so a spec compares against `date` itself rather than a written-out time.
    _G.date = os.date;

    --- The specializations of the classes below, by class id, as the client hands them out:
    --- the named ones at 1.. and the nameless initial one at `INITIAL_SPEC_INDEX`, whatever the
    --- count of the named ones is. **The gap is the point.** A class with fewer than four named
    --- specializations still has its initial one at 5 and nothing at the indices in between, so
    --- anything that walks a class by counting would come out wrong here and only here.
    ---
    --- The druid's four are in the client's order, so index 1 is Balance and 4 is Restoration.
    --- `SpecSpells.lua` keys its tables by those ids.
    local INITIAL_SPEC_INDEX = 5;
    local SPECS_BY_CLASS = {
        [1]  = { named = { { 71, "Arms" }, { 72, "Fury" }, { 73, "Protection" } }, initial = 1446 },
        [2]  = { named = { { 65, "Holy" }, { 66, "Protection" }, { 70, "Retribution" } }, initial = 1451 },
        [8]  = { named = { { 62, "Arcane" }, { 63, "Fire" }, { 64, "Frost" } }, initial = 1449 },
        [11] = { named = { { 102, "Balance" }, { 103, "Feral" }, { 104, "Guardian" },
                           { 105, "Restoration" } }, initial = 1447 },
    };

    --- **Camelot: nine classes, one specialization each, and no initial one** (probe, 69977).
    local camelot = M.world.client == "camelot";
    if (camelot) then
        SPECS_BY_CLASS = {
            [1] = { named = { { 1491, "Warrior" } } },
            [2] = { named = { { 1486, "Paladin" } } },
            [3] = { named = { { 1485, "Hunter" } } },
            [4] = { named = { { 1488, "Rogue" } } },
            [5] = { named = { { 1487, "Priest" } } },
            [7] = { named = { { 1489, "Shaman" } } },
            [8] = { named = { { 1482, "Mage" } } },
            [9] = { named = { { 1490, "Warlock" } } },
            [11] = { named = { { 1484, "Druid" } } },
        };
        --- **Camelot's second return is the surname, not a realm**: its own `NameUtil.lua` joins the
        --- two. A tab tooltip on 70009 got "Smelly", "Pitt" and took the surname for its colour.
        _G.UnitName = function(token)
            local unit = M.world.units[token];
            if (unit and unit.name) then
                return unit.name, unit.second;
            end
            if (unit or token == "player") then
                return "Tester", "Surname";
            end
            return nil;
        end
        --- **Not the client's value**, which the interface export does not carry. Kept apart from
        --- `FULL_PLAYER_NAME`'s dash so a name joined through the realm format shows.
        _G.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = "~" } };
    end

    --- One class's specialization at one index, as the two calls below both answer it.
    local function SpecOfClass(classID, index)
        local specs = SPECS_BY_CLASS[classID];
        if (not specs) then
            return nil;
        end
        if (index == INITIAL_SPEC_INDEX) then
            return specs.initial;
        end
        local spec = specs.named[index];
        if (not spec) then
            return nil;
        end
        return spec[1], spec[2];
    end

    _G.C_SpecializationInfo = {
        --- **The named ones only.** The initial specialization sits past this count, which is what
        --- `IsInitialSpec` means by an index greater than the number of specializations.
        --- **`classID` is not nilable** (`SpecializationInfoDocumentation.lua`), and the client
        --- rejects a nil one with an error, as here.
        GetNumSpecializationsForClassID = function(classID)
            if (type(classID) ~= "number") then
                error("GetNumSpecializationsForClassID: bad argument #1, number expected", 2);
            end
            local specs = SPECS_BY_CLASS[classID];
            return specs and #specs.named or 0;
        end,
        GetSpecialization = function() return M.world.specIndex or 1; end,
        --- This character's class, which the shim plays as a druid. The icon is the fourth value, as
        --- the client returns it, from `world.specIcons`.
        GetSpecializationInfo = function(index)
            local id, name = SpecOfClass(11, index);
            return id, name, nil, M.world.specIcons[index];
        end,
    };

    --- A global rather than one of `C_SpecializationInfo`'s, the way the client has it.
    _G.GetSpecializationInfoForClassID = SpecOfClass;

    --- The playable classes, as the client lists them. **`GetClassInfo` is asked two ways**: by a
    --- position up to `GetNumClasses()`, as Blizzard's class menu did through 12.1.5, and by an id out
    --- of `GetAllClassIDs()`, as it does from 12.1.7. On retail the two are one number, since its ids
    --- run 1 to 13 without a hole. Only four classes stand here, so the two part and the table
    --- answers both; no position here is another class's id.
    local PLAYABLE_CLASSES = {
        { "Warrior", "WARRIOR", 1 },
        { "Paladin", "PALADIN", 2 },
        { "Mage", "MAGE", 8 },
        { "Druid", "DRUID", 11 },
    };
    local numClasses = #PLAYABLE_CLASSES;
    local allClassIDs = {};
    for index = 1, numClasses do
        allClassIDs[index] = PLAYABLE_CLASSES[index][3];
    end
    for index = 1, numClasses do
        PLAYABLE_CLASSES[allClassIDs[index]] = PLAYABLE_CLASSES[index];
    end
    --- **Camelot answers by class id with holes, and counts only the classes that are there**: 9,
    --- while index 6 and 10 are empty and Druid is at 11 (probe, 69977).
    if (camelot) then
        PLAYABLE_CLASSES = {
            [1] = { "Warrior", "WARRIOR", 1 }, [2] = { "Paladin", "PALADIN", 2 },
            [3] = { "Hunter", "HUNTER", 3 }, [4] = { "Rogue", "ROGUE", 4 },
            [5] = { "Priest", "PRIEST", 5 }, [7] = { "Shaman", "SHAMAN", 7 },
            [8] = { "Mage", "MAGE", 8 }, [9] = { "Warlock", "WARLOCK", 9 },
            [11] = { "Druid", "DRUID", 11 },
        };
        numClasses = 9;
        allClassIDs = { 1, 2, 3, 4, 5, 7, 8, 9, 11 };
    end
    --- On retail since 12.1.7, where 12.1.5 had it on no client but camelot.
    _G.C_SpecializationInfo.GetAllClassIDs = function() return { unpack(allClassIDs) }; end
    _G.GetNumClasses = function() return numClasses; end
    _G.GetClassInfo = function(index)
        local class = PLAYABLE_CLASSES[index];
        if (not class) then
            return nil;
        end
        return class[1], class[2], class[3];
    end

    --- The spellbook as `FindSpellBookSlotBySpellID` sees it: a set of ids, and a slot for any id
    --- in it. **One stub for both sides** -- the restricted environment gets this global handed to
    --- it (`ENV.FindSpellBookSlotBySpellID`) and the insecure side calls the same name
    --- (`Spells.SettleKnown`), so a spec that stands an id in the book gets one answer everywhere.
    _G.FindSpellBookSlotBySpellID = function(spellID)
        return M.world.spellbook[spellID] and 1 or nil;
    end

    --- That same set as an ordered list, which is what a slot number indexes: line by line, in id
    --- order within one.
    local function BookSlots()
        local ids = {};
        for spellID in pairs(M.world.spellbook) do
            ids[#ids + 1] = spellID;
        end
        local lines = M.world.bookLines;
        table.sort(ids, function(a, b)
            local aLine, bLine = lines[a] or 1, lines[b] or 1;
            if (aLine ~= bLine) then
                return aLine < bLine;
            end
            return a < b;
        end);
        return ids;
    end

    --- The first line's items: its spells, then each of `bookFlyouts` as `{ flyoutID = id }`, the
    --- shape a flyout's slot has everywhere in the book.
    local function BookItems()
        local items = BookSlots();
        for _, flyoutID in ipairs(M.world.bookFlyouts) do
            items[#items + 1] = { flyoutID = flyoutID };
        end
        return items;
    end

    --- The book's slots and, past them, each profession's, which is where the client keeps those:
    --- outside every skill line, reached through `GetProfessionInfo`'s offset.
    local function AllSlots()
        local ids = BookItems();
        for _, profession in ipairs(M.world.professions) do
            for _, spellID in ipairs(profession.spells) do
                ids[#ids + 1] = spellID;
            end
        end
        return ids;
    end

    _G.GetProfessions = function()
        local indices = {};
        for i = 1, #M.world.professions do
            indices[i] = i;
        end
        return unpack(indices);
    end
    _G.GetProfessionInfo = function(index)
        local profession = M.world.professions[index];
        if (not profession) then return nil; end
        local offset = #BookItems();
        for i = 1, index - 1 do
            offset = offset + #M.world.professions[i].spells;
        end
        return profession.name, 136243, 1, 75, #profession.spells, offset, profession.skillLine or 0;
    end

    --- The talent tree, flat. `M.world.traits` is `{ configID =, treeIDs =, trees =, nodes =,
    --- entries =, definitions = }`; empty is a character with no configuration, which is what
    --- every spec that does not care about talents gets.
    _G.C_ClassTalents = {
        GetActiveConfigID = function() return M.world.traits.configID; end,
        --- The hero trees this specialization is offered, **in the order the talent window lays
        --- them out** -- which is what the condition menu's two hero rows follow. Nothing means a
        --- specialization that has none.
        GetHeroTalentSpecsForClassSpec = function()
            return M.world.traits.heroSpecs;
        end,
    };
    _G.C_Traits = {
        GetConfigInfo = function(configID)
            if (configID ~= M.world.traits.configID) then return nil; end
            return { treeIDs = M.world.traits.treeIDs };
        end,
        GetTreeNodes = function(treeID) return (M.world.traits.trees or {})[treeID]; end,
        GetNodeInfo = function(_, nodeID) return (M.world.traits.nodes or {})[nodeID]; end,
        GetEntryInfo = function(_, entryID) return (M.world.traits.entries or {})[entryID]; end,
        GetDefinitionInfo = function(definitionID)
            return (M.world.traits.definitions or {})[definitionID];
        end,
        --- The three the talent condition's **menu** reads (`Talents.lua`): the tree's
        --- currencies tell the class panel from the specialization one, a node's cost says which
        --- of them it belongs to, and a subtree is a hero tree. Empty is a world that says every
        --- node is the specialization's, which is what a spec that does not care about the split
        --- gets.
        GetTreeCurrencyInfo = function() return M.world.traits.currencies or {}; end,
        GetNodeCost = function(_, nodeID) return (M.world.traits.costs or {})[nodeID]; end,
        GetSubTreeInfo = function(_, subTreeID)
            return (M.world.traits.subTrees or {})[subTreeID];
        end,
        --- On retail too since 12.1.7. **What it answers there is not measured**, and Blizzard's
        --- retail talent frame never asks it, so the answer is one that shows on the spot in a
        --- list built from it.
        GetGroupDisplayInfoByTreeID = function()
            return M.world.traits.groups
                or (not camelot and { { groupID = 0, displayName = "UNMEASURED ON RETAIL", orderIndex = 0 } })
                or {};
        end,
    };
    _G.C_SpecializationInfo.GetPvpTalentSlotInfo = function(slot)
        return M.world.pvpTalentSlots[slot];
    end
    _G.C_SpecializationInfo.GetPvpTalentInfo = function(talentID)
        return M.world.pvpTalents[talentID];
    end

    -- `MAGE` is here because the sharing specs need **a class that is not ours**: a string from one
    -- keeps its own class and spec on the way in, and the import refuses a class name no client
    -- has (`ImportAddress`). Without it those cases would measure the refusal instead.
    --- **The name rides with the token**, the way the client hands them over together: it is where
    --- `Constants.CLASS_NAMES` comes from, and a screen naming a class reads that.
    local CLASS_FILES = {
        [1] = { "WARRIOR", "Warrior" },
        [2] = { "PALADIN", "Paladin" },
        [8] = { "MAGE", "Mage" },
        [11] = { "DRUID", "Druid" },
    };
    if (camelot) then
        CLASS_FILES = {};
        for id, class in pairs(PLAYABLE_CLASSES) do
            CLASS_FILES[id] = { class[2], class[1] };
        end
    end
    _G.C_CreatureInfo = {
        GetClassInfo = function(classId)
            local class = CLASS_FILES[classId];
            if (not class) then
                return nil;
            end
            return { classFile = class[1], className = class[2], classID = classId };
        end,
    };

    -- Loading the dummy addon. Succeeds by default; `migration_spec` swaps this out when it
    -- exercises the disabled path.
    --- **The one CVar the addon reads for itself.** `ApplyOptions` folds the click edge option's
    --- third answer -- the reader leaving it to the game -- onto this, and the restricted side
    --- cannot ask for it. Off by default, which is the client's default and the release edge.
    --- **The header globals, as things to hook rather than things that work.** The addon hooks
    --- these to find a group header's children, and `hooksecurefunc` needs something standing
    --- there to wrap. What they do is Blizzard's and out of reach headless; a spec drives the
    --- hook by calling one, which is what the game does on every roster change.
    _G.SecureGroupHeader_OnLoad = function() end
    _G.SecureGroupHeader_Update = function() end
    _G.SecureGroupPetHeader_OnLoad = function() end
    _G.SecureGroupPetHeader_Update = function() end

    _G.GetNumBossTokens = function() return 5; end
    _G.GetCVarBool = function(name)
        return M.world.cvars[name] and true or false;
    end


    _G.C_AddOns = {
        LoadAddOn = function() return true; end,
        IsAddOnLoaded = function() return false; end,
        --- **Nothing installed, which is what a headless run has.** `CollectOUFFrames` walks this
        --- list asking every addon for its `X-oUF` global, so a spec that wants the walk to find
        --- something puts an addon here itself.
        GetNumAddOns = function() return 0; end,
        --- **`nil` is the answer a working tree gives.** The packager stamps `## Version:` from the
        --- tag, so a checkout has the literal `@project-version@` there or nothing at all, and
        --- `GetVersionLabel` is written around exactly that -- it falls back when the metadata has
        --- an `@` in it or is missing. Answering with a made-up version would take that branch out
        --- of reach of every spec.
        GetAddOnMetadata = function() return nil; end,
        --- **Nothing installed**, the same answer `GetNumAddOns` gives. A spec that wants a pack
        --- row drawn stands its addon up here itself. The client answers this one for an addon
        --- that is installed and turned off, which is what the pack rows are drawn from.
        GetAddOnInfo = function() return nil; end,
        --- **Switched on unless a spec says otherwise** (`M.world.addOnStates[name]`, an `Enum.AddOnEnableState`):
        --- the specs load every addon by its TOC, so the ones that are here are the ones that are on.
        GetAddOnEnableState = function(name, _character)
            local state = M.world.addOnStates[name];
            if (state == nil) then
                return 2;
            end
            return state;
        end,
    };
    _G.Enum = _G.Enum or {};
    _G.Enum.AddOnEnableState = { None = 0, Some = 1, All = 2 };

    -- What `MacroText.lua` reaches at file scope. It has nothing to do with the macro text parser,
    -- but the file does not load without it.
    --
    -- **They answer out of `M.world`, and it starts empty.** Every one of these is a query
    -- returning a value, which is the cheap side to mock (§4 of
    -- `going-headless-outside-the-ui.md`), but nothing here invents an answer for an id
    -- the spec did not put there: a made-up spell name reads exactly like a real one, and the
    -- caller's other branch -- binding by id because the name did not resolve -- is a path a spec
    -- has to be able to reach on purpose.
    --- `M.world.mounts[id] = { name, spellID, icon, favorite, hidden, collected }`; a mount is collected
    --- unless it says `collected = false`. The values after the spell are `GetMountInfoByID`'s own order
    --- (`Blizzard_MountCollection`): icon, isActive, isUsable, sourceType, isFavorite, isFactionSpecific,
    --- faction, shouldHideOnChar, isCollected, mountID.
    _G.C_MountJournal = {
        GetMountInfoByID = function(mountID)
            local mount = M.world.mounts[mountID];
            if (not mount) then return; end
            return mount.name, mount.spellID, mount.icon, false, true, 0, mount.favorite == true, false, nil,
                mount.hidden == true, mount.collected ~= false, mountID;
        end,
        GetMountIDs = function()
            local ids = {};
            for mountID in pairs(M.world.mounts) do
                ids[#ids + 1] = mountID;
            end
            table.sort(ids);
            return ids;
        end,
    };

    --- The Toy Box, through its own filter: `M.world.toys` is a list of `{ itemID, name, icon, favorite,
    --- owned }` in the order the box indexes them, and `filteredOut` is how many of the front it has
    --- filtered away. An item is owned unless it says `owned = false`.
    local function ToyFor(itemID)
        for _, toy in ipairs(M.world.toys) do
            if (toy.itemID == itemID) then
                return toy;
            end
        end
    end
    _G.C_ToyBox = {
        GetNumFilteredToys = function() return #M.world.toys; end,
        GetToyFromIndex = function(index)
            local toy = M.world.toys[index];
            return toy and toy.itemID or -1;
        end,
        GetToyInfo = function(itemID)
            local toy = ToyFor(itemID);
            if (not toy) then return; end
            return itemID, toy.name, toy.icon, toy.favorite == true, false;
        end,
        GetIsFavorite = function(itemID)
            local toy = ToyFor(itemID);
            return toy ~= nil and toy.favorite == true;
        end,
    };
    _G.PlayerHasToy = function(itemID)
        local toy = ToyFor(itemID);
        return toy ~= nil and toy.owned ~= false;
    end;

    --- The bags: `M.world.bags[bagIndex] = { itemID or false, ... }`, one entry per slot (false is an empty
    --- one). Bag indexes are `Enum.BagIndex`'s.
    _G.Enum = _G.Enum or {};
    _G.Enum.BagIndex = { Backpack = 0, Bag_1 = 1, Bag_2 = 2, Bag_3 = 3, Bag_4 = 4, ReagentBag = 5 };
    _G.C_Container = {
        GetContainerNumSlots = function(bag)
            local slots = M.world.bags[bag];
            return slots and #slots or 0;
        end,
        GetContainerItemID = function(bag, slot)
            local slots = M.world.bags[bag];
            return slots and slots[slot] or nil;
        end,
    };

    --- Strings and tables the client defines that the catalog reads (enUS, `globalstrings` and
    --- `Blizzard_CompactRaidFrameManager.lua`).
    --- The client's macro slot counts (`Constants.MacroConsts`, which Blizzard_MacroUI reads).
    _G.Constants = _G.Constants or {};
    _G.Constants.MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 };
    _G.TOY_BOX = "Toy Box";
    _G.HOUSING_CHEST_SORT_TYPE_ALPHABETICAL = "Alphabetical";
    _G.HOUSING_CHEST_SORT_TYPE_DATE_ADDED = "Date Added";
    _G.VIEW = "View";
    _G.OTHER = "Other";
    _G.TRADE_SKILLS = "Professions";
    _G.TALENT = "Talent";
    _G.SPELLBOOK_AVAILABLE_AT = "Level %d";
    _G.BINDING_HEADER_MOVEMENT = "Movement Keys";
    _G.BINDING_HEADER_INTERFACE = "Interface Panel";
    _G.BINDING_HEADER_CHAT = "Chat";
    _G.BINDING_HEADER_TARGETING = "Targeting";
    _G.BINDING_HEADER_RAID_TARGET = "Target Markers";
    _G.BINDING_HEADER_VEHICLE = "Vehicle Controls";
    _G.BINDING_HEADER_CAMERA = "Camera";
    _G.BINDING_HEADER_MISC = "Miscellaneous";
    _G.BINDING_HEADER_OTHER = "Other";
    _G.NUM_WORLD_RAID_MARKERS = 8;
    _G.WORLD_RAID_MARKER_ORDER = { 8, 4, 1, 7, 2, 3, 6, 5 };

    --- 착용 칸. `EquipSlotFacts`가 이 셋을 같이 읽는다 - 칸 번호 범위, 칸마다의 프레임 이름,
    --- 그리고 그 이름을 대문자로 올린 전역이 드는 사람이 읽을 말.
    ---
    --- **장신구 둘과 손가락 둘이 같은 말을 쓰는 것이 요점이다.** 겹치는 이름에만 번호를 붙이는
    --- 갈래가 그 넷에서만 돌고, 겹침을 안 만든 표는 그 갈래를 통째로 못 밟는다.
    _G.INVSLOT_FIRST_EQUIPPED = 1;
    _G.INVSLOT_LAST_EQUIPPED = 19;
    local SLOT_FRAME_NAMES = {
        "HeadSlot", "NeckSlot", "ShoulderSlot", "ShirtSlot", "ChestSlot", "WaistSlot",
        "LegsSlot", "FeetSlot", "WristSlot", "HandsSlot", "Finger0Slot", "Finger1Slot",
        "Trinket0Slot", "Trinket1Slot", "BackSlot", "MainHandSlot", "SecondaryHandSlot",
        "RangedSlot", "TabardSlot",
    };
    for slot = 1, #SLOT_FRAME_NAMES do
        local key = string.upper(SLOT_FRAME_NAMES[slot]);
        if (key == "FINGER0SLOT" or key == "FINGER1SLOT") then
            _G[key] = "Finger";
        elseif (key == "TRINKET0SLOT" or key == "TRINKET1SLOT") then
            _G[key] = "Trinket";
        else
            _G[key] = SLOT_FRAME_NAMES[slot]:gsub("Slot$", "");
        end
    end
    _G.C_PaperDollInfo = {
        GetInventorySlotInfoForInvSlot = function(slot)
            local frameName = SLOT_FRAME_NAMES[slot];
            if (not frameName) then return; end
            return slot, 1000 + slot, false, frameName;
        end,
    };
    --- The picture of what that slot holds now. **Empty is the default**, and the name resolver
    --- falls back to the slot's own picture then (`NameAndIconForAction`).
    _G.GetInventoryItemTexture = function(_, slot)
        local worn = M.world.equipped[slot];
        return worn and worn.texture or nil;
    end;
    --- **`ItemInfo` takes an id or a name** (`ItemDocumentation.lua`), and the name is what an item
    --- imported by name asks with. By name it finds only an item the cache holds, whose name it knows.
    local function ItemFor(itemInfo)
        if (type(itemInfo) == "number") then
            return M.world.items[itemInfo];
        end
        for id, item in pairs(M.world.items) do
            if (item.name == itemInfo and not M.world.uncachedItems[id]) then
                return item;
            end
        end
    end
    local function NumberOnly(name, itemID)
        if (type(itemID) ~= "number") then
            error(name .. " was measured by id only, and was asked with " .. tostring(itemID), 3);
        end
    end
    --- Measured 2026-10-21 (`/debbench itemload`, LoadProbe.lua): an id the game does not have
    --- answers the question mark (134400), an id below 1 included, and an item the cache lacks its
    --- own icon. By name nothing was measured: a name the cache holds answers its icon, any other nil.
    local QUESTION_MARK = 134400;
    _G.C_Item = {
        GetItemNameByID = function(itemInfo)
            local item = ItemFor(itemInfo);
            if (type(itemInfo) == "number" and M.world.uncachedItems[itemInfo]) then
                return nil;
            end
            return item and item.name;
        end,
        GetItemIconByID = function(itemInfo)
            local item = ItemFor(itemInfo);
            if (item) then
                return item.icon;
            end
            return type(itemInfo) == "number" and QUESTION_MARK or nil;
        end,
        --- An item's spell is `M.world.items[id].spell`, the spell id: the name and the id, or nothing for an
        --- item with none (a recipe teaches a spell and equipment has a worn effect, both are spells too).
        GetItemSpell = function(itemInfo)
            local item = ItemFor(itemInfo);
            local spellID = item and item.spell;
            if (not spellID) then return; end
            local info = M.world.spells[spellID];
            return info and info.name, spellID;
        end,
        --- **True for every id above 0**, whether the game has the item or not: 1 to 250000 all
        --- answered true on 12.1.5, and so did 1 and 999999999 on 2026-10-21; 0 and -1 answered false.
        DoesItemExistByID = function(itemID)
            NumberOnly("DoesItemExistByID", itemID);
            return itemID > 0;
        end,
        IsItemDataCachedByID = function(itemID)
            NumberOnly("IsItemDataCachedByID", itemID);
            return M.world.items[itemID] ~= nil and not M.world.uncachedItems[itemID];
        end,
    };
    --- The one field of `CraftingQualityInfo` that `SetupCraftingQualityOverlay` reads
    --- (`Blizzard_ItemButton/Mainline/ItemButtonTemplate.lua`, 12.1.0 69933).
    _G.C_TradeSkillUI = {
        GetItemReagentQualityInfo = function(itemInfo)
            local atlas = M.world.reagentQualities[itemInfo];
            return atlas and { iconInventory = atlas } or nil;
        end,
    };
    --- `Blizzard_SharedXMLBase/TextureUtil.lua`, 12.1.0 69933: the one value the window uses.
    _G.TextureKitConstants = { UseAtlasSize = true };
    --- The two of `FrameUtil` the window uses, copied verbatim from the client 12.1.0 (69933) file
    --- `Blizzard_SharedXMLBase/FrameUtil.lua`. The rest of that file reaches for globals of its own.
    _G.FrameUtil = {
        RegisterFrameForEvents = function(frame, events)
            for i, event in ipairs(events) do
                frame:RegisterEvent(event);
            end
        end,
        UnregisterFrameForEvents = function(frame, events)
            for i, event in ipairs(events) do
                frame:UnregisterEvent(event);
            end
        end,
    };
    --- Blizzard's `Item` (`Blizzard_ObjectAPI/Mainline/Item.lua`) as far as a load reaches it. **It
    --- raises where `DoesItemExistByID` answers false** (`ValidateForContinueOnItemLoad`), which is an
    --- id below 1 alone; an item the game does not have is asked for and its load fails.
    local function AskToLoad(kind, id, callback, fails)
        local load = { kind = kind, id = id, callback = callback, fails = fails };
        if (fails) then
            load.callback = function()
                error(("the load of %s %s failed, and a failed load never calls back"):format(kind, tostring(id)), 2);
            end;
        end
        M.world.loads[#M.world.loads + 1] = load;
        return function()
            load.cancelled = true;
        end;
    end
    _G.Item = {
        CreateFromItemID = function(_, itemID)
            return {
                ContinueWithCancelOnItemLoad = function(_, callback)
                    if (not _G.C_Item.DoesItemExistByID(itemID)) then
                        error(("Usage: NonEmptyItem:ContinueWithCancelOnItemLoad(callbackFunction) invalid itemID: <%d>")
                            :format(itemID), 2);
                    end
                    return AskToLoad("item", itemID, callback, M.world.items[itemID] == nil);
                end,
            };
        end,
    };
    --- Blizzard's `Spell` (`Blizzard_ObjectAPI/Mainline/Spell.lua`) the same way. **It raises on an id
    --- the game does not have** (`IsSpellEmpty`): `DoesSpellExist` answers false for one, unlike
    --- `DoesItemExistByID` (999999999, 0 and -1 on 2026-10-21, standard client and camelot).
    _G.Spell = {
        CreateFromSpellID = function(_, spellID)
            return {
                ContinueWithCancelOnSpellLoad = function(_, callback)
                    if (not _G.C_Spell.DoesSpellExist(spellID)) then
                        error("Usage: NonEmptySpell:ContinueWithCancelOnSpellLoad(callbackFunction)", 2);
                    end
                    return AskToLoad("spell", spellID, callback);
                end,
            };
        end,
    };
    --- **`SpellIdentifier`는 id도 이름도 받는다**, 그리고 이름 쪽이 이 저장소에 중요하다.
    --- 버튼에 굽는 것은 이름이고(`*spell-`), 클릭 때 그 이름으로 다시 묻는 자리가 있다.
    ---
    --- 이름은 `castNames`가 먼저 답하고, 없으면 `spells`에서 이름이 같은 것을 찾는다. 부제까지
    --- 붙은 꼴(`이름(부제)`)도 같은 이름으로 읽는다 - `ComposeSpellCastName`이 굽는 모양이다.
    local function SpellFor(identifier)
        if (type(identifier) == "number") then
            return M.world.spells[identifier];
        end
        if (type(identifier) ~= "string") then
            return nil;
        end
        local byName = M.world.castNames[identifier];
        if (byName) then
            return M.world.spells[byName];
        end
        local bare = identifier:match("^(.-)%b()$") or identifier;
        for _, spell in pairs(M.world.spells) do
            if (spell.name == bare or spell.name == identifier) then
                return spell;
            end
        end
        return nil;
    end

    _G.C_Spell = {
        GetSpellInfo = function(identifier) return SpellFor(identifier); end,
        GetSpellName = function(identifier)
            local spell = SpellFor(identifier);
            return spell and spell.name;
        end,
        GetSpellSubtext = function(identifier)
            local spell = SpellFor(identifier);
            if (spell and type(identifier) == "number" and M.world.uncachedSpells[identifier]) then
                return "";
            end
            return spell and spell.subtext;
        end,
        IsPressHoldReleaseSpell = function(identifier)
            local spell = SpellFor(identifier);
            return (spell and spell.pressAndHold) and true or false;
        end,
        IsSpellPassive = function(identifier)
            local spell = SpellFor(identifier);
            return (spell and spell.passive) and true or false;
        end,
        DoesSpellExist = function(spellID)
            return M.world.spells[spellID] ~= nil;
        end,
        IsSpellDataCached = function(spellID)
            return M.world.spells[spellID] ~= nil and not M.world.uncachedSpells[spellID];
        end,
        --- **The event is raised before the call returns, for a spell already loaded too**
        --- (measured 2026-12-31 on both clients, every one of 5241 and 4788 calls).
        --- `world.spellLoadEventSilent` is a client that stopped doing so.
        RequestLoadSpellData = function(spellID)
            if (not M.world.spellLoadEventSilent) then
                frames.fireEvent("SPELL_DATA_LOAD_RESULT", spellID, true);
            end
        end,
    };
    --- Both clients have it (the camelot probe found it). Nothing to suggest, which is what a
    --- character without assisted combat set up gets.
    _G.C_AssistedCombat = {
        GetActionSpell = function() return nil; end,
    };
    --- Every atlas answers, square, except the ones camelot was measured without (69977).
    local CAMELOT_MISSING_ATLASES = {
        ["common-icon-minus"] = true,
        ["communities-icon-minus"] = true,
        ["Campaign_HeaderIcon_Minus"] = true,
    };
    local ATLAS_SIZES = { ["common-button-list-minus"] = { 13, 4 } };
    _G.C_Texture = {
        GetAtlasInfo = function(name)
            if (camelot and CAMELOT_MISSING_ATLASES[name]) then
                return nil;
            end
            local size = ATLAS_SIZES[name] or { 16, 16 };
            return { width = size[1], height = size[2] };
        end,
    };
    --- **These two take an id and nothing else**, where `C_Spell` above also takes a name: the
    --- client's own documentation types the argument `number` (`SpellBookDocumentation.lua`).
    --- Answering a name with nil instead would let a stored spell name reach them unnoticed. A nil
    --- is let through, since the documentation's `Nilable` is not to be trusted.
    local function RequireSpellID(spellID, api)
        if (spellID ~= nil and type(spellID) ~= "number") then
            error(format("bad argument #1 to '%s' (number expected, got %s)", api, type(spellID)), 3);
        end
    end
    _G.C_SpellBook = {
        --- The id an override points back at. Absent from the table means "this id is its own
        --- base", which is what the client answers for every spell that is not overridden.
        FindBaseSpellByID = function(spellID)
            RequireSpellID(spellID, "FindBaseSpellByID");
            return M.world.baseSpells[spellID];
        end,
        --- The other direction: what this spell has *become*. A talent or a form replaces a spell
        --- while it holds, and the name a reader is shown is the replacement's -- so a stand-in
        --- that always answered the id back would hide the whole branch.
        ---
        --- `M.world.overrideSpells[id]` is the replacement; absent means nothing is overriding it,
        --- which the client answers as the id itself.
        FindSpellOverrideByID = function(spellID)
            RequireSpellID(spellID, "FindSpellOverrideByID");
            return M.world.overrideSpells[spellID] or spellID;
        end,
        --- `M.world.spellbook` again, this time as the **skill-line walk** sees it: one
        --- player-bank line holding every id in it, in id order so a slot number means the same
        --- thing on two reads, and `bookFlyouts` after them. What a spell is learned at comes off
        --- `M.world.spells[id].levelLearned`, and an id without one answers no level at all --
        --- the shape `Spells` reads as a spell the book cannot date.
        --- No pet, which is what a spec that does not stand one up gets. The client answers nil
        --- rather than 0 then.
        HasPetSpells = function() return nil; end,
        GetNumSpellBookSkillLines = function() return 1; end,
        GetSpellBookSkillLineInfo = function(index)
            if (index ~= 1) then return nil; end
            return { itemIndexOffset = 0, numSpellBookItems = #BookItems(), iconID = M.world.skillLineIcons[1] };
        end,
        GetSpellBookItemInfo = function(slot, bank)
            local spellID = bank == Enum.SpellBookSpellBank.Player and AllSlots()[slot];
            if (not spellID) then return nil; end
            if (type(spellID) == "table") then
                return { actionID = spellID.flyoutID, itemType = Enum.SpellBookItemType.Flyout };
            end
            local spell = M.world.spells[spellID];
            return {
                spellID = spellID,
                actionID = spellID,
                itemType = Enum.SpellBookItemType.Spell,
                subName = spell and spell.subtext,
            };
        end,
        GetSpellBookItemLevelLearned = function(slot, bank)
            local spellID = bank == Enum.SpellBookSpellBank.Player and AllSlots()[slot];
            local spell = spellID and M.world.spells[spellID];
            return spell and spell.levelLearned;
        end,
        --- A flyout's own picture, `M.world.flyouts[id].icon`. Only a flyout's row is asked.
        GetSpellBookItemTexture = function(slot, bank)
            local item = bank == Enum.SpellBookSpellBank.Player and AllSlots()[slot];
            local flyout = type(item) == "table" and M.world.flyouts[item.flyoutID];
            return flyout and flyout.icon;
        end,
    };
    --- **Both clients have these two calls since 12.1.7, and only camelot has spell ranks**, so a call
    --- being there does not tell the two apart. A low rank is an id in `M.world.lowRanks`.
    ---
    --- What `GetClassSkillLineInfo` answers on retail is not measured, and nothing in Blizzard's retail
    --- code asks it, so the line here is one that shows on the spot where somebody draws it.
    _G.C_SpellBook.IsSpellBookItemLowRank = function(slot, bank)
        local spellID = bank == Enum.SpellBookSpellBank.Player and AllSlots()[slot];
        return spellID and M.world.lowRanks[spellID] or false;
    end
    _G.C_SpellBook.GetClassSkillLineInfo = function()
        return { name = "UNMEASURED ON RETAIL", iconID = -1, itemIndexOffset = 0, numSpellBookItems = 0 };
    end
    --- **Camelot's book has a line per talent tree and none for the class** (a druid on 69977:
    --- General, Restoration, Balance). The class line comes from `GetClassSkillLineInfo` alone. The
    --- book's spells stay on the first line unless `bookLines` names another.
    if (camelot) then
        local LINES = { { "General", 136830 }, { "Restoration", 136041 }, { "Balance", 136096 } };
        _G.C_SpellBook.GetNumSpellBookSkillLines = function() return #LINES; end
        _G.C_SpellBook.GetSpellBookSkillLineInfo = function(index)
            local line = LINES[index];
            if (not line) then return nil; end
            local offset, count = 0, 0;
            for _, spellID in ipairs(BookSlots()) do
                local at = M.world.bookLines[spellID] or 1;
                if (at < index) then
                    offset = offset + 1;
                elseif (at == index) then
                    count = count + 1;
                end
            end
            return { name = line[1], iconID = line[2], itemIndexOffset = offset, numSpellBookItems = count };
        end
        _G.C_SpellBook.GetClassSkillLineInfo = function()
            return { name = "Druid", iconID = 625999, itemIndexOffset = 0, numSpellBookItems = 0 };
        end
    end
    --- A flyout and its slots. `M.world.flyouts[id]` is `{ name =, slots = { spellID… } }`, with
    --- `known = false` for one this character has not learned; a
    --- flyout the world does not name answers with no slot count at all, which is the "not
    --- learned" case and the one that makes `SetBindingAttributes` refuse to bind the key.
    ---
    --- **Camelot 69977 raised instead** for a flyout it does not have: `GetFlyoutInfo(229)`, the
    --- skyriding one, came back "No flyout found for ID". 70009 answers nothing, as retail does;
    --- the world keeps the raise so `Client.FlyoutInfo`'s guard stays exercised.
    _G.GetFlyoutInfo = function(flyoutID)
        local flyout = M.world.flyouts[flyoutID];
        if (not flyout and camelot) then
            error("No flyout found for ID=" .. tostring(flyoutID), 2);
        end
        if (not flyout) then return; end
        return flyout.name, flyout.description, #flyout.slots, flyout.known ~= false;
    end
    _G.GetFlyoutSlotInfo = function(flyoutID, slot)
        local flyout = M.world.flyouts[flyoutID];
        local spellID = flyout and flyout.slots[slot];
        if (not spellID) then return; end
        local spell = M.world.spells[spellID];
        return spellID, nil, true, spell and spell.name;
    end
    _G.GetCallPetSpellInfo = function(spellID)
        local slot = M.world.callPetSlots[spellID];
        if (not slot) then return; end
        return slot.index, slot.petName;
    end
    -- Frames, and everything that crosses to the secure side. Split into its own file because the
    -- emission golden reads the recorder back (`wow_frames.lua`), and because a shell that records
    -- what it was handed is a different kind of stand-in from the value-returning ones above
    -- (`going-headless-outside-the-ui.md` §4).
    frames.install();
    -- BindingUtil.lua asks for the environment it runs in as it loads; the client's answer is the global one.
    _G.GetCurrentEnvironment = function() return _G; end
    -- After the frames: the registry's file makes a frame as it loads.
    for _, file in ipairs(BLIZZARD_COPIES) do
        assert(loadfile(blizzardDir .. file))();
    end
    -- The unit right-click menu. `UnitWatch.lua` adds the "set as custom target" entries to it at
    -- load; what it hands over is a function the client calls back, and nothing headless calls it.
    _G.SetClampedTextureRotation = function() end
    -- The chat frame every message the addon prints goes to. It says nothing here; what matters
    -- is that printing one does not die, since some of them are the only report a refusal makes.
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function() end };
    _G.ChatTypeInfo = { SYSTEM = { r = 1, g = 1, b = 0 } };
    _G.Menu = { ModifyMenu = function() end };

    --- The client's colour objects. The wrap is the real escape sequence rather than a
    --- passthrough, so a spec reading a line back sees what a reader would.
    local function color(code)
        local r = tonumber(code:sub(3, 4), 16) / 255;
        local g = tonumber(code:sub(5, 6), 16) / 255;
        local b = tonumber(code:sub(7, 8), 16) / 255;
        return {
            WrapTextInColorCode = function(_, text) return "|c" .. code .. text .. "|r"; end,
            GetRGB = function() return r, g, b; end,
            GetRGBA = function() return r, g, b, 1; end,
        };
    end
    _G.ERROR_COLOR = color("ffff2020");
    _G.GRAY_FONT_COLOR = color("ff808080");
    _G.HIGHLIGHT_FONT_COLOR = color("ffffffff");
    _G.BRIGHTBLUE_FONT_COLOR = color("ff3fbeff");
    _G.GREEN_FONT_COLOR = color("ff1aff1a");
    _G.ORANGE_FONT_COLOR = color("ffff7f3f");
    _G.NORMAL_FONT_COLOR = color("ffffd100");
    _G.DISABLED_FONT_COLOR = color("ff808080");
    _G.INACTIVE_COLOR = color("ff7f7f7f");
    -- Indexed by Enum.ItemQuality, the artifact's being the colour of the account-wide layer (ActionText.lua).
    _G.ITEM_QUALITY_COLORS = { [6] = { color = color("ffe6cc80") } };

    --- The client's own words for the cast automatics and the keys that cast on the player and the
    --- focus (`ActionText.lua`).
    _G.AUTO_SELF_CAST_KEY_TEXT = "Self Cast Key";
    _G.FOCUS_CAST_KEY_TEXT = "Focus Cast Key";
    _G.AUTO_SELF_CAST_TEXT = "Auto Self Cast";
    _G.AUTO_DISMOUNT_FLYING_TEXT = "Auto Dismount in Flight";
    _G.ENABLE_MOUSEOVER_CAST = "Mouseover Cast";

    --- What the settings screen says in the client's words (`DebindUI/Frames/Settings.lua`).
    _G.ALT_KEY = "ALT key";
    _G.CTRL_KEY = "CTRL key";
    _G.SHIFT_KEY = "SHIFT key";
    _G.NONE_KEY = "None";
    _G.BACK = "Back";
    --- The window's title names the settings screen with it (`DebindUI/Frames/Window.lua`).
    _G.SETTINGS = "Settings";
    _G.RELOADUI = "Reload UI";
    _G.SETTINGS_DEFAULTS = "Defaults";
    _G.CONFIRM_RESET_SETTINGS = "Do you want to reset all settings to their defaults? This will immediately apply all settings.";
    _G.MISCELLANEOUS = "Miscellaneous";
    _G.REQUIRES_RELOAD = "Requires Reload";
    _G.HELP_TIP_BUTTON_GOT_IT = "Got It";

    --- **A colour per class, so a spec reading a line back can tell two of them apart.** The codes
    --- are this file's own rather than the client's; what a case asks is which class a name was
    --- painted with, and any two distinct codes answer that.
    local CLASS_COLORS = {
        WARRIOR = color("ffc79c6e"),
        PALADIN = color("fff58cba"),
        MAGE = color("ff69ccf0"),
        DRUID = color("ffff7d0a"),
    };
    _G.GetClassColorObj = function(classFile) return CLASS_COLORS[classFile]; end

    --- Where the client keeps a slash command's handler. `Public.lua` files `/debind` into it at
    --- load, so the table has to be there for that file to be read at all (`holder_spec`).
    _G.SlashCmdList = {};

    _G.SLASH_SCRIPT1 = "/script";
    _G.SLASH_CANCELFORM1 = "/cancelform";
    -- **`MacroTextEntryOf` writes the body with these**, and an absent one does not raise here:
    -- `%s` in Lua 5.4 takes any value and prints `nil`, so the body came out reading `nil Regrowth`
    -- and the check looking for the spell name still found it. `lua5.1` -- which is what CI runs --
    -- refuses a nil for `%s`, so the same run was green locally and red there.
    _G.SLASH_CAST1 = "/cast";
    _G.SLASH_USE1 = "/use";
    -- The rest of what an enUS client names these commands by; it repeats itself as the client does.
    _G.SLASH_CAST2, _G.SLASH_CAST3, _G.SLASH_CAST4 = "/spell", "/cast", "/spell";
    _G.SLASH_USE2 = "/use";
    _G.SLASH_CASTSEQUENCE1, _G.SLASH_CASTSEQUENCE2 = "/castsequence", "/castsequence";
    _G.SLASH_CASTRANDOM1, _G.SLASH_CASTRANDOM2 = "/castrandom", "/castrandom";
    _G.SLASH_USERANDOM1, _G.SLASH_USERANDOM2 = "/userandom", "/userandom";

    --- **`"%s-%s"` in every locale, and `Misc.lua` caches it into a file local at load.** A nil
    --- there does not fall back to anything -- `FULL_PLAYER_NAME:format(...)` indexes it -- so the
    --- specs were one step away from the same fault `SLASH_CAST1` had, and only stayed clear of it
    --- because nothing reached that path.
    _G.FULL_PLAYER_NAME = "%s-%s";

    --- The word a specialization the client has no name for is called by, before its number (`LayerNames.SourceLabel`).
    _G.SPECIALIZATION = "Specialization";

    --- What the Storage panel's rows join their counts with, and the date a row prints (`Frames/Storage.lua`).
    --- The date is the client's `FormatShortDate(day, month, year)`; the shim's order is not the client's.
    _G.LIST_DELIMITER = ",";
    _G.FormatShortDate = function(day, month, year) return format("%d/%d/%d", day, month, year); end;

    --- The client's own yes and no (`DevSeed.lua`).
    _G.YES = "Yes";
    _G.NO = "No";
    --- The talent condition's pvp branch is named by the client, the way its class, specialization
    --- and hero branches are (`Talents.lua`).
    _G.PVP_TALENTS = "PvP Talents";

    --- **One binding command that resolves.** `NameAndIconForAction` asks `_G["BINDING_NAME_" .. value]`
    --- and falls back to the command code, so without a single one defined every spec walked the
    --- fallback and a command action was named by its code -- which is what a reader sees when the
    --- client has no name for it, not what they see for a real one.
    _G.BINDING_NAME_TOGGLEGAMEMENU = "Toggle Game Menu";
    -- The binding an action button action names its row by (`NameAndIconForAction`).
    _G.BINDING_NAME_ACTIONBUTTON3 = "Action Button 3";
    -- Two pet commands that have a slash command, so `GetPetActionMacroText` answers for them:
    -- PET_ATTACK, which takes a unit (`PET_ACTION_TAKES_UNIT` in `MacroText.lua`), and PET_FOLLOW,
    -- which does not. The commands that have none are the ones the addon refuses to bind, and reaching
    -- that branch is a matter of naming one that is not here.
    _G.SLASH_PET_ATTACK1 = "/petattack";
    _G.SLASH_PET_FOLLOW1 = "/petfollow";

    --- **The client's own words `Locales/enUS.lua` takes as its own**, read as that file loads. From
    --- the client 12.1.0 GlobalStrings (`wow-reference/globalstrings/enUS.lua`).
    _G.CANCEL = "Cancel";
    -- The spell id box's button (`Frames/StaticPopups.lua`), read as the file loads.
    _G.ADD = "Add";
    -- What a character the account does not know is called (`Debind/UI.lua`), read as the file loads.
    _G.UNKNOWN = "Unknown";
    -- The name windows' button (`Frames/EntryText.lua`, `Frames/EditMacro.lua`), read as the file loads.
    _G.SAVE = "Save";
    -- The delete question's first button (`Frames/StaticPopups.lua`), read as the file loads.
    _G.DELETE = "Delete";
    -- The button and the box of the tail notice (`Frames/StaticPopups.lua`).
    _G.OKAY = "Okay";
    _G.CONFIRM_POPUP_DONT_SHOW_AGAIN = "Don't show this again";
    -- The macro window's icon filter (`Frames/EditMacro.lua`), read as the file loads.
    _G.ICON_FILTER_ALL = "All Icons";
    _G.ICON_FILTER_ITEM = "Items";
    _G.ICON_FILTER_SPELL = "Spells";
    _G.CHARACTER_SPECIFIC_MACROS = "%s Specific Macros";
    _G.CLICK_BINDING_OPEN_MENU = "Open Context Menu";
    _G.COVENANT_RENOWN_TOAST_REWARD_COMBINER = "%s and %s";
    _G.GENERAL_MACROS = "General Macros";
    _G.HUD_CLASS_TALENTS_IMPORT_LOADOUT_ACCEPT_BUTTON = "Import";
    _G.HUD_EDIT_MODE_ARENA_FRAMES_LABEL = "Arena Frames";
    _G.HUD_EDIT_MODE_BOSS_FRAMES_LABEL = "Boss Frames";
    _G.HUD_EDIT_MODE_PARTY_FRAMES_LABEL = "Party Frames";
    _G.HUD_EDIT_MODE_PET_FRAME_LABEL = "Pet Frame";
    _G.HUD_EDIT_MODE_PLAYER_FRAME_LABEL = "Player Frame";
    _G.HUD_EDIT_MODE_RAID_FRAMES_LABEL = "Raid Frames";
    _G.HUD_EDIT_MODE_TARGET_AND_FOCUS = "Target and Focus";
    _G.NAME = "Name";
    _G.NONE = "None";
    _G.NOT_BOUND = "Not Bound";
    _G.OFF = "Off";
    _G.SET_FOCUS = "Set Focus";
    _G.SHOW_PET_BATTLES_ON_MAP_TEXT = "Pet Battles";

    --- **The client UI DebindUI's frames reach**, as the client 12.1.0 (69933) file named beside each
    --- defines it, less what only draws. What a spec looks at is recorded in `world`.
    -- Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua
    _G.UISpecialFrames = {
        "ItemRefTooltip",
        "ColorPickerFrame",
        "FloatingPetBattleAbilityTooltip",
        "FloatingGarrisonFollowerTooltip",
        "FloatingGarrisonShipyardFollowerTooltip"
    };
    -- Blizzard_SharedXML/Mainline/SoundKitConstants.lua, the entries the addon plays.
    _G.SOUNDKIT = { IG_SPELLBOOK_OPEN = 829, IG_ABILITY_PAGE_TURN = 836, IG_MAINMENU_OPTION_CHECKBOX_ON = 856,
        IG_MAINMENU_OPTION_CHECKBOX_OFF = 857 };
    _G.PlaySound = function(soundKitID) M.world.sounds[#M.world.sounds + 1] = soundKitID; end;
    -- Blizzard_SharedXML/PixelUtil.lua: it snaps the offsets to the device pixel before the SetPoint. There
    -- is no pixel grid here, so they pass through as given.
    _G.PixelUtil = {
        SetPoint = function(region, point, relativeTo, relativePoint, offsetX, offsetY)
            region:SetPoint(point, relativeTo, relativePoint, offsetX, offsetY);
        end,
    };
    -- Blizzard_GameTooltip/Mainline/GameTooltip.lua: whoever owns GameTooltip. The client's also hides
    -- BattlePetTooltip, which is not in the shim.
    _G.GameTooltip_Hide = function() GameTooltip:Hide(); end;
    -- Blizzard_SharedXML/Shared/Button/UIPanelButtonTemplates.lua, as written there: UIPanelDynamicResizeButtonTemplate
    -- runs it in its OnLoad, and a label set later is fitted only by calling it again.
    _G.DynamicResizeButton_Resize = function(self)
        local newWidth = math.max(self:GetWidth(), self:GetTextWidth() + self.padding);
        if (self.maxWidth) then
            newWidth = math.min(newWidth, self.maxWidth);
        end
        self:SetWidth(newWidth);
    end;
    -- Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua (client 12.1.0), the part a spec can see: the
    -- placeholder is the edit box's Instructions, shown while the box is empty. The scroll range and the
    -- character count it also keeps have no stand-in.
    _G.InputScrollFrame_SetInstructions = function(self, instructions)
        self.EditBox.Instructions:SetText(instructions);
    end;
    _G.InputScrollFrame_OnTextChanged = function(self)
        self.Instructions:SetShown(self:GetText() == "");
    end;
    -- Blizzard_SharedXML/SharedTooltipTemplates.lua. Each line keeps the kind of function that wrote
    -- it, the colour too for a coloured one, so a spec can tell a line in the issue colour from one
    -- in any other.
    local function addLine(kind)
        return function(tooltip, text, wrap, leftOffset)
            tooltip.lines[#tooltip.lines + 1] = { kind = kind, text = text, wrap = wrap, leftOffset = leftOffset };
        end
    end
    _G.GameTooltip_AddNormalLine = addLine("normal");
    _G.GameTooltip_AddHighlightLine = addLine("highlight");
    _G.GameTooltip_AddInstructionLine = addLine("instruction");
    _G.GameTooltip_AddDisabledLine = addLine("disabled");
    _G.GameTooltip_AddErrorLine = addLine("error");
    _G.GameTooltip_AddColoredLine = function(tooltip, text, color, wrap, leftOffset)
        tooltip.lines[#tooltip.lines + 1] = { kind = "colored", text = text, color = color, wrap = wrap, leftOffset = leftOffset };
    end
    -- SharedTooltipTemplates.lua: both colours are colour objects, which it reads with GetRGB, so a plain table
    -- raises here as it does there. Wrapping defaults to on.
    _G.GameTooltip_AddColoredDoubleLine = function(tooltip, leftText, rightText, leftColor, rightColor, wrap, leftOffset)
        local leftR, leftG, leftB = leftColor:GetRGB();
        local rightR, rightG, rightB = rightColor:GetRGB();
        if (wrap == nil) then
            wrap = true;
        end
        tooltip:AddDoubleLine(leftText, rightText, leftR, leftG, leftB, rightR, rightG, rightB, wrap, leftOffset);
    end
    _G.LEVEL = "Level";
    _G.GameTooltip_AddBlankLineToTooltip = function(tooltip)
        tooltip.lines[#tooltip.lines + 1] = { kind = "blank", text = " " };
    end
    -- The client's clears the lines first.
    _G.GameTooltip_SetTitle = function(tooltip, text)
        tooltip.lines = { { kind = "title", text = text } };
    end
    _G.GameTooltip = M.newTooltip();
    _G.BLUE_FONT_COLOR = color("ff1a1aff");
    _G.RED_FONT_COLOR = color("ffff1919");
    -- The font objects a text is laid out in (Frames/Help.lua). The client makes them from its fonts XML;
    -- here each is only a name to tell one from another.
    _G.GameFontNormal = { fontName = "GameFontNormal" };
    _G.ChatFontNormal = { fontName = "ChatFontNormal" };
    _G.GameFontHighlightMedium = { fontName = "GameFontHighlightMedium" };
    _G.GameFontDisable = { fontName = "GameFontDisable" };

    --- Blizzard_Menu (Menu.lua, MenuTemplates.lua, MenuUtil.lua, client 12.1.0) as far as DebindUI
    --- reaches it. A description keeps what the Create calls give it; a menu draws one frame for each
    --- description, running the template's own initializer and then the ones added, as the client does,
    --- and a refresh draws every frame again on a new font string (the compositor clears the old). **A
    --- submenu's rows are drawn with the menu**, not when it is opened on hover, so a spec reads any
    --- row. A response of nil closes every menu, a checkbox's default is Refresh and a radio's is none
    --- (MenuTemplates.CreateCheckbox/CreateRadio, MenuManagerMixin:AttributeRespond). Anything the
    --- addon calls that is not here is a missing method.
    _G.MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 };
    local function newFontString()
        local fontString = { text = nil, color = nil };
        function fontString:SetTextToFit(text) self.text = text; end
        function fontString:GetText() return self.text; end
        function fontString:SetTextColor(r, g, b) self.color = { r, g, b }; end
        return fontString;
    end
    local describe;
    local descriptionMethods = {};
    local function add(parent, description)
        parent.children[#parent.children + 1] = description;
        return description;
    end
    function descriptionMethods:CreateTitle(text, titleColor)
        local d = add(self, describe("title", text));
        local useColor = titleColor or NORMAL_FONT_COLOR;
        d.initializers[1] = function(frame) frame.fontString:SetTextToFit(text); end;
        d.initializers[2] = function(frame) frame.fontString:SetTextColor(useColor:GetRGBA()); end;
        return d;
    end
    function descriptionMethods:CreateDivider()
        return add(self, describe("divider"));
    end
    local function button(self, kind, text, isSelected, responder, data)
        local d = add(self, describe(kind, text));
        d.data, d.isSelected, d.responder = data, isSelected, responder;
        d.initializers[1] = function(frame)
            frame.fontString:SetTextToFit(text);
            if (isSelected) then
                frame.selected = isSelected(data) == true;
            end
        end;
        return d;
    end
    function descriptionMethods:CreateButton(text, callback, data)
        return button(self, "button", text, nil, callback, data);
    end
    function descriptionMethods:CreateRadio(text, isSelected, setSelected, data)
        return button(self, "radio", text, isSelected, setSelected, data);
    end
    function descriptionMethods:CreateCheckbox(text, isSelected, setSelected, data)
        local d = button(self, "checkbox", text, isSelected, setSelected, data);
        d.defaultResponse = MenuResponse.Refresh;
        return d;
    end
    function descriptionMethods:AddInitializer(initializer)
        self.initializers[#self.initializers + 1] = initializer;
    end
    function descriptionMethods:SetEnabled(isEnabled)
        self.isEnabled = isEnabled;
    end
    function descriptionMethods:SetTooltip(initializer)
        self.tooltipInitializer = initializer;
    end
    function descriptionMethods:IsEnabled()
        if (self.isEnabled == nil) then
            return true;
        end
        if (type(self.isEnabled) == "boolean") then
            return self.isEnabled;
        end
        return self.isEnabled(self);
    end
    function descriptionMethods:CanOpenSubmenu()
        return #self.children > 0;
    end
    function describe(kind, text)
        return setmetatable({ kind = kind, text = text, children = {}, initializers = {} }, { __index = descriptionMethods });
    end

    --- MenuUtil.GetElementText: where the description keeps the text it was made with.
    --- AnchorUtil.lua: CreateAnchor and the Get the utility buttons read.
    _G.CreateAnchor = function(point, relativeTo, relativePoint, x, y)
        local anchor = { point = point, relativeTo = relativeTo, relativePoint = relativePoint or point, x = x or 0, y = y or 0 };
        function anchor:Get()
            return self.point, self.relativeTo, self.relativePoint, self.x, self.y;
        end
        return anchor;
    end;
    --- Only the markup's atlas can be told from it; the client's carries the size and the offsets as well.
    _G.CreateAtlasMarkup = function(atlasName)
        return "|A:" .. atlasName .. "|a";
    end;
    --- Only the file can be told from it, as with the atlas above.
    _G.CreateSimpleTextureMarkup = function(file, width, height)
        return "|T" .. file .. ":" .. height .. ":" .. width .. "|t";
    end;
    --- The template WowMenuAutoHideButtonTemplate a row attaches: a button with a texture, hidden until the
    --- row is hovered. Scripts and shown state are kept so a spec can press it.
    local function newAttachedButton()
        local button = { scripts = {}, shown = true, points = {}, Texture = {} };
        function button.Texture:SetTexture(texture) self.texture = texture; end
        function button:Show() self.shown = true; end
        function button:Hide() self.shown = false; end
        function button:IsShown() return self.shown; end
        function button:SetFrameStrata(strata) self.strata = strata; end
        function button:SetSize(width, height) self.size = { width, height }; end
        function button:SetPoint(...) self.points[#self.points + 1] = { ... }; end
        function button:SetScript(name, handler) self.scripts[name] = handler; end
        function button:GetScript(name) return self.scripts[name]; end
        function button:Click()
            self.scripts.OnClick(self, "LeftButton", false);
        end
        return button;
    end
    local function nop() end
    --- MenuTemplates.lua (client 12.1.0): the utility buttons a row can carry, as far as DebindUI reaches
    --- them. The functions are the client's, over the stand-in buttons above.
    _G.MenuVariants = {
        CancelButtonTexture = [[Interface\Buttons\UI-GroupLoot-Pass-Up]],
        GearButtonAnchor = _G.CreateAnchor("RIGHT"),
        CancelButtonAnchor = _G.CreateAnchor("RIGHT", nil, "LEFT", -3, 0),
    };
    _G.MenuTemplates = {};
    function MenuTemplates.AttachAutoHideButton(parent, textureName)
        local button = parent:AttachTemplate("WowMenuAutoHideButtonTemplate");
        button:SetFrameStrata(parent:GetFrameStrata());
        button:Hide();
        button:SetScript("OnLeave", function(owner)
            if (GameTooltip:GetOwner() == owner) then
                GameTooltip:Hide();
            end
        end);
        button.Texture:SetTexture(textureName);
        local onEnter = parent.OnEnter or nop;
        parent.OnEnter = function(...)
            onEnter(parent, ...);
            button:Show();
        end;
        local onLeave = parent.OnLeave or nop;
        parent.OnLeave = function(...)
            onLeave(parent, ...);
            button:Hide();
        end;
        return button;
    end
    function MenuTemplates.AttachUtilityButton(parent, textureAsset, width, height)
        local button = MenuTemplates.AttachAutoHideButton(parent, textureAsset);
        button:SetSize(width or 16, height or 16);
        return button;
    end
    function MenuTemplates.SetUtilityButtonClickHandler(button, handler)
        button:SetScript("OnClick", function(_, mouseButton)
            if (mouseButton == "LeftButton") then
                handler();
            end
        end);
    end
    function MenuTemplates.SetUtilityButtonAnchor(button, anchor, relativeTo, offsetX, offsetY)
        local point, _, relativePoint, x, y = anchor:Get();
        button:SetPoint(point, relativeTo, relativePoint, x + (offsetX or 0), y + (offsetY or 0));
    end
    function MenuTemplates.AttachAutoHideCancelButton(parent)
        return MenuTemplates.AttachUtilityButton(parent, MenuVariants.CancelButtonTexture);
    end
    local function drawAll(menu)
        menu.frames = {};
        local function draw(description)
            local frame = { fontString = newFontString(), description = description, attached = {} };
            function frame:GetFrameStrata() return "FULLSCREEN_DIALOG"; end
            --- The client hands out pooled frames of a template it knows; any other name is an error there.
            function frame:AttachTemplate(template)
                assert(template == "WowMenuAutoHideButtonTemplate", "the shim attaches no template " .. tostring(template));
                local button = newAttachedButton();
                self.attached[#self.attached + 1] = button;
                return button;
            end
            --- The cursor on and off the row: the hooks the attached buttons set on it.
            function frame:MouseEnter() if (self.OnEnter) then self:OnEnter(); end end
            function frame:MouseLeave() if (self.OnLeave) then self:OnLeave(); end end
            for _, initializer in ipairs(description.initializers) do
                initializer(frame, description, menu);
            end
            -- ButtonFinalInitializer (MenuTemplates.lua) runs after every other initializer: whatever
            -- colour is set by then is the row's colour while it is enabled, and a disabled row is drawn
            -- in the disabled colour over it.
            if (description.kind == "button" or description.kind == "radio" or description.kind == "checkbox") then
                local fontString = frame.fontString;
                frame.enabled = description:IsEnabled() == true;
                fontString.drawn = frame.enabled and fontString.color or { DISABLED_FONT_COLOR:GetRGB() };
            end
            menu.frames[description] = frame;
            for _, child in ipairs(description.children) do
                draw(child);
            end
        end
        for _, child in ipairs(menu.root.children) do
            draw(child);
        end
    end
    local menuMethods = {};
    --- Every row drawn again, as MenuMixin:ReinitializeAll does after a response of Refresh.
    function menuMethods:Refresh()
        drawAll(self);
    end
    --- The text a row shows now, and its colour: what a spec reads of a row.
    function menuMethods:TextOf(description) return self.frames[description].fontString.text; end
    function menuMethods:ColorOf(description)
        local fontString = self.frames[description].fontString;
        return fontString.drawn or fontString.color;
    end
    function menuMethods:IsTicked(description) return self.frames[description].selected; end
    --- The client's ShowTooltipEx: the shared tooltip, owned by the row's frame, written by the
    --- description's tooltip callback.
    function menuMethods:Hover(description)
        if (description.tooltipInitializer) then
            GameTooltip:SetOwner(self.frames[description], "ANCHOR_RIGHT");
            description.tooltipInitializer(GameTooltip, description);
            GameTooltip:Show();
        end
    end
    --- Menu:Close, which a utility button's handler calls on the menu its row is in.
    function menuMethods:Close()
        self.closed = true;
    end
    --- A click on a row (MenuElementDescriptionProxyMixin:Pick). A disabled row is not picked.
    function menuMethods:Pick(description)
        if (not description:IsEnabled()) then
            return false;
        end
        if (not description.responder) then
            return true;
        end
        local response = description.defaultResponse;
        local override = description.responder(description.data, { context = 1, buttonName = "LeftButton" }, self);
        if (override) then
            response = override;
        end
        if (response == nil or response == MenuResponse.CloseAll) then
            self.closed = true;
        elseif (response == MenuResponse.Close) then
            self.closed = true;
        elseif (response == MenuResponse.Refresh) then
            self:Refresh();
        end
        return true;
    end
    --- The descriptions in the order they stand, submenus after their row.
    function menuMethods:Rows()
        local rows = {};
        local function walk(description)
            rows[#rows + 1] = description;
            for _, child in ipairs(description.children) do
                walk(child);
            end
        end
        for _, child in ipairs(self.root.children) do
            walk(child);
        end
        return rows;
    end
    _G.MenuUtil = {
        GetElementText = function(description) return description.text; end,
        --- MenuUtil.lua: the tooltip the owner opens on the cursor, over what the owner's scripts did.
        HookTooltipScripts = function(owner, func)
            local oldOnEnter = owner:GetScript("OnEnter") or nop;
            owner:SetScript("OnEnter", function(...)
                GameTooltip:SetOwner(owner, "ANCHOR_RIGHT");
                oldOnEnter(...);
                func(GameTooltip);
                GameTooltip:Show();
            end);
            local oldOnLeave = owner:GetScript("OnLeave") or nop;
            owner:SetScript("OnLeave", function(...)
                oldOnLeave(...);
                func(GameTooltip);
                GameTooltip:Hide();
            end);
        end,
        CreateContextMenu = function(owner, generator)
            local root = setmetatable({ children = {}, initializers = {} }, { __index = descriptionMethods });
            generator(owner, root);
            local menu = setmetatable({ owner = owner, root = root, closed = false }, { __index = menuMethods });
            drawAll(menu);
            M.world.menus[#M.world.menus + 1] = menu;
            return menu;
        end,
    };

    --- StaticPopup (Blizzard_StaticPopup/StaticPopup.lua, Blizzard_StaticPopup_Game/GameDialogDefs.lua,
    --- client 12.1.0) as far as DebindUI reaches it: the two generic dialogs. As there, a shown dialog
    --- is one of four frames the client keeps and hands out again, so a font string made on one and a
    --- hook on its edit box stay for the next to use it; both dialogs are `multiple`, a second stacks
    --- beside the first and is told from it by its `data`; ForEachShownDialog walks the live list, so a
    --- hide inside the walk skips the dialog after it; and StaticPopup_Hide calls no OnCancel (only the
    --- button and Escape do). The text stays as it was given (`data.text`, `text_arg1`, `text_arg2`): the
    --- client formats it with escapes this Lua does not read. `Accept` and `Cancel` are the buttons.
    --- The dialogs a file defines for itself; the two generic ones are not in it, they are shown by name.
    _G.StaticPopupDialogs = {};
    local POPUP_FRAMES = 4;
    local function newDialogFrame()
        local dialog, editBox = { shown = false, fontStrings = {} }, { text = "", hooks = {} };
        function editBox:GetParent() return dialog; end
        function editBox:SetText(text) self.text = text; end
        function editBox:GetText() return self.text; end
        function editBox:HighlightText() self.highlighted = true; end
        function editBox:SetFocus() self.focused = true; end
        --- The reader typing: the box holds the text and the dialog's EditBoxOnTextChanged runs, as the
        --- client's OnTextChanged for a dialog with a box does.
        function editBox:Type(text)
            self.text = text;
            local info = _G.StaticPopupDialogs[dialog.which];
            if (info and info.EditBoxOnTextChanged) then
                info.EditBoxOnTextChanged(self, dialog.data);
            end
        end
        --- Enter in the box: the dialog's own handler, which a dialog with a box and an accept button sets.
        function editBox:Enter()
            local info = _G.StaticPopupDialogs[dialog.which];
            assert(info and info.EditBoxOnEnterPressed, "the dialog has no handler for Enter in its box");
            info.EditBoxOnEnterPressed(self, dialog.data);
        end
        function editBox:HookScript(script, hook)
            assert(script == "OnHide", "the stand-in hooks OnHide only");
            self.hooks[#self.hooks + 1] = hook;
        end
        function dialog:GetEditBox() return editBox; end
        -- The line under the sentence (a dialog's `subText`), kept on the frame for the next window as the
        -- client's is.
        dialog.SubText = { text = "" };
        function dialog.SubText:SetText(text) self.text = text; end
        function dialog.SubText:GetText() return self.text; end
        function dialog:Resize() self.resizes = (self.resizes or 0) + 1; end
        function dialog:GetButton1() return self:GetButton(1); end
        -- The buttons stay on the frame for the next window, as the client's do; a script on one is the
        -- window's to take off again. The generic dialogs never touch them here.
        local buttons = {};
        function dialog:GetButton(index)
            if (buttons[index] == nil) then
                local button = { scripts = {}, enabled = true };
                function button:SetScript(script, handler) self.scripts[script] = handler; end
                function button:GetScript(script) return self.scripts[script]; end
                function button:SetEnabled(enabled) self.enabled = enabled and true or false; end
                function button:IsEnabled() return self.enabled; end
                buttons[index] = button;
            end
            return buttons[index];
        end
        function dialog:SetFormattedText(...)
            self.formatted = { ... };
        end
        function dialog:CreateFontString()
            local fontString = { text = "" };
            function fontString:SetPoint() end
            function fontString:SetText(text) self.text = text; end
            function fontString:GetText() return self.text; end
            self.fontStrings[#self.fontStrings + 1] = fontString;
            return fontString;
        end
        function dialog:Hide()
            if (not self.shown) then
                return;
            end
            self.shown = false;
            for i, shown in ipairs(M.world.popups) do
                if (shown == self) then
                    table.remove(M.world.popups, i);
                    break;
                end
            end
            -- StaticPopup_OnHide runs the script the dialog was shown with once, on every hide.
            local script = self.customOnHideScript;
            self.customOnHideScript = nil;
            if (script) then
                script(self);
            end
            for _, hook in ipairs(editBox.hooks) do
                hook(editBox);
            end
            local info = _G.StaticPopupDialogs[self.which];
            if (info and info.OnHide) then
                info.OnHide(self, self.data);
            end
        end
        --- StaticPopup_OnClick (Blizzard_StaticPopup/StaticPopup.lua) for a dialog that selects its callback
        --- by index: a button with no function does nothing at all, and does not close the window.
        function dialog:Click(index)
            assert(self.shown, "Click on a dialog that is not up");
            local info = _G.StaticPopupDialogs[self.which];
            assert(info and info.selectCallbackByIndex, "the stand-in clicks only the dialogs that select by index");
            local func = ({ info.OnAccept or info.OnButton1, info.OnCancel or info.OnButton2, info.OnButton3, info.OnButton4 })[index];
            if (func) then
                local keepOpen = func(self, self.data, "clicked");
                if (not keepOpen) then
                    self:Hide();
                end
            end
        end
        --- StaticPopup_EscapePressed: OnCancel when the dialog has one, then the hide. A dialog that sets
        --- its answers by OnButtonN has none, so Escape chooses nothing.
        function dialog:Escape()
            assert(self.shown, "Escape on a dialog that is not up");
            local info = _G.StaticPopupDialogs[self.which];
            if (info and info.hideOnEscape) then
                if (info.OnCancel and not info.noCancelOnEscape) then
                    info.OnCancel(self, self.data, "clicked");
                end
                self:Hide();
            end
        end
        function dialog:Accept()
            assert(self.shown, "Accept on a dialog that is not up");
            local info = _G.StaticPopupDialogs[self.which];
            if (self.which == "GENERIC_INPUT_BOX") then
                -- StaticPopup_StandardNonEmptyTextHandler: the button is off while the box is empty.
                assert(editBox:GetText() ~= "", "the accept button is off while the box is empty");
                self.data.callback(editBox:GetText());
            elseif (info and info.OnAccept) then
                -- A dialog a file defines answers through its own OnAccept, and only while its button is on.
                assert(self:GetButton(1):IsEnabled(), "the accept button is off");
                info.OnAccept(self, self.data);
            else
                self.data.callback();
            end
            self:Hide();
        end
        function dialog:Cancel()
            assert(self.shown, "Cancel on a dialog that is not up");
            if (self.data.cancelCallback) then
                self.data.cancelCallback();
            end
            self:Hide();
        end
        return dialog;
    end
    local function showDialog(which, data, customOnHideScript)
        local dialog;
        for i = 1, POPUP_FRAMES do
            local frame = M.world.popupFrames[i];
            if (frame == nil) then
                frame = newDialogFrame();
                M.world.popupFrames[i] = frame;
            end
            if (not frame.shown) then
                dialog = frame;
                break;
            end
        end
        if (not dialog) then
            -- No frame free: the client shows nothing and calls the dialog's OnCancel itself
            -- (StaticPopup_Show, "if not dialog"); both generic dialogs' OnCancel is the data's callback.
            if (data.cancelCallback) then
                data.cancelCallback();
            end
            return nil;
        end
        dialog.which, dialog.data, dialog.shown = which, data, true;
        dialog.customOnHideScript = customOnHideScript;
        if (which == "GENERIC_INPUT_BOX") then
            dialog:GetEditBox():SetText("");
        end
        M.world.popups[#M.world.popups + 1] = dialog;
        local info = _G.StaticPopupDialogs[which];
        if (info and info.OnShow) then
            info.OnShow(dialog, data);
        end
        return dialog;
    end
    --- insertedFrame is not kept: nothing here draws one.
    _G.StaticPopup_Show = function(which, _, _, data, _, customOnHideScript)
        assert(which == "GENERIC_CONFIRMATION" or which == "GENERIC_INPUT_BOX" or _G.StaticPopupDialogs[which],
            "the stand-in shows the two generic dialogs and the ones a file defines");
        return showDialog(which, data, customOnHideScript);
    end;
    _G.StaticPopup_ShowCustomGenericConfirmation = function(customData)
        showDialog("GENERIC_CONFIRMATION", customData);
    end;
    _G.StaticPopup_ShowCustomGenericInputBox = function(customData)
        showDialog("GENERIC_INPUT_BOX", customData);
    end;
    --- Escape in a dialog's box takes the dialog down (Blizzard_StaticPopup/StaticPopup.lua).
    _G.StaticPopup_StandardEditBoxOnEscapePressed = function(editBox)
        editBox:GetParent():Hide();
    end;
    _G.StaticPopup_FindVisible = function(which, data)
        for _, dialog in ipairs(M.world.popups) do
            if (dialog.which == which and dialog.data == data) then
                return dialog;
            end
        end
        return nil;
    end;
    _G.StaticPopup_ForEachShownDialog = function(func)
        for _, dialog in ipairs(M.world.popups) do
            func(dialog);
        end
    end;
    _G.StaticPopup_Hide = function(which, data)
        for i = #M.world.popups, 1, -1 do
            local dialog = M.world.popups[i];
            if (dialog and dialog.which == which and (not data or data == dialog.data)) then
                dialog:Hide();
            end
        end
    end;

    -- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua. UpdateTabs walks every tab up to numTabs,
    -- so SetTab on a panel PanelTemplates_SetNumTabs never saw raises in the client as here. Of what it
    -- does to each tab, Disable (SelectTab, SetDisabledTabState) and Enable (DeselectTab) are kept; the
    -- rest draws (textures, the font, the text's place) or hides a tooltip the tab owns.
    local function GetTabByIndex(frame, index)
        return frame.Tabs and frame.Tabs[index] or _G[frame:GetName().."Tab"..index];
    end
    local function PanelTemplates_UpdateTabs(frame)
        if ( frame.selectedTab ) then
            local tab;
            for i=1, frame.numTabs, 1 do
                tab = GetTabByIndex(frame, i);
                if ( tab.isDisabled ) then
                    tab:Disable();
                elseif ( i == frame.selectedTab ) then
                    tab:Disable();
                else
                    tab:Enable();
                end
            end
        end
    end
    _G.PanelTemplates_SetTab = function(frame, id)
        frame.selectedTab = id;
        PanelTemplates_UpdateTabs(frame);
        M.world.selectedTabs[#M.world.selectedTabs + 1] = { frame = frame, id = id };
    end;
    local function PanelTemplates_AnchorTabs(frame, numTabs)
        for i = 2, frame.numTabs do
            local lastTab = GetTabByIndex(frame, i - 1);
            local thisTab = GetTabByIndex(frame, i);
            thisTab:SetPoint("TOPLEFT", lastTab, "TOPRIGHT", 3, 0);
        end
    end
    _G.PanelTemplates_DisableTab = function(frame, index)
        GetTabByIndex(frame, index).isDisabled = 1;
        PanelTemplates_UpdateTabs(frame);
    end;
    _G.PanelTemplates_EnableTab = function(frame, index)
        GetTabByIndex(frame, index).isDisabled = nil;
        PanelTemplates_UpdateTabs(frame);
    end;
    -- It sets a tab's width from its text's, and there is no layout here for a width to move.
    _G.PanelTemplates_TabResize = function() end;
    _G.PanelTemplates_SetNumTabs = function(frame, numTabs)
        frame.numTabs = numTabs;
        PanelTemplates_AnchorTabs(frame);
    end;
    _G.IsAltKeyDown = function() return M.world.modifiers.ALT == true; end;
    _G.IsControlKeyDown = function() return M.world.modifiers.CTRL == true; end;
    _G.IsShiftKeyDown = function() return M.world.modifiers.SHIFT == true; end;
    _G.IsMetaKeyDown = function() return M.world.modifiers.META == true; end;
    --- A list view as far as Blizzard_SharedXML/Shared/Scroll/ScrollBoxListView.lua turns an element
    --- into a frame: SetElementInitializer is SetElementFactory over one template, as there. **Frames
    --- are kept by template**, as the client's frame factory keeps a pool per template
    --- (Blizzard_SharedXMLBase/FrameFactory.lua): Acquire takes one of the template the element factory
    --- names, or builds one by `world.templates`, and Release puts it back with that template's. As
    --- there, Acquire gives the frame `GetElementData` (AssignAccessors) and holds its initializer, which
    --- InvokeInitializers runs once the box has acquired every new frame; Release takes both away. The
    --- box is the spec's.
    _G.CreateScrollBoxListLinearView = function()
        local view, pools, initializers = {}, {}, {};
        function view:SetElementFactory(elementFactory)
            self.elementFactory = elementFactory;
        end
        function view:SetElementExtentCalculator(elementExtentCalculator)
            self.elementExtentCalculator = elementExtentCalculator;
        end
        --- The pixels an element is set in by, asked of its elementData (`ScrollBoxListLinearView`).
        function view:SetElementIndentCalculator(elementIndentCalculator)
            self.elementIndentCalculator = elementIndentCalculator;
        end
        function view:SetElementInitializer(frameTemplateOrFrameType, initializer)
            self:SetElementFactory(function(factory, elementData)
                factory(frameTemplateOrFrameType, initializer);
            end);
        end
        function view:Acquire(elementData)
            local frame;
            self.elementFactory(function(frameTemplateOrFrameType, initializer)
                local pool = pools[frameTemplateOrFrameType];
                frame = pool and table.remove(pool);
                if (not frame) then
                    local build = M.world.templates[frameTemplateOrFrameType];
                    if (not build) then
                        error("no stand-in for the template " .. tostring(frameTemplateOrFrameType) .. " in world.templates", 0);
                    end
                    frame = build();
                    frame.template = frameTemplateOrFrameType;
                    frame.view = self;
                end
                function frame:GetElementData()
                    return elementData;
                end
                initializers[frame] = initializer;
            end, elementData);
            return frame;
        end
        function view:Release(frame)
            if (frame.view ~= self) then
                error("a frame this view did not acquire was released to it", 2);
            end
            frame.GetElementData = nil;
            initializers[frame] = nil;
            pools[frame.template] = pools[frame.template] or {};
            table.insert(pools[frame.template], frame);
        end
        function view:InvokeInitializers()
            for frame, initializer in pairs(initializers) do
                initializer(frame, frame:GetElementData());
            end
            wipe(initializers);
        end
        return view;
    end;
    -- A grid is a linear view as far as the frames it hands out go: the cells' places are the client's.
    _G.CreateScrollBoxListGridView = function()
        return CreateScrollBoxListLinearView();
    end;
    -- Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua: the alignments, which are the entries a caller of
    -- ScrollToElementData reads, and what FullUpdate is told to lay out at once by. The scroll offsets
    -- there (ScrollBegin, ScrollEnd) are made from MathUtil.Epsilon, which the shim has no use for.
    _G.ScrollBoxConstants = { AlignBegin = 0, AlignCenter = .5, AlignEnd = 1, AlignNearest = -1, UpdateImmediately = true };
    -- Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua, less the scroll bar: nothing scrolls here.
    _G.ScrollUtil = {
        InitScrollBoxListWithScrollBar = function(scrollBox, scrollBar, scrollBoxView)
            scrollBox:Init(scrollBoxView);
        end,
    };

    _G.ReloadUI = function() M.world.reloadedUI = true; end;
end

--- Reads the bundled libraries. They are ordinary Lua files with no addon arguments -- `LibStub`
--- puts itself in `_G` and the rest find it there -- so they load ahead of the addon and outside
--- `loadAddon`, which exists to hand a file the two arguments `local _, DebindPrivate = ...` wants.
function M.loadLibs(root, files)
    for i = 1, #files do
        local path = root .. "/" .. files[i];
        local chunk, err = loadfile(path);
        if (not chunk) then
            error("failed to load " .. path .. ": " .. tostring(err), 0);
        end
        chunk();
    end
end

--- Cuts the `--@debug@` blocks out, which is what the packager does on the way to a release. The one
--- that matters most is in `Constants.lua`: `Constants.DEBUG` stops being true, and every
--- `if (DEBUG)` in the addons changes answer with it.
---
--- **Only the stripping half is here.** The packager also uncomments `--[===[@non-debug@ ... ]===]`.
--- A file that carried one would make this no faithful stand-in, and the shipped pass would lie.
local function stripDebugBlocks(src)
    -- **`loadfile` skips a UTF-8 BOM and `load` does not.** `Debind.lua` carries one, so the
    -- shipped pass died on line 1 of the first file it read while the ordinary pass had never
    -- noticed. The game reads files the way `loadfile` does.
    src = src:gsub("^\239\187\191", "");
    local out, skipping = {}, false;
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        if (line:match("^%s*%-%-@debug@%s*$")) then
            skipping = true;
        elseif (line:match("^%s*%-%-@end%-debug@%s*$")) then
            skipping = false;
        elseif (not skipping) then
            out[#out + 1] = line;
        end
    end
    return table.concat(out, "\n");
end

--- `stripDebugBlocks`' output by path, made once per run. Every spec loads the addons afresh, so
--- without this the shipped pass cut the same files again for each of them, and that line walk in
--- Lua cost it about three seconds a run.
local shippedSource = {};

--- 애드온 파일들을 순서대로 로드하고 애드온 private 테이블을 돌려준다.
---
--- `addon` is optional and exists for the companion addons. `DebindStorage` is a **second** addon
--- with its own table, so its files cannot be loaded into Debind's; the caller builds the table
--- the game would have given it (with `DebindPrivate` on it, the way the real handshake does) and
--- passes it in here.
---
--- `opts.shipped` reads the shape a user gets rather than the one in the working tree, and
--- `opts.readFile` is how it gets the bytes (`run.lua`).
function M.loadAddon(root, files, addon, opts)
    addon = addon or { L = setmetatable({}, { __index = function(_, k) return k; end }) };
    opts = opts or {};
    for i = 1, #files do
        local path = root .. "/" .. files[i];
        local chunk, err;
        if (opts.shipped) then
            local src = shippedSource[path];
            if (not src) then
                src = opts.readFile(path);
                if (not src) then
                    error("failed to read " .. path, 0);
                end
                src = stripDebugBlocks(src);
                shippedSource[path] = src;
            end
            chunk, err = loadstring(src, "@" .. path);
        else
            chunk, err = loadfile(path);
        end
        if (not chunk) then
            error("failed to load " .. path .. ": " .. tostring(err), 0);
        end
        chunk("Debind", addon);
    end
    return addon;
end


--------------------------------------------------------------------------------
-- Globals this stand-in never answered
--------------------------------------------------------------------------------

--- **A global the shim forgot reads as `nil`, and nothing about that is loud.** `SLASH_CAST1` was
--- missing, so `MacroTextEntryOf` built its body around a nil, and the spec that looked for the
--- spell name inside that body found it and passed. What eventually said so was CI running lua5.1,
--- where `%s` refuses a nil -- which is luck rather than a check. Had the value flowed anywhere
--- other than a `format`, the specs would still be certifying a body the game would never produce.
---
--- So every read of a name nothing defined is recorded here and the runner fails on the list.
---
--- **The read itself is left alone.** Asking whether a global is there is an ordinary thing for an
--- addon to do, and an `__index` that raised would turn feature detection into a crash.
---
--- **Each exemption is a signature saying the specs are meant to run without that value.** A name
--- added here without a reason beside it is the hole this whole mechanism exists to close.
local ALLOWED_ABSENT = {
    -- Set by the addon itself while it loads, so they read nil right up until they do not. Every
    -- one is reached back through `_G` by another of our own files.
    DebindPublic = true, DebindPrivate = true, DebindUIDoor = true, DebindVars = true, DebindUIVars = true,
    DebindUIVars2 = true,
    DebindVarsPerChar = true,
    DebindStorageVars = true, DebouncePublic = true, DebounceVars = true,
    DebounceVarsPerChar = true, Debounce_CompartmentFunc = true, DebindStorage = true,

    -- Asked as "is that addon installed". No is the answer these specs want.
    Clique = true, Grid2 = true, Grid2Options = true, ClickCastFrames = true,
    DevTool = true, ViragDevTool_AddData = true, LibStub = true,
    -- Clique's saved variables, read whenever it is loaded; a spec that wants profiles stands them up.
    CliqueDB3 = true,
    -- The development bench. The bench specs stand it up themselves; every other spec runs Debind
    -- the way it runs without the bench installed. Its saved variables are not here: the bench asks
    -- for them with `rawget`.
    DebindBench = true,

    -- The same question in HealBot's shape. It offers no table to hold, so what
    -- `AttachPackHooks` asks for is the function it hooks, and the spec that exercises that door
    -- stands both of these up itself.
    HealBot_Action_RegisterUnitEvents = true, HealBot_Emerg_Button = true,

    -- **Blizzard's own unit frames, and there are none here.** `FrameRegistry` names them to
    -- register click-casting on; a spec that wants a unit frame builds its own.
    PlayerFrame = true, TargetFrame = true, TargetFrameToT = true,
    FocusFrame = true, FocusFrameToT = true, PetFrame = true,
    Boss1TargetFrame = true, Boss2TargetFrame = true, Boss3TargetFrame = true,
    Boss4TargetFrame = true, Boss5TargetFrame = true,
    -- The boss frames 12.2.0 brought. A client without them is one of the two answers, and
    -- `bosscovers_spec` stands the container up itself.
    BossFrameContainer = true,

    -- **The pet battle UI, which a client may not load.** The stamp asks for it once a battle
    -- opens (`StampPetBattleButtons`); `actionbutton_spec` opens one without it and then stands it up.
    PetBattleFrame = true,

    -- **Absent is one of the two answers, and the addon asks.** `issecretvalue` arrived in 12.1
    -- and every read of it is behind `if (issecretvalue and ...)`. Running without it is running
    -- the 12.0 branch, which the TOC still loads on.
    issecretvalue = true,

    -- `_ENV` is 5.2's and this runs on 5.1, so it is absent here the way it is absent in the
    -- game. `restricted.lua` asks for it by presence before it reaches for `setfenv`.
    _ENV = true,


    -- **A fixture, and the one name here that is meant to be missing.** `describe_spec` and the
    -- emission fixture both bind `PETNOSUCHCOMMAND` on purpose: a pet command the client has no
    -- slash command for is the case `SetBindingAttributes` has to refuse, and the way to be in it
    -- is to name one that does not exist.
    --
    -- **Exempted by its exact name and not by an `^SLASH_` prefix.** A prefix would have covered
    -- `SLASH_CAST1` too, which is the very miss this whole mechanism was built for -- the guard
    -- would have been shaped so that it could not catch the thing that made it necessary. Only one
    -- name is built by concatenation in practice, so there is nothing a prefix buys.
    SLASH_PETNOSUCHCOMMAND1 = true,

    -- The one past the last string of a command: `MacroIcons.lua` counts up until there is none, as the
    -- client does.
    SLASH_CAST5 = true, SLASH_USE3 = true, SLASH_CASTSEQUENCE3 = true, SLASH_CASTRANDOM3 = true,
    SLASH_USERANDOM3 = true,

    -- **The same shape, for a binding command the client does not name.** `convert_spec` converts a
    -- retired `COMMAND` whose `BINDING_NAME_*` is missing, which is what a command from an older
    -- build or another locale looks like; the conversion has to fall back to the command itself.
    BINDING_NAME_ZZZUNKNOWNCOMMAND = true,
    -- The same, of a command out of a shared string that holds markup.
    ["BINDING_NAME_|cffff0000x|r"] = true,

    -- **The catalog's two probes for something the client does not have.** A binding whose category names
    -- no global is filed under the category itself (`catalogsources_spec`), and a pet command whose slash
    -- command the game did not register is not offered, which is the failure the pet table is guarded
    -- against.
    BINDING_HEADER_NOSUCH = true,
    SLASH_PET_ASSIST1 = true,
};

local _absent = {};

--- Starts recording. The runner calls it straight after `install()`.
function M.watchGlobals()
    local previous = getmetatable(_G);
    setmetatable(_G, {
        __index = function(_, key)
            if (type(key) == "string" and not ALLOWED_ABSENT[key]) then
                _absent[key] = true;
            end
            if (previous and previous.__index) then
                return previous.__index(_G, key);
            end
            return nil;
        end,
    });
end

--- The names that were read while nothing defined them, sorted. Empty is the passing answer.
function M.absentGlobals()
    local names = {};
    for name in pairs(_absent) do
        names[#names + 1] = name;
    end
    table.sort(names);
    return names;
end

return M;
