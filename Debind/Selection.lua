local _, DebindPrivate = ...;

--- **What the overview has picked, and where SHIFT measures from.** The rule and nothing else: no
--- frame is read here and none is drawn. The two lists hand over what they draw as a plain array of
--- their elements, in the order they draw them, and `DebindUI.lua` does the rest (closing the
--- windows standing on an action, redrawing, scrolling to a row).
---
--- It stands outside the window so that the headless specs can load it (`tests/selection_spec.lua`).
--- Every function that changes the set says so in what it returns; the caller is what commits.
local DebindUI = DebindPrivate.DebindUI;

local wipe = wipe;
local min, max = math.min, math.max;

local Selection = {};
DebindUI.Selection = Selection;

--- **The action the window is talking about**: the left column's arrows stand on its row, the macro
--- editor opens on it, and reveal scrolls to it. An action table rather than elementData, which is
--- rebuilt on every `Refresh`.
local _selectedAction;

--- **Where SHIFT measures from**, kept apart from `_selectedAction`. A row, or after a heading was
--- pressed the whole group `(key, arrivalID)`: a single row anchor would drop the rest of the group
--- on one side of the next SHIFT. Both nil is no anchor, which is what a released group anchor leaves
--- (`Prune`) rather than a fall back onto a row nobody pressed.
---
--- Only a press without SHIFT moves it, so SHIFT measures again from the same place and can shrink a
--- range as well as grow it.
local _anchorAction;
local _anchorGroup;

--- **What bulk operations touch**, and what both lists highlight. It can leave `_selectedAction` out:
--- CTRL takes that row out of the set and it stays the row being talked about.
---
--- Keyed by action table, since elementData goes stale on every `Refresh`.
local _selection             = {};
local _selectionCount        = 0;

function Selection.Current()
	return _selectedAction;
end

function Selection.Has(action)
	return _selection[action] == true;
end

function Selection.Count()
	return _selectionCount;
end

--- The set itself, keyed by action. For reading only.
function Selection.Set()
	return _selection;
end

local function Add(action)
	if (not _selection[action]) then
		_selection[action] = true;
		_selectionCount = _selectionCount + 1;
	end
end

local function Clear()
	wipe(_selection);
	_selectionCount = 0;
end

--- **Folds the selection onto this one action and anchors there.** nil is nothing picked. Answers
--- whether the set changed.
---
--- **The same action with several picked still has to fold.** Picking three and left-clicking one
--- of them again is that case. Whether the set holds the action is asked too: CTRL can take it out
--- and leave a count of one that is some other row.
function Selection.Fold(action)
	_anchorAction, _anchorGroup = action, nil;

	if (action) then
		if (_selectedAction == action and _selectionCount == 1 and _selection[action]) then
			return false;
		end
	elseif (_selectedAction == nil and _selectionCount == 0) then
		return false;
	end

	Clear();
	if (action) then
		Add(action);
	end
	_selectedAction = action;
	return true;
end

--- CTRL on a row of either list. That one row goes into the set or out of it.
---
--- **The anchor moves to it even when it goes out.** The anchor is the row last pressed rather than a
--- picked row, so SHIFT measures from where the hand just was.
function Selection.Toggle(action)
	if (_selection[action]) then
		_selection[action] = nil;
		_selectionCount = _selectionCount - 1;
	else
		Add(action);
	end
	_selectedAction = action;
	_anchorAction, _anchorGroup = action, nil;
end

--- Makes these actions the set, with `anchor` as the anchor. `visible` is what the left column still
--- draws, nil when nothing narrows it: **only that goes in**, the rule `Prune` keeps.
function Selection.Replace(actions, anchor, visible)
	Clear();
	for _, action in ipairs(actions) do
		if (visible == nil or visible[action]) then
			Add(action);
		end
	end
	_selectedAction = anchor;
	_anchorAction, _anchorGroup = anchor, nil;
end

--- Whether any member of this group is drawn in the left column. The pile with no key is the group
--- whose key is nil, and it holds arrivals too.
local function GroupIsDrawn(group, visible)
	for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
		for _, action in layer:Enumerate() do
			local member;
			if (group.key == nil) then
				member = action.key == nil;
			else
				member = action.key == group.key and action.arrivalID == group.arrivalID;
			end
			if (member and (visible == nil or visible[action])) then
				return true;
			end
		end
	end
	return false;
end

--- Drops out of the set whatever the bin no longer shows, and answers whether anything went.
--- `visible` is what the bin shows, and `narrowed` works it out when it is not handed over: it is
--- asked only where there is something to measure, and answers nil when nothing narrows the bin.
---
--- **A group anchor goes with its group.** Once nothing of it is drawn SHIFT has nowhere to measure
--- from, and accepting an arrival group ends here too, its `(key, arrivalID)` gone.
function Selection.Prune(visible, narrowed)
	local asked = visible ~= nil;
	if (_anchorGroup) then
		if (not asked) then
			visible, asked = narrowed(), true;
		end
		if (not GroupIsDrawn(_anchorGroup, visible)) then
			_anchorGroup = nil;
		end
	end

	if (_selectionCount == 0) then
		return false;
	end

	if (not asked) then
		visible = narrowed();
	end
	if (visible == nil) then
		return false;
	end

	local dropped = false;
	for action in pairs(_selection) do
		if (not visible[action]) then
			_selection[action] = nil;
			_selectionCount = _selectionCount - 1;
			dropped = true;
		end
	end
	return dropped;
end

--- The first index in `elements` whose `action` is this one. The layer list's elements carry the
--- action at the top level.
local function FindListIndex(elements, action)
	for index = 1, #elements do
		if (elements[index].action == action) then
			return index;
		end
	end
end

--- SHIFT on a row of the layer list. The set becomes everything from the anchor to this row.
---
--- **The anchor does not move**, so pressing SHIFT again measures from the same place and can shrink
--- the range as well as grow it. `additive` (CTRL+SHIFT) keeps what was picked and adds the range:
--- CTRL puts the anchor on the first row of a new run, and CTRL+SHIFT then grows that run alone.
---
--- With no row anchor in this list nothing is taken here and the answer is `"fold"`: only this row is
--- picked (`Fold`). A group anchor is one, since this list has no groups; so is a row anchor in
--- another layer.
function Selection.RangeInList(elements, action, additive)
	local anchorIndex = FindListIndex(elements, _anchorAction);
	local targetIndex = FindListIndex(elements, action);
	if (not anchorIndex or not targetIndex) then
		return "fold";
	end

	if (anchorIndex > targetIndex) then
		anchorIndex, targetIndex = targetIndex, anchorIndex;
	end

	if (not additive) then
		Clear();
	end
	for i = anchorIndex, targetIndex do
		local elementData = elements[i];
		if (elementData and elementData.action) then
			Add(elementData.action);
		end
	end
	return "changed";
end

--- Where the rows under the heading for this group stand in the left column as drawn, first and
--- last, or nil when no such heading is drawn. The pile with no key is the group whose key is nil.
local function FindGroupSpan(elements, key, arrivalID)
	local first, last, inGroup;
	for index = 1, #elements do
		local elementData = elements[index];
		if (elementData.isHeader) then
			if (inGroup) then
				break;
			end
			inGroup = elementData.key == key and elementData.arrivalID == arrivalID;
		elseif (inGroup and elementData.row) then
			first = first or index;
			last = index;
		end
	end
	return first, last;
end

local function FindRowIndex(elements, action)
	for index = 1, #elements do
		local elementData = elements[index];
		if (elementData.row and elementData.row.action == action) then
			return index;
		end
	end
end

--- Where an element of the column stands: a row at its own index, a heading at every row under it.
local function ElementSpan(elements, elementData)
	if (elementData.isHeader) then
		return FindGroupSpan(elements, elementData.key, elementData.arrivalID);
	end
	local index = FindRowIndex(elements, elementData.row.action);
	return index, index;
end

local function AnchorOnGroup(heading)
	_anchorAction = nil;
	_anchorGroup = { key = heading.key, arrivalID = heading.arrivalID };
	_selectedAction = heading.rows[1].action;
end

local function WholeGroupPicked(heading)
	for _, row in ipairs(heading.rows) do
		if (not _selection[row.action]) then
			return false;
		end
	end
	return true;
end

--- The set becomes this heading's group, anchored on the group.
function Selection.PickGroup(heading)
	Clear();
	for _, row in ipairs(heading.rows) do
		Add(row.action);
	end
	AnchorOnGroup(heading);
end

--- A heading's left click. The set becomes every row under it, or nothing when it already was exactly
--- that group: then the answer is `"fold"` and nothing is changed here, since letting go is `Fold(nil)`.
function Selection.PressGroup(heading)
	if (_selectionCount == #heading.rows and WholeGroupPicked(heading)) then
		return "fold";
	end
	Selection.PickGroup(heading);
	return "changed";
end

--- CTRL on a heading. The group goes out whole when all of it is picked and in whole otherwise, the
--- rule a half-ticked layer follows on the Storage tab (`ToggleLayer`).
function Selection.ToggleGroup(heading)
	local all = WholeGroupPicked(heading);
	for _, row in ipairs(heading.rows) do
		local action = row.action;
		if (all and _selection[action]) then
			_selection[action] = nil;
			_selectionCount = _selectionCount - 1;
		elseif (not all) then
			Add(action);
		end
	end
	AnchorOnGroup(heading);
end

--- SHIFT on a row or a heading of the left column. The set becomes everything from the anchor to what
--- was pressed, in the order the column draws. **A heading stands for every row under it at either
--- end**, so a group is taken whole whichever side of the anchor it is on. `additive` (CTRL+SHIFT)
--- keeps what was picked.
---
--- What it answers: nil where what was pressed is not drawn, and nothing is done. With no anchor
--- drawn, a heading's group is picked (`"changed"`) and a row answers `"fold"`. Not `PressGroup`: a
--- heading that already is the whole selection would let go of it there, and SHIFT picks.
function Selection.RangeInColumn(elements, pressed, additive)
	local targetFirst, targetLast = ElementSpan(elements, pressed);
	if (not targetFirst) then
		return nil;
	end

	local anchorFirst, anchorLast;
	if (_anchorGroup) then
		anchorFirst, anchorLast = FindGroupSpan(elements, _anchorGroup.key, _anchorGroup.arrivalID);
	elseif (_anchorAction) then
		anchorFirst = FindRowIndex(elements, _anchorAction);
		anchorLast = anchorFirst;
	end
	if (not anchorFirst) then
		if (pressed.isHeader) then
			Selection.PickGroup(pressed);
			return "changed";
		end
		return "fold";
	end

	if (not additive) then
		Clear();
	end
	for index = min(anchorFirst, targetFirst), max(anchorLast, targetLast) do
		local found = elements[index];
		local action = found and found.row and found.row.action;
		if (action) then
			Add(action);
		end
	end
	return "changed";
end
