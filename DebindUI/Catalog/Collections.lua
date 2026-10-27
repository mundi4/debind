local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- Favourites first, under a heading of their own. The headings carry the kind, because mounts and toys
-- share a tab and two plain "Favorites" would read as one group continued. The journal's order means
-- nothing, so the rows are sorted by name.
local function EmitCollected(entries, seen, collected, favoriteGroup, otherGroup)
	table.sort(collected, function(a, b)
		if (a.isFavorite ~= b.isFavorite) then
			return a.isFavorite;
		end
		return a.name < b.name;
	end);
	for i = 1, #collected do
		local entry = collected[i];
		entry.group = entry.isFavorite and favoriteGroup or otherGroup;
		Sources.AddEntry(entries, seen, entry);
	end
end

-- Every mount collected and not hidden on this character. Hundreds are fine: the list is virtualised and
-- the search is how one is found. The value stored is the mount id, the tooltip is the mount's spell.
local function BuildMounts(entries, seen)
	local mountIDs = C_MountJournal.GetMountIDs();
	if (not mountIDs) then
		return;
	end
	local collected = {};
	for i = 1, #mountIDs do
		local mountID = mountIDs[i];
		local name, spellID, icon, _, _, _, isFavorite, _, _, shouldHideOnChar, isCollected =
			C_MountJournal.GetMountInfoByID(mountID);
		if (name and isCollected and not shouldHideOnChar) then
			collected[#collected + 1] = {
				type = Constants.MOUNT,
				value = mountID,
				name = name,
				icon = icon,
				spellID = spellID,
				isFavorite = isFavorite and true or false,
			};
		end
	end
	EmitCollected(entries, seen, collected, L["SPELL_PICKER_GROUP_FAVORITE_MOUNTS"], L["SPELL_PICKER_GROUP_MOUNTS"]);
end

-- A toy is an item. The Toy Box's own filters are read as they stand: the list it indexes is already
-- through them, and getting around that would mean switching them off and on again in Blizzard's window.
local function BuildToys(entries, seen)
	local collected = {};
	for index = 1, (C_ToyBox.GetNumFilteredToys() or 0) do
		local itemID = C_ToyBox.GetToyFromIndex(index);
		if (itemID and itemID > 0 and PlayerHasToy(itemID)) then
			local _, name, icon = C_ToyBox.GetToyInfo(itemID);
			if (name) then
				collected[#collected + 1] = {
					type = Constants.ITEM,
					value = itemID,
					name = name,
					icon = icon,
					isFavorite = C_ToyBox.GetIsFavorite(itemID) and true or false,
				};
			end
		end
	end
	EmitCollected(entries, seen, collected, L["SPELL_PICKER_GROUP_FAVORITE_TOYS"], L["SPELL_PICKER_GROUP_TOYS"]);
end

Sources.Register({
	key = "collectible",
	source = "collectible",
	label = L["SPELL_PICKER_TAB_COLLECTIBLE"],
	filters = { "favorites" },
	-- Never hidden. Every toy count the client offers goes through the Toy Box's own filter, so a reader who
	-- set it to show uncollected toys only gets 0; hiding the tab for that would leave no way to their
	-- toys from here, since this window cannot clear another window's filter. Mounts are not counted
	-- either: toys can remain with no mounts.
	EmptyText = function()
		return format(L["SPELL_PICKER_EMPTY_COLLECTIBLE"], L["SPELL_PICKER_ONLY_FAVORITES"], TOY_BOX);
	end,
	Build = function(entries)
		local seen = {};
		BuildMounts(entries, seen);
		BuildToys(entries, seen);
	end,
});
