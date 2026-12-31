local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;
local ItemList = DebindUI.ItemList;
local Store = DebindUI.Store;
local Sources = DebindUI.CatalogSources;

-- The catalog window: the list of what can be added to a layer, built from the client by
-- DebindUI.CatalogSources. It is a child window with a node of its own (opening-and-closing-our-windows-
-- and-static-popups.md 2). `mode` is its open field: "add" while it adds to the layer on screen, nil when
-- it is closed.
local Catalog = {};
DebindUI.Catalog = Catalog;

-- One counter per source, moved by the game events that change what the source builds (a fact,
-- CatalogSourceChanged). The tab's entries are built again only when its counter moves.
local stamps = {};
for _, def in ipairs(Sources.tabs) do
	stamps[def.source] = 0;
end

Catalog.declaration = {
	mode = NONE,
	-- A tab's key. It may name a tab that has nothing today (the macros tab with no macros); Catalog.ActiveTab
	-- answers the one that is shown.
	tab = Sources.tabs[1].key,
	-- As typed: the box does not take a draw's text while it has focus. The search is on DebindUI.NormalizeSearch.
	searchText = NONE,
	offSpec = true,
	favoritesOnly = false,
	-- { [tab .. "\n" .. group] = true }, replaced whole on a toggle. A search does not open a collapsed group
	-- (owner, v1): a result in one shows its heading alone.
	collapsed = {},
	stamps = State.Fixed(stamps),
};

-- The filters, by name. A tab lists the ones that apply to it (a source's `filters`), so that an option of
-- the Collections tab does not stand dead in the Spells tab's menu.
Catalog.FILTERS = {
	offSpec = { label = "SPELL_PICKER_SHOW_OFFSPEC", field = "offSpec", default = true },
	favorites = { label = "SPELL_PICKER_ONLY_FAVORITES", field = "favoritesOnly", default = false },
};

-- What the window saves: `pos = { x, y }` (the frame's) and `filters = { [field] = boolean }`, a filter at
-- its default left out. A value of another shape reads as nothing saved.
function Catalog.SavedVars()
	local vars = DebindUI.GetUIVars();
	if (type(vars.catalog) ~= "table") then
		vars.catalog = {};
	end
	return vars.catalog;
end

local function SetFilter(model, filter, value)
	model.state.catalog[filter.field] = value;
	local saved = Catalog.SavedVars();
	if (type(saved.filters) ~= "table") then
		saved.filters = {};
	end
	if (value == filter.default) then
		saved.filters[filter.field] = nil;
	else
		saved.filters[filter.field] = value;
	end
end

-- The ticks the reader left, read as the window opens, as Overview.LoadSort reads the sort.
function Catalog.LoadFilters(model)
	local saved = Catalog.SavedVars().filters;
	if (type(saved) ~= "table") then
		saved = {};
	end
	for _, filter in pairs(Catalog.FILTERS) do
		local value = saved[filter.field];
		if (type(value) ~= "boolean") then
			value = filter.default;
		end
		model.state.catalog[filter.field] = value;
	end
end

function Catalog.IsOpen(model)
	return model.state.catalog.mode ~= nil;
end

function Catalog.IsReplacing(model)
	return model.state.catalog.mode == "replace";
end

-- The question a replace asks is the mode's own: leaving the mode withdraws it, and no answer is written
-- (v1's LeaveReplace). A question of another kind is not touched.
local function LeaveReplace(model)
	if (model.state.staticPopup.kind == "replace") then
		DebindUI.StaticPopup.Close(model);
	end
end

-- It stands over the selection while it replaces: the picks are what its question changes, and it is not
-- asked for them (KeyAssign.Targets). A selection that moves takes it back to adding, the window staying
-- up as it stood in v1.
function Catalog.StandsOverSelection(model)
	return Catalog.IsReplacing(model);
end

function Catalog.LeaveSelection(model)
	LeaveReplace(model);
	model.state.catalog.mode = "add";
end

-- The spell tab is built again: the spells the reader added changed, which no game event says.
function Catalog.UserSpellsChanged(model)
	local counters = model.state.catalog.stamps;
	local source = Sources.byKey.spell.source;
	counters[source] = counters[source] + 1;
end

-- The window goes and the search with it (owner, v1): it comes back empty. The box that asks for a spell id
-- goes with it (v1 hid it).
function Catalog.Close(model)
	local node = model.state.catalog;
	if (node.mode == "replace") then
		LeaveReplace(model);
	end
	if (model.state.staticPopup.kind == "addUserSpell") then
		DebindUI.StaticPopup.Close(model);
	end
	node.mode = nil;
	node.searchText = nil;
	-- The window it opened goes with it; one the main window opened does not.
	if (model.state.editMacro.owner == "catalog") then
		DebindUI.EditMacro.Close(model);
	end
end

-- Another window that stands over the selection opened: the two do not stand together, and the one that
-- replaces goes (v1 hid it).
function Catalog.CloseReplace(model)
	if (Catalog.IsReplacing(model)) then
		Catalog.Close(model);
	end
end

-- The tab that is shown: the one chosen, or the first when it has gone (the macros tab, when the last macro
-- is deleted). Not written back: the macro that comes back finds its tab chosen.
function Catalog.ActiveTab(model)
	local tab = model.state.catalog.tab;
	if (Sources.IsAvailable(tab)) then
		return tab;
	end
	return Sources.tabs[1].key;
end

-- Pure: the entries a search and the filters leave, in their order. The search is a plain find on the lower-
-- cased name and subtitle, never a pattern: what the reader types ( - [ would be an error or an empty list.
-- Only `isFavorite == false` is turned away by the favourites filter; an entry with no such thing is nil and
-- stays, so an option set on the Collections tab does not empty the Spells tab. An add row (a row that is no
-- entry) stands only with no search.
function Catalog.Filter(entries, search, includeOffSpec, favoritesOnly)
	local out = {};
	for i = 1, #entries do
		local entry = entries[i];
		local matched = true;
		if (entry.isOffSpec and not includeOffSpec) then
			matched = false;
		elseif (favoritesOnly and entry.isFavorite == false) then
			matched = false;
		elseif (entry.isAddRow) then
			matched = search == "";
		elseif (search ~= "") then
			matched = entry.searchName:find(search, 1, true) ~= nil
				or (entry.searchSubName ~= nil and entry.searchSubName:find(search, 1, true) ~= nil);
		end
		if (matched) then
			out[#out + 1] = entry;
		end
	end
	return out;
end

local function CollapseKey(tab, group)
	return tab .. "\n" .. group;
end

-- Entries with one group stand together, the groups in the order each first appeared (CF-35): a source
-- that interleaves still gets one heading per name.
local function Grouped(filtered, tab, collapsed)
	local groups, byName = {}, {};
	for i = 1, #filtered do
		local entry = filtered[i];
		local name = entry.group;
		local group = byName[name];
		if (not group) then
			local folded = collapsed[CollapseKey(tab, name)] == true;
			-- The page belongs to the heading but a source only lists entries, so it rides on them: every
			-- entry of a group names the same page or none does (catalogsources_spec), which is what keeps
			-- the heading's (i) the same under whatever filter has hidden some of them.
			group = { id = name, items = {}, folded = folded, info = { helpPage = entry.helpPage, collapsed = folded } };
			byName[name] = group;
			groups[#groups + 1] = group;
		end
		group.items[#group.items + 1] = entry;
	end
	return groups;
end

-- Every tab's entries, one derive function each, so that going back to a tab does not build it again: the
-- mount journal is thousands of client calls. Not on the profile (Derive.New's `profile = false`), and not
-- asked to check itself while rendering: the check builds again, and that is the thousands of calls once per
-- draw. Its input is its source's counter, moved by a fact when the game says the source changed.
function Catalog.entriesSource(def)
	return {
		name = "catalogEntries." .. def.key,
		profile = false,
		inputs = function(model)
			return model.state.catalog.stamps[def.source];
		end,
		build = function()
			return Sources.Build(def.key);
		end,
	};
end

-- The entry of the list as it is built now that stands for `pressed`: the same one, or, when a rebuild came
-- between the press and this (a menu stays open for seconds), the one of the same thing in the new build. nil
-- when the thing is gone, and a press on a row gone is no press (Overview.Press). Two rows of one thing (a spell
-- in its book group and in Spells You Added) share a key and add the same action, so either stands for the other.
function Catalog.CurrentEntry(model, pressed)
	local built = model.catalogList(model);
	if (ItemList.Contains(built, pressed)) then
		return pressed;
	end
	local key = Sources.KeyOf(pressed);
	for held in pairs(built.held) do
		if (not held.isAddRow and Sources.KeyOf(held) == key) then
			return held;
		end
	end
	return nil;
end

-- The list of the active tab: through the search and the filters, grouped, a collapsed group a heading
-- alone. The entries are an input by identity, which is a new table whenever the tab was built again.
Catalog.listSource = {
	name = "catalogList",
	profile = false,
	inputs = function(model)
		local node = model.state.catalog;
		local tab = Catalog.ActiveTab(model);
		return tab, DebindUI.NormalizeSearch(node.searchText), node.offSpec, node.favoritesOnly, node.collapsed,
			model.catalogEntries[tab](model);
	end,
	build = function(model, previous)
		local node = model.state.catalog;
		local tab = Catalog.ActiveTab(model);
		local filtered = Catalog.Filter(model.catalogEntries[tab](model), DebindUI.NormalizeSearch(node.searchText),
			node.offSpec, node.favoritesOnly);
		return ItemList.Build(previous, Grouped(filtered, tab, node.collapsed));
	end,
};

local function IsDefault(node, def)
	return node[def.field] == def.default;
end

-- One row as the frame draws it. A heading names its group and whether it is folded; an item is the
-- entry's own fields, and `entry` is what a press names. `layerID` is where a press adds: the tooltip says it.
function Catalog.Row(built, elementData, layerID, mode)
	if (elementData.kind == "header") then
		local info = built.groupInfo[elementData.group];
		return { label = elementData.group, collapsed = info.collapsed, helpPage = info.helpPage };
	end
	local entry = elementData.item;
	return {
		entry = entry,
		layerID = layerID,
		replacing = mode == "replace",
		name = entry.name,
		icon = entry.icon,
		subName = entry.subName,
		dimmed = entry.isOffSpec == true or entry.isUnlearned == true,
		isAddRow = entry.isAddRow == true,
		userSpellID = entry.userSpellID,
	};
end

-- What the window draws: { shown = false } while it is closed.
function Catalog.View(model)
	local node = model.state.catalog;
	if (node.mode == nil) then
		return { shown = false };
	end
	local L = DebindUI.Core.L;
	local active = Catalog.ActiveTab(model);
	local tabs = {};
	for _, def in ipairs(Sources.tabs) do
		if (Sources.IsAvailable(def.key)) then
			tabs[#tabs + 1] = { key = def.key, label = def.label, checked = def.key == active };
		end
	end
	local def = Sources.byKey[active];
	local filters, allDefault = {}, true;
	for _, name in ipairs(def.filters or {}) do
		local filter = Catalog.FILTERS[name];
		local isDefault = IsDefault(node, filter);
		filters[#filters + 1] = { name = name, label = L[filter.label], checked = node[filter.field], isDefault = isDefault };
		allDefault = allDefault and isDefault;
	end
	-- `true` checks the list against a second build while rendering; the entries under it are not checked
	-- (entriesSource), which would be thousands of client calls per draw.
	local built = model.catalogList(model, true);
	local layerID = model.state.overview.layer;
	local emptyText;
	if (#built.elements == 0) then
		if (DebindUI.NormalizeSearch(node.searchText) ~= "") then
			emptyText = L["SPELL_PICKER_NO_MATCH"];
		elseif (def.EmptyText) then
			emptyText = def.EmptyText();
		end
	end
	return {
		shown = true,
		mode = node.mode,
		title = L[node.mode == "replace" and "SPELL_PICKER_REPLACE_TITLE" or "SPELL_PICKER_TITLE"],
		tabs = tabs,
		activeTab = active,
		filters = filters,
		filtersAreDefault = allDefault,
		searchText = node.searchText or "",
		built = built,
		Row = function(elementData)
			return Catalog.Row(built, elementData, layerID, node.mode);
		end,
		emptyText = emptyText,
		layerID = layerID,
	};
end

Catalog.handlers = {
	-- The [+] of the portrait row: opens the window, and closes it when it is open. The game's events are
	-- listened to only while it is up, so what moved while it was down is not known: every tab is built
	-- again when next shown (only the one shown is built at all).
	ToggleCatalog = Store.Intent(function(model)
		if (Catalog.IsReplacing(model)) then
			-- Replacing is left for adding, and the window stays (v1).
			Catalog.LeaveSelection(model);
			return;
		end
		if (Catalog.IsOpen(model)) then
			Catalog.Close(model);
			return;
		end
		local node = model.state.catalog;
		node.mode = "add";
		for name in node.stamps:Enumerate() do
			node.stamps[name] = node.stamps[name] + 1;
		end
	end),
	-- [Replace...] of the action menu: the catalog, over the selection, picking what its actions do instead. The
	-- key assign window and the macro window go, as the catalog does for them. Nothing stands to be replaced
	-- when the selection is empty (the pick the menu was built on left before the press ran).
	OpenReplaceCatalog = Store.Intent(function(model)
		if (#DebindUI.KeyAssign.Targets(model) == 0) then
			return;
		end
		DebindUI.KeyAssign.Close(model);
		DebindUI.EditMacro.Close(model);
		local node = model.state.catalog;
		if (node.mode == nil) then
			for name in node.stamps:Enumerate() do
				node.stamps[name] = node.stamps[name] + 1;
			end
		end
		node.mode = "replace";
	end),
	-- A row pressed while replacing: asks first, over every action of the selection, naming what would go
	-- (ReplaceLosses), and writes nothing until it is answered (StaticPopup.Kinds.replace).
	ReplaceFromCatalog = Store.Intent(function(model, command)
		local pressed = command.entry;
		if (type(pressed) ~= "table" or pressed.isAddRow) then
			error("DebindUI: ReplaceFromCatalog with " .. tostring(pressed) .. ", which is no entry", 0);
		end
		local entry = Catalog.IsReplacing(model) and Catalog.CurrentEntry(model, pressed);
		local targets = entry and DebindUI.KeyAssign.Targets(model);
		if (not entry or #targets == 0) then
			return;
		end
		local made = Sources.EntryOf(entry);
		local lost, seen = {}, {};
		for _, copy in ipairs(targets) do
			for _, code in ipairs(DebindUI.Core.ReplaceLosses(copy, made)) do
				if (not seen[code]) then
					seen[code] = true;
					lost[#lost + 1] = code;
				end
			end
		end
		made.name = entry.name;
		DebindUI.StaticPopup.Ask(model, "replace", { copies = targets, targets = targets, entry = made, lost = lost });
	end),
	-- The window's own close button.
	CloseCatalog = Store.Intent(Catalog.Close),
	CatalogTab = Store.Intent(function(model, command)
		if (not Sources.byKey[command.tab]) then
			error("DebindUI: CatalogTab with " .. tostring(command.tab) .. ", which is no tab", 0);
		end
		if (Catalog.IsOpen(model)) then
			model.state.catalog.tab = command.tab;
		end
	end),
	CatalogSearch = Store.Intent(function(model, command)
		if (type(command.text) ~= "string") then
			error("DebindUI: CatalogSearch with " .. tostring(command.text) .. ", which is no text", 0);
		end
		if (Catalog.IsOpen(model)) then
			model.state.catalog.searchText = command.text;
		end
	end),
	-- One filter on or off.
	CatalogFilter = Store.Intent(function(model, command)
		local filter = Catalog.FILTERS[command.name];
		if (not filter or type(command.checked) ~= "boolean") then
			error("DebindUI: CatalogFilter with " .. tostring(command.name) .. ", " .. tostring(command.checked), 0);
		end
		if (Catalog.IsOpen(model)) then
			SetFilter(model, filter, command.checked);
		end
	end),
	-- The X beside the filter menu: the active tab's filters go back to their defaults.
	ResetCatalogFilters = Store.Intent(function(model)
		for _, name in ipairs(Sources.byKey[Catalog.ActiveTab(model)].filters or {}) do
			local filter = Catalog.FILTERS[name];
			SetFilter(model, filter, filter.default);
		end
	end),
	-- A heading pressed. A group the list does not hold any more (a rebuild came between) is no press.
	ToggleCatalogGroup = Store.Intent(function(model, command)
		if (not model.catalogList(model).headerData[command.group]) then
			return;
		end
		local node = model.state.catalog;
		local key = CollapseKey(Catalog.ActiveTab(model), command.group);
		local collapsed = {};
		for k in pairs(node.collapsed) do
			collapsed[k] = true;
		end
		collapsed[key] = (not node.collapsed[key]) or nil;
		node.collapsed = collapsed;
	end),
	-- The game says a source changed: its tab is built again next time it is drawn.
	CatalogSourceChanged = Store.Fact(function(model, command)
		local counters = model.state.catalog.stamps;
		if (counters[command.source] == nil) then
			error("DebindUI: CatalogSourceChanged for " .. tostring(command.source) .. ", which is no source", 0);
		end
		counters[command.source] = counters[command.source] + 1;
	end),
	-- The X of a row in Spells You Added: the id is taken out of the saved ones and the spell tab is built
	-- again. No question (v1). An id that is not there builds nothing.
	RemoveUserSpell = Store.Intent(function(model, command)
		local spellID = command.spellID;
		if (type(spellID) ~= "number") then
			error("DebindUI: RemoveUserSpell with " .. tostring(spellID) .. ", which is no spell id", 0);
		end
		if (not Catalog.IsOpen(model) or DebindUI.UserSpells()[spellID] == nil) then
			return;
		end
		DebindUI.RemoveUserSpell(spellID);
		Catalog.UserSpellsChanged(model);
	end),
	-- The Add row of Spells You Added: the box that asks for a spell id (StaticPopup.Kinds.addUserSpell).
	OpenAddUserSpell = Store.Intent(function(model)
		if (Catalog.IsOpen(model)) then
			DebindUI.StaticPopup.Ask(model, "addUserSpell");
		end
	end),
	-- A row pressed: its entry becomes an action in the layer on screen, or in `layerID` (the row's menu), and
	-- becomes the pick with its row shown. The window stays up (owner, v1): the reader adds several.
	AddFromCatalog = Store.Intent(function(model, command)
		local pressed = command.entry;
		if (type(pressed) ~= "table" or pressed.isAddRow) then
			error("DebindUI: AddFromCatalog with " .. tostring(pressed) .. ", which is no entry", 0);
		end
		local entry = Catalog.IsOpen(model) and Catalog.CurrentEntry(model, pressed);
		if (not entry) then
			return;
		end
		local made = Sources.EntryOf(entry);
		DebindUI.Overview.AddAction(model, made, command.layerID or model.state.overview.layer);
		DebindUI.StaticPopup.TellOfKeyGivenToGame(model, made.type);
	end),
};
