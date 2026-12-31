-- The questions the model asks through a Blizzard static popup (`DebindUI/Model/StaticPopup.lua`, drawn by
-- `DebindUI/Frames/StaticPopups.lua`): a yes or no for Delete, Reject and Unbind over a set that comes
-- apart, and a box for the name New Switch makes. A question is asked the way a reader asks it, by picking
-- the row in the drawn menu, which sends AskPopup to a store the popups are bound to; the dialog is read
-- back from the StaticPopup stand-in (`wow_shim.lua`, `world.popups`) and answered with its buttons. What
-- the tree offers is `actionmenutree_spec.lua`'s; here is what is asked, in which words, how long the
-- question lives, and what each answer writes. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local ActionMenu = DebindUI.ActionMenu;
    local ActionMenuTree = DebindUI.ActionMenuTree;
    local ActionText = DebindUI.ActionText;
    local StaticPopup = DebindUI.StaticPopup;
    local StaticPopups = DebindUI.StaticPopups;
    local shim = require("wow_shim");

    local T = { passed = 0, failures = {} };

    --- The store the popups are bound to, made anew for every case.
    local store;

    --- Every case starts with no window up and a store of its own: what an earlier case left standing is
    --- its own.
    local function test(name, fn)
        for i = #shim.world.popups, 1, -1 do
            shim.world.popups[i]:Hide();
        end
        store = DebindUI.NewStore();
        StaticPopups.Bind(store);
        store:Flush();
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

    local ME = "Player-1-CONFIRM";
    _G.UnitGUID = function() return ME; end

    local OWNER = {};
    local ROW = { kind = "row", list = "layerList", destinations = {} };

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = seq };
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

    local function CopiesOf(stored)
        local copies = {};
        for i = 1, #stored do
            copies[i] = DebindPrivate.CopyOfAction(stored[i]);
        end
        return copies;
    end

    local function Flatten(nodes, out)
        for _, node in ipairs(nodes) do
            out[#out + 1] = node;
            Flatten(node.children or {}, out);
        end
        return out;
    end

    --- The way a window sends a row's question to the store.
    local function Ask(kind, copies, targets)
        store:Dispatch({ type = "AskPopup", kind = kind, copies = copies, targets = targets });
    end

    --- Opens the menu over `copies`, picks the first row `accept` takes, and answers the menu, the row
    --- and its node. The question the row asks is sent to the store and drawn by the flush after it.
    local function Pick(copies, accept, context)
        local nodes = ActionMenuTree.Build(copies, context or ROW);
        local menu = ActionMenu.Show(OWNER, nodes, copies, Ask);
        local rows = menu:Rows();
        for position, node in ipairs(Flatten(nodes, {})) do
            if (node.kind ~= "title" and node.kind ~= "divider" and accept(node) and rows[position]:IsEnabled()) then
                menu:Pick(rows[position]);
                store:Flush();
                return menu, node;
            end
        end
        error("the menu has no row the case wants", 2);
    end

    local function IsConfirm(kind)
        return function(node) return node.confirm ~= nil and node.confirm.kind == kind; end;
    end

    local function IsPrompt(kind)
        return function(node) return node.prompt ~= nil and node.prompt.kind == kind; end;
    end

    --- The dialogs of `which` that are up.
    local function Up(which)
        local up = {};
        for _, dialog in ipairs(shim.world.popups) do
            if (dialog.which == which) then
                up[#up + 1] = dialog;
            end
        end
        return up;
    end

    --- The one dialog of `which` that is up.
    local function OnlyOne(which)
        local up = Up(which);
        check(#up == 1, #up .. " dialogs of " .. which .. " are up, not one");
        return up[1];
    end

    --- What the core's `fn` announced of the profile changing while `fn` ran.
    local function ProfileChanges(fn)
        local Signals, owner, n = DebindPrivate.Signals, {}, 0;
        Signals:RegisterCallback(Signals.Event.OnProfileChanged, function() n = n + 1; end, owner);
        local ok, err = pcall(fn);
        Signals:UnregisterCallback(Signals.Event.OnProfileChanged, owner);
        if (not ok) then
            error(err, 0);
        end
        return n;
    end

    --- The lines the chat frame was given while `fn` ran.
    local function Said(fn)
        local said, real = {}, DEFAULT_CHAT_FRAME.AddMessage;
        DEFAULT_CHAT_FRAME.AddMessage = function(_, text) said[#said + 1] = text; end;
        local ok, err = pcall(fn);
        DEFAULT_CHAT_FRAME.AddMessage = real;
        if (not ok) then
            error(err, 0);
        end
        return said;
    end

    --- Counts the calls to a core function while it still runs.
    local function Count(name)
        local real, counter = DebindPrivate[name], { calls = 0 };
        DebindPrivate[name] = function(...)
            counter.calls = counter.calls + 1;
            return real(...);
        end;
        counter.restore = function() DebindPrivate[name] = real; end;
        return counter;
    end

    --- Presses a dialog's button and lets the store take what it sent.
    local function Accept(dialog)
        dialog:Accept();
        store:Flush();
    end

    local function Cancel(dialog)
        dialog:Cancel();
        store:Flush();
    end

    ---------------------------------------------------------------------------
    -- What is asked, and how it is drawn
    ---------------------------------------------------------------------------

    test("Delete asks before it writes, names a single action, and writes on yes", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        local menu = Pick({ copies[1] }, IsConfirm("delete"));
        check(menu.closed, "the menu stayed open over the window");
        check(#stored == 2, "a row was deleted before the answer");
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        check(dialog.data.text == L["DELETE_CONFIRM_MESSAGE"], "the sentence: " .. tostring(dialog.data.text));
        check(dialog.data.text_arg1 == (DebindPrivate.NameAndIconForAction(copies[1])), "the name: " .. tostring(dialog.data.text_arg1));
        check(dialog.data.showAlert, "no alert");
        local changes = ProfileChanges(function()
            Accept(dialog);
        end);
        check(#stored == 1 and stored[1].value == 2 and changes == 1, "left " .. #stored .. " rows, announced " .. changes);
        check(#shim.world.popups == 0, "the window stayed up after the answer");
        check(store.model.state.staticPopup.kind == nil, "the question stood in the model after the answer");
    end);

    test("Delete counts several actions and does not name them", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2), Spell(3, "F3", 3) });
        local copies = CopiesOf(stored);
        Pick({ copies[1], copies[2] }, IsConfirm("delete"));
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        check(dialog.data.text == L["DELETE_CONFIRM_MESSAGE_MULTIPLE"], "the sentence: " .. tostring(dialog.data.text));
        check(dialog.data.text_arg1 == ActionText.CountText("actions", 2), "the count: " .. tostring(dialog.data.text_arg1));
    end);

    test("a no writes nothing, and the question is gone from the model", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        Pick(copies, IsConfirm("delete"));
        local changes = ProfileChanges(function()
            Cancel(OnlyOne("GENERIC_CONFIRMATION"));
        end);
        check(#stored == 2 and changes == 0, "left " .. #stored .. " rows, announced " .. changes);
        check(#shim.world.popups == 0, "the window stayed up after the answer");
        check(store.model.state.staticPopup.kind == nil, "the question stood in the model after a no");
    end);

    test("Reject counts the actions waiting and names the tab they stay in", function()
        local stored = Load({ Spell(1, "F1", 1, { arrivalID = 7 }), Spell(2, "F2", 2), Spell(3, "F3", 3, { arrivalID = 7 }) });
        local copies = CopiesOf(stored);
        Pick(copies, IsConfirm("reject"));
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        check(dialog.data.text == L["REJECT_IMPORT_CONFIRM"], "the sentence: " .. tostring(dialog.data.text));
        check(dialog.data.text_arg1 == ActionText.CountText("actions", 2), "counts " .. tostring(dialog.data.text_arg1));
        check(dialog.data.text_arg2 == L["STORAGE_TITLE"], "names " .. tostring(dialog.data.text_arg2));
    end);

    test("removing a snapshot says in a paragraph of its own which awaited Switches it holds, and nothing where none", function()
        Load({});
        local function AskRemove(switches)
            StaticPopups.Apply({ kind = "deleteEntry", id = {},
                storeEntry = { id = 1, name = "Friend's", received = 0, switches = switches } });
            return OnlyOne("GENERIC_CONFIRMATION").data;
        end
        local data = AskRemove({ "$burst", "$aoe" });
        check(data.text == L["IMPORT_DELETE_CONFIRM"] .. "|n|n" .. L["IMPORT_DELETE_CONFIRM_SWITCHES"],
            "the sentence: " .. tostring(data.text));
        check(data.text_arg1 == DebindUI.StorageEntryLabel({ name = "Friend's", received = 0 }),
            "the entry: " .. tostring(data.text_arg1));
        check(data.text_arg2 == "$burst" .. LIST_DELIMITER .. "$aoe", "the names: " .. tostring(data.text_arg2));
        data = AskRemove(nil);
        check(data.text == L["IMPORT_DELETE_CONFIRM"] and data.text_arg2 == nil, "with none: " .. tostring(data.text));
    end);

    test("Unbind over a set that comes apart counts the actions in it, in its own words", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(4, "F1", 2), Spell(2, "F2", 1) });
        local copies = CopiesOf(stored);
        Pick(copies, IsConfirm("unbind"));
        check(stored[1].key == "F1" and stored[2].key == "F1", "a key came off before the answer");
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        check(dialog.data.text == L["UNBIND_SCATTERS_CONFIRM"], "the sentence: " .. tostring(dialog.data.text));
        check(dialog.data.text_arg1 == ActionText.CountText("actions", 2), "counts " .. tostring(dialog.data.text_arg1));
        check(dialog.data.acceptText == L["UNBIND_SCATTERS_CONFIRM_YES"] and dialog.data.cancelText == CANCEL,
            "the buttons: " .. tostring(dialog.data.acceptText) .. ", " .. tostring(dialog.data.cancelText));
    end);

    ---------------------------------------------------------------------------
    -- The question about a key something else holds
    ---------------------------------------------------------------------------

    --- Asks it the way the key window does: the mover (F1) is given the key an outsider (F5) holds.
    local function AskKeyConflict()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F5", 1), Spell(3, "F5", 2) });
        local mover = CopiesOf(stored)[1];
        store:Dispatch({ type = "PickActions", actions = { mover } });
        store:Dispatch({ type = "OpenKeyAssign" });
        store:Dispatch({ type = "AssignKey", key = "F5" });
        store:Flush();
        return stored, mover;
    end

    test("a key an outsider holds is asked in a window of three buttons, in the sentence's words", function()
        local _, mover = AskKeyConflict();
        local dialog = OnlyOne("DEBIND_KEY_CONFLICT");
        local name = (DebindPrivate.NameAndIconForAction(DebindPrivate.OriginalOfAction(mover)));
        local text, label, keyText, count = unpack(dialog.formatted);
        check(text:find(L["KEY_GROUP_CONFLICT"], 1, true) == 1, "the sentence: " .. tostring(text));
        check(label == name, "names " .. tostring(label));
        check(keyText == DebindPrivate.GetKeyDisplayText("F5"), "the key " .. tostring(keyText));
        check(count == ActionText.CountText("actions", 2), "counts " .. tostring(count));
        check(text:find(L["KEY_GROUP_CONFLICT_SHARED"], 1, true), "no warning for occupants in a layer shared with other characters");
        local info = StaticPopupDialogs["DEBIND_KEY_CONFLICT"];
        check(info.button1 == L["KEY_GROUP_CONFLICT_KEEP"] and info.button2 == L["KEY_GROUP_CONFLICT_UNBIND"] and info.button3 == CANCEL,
            "the buttons");
    end);

    test("occupants in the character's own layer carry no warning about other characters", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local own = Spell(2, "F5", 1);
        DebindPrivate.GetProfileLayer(DebindPrivate.GetLayerID(nil, true)):Insert(own);
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ own }));
        store:Dispatch({ type = "PickActions", actions = { CopiesOf(stored)[1] } });
        store:Dispatch({ type = "OpenKeyAssign" });
        store:Dispatch({ type = "AssignKey", key = "F5" });
        store:Flush();
        local text = OnlyOne("DEBIND_KEY_CONFLICT").formatted[1];
        check(not text:find(L["KEY_GROUP_CONFLICT_SHARED"], 1, true), "a warning where every occupant is this character's");
    end);

    test("the first button merges, the second unbinds the occupants, the third and Escape write nothing", function()
        local expected = {
            { click = 1, keys = { "F5", "F5", "F5" } },
            { click = 2, keys = { "F5", false, false } },
            { click = 3, keys = { "F1", "F5", "F5" } },
            { click = "escape", keys = { "F1", "F5", "F5" } },
        };
        for _, case in ipairs(expected) do
            -- A profile loaded anew is not the store's: the lists it keeps are built from the old one.
            store = DebindUI.NewStore();
            StaticPopups.Bind(store);
            store:Flush();
            local stored = AskKeyConflict();
            local dialog = OnlyOne("DEBIND_KEY_CONFLICT");
            if (case.click == "escape") then
                dialog:Escape();
            else
                dialog:Click(case.click);
            end
            store:Flush();
            for i = 1, 3 do
                check(stored[i].key == (case.keys[i] or nil), "button " .. tostring(case.click) .. ": action " .. i .. " is on " .. tostring(stored[i].key));
            end
            check(#shim.world.popups == 0 and store.model.state.staticPopup.kind == nil, "button " .. tostring(case.click) .. " left the question up");
        end
    end);

    test("the first two buttons explain themselves while the window is up, and the next window to use the frame carries no tooltip", function()
        AskKeyConflict();
        local dialog = OnlyOne("DEBIND_KEY_CONFLICT");
        check(dialog:GetButton(1):GetScript("OnEnter") and dialog:GetButton(2):GetScript("OnEnter"), "no tooltip on the answers");
        check(dialog:GetButton(3):GetScript("OnEnter") == nil, "a tooltip on Cancel");
        dialog:Click(3);
        store:Flush();
        check(dialog:GetButton(1):GetScript("OnEnter") == nil and dialog:GetButton(2):GetScript("OnEnter") == nil,
            "the tooltip stayed on the frame the client hands to the next window");
    end);

    test("a second question takes the first down, and a window of another addon stays", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        local foreign = { text = "foreign", callback = function() end };
        StaticPopup_ShowCustomGenericConfirmation(foreign);
        Pick({ copies[1] }, IsConfirm("delete"));
        Pick({ copies[2] }, IsConfirm("delete"));
        check(#shim.world.popups == 2, #shim.world.popups .. " windows are up");
        check(StaticPopup_FindVisible("GENERIC_CONFIRMATION", foreign), "the other addon's window was taken down");
        check(shim.world.popups[2].data.text_arg1 == (DebindPrivate.NameAndIconForAction(copies[2])), "the window up asks about the second");
    end);

    -- The hide of the question the draw replaced reaches the store in the flush after the new one was
    -- asked, naming the old one's copies.
    test("the hide of a question that was replaced does not take the new one down", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1) });
        local copies = CopiesOf(stored);
        Ask("unbind", copies, { copies[1], copies[2] });
        store:Flush();
        Ask("unbind", copies, { copies[1], copies[2], copies[3] });
        store:Flush();
        store:Flush();
        local asked = OnlyOne("GENERIC_CONFIRMATION").data;
        check(asked.text_arg1 == ActionText.CountText("actions", 3), "the second question was not asked");
        check(store.model.state.staticPopup.kind == "unbind" and #store.model.state.staticPopup.targets == 3,
            "the model dropped the second question");
    end);

    test("an answer to a question that was replaced writes nothing and does not answer the new one", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        Ask("delete", { copies[1] }, { copies[1] });
        store:Flush();
        local late = OnlyOne("GENERIC_CONFIRMATION").data.callback;
        Ask("delete", { copies[2] }, { copies[2] });
        store:Flush();
        late();
        store:Flush();
        check(#stored == 2, "the late answer wrote " .. (2 - #stored) .. " rows away");
        check(store.model.state.staticPopup.kind == "delete", "the late answer took the new question");
        Accept(OnlyOne("GENERIC_CONFIRMATION"));
        check(#stored == 1 and stored[1].value == 1, "the new question was answered over the wrong copies");
    end);

    test("a question is told from another by an identity of its own, not by the copies it is over", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(stored);
        Ask("delete", copies, copies);
        store:Flush();
        local first = store.model.state.staticPopup.id;
        Ask("delete", copies, copies);
        store:Flush();
        local node = store.model.state.staticPopup;
        check(type(first) == "table" and type(node.id) == "table" and first ~= node.id and node.id ~= node.copies,
            "two asks over the same list were not two questions");
        store:Dispatch({ type = "AnswerPopup", id = first, answer = StaticPopup.ACCEPT });
        store:Flush();
        check(#stored == 1 and store.model.state.staticPopup.kind == "delete", "the first question's answer reached the second");
        check(not pcall(function()
            store:Dispatch({ type = "AnswerPopup", copies = node.copies, answer = StaticPopup.ACCEPT });
            store:Flush();
        end), "an answer that names the copies and no question was taken");
    end);

    --- The one yes-or-no up, as the client writes it.
    local function Sentence()
        local data = OnlyOne("GENERIC_CONFIRMATION").data;
        return format(data.text, data.text_arg1);
    end

    test("New Switch over a name actions already use asks first from all three boxes: no makes nothing, yes makes and puts it", function()
        for _, kind in ipairs({ "newSwitch", "newSwitchCondition", "newSwitchEntry" }) do
            store = DebindUI.NewStore();
            StaticPopups.Bind(store);
            store:Flush();
            local stored = Load({
                Spell(1, "F1", 1, { conditions = { ["$theirs"] = true } }),
                Spell(2, "F2", 2, { conditions = { ["$theirs"] = false } }),
                Spell(3, "F3", 3),
                { type = Constants.SETSWITCH_ON, key = "F4", seq = 4 },
            });
            local over = kind == "newSwitchCondition" and stored[3] or (kind == "newSwitchEntry" and stored[4]) or nil;
            local function Type()
                Ask(kind, over and CopiesOf({ over }) or nil);
                store:Flush();
                local box = OnlyOne("GENERIC_INPUT_BOX");
                box:GetEditBox():SetText("Theirs");
                Accept(box);
                return OnlyOne("GENERIC_CONFIRMATION");
            end
            local function Put()
                if (kind == "newSwitchCondition") then
                    return over.conditions ~= nil and over.conditions["$theirs"] == true;
                elseif (kind == "newSwitchEntry") then
                    return over.value == "$theirs";
                end
                return store.model.state.switches.selected == "$theirs";
            end

            local dialog = Type();
            check(not DebindPrivate.ResolveSwitchDefinition("$theirs"), kind .. ": made before the answer");
            check(Sentence() == "2 |4action:actions; already |4uses:use; the name $theirs and will follow the Switch you make. Make it anyway?",
                kind .. ": the sentence: " .. Sentence());
            check(dialog.data.acceptText == YES and dialog.data.cancelText == NO, kind .. ": the buttons");
            Cancel(dialog);
            check(not DebindPrivate.ResolveSwitchDefinition("$theirs") and not Put(), kind .. ": no made something");
            Accept(Type());
            check(DebindPrivate.ResolveSwitchDefinition("$theirs") and Put(), kind .. ": yes did not make and put it");
        end
    end);

    test("New Switch points at the snapshot in Storage only where one holds the name and the tab is there", function()
        _G.DebindStorageVars = nil;
        Load({ Spell(1, "F1", 1, { conditions = { ["$theirs"] = true } }) });
        check(DebindPrivate.LoadStore(), "the store did not load");
        local function Type()
            Ask("newSwitch");
            store:Flush();
            local box = OnlyOne("GENERIC_INPUT_BOX");
            box:GetEditBox():SetText("Theirs");
            Accept(box);
            local said = Sentence();
            Cancel(OnlyOne("GENERIC_CONFIRMATION"));
            return said;
        end
        local count = ActionText.CountText("actions", 1);
        local bare = format(L["SWITCH_CREATE_USED_CONFIRM_NO_SNAPSHOT"], count, "$theirs");
        local pointing = format(L["SWITCH_CREATE_USED_CONFIRM"], count, "$theirs",
            ActionText.DescribeSwitchRow(Constants.SWITCH_MODES.MANUAL), L["STORAGE_TITLE"]);
        DebindPrivate.Store.CreateAccountEntry();
        check(Type() == bare, "a snapshot that does not hold it: " .. Type());
        DebindPrivate.CreateSwitch("$theirs");
        DebindPrivate.Store.CreateAccountEntry();
        DebindPrivate.DeleteSwitch("$theirs");
        check(Type() == pointing, "a snapshot that holds it: " .. Type());
        local real = DebindUI.Core.StoreEnabled;
        DebindUI.Core.StoreEnabled = function() return false; end;
        local ok, said = pcall(Type);
        DebindUI.Core.StoreEnabled = real;
        check(ok and said == bare, "with no Storage tab: " .. tostring(said));
        _G.DebindStorageVars = nil;
    end);

    test("a name taken while the question stood is refused at the yes", function()
        Load({ Spell(1, "F1", 1, { conditions = { ["$theirs"] = true } }) });
        Ask("newSwitch");
        store:Flush();
        local box = OnlyOne("GENERIC_INPUT_BOX");
        box:GetEditBox():SetText("theirs");
        Accept(box);
        DebindPrivate.CreateSwitch("$theirs");
        local said = Said(function()
            Accept(OnlyOne("GENERIC_CONFIRMATION"));
        end);
        check(#said == 1 and said[1]:find(L["SWITCH_NAME_ERROR_TAKEN"], 1, true), "said " .. table.concat(said, " | "));
    end);

    test("the merge question says what goes, with Merge and Cancel", function()
        Load({});
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        store:Dispatch({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        store:Flush();
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        local said = format(dialog.data.text, dialog.data.text_arg1);
        check(said == format(L["SWITCH_MERGE_CONFIRM"], "$a", "$b"), "the sentence: " .. said);
        check(dialog.data.acceptText == L["SWITCH_MERGE_ACCEPT"] and dialog.data.cancelText == CANCEL, "the buttons");
    end);

    test("the merge question says how many actions ask the two for opposite things", function()
        local opposed = Spell(1, "F1", 1);
        opposed.conditions = { ["$a"] = true, ["$b"] = false };
        local agreeing = Spell(2, "F2", 1);
        agreeing.conditions = { ["$a"] = true, ["$b"] = true };
        Load({ opposed, agreeing });
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        store:Dispatch({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        store:Flush();
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        local said = format(dialog.data.text, dialog.data.text_arg1);
        check(said == format(L["SWITCH_MERGE_CONFIRM"], "$a", "$b") .. "|n|n"
            .. format(L["SWITCH_OPPOSITES_ACTIONS"], format(L["COUNT_ACTIONS"], 1)), "the sentence: " .. said);
    end);

    -- `|4` picks by the number before it, and "$c2" has one: after a name the verb is written out.
    test("what a merge or a rename leaves marked is said of the actions, of the Switches, or of both, whichever there are", function()
        local REST = " for one of the two on and the other off. That cannot be true once they are one Switch, so ";
        local MANY = " ask" .. REST .. "they are left as they are and marked.";
        local cases = {
            { actions = 2, switches = {}, want = "2 |4action:actions; |4asks:ask;" .. REST .. "|4it is:they are; left as |4it is:they are; and marked." },
            { actions = 0, switches = { "$c2" }, want = "The Switch $c2 asks" .. REST .. "it is left as it is and marked." },
            { actions = 0, switches = { "$c1", "$d1" }, want = "The Switches $c1" .. LIST_DELIMITER .. "$d1" .. MANY },
            { actions = 1, switches = { "$c1" }, want = "1 |4action:actions; and the Switch $c1" .. MANY },
            { actions = 2, switches = { "$c1", "$d1" }, want = "2 |4action:actions; and the Switches $c1" .. LIST_DELIMITER .. "$d1" .. MANY },
        };
        for i, case in ipairs(cases) do
            local actions = {};
            for n = 1, case.actions do
                actions[n] = Spell(n, "F" .. n, 1, { conditions = { ["$a"] = true, ["$b"] = false } });
            end
            local function Ready(names)
                Load(actions);
                for _, name in ipairs(names) do
                    DebindPrivate.CreateSwitch(name);
                end
                for _, name in ipairs(case.switches) do
                    DebindPrivate.CreateSwitch(name);
                    DebindPrivate.SetSwitchAnswer(name, nil, Constants.SWITCH_MODES.EXPR);
                    DebindPrivate.SetSwitchExpression(name, nil, "[$a,no$b]");
                end
            end
            Ready({ "$a", "$b" });
            store:Dispatch({ type = "AskMergeSwitch", name = "$a", into = "$b" });
            store:Flush();
            check(Sentence() == format(L["SWITCH_MERGE_CONFIRM"], "$a", "$b") .. "|n|n" .. case.want,
                "merge " .. i .. ": " .. Sentence());
            Cancel(OnlyOne("GENERIC_CONFIRMATION"));

            Ready({ "$a" });
            store:Dispatch({ type = "AskRenameSwitch", name = "$a" });
            store:Flush();
            local box = OnlyOne("GENERIC_INPUT_BOX");
            box:GetEditBox():SetText("b");
            Accept(box);
            local want = "Rename $a to $b?|n|n" .. case.want;
            if (case.actions > 0) then
                want = format(L["SWITCH_RENAME_USED"], ActionText.CountText("actions", case.actions), "$b")
                    .. "|n|n" .. case.want .. "|n|nRename it?";
            end
            check(Sentence() == want, "rename " .. i .. ": " .. Sentence());
            Cancel(OnlyOne("GENERIC_CONFIRMATION"));
        end
    end);

    test("a rename onto a used name with nothing opposite says no more than that", function()
        Load({ Spell(1, "F1", 1, { conditions = { ["$b"] = true } }) });
        DebindPrivate.CreateSwitch("$a");
        store:Dispatch({ type = "AskRenameSwitch", name = "$a" });
        store:Flush();
        local box = OnlyOne("GENERIC_INPUT_BOX");
        box:GetEditBox():SetText("b");
        Accept(box);
        check(Sentence() == "1 |4action:actions; already |4uses:use; the name $b and will follow this Switch once it has that name."
            .. "|n|nRename it?", "the sentence: " .. Sentence());
    end);

    test("New Switch asks for a name in a box with the $ in front of it", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(stored);
        local menu = Pick(copies, IsPrompt("newSwitchCondition"));
        check(menu.closed, "the menu stayed open over the box");
        local dialog = OnlyOne("GENERIC_INPUT_BOX");
        check(dialog.data.text == L["SWITCH_CREATE_PROMPT"], "the sentence: " .. tostring(dialog.data.text));
        check(dialog.data.maxLetters == 31, "the length: " .. tostring(dialog.data.maxLetters));
        check(not DebindPrivate.ResolveSwitchDefinition("$burst"), "a switch was made before the name was typed");
        local editBox = dialog:GetEditBox();
        check(editBox:GetText() == "", "the box opened with " .. editBox:GetText());
        local sigil = dialog.fontStrings[1];
        check(sigil and sigil:GetText() == "$", "the sign beside the box");
    end);

    test("the sign beside the box goes with the box, and the next box someone else opens has none", function()
        Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(DebindPrivate.GetProfileLayer(1).actions);
        Pick(copies, IsPrompt("newSwitchCondition"));
        local dialog = OnlyOne("GENERIC_INPUT_BOX");
        local sigil = dialog.fontStrings[1];
        Cancel(dialog);
        check(sigil:GetText() == "", "the sign stayed on the frame: " .. sigil:GetText());
        StaticPopup_ShowCustomGenericInputBox({ text = "other", callback = function() end });
        local other = OnlyOne("GENERIC_INPUT_BOX");
        check(other == dialog, "the frame was not handed out again");
        check(other.fontStrings[1]:GetText() == "", "the next box carries the sign");
    end);

    -- StaticPopup_Show shows nothing when every frame is up, and has called the dialog's OnCancel itself:
    -- inside the draw, where only a fact may be sent.
    test("a question the client has no frame for is not asked, nothing raises, and the model drops it", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(stored);
        for i = 1, 4 do
            StaticPopup_ShowCustomGenericConfirmation({ text = "foreign " .. i, callback = function() end });
        end
        for _, accept in ipairs({ IsConfirm("delete"), IsPrompt("newSwitchCondition") }) do
            local ok, err = pcall(Pick, copies, accept);
            check(ok, "asking with no frame free raised: " .. tostring(err));
            store:Flush();
            check(store.model.state.staticPopup.kind == nil, "the model kept a question nobody was asked");
        end
        check(#shim.world.popups == 4 and #stored == 1, #shim.world.popups .. " windows are up, " .. #stored .. " rows left");
        for i = #shim.world.popups, 1, -1 do
            shim.world.popups[i]:Hide();
        end
        Ask("delete", copies, copies);
        store:Flush();
        OnlyOne("GENERIC_CONFIRMATION");
    end);

    test("the lists a question is asked over are the node's own, whatever the caller does with its tables after", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2, { arrivalID = 7 }) });
        local copies = CopiesOf(stored);
        local targets = { copies[2] };
        Ask("reject", copies, targets);
        store:Flush();
        targets[2], copies[1] = copies[1], nil;
        local node = store.model.state.staticPopup;
        check(#node.targets == 1 and node.targets[1] ~= copies[1] and #node.copies == 2 and node.copies[1] ~= nil,
            "the node follows the caller's tables");
    end);

    -- Blizzard shows popups whose data is a number (CONFIRM_BLOCK_INVITES, SPELL_CONFIRMATION_PROMPT): the
    -- draw takes down what it showed and reads no other dialog's data.
    test("withdrawing the question takes down ours and leaves another addon's, whatever its data is", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        local foreign = { text = "foreign", callback = function() end };
        StaticPopup_ShowCustomGenericConfirmation(foreign);
        StaticPopup_Show("GENERIC_CONFIRMATION", nil, nil, 42);
        Pick({ copies[1] }, IsConfirm("delete"));
        check(#shim.world.popups == 3, #shim.world.popups .. " windows are up");
        store:Dispatch({ type = "CloseWindow" });
        local ok, err = pcall(store.Flush, store);
        check(ok, "the draw raised over a dialog with numeric data: " .. tostring(err));
        check(#shim.world.popups == 2 and shim.world.popups[1].data == foreign and shim.world.popups[2].data == 42,
            #shim.world.popups .. " windows are left");
        check(#stored == 2, "taking the question down wrote something");
    end);

    ---------------------------------------------------------------------------
    -- How a question ends
    ---------------------------------------------------------------------------

    test("closing the Debind window withdraws the question and writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        Pick(copies, IsConfirm("delete"));
        check(#shim.world.popups == 1, "the question was not asked");
        store:Dispatch({ type = "CloseWindow" });
        store:Flush();
        check(#shim.world.popups == 0, "the question stayed up with the window closed");
        check(#stored == 2 and store.model.state.staticPopup.kind == nil, "closing the window answered the question");
    end);

    test("another addon hiding every generic window ends the question, and it can be asked again", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        Ask("delete", copies, copies);
        store:Flush();
        StaticPopup_Hide("GENERIC_CONFIRMATION");
        store:Flush();
        check(store.model.state.staticPopup.kind == nil, "the model kept a question nobody can answer");
        check(#stored == 2, "the hide wrote something");
        Ask("delete", copies, copies);
        store:Flush();
        OnlyOne("GENERIC_CONFIRMATION");
    end);

    test("an answer to a question that was withdrawn writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(stored);
        Ask("delete", copies, copies);
        store:Flush();
        local answer = OnlyOne("GENERIC_CONFIRMATION").data.callback;
        store:Dispatch({ type = "CloseWindow" });
        answer();
        store:Flush();
        check(#stored == 1, "an answer that came after the close was written");
    end);

    -- Escape in the box and StaticPopup_HideAll end in dialog:Hide() and nothing else.
    test("a box hidden the way Escape in its edit box hides it ends the question, and it can be asked again", function()
        Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(DebindPrivate.GetProfileLayer(1).actions);
        Ask("newSwitchCondition", copies);
        store:Flush();
        OnlyOne("GENERIC_INPUT_BOX"):Hide();
        store:Flush();
        check(store.model.state.staticPopup.kind == nil, "the model kept a question nobody can answer");
        Ask("newSwitchCondition", copies);
        store:Flush();
        OnlyOne("GENERIC_INPUT_BOX");
    end);

    ---------------------------------------------------------------------------
    -- The questions about a switch
    ---------------------------------------------------------------------------

    local function Exists(name)
        return DebindPrivate.ResolveSwitchDefinition(name) ~= nil;
    end

    --- The delete question of `name`, asked the way the panel's [Delete] asks it.
    local function AskDelete(name)
        store:Dispatch({ type = "AskDeleteSwitch", name = name or "$a" });
        store:Flush();
        return OnlyOne("DEBIND_SWITCH_DELETE");
    end

    --- A fresh store for a profile loaded anew: the lists it keeps are built from the old one.
    local function FreshStore()
        store = DebindUI.NewStore();
        StaticPopups.Bind(store);
        store:Flush();
    end

    local function Naming(name)
        return { conditions = { [name] = true } };
    end

    test("New Switch from the panel asks for a name in an empty box with the $ beside it, and the answer makes and picks the switch", function()
        Load();
        store:Dispatch({ type = "AskNewSwitch" });
        store:Flush();
        local dialog = OnlyOne("GENERIC_INPUT_BOX");
        check(dialog.data.text == L["SWITCH_CREATE_PROMPT"] and dialog.data.maxLetters == 31, "the sentence or the length");
        check(dialog:GetEditBox():GetText() == "" and dialog.fontStrings[1]:GetText() == "$", "the box or the sign");
        check(not Exists("$burst"), "a switch was made before the name was typed");
        dialog:GetEditBox():Type("burst");
        Accept(dialog);
        check(Exists("$burst") and store.model.state.switches.selected == "$burst", "the switch was not made and picked");
    end);

    test("Rename opens holding the name the switch has without the $, selected whole, and the answer renames that switch", function()
        Load();
        DebindPrivate.CreateSwitch("$burst");
        store:Dispatch({ type = "AskRenameSwitch", name = "$burst" });
        store:Flush();
        local dialog = OnlyOne("GENERIC_INPUT_BOX");
        local editBox = dialog:GetEditBox();
        check(dialog.data.text == L["SWITCH_RENAME_PROMPT"] and dialog.data.maxLetters == 31, "the sentence or the length");
        check(editBox:GetText() == "burst", "the box opened with " .. editBox:GetText());
        check(editBox.highlighted, "the name is not selected, so typing adds to it");
        check(dialog.fontStrings[1]:GetText() == "$", "the sign beside the box");
        editBox:Type("blaze");
        Accept(dialog);
        check(Exists("$blaze") and not Exists("$burst"), "the switch was not renamed");
    end);

    -- A name made before the limit was, or carried in by hand. SetText cuts at the box's letters.
    test("the box Rename opens on a longer name takes it whole", function()
        Load();
        for _, name in ipairs({ "$" .. string.rep("n", 40), "$\234\176\128" .. string.rep("n", 39) }) do
            DebindPrivate.Switches[name] = { mode = Constants.SWITCH_MODES.MANUAL };
            store:Dispatch({ type = "AskRenameSwitch", name = name });
            store:Flush();
            local dialog = OnlyOne("GENERIC_INPUT_BOX");
            check(dialog.data.maxLetters == 40, "the box takes " .. tostring(dialog.data.maxLetters));
            check(dialog:GetEditBox():GetText() == name:sub(2), "the box opened with " .. dialog:GetEditBox():GetText());
            Cancel(dialog);
        end
    end);

    test("the delete question is one window of Delete, Merge into... and Cancel, in the sentence's words", function()
        Load({ Spell(1, "F1", 1, Naming("$a")) });
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        FreshStore();
        local dialog = AskDelete();
        local info = StaticPopupDialogs["DEBIND_SWITCH_DELETE"];
        check(info.button1 == DELETE and info.button2 == L["SWITCH_DELETE_MERGE"] and info.button3 == CANCEL, "the buttons");
        local expected = format(L["SWITCH_DELETE_CONFIRM"], "$a") .. "\n"
            .. format(L["SWITCH_DELETE_CONFIRM_ACTIONS"], ActionText.CountText("actions", 1)) .. "\n\n" .. L["SWITCH_DELETE_CHOICES"];
        check(dialog.formatted[1] == "%s" and dialog.formatted[2] == expected, "the sentence: " .. tostring(dialog.formatted[2]));
        check(dialog:GetButton(2):IsEnabled(), "Merge into... is dark with another switch there");
    end);

    test("each line of the delete sentence stands for its own number, and the choices line for another switch to merge into", function()
        local cases = {
            { setup = function() Load(); end, lines = {} },
            { setup = function() Load({ Spell(1, "F1", 1, Naming("$a")) }); end,
                lines = { format(L["SWITCH_DELETE_CONFIRM_ACTIONS"], ActionText.CountText("actions", 1)) } },
            { setup = function() Load({ Spell(1, "F1", 1, { conditions = { ["$a"] = true }, arrivalID = 7 }) }); end,
                lines = { format(L["SWITCH_DELETE_CONFIRM_PENDING"], ActionText.CountText("actions", 1)) } },
            { setup = function()
                    Load();
                    DebindPrivate.db.global.pendingActions = { ["Player-9-OTHER"] = { character = { [0] = { Spell(1, "F1", 1, Naming("$a")), Spell(2, "F2", 1, Naming("$a")) } } } };
                end,
                lines = { format(L["SWITCH_DELETE_CONFIRM_PENDING_ELSEWHERE"], ActionText.CountText("actions", 2)) } },
            { setup = function() Load(); end, overridden = true, lines = { L["SWITCH_DELETE_CONFIRM_OVERRIDES"] } },
        };
        for i, case in ipairs(cases) do
            case.setup();
            DebindPrivate.CreateSwitch("$a");
            if (case.overridden) then
                DebindPrivate.SetSwitchAnswer("$a", DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(0, false)), Constants.SWITCH_MODES.MANUAL);
            end
            FreshStore();
            local dialog = AskDelete();
            local expected = format(L["SWITCH_DELETE_CONFIRM"], "$a");
            for _, line in ipairs(case.lines) do
                expected = expected .. "\n" .. line;
            end
            check(dialog.formatted[2] == expected, "case " .. i .. ", the sentence: " .. tostring(dialog.formatted[2]));
            check(not dialog:GetButton(2):IsEnabled(), "case " .. i .. ": Merge into... is lit with no other switch");
            dialog:Hide();
            store:Flush();
        end
    end);

    test("the first button deletes, the second closes the question and asks for the list of the others, the third and Escape write nothing", function()
        local expected = {
            { click = 1, exists = false, request = false },
            { click = 2, exists = true, request = true },
            { click = 3, exists = true, request = false },
            { click = "escape", exists = true, request = false },
        };
        for _, case in ipairs(expected) do
            Load();
            DebindPrivate.CreateSwitch("$a");
            DebindPrivate.CreateSwitch("$b");
            store = DebindUI.NewStore();
            StaticPopups.Bind(store);
            store:Flush();
            store:Dispatch({ type = "AskDeleteSwitch", name = "$a" });
            store:Flush();
            local dialog = OnlyOne("DEBIND_SWITCH_DELETE");
            if (case.click == "escape") then
                dialog:Escape();
            else
                dialog:Click(case.click);
            end
            store:Flush();
            local label = "button " .. tostring(case.click);
            check(Exists("$a") == case.exists, label .. ": the switch " .. (case.exists and "went" or "is still there"));
            check((store.model.state.switches.mergeRequest ~= nil) == case.request, label .. ": the list of the others");
            check(#shim.world.popups == 0 and store.model.state.staticPopup.kind == nil, label .. " left the question up");
        end
    end);

    test("Merge into... is dark when no other switch exists, and the frame goes to the next window with the button lit", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        FreshStore();
        local dialog = AskDelete();
        check(not dialog:GetButton(2):IsEnabled(), "lit with nothing to merge into");
        dialog:Hide();
        store:Flush();
        check(dialog:GetButton(2):IsEnabled(), "the button stayed dark on the frame the client hands out again");
    end);

    ---------------------------------------------------------------------------
    -- Replace
    ---------------------------------------------------------------------------

    --- The catalog open over `copies` for replacing, with one entry to press, fake as the model's own spec
    --- makes them. Answers the entry the list holds.
    local function ReplaceWith(copies, entryFields)
        local Sources = DebindUI.CatalogSources;
        local def = Sources.byKey.spell;
        local build = def.Build;
        def.Build = function(entries)
            local entry = { type = Constants.ITEM, value = 5512, name = "Healthstone", icon = 1, group = "G",
                searchName = "healthstone" };
            for key, value in pairs(entryFields or {}) do
                entry[key] = value;
            end
            entries[1] = entry;
        end;
        store:Dispatch({ type = "PickActions", actions = copies });
        store:Dispatch({ type = "OpenReplaceCatalog" });
        store:Flush();
        local entry = store.model.catalogList(store.model).elements[2].item;
        store:Dispatch({ type = "ReplaceFromCatalog", entry = entry });
        store:Flush();
        def.Build = build;
        return entry;
    end

    test("Replace over one action names the new thing, lists what the action would lose, and writes nothing until the yes", function()
        local stored = Load({ Spell(1, "F1", 1, { unit = "focus", conditions = { known = 1 }, pinnedSpell = 1 }) });
        local copies = CopiesOf(stored);
        -- The rank is named only where one is read (`PinnedSpellOf`), and this world is retail's.
        DebindPrivate.Client.SPELLS_HAVE_RANKS = true;
        local ok, err = pcall(ReplaceWith, copies);
        DebindPrivate.Client.SPELLS_HAVE_RANKS = false;
        check(ok, err);
        check(stored[1].type == Constants.SPELL, "written before the answer");
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        local text = dialog.data.text;
        check(text:find(L["REPLACE_CONFIRM_ONE"], 1, true) and dialog.data.text_arg1 == "Healthstone",
            "the sentence and the name it is given: " .. text .. " / " .. tostring(dialog.data.text_arg1));
        check(text:find(L["REPLACE_CONFIRM_LOSES"], 1, true) and text:find("- " .. L["CONDITION_KNOWN"], 1, true)
            and text:find("- " .. L["SPELL_RANK"], 1, true), "what goes: " .. text);
        check(not text:find(L["TARGET_UNIT"], 1, true), "the unit stays on an item and is listed as lost: " .. text);
        check(dialog.data.showAlert, "no alert");
    end);

    test("Replace gives a name with a % in it as a value, not inside the sentence the client formats again", function()
        local stored = Load({ Spell(1, "F1", 1) });
        ReplaceWith(CopiesOf(stored), { name = "100% dmg" });
        local data = OnlyOne("GENERIC_CONFIRMATION").data;
        check(data.text_arg1 == "100% dmg", "the name: " .. tostring(data.text_arg1));
        check(not data.text:find("100%", 1, true), "the name is in the sentence: " .. data.text);
    end);

    -- The custom macro among them is replaced like the rest: what it does is what the question is about, and nothing
    -- is said of it after the list.
    test("Replace over several counts them and lists what any of them would lose, once, and says nothing more of a custom macro", function()
        local stored = Load({ Spell(1, "F1", 1, { conditions = { known = 1 } }), Spell(2, "F2", 1, { conditions = { known = 2 } }),
            { type = Constants.MACROTEXT, value = "/cast A", key = "F3", seq = 1 } });
        ReplaceWith(CopiesOf(stored));
        local data = OnlyOne("GENERIC_CONFIRMATION").data;
        local text = data.text;
        check(text:find(L["REPLACE_CONFIRM_MANY"], 1, true) and data.text_arg1 == ActionText.CountText("actions", 3)
            and data.text_arg2 == "Healthstone", "the sentence and its two values: " .. text);
        local _, times = text:gsub("%- " .. L["CONDITION_KNOWN"], "");
        check(times == 1, "Known Spell stood " .. times .. " times");
        local last = "|n- " .. L["CONDITION_KNOWN"];
        check(text:sub(-#last) == last, "something stands after the list: " .. text);
    end);

    test("the yes of Replace writes one entry over every action, in one write, and the catalog goes", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local counter = Count("ReplaceActions");
        local ok, err = pcall(function()
            ReplaceWith(CopiesOf(stored));
            Accept(OnlyOne("GENERIC_CONFIRMATION"));
        end);
        counter.restore();
        check(ok, tostring(err));
        check(counter.calls == 1, counter.calls .. " writes");
        check(stored[1].type == Constants.ITEM and stored[1].value == 5512 and stored[2].type == Constants.ITEM, "what was written");
        check(stored[1].key == "F1" and stored[2].key == "F2", "the keys went");
        check(not store.model.state.catalog.mode, "the catalog stood after the yes");
    end);

    test("a no on Replace writes nothing and the catalog stays in replace mode", function()
        local stored = Load({ Spell(1, "F1", 1) });
        ReplaceWith(CopiesOf(stored));
        Cancel(OnlyOne("GENERIC_CONFIRMATION"));
        check(stored[1].type == Constants.SPELL, "the no wrote");
        check(store.model.state.catalog.mode == "replace" and store.model.state.staticPopup.kind == nil, "the mode or the question");
    end);

    test("leaving replace mode withdraws the question and writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1) });
        ReplaceWith(CopiesOf(stored));
        store:Dispatch({ type = "ToggleCatalog" });
        store:Flush();
        check(#Up("GENERIC_CONFIRMATION") == 0 and store.model.state.staticPopup.kind == nil, "the question outlived the mode");
        check(store.model.state.catalog.mode == "add" and stored[1].type == Constants.SPELL, "the mode or a write");
    end);

    test("a replace question asked with no entry or no list of what goes is refused", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1) }));
        check(not pcall(function() Ask("replace", copies, copies); store:Flush(); end), "asked with no entry");
    end);

    ---------------------------------------------------------------------------
    -- The notice after a WoW Binding or a Give Key Back went in
    ---------------------------------------------------------------------------

    --- Presses a row of the catalog that makes `type`, fake as ReplaceWith's is.
    local function AddFromCatalog(type, value)
        local def = DebindUI.CatalogSources.byKey.spell;
        local build = def.Build;
        def.Build = function(entries)
            entries[1] = { type = type, value = value, name = "Row", icon = 1, group = "G", searchName = "row" };
        end;
        if (not store.model.state.catalog.mode) then
            store:Dispatch({ type = "ToggleCatalog" });
        end
        store:Dispatch({ type = "CatalogSourceChanged", source = def.source });
        store:Flush();
        store:Dispatch({ type = "AddFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
        store:Flush();
        def.Build = build;
    end

    test("a WoW Binding or a Give Key Back added from the catalog is followed by the notice, another type by none", function()
        DebindUI.GetUIVars().tipsSeen = nil;
        local stored = Load();
        AddFromCatalog(Constants.SPELL, 17);
        check(#stored == 1 and #Up("DEBIND_TAIL_NOTICE") == 0, "told of a spell");
        for i, case in ipairs({ { Constants.COMMAND, "JUMP" }, { Constants.GIVEBACK } }) do
            AddFromCatalog(case[1], case[2]);
            local dialog = OnlyOne("DEBIND_TAIL_NOTICE");
            check(#stored == i + 1, "the action did not go in");
            check(dialog.formatted[2] == string.format(L["TAIL_NOTICE"], AUTO_SELF_CAST_KEY_TEXT, FOCUS_CAST_KEY_TEXT),
                "says " .. tostring(dialog.formatted[2]));
            dialog:Hide();
            store:Flush();
        end
    end);

    test("Replace by a WoW Binding is followed by the notice", function()
        DebindUI.GetUIVars().tipsSeen = nil;
        local stored = Load({ Spell(1, "F1", 1) });
        ReplaceWith(CopiesOf(stored), { type = Constants.COMMAND, value = "JUMP" });
        check(#Up("DEBIND_TAIL_NOTICE") == 0, "told before the yes");
        Accept(OnlyOne("GENERIC_CONFIRMATION"));
        check(stored[1].type == Constants.COMMAND, "not replaced");
        OnlyOne("DEBIND_TAIL_NOTICE");
    end);

    test("the notice comes until it is closed by [Okay] with its box ticked", function()
        DebindUI.GetUIVars().tipsSeen = nil;
        Load();
        local function Told()
            AddFromCatalog(Constants.GIVEBACK);
            return OnlyOne("DEBIND_TAIL_NOTICE");
        end
        local dialog = Told();
        dialog.data.checkbox:SetChecked(true);
        dialog:Hide();
        store:Flush();
        check(store.model.state.staticPopup.kind == nil, "Escape left it standing in the model");
        dialog = Told();
        check(not dialog.data.checkbox:GetChecked(), "the box came back ticked");
        Accept(dialog);
        dialog = Told();
        dialog.data.checkbox:SetChecked(true);
        Accept(dialog);
        check(DebindUI.GetUIVars().tipsSeen.tailNotice == true, "not remembered");
        AddFromCatalog(Constants.GIVEBACK);
        check(#Up("DEBIND_TAIL_NOTICE") == 0, "told again");
        DebindUI.GetUIVars().tipsSeen = nil;
    end);

    test("the question over a whole switch is made of its plan, a line only for what there is to say, under Add and Cancel", function()
        Load();
        -- Drawn from a view made here: what asks it is the Storage panel's handler, whose cases are storagetab_spec's.
        local function AskWhole(plan)
            StaticPopups.Apply({ kind = "addStoreSwitch", id = {}, switchPlan = { source = 1, name = "$fresh", plan = plan } });
            return OnlyOne("GENERIC_CONFIRMATION").data;
        end
        local function Count(n)
            return string.format(L["COUNT_SWITCH_SETTINGS"], n);
        end
        local bare = AskWhole({ names = { "$fresh" }, mine = {}, absent = {}, defaults = {}, rows = 5, skipped = 0,
            revision = 1, profileRevision = 1 });
        check(bare.text == "%s" and bare.text_arg1 == string.format(L["STORAGE_SWITCH_WHOLE_CONFIRM"], "$fresh", Count(5)),
            "the bare question: " .. tostring(bare.text_arg1));
        check(bare.acceptText == ADD and bare.cancelText == CANCEL, "the buttons");
        local full = AskWhole({ names = { "$fresh", "$a", "$b" }, mine = { "$cd" }, absent = { "$gone" },
            defaults = { "$a", "$b" }, rows = 2, skipped = 1, revision = 1, profileRevision = 1 });
        local start = ActionText.DescribeSwitchRow(nil, nil, nil);
        local general = DebindUI.LayerNames.SideLabel(1);
        local want = string.format(L["STORAGE_SWITCH_WHOLE_CONFIRM"], "$fresh", Count(2)) .. "|n|n" .. table.concat({
            string.format(L["STORAGE_SWITCH_WHOLE_WITH"], "$a" .. LIST_DELIMITER .. "$b"),
            string.format(L["STORAGE_SWITCH_WHOLE_MINE"], "$cd"),
            string.format(L["STORAGE_SWITCH_WHOLE_ABSENT"], "$gone"),
            "1 |4setting:settings; |4is:are; left out: |4it is:they are; for a class, specialization or character that cannot be used here.",
            string.format(L["STORAGE_SWITCH_WHOLE_NO_ROOT"], general, "$a", start),
            string.format(L["STORAGE_SWITCH_WHOLE_NO_ROOT"], general, "$b", start),
        }, "|n");
        check(full.text_arg1 == want, "the full question:\n" .. tostring(full.text_arg1));
    end);

    test("the model asks only kinds the popups can draw the way they are answered, and a question over no actions is refused", function()
        local count = 0;
        for kind, entry in pairs(StaticPopup.Kinds) do
            count = count + 1;
            local answers = 0;
            for _ in pairs(entry.answers) do
                answers = answers + 1;
            end
            local want = entry.takesText and "prompt" or (answers > 1 and "choice" or "confirm");
            check(StaticPopups.DrawnAs(kind) == want, kind .. " is drawn as " .. tostring(StaticPopups.DrawnAs(kind)) .. ", not " .. want);
        end
        check(count == 24, count .. " kinds");
        check(not pcall(function()
            Ask("nothing", { {} });
            store:Flush();
        end), "a kind no answer writes was asked");
        check(not pcall(StaticPopup.Ask, DebindUI.NewStore().model, "deleteEntryActions",
            { storeRows = { source = 1, revision = 1, ids = {}, count = 0 } }), "a question over no rows of a snapshot was asked");
        check(not pcall(function()
            Ask("delete", {});
            store:Flush();
        end), "a question over no actions was asked");
        -- A store that raised is not used again: it holds the command that raised.
        store = DebindUI.NewStore();
        StaticPopups.Bind(store);
        store:Flush();
        local actions = CopiesOf(Load({ Spell(1, "F1", 1) }));
        local ok, err = pcall(function()
            Ask("delete", nil, actions);
            store:Flush();
        end);
        check(not ok and tostring(err):find("no actions", 1, true), "a question over no copies at all was asked: " .. tostring(err));
    end);

    -- A yes-or-no counts something in its sentence; asked without it the draw would count the whole
    -- selection and say so wrongly.
    test("a yes-or-no asked without what its sentence counts is refused, and a box needs none", function()
        local copies = CopiesOf(Load({ Spell(1, "F1", 1), Spell(2, "F1", 2, { arrivalID = 7 }) }));
        for _, kind in ipairs({ "delete", "reject", "unbind", "unbindAccept" }) do
            for _, targets in ipairs({ false, {} }) do
                local ok, err = pcall(function()
                    Ask(kind, copies, targets or nil);
                    store:Flush();
                end);
                check(not ok and tostring(err):find("names nothing", 1, true), kind .. " asked with " .. (targets and "none listed" or "nil") .. ": " .. tostring(err));
                store = DebindUI.NewStore();
                StaticPopups.Bind(store);
                store:Flush();
            end
        end
        Ask("newSwitchCondition", copies);
        store:Flush();
        OnlyOne("GENERIC_INPUT_BOX");
    end);

    ---------------------------------------------------------------------------
    -- What each answer writes
    ---------------------------------------------------------------------------

    --- Answers the question standing, as its popup would.
    local function Answer(typed)
        store:Dispatch({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = StaticPopup.ACCEPT, typed = typed });
        store:Flush();
    end

    test("the question of taking a layer's row away is drawn as a yes and no, names the layer and the switch as values, and the yes takes only that row", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        local classLayer = DebindUI.Core.GetLayerID(0, false);
        local key = DebindPrivate.GetSwitchLayerKey(classLayer);
        DebindPrivate.SetSwitchAnswer("$a", key, Constants.SWITCH_MODES.MANUAL);
        store:Dispatch({ type = "AskRemoveSwitchOverride", name = "$a", layer = classLayer });
        store:Flush();
        local dialog = OnlyOne("GENERIC_CONFIRMATION");
        local data = dialog.data;
        check(data.text == L["SWITCH_OVERRIDE_REMOVE_CONFIRM"] and data.text_arg2 == "$a"
            and data.text_arg1 == DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(classLayer)),
            "the sentence and its values: " .. tostring(data.text) .. " / " .. tostring(data.text_arg1) .. " / " .. tostring(data.text_arg2));
        check(data.acceptText == YES and data.cancelText == NO and data.showAlert, "the buttons");
        check(DebindPrivate.GetSwitchAnswerAt("$a", key) ~= nil, "written before the answer");
        Accept(dialog);
        check(DebindPrivate.GetSwitchAnswerAt("$a", key) == nil, "the row stands after the yes");
        check(DebindPrivate.GetSwitchAnswerAt("$a", nil) ~= nil, "the root went");
    end);

    test("an answer that is none of the kind's answers is refused, and writes nothing", function()
        local stored = Load({ Spell(1, "F1", 1) });
        local copies = CopiesOf(stored);
        Ask("delete", copies, copies);
        store:Flush();
        for _, answer in ipairs({ "merge", false }) do
            local ok, err = pcall(function()
                store:Dispatch({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = answer or nil });
                store:Flush();
            end);
            check(not ok and tostring(err):find("has no answer", 1, true), "answer " .. tostring(answer) .. ": " .. tostring(err));
            check(#stored == 1, "an answer the kind does not give wrote something");
            store = DebindUI.NewStore();
            StaticPopups.Bind(store);
            store:Flush();
            Ask("delete", copies, copies);
            store:Flush();
        end
    end);

    test("the answer to Delete deletes the whole selection in one write", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1), Spell(3, "F3", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(stored);
        Ask("delete", copies, copies);
        store:Flush();
        local writes = Count("DeleteActions");
        Answer();
        writes.restore();
        check(writes.calls == 1, "DeleteActions ran " .. writes.calls .. " times");
        check(#DebindPrivate.GetProfileLayer(1).actions == 0, "an action was left");
    end);

    test("a yes writes only the copies whose actions are still there", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 2) });
        local copies = CopiesOf(stored);
        Pick(copies, IsConfirm("delete"));
        DebindPrivate.DeleteActions({ copies[1] });
        local ok, err = pcall(function()
            Accept(OnlyOne("GENERIC_CONFIRMATION"));
        end);
        check(ok, "a yes over a deleted action raised: " .. tostring(err));
        check(#stored == 0, "left " .. #stored .. " rows");
    end);

    test("the answer to Reject deletes the arrivals only", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 1, { arrivalID = 7 }) });
        local copies = CopiesOf(stored);
        Ask("reject", copies, DebindUI.ArrivalsOf(copies));
        store:Flush();
        local writes = Count("DeleteActions");
        Answer();
        writes.restore();
        check(writes.calls == 1, "DeleteActions ran " .. writes.calls .. " times");
        check(#DebindPrivate.GetProfileLayer(1).actions == 1 and DebindPrivate.GetProfileLayer(1).actions[1] == stored[1],
            "the plain action went with the arrival");
    end);

    test("the answer to Unbind takes the key off every action of the selection, in one write", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F1", 2), Spell(3, "F2", 1) });
        local copies = CopiesOf(stored);
        Ask("unbind", copies, { copies[1], copies[2] });
        store:Flush();
        local writes = Count("UpdateActions");
        Answer();
        writes.restore();
        check(writes.calls == 1, "UpdateActions ran " .. writes.calls .. " times");
        check(stored[1].key == nil and stored[2].key == nil and stored[3].key == nil, "a key stayed");
    end);

    test("the answer to New Switch as a condition makes the switch and puts the name the core answers on every action, once", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copies = CopiesOf(stored);
        local dialog = (function()
            Pick(copies, IsPrompt("newSwitchCondition"));
            return OnlyOne("GENERIC_INPUT_BOX");
        end)();
        dialog:GetEditBox():SetText(" Burst ");
        local writes = Count("UpdateActions");
        local said = Said(function()
            Accept(dialog);
        end);
        writes.restore();
        check(#said == 0, "a name that was taken is said to be refused: " .. table.concat(said, " | "));
        check(DebindPrivate.ResolveSwitchDefinition("$burst"), "the switch was not made");
        check(stored[1].conditions["$burst"] == true and stored[2].conditions["$burst"] == true, "the condition is not on both");
        check(writes.calls == 1, "UpdateActions ran " .. writes.calls .. " times");
    end);

    test("the answer to New Switch as an entry names the switch on every action and keeps the verbs, once", function()
        local stored = Load({ { type = Constants.SETSWITCH_ON, key = "F1", seq = 1 }, { type = Constants.SETSWITCH_OFF, key = "F2", seq = 1 } });
        local copies = CopiesOf(stored);
        Ask("newSwitchEntry", copies);
        store:Flush();
        local writes = Count("ReplaceActions");
        Answer(" Burst ");
        writes.restore();
        check(DebindPrivate.ResolveSwitchDefinition("$burst"), "the switch was not made");
        check(stored[1].value == "$burst" and stored[2].value == "$burst", "the name is not on both");
        check(stored[1].type == Constants.SETSWITCH_ON and stored[2].type == Constants.SETSWITCH_OFF, "a verb changed");
        check(writes.calls == 1, "ReplaceActions ran " .. writes.calls .. " times");
    end);

    for _, kind in ipairs({ "newSwitchCondition", "newSwitchEntry" }) do
        test("a name the core refuses writes nothing under " .. kind .. ", and the reader is told why", function()
            local stored = Load({ { type = Constants.SETSWITCH_ON, value = "$a", key = "F1", seq = 1 } });
            check(DebindPrivate.CreateSwitch("$taken"), "setup");
            local copies = CopiesOf(stored);
            local before = #DebindPrivate.GetSwitchNames();
            local said = Said(function()
                Ask(kind, copies);
                store:Flush();
                Answer("no dollar");
                Ask(kind, copies);
                store:Flush();
                Answer("taken");
            end);
            check(#said == 2 and said[1]:find(L["SWITCH_NAME_ERROR_INVALID"], 1, true) and said[2]:find(L["SWITCH_NAME_ERROR_TAKEN"], 1, true),
                "told: " .. table.concat(said, " | "));
            check(#DebindPrivate.GetSwitchNames() == before and stored[1].value == "$a" and stored[1].conditions == nil, "a refused name wrote something");
        end);
    end

    test("an answer to a box carries the typed text", function()
        local stored = Load({ Spell(1, "F1", 1) });
        Ask("newSwitchCondition", CopiesOf(stored));
        store:Flush();
        check(not pcall(Answer), "a box was answered with no text");
    end);

    ---------------------------------------------------------------------------
    -- The box that adds a spell by its id (Spells You Added)
    ---------------------------------------------------------------------------

    --- `fn` with the spells the reader added emptied, and put back. 8690 is a spell the client has; 99999 is not.
    local function WithNoneAdded(fn)
        local vars = DebindUI.GetUIVars();
        local before = vars.userSpells;
        vars.userSpells = nil;
        shim.world.spells[8690] = { name = "Hearthstone", iconID = 134414 };
        -- A spell the client has under ten digits' worth of id: the box takes nine at most, so it is no answer.
        shim.world.spells[1234567890] = { name = "Too Long", iconID = 1 };
        shim.world.spells[99999] = nil;
        local ok, err = pcall(fn);
        shim.world.spells[1234567890] = nil;
        vars.userSpells = before;
        if (not ok) then
            error(err, 0);
        end
    end

    --- The catalog open and the box asked for, as the Add row asks it.
    local function OpenBox()
        Load({});
        if (store.model.state.catalog.mode == nil) then
            store:Dispatch({ type = "ToggleCatalog" });
        end
        store:Dispatch({ type = "OpenAddUserSpell" });
        store:Flush();
        return OnlyOne("DEBIND_ADD_USER_SPELL");
    end

    local function Typed(dialog, text)
        dialog:GetEditBox():Type(text);
    end

    local function Added()
        local out = {};
        for id in pairs(DebindUI.UserSpells()) do
            out[#out + 1] = id;
        end
        table.sort(out);
        return table.concat(out, ",");
    end

    test("the box has a blank line and its button off until what is typed names a spell, and then says which", function()
        WithNoneAdded(function()
            local dialog = OpenBox();
            check(dialog.SubText:GetText() == " " and dialog:GetButton1():IsEnabled() == false, "an empty box");
            Typed(dialog, "8690");
            check(dialog.SubText:GetText() == "Hearthstone" and dialog:GetButton1():IsEnabled() == true, "a spell: " .. tostring(dialog.SubText:GetText()));
            Typed(dialog, "99999");
            check(dialog.SubText:GetText() == L["SPELL_PICKER_ADD_SPELL_NOT_FOUND"] and dialog:GetButton1():IsEnabled() == false,
                "an id that names none: " .. tostring(dialog.SubText:GetText()));
            Typed(dialog, "12ab");
            check(dialog.SubText:GetText() == " " and dialog:GetButton1():IsEnabled() == false, "what is no number");
            Typed(dialog, "");
            check(dialog.SubText:GetText() == " " and dialog:GetButton1():IsEnabled() == false, "an emptied box");
        end);
    end);

    test("[Add] saves the id as typed, builds the spell tab again and takes the question down", function()
        WithNoneAdded(function()
            local dialog = OpenBox();
            local stamp = store.model.state.catalog.stamps.spellbook;
            Typed(dialog, " 8690 ");
            Accept(dialog);
            check(Added() == "8690", "added: " .. Added());
            check(store.model.state.catalog.stamps.spellbook == stamp + 1, "the spell tab was not built again");
            check(store.model.state.staticPopup.kind == nil and #Up("DEBIND_ADD_USER_SPELL") == 0, "the question stood");
        end);
    end);

    test("Enter adds when the button is on and does nothing when it is off", function()
        WithNoneAdded(function()
            local dialog = OpenBox();
            Typed(dialog, "99999");
            dialog:GetEditBox():Enter();
            store:Flush();
            check(Added() == "" and #Up("DEBIND_ADD_USER_SPELL") == 1, "Enter added what names no spell");
            Typed(dialog, "8690");
            dialog:GetEditBox():Enter();
            store:Flush();
            check(Added() == "8690" and #Up("DEBIND_ADD_USER_SPELL") == 0, "Enter did not add: " .. Added());
        end);
    end);

    test("a cancel of the box, and the catalog closing, add nothing and take the question down", function()
        WithNoneAdded(function()
            local dialog = OpenBox();
            Typed(dialog, "8690");
            Cancel(dialog);
            check(Added() == "" and store.model.state.staticPopup.kind == nil, "a cancel added");
            OpenBox();
            store:Dispatch({ type = "CloseCatalog" });
            store:Flush();
            check(#Up("DEBIND_ADD_USER_SPELL") == 0 and store.model.state.staticPopup.kind == nil, "the box outlived the window");
            check(Added() == "", "the window closing added");
        end);
    end);

    test("an answer that names no spell adds nothing, whatever was typed", function()
        WithNoneAdded(function()
            for _, typed in ipairs({ "99999", "abc", "", "-5", "8690.5", "1234567890" }) do
                OpenBox();
                Answer(typed);
                check(Added() == "", "added '" .. typed .. "': " .. Added());
                check(store.model.state.staticPopup.kind == nil, "the question stood after '" .. typed .. "'");
            end
        end);
    end);

    test("the box is asked only while the catalog is open, and asks nothing of the actions", function()
        WithNoneAdded(function()
            Load({});
            store:Dispatch({ type = "OpenAddUserSpell" });
            store:Flush();
            check(store.model.state.staticPopup.kind == nil and #Up("DEBIND_ADD_USER_SPELL") == 0, "asked with the window closed");
            OpenBox();
            check(store.model.state.staticPopup.copies == nil and store.model.state.staticPopup.targets == nil, "the box is over actions");
        end);
    end);

    return T;
end
