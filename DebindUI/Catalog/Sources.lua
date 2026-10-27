local _, DebindUI = ...;

-- What the catalog can offer: one source per tab, each building its entries from the client (the
-- spellbook, macros, bags, the mount journal, the key bindings). It lives outside Model/ because it reads
-- client globals, which Model/ may not (tools/check-model.js); the model calls Entries as an input and
-- takes the game events that move a source as facts (CatalogSourceChanged).
--
-- An entry is a plain table:
--   type, value, props   what the action it adds is made of; this and nothing else is written (EntryOf)
--   name, icon           what the row draws. Not stored
--   subName              a rank, a level, a family; nil when there is none, never ""
--   group                the heading; every entry has one (AddEntry refuses one without). Entries with
--                        the same group stand together, in the order the group first appeared
--   spellID              the tooltip's spell, for a type whose value is no spell id (a mount)
--   spellBookSlot/Bank   the tooltip of a flyout, which the client draws from the book
--   tooltipText/Title    for a type the client has no tooltip for: a macro's body, what an addon type does
--   helpPage             the help page the (i) on the group's heading leads to. Every entry of a group names
--                        the same page or none does: the heading takes the first entry's, and the entries it
--                        is taken from are the ones a search and the filters leave
--   isOffSpec            another specialization's spell
--   isUnlearned          a spell not learned yet (FutureSpell); dimmed like isOffSpec, no filter hides it
--   isFavorite           true/false for a mount or toy; nil for what has no such thing, so that the
--                        favourites filter leaves it alone
--   searchName, searchSubName   lower-cased for the search
-- **The value stored for a spell is the base id and the row draws the override**: stored, the
-- override would be a dead id after the talents change (NameAndIconForAction resolves base -> override
-- when it draws).
local CatalogSources = {};
DebindUI.CatalogSources = CatalogSources;

local Core = DebindUI.Core;

-- The tabs, in the order the sources were registered (the order of the TOC): a tab's place does not
-- follow whether its source has anything today. A source is { key, source, label, filters, IsAvailable,
-- EmptyText, Build(entries) }. `source` is the name the events that move it are filed under
-- (Frames/Catalog.lua) and the model's counter for it (Model/Catalog.lua); IsAvailable has to answer
-- without building the list, and is absent for a tab that is always there.
CatalogSources.tabs = {};
CatalogSources.byKey = {};

function CatalogSources.Register(def)
	if (CatalogSources.byKey[def.key]) then
		error("DebindUI: two catalog tabs named " .. def.key, 2);
	end
	CatalogSources.byKey[def.key] = def;
	CatalogSources.tabs[#CatalogSources.tabs + 1] = def;
end

-- Which source each game event moves; the catalog window registers these while it is up
-- (Frames/Catalog.lua). The WoW Bindings and Special tabs are lists written by hand and no event moves them.
-- A value has to be the `source` of a tab: a name that is not one raises where the fact is handled
-- (CatalogSourceChanged), and the spec holds this table against the tabs.
-- BAG_UPDATE_DELAYED and not BAG_UPDATE: the first comes once after a burst of moves settles, the second
-- once per bag moved, and a list that is built whole listens to the quiet one.
CatalogSources.EVENT_SOURCES = {
	SPELLS_CHANGED = "spellbook",
	ACTIVE_TALENT_GROUP_CHANGED = "spellbook",
	TRAIT_CONFIG_UPDATED = "spellbook",
	UPDATE_MACROS = "macro",
	NEW_MOUNT_ADDED = "collectible",
	MOUNT_JOURNAL_SEARCH_UPDATED = "collectible",
	NEW_TOY_ADDED = "collectible",
	TOYS_UPDATED = "collectible",
	BAG_UPDATE_DELAYED = "item",
};

function CatalogSources.IsAvailable(key)
	local def = CatalogSources.byKey[key];
	return def ~= nil and (def.IsAvailable == nil or def.IsAvailable() and true or false);
end

-- The entries of one tab, built from the client now. The model keeps them (Model/Catalog.lua).
function CatalogSources.Build(key)
	local entries = {};
	CatalogSources.byKey[key].Build(entries);
	return entries;
end

-- What the action a row adds is written from, and nothing else of the row: the core takes a closed set
-- (CheckEntry) and a name or a subtitle on it would be refused.
function CatalogSources.EntryOf(entry)
	return { type = entry.type, value = entry.value, props = entry.props };
end

-- What makes two entries one thing. The same thing can come twice (a spell is on two skill lines), and a tab
-- with several types mixes values, so the key holds the type; a unit is part of it, because the targeting
-- types have no value and only the unit tells their rows apart. A build later is new tables for the same
-- things, which is how a press on a row of the build before is found again.
function CatalogSources.KeyOf(entry)
	local key = entry.type .. ":" .. tostring(entry.value);
	if (entry.props and entry.props.unit) then
		key = key .. ":" .. entry.props.unit;
	end
	return key;
end

-- One entry into a tab, once.
--
-- An entry that brings no name or icon asks the core for the action it would become: the commands, the
-- slots, the addon's own types name themselves in one place (NameAndIconForEntry). The name the entry
-- brings is kept: the targeting types give their unit's name and the core answers the type's alone.
-- "?" is the core's mark for a name it could not resolve, which is right for an action already bound and
-- wrong here: a row reading "?" would add a real action.
function CatalogSources.AddEntry(entries, seen, entry)
	if (entry.group == nil) then
		error("DebindUI: a catalog entry with no group: " .. tostring(entry.type) .. ":" .. tostring(entry.value), 2);
	end
	if (not entry.name or not entry.icon) then
		local _, icon, bareName = Core.NameAndIconForEntry(CatalogSources.EntryOf(entry));
		if (not entry.name and bareName and bareName ~= "?") then
			entry.name = bareName;
		end
		entry.icon = entry.icon or icon;
	end
	if (not entry.name) then
		return;
	end
	local key = CatalogSources.KeyOf(entry);
	if (seen[key]) then
		return;
	end
	seen[key] = true;
	if (entry.subName == "") then
		entry.subName = nil;
	end
	entry.searchName = entry.name:lower();
	entry.searchSubName = entry.subName and entry.subName:lower() or nil;
	entries[#entries + 1] = entry;
end

-- A spell by id, as a row; nothing for an id the client has no spell for.
function CatalogSources.AddSpellEntry(entries, seen, spellID, group)
	if (not spellID) then
		return;
	end
	local info = C_Spell.GetSpellInfo(spellID);
	if (not info) then
		return;
	end
	CatalogSources.AddEntry(entries, seen, {
		type = Core.Constants.SPELL,
		value = Core.ClimbBaseSpell(spellID),
		name = info.name,
		icon = info.iconID,
		subName = C_Spell.GetSpellSubtext(spellID),
		group = group,
	});
end

local function ByName(a, b)
	return a.name < b.name;
end
CatalogSources.ByName = ByName;
