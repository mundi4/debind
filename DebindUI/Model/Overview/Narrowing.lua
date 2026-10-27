local _, DebindUI = ...;

-- What narrows the overview's two lists and what orders the layer list: the search text, the five filters
-- and the sort. The key list is the one place that says which actions stand (a key group stands whole or not
-- at all, State.lua's KeyGroups), and the layer list stands the ones of it that are in its layer, so the two
-- columns cannot answer "what is there" differently.
local Narrowing = {};
DebindUI.Narrowing = Narrowing;

-- The filters in the order the menu lists them, a false standing for the divider between the layer axis
-- and the key axis. Every one is a "show these too", so each box ticked is the default.
Narrowing.MENU = {
	{ name = "activeLayer", label = "FILTER_ACTIVE_LAYER" },
	{ name = "inactiveLayer", label = "FILTER_INACTIVE_LAYER" },
	false,
	{ name = "keyed", label = "FILTER_KEYED" },
	{ name = "unkeyed", label = "FILTER_UNKEYED" },
	{ name = "pending", label = "FILTER_PENDING" },
};

-- The layer list's orders, in the order the menu lists them.
Narrowing.SORTS = { "name", "added", "key" };

Narrowing.DEFAULT_SORT = "name";

function Narrowing.IsFilter(name)
	for _, entry in ipairs(Narrowing.MENU) do
		if (entry and entry.name == name) then
			return true;
		end
	end
	return false;
end

function Narrowing.IsSort(sort)
	for _, name in ipairs(Narrowing.SORTS) do
		if (name == sort) then
			return true;
		end
	end
	return false;
end

-- What the lists are built from, as separate values: a derive function compares its inputs one by one.
function Narrowing.Inputs(overview)
	local filters = overview.filters;
	return DebindUI.NormalizeSearch(overview.searchText), filters.activeLayer, filters.inactiveLayer, filters.keyed,
		filters.unkeyed, filters.pending;
end

-- What the reader has set, as one value that differs whenever a list should be read from its top again.
function Narrowing.ScrollKey(overview, withSort)
	local parts = { Narrowing.Inputs(overview) };
	if (withSort) then
		parts[#parts + 1] = overview.sort;
	end
	for i, part in ipairs(parts) do
		parts[i] = tostring(part);
	end
	return table.concat(parts, "|");
end

function Narrowing.AreFiltersDefault(overview)
	for _, on in overview.filters:Enumerate() do
		if (not on) then
			return false;
		end
	end
	return true;
end

-- Whether the state asks for any narrowing: something is typed or a filter is ticked off.
function Narrowing.IsNarrowed(overview)
	return DebindUI.NormalizeSearch(overview.searchText) ~= "" or not Narrowing.AreFiltersDefault(overview);
end

-- The narrowing the state asks for, or nil when it asks for none. Nil is "every action", and a caller that
-- gets it walks nothing to find out.
function Narrowing.Of(overview)
	if (not Narrowing.IsNarrowed(overview)) then
		return nil;
	end
	local filters = {};
	for name, on in overview.filters:Enumerate() do
		filters[name] = on;
	end
	return Narrowing.New(DebindUI.NormalizeSearch(overview.searchText), filters);
end

-- Asks of copies. Made for one build or one draw and kept by neither, because it keeps the answers it has
-- worked out (the layer's specialization, a copy's miss) and the names and the specialization they depend on
-- move.
--
-- The search is a plain find on lower-cased text, never a pattern: what the reader types ( - [ would be an
-- error or an empty list. It is matched against the name as NameAndIconForAction answers it, which carries
-- no colour code.
function Narrowing.New(search, filters)
	local Core = DebindUI.Core;
	local offSpecOf = {};
	local narrowing = { search = search };

	local function OffSpec(copy)
		local layerID = copy.layerID;
		local off = offSpecOf[layerID];
		if (off == nil) then
			off = DebindUI.IsLayerOffSpec(layerID);
			offSpecOf[layerID] = off;
		end
		return off;
	end

	-- The layer axis goes by the layer alone: an action on a layer that is in play stays on the active side
	-- though its own condition never holds (2026-09-15, owner). The key axis lands on exactly one of its
	-- three, the arrival first because it keeps the key it was sent on.
	local function PassesFilters(copy)
		if (OffSpec(copy)) then
			if (not filters.inactiveLayer) then
				return false;
			end
		elseif (not filters.activeLayer) then
			return false;
		end
		if (copy.arrivalID ~= nil) then
			return filters.pending;
		elseif (copy.key ~= nil) then
			return filters.keyed;
		end
		return filters.unkeyed;
	end

	local function Has(text)
		return text ~= nil and text:lower():find(search, 1, true) ~= nil;
	end

	-- Whether the search finds nothing of this action: not its key as the reader reads it, not its name, and,
	-- for a search that starts with the sigil, not a switch of that whole name among those it names. The
	-- whole name where the rest match a piece of one, since `$burst` finding `$burst2` would be a list that
	-- cannot be trusted to be the switch asked for; no action name starts with the sigil. A stored switch
	-- name is lower case, which is why the lower-cased search can be compared with it.
	local missOf = {};
	function narrowing.Miss(copy)
		if (search == "") then
			return false;
		end
		local miss = missOf[copy];
		if (miss == nil) then
			miss = not (copy.key ~= nil and Has(Core.GetKeyDisplayText(copy.key)))
				and not Has((Core.NameAndIconForAction(copy)))
				and not (search:sub(1, 1) == "$" and Core.ActionNamesSwitch(copy, search));
			missOf[copy] = miss;
		end
		return miss;
	end

	-- A key group stands whole or not at all: every row says which one it beat, so a group thinned out would
	-- name a row that is not on screen. Any row passing the filters keeps it, and so does any row the search
	-- finds, whichever row passed.
	function narrowing.GroupStands(copies)
		local passes = false;
		for _, copy in ipairs(copies) do
			if (PassesFilters(copy)) then
				passes = true;
				break;
			end
		end
		if (not passes) then
			return false;
		end
		if (search == "") then
			return true;
		end
		for _, copy in ipairs(copies) do
			if (not narrowing.Miss(copy)) then
				return true;
			end
		end
		return false;
	end

	-- The actions with no key are not a group: nothing in them names a neighbour, so each stands alone.
	function narrowing.RowStands(copy)
		return PassesFilters(copy) and not narrowing.Miss(copy);
	end

	return narrowing;
end

local function LowerName(copy)
	local name = DebindUI.Core.NameAndIconForAction(copy);
	return name and name:lower() or "";
end

-- `copies` (the layer's, in the order it stores them) in the order `sort` asks, as a new array. Every order
-- ends in the stored place, since table.sort is not stable and two actions of one name are normal (the same
-- spell twice with different conditions): without it the rows would move between two draws.
--
-- "key" is the key list's own order, restricted to this layer and no more (owner, 2026-09-24): the groups
-- as the key list stands them, the actions of one key in the order they fire, then the actions with no key
-- by name. `everyAction` is the unnarrowed key list build, the one place the grouping is written.
function Narrowing.Order(copies, sort, everyAction)
	local entries = {};
	for i, copy in ipairs(copies) do
		local entry = { copy = copy, place = i };
		if (sort == "name") then
			entry.name = LowerName(copy);
		elseif (sort == "key") then
			if (copy.key ~= nil) then
				entry.at = everyAction.indexOf[everyAction.itemData[copy]];
			else
				entry.name = LowerName(copy);
			end
		end
		entries[i] = entry;
	end
	if (sort ~= "added") then
		table.sort(entries, function(lhs, rhs)
			if (sort == "key") then
				if ((lhs.at == nil) ~= (rhs.at == nil)) then
					return lhs.at ~= nil;
				end
				if (lhs.at ~= rhs.at) then
					return lhs.at < rhs.at;
				end
			end
			if (lhs.name ~= rhs.name) then
				return lhs.name < rhs.name;
			end
			return lhs.place < rhs.place;
		end);
	end
	local ordered = {};
	for i, entry in ipairs(entries) do
		ordered[i] = entry.copy;
	end
	return ordered;
end
