-- The settings screen: its model (`DebindUI/Model/Settings.lua`, and the window's part of it in
-- `Model/Window.lua`) over the real core, and its rows (`Frames/Settings.lua`) over stand-ins for the client's
-- controls. The stand-ins do what decides something here: a slider's `Init` moves it and says so, a stepper
-- moves it with no mouse button, and a dropdown's button reads its menu.

return function(DebindPrivate, _, ctx)
    local shim = require("wow_shim");
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views, Window = DebindUI.Views, DebindUI.Window;
    local GetOption, SetOption = DebindPrivate.GetOption, DebindPrivate.SetOption;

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

    local ME = "Player-1-SETTINGS";
    _G.UnitGUID = function() return ME; end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- A profile with nothing stored, and a store that hears the core, as the game's does.
    local function Start(first)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        DebindUI.GetUIVars().tipsSeen = nil;
        store = DebindUI.NewStore();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    --- `fn` with the store on the core's signals, taken off again however it ends.
    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    local function RowOf(id, member)
        for _, row in ipairs(Views.Settings.View(store.model).rows) do
            if (row.id == id and row.member == member and row.value ~= nil) then
                return row;
            end
        end
        error("no row " .. id .. " " .. tostring(member), 2);
    end

    local function Shown()
        return Views.Window.View(store.model).panel;
    end

    local function SomePacks(fn)
        local real = C_AddOns.GetAddOnInfo;
        C_AddOns.GetAddOnInfo = function(name)
            if (name == "Grid2" or name == "VuhDo") then
                return name, name .. " title";
            end
            return nil;
        end;
        local ok, err = pcall(fn);
        C_AddOns.GetAddOnInfo = real;
        if (not ok) then
            error(err, 0);
        end
    end

    -- The rows are made once a session, so the packs have to be there the first time they are asked for.
    Start();
    SomePacks(function() Views.Settings.View(store.model); end);

    ---------------------------------------------------------------------------
    -- The model
    ---------------------------------------------------------------------------

    test("every option the core has can be changed on the screen", function()
        local file = assert(io.open(ctx.root .. "/../Debind/Options.lua"));
        local text = file:read("*a");
        file:close();
        local asked, real = {}, DebindUI.Core.GetOption;
        DebindUI.Core.GetOption = function(name, member)
            asked[name] = true;
            return real(name, member);
        end;
        local ok, err = pcall(Views.Settings.View, store.model);
        DebindUI.Core.GetOption = real;
        check(ok, tostring(err));
        local count = 0;
        for name in text:gmatch('\n    { name = "(%w+)", path = ') do
            count = count + 1;
            check(asked[name], name .. " has no row");
        end
        check(count >= 14, "only " .. count .. " options were found in the core's table");
    end);

    test("a change of a row is stored as its option's, and the next view shows it", function()
        Start();
        for _, case in ipairs({
            { "selfCast", nil, false }, { "focusCast", nil, false }, { "hoverCastMode", nil, "mouseover" },
            { "giveBackWhenNoActionRuns", nil, true }, { "giveBackInBindingContext", nil, false },
            { "excludePlayer", "tank", true }, { "unitframeUseMouseDown", nil, "up" }, { "blizzardFrames", "raid", false },
            { "addonFrames", "Grid2", false }, { "otherAddonFrames", nil, false }, { "switchMessages", nil, false },
            { "stateDriverPeriod", nil, 0.05 },
        }) do
            local id, member, value = case[1], case[2], case[3];
            local label = id .. " " .. tostring(member);
            check(RowOf(id, member).value ~= value, label .. " starts at the value the case sets");
            Send({ type = "ChangeSetting", id = id, member = member, value = value });
            check(GetOption(id, member) == value, label .. " did not reach the core");
            check(RowOf(id, member).value == value, label .. " is not shown as changed");
        end
        check(GetOption("excludePlayer", "healer") == false and GetOption("addonFrames", "VuhDo") == true,
            "a change of one name moved another");
    end);

    test("the action button dropdown answers for both of its options", function()
        for _, case in ipairs({ { "replacedBar", true, false }, { "both", true, true }, { "never", false, false }, { "petBattles", false, true } }) do
            Start();
            SetOption("giveBackOnReplacedBar", not case[2]);
            SetOption("giveBackInPetBattle", not case[3]);
            Send({ type = "ChangeSetting", id = "actionButtonKeys", value = case[1] });
            check(GetOption("giveBackOnReplacedBar") == case[2] and GetOption("giveBackInPetBattle") == case[3], case[1] .. " wrote another pair");
            check(RowOf("actionButtonKeys").value == case[1], case[1] .. " reads back as " .. tostring(RowOf("actionButtonKeys").value));
        end
    end);

    test("a change that names no setting, or a value the row does not take, raises", function()
        for _, command in ipairs({ { id = "nothing", value = true }, { id = "excludePlayer", value = true },
            { id = "selfCast", member = "tank", value = true }, { id = "actionButtonKeys", value = "sometimes" },
            { id = "hoverCastMode", value = "nameplate" } }) do
            Start();
            command.type = "ChangeSetting";
            store:Dispatch(command);
            check(not pcall(store.Flush, store), tostring(command.id) .. " = " .. tostring(command.value) .. " was taken");
            check(next(DebindVars.options) == nil or next(DebindVars.options, next(DebindVars.options)) == nil, "something was stored");
        end
    end);

    test("a reload is asked for only by a setting that waits for one", function()
        Start();
        check(Views.Settings.View(store.model).reload == false, "asked for with nothing changed");
        Send({ type = "ChangeSetting", id = "selfCast", value = false });
        check(Views.Settings.View(store.model).reload == false, "asked for by one that takes effect at once");
        Send({ type = "ChangeSetting", id = "otherAddonFrames", value = false });
        check(Views.Settings.View(store.model).reload == true, "not asked for");
    end);

    test("a write of the core's and a change of the game's draw the screen again", function()
        Start();
        WithInputs(function()
            local drawn = 0;
            store:Subscribe({}, Views.Settings.nodes, function() drawn = drawn + 1; end);
            store:Flush();
            local before = drawn;
            SetOption("selfCast", false);
            store:Flush();
            check(drawn == before + 1, "a write drew " .. drawn - before .. " times");
            DebindUI.Inputs.SendGameSettingsChanged(store);
            store:Flush();
            check(drawn == before + 2, "the game's setting drew " .. drawn - before - 1 .. " times");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The window
    ---------------------------------------------------------------------------

    test("the gear opens the screen over each panel, and the gear, a tab and ESC lead back from it", function()
        for _, panel in ipairs({ "overview", "switches" }) do
            Start();
            Send({ type = "ToggleWindow" });
            Send({ type = "SelectPanel", panel = panel });
            Send({ type = "ToggleSettings" });
            check(Shown() == "settings", "the gear showed " .. tostring(Shown()) .. " over " .. panel);
            Send({ type = "ToggleSettings" });
            check(Shown() == panel, "the gear went back to " .. tostring(Shown()) .. " and not " .. panel);
            Send({ type = "ToggleSettings" });
            Send({ type = "Escape" });
            check(store.model.state.window.open and Shown() == panel, "ESC did not go back to " .. panel);
            Send({ type = "ToggleSettings" });
            Send({ type = "SelectPanel", panel = panel });
            check(Shown() == panel, "the panel that was up cannot be picked from the screen");
        end
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "ESC with the screen down did not close the window");
    end);

    -- What `/deb settings` sends (`public_spec` types it).
    test("the core's request opens the window on the screen, over the panel the reader was on", function()
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "SelectPanel", panel = "switches" });
        Send({ type = "CloseWindow" });
        WithInputs(function()
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnSettingsRequested);
            store:Flush();
            check(store.model.state.window.open and Shown() == "settings", "the window shows " .. tostring(Shown()));
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnSettingsRequested);
            store:Flush();
            check(Shown() == "settings", "asked for again, the screen went away");
        end);
        Send({ type = "ToggleSettings" });
        check(Shown() == "switches", "back from it is " .. tostring(Shown()));
    end);

    test("a window closed on the screen opens on the panel under it, and the gear of a closed window does nothing", function()
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleSettings" });
        Send({ type = "CloseWindow" });
        Send({ type = "ToggleSettings" });
        Send({ type = "ToggleWindow" });
        check(Shown() == "overview", "it opened on " .. tostring(Shown()));
    end);

    test("the screen takes down what stood over the panel, the plate with it, and takes no drop", function()
        local stored = Start({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        Send({ type = "ToggleWindow" });
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[1]) } });
        Send({ type = "OpenKeyAssign" });
        check(store.model.state.keyAssign.open, "the premise: the key window is up");
        Send({ type = "ToggleHelpPlate" });
        check(Window.HelpPlate(store.model) == "overview", "the premise: the plate is up");
        Send({ type = "ToggleSettings" });
        check(not store.model.state.keyAssign.open, "the key window stayed");
        check(Window.HelpPlate(store.model) == nil, "the plate stayed");
        Send({ type = "DropAction", entry = { type = Constants.SPELL, value = 2 } });
        check(#DebindPrivate.GetProfileLayer(1).actions == 1, "a drop was taken by a list that is not on screen");
    end);

    test("the bind mode keeps the gear dark and the screen down", function()
        Start({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 } });
        Send({ type = "ToggleWindow" });
        check(Views.Window.View(store.model).settingsAllowed == true, "the gear is dark with the mode off");
        Send({ type = "ToggleBindMode" });
        check(Views.Window.View(store.model).settingsAllowed == false, "the gear is lit in the mode");
        Send({ type = "ToggleSettings" });
        Send({ type = "ShowSettings" });
        check(Shown() == "overview", "the screen came up over the mode");
    end);

    test("the balloon stands on the panels until it is closed once, and giving way to the screen or going down with the window is no closing", function()
        Start();
        local function Tip()
            return Views.Window.View(store.model).settingsTip;
        end
        check(Tip() == false, "it stands on a closed window");
        Send({ type = "ToggleWindow" });
        check(Tip() == true, "it does not stand");
        Send({ type = "ToggleSettings" });
        check(Tip() == false, "it stands over the screen's own buttons");
        Send({ type = "ToggleSettings" });
        check(Tip() == true, "it did not come back with the panel");
        Send({ type = "CloseWindow" });
        check(Tip() == false, "it stayed on a closed window");
        Send({ type = "ShowSettings" });
        check(Tip() == false, "it stands over the screen the window opened on");
        Send({ type = "CloseWindow" });
        Send({ type = "ToggleWindow" });
        check(Tip() == true, "it went for good with the window");
        Send({ type = "CloseSettingsTip" });
        check(Tip() == false, "closed, it stands");
        Send({ type = "CloseWindow" });
        Send({ type = "ToggleWindow" });
        check(Tip() == false, "closed, it came back");
        check(DebindUI.GetUIVars().tipsSeen.settingsGear == true, "it is not remembered under the name the window before this one gave it");
    end);

    test("Defaults asks first, its yes puts everything back, and the question leaves with the screen", function()
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleSettings" });
        SetOption("selfCast", false);
        SetOption("blizzardFrames", false, "raid");
        Send({ type = "AskPopup", kind = "resetSettings" });
        local node = store.model.state.staticPopup;
        check(node.kind == "resetSettings", "nothing was asked");
        check(GetOption("selfCast") == false, "it was put back before the answer");
        Send({ type = "ToggleSettings" });
        check(store.model.state.staticPopup.kind == nil, "the question outlived the screen");
        Send({ type = "ToggleSettings" });
        Send({ type = "AskPopup", kind = "resetSettings" });
        Send({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = "accept" });
        check(GetOption("selfCast") == true and GetOption("blizzardFrames", "raid") == true, "the yes put nothing back");
    end);

    ---------------------------------------------------------------------------
    -- The rows drawn
    ---------------------------------------------------------------------------

    --- A widget that keeps what it was told: `calls` holds the last arguments of each method, `scripts` the
    --- scripts, a hooked one after the one it hooks.
    local function Stub(fields)
        local stub = { calls = {}, counts = {}, scripts = {} };
        for key, value in pairs(fields or {}) do
            stub[key] = value;
        end
        function stub:SetScript(name, fn) self.scripts[name] = fn; end
        function stub:HookScript(name, fn)
            local was = self.scripts[name];
            self.scripts[name] = function(...)
                if (was) then was(...); end
                fn(...);
            end;
        end
        return setmetatable(stub, { __index = function(self, name)
            if (type(name) ~= "string" or not name:find("^%u")) then
                return nil;
            end
            local fn = function(_, ...)
                self.calls[name] = { ... };
                self.counts[name] = (self.counts[name] or 0) + 1;
            end;
            rawset(self, name, fn);
            return fn;
        end });
    end

    local function Callbacks(control)
        function control:RegisterCallback(event, fn, owner) self.callback = function(value) fn(owner, value); end; end
        return control;
    end

    local function Checkbox()
        local box = Callbacks(Stub());
        function box:Init(value) self.checked = value; end
        function box:SetChecked(value) self.checked = value; end
        function box:Click()
            self.checked = not self.checked;
            self.callback(self.checked);
        end
        return box;
    end

    --- MinimalSliderWithSteppersMixin as far as it moves: `Init` sets the slider under the script of the `Init`
    --- before it, so the second one says the value it was given.
    local function SliderControl()
        local slider = Stub();
        function slider:GetValue() return self.value; end
        function slider:SetValue(value)
            if (value ~= self.value) then
                self.value = value;
                if (self.scripts.OnValueChanged) then self.scripts.OnValueChanged(self, value); end
            end
        end
        local control = Callbacks(Stub({ Slider = slider }));
        function control:Init(value, min, max, steps, formatters)
            self.counts.Init = (self.counts.Init or 0) + 1;
            self.range = { min, max, steps };
            slider:SetValue(value);
            for _, formatter in pairs(formatters) do self.text = formatter(value); end
            slider:SetScript("OnValueChanged", function(_, moved) self.callback(moved); end);
        end
        return control;
    end

    --- DropdownButtonMixin as far as the button's text and the steppers read it: the menu is made by
    --- GenerateMenu, and each radio is asked whether it is the one.
    local function DropdownControl()
        local dropdown = Stub();
        function dropdown:SetupMenu(generator) self.generator = generator; self:GenerateMenu(); end
        function dropdown:GenerateMenu()
            self.radios = {};
            self.generator(self, { CreateHighlightRadio = function(_, label, isSelected, onSelect)
                self.radios[#self.radios + 1] = { label = label, isSelected = isSelected, onSelect = onSelect };
            end });
        end
        function dropdown:HasAnyRadioDescriptions() return #self.radios > 0; end
        function dropdown:Text()
            for _, radio in ipairs(self.radios) do
                if (radio.isSelected()) then return radio.label; end
            end
        end
        local control = Stub({ Dropdown = dropdown });
        function control:UpdateSteppers() self.steppedAt = dropdown:Text(); end
        return control;
    end

    --- The client's parts the rows name, and a CreateFrame that lays a row out as its template does.
    _G.SettingsTooltip = shim.newTooltip();
    _G.Settings = { InitTooltip = function(name, tooltip)
        GameTooltip_AddHighlightLine(SettingsTooltip, name);
        if (tooltip) then
            GameTooltip_AddNormalLine(SettingsTooltip, tooltip);
        end
    end };
    _G.SettingsCheckboxMixin = { Event = { OnValueChanged = "OnValueChanged" } };
    _G.DefaultTooltipMixin = { OnEnter = function() end, OnLeave = function() end };
    _G.ButtonStateBehaviorMixin = { OnEnter = function() end, OnLeave = function() end };
    _G.MinimalSliderWithSteppersMixin = { Event = { OnValueChanged = "OnValueChanged" }, Label = { Right = 2 } };
    _G.CreateMinimalSliderFormatter = function(_, formatter) return formatter; end;
    local ROWS = {
        DebindUISettingsHeaderTemplate = { mixin = DebindUISettingsHeaderMixin, height = 45 },
        DebindUISettingsGroupTemplate = { mixin = DebindUISettingsGroupMixin },
        DebindUISettingsLinkTemplate = { mixin = DebindUISettingsLinkMixin },
        DebindUISettingsCheckTemplate = { mixin = DebindUISettingsCheckMixin, Checkbox = Checkbox },
        DebindUISettingsChoiceTemplate = { mixin = DebindUISettingsChoiceMixin, Control = DropdownControl },
        DebindUISettingsSliderTemplate = { mixin = DebindUISettingsSliderMixin, Control = SliderControl },
    };
    _G.CreateFrame = function(_, _, _, template)
        local shape = assert(ROWS[template], tostring(template) .. " is no row's template");
        local frame = Mixin(Stub({ Text = Stub(), Tooltip = Stub(), template = template,
            GetHeight = function() return shape.height or 26; end }), shape.mixin);
        frame.Checkbox = shape.Checkbox and shape.Checkbox();
        frame.Control = shape.Control and shape.Control();
        return frame;
    end

    local function NewPanel()
        local dispatched = {};
        local panel = Mixin(Stub({
            Background = Stub(), BackButton = Stub(), ReloadButton = Stub(), DefaultsButton = Stub(),
            Inset = Stub({ ScrollFrame = Stub({ Content = Stub() }) }),
        }), DebindUISettingsPanelMixin);
        panel:OnLoad();
        panel.store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end };
        return panel, dispatched;
    end

    --- The panel drawn from the store's model as it stands, and the frame of a row by its id.
    local function Drawn()
        local panel, dispatched = NewPanel();
        local function Draw()
            panel:Apply(Views.Settings.View(store.model));
        end
        Draw();
        local function Frame(id, member)
            for i, row in ipairs(Views.Settings.View(store.model).rows) do
                if (row.id == id and row.member == member and row.value ~= nil) then
                    return panel.rows[i];
                end
            end
            error("no row " .. id, 2);
        end
        return panel, dispatched, Frame, Draw;
    end

    local function Tooltip(widget)
        SettingsTooltip.lines = {};
        widget.calls.SetTooltipFunc[1]();
        local texts = {};
        for _, line in ipairs(SettingsTooltip.lines) do
            texts[#texts + 1] = line.text;
        end
        return table.concat(texts, "\n");
    end

    test("every row says something, and every value a choice takes has words", function()
        Start();
        local panel = Drawn();
        local rows = Views.Settings.View(store.model).rows;
        check(#panel.rows == #rows, #panel.rows .. " frames for " .. #rows .. " rows");
        local seen = {};
        for i, row in ipairs(rows) do
            local text = panel.rows[i].Text.calls.SetText[1];
            local label = row.kind .. " " .. tostring(row.id) .. " " .. tostring(row.member);
            check(type(text) == "string" and text ~= "", label .. " says " .. tostring(text));
            check(not seen[text] or row.kind ~= "check", label .. " says what another row says: " .. text);
            seen[text] = true;
            if (row.kind == "choice") then
                local radios = panel.rows[i].Control.Dropdown.radios;
                check(#radios == #row.values, label .. " offers " .. #radios .. " of " .. #row.values);
                for _, radio in ipairs(radios) do
                    check(type(radio.label) == "string" and radio.label ~= "", label .. " offers a value without words");
                end
            end
        end
        check(seen["Grid2 title"] and seen["VuhDo title"], "an installed pack is not listed by its title");
    end);

    test("the rows are made once and each draw shows the values there are", function()
        Start();
        local panel, dispatched, Frame, Draw = Drawn();
        local first = panel.rows[1];
        check(Frame("selfCast").Checkbox.checked == true and Frame("blizzardFrames", "raid").Checkbox.checked == true, "a box does not show its default");
        check(Frame("hoverCastMode").Control.Dropdown:Text() == L["POINTED_UNIT_CAST_FRAMES"], "the dropdown shows another value");
        check(Frame("stateDriverPeriod").Control.Slider.value == 0.2 and Frame("stateDriverPeriod").Control.text == "0.2", "the slider shows another value");
        check(Frame("stateDriverPeriod").Control.range[3] == 20, "the slider has " .. Frame("stateDriverPeriod").Control.range[3] .. " steps");
        check(panel.ReloadButton.calls.SetEnabled[1] == false, "a reload is offered with nothing to reload for");

        SetOption("selfCast", false);
        SetOption("hoverCastMode", "mouseover");
        SetOption("giveBackOnReplacedBar", true);
        SetOption("stateDriverPeriod", 0.05);
        SetOption("blizzardFrames", false, "raid");
        Draw();
        check(panel.rows[1] == first, "the rows were made again");
        check(Frame("selfCast").Checkbox.checked == false and Frame("focusCast").Checkbox.checked == true
            and Frame("blizzardFrames", "raid").Checkbox.checked == false, "the boxes do not follow");
        local hover = Frame("hoverCastMode").Control;
        check(hover.Dropdown:Text() == L["POINTED_UNIT_CAST_MOUSEOVER"] and hover.steppedAt == hover.Dropdown:Text(), "the dropdown or its steppers do not follow");
        check(Frame("actionButtonKeys").Control.Dropdown:Text() == string.format(L["GIVE_BACK_BOTH"], L["CONDITION_BARTAKEOVER_REPLACED"], L["GIVE_BACK_PET_BATTLES"]),
            "the action button dropdown shows " .. tostring(Frame("actionButtonKeys").Control.Dropdown:Text()));
        check(Frame("stateDriverPeriod").Control.Slider.value == 0.05 and Frame("stateDriverPeriod").Control.text == "0.05", "the slider does not follow");
        check(panel.ReloadButton.calls.SetEnabled[1] == true, "no reload is offered");
        check(#dispatched == 0, "a draw sent " .. tostring(dispatched[1] and dispatched[1].type));
    end);

    --- The one command sent since the last call, as "id member value", or what else there was.
    local function Taken(dispatched)
        local texts = {};
        for i, command in ipairs(dispatched) do
            texts[i] = string.format("%s %s %s %s", command.type, tostring(command.id), tostring(command.member), tostring(command.value));
            dispatched[i] = nil;
        end
        return table.concat(texts, "; ");
    end

    test("a box, a choice and a stepper send the change and show nothing of their own", function()
        Start();
        local _, dispatched, Frame = Drawn();
        Frame("blizzardFrames", "raid").Checkbox:Click();
        check(Taken(dispatched) == "ChangeSetting blizzardFrames raid false", "the box");
        Frame("selfCast").Tooltip.scripts.OnMouseUp();
        check(Taken(dispatched) == "ChangeSetting selfCast nil false", "a press on the row of the box");
        local dropdown = Frame("giveBackWhenNoActionRuns").Control.Dropdown;
        local was = dropdown:Text();
        check(was == L["GIVE_BACK_NO_ACTION_RUNS_NOTHING"], "the premise: it shows " .. tostring(was));
        dropdown.radios[1].onSelect();
        check(Taken(dispatched) == "ChangeSetting giveBackWhenNoActionRuns nil true", "the choice");
        check(dropdown:Text() == was, "the dropdown moved ahead of the model");
        Frame("stateDriverPeriod").Control.Slider:SetValue(0.19);
        check(Taken(dispatched) == "ChangeSetting stateDriverPeriod nil 0.19", "the stepper");
        check(GetOption("selfCast") == true and GetOption("stateDriverPeriod") == 0.2, "a control wrote an option");
    end);

    test("a drag of the slider is sent once, where the mouse lets go, and no draw moves the slider under it", function()
        Start();
        local _, dispatched, Frame, Draw = Drawn();
        local control = Frame("stateDriverPeriod").Control;
        local slider = control.Slider;
        slider.scripts.OnMouseDown(slider);
        slider:SetValue(0);
        slider:SetValue(0.05);
        check(Taken(dispatched) == "", "the drag was sent on its way");
        Draw();
        check(slider.value == 0.05, "a draw pulled the slider to " .. slider.value);
        slider.scripts.OnMouseUp(slider);
        check(Taken(dispatched) == "ChangeSetting stateDriverPeriod nil 0.05", "the end of the drag");
        Draw();
        check(slider.value == 0.2, "let go, it does not show what the model holds");

        -- A window closed under a held button.
        slider.scripts.OnMouseDown(slider);
        slider:SetValue(0.1);
        slider.scripts.OnHide(slider);
        Draw();
        check(slider.value == 0.2, "shown again, it is still held");
        check(Taken(dispatched) == "", "a drag nobody ended was sent");
    end);

    test("what a row says of the game's settings is what the game has now", function()
        Start();
        local _, _, Frame, Draw = Drawn();
        local cvars = shim.world.cvars;
        local click = Frame("unitframeUseMouseDown").Control.Dropdown;
        local held = cvars.ActionButtonUseKeyDown;
        cvars.ActionButtonUseKeyDown = false;
        Draw();
        check(click:Text() == "Game Setting (Released)", "off, it says " .. tostring(click:Text()));
        cvars.ActionButtonUseKeyDown = true;
        Draw();
        check(click:Text() == "Game Setting (Pressed)", "on, it says " .. tostring(click:Text()));
        cvars.ActionButtonUseKeyDown = held;

        local clicks = shim.world.modifiedClicks;
        local was = clicks.SELFCAST;
        for key, name in pairs({ CTRL = CTRL_KEY, ALT = ALT_KEY, SHIFT = SHIFT_KEY, NONE = NONE_KEY }) do
            clicks.SELFCAST = key;
            check(Tooltip(Frame("selfCast").Tooltip):find(name, 1, true), key .. " is not named in the tooltip");
        end
        clicks.SELFCAST = was;
    end);

    test("a choice's tooltip says what each value does, and a unit frame's that it waits for a reload", function()
        Start();
        local _, _, Frame = Drawn();
        local text = Tooltip(Frame("actionButtonKeys").Tooltip);
        for _, key in ipairs({ "GIVE_BACK_ACTION_BUTTON_KEYS_DESC", "GIVE_BACK_REPLACED_BAR_DESC", "GIVE_BACK_PET_BATTLES_DESC", "GIVE_BACK_BOTH_DESC",
            "GIVE_BACK_ACTION_BUTTON_KEYS_NEVER_DESC" }) do
            check(text:find(L[key], 1, true), key .. " is not in it");
        end
        check(Tooltip(Frame("actionButtonKeys").Control.Dropdown) == text, "the dropdown says something else than its row");
        for _, frame in ipairs({ Frame("blizzardFrames", "raid"), Frame("addonFrames", "Grid2"), Frame("otherAddonFrames") }) do
            check(Tooltip(frame.Tooltip):find(REQUIRES_RELOAD, 1, true), "a unit frame row does not say it waits for a reload");
        end
    end);

    test("a link opens its page, and the buttons send what they say", function()
        Start();
        local panel, dispatched = Drawn();
        local pages = {};
        for i, row in ipairs(Views.Settings.View(store.model).rows) do
            if (row.kind == "link") then
                local frame = panel.rows[i];
                check(frame.Text.calls.SetText[1]:find(DebindUI.Help.TitleOf(row.page), 1, true), row.page .. " is not named");
                frame.Tooltip.scripts.OnMouseUp(frame.Tooltip, "LeftButton", false);
                check(#dispatched == 0, "a press let go outside the row was taken");
                frame.Tooltip.scripts.OnMouseUp(frame.Tooltip, "LeftButton", true);
                check(dispatched[1].type == "ToggleHelp" and dispatched[1].name == row.page, row.page .. " was not asked for");
                pages[#pages + 1] = row.page;
                dispatched[1] = nil;
            end
        end
        check(table.concat(pages, " ") == "hover-cast targeting keys-given-back", table.concat(pages, " "));
        panel.BackButton.scripts.OnClick();
        check(dispatched[1].type == "ToggleSettings", "Back sent " .. dispatched[1].type);
        panel.DefaultsButton.scripts.OnClick();
        check(dispatched[2].type == "AskPopup" and dispatched[2].kind == "resetSettings", "Defaults sent " .. dispatched[2].type);
    end);

    test("only the game's setting the screen shows is passed on", function()
        local panel, dispatched = NewPanel();
        panel:OnEvent("CVAR_UPDATE", "nameplateShowAll");
        check(#dispatched == 0, "another setting was passed on");
        panel:OnEvent("CVAR_UPDATE", "ActionButtonUseKeyDown");
        check(dispatched[1] and dispatched[1].type == "GameSettingsChanged", "it was not passed on");
    end);

    return T;
end
