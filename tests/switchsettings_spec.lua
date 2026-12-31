-- The settings of the picked switch in the Switches panel's right column: what the model reads and writes
-- (`DebindUI/Model/Switches.lua`, the question of `Model/StaticPopup.lua`) and what the frame
-- (`DebindUI/Frames/Switches.lua`, `DebindUISwitchSettingsMixin`) sends and does with its box and menus. The
-- model is driven by commands to a store with the real core under it; the frame is the mixin on the stand-ins
-- of `switchsettings_frame.lua`. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local shim = require("wow_shim");
    local SettingsFrames = dofile(ctx.root .. "/switchsettings_frame.lua")(shim);
    local Views = DebindUI.Views;
    local Switches = DebindUI.Switches;
    local MODES = Constants.SWITCH_MODES;
    local L = DebindPrivate.L;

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

    local ME = "Player-1-SWITCHSETTINGS";
    _G.UnitGUID = function() return ME; end

    local function Load()
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- A window on the Switches panel over the profile as it stands, with `names` made as switches.
    local function Start(names)
        Load();
        for _, name in ipairs(names or {}) do
            DebindPrivate.CreateSwitch(name);
        end
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        Send({ type = "SelectPanel", panel = "switches" });
    end

    --- The store hears the core's writes as signals while `fn` runs, as the window does when it is open.
    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    local function ClassLayer() return DebindUI.Core.GetLayerID(0, false); end
    local function CharacterLayer() return DebindUI.Core.GetLayerID(0, true); end
    local function KeyOf(layerID) return DebindPrivate.GetSwitchLayerKey(layerID); end
    local function Node() return store.model.state.switches; end
    local function Settings() return Views.SwitchDetail.View(store.model).settings; end

    --- A row at `layerID` that says `mode`, made the way the core's own write makes one.
    local function RowAt(name, layerID, mode, resetValue)
        check(DebindPrivate.SetSwitchAnswer(name, KeyOf(layerID), mode, resetValue), "the row was not written");
    end

    local function IdsOf(places)
        local ids = {};
        for i, place in ipairs(places) do
            ids[i] = place.layerID;
        end
        return table.concat(ids, ",");
    end

    ---------------------------------------------------------------------------
    -- What the settings show
    ---------------------------------------------------------------------------

    test("the layers with a row stand root first, then in the order of the tabs, the one that decides here is marked, and the others are apart", function()
        Start({ "$a" });
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local view = Settings();
        local expected = { 1 };
        for _, place in ipairs(Switches.OverridableLayers()) do
            if (place.layerID == ClassLayer() or place.layerID == CharacterLayer()) then
                expected[#expected + 1] = place.layerID;
            end
        end
        check(IdsOf(view.layers) == table.concat(expected, ","), "the layers: " .. IdsOf(view.layers) .. ", not " .. table.concat(expected, ","));
        check(view.layers[1].root == true and not view.layers[2].root, "only the root says so");
        local winner = Switches.WinningLayerID("$a");
        check(winner == CharacterLayer(), "the premise: the character's layer decides");
        for _, place in ipairs(view.layers) do
            check((place.winner == true) == (place.layerID == winner), "layer " .. place.layerID .. " winner " .. tostring(place.winner));
        end
        check(#view.layers + #view.unset == 1 + #Switches.OverridableLayers(), "the two lists do not make up the layers");
        for _, place in ipairs(view.unset) do
            check(place.layerID ~= ClassLayer() and place.layerID ~= CharacterLayer() and place.tab and place.side, "a layer with a row among those without");
        end
    end);

    test("a draw of the settings walks the layers once: each layer's key is asked of the core once, and once more by the core's own answer", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local asked, real = 0, DebindPrivate.GetSwitchLayerKey;
        DebindPrivate.GetSwitchLayerKey = function(...)
            asked = asked + 1;
            return real(...);
        end;
        local ok, err = pcall(Settings);
        DebindPrivate.GetSwitchLayerKey = real;
        check(ok, tostring(err));
        -- ResolveSwitchAnswer names the layer that decides, which is the one key it asks for.
        check(asked == #Switches.OverridableLayers() + 1, "the keys were asked " .. asked .. " times for " .. #Switches.OverridableLayers() .. " layers");
    end);

    test("the layer read is the pick's while its row stands and the one that decides here once it has gone, the pick itself kept", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        check(Settings().layer == ClassLayer(), "the layer picked is not read");
        DebindPrivate.RemoveSwitchOverride("$a", KeyOf(ClassLayer()));
        check(Settings().layer == CharacterLayer(), "a layer with no row is read: " .. Settings().layer);
        check(Node().layer == ClassLayer(), "the pick was shortened");
    end);

    test("what a row says is read at the layer: its mode, its starting value and its words, and a starting value is shown whatever the mode", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.EXPR, false);
        DebindPrivate.SetSwitchExpression("$a", KeyOf(ClassLayer()), "[combat]");
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        local view = Settings();
        check(view.mode == MODES.EXPR and view.start == "off" and view.expr == "[combat]", "the row: " .. tostring(view.mode) .. ", " .. view.start .. ", " .. view.expr);
        check(view.exprEnabled and not view.startEnabled, "the controls are lit for the other mode");
        Send({ type = "PickSwitchLayer", name = "$a", layer = 1 });
        view = Settings();
        check(view.mode == MODES.MANUAL and view.start == "remember" and view.expr == "" and view.startEnabled and not view.exprEnabled,
            "the root: " .. tostring(view.mode) .. ", " .. view.start);
    end);

    test("the words are drawn in the issue colour when the expression names a switch nothing defines, normal in the mode that reads them, and grey otherwise", function()
        Start({ "$a", "$b" });
        RowAt("$a", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$a", nil, "[$b]");
        Send({ type = "PickSwitch", name = "$a" });
        check(Settings().exprColor == "normal", "a defined switch: " .. Settings().exprColor);
        DebindPrivate.SetSwitchExpression("$a", nil, "[$typo]");
        check(Settings().exprColor == "issue", "an undefined switch: " .. Settings().exprColor);
        DebindPrivate.SetSwitchExpression("$a", nil, "[$a]");
        check(Settings().exprColor == "normal", "its own name is not undefined: " .. Settings().exprColor);
        DebindPrivate.SetSwitchExpression("$a", nil, "[$typo]");
        RowAt("$a", nil, MODES.IGNORE);
        check(Settings().exprColor == "disabled", "an expression no longer read: " .. Settings().exprColor);
    end);

    ---------------------------------------------------------------------------
    -- Reading and writing at a layer
    ---------------------------------------------------------------------------

    test("picking a layer reads it and writes nothing, and only a layer with a row on the switch picked", function()
        Start({ "$a", "$b" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local overrides = DebindPrivate.CountSwitchOverrides("$a");
        local before = store.model.state.inputs.profile;
        WithInputs(function()
            Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
            check(Node().layer == ClassLayer(), "the layer was not read");
            Send({ type = "PickSwitchLayer", name = "$a", layer = CharacterLayer() });
            check(Node().layer == ClassLayer(), "a layer with no row was read");
            Send({ type = "PickSwitchLayer", name = "$b", layer = 1 });
            check(Node().layer == ClassLayer(), "another switch's layer moved the pick");
        end);
        check(DebindPrivate.CountSwitchOverrides("$a") == overrides and DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer())) == nil,
            "a row was written");
        check(store.model.state.inputs.profile == before, "the profile was written");
    end);

    test("a mode keeps the starting value, a starting value is written to a hand-worked row only, and both write the layer they were drawn for", function()
        Start({ "$a", "$b" });
        RowAt("$a", ClassLayer(), MODES.MANUAL, true);
        Send({ type = "PickSwitch", name = "$b" });
        Send({ type = "SetSwitchMode", name = "$a", layer = ClassLayer(), mode = MODES.EXPR });
        local mode, resetValue = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()));
        check(mode == MODES.EXPR and resetValue == true, "the mode: " .. tostring(mode) .. ", " .. tostring(resetValue));
        check(DebindPrivate.GetSwitchAnswerAt("$b", nil) == MODES.MANUAL and DebindPrivate.GetSwitchAnswerAt("$a", nil) == MODES.MANUAL,
            "another row was written");
        Send({ type = "SetSwitchStart", name = "$a", layer = ClassLayer(), start = "off" });
        mode, resetValue = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()));
        check(mode == MODES.EXPR and resetValue == true, "a starting value pressed for a row that moved to another answer wrote: "
            .. tostring(mode) .. ", " .. tostring(resetValue));
        Send({ type = "SetSwitchMode", name = "$a", layer = ClassLayer(), mode = MODES.MANUAL });
        for start, want in pairs({ off = false, on = true }) do
            Send({ type = "SetSwitchStart", name = "$a", layer = ClassLayer(), start = start });
            mode, resetValue = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()));
            check(mode == MODES.MANUAL and resetValue == want, start .. ": " .. tostring(mode) .. ", " .. tostring(resetValue));
        end
        Send({ type = "SetSwitchStart", name = "$a", layer = ClassLayer(), start = "remember" });
        mode, resetValue = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()));
        check(mode == MODES.MANUAL and resetValue == nil, "remember: " .. tostring(mode) .. ", " .. tostring(resetValue));
    end);

    test("a control drawn for a row that has gone does not make it again, and a mode or a starting value that is none is a defect", function()
        Start({ "$a" });
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "SetSwitchMode", name = "$a", layer = ClassLayer(), mode = MODES.IGNORE });
        Send({ type = "SetSwitchStart", name = "$a", layer = ClassLayer(), start = "on" });
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer())) == nil, "a row came back");
        for _, command in ipairs({ { type = "SetSwitchMode", name = "$a", layer = 1, mode = "nope" },
                { type = "SetSwitchStart", name = "$a", layer = 1, start = "maybe" },
                { type = "SetSwitchMode", name = "$a", mode = MODES.IGNORE } }) do
            store = DebindUI.NewStore();
            store:Dispatch(command);
            check(not pcall(store.Flush, store), command.type .. " was taken");
        end
    end);

    test("a layer without a row gets one as a layer starts, and is read at once; a row already there is only read", function()
        Start({ "$a", "$b" });
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "CreateSwitchOverride", name = "$a", layer = ClassLayer() });
        local mode, resetValue, expr = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()));
        check(mode == DebindPrivate.SWITCH_DEFAULTS.mode and resetValue == nil and expr == nil, "the row: " .. tostring(mode));
        check(Node().layer == ClassLayer(), "the new layer was not read");
        RowAt("$a", CharacterLayer(), MODES.EXPR, true);
        Send({ type = "CreateSwitchOverride", name = "$a", layer = CharacterLayer() });
        mode, resetValue = DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer()));
        check(mode == MODES.EXPR and resetValue == true and Node().layer == CharacterLayer(), "a row that stood was written over");
        Send({ type = "CreateSwitchOverride", name = "$b", layer = ClassLayer() });
        check(DebindPrivate.GetSwitchAnswerAt("$b", KeyOf(ClassLayer())) ~= nil and Node().layer == CharacterLayer(),
            "the row of another switch was not made, or moved the pick");
        store = DebindUI.NewStore();
        store:Dispatch({ type = "CreateSwitchOverride", name = "$a", layer = 1 });
        check(not pcall(store.Flush, store), "a row made at the root");
    end);

    test("the controls stay in a fight: a write, a new row and the question are not held back", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "CombatChanged", inCombat = true });
        Send({ type = "SetSwitchStart", name = "$a", layer = ClassLayer(), start = "on" });
        check(select(2, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == true, "the starting value");
        Send({ type = "SetSwitchMode", name = "$a", layer = ClassLayer(), mode = MODES.IGNORE });
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer())) == MODES.IGNORE, "the mode");
        Send({ type = "CreateSwitchOverride", name = "$a", layer = CharacterLayer() });
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer())) ~= nil, "the new row");
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = CharacterLayer() });
        check(store.model.state.staticPopup.kind == "removeSwitchOverride", "the question");
        Send({ type = "CommitSwitchExpr", name = "$a", layer = CharacterLayer(), text = "[combat]" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer()))) == "[combat]", "the words");
    end);

    ---------------------------------------------------------------------------
    -- Taking a layer's row away
    ---------------------------------------------------------------------------

    local function Answer(answer, typed)
        Send({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = answer, typed = typed });
    end

    test("the question holds its switch and layer, and its answer takes that row away whatever the panel is on by then", function()
        Start({ "$a", "$b" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        RowAt("$b", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = ClassLayer() });
        local asked = store.model.state.staticPopup;
        check(asked.kind == "removeSwitchOverride" and asked.switch.name == "$a" and asked.switch.layer == ClassLayer(), "the question's own target");
        Send({ type = "PickSwitch", name = "$b" });
        Send({ type = "PickSwitchLayer", name = "$b", layer = ClassLayer() });
        Answer(DebindUI.StaticPopup.ACCEPT);
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer())) == nil, "the asked row stands");
        check(DebindPrivate.GetSwitchAnswerAt("$b", KeyOf(ClassLayer())) ~= nil, "the row of the switch the panel was on went");
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer())) ~= nil, "another row of the asked switch went");
        check(Node().selected == "$b" and Node().layer == ClassLayer(), "the pick moved: " .. tostring(Node().selected) .. ", " .. Node().layer);
    end);

    test("the layer read moves to the one that decides now when its row was the one taken away, and stays where it is when it was not", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = CharacterLayer() });
        Answer(DebindUI.StaticPopup.ACCEPT);
        check(Node().layer == ClassLayer(), "the layer read left a row that was not taken away");
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = ClassLayer() });
        Answer(DebindUI.StaticPopup.ACCEPT);
        check(Node().layer == 1 and Node().layer == Switches.WinningLayerID("$a"), "the layer read stayed on a layer with no row: " .. Node().layer);
    end);

    test("the question asks nothing for a row that has gone and is a defect at the root, and a cancel writes nothing", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = CharacterLayer() });
        check(store.model.state.staticPopup.kind == nil, "a question about a row nothing has");
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = ClassLayer() });
        Send({ type = "ClosePopup", id = store.model.state.staticPopup.id });
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer())) ~= nil, "a cancel took the row away");
        store = DebindUI.NewStore();
        store:Dispatch({ type = "AskRemoveSwitchOverride", name = "$a", layer = 1 });
        check(not pcall(store.Flush, store), "a question about the root");
        local ok, err = pcall(function()
            DebindUI.StaticPopup.Ask(store.model, "removeSwitchOverride", { switch = { name = "$a" } });
        end);
        check(not ok and tostring(err):find("names no layer", 1, true), "a question with no layer: " .. tostring(err));
    end);

    test("the question is withdrawn when the window leaves the panel, and its sentence is the layer's name and the switch's", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "AskRemoveSwitchOverride", name = "$a", layer = ClassLayer() });
        local data = DebindUI.StaticPopups.DrawnAs("removeSwitchOverride");
        check(data == "confirm", "drawn as " .. tostring(data));
        Send({ type = "SelectPanel", panel = "overview" });
        check(store.model.state.staticPopup.kind == nil, "the question stands over the overview");
    end);

    ---------------------------------------------------------------------------
    -- The words of the expression box
    ---------------------------------------------------------------------------

    test("a commit is trimmed, empty means none, the same as stored writes nothing, and it goes to the switch and layer it names", function()
        Start({ "$a", "$b" });
        RowAt("$a", ClassLayer(), MODES.EXPR);
        Send({ type = "PickSwitch", name = "$b" });
        local before = store.model.state.inputs.profile;
        WithInputs(function()
            Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "  [combat]  " });
            check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "[combat]", "not trimmed, or not the named switch");
            check(select(3, DebindPrivate.GetSwitchAnswerAt("$b", nil)) == nil, "the picked switch took it");
            local moved = store.model.state.inputs.profile;
            check(moved == before + 1, "one write is one change, it was " .. (moved - before));
            Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "[combat]" });
            check(store.model.state.inputs.profile == moved, "the same words were written");
            Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "   " });
            check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == nil, "empty words were kept");
        end);
        Send({ type = "CommitSwitchExpr", name = "$a", layer = CharacterLayer(), text = "[x]" });
        check(DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(CharacterLayer())) == nil, "a row was made by words");
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "[a b c )(" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "[a b c )(", "the grammar was checked");
    end);

    ---------------------------------------------------------------------------
    -- The words a row is described in
    ---------------------------------------------------------------------------

    test("a row is described in the dropdowns' words: the answer, then the starting value or the expression behind it", function()
        local ActionText = DebindUI.ActionText;
        check(ActionText.DescribeSwitchRow(MODES.MANUAL, true) == L["SWITCH_ANSWER_MANUAL"] .. " - " .. L["SWITCH_ANSWER_ON"], "manual on");
        check(ActionText.DescribeSwitchRow(MODES.MANUAL, false) == L["SWITCH_ANSWER_MANUAL"] .. " - " .. L["SWITCH_ANSWER_OFF"], "manual off");
        check(ActionText.DescribeSwitchRow(MODES.MANUAL, nil) == L["SWITCH_ANSWER_MANUAL"] .. " - " .. L["SWITCH_ANSWER_REMEMBER"], "manual remembered");
        check(ActionText.DescribeSwitchRow(nil, nil) == L["SWITCH_ANSWER_MANUAL"] .. " - " .. L["SWITCH_ANSWER_REMEMBER"], "a row with no mode is the default");
        check(ActionText.DescribeSwitchRow(MODES.EXPR, true, "[combat]") == L["SWITCH_MODE_MACRO_CONDITIONAL"] .. " - [combat]", "expression");
        check(ActionText.DescribeSwitchRow(MODES.EXPR, nil, nil) == L["SWITCH_MODE_MACRO_CONDITIONAL"], "expression with no words");
        check(ActionText.DescribeSwitchRow(MODES.IGNORE, true, "[x]") == L["SWITCH_ANSWER_IGNORE"], "ignored");
    end);

    ---------------------------------------------------------------------------
    -- The frame
    ---------------------------------------------------------------------------

    --- The settings frame over a live store: drawn on the store's own draw, sending to the store.
    local function LiveSettings()
        local sent = {};
        local settings = SettingsFrames.NewSettings();
        settings:Init(function(command)
            sent[#sent + 1] = command;
            store:Dispatch(command);
        end);
        store:Subscribe(settings, Views.SwitchDetail.nodes, function(model)
            settings:Apply(Views.SwitchDetail.View(model).settings);
        end);
        store:Flush();
        return settings, sent;
    end

    --- Whether a text colour a frame was given is `color`.
    local function IsColor(given, color)
        local r, g, b = color:GetRGB();
        return given ~= nil and given[1] == r and given[2] == g and given[3] == b;
    end

    local function Rows(menu, kind)
        local rows = {};
        for _, row in ipairs(menu:Rows()) do
            if (kind == nil or row.kind == kind) then
                rows[#rows + 1] = row;
            end
        end
        return rows;
    end

    test("the captions and the buttons say their words, and the controls show their tooltips", function()
        Start({ "$a" });
        local settings = LiveSettings();
        check(settings.LayerLabel.text == L["SWITCH_LAYER_PICKER"] and settings.ModeLabel.text == L["SWITCH_MODE_LABEL"]
            and settings.StartLabel.text == L["SWITCH_START_VALUE"] and settings.ExprLabel.text == L["SWITCH_EXPR_LABEL"], "the captions");
        check(settings.RenameButton.text == L["SWITCH_RENAME"] and settings.DeleteButton.text == DELETE, "the buttons");
        local box = settings.ExprBox;
        box:GetScript("OnEnter")(box);
        check(GameTooltip.lines[1].text == L["SWITCH_EXPR_LABEL"] and GameTooltip.lines[2].text == L["SWITCH_EDIT_VALUE_DESC"], "the box's tooltip");
        box:GetScript("OnLeave")(box);
    end);

    test("the (i) beside How it works here opens the page on what decides the value, and closes it", function()
        Start({ "$a" });
        Send({ type = "PickSwitch", name = "$a" });
        local link = LiveSettings().HelpLink;
        check(link.page == "switch-on-or-off", "it leads to " .. tostring(link.page));
        link.press(link.page);
        store:Flush();
        check(store.model.state.help.topic == "switch-on-or-off", "the press opened " .. tostring(store.model.state.help.topic));
        link.press(link.page);
        store:Flush();
        check(store.model.state.help.topic == nil, "the second press left " .. tostring(store.model.state.help.topic));
    end);

    -- The box and a received string go by one rule (`IsValidSwitchExpression`), or a string made from what the box
    -- stored would lose those rows on the way back in; and the box counts letters as the rule does, "||" as one.
    test("the box takes as many letters as may be typed, and a commit past them or one IsValidSwitchExpression refuses writes nothing", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.EXPR);
        Send({ type = "PickSwitch", name = "$a" });
        local box = LiveSettings().ExprBox;
        check(box.maxLetters == Constants.MAX_SWITCH_EXPR_LETTERS, "the box holds " .. tostring(box.maxLetters));
        check(box.countInvisibleLetters == false, "the box counts invisible letters: " .. tostring(box.countInvisibleLetters));
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "[combat]" });
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "|cffff0000[stealth]" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "[combat]", "a lone | was written");
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = string.rep("a", Constants.MAX_SWITCH_EXPR_LETTERS + 1) });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "[combat]", "a text past the box's letters was written");
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "[combat]\001[stealth]" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "[combat]", "a control character was written");
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = "||a" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == "||a", "what the box stores for a typed | was refused");
        -- A full box with a "|" typed into it: the box counts the "||" it hands back as one letter.
        local full = string.rep("a", Constants.MAX_SWITCH_EXPR_LETTERS - 1) .. "||";
        Send({ type = "CommitSwitchExpr", name = "$a", layer = ClassLayer(), text = full });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(ClassLayer()))) == full, "a full box with a | in it was refused");
    end);

    -- The box cut the text as it was drawn, and the focus leaving it wrote the cut text back.
    test("the box takes a longer stored expression whole, and going in and out of it writes nothing", function()
        Start({ "$a", "$b" });
        local limit = Constants.MAX_SWITCH_EXPR_LETTERS;
        local long = "[combat]" .. string.rep("||", limit) .. string.rep("x", 30);
        DebindPrivate.SetSwitchExpression("$a", nil, long);
        DebindPrivate.SetSwitchAnswer("$a", nil, MODES.EXPR);
        DebindPrivate.SetSwitchAnswer("$b", nil, MODES.EXPR);
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local box = settings.ExprBox;
        local function Stored() return select(3, DebindPrivate.GetSwitchAnswerAt("$a", nil)); end
        --- The reader putting `text` in the box and pressing `key`.
        local function Enter(text, key)
            WithInputs(function()
                box:SetFocus();
                box:Type(text);
                box:Press(key);
                store:Flush();
            end);
        end
        check(box:GetText() == long, "the box holds " .. box:GetText());
        Enter(box:GetText(), "ENTER");
        check(Stored() == long and #sent > 0, "Enter with nothing typed left " .. tostring(Stored()));
        Enter("[stealth]", "ESCAPE");
        check(box:GetText() == long and Stored() == long, "ESC left " .. box:GetText());

        -- Edited, it may get shorter and not longer.
        Enter(long .. "y", "ENTER");
        check(Stored() == long, "one letter more was written");
        Enter(long:sub(1, -2), "ENTER");
        check(Stored() == long:sub(1, -2), "one letter less was refused");
        Enter("[combat]", "ENTER");
        check(Stored() == "[combat]" and box.maxLetters == limit, "after a short one the box takes " .. tostring(box.maxLetters));

        DebindPrivate.SetSwitchExpression("$a", nil, long);
        Send({ type = "PickSwitch", name = "$b" });
        check(box.maxLetters == limit, "another switch's box takes " .. tostring(box.maxLetters));
        Send({ type = "PickSwitch", name = "$a" });
        check(box:GetText() == long, "picked again the box holds " .. box:GetText());
    end);

    test("the layer menu has the root first, the layer that decides in blue, a small X on every layer but the root, and the checked radio is the one read", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        local settings, sent = LiveSettings();
        local menu = settings.LayerDropdown:Open();
        local radios = Rows(menu, "radio");
        check(#radios == 3, #radios .. " radios");
        local LayerNames = DebindUI.LayerNames;
        local Overview = DebindUI.Overview;
        local classLabel = LayerNames.LayerLabel(Overview.Tabs(ClassLayer()));
        local characterLabel = LayerNames.LayerLabel(Overview.Tabs(CharacterLayer()));
        check(menu:TextOf(radios[1]) == LayerNames.LayerLabel(1, 1), "the root first: " .. menu:TextOf(radios[1]));
        local texts = {};
        for i = 2, 3 do
            texts[menu:TextOf(radios[i])] = true;
        end
        check(texts[classLabel] and texts[BLUE_FONT_COLOR:WrapTextInColorCode(characterLabel)], "the layers, the deciding one in blue");
        for _, radio in ipairs(radios) do
            local isClass = menu:TextOf(radio) == classLabel;
            check(menu:IsTicked(radio) == isClass, "the tick is on " .. menu:TextOf(radio));
        end
        check(#menu.frames[radios[1]].attached == 0, "the root carries an X");
        for i = 2, 3 do
            check(#menu.frames[radios[i]].attached == 1, "radio " .. i .. " carries no X");
        end
        check(settings.LayerDropdown:ClosedText() == classLabel, "the closed button says " .. tostring(settings.LayerDropdown:ClosedText()));
        check(#sent == 0, "opening the menu sent something");
    end);

    test("picking a layer sends a read, the X sends the question and closes the menu, and the cursor shows the X only on its row", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local menu = settings.LayerDropdown:Open();
        local radios = Rows(menu, "radio");
        local row = menu.frames[radios[2]];
        local cancel = row.attached[1];
        check(cancel.shown == false, "the X shows with no cursor on the row");
        row:MouseEnter();
        check(cancel.shown == true, "the X is not there under the cursor");
        row:MouseLeave();
        check(cancel.shown == false, "the X stays after the cursor left");
        check(cancel.size[1] == 16 and cancel.points[1][1] == "RIGHT" and cancel.points[1][2] == row, "the X's size and place");
        cancel.scripts.OnEnter(cancel);
        check(GameTooltip.lines[1].text == L["SWITCH_OVERRIDE_REMOVE"] and GameTooltip.lines[2].text == L["SWITCH_OVERRIDE_REMOVE_DESC"], "the X's tooltip");
        cancel.scripts.OnLeave(cancel);
        cancel:Click();
        check(#sent == 1 and sent[1].type == "AskRemoveSwitchOverride" and sent[1].name == "$a" and sent[1].layer == ClassLayer(), "the X sent " .. #sent);
        check(menu.closed, "the menu stayed");
        store:Flush();
        check(store.model.state.staticPopup.kind == "removeSwitchOverride", "the question was not asked");
        menu = settings.LayerDropdown:Open();
        radios = Rows(menu, "radio");
        sent[1] = nil;
        menu:Pick(radios[1]);
        check(sent[1].type == "PickSwitchLayer" and sent[1].name == "$a" and sent[1].layer == 1 and menu.closed, "a pick sent " .. tostring(sent[1] and sent[1].type));
    end);

    test("the layers without a row stand in a last submenu, and picking one sends the make", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local menu = settings.LayerDropdown:Open();
        local top = menu.root.children;
        local another = top[#top];
        check(top[#top - 1].kind == "divider" and another.kind == "button"
            and another.text == format(L["SWITCH_OVERRIDE_NEW"], CreateAtlasMarkup("editmode-new-layout-plus")),
            "the last row is not the creating submenu: " .. tostring(another.text));
        local unset = Settings().unset;
        check(#another.children == #unset and #unset > 0, "the submenu lists " .. #another.children .. " of " .. #unset);
        for i, place in ipairs(unset) do
            check(another.children[i].text == DebindUI.LayerNames.LayerLabel(place.tab, place.side), "the label of layer " .. place.layerID);
        end
        menu:Pick(another.children[1]);
        check(sent[1].type == "CreateSwitchOverride" and sent[1].name == "$a" and sent[1].layer == unset[1].layerID and menu.closed, "the pick sent " .. tostring(sent[1] and sent[1].type));
        store:Flush();
        check(Node().layer == unset[1].layerID and DebindPrivate.GetSwitchAnswerAt("$a", KeyOf(unset[1].layerID)) ~= nil, "the row was not made and read");
        menu = settings.LayerDropdown:Open();
        top = menu.root.children;
        check(#top[#top].children == #unset - 1, "the made layer is still offered");
    end);

    test("with a row at every layer there is no submenu, and the mode and the starting value menus say what is checked and what each choice is", function()
        Start({ "$a" });
        for _, place in ipairs(Switches.OverridableLayers()) do
            RowAt("$a", place.layerID, MODES.MANUAL, true);
        end
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local menu = settings.LayerDropdown:Open();
        for _, row in ipairs(menu:Rows()) do
            check(row.kind == "radio", "a " .. row.kind .. " row with every layer set");
        end
        local modes = settings.ModeDropdown:Open();
        local radios = Rows(modes, "radio");
        check(#radios == 3 and modes:TextOf(radios[1]) == L["SWITCH_ANSWER_MANUAL"] and modes:TextOf(radios[2]) == L["SWITCH_MODE_MACRO_CONDITIONAL"]
            and modes:TextOf(radios[3]) == L["SWITCH_ANSWER_IGNORE"], "the three answers in order");
        check(modes:IsTicked(radios[1]) and not modes:IsTicked(radios[2]), "the checked answer");
        modes:Hover(radios[3]);
        check(GameTooltip.lines[1].text == L["SWITCH_ANSWER_IGNORE"] and GameTooltip.lines[2].text == L["SWITCH_ANSWER_IGNORE_DESC"], "an answer's tooltip");
        check(settings.ModeDropdown:ClosedText() == L["SWITCH_ANSWER_MANUAL"], "closed: " .. tostring(settings.ModeDropdown:ClosedText()));
        modes:Pick(radios[2]);
        check(sent[#sent].type == "SetSwitchMode" and sent[#sent].mode == MODES.EXPR and sent[#sent].name == "$a"
            and sent[#sent].layer == Settings().layer, "the choice sent");
        local starts = settings.StartDropdown:Open();
        radios = Rows(starts, "radio");
        check(#radios == 3 and starts:TextOf(radios[1]) == L["SWITCH_ANSWER_ON"] and starts:TextOf(radios[3]) == L["SWITCH_ANSWER_REMEMBER"], "the three starts");
        check(starts:IsTicked(radios[1]), "the start in the row is not checked");
        starts:Pick(radios[2]);
        check(sent[#sent].type == "SetSwitchStart" and sent[#sent].start == "off", "the start sent");
    end);

    test("the starting value is greyed with its caption while the mode is not manual, and the words likewise while it is not the expression", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.MANUAL, false);
        Send({ type = "PickSwitch", name = "$a" });
        local settings = LiveSettings();
        check(settings.StartDropdown.enabled == true and IsColor(settings.StartLabel.color, NORMAL_FONT_COLOR), "manual: the start is lit");
        check(settings.ExprBox.enabled == false and IsColor(settings.ExprLabel.color, DISABLED_FONT_COLOR), "manual: the words are greyed");
        check(settings.StartDropdown:ClosedText() == L["SWITCH_ANSWER_OFF"], "the start shown");
        WithInputs(function()
            Send({ type = "SetSwitchMode", name = "$a", layer = 1, mode = MODES.EXPR });
        end);
        check(settings.StartDropdown.enabled == false and IsColor(settings.StartLabel.color, DISABLED_FONT_COLOR), "expression: the start is not greyed");
        check(settings.StartDropdown:ClosedText() == L["SWITCH_ANSWER_OFF"], "the start was hidden with the mode");
        check(settings.ExprBox.enabled == true and IsColor(settings.ExprLabel.color, NORMAL_FONT_COLOR), "expression: the words are not lit");
        check(settings.ModeDropdown:ClosedText() == L["SWITCH_MODE_MACRO_CONDITIONAL"], "the closed mode did not follow");
    end);

    test("a fight greys none of the controls: the answer decides, as in the quiet", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.EXPR, true);
        Send({ type = "PickSwitch", name = "$a" });
        Send({ type = "CombatChanged", inCombat = true });
        local settings = LiveSettings();
        check(settings.LayerDropdown.enabled and settings.ModeDropdown.enabled and settings.ExprBox.enabled and not settings.StartDropdown.enabled,
            "the controls in a fight");
        Send({ type = "CombatChanged", inCombat = false });
        check(settings.LayerDropdown.enabled and settings.ModeDropdown.enabled and settings.ExprBox.enabled and not settings.StartDropdown.enabled,
            "the controls after it");
    end);

    test("the closed buttons follow what is picked: a menu is made again for another layer or mode and not for a draw that changes nothing", function()
        Start({ "$a" });
        RowAt("$a", ClassLayer(), MODES.MANUAL);
        RowAt("$a", CharacterLayer(), MODES.MANUAL);
        Send({ type = "PickSwitch", name = "$a" });
        local settings = LiveSettings();
        local layers, modes = settings.LayerDropdown.generated, settings.ModeDropdown.generated;
        Send({ type = "SwitchValuesMoved" });
        check(settings.LayerDropdown.generated == layers and settings.ModeDropdown.generated == modes, "made again for nothing");
        Send({ type = "PickSwitchLayer", name = "$a", layer = ClassLayer() });
        check(settings.LayerDropdown.generated == layers + 1, "the layer menu was not made again for another layer");
        WithInputs(function()
            Send({ type = "SetSwitchMode", name = "$a", layer = ClassLayer(), mode = MODES.IGNORE });
        end);
        check(settings.ModeDropdown.generated == modes + 1, "the mode menu was not made again for another mode");
    end);

    test("a box not being typed in shows the stored words, and one being typed in is left alone by a draw", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$a", nil, "[combat]");
        Send({ type = "PickSwitch", name = "$a" });
        local settings = LiveSettings();
        local box = settings.ExprBox;
        check(box:GetText() == "[combat]" and box.enabled == true, "the stored words: " .. box:GetText());
        box:SetFocus();
        box:Type("[combat,no");
        local sets = 0;
        local setText = box.SetText;
        function box:SetText(text) sets = sets + 1; setText(self, text); end
        WithInputs(function()
            DebindPrivate.CreateSwitch("$other");
            DebindPrivate.SetSwitchExpression("$a", nil, "[stealth]");
            store:Flush();
        end);
        check(box:HasFocus() and box:GetText() == "[combat,no" and sets == 0, "a draw took the focus or the half-typed words: " .. box:GetText() .. ", " .. sets);
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", nil)) == "[stealth]", "the half-typed words were written, or the write was lost");
        check(box.storedExpr == "[stealth]", "ESC would put back " .. tostring(box.storedExpr));
        box:Press("ENTER");
        store:Flush();
        check(not box:HasFocus() and select(3, DebindPrivate.GetSwitchAnswerAt("$a", nil)) == "[combat,no", "Enter did not commit what was typed");
    end);

    test("focus lost commits to the switch and layer the box was drawn for, also when the pick has moved and when the draw lets the focus go", function()
        Start({ "$a", "$b" });
        RowAt("$a", nil, MODES.EXPR);
        RowAt("$b", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$b", nil, "[mounted]");
        Send({ type = "PickSwitch", name = "$a" });
        local settings = LiveSettings();
        local box = settings.ExprBox;
        box:SetFocus();
        box:Type("[combat]");
        Send({ type = "PickSwitch", name = "$b" });
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", nil)) == nil, "the commit was written inside the draw");
        store:Flush();
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$a", nil)) == "[combat]", "the words went to the switch the box was drawn for");
        check(select(3, DebindPrivate.GetSwitchAnswerAt("$b", nil)) == "[mounted]", "the words went to the pick");
        check(box:GetText() == "[mounted]" and not box:HasFocus(), "the box shows " .. box:GetText());
    end);

    test("ESC puts the stored words back and takes the focus off, and the commit that follows writes nothing", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$a", nil, "[combat]");
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local box = settings.ExprBox;
        box:SetFocus();
        box:Type("[oops");
        WithInputs(function()
            local before = store.model.state.inputs.profile;
            box:Press("ESCAPE");
            check(box:GetText() == "[combat]" and not box:HasFocus(), "the box: " .. box:GetText());
            store:Flush();
            check(#sent == 1 and sent[1].type == "CommitSwitchExpr" and sent[1].text == "[combat]", "the commit that followed");
            check(store.model.state.inputs.profile == before, "the profile was written");
        end);
    end);

    test("the box is drawn in the colour its state names", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$a", nil, "[$typo]");
        Send({ type = "PickSwitch", name = "$a" });
        local settings = LiveSettings();
        local box = settings.ExprBox;
        local function Is(color)
            return IsColor(box.color, color);
        end
        check(Is(DebindUI.ActionText.IssueColor(Constants.BINDING_ISSUE_UNDEFINED_SWITCH)), "the issue colour");
        WithInputs(function()
            Send({ type = "SetSwitchMode", name = "$a", layer = 1, mode = MODES.IGNORE });
            check(Is(DISABLED_FONT_COLOR), "grey while the expression is not the answer");
            Send({ type = "SetSwitchMode", name = "$a", layer = 1, mode = MODES.EXPR });
            DebindPrivate.SetSwitchExpression("$a", nil, "[combat]");
            store:Flush();
            check(Is(HIGHLIGHT_FONT_COLOR), "normal while it is");
        end);
    end);

    test("a box hidden with the focus in it commits what was typed to the target it was drawn for", function()
        Start({ "$a" });
        RowAt("$a", nil, MODES.EXPR);
        Send({ type = "PickSwitch", name = "$a" });
        local settings, sent = LiveSettings();
        local box = settings.ExprBox;
        box:SetFocus();
        box:Type("[combat]");
        settings:Apply(nil);
        check(not box:HasFocus() and not settings:IsShown(), "the box kept the focus");
        check(#sent == 1 and sent[1].type == "CommitSwitchExpr" and sent[1].name == "$a" and sent[1].layer == 1 and sent[1].text == "[combat]",
            "sent " .. #sent);
        check(box.exprName == nil and box.exprLayer == nil, "the box still has a target with no switch shown");
        box:SetFocus();
        box:ClearFocus();
        check(#sent == 1, "a box with no target committed");
        store:Flush();
        local view = Settings();
        settings:Apply(view);
        check(box:GetText() == view.expr and box.exprName == "$a" and settings:IsShown(), "the switch that came back was not drawn into the box");
    end);

    return T;
end
