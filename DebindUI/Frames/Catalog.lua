local _, DebindUI = ...;

local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;
local Sources = DebindUI.CatalogSources;

-- The same grey as another specialization's row has in the lists of the main window: "listed, not castable
-- now". One shade for both reasons, since the heading or the subtitle already says which.
local INACTIVE_ALPHA = 0.75;
-- A talent change moves the book in a burst; the rest come singly.
local TALENT_DELAY, DELAY = 1, 0.1;

local function SetIcon(texture, icon)
	if (type(icon) == "string" and icon:sub(1, 2) == "A:") then
		texture:SetAtlas(icon:sub(3));
	else
		texture:SetTexture(icon);
	end
end

---------------------------------------------------------------------------
-- A row
---------------------------------------------------------------------------

DebindUICatalogRowMixin = {};

function DebindUICatalogRowMixin:Apply(row)
	self.row = row;
	if (row.name ~= self.name) then
		self.name = row.name;
		self.Name:SetText(row.name);
	end
	-- "Another specialization" is not written on the row: the heading says it, and the rank has the place.
	local subName = row.subName or "";
	if (subName ~= self.subName) then
		self.subName = subName;
		self.SubName:SetText(subName);
	end
	if (row.icon ~= self.icon) then
		self.icon = row.icon;
		SetIcon(self.Icon, row.icon);
	end
	if (row.dimmed ~= self.dimmed) then
		self.dimmed = row.dimmed;
		self.Icon:SetDesaturated(row.dimmed);
		self:SetAlpha(row.dimmed and INACTIVE_ALPHA or 1);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- What the tooltip is made from is the entry's: a spell the client draws, a mount by its spell, a flyout
-- from the book (the client's own call, SetSpellBookItem), a toy by its item; the rest we write, a title
-- and a body. The lines under the blank are ours and not the thing's, and the blank is what says so.
function DebindUICatalogRowMixin:ShowTooltip()
	local entry = self.row.entry;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	local spellID = entry.spellID;
	-- A spell shows what it casts now: the base with the override on it, as the row's name and icon are.
	if (not spellID and entry.type == Constants.SPELL) then
		spellID = C_SpellBook.FindSpellOverrideByID(entry.value) or entry.value;
	end
	if (spellID) then
		GameTooltip:SetSpellByID(spellID);
	elseif (entry.spellBookSlot) then
		-- The slot number is on the entry only and is stored nowhere: it moves with the book, and the
		-- catalog is built again when the book does.
		GameTooltip:SetSpellBookItem(entry.spellBookSlot, entry.spellBookBank);
	elseif (entry.type == Constants.ITEM) then
		GameTooltip:SetItemByID(entry.value);
	else
		-- The title can differ from the row's text: a targeting row has the unit alone, the heading says the
		-- type, and a tooltip stands away from the heading.
		GameTooltip_SetTitle(GameTooltip, entry.tooltipTitle or entry.name);
		if (entry.tooltipText and entry.tooltipText ~= "") then
			GameTooltip_AddNormalLine(GameTooltip, entry.tooltipText);
		end
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip);
	-- Replacing has one line: the actions are where they are, so there is no layer to pick and the right click
	-- has nothing to do.
	if (self.row.replacing) then
		GameTooltip_AddInstructionLine(GameTooltip, L["SPELL_PICKER_LEFT_CLICK_TO_REPLACE"]);
		GameTooltip:Show();
		return;
	end
	-- The line names the layer, not "the open one": two windows stand side by side and the name can be read
	-- where the cursor already is.
	local layerLabel = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(self.row.layerID));
	GameTooltip_AddInstructionLine(GameTooltip, format(L["SPELL_PICKER_LEFT_CLICK_TO_ADD"], layerLabel));
	GameTooltip_AddInstructionLine(GameTooltip, L["SPELL_PICKER_RIGHT_CLICK_TO_ADD"]);
	GameTooltip:Show();
end

function DebindUICatalogRowMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUICatalogRowMixin:OnLeave()
	DebindUI.HideTooltipOf(self);
end

-- onPress is handed over by the binder (ListBinder.lua's InitRow).
function DebindUICatalogRowMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

---------------------------------------------------------------------------
-- Spells You Added: the rows of the reader's own ids, and the row that adds one
---------------------------------------------------------------------------

DebindUICatalogUserRowMixin = CreateFromMixins(DebindUICatalogRowMixin);

-- The X takes the id out of the saved ones (no question: an id is cheap to type again).
function DebindUICatalogUserRowMixin:OnLoad()
	self.Name:SetPoint("RIGHT", self.DeleteButton, "LEFT", -4, 6);
	self.DeleteButton:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "remove");
	end);
	self.DeleteButton:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["SPELL_PICKER_REMOVE_USER_SPELL"]);
		GameTooltip:Show();
	end);
	self.DeleteButton:SetScript("OnLeave", GameTooltip_Hide);
end

DebindUICatalogAddRowMixin = CreateFromMixins(DebindUICatalogRowMixin);

function DebindUICatalogAddRowMixin:Apply(row)
	self.row = row;
	self.Name:SetText(row.name);
	self.SubName:SetText("");
	self.Icon:SetTexture("Interface\\PaperDollInfoFrame\\Character-Plus");
	self.Icon:SetDesaturated(false);
	self:SetAlpha(1);
end

-- The label says it all; the lines of a row's tooltip are about adding an action, which this is not.
function DebindUICatalogAddRowMixin:ShowTooltip()
end

---------------------------------------------------------------------------
-- A heading
---------------------------------------------------------------------------

-- The cell the grid places holds the bar, and the bar is the heading's face and its click.
DebindUICatalogHeaderMixin = {};

function DebindUICatalogHeaderMixin:Apply(row)
	local bar = self.Bar;
	local titleChanged = row.label ~= self.label;
	if (titleChanged) then
		self.label = row.label;
		bar:SetHeaderText(row.label);
	end
	if (row.collapsed ~= self.collapsed) then
		self.collapsed = row.collapsed;
		bar.CollapseButton:UpdateCollapsedState(row.collapsed);
	end
	if (titleChanged or row.helpPage ~= self.helpPage) then
		self.helpPage = row.helpPage;
		self:PlaceHelpLink();
	end
end

-- The (i) stands where the title ends, which has to be measured: the title's own string runs to the fold
-- indicator whatever it holds, so anchoring to its right edge would put the icon on the far side. It is a
-- button of its own inside the bar, so a press on it opens the page and does not fold the group: somebody
-- reaching for the help does not want the list to close.
function DebindUICatalogHeaderMixin:PlaceHelpLink()
	local link = self.Bar.HelpLink;
	if (not self.helpPage) then
		link:Hide();
		return;
	end
	link:SetPage(self.helpPage, function()
		DebindUI.ListBinder.Press(self, "LeftButton", "help");
	end);
	local title = self.Bar:GetTitleRegion();
	link:ClearAllPoints();
	link:SetPoint("LEFT", title, "LEFT", title:GetStringWidth() + 4, 0);
	link:Show();
end

DebindUICatalogHeaderBarMixin = {};

-- The title gold, as v1's spell picker titled its groups, where the other lists' headings are white.
function DebindUICatalogHeaderBarMixin:OnLoad()
	DebindUI.DimListHeader(self, NORMAL_FONT_COLOR);
end

-- The press is the cell's: the binder handed it the row, not the bar.
function DebindUICatalogHeaderBarMixin:OnClick(button)
	DebindUI.ListBinder.Press(self:GetParent(), button);
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

DebindUICatalogMixin = {};

-- The rows that are not plain, by what their entry says it is (Catalog/Spells.lua, Spells You Added). The
-- templates are the plain row's size: the grid reads one cell size from its first frame.
function DebindUICatalogMixin.TemplateOf(entry)
	if (entry.isAddRow) then
		return "DebindUICatalogAddRowTemplate";
	elseif (entry.userSpellID) then
		return "DebindUICatalogUserRowTemplate";
	end
	return nil;
end

-- Which source each event moves (a source is the name of its counter, Model/Catalog.lua). Command and Special
-- are lists written by hand and nothing from the game moves them. A tab shown for the first time after the
-- window is opened is built then; the events keep what is built current while it is up.
local EVENT_SOURCES = Sources.EVENT_SOURCES;

local function SlowEvent(event)
	return event == "TRAIT_CONFIG_UPDATED" or event == "ACTIVE_TALENT_GROUP_CHANGED";
end

function DebindUICatalogMixin:OnLoad()
	if (#self.Tabs < #Sources.tabs) then
		error("DebindUI: the catalog has " .. #Sources.tabs .. " tabs and its frame " .. #self.Tabs, 0);
	end
	self:SetTitle(L["SPELL_PICKER_TITLE"]);
	-- Not the spellbook's icon and not one per tab: macros, mounts, toys and commands stand beside the spells,
	-- and a portrait that changed with the tab would read as another window.
	self:SetPortraitToAsset(Constants.ADDON_ICON);
	self:RegisterForDrag("LeftButton");
	self.CloseButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseCatalog" });
	end);

	for i, def in ipairs(Sources.tabs) do
		local tab = self.Tabs[i];
		tab:SetText(def.label);
		PanelTemplates_TabResize(tab, 0);
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN);
			self.store:Dispatch({ type = "CatalogTab", tab = def.key });
		end);
	end
	-- Not the tabs of the window's own layer list: these are the ones PanelTemplates_SetTab never meets, and
	-- a tab it has not met draws its active and inactive art on top of each other (Apply).
	PanelTemplates_SetNumTabs(self, #self.Tabs);

	self.binder = DebindUI.ListBinder.NewGrouped(self, {
		header = "DebindUICatalogHeaderTemplate",
		item = "DebindUICatalogRowTemplate",
		itemOf = DebindUICatalogMixin.TemplateOf,
		spacer = "DebindUICatalogSpacerTemplate",
	}, {
		onPress = function(kind, key, modifiers)
			self:Press(kind, key, modifiers);
		end,
		columns = 2,
	});

	-- Hooked and not set: the template's own scripts keep the placeholder, the magnifier and the clear button.
	self.SearchBox:HookScript("OnTextChanged", function(box)
		self:OnSearchChanged(box);
	end);

	self:InitNewMacroButton();

	self:InitFilterMenu();
end

-- Only the filters the tab lists. A box ticked in the menu is drawn ticked at once, since the menu
-- refreshes before the store has drawn, and the echo is dropped when the view comes. SetupMenu runs the
-- generator on the spot, before any view has been drawn, and the client runs it again at every opening: the
-- first run has nothing to list.
function DebindUICatalogMixin:InitFilterMenu()
	self.FilterDropdown:SetupMenu(function(_, rootDescription)
		for _, filter in ipairs(self.view and self.view.filters or {}) do
			local name = filter.name;
			rootDescription:CreateCheckbox(filter.label, function()
				return self:FilterChecked(name);
			end, function()
				local checked = not self:FilterChecked(name);
				self.filterEcho = self.filterEcho or {};
				self.filterEcho[name] = checked;
				self.store:Dispatch({ type = "CatalogFilter", name = name, checked = checked });
			end);
		end
	end);
	self.FilterDropdown:SetIsDefaultCallback(function()
		return self.view == nil or self.view.filtersAreDefault;
	end);
	self.FilterDropdown:SetDefaultCallback(function()
		self.store:Dispatch({ type = "ResetCatalogFilters" });
	end);
end

-- Left: into the layer on screen; right: the layers to pick from, as a row's menu does.
function DebindUICatalogMixin:InitNewMacroButton()
	local newMacro = self.NewMacroButton;
	newMacro:SetText(L["SPELL_PICKER_NEW_MACROTEXT"]);
	newMacro:SetWidth(math.max(120, newMacro:GetFontString():GetStringWidth() + 30));
	newMacro:SetScript("OnClick", function(_, mouseButton)
		if (mouseButton == "RightButton") then
			self:OpenLayerMenu(L["SPELL_PICKER_NEW_MACROTEXT"], function(layerID)
				self.store:Dispatch({ type = "OpenNewMacro", layerID = layerID });
			end);
		else
			self.store:Dispatch({ type = "OpenNewMacro" });
		end
	end);
	newMacro:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["SPELL_PICKER_NEW_MACROTEXT"]);
		GameTooltip_AddNormalLine(GameTooltip, L["TYPE_MACROTEXT_DESC"]);
		GameTooltip_AddBlankLineToTooltip(GameTooltip);
		local layerLabel = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(self.view.layerID));
		GameTooltip_AddInstructionLine(GameTooltip, format(L["SPELL_PICKER_LEFT_CLICK_TO_ADD"], layerLabel));
		GameTooltip_AddInstructionLine(GameTooltip, L["SPELL_PICKER_RIGHT_CLICK_TO_ADD"]);
		GameTooltip:Show();
	end);
	newMacro:SetScript("OnLeave", GameTooltip_Hide);
end

-- A SetText of the draw is no typing (Apply sets applying) and the clear button sets "" the same way, so
-- userInput cannot tell them apart: every change that is not the draw's is the reader's.
function DebindUICatalogMixin:OnSearchChanged(box)
	if (not self.applying) then
		self.store:Dispatch({ type = "CatalogSearch", text = box:GetText() });
	end
end

function DebindUICatalogMixin:FilterChecked(name)
	if (self.filterEcho and self.filterEcho[name] ~= nil) then
		return self.filterEcho[name];
	end
	for _, filter in ipairs(self.view.filters) do
		if (filter.name == name) then
			return filter.checked;
		end
	end
	return false;
end

-- The window is subscribed for good, since a hidden window cannot open itself (the main window's reason).
function DebindUICatalogMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.Catalog.nodes, function(model)
		self:Apply(Views.Catalog.View(model));
	end);
end

-- The layers a row can be added to, in the order the tabs stand, as Move to and Copy to list them: the
-- layer on screen is marked, and a pick takes the window there. The menu is not state: it adds one entry
-- and nothing stands over it, so it is opened from the press. The window owns it, which closes it with the
-- window. The entry is held, and a rebuild before the answer finds the same thing in the new build (the
-- model's CurrentEntry).
function DebindUICatalogMixin:OpenLayerMenu(title, pick)
	local current = self.view.layerID;
	MenuUtil.CreateContextMenu(self, function(_, rootDescription)
		rootDescription:CreateTitle(title);
		rootDescription:CreateTitle(L["SPELL_PICKER_ADD_TO"]);
		for _, destination in ipairs(DebindUI.ActionMenu.Destinations()) do
			local label = destination.layerID == current and format(L["CURRENT_TAB_SUFFIX"], destination.label) or destination.label;
			rootDescription:CreateButton(label, function()
				pick(destination.layerID);
			end);
		end
	end);
end

function DebindUICatalogMixin:OpenAddMenu(entry)
	self:OpenLayerMenu(entry.name, function(layerID)
		self.store:Dispatch({ type = "AddFromCatalog", entry = entry, layerID = layerID });
	end);
end

-- What a press on the list names: a heading folds (its (i) opens the group's help page, and it folds nothing),
-- a row adds to the layer on screen (or, replacing, asks to replace), and the right click on a row asks for the
-- layer, which replacing has no use for.
function DebindUICatalogMixin:Press(kind, key, modifiers)
	local replacing = self.view and self.view.mode == "replace";
	if (kind == "header" and modifiers.action == "help") then
		local info = self.view.built.groupInfo[key];
		if (info and info.helpPage) then
			self.store:Dispatch({ type = "ToggleHelp", name = info.helpPage });
		end
	elseif (kind == "header") then
		self.store:Dispatch({ type = "ToggleCatalogGroup", group = key });
	elseif (modifiers.action == "remove") then
		self.store:Dispatch({ type = "RemoveUserSpell", spellID = key.userSpellID });
	elseif (key.isAddRow) then
		-- Not an action: the left click asks for the box, and nothing else a row of the list asks for applies.
		if (modifiers.button == "LeftButton") then
			self.store:Dispatch({ type = "OpenAddUserSpell" });
		end
	elseif (modifiers.button == "LeftButton") then
		self.store:Dispatch({ type = replacing and "ReplaceFromCatalog" or "AddFromCatalog", entry = key });
	elseif (modifiers.button == "RightButton" and not replacing) then
		self:OpenAddMenu(key);
	end
end

-- Chained from the first visible tab: a tab with nothing behind it (the macros tab with no macros) leaves
-- no gap, and PanelTemplates_SetNumTabs anchored them all.
local function LayOutTabs(self, view)
	local shown = {};
	for _, tab in ipairs(view.tabs) do
		shown[tab.key] = tab;
	end
	local previous, checked;
	for i, def in ipairs(Sources.tabs) do
		local tab = self.Tabs[i];
		local entry = shown[def.key];
		tab:SetShown(entry ~= nil);
		if (entry) then
			tab:ClearAllPoints();
			if (previous) then
				tab:SetPoint("TOPLEFT", previous, "TOPRIGHT", 3, 0);
			else
				tab:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 12, 1);
			end
			if (entry.checked) then
				checked = i;
			end
			previous = tab;
		end
	end
	-- A tab never passed to PanelTemplates_SetTab draws its active and inactive art on top of each other.
	PanelTemplates_SetTab(self, checked);
end

function DebindUICatalogMixin:Apply(view)
	if (not view.shown) then
		if (self:IsShown()) then
			-- A close while the button is still held ends the drag with the window still up, as the main window's
			-- does (Frames/Window.lua, HideAsApplied).
			if (self.moving) then
				self:OnDragStop();
			end
			self:Hide();
		end
		self.view = nil;
		return;
	end
	local firstDraw = self.view == nil;
	local tabMoved = self.drawnTab ~= view.activeTab;
	self.view = view;
	self.filterEcho = nil;
	if (not self:IsShown()) then
		self:Show();
	end
	self:SetTitle(view.title);
	-- A new macro is made in the window of the reader's choosing, not over the picks that replacing
	-- stands over.
	self.NewMacroButton:SetEnabled(view.mode == "add");
	LayOutTabs(self, view);

	local hasFilters = #view.filters > 0;
	self.FilterDropdown:SetShown(hasFilters);
	self.SearchBox:ClearAllPoints();
	if (hasFilters) then
		self.SearchBox:SetPoint("RIGHT", self.FilterDropdown, "LEFT", -6, 0);
	else
		self.SearchBox:SetPoint("BOTTOMRIGHT", self.ListInset, "TOPRIGHT", -2, 4);
	end
	self.FilterDropdown:ValidateResetState();

	-- Not while it has focus: the box holds what the reader is typing.
	if (not self.SearchBox:HasFocus() and self.SearchBox:GetText() ~= view.searchText) then
		self.applying = true;
		self.SearchBox:SetText(view.searchText);
		self.applying = nil;
	end

	local searchMoved = self.drawnSearch ~= DebindUI.NormalizeSearch(view.searchText);
	self.binder:Apply({ built = view.built, Row = view.Row });
	-- A new list from the top. A fold keeps the place: the reader is looking at it.
	if (firstDraw or tabMoved or searchMoved) then
		self.ScrollBox:ScrollToBegin();
	end
	self.drawnTab, self.drawnSearch = view.activeTab, DebindUI.NormalizeSearch(view.searchText);

	self.ScrollBox.EmptyText:SetShown(view.emptyText ~= nil);
	if (view.emptyText) then
		self.ScrollBox.EmptyText:SetText(view.emptyText);
	end
end

-- Where it was last put. Never moved, it stands beside the main window on the right where there is one, as v1
-- stood: the two are used side by side.
function DebindUICatalogMixin:OnShow()
	local x, y = DebindUI.SavedPlace(DebindUI.Catalog.SavedVars().pos);
	if (x) then
		DebindUI.AnchorTopLeft(self, x, y);
	elseif (DebindUIWindow:IsShown()) then
		self:ClearAllPoints();
		self:SetPoint("TOPLEFT", DebindUIWindow, "TOPRIGHT", 8, 0);
	else
		self:ClearAllPoints();
		self:SetPoint("CENTER");
	end
	-- Registered while the window is up and let go with it. What changed while it was down is not missed:
	-- opening it rebuilds every tab (the model's ToggleCatalog).
	for event in pairs(EVENT_SOURCES) do
		self:RegisterEvent(event);
	end
end

function DebindUICatalogMixin:OnHide()
	for event in pairs(EVENT_SOURCES) do
		self:UnregisterEvent(event);
	end
	-- A timer already waiting finds a token that is not its own.
	self.token, self.dueAt, self.pending = (self.token or 0) + 1, nil, nil;
end

function DebindUICatalogMixin:OnDragStart()
	self.moving = true;
	self:StartMoving();
end

function DebindUICatalogMixin:OnDragStop()
	self.moving = false;
	DebindUI.Catalog.SavedVars().pos = DebindUI.StopMovingToSave(self);
	-- The macro window picks its side by the edges of the catalog that opened it.
	if (DebindUIEditMacro:IsShown()) then
		DebindUIEditMacro:UpdateSide();
	end
end

-- A burst of one event is one rebuild: the sources that moved are collected, and one timer asks the store
-- for them when the burst has been quiet. A later timer than the waiting one replaces it; an earlier one
-- does not shorten it.
function DebindUICatalogMixin:OnEvent(event)
	local source = EVENT_SOURCES[event];
	if (not source) then
		error("DebindUI: the catalog got " .. tostring(event) .. ", which it did not register for", 0);
	end
	self.pending = self.pending or {};
	self.pending[source] = true;
	local delay = SlowEvent(event) and TALENT_DELAY or DELAY;
	local due = GetTime() + delay;
	if (self.dueAt and self.dueAt >= due) then
		return;
	end
	self.dueAt = due;
	self.token = (self.token or 0) + 1;
	local token = self.token;
	C_Timer.After(delay, function()
		if (token ~= self.token) then
			return;
		end
		local pending = self.pending;
		self.dueAt, self.pending = nil, nil;
		for name in pairs(pending) do
			self.store:Dispatch({ type = "CatalogSourceChanged", source = name });
		end
	end);
end
