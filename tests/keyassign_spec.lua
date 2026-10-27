-- The key assign window's model (`DebindUI/Model/KeyAssign.lua`): when it opens and closes, what it
-- stands over, what it draws, and what a key given to it writes. It is driven the way the frames drive it,
-- by commands to a store; the core is the real one. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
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

    local ME = "Player-1-KEYASSIGN";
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

    --- The store of a window that is open, and the helpers that drive it.
    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Start()
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
    end

    local function Pick(copies, reveal)
        Send({ type = "PickActions", actions = copies, reveal = reveal });
    end

    local function Open(copies)
        Pick(copies);
        Send({ type = "OpenKeyAssign" });
    end

    local function IsOpen()
        return store.model.state.keyAssign.open ~= nil;
    end

    local function PressRow(list, copy, button, modifiers)
        local pressed = { button = button or "LeftButton" };
        for name, value in pairs(modifiers or {}) do
            pressed[name] = value;
        end
        Send({ type = "PressRow", list = list or "keyList", kind = "item", key = copy, modifiers = pressed });
    end

    local function View()
        return Views.KeyAssign.View(store.model);
    end

    --- Whether the picks are exactly `copies`.
    local function PicksAre(copies)
        local set, n = store.model.state.overview.selection.set, 0;
        for item in set:Enumerate() do
            n = n + 1;
            local found = false;
            for _, copy in ipairs(copies) do
                found = found or copy == item;
            end
            if (not found) then
                return false;
            end
        end
        return n == #copies;
    end

    local function StopInputs()
        DebindUI.Inputs.Stop(DebindUI.Core);
    end

    --- Runs `fn` with the core's signals reaching the store, as Main.lua starts them.
    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        StopInputs();
        if (not ok) then
            error(err, 0);
        end
    end

    ---------------------------------------------------------------------------
    -- Opening, and what it stands over
    ---------------------------------------------------------------------------

    test("the window opens over the selection and is closed with the main window", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        Start();
        check(not IsOpen(), "open before it was asked for");
        Open({ CopyOf(stored[1]) });
        check(IsOpen(), "not open");
        Send({ type = "CloseWindow" });
        check(not IsOpen(), "left open by the main window closing");
    end);

    test("asked for with nothing selected it does not open", function()
        Load({ Spell(1, "F1", 1) });
        Start();
        Send({ type = "OpenKeyAssign" });
        check(not IsOpen(), "opened over no actions");
    end);

    test("[Cancel] closes it and writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "CloseKeyAssign" });
        check(not IsOpen(), "still open");
        check(stored[1].key == "F1", "the key moved to " .. tostring(stored[1].key));
    end);

    test("its targets are the whole selection, from every layer, in the order the key list stands them", function()
        local stored = Load({ Spell(1, "F2", 1), Spell(2, "F1", 2) });
        local classAction = Spell(3, "F1", 1);
        DebindPrivate.GetProfileLayer(2):Insert(classAction);
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ classAction }));
        Start();
        local picked = { CopyOf(classAction), CopyOf(stored[1]), CopyOf(stored[2]) };
        Open(picked);
        local targets = DebindUI.KeyAssign.Targets(store.model);
        check(#targets == 3, #targets .. " targets");
        local want = {};
        for _, elementData in ipairs(store.model.lists.keyList(store.model).elements) do
            if (elementData.kind == "item") then
                want[#want + 1] = elementData.item;
            end
        end
        for i = 1, 3 do
            check(targets[i] == want[i], "target " .. i .. " is not the key list's row " .. i);
        end
        -- A layer tab other than the one they stand in does not narrow what the window stands over.
        Send({ type = "PickLayerTab", tab = 2 });
        check(#DebindUI.KeyAssign.Targets(store.model) == 3, "the layer tab narrowed the targets");
    end);

    ---------------------------------------------------------------------------
    -- What closes it: the selection changing
    ---------------------------------------------------------------------------

    local function Standing()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1) });
        Start();
        local a, b, c = CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]);
        Open({ a, b });
        check(IsOpen(), "did not open");
        return a, b, c;
    end

    test("a left press on a row outside the picks closes it, and one that leaves the picks as they are does not", function()
        local a, b, c = Standing();
        PressRow("keyList", c);
        check(not IsOpen(), "a press that picked another row left it open");
        Open({ a });
        PressRow("keyList", a);
        check(IsOpen(), "a press that picked the same set closed it");
        PressRow("keyList", b, "LeftButton", { ctrl = true });
        check(not IsOpen(), "CTRL adding a row left it open");
    end);

    test("a left press on one of the picks, which leaves fewer of them, closes it", function()
        local a, b = Standing();
        PressRow("keyList", a);
        check(PicksAre({ a }), "the press did not fold onto the row");
        check(not IsOpen(), "a smaller set left it open");
        check(b ~= nil, "unreachable");
    end);

    test("a right click outside the picks closes it, and one inside several picks does not", function()
        local a, b, c = Standing();
        PressRow("keyList", a, "RightButton");
        check(IsOpen() and PicksAre({ a, b }), "a right click inside the picks changed them");
        PressRow("keyList", c, "RightButton");
        check(not IsOpen(), "a right click that picked another row left it open");
    end);

    test("a right click on the heading of the group it stands over leaves it open, and another group's closes it", function()
        local a, b, c = Standing();
        local built = store.model.lists.keyList(store.model);
        local function HeaderOf(copy)
            for _, elementData in ipairs(built.elements) do
                if (elementData.kind == "header" and built.groupItems[elementData.group][1] == copy) then
                    return elementData.group;
                end
            end
        end
        Send({ type = "PressRow", list = "keyList", kind = "header", key = HeaderOf(a), modifiers = { button = "RightButton" } });
        check(IsOpen() and PicksAre({ a, b }), "the heading's own group closed it");
        Send({ type = "PressRow", list = "keyList", kind = "header", key = HeaderOf(c), modifiers = { button = "RightButton" } });
        check(not IsOpen(), "another group's heading left it open");
    end);

    test("picking other actions closes it, and picking the same ones again does not", function()
        local a, b, c = Standing();
        Pick({ b, a });
        check(IsOpen(), "the same set picked again closed it");
        Pick({ a, c });
        check(not IsOpen(), "another set left it open");
    end);

    test("a target deleted from the profile closes it, and another action deleted does not", function()
        local a, b, c = Standing();
        WithInputs(function()
            DebindPrivate.DeleteActions({ c });
            store:Flush();
            check(IsOpen(), "an action it does not stand over closed it");
            DebindPrivate.DeleteActions({ b });
            store:Flush();
            check(not IsOpen(), "a deleted target left it open");
            check(a ~= nil, "unreachable");
        end);
    end);

    ---------------------------------------------------------------------------
    -- What it draws
    ---------------------------------------------------------------------------

    test("it draws nothing while it is closed", function()
        Load({ Spell(1, "F1", 1) });
        Start();
        local view = View();
        check(view.shown == false and view.rows == nil, "a closed window drew rows");
    end);

    test("targets on one key draw the key once, and none draws one beside each row", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        Start();
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        local view = View();
        check(view.shown and view.currentText == DebindPrivate.GetKeyDisplayText("F1"), "the key line: " .. tostring(view.currentText));
        check(view.hasKey and #view.rows == 2 and view.more == 0, "rows or count");
        check(view.rows[1].keyText == nil and view.rows[2].keyText == nil, "a row printed the one key again");
    end);

    test("targets on different keys draw 'More than one' and the key of each row, 'Not Bound' where it has none", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1), Spell(3, nil, 1) });
        Start();
        Open({ CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]) });
        local view = View();
        check(view.currentText == L["KEY_CAPTURE_CURRENT_KEY_MIXED"], "the key line: " .. tostring(view.currentText));
        local texts = {};
        for _, row in ipairs(view.rows) do
            texts[#texts + 1] = row.keyText;
        end
        local function Has(text)
            for _, t in ipairs(texts) do
                if (t == text) then
                    return true;
                end
            end
            return false;
        end
        check(Has(DebindPrivate.GetKeyDisplayText("F1")) and Has(DebindPrivate.GetKeyDisplayText("F2")) and Has(L["OVERVIEW_NO_KEY"]),
            "the rows' keys: " .. table.concat(texts, ", "));
    end);

    test("targets with no key at all draw 'Not Bound' and cannot be unbound", function()
        local stored = Load({ Spell(1, nil, 1), Spell(2, nil, 2) });
        Start();
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        local view = View();
        check(view.currentText == L["OVERVIEW_NO_KEY"], "the key line: " .. tostring(view.currentText));
        check(view.hasKey == false, "a key found where there is none");
    end);

    test("a key shared by an arrival and the reader's own is not one key", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }) });
        Start();
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        check(View().currentText == L["KEY_CAPTURE_CURRENT_KEY_MIXED"], "arrival and own counted as one set");
    end);

    -- [Unbind key] in this window takes the badge off with the key, so its label says so when an arrival is
    -- among the targets.
    test("the window says its [Unbind key] accepts when an arrival is among the targets, and not otherwise", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { arrivalID = 7 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        check(View().acceptsOnUnbind == false, "a plain action was said to be accepted");
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        check(View().acceptsOnUnbind == true, "an arrival among the targets was not said");
    end);

    test("only eight rows are drawn and the rest are counted", function()
        local actions = {};
        for i = 1, 11 do
            actions[i] = Spell(i, "F1", i);
        end
        local stored = Load(actions);
        Start();
        local copies = {};
        for i = 1, 11 do
            copies[i] = CopyOf(stored[i]);
        end
        Open(copies);
        local view = View();
        check(#view.rows == 8 and view.more == 3, #view.rows .. " rows, " .. view.more .. " more");
    end);

    -- The store draws a subscriber only when a node it names moved, so a view naming too few shows the
    -- key the window was opened on after something else gave the action another.
    test("a key written under the window is drawn again", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        local copy = CopyOf(stored[1]);
        Open({ copy });
        local drawn = 0;
        local owner = {};
        store:Subscribe(owner, Views.KeyAssign.nodes, function()
            drawn = drawn + 1;
        end);
        store:Flush();
        local before = drawn;
        WithInputs(function()
            copy.key = "F7";
            DebindPrivate.UpdateActions({ copy });
            store:Flush();
        end);
        check(drawn > before, "not drawn after the profile moved");
        check(View().currentText == DebindPrivate.GetKeyDisplayText("F7"), "the key line: " .. tostring(View().currentText));
    end);

    ---------------------------------------------------------------------------
    -- Giving a key
    ---------------------------------------------------------------------------

    test("a free key goes on every target in one write, the window closes and the moved set is picked", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F9", 1) });
        Start();
        local a, b = CopyOf(stored[1]), CopyOf(stored[2]);
        Open({ a, b });
        local writes = 0;
        local real = DebindPrivate.UpdateActions;
        DebindPrivate.UpdateActions = function(...)
            writes = writes + 1;
            return real(...);
        end;
        local ok, err = pcall(Send, { type = "AssignKey", key = "F5" });
        DebindPrivate.UpdateActions = real;
        check(ok, err);
        check(writes == 1, "UpdateActions ran " .. writes .. " times");
        check(stored[1].key == "F5" and stored[2].key == "F5" and stored[3].key == "F9", "keys: " .. tostring(stored[1].key) .. tostring(stored[2].key) .. tostring(stored[3].key));
        check(not IsOpen(), "left open");
        check(PicksAre({ a, b }), "the moved set is not what is picked");
        local first = DebindPrivate.CollectCopiesForKey("F5")[1].action;
        check(store.model.state.overview.keyReveal and store.model.state.overview.keyReveal.key == first,
            "the key list is not asked to show the first row of the set");
    end);

    -- The window lists its targets as the key list stood them before the write, and the list stands them
    -- again by the order they fire in on the new key: the first of those is the row to show.
    test("the row shown after the write is the first to fire on the new key, not the first the window listed", function()
        local important = DebindPrivate.ImportanceToStored(Constants.MIN_IMPORTANCE);
        local stored = Load({ Spell(1, "F2", 1, { priority = important }), Spell(2, "F1", 1) });
        Start();
        local a, b = CopyOf(stored[1]), CopyOf(stored[2]);
        Open({ a, b });
        check(DebindUI.KeyAssign.Targets(store.model)[1] == b, "the fixture lists the action on F1 first");
        Send({ type = "AssignKey", key = "F5" });
        check(DebindPrivate.CollectCopiesForKey("F5")[1].action == a, "the fixture does not fire the important one first");
        check(store.model.state.overview.keyReveal.key == a, "the key list is asked to show the other row");
    end);

    test("giving a key accepts an arrival, on a key it came on as well as on another", function()
        local stored = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, "F2", 1, { arrivalID = 7 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "AssignKey", key = "F1" });
        check(stored[1].arrivalID == nil, "the key it came on did not accept it");
        Open({ CopyOf(stored[2]) });
        Send({ type = "AssignKey", key = "F6" });
        check(stored[2].arrivalID == nil and stored[2].key == "F6", "another key did not accept it");
    end);

    ---------------------------------------------------------------------------
    -- [Unbind key]
    ---------------------------------------------------------------------------

    --- Answers the question standing the way the popup's button does.
    local function Answer(answer)
        Send({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = answer });
    end

    test("[Unbind key] takes the key off and accepts, in one write, closes and picks the set with its first row shown", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1, { arrivalID = 7 }) });
        Start();
        local a, b = CopyOf(stored[1]), CopyOf(stored[2]);
        Open({ a, b });
        local writes = 0;
        local real = DebindPrivate.UpdateActions;
        DebindPrivate.UpdateActions = function(...)
            writes = writes + 1;
            return real(...);
        end;
        local ok, err = pcall(Send, { type = "UnbindKeyAssign" });
        DebindPrivate.UpdateActions = real;
        check(ok, err);
        check(writes == 1, "UpdateActions ran " .. writes .. " times");
        check(stored[1].key == nil and stored[2].key == nil, "a key stayed");
        check(stored[2].arrivalID == nil, "the arrival was not accepted");
        check(not IsOpen(), "left open");
        check(store.model.state.staticPopup.kind == nil, "a set that did not come apart was asked about");
        check(PicksAre({ a, b }), "the set is not what is picked");
        check(store.model.state.overview.keyReveal ~= nil, "the key list is not asked to show a row");
    end);

    test("[Unbind key] does nothing when no target has a key", function()
        local stored = Load({ Spell(1, nil, nil, { arrivalID = 7 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "UnbindKeyAssign" });
        check(IsOpen(), "closed over nothing to take off");
        check(stored[1].arrivalID == 7, "an arrival with no key was accepted by a button that is dark");
    end);

    test("[Unbind key] over a set that comes apart asks first, writes nothing until the yes, and the yes accepts as well", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1) });
        Start();
        local copies = { CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]) };
        Open(copies);
        Send({ type = "UnbindKeyAssign" });
        local node = store.model.state.staticPopup;
        check(node.kind == "unbindAccept" and #node.targets == 2, "asked " .. tostring(node.kind));
        check(stored[1].key == "F1" and stored[2].key == "F1" and stored[3].key == "F2", "a key came off before the answer");
        check(not IsOpen(), "the window stayed over the question");
        Answer("accept");
        check(stored[1].key == nil and stored[2].key == nil and stored[3].key == nil, "a key stayed");
        check(PicksAre(copies), "the set is not what is picked");
    end);

    test("[Unbind key] over a set that comes apart, answered by a cancel, changes nothing", function()
        local stored = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, "F1", 2, { arrivalID = 7 }) });
        Start();
        local copies = { CopyOf(stored[1]), CopyOf(stored[2]) };
        Open(copies);
        Send({ type = "UnbindKeyAssign" });
        Send({ type = "ClosePopup", id = store.model.state.staticPopup.id });
        check(store.model.state.staticPopup.kind == nil, "the question stands");
        check(stored[1].key == "F1" and stored[2].key == "F1" and stored[1].arrivalID == 7 and stored[2].arrivalID == 7,
            "a cancel changed the actions");
    end);

    -- 70: the question answered after a write from outside the window took its actions away. The answer writes
    -- nothing and so announces nothing, and no ProfileChanged comes after it to take a gone action out of the picks.
    test("[Unbind key] answered after its actions were deleted elsewhere picks none of them", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1) });
        Start();
        local copies = { CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]) };
        Open(copies);
        Send({ type = "UnbindKeyAssign" });
        check(store.model.state.staticPopup.kind == "unbindAccept", "the premise: the question is asked");
        WithInputs(function()
            DebindPrivate.DeleteActions(copies);
            store:Flush();
            Answer("accept");
        end);
        check(#stored == 0, "the premise: the actions are gone");
        check(PicksAre({}), "a gone action is picked");
        check(store.model.state.overview.keyReveal == nil, "the key list is asked to show a gone action");
    end);

    ---------------------------------------------------------------------------
    -- A key something else already holds
    ---------------------------------------------------------------------------

    --- The mover on F1 and an outsider on F5, with the window open over the mover.
    local function Occupied()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F5", 1), Spell(3, "F5", 2) });
        Start();
        local mover = CopyOf(stored[1]);
        Open({ mover });
        return stored, mover;
    end

    test("a key an outsider holds asks, over the moving set and the occupants, and writes nothing before the answer", function()
        local stored, mover = Occupied();
        Send({ type = "AssignKey", key = "F5" });
        local node = store.model.state.staticPopup;
        check(node.kind == "keyConflict" and node.key == "F5", "asked " .. tostring(node.kind) .. " on " .. tostring(node.key));
        check(#node.copies == 1 and node.copies[1] == mover, "the question is not over the moving set");
        check(#node.targets == 2, #node.targets .. " occupants");
        check(not IsOpen(), "the window stayed over the question");
        check(stored[1].key == "F1" and mover.key == "F1", "the key was written, or put on the copy, before the answer");
    end);

    test("a key only the moving set holds asks nothing, and one a member holds beside an outsider does", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F9", 1) });
        Start();
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        Send({ type = "AssignKey", key = "F1" });
        check(store.model.state.staticPopup.kind == nil, "the set was asked about its own key");
        Open({ CopyOf(stored[1]) });
        Send({ type = "AssignKey", key = "F1" });
        check(store.model.state.staticPopup.kind == "keyConflict" and #store.model.state.staticPopup.targets == 1,
            "the member left out of the moving set was not an occupant");
    end);

    test("Merge puts the key on the moving set and leaves the occupants where they are, in one write", function()
        local stored, mover = Occupied();
        Send({ type = "AssignKey", key = "F5" });
        local writes = 0;
        local real = DebindPrivate.UpdateActions;
        DebindPrivate.UpdateActions = function(...)
            writes = writes + 1;
            return real(...);
        end;
        local ok, err = pcall(Answer, "merge");
        DebindPrivate.UpdateActions = real;
        check(ok, err);
        check(writes == 1, "UpdateActions ran " .. writes .. " times");
        check(stored[1].key == "F5" and stored[2].key == "F5" and stored[3].key == "F5", "keys " .. tostring(stored[1].key) .. tostring(stored[2].key) .. tostring(stored[3].key));
        check(store.model.state.staticPopup.kind == nil and store.model.state.staticPopup.key == nil, "the question stands");
        check(PicksAre({ mover }), "the moved action is not what is picked");
    end);

    test("Unbind them takes the key off the occupants and gives it to the moving set, in one write", function()
        local stored, mover = Occupied();
        Send({ type = "AssignKey", key = "F5" });
        local writes = 0;
        local real = DebindPrivate.UpdateActions;
        DebindPrivate.UpdateActions = function(...)
            writes = writes + 1;
            return real(...);
        end;
        local ok, err = pcall(Answer, "unbind");
        DebindPrivate.UpdateActions = real;
        check(ok, err);
        check(writes == 1, "UpdateActions ran " .. writes .. " times");
        check(stored[1].key == "F5" and stored[2].key == nil and stored[3].key == nil, "keys " .. tostring(stored[1].key) .. tostring(stored[2].key) .. tostring(stored[3].key));
        check(PicksAre({ mover }), "the occupants were picked with it");
    end);

    test("Merge and Unbind them accept an arrival that was given the key", function()
        for _, answer in ipairs({ "merge", "unbind" }) do
            local stored = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, "F5", 1) });
            Start();
            Open({ CopyOf(stored[1]) });
            Send({ type = "AssignKey", key = "F5" });
            Answer(answer);
            check(stored[1].arrivalID == nil and stored[1].key == "F5", answer .. " left the arrival badged");
        end
    end);

    test("a cancel of the question changes nothing, whatever was asked", function()
        local stored, mover = Occupied();
        Send({ type = "AssignKey", key = "F5" });
        Send({ type = "ClosePopup", id = store.model.state.staticPopup.id });
        check(store.model.state.staticPopup.kind == nil and store.model.state.staticPopup.key == nil, "the question stands");
        check(stored[1].key == "F1" and stored[2].key == "F5" and stored[3].key == "F5" and mover.key == "F1", "a cancel wrote");
    end);

    test("the occupied-key question without the key it is about is refused", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F5", 1) });
        Start();
        local copies = { CopyOf(stored[1]) };
        check(not pcall(Send, { type = "AskPopup", kind = "keyConflict", copies = copies, targets = { CopyOf(stored[2]) } }),
            "a question about no key was asked");
    end);

    test("a key arriving while the window is closed writes nothing, and a value that is no key is refused", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Start();
        Pick({ CopyOf(stored[1]) });
        Send({ type = "AssignKey", key = "F5" });
        check(stored[1].key == "F1", "a key was written with no window");
        Open({ CopyOf(stored[1]) });
        check(not pcall(Send, { type = "AssignKey", key = nil }), "no key was accepted");
    end);

    return T;
end
