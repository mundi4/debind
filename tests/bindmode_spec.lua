-- The bind mode's model (`DebindUI/Model/BindMode.lua`): what it holds while it is on, what each way out of
-- it leaves in the profile, and what the lists and controls say meanwhile. It is driven the way the frames
-- drive it, by commands to a store; the core is the real one. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;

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

    local ME = "Player-1-BINDMODE";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = key and seq or nil };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    --- A fresh profile with `first` in layer 1. Answers the stored array.
    local function Load(first)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    local function CopyOf(action)
        return DebindPrivate.CopyOfAction(action);
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Start()
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
    end

    local function On()
        return store.model.state.bindMode.on ~= nil;
    end

    local function Stage(copy, key)
        Send({ type = "StageBindKey", action = copy, key = key });
    end

    local function Row(copy)
        local model = store.model;
        local elementData = model.lists.layerList(model).itemData[copy];
        return DebindUI.Overview.LayerRow(model, DebindUI.Overview.Picked(model), elementData);
    end

    ---------------------------------------------------------------------------
    -- Entering, and what it holds
    ---------------------------------------------------------------------------

    test("it comes on holding nothing, lets go of the picks and takes down the windows over them", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        Start();
        local copy = CopyOf(stored[1]);
        Send({ type = "PickActions", actions = { copy } });
        Send({ type = "OpenKeyAssign" });
        check(store.model.state.keyAssign.open, "the window was not open to begin with");
        Send({ type = "ToggleBindMode" });
        check(On(), "not on");
        check(store.model.state.overview.selection.set:IsEmpty(), "the picks were kept");
        check(not store.model.state.keyAssign.open, "the key window stood over the mode");
        check(next(store.model.state.bindMode.staged) == nil, "it came on holding something");
    end);

    test("it takes down the catalog and a question that was being asked", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F5", 1) });
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "AskPopup", kind = "keyConflict", copies = { CopyOf(stored[1]) }, targets = { CopyOf(stored[1]) },
            occupants = { CopyOf(stored[2]) }, key = "F5" });
        check(DebindUI.Catalog.IsOpen(store.model) and store.model.state.staticPopup.kind == "keyConflict",
            "the catalog and the question were not up to begin with");
        Send({ type = "ToggleBindMode" });
        check(not DebindUI.Catalog.IsOpen(store.model), "the catalog stood over the mode");
        check(store.model.state.staticPopup.kind == nil, "the question stood over the mode");
    end);

    test("it takes down the macro window opened over a custom macro", function()
        local stored = Load({ Spell(1, "F1", 1) });
        stored[#stored + 1] = { type = Constants.MACROTEXT, value = "/cast A", key = "F2", seq = 1 };
        DebindPrivate.GetProfileLayer(1):Insert(stored[#stored]);
        Start();
        Send({ type = "PickActions", actions = { CopyOf(stored[2]) } });
        Send({ type = "OpenEditMacro" });
        check(store.model.state.editMacro.view ~= nil, "the macro window was not up to begin with");
        Send({ type = "ToggleBindMode" });
        check(store.model.state.editMacro.view == nil, "the macro window stood over the mode");
    end);

    test("pressed while it is on the toggle does nothing, and what was held stays held", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        Stage(CopyOf(stored[1]), "F5");
        Send({ type = "ToggleBindMode" });
        check(On(), "the toggle ended the mode");
        check(DebindUI.PendingKey(store.model, CopyOf(stored[1])), "the toggle let go of what was held");
        check(stored[1].key == "F1", "the toggle wrote");
    end);

    test("a key is held for the action and the stored one stays until [Done]", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local copy = CopyOf(stored[1]);
        Stage(copy, "F5");
        local pending, was = DebindUI.PendingKey(store.model, copy);
        check(pending and was == "F1", "pending " .. tostring(pending) .. ", was " .. tostring(was));
        check(DebindUI.ShownKey(store.model, copy) == "F5", "the key shown is " .. tostring(DebindUI.ShownKey(store.model, copy)));
        check(stored[1].key == "F1" and copy.key == "F1", "the stored key moved");
    end);

    test("an action with no key is told apart from one that has none held", function()
        local stored = Load({ Spell(1, nil, nil), Spell(2, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local keyless = CopyOf(stored[1]);
        local pending, was = DebindUI.PendingKey(store.model, keyless);
        check(pending == false and was == nil, "pending before anything was held");
        Stage(keyless, "F5");
        pending, was = DebindUI.PendingKey(store.model, keyless);
        check(pending == true and was == nil, "a key given to a keyless action: " .. tostring(pending) .. ", " .. tostring(was));
    end);

    test("Escape over a row holds no key for it, and the stored one is shown as none", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local copy = CopyOf(stored[1]);
        Stage(copy, nil);
        local pending, was = DebindUI.PendingKey(store.model, copy);
        check(pending and was == "F1", "not pending");
        check(DebindUI.ShownKey(store.model, copy) == nil, "the key shown is " .. tostring(DebindUI.ShownKey(store.model, copy)));
    end);

    test("the key the action already has, or none for one that has none, is no change", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, nil, nil) });
        Start();
        Send({ type = "ToggleBindMode" });
        local first, second = CopyOf(stored[1]), CopyOf(stored[2]);
        Stage(first, "F5");
        Stage(first, "F1");
        Stage(second, nil);
        check(not DebindUI.PendingKey(store.model, first), "the key given back is still pending");
        check(not DebindUI.PendingKey(store.model, second), "no key for a keyless action is pending");
    end);

    test("a key arriving with the mode off, or for an action the data lost, holds nothing; a value that is no key is refused", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        Start();
        local copy = CopyOf(stored[1]);
        Stage(copy, "F5");
        check(store.model.state.bindMode.staged == nil, "held with the mode off");
        Send({ type = "ToggleBindMode" });
        local gone = CopyOf(stored[2]);
        DebindPrivate.DeleteActions({ gone });
        Send({ type = "ProfileChanged" });
        Stage(gone, "F6");
        check(next(store.model.state.bindMode.staged) == nil, "held for an action that is gone");
        check(not pcall(Send, { type = "StageBindKey", action = copy, key = "" }), "an empty key was accepted");
    end);

    ---------------------------------------------------------------------------
    -- The ways out
    ---------------------------------------------------------------------------

    test("[Done] writes everything held in one write and the mode is off", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1), Spell(4, "F9", 1, { arrivalID = 7 }) });
        Start();
        Send({ type = "ToggleBindMode" });
        Stage(CopyOf(stored[3]), "F1");
        Stage(CopyOf(stored[2]), nil);
        Stage(CopyOf(stored[4]), "F8");
        local writes = 0;
        local Signals = DebindPrivate.Signals;
        local owner = {};
        Signals:RegisterCallback(Signals.Event.OnProfileChanged, function() writes = writes + 1; end, owner);
        Send({ type = "FinishBindMode" });
        Signals:UnregisterCallback(Signals.Event.OnProfileChanged, owner);
        check(not On(), "still on");
        check(store.model.state.bindMode.staged == nil, "still holding");
        check(stored[3].key == "F1" and stored[3].seq == 2, "the moved action is " .. tostring(stored[3].key) .. "/" .. tostring(stored[3].seq));
        check(stored[1].key == "F1" and stored[1].seq == 1, "the action already on the key moved");
        check(stored[2].key == nil and stored[2].seq == nil, "the cleared action kept a key or a number");
        check(stored[4].key == "F8" and stored[4].arrivalID == nil, "a key given to an arrival did not accept it");
        check(writes == 1, writes .. " writes");
    end);

    test("[Done] raises, and writes nothing, for a held key whose action no list stands", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local first, second = CopyOf(stored[1]), CopyOf(stored[2]);
        Stage(first, "F5");
        Stage(second, "F6");
        local real = store.model.everyAction;
        store.model.everyAction = function(model)
            local every = real(model);
            local elements = {};
            for _, elementData in ipairs(every.elements) do
                if (elementData.item ~= second) then
                    elements[#elements + 1] = elementData;
                end
            end
            return { elements = elements };
        end;
        local ok, err = pcall(Send, { type = "FinishBindMode" });
        check(not ok and tostring(err):find("no list stands", 1, true), "Done did not raise: " .. tostring(err));
        check(stored[1].key == "F1" and stored[2].key == "F2", "a key was written before the raise");
        check(first.key == "F1" and second.key == "F2", "a copy was changed before the raise");
    end);

    test("what two actions are given on one key comes out the same whichever was pressed first", function()
        local function Result(order)
            local stored = Load({ Spell(1, "F2", 1), Spell(2, "F3", 1) });
            Start();
            Send({ type = "ToggleBindMode" });
            for _, i in ipairs(order) do
                Stage(CopyOf(stored[i]), "F5");
            end
            Send({ type = "FinishBindMode" });
            return stored[1].key .. "/" .. stored[1].seq .. " " .. stored[2].key .. "/" .. stored[2].seq;
        end
        local pressedInOrder, pressedReversed = Result({ 1, 2 }), Result({ 2, 1 });
        check(pressedInOrder == pressedReversed, pressedInOrder .. " against " .. pressedReversed);
        check(pressedInOrder == "F5/1 F5/2", "the two ended as " .. pressedInOrder);
    end);

    test("[Done] with nothing held writes nothing", function()
        Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local writes = 0;
        local Signals = DebindPrivate.Signals;
        local owner = {};
        Signals:RegisterCallback(Signals.Event.OnProfileChanged, function() writes = writes + 1; end, owner);
        Send({ type = "FinishBindMode" });
        Signals:UnregisterCallback(Signals.Event.OnProfileChanged, owner);
        check(not On() and writes == 0, "on " .. tostring(On()) .. ", writes " .. writes);
    end);

    test("[Cancel] leaves every key and every number as they were when it came on, the neighbours' too", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F1", 3), Spell(4, "F2", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        Stage(CopyOf(stored[2]), nil);
        Stage(CopyOf(stored[4]), "F1");
        Send({ type = "CancelBindMode" });
        check(not On() and store.model.state.bindMode.staged == nil, "still on or holding");
        local want = { { "F1", 1 }, { "F1", 2 }, { "F1", 3 }, { "F2", 1 } };
        for i = 1, 4 do
            check(stored[i].key == want[i][1] and stored[i].seq == want[i][2],
                "action " .. i .. " is " .. tostring(stored[i].key) .. "/" .. tostring(stored[i].seq));
        end
    end);

    test("closing the window ends the mode without writing what it held", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        Stage(CopyOf(stored[1]), "F5");
        Send({ type = "CloseWindow" });
        check(not On(), "still on");
        check(stored[1].key == "F1", "the key is " .. tostring(stored[1].key));
    end);

    test("Escape ends the mode without writing and leaves the window up; the next Escape closes it", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        Stage(CopyOf(stored[1]), "F5");
        Send({ type = "Escape" });
        check(not On() and store.model.state.window.open, "mode " .. tostring(On()) .. ", window " .. tostring(store.model.state.window.open));
        check(stored[1].key == "F1", "the key is " .. tostring(stored[1].key));
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "the second Escape did not close the window");
    end);

    ---------------------------------------------------------------------------
    -- What stands still while it is on
    ---------------------------------------------------------------------------

    test("a press on a row does not pick it, and the [+] does not open the catalog", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local copy = CopyOf(stored[1]);
        for _, button in ipairs({ "LeftButton", "RightButton" }) do
            Send({ type = "PressRow", list = "layerList", kind = "item", key = copy, modifiers = { button = button } });
        end
        check(store.model.state.overview.selection.set:IsEmpty(), "a press picked the row");
        check(store.model.state.overview.menuRequest == nil, "a press asked for a menu");
        Send({ type = "ToggleCatalog" });
        check(not DebindUI.Catalog.IsOpen(store.model), "the catalog opened");
    end);

    test("every intent but the ones named is dropped while it is on, and a new one is dropped until it is named", function()
        Load({ Spell(1, "F1", 1) });
        Start();
        local intent = DebindUI.Store.Intent(function() end).kind;
        local allowed = { ToggleBindMode = true, FinishBindMode = true, CancelBindMode = true, StageBindKey = true,
            ToggleWindow = true, CloseWindow = true, Escape = true, PickLayerTab = true, PickSideTab = true, OverviewSort = true,
            ShowHelp = true, ToggleHelp = true, HelpBack = true, CloseHelp = true, ScrollHelp = true, ShowChangelog = true,
            ToggleHelpPlate = true, CloseSettingsTip = true };
        local intents = 0;
        for name, handler in pairs(store.handlers) do
            if (handler.kind == intent) then
                intents = intents + 1;
                check(DebindUI.Allows(store.model, { type = name }), name .. " was dropped with the mode off");
            end
        end
        check(intents > 20, "only " .. intents .. " intents were found");
        Send({ type = "ToggleBindMode" });
        for name, handler in pairs(store.handlers) do
            if (handler.kind == intent) then
                check(DebindUI.Allows(store.model, { type = name }) == (allowed[name] == true),
                    name .. " is " .. (allowed[name] and "dropped" or "let through") .. " with the mode on");
            end
        end
        for name in pairs(allowed) do
            check(store.handlers[name] and store.handlers[name].kind == intent, name .. " is no intent of the store");
        end
    end);

    test("an intent that is dropped changes nothing, and a fact still runs while the mode is on", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local copy = CopyOf(stored[1]);
        Stage(copy, "F5");
        Send({ type = "AskPopup", kind = "keyConflict", copies = { copy }, targets = { copy }, occupants = { CopyOf(stored[2]) }, key = "F2" });
        check(store.model.state.staticPopup.kind == nil, "a question was asked over the mode");
        Send({ type = "PickActions", actions = { copy } });
        check(store.model.state.overview.selection.set:IsEmpty(), "a pick was made over the mode");
        DebindPrivate.DeleteActions({ CopyOf(stored[2]) });
        local before = store.model.state.inputs.profile;
        Send({ type = "ProfileChanged" });
        check(store.model.state.inputs.profile == before + 1, "a fact was dropped");
    end);

    test("the search box and the filters are locked while it is on", function()
        Load({ Spell(1, "F1", 1) });
        Start();
        check(Views.Narrowing.View(store.model).locked == false, "locked with the mode off");
        Send({ type = "ToggleBindMode" });
        check(Views.Narrowing.View(store.model).locked == true, "not locked with the mode on");
    end);

    ---------------------------------------------------------------------------
    -- What it does to what is drawn
    ---------------------------------------------------------------------------

    test("a row that holds a key shows it, says what it had, and asks no problem of the stored key", function()
        local stored = Load({ Spell(1, "META-BUTTON2", 1, { conditions = { units = { unitframe = {} } } }), Spell(2, "F1", 1) });
        Start();
        Send({ type = "ToggleBindMode" });
        local copy = CopyOf(stored[1]);
        local before = Row(copy);
        check(before.keyIssue ~= nil, "the stored key has no problem to leave out");
        Stage(copy, "F5");
        local row = Row(copy);
        check(row.keyText == DebindUI.Core.GetKeyDisplayText("F5"), "the row shows " .. tostring(row.keyText));
        check(row.pending and row.wasKey == "META-BUTTON2", "pending " .. tostring(row.pending) .. ", was " .. tostring(row.wasKey));
        check(row.keyIssue == nil, "the stored key's problem is told of the held key");
        check(row.issue == nil, "the mark stands for a problem of the stored key");
        check(before.pending == nil, "pending before anything was held");
        check(Row(CopyOf(stored[2])).pending == nil, "the neighbour is pending");
    end);

    test("a row whose key is held cleared says it has none, where a row with no key says nothing", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, nil, nil) });
        Start();
        Send({ type = "ToggleBindMode" });
        local cleared = CopyOf(stored[1]);
        Stage(cleared, nil);
        check(Row(cleared).keyText == DebindUI.Core.L["OVERVIEW_NO_KEY"], "the cleared row says " .. tostring(Row(cleared).keyText));
        check(Row(CopyOf(stored[2])).keyText == nil, "a row with no key says " .. tostring(Row(CopyOf(stored[2])).keyText));
    end);

    test("the rows say a press is a key while it is on, and not that it selects", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        local copy = CopyOf(stored[1]);
        local off = Row(copy);
        check(off.binding == nil and off.instructionKeys[1] == "LINE_TOOLTIP_INSTRUCTION_MESSAGE1", "the row said " .. tostring(off.instructionKeys[1]));
        Send({ type = "ToggleBindMode" });
        local on = Row(copy);
        check(on.binding == true, "the row was not told the mode is on");
        check(#on.instructionKeys == 1 and on.instructionKeys[1] == "LINE_TOOLTIP_INSTRUCTION_BIND",
            "the instructions are " .. table.concat(on.instructionKeys, ", "));
    end);

    test("the window draws the mode, and what was held is let go when the profile moves under it", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        Start();
        check(Views.Window.View(store.model).bindMode == false, "drawn on with the mode off");
        Send({ type = "ToggleBindMode" });
        check(Views.Window.View(store.model).bindMode == true, "not drawn on");
        local first, second = CopyOf(stored[1]), CopyOf(stored[2]);
        Stage(first, "F5");
        Stage(second, "F6");
        -- A write from outside gives the second action the key it was held for, and takes the first away.
        local written = CopyOf(stored[2]);
        written.key = "F6";
        DebindPrivate.UpdateActions({ written });
        DebindPrivate.DeleteActions({ first });
        Send({ type = "ProfileChanged" });
        check(next(store.model.state.bindMode.staged) == nil, "something was held that is no change or has no action");
    end);

    return T;
end
