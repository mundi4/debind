local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;
local ItemList = DebindUI.ItemList;
local Selection = DebindUI.Selection;
local Narrowing = DebindUI.Narrowing;

local Overview = {};
DebindUI.Overview = Overview;

Overview.declaration = {
	-- The layer the layer list shows, a layerID. The layer tab and the side tab are worked out from it
	-- rather than held beside it: two tab fields can hold a pair no layer stands under. Written through
	-- Overview.SetLayer only.
	layer = 1,
	-- The side tab, General (1) or the class (2), the account tab last stood on. The character tab's
	-- own layer stands for both, so while it is shown the layer no longer says which the account tab
	-- comes back to.
	accountBase = 1,
	-- As typed: the box does not take a draw's text while it has focus. The lists are narrowed by
	-- DebindUI.NormalizeSearch of it, so a space typed after the word builds nothing again.
	searchText = NONE,
	-- The layer list's order, one of Narrowing.SORTS. The reader's choice outlives the session
	-- (Overview.LoadSort, the OverviewSort command).
	sort = Narrowing.DEFAULT_SORT,
	filters = State.Fixed({
		activeLayer = true,
		inactiveLayer = true,
		keyed = true,
		unkeyed = true,
		pending = true,
	}),
	-- The action the name/icon picker holds; it locks the tabs, search and filters.
	iconSelector = NONE,
	selection = Selection.Declaration(),
	-- A right click's ask for the menu of the row it was on, { list, kind, key } as the press named
	-- them. One for both lists, since one menu stands at a time. The table's identity is the request: a
	-- click on the same row again is a new one (Overview.PressForMenu).
	menuRequest = NONE,
	-- A list's ask to show a row, { key = the action }, one per list since both lists can show one at
	-- once. Made by Overview.PickActions, for the list its caller names.
	--
	-- Both kinds of request are one-shot, and handling one does not clear it: whatever acts on it
	-- remembers the last table it handled. They end with the row or group they name being gone
	-- (Overview.ForgetGoneRequests), with the window (DebindUI.Window), and with a later press or pick
	-- (handlers.PressRow, handlers.PickActions): that press can leave the request's row standing in the
	-- build, and the menu or the scroll would follow it instead of the press that asked. A layer change
	-- ends neither: its consumer has handled the table by the next flush, or finds the row gone from the
	-- build (listbinder_spec and debindui_spec hold both).
	layerReveal = NONE,
	keyReveal = NONE,
};

-- The state field that holds a list's reveal request.
local REVEAL_FIELDS = { layerList = "layerReveal", keyList = "keyReveal" };

function Overview.ClearReveals(overview)
	for _, field in pairs(REVEAL_FIELDS) do
		overview[field] = nil;
	end
end

-- Takes back every standing request whose row or group the data no longer holds: the menu request's
-- row or group, and each reveal's row.
function Overview.ForgetGoneRequests(model)
	local overview = model.state.overview;
	local request = overview.menuRequest;
	if (request ~= nil) then
		local stands;
		if (request.kind == "header") then
			stands = model.groupExists(request.list, request.key);
		else
			stands = model.exists(request.key);
		end
		if (not stands) then
			overview.menuRequest = nil;
		end
	end
	for _, field in pairs(REVEAL_FIELDS) do
		local reveal = overview[field];
		if (reveal ~= nil and not model.exists(reveal.key)) then
			overview[field] = nil;
		end
	end
end

-- The instruction lines of an action row's tooltip name the presses its list takes (handlers.PressRow):
-- the left click picks, and in the key list goes to the action's layer as well; the right click opens the
-- menu. A line names only a press that does something.
local LAYER_LIST_INSTRUCTIONS = { "LINE_TOOLTIP_INSTRUCTION_MESSAGE1", "LINE_TOOLTIP_INSTRUCTION_MESSAGE2" };
local KEY_LIST_INSTRUCTIONS = { "ORDER_LINE_TOOLTIP_INSTRUCTION_GOTO", "LINE_TOOLTIP_INSTRUCTION_MESSAGE2" };
local BIND_MODE_INSTRUCTIONS = { "LINE_TOOLTIP_INSTRUCTION_BIND" };

-- What one action's row shows, in either column, picked by Selection.Held's. Asked only for the rows on
-- screen (Frames/ListBinder.lua). offSpec and spec are its layer's, for the tooltip.
--
-- An action that takes no part in what its key does (inactive, DebindUI.IsActionInactive) is drawn
-- grey, and a problem is not told of it. narrowing is Narrowing.Of's: an action the search does not find
-- stands because its key group does, and is drawn dimmed.
function Overview.ActionRow(picked, elementData, instructionKeys, narrowing)
	local copy = elementData.item;
	local name, icon = DebindUI.Core.NameAndIconForAction(copy);
	local _, spec = DebindUI.Core.GetLayerScope(copy.layerID);
	local offSpec = DebindUI.IsSpecOffSpec(spec);
	return {
		name = name,
		icon = icon,
		picked = picked.has[copy] == true,
		action = copy,
		offSpec = offSpec,
		spec = spec,
		arrival = copy.arrivalID ~= nil,
		inactive = DebindUI.IsActionInactive(copy, offSpec),
		searchMiss = narrowing ~= nil and narrowing.Miss(copy),
		instructionKeys = instructionKeys,
	};
end

-- The layer list's row: the action row and what its two lines say beyond it. An action another one
-- covers (IsUnreachableAction) is not inactive, so this list does not draw it grey and its tooltip says it
-- never runs; the key list's row says it as a word as well (Overview.KeyRow).
--
-- While the bind mode is on (`binding`) a press is a key and does not select or open a menu, so the
-- instruction names that in place of the clicks. Escape is left out: the cover says it, and this line is read
-- again at every move of the cursor, where a second rule would bury the one that says what to press. The key
-- is the one the mode holds, if it holds one (`pending`, with `wasKey` the stored one); the key's problems are
-- the stored key's, so a row that holds another is asked for the rest only.
function Overview.LayerRow(model, picked, elementData, narrowing)
	local Core = DebindUI.Core;
	local binding = DebindUI.BindMode.IsOn(model);
	local row = Overview.ActionRow(picked, elementData, binding and BIND_MODE_INSTRUCTIONS or LAYER_LIST_INSTRUCTIONS, narrowing);
	row.binding = binding or nil;
	local copy = row.action;
	local pending, wasKey = DebindUI.PendingKey(model, copy);
	local key = DebindUI.ShownKey(model, copy);
	row.keyText = key and Core.GetKeyDisplayText(key) or nil;
	if (pending) then
		-- A cleared key is a change too, and a blank cell would not say so.
		row.keyText = row.keyText or Core.L["OVERVIEW_NO_KEY"];
		row.pending = true;
		row.wasKey = wasKey;
		row.shownKey = key;
	end
	-- Hover Cast set to skip is unmarked (owner, 2026-10-11): a mark for it was dropped.
	row.hover = Core.HoverCastChoiceOf(copy) == "cast" or nil;
	row.conditional = DebindUI.HasStoredCondition(copy) or nil;
	-- A row with no problem costs one question and one with a problem two. The first answer is the
	-- strongest problem of any category, which need not be the key's, so the key's own is asked
	-- apart; asked of every row it would double the cost for the rows that have none.
	if (not row.inactive) then
		if (pending) then
			row.issue = Core.GetBindingIssue(copy, nil, "key") ~= nil or nil;
		elseif (Core.GetBindingIssue(copy) ~= nil) then
			row.issue = true;
			row.keyIssue = Core.GetBindingIssue(copy, "key");
		end
	end
	return row;
end

-- Whether an action of the group that got into the last rebuild has a problem: the mark says something
-- that would run is skipped because of it. The rebuild's set (Core.IsInactiveAction) and not a row's
-- DebindUI.IsActionInactive, which would count a turned-off action and one whose specialization, known or
-- talent condition does not hold here: neither is work waiting, and the heading would be marked over a key
-- that works. Another specialization's layers are not walked, and an arrival or an action with no key
-- is left out, so the keyless pile and an arrival's group need no case of their own.
--
-- **Until the rebuild a write queued has landed, or while a fight holds it, the mark answers the last
-- rebuild's set**: an action just given a key is not in it yet, and one just turned off still is. The
-- heading is drawn again when the rebuild finishes (inputs.build).
local function GroupHasIssue(items)
	local Core = DebindUI.Core;
	for _, copy in ipairs(items) do
		if (not Core.IsInactiveAction(copy) and Core.GetBindingIssue(copy) ~= nil) then
			return true;
		end
	end
	return false;
end

-- The one word a key list row says about itself, the first of these that holds, and whether it is a
-- problem (drawn in the issue's colour) or a reason it does not run (grey):
--   an arrival: none, since it takes no part until accepted and its problems wait with it;
--   another specialization's layer; no spell behind it (asked after the specialization step, since
--   ActionHasNoSpell answers for the specialization being played); turned off, a specialization
--   condition that does not hold, or covered by another action on its key; a problem, but only for an
--   action that takes part (not inactive), so the keyless pile never speaks one.
local function RowReason(row)
	local Core = DebindUI.Core;
	local copy = row.action;
	if (row.arrival) then
		return nil;
	elseif (row.offSpec) then
		return "ORDER_FLAG_OFFSPEC", false;
	elseif (Core.ActionHasNoSpell(copy)) then
		return "ORDER_FLAG_NO_SPELL", false;
	elseif (copy.disabled or not Core.SpecConditionHolds(copy) or Core.IsUnreachableAction(copy)) then
		return "ORDER_FLAG_UNREACHABLE", false;
	elseif (not row.inactive and Core.GetBindingIssue(copy) ~= nil) then
		return "ORDER_FLAG_ISSUE", true;
	end
	return nil;
end

-- An arrival sits on a key the reader may use too, and its heading reads the same key; `arrival` is
-- what tells the two apart. An action row names its layer, which nothing else on a list mixing
-- layers says, and its reason (RowReason): asked here when the row is drawn and never in the build.
--
-- A heading is `leftToGame` when the reader's own group sits on a key the last rebuild left to the game
-- (IsKeyHandled). It is drawn grey for that and for the keyless pile (`pile`), which sits on no key and
-- is not told the key is left to the game. An arrival is neither: `arrival` draws it.
--
-- **A key given or accepted a moment ago is grey until the rebuild it queued lands**, and until the fight
-- ends when that rebuild is suspended (the combat notice at the top of the window says so). That is true
-- and not a stale answer: until then the key is not ours, and pressing it does what WoW has bound to it.
-- The heading is drawn again when the rebuild finishes (inputs.build). key, arrivalID and
-- GroupActions are what the heading's menu is asked over (ActionMenuTree.HeaderHasMenu); the group's
-- items are copied when the tooltip asks, not for every heading drawn.
function Overview.KeyRow(picked, built, elementData, narrowing)
	if (elementData.kind ~= "header") then
		local row = Overview.ActionRow(picked, elementData, KEY_LIST_INSTRUCTIONS, narrowing);
		row.layerID = elementData.item.layerID;
		local reason, isProblem = RowReason(row);
		if (reason) then
			row.reasonText = DebindUI.Core.L[reason];
			row.reasonIsProblem = isProblem;
		end
		return row;
	end
	local Core = DebindUI.Core;
	local info = built.groupInfo[elementData.group];
	local arrival = info.arrivalID ~= nil;
	return {
		label = info.key and Core.GetKeyDisplayText(info.key) or Core.L["OVERVIEW_NO_KEY"],
		arrival = arrival,
		leftToGame = info.key ~= nil and not arrival and not Core.IsKeyHandled(info.key),
		pile = info.key == nil,
		issue = GroupHasIssue(built.groupItems[elementData.group]),
		key = info.key,
		arrivalID = info.arrivalID,
		GroupActions = function() return ItemList.GroupItems(built, elementData); end,
	};
end

-- Every keyed group's id holds a "/", so no key can name the keyless pile.
local NO_KEY = "none";

-- The group's id in the key list and nothing more: one per pair, the same across builds. Which
-- actions the group holds is CollectCopiesForKey's. A copy with a key answers for the group it stands
-- in, so the action menu counts what a selection shares by the id the list names the group by.
local function KeyGroupID(group)
	return group.key .. "/" .. tostring(group.arrivalID);
end
Overview.KeyGroupID = KeyGroupID;

-- Whether the key list stands a heading for the group of this id, asked of the data the list is built
-- from (KeyGroups) and not of a build: the profile handler asks it, and a closed window builds no list.
-- A group is listed only when an action stands in it, and the pile only when one has no key.
function Overview.KeyGroupStands(id)
	local keyed, keylessCount = DebindUI.Core.CollectKeyGroups();
	if (id == NO_KEY) then
		return keylessCount > 0;
	end
	for _, group in ipairs(keyed) do
		if (KeyGroupID(group) == id) then
			return true;
		end
	end
	return false;
end

-- An arrival carries the sender's key, so it can sit on a key of the reader's own and stands as a
-- group of its own. The reader's own come first, keys in key order, arrivals on one key oldest first.
local function CompareKeyGroups(lhs, rhs)
	if ((lhs.arrivalID == nil) ~= (rhs.arrivalID == nil)) then
		return lhs.arrivalID == nil;
	end
	if (lhs.key ~= rhs.key) then
		return DebindUI.Core.CompareKeys(lhs.key, rhs.key);
	end
	return (lhs.arrivalID or 0) < (rhs.arrivalID or 0);
end

-- The key list: one group per (key, arrivalID), its actions in the order they fire, then every action
-- with no key in the order the layer walk meets them. Not by name: a name moves with
-- inputs.nameAndIcon, which only a search reads (KeyListInputs), so the pile would keep the order of
-- names it no longer has. An arrival keeps the key it was sent on, so one with no key came on none or lost
-- its key, and was never a set to keep apart: the pile is one group of the reader's own and arrivals
-- alike, and no arrival's.
--
-- narrowing is Narrowing.Of's, or nil for every action: it takes out the groups it does not stand and, one
-- by one, the actions of the pile it does not.
function Overview.KeyGroups(narrowing)
	local Core = DebindUI.Core;
	local keyed = Core.CollectKeyGroups();
	for _, group in ipairs(keyed) do
		group.id = KeyGroupID(group);
	end
	table.sort(keyed, CompareKeyGroups);
	local groups = {};
	for _, group in ipairs(keyed) do
		local items = {};
		for j, row in ipairs(Core.CollectCopiesForKey(group.key, nil, group.arrivalID)) do
			items[j] = row.action;
		end
		if (narrowing == nil or narrowing.GroupStands(items)) then
			groups[#groups + 1] = { id = group.id, items = items, info = { key = group.key, arrivalID = group.arrivalID } };
		end
	end
	local keyless = Core.CopiesOfKeyless();
	if (narrowing ~= nil) then
		local kept = {};
		for _, copy in ipairs(keyless) do
			if (narrowing.RowStands(copy)) then
				kept[#kept + 1] = copy;
			end
		end
		keyless = kept;
	end
	-- Handed over empty too: a group holding nothing gets no heading (ItemList.Build).
	groups[#groups + 1] = { id = NO_KEY, items = keyless, info = {} };
	return groups;
end

-- What the key list is built from besides the profile: the specialization (CollectCopiesForKey ranks the
-- active one's layers ahead of the others' (specRank), so a change of it reorders groups with no write, and
-- the layer filter goes by it), what the search and the filters say, and, while something is typed, the
-- names it finds by. A name moving builds nothing else again, and an item finishing its load moves it.
local function KeyListInputs(model)
	local overview = model.state.overview;
	local search, activeLayer, inactiveLayer, keyed, unkeyed, pending = Narrowing.Inputs(overview);
	return model.state.inputs.spec, search, activeLayer, inactiveLayer, keyed, unkeyed, pending,
		search ~= "" and model.state.inputs.nameAndIcon or nil;
end

Overview.keyListSource = {
	name = "keyList",
	inputs = KeyListInputs,
	build = function(model, previous)
		return ItemList.Build(previous, Overview.KeyGroups(Narrowing.Of(model.state.overview)));
	end,
};

-- Every action, in the order the key list stands them. The two builds are equal when nothing narrows and
-- stay two: the key list is the one a search or a filter narrows, and this one never is, since a window
-- over the selection reads the whole of it (KeyAssign.Targets). Read from the key list, a filter would
-- silently drop the picks it hides from the window's targets. It is also the order the layer list sorts by
-- key in (Narrowing.Order). It is no list the selection is shared with (model.lists).
Overview.everyActionSource = {
	name = "everyAction",
	inputs = function(model)
		return model.state.inputs.spec;
	end,
	build = function(_, previous)
		return ItemList.Build(previous, Overview.KeyGroups(nil));
	end,
};

-- The layer's actions in the order the sort asks. While something narrows, the ones of them the key list
-- stands: the layer list has no rule of its own for what is there, so an action in a group that stands
-- stands here too, whichever filter it would fail alone (it is drawn grey when it does not run). The key
-- list build is an input by identity, which is a new table whenever it was built again, and covers the
-- search, the filters and the specialization. Names are read by the name sort only.
--
-- The key sort keeps the actions the key list build it orders by holds. The layer is read from the profile
-- and that build waits for the profile's counter, so an action written in between is not there yet and
-- stands from the next flush on.
Overview.layerListSource = {
	name = "layerList",
	inputs = function(model)
		local overview = model.state.overview;
		local sort = overview.sort;
		return overview.layer, sort,
			Narrowing.IsNarrowed(overview) and model.lists.keyList(model) or nil,
			sort == "key" and model.everyAction(model) or nil,
			sort == "name" and model.state.inputs.nameAndIcon or nil;
	end,
	build = function(model, previous)
		local overview = model.state.overview;
		local copies = DebindUI.Core.CopiesOfLayer(overview.layer);
		local sort = overview.sort;
		local every = sort == "key" and model.everyAction(model) or nil;
		for _, built in ipairs({ Narrowing.IsNarrowed(overview) and model.lists.keyList(model) or false, every or false }) do
			if (built) then
				local kept = {};
				for _, copy in ipairs(copies) do
					if (built.held[copy]) then
						kept[#kept + 1] = copy;
					end
				end
				copies = kept;
			end
		end
		return ItemList.Items(previous, Narrowing.Order(copies, sort, every));
	end,
};

-- How many actions the key list stands of each layer, { [layerID] = { count, found } }, a layer it stands
-- none of left out: `found` is whether the search finds one of them, which a layer whose actions only stand
-- with a key neighbour has not. Counted off the key list, which is what decides which actions stand, in the
-- one walk over it. That build is the only input: it is a new table whenever the search, a filter, the
-- specialization or a name the search reads moved (KeyListInputs).
Overview.layerCountsSource = {
	name = "layerCounts",
	inputs = function(model)
		return model.lists.keyList(model);
	end,
	build = function(model)
		local narrowing = Narrowing.Of(model.state.overview);
		local counts = {};
		for copy in pairs(model.lists.keyList(model).held) do
			local layer = counts[copy.layerID];
			if (layer == nil) then
				layer = { count = 0, found = false };
				counts[copy.layerID] = layer;
			end
			layer.count = layer.count + 1;
			layer.found = layer.found or narrowing == nil or not narrowing.Miss(copy);
		end
		return counts;
	end,
};

-- The windows that stand over the selection, each closed when the set of picks becomes another one. A
-- change that leaves the same set (a press on the only pick, current and the anchor moving) closes none:
-- the window is still over what its reader chose. Each says whether it stands over the selection now
-- (StandsOverSelection): the macro window that makes a new macro does not.
local WINDOWS_OVER_THE_SELECTION = { "KeyAssign", "EditMacro", "Catalog" };

-- The one way the selection changes: `change()` writes it, and a window over it is closed when the set it
-- leaves is another one (opening-and-closing-our-windows-and-static-popups.md 6). A selection written any
-- other way leaves such a window standing over picks it was not opened on.
function Overview.ChangeSelection(model, change)
	local standing = {};
	for _, name in ipairs(WINDOWS_OVER_THE_SELECTION) do
		if (DebindUI[name].StandsOverSelection(model)) then
			standing[#standing + 1] = name;
		end
	end
	if (#standing == 0) then
		change();
		return;
	end
	local set = model.state.overview.selection.set;
	local before, count = {}, 0;
	for item in set:Enumerate() do
		before[item] = true;
		count = count + 1;
	end
	change();
	local same = true;
	for item in set:Enumerate() do
		count = count - 1;
		if (not before[item]) then
			same = false;
			break;
		end
	end
	if (same and count == 0) then
		return;
	end
	for _, name in ipairs(standing) do
		DebindUI[name].LeaveSelection(model);
	end
end

-- Selection.Held over every list sharing the selection, which is every list a press can name: read off
-- model.lists, so a list added there is one the picks cover. Worked out at each call and kept nowhere,
-- since nothing reads its identity; kept, it would be the one derive function taking others as inputs.
function Overview.Picked(model, rendering)
	local builds = {};
	for _, list in pairs(model.lists) do
		builds[#builds + 1] = list(model, rendering);
	end
	return Selection.Held(model.state.overview.selection, builds);
end

-- Overview.Picked as an array, in the order the reader sees in the list `listName`, then what only the
-- other lists hold, in theirs. The array order is a write's result and not only a label's: MoveActions
-- and CopyActions rank a set by `seq` and break ties by the array's index, and a set of keyless
-- actions has no `seq` at all. The other lists come in name order so that the answer does not follow
-- `pairs`.
function Overview.PickedInOrder(model, listName, rendering)
	local list = model.lists[listName];
	if (list == nil) then
		error("DebindUI: picks in the order of " .. tostring(listName) .. ", which is no list", 2);
	end
	local picked = Overview.Picked(model, rendering);
	local names = {};
	for name in pairs(model.lists) do
		if (name ~= listName) then
			names[#names + 1] = name;
		end
	end
	table.sort(names);
	table.insert(names, 1, listName);

	local ordered, taken = {}, {};
	for _, name in ipairs(names) do
		for _, elementData in ipairs(model.lists[name](model, rendering).elements) do
			local item = elementData.item;
			if (elementData.kind == "item" and picked.has[item] and not taken[item]) then
				taken[item] = true;
				ordered[#ordered + 1] = item;
			end
		end
	end
	return ordered;
end

-- Where a layer stands: the layer tab (1 the account's, 2 the character's) and the side tab (1
-- General, 2 the class, 2 + n specialization n). Layer 7 stands under side tab 2: the character tab
-- has no General side tab, since "General" is the account tab's word and would send the reader there.
function Overview.Tabs(layerID)
	local isCharacterSpecific, spec = DebindUI.Core.GetLayerScope(layerID);
	return isCharacterSpecific and 2 or 1, spec and spec + 2 or 1;
end

-- GetLayerID(nil, true) is layer 7, so General's place under the character tab is the class's.
function Overview.LayerAt(tab, side)
	return DebindUI.Core.GetLayerID(side >= 2 and side - 2 or nil, tab == 2);
end

function Overview.SetLayer(overview, layerID)
	overview.layer = layerID;
	local tab, side = Overview.Tabs(layerID);
	if (tab == 1 and side <= 2) then
		overview.accountBase = side;
	end
end

-- The layer that pressing layer tab `tab` shows: the layer on screen when it is the tab already standing,
-- otherwise the tab's layer under the side tab it keeps (the account tab comes back to the General or class
-- side tab it last stood on).
function Overview.LayerForTab(overview, tab)
	if (tab ~= 1 and tab ~= 2) then
		error("DebindUI: a press on layer tab " .. tostring(tab) .. ", which is no tab", 0);
	end
	local current, side = Overview.Tabs(overview.layer);
	if (tab == current) then
		return overview.layer;
	end
	if (side <= 2) then
		side = tab == 1 and overview.accountBase or 2;
	end
	return Overview.LayerAt(tab, side);
end

-- The layer that pressing side tab `side` shows, under the tab standing now; nil for General under the
-- character tab, which has none.
function Overview.LayerForSide(overview, side)
	local count = DebindUI.Core.CharacterSpecLayers();
	if (type(side) ~= "number" or side < 1 or side > 2 + count or side % 1 ~= 0) then
		error("DebindUI: a press on side tab " .. tostring(side) .. ", which no layer tab has", 0);
	end
	local tab = Overview.Tabs(overview.layer);
	if (side == 1 and tab == 2) then
		return nil;
	end
	return Overview.LayerAt(tab, side);
end

-- The side tabs standing under layer tab `tab`, top to bottom: General (the account tab only), the
-- class, then the specializations with the one the character is in first. The rest are off-spec.
-- `chosen` is the side tab checked.
function Overview.SideTabs(tab, chosen)
	local count, current = DebindUI.Core.CharacterSpecLayers();
	local order = tab == 1 and { 1, 2 } or { 2 };
	if (current) then
		order[#order + 1] = current + 2;
	end
	for spec = 1, count do
		if (spec ~= current) then
			order[#order + 1] = spec + 2;
		end
	end
	local sideTabs = {};
	for i, side in ipairs(order) do
		sideTabs[i] = { side = side, offSpec = DebindUI.IsLayerOffSpec(Overview.LayerAt(tab, side)), checked = side == chosen };
	end
	return sideTabs;
end

local NO_ACTIONS = { count = 0, found = false };

-- `tabs` are the two layer tabs, `sideTabs` the standing one's. Each has the count of the actions that stand
-- in its layer, a layer tab the sum of the side tabs' under it, and while something narrows, `found`: whether
-- the search finds one of those. nil while nothing does, when there is nothing to tell a layer by.
function Overview.LayerTabsView(model)
	local overview = model.state.overview;
	local layerTab, chosen = Overview.Tabs(overview.layer);
	local counts, narrowed = model.layerCounts(model, true), Narrowing.IsNarrowed(overview);
	local view = { layerTab = layerTab, tabs = {} };
	for tab = 1, 2 do
		local sideTabs = Overview.SideTabs(tab, chosen);
		local sum, found = 0, false;
		for _, entry in ipairs(sideTabs) do
			local layer = counts[Overview.LayerAt(tab, entry.side)] or NO_ACTIONS;
			entry.count = layer.count;
			if (narrowed) then
				entry.found = layer.found;
			end
			sum, found = sum + layer.count, found or layer.found;
		end
		view.tabs[tab] = { count = sum };
		if (narrowed) then
			view.tabs[tab].found = found;
		end
		if (tab == layerTab) then
			view.sideTabs = sideTabs;
		end
	end
	return view;
end

-- A list's menu request, for the list that holds the row it names, and the function that works out the
-- picks the menu acts on. They are worked out when asked, by the binder that opens the menu: a build of
-- the menu is not cheap, and a draw that opens none asks for nothing.
local function MenuOfList(model, listName)
	local request = model.state.overview.menuRequest;
	return request ~= nil and request.list == listName and request or nil, function()
		return Overview.PickedInOrder(model, listName, true);
	end;
end

-- Why the layer list is empty, in the order the reader can act on it: an empty layer says how to add (it
-- holds nothing whatever is ticked off), then the filters, whose unticked boxes are a menu away, then the
-- search, whose text the reader already knows.
local function LayerEmptyText(overview, built)
	if (#built.elements > 0) then
		return nil;
	end
	local L = DebindUI.Core.L;
	if (not Narrowing.IsNarrowed(overview) or #DebindUI.Core.CopiesOfLayer(overview.layer) == 0) then
		return L["NO_ACTIONS_IN_THIS_LAYER"];
	elseif (not Narrowing.AreFiltersDefault(overview)) then
		return L["NO_ACTIONS_MATCH_FILTERS"];
	end
	return L["NO_SEARCH_RESULTS"];
end

-- The layers the picks stand in, as "General +2": the broadest, then how many OTHER layers; nil with nothing
-- picked. Over the whole set and not Overview.Picked: a pick no list holds (a search, a filter) is still one
-- that Assign a key and Replace act on. The broadest is the lowest layerID: General, the class, its
-- specializations, the character, the character's specializations.
local function PickedLayersText(model)
	local seen, others, broadest = {}, -1, nil;
	for copy in model.state.overview.selection.set:Enumerate() do
		local layerID = copy.layerID;
		if (not seen[layerID]) then
			seen[layerID] = true;
			others = others + 1;
			broadest = math.min(broadest or layerID, layerID);
		end
	end
	if (broadest == nil) then
		return nil;
	end
	local label = DebindUI.LayerNames.LayerLabel(Overview.Tabs(broadest));
	if (others == 0) then
		return label;
	end
	return string.format("%s %s", label, string.format(DebindUI.Core.L["OVERVIEW_KEY_HEADER_MORE"], others));
end

-- A list's view: { built = ItemList's value, Row = function(elementData) -> the row's view, menuRequest
-- = the request for a menu on this list's rows or nil, reveal = the request to show a row of this list
-- or nil, Picks = function() -> the copies that menu acts on, emptyText = what the list says when it
-- holds no row, or nil, scrollKey = a value that differs whenever the list is to be read from its top
-- again (ListBinder.lua) }. Row is read when asked, not when the view is made: ScrollBox asks again for a row
-- scrolled into view, and only rows on screen are worked out. Nothing commits between two draws, so the
-- picks pulled here hold until the next. The layer list's view alone has pickedLayersText, the line above
-- that list (PickedLayersText).
function Overview.LayerListView(model)
	local overview = model.state.overview;
	local picked = Overview.Picked(model, true);
	local menuRequest, Picks = MenuOfList(model, "layerList");
	local narrowing = Narrowing.Of(overview);
	local built = model.lists.layerList(model, true);
	return {
		built = built,
		Row = function(elementData)
			return Overview.LayerRow(model, picked, elementData, narrowing);
		end,
		menuRequest = menuRequest,
		reveal = overview.layerReveal,
		Picks = Picks,
		emptyText = LayerEmptyText(overview, built),
		pickedLayersText = PickedLayersText(model),
		scrollKey = Narrowing.ScrollKey(overview, true),
	};
end

-- The filters first, as in the layer list. A search that finds nothing is told so: "no key is bound yet"
-- would be untrue of a list that has keys.
local function KeyEmptyText(overview, built)
	if (#built.elements > 0) then
		return nil;
	end
	local L = DebindUI.Core.L;
	if (not Narrowing.AreFiltersDefault(overview)) then
		return L["OVERVIEW_EMPTY_FILTERED"];
	elseif (Narrowing.IsNarrowed(overview)) then
		return L["NO_SEARCH_RESULTS"];
	end
	return L["OVERVIEW_EMPTY"];
end

function Overview.KeyListView(model)
	local overview = model.state.overview;
	local picked = Overview.Picked(model, true);
	local built = model.lists.keyList(model, true);
	local menuRequest, Picks = MenuOfList(model, "keyList");
	local narrowing = Narrowing.Of(overview);
	return {
		built = built,
		Row = function(elementData)
			return Overview.KeyRow(picked, built, elementData, narrowing);
		end,
		menuRequest = menuRequest,
		reveal = overview.keyReveal,
		Picks = Picks,
		emptyText = KeyEmptyText(overview, built),
		scrollKey = Narrowing.ScrollKey(overview, false),
	};
end

-- The search box, the filter menu and the sort menu. The labels of the sorts are the client's own words
-- and the frame has them (Model/ reads no client global).
function Overview.NarrowingView(model)
	local overview = model.state.overview;
	local L = DebindUI.Core.L;
	local filters = {};
	for _, entry in ipairs(Narrowing.MENU) do
		if (entry) then
			filters[#filters + 1] = { name = entry.name, label = L[entry.label], checked = overview.filters[entry.name] };
		else
			filters[#filters + 1] = { divider = true };
		end
	end
	local sorts = {};
	for _, name in ipairs(Narrowing.SORTS) do
		sorts[#sorts + 1] = { name = name, checked = overview.sort == name };
	end
	return {
		searchText = overview.searchText or "",
		filters = filters,
		filtersAreDefault = Narrowing.AreFiltersDefault(overview),
		sorts = sorts,
		-- The search box and the filter menu go together, and a box with focus reads the keyboard ahead of the row
		-- the mode gives a key to.
		locked = not DebindUI.Allows(model, { type = "OverviewSearch" }),
	};
end

-- The list as it is built now and the row a press names by its key, an action or a group id: a
-- ProfileChanged ahead of the press in the same flush may have taken the row out, and the press on a
-- row that is gone does nothing. A frame handing on a row it was never given is the binder's to catch
-- (ListBinder.lua).
local function FindPressed(model, listName, kind, key)
	local list = model.lists[listName];
	if (list == nil) then
		error("DebindUI: a press on " .. tostring(listName) .. ", which is no list", 3);
	end
	local built = list(model);
	if (kind == "header") then
		return built, built.headerData[key];
	elseif (kind == "item") then
		return built, built.itemData[key];
	end
	error("DebindUI: a press on a row of kind " .. tostring(kind), 3);
end

-- The overview's columns pick the way a file explorer does. SHIFT is asked first: CTRL+SHIFT adds a
-- range rather than toggling.
--
-- A plain press on an action also shows it in the other list, and does so again on the one row already
-- picked: that press asks where the action went, since the other list may have been scrolled away or put on
-- another layer. A press that builds a set of picks (CTRL, SHIFT, a heading) moves nothing under the hand.
function Overview.Press(model, listName, kind, key, modifiers)
	local built, elementData = FindPressed(model, listName, kind, key);
	if (elementData == nil) then
		return;
	end
	local sel = model.state.overview.selection;
	local ctrl, shift = modifiers and modifiers.ctrl, modifiers and modifiers.shift;
	if (elementData.kind == "item" and not ctrl and not shift) then
		local copy = elementData.item;
		-- Deleted by a write whose ProfileChanged waits behind this press: the build still holds the row.
		if (copy.layerID == nil) then
			return;
		end
		if (listName == "keyList") then
			Overview.PickInItsLayer(model, copy);
		else
			Overview.PickActions(model, { copy }, "keyList");
		end
		return;
	end
	Overview.ChangeSelection(model, function()
		if (shift) then
			Selection.Range(sel, built, listName, elementData, ctrl);
		elseif (elementData.kind == "header") then
			local items, picked = ItemList.GroupItems(built, elementData), Overview.Picked(model);
			if (ctrl) then
				Selection.ToggleGroup(sel, picked, listName, elementData.group, items);
			elseif (Selection.IsGroup(picked, items)) then
				Selection.Fold(sel, nil);
			else
				Selection.PickGroup(sel, listName, elementData.group, items);
			end
		else
			Selection.Toggle(sel, elementData.item);
		end
	end);
end

-- The menu aims at the picks, which the reader sees as the highlighted rows, so a right click settles
-- them first and asks for the menu after: opened on the spot it would open on the picks before the
-- click. On a row inside two or more picked the picks stay, as a file explorer's do. A heading's
-- menu acts on its whole group, so the picks become that group whatever was picked, and it is never
-- let go: the menu would stand on nothing, and the highlight must show what the menu acts on. The
-- row is found as Overview.Press finds it, and a row that is gone asks for nothing.
function Overview.PressForMenu(model, listName, kind, key)
	local built, elementData = FindPressed(model, listName, kind, key);
	if (elementData == nil) then
		return;
	end
	local overview = model.state.overview;
	Overview.ChangeSelection(model, function()
		if (kind == "header") then
			Selection.PickGroup(overview.selection, listName, key, ItemList.GroupItems(built, elementData));
		else
			local picked = Overview.Picked(model);
			if (not (picked.count > 1 and picked.has[key])) then
				Selection.Fold(overview.selection, key);
			end
		end
	end);
	overview.menuRequest = { list = listName, kind = kind, key = key };
end

-- Every filter on again, the filter menu's reset.
function Overview.ResetFilters(overview)
	for name in overview.filters:Enumerate() do
		overview.filters[name] = true;
	end
end

-- Nothing narrows the lists: the search box emptied and the filters reset.
function Overview.ClearNarrowing(overview)
	overview.searchText = "";
	Overview.ResetFilters(overview);
end

-- Exactly these actions become the picks, the first current. reveal names the list asked to show the
-- first of them: the key list holds it unless a search or a filter hides it (the binder scrolls nowhere
-- then), the layer list only when the actions are in the layer on screen. A menu request is taken back
-- as a left press takes it back: it was made on picks this replaces.
-- A handler that made a write itself calls this after it; the PickActions command is the menu's way to it.
function Overview.PickActions(model, actions, reveal)
	if (type(actions) ~= "table" or #actions == 0) then
		error("DebindUI: PickActions with no actions", 0);
	end
	if (reveal ~= nil and REVEAL_FIELDS[reveal] == nil) then
		error("DebindUI: PickActions to reveal in " .. tostring(reveal) .. ", which is no list", 0);
	end
	local overview = model.state.overview;
	overview.menuRequest = nil;
	Overview.ClearReveals(overview);
	if (reveal == "keyList" or (reveal == "layerList" and actions[1].layerID == overview.layer)) then
		overview[REVEAL_FIELDS[reveal]] = { key = actions[1] };
	end
	Overview.ChangeSelection(model, function()
		Selection.PickItems(overview.selection, actions);
	end);
end

-- The layer list goes to the layer the action is in, and the action becomes the pick with its row shown.
function Overview.PickInItsLayer(model, copy)
	Overview.SetLayer(model.state.overview, copy.layerID);
	Overview.PickActions(model, { copy }, "layerList");
end

-- Makes an action of `entry` in `layerID`, shows that layer, and makes the action the pick with its row shown.
-- The way in for the catalog's rows (AddFromCatalog) and for a drop (DropAction): the pick, the scroll and
-- what a changed pick closes are the same for both.
function Overview.AddAction(model, entry, layerID)
	Overview.PickInItsLayer(model, DebindUI.Core.CreateAction(entry, layerID, nil));
end

Overview.handlers = {
	-- The button is the frame's to send with every press: none sent would read as a left click, and a
	-- frame that forgot it would turn its right clicks into picking without a word.
	PressRow = DebindUI.Store.Intent(function(model, command)
		local modifiers = command.modifiers;
		local button = modifiers and modifiers.button;
		if (button == "RightButton") then
			Overview.ClearReveals(model.state.overview);
			Overview.PressForMenu(model, command.list, command.kind, command.key);
		elseif (button == "LeftButton") then
			Overview.ClearReveals(model.state.overview);
			-- A request asks for the menu on the picks the right click settled. A press after it in the
			-- same flush settles them again, and the request left standing would open the menu on the
			-- row clicked first over the picks of the second.
			model.state.overview.menuRequest = nil;
			Overview.Press(model, command.list, command.kind, command.key, modifiers);
		elseif (button == nil) then
			error("DebindUI: a press with no button", 0);
		else
			error("DebindUI: a press by " .. tostring(button) .. ", a button no row takes", 0);
		end
	end),
	-- What a menu's press hands on becomes the picks: the copies Copy to made, or the action Run sooner or
	-- Run later moved, which is picked already. Sent by the press, which runs outside the draw. The write
	-- announced itself first, so ProfileChanged is ahead of this in the queue and the actions are in the data
	-- by the time it runs.
	--
	-- reveal names the list the menu was opened in. What one press hands on stands in one layer (the copies
	-- of one write, or the one action moved), so the first of them answers for the layer list.
	PickActions = DebindUI.Store.Intent(function(model, command)
		Overview.PickActions(model, command.actions, command.reveal);
	end),
	-- A press on the standing tab writes the layer and accountBase already held, which Commit takes as no change
	-- (state_spec, "writing the value already there is not a change").
	PickLayerTab = DebindUI.Store.Intent(function(model, command)
		Overview.SetLayer(model.state.overview, Overview.LayerForTab(model.state.overview, command.tab));
	end),
	-- A side tab that stands under neither tab is a press wired wrong. One that stands only under the
	-- other tab (General) was drawn before a tab press ahead of it in the same flush, and does nothing,
	-- as a press on a row gone does nothing (Overview.Press).
	PickSideTab = DebindUI.Store.Intent(function(model, command)
		local layerID = Overview.LayerForSide(model.state.overview, command.side);
		if (layerID ~= nil) then
			Overview.SetLayer(model.state.overview, layerID);
		end
	end),
	-- What the reader holds on the cursor, dropped on the layer list: `entry` ({ type, value }, read by the
	-- frame at the moment of the drop, as PressRow carries the modifiers) becomes an action at the back of a
	-- layer. With neither `tab` nor `side` that is the layer on screen; `tab` or `side` is the layer that tab
	-- would show if pressed. A drop that has no layer to go to, or that arrives while the window is not on the
	-- overview or the bind mode is on, is refused and leaves the cursor in the reader's hand (clearCursor).
	DropAction = DebindUI.Store.Intent(function(model, command)
		local entry = command.entry;
		if (type(entry) ~= "table" or entry.type == nil or entry.value == nil) then
			error("DebindUI: DropAction with " .. tostring(entry) .. ", which is no entry", 0);
		end
		if (command.tab ~= nil and command.side ~= nil) then
			error("DebindUI: DropAction on a tab and a side tab both", 0);
		end
		local node = model.state.window;
		if (not (node.open and DebindUI.Window.Shown(model) == "overview")) then
			return;
		end
		local overview = model.state.overview;
		local layerID = overview.layer;
		if (command.tab ~= nil) then
			layerID = Overview.LayerForTab(overview, command.tab);
		elseif (command.side ~= nil) then
			layerID = Overview.LayerForSide(overview, command.side);
		end
		if (layerID == nil) then
			return;
		end
		Overview.AddAction(model, entry, layerID);
		node.clearCursor = {};
	end),
	OverviewSearch = DebindUI.Store.Intent(function(model, command)
		if (type(command.text) ~= "string") then
			error("DebindUI: OverviewSearch with " .. tostring(command.text) .. ", which is no text", 0);
		end
		model.state.overview.searchText = command.text;
	end),
	-- One filter on or off. Switching off every value of an axis is not stopped: the list is empty then,
	-- which is what was asked for, and the menu's reset puts it back.
	OverviewFilter = DebindUI.Store.Intent(function(model, command)
		if (not Narrowing.IsFilter(command.name) or type(command.checked) ~= "boolean") then
			error("DebindUI: OverviewFilter with " .. tostring(command.name) .. ", " .. tostring(command.checked), 0);
		end
		model.state.overview.filters[command.name] = command.checked;
	end),
	ResetOverviewFilters = DebindUI.Store.Intent(function(model)
		Overview.ResetFilters(model.state.overview);
	end),
	OverviewSort = DebindUI.Store.Intent(function(model, command)
		if (not Narrowing.IsSort(command.sort)) then
			error("DebindUI: OverviewSort with " .. tostring(command.sort) .. ", which is no sort", 0);
		end
		model.state.overview.sort = command.sort;
		local vars = DebindUI.GetUIVars();
		vars.main = vars.main or {};
		vars.main.binSort = command.sort;
	end),
};

-- The sort the reader chose last, read as the window opens: DebindUIVars2 is not there when the model is
-- made. A value this build does not know (an older or a newer one) is the default.
function Overview.LoadSort(model)
	local main = DebindUI.GetUIVars().main;
	local saved = main and main.binSort;
	model.state.overview.sort = Narrowing.IsSort(saved) and saved or Narrowing.DEFAULT_SORT;
end
