-- The macro window's model (`DebindUI/Model/EditMacro.lua`): when it opens, what [Save] writes, that every
-- other way out writes nothing, the name and icon view, the ESC order, and the menu rows that open it.
-- It is driven the way the frames drive it, by commands to a store; the core is the real one. No WoW
-- client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;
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

    local ME = "Player-1-EDITMACRO";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq)
        return { type = Constants.SPELL, value = value, key = key, seq = key and seq or nil };
    end

    local function Macro(body, key, seq, extra)
        local action = { type = Constants.MACROTEXT, value = body, key = key, seq = key and seq or nil };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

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

    local function RejuvenationWorld()
        shim.world.spells[774] = { name = "Rejuvenation", iconID = 136081 };
        shim.world.spells[775] = { name = "Regrowth", iconID = 136085 };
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

    local function Pick(copies)
        Send({ type = "PickActions", actions = copies });
    end

    local function Open(copies)
        Pick(copies);
        Send({ type = "OpenEditMacro" });
    end

    local function OpenConvert(copies)
        Pick(copies);
        Send({ type = "OpenConvertMacro" });
    end

    local function Node()
        return store.model.state.editMacro;
    end

    local function IsOpen()
        return Node().view ~= nil;
    end

    local function Type(text)
        Send({ type = "EditMacroBody", text = text });
    end

    --- Counts the writes that reach the core, for a case that asks whether one was made.
    local function CountingWrites(fn)
        local Core = DebindUI.Core;
        local original = Core.ReplaceActions;
        local writes = 0;
        Core.ReplaceActions = function(...)
            writes = writes + 1;
            return original(...);
        end;
        local ok, err = pcall(fn);
        Core.ReplaceActions = original;
        if (not ok) then
            error(err, 0);
        end
        return writes;
    end

    local function StopInputs()
        DebindUI.Inputs.Stop(DebindUI.Core);
    end

    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        StopInputs();
        if (not ok) then
            error(err, 0);
        end
    end

    --- Whether every field the window keeps is gone.
    local function NodeIsClear()
        local node = Node();
        return node.view == nil and node.owner == nil and node.body == nil and node.draftName == nil
            and node.draftIcon == nil and node.name == nil and node.icon == nil and node.iconFilter == nil
            and node.base == nil and node.convert == nil;
    end

    ---------------------------------------------------------------------------
    -- Opening
    ---------------------------------------------------------------------------

    test("it opens on one custom macro, with the draft its body, and on nothing else", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }), Macro("/cast B", "F2", 2), Spell(3, "F3", 3) });
        Start();
        Send({ type = "OpenEditMacro" });
        check(not IsOpen(), "opened over no pick");
        Open({ CopyOf(stored[1]), CopyOf(stored[2]) });
        check(not IsOpen(), "opened over two picks");
        Open({ CopyOf(stored[3]) });
        check(not IsOpen(), "opened over a spell");
        Open({ CopyOf(stored[1]) });
        check(Node().view == "body" and Node().owner == "main", "not open on the body view for the main window");
        check(Node().body == "/cast A" and Node().draftName == "Mine" and Node().draftIcon == 135000,
            "the draft is not what the macro holds");
    end);

    test("opening it again keeps what was typed", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        Type("/cast A\n/cast B");
        Send({ type = "OpenEditMacro" });
        check(Node().body == "/cast A\n/cast B", "the draft was reset");
    end);

    test("opening it closes the key assign window, and opening that drops this one's draft", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "OpenKeyAssign" });
        check(not IsOpen() and store.model.state.keyAssign.open, "the key window did not replace the macro window");
        Send({ type = "OpenEditMacro" });
        check(IsOpen() and not store.model.state.keyAssign.open, "the macro window did not replace the key window");
    end);

    ---------------------------------------------------------------------------
    -- [Save] is the one write
    ---------------------------------------------------------------------------

    test("[Save] writes the draft once, keeps the name and icon, and clears every field", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Type("/cast B");
        local writes = CountingWrites(function()
            check(stored[1].value == "/cast A", "written before [Save]");
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 1, writes .. " writes");
        check(stored[1].value == "/cast B", "the body is " .. tostring(stored[1].value));
        check(stored[1].name == "Mine" and stored[1].icon == 135000, "name " .. tostring(stored[1].name) .. " icon " .. tostring(stored[1].icon));
        check(NodeIsClear(), "a field is left");
    end);

    test("[Save] over a draft nobody changed writes nothing", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine" }) });
        Start();
        local writes = CountingWrites(function()
            Open({ CopyOf(stored[1]) });
            Send({ type = "SaveEditMacro" });
            Open({ CopyOf(stored[1]) });
            Type("/cast B");
            Type("/cast A");
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 0, writes .. " writes for a draft nobody changed");
        check(not IsOpen(), "left open");
    end);

    test("[Save] over a window nobody typed in leaves a newer body, name and icon alone", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        local a = CopyOf(stored[1]);
        Open({ a });
        DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.MACROTEXT, value = "/cast C",
            props = { name = "Newer", icon = 136000 } } } });
        local writes = CountingWrites(function()
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 0, writes .. " writes");
        check(stored[1].value == "/cast C" and stored[1].name == "Newer" and stored[1].icon == 136000,
            "the macro is " .. tostring(stored[1].value) .. " / " .. tostring(stored[1].name));
    end);

    test("[Save] writes the fields the reader changed and keeps the ones changed elsewhere", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        local a = CopyOf(stored[1]);
        Open({ a });
        Type("/cast B");
        DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.MACROTEXT, value = "/cast A",
            props = { name = "Newer", icon = 136000 } } } });
        Send({ type = "SaveEditMacro" });
        check(stored[1].value == "/cast B", "the typed body was not written: " .. tostring(stored[1].value));
        check(stored[1].name == "Newer" and stored[1].icon == 136000, "the name or icon written over: "
            .. tostring(stored[1].name) .. " / " .. tostring(stored[1].icon));
    end);

    test("[Save] of a new name keeps a body changed elsewhere", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine" }) });
        Start();
        local a = CopyOf(stored[1]);
        Open({ a });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroName", text = "Other" });
        Send({ type = "OkayEditMacroNameIcon" });
        DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.MACROTEXT, value = "/cast C",
            props = { name = "Mine" } } } });
        Send({ type = "SaveEditMacro" });
        check(stored[1].name == "Other" and stored[1].value == "/cast C",
            "the macro is " .. tostring(stored[1].value) .. " / " .. tostring(stored[1].name));
    end);

    test("[Save] after the body was changed elsewhere writes the draft", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        WithInputs(function()
            Open({ a });
            Type("/cast B");
            DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.MACROTEXT, value = "/cast C" } } });
            store:Flush();
            check(IsOpen(), "an outside write to the body closed it");
            Send({ type = "SaveEditMacro" });
            check(stored[1].value == "/cast B", "the body is " .. tostring(stored[1].value));
        end);
    end);

    ---------------------------------------------------------------------------
    -- Every other way out writes nothing
    ---------------------------------------------------------------------------

    local function Typed()
        local stored = Load({ Macro("/cast A", "F1", 1), Macro("/cast Z", "F2", 2) });
        Start();
        local a, b = CopyOf(stored[1]), CopyOf(stored[2]);
        Open({ a });
        Type("/cast B");
        return stored, a, b;
    end

    local function Dropped(stored, writes, how)
        check(not IsOpen(), how .. ": left open");
        check(NodeIsClear(), how .. ": a field is left");
        check(writes == 0, how .. ": " .. writes .. " writes");
        check(stored[1].value == "/cast A" and stored[2].value == "/cast Z", how .. ": a body moved");
    end

    test("[Cancel] drops the draft and writes nothing", function()
        local stored = Typed();
        local writes = CountingWrites(function()
            Send({ type = "CancelEditMacro" });
        end);
        Dropped(stored, writes, "[Cancel]");
    end);

    test("the main window closing drops the draft and writes nothing", function()
        local stored = Typed();
        local writes = CountingWrites(function()
            Send({ type = "CloseWindow" });
        end);
        Dropped(stored, writes, "the main window");
    end);

    test("the key assign window opening drops the draft and writes nothing", function()
        local stored = Typed();
        local writes = CountingWrites(function()
            Send({ type = "OpenKeyAssign" });
        end);
        Dropped(stored, writes, "the key assign window");
    end);

    test("a selection change drops the draft and writes nothing, into the old pick or the new", function()
        local stored, _, b = Typed();
        local writes = CountingWrites(function()
            Pick({ b });
        end);
        Dropped(stored, writes, "a selection change");
    end);

    test("a selection that stays the same set leaves it open", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        Open({ a });
        Pick({ a });
        check(IsOpen(), "closed by picking the same set");
    end);

    test("the target deleted from the profile closes it and writes nothing", function()
        local stored = Load({ Macro("/cast A", "F1", 1), Macro("/cast Z", "F2", 2) });
        Start();
        local a = CopyOf(stored[1]);
        WithInputs(function()
            Open({ a });
            Type("/cast B");
            local writes = CountingWrites(function()
                DebindPrivate.DeleteActions({ a });
                store:Flush();
            end);
            check(not IsOpen(), "left open");
            check(writes == 0, "wrote into a deleted action");
        end);
    end);

    test("the target no longer a custom macro closes it, and [Save] turns nothing back into one", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        WithInputs(function()
            Open({ a });
            Type("/cast B");
            DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.SPELL, value = 3 } } });
            store:Flush();
            check(not IsOpen(), "left open");
            check(stored[1].type == Constants.SPELL, "turned back into " .. tostring(stored[1].type));
        end);
    end);

    test("[Save] over an action that is another type now, which nobody told the store of, writes nothing", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        Open({ a });
        Type("/cast B");
        DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.SPELL, value = 3 } } });
        local writes = CountingWrites(function()
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 0 and stored[1].type == Constants.SPELL, "the action is " .. tostring(stored[1].type));
    end);

    ---------------------------------------------------------------------------
    -- The name and icon view
    ---------------------------------------------------------------------------

    test("[Change] shows the name and icon drafts, and [Cancel] goes back writing nothing", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        local writes = CountingWrites(function()
            Open({ CopyOf(stored[1]) });
            Type("/cast B");
            Send({ type = "ChangeEditMacroNameIcon" });
            check(Node().view == "nameIcon" and Node().name == "Mine" and Node().icon == 135000, "not the draft's name and icon");
            Send({ type = "EditMacroName", text = "Other" });
            Send({ type = "EditMacroIcon", icon = 136000 });
            Send({ type = "CancelEditMacroNameIcon" });
        end);
        check(writes == 0, "wrote");
        check(Node().view == "body" and Node().body == "/cast B", "the body draft did not survive the trip");
        check(Node().name == nil and Node().icon == nil, "the view's edits stayed");
        check(Node().draftName == "Mine" and Node().draftIcon == 135000, "the draft's name moved");
    end);

    test("[Okay] puts the name and icon into the draft and writes nothing, and [Save] writes all of it once", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Type("/cast B");
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroName", text = "Oth\"er" });
        check(Node().name == "Other", "a quote stayed in the name: " .. tostring(Node().name));
        Send({ type = "EditMacroIcon", icon = 136000 });
        local writes = CountingWrites(function()
            Send({ type = "OkayEditMacroNameIcon" });
        end);
        check(writes == 0 and stored[1].name == "Mine", "[Okay] wrote");
        check(Node().view == "body" and Node().body == "/cast B" and Node().draftName == "Other" and Node().draftIcon == 136000,
            "not back on the body with the draft");
        local view = Views.EditMacro.View(store.model);
        check(view.name == "Other" and view.icon == 136000, "the body view does not show the draft's name and icon");
        writes = CountingWrites(function()
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 1, writes .. " writes");
        check(stored[1].value == "/cast B" and stored[1].name == "Other" and stored[1].icon == 136000,
            "name " .. tostring(stored[1].name) .. " icon " .. tostring(stored[1].icon));
    end);

    test("[Okay] needs a name: with none it does nothing, and the view says so", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine" }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "ChangeEditMacroNameIcon" });
        check(Views.EditMacro.View(store.model).canOkay == true, "[Okay] is off over a name");
        Send({ type = "EditMacroName", text = "" });
        check(Views.EditMacro.View(store.model).canOkay == false, "[Okay] is on with no name");
        Send({ type = "OkayEditMacroNameIcon" });
        check(Node().view == "nameIcon" and Node().draftName == "Mine", "[Okay] took an empty name");
        Send({ type = "EditMacroName", text = "\"\"" });
        check(Views.EditMacro.View(store.model).canOkay == false, "a name of quotes alone counts as a name");
    end);

    test("the icon filter is a choice of the name view, starts on all, and goes with the view", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "EditMacroIconFilter", filter = "item" });
        check(Node().iconFilter == nil, "a filter was taken in the body view");
        Send({ type = "ChangeEditMacroNameIcon" });
        check(Views.EditMacro.View(store.model).iconFilter == "all", "the view does not start on all");
        Send({ type = "EditMacroIconFilter", filter = "spell" });
        check(Views.EditMacro.View(store.model).iconFilter == "spell", "the filter was not taken");
        Send({ type = "CancelEditMacroNameIcon" });
        check(Node().iconFilter == nil, "the filter outlived the view");
        Send({ type = "ChangeEditMacroNameIcon" });
        check(Node().iconFilter == "all", "the filter did not start again on all");
        Send({ type = "EditMacroIconFilter", filter = "item" });
        Send({ type = "CancelEditMacro" });
        check(NodeIsClear(), "a field, the filter among them, is left when the window closes");
        check(not pcall(Send, { type = "EditMacroIconFilter", filter = "toys" }), "an unknown filter was taken");
    end);

    test("[Save] with only the name and icon changed writes them", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroName", text = "Other" });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "SaveEditMacro" });
        check(stored[1].name == "Other" and stored[1].icon == 135000 and stored[1].value == "/cast A",
            "name " .. tostring(stored[1].name));
        Open({ CopyOf(stored[1]) });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroIcon", icon = 136000 });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "SaveEditMacro" });
        check(stored[1].icon == 136000, "icon " .. tostring(stored[1].icon));
    end);

    test("typing in the body view does not reach the name view's edits, and the reverse", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine" }) });
        Start();
        Open({ CopyOf(stored[1]) });
        Send({ type = "EditMacroName", text = "Nope" });
        check(Node().name == nil, "a name edit in the body view");
        Send({ type = "ChangeEditMacroNameIcon" });
        Type("/cast B");
        check(Node().body == "/cast A", "a body draft typed in the name view");
        Send({ type = "SaveEditMacro" });
        check(IsOpen(), "[Save] answered in the name view");
    end);

    ---------------------------------------------------------------------------
    -- Whether there is something not saved yet, which the balloon at [Save] says
    ---------------------------------------------------------------------------

    local function Unsaved()
        return Views.EditMacro.View(store.model).unsaved;
    end

    test("unsaved: a changed text says so, and typed back, saved or dropped it does not", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        check(Unsaved() == false, "a window nobody typed in says so");
        Type("/cast AB");
        check(Unsaved() == true, "a typed letter does not");
        Type("/cast A");
        check(Unsaved() == false, "typed back, it still says so");
        Type("/cast B");
        Send({ type = "SaveEditMacro" });
        check(not Unsaved(), "saved, it still says so");
        Open({ CopyOf(stored[1]) });
        check(Unsaved() == false, "opened again on what was saved, it says so");
        Type("/cast C");
        Send({ type = "CancelEditMacro" });
        Open({ CopyOf(stored[1]) });
        check(Unsaved() == false, "a dropped draft is still told of");
    end);

    test("unsaved: the name and the icon count once [Okay] took them, and never on the view that has no [Save]", function()
        local stored = Load({ Macro("/cast A", "F1", 1, { name = "Mine", icon = 135000 }) });
        Start();
        local function Change(command)
            Send({ type = "ChangeEditMacroNameIcon" });
            Send(command);
            check(not Unsaved(), "told of on the name and icon view");
        end
        Open({ CopyOf(stored[1]) });
        Change({ type = "EditMacroName", text = "Other" });
        Send({ type = "CancelEditMacroNameIcon" });
        check(Unsaved() == false, "a name [Cancel] dropped is told of");
        Change({ type = "EditMacroName", text = "Other" });
        Send({ type = "OkayEditMacroNameIcon" });
        check(Unsaved() == true, "a name [Okay] took is not told of");
        Change({ type = "EditMacroName", text = "Mine" });
        Send({ type = "OkayEditMacroNameIcon" });
        check(Unsaved() == false, "the old name put back is told of");
        Change({ type = "EditMacroIcon", icon = 136000 });
        Send({ type = "OkayEditMacroNameIcon" });
        check(Unsaved() == true, "an icon [Okay] took is not told of");
        Type("/cast B");
        Send({ type = "ChangeEditMacroNameIcon" });
        check(not Unsaved(), "a changed text is told of on the name and icon view");
    end);

    test("unsaved: a new macro and a conversion say so with nothing typed, and typing cannot take it back", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        Start();
        OpenConvert({ CopyOf(stored[1]) });
        check(Unsaved() == true, "a conversion nobody saved is not told of");
        Type("x");
        Type("/cast Rejuvenation");
        check(Unsaved() == true, "typed back, the conversion is taken for saved");
        Send({ type = "CancelEditMacro" });
        Send({ type = "ToggleCatalog" });
        Send({ type = "OpenNewMacro" });
        check(not Unsaved(), "told of on the first view of a new macro");
        Send({ type = "EditMacroName", text = "Burst" });
        Send({ type = "OkayEditMacroNameIcon" });
        check(Unsaved() == true, "a macro that is not made yet is not told of");
    end);

    -- What it says and what [Save] does are held against each other here, over a write made elsewhere too:
    -- there the draft, what the window opened on and the macro are three different things.
    test("unsaved: it says so exactly where [Save] writes", function()
        RejuvenationWorld();
        local function Elsewhere(entry)
            return function(copy)
                DebindPrivate.ReplaceActions({ { copy = copy, entry = entry } });
            end
        end
        local NEWER = { type = Constants.MACROTEXT, value = "/cast C", props = { name = "Newer" } };
        local cases = {
            { "nothing done", "OpenEditMacro", function() end, 0 },
            { "typed", "OpenEditMacro", function() Type("/cast B"); end, 1 },
            { "typed and typed back", "OpenEditMacro", function() Type("/cast B"); Type("/cast A"); end, 0 },
            { "written elsewhere", "OpenEditMacro", Elsewhere(NEWER), 0 },
            { "typed and written elsewhere", "OpenEditMacro", function(copy) Type("/cast B"); Elsewhere(NEWER)(copy); end, 1 },
            { "typed over what is no macro now", "OpenEditMacro", function(copy)
                Type("/cast B");
                Elsewhere({ type = Constants.SPELL, value = 3 })(copy);
            end, 0 },
            { "a conversion", "OpenConvertMacro", function() end, 1 },
            { "a conversion of what is another spell now", "OpenConvertMacro", Elsewhere({ type = Constants.SPELL, value = 775 }), 0 },
        };
        for _, case in ipairs(cases) do
            local name, open, act, expected = unpack(case);
            local stored = Load({ open == "OpenConvertMacro" and Spell(774, "F1", 1) or Macro("/cast A", "F1", 1) });
            Start();
            local copy = CopyOf(stored[1]);
            Pick({ copy });
            Send({ type = open });
            act(copy);
            local said = Unsaved();
            local writes = CountingWrites(function()
                Send({ type = "SaveEditMacro" });
            end);
            check(writes == expected, name .. ": " .. writes .. " writes");
            check(said == (writes > 0), name .. ": says " .. tostring(said) .. " over " .. writes .. " writes");
        end
    end);

    ---------------------------------------------------------------------------
    -- ESC
    ---------------------------------------------------------------------------

    test("ESC over the name view goes back to the body, over the body drops the draft and closes it, and then the main window", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Open({ CopyOf(stored[1]) });
        Type("/cast B");
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "Escape" });
        check(Node().view == "body" and Node().body == "/cast B", "not back on the body");
        check(store.model.state.window.open, "the main window closed");
        local writes = CountingWrites(function()
            Send({ type = "Escape" });
        end);
        check(not IsOpen() and writes == 0 and stored[1].value == "/cast A", "the body view did not drop the draft and close");
        check(store.model.state.window.open, "the main window closed with the macro window");
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "the main window stayed");
    end);

    test("ESC with the key assign window up closes it and leaves the main window", function()
        local stored = Load({ Macro("/cast A", "F1", 1) });
        Start();
        Pick({ CopyOf(stored[1]) });
        Send({ type = "OpenKeyAssign" });
        check(store.model.state.keyAssign.open, "the key window did not open");
        Send({ type = "Escape" });
        check(not store.model.state.keyAssign.open, "ESC left the key window up");
        check(store.model.state.window.open, "ESC took the main window down with it");
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "the next ESC did not close the main window");
    end);

    ---------------------------------------------------------------------------
    -- Over a conversion
    ---------------------------------------------------------------------------

    -- A held rank is what the entry cannot carry: a conversion written first and undone by writing back
    -- would lose it. Nothing is written before [Save], so there is nothing to put back.
    test("converting opens the window on the entry and writes nothing, and [Cancel] leaves the action whole", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        stored[1].pinnedSpell = 774;
        stored[1].conditions = { combat = true };
        Start();
        local writes = CountingWrites(function()
            OpenConvert({ CopyOf(stored[1]) });
            check(Node().view == "body" and Node().owner == "main", "not open on the body view");
            check(Node().body == "/cast Rejuvenation", "the draft is " .. tostring(Node().body));
            Type("/cast Rejuvenation\n/cast Other");
            Send({ type = "CancelEditMacro" });
        end);
        check(writes == 0, writes .. " writes");
        check(not IsOpen() and NodeIsClear(), "left open or a field stayed");
        check(stored[1].type == Constants.SPELL and stored[1].value == 774 and stored[1].pinnedSpell == 774,
            "the action is not whole: " .. tostring(stored[1].type) .. " / " .. tostring(stored[1].pinnedSpell));
        check(stored[1].conditions.combat == true, "the conditions moved");
    end);

    test("[Save] writes the conversion with the typed body, once, and leaves the conditions", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        stored[1].conditions = { combat = true };
        Start();
        local writes = CountingWrites(function()
            OpenConvert({ CopyOf(stored[1]) });
            Type("/cast Rejuvenation\n/cast Other");
            check(stored[1].type == Constants.SPELL, "converted before [Save]");
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 1, writes .. " writes");
        check(stored[1].type == Constants.MACROTEXT and stored[1].value == "/cast Rejuvenation\n/cast Other",
            "the action is " .. tostring(stored[1].type) .. " / " .. tostring(stored[1].value));
        check(stored[1].icon == Constants.QUESTION_MARK_ICON, "the icon is " .. tostring(stored[1].icon));
        check(stored[1].conditions and stored[1].conditions.combat == true, "the conditions moved");
    end);

    test("[Save] over an unedited conversion still converts", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        Start();
        OpenConvert({ CopyOf(stored[1]) });
        Send({ type = "SaveEditMacro" });
        check(stored[1].type == Constants.MACROTEXT and stored[1].value == "/cast Rejuvenation", "not converted");
    end);

    test("a selection change over a conversion converts nothing", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1), Spell(774, "F2", 2) });
        Start();
        OpenConvert({ CopyOf(stored[1]) });
        Pick({ CopyOf(stored[2]) });
        check(not IsOpen(), "left open");
        check(stored[1].type == Constants.SPELL and stored[2].type == Constants.SPELL, "something was converted");
    end);

    test("a write elsewhere that changes the action closes the window", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        WithInputs(function()
            OpenConvert({ a });
            DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.SPELL, value = 775 } } });
            store:Flush();
            check(not IsOpen(), "left open over an action that is another now");
        end);
        check(stored[1].type == Constants.SPELL and stored[1].value == 775, "the action moved");
    end);

    test("a write to another action leaves the window over the conversion", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1), Spell(775, "F2", 2) });
        Start();
        WithInputs(function()
            OpenConvert({ CopyOf(stored[1]) });
            DebindPrivate.ReplaceActions({ { copy = CopyOf(stored[2]), entry = { type = Constants.SPELL, value = 774 } } });
            store:Flush();
            check(IsOpen() and Node().convert ~= nil, "closed by a write that was not to its action");
        end);
    end);

    test("[Save] over an action another write changed, which nobody told the store of, writes nothing", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        Start();
        local a = CopyOf(stored[1]);
        OpenConvert({ a });
        DebindPrivate.ReplaceActions({ { copy = a, entry = { type = Constants.SPELL, value = 775 } } });
        check(IsOpen(), "closed with nobody telling the store");
        local writes = CountingWrites(function()
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 0, writes .. " writes");
        check(stored[1].type == Constants.SPELL and stored[1].value == 775, "the action is " .. tostring(stored[1].type));
    end);

    test("the name and icon chosen over a conversion are written with it by [Save]", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1) });
        Start();
        OpenConvert({ CopyOf(stored[1]) });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroName", text = "Heal" });
        Send({ type = "EditMacroIcon", icon = 136000 });
        Send({ type = "OkayEditMacroNameIcon" });
        check(stored[1].type == Constants.SPELL, "something was written before [Save]");
        Send({ type = "SaveEditMacro" });
        check(stored[1].type == Constants.MACROTEXT and stored[1].name == "Heal" and stored[1].icon == 136000,
            "name " .. tostring(stored[1].name) .. " icon " .. tostring(stored[1].icon));
    end);

    test("it does not open over an action that cannot be converted, nor over several", function()
        RejuvenationWorld();
        local stored = Load({ { type = Constants.GIVEBACK, key = "F1", seq = 1 }, Spell(774, "F2", 2), Spell(774, "F3", 3),
            Spell(774, "F4", 4) });
        stored[4].conditions = { known = true };
        Start();
        OpenConvert({ CopyOf(stored[1]) });
        check(not IsOpen(), "opened over a tail");
        OpenConvert({ CopyOf(stored[4]) });
        check(not IsOpen(), "opened over a spell the conversion is not offered for");
        OpenConvert({ CopyOf(stored[2]), CopyOf(stored[3]) });
        check(not IsOpen(), "opened over two");
    end);

    ---------------------------------------------------------------------------
    -- The menu rows
    ---------------------------------------------------------------------------

    local ROW = { kind = "row", list = "layerList", destinations = {} };

    local function RowOf(label, copies, context)
        for _, node in ipairs(DebindUI.ActionMenuTree.Build(copies, context or ROW) or {}) do
            if (node.label == label) then
                return node;
            end
        end
    end

    test("the edit row stands over a custom macro, is locked over several, and is absent otherwise", function()
        local stored = Load({ Macro("/cast A", "F1", 1), Macro("/cast B", "F2", 2), Spell(3, "F3", 3) });
        local a, b, c = CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]);
        local one = RowOf(L["EDIT_MACRO"], { a });
        check(one and one.window == "editMacro" and one.blocked == nil, "no row that opens the window over one macro");
        local two = RowOf(L["EDIT_MACRO"], { a, b });
        check(two and two.blocked == L["MENU_BLOCKED_ONLY_ONE"] and two.window == nil, "not locked over two macros");
        local mixed = RowOf(L["EDIT_MACRO"], { a, c });
        check(mixed and mixed.blocked == L["MENU_BLOCKED_ONLY_ONE"], "not locked over a macro and a spell");
        check(RowOf(L["EDIT_MACRO"], { c }) == nil, "a row over a spell");
        check(RowOf(L["EDIT_MACRO"], { a }, { kind = "header", key = "F1", destinations = {} }) == nil, "a row on a heading");
    end);

    test("the convert row stands over a convertible action, is locked over several, and is absent otherwise", function()
        RejuvenationWorld();
        local stored = Load({ Spell(774, "F1", 1), Spell(774, "F2", 2), { type = Constants.GIVEBACK, key = "F3", seq = 3 } });
        local a, b, tail = CopyOf(stored[1]), CopyOf(stored[2]), CopyOf(stored[3]);
        local label = L["CONVERT_TO_MACRO_TEXT"];
        local one = RowOf(label, { a });
        check(one and one.window == "convertMacro" and one.blocked == nil, "no row that converts over one spell");
        local two = RowOf(label, { a, b });
        check(two and two.blocked == L["MENU_BLOCKED_ONLY_ONE"] and two.window == nil, "not locked over two");
        check(RowOf(label, { tail }) == nil, "a row over a tail");
        check(RowOf(label, { a }, { kind = "header", key = "F1", destinations = {} }) == nil, "a row on a heading");
    end);

    return T;
end
