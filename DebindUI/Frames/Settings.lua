local _, DebindUI = ...;

-- The settings screen drawn: the rows Views.Settings names, each with the value it holds. A control sends the
-- value it was given and changes nothing itself; what it shows is what the next draw says (Model/Settings.lua).
--
-- **SettingsTooltip and Settings.InitTooltip are the client's, and nothing else of its settings window is
-- called.** They fill the frame they are handed; registering a setting would put a table of ours among those its
-- options window reads.

local PAD_VERTICAL, PAD_LEFT, SPACING, INDENT = 10, 25, 9, 15;
local LABEL_X = 37;

-- Wide enough for the longest choice there is, "Replaced Action Bar and Pet Battles".
local DROPDOWN_WIDTH = 300;

local CVAR_CAST_ON_KEY_DOWN = "ActionButtonUseKeyDown";

--------------------------------------------------------------------------------
-- What a row says
--------------------------------------------------------------------------------

-- The key the game has for `command` right now, named the way its own dropdown names it
-- (Settings.CreateModifiedClickOptions). Setting Self Cast to None or Auto writes "NONE" here.
local function ModifiedClickName(command)
	local names = { ALT = ALT_KEY, CTRL = CTRL_KEY, SHIFT = SHIFT_KEY };
	return names[GetModifiedClick(command)] or NONE_KEY;
end

-- `label` is the client's name for the key, the checkbox's own, which every sentence here names it by.
local function CastKeyWords(label, desc, current, command)
	local L = DebindUI.Core.L;
	return { label = label, tooltip = function()
		return format(L[desc], label) .. "|n|n"
			.. format(L[current], label, HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(ModifiedClickName(command)))
			.. "|n" .. L["CAST_KEY_CHANGE_IN_GAME_OPTIONS"];
	end };
end

-- By a row's `id`: `label`, `tooltip`, and for a choice `choices`, the same two for each value. One the game can
-- change while the screen is up is a function, asked each time it is read.
local WORDS = {
	casting = function(L)
		return { label = L["CASTING"] };
	end,
	selfCast = function()
		return CastKeyWords(AUTO_SELF_CAST_KEY_TEXT, "SELF_CAST_KEY_DESC", "CURRENT_SELF_CAST_KEY", "SELFCAST");
	end,
	focusCast = function()
		return CastKeyWords(FOCUS_CAST_KEY_TEXT, "FOCUS_CAST_KEY_DESC", "CURRENT_FOCUS_CAST_KEY", "FOCUSCAST");
	end,
	hoverCastMode = function(L)
		return { label = L["POINTED_UNIT_CAST"], tooltip = L["POINTED_UNIT_CAST_DESC"], choices = {
			unitframe = { label = L["POINTED_UNIT_CAST_FRAMES"], tooltip = L["POINTED_UNIT_CAST_FRAMES_DESC"] },
			mouseover = { label = L["POINTED_UNIT_CAST_MOUSEOVER"], tooltip = L["POINTED_UNIT_CAST_MOUSEOVER_DESC"] },
		} };
	end,
	keysGivenBack = function(L)
		return { label = L["GIVE_BACK_KEYS"] };
	end,
	giveBackWhenNoActionRuns = function(L)
		return { label = L["GIVE_BACK_NO_ACTION_RUNS"], tooltip = L["GIVE_BACK_NO_ACTION_RUNS_DESC"], choices = {
			[true] = { label = L["GIVE_BACK_NO_ACTION_RUNS_GIVE_BACK"], tooltip = L["GIVE_BACK_NO_ACTION_RUNS_GIVE_BACK_DESC"] },
			[false] = { label = L["GIVE_BACK_NO_ACTION_RUNS_NOTHING"], tooltip = L["GIVE_BACK_NO_ACTION_RUNS_NOTHING_DESC"] },
		} };
	end,
	actionButtonKeys = function(L)
		local replacedBar, petBattles = L["CONDITION_BARTAKEOVER_REPLACED"], L["GIVE_BACK_PET_BATTLES"];
		return { label = L["GIVE_BACK_ACTION_BUTTON_KEYS"], tooltip = L["GIVE_BACK_ACTION_BUTTON_KEYS_DESC"], choices = {
			replacedBar = { label = replacedBar, tooltip = L["GIVE_BACK_REPLACED_BAR_DESC"] },
			petBattles = { label = petBattles, tooltip = L["GIVE_BACK_PET_BATTLES_DESC"] },
			both = { label = format(L["GIVE_BACK_BOTH"], replacedBar, petBattles), tooltip = L["GIVE_BACK_BOTH_DESC"] },
			never = { label = L["GIVE_BACK_ACTION_BUTTON_KEYS_NEVER"], tooltip = L["GIVE_BACK_ACTION_BUTTON_KEYS_NEVER_DESC"] },
		} };
	end,
	giveBackInBindingContext = function(L)
		return { label = L["GIVE_BACK_HOUSE_EDITOR_KEYS"], tooltip = L["GIVE_BACK_HOUSE_EDITOR_KEYS_DESC"] };
	end,
	-- The heading over the units and each of them: the sentence is the heading's, and a unit's tooltip its name.
	excludePlayer = function(L, row)
		if (row.member == nil) then
			return { label = L["SPECIAL_UNITS"], tooltip = L["EXCLUDE_PLAYER_DESC"] };
		end
		return { label = DebindUI.ActionText.UNIT_LABELS[row.member].name };
	end,
	unitFrames = function(L)
		return { label = L["UNIT_FRAME_SUPPORT"] };
	end,
	unitframeUseMouseDown = function(L)
		return { label = L["UNITFRAME_CLICK_EDGE"], tooltip = L["UNITFRAME_CLICK_EDGE_DESC"], choices = {
			game = { label = function()
				return format("%s (%s)", L["UNITFRAME_CLICK_EDGE_GAME"],
					GetCVarBool(CVAR_CAST_ON_KEY_DOWN) and L["UNITFRAME_CLICK_EDGE_DOWN"] or L["UNITFRAME_CLICK_EDGE_UP"]);
			end },
			down = { label = L["UNITFRAME_CLICK_EDGE_DOWN"] },
			up = { label = L["UNITFRAME_CLICK_EDGE_UP"] },
		} };
	end,
	blizzardFrames = function(L, row)
		if (row.member == nil) then
			return { label = L["FRAME_BLACKLIST_BLIZZARD"] };
		end
		return { label = L["BLIZZARD_UNIT_FRAMES_" .. strupper(row.member)], tooltip = REQUIRES_RELOAD };
	end,
	addonFrames = function(L, row)
		if (row.member == nil) then
			return { label = L["FRAME_BLACKLIST_ADDONS"] };
		end
		return { label = row.label, tooltip = REQUIRES_RELOAD };
	end,
	otherAddonFrames = function(L)
		return { label = L["LEAVE_OTHER_ADDON_FRAMES"], tooltip = REQUIRES_RELOAD };
	end,
	miscellaneous = function()
		return { label = MISCELLANEOUS };
	end,
	switchMessages = function(L)
		return { label = L["SWITCH_MESSAGES"], tooltip = L["SWITCH_MESSAGES_DESC"] };
	end,
	stateDriverPeriod = function(L)
		return { label = L["STATE_DRIVER_UPDATE_THROTTLE"], tooltip = format(L["STATE_DRIVER_UPDATE_THROTTLE_DESC"], L["TYPE_COMMAND"]) };
	end,
};

local function Said(text)
	if (type(text) == "function") then
		return text();
	end
	return text;
end

local function WordsOf(row)
	if (row.kind == "link") then
		return { label = DebindUI.HelpLinkText(DebindUI.Help.TitleOf(row.page)) };
	end
	local words = WORDS[row.id];
	if (words == nil) then
		error("DebindUI: the settings row " .. tostring(row.id) .. " has no words", 0);
	end
	return words(DebindUI.Core.L, row);
end

-- The label and what it means, and under it what each choice does, those that say.
local function TooltipOf(row, words)
	return function()
		Settings.InitTooltip(words.label, Said(words.tooltip));
		for _, value in ipairs(words.choices and row.values or {}) do
			local choice = words.choices[value];
			if (choice.tooltip) then
				GameTooltip_AddBlankLineToTooltip(SettingsTooltip);
				GameTooltip_AddDisabledLine(SettingsTooltip, format("%s: %s",
					HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(Said(choice.label)), NORMAL_FONT_COLOR:WrapTextInColorCode(choice.tooltip)));
			end
		end
	end;
end

--------------------------------------------------------------------------------
-- The rows
--------------------------------------------------------------------------------

-- Each is made once, by Init(row, words, dispatch), and drawn by Apply(row), which a row that holds no value
-- goes without. `dispatch` sends a command to the store.

local function ChangeOf(row, dispatch)
	return function(value)
		dispatch({ type = "ChangeSetting", id = row.id, member = row.member, value = value });
	end;
end

local function InitLabelled(self, row, words)
	self.Text:SetText(words.label);
	if (row.indent) then
		self.Text:SetPoint("LEFT", LABEL_X + INDENT, 0);
	end
	local tooltip = TooltipOf(row, words);
	self.Tooltip:SetTooltipFunc(tooltip);
	return tooltip;
end

DebindUISettingsHeaderMixin = {};

function DebindUISettingsHeaderMixin:Init(row, words)
	self.Text:SetText(words.label);
	if (words.tooltip) then
		self.Tooltip:SetTooltipFunc(TooltipOf(row, words));
		self.Tooltip:Show();
	end
end

DebindUISettingsGroupMixin = {};

function DebindUISettingsGroupMixin:Init(_, words)
	self.Text:SetText(words.label);
end

DebindUISettingsLinkMixin = {};

function DebindUISettingsLinkMixin:Init(row, words, dispatch)
	self.Text:SetText(words.label);
	self.Tooltip:SetScript("OnMouseUp", function(_, _, upInside)
		if (upInside) then
			dispatch({ type = "ToggleHelp", name = row.page });
		end
	end);
end

DebindUISettingsCheckMixin = {};

function DebindUISettingsCheckMixin:Init(row, words, dispatch)
	local change = ChangeOf(row, dispatch);
	local checkbox = self.Checkbox;
	checkbox:Init(row.value, InitLabelled(self, row, words));
	checkbox:RegisterCallback(SettingsCheckboxMixin.Event.OnValueChanged, function(_, value)
		PlaySound(value and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF);
		change(value);
	end, self);
	self.Tooltip:SetScript("OnMouseUp", function()
		checkbox:Click();
	end);
end

function DebindUISettingsCheckMixin:Apply(row)
	self.Checkbox:SetChecked(row.value);
end

DebindUISettingsChoiceMixin = {};

function DebindUISettingsChoiceMixin:Init(row, words, dispatch)
	local change = ChangeOf(row, dispatch);
	local dropdown = self.Control.Dropdown;
	self.value = row.value;
	dropdown:SetWidth(DROPDOWN_WIDTH);
	dropdown:SetupMenu(function(_, root)
		for _, value in ipairs(row.values) do
			root:CreateHighlightRadio(Said(words.choices[value].label), function()
				return self.value == value;
			end, function()
				change(value);
			end);
		end
	end);
	local tooltip = InitLabelled(self, row, words);
	-- The dropdown stands over the row's own hover frame and takes the mouse. Its scripts are its look's too.
	Mixin(dropdown, DefaultTooltipMixin);
	dropdown:SetTooltipFunc(tooltip);
	dropdown:SetDefaultTooltipAnchors();
	dropdown:SetScript("OnEnter", function()
		ButtonStateBehaviorMixin.OnEnter(dropdown);
		DefaultTooltipMixin.OnEnter(dropdown);
	end);
	dropdown:SetScript("OnLeave", function()
		ButtonStateBehaviorMixin.OnLeave(dropdown);
		DefaultTooltipMixin.OnLeave(dropdown);
	end);
end

-- The menu is made again at each draw: the label of a choice can follow a setting of the game's, and the text
-- on the button is read off the menu. The steppers are told here: a pick made by one of them, or by the mouse
-- wheel, has no menu to answer it (DropdownButtonMixin:Pick), and leaves both as they were.
function DebindUISettingsChoiceMixin:Apply(row)
	local control = self.Control;
	self.value = row.value;
	control.Dropdown:GenerateMenu();
	control:SetSteppersShown(control.Dropdown:HasAnyRadioDescriptions());
	control:UpdateSteppers();
end

DebindUISettingsSliderMixin = {};

local function SliderText(value)
	return (format("%.2f", value):gsub("%.?0+$", ""));
end

-- **A drag is sent where the mouse lets go.** One down to 0.05 passes 0 on the way, and so can a press on the
-- track before the drag that follows it; sent as it moves, the state driver would be written 0, taking every
-- event off the manager and putting them back a moment later, for a value the reader never chose. The two
-- steppers are no press on the slider and are sent as they move it.
function DebindUISettingsSliderMixin:Init(row, words, dispatch)
	local change = ChangeOf(row, dispatch);
	local control = self.Control;
	local slider = control.Slider;
	local tooltip = InitLabelled(self, row, words);
	-- As the client's own slider row has it (SettingsSliderControlMixin:OnLoad): the slider stands over the row's
	-- hover frame and takes the mouse.
	Mixin(slider, DefaultTooltipMixin);
	slider:InitDefaultTooltipScriptHandlers();
	slider:SetCustomTooltipAnchoring(slider, "ANCHOR_RIGHT", 20, 0);
	slider:SetTooltipFunc(tooltip);
	local right = MinimalSliderWithSteppersMixin.Label.Right;
	self.formatters = { [right] = CreateMinimalSliderFormatter(right, SliderText) };
	slider:HookScript("OnMouseDown", function()
		self.pressed = true;
	end);
	slider:HookScript("OnMouseUp", function()
		self.pressed = false;
		change(slider:GetValue());
	end);
	-- A window closed under a held button sends no mouse up.
	slider:HookScript("OnHide", function()
		self.pressed = false;
	end);
	control:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
		if (not (self.pressed or self.applying)) then
			change(value);
		end
	end, self);
end

-- Not while it is held: a draw for something else would pull the thumb from under the cursor.
function DebindUISettingsSliderMixin:Apply(row)
	if (self.pressed) then
		return;
	end
	-- The control's Init moves the slider, which says so as it does for the reader's hand.
	self.applying = true;
	self.Control:Init(row.value, row.min, row.max, floor((row.max - row.min) / row.step + 0.5), self.formatters);
	self.applying = nil;
end

--------------------------------------------------------------------------------
-- The screen
--------------------------------------------------------------------------------

local TEMPLATES = {
	header = "DebindUISettingsHeaderTemplate",
	group = "DebindUISettingsGroupTemplate",
	link = "DebindUISettingsLinkTemplate",
	check = "DebindUISettingsCheckTemplate",
	choice = "DebindUISettingsChoiceTemplate",
	slider = "DebindUISettingsSliderTemplate",
};

DebindUISettingsPanelMixin = {};

function DebindUISettingsPanelMixin:OnLoad()
	self.Background:SetFrameLevel(0);
	self.BackButton:SetText(BACK);
	self.BackButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleSettings" });
	end);
	self.ReloadButton:SetText(RELOADUI);
	self.ReloadButton:SetScript("OnClick", function()
		ReloadUI();
	end);
	self.DefaultsButton:SetText(SETTINGS_DEFAULTS);
	self.DefaultsButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "AskPopup", kind = "resetSettings" });
	end);
end

-- The rows are drawn on a frame inside the panel: DrawWhileShown takes the OnShow and OnHide of the frame it
-- is given, and the panel's own are the event's.
function DebindUISettingsPanelMixin:Bind(store)
	self.store = store;
	self:SetScript("OnShow", function()
		self:RegisterEvent("CVAR_UPDATE");
	end);
	self:SetScript("OnHide", function()
		self:UnregisterEvent("CVAR_UPDATE");
	end);
	DebindUI.DrawWhileShown(self.Inset, store, DebindUI.Views.Settings, function(view)
		self:Apply(view);
	end);
end

function DebindUISettingsPanelMixin:OnEvent(_, name)
	if (name == CVAR_CAST_ON_KEY_DOWN) then
		DebindUI.Inputs.SendGameSettingsChanged(self.store);
	end
end

-- The same rows in the same places at every draw (Settings.View), so they are made once and stay.
function DebindUISettingsPanelMixin:BuildRows(rows)
	local content = self.Inset.ScrollFrame.Content;
	local function dispatch(command)
		self.store:Dispatch(command);
	end
	local y = PAD_VERTICAL;
	self.rows = {};
	for i, row in ipairs(rows) do
		local frame = CreateFrame("Frame", nil, content, TEMPLATES[row.kind]);
		frame:SetPoint("TOPLEFT", PAD_LEFT, -y);
		frame:SetPoint("TOPRIGHT", 0, -y);
		y = y + frame:GetHeight() + SPACING;
		frame:Init(row, WordsOf(row), dispatch);
		self.rows[i] = frame;
	end
	content:SetHeight(y - SPACING + PAD_VERTICAL);
end

function DebindUISettingsPanelMixin:Apply(view)
	if (self.rows == nil) then
		self:BuildRows(view.rows);
	end
	for i, row in ipairs(view.rows) do
		local frame = self.rows[i];
		if (frame.Apply) then
			frame:Apply(row);
		end
	end
	self.ReloadButton:SetEnabled(view.reload);
end
