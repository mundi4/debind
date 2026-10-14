local _, Bench = ...;

--- **The in-game test kit**: this file's helpers, the cases under `Cases/`, and the runner. A case is
--- here only because the client alone can answer it: the real restricted environment, Blizzard's
--- frames, dialogs and state driver manager, another addon, client data, a reload. Everything a
--- headless spec can ask is asked there instead (`testing-a-change.md`).
---
--- **Only against a DEBUG Debind.** The cases call hooks a release build does not carry
--- (`EvalClickTimeKey`, `EvalClickCastFrame`, `JudgeWatchCheck`, `EmittedRecords`); against anything
--- else the kit stays inert (`Runner.lua`).
local Kit = {};
Bench.Kit = Kit;

--- **Debind's tables reach a case through a handler, called at `PLAYER_LOGIN`.** The bench loads
--- ahead of Debind, and a handler this addon puts on Debind's `ADDON_LOADED` runs before `InitDB`, so
--- `Options` and the profile would still be empty.
local debindHandlers = {};

function Kit.OnDebind(handler)
    debindHandlers[#debindHandlers + 1] = handler;
end

function Kit.HandDebind(private)
    for i = 1, #debindHandlers do
        debindHandlers[i](private);
    end
end

local DebindPrivate, Constants;
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants;
end);

-----------------------------------------------------------
-- Registering and judging
-----------------------------------------------------------

Kit.tests = {};
Kit.testOrder = {};

--- `opts`: `description`, `run(phase)`, and optionally `applies()` (asked just before the run; false
--- plus a reason skips it), `crossesReload`, `timeout` in seconds, and `keys`, the keys whose answer
--- the case reads (`StartCase`).
---
--- **Any other option is refused**: a misspelled `keys` would declare nothing, and the case would
--- start with its key never asked about.
local CASE_OPTIONS = { description = true, run = true, applies = true, crossesReload = true, timeout = true, keys = true };

function Kit.RegisterTest(name, opts)
    if (Kit.tests[name]) then
        error("two kit cases are named " .. name, 2);
    end
    for option in pairs(opts) do
        if (not CASE_OPTIONS[option]) then
            error(format("kit case %s has an option the kit does not know: %s", name, tostring(option)), 2);
        end
    end
    if (opts.keys ~= nil) then
        local valid = type(opts.keys) == "table";
        for _, key in ipairs(valid and opts.keys or {}) do
            valid = valid and type(key) == "string";
        end
        if (not valid) then
            error(format("kit case %s: keys is a list of key names", name), 2);
        end
    end
    Kit.tests[name] = opts;
    Kit.testOrder[#Kit.testOrder + 1] = name;
end

--- A case answers with one of these. The runner names the case by its registration and writes the
--- verdict and the time; what the case adds is only what it saw.
function Kit.Pass(detail)
    return true, detail;
end

function Kit.Fail(reason)
    return false, reason or "no reason given";
end

-----------------------------------------------------------
-- Waiting, teardown, reload
-----------------------------------------------------------

--- Gives the frame back until `predicate` answers, and answers what it last answered. **Asked before
--- the first yield**: most of what this waits on is already true, and yielding first would put back
--- the frame it exists to save. There is no fixed-duration wait in the kit; a number of seconds means
--- the thing waited for could not be named (`reading-back-what-you-just-set.md`).
function Kit.WaitUntil(predicate, limit)
    local start = GetTime();
    limit = limit or 0.5;
    local answer = predicate();
    while (not answer and GetTime() - start < limit) do
        coroutine.yield(0);
        answer = predicate();
    end
    return answer;
end

--- **The runner runs these, not the case.** A case that owns its own cleanup only has to fail early
--- once for everything after it to run against a state nobody chose.
local teardowns = {};

function Kit.AddTeardown(fn)
    teardowns[#teardowns + 1] = fn;
end

--- Newest first, each on its own, so one that raises does not keep the rest from running.
function Kit.RunTeardowns()
    for i = #teardowns, 1, -1 do
        local ok, err = pcall(teardowns[i]);
        if (not ok) then
            Bench.Print("a teardown raised: " .. tostring(err));
        end
    end
    wipe(teardowns);

    -- **The pick outlives the actions it holds**, and nothing prunes it while the window is shut, so
    -- the next case would start with this one's rows in the set. After the teardowns, so a case that
    -- closes the window does that first.
    local ok, err = pcall(DebindLayerPanel.SetSelectedAction, DebindLayerPanel, nil);
    if (not ok) then
        Bench.Print("clearing the pick raised: " .. tostring(err));
    end
end

function Kit.DropTeardowns()
    wipe(teardowns);
end

--- What a case keeps for a later phase of itself. Not in the profile: the runner empties the test
--- layer before it reloads, so a run that ends the session leaves nothing in the profile.
function Kit.Scratch()
    local settings = Bench.Settings("testRun");
    settings.scratch = settings.scratch or {};
    return settings.scratch;
end

--- The marker the runner tells apart from a wait. A table, so it cannot collide with a duration.
Kit.RELOAD_REQUEST = {};

--- Ends the session; the runner runs this case again **from the top** afterwards with `phase`, since
--- a coroutine does not survive a reload. So a case that crosses one is a small state machine.
function Kit.RequestReload(phase)
    coroutine.yield(Kit.RELOAD_REQUEST, phase or "after-reload");
    error("RequestReload: the reload never happened");
end

--- ESCAPE as our windows meet it, in the steps the client takes.
---
--- **Not a key press**, which would measure the tester's bindings as much as the window, and not
--- `CloseSpecialWindows`, which would take every frame in the client. The bare `Hide` calls carry no
--- close stamp, which is what the client's sweep leaves behind, and each frame's `OnHide` has to read
--- that as somebody else's close (`DebindDialogMixin:OnDialogHide`, `DebindFrameMixin:OnHide`). The
--- dialogs go first: `pairs` over `UISpecialFrames` has no order, and this is the half where the
--- window is still up while a dialog is swept.
---
--- **A case that shows the window and expects a `Hide` back opens with `coroutine.yield(0)`.**
--- `CloseWindow` stamps `GetTime()`, which holds still for a frame, and the runner steps through as
--- many cases as it can in one frame, so a teardown's close would otherwise make the next case's
--- `Hide` read as deliberate.
function Kit.PressEscape()
    DebindFrame:OnKeyDown("ESCAPE");
    DebindAddFrame:Hide();
    DebindPasteFrame:Hide();
    DebindCopyFrame:Hide();
    DebindMessageFrame:Hide();
    DebindFrame:Hide();
end

-----------------------------------------------------------
-- The test layers and the run's isolation
-----------------------------------------------------------

--- **A run's actions sit in a layer of their own, and while a run is on it is the only layer.** In
--- the reader's layers a record a case looks up could be the reader's own, and so could the winner a
--- press reports. Never saved; it borrows a real layer's metatable for its methods, the prototype
--- being private to `Profile.lua`. Its id is past every real one, so ordering cannot take it for one.
local testLayer, offSpecLayer;

local function NewLayer(layerID, specRank)
    local real = assert(DebindPrivate.GetProfileLayer(1), "the profile is not up yet");
    return setmetatable({ layerID = layerID, actions = {}, testSpecRank = specRank }, getmetatable(real));
end

function Kit.GetTestLayer()
    testLayer = testLayer or NewLayer(100);
    return testLayer;
end

--- **Another specialization's layer**: stored, so the all-layers walk yields it with a `specRank`
--- that ties with nothing around it, and never yielded by the live walk. Off unless a case asks
--- (`UseOffSpecLayer`), because every case counting the rows on a key counts what the walks yield.
function Kit.GetOffSpecLayer()
    offSpecLayer = offSpecLayer or NewLayer(101, 2);
    return offSpecLayer;
end

--- The narrowest layer in force here. Not `GetLayerID(GetSpecialization(), ...)`: a character in the
--- initial specialization has an index with no layer, which trips `GetLayerID`'s assert.
function Kit.NarrowestLayerHere(isCharacterSpecific)
    local spec = C_SpecializationInfo.GetSpecialization() or 0;
    if (spec > DebindPrivate.SpecLayerCount(select(3, UnitClass("player")))) then
        spec = 0;
    end
    return DebindPrivate.GetLayerID(spec, isCharacterSpecific);
end

--- **Nothing here writes to the game's binding table, and nothing may**: `SettingsPanelMixin:OnHide`
--- calls `SaveBindings` unconditionally, so any change the kit made there would be saved over the
--- tester's own by a case that closes the settings panel (`testing-a-change.md`, "What a run does to
--- the session").
---
--- **So a case that reads what a key answers declares the keys it binds (`keys` on `RegisterTest`),
--- reads only those through `KeyAnswer`, and fails where anything else holds them**: the runner asks
--- `StartCase` of the keys before the case runs, and a case reading a self or focus chord asks
--- `CastChordsFree` once it has bound the key. What `GetBindingAction(key, true)` answers is everything
--- on the key at once: the tester's saved binding shows wherever our override is off, another addon's
--- override answers over ours when it was set later at the same priority
--- (`handing-the-rest-of-a-key-to-the-game.md`, section 6-5), and a self or focus chord is left to
--- whatever a press of it lands on. On a key nothing else holds, the answer is Debind's alone.
---
--- **Fails, not skips**: the kit already skips cases for what a tester may not have, such as Clique,
--- and a skip goes unseen among those. A test key is something the tester can free.
---
--- `TEST_KEYS` are the keys such a case binds. Their CTRL chords are the stance bar's on a client that
--- kept those bindings (`CTRL-F6`, `CTRL-F7`), and a chord case reaches them only where a cast key is
--- on CTRL, which the client's own defaults (ALT, and none) are not.
Kit.TEST_KEYS = { "F6", "F7" };

--- The keys the running case declared, and the chords of them `CastChordsFree` found free: the only
--- ones `KeyAnswer` reads.
local readable = {};

--- True where nothing answers on `keys`, false and which binding does otherwise. A key the last
--- rebuild still holds is ours, left by a cleanup whose rebuild was refused, and is named as such
--- rather than blamed on anybody else.
function Kit.KeysFree(keys)
    for _, key in ipairs(keys) do
        if (DebindPrivate.IsKeyOurs(key)) then
            return false, format("Debind still holds %s: the cleanup before this case did not rebuild", key);
        end
        local answer = GetBindingAction(key, true) or "";
        if (answer ~= "") then
            return false, format("%s is bound to %s here; this case needs it free", key, answer);
        end
    end
    return true;
end

--- The runner's question as a case starts, after its cleanup: true where the case's declared `keys`
--- are free, false and why otherwise. From here the case reads those keys and nothing else.
function Kit.StartCase(test)
    wipe(readable);
    local keys = test.keys or {};
    for _, key in ipairs(keys) do
        readable[key] = true;
    end
    return Kit.KeysFree(keys);
end

local _chordMods = {};

--- `key` with `mod` added, spelled the way the client spells a binding (`JoinKeyModifiers`), which
--- is the only spelling `GetBindingAction` answers for.
function Kit.ChordOf(key, mod)
    local base = DebindPrivate.SplitKeyModifiers(key, _chordMods);
    if (_chordMods[mod]) then
        error(format("Kit.ChordOf: %s already holds %s", key, tostring(mod)), 2);
    end
    _chordMods[mod] = true;
    return DebindPrivate.JoinKeyModifiers(_chordMods, base);
end

--- True where none of `key`'s chords with one of `mods` added, the self or focus chords a case reads,
--- is held by another binding; false and which binding does otherwise. **Asked once the case has bound
--- `key`.**
---
--- **One modifier over `key` is what lets a chord's own answer decide.** A press of it that finds no
--- binding of its own drops that modifier and lands on `key`, which is ours, so the rebuild leaves it
--- only where something else is bound on it (`CastChords.lua`, `LandingOf`). Only the chords the case
--- reads are asked: one it never reads has nothing riding on it. A last rebuild that did not bind
--- `key` is not the case's own, and its chords say nothing about this case.
function Kit.CastChordsFree(key, mods)
    if (not DebindPrivate.IsKeyOurs(key)) then
        return false, format("the last rebuild did not bind %s, so its chords cannot be asked of it", key);
    end
    for _, mod in ipairs(mods) do
        local chord = Kit.ChordOf(key, mod);
        local answer = GetBindingAction(chord, true) or "";
        if (answer ~= "" and not Kit.IsOurClick(answer)) then
            return false, format("%s is bound to %s here; this case needs it free", chord, answer);
        end
    end
    for _, mod in ipairs(mods) do
        readable[Kit.ChordOf(key, mod)] = true;
    end
    return true;
end

--- What `key` answers, for a case to assert on. **Only a key the running case declared, or a chord
--- `CastChordsFree` found free**, so a case cannot read anything nothing checked.
function Kit.KeyAnswer(key)
    if (not readable[key]) then
        error(format("Kit.KeyAnswer: %s is not a key this case declared, or a chord CastChordsFree found free", key), 2);
    end
    return GetBindingAction(key, true) or "";
end

--- What the run swapped out, to put back. nil while no run is isolated.
local swapped;
--- The layers the stand-in walks; `UseOffSpecLayer` adds to it during a run.
local isolatedLayers;
local holdUnmatchedKeys = false;

--- The state driver period a run goes by: the default unless a case chooses one. **A table**, because
--- `Cases/Beat.lua` writes `chosen` and hangs its helpers on it, and `Cases/Bench.lua` reads `real`.
Kit.PeriodKit = {};
local PeriodKit = Kit.PeriodKit;

--- Swaps in, for the length of a run, everything that would let the reader's own profile or options
--- into a case.
---
--- **Everything that decides what is bound looks these up on `DebindPrivate` at each call**, so
--- replacing the fields is enough and Debind carries no seam for the kit:
---
---   * `EnumerateProfileLayers` yields the test layer alone.
---   * `EnumerateAllProfileLayers` yields every isolated layer, with scope 5 (what the general layer
---     the test layers were cloned from answers, so the layer step decides nothing) and the layer's
---     own spec rank. Left alone, the overview would read the reader's profile while `BuildKeyMap`
---     read the test layer.
---   * `FindLayerID` walks `LayerArray`, which the test layers are not in; left alone it answers nil
---     for every test action, and renumbering and every edit path go quietly inert.
---   * `GiveBackWhenNoActionRuns` answers on: a case reaching a key whose actions all fail expects it
---     given back unless it asks otherwise (`HoldUnmatchedKeys`).
---   * `StateDriverPeriod.Chosen` answers the default: a reader's own 0 would hold every beat case at 0.
---   * `AccountHoverCastMode` answers `"unitframe"`, the default: a case writing its own `casting`
---     expects the frame's unit, and a profile set to Mouseover would hand it `mouseover`.
---
--- **Swapped, never written into `Options`.** That table is saved, and a run that crosses a reload
--- does not undo the swap before the session ends, so a value written there would be saved over
--- the reader's own.
function Kit.SetIsolated(isolated)
    if (isolated and not swapped) then
        swapped = {
            enumerate = DebindPrivate.EnumerateProfileLayers,
            enumerateAll = DebindPrivate.EnumerateAllProfileLayers,
            findLayerID = DebindPrivate.FindLayerID,
            giveBack = DebindPrivate.GiveBackWhenNoActionRuns,
            accountHoverCastMode = DebindPrivate.AccountHoverCastMode,
        };
        PeriodKit.real = DebindPrivate.StateDriverPeriod.Chosen;

        isolatedLayers = { Kit.GetTestLayer() };
        local layers = isolatedLayers;

        DebindPrivate.EnumerateProfileLayers = function()
            return function(tbl, index)
                if (index == 0 and tbl[1]) then
                    return 1, tbl[1];
                end
            end, layers, 0;
        end
        DebindPrivate.EnumerateAllProfileLayers = function()
            return function(tbl, index)
                index = index + 1;
                if (tbl[index]) then
                    return index, tbl[index], 5, tbl[index].testSpecRank or 0;
                end
            end, layers, 0;
        end
        DebindPrivate.FindLayerID = function(action)
            if (action == nil) then
                return nil;
            end
            for _, layer in ipairs(layers) do
                for _, candidate in layer:Enumerate() do
                    if (candidate == action) then
                        return layer.layerID, layer;
                    end
                end
            end
            -- Something the tester owns is answered rather than quietly placed nowhere.
            return swapped.findLayerID(action);
        end
        DebindPrivate.GiveBackWhenNoActionRuns = function()
            return not holdUnmatchedKeys;
        end
        DebindPrivate.StateDriverPeriod.Chosen = function()
            return PeriodKit.chosen or Constants.STATE_DRIVER_UPDATETIME_DEFAULT;
        end
        DebindPrivate.AccountHoverCastMode = function()
            return "unitframe";
        end
    elseif (not isolated and swapped) then
        DebindPrivate.EnumerateProfileLayers = swapped.enumerate;
        DebindPrivate.EnumerateAllProfileLayers = swapped.enumerateAll;
        DebindPrivate.FindLayerID = swapped.findLayerID;
        DebindPrivate.GiveBackWhenNoActionRuns = swapped.giveBack;
        DebindPrivate.AccountHoverCastMode = swapped.accountHoverCastMode;
        DebindPrivate.StateDriverPeriod.Chosen = PeriodKit.real;
        PeriodKit.real, PeriodKit.chosen = nil, nil;
        holdUnmatchedKeys = false;
        swapped, isolatedLayers = nil, nil;
    end

    if (not InCombatLockdown()) then
        DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true);
    end
end

--- Cases write conditions flat (`combat = true`); the stored shape nests them. Planted flat, the
--- action runs without the condition the case believes it set, and the wider action usually passes.
--- What counts as a condition is `Constants.IsConditionField`'s answer, as in production.
local function NestConditions(action)
    local conditions = action.conditions;
    for field, value in pairs(action) do
        if (Constants.IsConditionField(field)) then
            conditions = conditions or {};
            conditions[field] = value;
            action[field] = nil;
        end
    end
    action.conditions = conditions;
    return action;
end

--- The layer hands out the order number. Without one every action on a condition carries a nil `seq`
--- and the order a case expects moves with the sort.
local function Plant(layer, action)
    layer:Insert(NestConditions(action));
    layer:PlaceInKeyGroup(action);
    return action;
end

function Kit.InsertAction(action)
    return Plant(Kit.GetTestLayer(), action);
end

--- Puts the off-spec layer into the run and hands back an `InsertAction` for it; the teardown takes
--- it out. A key holding rows from both is what the overview draws for another specialization.
function Kit.UseOffSpecLayer()
    local layer = Kit.GetOffSpecLayer();
    isolatedLayers[#isolatedLayers + 1] = layer;
    Kit.AddTeardown(function()
        wipe(layer.actions);
        for i = #isolatedLayers, 2, -1 do
            isolatedLayers[i] = nil;
        end
    end);
    return function(action)
        return Plant(layer, action);
    end
end

function Kit.CleanupActions()
    wipe(Kit.GetTestLayer().actions);
    wipe(Kit.GetOffSpecLayer().actions);
    if (not InCombatLockdown()) then
        DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true);
    end
end

--- **A queued rebuild refills `States` wholesale**, so one going off mid-case erases the state the
--- case stood up. A forced `UpdateBindings(kinds, nil, true)` needs none of this; it finishes inside the
--- call. One more frame after the queue empties: the timer takes the queued reasons before it builds.
function Kit.WaitForIdle(limit)
    Kit.WaitUntil(function()
        return not DebindPrivate.IsUpdateBindingsQueued();
    end, limit or 2);
    coroutine.yield(0);
end

function Kit.ApplyBindings()
    DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true);
    Kit.WaitForIdle();
end

--- `giveBackWhenNoActionRuns` off for one case. Nothing saved is written; the isolated reader answers
--- from the flag.
function Kit.HoldUnmatchedKeys()
    holdUnmatchedKeys = true;
    Kit.AddTeardown(function()
        holdUnmatchedKeys = false;
    end);
end

--- Whether a `GetBindingAction(key, true)` answer is a click on **our** button. Not any `"CLICK "`: a
--- key given back answers whatever else is bound, and other addons bind keys to buttons the same way.
function Kit.IsOurClick(bound)
    local ours = "CLICK " .. DebindPrivate.DefaultClickFrame:GetName() .. ":";
    return bound ~= nil and bound:sub(1, #ours) == ours;
end

-----------------------------------------------------------
-- What a rebuild built
-----------------------------------------------------------

function Kit.GetKeyBindings(key)
    return DebindPrivate.KeyMap[key];
end

function Kit.GetNthBinding(key, n)
    local bindings = DebindPrivate.KeyMap[key];
    return bindings and bindings[n];
end

--- Every action puts a self twin and a focus twin in its key's first two tiers
--- (`implementing-focus-and-self-cast.md` §3-4); a press with no modifier held never reaches them.
local function IsModifierTwin(binding)
    return binding.castModifier == Constants.CASTMOD_SELF or binding.castModifier == Constants.CASTMOD_FOCUS;
end

function Kit.GetKeyBindingsWithoutTwins(key)
    local bindings = DebindPrivate.KeyMap[key];
    if (not bindings) then
        return nil;
    end
    local out = {};
    for i = 1, #bindings do
        if (not IsModifierTwin(bindings[i])) then
            out[#out + 1] = bindings[i];
        end
    end
    return out;
end

--- The place of binding `index` among the key's bindings without twins; nil for a twin, so a case
--- expecting a place fails on one.
function Kit.PlaceWithoutTwins(key, index)
    local bindings = DebindPrivate.KeyMap[key];
    if (not (index and bindings and bindings[index]) or IsModifierTwin(bindings[index])) then
        return nil;
    end
    local place = 0;
    for i = 1, index do
        if (not IsModifierTwin(bindings[i])) then
            place = place + 1;
        end
    end
    return place;
end

--- The values on a key in `KeyMap` order, without twins. Asked of `KeyMap` rather than of the
--- drawing, so a record the solver dropped is not in it.
function Kit.KeyMapOrder(key)
    local bindings = Kit.GetKeyBindingsWithoutTwins(key);
    if (not bindings) then
        return "<none>";
    end
    local out = {};
    for i = 1, #bindings do
        out[#out + 1] = tostring(bindings[i].value);
    end
    return table.concat(out, " ");
end

--- The `KeyMap` index an emitted record stands for, or `"block"`. **Read off `EmittedRecords`**, not
--- worked out here: blocks go in only where the cast keys are on, and a binding the builder drops
--- makes no record. A copy of that layout kept in the kit missed both. A `GIVEBACK` or `COMMAND`
--- binds as a BLOCK, and winning a press with one fires nothing either.
local function BindingIndexForRecord(key, index)
    local bindings = key and DebindPrivate.KeyMap[key] or {};
    local emitted = key and type(index) == "number" and DebindPrivate.EmittedRecords[key];
    local binding = emitted and emitted[index];
    local mapped = index;
    if (binding) then
        mapped = "block";
        for i = 1, #bindings do
            if (bindings[i] == binding) then
                mapped = i;
            end
        end
    end
    if (type(mapped) == "number" and bindings[mapped] and bindings[mapped].type == Constants.BLOCK) then
        return "block";
    end
    return mapped;
end

-----------------------------------------------------------
-- Holding a state at the press
-----------------------------------------------------------

--- **The restricted side is told it is in combat while the client is not**, so no lockdown applies
--- and the kit can still bind and click; the same for every axis. The override sits at the press,
--- where a state is measured (`PROBE.MockState` in `EVAL_SNIPPET`): after the real call and before
--- the comparison, so only the answer differs. None of it exists for a user: the probe bakes to
--- nothing without the kit's forms.
local mockPlanted = false;

--- The tables the probe forms read, put inside Debind's restricted environment. **Before any body
--- that reads them**: once probes are on, `PROBE.MockState` is in the click path, and a press with no
--- table would index nil.
local function PlantMockTables()
    if (mockPlanted) then
        return;
    end
    SecureHandlerExecute(DebindPrivate.BindingDriver, [[
        if (not MockStatesMap) then MockStatesMap = newtable() end
        if (not MockParseWords) then MockParseWords = newtable() end
        if (not MockUnitWords) then MockUnitWords = newtable() end
        if (not MockModifiedClicks) then MockModifiedClicks = newtable() end
    ]]);
    mockPlanted = true;
end

--- A value as source the restricted environment reads back as the same value. Not `%q`, which in 5.1
--- takes strings only and refuses the booleans most axes carry; not bare `tostring`, which leaves
--- `"harm"` an undefined global that reads back nil and lets the override's `~= nil` decline.
local function ToLiteral(value)
    if (type(value) == "string") then
        return format("%q", value);
    end
    return tostring(value);
end

--- Tokens that always hold and never hold. `bar:99` is the cheapest always-false token measured
--- (`trimming-the-tail-key-beat.md` 7-1, M); no action bar page is 99.
local MOCK_TRUE, MOCK_FALSE = "nobar:99", "bar:99";

--- What one token of a state expression answers with `state` at `value`, or nil where the token is
--- not about that state. The forms are `StateAlternatives`' in `ConditionText.lua`.
local function TokenAnswer(state, value, token)
    local negated = token:sub(1, 2) == "no";
    local word, arg = (negated and token:sub(3) or token):match("^(%a+):?(.*)$");
    local function Listed()
        for n in arg:gmatch("[^/]+") do
            if (tonumber(n) == value) then
                return true;
            end
        end
        return false;
    end
    local answer;
    if (state == "skyriding") then
        if (word == "bonusbar" and arg == tostring(Constants.BONUSBAR_SKYRIDING)) then
            answer = value;
        end
    elseif (state == "form") then
        if (word == "form") then
            answer = Listed();
        end
    elseif (state == "bonusbar") then
        if (word == "bonusbar") then
            answer = Listed();
        end
    elseif (state == "group") then
        if (word == "group") then
            if (arg == "raid") then
                answer = value == Constants.GROUP_RAID;
            else
                answer = value ~= Constants.GROUP_NONE;
            end
        end
    elseif (word == state and arg == "") then
        answer = value;
    end
    if (answer == nil) then
        return nil;
    end
    return (answer and not negated) or (not answer and negated);
end

--- The body that holds `state` at `value`, nil releasing it.
---
--- **A parsed word has no local for `PROBE.MockState` to override**, so every token the rebuild wrote
--- about `state` goes into `MockParseWords` as an always-true or always-false token, and
--- `PROBE.SecureCmdOptionParse` hands that table to `rtgsub`. The tokens are the rebuild's own
--- (`StateExpressionTokens`): `form:0/1` can only be answered by reading what it lists.
---
--- **A unit's life is parsed per unit** (`PROBE.ParseUnit`): the word is the same for every unit and
--- only the `@` beside it says whose, so `<unit>-dead` is held in a table keyed by the unit.
function Kit.MockBody(state, value)
    local parts = { format([[MockStatesMap[%q] = %s]], state, value == nil and "nil" or ToLiteral(value)) };
    local deadUnit = state:match("^(.+)%-dead$");
    if (deadUnit) then
        if (value == nil) then
            parts[#parts + 1] = format([[MockUnitWords[%q] = nil]], deadUnit);
        else
            parts[#parts + 1] = format([[MockUnitWords[%q] = newtable()]], deadUnit);
            parts[#parts + 1] = format([[MockUnitWords[%q].dead = %q]], deadUnit, value and MOCK_TRUE or MOCK_FALSE);
            parts[#parts + 1] = format([[MockUnitWords[%q].nodead = %q]], deadUnit, value and MOCK_FALSE or MOCK_TRUE);
        end
        return table.concat(parts, " ");
    end
    local tokens = {};
    for token in pairs(DebindPrivate.StateExpressionTokens()) do
        tokens[#tokens + 1] = token;
    end
    -- The bare words too, for a parse written by hand (`[combat]`).
    tokens[#tokens + 1], tokens[#tokens + 2] = state, "no" .. state;
    for _, token in ipairs(tokens) do
        if (value == nil) then
            if (TokenAnswer(state, 0, token) ~= nil or TokenAnswer(state, true, token) ~= nil) then
                parts[#parts + 1] = format([[MockParseWords[%q] = nil]], token);
            end
        else
            local answer = TokenAnswer(state, value, token);
            if (answer ~= nil) then
                parts[#parts + 1] = format([[MockParseWords[%q] = %q]], token, answer and MOCK_TRUE or MOCK_FALSE);
            end
        end
    end
    return table.concat(parts, " ");
end

--- Holds `state` at `value` at the press; nil releases it. Needs `EnableProbes()`, since the line
--- that reads the table is in the body only while probes are on. **Ends in a rebuild**, which every
--- caller re-reading a binding leans on. The release is registered the moment something is held, so a
--- case that fails midway does not leave the game believing it is in combat.
function Kit.SetMockState(state, value)
    PlantMockTables();
    SecureHandlerExecute(DebindPrivate.BindingDriver, Kit.MockBody(state, value));
    Kit.AddTeardown(function()
        SecureHandlerExecute(DebindPrivate.BindingDriver, Kit.MockBody(state, nil));
        if (not InCombatLockdown()) then
            DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true);
        end
    end);
    Kit.ApplyBindings();
end

--- Every press answers `IsModifiedClick(name)` true, as with that cast key held. Needs
--- `EnableProbes()`.
function Kit.SetMockModifiedClick(name)
    PlantMockTables();
    SecureHandlerExecute(DebindPrivate.BindingDriver, format([[MockModifiedClicks[%q] = true]], name));
    Kit.AddTeardown(function()
        SecureHandlerExecute(DebindPrivate.BindingDriver, format([[MockModifiedClicks[%q] = nil]], name));
    end);
end

-----------------------------------------------------------
-- Probes: reporting from inside the snippets
-----------------------------------------------------------

--- **Turning probes on bakes the bodies again** from the raw text (`RebakeSnippets`); the first bake
--- happened while Debind loaded. That is also what makes "off" honest: the body a user runs, rebuilt
--- from the same source, not one reading an empty table.
---
--- `debind_driver` rather than `self`: the wrapper runs with the click frame as `self`.
--- `~= nil` and an `if` rather than `and`/`or`, since a held `false` would fall through to the
--- measured value. **A form writing its argument twice (`%1$s`) runs it twice**, so the argument to
--- `MockState` and `IsModifiedClick` has to stay a plain name or literal on one line, or the probed
--- body differs from the shipped one in more than the probe. `rtgsub`, because the restricted
--- `gsub` refuses a restricted table as the replacement (`RestrictedTable_rtgsub`).
local PROBE_FORMS = {
    Winner = [[debind_driver:CallMethod("DebindTestWinner", %s)]],
    Unit = [[debind_driver:CallMethod("DebindTestUnit", %s)]],
    MockState = [[if (MockStatesMap["%1$s"] ~= nil) then %1$s = MockStatesMap["%1$s"] end]],
    MockUnitGroup = [[if (MockStatesMap[%1$s .. "-group"] ~= nil) then group = MockStatesMap[%1$s .. "-group"] end]],
    SecureCmdOptionParse = [[SecureCmdOptionParse((rtgsub(%s, "%%a[%%w:/]*", MockParseWords)))]],
    ParseUnit = [[SecureCmdOptionParse((rtgsub(%s, "%%a[%%w:/]*", MockUnitWords[unit] or MockParseWords)))]],
    WatchCheck = [[self:RunAttribute("JudgeWatchCheck")]],
    IsModifiedClick = [[(MockModifiedClicks[%1$s] or IsModifiedClick(%1$s))]],
};

local probesOn = false;
--- What `PROBE.Winner` reported, as `KeyMap` indexes or `"block"`.
Kit.probeReports = {};
--- The columns the watch's check found moved on a beat the watch let pass.
Kit.watchMisses = {};
--- The key and unit of the last evaluation, so a reported record reads as a `KeyMap` index.
local lastEvalKey, lastEvalUnit;

--- Returns nil and a reason if the bodies could not be baked again.
function Kit.EnableProbes()
    if (probesOn) then
        return true;
    end
    PlantMockTables();

    local driver = DebindPrivate.BindingDriver;
    driver.DebindTestWinner = function(_, index)
        Kit.probeReports[#Kit.probeReports + 1] = BindingIndexForRecord(lastEvalKey, index);
    end
    --- **Read here and not off the frame**: where the unit sits differs by path (a wrapped button
    --- carries it on the cast frame, the rest on the pressed frame's bare `unit`).
    driver.DebindTestUnit = function(_, unit)
        lastEvalUnit = unit;
    end
    driver.DebindTestWatchMiss = function(_, column)
        Kit.watchMisses[#Kit.watchMisses + 1] = column;
    end

    local expand = {};
    for name, form in pairs(DebindPrivate.SNIPPET_PROBES_LIVE) do
        expand[name] = form;
    end
    for name, form in pairs(PROBE_FORMS) do
        expand[name] = form;
    end
    DebindPrivate.SnippetProbes = DebindPrivate.SnippetProbes or {};
    DebindPrivate.SnippetProbes.expand = expand;

    local ok, err = DebindPrivate.RebakeSnippets();
    if (not ok) then
        DebindPrivate.SnippetProbes.expand = nil;
        return nil, tostring(err);
    end
    probesOn = true;

    Kit.AddTeardown(function()
        probesOn = false;
        wipe(Kit.probeReports);
        wipe(Kit.watchMisses);
        DebindPrivate.SnippetProbes.expand = nil;
        DebindPrivate.RebakeSnippets();
    end);
    return true;
end

--- Runs the click-time decision under `button` and leaves the answer in `LastWinner()`; `key` is the
--- key whose records the answer indexes, which differs from the button on a self or focus chord.
---
--- **Nobody presses anything.** A protected button's `Click()` from insecure code fires no `OnClick`
--- and the restricted environment has no click, so a DEBUG Debind carries `EvalClickTimeKey`, the
--- same `EVAL_SNIPPET` the wrapper splices. What this cannot show is that a real press arrives under
--- this button name; `GetBindingAction` answers that with no press. Needs `EnableProbes()`.
function Kit.EvalClickTimeButton(key, button)
    wipe(Kit.probeReports);
    lastEvalKey, lastEvalUnit = key, nil;
    SecureHandlerExecute(DebindPrivate.BindingDriver, format([[self:RunAttribute("EvalClickTimeKey", %q)]], button));
    return true;
end

function Kit.EvalClickTimeKey(key)
    local button = DebindPrivate.ClickTimeKeys and DebindPrivate.ClickTimeKeys[key];
    if (not button) then
        return false, format("%s is not a click-time key (not in ClickTimeKeys)", key);
    end
    return Kit.EvalClickTimeButton(key, button);
end

--- Whether the click-cast side answered at all. Its answer can be nil ("not ours"), so the answer
--- itself cannot say whether one has come.
local lastEvalAnswered;

--- The click-cast decision for `frame`, clicked with mouse button `n` under modifier mask `mod`. Run
--- **for the frame**, as the real wrapper is: that path reads hover off the frame under the cursor,
--- and running it for anything else would test the other branch.
function Kit.EvalClickCast(frame, n, mod)
    if (type(DebindPrivate.ccframes[frame]) ~= "table") then
        return false, "not a registered frame (not in ccframes)";
    end
    wipe(Kit.probeReports);
    lastEvalAnswered = false;
    lastEvalKey = nil;
    for key in pairs(DebindPrivate.KeyMap) do
        local button, prefix = DebindPrivate.GetMouseButtonAndPrefix(key);
        if (button == n and DebindPrivate.GetModifierIndex(prefix) == mod) then
            lastEvalKey = key;
        end
    end
    DebindPrivate.BindingDriver.DebindTestEvalAnswer = function()
        lastEvalAnswered = true;
    end
    SecureHandlerSetFrameRef(DebindPrivate.BindingDriver, "debindtest_eval", frame);
    SecureHandlerExecute(DebindPrivate.BindingDriver, format([[
        local f = self:GetFrameRef("debindtest_eval")
        local answer = self:RunFor(f, self:GetAttribute("EvalClickCastFrame"), %d, %d)
        self:CallMethod("DebindTestEvalAnswer", answer)
    ]], n, mod));
    return true;
end

function Kit.LastEvalUnit()
    return lastEvalUnit;
end

--- **Wait on this after a click-cast evaluation, not on a winner**: declining is a real answer and
--- there is no winner to wait for.
function Kit.WaitForEvalAnswer(limit)
    return Kit.WaitUntil(function()
        return lastEvalAnswered;
    end, limit);
end

--- The `KeyMap` index the snippet last reported, or nil for none or a block: a block winning is the
--- press doing nothing, which is what nil means to every caller.
function Kit.LastWinner()
    local got = Kit.probeReports[#Kit.probeReports];
    if (got == "block") then
        return nil;
    end
    return got;
end

--- In practice the report is already there (`CallMethod` is called, not queued). The wait is for no
--- report at all, which is how "nothing matched" looks from here.
function Kit.WaitForWinner(limit)
    Kit.WaitUntil(function()
        return Kit.probeReports[#Kit.probeReports];
    end, limit);
    return Kit.LastWinner();
end

-----------------------------------------------------------
-- Reading the restricted side
-----------------------------------------------------------

--- **Asked of the restricted environment, not of what built it, and not of an insecure mirror.**
--- Reading the generated text back only confirms that the generator wrote what it meant to, and a
--- mirror that kept a value the restricted side dropped reads as a pass. `CallMethod` is called
--- rather than queued, so each answer is in hand when `SecureHandlerExecute` returns. The restricted
--- side has no `tostring` and a nil in the middle of `CallMethod`'s arguments shifts the rest, so the
--- answers come as booleans and placeholder strings.
local function Ask(method, body, ...)
    local answer;
    DebindPrivate.BindingDriver[method] = function(_, ...)
        answer = { ... };
    end
    SecureHandlerExecute(DebindPrivate.BindingDriver, format(body, ...));
    return answer;
end

--- The role map: `{ present, role, count }`. **`present` is the half nothing else gives**: the table
--- exists exactly while the three role headers stand (`UpdateBindings.lua`), and empty is the right
--- answer when solo. `role` comes as `"none"` when there is none.
local lastRoleMap;

function Kit.ReadRoleMap(unit)
    local answer = Ask("DebindTestRoleMap", [[
        local count = 0
        if (UnitRoles) then
            for _ in pairs(UnitRoles) do
                count = count + 1
            end
        end
        self:CallMethod("DebindTestRoleMap", UnitRoles and true or false, (UnitRoles and UnitRoles[%q]) or "none", count)
    ]], unit or "player");
    lastRoleMap = answer and { present = answer[1], role = answer[2], count = answer[3] };
    return true;
end

function Kit.WaitForRoleMap(limit)
    return Kit.WaitUntil(function()
        return lastRoleMap;
    end, limit);
end

--- A switch as `States` holds it: `{ present, value }`. **`present` is the half that matters**: a
--- switch no rebuild registered reads like an off one by value alone, and that is the pair that goes
--- wrong (the window reads the stored value, the press reads nothing).
function Kit.ReadSecureState(name)
    local answer = Ask("DebindTestSecureState",
        [[self:CallMethod("DebindTestSecureState", States[%1$q] ~= nil, States[%1$q] == true)]], name);
    return answer and { present = answer[1], value = answer[2] };
end

--- What an alias points at in `UnitAliasMap`: `{ present, value }`, `value` `""` when it holds nothing.
function Kit.ReadSecureUnit(alias)
    local answer = Ask("DebindTestSecureUnit",
        [[self:CallMethod("DebindTestSecureUnit", UnitAliasMap[%1$q] ~= nil, UnitAliasMap[%1$q] or "")]], alias);
    return answer and { present = answer[1], value = answer[2] };
end

-----------------------------------------------------------
-- Unit frames
-----------------------------------------------------------

--- A unit token no unit answers to.
Kit.UNIT_TOKEN_ABSENT = "debindtest_absent";

--- **A frame the kit owns is a hover state it can set**: the frame is where `unit` is read, on enter
--- and at every press. The registration, the attribute read and the reaction lookup are the shipped
--- ones. **Frames are never destroyed**, so they are reused by name across runs.
local frameCount = 0;

--- **Losing its row is what a teardown has to undo, and a fight is the only way left.** Nothing in
--- Debind takes a row back (`taking-every-unit-frame-with-one-blacklist.md` §1-5): a wrap over ours
--- **inside our own wrap** is what stands it down, so that is what this stages. Writing
--- `ccframes[frame] = nil` instead would leave the restricted side holding a row the insecure side
--- forgot; leaving the row would make the next run's registration of the same frame stop at it.
---
--- **One hook for every frame**: `hooksecurefunc` cannot be taken off.
local standDownTargets = setmetatable({}, { __mode = "k" });
local standDownHooked = false;
local standDownHeader;

function Kit.StandDownTestFrame(frame)
    if (InCombatLockdown()) then
        return;
    end
    if (not standDownHooked) then
        standDownHooked = true;
        hooksecurefunc("SecureHandlerWrapScript", function(wrapped, script, header)
            local theirs = standDownTargets[wrapped];
            if (theirs and script == "OnEnter" and header == DebindPrivate.BindingDriver) then
                standDownTargets[wrapped] = nil;
                SecureHandlerWrapScript(wrapped, "OnEnter", theirs, "-- theirs, on top again");
            end
        end);
    end
    standDownHeader = standDownHeader or _G.DebindTestStandDownHeader
        or CreateFrame("Frame", "DebindTestStandDownHeader", UIParent, "SecureHandlerBaseTemplate");
    standDownTargets[frame] = standDownHeader;
    SecureHandlerWrapScript(frame, "OnEnter", standDownHeader, "-- theirs");
    standDownTargets[frame] = nil;
end

--- The frame alone, nothing of ours on it: what Debind does to a frame is what several cases
--- measure. **Everything an earlier run did to a reused frame is undone here**: a frame left
--- parented elsewhere and sized differently once broke the hover case.
function Kit.MakeTestUnitFrame(unit)
    frameCount = frameCount + 1;
    local name = "DebindTestUnitFrame" .. frameCount;
    local frame = _G[name] or CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate");
    frame:SetParent(UIParent);
    frame:SetFrameStrata("MEDIUM");
    frame:Hide();
    frame:SetSize(1, 1);
    frame:ClearAllPoints();
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0);
    frame:SetAttribute("unit", unit);
    frame:Show();
    Kit.AddTeardown(function()
        Kit.StandDownTestFrame(frame);
        frame:Hide();
    end);
    return frame, name;
end

--- A frame under a name no earlier run used, for cases whose name has to match a pattern: the
--- registration one run measured stays on a reused frame.
function Kit.FreshNamedFrame(prefix)
    frameCount = frameCount + 1;
    local name = prefix .. frameCount;
    return CreateFrame("Button", name, UIParent, "SecureUnitButtonTemplate"), name;
end

--- **`RegisterFrame` refuses quietly** and records the refusal so the next attempt refuses too;
--- unchecked, a case would drive a frame Debind is not watching and report the empty slot.
function Kit.CreateTestUnitFrame(unit, frameType)
    local frame, name = Kit.MakeTestUnitFrame(unit);
    DebindPrivate.RegisterFrame(frame, frameType or "group");
    local registered = DebindPrivate.ccframes[frame];
    if (type(registered) ~= "table") then
        return nil, format("RegisterFrame did not take %s (ccframes=%s)", name, tostring(registered));
    end
    return frame;
end

--- The whole simulation of "the unit under a still cursor changed": no enter or leave fires, and
--- what a press reads is this attribute.
function Kit.SetFrameUnit(frame, unit)
    frame:SetAttribute("unit", unit);
end

--- The real `setup_onenter` / `setup_onleave` run for the frame, which is what the wrapper does; the
--- game will not fire `OnEnter` on demand.
local function RunHoverBody(frame, attribute)
    SecureHandlerSetFrameRef(DebindPrivate.BindingDriver, "debindtest_hover", frame);
    SecureHandlerExecute(DebindPrivate.BindingDriver, format([[
        self:RunFor(self:GetFrameRef("debindtest_hover"), self:GetAttribute(%q))
    ]], attribute));
end

function Kit.HoverEnter(frame)
    RunHoverBody(frame, "setup_onenter");
end

function Kit.HoverLeave(frame)
    RunHoverBody(frame, "setup_onleave");
end

--- The hovered unit as the restricted side holds it. Hover has no insecure mirror at all
--- (2026-08-22).
function Kit.GetHoverUnit()
    local answer = Kit.ReadSecureUnit("unitframe");
    if (not (answer and answer.present)) then
        return nil;
    end
    return answer.value;
end

--- Filled or emptied, and **deliberately not which unit**: the case compares the unit next, and a
--- wait that already agreed would be the assertion written twice.
function Kit.WaitForHoverSlot(filled, limit)
    return Kit.WaitUntil(function()
        return (Kit.GetHoverUnit() ~= nil) == filled;
    end, limit);
end

--- A secure header standing in for another addon's.
local fakeHeader;

function Kit.FakeHeader()
    if (not fakeHeader) then
        fakeHeader = _G.DebindTestFakeHeader
            or CreateFrame("Frame", "DebindTestFakeHeader", UIParent, "SecureHandlerBaseTemplate");
        function fakeHeader:ReportHovered(value)
            fakeHeader.__hovered = value;
        end
        function fakeHeader:ReportPost(value)
            fakeHeader.__post = value;
        end
    end
    return fakeHeader;
end

-----------------------------------------------------------
-- The window
-----------------------------------------------------------

--- Text into an edit box the way typing puts it there. **`SetText` alone does not run
--- `OnTextChanged`**, where the macro editor lights [Cancel] and the search box sets its term; two
--- cases that typed with `SetText` measured nothing and reported a bug Debind did not have. A missing
--- script is false, so the day the XML wiring goes, the case fails rather than passing.
function Kit.TypeInto(editBox, text)
    editBox:SetText(text);
    local script = editBox:GetScript("OnTextChanged");
    if (not script) then
        return false;
    end
    script(editBox, true);
    return true;
end

--- The left column's drawn row for `action`.
function Kit.LeftRowOf(action)
    for _, elementData in DebindResultPanel.ContentArea.ScrollBox:GetDataProvider():EnumerateEntireRange() do
        if (elementData.row and elementData.row.action == action) then
            return elementData;
        end
    end
end

function Kit.OpenOverviewWithNothingPicked()
    DebindFrame:Show();
    Kit.AddTeardown(function()
        DebindFrame:CloseWindow();
    end);
    DebindLayerPanel:SetSelectedAction(nil);
    DebindResultPanel:RefreshKeyboard();
end

--- The seat in `PANELS` (a local in `DebindUI.lua`) that resolves to `DebindFrame[panelKey]`.
--- **Found, not copied**: a number kept in step by hand that drifted would not raise, it would
--- measure another panel and pass. A seat that cannot be found raises, so the case says so.
---
--- The storage seat resolves only while the store is there (`ResolvePanel`), so a case that takes
--- the store away asks for the seat first.
local panelIDs = {};

function Kit.PanelID(panelKey)
    if (not panelIDs[panelKey]) then
        local wanted = DebindFrame[panelKey];
        -- `ResolvePanel` raises past the last seat, which is what ends the walk.
        for id = 1, 20 do
            local ok, panel = pcall(DebindFrame.ResolvePanel, DebindFrame, id);
            if (not ok) then
                break;
            end
            if (wanted and panel == wanted) then
                panelIDs[panelKey] = id;
                break;
            end
        end
    end
    return panelIDs[panelKey] or error("no seat in the window resolves to " .. panelKey, 2);
end
