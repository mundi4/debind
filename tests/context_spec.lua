-- Which keys the game has taken for itself, and what the addon does about them.
--
-- The house editor claims part of the keyboard while it is open (`bindingContext` in
-- `Bindings_Standard.xml`). `SetOverrideBinding` sits above that by definition, so left alone we
-- would take the editor's own keys inside the editor. They are not ours, so we stand back -- and
-- only on the keys that overlap, because this addon is not only for combat keys.
--
-- **This file had no test of any kind** (`.zzz/refactor-candidates.md` 10, opened 2026-08-04). It
-- was checked by opening the editor and pressing keys, and the reason was the harness: it read
-- pure logic only, and this one builds a frame when it loads. That line is gone
-- (`going-headless-outside-the-ui.md`) -- the file is read whole now, on a frame shell.

return function(DebindPrivate)
    local shim = require("wow_shim");

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    local HOUSING = _G.Enum.BindingContext.Housing;
    local NONE = _G.Enum.BindingContext.None;

    --- Stands the client's binding table up. `bindings` is what `GetNumBindings` walks and
    --- `contexts` says which context claims which action; a binding with no entry is one the
    --- client answers nil for, which is what a header row is.
    local function World(bindings, contexts, active)
        shim.world.bindings = bindings or {};
        shim.world.bindingContexts = contexts or {};
        shim.world.activeBindingContexts = active or {};
    end

    --- Back to a client with nothing bound and no context open, which is where every other spec
    --- expects to find it.
    local function Reset()
        World();
        DebindPrivate.RefreshYieldedKeys();
    end

    ---------------------------------------------------------------------------
    -- What gets yielded
    ---------------------------------------------------------------------------

    -- With the editor open, the keys its own bindings sit on stop being ours.
    test("an active context's keys are yielded", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });

        check(DebindPrivate.RefreshYieldedKeys() == true, "nothing changed");
        check(DebindPrivate.IsKeyYielded("F5") == true, "F5 was not yielded");
        Reset();
    end);

    -- **The gate is whether any context is active, not whether one exists.** The same table with
    -- the editor shut yields nothing, and that is the ordinary state of every client.
    test("a context that exists but is not active yields nothing", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            {});

        DebindPrivate.RefreshYieldedKeys();
        check(DebindPrivate.IsKeyYielded("F5") == false, "F5 was yielded with the editor shut");
        Reset();
    end);

    -- **A header row is not a binding.** The client answers no context for one, and asking it for
    -- keys is meaningless -- walking it as though it were claims whatever `GetBindingKey` returns
    -- for a name that is not an action.
    test("a header row claims nothing", function()
        World(
            {
                { action = "BINDING_HEADER_HOUSING", keys = { "F6" } },
                { action = "HOUSING_MODE_DECOR", keys = { "F5" } },
            },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });

        DebindPrivate.RefreshYieldedKeys();
        check(DebindPrivate.IsKeyYielded("F5") == true, "F5 was not yielded");
        check(DebindPrivate.IsKeyYielded("F6") == false, "a header row's key was yielded");
        Reset();
    end);

    -- An action explicitly filed under "no context" is not a claim either.
    test("the None context claims nothing", function()
        World(
            { { action = "JUMP", keys = { "SPACE" } } },
            { JUMP = NONE },
            { [HOUSING] = true });

        DebindPrivate.RefreshYieldedKeys();
        check(DebindPrivate.IsKeyYielded("SPACE") == false, "a None-context key was yielded");
        Reset();
    end);

    -- **Both keys of a two-key binding**, and none of a binding with no key at all. The client
    -- gives an action up to two, and taking only the first leaves the second ours inside the
    -- editor.
    test("every key of a claimed action is yielded, and an unbound one claims nothing", function()
        World(
            {
                { action = "HOUSING_MODE_DECOR", keys = { "F5", "SHIFT-F5" } },
                { action = "HOUSING_PLACE", keys = {} },
            },
            { HOUSING_MODE_DECOR = HOUSING, HOUSING_PLACE = HOUSING },
            { [HOUSING] = true });

        DebindPrivate.RefreshYieldedKeys();
        check(DebindPrivate.IsKeyYielded("F5") == true, "the first key was not yielded");
        check(DebindPrivate.IsKeyYielded("SHIFT-F5") == true, "the second key was not yielded");
        Reset();
    end);

    -- A context can be open with nothing bound under it. Nothing is yielded, and nothing errors.
    test("an active context with no keys bound yields nothing", function()
        World(
            { { action = "HOUSING_PLACE", keys = {} } },
            { HOUSING_PLACE = HOUSING },
            { [HOUSING] = true });

        check(DebindPrivate.RefreshYieldedKeys() == false, "an empty claim reported a change");
        Reset();
    end);

    ---------------------------------------------------------------------------
    -- Whether anything changed
    ---------------------------------------------------------------------------

    -- **The answer drives a rebuild, so a false "yes" costs one for nothing.** The same set
    -- arriving in a different order is the same set.
    test("the same set in a different order is not a change", function()
        World(
            {
                { action = "HOUSING_MODE_DECOR", keys = { "F5" } },
                { action = "HOUSING_PLACE", keys = { "F6" } },
            },
            { HOUSING_MODE_DECOR = HOUSING, HOUSING_PLACE = HOUSING },
            { [HOUSING] = true });
        check(DebindPrivate.RefreshYieldedKeys() == true, "the first claim reported no change");

        World(
            {
                { action = "HOUSING_PLACE", keys = { "F6" } },
                { action = "HOUSING_MODE_DECOR", keys = { "F5" } },
            },
            { HOUSING_MODE_DECOR = HOUSING, HOUSING_PLACE = HOUSING },
            { [HOUSING] = true });
        check(DebindPrivate.RefreshYieldedKeys() == false, "reordering reported a change");
        Reset();
    end);

    -- **Both directions of "it moved".** A key gained and a key lost each have to answer yes, and
    -- the second one is the half that is easy to leave out: comparing only what is newly claimed
    -- misses the editor closing.
    test("a key gained and a key lost both count as a change", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });
        DebindPrivate.RefreshYieldedKeys();

        World(
            {
                { action = "HOUSING_MODE_DECOR", keys = { "F5" } },
                { action = "HOUSING_PLACE", keys = { "F6" } },
            },
            { HOUSING_MODE_DECOR = HOUSING, HOUSING_PLACE = HOUSING },
            { [HOUSING] = true });
        check(DebindPrivate.RefreshYieldedKeys() == true, "a key gained reported no change");

        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });
        check(DebindPrivate.RefreshYieldedKeys() == true, "a key lost reported no change");
        check(DebindPrivate.IsKeyYielded("F6") == false, "the lost key is still yielded");
        Reset();
    end);

    ---------------------------------------------------------------------------
    -- What yielding does to the bindings
    ---------------------------------------------------------------------------
    --
    -- **The rebuild bakes a claimed key like any other now.** Standing back happens on the
    -- restricted side, where the claim is added to the other reasons a key goes over
    -- (`UpdateGivenBackKeys`), and what that comes to is `giveback_spec.lua`'s to read. What is
    -- left here is that the rebuild does not settle it early: a key the editor has taken has to
    -- still be ours, or the restricted side has nothing to hand over and nothing to put back.
    --
    -- **A fight still stops both.** Nothing crosses into the restricted side under lockdown either,
    -- so an editor that opens or closes mid-fight waits for `PLAYER_REGEN_ENABLED` exactly as the
    -- rebuild used to (`giving-keys-back.md` §6).

    local Constants = DebindPrivate.Constants;
    local GUID = "Player-1-TESTGUID";

    --- **The yield is recomputed inside here**, after `InitDB` has handed the options over, because
    --- what gets collected depends on two of them.
    local function Profile(actions, options)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = options,
            layers = {
                account = { GENERAL = { [0] = actions } },
                [GUID] = { [Constants.PLAYER_CLASS] = {} },
            },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
        DebindPrivate.RefreshYieldedKeys();
        DebindPrivate.BuildKeyMap();
        return DebindPrivate.KeyMap;
    end

    -- **The claimed key is baked like any other.** It used to be dropped here, and a rebuild is the
    -- only thing that could put it back -- so the editor closing during a fight left the key dead
    -- until the fight ended.
    test("a yielded key stays in KeyMap", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });

        local keyMap = Profile({
            { type = Constants.SPELL, value = 585, key = "F5", seq = 1 },
            { type = Constants.SPELL, value = 774, key = "F6", seq = 2 },
        });
        check(keyMap["F5"] ~= nil, "a yielded key left KeyMap");
        check(keyMap["F6"] ~= nil, "a key nobody claimed was dropped");

        Reset();
    end);

    -- **Off, nothing is collected at all**, so nothing is handed over for the editor. The row is on
    -- with the value absent, which every test above is standing on.
    test("the House Editor row off claims nothing", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });

        Profile({
            { type = Constants.SPELL, value = 585, key = "F5", seq = 1 },
        }, { giveBackInBindingContext = false });
        check(DebindPrivate.IsKeyYielded("F5") == false, "the key is still reported as yielded");

        Reset();
    end);

    -- **The hold reaches past a claimed key too.** With `giveBackWhenNoActionRuns` off, a key whose
    -- actions the rebuild leaves out is still held (`KeysOnLiveLayers`, `UpdateBindingsMap`), and a claim no
    -- longer stops that -- the restricted side is what hands it over, and it can only hand over a
    -- key we hold.
    test("a yielded key whose action the rebuild leaves out is still held", function()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });
        DebindPrivate.RefreshYieldedKeys();

        local otherSpec = { [select(3, UnitClass("player"))] = Constants.SpecIndexFlag(2) };
        Profile({
            { type = Constants.SPELL, value = 585, key = "F5", seq = 1,
                conditions = { specs = otherSpec } },
            { type = Constants.SPELL, value = 774, key = "F6", seq = 2,
                conditions = { specs = otherSpec } },
        }, { giveBackWhenNoActionRuns = false });
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        check(DebindPrivate.IsKeyOurs("F6"), "the key nobody claimed was not held");
        check(DebindPrivate.IsKeyOurs("F5"), "the yielded key was not held");

        Reset();
    end);

    ---------------------------------------------------------------------------
    -- What a fight held back
    ---------------------------------------------------------------------------

    local frames = require("wow_frames");

    --- How many times the claimed keys crossed since `mark`.
    local function Crossings(mark)
        local n = 0;
        for _, e in ipairs(frames.since(mark)) do
            if (e.kind == "Execute" and type(e.body) == "string" and e.body:find("^wipe%(ContextKeys%)")) then
                n = n + 1;
            end
        end
        return n;
    end

    --- The editor opening in a fight: the claimed keys are worked out, and their crossing waits.
    local function EditorOpensInFight()
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            {});
        Profile({ { type = Constants.SPELL, value = 585, key = "F5", seq = 1 } });
        shim.world.inCombat = true;
        shim.world.activeBindingContexts = { [HOUSING] = true };
        check(frames.fireEvent("HOUSE_EDITOR_MODE_CHANGED") > 0, "nobody is listening for the editor");
        frames.drainTimers();
    end

    local loggedIn = false;
    local function LogIn()
        if (not loggedIn) then
            loggedIn = true;
            check(frames.fireEvent("PLAYER_LOGIN") > 0, "nothing is listening for PLAYER_LOGIN");
        end
        frames.drainTimers();
    end

    -- **The rebuild owed after the fight carries them over itself** (`ApplyGiveBack`), so the end of
    -- the fight does not hand them over a frame ahead of it: that would be the same crossing and the
    -- same pass over every key we hold, twice.
    test("claimed keys held by a fight cross once, with the rebuild owed after it", function()
        LogIn();
        EditorOpensInFight();
        DebindPrivate.UpdateBindings(Constants.REBUILD.OPTIONS);
        frames.drainTimers();
        check(DebindPrivate.updateBindingsSuspended, "bad premise: nothing is owed after the fight");
        shim.world.inCombat = false;

        local mark = frames.mark();
        frames.fireEvent("PLAYER_REGEN_ENABLED");
        frames.drainTimers();
        check(Crossings(mark) == 1, "the claimed keys crossed " .. Crossings(mark) .. " times");
        check(DebindPrivate.IsKeyYielded("F5"), "F5 is not yielded after the fight");
        Reset();
    end);

    test("claimed keys held by a fight cross at its end where nothing is rebuilt", function()
        LogIn();
        EditorOpensInFight();
        check(not DebindPrivate.updateBindingsSuspended, "bad premise: a rebuild is owed");
        shim.world.inCombat = false;

        local mark = frames.mark();
        frames.fireEvent("PLAYER_REGEN_ENABLED");
        check(Crossings(mark) == 1, "the claimed keys crossed " .. Crossings(mark) .. " times");
        frames.drainTimers();
        check(Crossings(mark) == 1, "the claimed keys crossed again: " .. Crossings(mark));
        Reset();
    end);

    -- The editor opening or closing fires HouseEditor.StateUpdated and no mode change
    -- (BindingContexts.lua's two triggers), so that one has to rework the claimed keys on its own.
    test("the editor opening yields its keys through HouseEditor.StateUpdated", function()
        LogIn();
        Profile({ { type = Constants.SPELL, value = 585, key = "F5", seq = 1 } });
        World(
            { { action = "HOUSING_MODE_DECOR", keys = { "F5" } } },
            { HOUSING_MODE_DECOR = HOUSING },
            { [HOUSING] = true });
        check(not DebindPrivate.IsKeyYielded("F5"), "bad premise: F5 was yielded before the editor said anything");
        EventRegistry:TriggerEvent("HouseEditor.StateUpdated");
        frames.drainTimers();
        check(DebindPrivate.IsKeyYielded("F5"), "F5 is not yielded once the editor opened");
        Reset();
    end);

    return T;
end
