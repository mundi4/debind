local _, DebindUI = ...;

-- The macro window drawn: what Views.EditMacro says is up. The text boxes send what was typed as an
-- intent, and the draw never writes to a box that has the focus (the reader's own typing is ahead of
-- the state it is about to be drawn from).
DebindUIEditMacroMixin = {};

local QUESTION_MARK = DebindUI.Core.Constants.QUESTION_MARK_ICON;

-- v1's macro window keeps its content this far from the border (DebindMacroFrame's Editor).
local CONTENT_INSET = 14;
-- The help page the (i) at the macro box leads to.
local MACRO_HELP_TOPIC = "custom-macro";
-- The window is the size of the view it shows: v1's macro window for the body, and for the name and icon
-- the client's icon picker popup that v1 opened over it (IconSelectorPopupFrameTemplate).
local VIEW_SIZE = { body = { 338, 410 }, nameIcon = { 525, 495 } };

-- **Not client globals**: the client defines neither name (both read as nil, and SetMaxLetters(nil)
-- raised in OnLoad). They are v1's own limits, 32 and 1000 (DebindUI.lua at 819e2ce), and a custom
-- macro is a string of ours, so they are not the game's macro limits either.
local MACRO_NAME_CHAR_LIMIT = 32;
local MACRO_CHAR_LIMIT = 1000;

-- What the cursor can carry that has an icon to take (IconSelectorPopupFrameTemplate's own list).
local CURSOR_TYPES = { item = true, spell = true, mount = true, battlepet = true, macro = true, outfit = true };

local FILTERS = {
	{ filter = "all", text = ICON_FILTER_ALL },
	{ filter = "spell", text = ICON_FILTER_SPELL },
	{ filter = "item", text = ICON_FILTER_ITEM },
};

-- The client's lists, as its own icon picker fills them: what the character's spells show first, then the
-- spell icons, and the item icons apart. Built when the name and icon view is first drawn and let go when
-- the window closes: tens of thousands of entries are not for a window that is mostly closed. **Ours and
-- not the picker's shared list**: filling the shared one taints it for the client's own pickers.
local function BuildIconSets()
	local extras = {};
	local provider = CreateAndInitFromMixin(IconDataProviderMixin, IconDataProviderExtraType.Spellbook, true);
	for _, icon in ipairs(provider.extraIcons) do
		extras[#extras + 1] = icon;
	end
	local function Named(...)
		local names = {};
		for _, fill in ipairs({ ... }) do
			fill(names);
		end
		local icons = {};
		for i = 1, #names do
			icons[i] = tonumber(names[i]) or ([[INTERFACE\ICONS\]] .. names[i]);
		end
		return icons;
	end
	return {
		extras = extras,
		spell = Named(GetLooseMacroIcons, GetMacroIcons),
		item = Named(GetLooseMacroItemIcons, GetMacroItemIcons),
	};
end

-- The list the grid holds for a filter: the question mark first, then (for every filter that holds
-- spells) what the character's spells show, then each kind asked for. An icon stands once.
local function ComposeIcons(sets, filter)
	local icons = { QUESTION_MARK };
	local seen = { [QUESTION_MARK] = true };
	local function Add(list)
		for i = 1, #list do
			local icon = list[i];
			if (not seen[icon]) then
				seen[icon] = true;
				icons[#icons + 1] = icon;
			end
		end
	end
	if (filter ~= "item") then
		Add(sets.extras);
		Add(sets.spell);
	end
	if (filter ~= "spell") then
		Add(sets.item);
	end
	return icons;
end

-- The icon of what the cursor carries, or nil.
local function IconOfCursor()
	-- One call: the cursor can change between two. For a spell the second value is the slot and the spell
	-- is the fourth.
	local cursorType, id, _, spellID = GetCursorInfo();
	if (not CURSOR_TYPES[cursorType]) then
		return nil;
	end
	if (cursorType == "item") then
		return (select(10, C_Item.GetItemInfo(id)));
	elseif (cursorType == "spell") then
		return spellID and C_Spell.GetSpellTexture(spellID) or nil;
	elseif (cursorType == "mount") then
		return (select(3, C_MountJournal.GetMountInfoByID(id)));
	elseif (cursorType == "battlepet") then
		return (select(9, C_PetJournal.GetPetInfoByPetID(id)));
	elseif (cursorType == "macro") then
		return (select(2, GetMacroInfo(id)));
	elseif (C_TransmogOutfitInfo) then
		local info = C_TransmogOutfitInfo.GetOutfitInfo(id);
		return info and info.icon;
	end
end

function DebindUIEditMacroMixin:OnLoad()
	local L = DebindUI.Core.L;
	local body, nameIcon = self.BodyView, self.NameIconView;
	-- v1's macro window has no title and keeps its content 14 from the border, which is much closer than
	-- the dialog template's 40; the body view is placed against ContentArea, so moving it moves them.
	self.Title:Hide();
	self.ContentArea:ClearAllPoints();
	self.ContentArea:SetPoint("TOPLEFT", CONTENT_INSET, -CONTENT_INSET);
	self.ContentArea:SetPoint("BOTTOMRIGHT", -CONTENT_INSET, CONTENT_INSET);

	body.ChangeButton:SetText(CHANGE_MACRO_NAME_ICON);
	body.CancelButton:SetText(L["MACROFRAME_CANCEL"]);
	body.SaveButton:SetText(SAVE);
	body.ChangeButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ChangeEditMacroNameIcon" });
	end);
	body.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CancelEditMacro" });
	end);
	-- The label alone would be read as "undo my typing"; what it does is close without saving.
	body.CancelButton:SetScript("OnEnter", function(button)
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["MACROFRAME_CANCEL"]);
		GameTooltip_AddNormalLine(GameTooltip, L["MACROFRAME_CANCEL_DESC"]);
		GameTooltip:Show();
	end);
	body.CancelButton:SetScript("OnLeave", GameTooltip_Hide);
	body.SaveButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "SaveEditMacro" });
	end);
	body.SaveButton.Tip:Init(format(L["MACROFRAME_UNSAVED"], SAVE));
	-- The help window is not this window's: it stands over the macro and is closed by pressing this again.
	body.HelpButton:SetPage(MACRO_HELP_TOPIC, function(page)
		self.store:Dispatch({ type = "ToggleHelp", name = page });
	end);

	-- The box is v1's: a plain scroll frame over a backdrop, with the client's scrolling-edit helpers.
	local editor = body.Editor;
	local editBox = editor.EditBox;
	editBox:SetMaxLetters(MACRO_CHAR_LIMIT);
	-- The edit box is as big as the part of the scroll frame that shows, so that it scrolls by lines.
	editor:SetScript("OnSizeChanged", function(scrollFrame, width, height)
		scrollFrame.EditBox:SetSize(width, height);
	end);
	-- A SetText of the draw is no typing and sends nothing.
	editBox:SetScript("OnTextChanged", function(box, userInput)
		ScrollingEdit_OnTextChanged(box, box:GetParent());
		self:ShowCount(box);
		if (userInput) then
			self.store:Dispatch({ type = "EditMacroBody", text = box:GetText() });
		end
	end);
	editBox:SetScript("OnCursorChanged", ScrollingEdit_OnCursorChanged);
	editBox:SetScript("OnUpdate", function(box, elapsed)
		ScrollingEdit_OnUpdate(box, elapsed, box:GetParent());
	end);
	editBox:SetScript("OnEscapePressed", EditBox_ClearFocus);
	-- A multi-line box takes the focus only where there is text, and the empty room under the last
	-- line is most of the box for a two-line macro; the backdrop passes a click there on as well.
	editBox:SetScript("OnMouseDown", editBox.SetFocus);
	body.EditBackdrop:SetScript("OnMouseDown", function()
		editBox:SetFocus();
	end);
	ScrollingEdit_OnCursorChanged(editBox, 0, 0, 0, 0);

	nameIcon.NameLabel:SetText(format(L["MACRO_POPUP_TEXT"], MACRO_NAME_CHAR_LIMIT));
	nameIcon.OkayButton:SetText(OKAY);
	nameIcon.CancelButton:SetText(CANCEL);
	nameIcon.OkayButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "OkayEditMacroNameIcon" });
	end);
	nameIcon.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CancelEditMacroNameIcon" });
	end);
	local nameBox = nameIcon.NameBox;
	nameBox:SetFontObject(ChatFontNormal);
	nameBox:SetMaxLetters(MACRO_NAME_CHAR_LIMIT);
	nameBox:SetScript("OnTextChanged", function(box, userInput)
		if (not userInput) then
			return;
		end
		local text = box:GetText();
		-- A `"` is taken out here as well as in the state: the box has the focus, so the draw would not
		-- write the state's text back over it.
		local stripped = text:gsub('"', "");
		if (stripped ~= text) then
			box:SetText(stripped);
		end
		self.store:Dispatch({ type = "EditMacroName", text = stripped });
	end);
	-- As in the client's picker: Enter is [Okay] (the model takes it only over a name) and ESC is [Cancel].
	nameBox:SetScript("OnEnterPressed", function()
		self.store:Dispatch({ type = "OkayEditMacroNameIcon" });
	end);
	nameBox:SetScript("OnEscapePressed", function()
		self.store:Dispatch({ type = "CancelEditMacroNameIcon" });
	end);

	-- Clicking the icon that is picked brings it into sight in the list.
	nameIcon.SelectedIconArea.SelectedIconButton:SetScript("OnClick", function()
		if (self.iconIndex) then
			nameIcon.IconSelector:ScrollToSelectedIndex();
		end
	end);

	local dropdown = nameIcon.IconTypeDropdown;
	dropdown:SetWidth(150);
	dropdown:SetupMenu(function(_, root)
		for _, row in ipairs(FILTERS) do
			root:CreateRadio(row.text, function(filter)
				return self.drawnFilter == filter;
			end, function(filter)
				self.store:Dispatch({ type = "EditMacroIconFilter", filter = filter });
			end, row.filter);
		end
	end);

	local selector = nameIcon.IconSelector;
	-- The template puts its scroll bar 5 outside the grid, over the window's border; the client's own icon
	-- picker moves it inside with these three numbers (IconSelectorPopupFrameTemplateMixin:OnLoad).
	selector:AdjustScrollBarOffsets(-14, -4, 6);
	selector:SetSetupCallback(function(button, _, icon)
		button:SetIconTexture(icon);
	end);
	selector:SetSelectedCallback(function(_, icon)
		self.store:Dispatch({ type = "EditMacroIcon", icon = icon });
	end);
end

-- The window is subscribed for good, since a hidden window cannot open itself (the same reason the main
-- window is).
function DebindUIEditMacroMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.EditMacro.nodes, function(model)
		self:Apply(Views.EditMacro.View(model));
	end);
end

-- On the side of the main window with room for it, the right by default. Not its child: a child is shut in
-- the main window's strata and level, which is what keeps this one from being raised by hand.
function DebindUIEditMacroMixin:UpdateSide()
	-- Beside the window that opened it: an unmoved catalog stands where this would, to the right of the main one.
	local main = self.owner == "catalog" and DebindUICatalog or DebindUIWindow;
	local left, right = main:GetLeft(), main:GetRight();
	if (not left or not right) then
		return;
	end
	local width = self:GetWidth();
	local flip = right + width > UIParent:GetRight() and left - width >= UIParent:GetLeft();
	self:ClearAllPoints();
	if (flip) then
		self:SetPoint("TOPRIGHT", main, "TOPLEFT", 0, 0);
	else
		self:SetPoint("TOPLEFT", main, "TOPRIGHT", 0, 0);
	end
end

function DebindUIEditMacroMixin:ShowCount(box)
	self.BodyView.Count:SetFormattedText("%d/%d", box:GetNumLetters(), MACRO_CHAR_LIMIT);
end

-- Over the grid, the picker shows a drop area while the cursor carries something with an icon, and the
-- grid, its label and the dropdown stand aside.
function DebindUIEditMacroMixin:UpdateDragArea()
	local nameIcon = self.NameIconView;
	local dragging = CURSOR_TYPES[(GetCursorInfo())] == true;
	nameIcon.IconDragArea:SetShown(dragging);
	nameIcon.IconLabel:SetShown(not dragging);
	nameIcon.IconTypeDropdown:SetShown(not dragging);
	nameIcon.IconSelector:SetShown(not dragging);
end

function DebindUIEditMacroMixin:OnEvent(event)
	if (event == "CURSOR_CHANGED") then
		self:UpdateDragArea();
	elseif (event == "GLOBAL_MOUSE_UP" and DoesAncestryIncludeAny(self, GetMouseFoci())) then
		-- A release over the window while the cursor carries something takes its icon.
		local icon = IconOfCursor();
		if (icon) then
			ClearCursor();
			self.scrollToIcon = true;
			self.store:Dispatch({ type = "EditMacroIcon", icon = icon });
		end
	end
end

local function SetIcon(texture, icon)
	if (type(icon) == "string" and icon:sub(1, 2) == "A:") then
		texture:SetAtlas(icon:sub(3));
	else
		texture:SetTexture(icon);
	end
end

-- A box with the focus is the reader's: writing to it would move their cursor.
local function SetTextUnlessTyping(box, text)
	if (not box:HasFocus() and box:GetText() ~= text) then
		box:SetText(text);
	end
end

function DebindUIEditMacroMixin:DrawBody(view)
	local body = self.BodyView;
	body.Name:SetText(view.name or "");
	SetIcon(body.Icon, view.icon);
	local editBox = body.Editor.EditBox;
	SetTextUnlessTyping(editBox, view.body);
	self:ShowCount(editBox);
	body.SaveButton.Tip:SetShown(view.unsaved);
end

function DebindUIEditMacroMixin:DrawNameIcon(view)
	local nameIcon = self.NameIconView;
	SetTextUnlessTyping(nameIcon.NameBox, view.name);
	nameIcon.OkayButton:SetEnabled(view.canOkay);
	local selector = nameIcon.IconSelector;
	-- The lists are built after the view is shown: the selector builds its grid on its first OnShow and
	-- asks for the count then, and a list set again afterwards is drawn again from the top.
	if (self.iconSets == nil) then
		self.iconSets = BuildIconSets();
	end
	if (self.drawnFilter ~= view.iconFilter) then
		self.drawnFilter = view.iconFilter;
		self.icons = ComposeIcons(self.iconSets, view.iconFilter);
		selector:SetSelectionsArray(self.icons);
		self.iconIndex = nil;
		self.scrollToIcon = true;
	end
	-- The list is searched once per icon picked or list built, not once per draw: every letter typed in
	-- the name box is a draw.
	if (self.drawnIcon ~= view.icon or self.iconIndex == nil) then
		self.drawnIcon = view.icon;
		local index;
		for i = 1, #self.icons do
			if (self.icons[i] == view.icon) then
				index = i;
				break;
			end
		end
		self.iconIndex = index or false;
		selector:SetSelectedIndex(index);
		if (self.scrollToIcon and index) then
			selector:ScrollToSelectedIndex();
		end
		-- The picked icon beside the name, and whether the list holds it.
		local area = nameIcon.SelectedIconArea;
		area.SelectedIconButton.Icon:SetTexture(view.icon);
		local description = area.SelectedIconText.SelectedIconDescription;
		if (index) then
			description:SetText(ICON_SELECTION_CLICK);
			description:SetFontObject(GameFontHighlightSmall);
		else
			description:SetText(ICON_SELECTION_NOTINLIST);
			description:SetFontObject(GameFontDisableSmall);
		end
		area.SelectedIconText:Layout();
	end
	self.scrollToIcon = false;
end

function DebindUIEditMacroMixin:Apply(view)
	if (not view.shown) then
		if (self:IsShown()) then
			self:Hide();
		end
		self:UnregisterEvent("CURSOR_CHANGED");
		self:UnregisterEvent("GLOBAL_MOUSE_UP");
		-- Let go with the window, as the shared picker's own list is let go with its popup.
		if (self.icons ~= nil) then
			self.iconSets, self.icons, self.iconIndex, self.drawnIcon, self.drawnFilter = nil, nil, nil, nil, nil;
			self.NameIconView.IconSelector:SetSelectionsArray({});
		end
		self.drawnView, self.owner = nil, nil;
		return;
	end
	local changed = view.view ~= self.drawnView;
	if (changed) then
		self.drawnView = view.view;
		self:SetSize(unpack(VIEW_SIZE[view.view]));
		self.BodyView:SetShown(view.view == "body");
		self.NameIconView:SetShown(view.view == "nameIcon");
		-- Coming to the icons, the one that is picked is brought into sight once. The lists stay across
		-- trips (drawnFilter), and only where the picked icon stands in the list is looked for again.
		self.scrollToIcon = view.view == "nameIcon";
		self.iconIndex = nil;
		if (view.view == "nameIcon") then
			self:RegisterEvent("CURSOR_CHANGED");
			self:RegisterEvent("GLOBAL_MOUSE_UP");
			self:UpdateDragArea();
		else
			self:UnregisterEvent("CURSOR_CHANGED");
			self:UnregisterEvent("GLOBAL_MOUSE_UP");
		end
	end
	-- Placed after the size is set: which side has room depends on the width, and on who opened it.
	local ownerMoved = view.owner ~= self.owner;
	self.owner = view.owner;
	if (not self:IsShown()) then
		self:UpdateSide();
		self:Show();
	elseif (changed or ownerMoved) then
		self:UpdateSide();
	end
	if (view.view == "body") then
		self:DrawBody(view);
	else
		self:DrawNameIcon(view);
		if (changed) then
			-- As the client's picker opens: on the name, selected.
			self.NameIconView.NameBox:SetFocus();
			self.NameIconView.NameBox:HighlightText();
		end
	end
end
