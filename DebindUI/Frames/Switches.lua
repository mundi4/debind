local _, DebindUI = ...;

local HideTooltipOf = DebindUI.HideTooltipOf;

-- One row of the switch list: its name, and what it is here. A switch you turn on and off yourself says
-- On or Off beside the name; the other two answers say so in words on the right.
DebindUISwitchRowMixin = {};

function DebindUISwitchRowMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

function DebindUISwitchRowMixin:OnLoad()
	local button = self.Toggle;
	button:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "toggle");
	end);
	button:SetScript("OnEnter", function()
		self:ShowToggleTooltip();
	end);
	button:SetScript("OnLeave", GameTooltip_Hide);
end

-- What the tooltip says is the row's locked, which Apply keeps: the state the button is disabled by,
-- and not a second reading of the client. A fight is the only thing that locks it (Switches.Allows;
-- the bind mode cannot be on while this panel is up), so locked is worded as one. A second rule that
-- locks it needs its reason carried to here.
function DebindUISwitchRowMixin:ShowToggleTooltip()
	local L = DebindUI.Core.L;
	GameTooltip:SetOwner(self.Toggle, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, self.switchName);
	if (self.locked) then
		GameTooltip_AddErrorLine(GameTooltip, L["SWITCH_TOGGLE_IN_COMBAT"]);
	else
		GameTooltip_AddInstructionLine(GameTooltip, L["SWITCH_TOGGLE_INSTRUCTION"]);
	end
	GameTooltip:Show();
end

-- What the row is for, in a sentence of counts: the switch (and, worked out by an expression, the expression)
-- and then how much of this character it touches and how far it reaches. The list of the places is the right
-- column's. Built when the cursor comes on and again when the row is drawn under it, from the summary the row
-- was given (Switches.Summary), which reads the usage the list is built from.
local ACCOUNT_INDENT = "   ";

function DebindUISwitchRowMixin:ShowTooltip()
	local summary = self.summary();
	if (summary == nil) then
		HideTooltipOf(self);
		return;
	end
	local Core = DebindUI.Core;
	local L, ActionText = Core.L, DebindUI.ActionText;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, summary.name);
	if (summary.expr ~= nil) then
		if (summary.expr ~= "") then
			GameTooltip_AddNormalLine(GameTooltip, summary.expr);
		end
		-- The name, because the line above is a row of conditions and nothing in it looks any different once one
		-- of them stops meaning anything: no action carries this reference, so nothing else on screen is marked.
		if (summary.undefined ~= nil) then
			local code = Core.Constants.BINDING_ISSUE_UNDEFINED_SWITCH;
			GameTooltip_AddColoredLine(GameTooltip, ActionText.IssueSentence(code, summary.undefined), ActionText.IssueColor(code), true);
		end
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip);
	if (summary.unused) then
		GameTooltip_AddNormalLine(GameTooltip, L["SWITCH_USAGE_EMPTY"]);
		GameTooltip:Show();
		return;
	end
	-- Label left and number right: the numbers are a column to compare, and one baked into a sentence lands
	-- wherever each translation ends.
	GameTooltip_AddColoredDoubleLine(GameTooltip, L["SWITCH_USAGE_HERE"], summary.here, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
	GameTooltip_AddColoredDoubleLine(GameTooltip, L["SWITCH_USAGE_EXPRS"], summary.exprs, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
	GameTooltip_AddColoredDoubleLine(GameTooltip, L["SWITCH_USAGE_PENDING"], summary.pending, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
	-- The rows under them count the same references again: the lines above are how much of this character the
	-- switch touches, these are how far it reaches at all.
	if (#summary.account > 0) then
		GameTooltip_AddBlankLineToTooltip(GameTooltip);
		GameTooltip_AddNormalLine(GameTooltip, L["SWITCH_USAGE_ACCOUNT"]);
		for _, row in ipairs(summary.account) do
			GameTooltip_AddColoredDoubleLine(GameTooltip, ACCOUNT_INDENT .. ActionText.OwnerColor(row.colorKey):WrapTextInColorCode(row.label),
				row.actions + row.exprs, HIGHLIGHT_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
		end
	end
	GameTooltip:Show();
end

function DebindUISwitchRowMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUISwitchRowMixin:OnLeave()
	HideTooltipOf(self);
end

-- Compared with what this frame was last given, so a row applied again with the same values writes nothing.
function DebindUISwitchRowMixin:Apply(row)
	local Core = DebindUI.Core;
	local L, modes = Core.L, Core.Constants.SWITCH_MODES;
	local name, status;
	self.summary = row.summary;
	-- switchName, locked and toggleText are written by this method alone, so they say what the button is.
	local button = self.Toggle;
	-- The tooltip is on screen if the cursor is on the button when this runs: a fight that starts, or a
	-- row that is given another switch, under a cursor that has not moved.
	local retip = false;
	if (row.name ~= self.switchName) then
		self.switchName = row.name;
		retip = true;
	end
	if (row.locked ~= self.locked) then
		self.locked = row.locked;
		button:SetEnabled(not row.locked);
		retip = true;
	end
	local toggleText = row.mode == modes.MANUAL and (row.on and L["SWITCH_TURN_OFF"] or L["SWITCH_TURN_ON"]) or nil;
	if (toggleText ~= self.toggleText) then
		self.toggleText = toggleText;
		button:SetShown(toggleText ~= nil);
		if (toggleText ~= nil) then
			button:SetText(toggleText);
		end
	end
	if (retip and GameTooltip:IsOwned(button)) then
		-- A hidden button gets no OnLeave, so a tooltip left on it would stay.
		if (toggleText == nil) then
			GameTooltip:Hide();
		else
			self:ShowToggleTooltip();
		end
	end
	if (row.mode == modes.MANUAL) then
		name = row.name .. "  " .. HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(row.on and L["SWITCH_ON"] or L["SWITCH_OFF"]);
	else
		name = row.name;
		status = row.mode == modes.EXPR and L["SWITCH_AUTOMATIC"] or L["SWITCH_IGNORED"];
	end
	if (name ~= self.nameText) then
		self.nameText = name;
		self.Name:SetText(name);
	end
	if (status ~= self.statusText) then
		local hadStatus = self.statusText ~= nil;
		self.statusText = status;
		self.Status:SetShown(status ~= nil);
		if (status ~= nil) then
			self.Status:SetText(status);
		end
		-- The name stops where the status begins, whatever the status says; otherwise it stops short of the
		-- right edge by the room kept for a button (Switches.xml).
		if ((status ~= nil) ~= hadStatus) then
			if (status ~= nil) then
				self.Name:SetPoint("RIGHT", self.Status, "LEFT", -6, 0);
			else
				self.Name:SetPoint("RIGHT", self, "RIGHT", -92, 0);
			end
		end
	end
	if (row.picked ~= self.picked) then
		self.picked = row.picked;
		self.SelectedHighlight:SetShown(row.picked);
	end
	-- A usage that changes under a standing cursor, or a row given another switch, tells it again.
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- The top of the right column for the picked switch: its name, and what it is set to at the layer read.
-- It carries what it was last drawn for (`view`, from Switches.SettingsView), and everything the reader
-- does here acts on that switch and layer: what they pressed is what they were looking at, and not the
-- pick of the model, which can have moved since.
DebindUISwitchSettingsMixin = {};

-- The tooltip a control opens from its title and text. What the control's own script did runs first: a
-- dropdown's lights its artwork. SetMotionScriptsWhileDisabled is a Button's (SimpleButtonAPIDocumentation) and
-- an EditBox has none, so it is not asked here: whether a greyed expression box still takes the cursor is the
-- client's.
local function WireTooltip(frame, title, text)
	local priorEnter, priorLeave = frame:GetScript("OnEnter"), frame:GetScript("OnLeave");
	frame:SetScript("OnEnter", function(owner, ...)
		if (priorEnter) then
			priorEnter(owner, ...);
		end
		GameTooltip:SetOwner(owner, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, title);
		GameTooltip_AddNormalLine(GameTooltip, text);
		GameTooltip:Show();
	end);
	frame:SetScript("OnLeave", function(owner, ...)
		if (priorLeave) then
			priorLeave(owner, ...);
		end
		GameTooltip:Hide();
	end);
end

local function ExprTextColor(name)
	if (name == "issue") then
		return DebindUI.ActionText.IssueColor(DebindUI.Core.Constants.BINDING_ISSUE_UNDEFINED_SWITCH);
	elseif (name == "normal") then
		return HIGHLIGHT_FONT_COLOR;
	end
	return DISABLED_FONT_COLOR;
end

-- `dispatch` takes a command to the store. Called once, from the panel's OnLoad.
function DebindUISwitchSettingsMixin:Init(dispatch)
	local L = DebindUI.Core.L;
	self.dispatch = dispatch;
	self.NameLabel:SetText(L["SWITCH_NAME_LABEL"]);
	self.LayerLabel:SetText(L["SWITCH_LAYER_PICKER"]);
	self.ModeLabel:SetText(L["SWITCH_MODE_LABEL"]);
	self.StartLabel:SetText(L["SWITCH_START_VALUE"]);
	self.ExprLabel:SetText(L["SWITCH_EXPR_LABEL"]);
	self.HelpLink:SetPage("switch-on-or-off", function(page)
		dispatch({ type = "ToggleHelp", name = page });
	end);
	self.RenameButton:SetText(L["SWITCH_RENAME"]);
	self.RenameButton:SetScript("OnClick", function()
		dispatch({ type = "AskRenameSwitch", name = self.switchName });
	end);
	self.DeleteButton:SetText(DELETE);
	self.DeleteButton:SetScript("OnClick", function()
		dispatch({ type = "AskDeleteSwitch", name = self.switchName });
	end);
	self:InitLayerDropdown();
	self:InitAnswerDropdowns();
	self:InitExprBox();
end

-- What a control sends: the target it was drawn for, with what it chose.
function DebindUISwitchSettingsMixin:Send(command)
	command.name, command.layer = self.view.name, self.view.layer;
	self.dispatch(command);
end

-- The layers with a row, the one that decides the switch here in blue, each but the root with a small X
-- that asks to take its row away; then a submenu of the layers without one, which makes the row. Picking a
-- layer reads it and writes nothing: a list that wrote as it was walked left a row behind at every layer the
-- reader passed through. The generator runs when the menu opens, so it reads what was drawn last; the name
-- is taken then, and the menu belongs to the switch it was opened on.
function DebindUISwitchSettingsMixin:BuildLayerMenu(root)
	local view = self.view;
	if (view == nil) then
		return;
	end
	local L = DebindUI.Core.L;
	local name = view.name;
	local function LabelOf(place)
		return DebindUI.LayerNames.LayerLabel(place.tab, place.side);
	end
	for _, place in ipairs(view.layers) do
		local layerID = place.layerID;
		local label = LabelOf(place);
		if (place.winner) then
			label = BLUE_FONT_COLOR:WrapTextInColorCode(label);
		end
		local radio = root:CreateRadio(label, function()
			return self.view ~= nil and self.view.layer == layerID;
		end, function()
			self.dispatch({ type = "PickSwitchLayer", name = name, layer = layerID });
			return MenuResponse.CloseAll;
		end);
		-- The root is the row every switch answers from and cannot be taken away.
		if (not place.root) then
			radio:AddInitializer(function(button, _, menu)
				local cancelButton = MenuTemplates.AttachAutoHideCancelButton(button);
				MenuUtil.HookTooltipScripts(cancelButton, function(tooltip)
					GameTooltip_SetTitle(tooltip, L["SWITCH_OVERRIDE_REMOVE"]);
					GameTooltip_AddNormalLine(tooltip, L["SWITCH_OVERRIDE_REMOVE_DESC"]);
				end);
				-- The row's right edge: the cancel button's own anchor sits left of a gear button, and there is none.
				MenuTemplates.SetUtilityButtonAnchor(cancelButton, MenuVariants.GearButtonAnchor, button);
				MenuTemplates.SetUtilityButtonClickHandler(cancelButton, function()
					self.dispatch({ type = "AskRemoveSwitchOverride", name = name, layer = layerID });
					menu:Close();
				end);
			end);
		end
	end
	if (#view.unset > 0) then
		root:CreateDivider();
		local another = root:CreateButton(format(L["SWITCH_OVERRIDE_NEW"], CreateAtlasMarkup("editmode-new-layout-plus")));
		for _, place in ipairs(view.unset) do
			local layerID = place.layerID;
			another:CreateButton(LabelOf(place), function()
				self.dispatch({ type = "CreateSwitchOverride", name = name, layer = layerID });
				return MenuResponse.CloseAll;
			end);
		end
	end
end

function DebindUISwitchSettingsMixin:InitLayerDropdown()
	local L = DebindUI.Core.L;
	-- No SetSelectionText: the closed button shows the checked radio's own text, so the blue stays on it.
	self.LayerDropdown:SetupMenu(function(_, root)
		self:BuildLayerMenu(root);
	end);
	WireTooltip(self.LayerDropdown, L["SWITCH_LAYER_PICKER"], L["SWITCH_OVERRIDE_DESC"]);
end

-- A menu of one radio for each choice, the checked one being what the draw last put in `view`. The closed
-- button says it in `LabelOf(view)`.
function DebindUISwitchSettingsMixin:InitAnswerDropdown(dropdown, choices, checkedOf, send, labelOf)
	dropdown:SetupMenu(function(_, root)
		for _, choice in ipairs(choices) do
			local entry = root:CreateRadio(choice.label, function()
				return self.view ~= nil and checkedOf(self.view) == choice.key;
			end, function()
				send(choice.key);
				return MenuResponse.CloseAll;
			end);
			entry:SetTooltip(function(tooltip)
				GameTooltip_SetTitle(tooltip, choice.label);
				GameTooltip_AddNormalLine(tooltip, choice.desc);
			end);
		end
	end);
	dropdown:SetSelectionText(function()
		return self.view ~= nil and labelOf(checkedOf(self.view)) or nil;
	end);
end

function DebindUISwitchSettingsMixin:InitAnswerDropdowns()
	local ActionText = DebindUI.ActionText;
	self:InitAnswerDropdown(self.ModeDropdown, ActionText.SWITCH_ANSWERS, function(view)
		return view.mode;
	end, function(mode)
		self:Send({ type = "SetSwitchMode", mode = mode });
	end, ActionText.SwitchAnswerLabel);
	self:InitAnswerDropdown(self.StartDropdown, ActionText.SWITCH_STARTS, function(view)
		return view.start;
	end, function(start)
		self:Send({ type = "SetSwitchStart", start = start });
	end, ActionText.SwitchStartLabel);
end

-- **The limit is the stored text's as much as the reader's** (`SwitchExpressionLetterLimit`), and it is set
-- ahead of the text, which SetText would cut at the one before it.
local function PutStoredExpr(box, expr)
	box:SetMaxLetters(DebindUI.Core.Constants.SwitchExpressionLetterLimit(expr));
	if (box:GetText() ~= expr) then
		box:SetText(expr);
	end
end

-- The text of the box is the box's. A draw puts the stored text in only when it is not being typed in, and
-- the box carries the switch and layer it was drawn for (`exprName`, `exprLayer`): when the focus goes, by
-- Enter, a click elsewhere, or a draw that is about to give the box another target, the commit names that
-- target and not whatever the model has picked by then. ESC puts the stored text back before it lets the
-- focus go, so the commit that follows finds nothing to write.
function DebindUISwitchSettingsMixin:InitExprBox()
	local L = DebindUI.Core.L;
	local box = self.ExprBox;
	-- Counted as `CountSwitchExpressionLetters` counts: with invisible letters off, the "||" a typed "|" becomes is one.
	box:SetCountInvisibleLetters(false);
	box:SetMaxLetters(DebindUI.Core.Constants.SwitchExpressionLetterLimit(nil));
	box:SetScript("OnEnterPressed", box.ClearFocus);
	box:SetScript("OnEscapePressed", function()
		PutStoredExpr(box, box.storedExpr or "");
		box:ClearFocus();
	end);
	box:SetScript("OnEditFocusLost", function()
		if (box.exprName ~= nil) then
			self.dispatch({ type = "CommitSwitchExpr", name = box.exprName, layer = box.exprLayer, text = box:GetText() });
		end
	end);
	WireTooltip(box, L["SWITCH_EXPR_LABEL"], L["SWITCH_EDIT_VALUE_DESC"]);
end

-- A view of nil is no switch picked. Compared with what this frame was last given, so a view drawn again
-- with the same values writes nothing.
function DebindUISwitchSettingsMixin:Apply(view)
	local box = self.ExprBox;
	if (view == nil) then
		-- Hiding takes the focus off a box in the client as well; done here so that the commit does not wait on
		-- that, and goes to the target the box was drawn for. The commit is only queued by the store: nothing
		-- is written inside this draw, and the handler reads the box and not `self.view`. With no switch shown
		-- the box has no target, and the next draw gives it one.
		box:ClearFocus();
		box.exprName, box.exprLayer, box.storedExpr = nil, nil, nil;
		self.view, self.switchName = nil, nil;
		self:SetShown(false);
		return;
	end
	local previous = self.view;
	self.view = view;
	if (view.name ~= self.switchName) then
		self.switchName = view.name;
		self.NameText:SetText(view.name);
	end

	-- The closed buttons say what is checked, which a menu only refreshes when it is made again.
	local layersKey = view.layer .. ":" .. #view.layers;
	for _, place in ipairs(view.layers) do
		layersKey = layersKey .. "," .. place.layerID .. (place.winner and "*" or "");
	end
	if (layersKey ~= self.layersKey) then
		self.layersKey = layersKey;
		self.LayerDropdown:GenerateMenu();
	end
	if (previous == nil or previous.mode ~= view.mode) then
		self.ModeDropdown:GenerateMenu();
	end
	if (previous == nil or previous.start ~= view.start) then
		self.StartDropdown:GenerateMenu();
	end

	-- Both the starting value and the expression stand whichever answer is picked, the one that is not
	-- answering greyed: they are kept when another answer is chosen, and hiding one would put it back at
	-- a press the reader has not seen since they typed it.
	self.StartDropdown:SetEnabled(view.startEnabled);
	self.StartLabel:SetTextColor((view.startEnabled and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB());
	self.ExprLabel:SetTextColor((view.exprEnabled and NORMAL_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB());

	if (box.exprName ~= view.name or box.exprLayer ~= view.layer) then
		-- Another target: what is typed belongs to the old one, which the commit this causes is sent to. The
		-- store only queues it (the write runs in the next flush, not inside this draw), and the handler
		-- reads the box's target and text, which are still the old ones until the next line.
		box:ClearFocus();
		box.exprName, box.exprLayer = view.name, view.layer;
		PutStoredExpr(box, view.expr);
	elseif (not box:HasFocus()) then
		PutStoredExpr(box, view.expr);
	end
	box.storedExpr = view.expr;
	box:SetEnabled(view.exprEnabled);
	box:SetTextColor(ExprTextColor(view.exprColor):GetRGB());
	self:SetShown(true);
end

-- One of this character's actions in the Where Used list. Name and icon are the action row's
-- (DebindUIActionRowMixin, which this stands over); the second line is the layer it is in, in grey, which the
-- Overview's own row leaves empty since the reader knows the layer there. Not the Overview's tooltip, which is
-- the whole account of an action: the reader is not deciding anything about it here, they are on their way
-- to it. A left click and no menu, since a menu holding one item costs two presses for it.
DebindUISwitchPlaceMixin = {};

function DebindUISwitchPlaceMixin:ShowTooltip()
	GameTooltip:SetOwner(self, self.tooltipAnchor);
	GameTooltip_SetTitle(GameTooltip, self.row.name);
	GameTooltip_AddBlankLineToTooltip(GameTooltip);
	GameTooltip_AddInstructionLine(GameTooltip, DebindUI.Core.L["SWITCH_USAGE_GOTO"]);
	GameTooltip:Show();
end

function DebindUISwitchPlaceMixin:OnLeave()
	HideTooltipOf(self);
end

function DebindUISwitchPlaceMixin:Apply(row)
	local layerText = GRAY_FONT_COLOR:WrapTextInColorCode(DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(row.layerID)));
	if (layerText ~= self.layerText) then
		self.layerText = layerText;
		self.LayerText:SetText(layerText);
	end
	DebindUIActionRowMixin.Apply(self, row);
end

-- A name and a number in the Where Used list: one place the account has the switch written down, or one
-- other switch whose expression names it. The tooltip of a tally row says what the row has no room for (the
-- realm above all, since a name is not unique across an account), how its number divides, and whether the
-- reader can get at what it counts, which the rows stopped saying by standing together. An expression row
-- has one only where the column cut its name off.
DebindUISwitchUsageRowMixin = {};

function DebindUISwitchUsageRowMixin:ShowTooltip()
	local row = self.row;
	local isTally = row.kind == "count";
	if (not isTally and not self.Name:IsTruncated()) then
		HideTooltipOf(self);
		return;
	end
	local L = DebindUI.Core.L;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, self.Name:GetText());
	if (isTally) then
		local identity = row.identity;
		if (identity ~= nil) then
			if (identity.realm ~= nil) then
				GameTooltip_AddNormalLine(GameTooltip, identity.realm);
			end
			if (identity.level ~= nil) then
				GameTooltip_AddColoredDoubleLine(GameTooltip, LEVEL, identity.level, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
			end
		end
		-- The two halves of the number beside the row, which is the only place they come apart: an action
		-- waiting on the switch and another switch computed from it are both written here, and the row adds them.
		GameTooltip_AddColoredDoubleLine(GameTooltip, L["SWITCH_USAGE_ACTIONS"], row.actions, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
		GameTooltip_AddColoredDoubleLine(GameTooltip, L["SWITCH_USAGE_EXPRS"], row.exprs, NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR);
		GameTooltip_AddBlankLineToTooltip(GameTooltip);
		GameTooltip_AddNormalLine(GameTooltip, L[row.reach and "SWITCH_USAGE_OPENABLE" or "SWITCH_USAGE_LOG_IN"]);
	end
	GameTooltip:Show();
end

function DebindUISwitchUsageRowMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUISwitchUsageRowMixin:OnLeave()
	HideTooltipOf(self);
end

-- Rows that take no click: their template lights a bar under the cursor as a pressable row's does, and a bar
-- that offers a press that does nothing is what the heading turns its mouse off for. These need the mouse for
-- their tooltip, so the light alone goes.
function DebindUISwitchUsageRowMixin:OnLoad()
	self.FrameHighlight:SetAlpha(0);
end

-- The number is everything written in that place, actions and other switches' expressions together, because the
-- row answers how much of the switch lives there.
function DebindUISwitchUsageRowMixin:Apply(row)
	self.row = row;
	local name, count;
	if (row.kind == "count") then
		name = DebindUI.ActionText.OwnerColor(row.colorKey):WrapTextInColorCode(row.label);
		count = tostring(row.actions + row.exprs);
	else
		name = format("%s  %s", row.label, GRAY_FONT_COLOR:WrapTextInColorCode(DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(row.layerID))));
		count = "";
	end
	if (name ~= self.nameText) then
		self.nameText = name;
		self.Name:SetText(name);
	end
	if (count ~= self.countText) then
		self.countText = count;
		self.Count:SetText(count);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- The heading over a group: its name. Looks as the key list's heading does (one setup, DebindUIKeyHeaderMixin's),
-- and the mouse comes off, since there is nothing under these words to pick and a bar that lights under the
-- cursor offers a press that does nothing.
DebindUISwitchGroupHeaderMixin = {};

function DebindUISwitchGroupHeaderMixin:OnLoad()
	DebindUIKeyHeaderMixin.OnLoad(self);
	self:EnableMouse(false);
end

function DebindUISwitchGroupHeaderMixin:Apply(row)
	if (row.label ~= self.label) then
		self.label = row.label;
		self:SetHeaderText(row.label);
	end
end

-- The page the panel's help portrait opens, and the one it is lit for (Window.lua's Apply).
DebindUISwitchesPanelMixin = { helpTopic = "switches" };

-- The template of an item of the places list that is no action: a tally or an expression.
local function TemplateOfPlace(item)
	if (DebindUI.Switches.UsageItemKind(item) ~= "place") then
		return "DebindUISwitchUsageRowTemplate";
	end
	return nil;
end

-- The faces of the right column as the client's tab strip. The face is the state's (`switches.detailTab`) and
-- the strip is told it by the draw (SetTabVisuallySelected), which does not call back. A press goes through
-- the callback, which sends the command and answers that the picture is not to follow yet (the return
-- value is "suppress visual selection"): the draw that the command causes moves it. Were the strip to move
-- itself and the draw call SetTab, each would send the command again.
function DebindUISwitchesPanelMixin:InitDetailTabs()
	local L = DebindUI.Core.L;
	local tabs = self.Detail.TabSystem;
	self.tabIDs, self.tabKeys = {}, {};
	for _, tab in ipairs(DebindUI.Switches.DETAIL_TABS) do
		local id = tabs:AddTab(L[tab.title]);
		self.tabIDs[tab.key] = id;
		self.tabKeys[id] = tab.key;
	end
	tabs:SetTabSelectedCallback(function(tabID, isUserAction)
		self.store:Dispatch({ type = "PickDetailTab", tab = self.tabKeys[tabID] });
		if (isUserAction) then
			-- The strip plays it when the tab it presses is selected at once, which it no longer is.
			tabs:PlayTabSelectSound();
		end
		return true;
	end);
end

function DebindUISwitchesPanelMixin:OnLoad()
	local L = DebindUI.Core.L;
	local content = self.List.ContentArea;
	local view = CreateScrollBoxListLinearView(2, 2, 2, 2, 4);
	local binder;
	view:SetElementInitializer("DebindUISwitchRowTemplate", function(row, elementData)
		binder:InitRow(row, elementData);
	end);
	ScrollUtil.InitScrollBoxListWithScrollBar(content.ScrollBox, content.ScrollBar, view);
	binder = DebindUI.ListBinder.New(content.ScrollBox, {
		onPress = function(_, name, modifiers)
			-- The row's button is a click of its own and does not also pick the row.
			if (modifiers.action == "toggle") then
				self.store:Dispatch({ type = "ToggleSwitch", name = name });
			else
				self.store:Dispatch({ type = "PickSwitch", name = name });
			end
		end,
	});
	self.switchList = binder;

	-- The column's list is the places of the picked switch; on the settings face it is empty, under the settings
	-- frame, and the scroll bar is the client's own and hides itself while there is nothing to scroll.
	self.placeList = DebindUI.ListBinder.NewGrouped(self.Detail.ContentArea, {
		header = "DebindUISwitchGroupHeaderTemplate",
		item = "DebindUISwitchPlaceTemplate",
		itemOf = TemplateOfPlace,
	}, {
		onPress = function(kind, key)
			-- Only an action's row is a press: the tally rows and the headings take none.
			if (kind == "item" and type(key) == "table") then
				self.store:Dispatch({ type = "GoToAction", action = key });
			end
		end,
		onLoaded = function()
			DebindUI.Inputs.SendNameAndIconChanged(self.store);
		end,
	});
	self:InitDetailTabs();

	local newPortrait = self.PortraitRow.NewPortrait;
	newPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "AskNewSwitch" });
	end);
	newPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["SWITCH_CREATE_BUTTON"]);
		GameTooltip_AddInstructionLine(GameTooltip, L["SWITCH_CREATE_BUTTON_INSTRUCTION"]);
		GameTooltip:Show();
	end);
	newPortrait:SetScript("OnLeave", GameTooltip_Hide);

	self.Settings:Init(function(command)
		self.store:Dispatch(command);
	end);

	local helpPortrait = self.PortraitRow.HelpPortrait;
	helpPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleHelp", name = self.helpTopic });
	end);
	helpPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["HELP_TOPICS"]);
		GameTooltip_AddNormalLine(GameTooltip, L["HELP_PORTRAIT_DESC"]);
		GameTooltip:Show();
	end);
	helpPortrait:SetScript("OnLeave", GameTooltip_Hide);

	DebindUI.HelpPlate.WireButton(self.HelpPlateButton, function()
		return self.store;
	end);
end

-- The columns are subscribed while the panel can be seen, as the overview's are (DebindUI.DrawWhileShown).
function DebindUISwitchesPanelMixin:Bind(store)
	local Views, DrawWhileShown = DebindUI.Views, DebindUI.DrawWhileShown;
	self.store = store;
	DrawWhileShown(self.List, store, Views.SwitchList, function(list)
		self.switchList:Apply(list);
		DebindUI.ShowEmptyText(self.List, list.emptyText);
	end);
	DrawWhileShown(self.Detail, store, Views.SwitchDetail, function(view)
		DebindUI.ShowEmptyText(self.Detail, view.emptyText);
		local tabs = self.Detail.TabSystem;
		tabs:SetShown(view.tabs);
		if (view.tab ~= self.drawnTab) then
			self.drawnTab = view.tab;
			tabs:SetTabVisuallySelected(self.tabIDs[view.tab]);
		end
		-- The settings let go of the box's focus when the face leaves them (Apply with nil), before the places
		-- are handed to the column.
		self.Settings:Apply(view.settings);
		self.placeList:Apply(view.usage);
		local request = view.mergeRequest;
		if (request ~= nil and request ~= self.handledMergeRequest) then
			-- Set ahead of the open, as the binder does for a menu: a raise in it is the menu's defect, and a
			-- request still unhandled would raise it again on every draw after.
			self.handledMergeRequest = request;
			self:OpenMergeMenu(request);
		end
	end);
end

-- The switches the one in the delete question could be merged into, at the cursor. Picking one asks before it
-- merges.
function DebindUISwitchesPanelMixin:OpenMergeMenu(request)
	local L = DebindUI.Core.L;
	MenuUtil.CreateContextMenu(self.Detail, function(_, root)
		root:CreateTitle(format(L["SWITCH_MERGE_MENU_TITLE"], request.name));
		for _, other in ipairs(request.others) do
			local button = root:CreateButton(other, function()
				self.store:Dispatch({ type = "AskMergeSwitch", name = request.name, into = other });
			end);
			if (request.uses[other]) then
				button:SetEnabled(false);
				button:SetTooltip(function(tooltip)
					GameTooltip_SetTitle(tooltip, other);
					GameTooltip_AddErrorLine(tooltip, format(L["SWITCH_MERGE_USES_THIS"], request.name), true);
				end);
			end
		end
	end);
end

-- What moves a switch value while the panel is up is a key, a macro or the expression loop, none of which
-- comes through the window and none of which is announced (Switches.lua of the core stopped sending an
-- event for it): the core's counter is compared once a frame. The rows are drawn from the values as
-- the panel shows, so a move while it was hidden needs no catching up.
function DebindUISwitchesPanelMixin:OnShow()
	self.seenSerial = DebindUI.Core.SwitchValueSerial();
	-- Asked of the client once, here; from then on the events say it (InCombatLockdown() is still false
	-- while PLAYER_REGEN_DISABLED is delivered, which is why the state is not read from it afterwards).
	DebindUI.Inputs.SendCombatChanged(self.store, InCombatLockdown());
	self:RegisterEvent("PLAYER_REGEN_DISABLED");
	self:RegisterEvent("PLAYER_REGEN_ENABLED");
end

function DebindUISwitchesPanelMixin:OnHide()
	self:UnregisterEvent("PLAYER_REGEN_DISABLED");
	self:UnregisterEvent("PLAYER_REGEN_ENABLED");
end

function DebindUISwitchesPanelMixin:OnEvent(event)
	DebindUI.Inputs.SendCombatChanged(self.store, event == "PLAYER_REGEN_DISABLED");
end

function DebindUISwitchesPanelMixin:OnUpdate()
	local serial = DebindUI.Core.SwitchValueSerial();
	if (serial ~= self.seenSerial) then
		self.seenSerial = serial;
		DebindUI.Inputs.SendSwitchValuesMoved(self.store);
	end
end
