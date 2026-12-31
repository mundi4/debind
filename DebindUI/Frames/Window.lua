local _, DebindUI = ...;

local HEADER_HEIGHT = 28;

-- The first page of the help is the one for a reader who has set nothing up yet.
local OVERVIEW_HELP_TOPIC = "setting-keys-up";

DebindUIWindowMixin = {};

-- Stamped before the hide, so that OnHide takes the hide for ours. Apply's show takes the stamp off
-- again: a sweep later in that frame is somebody else's.
--
-- NAME_AND_ICON_EVENT_LIST and CURSOR_CHANGED are registered while the window is applied as up, so they come off
-- here with every close, the client's included, which never reaches Apply's own branch. Not in OnShow/OnHide: a
-- hidden UIParent (Alt-Z) and another window's sweep reach those and are no close, and names moved
-- while the UI was hidden would stand when it comes back. A row is asked again whenever the window is
-- drawn open, so nothing moved while these were off is lost.
local function HideAsApplied(self)
	-- A close while the button is still held (the game menu, a toggle key) ends the drag here, with the window
	-- still up: its place is only known while it stands, and the client is not trusted to send OnDragStop to a
	-- hidden frame.
	if (self.moving) then
		self:OnDragStop();
	end
	self.shown = false;
	self.closeAt = GetTime();
	FrameUtil.UnregisterFrameForEvents(self, DebindUI.Core.NAME_AND_ICON_EVENT_LIST);
	self:UnregisterEvent("CURSOR_CHANGED");
	self:UpdateDropGlow();
	DebindUI.MacroIcons.Forget();
	self:Hide();
	-- The plate's canvas is not the window's child, so the hide does not take it down: left to the draw, a
	-- close the client made (the game menu) would leave it over the menu until CloseWindow was flushed.
	DebindUI.HelpPlate.HideNow();
end

-- The close the game menu makes is taken on the spot rather than left for the tick, and
-- the model follows through CloseWindow. Recorded as applied, it is undone by the next draw of the
-- window that has it open. A CloseWindow and an open in one flush leave the window node, all the
-- window draws from (DebindUI.Views.Window), unmoved, so the window is not drawn and stays down.
local function ClosedByClient(self)
	HideAsApplied(self);
	self.store:Dispatch({ type = "CloseWindow" });
end

-- What a list's binder is bound with: the press of a row of `listName` reaches the store as PressRow.
local function PressOf(window, listName)
	return function(kind, key, modifiers)
		window.store:Dispatch({ type = "PressRow", list = listName, kind = kind, key = key, modifiers = modifiers });
	end;
end

-- What a list's binder opens a menu with: what a row of that menu hands on to be picked (the copies Copy to
-- makes, the action Run sooner or Run later moves) reaches the store as the picks (PickActions), to be shown
-- in the list the menu was opened from, and a row's question reaches the store as AskPopup. A row that opens
-- a window reaches it as that window's own intent, a way into a help page as ShowHelp, and a way to a switch
-- in Storage as FindSwitchInStorage.
local OPEN_INTENT = { keyAssign = "OpenKeyAssign", editMacro = "OpenEditMacro", convertMacro = "OpenConvertMacro",
	replaceCatalog = "OpenReplaceCatalog" };

local function OpenMenuOf(window)
	return function(owner, request, list)
		return DebindUI.ActionMenu.OpenForRequest(owner, request, list, {
			pick = function(copies)
				window.store:Dispatch({ type = "PickActions", actions = copies, reveal = request.list });
			end,
			ask = function(kind, copies, targets)
				window.store:Dispatch({ type = "AskPopup", kind = kind, copies = copies, targets = targets });
			end,
			open = function(name)
				window.store:Dispatch({ type = OPEN_INTENT[name] });
			end,
			-- Shown and not toggled: the row is in a menu that closes with the press, so there is no
			-- second press on it to close the page.
			showHelp = function(page)
				window.store:Dispatch({ type = "ShowHelp", name = page });
			end,
			findSwitch = function(name)
				window.store:Dispatch({ type = "FindSwitchInStorage", name = name });
			end,
		});
	end;
end

local function HeaderTitle(header, rightOf)
	local title = header:CreateFontString(nil, "ARTWORK", "GameFontNormal");
	title:SetPoint("LEFT", 8, 0);
	title:SetPoint("RIGHT", rightOf, "LEFT", -6, 0);
	title:SetJustifyH("LEFT");
	title:SetMaxLines(1);
	title:SetTextColor(HIGHLIGHT_FONT_COLOR:GetRGB());
	return title;
end

function DebindUIWindowMixin:OnLoad()
	local L = DebindUI.Core.L;
	self:SetPortraitToAsset(DebindUI.Core.Constants.ADDON_ICON);
	tinsert(UISpecialFrames, self:GetName());
	self.CloseButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseWindow" });
	end);
	-- Opening the game menu sweeps UISpecialFrames before the menu shows (ShowUIPanel), and OnHide puts
	-- the window back as after any other window's sweep. Hidden here, on the stack that shows the menu,
	-- no frame is drawn with the window over it while CloseWindow waits for the tick. Sent whether or not
	-- the window stands: a close folded with an open in one flush leaves the window node unmoved, so the
	-- model holds the window open while the frame is down, and this close brings the model back to the
	-- screen. (ESC no longer closes the model: OnHide sends Escape and puts the frame back.)
	EventRegistry:RegisterCallback("GameMenuFrame.Shown", function()
		ClosedByClient(self);
	end, self);

	self:RegisterForDrag("LeftButton");
	self.CombatNotice:SetText(L["CHANGES_APPLY_AFTER_COMBAT"]);

	local overview = self.Overview;
	local layerPanel = overview.LayerPanel;
	-- Ends at the portrait row, so a long translation is cut short there and not run over it.
	self.CombatNotice:SetPoint("RIGHT", overview.PortraitRow, "LEFT", -10, 0);
	layerPanel.List.PickedLayers:SetPoint("RIGHT", overview.PortraitRow, "LEFT", -10, 0);

	-- The [+] opens the catalog and closes it again.
	local addPortrait = overview.PortraitRow.AddPortrait;
	addPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleCatalog" });
	end);
	addPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["SPELL_PICKER_TITLE"]);
		GameTooltip_AddNormalLine(GameTooltip, format(L["SPELL_PICKER_MENU_DESC"], L["SPELL_PICKER_TAB_COMMAND"]));
		GameTooltip:Show();
	end);
	addPortrait:SetScript("OnLeave", GameTooltip_Hide);

	-- A dark portrait still answers the mouse (motionScriptsWhileDisabled), and says why it is dark.
	local cleanUpPortrait = overview.PortraitRow.CleanUpPortrait;
	cleanUpPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "RemoveDuplicates" });
	end);
	cleanUpPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["REMOVE_DUPLICATES"]);
		GameTooltip_AddNormalLine(GameTooltip, L["REMOVE_DUPLICATES_DESC"]);
		if (button.none) then
			GameTooltip_AddColoredLine(GameTooltip, L["REMOVE_DUPLICATES_NONE"], RED_FONT_COLOR, true);
		end
		GameTooltip:Show();
	end);
	cleanUpPortrait:SetScript("OnLeave", GameTooltip_Hide);

	-- The window it opens is not this window's: it stays up when this one closes.
	local helpPortrait = overview.PortraitRow.HelpPortrait;
	helpPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleHelp", name = OVERVIEW_HELP_TOPIC });
	end);
	helpPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["HELP_TOPICS"]);
		GameTooltip_AddNormalLine(GameTooltip, L["HELP_PORTRAIT_DESC"]);
		GameTooltip:Show();
	end);
	helpPortrait:SetScript("OnLeave", GameTooltip_Hide);

	-- The toggle only turns the mode on: [Done] and [Cancel] on the cover end it, so its tooltip says the same
	-- in both states.
	local bindPortrait = overview.PortraitRow.BindModePortrait;
	bindPortrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleBindMode" });
	end);
	bindPortrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["BIND_MODE"]);
		GameTooltip_AddNormalLine(GameTooltip, L["BIND_MODE_DESC"]);
		GameTooltip:Show();
	end);
	bindPortrait:SetScript("OnLeave", GameTooltip_Hide);
	-- The gamepad's buttons arrive on no row: the toggle takes them while the mode is on (Apply), and the row
	-- the cursor is on is looked up for them.
	bindPortrait:SetScript("OnGamePadButtonUp", function(_, button)
		-- The layer list holds layer rows only, so the frame found takes Capture.
		local row = self.layerList:CursorFrame();
		if (row) then
			row:Capture(button);
		end
	end);

	local settingsButton = self.SettingsButton;
	-- Hooked: the template's own script puts the pressed icon back.
	settingsButton:HookScript("OnMouseUp", function(button, _, upInside)
		if (upInside and button:IsEnabled()) then
			self.store:Dispatch({ type = "ToggleSettings" });
		end
	end);
	settingsButton.Tip:Init(L["SETTINGS_TIP"], HELP_TIP_BUTTON_GOT_IT);
	settingsButton.Tip.OkayButton:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON);
		self.store:Dispatch({ type = "CloseSettingsTip" });
	end);

	-- The plate is the model's (Window.HelpPlate): the (?) only asks for it. The Switches panel wires its own.
	DebindUI.HelpPlate.WireButton(overview.HelpPlateButton, function()
		return self.store;
	end);

	local overlay = overview.ResultPanel.BindOverlay;
	overlay.Instruction:SetText(L["BIND_MODE_OVERLAY"]);
	overlay.UnbindHint:SetText(L["BIND_MODE_UNBIND_HINT"]);
	overlay.DoneButton:SetText(L["BIND_MODE_STOP"]);
	overlay.CancelButton:SetText(L["BIND_MODE_CANCEL"]);
	overlay.DoneButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "FinishBindMode" });
	end);
	overlay.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CancelBindMode" });
	end);

	overview.ResultPanel:SetHeader(HEADER_HEIGHT);
	overview.ResultPanel.HeaderArea.Title = HeaderTitle(overview.ResultPanel.HeaderArea, overview.SearchBox);
	overview.ResultPanel.HeaderArea.Title:SetText(L["OVERVIEW_RESULT_TITLE"]);

	layerPanel.List:SetHeader(HEADER_HEIGHT);
	layerPanel.List.HeaderArea.LayerName = HeaderTitle(layerPanel.List.HeaderArea, layerPanel.SortDropdown);
	layerPanel.SortDropdown:SetText(L["SORT"]);
	DebindUI.NarrowingControls.Init(overview, function(command)
		self.store:Dispatch(command);
	end);

	PanelTemplates_SetNumTabs(layerPanel, #layerPanel.Tabs);
	local function drop(target)
		return self:Drop(target);
	end
	DebindUI.LayerTabs.Init(layerPanel, function(command)
		self.store:Dispatch(command);
	end, drop);

	local content = layerPanel.List.ContentArea;
	local view = CreateScrollBoxListLinearView(2, 2, 2, 2, 4);
	local binder;
	view:SetElementInitializer("DebindUILayerRowTemplate", function(row, elementData)
		binder:InitRow(row, elementData);
	end);
	ScrollUtil.InitScrollBoxListWithScrollBar(content.ScrollBox, content.ScrollBar, view);
	local function OnLoaded()
		DebindUI.Inputs.SendNameAndIconChanged(self.store);
	end
	binder = DebindUI.ListBinder.New(content.ScrollBox, {
		onPress = PressOf(self, "layerList"),
		onLoaded = OnLoaded,
		onMenu = OpenMenuOf(self),
		onKey = function(action, key)
			self.store:Dispatch({ type = "StageBindKey", action = action, key = key });
		end,
		onDrop = drop,
	});
	self.layerList = binder;
	-- The space the rows leave. A row is a frame of its own over it and takes its own clicks.
	content.ScrollBox:RegisterForClicks("LeftButtonUp");
	content.ScrollBox:SetScript("OnClick", function()
		drop();
	end);
	content.ScrollBox:SetScript("OnReceiveDrag", function()
		drop();
	end);

	self.keyList = DebindUI.ListBinder.NewGrouped(overview.ResultPanel.ContentArea,
		{ header = "DebindUIKeyHeaderTemplate", item = "DebindUIKeyRowTemplate" },
		{ onPress = PressOf(self, "keyList"), onLoaded = OnLoaded, onMenu = OpenMenuOf(self) });

	-- One tab for each of Window.PANELS. The strip is the tabs' owner for PanelTemplates_*, so the template's
	-- parentArray lands in a table of its own and not in the layer tabs' or the window's. The panels
	-- themselves are found in Bind: the other panels are declared in files that load after this one.
	local strip = CreateFrame("Frame", nil, self);
	strip.Tabs = strip.Tabs or {};
	for i, panel in ipairs(DebindUI.Window.PANELS) do
		local tab = CreateFrame("Button", nil, strip, "PanelTabButtonTemplate", i);
		strip.Tabs[i] = tab;
		tab:SetText(L[panel.title]);
		tab:SetScript("OnClick", function()
			self.store:Dispatch({ type = "SelectPanel", panel = panel.key });
		end);
		tab:SetScript("OnEnter", function()
			GameTooltip:SetOwner(tab, "ANCHOR_RIGHT");
			GameTooltip_SetTitle(GameTooltip, L[panel.title]);
			GameTooltip_AddNormalLine(GameTooltip, L[panel.desc]);
			if (self.disabledPanels[panel.key]) then
				GameTooltip_AddErrorLine(GameTooltip, L["PANEL_ADDON_MISSING"], true);
			end
			GameTooltip:Show();
		end);
		tab:SetScript("OnLeave", GameTooltip_Hide);
	end
	self.disabledPanels = {};
	strip.Tabs[1]:SetPoint("TOPLEFT", overview.ResultPanel, "BOTTOMLEFT", 8, -9);
	PanelTemplates_SetNumTabs(strip, #strip.Tabs);
	self.PanelTabs = strip;
end

-- `panel` is subscribed while it can be seen, and the flush after it comes into view draws it from
-- the model: the window opening, the window putting itself back after another window's sweep, the UI
-- coming back from Alt-Z. view is { nodes, View = function(model) -> value } (DebindUI.Views), and
-- apply(value) is what draws it.
function DebindUI.DrawWhileShown(panel, store, view, apply)
	panel:SetScript("OnShow", function()
		store:Subscribe(panel, view.nodes, function(model)
			apply(view.View(model));
		end);
	end);
	panel:SetScript("OnHide", function()
		store:Unsubscribe(panel);
	end);
end

-- The window is subscribed for good, since a hidden window cannot open itself. Its draw shows and
-- hides it, and that is what shows and hides the panels: each subscribes in its own OnShow.
function DebindUIWindowMixin:Bind(store)
	local Views, DrawWhileShown = DebindUI.Views, DebindUI.DrawWhileShown;
	local layerPanel = self.Overview.LayerPanel;
	self.store = store;
	self.Switches:Bind(store);
	self.Storage:Bind(store);
	self.Settings:Bind(store);
	-- By what the window shows (Window.Shown).
	self.panelFrames = { overview = self.Overview, switches = self.Switches, storage = self.Storage, settings = self.Settings };
	for _, panel in ipairs(DebindUI.Window.PANELS) do
		if (self.panelFrames[panel.key] == nil) then
			error("DebindUI: the panel " .. panel.key .. " has no frame", 0);
		end
	end
	store:Subscribe(self, Views.Window.nodes, function(model)
		self:Apply(Views.Window.View(model));
	end);
	-- Subscribed for good like the window: the portrait is on the window, whose draw shows and hides it.
	local cleanUpPortrait = self.Overview.PortraitRow.CleanUpPortrait;
	store:Subscribe(cleanUpPortrait, Views.CleanUp.nodes, function(model)
		local view = Views.CleanUp.View(model);
		cleanUpPortrait.none = view.duplicates == 0;
		cleanUpPortrait:SetEnabled(view.duplicates > 0 and not view.locked);
	end);
	store:Subscribe(self.CombatNotice, Views.CombatNotice.nodes, function(model)
		self.CombatNotice:SetShown(Views.CombatNotice.View(model).suspended);
	end);
	DrawWhileShown(layerPanel, store, Views.LayerTabs, function(view)
		DebindUI.LayerTabs.Apply(layerPanel, view);
	end);
	DrawWhileShown(self.Overview, store, Views.Narrowing, function(view)
		DebindUI.NarrowingControls.Apply(self.Overview, view);
	end);
	DrawWhileShown(layerPanel.List, store, Views.LayerList, function(list)
		self.layerList:Apply(list);
		DebindUI.ShowEmptyText(layerPanel.List, list.emptyText);
		layerPanel.List.PickedLayers:SetText(list.pickedLayersText or "");
	end);
	DrawWhileShown(self.Overview.ResultPanel, store, Views.KeyList, function(list)
		self.keyList:Apply(list);
		DebindUI.ShowEmptyText(self.Overview.ResultPanel, list.emptyText);
	end);
end

-- Compared with what was last applied, not with IsShown: the model decides, the frame is not asked.
function DebindUIWindowMixin:Apply(view)
	-- Drawn by the window and not by a script on the row: the row lays its buttons out in its own OnShow, and
	-- SetScript would replace that.
	self.Overview.PortraitRow.AddPortrait:SetSelectedState(view.catalogMode == "add");
	local bindPortrait = self.Overview.PortraitRow.BindModePortrait;
	bindPortrait:SetSelectedState(view.bindMode == true);
	self.Overview.PortraitRow.HelpPortrait:SetSelectedState(view.helpTopic == OVERVIEW_HELP_TOPIC);
	self.Switches.PortraitRow.HelpPortrait:SetSelectedState(view.helpTopic == self.Switches.helpTopic);
	self.Storage.PortraitRow.HelpPortrait:SetSelectedState(view.helpTopic == self.Storage.helpTopic);
	self.helpUp = view.helpOpen == true;
	self.dropAllowed = view.dropAllowed;
	for i, panel in ipairs(DebindUI.Window.PANELS) do
		local dark = view.disabledPanels[panel.key] == true;
		if (dark ~= (self.disabledPanels[panel.key] == true)) then
			self.disabledPanels[panel.key] = dark;
			-- A dark tab says why it is dark, so it hears the cursor. Only that tab: the selected one is disabled
			-- by the client as well, and its tooltip stays as it was.
			self.PanelTabs.Tabs[i]:SetMotionScriptsWhileDisabled(dark);
			if (dark) then
				PanelTemplates_DisableTab(self.PanelTabs, i);
			else
				PanelTemplates_EnableTab(self.PanelTabs, i);
			end
		end
	end
	self.SettingsButton:SetEnabled(view.settingsAllowed);
	self.SettingsButton.Icon:SetDesaturated(not view.settingsAllowed);
	self.SettingsButton.Tip:SetShown(view.settingsTip);
	if (view.panel ~= self.panel) then
		self.panel = view.panel;
		-- No tab stands for the settings screen, and it wears a background of its own (Settings.xml).
		local onPanel = view.panel ~= "settings";
		self.PanelTabs:SetShown(onPanel);
		self.Bg:SetShown(onPanel);
		self.TopTileStreaks:SetShown(onPanel);
		for key, frame in pairs(self.panelFrames) do
			frame:SetShown(key == view.panel);
		end
		-- The settings screen is no panel of Window.PANELS and is named with the client's own word.
		local name = SETTINGS;
		for i, panel in ipairs(DebindUI.Window.PANELS) do
			if (panel.key == view.panel) then
				PanelTemplates_SetTab(self.PanelTabs, i);
				name = DebindUI.Core.L[panel.title];
			end
		end
		-- The version is for a bug report to carry.
		self:SetTitle(format("%s |cff9d9d9d%s|r - %s", DebindUI.Core.L["ADDON_NAME"], DebindUI.Core.GetVersionLabel(),
			name));
	end
	bindPortrait:EnableGamePadButton(view.bindMode == true);
	self.Overview.ResultPanel.BindOverlay:SetShown(view.bindMode == true);
	if (view.shown ~= self.shown) then
		if (view.shown) then
			self.shown = true;
			self.closeAt = nil;
			FrameUtil.RegisterFrameForEvents(self, DebindUI.Core.NAME_AND_ICON_EVENT_LIST);
			self:RegisterEvent("CURSOR_CHANGED");
			self:Show();
		else
			HideAsApplied(self);
		end
	end
	-- A new table is a new request. Before the glow, which asks the cursor again.
	if (view.clearCursor ~= nil and view.clearCursor ~= self.handledClearCursor) then
		self.handledClearCursor = view.clearCursor;
		ClearCursor();
	end
	self:UpdateDropGlow();
	-- Last: laying the plate over a panel measures the panel's frames, and the panel is shown above.
	DebindUI.HelpPlate.Apply(self, view);
end

-- The corner lands on a whole device pixel (PixelUtil). Half a unit on the window moves every edge inside it
-- by the same half, and a texture drawn at its atlas size, a list heading's end cap, then resamples and
-- reads as a seam against the stretched middle beside it. Neither a centred window (half of a width
-- difference) nor a dragged one (whatever GetLeft gave) is on one by itself.
local function AnchorTopLeft(self, x, y)
	self:ClearAllPoints();
	PixelUtil.SetPoint(self, "TOPLEFT", UIParent, "BOTTOMLEFT", x, y);
end

-- Placed at the first show and not at load: the saved variables are not there before DebindUI's
-- ADDON_LOADED (GetUIVars), and the window is hidden until then.
function DebindUIWindowMixin:OnShow()
	if (self.placed) then
		return;
	end
	self.placed = true;
	local main = DebindUI.GetUIVars().main;
	local pos = main and main.pos;
	if (type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number") then
		AnchorTopLeft(self, pos.x, pos.y);
	else
		AnchorTopLeft(self, (UIParent:GetWidth() - self:GetWidth()) / 2, (UIParent:GetHeight() + self:GetHeight()) / 2);
	end
end

function DebindUIWindowMixin:OnDragStart()
	self.moving = true;
	self:StartMoving();
end

function DebindUIWindowMixin:OnDragStop()
	self.moving = false;
	self:StopMovingOrSizing();
	-- The client would otherwise keep a position of its own for the frame by name, beside the one saved here.
	self:SetUserPlaced(false);
	-- StartMoving chooses the anchor: a window dropped near the middle of the screen comes back anchored by
	-- its centre, which is not the corner saved below.
	local x, y = self:GetLeft(), self:GetTop();
	AnchorTopLeft(self, x, y);
	local vars = DebindUI.GetUIVars();
	vars.main = vars.main or {};
	vars.main.pos = { x = x, y = y };
	-- The macro window stands on the side of this one with room for it, which a new place can change. Also
	-- when the catalog opened it: the catalog is anchored to this window and moves with it, and the side is
	-- chosen by the catalog's edges.
	if (DebindUIEditMacro:IsShown()) then
		DebindUIEditMacro:UpdateSide();
	end
end

-- Whether the window is offering to take what the cursor holds: the glow stands on it, a click on a row is a
-- drop and not a press, and ESC empties the cursor. Asked of the cursor each time (DebindUI.Cursor), not of the
-- glow, which only knows the last CURSOR_CHANGED: a copy kept beside the client's cursor can drift. Answers the
-- entry the cursor holds, or nil. The window's own side of it is what the last Apply left (shown, panel,
-- dropAllowed): a model change still in the queue is not seen, and a drop the model then refuses leaves the
-- cursor loaded for the next try.
function DebindUIWindowMixin:DropEntry()
	if (not (self.shown == true and self.panel == "overview" and self.dropAllowed == true)) then
		return nil;
	end
	return DebindUI.Cursor.Entry();
end

-- What the layer list's rows, empty space and tabs hand a drop to. Whatever the cursor holds is read now and
-- travels with the command, as the modifiers do with a press. `target` is { tab = id }, { side = id } or nil for
-- the layer on screen. Answers whether the window took the cursor's contents for a drop, which is not whether
-- the model accepts it (it may still refuse); when it did, the click is not a press. Sent once per frame: the
-- cursor is emptied by the model's request a flush later, so a second call in the same frame would send it
-- again. One stamp per frame, so the first send of a frame is the one that goes; a refused send leaves the
-- cursor loaded for the next frame.
function DebindUIWindowMixin:Drop(target)
	local entry = self:DropEntry();
	if (entry == nil) then
		return false;
	end
	local now = GetTime();
	if (self.droppedAt ~= now) then
		self.droppedAt = now;
		self.store:Dispatch({ type = "DropAction", entry = entry, tab = target and target.tab, side = target and target.side });
	end
	return true;
end

-- The layer list is lit while the window takes a drop. GLOBAL_MOUSE_DOWN is heard only while the list is lit,
-- and a right button then empties the cursor on the spot: ESC goes through the model for its turn among our
-- windows, a right click has none. In the bind mode the glow is off, and so is that.
function DebindUIWindowMixin:UpdateDropGlow()
	local lit = self:DropEntry() ~= nil;
	if (lit == (self.glowing == true)) then
		return;
	end
	self.glowing = lit;
	self.Overview.LayerPanel.List.Highlight:SetShown(lit);
	if (lit) then
		self:RegisterEvent("GLOBAL_MOUSE_DOWN");
	else
		self:UnregisterEvent("GLOBAL_MOUSE_DOWN");
	end
end

function DebindUIWindowMixin:OnEvent(event, button)
	if (event == "CURSOR_CHANGED") then
		self:UpdateDropGlow();
	elseif (event == "GLOBAL_MOUSE_DOWN") then
		if (button == "RightButton") then
			ClearCursor();
		end
	else
		DebindUI.Inputs.SendNameAndIconChanged(self.store);
	end
end

-- ESC reaches us only through UISpecialFrames: handling it ourselves means managing keyboard
-- propagation, which taints. A frame's OnKeyDown runs before the ESC binding, so the hide that
-- follows in the same frame is known to be ESC's.
--
-- Not while the help window is up: it stands in UISpecialFrames as well, the one sweep hides both, and that
-- press is the help window's. Left unstamped, this window's hide is taken for another window's sweep and
-- it goes straight back (OnHide), so one ESC closes the help alone.
function DebindUIWindowMixin:OnKeyDown(key)
	if (key == "ESCAPE" and not self.helpUp) then
		self.escAt = GetTime();
	end
end

-- A hide we did not ask for. UIParent hiding (Alt-Z) leaves IsShown true and is no close. Anything
-- but ESC is another window sweeping UISpecialFrames (ShowUIPanel), and the window goes straight
-- back. An open menu takes ESC before the sweep runs (GameMenuEscPriority.Menu), so it never gets here.
function DebindUIWindowMixin:OnHide()
	local now = GetTime();
	if (self:IsShown() or self.closeAt == now) then
		return;
	end
	if (self.escAt == now) then
		-- Spent on this hide: a sweep later in the frame, after a render showed the window again, is
		-- not ESC's.
		self.escAt = nil;
		-- ESC closes the first window of ours that stands and the main window only when none does
		-- (Escape), so the main window stands again here and the model takes it down if it is to go: the
		-- draw hides what is shown and the model says is not.
		self.store:Dispatch({ type = "Escape", holding = self:DropEntry() ~= nil });
		self:Show();
	else
		self:Show();
	end
end
