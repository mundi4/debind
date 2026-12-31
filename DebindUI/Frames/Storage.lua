local _, DebindUI = ...;

local HideTooltipOf = DebindUI.HideTooltipOf;

-- How far an action is set in under its header.
local DETAIL_ROW_INDENT = 18;

-- A character of an entry by name, or its key where an older string named nobody. Both are the row's, made plain
-- (Storage.lua), since they are drawn as markup if they are not.
local function CharacterName(character)
	return DebindUI.LayerNames.CharacterName(character.name, character.realm, character.owner);
end

local function DateText(stamp)
	local when = date("*t", stamp);
	return FormatShortDate(when.day, when.month, when.year);
end

-- A moment to the minute, for the tooltip: two entries made the same day are told apart by the time.
local function DateTimeText(stamp)
	return format(DebindUI.Core.L["IMPORT_ENTRY_LINE"], DateText(stamp), date("%H:%M", stamp));
end

-- What a row holds, counted: how many classes and characters when `withWho` is set, each left out at 0, then keys
-- and actions.
local function CountsText(counts, withWho)
	local ActionText = DebindUI.ActionText;
	local parts = {};
	if (withWho) then
		for _, noun in ipairs({ "classes", "characters" }) do
			if (counts[noun] > 0) then
				parts[#parts + 1] = ActionText.CountText(noun, counts[noun]);
			end
		end
	end
	parts[#parts + 1] = ActionText.CountText("keys", counts.keys);
	parts[#parts + 1] = ActionText.CountText("actions", counts.actions);
	return table.concat(parts, LIST_DELIMITER);
end

-- One snapshot of the left column: what it is called (in the colour of its class), the date and what it holds on
-- a second line, and the icon of Clique where it came from there.
DebindUIStorageEntryMixin = {};

-- The delete button is a click of its own and does not also pick the row.
function DebindUIStorageEntryMixin:OnLoad()
	local L = DebindUI.Core.L;
	local button = self.DeleteButton;
	button:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "delete");
	end);
	button:SetScript("OnEnter", function()
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["STORAGE_DELETE_ENTRY"]);
		GameTooltip:Show();
	end);
	button:SetScript("OnLeave", function()
		HideTooltipOf(button);
	end);
end

function DebindUIStorageEntryMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

-- What an entry is called, in the colour of its class: the row's title, and the delete question's sentence, from
-- the same function so that the two cannot name it differently. `entry` is { name, colorKey }.
local function TitleOf(entry)
	local text = entry.name or DebindUI.Core.L["STORAGE_ENTRY_UNNAMED"];
	if (entry.colorKey == nil) then
		return text;
	end
	return DebindUI.ActionText.OwnerColor(entry.colorKey):WrapTextInColorCode(text);
end

-- The entry of a delete question as the sentence names it: what the row calls it, then the date the row keeps on
-- its second line, since two entries of one character read alike at the one moment there is no undo.
function DebindUI.StorageEntryLabel(entry)
	return format(DebindUI.Core.L["IMPORT_ENTRY_LINE"], TitleOf(entry), DateText(entry.received));
end

function DebindUIStorageEntryMixin:ShowTooltip()
	local L = DebindUI.Core.L;
	local row = self.row;
	local record = row.record;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, TitleOf(row));
	if (row.description ~= nil) then
		GameTooltip_AddHighlightLine(GameTooltip, row.description);
		GameTooltip_AddBlankLineToTooltip(GameTooltip);
	end
	-- Where it came from, and not which character made it: what is in it says that, in the lines below.
	if (record.source == "clique") then
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_ENTRY_SOURCE_CLIQUE"]);
	elseif (record.source == "made") then
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_ENTRY_SOURCE_MADE"]);
	elseif (record.source == "pasted") then
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_ENTRY_SOURCE_PASTED"]);
	end
	-- Two moments, which are one only for a row made here: `created` travels in the string and `received` is
	-- when it reached this list.
	if (record.created ~= nil) then
		GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_ENTRY_MADE"], DateTimeText(record.created)));
	end
	if (record.source ~= "made") then
		GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_ENTRY_RECEIVED"], DateTimeText(record.received)));
	end
	if (#row.classes > 0) then
		local names = {};
		for i, class in ipairs(row.classes) do
			names[i] = DebindUI.ActionText.ClassColor(class.class):WrapTextInColorCode(class.name);
		end
		GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_ENTRY_CLASSES"], table.concat(names, LIST_DELIMITER)));
	end
	if (#row.characters > 0) then
		local names = {};
		for i, character in ipairs(row.characters) do
			names[i] = CharacterName(character);
		end
		GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_ENTRY_CHARACTERS"], table.concat(names, LIST_DELIMITER)));
	end
	if (record.anonymous) then
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_ENTRY_ANONYMOUS"]);
	end
	-- Without the classes and characters, which the two lines above name.
	GameTooltip_AddNormalLine(GameTooltip, CountsText(row.counts, false));
	GameTooltip:Show();
end

function DebindUIStorageEntryMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIStorageEntryMixin:OnLeave()
	HideTooltipOf(self);
end

-- Compared with what this frame was last given, so a row applied again with the same values writes nothing.
function DebindUIStorageEntryMixin:Apply(row)
	local L = DebindUI.Core.L;
	self.row = row;
	local title = TitleOf(row);
	if (title ~= self.titleText) then
		self.titleText = title;
		self.Name:SetText(title);
	end
	local counts = format(L["IMPORT_ENTRY_LINE"], DateText(row.received), CountsText(row.counts, true));
	if (counts ~= self.countsText) then
		self.countsText = counts;
		self.Counts:SetText(counts);
	end
	-- Where it came from, as a picture beside the words and never in them: a name given later replaces the words
	-- and leaves this. Clique draws its icon from its own folder, so it is asked for through Clique's TOC and
	-- is there only while Clique is installed; without it the question mark stands in, as the client's addon
	-- list does for an addon with no icon.
	local fromClique = row.record.source == "clique";
	if (fromClique ~= self.fromClique) then
		self.fromClique = fromClique;
		self.SourceIcon:SetShown(fromClique);
		if (fromClique) then
			self.SourceIcon:SetTexture(C_AddOns.GetAddOnMetadata("Clique", "IconTexture") or DebindUI.Core.Constants.QUESTION_MARK_ICON);
			self.Name:SetPoint("LEFT", self.SourceIcon, "RIGHT", 4, 0);
		else
			self.Name:SetPoint("LEFT", 10, 7);
		end
	end
	if (row.picked ~= self.picked) then
		self.picked = row.picked;
		self.SelectedHighlight:SetShown(row.picked);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- The row for the whole account as it is now, above every snapshot. Nothing on it can be deleted, so where a
-- snapshot row will have its delete button this one has its mark.
DebindUIStorageLiveMixin = {};

function DebindUIStorageLiveMixin:OnLoad()
	local L = DebindUI.Core.L;
	self.Name:SetText(BLUE_FONT_COLOR:WrapTextInColorCode(L["STORAGE_LIVE_TITLE"]));
	local mark = self.LiveMark;
	mark:SetScript("OnEnter", function()
		GameTooltip:SetOwner(mark, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["STORAGE_LIVE_TITLE"]);
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_LIVE_MARK_TOOLTIP"], true);
		GameTooltip:Show();
	end);
	mark:SetScript("OnLeave", function()
		HideTooltipOf(mark);
	end);
end

function DebindUIStorageLiveMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

function DebindUIStorageLiveMixin:OnEnter()
	local L = DebindUI.Core.L;
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, L["STORAGE_LIVE_TITLE"]);
	GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_LIVE_DESC"], L["STORAGE_CREATE_FROM_ACCOUNT"]), true);
	GameTooltip:Show();
end

function DebindUIStorageLiveMixin:OnLeave()
	HideTooltipOf(self);
end

function DebindUIStorageLiveMixin:Apply(row)
	local counts = CountsText(row.counts, true);
	if (counts ~= self.countsText) then
		self.countsText = counts;
		self.Counts:SetText(counts);
	end
	if (row.picked ~= self.picked) then
		self.picked = row.picked;
		self.SelectedHighlight:SetShown(row.picked);
	end
end

-- The heading over the snapshots, under the live row.
DebindUIStorageHeaderMixin = {};

function DebindUIStorageHeaderMixin:OnLoad()
	self.Name:SetText(DebindUI.Core.L["STORAGE_SNAPSHOTS_HEADER"]);
end

function DebindUIStorageHeaderMixin:Apply()
end

-- The page the panel's help portrait opens, and the one it is lit for (Window.lua's Apply).
DebindUIStoragePanelMixin = { helpTopic = "storage" };

-- The rows that are no snapshot: the live row and the heading.
local function TemplateOfRow(item)
	if (item == DebindUI.Storage.LIVE) then
		return "DebindUIStorageLiveTemplate";
	elseif (item == DebindUI.Storage.SNAPSHOTS_HEADER) then
		return "DebindUIStorageHeaderTemplate";
	end
	return nil;
end

function DebindUIStoragePanelMixin:OnLoad()
	self.entryList = DebindUI.ListBinder.NewGrouped(self.List.ContentArea, {
		header = "DebindUIStorageHeaderTemplate",
		item = "DebindUIStorageEntryTemplate",
		itemOf = TemplateOfRow,
	}, {
		onPress = function(_, item, modifiers)
			if (modifiers.action == "delete") then
				self.store:Dispatch({ type = "AskDeleteStoreEntry", id = item });
			elseif (modifiers.button == "RightButton") then
				self.store:Dispatch({ type = "RequestStorageMenu", id = item });
			else
				self.store:Dispatch({ type = "PickStorageRow", item = item });
			end
		end,
		onMenu = function(owner, request, list)
			local menu = list.Menu(request);
			DebindUI.ActionMenu.Show(owner, { self:MenuItem(DebindUI.Core.L["STORAGE_ENTRY_EDIT"], menu.edit) }, {});
		end,
	});
	self:InitDetail();
	self:InitSwitchDetail();
	self:InitPreviewTabs();
	self:InitCreatePortrait();
	self:InitHelpPortrait();
end

-- The tabs over the right column as the client's tab strip, told the tab by the draw as the Switches panel's are
-- (DebindUISwitchesPanelMixin:InitDetailTabs says why the callback answers true).
function DebindUIStoragePanelMixin:InitPreviewTabs()
	local L = DebindUI.Core.L;
	local tabs = self.PreviewTabs;
	self.tabIDs, self.tabKeys = {}, {};
	for _, tab in ipairs(DebindUI.StorageSwitches.TABS) do
		local id = tabs:AddTab(L[tab.title]);
		self.tabIDs[tab.key] = id;
		self.tabKeys[id] = tab.key;
	end
	tabs:SetTabSelectedCallback(function(tabID, isUserAction)
		self.store:Dispatch({ type = "PickStoragePreviewTab", tab = self.tabKeys[tabID] });
		if (isUserAction) then
			tabs:PlayTabSelectSound();
		end
		return true;
	end);
end

-- The strip, and which face of the column stands under it.
function DebindUIStoragePanelMixin:ApplyTabs(tabs)
	local strip = self.PreviewTabs;
	strip:SetShown(tabs.shown);
	if (tabs.switchesReason ~= self.switchesReason) then
		self.switchesReason = tabs.switchesReason;
		strip:SetTabEnabled(self.tabIDs.switches, tabs.switchesReason == nil, tabs.switchesReason);
	end
	if (tabs.tab ~= self.drawnTab) then
		self.drawnTab = tabs.tab;
		strip:SetTabVisuallySelected(self.tabIDs[tabs.tab]);
	end
	local onSwitches = tabs.tab == "switches";
	self.Detail:SetShown(not onSwitches);
	self.SwitchDetail:SetShown(onSwitches);
end

-- The height of the band over a column, the box over the right one standing in it.
local HEADER_HEIGHT = 28;

-- A verb of the right column, under it: its label, the width the label needs, and a tooltip that says why it is grey.
-- UIPanelDynamicResizeButtonTemplate fits the width to the label in its own OnLoad, which runs before the label is
-- set here, so it is asked again after. A grey button answers the cursor only because Storage.xml gives it
-- motionScriptsWhileDisabled.
local function InitVerbButton(button, label, reasonOf)
	button:SetText(label);
	DynamicResizeButton_Resize(button);
	button:SetScript("OnEnter", function()
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, label);
		local reason = reasonOf();
		if (reason ~= nil) then
			GameTooltip_AddErrorLine(GameTooltip, reason, true);
		end
		GameTooltip:Show();
	end);
	button:SetScript("OnLeave", GameTooltip_Hide);
end

-- The right column: a header for each place the cells are put, and under an open one its actions, indented.
function DebindUIStoragePanelMixin:InitDetail()
	local detail = self.Detail;
	detail:SetHeader(HEADER_HEIGHT);
	self.detailList = DebindUI.ListBinder.NewGrouped(detail.ContentArea, {
		header = "DebindUIStorageDetailHeaderTemplate",
		item = "DebindUIStorageDetailRowTemplate",
		indent = DETAIL_ROW_INDENT,
	}, {
		onPress = function(kind, item, modifiers)
			if (kind == "header") then
				self.store:Dispatch({ type = modifiers.action == "check" and "ToggleStorageBucketTicks" or "ToggleStorageFold", bucket = item });
			elseif (modifiers.button == "RightButton") then
				self.store:Dispatch({ type = "RequestStorageRowMenu", row = item });
			else
				self.store:Dispatch({ type = "ToggleStorageTick", row = item });
			end
		end,
		onMenu = function(owner, request, list)
			self:OpenRowMenu(owner, list.Menu(request));
		end,
		onLoaded = function()
			DebindUI.Inputs.SendNameAndIconChanged(self.store);
		end,
	});
	local all = detail.SelectAll;
	DebindUI.TriStateCheck.NormalizeCheckMark(all);
	all:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleStorageAllTicks" });
		-- The box turned itself over before this ran; what it shows is the model's to say.
		DebindUI.TriStateCheck.SetTriState(all, self.selectAllState);
	end);

	local L = DebindUI.Core.L;
	InitVerbButton(detail.AddButton, L["STORAGE_ADD"], function()
		return self.addReason;
	end);
	detail.AddButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "OpenStorageAdd" });
	end);
	InitVerbButton(detail.ShareButton, L["STORAGE_COPY"], function()
		return self.shareReason;
	end);
	detail.ShareButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CreateStoreShareCode" });
	end);
	-- The client's word for it, in every locale (grouping-the-storage-preview-by-key.md 1).
	detail.ViewDropdown:SetText(VIEW);
	detail.ViewDropdown:SetupMenu(function(_, rootDescription)
		self:ViewMenu(rootDescription);
	end);
end

-- The Switches face: a header for each switch, and under an open one its rows. No band over the list and no
-- indent under a header: there is no box or [View] to stand in a band, and a row's own cells (name, icon,
-- check, [Add...]) take the width. A header takes a press and its button another, and a row only on its [Add...],
-- whose menu opens on that button.
function DebindUIStoragePanelMixin:InitSwitchDetail()
	local column = self.SwitchDetail;
	self.switchList = DebindUI.ListBinder.NewGrouped(column.ContentArea, {
		header = "DebindUIStorageSwitchHeaderTemplate",
		item = "DebindUIStorageSwitchRowTemplate",
	}, {
		onPress = function(kind, item, modifiers)
			if (kind == "header" and modifiers.action == "add") then
				self.store:Dispatch({ type = "RequestStorageSwitchWhole", name = item });
			elseif (kind == "header") then
				self.store:Dispatch({ type = "ToggleStorageSwitchFold", name = item });
			else
				self.store:Dispatch({ type = "RequestStorageSwitchMenu", row = item });
			end
		end,
		onMenu = function(owner, request, list)
			self:OpenSwitchMenu(owner.AddButton, list.Menu(request));
		end,
	});
	column.HelpLink:SetPage("missing-switch", function(page)
		self.store:Dispatch({ type = "ToggleHelp", name = page });
	end);
end

-- [Add...]'s list (StorageSwitches.RowMenu): a layer per line in the Switches panel's names, the one that decides
-- the switch here in blue, as that panel's list draws it. After each name, what a press does to that layer. **A layer
-- that already holds the row is grey and says so on its own line, not in a tooltip** (owner,
-- `importing-switches-row-by-row.md` 2-2): the eye looking down the list for a place reads the line. **A macro
-- conditional a press would replace is in the line's tooltip**: a menu is as wide as its widest line, and a
-- conditional has no length limit once stored. Then the row's own macro conditional, grey with its reason in the
-- tooltip as the Actions tab's "View macro text" is.
function DebindUIStoragePanelMixin:OpenSwitchMenu(owner, menu)
	local L = DebindUI.Core.L;
	local LayerNames = DebindUI.LayerNames;
	local nodes = {};
	for i, layer in ipairs(menu.layers) do
		local label = LayerNames.LayerLabel(layer.tab, layer.side);
		-- Not on a line that is off: the menu greys one by its font colour, which a colour code in the text beats, so
		-- the deciding layer's name would stay blue on a line that cannot be pressed.
		if (layer.winner and not layer.same) then
			label = BLUE_FONT_COLOR:WrapTextInColorCode(label);
		end
		local does;
		if (layer.same) then
			does = L["STORAGE_SWITCH_SAME"];
		elseif (layer.holds) then
			does = format(L["STORAGE_SWITCH_REPLACES"],
				DebindUI.ActionText.DescribeSwitchRow(layer.holds.mode, layer.holds.resetValue));
		elseif (layer.fills) then
			does = L["STORAGE_SWITCH_FILLS"];
		end
		if (does) then
			label = label .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode(does);
		end
		nodes[i] = self:MenuItem(label, layer);
		local replacedExpr = layer.holds
			and select(3, DebindUI.ActionText.SwitchRowParts(layer.holds.mode, layer.holds.resetValue, layer.holds.expr));
		if (replacedExpr) then
			nodes[i].tooltip = { { kind = "normal", text = replacedExpr, wrap = true } };
		end
		if (layer.same) then
			nodes[i].enabled = function()
				return false;
			end;
		end
	end
	nodes[#nodes + 1] = { kind = "divider" };
	nodes[#nodes + 1] = self:MenuItem(L["STORAGE_VIEW_SWITCH_EXPR"], menu.viewExpr);
	DebindUI.ActionMenu.Show(owner, nodes, {});
end

-- The two groupings as radios, the one on screen selected, and the key view grey with its reason where it cannot be
-- had; then a divider and the folds, as the collections journals keep their check all and uncheck all in the filter
-- menu. Built again each time the menu opens, from the grouping the last draw gave (ApplyGrouping); a radio closes
-- the menu, so no draw is waited for while it stands.
function DebindUIStoragePanelMixin:ViewMenu(rootDescription)
	local L = DebindUI.Core.L;
	local store = self.store;
	local grouping = self.grouping or { view = "layer" };
	for _, item in ipairs({ { view = "layer", label = L["STORAGE_VIEW_LAYER"] }, { view = "key", label = L["SORT_BY_KEY"] } }) do
		local radio = rootDescription:CreateRadio(item.label, function()
			return grouping.view == item.view;
		end, function()
			store:Dispatch({ type = "SetStorageView", view = item.view });
		end);
		local reason = item.view == "key" and grouping.keyReason or nil;
		if (reason ~= nil) then
			radio:SetEnabled(false);
			radio:SetTooltip(function(tooltip)
				GameTooltip_SetTitle(tooltip, item.label);
				GameTooltip_AddErrorLine(tooltip, reason, true);
			end);
		end
	end
	rootDescription:CreateDivider();
	rootDescription:CreateButton(L["STORAGE_EXPAND_ALL"], function()
		store:Dispatch({ type = "FoldAllStorageHeaders", folded = false });
	end);
	rootDescription:CreateButton(L["STORAGE_COLLAPSE_ALL"], function()
		store:Dispatch({ type = "FoldAllStorageHeaders", folded = true });
	end);
end

function DebindUIStoragePanelMixin:ApplyGrouping(grouping)
	self.grouping = grouping;
end

-- [Add to my bindings]: on once something is ticked, else grey with the reason its tooltip gives.
function DebindUIStoragePanelMixin:ApplyAdd(add)
	self.addReason = add.reason;
	self.Detail.AddButton:SetEnabled(add.enabled);
end

-- [Create share code], the same way.
function DebindUIStoragePanelMixin:ApplyShare(share)
	self.shareReason = share.reason;
	self.Detail.ShareButton:SetEnabled(share.enabled);
end

-- An item of a row's menu, drawn by the action menu's drawing layer (ActionMenu.Show), which greys an item that has
-- a reason and gives the reason in its tooltip. `item` is the model's, asked as the menu opens (Storage.EntryMenu,
-- StorageDetail.RowMenu); a click sends the command the model put on it.
function DebindUIStoragePanelMixin:MenuItem(label, item)
	if (item.reason ~= nil) then
		return { kind = "button", label = label, blocked = item.reason };
	end
	local store = self.store;
	return { kind = "button", label = label, press = function()
		store:Dispatch(item.command);
	end };
end

function DebindUIStoragePanelMixin:OpenRowMenu(owner, menu)
	local L = DebindUI.Core.L;
	DebindUI.ActionMenu.Show(owner, {
		self:MenuItem(L["STORAGE_VIEW_MACRO_TEXT"], menu.viewMacro),
		self:MenuItem(L["STORAGE_DELETE_ACTION"], menu.deleteOne),
		self:MenuItem(format(L["STORAGE_DELETE_SELECTED"], menu.deleteTicked.count), menu.deleteTicked),
	}, {});
end

-- The box over the column and its caption: both numbers, since one on its own reads as the total. A state and
-- not a verb, as the box picks everything up and puts everything down.
function DebindUIStoragePanelMixin:ApplySelectAll(selectAll)
	local all = self.Detail.SelectAll;
	all:SetShown(selectAll.shown);
	self.selectAllState = selectAll.state;
	DebindUI.TriStateCheck.SetTriState(all, selectAll.state);
	local text = format(DebindUI.Core.L["EXPORT_SELECTED_COUNT"], selectAll.ticked, selectAll.total);
	if (text ~= self.selectAllText) then
		self.selectAllText = text;
		all.Text:SetText(text);
		DebindUI.TriStateCheck.ExtendHitRectOverLabel(all);
	end
end

-- "From Clique..." stands even where there is nothing to make from it, grey with why: an item that comes and goes
-- with Clique is one the reader never learns is there.
function DebindUIStoragePanelMixin:CreateMenuNodes(menu)
	local L = DebindUI.Core.L;
	local store = self.store;
	local function Press(command)
		return function()
			store:Dispatch(command);
		end;
	end
	local clique = { kind = "button", label = L["STORAGE_CREATE_FROM_CLIQUE"], blocked = menu.cliqueReason };
	if (menu.cliqueProfiles ~= nil) then
		clique.children = {};
		for i, profile in ipairs(menu.cliqueProfiles) do
			local users = #profile.users > 0 and format(L["STORAGE_CLIQUE_PROFILE_USERS"], table.concat(profile.users, LIST_DELIMITER))
				or L["STORAGE_CLIQUE_PROFILE_NO_USERS"];
			clique.children[i] = { kind = "button", label = profile.name, blocked = profile.reason,
				tooltip = { { kind = "normal", text = users }, { kind = "normal", text = DebindUI.ActionText.CountText("actions", profile.actions) } },
				press = Press({ type = "CreateStoreEntry", source = "clique", profile = profile.key }) };
		end
	end
	return {
		{ kind = "button", label = L["STORAGE_CREATE_FROM_CHARACTER"], press = Press({ type = "CreateStoreEntry", source = "character" }) },
		{ kind = "button", label = L["STORAGE_CREATE_FROM_ACCOUNT"], press = Press({ type = "CreateStoreEntry", source = "account" }) },
		{ kind = "button", label = L["STORAGE_CREATE_FROM_CODE"], press = Press({ type = "OpenStoragePaste" }) },
		clique,
	};
end

-- The [+]: where a new snapshot comes from. A press asks rather than making one.
function DebindUIStoragePanelMixin:InitCreatePortrait()
	local L = DebindUI.Core.L;
	local portrait = self.PortraitRow.CreatePortrait;
	portrait:SetScript("OnClick", function(button)
		DebindUI.ActionMenu.Show(button, self:CreateMenuNodes(self.CreateMenu()), {});
	end);
	portrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["STORAGE_CREATE"]);
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_CREATE_TOOLTIP"]);
		GameTooltip_AddInstructionLine(GameTooltip, L["STORAGE_CREATE_INSTRUCTION"]);
		GameTooltip:Show();
	end);
	portrait:SetScript("OnLeave", GameTooltip_Hide);
end

function DebindUIStoragePanelMixin:InitHelpPortrait()
	local L = DebindUI.Core.L;
	local portrait = self.PortraitRow.HelpPortrait;
	portrait:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ToggleHelp", name = self.helpTopic });
	end);
	portrait:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_BOTTOM");
		GameTooltip_SetTitle(GameTooltip, L["HELP_TOPICS"]);
		GameTooltip_AddNormalLine(GameTooltip, L["HELP_PORTRAIT_DESC"]);
		GameTooltip:Show();
	end);
	portrait:SetScript("OnLeave", GameTooltip_Hide);
end

-- Both columns, subscribed while the panel can be seen, as the other panels' columns are (DebindUI.DrawWhileShown).
function DebindUIStoragePanelMixin:Bind(store)
	self.store = store;
	DebindUI.DrawWhileShown(self, store, DebindUI.Views.Storage, function(view)
		self.CreateMenu = view.CreateMenu;
		self.entryList:Apply(view.list);
		DebindUI.ShowEmptyText(self.List, view.list.emptyText);
		self:ApplyTabs(view.tabs);
		-- Only the face on screen is worked out (Storage.View); the other keeps what it last drew, out of sight.
		if (view.detail) then
			self.detailList:Apply(view.detail.list);
			DebindUI.ShowEmptyText(self.Detail, view.detail.emptyText);
			self:ApplySelectAll(view.detail.selectAll);
			self:ApplyAdd(view.detail.add);
			self:ApplyShare(view.detail.share);
			self:ApplyGrouping(view.detail.grouping);
		else
			self.switchList:Apply(view.switches.list);
			DebindUI.ShowEmptyText(self.SwitchDetail, view.switches.emptyText);
		end
	end);
end
