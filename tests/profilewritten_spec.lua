-- How a write to the profile ends (`ProfileWritten`): it announces itself once, in a fight too, and
-- asks for one rebuild of what it wrote; and each operation of the core ends in it once.
--
-- The announcement is counted off the core's registry (`Signals.lua`); the rebuild it asks for is
-- read off the bench's report of what each build took.

return function(DebindPrivate)
    local Copies = require("copies")(DebindPrivate);
    local Constants = DebindPrivate.Constants;
    local K = Constants.REBUILD;
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local Signals = DebindPrivate.Signals;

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

    local ME = "Player-1-PROFILEGATE";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq)
        return { type = Constants.SPELL, value = value, key = key, seq = seq };
    end

    local announced = 0;
    local listener = {};
    Signals:RegisterCallback(Signals.Event.OnProfileChanged, function()
        announced = announced + 1;
    end, listener);

    local taken = {};
    DebindPrivate.Bench = {
        Ask = function() return nil; end,
        Report = function(name, ...)
            if (name == "rebuildTaken") then
                local kinds = ...;
                taken[#taken + 1] = { kinds = kinds };
            end
        end,
    };

    --- A fresh profile, loaded and built once, and nothing counted.
    local function Load(actions, switches)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = actions or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = switches or {} } } },
        };
        DebindPrivate.InitDB();
        shim.world.inCombat = false;
        DebindPrivate.updateBindingsSuspended = nil;
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, true) == true, "the first build declined");
        frames.drainTimers();
        announced = 0;
        for i = #taken, 1, -1 do taken[i] = nil; end
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    --- The one build the writes above asked for, taken off the queue.
    local function Built()
        frames.drainTimers();
        check(#taken == 1, "built " .. #taken .. " times");
        return taken[1];
    end

    ---------------------------------------------------------------------------
    -- What the end of a write announces and asks for
    ---------------------------------------------------------------------------

    test("a write announces itself at its end, and queues one rebuild of what it wrote", function()
        local actions = Load({ Spell(585, "F1", 1) });
        actions[1].value = 586;
        check(announced == 0, "the write announced itself before it was done");
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ actions[1] }));
        check(announced == 1, "announced " .. announced .. " times");
        check(#taken == 0, "the write built on the spot");
        local build = Built();
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
    end);

    -- **The point of announcing at the write and not at the rebuild**: in a fight the rebuild is
    -- refused and owed until it ends, while the profile has already moved.
    test("a write in a fight is announced at once, and its rebuild is owed", function()
        local actions = Load({ Spell(585, "F1", 1) });
        shim.world.inCombat = true;
        actions[1].value = 586;
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ actions[1] }));
        check(announced == 1, "a write in a fight announced " .. announced .. " times");
        frames.drainTimers();
        check(DebindPrivate.updateBindingsSuspended, "the refused rebuild is not owed");
        shim.world.inCombat = false;
    end);

    test("a write the rebuild reads nothing of is announced and builds nothing", function()
        local actions = Load({ Spell(585, "F1", 1) });
        local arrived = Spell(586, "F1", 1);
        arrived.arrivalID = 3;
        actions[#actions + 1] = arrived;
        DebindPrivate.ProfileWritten(Constants.NOTHING_TO_REBUILD);
        check(announced == 1, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued for it");
    end);

    -- **An empty mask is not the answer that nothing is to be rebuilt.** A writer that ORs its kinds
    -- together and ends on none of them meant to say something.
    test("a mask that came out empty rebuilds everything", function()
        local actions = Load({ Spell(585, "F1", 1) });
        actions[1].value = 586;
        local ok, err = pcall(DebindPrivate.ProfileWritten, 0);
        if (Constants.DEBUG) then
            check(not ok and tostring(err):find("is not a rebuild kind", 1, true),
                "a development build let the empty mask through: " .. tostring(err));
        else
            check(ok, "a user's build raised: " .. tostring(err));
            check(announced == 1, "announced " .. announced .. " times");
            local build = Built();
            check(build.kinds == K.EVERYTHING, "the rebuild took " .. tostring(build.kinds));
        end
    end);

    -- **An action that is in no layer cannot say it was live**, so what took it out answers for it
    -- (`UpdateActions`); what is asked of the actions still in place is where they are now.
    test("the actions a write finishes with answer for the layer they are in", function()
        local actions = Load({ Spell(585, "F1", 1) });
        check(DebindPrivate.ActionsWritten({ actions[1] }) == K.ACTIONS, "an action in a loaded layer");
        check(DebindPrivate.ActionsWritten({ Spell(9, "F9", 1) }) == Constants.NOTHING_TO_REBUILD,
            "an action in no layer");
    end);

    ---------------------------------------------------------------------------
    -- The core's writes end in it once
    ---------------------------------------------------------------------------

    --- Runs `write` and answers how many times it announced and what its one rebuild took.
    local function OneWrite(write)
        write();
        local times = announced;
        return times, Built();
    end

    test("making, renaming and deleting a switch each announce once and rebuild the switches", function()
        Load({ Spell(585, "F1", 1) });
        for _, step in ipairs({
            { "made", function() DebindPrivate.CreateSwitch("$a"); end },
            { "renamed", function() DebindPrivate.RenameSwitch("$a", "$b"); end },
            { "deleted", function() DebindPrivate.DeleteSwitch("$b"); end },
        }) do
            announced = 0;
            for i = #taken, 1, -1 do taken[i] = nil; end
            local times, build = OneWrite(step[2]);
            check(times == 1, step[1] .. ": announced " .. times .. " times");
            check(build.kinds == K.SWITCHES, step[1] .. ": the rebuild took " .. tostring(build.kinds));
        end
    end);

    -- **Negative of the one above.** Without it that case also passes on an operation that announces
    -- every call, written or not.
    test("a switch operation that wrote nothing announces nothing", function()
        Load({ Spell(585, "F1", 1) });
        check(not DebindPrivate.DeleteSwitch("$nothere"), "it answered that it deleted");
        check(not DebindPrivate.SetSwitchAnswer("$nothere", nil, Constants.SWITCH_MODES.MANUAL, true),
            "it answered that it wrote");
        check(announced == 0, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
    end);

    -- **The actions a rename rewrites are a write of actions too**, inside the rename's.
    test("a rename that rewrites an action rebuilds the actions as well", function()
        local switch = { ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL } };
        local action = Spell(585, "F1", 1);
        action.conditions = { ["$a"] = true };
        Load({ action }, switch);
        local times, build = OneWrite(function() DebindPrivate.RenameSwitch("$a", "$b"); end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS + K.SWITCHES, "the rebuild took " .. tostring(build.kinds));
    end);

    test("merging a switch announces once", function()
        Load({}, {
            ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL },
            ["$b"] = { mode = Constants.SWITCH_MODES.MANUAL },
        });
        local times, build = OneWrite(function() DebindPrivate.MergeSwitch("$a", "$b"); end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.SWITCHES, "the rebuild took " .. tostring(build.kinds));
        check(DebindPrivate.Switches["$a"] == nil and DebindPrivate.Switches["$b"] ~= nil,
            "the loser was not the one deleted");
    end);

    test("putting the options back rebuilds them", function()
        Load({});
        local times, build = OneWrite(function() DebindPrivate.ResetOptions(); end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.OPTIONS, "the rebuild took " .. tostring(build.kinds));
    end);

    -- Two switches and a row of another class are four assignments of one press, built once and announced once.
    test("the switches a snapshot brings whole are one write, and one row of a switch there is one", function()
        local MODES = Constants.SWITCH_MODES;
        Load({});
        local layerID = DebindPrivate.GetLayerID(0, false);
        local times, build = OneWrite(function()
            DebindPrivate.ImportSwitches({
                { name = "$new", owner = "account", class = "GENERAL", spec = 0, row = { mode = MODES.MANUAL, resetValue = true } },
                { name = "$new", owner = "account", class = "MAGE", spec = 1, row = { mode = MODES.IGNORE } },
                { name = "$new", owner = "account", class = Constants.PLAYER_CLASS, spec = 0, row = { mode = MODES.IGNORE } },
                { name = "$other", owner = "account", class = "GENERAL", spec = 0, row = { mode = MODES.IGNORE } },
            });
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.SWITCHES, "the rebuild took " .. tostring(build.kinds));
        check(DebindPrivate.Switches["$new"].resetValue == true and DebindPrivate.Switches["$other"] ~= nil, "a root was not written");
        check(DebindPrivate.GetSwitchAnswerAt("$new", DebindPrivate.GetSwitchLayerKey(layerID)) == MODES.IGNORE, "the row was not written");

        announced = 0;
        for i = #taken, 1, -1 do taken[i] = nil; end
        times, build = OneWrite(function()
            DebindPrivate.ImportSwitchRow("$new", 1, { mode = MODES.MANUAL, resetValue = false });
        end);
        check(times == 1 and build.kinds == K.SWITCHES, "a row of a switch there is announced " .. times .. " times");
    end);

    test("a snapshot's switch row for a layer with no key writes nothing and announces nothing", function()
        Load({}, { ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL } });
        local guid = DebindPrivate.playerGUID;
        DebindPrivate.playerGUID = nil;
        local ok, written = pcall(DebindPrivate.ImportSwitchRow, "$a", DebindPrivate.GetLayerID(0, true),
            { mode = Constants.SWITCH_MODES.IGNORE });
        DebindPrivate.playerGUID = guid;
        check(ok, tostring(written));
        check(written == false, "it answered that it wrote");
        check(announced == 0, "announced " .. announced .. " times");
        check(DebindPrivate.Switches["$a"].mode == Constants.SWITCH_MODES.MANUAL, "the root was written");
    end);

    test("moving a key group onto an occupied key is one write", function()
        local actions = Load({ Spell(585, "F1", 1), Spell(586, "F2", 1) });
        local times, build = OneWrite(function()
            Copies.MoveKeyGroup({ actions[1] }, "F2", { actions[2] }, true);
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
        check(actions[1].key == "F2" and actions[2].key == nil,
            "the keys are " .. tostring(actions[1].key) .. " and " .. tostring(actions[2].key));
    end);

    test("moving a key group onto a free key is one write", function()
        local actions = Load({ Spell(585, "F1", 1), Spell(586, "F2", 1) });
        local times, build = OneWrite(function()
            Copies.MoveKeyGroup({ actions[1] }, "F3", {}, true);
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
        check(actions[1].key == "F3" and actions[2].key == "F2",
            "the keys are " .. tostring(actions[1].key) .. " and " .. tostring(actions[2].key));
    end);

    -- **The other answer to an occupied key**: the occupants stay where they are.
    test("moving a key group onto an occupied key and leaving its occupants is one write", function()
        local actions = Load({ Spell(585, "F1", 1), Spell(586, "F2", 1) });
        local times, build = OneWrite(function()
            Copies.MoveKeyGroup({ actions[1] }, "F2", { actions[2] }, false);
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
        check(actions[1].key == "F2" and actions[2].key == "F2",
            "the keys are " .. tostring(actions[1].key) .. " and " .. tostring(actions[2].key));
    end);

    test("taking a badge off is a write, and taking none off is not", function()
        local arrived = Spell(585, "F1", 1);
        arrived.arrivalID = 4;
        local plain = Spell(586, "F2", 1);
        Load({ arrived, plain });
        Copies.TakeBadgesOff({ plain });
        check(announced == 0, "taking off a badge that was not there announced " .. announced .. " times");
        local times, build = OneWrite(function() Copies.TakeBadgesOff({ arrived }); end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
    end);

    test("writing an entry onto an action in a loaded layer rebuilds the actions", function()
        local actions = Load({ Spell(585, "F1", 1) });
        local times, build = OneWrite(function()
            Copies.Replace(actions[1], Constants.SPELL, 587);
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
    end);

    -- **Another class's cell is in the profile and in no loaded layer**: the Storage tab's live row
    -- draws it, so a write there is announced, and no rebuild reads it. **No write the UI makes reaches
    -- this cell** (it has no copy of an action in no loaded layer), so the write is made by hand and the
    -- tail is what is asked.
    test("a write to an action in another class's cell is announced and builds nothing", function()
        Load({});
        local theirs = Spell(585, "F1", 1);
        _G.DebindVars.layers.account.MAGE = { [0] = { theirs } };
        theirs.value = 587;
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ theirs }));
        check(announced == 1, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued for a cell no layer loads");
    end);

    test("an arrival placed with its badges on is announced and builds nothing", function()
        Load({});
        local arrived = Spell(585, "F1", 1);
        arrived.arrivalID = DebindPrivate.NextArrivalID();
        DebindPrivate.PlaceArrivedActions({ { scope = "general", action = arrived } });
        check(announced == 1, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued for a badged arrival");
    end);

    ---------------------------------------------------------------------------
    -- A write that wrote nothing ends nowhere
    ---------------------------------------------------------------------------

    -- **Decided once, at the set that was written**: an empty one is nil, and nil announces nothing.
    -- No operation guards the empty set for the tail, so each of these goes through its own path.
    test("an empty set of written actions announces nothing and asks for nothing", function()
        Load({ Spell(585, "F1", 1) });
        check(DebindPrivate.ActionsWritten({}) == nil, "an empty set answered something");
        DebindPrivate.ProfileWritten(nil);
        check(announced == 0, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
    end);

    test("an operation handed an empty set announces nothing", function()
        local actions = Load({ Spell(585, "F1", 1) });
        DebindPrivate.UpdateActions({});
        -- A copy nobody changed is as good as none.
        DebindPrivate.UpdateActions({ DebindPrivate.CopyOfAction(actions[1]) });
        check(announced == 0, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
        check(actions[1].key == "F1", "the action was touched");
    end);

    ---------------------------------------------------------------------------
    -- Every operation that wrote ends once, with the kind of what it wrote
    ---------------------------------------------------------------------------

    --- `run` is the operation on the first action of a profile holding `F1`, and `after` what it left.
    for _, case in ipairs({
        { "taking the key off an action", K.ACTIONS,
            function(a) Copies.ClearKey({ a[1] }); return true; end,
            function(a) return a[1].key == nil and a[1].seq == nil; end },
        { "taking the key off a set", K.ACTIONS,
            function(a) Copies.ClearKey({ a[1] }); return true; end,
            function(a) return a[1].key == nil; end },
        { "giving a set a key", K.ACTIONS,
            function(a) Copies.SetKey({ a[1] }, "F2"); return true; end,
            function(a) return a[1].key == "F2"; end },
        { "editing an action in place", K.ACTIONS,
            function(a)
                Copies.Update({ a[1] }, function(copies) copies[1].priority = 2; end);
                return true;
            end,
            function(a) return a[1].priority == 2 and a[1].seq == 1; end },
        { "deleting an action", K.ACTIONS,
            function(a) Copies.Delete({ a[1] }); return true; end,
            function(a) return DebindPrivate.FindLayerID(a[1]) == nil; end },
    }) do
        test(case[1] .. " announces once and rebuilds the actions", function()
            local actions = Load({ Spell(585, "F1", 1) });
            local times, build = OneWrite(function()
                check(case[3](actions), "the operation answered that it wrote nothing");
            end);
            check(times == 1, "announced " .. times .. " times");
            check(build.kinds == case[2], "the rebuild took " .. tostring(build.kinds));
            check(case[4](actions), "the action is not what the operation left");
        end);
    end

    test("making an action's macro text announces once and rebuilds the actions", function()
        shim.world.spells[774] = { name = "Rejuvenation", iconID = 136081 };
        local actions = Load({ Spell(774, "F1", 1) });
        local times, build = OneWrite(function()
            check(Copies.ConvertToMacroText(actions[1]), "the conversion declined");
        end);
        check(times == 1, "announced " .. times .. " times");
        check(build.kinds == K.ACTIONS, "the rebuild took " .. tostring(build.kinds));
        check(actions[1].type == Constants.MACROTEXT, "the type is " .. tostring(actions[1].type));
    end);

    -- **Negative of the cases above.** Each of these answers that it wrote nothing, and must not
    -- announce it.
    test("an operation that wrote nothing announces nothing", function()
        local keyless = Spell(585, nil, nil);
        local actions = Load({ Spell(585, "F1", 1), keyless });
        Copies.ClearKey({ keyless });
        Copies.SetKey({ actions[1] }, "F1");
        check(not Copies.ConvertToMacroText({ type = Constants.GIVEBACK }), "a command was converted");
        check(announced == 0, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
    end);

    test("answering and unanswering an override each announce once and rebuild the switches", function()
        Load({}, { ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL } });
        local layerKey = DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(1, true));
        check(layerKey, "this character has no layer key");
        local steps = {
            { "answered", function()
                check(DebindPrivate.SetSwitchAnswer("$a", layerKey, Constants.SWITCH_MODES.MANUAL, true),
                    "it answered that it wrote nothing");
            end },
            { "given an expression", function()
                check(DebindPrivate.SetSwitchExpression("$a", layerKey, "[combat]"),
                    "it answered that it wrote nothing");
            end },
            { "taken off", function()
                check(DebindPrivate.RemoveSwitchOverride("$a", layerKey), "it answered that it wrote nothing");
            end },
        };
        for _, step in ipairs(steps) do
            announced = 0;
            for i = #taken, 1, -1 do taken[i] = nil; end
            local times, build = OneWrite(step[2]);
            check(times == 1, step[1] .. ": announced " .. times .. " times");
            check(build.kinds == K.SWITCHES, step[1] .. ": the rebuild took " .. tostring(build.kinds));
        end
    end);

    test("an override nothing holds is neither expressed nor taken off", function()
        Load({}, { ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL } });
        local layerKey = DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(1, true));
        check(not DebindPrivate.SetSwitchExpression("$a", layerKey, "[combat]"), "an expression was written");
        check(not DebindPrivate.RemoveSwitchOverride("$a", layerKey), "an override was taken off");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    Signals:UnregisterCallback(Signals.Event.OnProfileChanged, listener);
    DebindPrivate.Bench = nil;
    return T;
end
