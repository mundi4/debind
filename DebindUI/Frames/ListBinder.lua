local _, DebindUI = ...;

-- Keeps a ScrollBox's rows in step with a built list (ItemList). The box keeps one DataProvider for
-- its life, edited and never replaced: ScrollBox hands a frame back only to an elementData that never
-- left the provider, and only while the provider is the one it was given (ItemList.lua's header).
--
-- The provider sorts by the build's own order, spacers included (Drawn). Every size change lays the
-- box out on the spot unless a sort is about to follow (ScrollBoxListViewMixin:OnDataProviderSizeChanged),
-- so new rows go in with one insert that sorts, and a row that moves is sorted into place rather than
-- taken out and put back, which would cost its frame.
local ListBinder = {};
DebindUI.ListBinder = ListBinder;

local Binder = {};
local BinderMeta = { __index = Binder };

local DEBUG = DebindUI.Core.Constants.DEBUG;

-- The box's view and element initializer are set before this, and the initializer hands each frame
-- to InitRow. What the binder is given beyond the box is `options`, a name that is none of OPTIONS is an
-- error, so a misspelled one is not a silent nil.
--
-- onPress(kind, key, modifiers) is what a row's press reaches, with the row's key: its
-- action, or its group id for a heading, and the modifiers { ctrl, shift, button } (ListBinder.Press).
-- The model finds the row by that key in the list as it is built when the press runs, which may not be
-- the build drawn. A list of action rows (DebindUIActionRowMixin) or key headings
-- (DebindUIKeyHeaderMixin) has to pass onPress: their OnClick calls it with no check, so that one left
-- out is an error at the first click. A list of rows with no OnClick passes nil. onLoaded() is what a
-- row calls when something it asked the client to load has arrived, and a list of action rows has to
-- pass it too, for the same reason: one left out is an error where the load arrives.
--
-- onMenu(owner, request, list) is what opens the menu a right click asked for (Overview.PressForMenu):
-- the pressed row's frame, the request, and the list as applied. A list whose rows take presses passes
-- it; a request that reaches a binder without one is an error. The request stays in the model after it
-- is handled (Overview's declaration), so the binder remembers the one it last handled: the same table
-- seen on a later draw is no new right click.
--
-- onKey(action, key) is what a row of the bind mode hands a key to (key nil: none). A list of rows that read
-- keys (DebindUILayerRowMixin) has to pass it: the row calls it with no check.
--
-- onDrop() is what a row hands a drop to: it sends what the cursor holds (DebindUILayerRowMixin) and answers
-- whether the cursor held something the window takes, which is not whether the model accepts it; when it did the
-- click is not a pick. A list of rows that take a drop has to pass it: the row calls it with no check.
--
-- spaceGroups puts a spacer ({ kind = "spacer" }) in the box ahead of every heading but the first, for
-- the view to give its own extent: the view spaces every element alike. Not a heading taller by the
-- gap below the first: a frame the box keeps for the same elementData is never resized, so a heading
-- that moves to the top or away from it would keep the height it was acquired with. Not in the build
-- either, where SHIFT's spans read the elements' indices. A spacer is the same table for its group's
-- heading while that heading stands below another, so the box keeps its frame too.
--
-- columns (more than one) lays the rows out in a grid instead, and pads it with spacers: a heading stands
-- in the first cell of a line and the cells after it are spacers, so that the heading's bar can reach
-- across the line (ScrollBoxListGridView puts the elements in cells in order, one size for every cell).
-- It replaces spaceGroups: the heading's own cell is the gap.
local OPTIONS = { onPress = true, onLoaded = true, onMenu = true, onKey = true, onDrop = true, spaceGroups = true, columns = true };

function ListBinder.New(scrollBox, options)
	options = options or {};
	for name in pairs(options) do
		if (not OPTIONS[name]) then
			error("DebindUI: ListBinder.New has no option " .. tostring(name), 2);
		end
	end
	local onPress, columns = options.onPress, options.columns;
	local binder = setmetatable({
		scrollBox = scrollBox,
		provider = CreateDataProvider(),
		onLoaded = options.onLoaded,
		onMenu = options.onMenu,
		onKey = options.onKey,
		onDrop = options.onDrop,
		handledRequest = nil,
		handledReveal = nil,
		spacers = options.spaceGroups and not columns and {} or nil,
		columns = columns,
		padding = columns and {} or nil,
	}, BinderMeta);
	if (onPress) then
		-- A row hands on the elementData it was initialized with. One this binder's build does not hold
		-- is a frame out of step with what was applied; past here only the key is left, and the model
		-- would take it for a row gone in the meantime. Checked in DEBUG only: a shipped press is then
		-- taken as any press is (Overview.Press), on what its key names in the list as built now. For a
		-- row that is the action the frame shows; for a heading it is the group of that id, whose
		-- items may have moved since the frame was drawn, as they may for any press behind a write.
		binder.onPress = function(elementData, modifiers)
			if (DEBUG and not DebindUI.ItemList.Stands(binder.built, elementData)) then
				error("DebindUI: a row pressed that the list was not given", 2);
			end
			onPress(elementData.kind, elementData.kind == "header" and elementData.group or elementData.item, modifiers);
		end;
	end
	binder.provider:SetSortComparator(function(a, b)
		local indexOf = binder.indexOf;
		return indexOf[a] < indexOf[b];
	end, true);
	scrollBox:SetDataProvider(binder.provider);
	return binder;
end

-- A row's or a heading's OnClick: the press its binder was bound with (InitRow), with what is held
-- now and the button the click came by. `action` is set when the click was on a button inside the row and
-- not on the row (the X of a row), so that the press names what the button is for.
function ListBinder.Press(frame, button, action)
	frame.onPress(frame:GetElementData(), { ctrl = IsControlKeyDown(), shift = IsShiftKeyDown(), button = button, action = action });
end

-- The spacers a grid puts in `count` cells at one place (`name`, the group and which side of its heading).
-- A spacer is the same table for the same place while it stands, so that the box keeps its frame.
local function Pad(self, kept, elements, indexOf, name, count)
	local list = self.padding[name] or {};
	for i = 1, count do
		list[i] = list[i] or { kind = "spacer" };
		elements[#elements + 1] = list[i];
		indexOf[list[i]] = #elements;
	end
	for i = count + 1, #list do
		list[i] = nil;
	end
	kept[name] = list;
end

-- A grid: a heading begins a line, whatever the group before it left over, and the line is the heading's.
local function DrawnInColumns(self, built)
	local elements, indexOf, kept = {}, {}, {};
	local columns = self.columns;
	for _, elementData in ipairs(built.elements) do
		if (elementData.kind == "header") then
			Pad(self, kept, elements, indexOf, elementData.group .. "/before", (columns - #elements % columns) % columns);
			elements[#elements + 1] = elementData;
			indexOf[elementData] = #elements;
			Pad(self, kept, elements, indexOf, elementData.group .. "/after", columns - 1);
		else
			elements[#elements + 1] = elementData;
			indexOf[elementData] = #elements;
		end
	end
	self.padding = kept;
	return elements, indexOf;
end

-- What the box holds for a build, in order, and where each stands: the build's elements, with the
-- spacers when the binder spaces groups. A spacer no heading stands behind any more is let go.
local function Drawn(self, built)
	if (self.columns) then
		return DrawnInColumns(self, built);
	end
	if (not self.spacers) then
		return built.elements, built.indexOf;
	end
	local elements, indexOf, spacers = {}, {}, {};
	for _, elementData in ipairs(built.elements) do
		if (elementData.kind == "header" and #elements > 0) then
			local spacer = self.spacers[elementData.group] or { kind = "spacer" };
			spacers[elementData.group] = spacer;
			elements[#elements + 1] = spacer;
			indexOf[spacer] = #elements;
		end
		elements[#elements + 1] = elementData;
		indexOf[elementData] = #elements;
	end
	self.spacers = spacers;
	return elements, indexOf;
end

local function Sync(provider, elements, indexOf)
	local changed = false;
	local index = provider:GetSize();
	while (index >= 1) do
		if (indexOf[provider:Find(index)]) then
			index = index - 1;
		else
			local last = index;
			repeat
				index = index - 1;
			until (index < 1 or indexOf[provider:Find(index)]);
			provider:RemoveIndexRange(index + 1, last);
			changed = true;
		end
	end
	local stayed = {};
	for _, elementData in provider:Enumerate() do
		stayed[elementData] = true;
	end
	local new = {};
	for _, elementData in ipairs(elements) do
		if (not stayed[elementData]) then
			new[#new + 1] = elementData;
		end
	end
	if (#new > 0) then
		provider:InsertTable(new);
		return true;
	end
	for i, elementData in provider:Enumerate() do
		if (indexOf[elementData] ~= i) then
			provider:Sort();
			return true;
		end
	end
	return changed;
end

-- The menu a request asks for, opened on the frame the pressed row stands in. A row the build no longer
-- holds, or one scrolled out of the box since the press, has no frame to open on, and the request is
-- let go: the reader pointed at a row that is not there.
local function OpenMenu(self, list, request)
	if (not self.onMenu) then
		error("DebindUI: a menu asked for in a list that opens none", 3);
	end
	local built = list.built;
	local elementData = (request.kind == "header" and built.headerData or built.itemData)[request.key];
	local frame = elementData and self.scrollBox:FindFrame(elementData);
	if (frame) then
		self.onMenu(frame, request, list);
	end
end

-- list is { built = ItemList's value, Row = function(elementData) -> the row's view, menuRequest = the
-- request for this list's menu or nil, reveal = the request to show a row or nil, Picks = function() ->
-- the copies the menu acts on }.
--
-- A reveal request scrolls the box to its row as near as it goes, once: like menuRequest it stays in
-- the model after it is handled, so the binder remembers the last one. It is asked after the build is
-- synced, since ScrollBox finds the row in its provider. A row the build does not hold (search, a
-- filter) scrolls nowhere and is not asked again, on purpose: a request kept until the row shows up
-- would scroll the list when the reader clears the search, long after the copy that asked.
--
-- Every row on screen is handed its row again whether or not the build moved: a row view reads more
-- than the build (the selection, names the core answers), and the row writes only what differs. A
-- spacer is no row and is handed nothing.
function Binder:Apply(list)
	self.Row = list.Row;
	local before = {};
	self.scrollBox:ForEachFrame(function(frame, elementData)
		before[frame] = elementData;
	end);
	-- **The box lays out only once the provider holds the whole build.** It lays out on every change of its
	-- provider (ScrollBoxListMixin:OnViewDataChanged), and Sync takes the rows that go out in a change for each
	-- run of them between rows that stay. A layout between two would initialize a frame for a row of the build
	-- that went, with the Row of this one, which cannot answer for it: a box scrolled down that the list shrinks
	-- under keeps its scroll offset, and brings earlier rows on screen (ScrollBoxBaseMixin:FullUpdateInternal).
	if (list.built ~= self.built) then
		self.built = list.built;
		local elements, indexOf = Drawn(self, list.built);
		self.indexOf = indexOf;
		local scrollBox = self.scrollBox;
		local locked = scrollBox:IsUpdateLocked();
		scrollBox:SetUpdateLocked(true);
		local changed = Sync(self.provider, elements, indexOf);
		scrollBox:SetUpdateLocked(locked);
		if (changed) then
			scrollBox:FullUpdate(ScrollBoxConstants.UpdateImmediately);
		end
	end
	-- A list the reader narrowed or ordered another way is read from the top. Before the reveal below, which
	-- is a request for a row and wins.
	if (list.scrollKey ~= self.scrollKey) then
		self.scrollKey = list.scrollKey;
		self.scrollBox:ScrollToBegin();
	end
	-- A frame ScrollBox kept for the same elementData was not initialized again. The rest were
	-- initialized while Sync laid the box out.
	self.scrollBox:ForEachFrame(function(frame, elementData)
		if (before[frame] == elementData and elementData.kind ~= "spacer") then
			frame:Apply(self.Row(elementData));
		end
	end);
	local reveal = list.reveal;
	if (reveal ~= nil and reveal ~= self.handledReveal) then
		self.handledReveal = reveal;
		local elementData = list.built.itemData[reveal.key];
		if (elementData) then
			self.scrollBox:ScrollToElementData(elementData, ScrollBoxConstants.AlignNearest);
		end
	end
	local request = list.menuRequest;
	if (request ~= nil and request ~= self.handledRequest) then
		-- Set ahead of the open: a raise there is the menu's defect, and a request still unhandled would
		-- raise it again on every draw after.
		self.handledRequest = request;
		OpenMenu(self, list, request);
	end
end

-- The row the cursor is on, looked up when asked: rows come out of a pool, so a kept pointer names somebody
-- else's row after one scroll. For an input that arrives on no row (the gamepad's), which has to find where
-- the cursor is.
function Binder:CursorFrame()
	local found;
	self.scrollBox:ForEachFrame(function(frame)
		if (not found and frame.HasCursor and frame:HasCursor()) then
			found = frame;
		end
	end);
	return found;
end

function Binder:InitRow(frame, elementData)
	frame.onPress = self.onPress;
	frame.onLoaded = self.onLoaded;
	frame.onKey = self.onKey;
	frame.onDrop = self.onDrop;
	frame:Apply(self.Row(elementData));
end

-- The gap between two groups of a linear list is a spacer element with this extent, between the view's
-- spacing on its two sides: 3 + 1 + 3 = 7, v1's gap.
local GROUP_SPACER_EXTENT = 1;

-- A list of groups, each a heading and its rows: the view and the binder together, so that every such list
-- is laid out one way. `content` holds the ScrollBox and ScrollBar; `templates` names the frames of
-- `header`, `item` and, for a grid, `spacer` (a cell of the grid's size). A list whose rows are of more than
-- one kind gives `itemOf(item)`, which answers the template of a row, or nil for `item`'s; in a grid they
-- share the cell size. `indent` sets the rows (not the headings or the spacers) in by that many pixels, in a
-- single column. One column is a linear list with a
-- spacer between groups. More are a grid in which a heading stands at the start of a line, the cells
-- of a row v1's size (240 x 38), spaced 4 across and 2 down. `options` are New's less spaceGroups, which
-- it sets by the columns.
function ListBinder.NewGrouped(content, templates, options)
	options = options or {};
	if (options.spaceGroups) then
		error("DebindUI: ListBinder.NewGrouped sets spaceGroups itself", 2);
	end
	local columns = options.columns or 1;
	local view;
	if (columns > 1) then
		view = CreateScrollBoxListGridView(columns, 0, 2, 2, 2, 4, 2);
	else
		view = CreateScrollBoxListLinearView(2, 2, 2, 2, 3);
	end
	local binder;
	-- One initializer: the view asks the factory for every element each time it lays the box out.
	local function InitRow(row, elementData)
		binder:InitRow(row, elementData);
	end
	view:SetElementFactory(function(factory, elementData)
		if (elementData.kind == "spacer") then
			factory(templates.spacer or "Frame");
		else
			local template = templates.item;
			if (elementData.kind == "header") then
				template = templates.header;
			elseif (templates.itemOf) then
				template = templates.itemOf(elementData.item) or template;
			end
			factory(template, InitRow);
		end
	end);
	if (columns == 1) then
		-- A spacer is a plain frame, which no template gives an extent.
		view:SetElementExtentCalculator(function(_, elementData)
			if (elementData.kind == "spacer") then
				return GROUP_SPACER_EXTENT;
			end
			return view:GetTemplateExtentFromElementData(elementData);
		end);
		if (templates.indent) then
			view:SetElementIndentCalculator(function(elementData)
				return elementData.kind == "item" and templates.indent or 0;
			end);
		end
	end
	ScrollUtil.InitScrollBoxListWithScrollBar(content.ScrollBox, content.ScrollBar, view);
	local given = {};
	for name, value in pairs(options) do
		given[name] = value;
	end
	given.spaceGroups = columns == 1;
	given.columns = columns > 1 and columns or nil;
	binder = ListBinder.New(content.ScrollBox, given);
	return binder;
end
