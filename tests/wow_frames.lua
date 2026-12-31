-- The frame shell and the secure-handler recorder, the two things the emission golden rests on
-- (`going-headless-outside-the-ui.md` §6).
--
-- **Neither of these interprets anything.** A snippet body handed to `SecureHandlerExecute` is
-- recorded as the string it is and never run, which is why the golden could stand up before there
-- was anything that could run one. What does run them is `tests/restricted.lua`, and it runs **this
-- recording** -- so what it ends up holding is what the game would have built, rather than a second
-- copy of the setup written out by hand.
--
-- The frame shell is here because `Debind.lua`, `SecureBindings.lua` and the rest build frames when
-- they are read. §6 said to look at it again once `BuildBindingPlan` no longer met a frame; the
-- answer is that it stays -- `StampBinding` still builds delegate frames, and both the interpreter
-- and the click-cast registration specs need real ones to key their tables by.

local M = {};

-- Captured at load, before `wow_shim` swaps the global out for the positional stand-in. Nothing
-- here formats a client string, so the stock one is the right one and stays right whatever the
-- shim does to `format` afterwards.
local sformat = string.format;
local sfind = string.find;
local slower = string.lower;

---------------------------------------------------------------------------
-- The recorder
---------------------------------------------------------------------------

--- Everything that has ever crossed to the secure side, in the order it crossed. One entry per
--- call; `body` is the snippet source verbatim where there is one.
---
--- **It records from the first line of the first file and never stops.** Two readers want
--- different windows onto it and neither wants the other's:
---
---   the emission golden   one rebuild, from a mark. Loading the addon emits a few hundred lines
---                         of setup no rebuild repeats, and a golden carrying those would move
---                         whenever an unrelated file gained a `SetAttribute` at load
---   the interpreter       **everything**, load included. What it runs is the recording itself,
---                         so the environment it ends up with is the one the game would have --
---                         rather than a second copy of the setup written out here, which is the
---                         one thing that could drift
local recorder = { entries = {} };
M.recorder = recorder;

--- `frame` and `ref` are the objects behind the labels, and **only the interpreter reads them**.
--- The golden renders `kind`, `target`, `name` and `body` and nothing else, so carrying a table
--- here cannot move it.
local function record(kind, target, name, body, frame, ref)
    recorder.entries[#recorder.entries + 1] = {
        kind = kind,
        target = target,
        name = name,
        body = body,
        frame = frame,
        ref = ref,
    };
end
M.record = record;

--- The override bindings in force right now, keyed by the key they are on.
---
--- **The recording cannot answer this one.** Every other call crosses once and a reader walks the
--- entries back; an override is *state* -- put on by one rebuild and taken off by the next -- and
--- the question `GetBindingAction` answers is what is in force now, not what once crossed. So it
--- is kept here beside the recording rather than derived from it.
---
--- **Both sides write here, because in the game both sides write the same table.** The insecure
--- side only ever clears (`UpdateBindings.lua`, the prologue); every set comes from the restricted
--- `SetBindingClick`/`SetBinding`, which is why `restricted.lua` takes this table as its own
--- `interp.bindings` instead of keeping a second one. `owner` is the frame that would own the
--- override in game, so a clear takes its own and leaves everyone else's.
local overrides = {};
M.overrides = overrides;

--- The wrapper chains standing on each frame's scripts, **outermost first**.
---
--- **State, like `overrides` above, and for the same reason.** The recording says a wrap once
--- crossed; what a leave has to know is which wrappers are on the frame *now*, after everything
--- that has been unwrapped since. `SecureHandlerWrapScript` pushes onto the front and
--- `SecureHandlerUnwrapScript` takes the front off, which is the client's own order.
---
--- Recording the calls was enough for as long as nothing here ran one. It stopped being enough
--- with the reassembly: a body that takes another addon's wrappers off and replays them can only
--- be measured against a chain that behaves like the client's.
local wrappers = setmetatable({}, { __mode = "k" });

--- The chain on one script, outermost first, or nil where nothing has wrapped it.
function M.wrapperChain(frame, script)
    local byScript = wrappers[frame];
    return byScript and byScript[script];
end

--- What the game reports the key is bound to, or `nil` where no override holds it. The two shapes
--- are the two calls that make one: a click override answers `CLICK <button>:<mousebutton>`, and a
--- command override answers the command verbatim.
function M.overrideAction(key)
    local entry = overrides[key];
    if (not entry) then return nil; end
    if (entry.command) then return entry.command; end
    return sformat("CLICK %s:%s", entry.buttonName, entry.mouseButton or "LeftButton");
end

--- Everything recorded so far, oldest first. The interpreter's window.
--- Puts the recorder, the overrides and the anonymous-frame counter back where they start.
---
--- **The counter is the reason this exists.** A frame the addon does not name is labelled
--- `<Frame#N>` off a running number, and the emission golden records those labels -- so a spec
--- that stood a frame up before the golden's rebuild shifted every one of them, and the failure
--- read as "the emission moved" when nothing about the addon had. `run.lua` calls this between
--- specs, which is the harness half of giving each one a clean addon (§10-1).
--- The attribute drivers standing now, `frame -> attribute -> values`. **State, like the overrides**:
--- the beat asks which one carries it (`restricted.lua`'s `Interp:beat`), and the recording only
--- says what was registered and taken off in which order.
local attributeDrivers = setmetatable({}, { __mode = "k" });
M.attributeDrivers = attributeDrivers;

--- The methods hooked for every frame of a type, with what stood there before. **Taken off by
--- `reset`**: the method tables outlive a spec, and a hook left on would run an addon that is gone.
local sharedHooks = {};

function M.reset()
    recorder.entries = {};
    for i = #sharedHooks, 1, -1 do
        local hook = sharedHooks[i];
        hook.methods[hook.name] = hook.was;
        sharedHooks[i] = nil;
    end
    for frame in pairs(attributeDrivers) do attributeDrivers[frame] = nil; end
    for key in pairs(overrides) do overrides[key] = nil; end
    for frame in pairs(wrappers) do wrappers[frame] = nil; end
    M.layoutGroupHeader = nil;
    M.managerPass = nil;
    M.__clearUpdating();
    -- `SecureStateDriverManager` and the other frames `install` stands up are not cleared here:
    -- `resetWorld` runs `install` again before every spec, so each spec gets new ones.
    M.__clearTimers();
    M.__clearListeners();
    M.__resetAnon();
end

function M.all()
    return recorder.entries;
end

--- Everyone listening for something, so `fireEvent` has a list to walk.
---
--- **Cleared by `reset`, and finding out why cost an afternoon.** Every spec gets its own addon,
--- so every spec builds its own `EventFrame`; a list that survived the reset would hand the next
--- spec's event to the previous spec's frame, whose `DebindPrivate` never had `InitDB` run on it.
--- The symptom was `RunLegacyMigration` indexing a nil `db` -- which reads exactly like "the login
--- path does not work headless" and is nothing of the kind.
local listening = {};

--- Sends one event to every frame registered for it, the way the client does.
---
--- **`RegisterEvent` was kept and never delivered against.** The membership has been recorded and
--- readable since the shell was written, so a spec could ask *whether* the addon listens for
--- something -- and nothing could make it hear one. `Events.lua`'s handlers had therefore never run
--- headless at all, and everything they do was out of reach for a reason one function long.
---
--- **The list is taken before any of it runs.** A handler that registers or unregisters while this
--- one is going out must not change who gets *this* event, which is the client's own rule.
function M.fireEvent(event, ...)
    local listeners = {};
    for i = 1, #listening do
        local frame = listening[i];
        if (frame.__events[event]) then listeners[#listeners + 1] = frame; end
    end
    for i = 1, #listeners do
        local script = listeners[i]:GetScript("OnEvent");
        if (script) then script(listeners[i], event, ...); end
    end
    return #listeners;
end

--- Reached by `M.reset`, which is written above this upvalue.
function M.__clearListeners()
    for i = #listening, 1, -1 do listening[i] = nil; end
end

--- Reached by `RegisterEvent`, for the same reason.
function M.__listen(frame)
    for i = 1, #listening do
        if (listening[i] == frame) then return; end
    end
    listening[#listening + 1] = frame;
end

--- Where the recording stands. Hand it back to `since` to get what happened after it.
function M.mark()
    return #recorder.entries;
end

--- What crossed after `mark`, as a list of its own.
function M.since(mark)
    local out = {};
    for i = mark + 1, #recorder.entries do
        out[#out + 1] = recorder.entries[i];
    end
    return out;
end

---------------------------------------------------------------------------
-- The frame shell
---------------------------------------------------------------------------

--- **Each widget type answers only what the client's type of that name has**, through the client's own
--- chain: what every frame and region has (ScriptRegion), then a frame's or a region's, then the type's.
--- `tools/check-shell-methods.js` holds every table against the client's API documentation. A shell
--- where every type answered every method let a call on the wrong type pass headless and raise in the
--- game, the way a stand-in method the client does not have once took a panel down.
local function extending(base)
    return setmetatable({}, { __index = base });
end
local scriptRegionMethods = {};
local frameMethods = extending(scriptRegionMethods);
local regionMethods = extending(scriptRegionMethods);
local buttonMethods = extending(frameMethods);
local checkButtonMethods = extending(buttonMethods);
function checkButtonMethods:SetChecked(checked) self.__checked = checked and true or false; end
function checkButtonMethods:GetChecked() return self.__checked == true; end
local WIDGET_METHODS = {
    Frame = frameMethods,
    Button = buttonMethods,
    CheckButton = checkButtonMethods,
    EditBox = extending(frameMethods),
    ScrollFrame = extending(frameMethods),
    Texture = extending(regionMethods),
    FontString = extending(regionMethods),
};
--- Blizzard's intrinsics, which the client builds on the type they name in XML.
local INTRINSICS = { DropdownButton = "Button", EventFrame = "Frame" };
M.WIDGET_METHODS, M.INTRINSICS = WIDGET_METHODS, INTRINSICS;

--- By the type's name lowered: the client takes `CreateFrame("FRAME")` as a Frame (Blizzard's own
--- `CallbackRegistry.lua` spells it that way), and `GetObjectType` answers the name as the client
--- writes it.
local widgetMetas, widgetNames, widgetIsRegion = {}, {}, {};
local function extends(methods, base)
    while (methods) do
        if (methods == base) then
            return true;
        end
        local meta = getmetatable(methods);
        methods = meta and meta.__index;
    end
    return false;
end
for widgetType, methods in pairs(WIDGET_METHODS) do
    local key = slower(widgetType);
    widgetMetas[key] = { __index = methods };
    widgetNames[key] = widgetType;
    widgetIsRegion[key] = extends(methods, regionMethods);
end
for intrinsic, widgetType in pairs(INTRINSICS) do
    local key = slower(intrinsic);
    widgetMetas[key] = widgetMetas[slower(widgetType)];
    widgetNames[key] = intrinsic;
    widgetIsRegion[key] = widgetIsRegion[slower(widgetType)];
end

--- What `GetName()` answers for a frame the addon did not name. The game answers nil there, and so
--- does this -- but the recorder still has to say which frame a call landed on, so it falls back
--- to a per-frame label. A `table.tostring` address would be a different string on every run and
--- the golden would never hold still.
local function label(frame)
    return frame.__name or frame.__label;
end
M.label = label;

local _nextAnon = 0;

--- Reached by `M.reset` above, which is declared before this upvalue exists.
function M.__resetAnon()
    _nextAnon = 0;
end

--- A frame with nothing recorded and no number taken. `newFrame` is what a `CreateFrame` call builds;
--- a template's own children are built here, since the template made them and no code of anybody's
--- did, and a recording or a shifted `<Frame#N>` would say otherwise.
local function shell(frameType, name, parent, template, frameLabel)
    -- A type the shell has no table for is a type nobody has checked against the client yet.
    local key = type(frameType) == "string" and slower(frameType) or nil;
    local meta = key and widgetMetas[key];
    if (not meta) then
        error("no stand-in for the widget type " .. tostring(frameType) .. " in wow_frames.lua's WIDGET_METHODS", 3);
    end
    local frame = setmetatable({}, meta);
    frame.__frameType = widgetNames[key];
    frame.__name = name;
    frame.__label = frameLabel;
    frame.__parent = parent;
    frame.__template = template;
    frame.__attributes = {};
    frame.__scripts = {};
    -- The template hangs `SecureUnitButton_OnClick` on the frame in XML, and that identity is
    -- how the registry tells a unit button from a cast button.
    if (template and sfind(template, "SecureUnitButtonTemplate", 1, true)) then
        frame.__scripts.OnClick = _G.SecureUnitButton_OnClick;
    end
    frame.__events = {};
    frame.__children = {};
    -- A region (a FontString, a Texture) is handed back by the client from `GetRegions`, never from
    -- `GetChildren`.
    if (parent and parent.__children and not widgetIsRegion[key]) then
        parent.__children[#parent.__children + 1] = frame;
    end
    -- The bench's windows title themselves through it, and it is the one part of the template they
    -- reach (`BaseBasicFrameTemplate` in `Blizzard_UIPanelTemplates`, a FontString).
    if (template and sfind(template, "BasicFrameTemplate", 1, true)) then
        frame.TitleText = shell("FontString", nil, frame, nil, label(frame) .. ".TitleText");
    end
    return frame;
end

local function newFrame(frameType, name, parent, template)
    _nextAnon = _nextAnon + 1;
    local frame = shell(frameType, name, parent, template, sformat("<%s#%d>", frameType or "Frame", _nextAnon));
    record("CreateFrame", label(frame), template, nil, frame);
    return frame;
end
M.newFrame = newFrame;

function scriptRegionMethods:GetName() return self.__name; end
function scriptRegionMethods:GetObjectType() return self.__frameType; end
function scriptRegionMethods:GetParent() return self.__parent; end
function frameMethods:GetChildren() return unpack(self.__children); end
function scriptRegionMethods:SetForbidden() self.__forbidden = true; end
function scriptRegionMethods:IsForbidden() return self.__forbidden == true; end
function scriptRegionMethods:IsProtected() return true, true; end
function scriptRegionMethods:IsAnchoringRestricted() return false; end
function scriptRegionMethods:HasAccessConstraints() return false; end
function scriptRegionMethods:HasAnyForbiddenAspects() return self.__forbidden == true; end
function scriptRegionMethods:IsObjectType(objectType) return slower(self.__frameType) == slower(objectType); end

--- **Recorded, and every frame, not only the driver.** `SetBindingAttributes` stamps the click
--- frame and its delegates, and those attributes are half of what a rebuild produces -- a golden
--- that watched only the driver would not notice a spell name going out under the wrong button.
---
--- The frame's own `OnAttributeChanged` runs before it returns, as the client's does: Blizzard's
--- registry (`blizzard/CallbackRegistry.lua`) reads back what its handler wrote.
function frameMethods:SetAttribute(name, value)
    self.__attributes[name] = value;
    record("SetAttribute", label(self), name, value, self);
    M.groupHeaderTouched(self, name);
    local onAttributeChanged = self.__scripts.OnAttributeChanged;
    if (onAttributeChanged) then
        onAttributeChanged(self, name, value);
    end
end

--- **A group header lays itself out on `OnShow` and on an attribute written while it shows**
--- (`SecureGroupHeaders.xml`, `SecureGroupHeader_OnAttributeChanged`). The layout is the
--- interpreter's to run, since what it writes on the children runs their wrapped bodies; it sets
--- `M.layoutGroupHeader`. Nil is a spec that stood no interpreter up, where nothing could run them.
function M.groupHeaderTouched(frame, name)
    if (M.layoutGroupHeader and frame.__shown and frame.__template
            and sfind(frame.__template, "SecureGroupHeaderTemplate", 1, true)
            and (name == nil or not sfind(name, "^_") and not sfind(name, "^child")
                and not sfind(name, "^frameref%-"))) then
        M.layoutGroupHeader(frame);
    end
end

function frameMethods:GetAttribute(name) return self.__attributes[name]; end

--- The frames that get `OnUpdate`, each in the place it came to get it.
---
--- **The order inside a frame is the reverse of that** (measured in the game, 2026-10-10 and
--- 2026-12-31): a frame that came to get its `OnUpdate` later runs earlier. A frame gets it while it
--- has the script and is not hidden, and loses its place when either stops holding.
local updating, updateSeq = {}, 0;

local function settleUpdating(frame)
    local runs = frame.__scripts.OnUpdate ~= nil and frame.__shown ~= false;
    if (runs and not frame.__updateSeq) then
        updateSeq = updateSeq + 1;
        frame.__updateSeq = updateSeq;
        updating[#updating + 1] = frame;
    elseif (not runs and frame.__updateSeq) then
        frame.__updateSeq = nil;
        for i = #updating, 1, -1 do
            if (updating[i] == frame) then
                table.remove(updating, i);
            end
        end
    end
end

--- Reached by `M.reset`, which is written above this upvalue.
function M.__clearUpdating()
    for i = #updating, 1, -1 do
        updating[i].__updateSeq = nil;
        updating[i] = nil;
    end
    updateSeq = 0;
end

--- One rendered frame: every `OnUpdate` once, the frame that came to get it last going first.
--- **The list is taken before any of it runs**, so a script put on or taken off meanwhile changes
--- the next frame and not this one.
function M.runFrame(elapsed)
    local order = {};
    for i = 1, #updating do
        order[i] = updating[i];
    end
    table.sort(order, function(a, b) return a.__updateSeq > b.__updateSeq; end);
    for i = 1, #order do
        local script = order[i].__scripts.OnUpdate;
        if (script and order[i].__updateSeq) then
            script(order[i], elapsed);
        end
    end
end

function scriptRegionMethods:SetScript(script, handler)
    self.__scripts[script] = handler;
    if (script == "OnUpdate") then
        settleUpdating(self);
    end
end
--- **A wrapped script answers its wrapper and never the handler under it**, as the client's does:
--- `SecureHandlerWrapScript` puts a function of its own on with `SetScript`.
function scriptRegionMethods:GetScript(script)
    local chain = M.wrapperChain(self, script);
    if (chain and chain[1]) then
        return chain[1].handler;
    end
    return self.__scripts[script];
end
--- **A hook runs after the handler already there, with the same arguments**, as the client's does; with
--- none there it becomes the handler. Answered by `GetScript` as the chain, which is what a spec firing
--- the script needs, and what a wrapper going on over it finds. The kit holds that against the client
--- (`!!DebindBench/Kit/Cases/Pull.lua`).
---
--- **Over a wrapper it goes with that wrapper**: `SecureHandlerUnwrapScript` puts back with
--- `SetScript` the handler the wrapper found, which the hook is no part of.
--- `Interp:runWrapped` runs the ones still standing.
function scriptRegionMethods:HookScript(script, handler)
    local chain = M.wrapperChain(self, script);
    if (chain and chain[1]) then
        chain[1].hooks = chain[1].hooks or {};
        table.insert(chain[1].hooks, handler);
        return;
    end
    local before = self.__scripts[script];
    if (before == nil) then
        self.__scripts[script] = handler;
        return;
    end
    self.__scripts[script] = function(...)
        before(...);
        handler(...);
    end;
end

--- The frame goes in the frame slot, so a spec can find the one listening for an event and run
--- its handler alone, where `fireEvent` would run every addon's.
function frameMethods:RegisterEvent(event)
    M.__listen(self);
    self.__events[event] = true;
    record("RegisterEvent", label(self), event, nil, self);
end

function frameMethods:RegisterUnitEvent(event, unit)
    self.__events[event] = unit or true;
    record("RegisterUnitEvent", label(self), event, unit);
end

function frameMethods:UnregisterEvent(event)
    self.__events[event] = nil;
    record("UnregisterEvent", label(self), event);
end

function frameMethods:UnregisterAllEvents()
    for k in pairs(self.__events) do self.__events[k] = nil; end
end

function frameMethods:IsEventRegistered(event) return self.__events[event] ~= nil; end

function buttonMethods:RegisterForClicks(...) self.__clicks = { ... }; end
--- Kept rather than dropped with the other setters, because the addon puts it back when another
--- addon turns it off and a spec has to be able to see that it did.
function scriptRegionMethods:EnableMouseWheel(on) self.__mouseWheel = on and true or false; end

--- Clicking a shell does nothing. What a click would reach is the restricted side, and that is the
--- one thing this file does not stand in for.
function buttonMethods:Click() end

function scriptRegionMethods:Show()
    local was = self.__shown;
    self.__shown = true;
    settleUpdating(self);
    if (not was) then
        M.groupHeaderTouched(self);
    end
end
function scriptRegionMethods:Hide()
    self.__shown = false;
    settleUpdating(self);
end
function scriptRegionMethods:IsShown() return self.__shown and true or false; end
function scriptRegionMethods:IsVisible() return self.__shown and true or false; end
function scriptRegionMethods:SetShown(shown)
    self.__shown = shown and true or false;
    settleUpdating(self);
end

--- **Recorded, unlike a template's own region**: the call is the code's. Its parent is the frame, as
--- `GetParent` answers in the client.
function frameMethods:CreateTexture() return newFrame("Texture", nil, self); end
function frameMethods:CreateFontString() return newFrame("FontString", nil, self); end

--- **Kept, because a cover is judged by where it was put** (`bosscovers_spec`): whose child a frame is,
--- which frame it is sized over, at what level, and whether the pointer goes on to what is under it.
function scriptRegionMethods:SetParent(parent)
    local was = self.__parent;
    if (was and was.__children) then
        for i = #was.__children, 1, -1 do
            if (was.__children[i] == self) then
                table.remove(was.__children, i);
            end
        end
    end
    self.__parent = parent;
    if (parent and parent.__children and not widgetIsRegion[slower(self.__frameType)]) then
        parent.__children[#parent.__children + 1] = self;
    end
end
function scriptRegionMethods:ClearAllPoints() self.__over = nil; end
function scriptRegionMethods:SetAllPoints(over) self.__over = over or self.__parent; end
function scriptRegionMethods:SetPropagateMouseMotion(on) self.__propagatesMotion = on and true or false; end
function frameMethods:SetFrameLevel(level) self.__level = level; end

--- Geometry and looks. Nothing headless asks a shell where it ended up or how it is drawn, so these
--- keep no state; the day one does, the answer has to be built rather than guessed at.
local function noop() end
local function noops(methods, names)
    for _, name in ipairs(names) do
        methods[name] = noop;
    end
end
noops(scriptRegionMethods, {
    "SetPoint", "SetSize", "SetWidth", "SetHeight", "EnableMouse", "SetAlpha", "SetScale",
});
noops(frameMethods, {
    "SetFrameStrata", "SetClampedToScreen", "SetToplevel", "SetMovable", "SetHitRectInsets",
    "RegisterForDrag",
});
noops(buttonMethods, { "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetText", "SetEnabled" });
noops(WIDGET_METHODS.EditBox, { "SetText", "SetEnabled", "SetJustifyH", "SetTextColor" });
noops(WIDGET_METHODS.ScrollFrame, { "SetScrollChild" });
noops(regionMethods, { "SetVertexColor", "SetDrawLayer" });
noops(WIDGET_METHODS.Texture, {
    "SetTexture", "SetAtlas", "SetVertTile", "SetTexCoord", "SetBlendMode", "SetDesaturated", "SetColorTexture",
});
noops(WIDGET_METHODS.FontString, { "SetText", "SetJustifyH", "SetTextColor", "SetMaxLines", "SetWordWrap" });

function frameMethods:GetFrameLevel() return self.__level or 1; end
function scriptRegionMethods:GetRect() return 0, 0, 100, 100; end
function scriptRegionMethods:GetWidth() return 100; end
function scriptRegionMethods:GetHeight() return 100; end
function scriptRegionMethods:GetEffectiveScale() return 1; end

---------------------------------------------------------------------------
-- Installing the globals
---------------------------------------------------------------------------

function M.install()
    _G.UIParent = newFrame("Frame", "UIParent");

    --- Blizzard's own driver frame. The addon only ever registers events on it and sets
    --- `updatetime`, and both of those are answers the golden wants, so the shell records them
    --- like any other frame.
    ---
    --- **Its timer is transcribed from `SecureStateDriver.lua`**: any event puts it to 0, and an
    --- `OnUpdate` that finds it run out starts it again from `updatetime` and runs the pass. The
    --- frame starts hidden and is shown by the first driver or unit watch anyone registers, which is
    --- where it comes to get its `OnUpdate` (`runFrame`). **What a pass does is the interpreter's**,
    --- since it writes on protected frames and runs their bodies: a spec sets `M.managerPass`.
    local manager = newFrame("Frame", "SecureStateDriverManager");
    _G.SecureStateDriverManager = manager;
    local timer = 0;
    manager.__shown = false;
    manager.__scripts.OnEvent = function() timer = 0; end
    manager.__scripts.OnUpdate = function(_, elapsed)
        timer = timer - elapsed;
        if (timer <= 0) then
            timer = manager.__attributes.updatetime or 0.2;
            if (M.managerPass) then
                M.managerPass();
            end
        end
    end

    --- The game menu, hidden, as it is until the player opens it. The window's door will not open over
    --- it (`Public.lua`).
    _G.GameMenuFrame = newFrame("Frame", "GameMenuFrame");

    _G.CreateFrame = function(frameType, name, parent, template)
        return newFrame(frameType, name, parent, template);
    end

    --- The client's own unit frames, which this addon registers on rather than replaces.
    ---
    --- **Only the two the walk cannot survive without.** `UpdateBlizzardFrames` guards every plain
    --- global with `if (frame)`, so `PlayerFrame` and the rest being absent is a client where those
    --- frames do not exist -- a real answer. The party container is different: it is **indexed**
    --- (`PartyFrame["MemberFrame"..i]`), so an absent one raises rather than degrading, and
    --- `MAX_BOSS_FRAMES` sizes a loop.
    ---
    --- A spec that wants the walk to actually find something puts frames in here itself. What this
    --- buys is that reaching the walk at all stops being an error.
    _G.PartyFrame = {};
    _G.MAX_BOSS_FRAMES = 5;

    --- **Identity is all these two are for.** `FrameRegistry` compares a frame's parent's `OnEvent`
    --- against them to tell a group header from any other parent, so what matters is that each is
    --- one distinct value that nothing else in the shell shares. The client's own bodies drive the
    --- header, which nothing headless does.
    _G.SecureGroupHeader_OnEvent = function() end
    _G.SecureGroupPetHeader_OnEvent = function() end
    _G.SecureHandlerExecute = function(frame, body)
        record("Execute", label(frame), nil, body, frame);
    end
    -- **The header comes along.** A wrapped script runs in the header's environment with `self`
    -- set to the wrapped frame, so an interpreter that only knew the frame could not tell which
    -- environment the body belongs to.
    _G.SecureHandlerWrapScript = function(frame, script, header, preBody, postBody)
        record("WrapScript", label(frame), script, preBody, frame, header);
        if (postBody) then
            record("WrapScriptPost", label(frame), script, postBody, frame, header);
        end
        local byScript = wrappers[frame];
        if (not byScript) then
            byScript = {};
            wrappers[frame] = byScript;
        end
        local chain = byScript[script];
        if (not chain) then
            chain = {};
            byScript[script] = chain;
        end
        table.insert(chain, 1, { header = header, pre = preBody, post = postBody, handler = function() end });
    end
    --- **The top one, whoever put it there.** The call takes no header, so the client cannot tell
    --- one caller's wrapper from another's and neither can this -- which is the fact the whole
    --- reassembly rests on.
    _G.SecureHandlerUnwrapScript = function(frame, script)
        record("UnwrapScript", label(frame), script, nil, frame);
        local byScript = wrappers[frame];
        local chain = byScript and byScript[script];
        local entry = chain and table.remove(chain, 1);
        if (not entry) then
            return nil, nil, nil;
        end
        return entry.header, entry.pre, entry.post;
    end
    _G.SecureHandlerSetFrameRef = function(frame, refName, ref)
        record("SetFrameRef", label(frame), refName, ref and label(ref) or nil, frame, ref);
    end

    --- **Two the addon only ever hooks.** Neither is called from anywhere in the addon, and in the
    --- game neither is compulsory for a unit frame -- which is the reason `FrameRegistry` listens
    --- on both rather than on one. They stand here so the hook resolves and a spec can knock on
    --- that door; a `nil` global would leave the branch that installs it untaken and untested.
    _G.SecureUnitButton_OnLoad = function() end
    _G.UnitFrame_Initialize = function() end

    --- The call every compact unit frame passes when it is set up, and passes again for each unit it is
    --- given. The addon hooks it, and a spec calls it for the frames it builds.
    _G.CompactUnitFrame_SetUpFrame = function() end

    --- **The identity of this one is what a test asks about, not what it does.**
    --- `SecureTemplates.xml` hangs this very function on `SecureUnitButtonTemplate`'s `OnClick`
    --- (`<OnClick function="SecureUnitButton_OnClick"/>`), while the action button template
    --- names another function, so the two never share a function object. `newFrame`
    --- hangs it on anything built from that template, which is what makes the comparison
    --- answerable here.
    _G.SecureUnitButton_OnClick = function() end

    --- The unit existence watch, as a set of registered frames.
    ---
    --- **The membership is kept, not only recorded.** `ApplyBindingPlan` asks
    --- `UnitWatchRegistered` before writing, so a stand-in that always answered `nil` would have
    --- every rebuild register again and the golden would record a write that the game never sees
    --- (`SecureStateDriver.lua`, `unitExistsWatchers`).
    ---
    --- What a tick writes to the frames in it is `Interp:unitWatchTick`'s (`restricted.lua`).
    local unitWatched = {};
    M.unitWatched = unitWatched;
    _G.RegisterUnitWatch = function(frame, asState)
        unitWatched[frame] = asState and true or false;
        record("RegisterUnitWatch", label(frame));
        _G.SecureStateDriverManager:Show();
    end
    _G.UnregisterUnitWatch = function(frame)
        unitWatched[frame] = nil;
        record("UnregisterUnitWatch", label(frame));
    end
    _G.UnitWatchRegistered = function(frame) return unitWatched[frame] ~= nil; end
    _G.RegisterStateDriver = function(frame, state, values)
        record("RegisterStateDriver", label(frame), state, values);
        _G.SecureStateDriverManager:Show();
    end
    _G.UnregisterStateDriver = function(frame, state)
        record("UnregisterStateDriver", label(frame), state);
    end
    --- **Recorded and kept, but not resolved.** Blizzard's manager is what turns a driver expression
    --- into attribute writes, and none of it runs here, so what a spec can ask is that the driver
    --- went on or came off, and which stand now (`attributeDrivers`). A spec that wants the body's
    --- answer runs the body (`tests/giveback_spec.lua`).
    _G.RegisterAttributeDriver = function(frame, state, values)
        record("RegisterAttributeDriver", label(frame), state, values);
        -- Blizzard's takes nothing without both (`SecureStateDriver.lua`).
        if (state and values) then
            attributeDrivers[frame] = attributeDrivers[frame] or {};
            attributeDrivers[frame][state] = values;
            _G.SecureStateDriverManager:Show();
        end
    end
    _G.UnregisterAttributeDriver = function(frame, state)
        record("UnregisterAttributeDriver", label(frame), state);
        if (state == nil) then
            attributeDrivers[frame] = nil;
        elseif (attributeDrivers[frame]) then
            attributeDrivers[frame][state] = nil;
        end
    end

    --- **The frame goes in the frame slot on all three.** It used to be left out on the clear and
    --- to be the mouse button on the click, which nothing noticed because the golden renders
    --- `kind`/`target`/`name`/`body` and reads none of it -- but `replay` picks entries by
    --- `entry.frame`, so a clear could never reach the interpreter.
    _G.ClearOverrideBindings = function(frame)
        record("ClearOverrideBindings", label(frame), nil, nil, frame);
        for key, entry in pairs(overrides) do
            if (entry.owner == frame) then overrides[key] = nil; end
        end
    end
    --- The parameter names are the client's: `buttonName` is the button the key is routed to and
    --- `mouseButton` is which of its clicks. Reading them the other way round is how the two got
    --- swapped in the recording above.
    _G.SetOverrideBindingClick = function(frame, priority, key, buttonName, mouseButton)
        record("SetOverrideBindingClick", label(frame), key, buttonName, frame);
        overrides[key] = { owner = frame, buttonName = buttonName, mouseButton = mouseButton };
    end
    _G.SetOverrideBinding = function(frame, priority, key, command)
        record("SetOverrideBinding", label(frame), key, command, frame);
        overrides[key] = { owner = frame, command = command };
    end
    --- **The other three are another addon's, never ours.** They are here because the addon hooks
    --- them (`Events.lua`, an override on a chord); what they answer through `GetBindingAction` is
    --- the client's spelling of each.
    _G.SetOverrideBindingSpell = function(frame, priority, key, spell)
        overrides[key] = { owner = frame, command = "SPELL " .. tostring(spell) };
    end
    _G.SetOverrideBindingItem = function(frame, priority, key, item)
        overrides[key] = { owner = frame, command = "ITEM " .. tostring(item) };
    end
    _G.SetOverrideBindingMacro = function(frame, priority, key, macro)
        overrides[key] = { owner = frame, command = "MACRO " .. tostring(macro) };
    end

    --- `hooksecurefunc` on a table method. The addon uses it on frames (`Debind.lua` logs every
    --- attribute a DEBUG build stamps), so the shell wires the post-hook the same way the game
    --- does rather than dropping it -- a hook nobody runs is a hook nobody notices going missing.
    _G.hooksecurefunc = function(tbl, method, hook)
        if (type(tbl) == "string") then
            tbl, method, hook = _G, tbl, method;
        end
        local original = tbl[method];
        for _, methods in pairs(WIDGET_METHODS) do
            if (tbl == methods) then
                sharedHooks[#sharedHooks + 1] = { methods = methods, name = method, was = rawget(methods, method) };
            end
        end
        tbl[method] = function(...)
            local a, b, c, d = original(...);
            hook(...);
            return a, b, c, d;
        end
    end

    --- The clock. `C_Timer.After` queues rather than fires, and the spec drains it -- the four
    --- zero-second calls in the addon are "next frame", and running one inside the call that
    --- scheduled it would be a different order than the game's.
    local timers = {};
    M.timers = timers;
    _G.C_Timer = {
        After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn }; end,
        NewTimer = function(delay, fn)
            timers[#timers + 1] = { delay = delay, fn = fn };
            return { Cancel = noop };
        end,
        NewTicker = function(_, _) return { Cancel = noop }; end,
    };

    --- Runs every queued callback once, in the order they were queued. Anything one of them
    --- queues in turn is left for the next drain, so a callback that reschedules itself cannot
    --- spin here.
    --- Throws away what is still queued, without running it.
    ---
    --- **A pending timer is a spec's, and it must not fire inside the next one.** `reset` gives each
    --- spec a clean client; a callback left over from the one before would run against an addon it
    --- was never loaded with, and the first `drainTimers` in a later spec is where it would land.
    function M.__clearTimers()
        for i = #timers, 1, -1 do timers[i] = nil; end
    end

    function M.drainTimers()
        local pending = {};
        for i = 1, #timers do
            pending[i] = timers[i];
            timers[i] = nil;
        end
        for i = 1, #pending do
            pending[i].fn();
        end
        return #pending;
    end
end

return M;
