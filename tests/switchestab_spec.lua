-- The window's panels and the Switches panel's model (`DebindUI/Model/Window.lua`, `Model/Switches.lua`) and
-- the two scripts of its frame that send facts (`Frames/Switches.lua`). It is driven the way the frames drive
-- it, by commands to a store; the core is the real one. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;
    local MODES = Constants.SWITCH_MODES;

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

    local ME = "Player-1-SWITCHESTAB";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, conditions)
        return { type = Constants.SPELL, value = value, key = key, seq = 1, conditions = conditions };
    end

    --- A fresh profile with `first` in layer 1.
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

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Start()
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        Send({ type = "SelectPanel", panel = "switches" });
    end

    --- A write the way the core's own functions end one: `ProfileWritten` announces it, and the store
    --- hears it as a signal when it is started on them.
    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    local function Names(built)
        local out = {};
        for i, elementData in ipairs(built.elements) do
            out[i] = elementData.item;
        end
        return table.concat(out, ",");
    end

    local function ListOf()
        return Views.SwitchList.View(store.model);
    end

    local function RowOf(name)
        local list = ListOf();
        return list.Row(list.built.itemData[name]);
    end

    ---------------------------------------------------------------------------
    -- The window's panels
    ---------------------------------------------------------------------------

    test("the window opens on the overview, a panel is picked by its key, and the last one is kept over a close", function()
        Load();
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        check(Views.Window.View(store.model).panel == "overview", "it did not open on the overview");
        Send({ type = "SelectPanel", panel = "switches" });
        check(Views.Window.View(store.model).panel == "switches", "the panel was not picked");
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleWindow" });
        check(Views.Window.View(store.model).panel == "switches", "the window did not open on the panel it was closed on");
        Send({ type = "SelectPanel", panel = "overview" });
        check(Views.Window.View(store.model).panel == "overview", "the way back was not taken");
    end);

    test("a panel that is none of the window's is refused", function()
        Load();
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        store:Dispatch({ type = "SelectPanel", panel = "nothing" });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no panel", 1, true), "it was taken: " .. tostring(err));
    end);

    test("every panel the window lists has the texts its tab and its tooltip say", function()
        local L = DebindPrivate.L;
        check(#DebindUI.Window.PANELS == 3, "the panels are " .. #DebindUI.Window.PANELS);
        for _, panel in ipairs(DebindUI.Window.PANELS) do
            check(rawget(L, panel.title) and rawget(L, panel.desc), panel.key .. " has no text");
        end
    end);

    test("a question kind that names a panel names one the window has, or the settings screen", function()
        local panels = { settings = true };
        for _, panel in ipairs(DebindUI.Window.PANELS) do
            panels[panel.key] = true;
        end
        local named = 0;
        for kind, definition in pairs(DebindUI.StaticPopup.Kinds) do
            if (definition.panel ~= nil) then
                named = named + 1;
                check(panels[definition.panel], kind .. " belongs to " .. tostring(definition.panel) .. ", which is no panel");
            end
        end
        check(named == 11, named .. " kinds name a panel");
    end);

    test("moving to another panel takes down the windows over the picks and the menu asked for", function()
        local stored = Load({ Spell(1, "F1") });
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        Send({ type = "PickActions", actions = { copy } });
        Send({ type = "OpenKeyAssign" });
        Send({ type = "PressRow", list = "layerList", kind = "item", key = copy, modifiers = { button = "RightButton" } });
        check(store.model.state.keyAssign.open and store.model.state.overview.menuRequest ~= nil, "the premise: a window and a menu request");
        Send({ type = "SelectPanel", panel = "switches" });
        check(not store.model.state.keyAssign.open, "the key window stayed");
        check(store.model.state.overview.menuRequest == nil, "the menu request stayed");
    end);

    -- The keys the mode holds are written only by [Done]; a tab pressed by mistake must not drop them.
    test("a tab pressed while the bind mode is on does nothing, and the keys it holds are kept until it ends", function()
        local stored = Load({ Spell(1, "F1") });
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleBindMode" });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        Send({ type = "StageBindKey", action = copy, key = "F5" });
        Send({ type = "SelectPanel", panel = "switches" });
        check(Views.Window.View(store.model).panel == "overview", "the panel moved under the mode");
        check(DebindUI.BindMode.IsOn(store.model) and store.model.state.bindMode.staged[copy] == "F5", "the mode lost its key");
        Send({ type = "CancelBindMode" });
        Send({ type = "SelectPanel", panel = "switches" });
        check(Views.Window.View(store.model).panel == "switches", "the panel did not move once the mode ended");
    end);

    test("the help portrait of the panel names a page that exists", function()
        Load();
        Start();
        Send({ type = "ToggleHelp", name = "switches" });
        check(DebindUI.Help.IsOpen(store.model) and store.model.state.help.topic == "switches", "the page did not open");
    end);

    ---------------------------------------------------------------------------
    -- The list
    ---------------------------------------------------------------------------

    test("the switches something names come first, each half in name order", function()
        Load({ Spell(1, "F1", { ["$c"] = true }), Spell(2, "F2", { ["$a"] = true }) });
        for _, name in ipairs({ "$d", "$c", "$b", "$a" }) do
            DebindPrivate.CreateSwitch(name);
        end
        Start();
        check(Names(ListOf().built) == "$a,$c,$b,$d", "the list reads " .. Names(ListOf().built));
    end);

    test("a profile with no switch says so, and a list with one does not", function()
        Load();
        Start();
        check(ListOf().emptyText == DebindPrivate.L["SWITCHES_EMPTY"], "the empty text: " .. tostring(ListOf().emptyText));
        DebindPrivate.CreateSwitch("$a");
        WithInputs(function()
            DebindPrivate.CreateSwitch("$b");
            store:Flush();
        end);
        check(ListOf().emptyText == nil, "the list says it is empty with two switches");
    end);

    test("a switch made or deleted is in the list the next draw, with no help from the panel", function()
        Load();
        Start();
        WithInputs(function()
            DebindPrivate.CreateSwitch("$a");
            store:Flush();
            check(Names(ListOf().built) == "$a", "a made switch: " .. Names(ListOf().built));
            DebindPrivate.DeleteSwitch("$a");
            store:Flush();
            check(Names(ListOf().built) == "", "a deleted switch: " .. Names(ListOf().built));
        end);
    end);

    test("a switch value moving does not build the list again, and a switch made does", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        local before = store.model.switchList(store.model);
        DebindPrivate.SetSwitchValue("$a", true);
        Send({ type = "SwitchValuesMoved" });
        check(store.model.switchList(store.model) == before, "the list was built again for a value");
        WithInputs(function()
            DebindPrivate.CreateSwitch("$b");
            store:Flush();
        end);
        check(store.model.switchList(store.model) ~= before, "the list was kept for a new switch");
    end);

    test("a row says the answer here and the value, and a value that moved is drawn", function()
        Load();
        for _, name in ipairs({ "$manual", "$expr", "$ignored" }) do
            DebindPrivate.CreateSwitch(name);
        end
        DebindPrivate.SetSwitchAnswer("$manual", nil, MODES.MANUAL);
        DebindPrivate.SetSwitchAnswer("$expr", nil, MODES.EXPR);
        DebindPrivate.SetSwitchAnswer("$ignored", nil, MODES.IGNORE);
        Start();
        check(RowOf("$manual").mode == MODES.MANUAL and RowOf("$manual").on == false, "the manual row");
        check(RowOf("$expr").mode == MODES.EXPR and RowOf("$ignored").mode == MODES.IGNORE, "the other two answers");
        local draws = 0;
        store:Subscribe({}, Views.SwitchList.nodes, function() draws = draws + 1; end);
        store:Flush();
        local first = draws;
        DebindPrivate.SetSwitchValue("$manual", true);
        Send({ type = "SwitchValuesMoved" });
        check(draws == first + 1, "the list was drawn " .. (draws - first) .. " times for a value");
        check(RowOf("$manual").on == true, "the row does not say it is on");
    end);

    ---------------------------------------------------------------------------
    -- Picking
    ---------------------------------------------------------------------------

    test("a pick is marked on its row, lands on the layer that decides the switch, and the right column stops saying it is empty", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        Start();
        check(Views.SwitchDetail.View(store.model).emptyText == DebindPrivate.L["SWITCHES_DETAIL_EMPTY"], "no empty text with nothing picked");
        Send({ type = "PickSwitch", name = "$b" });
        check(RowOf("$b").picked and not RowOf("$a").picked, "the pick is not marked on its row alone");
        check(store.model.state.switches.layer == 1, "the layer is " .. store.model.state.switches.layer);
        check(Views.SwitchDetail.View(store.model).emptyText == nil, "the right column is still empty");
    end);

    test("a pick of a switch with its own row on a layer lands on that layer", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        local classLayer = DebindUI.Core.GetLayerID(0, false);
        DebindPrivate.SetSwitchAnswer("$a", DebindPrivate.GetSwitchLayerKey(classLayer), MODES.MANUAL);
        check(select(4, DebindPrivate.ResolveSwitchAnswer("$a")) ~= nil, "the premise: the class layer decides the switch here");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        check(store.model.state.switches.layer == classLayer, "the layer is " .. store.model.state.switches.layer .. ", not " .. classLayer);
    end);

    test("a pick of a switch that is gone does nothing, and a pick that was deleted is no pick", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        Send({ type = "PickSwitch", name = "$nothere" });
        check(DebindUI.Switches.Picked(store.model) == nil, "a missing switch was picked");
        Send({ type = "PickSwitch", name = "$a" });
        check(DebindUI.Switches.Picked(store.model) == "$a", "the pick");
        WithInputs(function()
            DebindPrivate.DeleteSwitch("$a");
            store:Flush();
        end);
        check(DebindUI.Switches.Picked(store.model) == nil, "a deleted switch is still picked");
        check(Views.SwitchDetail.View(store.model).emptyText ~= nil, "the right column does not say it is empty");
    end);

    test("a pick that is not a name is a defect", function()
        Load();
        Start();
        store:Dispatch({ type = "PickSwitch", name = 5 });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no name", 1, true), "it was taken: " .. tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- Turning a switch by hand
    ---------------------------------------------------------------------------

    test("ToggleSwitch flips the switch against the value the row draws, through the core", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        check(RowOf("$a").on == false, "the premise: the switch starts off");
        Send({ type = "ToggleSwitch", name = "$a" });
        check(DebindPrivate.GetSwitchValue("$a") == true, "the value did not move");
        check(DebindPrivate.SwitchesUpdaterFrame:GetAttribute("$a") == true, "the attribute frame was not told");
        Send({ type = "ToggleSwitch", name = "$a" });
        check(DebindPrivate.GetSwitchValue("$a") == false, "the second press did not turn it off");
    end);

    test("ToggleSwitch is dropped while a fight is on, and goes through again after it", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        Send({ type = "CombatChanged", inCombat = true });
        Send({ type = "ToggleSwitch", name = "$a" });
        check(DebindPrivate.GetSwitchValue("$a") == false, "a press in a fight turned the switch");
        Send({ type = "CombatChanged", inCombat = false });
        Send({ type = "ToggleSwitch", name = "$a" });
        check(DebindPrivate.GetSwitchValue("$a") == true, "a press after the fight did nothing");
    end);

    test("a row says locked by the same state that drops the press", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        check(RowOf("$a").locked == false, "locked with no fight");
        Send({ type = "CombatChanged", inCombat = true });
        check(RowOf("$a").locked == true, "the row is not locked in a fight");
        Send({ type = "CombatChanged", inCombat = false });
        check(RowOf("$a").locked == false, "the row stays locked after the fight");
    end);

    test("ToggleSwitch of a switch that is gone does nothing, and one that names no switch is a defect", function()
        Load();
        Start();
        Send({ type = "ToggleSwitch", name = "$nothere" });
        store:Dispatch({ type = "ToggleSwitch", name = 5 });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no name", 1, true), "it was taken: " .. tostring(err));
    end);

    test("CombatChanged takes a yes or a no and nothing else", function()
        Load();
        Start();
        store:Dispatch({ type = "CombatChanged", inCombat = nil });
        local ok, err = pcall(store.Flush, store);
        check(not ok and tostring(err):find("which is no answer", 1, true), "it was taken: " .. tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- Making, renaming, deleting and merging
    ---------------------------------------------------------------------------

    local StaticPopup = DebindUI.StaticPopup;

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

    --- Answers the question standing, as its popup would: the click of a button, or the box's OK.
    local function Answer(answer, typed)
        store:Dispatch({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = answer, typed = typed });
        store:Flush();
    end

    local function Picked()
        return store.model.state.switches.selected;
    end

    --- Picks `into` off the merge list for `name` and answers yes.
    local function Merge(name, into)
        Send({ type = "AskMergeSwitch", name = name, into = into });
        Answer(StaticPopup.ACCEPT);
    end

    local function Exists(name)
        return DebindPrivate.ResolveSwitchDefinition(name) ~= nil;
    end

    --- The names the profile has, in the order the core lists them.
    local function AllNames()
        return table.concat(DebindPrivate.GetSwitchNames(), ",");
    end

    --- Three switches in the order $a, $c, $b on screen: $a and $c are named by an action, $b is not.
    local function ThreeInTwoHalves()
        local stored = Load({ Spell(1, "F1", { ["$a"] = true }), Spell(2, "F2", { ["$c"] = true }) });
        for _, name in ipairs({ "$a", "$b", "$c" }) do
            DebindPrivate.CreateSwitch(name);
        end
        Start();
        check(Names(ListOf().built) == "$a,$c,$b", "the premise: the list reads " .. Names(ListOf().built));
        return stored;
    end

    test("the [+] asks for a name, and the switch made is picked on the layer that decides it, with no action written to", function()
        local stored = Load({ Spell(1, "F1") });
        DebindPrivate.CreateSwitch("$old");
        Start();
        Send({ type = "PickSwitch", name = "$old" });
        WithInputs(function()
            Send({ type = "AskNewSwitch" });
            check(store.model.state.staticPopup.kind == "newSwitch", "the question: " .. tostring(store.model.state.staticPopup.kind));
            Answer(StaticPopup.ACCEPT, "  Burst ");
            store:Flush();
        end);
        check(Exists("$burst") and not Exists("$Burst"), "the switch is not filed under the name the core folds to");
        check(Picked() == "$burst", "the pick is " .. tostring(Picked()));
        check(store.model.state.switches.layer == DebindUI.Switches.WinningLayerID("$burst"), "the layer is not the one deciding it");
        check(stored[1].conditions == nil and store.model.state.staticPopup.kind == nil, "an action was written to, or the question stands");
    end);

    -- The switch just made is the one the reader sets up next; a pick of a row in the list leaves the face as it is.
    test("a switch made opens the right column on its settings, from the other face too, and a pick from the list keeps the face", function()
        Load();
        DebindPrivate.CreateSwitch("$old");
        Start();
        Send({ type = "PickSwitch", name = "$old" });
        Send({ type = "PickDetailTab", tab = "usage" });
        WithInputs(function()
            Send({ type = "AskNewSwitch" });
            Answer(StaticPopup.ACCEPT, "burst");
            store:Flush();
        end);
        check(Picked() == "$burst", "the pick is " .. tostring(Picked()));
        check(store.model.state.switches.detailTab == "settings", "the face is " .. store.model.state.switches.detailTab);
        Send({ type = "PickDetailTab", tab = "usage" });
        Send({ type = "PickSwitch", name = "$old" });
        check(store.model.state.switches.detailTab == "usage", "a pick from the list changed the face");
    end);

    test("a name the core refuses is told with the core's own words, makes nothing and moves no pick", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$taken");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        local L = DebindPrivate.L;
        for _, case in ipairs({ { "two words", "SWITCH_NAME_ERROR_INVALID" }, { "taken", "SWITCH_NAME_ERROR_TAKEN" } }) do
            Send({ type = "AskNewSwitch" });
            local said = Said(function()
                Answer(StaticPopup.ACCEPT, case[1]);
            end);
            check(#said == 1 and said[1]:find(L[case[2]], 1, true), case[2] .. ": said " .. table.concat(said, " | "));
        end
        check(AllNames() == "$a,$taken", "a switch was made: " .. AllNames());
        check(Picked() == "$a", "the pick moved to " .. tostring(Picked()));
    end);

    -- 32: the pick used to follow the list rebuilt after the write, and the layer to the neighbour it landed on.
    -- The layer read is none of the ones a rename could put it back to: the node's default (the root), the one
    -- that decides the renamed switch, and the one that decides its neighbour.
    test("a rename moves the pick to the new name in the same handler and keeps the layer", function()
        Load();
        local Switches = DebindUI.Switches;
        local root, classLayer, characterLayer = 1, DebindUI.Core.GetLayerID(0, false), DebindUI.Core.GetLayerID(0, true);
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        for _, layerID in ipairs({ classLayer, characterLayer }) do
            DebindPrivate.SetSwitchAnswer("$a", DebindPrivate.GetSwitchLayerKey(layerID), MODES.MANUAL);
        end
        Start();
        check(Switches.WinningLayerID("$a") == characterLayer and Switches.WinningLayerID("$b") == root,
            "the premise: the character layer decides $a and the root $b");
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = classLayer });
        check(store.model.state.switches.layer == classLayer, "the premise: the class layer is read");
        Send({ type = "AskRenameSwitch", name = "$a" });
        Answer(StaticPopup.ACCEPT, "Burst");
        check(Exists("$burst") and not Exists("$a"), "the switch did not move");
        check(Picked() == "$burst", "the pick is " .. tostring(Picked()));
        check(store.model.state.switches.layer == classLayer, "the layer is " .. store.model.state.switches.layer);
    end);

    -- 52: a switch nothing names stands in the list's second half, and the highlight stayed on its neighbour.
    test("after the rename of a switch nothing names, the highlight stands on the row of the new name", function()
        Load();
        for _, name in ipairs({ "$a", "$b", "$c" }) do
            DebindPrivate.CreateSwitch(name);
        end
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        WithInputs(function()
            Send({ type = "AskRenameSwitch", name = "$a" });
            Answer(StaticPopup.ACCEPT, "zz");
            store:Flush();
        end);
        check(Names(ListOf().built) == "$b,$c,$zz", "the list reads " .. Names(ListOf().built));
        check(RowOf("$zz").picked and not RowOf("$b").picked and not RowOf("$c").picked, "the highlight is not on the renamed row alone");
    end);

    -- 66: the question used to be answered over whatever was picked by then.
    test("a rename question answers for the switch it was asked about, and leaves the pick that was made after", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskRenameSwitch", name = "$a" });
        Send({ type = "PickSwitch", name = "$b" });
        Answer(StaticPopup.ACCEPT, "c");
        check(AllNames() == "$b,$c", "the switches are " .. AllNames());
        check(Picked() == "$b", "the pick is " .. tostring(Picked()));
    end);

    test("a rename onto a name actions already use asks first: no keeps the name, yes renames", function()
        Load({ Spell(1, "F1", { ["$theirs"] = true }), Spell(2, "F2", { ["$theirs"] = true }) });
        DebindPrivate.CreateSwitch("$mine");
        Start();
        Send({ type = "PickSwitch", name = "$mine" });
        local function Ask()
            Send({ type = "AskRenameSwitch", name = "$mine" });
            Answer(StaticPopup.ACCEPT, " Theirs ");
        end
        Ask();
        local node = store.model.state.staticPopup;
        check(Exists("$mine") and not Exists("$theirs"), "renamed before the answer");
        check(node.kind == "renameSwitchUsed" and node.switch.to == "$theirs" and node.switch.count == 2,
            "the question: " .. tostring(node.kind));
        Send({ type = "ClosePopup", id = node.id });
        check(AllNames() == "$mine", "no renamed it: " .. AllNames());
        Ask();
        Answer(StaticPopup.ACCEPT);
        check(AllNames() == "$theirs" and Picked() == "$theirs", "after yes: " .. AllNames() .. ", " .. tostring(Picked()));
    end);

    test("a rename that would leave another switch's macro conditional marked asks first, though no action uses the name", function()
        Load();
        DebindPrivate.CreateSwitch("$mine");
        DebindPrivate.CreateSwitch("$c");
        DebindPrivate.SetSwitchAnswer("$c", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$c", nil, "[$mine,no$theirs]");
        Start();
        Send({ type = "AskRenameSwitch", name = "$mine" });
        Answer(StaticPopup.ACCEPT, "Theirs");
        local node = store.model.state.staticPopup;
        check(node.kind == "renameSwitchUsed" and Exists("$mine"), "renamed without asking");
        local asked = node.switch;
        check(asked.to == "$theirs" and asked.count == 0 and asked.opposites == 0
            and table.concat(asked.oppositeSwitches, ",") == "$c", "what the question carries");
        Answer(StaticPopup.ACCEPT);
        check(AllNames() == "$c,$theirs", "after yes: " .. AllNames());
        -- A name something uses beside nothing opposite, or that the core refuses, asks nothing of this.
        Send({ type = "AskRenameSwitch", name = "$theirs" });
        Answer(StaticPopup.ACCEPT, "other");
        check(store.model.state.staticPopup.kind == nil and AllNames() == "$c,$other", "a rename with nothing to say asked");
    end);

    test("a pick in the merge list asks before it merges, and a target the core would refuse asks nothing", function()
        Load();
        for _, name in ipairs({ "$a", "$b", "$c" }) do
            DebindPrivate.CreateSwitch(name);
        end
        DebindPrivate.SetSwitchAnswer("$c", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$c", nil, "[$a]");
        Start();
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Answer("merge");
        local request = store.model.state.switches.mergeRequest;
        check(request.uses["$c"] and not request.uses["$b"], "which targets use $a");
        Send({ type = "AskMergeSwitch", name = "$a", into = "$c" });
        check(store.model.state.staticPopup.kind == nil, "a target that uses the switch was asked about");
        check(store.model.state.switches.mergeRequest == nil, "the request was not spent");
        Send({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        local node = store.model.state.staticPopup;
        check(node.kind == "mergeSwitch" and Exists("$a"), "merged without asking: " .. tostring(node.kind));
        Send({ type = "ClosePopup", id = node.id });
        check(Exists("$a"), "cancel merged it");
        Send({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        Answer(StaticPopup.ACCEPT);
        check(AllNames() == "$b,$c", "after yes: " .. AllNames());
    end);

    test("the merge menu greys a target whose macro conditional uses the switch, and says why", function()
        local shim = require("wow_shim");
        local asked = {};
        DebindUISwitchesPanelMixin.OpenMergeMenu({ Detail = {}, store = { Dispatch = function(_, command)
            asked[#asked + 1] = command.type .. " " .. command.name .. " " .. command.into;
        end } }, { name = "$a", others = { "$b", "$c" }, uses = { ["$c"] = true } });
        local menu = shim.world.menus[#shim.world.menus];
        local b, c;
        for _, row in ipairs(menu:Rows()) do
            if (row.text == "$b") then
                b = row;
            elseif (row.text == "$c") then
                c = row;
            end
        end
        check(b:IsEnabled() and not c:IsEnabled(), "which rows can be picked");
        menu:Hover(c);
        local last = GameTooltip.lines[#GameTooltip.lines];
        check(last and last.text == format(DebindPrivate.L["SWITCH_MERGE_USES_THIS"], "$a"),
            "the reason: " .. tostring(last and last.text));
        menu:Pick(c);
        menu:Pick(b);
        check(table.concat(asked, "; ") == "AskMergeSwitch $a $b", "sent: " .. table.concat(asked, "; "));
    end);

    --- A snapshot of the account as it stands, in an emptied store.
    local function Snapshot()
        check(DebindPrivate.LoadStore(), "the store did not load");
        return DebindPrivate.Store.CreateAccountEntry();
    end

    test("finding a switch lands on the newest snapshot that holds it, on its Switches tab", function()
        _G.DebindStorageVars = nil;
        Load();
        DebindPrivate.CreateSwitch("$burst");
        local older = Snapshot();
        local newer = Snapshot();
        DebindPrivate.DeleteSwitch("$burst");
        local without = Snapshot();
        Start();
        Send({ type = "SelectPanel", panel = "overview" });
        Send({ type = "FindSwitchInStorage", name = "$burst" });
        local node = store.model.state.storage;
        check(store.model.state.window.panel == "storage", "the panel is " .. store.model.state.window.panel);
        check(node.selected == newer.id and node.previewTab == "switches",
            "picked " .. tostring(node.selected) .. " (" .. older.id .. "," .. newer.id .. "," .. without.id .. ") on " .. node.previewTab);
        check(node.reveal and node.reveal.key == newer.id, "the row was not asked into sight");
    end);

    test("finding a switch no snapshot holds says so in chat and leaves the window where it is", function()
        _G.DebindStorageVars = nil;
        Load();
        Snapshot();
        Start();
        Send({ type = "SelectPanel", panel = "overview" });
        local said = Said(function()
            Send({ type = "FindSwitchInStorage", name = "$gone" });
        end);
        check(#said == 1 and said[1]:find(format(DebindPrivate.L["SWITCH_NOT_IN_STORAGE"], "$gone"), 1, true),
            "said " .. table.concat(said, " | "));
        check(store.model.state.window.panel == "overview" and store.model.state.storage.selected == nil, "the window moved");
        said = Said(function()
            Send({ type = "FindSwitchInStorage", name = "$|cffff0000x|r" });
        end);
        check(#said == 1 and said[1]:find(format(DebindPrivate.L["SWITCH_NOT_IN_STORAGE"], "$||cffff0000x||r"), 1, true),
            "a name with markup in it is said as " .. table.concat(said, " | "));
    end);

    test("a rename the core refuses is told, writes nothing, and the pick stays", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskRenameSwitch", name = "$a" });
        local said = Said(function()
            Answer(StaticPopup.ACCEPT, "b");
        end);
        check(#said == 1 and said[1]:find(DebindPrivate.L["SWITCH_NAME_ERROR_TAKEN"], 1, true), "said " .. table.concat(said, " | "));
        check(AllNames() == "$a,$b" and Picked() == "$a", "something moved: " .. AllNames() .. ", " .. tostring(Picked()));
    end);

    -- Asked first, a yes was answered with the refusal.
    test("a rename the core would refuse is told and not asked about, though actions use the name", function()
        local L = DebindPrivate.L;
        Load({ Spell(1, "F1", { ["$a"] = true, ["$b"] = false }), Spell(2, "F2", { ["$a"] = true, ["$calls"] = false }) });
        for _, name in ipairs({ "$a", "$b" }) do
            DebindPrivate.CreateSwitch(name);
        end
        DebindPrivate.SetSwitchExpression("$a", nil, "[$calls]");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        for typed, want in pairs({
            b = L["SWITCH_NAME_ERROR_TAKEN"],
            calls = format(L["SWITCH_RENAME_ERROR_CALLS_NAME"], "$a", "$calls"),
            ["not one"] = L["SWITCH_NAME_ERROR_INVALID"],
            [string.rep("n", 32)] = format(L["SWITCH_NAME_ERROR_TOO_LONG"], 31),
        }) do
            Send({ type = "AskRenameSwitch", name = "$a" });
            local said = Said(function()
                Answer(StaticPopup.ACCEPT, typed);
            end);
            check(store.model.state.staticPopup.kind == nil, typed .. ": asked " .. tostring(store.model.state.staticPopup.kind));
            check(#said == 1 and said[1]:find(want, 1, true), typed .. ": said " .. table.concat(said, " | "));
        end
        check(AllNames() == "$a,$b" and Picked() == "$a", "something moved: " .. AllNames() .. ", " .. tostring(Picked()));
    end);

    test("a new switch under a name too long is told with the limit", function()
        Load();
        Start();
        Send({ type = "AskNewSwitch" });
        local said = Said(function()
            Answer(StaticPopup.ACCEPT, string.rep("n", 32));
        end);
        check(#said == 1 and said[1]:find(format(DebindPrivate.L["SWITCH_NAME_ERROR_TOO_LONG"], 31), 1, true), "said " .. table.concat(said, " | "));
        check(AllNames() == "", "made " .. AllNames());
    end);

    -- Greyed or refused, it was over a text the reader cannot see.
    test("a merge into a switch that only keeps an expression calling the other is offered, asked and done", function()
        Load();
        for _, name in ipairs({ "$a", "$b" }) do
            DebindPrivate.CreateSwitch(name);
        end
        DebindPrivate.SetSwitchExpression("$b", nil, "[$a]" .. string.rep("x", 200));
        DebindPrivate.SetSwitchAnswer("$b", nil, MODES.MANUAL);
        Start();
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Answer("merge");
        check(not store.model.state.switches.mergeRequest.uses["$b"], "$b is greyed");
        Send({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        check(store.model.state.staticPopup.kind == "mergeSwitch", "nothing was asked");
        Answer(StaticPopup.ACCEPT);
        check(AllNames() == "$b", "after yes: " .. AllNames());
    end);

    -- 54: the next name in name order was picked, which is another row than the one that came up in its place.
    test("deleting the picked switch picks the row that comes up in its place on screen, the two halves as one run", function()
        ThreeInTwoHalves();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Answer("delete");
        check(not Exists("$a"), "the switch is still there");
        check(Picked() == "$c", "the pick is " .. tostring(Picked()) .. ", not $c");
        check(store.model.state.switches.layer == DebindUI.Switches.WinningLayerID("$c"), "the layer is not the new pick's");
    end);

    test("deleting the last row picks the one before it, and the only one picks nothing", function()
        ThreeInTwoHalves();
        WithInputs(function()
            Send({ type = "PickSwitch", name = "$b" });
            Send({ type = "AskDeleteSwitch", name = "$b" });
            Answer("delete");
            check(Picked() == "$c", "the pick is " .. tostring(Picked()));
            for _, name in ipairs({ "$a", "$c" }) do
                Send({ type = "PickSwitch", name = name });
                Send({ type = "AskDeleteSwitch", name = name });
                Answer("delete");
            end
            check(AllNames() == "" and Picked() == nil, "the pick is " .. tostring(Picked()));
        end);
    end);

    test("merging the picked switch into another picks the one it was merged into, on the layer that decides it", function()
        ThreeInTwoHalves();
        Send({ type = "PickSwitch", name = "$a" });
        Merge("$a", "$b");
        check(not Exists("$a") and Exists("$b"), "the merge did not happen");
        check(Picked() == "$b", "the pick is " .. tostring(Picked()) .. ", not $b");
        check(store.model.state.switches.layer == DebindUI.Switches.WinningLayerID("$b"), "the layer is not the new pick's");
    end);

    -- 67's shape, for the questions this slice asks: what is written is the question's switch, and what is
    -- picked by then is the reader's.
    test("a delete or a merge answered over another pick leaves that pick and its layer alone", function()
        ThreeInTwoHalves();
        local classLayer = DebindUI.Core.GetLayerID(0, false);
        DebindPrivate.SetSwitchAnswer("$b", DebindPrivate.GetSwitchLayerKey(classLayer), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Send({ type = "PickSwitch", name = "$b" });
        check(store.model.state.switches.layer == classLayer, "the premise: $b is on the class layer");
        Answer("delete");
        check(not Exists("$a") and Picked() == "$b" and store.model.state.switches.layer == classLayer,
            "the pick or its layer moved: " .. tostring(Picked()) .. ", " .. store.model.state.switches.layer);
    end);

    test("a merge of a switch that is not the pick leaves the pick and its layer alone", function()
        ThreeInTwoHalves();
        local classLayer = DebindUI.Core.GetLayerID(0, false);
        DebindPrivate.SetSwitchAnswer("$b", DebindPrivate.GetSwitchLayerKey(classLayer), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$b" });
        Merge("$a", "$c");
        check(not Exists("$a") and Picked() == "$b" and store.model.state.switches.layer == classLayer,
            "the pick or its layer moved: " .. tostring(Picked()) .. ", " .. store.model.state.switches.layer);
    end);

    test("the delete sentence's numbers are read when it is asked and kept, and the other switches are listed", function()
        Load({ Spell(1, "F1", { ["$a"] = true }), Spell(2, "F2", { ["$a"] = true }), Spell(3, "F3", { ["$a"] = true, ["$b"] = true }) });
        for _, name in ipairs({ "$a", "$b", "$c" }) do
            DebindPrivate.CreateSwitch(name);
        end
        DebindPrivate.SetSwitchAnswer("$a", DebindPrivate.GetSwitchLayerKey(DebindUI.Core.GetLayerID(0, false)), MODES.MANUAL);
        Start();
        Send({ type = "AskDeleteSwitch", name = "$a" });
        local asked = store.model.state.staticPopup;
        check(asked.kind == "deleteSwitch" and asked.copies == nil and asked.targets == nil, "the question is over actions");
        local switch = asked.switch;
        check(switch.name == "$a" and switch.references == 3 and switch.pendingHere == 0 and switch.pendingElsewhere == 0
            and switch.overrides == 1, "the counts: " .. switch.references .. ", " .. switch.overrides);
        check(table.concat(switch.others, ",") == "$b,$c", "the others: " .. table.concat(switch.others, ","));
        DebindPrivate.SetSwitchAnswer("$a", nil, MODES.EXPR);
        DebindPrivate.RemoveSwitchOverride("$a", DebindPrivate.GetSwitchLayerKey(DebindUI.Core.GetLayerID(0, false)));
        DebindPrivate.CreateSwitch("$d");
        check(store.model.state.staticPopup.switch.overrides == 1 and #store.model.state.staticPopup.switch.others == 2,
            "the sentence's numbers moved under the reader");
    end);

    test("the second answer closes the question and asks for the list of the others, and picking one merges", function()
        ThreeInTwoHalves();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Answer("merge");
        local switches = store.model.state.switches;
        check(store.model.state.staticPopup.kind == nil, "the question stands");
        check(Exists("$a"), "asking for the list deleted the switch");
        check(switches.mergeRequest ~= nil and switches.mergeRequest.name == "$a"
            and table.concat(switches.mergeRequest.others, ",") == "$b,$c", "the request is not for the others");
        check(Views.SwitchDetail.View(store.model).mergeRequest == switches.mergeRequest, "the right column is not given the request");
        Merge("$a", "$b");
        check(not Exists("$a") and switches.mergeRequest == nil and Picked() == "$b", "the merge, the request or the pick");
    end);

    test("the list of the others is withdrawn with the window, with a move to another panel, and with its switch", function()
        local function Ask()
            ThreeInTwoHalves();
            Send({ type = "AskDeleteSwitch", name = "$a" });
            Answer("merge");
            check(store.model.state.switches.mergeRequest ~= nil, "the premise: a request stands");
        end
        Ask();
        Send({ type = "ToggleWindow" });
        check(store.model.state.switches.mergeRequest == nil, "the request outlived the window");
        Ask();
        Send({ type = "SelectPanel", panel = "overview" });
        check(store.model.state.switches.mergeRequest == nil, "the request outlived the panel");
        Ask();
        WithInputs(function()
            DebindPrivate.DeleteSwitch("$a");
            store:Flush();
        end);
        check(store.model.state.switches.mergeRequest == nil, "the request outlived its switch");
    end);

    test("an answer to a question about a switch that went does nothing and says nothing", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        Start();
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "AskDeleteSwitch", name = "$a" });
        DebindPrivate.DeleteSwitch("$a");
        local said = Said(function()
            Answer("delete");
            Send({ type = "AskMergeSwitch", name = "$a", into = "$b" });
        end);
        check(#said == 0 and AllNames() == "$b" and store.model.state.switches.selected == "$a",
            "said " .. table.concat(said, " | ") .. "; " .. AllNames() .. "; the pick is " .. tostring(store.model.state.switches.selected));
        DebindPrivate.CreateSwitch("$c");
        Send({ type = "AskMergeSwitch", name = "$b", into = "$c" });
        DebindPrivate.DeleteSwitch("$c");
        said = Said(function()
            Answer(StaticPopup.ACCEPT);
            Send({ type = "AskMergeSwitch", name = "$b", into = "$c" });
        end);
        check(#said == 0 and AllNames() == "$b", "a merge into a switch that went said or wrote: " .. AllNames());
    end);

    test("a rename of a switch that went is told as gone and makes nothing", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        Send({ type = "AskRenameSwitch", name = "$a" });
        DebindPrivate.DeleteSwitch("$a");
        local said = Said(function()
            Answer(StaticPopup.ACCEPT, "x");
        end);
        check(#said == 1 and said[1]:find(DebindPrivate.L["SWITCH_RENAME_ERROR_GONE"], 1, true), "said " .. table.concat(said, " | "));
        check(AllNames() == "", "a switch was made: " .. AllNames());
    end);

    test("a question about a switch that is gone is not asked, and one that names no switch is a defect", function()
        Load();
        Start();
        Send({ type = "AskRenameSwitch", name = "$nothere" });
        Send({ type = "AskDeleteSwitch", name = "$nothere" });
        check(store.model.state.staticPopup.kind == nil, "a question was asked");
        for _, command in ipairs({ { type = "AskRenameSwitch" }, { type = "AskDeleteSwitch", name = 5 }, { type = "AskMergeSwitch", name = "$a" } }) do
            store = DebindUI.NewStore();
            store:Dispatch(command);
            local ok, err = pcall(store.Flush, store);
            check(not ok and tostring(err):find("which is no name", 1, true), command.type .. " was taken: " .. tostring(err));
        end
        store = DebindUI.NewStore();
        local ok, err = pcall(function()
            DebindUI.StaticPopup.Ask(store.model, "deleteSwitch", {});
        end);
        check(not ok and tostring(err):find("names no switch", 1, true), "a switch question with no switch was asked: " .. tostring(err));
    end);

    test("the questions of the Switches panel are withdrawn when the window moves to the overview, and another's stays", function()
        local stored = Load({ Spell(1, "F1") });
        DebindPrivate.CreateSwitch("$a");
        Start();
        Send({ type = "AskDeleteSwitch", name = "$a" });
        Send({ type = "SelectPanel", panel = "overview" });
        check(store.model.state.staticPopup.kind == nil, "a switch question stands over the overview");
        Send({ type = "SelectPanel", panel = "switches" });
        local copy = DebindPrivate.CopyOfAction(stored[1]);
        Send({ type = "AskPopup", kind = "delete", copies = { copy }, targets = { copy } });
        Send({ type = "SelectPanel", panel = "overview" });
        check(store.model.state.staticPopup.kind == "delete", "a question over actions was withdrawn");
    end);

    ---------------------------------------------------------------------------
    -- What the panel's frame sends
    ---------------------------------------------------------------------------

    local Panel = _G.DebindUISwitchesPanelMixin;

    test("the value counter is compared once a frame, and a fact is sent once for each move", function()
        Load();
        DebindPrivate.CreateSwitch("$a");
        Start();
        local panel = { store = store, seenSerial = DebindUI.Core.SwitchValueSerial() };
        local function Moves()
            store:Flush();
            return store.model.state.inputs.switchValues;
        end
        local base = Moves();
        Panel.OnUpdate(panel);
        Panel.OnUpdate(panel);
        check(Moves() == base, "a fact was sent with no move");
        DebindPrivate.SetSwitchValue("$a", true);
        Panel.OnUpdate(panel);
        Panel.OnUpdate(panel);
        check(Moves() == base + 1, "a move was told " .. (Moves() - base) .. " times");
        DebindPrivate.SetSwitchValue("$a", false);
        Panel.OnUpdate(panel);
        check(Moves() == base + 2, "the second move was missed");
    end);

    return T;
end
