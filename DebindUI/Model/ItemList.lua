local _, DebindUI = ...;

-- One list's items and groups, built whole as one value (a derive function's, Derive.lua). It answers two
-- questions that a folded group would part: what the list holds (Contains, GroupItems: what a bulk
-- action, the picks held in a list and a group pick act on) and which rows stand where (elements, Span:
-- what SHIFT measures). Only a group built with `folded` holds items that stand as no row: the catalog's
-- collapsed group (Model/Catalog.lua). The overview's lists fold none, so every item they hold stands as a row.
--
-- An elementData is { kind, item } or { kind, group } and nothing else, and it is never edited: a
-- build hands back the previous build's table for an item or heading that stays, which is what lets
-- ScrollBox keep that row's frame (ScrollBoxListView ValidateDataRange recycles a frame only for the
-- same table, and only while the frames keep one DataProvider and edit it rather than set a new one).
-- Where it stands lives in the built value, not on the elementData: the build still applied (the
-- binder's `built`, which its sort reads) holds the same tables, and building the next one must not
-- move its rows. Nothing in a built value is a table its source still holds.
local ItemList = {};
DebindUI.ItemList = ItemList;

-- Called only from ItemList.Build and ItemList.Items, so level 3 is whoever called those.
local function Build(previous, groups)
	local oldItems = previous and previous.itemData or {};
	local oldHeaders = previous and previous.headerData or {};
	local built = {
		-- What the list holds, kept apart from the rows (itemData, elements): a folded group's items are
		-- held with no row standing for them.
		held = {},
		groupItems = {},
		groupInfo = {},
		elements = {},
		indexOf = {},
		itemData = {},
		headerData = {},
		groupFirst = {},
		groupLast = {},
	};
	local elements, indexOf = built.elements, built.indexOf;
	local listedGroups = {};
	for _, group in ipairs(groups) do
		local id = group.id;
		if (id ~= nil) then
			if (listedGroups[id]) then
				error("ItemList: a group is listed twice", 3);
			end
			listedGroups[id] = true;
		end
		-- A group holding nothing is not in the list, heading and all: a search that empties a group
		-- takes its heading too.
		if (id ~= nil and #group.items > 0) then
			local header = oldHeaders[id] or { kind = "header", group = id };
			built.headerData[id] = header;
			built.groupItems[id] = {};
			local info = {};
			for name, value in pairs(group.info or {}) do
				info[name] = value;
			end
			built.groupInfo[id] = info;
			elements[#elements + 1] = header;
			indexOf[header] = #elements;
			-- A folded group is its heading's row and nothing under it.
			if (group.folded) then
				built.groupFirst[id] = #elements;
				built.groupLast[id] = #elements;
			end
		end
		for _, item in ipairs(group.items) do
			if (built.held[item]) then
				error("ItemList: an item is listed twice", 3);
			end
			built.held[item] = true;
			if (id ~= nil) then
				local members = built.groupItems[id];
				members[#members + 1] = item;
			end
			if (not (id ~= nil and group.folded)) then
				local elementData = oldItems[item] or { kind = "item", item = item };
				built.itemData[item] = elementData;
				elements[#elements + 1] = elementData;
				indexOf[elementData] = #elements;
				if (id ~= nil) then
					built.groupFirst[id] = built.groupFirst[id] or #elements;
					built.groupLast[id] = #elements;
				end
			end
		end
	end
	return built;
end

-- groups: { { id = ..., items = { ... }, info = { ... } }, ... } in drawing order; a group without id
-- draws no heading. info is what its heading says about the group, the source's to know at the build
-- and copied here, since the elementData names only the group. `folded` keeps the heading and takes the
-- rows away. Not tail calls: a tail call takes this
-- frame off the stack, and level 3 would miss the caller.
function ItemList.Build(previous, groups)
	local built = Build(previous, groups);
	return built;
end

function ItemList.Items(previous, items)
	local built = Build(previous, { { items = items } });
	return built;
end

function ItemList.Contains(built, item)
	return built.held[item] == true;
end

-- The items a heading of this build holds, in order, as a table of the caller's own. The heading is
-- one Overview.Press has already found standing in this build.
function ItemList.GroupItems(built, header)
	local items = {};
	for i, item in ipairs(built.groupItems[header.group]) do
		items[i] = item;
	end
	return items;
end

-- Whether this elementData stands as a row of this build: what a frame showing it was handed.
function ItemList.Stands(built, elementData)
	return built.indexOf[elementData] ~= nil;
end

-- Where an element's rows stand, first and last: a heading stands for every row under it. nil for an
-- element that stands as no row of this build.
function ItemList.Span(built, elementData)
	if (elementData.kind == "header") then
		if (built.headerData[elementData.group] ~= elementData) then
			return nil;
		end
		return built.groupFirst[elementData.group], built.groupLast[elementData.group];
	end
	local index = built.indexOf[elementData];
	return index, index;
end
