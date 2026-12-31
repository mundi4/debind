local _, DebindUI = ...;

DebindUIListColumnMixin = {};

function DebindUIListColumnMixin:SetHeader(height)
	self.HeaderArea:SetHeight(height);
	self.HeaderArea:Show();
	self.ContentArea:SetPoint("TOPLEFT", self.HeaderArea, "BOTTOMLEFT", 0, 0);
end

-- The (i) that leads to one help page (DebindUIHelpLinkTemplate). Which page, and what a press does to reach
-- it, are the owner's (SetPage): the button reaches no store of its own, since a pooled row has none.
DebindUIHelpLinkMixin = {};

function DebindUIHelpLinkMixin:OnLoad()
	local size = self.iconSize;
	self:SetSize(size, size);
	self.HelpI:SetSize(size, size);
	self:GetHighlightTexture():SetSize(size, size);
end

function DebindUIHelpLinkMixin:SetPage(page, press)
	self.page = page;
	self.press = press;
end

function DebindUIHelpLinkMixin:OnClick()
	DebindUI.HideTooltipOf(self);
	self.press(self.page);
end

-- The page's title and what the press does. The title is read when the tooltip is drawn: an (i) is made when the
-- XML loads, before anything names its page.
function DebindUIHelpLinkMixin:OnEnter()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, DebindUI.Help.TitleOf(self.page));
	GameTooltip_AddColoredLine(GameTooltip, DebindUI.Core.L["HELP_TIP_OPEN"], GREEN_FONT_COLOR);
	GameTooltip:Show();
end

function DebindUIHelpLinkMixin:OnLeave()
	DebindUI.HideTooltipOf(self);
end

-- What a row that leads into a help page says (a menu's, the settings screen's): the map's (i), and the title in
-- the green every link in a page body carries (tools/build-help.js). The icon is a glyph of the row's text,
-- which takes no highlight; the row's own highlight is what answers the mouse.
function DebindUI.HelpLinkText(title)
	return CreateSimpleTextureMarkup([[Interface\common\help-i]], 28, 28) .. GREEN_FONT_COLOR:WrapTextInColorCode(title);
end

-- A window a drag moves for the session. A named frame that has been moved is user-placed, and the client then
-- writes its corner to layout-cache.txt and puts it back there at the next login, per character; taking the flag
-- off leaves the window where it was dropped and opens it where the XML says next time. The frame is movable and
-- registered for the drag in its XML.
DebindUIMovedForSessionMixin = {};

function DebindUIMovedForSessionMixin:OnDragStart()
	self:StartMoving();
end

function DebindUIMovedForSessionMixin:OnDragStop()
	self:StopMovingOrSizing();
	self:SetUserPlaced(false);
end

-- A window whose place we save. The place is its top left corner over UIParent's bottom left one.
--
-- The corner lands on a whole device pixel (PixelUtil). Half a unit on the window moves every edge inside it
-- by the same half, and a texture drawn at its atlas size, a list heading's end cap, then resamples and
-- reads as a seam against the stretched middle beside it. Neither a centred window (half of a width
-- difference) nor a dragged one (whatever GetLeft gave) is on one by itself.
function DebindUI.AnchorTopLeft(frame, x, y)
	frame:ClearAllPoints();
	PixelUtil.SetPoint(frame, "TOPLEFT", UIParent, "BOTTOMLEFT", x, y);
end

-- Ends a drag of such a window, anchors it by the corner and answers the place to save.
function DebindUI.StopMovingToSave(frame)
	frame:StopMovingOrSizing();
	-- The client would otherwise keep a position of its own for the frame by name, beside the one saved.
	frame:SetUserPlaced(false);
	-- StartMoving chooses the anchor: a window dropped near the middle of the screen comes back anchored by
	-- its centre, which is not the corner saved.
	local x, y = frame:GetLeft(), frame:GetTop();
	DebindUI.AnchorTopLeft(frame, x, y);
	return { x = x, y = y };
end

-- x and y of a saved place, or nothing for a value of another shape.
function DebindUI.SavedPlace(pos)
	if (type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number") then
		return pos.x, pos.y;
	end
end

-- Takes the tooltip down if this frame put it up: one that another owner took while the cursor sat here is theirs.
function DebindUI.HideTooltipOf(frame)
	if (GameTooltip:IsOwned(frame)) then
		GameTooltip:Hide();
	end
end

-- A list's heading (DebindUIListHeaderTemplate) toned down to sit among its rows, its title in `titleColor`. The quest
-- log's bar in its own colour outshouts every row of the column, so it is greyed and dimmed. SetHeaderText colours the
-- title once, by whether the cursor is on the heading at that moment; one colour for both keeps that moment out of it,
-- and the bar's own highlight already answers the mouse.
function DebindUI.DimListHeader(header, titleColor)
	header:SetTitleColor(false, titleColor);
	header:SetTitleColor(true, titleColor);
	header:GetNormalTexture():SetDesaturated(true);
	header:GetNormalTexture():SetAlpha(0.5);
	header:GetHighlightTexture():SetDesaturated(true);
end

-- What a column says when it holds no row (Overview.LayerListView, Switches.ListView), over its scroll box.
function DebindUI.ShowEmptyText(column, text)
	local empty = column.ContentArea.ScrollBox.EmptyText;
	empty:SetShown(text ~= nil);
	if (text ~= nil and empty.text ~= text) then
		empty.text = text;
		empty:SetText(text);
	end
end

-- A row showing one action, in either column. Compared with what this frame was last given, so a
-- row applied again with the same values writes nothing. An icon behind "A:" is an atlas
-- (NameAndIconForAction), which SetTexture draws as nothing.
DebindUIActionRowMixin = {};

local SEARCH_MISS_ALPHA = 0.5;

-- What an action shows that the client answers only once a load has finished, as the kind of load and
-- the id it is asked by: an item's name (its icon answers before), and a held rank's subtext, which is
-- "" until then. Nil where there is none, where the cache holds it already, and where the existence
-- check refuses the id, since both loaders raise there (Item.lua's ValidateForContinueOnItemLoad,
-- Spell.lua's IsSpellEmpty). For a spell that is one the game does not have. DoesItemExistByID refuses
-- only an id below 1, so an item the game does not have is asked for, its load fails, and the row
-- waits on it as on any failed load. A name has no id to ask by.
local function LateValue(action)
	local Constants = DebindUI.Core.Constants;
	if (action == nil) then
		return nil;
	end
	if (action.type == Constants.ITEM) then
		local id = action.value;
		if (type(id) == "number" and C_Item.DoesItemExistByID(id) and not C_Item.IsItemDataCachedByID(id)) then
			return "item", id;
		end
	elseif (action.type == Constants.SPELL) then
		local id = DebindUI.Core.PinnedSpellOf(action);
		if (type(id) == "number" and C_Spell.DoesSpellExist(id) and not C_Spell.IsSpellDataCached(id)) then
			return "spell", id;
		end
	end
	return nil;
end

local function AskToLoad(kind, id, callback)
	if (kind == "item") then
		return Item:CreateFromItemID(id):ContinueWithCancelOnItemLoad(callback);
	end
	return Spell:CreateFromSpellID(id):ContinueWithCancelOnSpellLoad(callback);
end

-- Asked once for an id while the row waits on it, keyed by the id and not by the action table, which a
-- profile write edits in place. The wait ends when the load arrives, so an id the cache lets go of
-- later is asked for again. A load that fails never calls back (AsyncCallbackSystem.lua clears its
-- callbacks), so the row keeps waiting on that id and does not ask again. The arrival goes through the
-- model like any other fact (onLoaded, ListBinder.lua).
local function Load(self, action)
	local kind, id = LateValue(action);
	if (kind == self.waitingKind and id == self.waitingID) then
		return;
	end
	if (self.cancelWait) then
		self.cancelWait();
	end
	self.waitingKind, self.waitingID, self.cancelWait = nil, nil, nil;
	if (kind == nil) then
		return;
	end
	local cancel = AskToLoad(kind, id, function()
		self.waitingKind, self.waitingID, self.cancelWait = nil, nil, nil;
		self.onLoaded();
	end);
	self.waitingKind, self.waitingID, self.cancelWait = kind, id, cancel;
end

-- tooltipAnchor is the list's, from its template's KeyValues.
function DebindUIActionRowMixin:ShowTooltip()
	local row = self.row;
	DebindUI.ActionTooltip.Show(self, self.tooltipAnchor, row.action, {
		offSpec = row.offSpec,
		spec = row.spec,
		pending = row.pending and { key = row.shownKey, was = row.wasKey } or nil,
		instructionKeys = row.instructionKeys,
		layerLabel = row.layerID and DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(row.layerID)),
	});
end

function DebindUIActionRowMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIActionRowMixin:OnLeave()
	DebindUI.ActionTooltip.HideIfOwned(self);
end

-- The new dot of an arrival, written only when it moves. Called by the rows that have a NewDot (the layer
-- list's and the key list's), not from Apply: the Storage detail row mixes this mixin in and has none.
function DebindUIActionRowMixin:ApplyNewDot(row)
	if (row.arrival ~= self.arrival) then
		self.arrival = row.arrival;
		self.NewDot:SetShown(row.arrival);
	end
end

-- Is the cursor on this row, asked of the client. A row with marks stands over this with one that counts
-- them (DebindUILayerRowMixin).
function DebindUIActionRowMixin:HasCursor()
	return self:IsMouseMotionFocus();
end

-- onPress is handed over by the binder (ListBinder.lua's InitRow).
function DebindUIActionRowMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

-- The tooltip is written again for every row applied while it is under the cursor, not only when the
-- row view moved: the lines read more than the view (the core's issues, the last rebuild), and every
-- commit hands the rows on screen their rows again (Binder:Apply).
function DebindUIActionRowMixin:Apply(row)
	self.row = row;
	Load(self, row.action);
	local name = row.name;
	if (row.arrival) then
		name = DebindUI.ActionText.IMPORTED_FONT_COLOR:WrapTextInColorCode(name);
	elseif (row.inactive) then
		name = INACTIVE_COLOR:WrapTextInColorCode(name);
	end
	if (name ~= self.name) then
		self.name = name;
		self.Name:SetText(name);
	end
	local icon = row.icon;
	if (icon ~= self.icon) then
		self.icon = icon;
		if (type(icon) == "string" and icon:sub(1, 2) == "A:") then
			self.Icon:SetAtlas(icon:sub(3));
		else
			self.Icon:SetTexture(icon);
		end
	end
	if (row.picked ~= self.picked) then
		self.picked = row.picked;
		self.SelectedHighlight:SetShown(row.picked);
	end
	-- A row the search does not find, in a key group it does.
	local alpha = row.searchMiss and SEARCH_MISS_ALPHA or 1;
	if (alpha ~= (self.alpha or 1)) then
		self.alpha = alpha;
		self:SetAlpha(alpha);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- One mark of a row's marks (Templates.xml's RowMarks), which says one thing and is told apart from
-- the others by its picture and not its colour: an inactive row desaturates all of them.
DebindUIRowMarkMixin = {};

local MARK_SIZE = 15;

-- The meaning of each picture is decided here only, so one meaning is not drawn two ways in two lists.
-- Hover Cast is the plain pointer (owner, 2026-10-11).
local ISSUE_ART = { atlas = "icons_16x16_important" };
local MARK_ART = {
	hover = { file = "Interface\\Cursor\\Point", offsetY = -1, scale = 1.1 },
	conditional = { atlas = "questlog-questtypeicon-quest" },
	issue = ISSUE_ART,
	groupIssue = ISSUE_ART,
};

local MARK_LINES = {
	hover = function(action) return DebindUI.ActionTooltip.HoverCastLines(action); end,
	conditional = function() return DebindUI.ActionTooltip.ConditionalLines(); end,
	issue = function(action) return DebindUI.ActionTooltip.IssueLines(action); end,
	groupIssue = function() return DebindUI.ActionTooltip.GroupIssueLines(); end,
};

-- `kind` is the template's KeyValue. The art does not change with the row, so it is set once.
function DebindUIRowMarkMixin:OnLoad()
	local art = MARK_ART[self.kind];
	self:SetSize(MARK_SIZE, MARK_SIZE);
	local icon = self.Icon;
	icon:SetSize(MARK_SIZE * (art.scale or 1), MARK_SIZE * (art.scale or 1));
	-- The art sits in its box at a different height for each picture, so centring them does not line
	-- the visible shapes up.
	icon:ClearAllPoints();
	icon:SetPoint("CENTER", 0, art.offsetY or 0);
	if (art.file) then
		icon:SetTexture(art.file);
	else
		icon:SetAtlas(art.atlas);
	end
end

function DebindUIRowMarkMixin:ShowTooltip()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	DebindUI.ActionTooltip.WriteLines(GameTooltip, MARK_LINES[self.kind](self.action));
	GameTooltip:Show();
end

function DebindUIRowMarkMixin:OnEnter()
	if (self.action) then
		self:ShowTooltip();
	end
end

-- What the mark marks: the nearest frame above it that shows a tooltip of its own. Marks sit at different
-- depths (a row's marks in a layout frame, a heading's directly on it). Found by walking up and not set by
-- each template, so no template can leave a mark without its host.
local function HostOf(mark)
	local frame = mark:GetParent();
	while (frame and not frame.ShowTooltip) do
		frame = frame:GetParent();
	end
	return frame;
end

-- The mark's tooltip comes down through ActionTooltip.Hide, because the host's had put the minimum width
-- on the one tooltip frame and the mark took the frame over without taking it off. The host's is shown
-- again when `cursorOnHost`, which each caller answers its own way (OnLeave, Apply).
--
-- Run from a mark's Apply, this is inside the host's Apply after the host has set its row. ShowTooltip reads
-- that row and the template's tooltipAnchor, so the tooltip is written once, from the new row.
local function DropTooltip(host, cursorOnHost)
	DebindUI.ActionTooltip.Hide(GameTooltip);
	if (host and cursorOnHost) then
		host:ShowTooltip();
	end
end

-- The marks pass the mouse's motion on to the row (Templates.xml), which keeps the row's highlight on
-- while the cursor is over a mark and also means the row sees no second enter when the cursor comes
-- back to it. The mark's tooltip stood in for the row's, so the row's is given back (DropTooltip).
--
-- The cursor has moved by now, so the host is asked whether it has it (HasCursor, the client's motion focus,
-- not geometry, which answers true for a row the ScrollBox has clipped away).
function DebindUIRowMarkMixin:OnLeave()
	if (GameTooltip:IsOwned(self)) then
		local host = HostOf(self);
		DropTooltip(host, host ~= nil and host:HasCursor());
	end
end

-- Whether the mark stands is the row view's. The mark of an action that does not run is greyed so that
-- the one row reads as not running: desaturated and tinted, which the owner chose over either alone
-- (2026-10-23). Answers whether it was shown or hidden by this call. `action` is what the tooltip's lines
-- are worked out from, and the mark has no tooltip without one; a key heading's mark is given the heading's view.
function DebindUIRowMarkMixin:Apply(shown, action, inactive)
	shown = shown == true;
	inactive = inactive == true;
	self.action = action;
	-- Read ahead of the hide: hiding the mark does not move the cursor, and nothing says the client re-picks
	-- the motion focus before its next update, so once the mark is hidden neither it nor the host can be
	-- trusted to answer for the cursor that is still there. A mark that owns the tooltip with the focus had
	-- the cursor, and the host contains the mark.
	local hadCursor = GameTooltip:IsOwned(self) and self:IsMouseMotionFocus();
	local moved = shown ~= self.shown;
	if (moved) then
		self.shown = shown;
		self:SetShown(shown);
	end
	if (inactive ~= self.dimmed) then
		self.dimmed = inactive;
		self.Icon:SetDesaturated(inactive);
		if (inactive) then
			self.Icon:SetVertexColor(INACTIVE_COLOR:GetRGBA());
		else
			self.Icon:SetVertexColor(1, 1, 1);
		end
	end
	if (GameTooltip:IsOwned(self)) then
		if (shown) then
			self:ShowTooltip();
		else
			DropTooltip(HostOf(self), hadCursor);
		end
	end
	return moved;
end

DebindUIPortraitMixin = {};

-- PortraitTexture is a file, an ID, or an atlas behind "A:".
function DebindUIPortraitMixin:OnLoad()
	local texture = self.PortraitTexture;
	if (type(texture) == "string" and texture:sub(1, 2) == "A:") then
		self.Portrait:SetAtlas(texture:sub(3));
	else
		self.Portrait:SetTexture(texture);
	end
	self:SetSelectedState(false);
end

function DebindUIPortraitMixin:SetSelectedState(isSelected)
	self.Frame:SetDesaturated(not isSelected);
	self.UnselectedFrame:SetShown(not isSelected);
end

DebindUITopTabMixin = {};

-- The art is brought to the button's own height, one factor over all nine pieces and not one height: the
-- picked tab's art is a taller atlas than the rest (uiframe-activetab-* against uiframe-tab-*), and that
-- difference is how the row says which tab is picked. The unpicked side is the reference. Only the height is
-- set; the sides keep their width and the middle's comes from its anchors. Before the template's own Init,
-- which measures the sides to floor the tab's width. The heights are taken before anything here has moved
-- them: a tab out of the pool is initialized again, and a factor over a piece already scaled compounds.
function DebindUITopTabMixin:Init(tabID, tabText)
	if (not self.artHeights) then
		self.artHeights = {};
		for i, texture in ipairs(self.RotatedTextures) do
			self.artHeights[i] = texture:GetHeight();
		end
		self.artReference = self.Left:GetHeight();
	end
	local factor = self:GetHeight() / self.artReference;
	for i, texture in ipairs(self.RotatedTextures) do
		texture:SetHeight(self.artHeights[i] * factor);
	end
	TabSystemButtonMixin.Init(self, tabID, tabText);
end

-- The window's bottom tabs' width, in place of the tab system's own, which floors every tab at the side art
-- plus 20 and so makes a short label 20 wider here than on the bottom row; both rows draw the same atlases,
-- and the gap is what would say they are two kinds of tab. The template's part names are the ones
-- PanelTemplates_TabResize reads (Text, Left, Right).
function DebindUITopTabMixin:UpdateTabWidth()
	PanelTemplates_TabResize(self, 0);
end
