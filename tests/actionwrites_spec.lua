-- The writes the action menu makes outside the menu's own file: taking actions out, and swapping
-- two actions' order. Each ends in one `ProfileWritten` of its own, so the rebuild is asked for once
-- and `OnProfileChanged` goes out once.

return function(DebindPrivate, DebindStorage)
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

    local ME = "Player-1-ACTIONWRITES";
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

    --- A fresh profile built once, with `second` filed into the second layer, and nothing counted.
    local function Load(first, second)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        shim.world.inCombat = false;
        DebindPrivate.updateBindingsSuspended = nil;
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, true) == true, "the first build declined");
        frames.drainTimers();
        local other = DebindPrivate.GetProfileLayer(2);
        if (second) then
            for i = 1, #second do
                other:Insert(second[i]);
            end
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(second));
            frames.drainTimers();
        end
        announced = 0;
        for i = #taken, 1, -1 do taken[i] = nil; end
        return DebindPrivate.GetProfileLayer(1).actions, other.actions;
    end

    --- The errors that reached the handler since `before`, taken off so the run does not fail on them.
    local function TakeErrors(before)
        local list = {};
        while (#shim.world.reportedErrors > before) do
            list[#list + 1] = table.remove(shim.world.reportedErrors, before + 1);
        end
        return table.concat(list, " | ");
    end

    local function Seqs(actions)
        local list = {};
        for i = 1, #actions do
            list[i] = actions[i].value .. "=" .. tostring(actions[i].seq);
        end
        return table.concat(list, ",");
    end

    test("deleting actions in two layers is one write, renumbers each group left, and leaves no action behind", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) },
            { Spell(4, "F2", 1), Spell(5, "F2", 2) });
        local before = #shim.world.reportedErrors;
        local gone = { first[2], second[1] };

        Copies.Delete(gone);

        check(announced == 1, "announced " .. announced .. " times");
        frames.drainTimers();
        check(#taken == 1, "built " .. #taken .. " times");
        check(taken[1].kinds == K.ACTIONS, "the rebuild took " .. tostring(taken[1].kinds));
        local errors = TakeErrors(before);
        check(errors == "", "the net reported: " .. errors);
        check(Seqs(first) == "1=1,3=2", "layer one: " .. Seqs(first));
        check(Seqs(second) == "5=1", "layer two: " .. Seqs(second));
        check(DebindPrivate.FindLayerID(gone[1]) == nil and DebindPrivate.FindLayerID(gone[2]) == nil,
            "a deleted action is still in a layer");
    end);

    -- **Negative of the one above.** Without it a delete that always announces and rebuilds passes. A
    -- copy whose original is already gone is skipped, since a menu stays open while the action under
    -- it can be deleted.
    test("deleting an action no layer holds writes nothing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        DebindPrivate.DeleteActions({ copy });
        check(announced == 1, "the first delete announced " .. announced .. " times");
        frames.drainTimers();
        announced = 0;
        DebindPrivate.DeleteActions({ copy });
        check(announced == 0, "announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
    end);

    test("moving an action to another layer is one write and puts it at the back of the key group there", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F1", 2) },
            { Spell(3, "F1", 1), Spell(4, "F1", 2) });
        local moving = first[1];
        local before = #shim.world.reportedErrors;

        Copies.Move({ moving }, 2);

        check(announced == 1, "announced " .. announced .. " times");
        frames.drainTimers();
        check(#taken == 1, "built " .. #taken .. " times");
        local errors = TakeErrors(before);
        check(errors == "", "the net reported: " .. errors);
        check(Seqs(first) == "2=1", "the layer it left: " .. Seqs(first));
        check(Seqs(second) == "3=1,4=2,1=3", "the layer it entered: " .. Seqs(second));
        check(second[3] == moving, "the action was not carried as the same table");
    end);

    -- **The menu greys the layer an action is already in only when the whole selection lives in
    -- it**, so a selection spanning layers can name one of them: the others move and the ones
    -- already there stay, in one write, and nothing is refused halfway.
    test("moving a selection across layers to one of them moves the rest and leaves the ones already there", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F2", 1) },
            { Spell(3, "F1", 1) });
        local staying, leaving = second[1], first[1];
        local before = #shim.world.reportedErrors;

        Copies.Move({ leaving, staying }, 2);

        check(announced == 1, "announced " .. announced .. " times");
        local errors = TakeErrors(before);
        check(errors == "", "the net reported: " .. errors);
        check(Seqs(first) == "2=1", "the layer it left: " .. Seqs(first));
        check(Seqs(second) == "3=1,1=2", "the destination: " .. Seqs(second));
        check(second[1] == staying, "the one already there was moved");
    end);

    test("moving only what is already in the destination writes nothing", function()
        local _, second = Load({ Spell(1, "F1", 1) }, { Spell(3, "F1", 1) });
        Copies.Move({ second[1] }, 2);
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("swapping two actions' order is one write and the group stays numbered 1..n", function()
        local actions = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) });
        local before = #shim.world.reportedErrors;

        check(Copies.Swap(actions[1], actions[2]) == true, "it did not answer true");

        check(announced == 1, "announced " .. announced .. " times");
        frames.drainTimers();
        check(#taken == 1, "built " .. #taken .. " times");
        local errors = TakeErrors(before);
        check(errors == "", "the net reported: " .. errors);
        check(Seqs(actions) == "1=2,2=1,3=3", "the group: " .. Seqs(actions));
    end);

    -- **Two actions that are not in one key group have no order to swap.** Their numbers mean
    -- nothing to each other, and only the first one's group would be numbered again afterwards.
    test("swapping actions of different key groups or layers answers false and moves nothing", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F2", 1) },
            { Spell(3, "F1", 5) });
        check(Copies.Swap(first[1], first[2]) == false, "two keys swapped");
        check(Copies.Swap(first[1], second[1]) == false, "two layers swapped");
        check(Seqs(first) == "1=1,2=1" and Seqs(second) == "3=5",
            "the numbers moved: " .. Seqs(first) .. " / " .. Seqs(second));
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("swapping with nothing answers false and writes nothing", function()
        local actions = Load({ Spell(1, "F1", 1) });
        check(Copies.Swap(actions[1], nil) == false, "it did not answer false");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    return T;
end
