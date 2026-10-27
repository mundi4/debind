local _, DebindUI = ...;

local min, max = math.min, math.max;
local State = DebindUI.State;
local NONE = State.NONE;
local ItemList = DebindUI.ItemList;

-- The operations on a selection and the rules they keep. Which press reaches which operation is the
-- panel's. A selection is a State child; lists sharing it (the overview's two columns) pick across
-- each other, and a group anchor names the list its heading is in. The rows and items handed in are
-- ones Overview.Press has found standing in the list's build; nothing here checks again.
local Selection = {};
DebindUI.Selection = Selection;

-- current is the item being talked about: CTRL can take it out of the set and it stays. The anchor
-- is where SHIFT measures from, an item or a list's group, and only a press without SHIFT moves it.
-- The anchor is held as plain fields so that a press that moves nothing commits nothing.
function Selection.Declaration()
	return State.Fixed({
		set = State.Set(),
		current = NONE,
		anchorItem = NONE,
		anchorList = NONE,
		anchorGroup = NONE,
	});
end

local function AnchorOnItem(sel, item)
	sel.anchorItem = item;
	sel.anchorList = nil;
	sel.anchorGroup = nil;
end

local function AnchorOnGroup(sel, listName, group)
	sel.anchorItem = nil;
	sel.anchorList = listName;
	sel.anchorGroup = group;
end

-- Exactly these items are picked, the first of them current and the anchor.
function Selection.PickItems(sel, items)
	sel.set:Clear();
	for _, item in ipairs(items) do
		sel.set:Add(item);
	end
	sel.current = items[1];
	AnchorOnItem(sel, items[1]);
end

-- One item picked, or none for nil.
function Selection.Fold(sel, item)
	Selection.PickItems(sel, item ~= nil and { item } or {});
end

-- The anchor moves to the item even when it goes out, so that SHIFT measures from where the hand
-- last was rather than from a picked row.
function Selection.Toggle(sel, item)
	if (sel.set:Has(item)) then
		sel.set:Remove(item);
	else
		sel.set:Add(item);
	end
	sel.current = item;
	AnchorOnItem(sel, item);
end

local function AnchorSpan(sel, built, listName)
	local elementData;
	if (sel.anchorGroup ~= nil) then
		elementData = sel.anchorList == listName and built.headerData[sel.anchorGroup];
	elseif (sel.anchorItem ~= nil) then
		elementData = built.itemData[sel.anchorItem];
	end
	if (not elementData) then
		return nil;
	end
	return ItemList.Span(built, elementData);
end

-- picked is Selection.Held's. A group's items all stand as rows, so for them it answers as the set does,
-- and the group operations ask it rather than the set so that what is picked has one answer.
local function HoldsAll(picked, items)
	for _, item in ipairs(items) do
		if (not picked.has[item]) then
			return false;
		end
	end
	return true;
end

-- The group operations take the group's items (ItemList.GroupItems) rather than the heading, so that a
-- caller asking IsGroup and then picking reads the group once.
function Selection.PickGroup(sel, listName, group, items)
	sel.set:Clear();
	for _, item in ipairs(items) do
		sel.set:Add(item);
	end
	sel.current = items[1];
	AnchorOnGroup(sel, listName, group);
end

function Selection.ToggleGroup(sel, picked, listName, group, items)
	local all = HoldsAll(picked, items);
	for _, item in ipairs(items) do
		if (all) then
			sel.set:Remove(item);
		else
			sel.set:Add(item);
		end
	end
	sel.current = items[1];
	AnchorOnGroup(sel, listName, group);
end

-- A pick no list holds does not keep a group from being the whole of what is picked.
function Selection.IsGroup(picked, items)
	return picked.count == #items and HoldsAll(picked, items);
end

-- From the anchor to what was pressed, over the rows as they stand; a heading stands for its whole
-- group at either end. The anchor does not move, so the next SHIFT measures from the same place and can
-- shrink the range. additive keeps what was picked. With no anchor standing as a row in this list, a
-- heading picks its group and an item is folded onto.
function Selection.Range(sel, built, listName, elementData, additive)
	local targetFirst, targetLast = ItemList.Span(built, elementData);
	local anchorFirst, anchorLast = AnchorSpan(sel, built, listName);
	if (not anchorFirst) then
		if (elementData.kind == "header") then
			Selection.PickGroup(sel, listName, elementData.group, ItemList.GroupItems(built, elementData));
		else
			Selection.Fold(sel, elementData.item);
		end
		return;
	end
	if (not additive) then
		sel.set:Clear();
	end
	for index = min(anchorFirst, targetFirst), max(anchorLast, targetLast) do
		local found = built.elements[index];
		if (found.kind == "item") then
			sel.set:Add(found.item);
		end
	end
end

-- The picks some list holds, as { has = { [item] = true }, count }: what a row draws picked and what a
-- bulk action may touch, since the reader is looking at nothing else. The set itself keeps a pick a
-- search, a filter or another layer hides, so that it comes back picked once a list holds it again,
-- unless a press that replaces the selection clears it in between, as a file explorer's plain click
-- does: Fold, PickGroup, and a SHIFT range without CTRL. CTRL keeps it, but for CTRL+SHIFT with no
-- anchor standing in the list pressed, which Range turns into a Fold or a PickGroup.
function Selection.Held(sel, lists)
	local has, count = {}, 0;
	for item in sel.set:Enumerate() do
		for _, built in ipairs(lists) do
			if (ItemList.Contains(built, item)) then
				has[item] = true;
				count = count + 1;
				break;
			end
		end
	end
	return { has = has, count = count };
end

-- What is gone from the data (exists, groupExists) leaves the set, current and the anchor: a search, a
-- filter or a tab that hides it leaves it where it is, and SHIFT measures from it again once it stands
-- as a row. What changes what exists answers is the profile moving, a write or the kit swapping the
-- profile, and both send ProfileChanged, whose handler runs this. So this holds only as long as every
-- such move reaches the store as that command.
function Selection.ForgetGone(sel, exists, groupExists)
	-- Collected first: the set cannot be written while it is walked.
	local gone = {};
	for item in sel.set:Enumerate() do
		if (not exists(item)) then
			gone[#gone + 1] = item;
		end
	end
	for _, item in ipairs(gone) do
		sel.set:Remove(item);
	end
	if (sel.current ~= nil and not exists(sel.current)) then
		sel.current = nil;
	end
	if (sel.anchorItem ~= nil and not exists(sel.anchorItem)) then
		sel.anchorItem = nil;
	end
	if (sel.anchorGroup ~= nil and not groupExists(sel.anchorList, sel.anchorGroup)) then
		sel.anchorList = nil;
		sel.anchorGroup = nil;
	end
end
