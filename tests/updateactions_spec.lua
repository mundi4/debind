-- `CopyOfAction` and `UpdateActions`: the UI changes a copy and hands it back, and the core reads
-- from the difference what was meant. One case for each kind of difference, what it refuses, and
-- that the copies follow the stored actions.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local K = Constants.REBUILD;
    local Copies = require("copies")(DebindPrivate);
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

    local ME = "Player-1-UPDATEACTIONS";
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
                taken[#taken + 1] = { kinds = (...) };
            end
        end,
    };

    --- A fresh profile with `first` in layer 1 and `second` in layer 2, built once, nothing counted.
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

    --- `value=seq` for each action in the array, so a failure shows the numbers.
    local function Seqs(actions)
        local list = {};
        for i = 1, #actions do
            list[i] = actions[i].value .. "=" .. tostring(actions[i].seq);
        end
        return table.concat(list, ",");
    end

    local function Copy(action)
        return DebindPrivate.CopyOfAction(action);
    end

    local function Raises(fn, fragment)
        local ok, err = pcall(fn);
        check(not ok, "it did not raise");
        check(tostring(err):find(fragment, 1, true), "it raised something else: " .. tostring(err));
    end

    ---------------------------------------------------------------------------
    -- The copy
    ---------------------------------------------------------------------------

    test("a copy is one table per action, carries its layer, and shares nothing with the original", function()
        local first = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1,
            conditions = { combat = true } } });
        local copy = Copy(first[1]);
        check(Copy(first[1]) == copy, "a second ask answered another table");
        check(copy ~= first[1], "the copy is the original");
        check(copy.layerID == 1, "layerID is " .. tostring(copy.layerID));
        check(copy.value == 1 and copy.key == "F1" and copy.conditions.combat == true, "the content differs");
        check(copy.conditions ~= first[1].conditions, "the inner table is the original's");
        copy.conditions.combat = nil;
        copy.key = "F2";
        check(first[1].conditions.combat == true and first[1].key == "F1", "a change to the copy reached the original");
    end);

    test("a copy edited and not handed over leaves the original alone and writes nothing", function()
        local first = Load({ Spell(1, "F1", 1) });
        Copy(first[1]).key = "F2";
        check(first[1].key == "F1", "the original changed");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    -- Copies are told at the tail, and only those of what the write touched: the places every write
    -- passes (`Insert`, `Remove`, `RenumberKeyGroup`, `ActionsWritten`) note what they touched.
    test("an action taken out of its layer straight is told at the tail without being handed over", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local gone, kept = Copy(first[2]), Copy(first[1]);
        DebindPrivate.GetProfileLayer(1):Remove(first[2]);
        DebindPrivate.ProfileWritten(K.ACTIONS);
        check(gone.layerID == nil, "the action taken out is still in layer " .. tostring(gone.layerID));
        check(kept.layerID == 1, "an action that stayed lost its layer: " .. tostring(kept.layerID));
    end);

    test("a write that cannot say what it touched asks for every copy", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        first[1].key = "F3";
        DebindPrivate.ProfileWritten(K.ACTIONS);
        check(copy.key == "F1", "a change nobody noted reached the copy without being asked for");
        DebindPrivate.ProfileWritten(K.ACTIONS, true);
        check(copy.key == "F3", "key " .. tostring(copy.key));
    end);

    test("a write of one action leaves the copy of an unrelated one as it is, its inner tables the same tables", function()
        local first = Load({
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1, conditions = { combat = true } },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1, conditions = { combat = true } },
        });
        local written, other = Copy(first[1]), Copy(first[2]);
        local inner = other.conditions;
        written.priority = 5;
        DebindPrivate.UpdateActions({ written });
        check(first[1].priority == 5 and written.priority == 5, "the write did not reach the original and its copy");
        check(other.conditions == inner, "the copy of an action the write did not touch was filled again");
    end);

    -- No key group to renumber, so only `ActionsWritten` can have noted this action.
    test("a field written on an action with no key reaches its copy", function()
        local first = Load({ Spell(1, nil, nil) });
        local copy = Copy(first[1]);
        Copies.Replace(first[1], Constants.SPELL, 17);
        check(first[1].value == 17 and copy.value == 17, "value " .. tostring(copy.value));
    end);

    -- A table that already has a copy is placed again as an arrival. A new arrival has no copy yet, so
    -- this is the only way to see which layer the placement noted.
    test("an arrival placed into a loaded layer tells the copy of that table which layer it is in", function()
        local stored = Load({ Spell(1, "F1", 1) })[1];
        local copy = Copy(stored);
        DebindPrivate.DeleteActions({ copy });
        check(copy.layerID == nil, "the setup left the copy in layer " .. tostring(copy.layerID));
        stored.arrivalID = 1;
        DebindPrivate.PlaceArrivedActions({ { scope = "general", action = stored } });
        check(copy.layerID == 1, "layerID " .. tostring(copy.layerID));
    end);

    test("an arrival placed into a cell no layer loads leaves the copy of that table as it is", function()
        local stored = Load({ Spell(1, "F1", 1) })[1];
        local copy = Copy(stored);
        DebindPrivate.DeleteActions({ copy });
        stored.arrivalID = 1;
        DebindPrivate.PlaceArrivedActions({ { scope = "class", class = "NOSUCHCLASS", spec = 0, action = stored } });
        check(copy.layerID == nil, "layerID " .. tostring(copy.layerID));
    end);

    test("a write that wrote nothing leaves the copies as they are", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        first[1].key = "F3";
        DebindPrivate.ProfileWritten(nil);
        check(copy.key == "F1", "the copy was told of a write that was not announced");
    end);

    test("asking for the copy of a table in no layer raises", function()
        Load({});
        Raises(function() Copy(Spell(1, "F1", 1)); end, "in no layer");
    end);

    ---------------------------------------------------------------------------
    -- The rows of the table
    ---------------------------------------------------------------------------

    test("layerID differing from the original's layer raises, and nothing is written", function()
        local first = Load({ Spell(1, "F1", 1) }, { Spell(2, "F1", 1) });
        local copy = Copy(first[1]);
        copy.layerID = 2;
        Raises(function() DebindPrivate.UpdateActions({ copy }); end, "MoveActions");
        check(#first == 1 and announced == 0, "something was written");
    end);

    test("deleting actions in two layers is one write, closes each group left, and leaves no action behind", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) },
            { Spell(4, "F2", 1), Spell(5, "F2", 2) });
        local gone = { first[2], second[1] };
        local copies = { Copy(gone[1]), Copy(gone[2]) };
        DebindPrivate.DeleteActions(copies);
        check(announced == 1, "announced " .. announced .. " times");
        frames.drainTimers();
        check(#taken == 1 and taken[1].kinds == K.ACTIONS, "the rebuild took " .. tostring(taken[1] and taken[1].kinds));
        check(Seqs(first) == "1=1,3=2", "layer one: " .. Seqs(first));
        check(Seqs(second) == "5=1", "layer two: " .. Seqs(second));
        check(DebindPrivate.FindLayerID(gone[1]) == nil and DebindPrivate.FindLayerID(gone[2]) == nil, "a deleted action is still in a layer");
        check(copies[1].layerID == nil and copies[2].layerID == nil, "a copy still names a layer");
    end);

    test("deleting nothing, and deleting what is already gone, write nothing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        DebindPrivate.DeleteActions({});
        check(announced == 0, "deleting nothing announced " .. announced .. " times");
        DebindPrivate.DeleteActions({ copy });
        frames.drainTimers();
        announced = 0;
        DebindPrivate.DeleteActions({ copy });
        check(announced == 0, "deleting a gone action announced " .. announced .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild was queued");
    end);

    test("a table CopyOfAction did not hand out raises in DeleteActions and MoveActions", function()
        Load({ Spell(1, "F1", 1) });
        Raises(function() DebindPrivate.DeleteActions({ Spell(1, "F1", 1) }); end, "did not hand out");
        Raises(function() DebindPrivate.MoveActions({ Spell(1, "F1", 1) }, 2); end, "did not hand out");
    end);

    test("moving: the action goes to that layer as the same table, behind its key group there", function()
        local first, second = Load(
            { Spell(1, "F1", 1), Spell(2, "F1", 2) },
            { Spell(3, "F1", 1), Spell(4, "F1", 2) });
        local moving = first[1];
        local copy = Copy(moving);
        DebindPrivate.MoveActions({ copy }, 2);
        check(announced == 1, "announced " .. announced .. " times");
        check(Seqs(first) == "2=1", "the layer it left: " .. Seqs(first));
        check(Seqs(second) == "3=1,4=2,1=3", "the layer it entered: " .. Seqs(second));
        check(second[3] == moving, "the action was not carried as the same table");
        check(copy.layerID == 2 and Copy(moving) == copy, "the copy did not follow");
    end);

    test("moving a selection across layers moves the rest and leaves the ones already there", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) }, { Spell(3, "F1", 1) });
        local staying, leaving = second[1], first[1];
        DebindPrivate.MoveActions({ Copy(leaving), Copy(staying) }, 2);
        check(announced == 1, "announced " .. announced .. " times");
        check(Seqs(first) == "2=1", "the layer it left: " .. Seqs(first));
        check(Seqs(second) == "3=1,1=2", "the destination: " .. Seqs(second));
        check(second[1] == staying, "the one already there was moved");
        announced = 0;
        DebindPrivate.MoveActions({ Copy(second[1]) }, 2);
        check(announced == 0, "moving only what is already there announced " .. announced .. " times");
    end);

    test("moving a badged action, or to no layer, raises and writes nothing", function()
        local arrived = Spell(1, "F1", 1);
        arrived.arrivalID = 4;
        local first = Load({ arrived, Spell(2, "F2", 1) });
        local badged, plain = Copy(first[1]), Copy(first[2]);
        Raises(function() DebindPrivate.MoveActions({ plain, badged }, 2); end, "badged");
        Raises(function() DebindPrivate.MoveActions({ plain }, 99); end, "no such layer");
        check(#first == 2 and announced == 0, "something was written");
    end);

    test("copying: the original stays, a table of its own goes behind the key group there, numbered afresh", function()
        local first, second = Load({ Spell(1, "F1", 1) }, { Spell(3, "F1", 1) });
        local original = first[1];
        local made = DebindPrivate.CopyActions({ Copy(original) }, 2);
        check(announced == 1, "announced " .. announced .. " times");
        check(Seqs(first) == "1=1" and first[1] == original, "the original: " .. Seqs(first));
        check(Seqs(second) == "3=1,1=2", "the copy: " .. Seqs(second));
        check(second[2] ~= original, "the copy is the original's table");
        check(#made == 1 and made[1] == Copy(second[2]) and made[1].layerID == 2,
            "the answer is not the copy of the new action in layer 2");
    end);

    test("copying into the layer the action is in adds copies behind its group, and the answer follows the input", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local made = DebindPrivate.CopyActions({ Copy(first[2]), Copy(first[1]) }, 1);
        check(Seqs(first) == "1=1,2=2,2=4,1=3", "the layer: " .. Seqs(first));
        check(#made == 2 and made[1] == Copy(first[3]) and made[2] == Copy(first[4]), "the answer: " .. #made);
    end);

    -- **A group passed in reverse keeps its own order**: placing one at a time would stand them in
    -- the order the UI passed them, and the firing order of the group would change without a word.
    test("moving a key group passed in reverse keeps its order", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) }, { Spell(4, "F1", 1) });
        DebindPrivate.MoveActions({ Copy(first[3]), Copy(first[2]), Copy(first[1]) }, 2);
        check(Seqs(second) == "4=1,3=4,2=3,1=2", "the destination: " .. Seqs(second));
        check(#first == 0, "the layer it left holds " .. #first);
    end);

    test("copying a key group passed in reverse keeps its order", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) }, { Spell(4, "F1", 1) });
        local made = DebindPrivate.CopyActions({ Copy(first[3]), Copy(first[2]), Copy(first[1]) }, 2);
        check(Seqs(second) == "4=1,3=4,2=3,1=2", "the destination: " .. Seqs(second));
        check(#made == 3 and made[1].value == 3 and made[3].value == 1, "the answer is not in the input's order");
    end);

    test("moving the keyed and the keyless together numbers only the keyed", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, nil, nil), Spell(3, "F1", 2) });
        DebindPrivate.MoveActions({ Copy(first[1]), Copy(first[2]), Copy(first[3]) }, 2);
        check(Seqs(second) == "1=1,2=nil,3=2", "the destination: " .. Seqs(second));
    end);

    test("copying a badged action, or to no layer, raises and makes nothing", function()
        local arrived = Spell(1, "F1", 1);
        arrived.arrivalID = 4;
        local first = Load({ arrived, Spell(2, "F2", 1) });
        local badged, plain = Copy(first[1]), Copy(first[2]);
        Raises(function() DebindPrivate.CopyActions({ plain, badged }, 2); end, "badged");
        Raises(function() DebindPrivate.CopyActions({ plain }, 99); end, "no such layer");
        Raises(function() DebindPrivate.CopyActions({ Spell(2, "F2", 1) }, 1); end, "did not hand out");
        check(#first == 2 and #DebindPrivate.GetProfileLayer(2).actions == 0 and announced == 0,
            "something was made");
    end);

    test("copying a selection names each original once, and each new action joins its own key group", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) }, { Spell(3, "F1", 1), Spell(4, "F2", 1) });
        local a, b = Copy(first[1]), Copy(first[2]);
        local made = DebindPrivate.CopyActions({ a, b, a }, 2);
        check(#made == 2, "the answer holds " .. #made);
        check(Seqs(second) == "3=1,4=1,1=2,2=2", "the destination: " .. Seqs(second));
        check(made[1] == Copy(second[3]) and made[2] == Copy(second[4]), "the answer is not in the order of first appearance");
    end);

    test("copying an action no layer holds makes nothing and announces nothing", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        DebindPrivate.DeleteActions({ copy });
        announced = 0;
        local made = DebindPrivate.CopyActions({ copy }, 2);
        check(#made == 0 and #DebindPrivate.GetProfileLayer(2).actions == 0, "something was made");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("creating: the entry is written onto a new action, stored behind its key group, and its copy answered", function()
        local first = Load({ Spell(1, "F1", 1) }, { Spell(2, "F1", 1) });
        local made = DebindPrivate.CreateAction({ type = Constants.SPELL, value = 585 }, 2);
        check(announced == 1, "announced " .. announced .. " times");
        local layer2 = DebindPrivate.GetProfileLayer(2).actions;
        check(#layer2 == 2 and #first == 1, "the layers: " .. #first .. "/" .. #layer2);
        check(made == Copy(layer2[2]) and made.layerID == 2 and made.type == Constants.SPELL
            and made.value == 585 and made.key == nil and made.seq == nil,
            "the copy is not the new action's");
        local keyed = DebindPrivate.CreateAction({ type = Constants.SPELL, value = 586 }, 2, "F1");
        check(keyed.key == "F1" and keyed.seq == 2, "the keyed one: " .. tostring(keyed.key) .. "/" .. tostring(keyed.seq));
        check(Seqs(layer2) == "2=1,585=nil,586=2", "the layer: " .. Seqs(layer2));
    end);

    test("creating drops a unit from the entry's props that the type refuses, and keeps one it takes", function()
        Load({});
        local function Made(actionType, value, unit)
            return DebindPrivate.CreateAction({ type = actionType, value = value, props = { unit = unit } }, 1);
        end
        check(Made(Constants.PETACTION, "PET_ATTACK", "none").unit == nil, "none stayed on a pet attack");
        check(Made(Constants.TARGET, nil, "target").unit == nil, "target stayed on a target action");
        check(Made(Constants.PETACTION, "PET_ATTACK", "target").unit == "target", "target left a pet attack");
        check(Made(Constants.SPELL, 585, "none").unit == "none", "none left a spell");
    end);

    test("creating twice from one entry makes two actions and leaves the entry as it was", function()
        Load({});
        local entry = { type = Constants.SPELL, value = 585, props = { unit = "focus" } };
        local one = DebindPrivate.CreateAction(entry, 1);
        local two = DebindPrivate.CreateAction(entry, 1);
        local stored = DebindPrivate.GetProfileLayer(1).actions;
        check(#stored == 2 and stored[1] ~= stored[2] and one ~= two, "the two actions are one");
        local keys = 0;
        for _ in pairs(entry) do
            keys = keys + 1;
        end
        check(entry.type == Constants.SPELL and entry.value == 585 and entry.props.unit == "focus" and keys == 3,
            "the entry was changed");
        check(one.unit == "focus" and two.unit == "focus", "the unit did not come through");
    end);

    -- The catalog's name and icon are what a list draws and are not stored; a spell is resolved when drawn.
    -- An entry that carries them itself is refused, so a pet command whose row forgot to move them into props
    -- does not store an action with no name.
    test("creating refuses a name or an icon on the entry itself and takes a type's own from props", function()
        Load({});
        for _, field in ipairs({ "name", "icon" }) do
            Raises(function()
                DebindPrivate.CreateAction({ type = Constants.PETACTION, value = "Growl", [field] = 1 }, 1);
            end, "entry cannot carry " .. field);
        end
        check(#DebindPrivate.GetProfileLayer(1).actions == 0 and announced == 0, "something was made");
        local pet = DebindPrivate.CreateAction({ type = Constants.PETACTION, value = "Growl",
            props = { name = "Growl", icon = 132270 } }, 1);
        check(pet.name == "Growl" and pet.icon == 132270, "a type that stores its name lost it");
    end);

    test("creating from a bad entry raises and makes nothing", function()
        Load({});
        local function Create(entry, key)
            return function() DebindPrivate.CreateAction(entry, 1, key); end;
        end
        Raises(Create(nil), "no table");
        Raises(Create({ type = Constants.SPELL, value = 585, props = "x" }), "props is no table");
        Raises(Create({ value = 585 }), "stored shape");
        Raises(Create({ type = Constants.SPELL, value = 585, subName = "Rank 1" }), "entry cannot carry subName");
        Raises(Create({ type = Constants.SPELL, value = 585 }, 5), "stored shape");
        -- Only a name, an icon and a unit are an entry's to bring; the key is the call's own argument.
        for _, field in ipairs({ "key", "seq", "arrivalID", "layerID", "type", "value", "conditions", "priority", "casting" }) do
            Raises(Create({ type = Constants.SPELL, value = 585, props = { [field] = 1 } }), "props cannot carry " .. field);
        end
        check(#DebindPrivate.GetProfileLayer(1).actions == 0 and announced == 0, "something was made");
    end);

    test("creating in no layer raises and makes nothing", function()
        Load({ Spell(1, "F1", 1) });
        Raises(function() DebindPrivate.CreateAction({ type = Constants.SPELL, value = 585 }, 99); end, "no such layer");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("swapping the order of an action no layer holds answers false and writes nothing", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local gone, other = Copy(first[1]), Copy(first[2]);
        DebindPrivate.DeleteActions({ gone });
        announced = 0;
        check(DebindPrivate.SwapOrder(gone, other) == false, "it swapped");
        check(announced == 0, "announced " .. announced .. " times");
        Raises(function() DebindPrivate.SwapOrder(Spell(1, "F1", 1), other); end, "did not hand out");
        Raises(function() DebindPrivate.SwapOrder(Spell(1, "F1", 1), nil); end, "did not hand out");
        Raises(function() DebindPrivate.SwapOrder(nil, Spell(1, "F1", 1)); end, "did not hand out");
    end);

    test("swapping two actions with no key answers false and writes nothing", function()
        local first = Load({ Spell(1, nil, nil), Spell(2, nil, nil) });
        check(Copies.Swap(first[1], first[2]) == false, "it swapped");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("swapping an action with itself answers false and writes nothing", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local copy = Copy(first[1]);
        check(DebindPrivate.SwapOrder(copy, copy) == false, "it swapped");
        check(announced == 0 and Seqs(first) == "1=1,2=2", "it wrote: " .. announced .. " " .. Seqs(first));
    end);

    test("key changed: the action stands behind the group on the new key, and the old group closes up", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3), Spell(4, "F2", 1) });
        Copies.SetKey({ first[1] }, "F2");
        check(announced == 1, "announced " .. announced .. " times");
        check(Seqs(first) == "1=2,2=1,3=2,4=1", "the layer: " .. Seqs(first));
        check(first[1].key == "F2", "the key is " .. tostring(first[1].key));
    end);

    test("key changed on a set: the set keeps the order it has among itself, behind what is there", function()
        local first = Load({ Spell(1, "F1", 5), Spell(2, "F1", 3), Spell(3, "F1", 9), Spell(4, "F2", 1) });
        Copies.SetKey({ first[1], first[2], first[3] }, "F2");
        check(Seqs(first) == "1=3,2=2,3=4,4=1", "the layer: " .. Seqs(first));
    end);

    test("key changed on a badged action: the badge comes off with it", function()
        local arrived = Spell(1, "F1", 1);
        arrived.arrivalID = 4;
        local first = Load({ arrived, Spell(2, "F2", 1) });
        Copies.SetKey({ first[1] }, "F2");
        check(first[1].arrivalID == nil, "the badge stayed");
        check(Seqs(first) == "1=2,2=1", "the layer: " .. Seqs(first));
    end);

    test("key = nil: the action loses key and number, its group closes up, and a badge stays", function()
        local badged = Spell(2, "F1", 2);
        badged.arrivalID = 4;
        local first = Load({ Spell(1, "F1", 1), Spell(3, "F1", 2), badged });
        Copies.ClearKey({ first[1] });
        check(first[1].key == nil and first[1].seq == nil, "kept " .. tostring(first[1].key) .. "/" .. tostring(first[1].seq));
        check(first[2].seq == 1, "the group did not close: " .. Seqs(first));
        Copies.ClearKey({ badged });
        check(badged.key == nil and badged.arrivalID == 4, "the badge went with the key");
    end);

    test("arrivalID = nil: the action joins the reader's own group on its key, behind it", function()
        local function Arrived(value, seq)
            local action = Spell(value, "F1", seq);
            action.arrivalID = 4;
            return action;
        end
        local first = Load({ Spell(11, "F1", 1), Spell(12, "F1", 2), Arrived(41, 1), Arrived(42, 2), Arrived(43, 3) });
        Copies.TakeBadgesOff({ first[4], first[3] });
        check(Seqs(first) == "11=1,12=2,41=3,42=4,43=1", "the layer: " .. Seqs(first));
        check(first[3].arrivalID == nil and first[5].arrivalID == 4, "the badges are wrong");
    end);

    test("any other field: written in place, the group numbered again, the inner table the original's own", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) });
        local copy = Copy(first[3]);
        copy.priority = 2;
        copy.conditions = { combat = true };
        DebindPrivate.UpdateActions({ copy });
        check(first[3].priority == 2 and first[3].conditions.combat == true, "the edit did not arrive");
        check(first[3].conditions ~= copy.conditions, "the inner table is shared");
        check(Seqs(first) == "1=2,2=3,3=1", "the group was not numbered again: " .. Seqs(first));
        check(announced == 1, "announced " .. announced .. " times");
    end);

    test("a field the copy lost is removed from the original", function()
        local action = Spell(1, "F1", 1);
        action.priority = 2;
        local first = Load({ action });
        local copy = Copy(first[1]);
        copy.priority = nil;
        DebindPrivate.UpdateActions({ copy });
        check(first[1].priority == nil, "the field stayed");
    end);

    test("one call is one write however many actions it changes", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) }, { Spell(3, "F2", 1) });
        local a, b, c = Copy(first[1]), Copy(first[2]), Copy(second[1]);
        a.key = "F3";
        b.priority = 2;
        c.key = nil;
        DebindPrivate.UpdateActions({ a, b, c });
        check(announced == 1, "announced " .. announced .. " times");
        frames.drainTimers();
        check(#taken == 1, "built " .. #taken .. " times");
    end);

    test("the same copy twice in one call counts once", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copy = Copy(first[1]);
        copy.key = "F2";
        DebindPrivate.UpdateActions({ copy, copy });
        check(Seqs(first) == "1=2,2=1", "the layer: " .. Seqs(first));
    end);

    ---------------------------------------------------------------------------
    -- What it refuses, and what it skips
    ---------------------------------------------------------------------------

    test("seq, a badge put on, type and value are refused, and a refusal writes nothing at all", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local fine = Copy(first[2]);
        fine.key = "F3";
        local function Refused(change, fragment)
            local bad = Copy(first[1]);
            change(bad);
            Raises(function() DebindPrivate.UpdateActions({ fine, bad }); end, fragment);
            bad.seq, bad.arrivalID, bad.type, bad.value = first[1].seq, first[1].arrivalID, first[1].type, first[1].value;
        end
        Refused(function(c) c.seq = 5; end, "seq");
        Refused(function(c) c.arrivalID = 3; end, "badge");
        Refused(function(c) c.type = Constants.ITEM; end, "ReplaceActions");
        Refused(function(c) c.value = 9; end, "ReplaceActions");
        check(first[2].key == "F2", "the valid copy in the refused call was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("a table CopyOfAction did not hand out raises", function()
        Load({ Spell(1, "F1", 1) });
        Raises(function() DebindPrivate.UpdateActions({ Spell(1, "F1", 1) }); end, "did not hand out");
    end);

    test("a copy whose original is gone is skipped", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        Copies.Delete({ first[1] });
        announced = 0;
        copy.key = "F2";
        DebindPrivate.UpdateActions({ copy });
        check(announced == 0, "announced " .. announced .. " times");
    end);

    ---------------------------------------------------------------------------
    -- The copies follow the stored actions
    ---------------------------------------------------------------------------

    test("the copies of a group's other members follow when the group is numbered again", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3) });
        local copies = { Copy(first[1]), Copy(first[2]), Copy(first[3]) };
        Copies.Delete({ first[1] });
        check(copies[2].seq == 1 and copies[3].seq == 2, "the copies are " .. copies[2].seq .. "/" .. copies[3].seq);
    end);

    test("a copy whose contents the sanitize would change raises, and nothing is written", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local fine = Copy(first[2]);
        fine.key = "F3";
        local function Refused(change, undo)
            local bad = Copy(first[1]);
            change(bad);
            Raises(function() DebindPrivate.UpdateActions({ fine, bad }); end, "stored shape");
            undo(bad);
        end
        Refused(function(c) c.conditions = { combat = "yes" }; end, function(c) c.conditions = nil; end);
        Refused(function(c) c.conditions = {}; end, function(c) c.conditions = nil; end);
        Refused(function(c) c.casting = {}; end, function(c) c.casting = nil; end);
        Refused(function(c) c.key = "ESCAPE"; end, function(c) c.key = "F1"; end);
        check(first[2].key == "F2" and first[1].conditions == nil, "something was written");
        check(announced == 0, "announced " .. announced .. " times");
    end);

    test("a copy in the stored shape is written as it is", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = Copy(first[1]);
        copy.conditions = { combat = true };
        copy.casting = { normalCast = false };
        copy.priority = 2;
        DebindPrivate.UpdateActions({ copy });
        check(first[1].conditions.combat == true and first[1].casting.normalCast == false and first[1].priority == 2, "the edit did not arrive");
    end);

    test("a swap of order reaches both copies", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local a, b = Copy(first[1]), Copy(first[2]);
        check(Copies.Swap(first[1], first[2]), "the swap was refused");
        check(a.seq == 2 and b.seq == 1, "the copies are " .. a.seq .. "/" .. b.seq);
    end);

    test("an edit the UI made and did not hand over is overwritten when its action is written", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        local idle = Copy(first[1]);
        idle.priority = 2;
        check(Copies.Swap(first[1], first[2]), "the swap was refused");
        check(idle.priority == nil, "the unsent edit survived");
    end);

    return T;
end
