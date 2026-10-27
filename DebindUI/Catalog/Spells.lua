local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- Whether a book item is a lower rank of a spell the book holds a higher rank of. Only a client with
-- ranks has the call.
local function IsLowRank(slotIndex, bank)
	return Core.Client.SPELLS_HAVE_RANKS and C_SpellBook.IsSpellBookItemLowRank(slotIndex, bank) or false;
end

-- The class's line of the book. Camelot's book has no class line among its lines (one line per talent
-- tree, so its second line is a tree: Restoration for a druid, 69977); its own book borrows the class line
-- from GetClassSkillLineInfo, which only that client has (Camelot/SpellBook/Blizzard_SpellBookFrame.lua).
local function ClassSkillLine()
	if (C_SpellBook.GetClassSkillLineInfo) then
		return C_SpellBook.GetClassSkillLineInfo();
	end
	return C_SpellBook.GetSpellBookSkillLineInfo(Enum.SpellBookSkillLineIndex.Class);
end

-- A flyout row of its own, ahead of the spells inside it. Both are offered: a key on Call Pet's third
-- beast and a key on the whole Call Pet menu are different wishes, and the two entries do not hide each
-- other (the key holds the type). The client draws the tooltip from the book, so the slot and the bank ride
-- on the entry; they are no part of the action, and the whole catalog is built again when the book moves.
local function AddFlyoutEntry(entries, seen, flyoutID, isOffSpec, group, slotIndex, bank)
	local name, icon, isKnown, hasUsableSlot = Core.GetFlyoutNameAndIcon(flyoutID, isOffSpec);
	if (not name) then
		return;
	end
	-- Not learned is left out, but another specialization's flyout is unlearned as a whole and is the
	-- exception, as in AddFlyoutEntries. One that opens onto nothing is left out too (Call Pet with no tamed
	-- beast): its own icon comes up however empty the slots are, so the icon cannot tell.
	if ((not isKnown and not isOffSpec) or not hasUsableSlot) then
		return;
	end
	Sources.AddEntry(entries, seen, {
		type = Constants.FLYOUT,
		value = flyoutID,
		name = name,
		icon = icon,
		group = group,
		isOffSpec = isOffSpec or nil,
		spellBookSlot = slotIndex,
		spellBookBank = bank,
	});
end

-- A flyout is opened out: dropped whole, every spell inside it would be out of reach (Call Pet, the
-- inscriptions). A slot that is not known is skipped, except in another specialization's flyout, which is
-- unlearned as a whole. `isKnown` alone does not catch Call Pet's empty slots (one per stable slot, an
-- empty one still reads as learned): IsEmptyCallPetSlot alone is the test, and the casting side asks the
-- same one, so a slot the popup does not show never stands in this list.
local function AddFlyoutEntries(entries, seen, flyoutID, isOffSpec, group)
	local _, _, numSlots = Core.Client.FlyoutInfo(flyoutID);
	if (not numSlots) then
		return;
	end
	for slot = 1, numSlots do
		local spellID, overrideSpellID, isKnown = GetFlyoutSlotInfo(flyoutID, slot);
		if (spellID and (isKnown or isOffSpec) and not Core.IsEmptyCallPetSlot(spellID)) then
			local displayID = overrideSpellID or spellID;
			local info = C_Spell.GetSpellInfo(displayID);
			-- The passive test has to be here too: AddSpellBookItem's runs before this, on the flyout's own
			-- isPassive, which is always false.
			if (info and not C_Spell.IsSpellPassive(displayID)) then
				Sources.AddEntry(entries, seen, {
					type = Constants.SPELL,
					value = Core.ClimbBaseSpell(spellID),
					name = info.name,
					icon = info.iconID,
					subName = C_Spell.GetSpellSubtext(displayID),
					group = group,
					isOffSpec = isOffSpec or nil,
				});
			end
		end
	end
end

-- A spellbook item as an entry. Where the stored value is decided: the API names it by what the item is
-- (SpellBookItemInfo.actionID: the base spellID for a spell, the flyoutID for a flyout, a petActionID for a
-- pet item), and the last is no spell id.
local function AddSpellBookItem(entries, seen, slotIndex, bank, isOffSpec, group)
	local info = C_SpellBook.GetSpellBookItemInfo(slotIndex, bank);
	if (not info) then
		return;
	end
	local itemType = info.itemType;
	-- A spell not learned yet stays in, like another specialization's: it is in the book and not
	-- castable now, and setting a key at level 20 for the spell of level 40 costs nothing and works the
	-- moment it is learned. Blizzard's book draws both through one flag (Blizzard_SpellBookItem.lua).
	local isUnlearned = itemType == Enum.SpellBookItemType.FutureSpell;

	-- A passive is nothing to press, and no filter turns it on. `info.isPassive` is not enough: the field is
	-- documented as false for anything that is no spell, and a pet item is a PetAction, so every pet passive
	-- would pass. The spell id asked directly is what is left (Blizzard does the same in
	-- MainMenuBarMicroButtons.lua).
	if (info.isPassive or (info.spellID and C_Spell.IsSpellPassive(info.spellID))) then
		return;
	end

	if (itemType == Enum.SpellBookItemType.Flyout) then
		AddFlyoutEntry(entries, seen, info.actionID, isOffSpec, group, slotIndex, bank);
		AddFlyoutEntries(entries, seen, info.actionID, isOffSpec, group);
		return;
	end

	local value;
	if (itemType == Enum.SpellBookItemType.PetAction) then
		-- A pet spell goes by its spellID: the actionID is a petActionID with the family in its high
		-- bits (0x06000003), and stored as a spell it would show a name and do nothing when pressed.
		-- A pet command (no spellID) has that petActionID as its only handle, and runs as a secure slash
		-- command (Constants.PETACTION), not a spell. Only a command the core knows is offered, and
		-- only where the game registered its slash command (SLASH_<key>1): the table is ours and the
		-- game's versions differ, and a row that presses to nothing is the worst failure.
		if (not info.spellID) then
			local command = Core.GetPetActionCommandByActionID(info.actionID);
			if (command and Core.GetPetActionMacroText(command)) then
				Sources.AddEntry(entries, seen, {
					type = Constants.PETACTION,
					value = command,
					name = info.name,
					icon = info.iconID,
					group = L["PET"],
					-- Stored with the action: with no pet the book is empty and the name cannot be worked
					-- out again, and the profile's list is drawn without a pet.
					props = { name = info.name, icon = info.iconID },
				});
			end
			return;
		end
		value = Core.ClimbBaseSpell(info.spellID);
	else
		value = info.actionID;
	end

	-- Grey alone cannot say why a row is grey. Another specialization's has its heading, but an unlearned spell
	-- sits inside the class group with nothing to set it apart, so the level it comes at takes the subtitle
	-- line (the rank that would sit there is empty on a spell not learned). The book's other two cases get no
	-- text rather than a guess.
	local subName = info.subName;
	-- A rank is not shown (owner, 2026-10-01): a row adds the highest rank known, and a rank under it would
	-- say that rank is what gets added. The client gives a rank only as this text, and a digit is what tells
	-- it from "Racial" or "Passive" in any language (camelot, 70124).
	if (Core.Client.SPELLS_HAVE_RANKS and subName and subName:find("%d")) then
		subName = nil;
	end
	if (isUnlearned and not isOffSpec) then
		local levelLearned = C_SpellBook.GetSpellBookItemLevelLearned(slotIndex, bank);
		if (levelLearned and levelLearned > UnitLevel("player")) then
			subName = format(SPELLBOOK_AVAILABLE_AT, levelLearned);
		end
	end

	Sources.AddEntry(entries, seen, {
		type = Constants.SPELL,
		value = value,
		name = info.name,
		icon = info.iconID,
		subName = subName,
		group = group,
		isOffSpec = isOffSpec or nil,
		isUnlearned = isUnlearned or nil,
		-- Which of one name's rows DistinctByName keeps.
		isLowRank = IsLowRank(slotIndex, bank) or nil,
	});
end

-- The pet's bank is flat: no skill lines, slots 1 to n.
local function AddPetSpells(entries, seen)
	local numPetSpells = C_SpellBook.HasPetSpells();
	if (not numPetSpells) then
		return;
	end
	for slotIndex = 1, numPetSpells do
		AddSpellBookItem(entries, seen, slotIndex, Enum.SpellBookSpellBank.Pet, false, L["PET"]);
	end
end

-- The professions' own spells (Fishing, Find Minerals, Cooking), which no skill line holds: the client
-- keeps them past the lines, reached through GetProfessionInfo's offset as its own professions book reads
-- them (Blizzard_ProfessionsBook.lua). Walking the lines alone left a character who has learned Fishing
-- unable to find it (owner, 2026-10-01). Recipes are not among them. No subtitle (owner, 2026-10-01): the
-- book's is the profession's rank, which says nothing a key needs.
local function AddProfessionSpells(entries, seen)
	local first = #entries + 1;
	local professions = { GetProfessions() };
	for i = 1, select("#", GetProfessions()) do
		local index = professions[i];
		if (index) then
			local _, _, _, _, numSpells, spellOffset = GetProfessionInfo(index);
			for slot = spellOffset + 1, spellOffset + (numSpells or 0) do
				AddSpellBookItem(entries, seen, slot, Enum.SpellBookSpellBank.Player, false, TRADE_SKILLS);
			end
		end
	end
	for i = first, #entries do
		entries[i].subName, entries[i].searchSubName = nil, nil;
	end
end

-- Spells outside the book that a reader still wants, each one place's worth, so a list written by hand
-- and not a walk. It is the last group of the Spells tab and named "Everything Else": the name "Special" is
-- the other tab's, where it means the addon's own actions. A few are in the book on some characters
-- (Revive Battle Pets); the book is walked first and `seen` keeps the same spell out of two groups.
-- Sorted by name, this group only: the book's groups must not be, there the order is the skill lines and
-- they are the headings, but a hand-written list has no order of its own and an unsorted one would have
-- the reader look for a rule that is not there.
local REVIVE_BATTLE_PETS_SPELL_ID = 125439;
local SUMMON_RANDOM_FAVORITE_PET_SPELL_ID = 243819;
-- The random favourite mount is stored as mountID 0 (SummonByID(0)); its name and icon come from this spell
-- the way the rest of the addon resolves them.
local RANDOM_FAVORITE_MOUNT_SPELL_ID = 150544;

local function AddExtraSpellEntries(entries, seen)
	local group = L["SPELL_PICKER_GROUP_OTHERS"];
	local collected = {};

	local mountInfo = C_Spell.GetSpellInfo(RANDOM_FAVORITE_MOUNT_SPELL_ID);
	if (mountInfo) then
		Sources.AddEntry(collected, seen, {
			type = Constants.MOUNT,
			value = 0,
			name = mountInfo.name,
			icon = mountInfo.iconID,
			spellID = RANDOM_FAVORITE_MOUNT_SPELL_ID,
			group = group,
		});
	end

	-- The one-button helper is a different spell for every class and specialization, so it is asked.
	if (C_AssistedCombat and C_AssistedCombat.GetActionSpell) then
		Sources.AddSpellEntry(collected, seen, C_AssistedCombat.GetActionSpell(), group);
	end
	Sources.AddSpellEntry(collected, seen, REVIVE_BATTLE_PETS_SPELL_ID, group);
	Sources.AddSpellEntry(collected, seen, SUMMON_RANDOM_FAVORITE_PET_SPELL_ID, group);

	-- The types the specialization decides the spell of. They are no `spell` type but stand in this group
	-- (owner, 2026-09-23): the reader comes to this tab for a spell, the Special tab is for what is none,
	-- and the one-button helper already here is the same kind, a thing decided when the key is pressed. No
	-- value; the core names them.
	for _, actionType in ipairs(Core.SpecSpellPickerTypes) do
		Sources.AddEntry(collected, seen, {
			type = actionType,
			group = group,
			tooltipText = L["TYPE_" .. strupper(actionType) .. "_DESC"] .. "|n|n"
				.. format(L["TYPE_SPEC_RESOLVED_NONE_DESC"], L["CONDITION_SPELL_TO_CAST"]),
		});
	end

	table.sort(collected, Sources.ByName);
	for i = 1, #collected do
		entries[#entries + 1] = collected[i];
	end
end

-- The spells the reader added by id, last in the tab, and the row that adds one after them (owner,
-- 2026-10-01). The ids come from DebindUI.UserSpells.
--
-- Its own `seen`: a spell listed in another group is listed here too, because this is where the reader looks
-- for what they added.
--
-- No subtitle: on a client with ranks the subtext is the rank, and a row adds the spell by name at the
-- highest rank known.
--
-- The id is kept and added as it was typed (owner, 2026-10-01), neither climbed (ClimbBaseSpell) nor folded
-- to its first rank. Both lean on the book or the rank table, and a spell somebody adds by hand is most
-- likely in neither: it was missing from the list. So two ranks typed in are two rows.
--
-- The add row is the one entry that is not an action, so it skips AddEntry (which needs a type). It stands
-- with the group empty too, which keeps the heading on screen.
local function AddUserSpellEntries(entries)
	local group = L["SPELL_PICKER_GROUP_USER"];
	local seen, collected = {}, {};
	for spellID in pairs(DebindUI.UserSpells()) do
		local info = C_Spell.GetSpellInfo(spellID);
		if (info) then
			Sources.AddEntry(collected, seen, {
				type = Constants.SPELL,
				value = spellID,
				name = info.name,
				icon = info.iconID,
				group = group,
				userSpellID = spellID,
			});
		end
	end
	table.sort(collected, function(a, b)
		if (a.name ~= b.name) then
			return a.name < b.name;
		end
		return a.userSpellID < b.userSpellID;
	end);
	for i = 1, #collected do
		entries[#entries + 1] = collected[i];
	end
	entries[#entries + 1] = { isAddRow = true, name = L["SPELL_PICKER_ADD_SPELL_BY_ID"], group = group };
end

-- Nothing is sorted inside a skill line: the book's order is the line's, and sorting by name would scatter
-- what its heading holds together. Between lines General goes last. Enum.SpellBookSkillLineIndex is
-- General=1, Class=2, MainSpec=3, OffSpecStart=4, so the index order would put General first, and what a
-- reader comes for is usually a class spell, General being mounts and the hearthstone. The current book
-- puts the class first too. Result: class, active specialization, the other specializations, General, Pet,
-- Professions, Everything Else (owner, 2026-10-01: Professions after Pet). Another specialization's
-- heading says it is another's, so the rows do not repeat it where the rank would go.
local BuildClassSpells;
local function BuildPlayerSpells(entries)
	if (Core.CamelotSpells) then
		BuildClassSpells(entries);
		return;
	end
	local seen = {};
	local numSkillLines = C_SpellBook.GetNumSpellBookSkillLines() or 0;
	local generalIndex = Enum.SpellBookSkillLineIndex and Enum.SpellBookSkillLineIndex.General or 1;

	local function AddSkillLine(skillLineIndex)
		local skillLineInfo = C_SpellBook.GetSpellBookSkillLineInfo(skillLineIndex);
		if (not skillLineInfo or skillLineInfo.shouldHide) then
			return;
		end
		local isOffSpec = skillLineInfo.offSpecID ~= nil;
		local group = isOffSpec and format(L["INACTIVE_SPEC_LABEL"], skillLineInfo.name) or skillLineInfo.name;
		for slotIndex = skillLineInfo.itemIndexOffset + 1, skillLineInfo.itemIndexOffset + skillLineInfo.numSpellBookItems do
			AddSpellBookItem(entries, seen, slotIndex, Enum.SpellBookSpellBank.Player, isOffSpec, group);
		end
	end

	for skillLineIndex = 1, numSkillLines do
		if (skillLineIndex ~= generalIndex) then
			AddSkillLine(skillLineIndex);
		end
	end
	if (generalIndex <= numSkillLines) then
		AddSkillLine(generalIndex);
	end
	AddPetSpells(entries, seen);
	AddProfessionSpells(entries, seen);
	AddExtraSpellEntries(entries, seen);
	AddUserSpellEntries(entries);
end

-- One row per name (owner, 2026-10-01). Each rank is its own book item under one name, and a row adds the
-- spell by name at the highest rank known, so two would add the same thing. The one kept is the highest
-- rank, whose tooltip is what the row casts, in the place of the first.
local function DistinctByName(list)
	local at, out = {}, {};
	for i = 1, #list do
		local entry = list[i];
		local held = at[entry.name];
		if (not held) then
			out[#out + 1] = entry;
			at[entry.name] = #out;
		elseif (out[held].isLowRank and not entry.isLowRank) then
			out[held] = entry;
		end
	end
	for i = 1, #list do
		list[i] = out[i];
	end
end

-- Which of two values one spell is offered with wins: below 0 for `a`, above 0 for `b`, 0 for neither. A
-- value is a level (number) or where the spell comes from (string). Where it comes from beats a level:
-- the generated table lists a talent spell's higher ranks with a level, and none can be learned before the
-- talent is taken (owner, 2026-10-01). Of two levels, the lower: the rank the character reaches first.
local function CompareUnlearnedValue(a, b)
	local aSource, bSource = type(a) == "string", type(b) == "string";
	if (aSource ~= bSource) then
		return aSource and -1 or 1;
	end
	if (aSource or a == b) then
		return 0;
	end
	return a < b and -1 or 1;
end

-- The generated table's first ranks for one class and every class's (ClassSpells_Camelot.lua), as
-- spellID -> value. Walked once, the first time the list is built: the table is fixed at load and a
-- character's class does not change in a session, so nothing can make it stale.
local unlearned, unlearnedFor;
local function UnlearnedSpellCandidates(classFile)
	if (unlearnedFor ~= classFile) then
		unlearned, unlearnedFor = {}, classFile;
		for spellID, entry in pairs(Core.CamelotSpells) do
			if (type(entry) == "table" and (entry.classes == nil or entry.classes[classFile])) then
				unlearned[spellID] = entry[1];
			end
		end
	end
	return unlearned;
end

-- What the book does not hold yet, after what it does in the group it would be learned into (owner,
-- 2026-10-01), where the book holds only what is learned: the generated table's first ranks and the talent
-- tree. `rows` is { class, pet, profession }, each a list the learned rows are already in; a candidate
-- whose value names one of those as where it comes from goes there, any other the class. `groups` has the
-- heading of each of those lists, under the same keys. `inBook` is every name the book holds, in any group.
--
-- By name and not by id, both ways: a candidate is a first rank and the book holds the highest known, so the
-- two share no id and `seen` would let it through. One name is one row, under the id with the lowest level:
-- a spell goes out by name and casts the highest rank known (SpecSpells_Camelot.lua), so which rank's id
-- is stored does not reach the cast.
local function AddUnlearnedSpellEntries(rows, groups, seen, inBook)
	local byName = {};
	local function Consider(spellID, from)
		local info = C_Spell.GetSpellInfo(spellID);
		if (not info or inBook[info.name] or C_Spell.IsSpellPassive(spellID)) then
			return;
		end
		local held = byName[info.name];
		if (held) then
			local order = CompareUnlearnedValue(from, held.from);
			-- The id breaks a tie so two reads of the same candidates keep the same one.
			if (order > 0 or (order == 0 and spellID > held.value)) then
				return;
			end
		end
		byName[info.name] = {
			type = Constants.SPELL,
			value = spellID,
			name = info.name,
			icon = info.iconID,
			from = from,
			isUnlearned = true,
		};
	end

	local _, classFile = UnitClass("player");
	for spellID, from in pairs(UnlearnedSpellCandidates(classFile)) do
		Consider(spellID, from);
	end
	-- The tree the walk for [known:] reads, taken or not: a talent's spell is in the book only once taken.
	for spellID in pairs(Core.Spells.GetTalentSpellIDs() or {}) do
		Consider(spellID, "talent");
	end

	local collected = {};
	for _, entry in pairs(byName) do
		collected[#collected + 1] = entry;
	end
	table.sort(collected, Sources.ByName);

	local subtitles = { talent = TALENT };
	for i = 1, #collected do
		local entry = collected[i];
		if (type(entry.from) == "string") then
			entry.subName = subtitles[entry.from];
		elseif (entry.from > 0) then
			-- Even at or below the character's level, unlike retail's FutureSpell: there a spell is learned
			-- on reaching its level, here it waits at a trainer.
			entry.subName = format(SPELLBOOK_AVAILABLE_AT, entry.from);
		end
		local where = rows[entry.from] and entry.from or "class";
		entry.from = nil;
		entry.group = groups[where];
		Sources.AddEntry(rows[where], seen, entry);
	end
end

-- Where the book holds only what is learned, the class is one group: every line but General goes under
-- the class's name (owner, 2026-10-01), since the lines are the talent trees and a spell learned from a
-- trainer sits in one whatever the reader's talents are. Each group's unlearned rows follow its learned
-- ones: class, General, Pet, Professions, Everything Else. The class rows are sorted by name: each line
-- comes sorted from the client, and run one after another they would make three runs under one heading.
function BuildClassSpells(entries)
	local seen = {};
	local bank = Enum.SpellBookSpellBank.Player;
	local generalIndex = Enum.SpellBookSkillLineIndex.General;
	local rows = { class = {}, pet = {}, profession = {} };
	local general = {};
	local classLine = ClassSkillLine();
	local groups = { class = classLine and classLine.name or UnitClass("player"), pet = L["PET"], profession = TRADE_SKILLS };

	for skillLineIndex = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
		local skillLineInfo = C_SpellBook.GetSpellBookSkillLineInfo(skillLineIndex);
		if (skillLineInfo and not skillLineInfo.shouldHide) then
			local isGeneral = skillLineIndex == generalIndex;
			local list, group = general, skillLineInfo.name;
			if (not isGeneral) then
				list, group = rows.class, groups.class;
			end
			for slotIndex = skillLineInfo.itemIndexOffset + 1, skillLineInfo.itemIndexOffset + skillLineInfo.numSpellBookItems do
				AddSpellBookItem(list, seen, slotIndex, bank, false, group);
			end
		end
	end
	AddPetSpells(rows.pet, seen);
	AddProfessionSpells(rows.profession, seen);
	for _, list in ipairs({ rows.class, general, rows.pet, rows.profession }) do
		DistinctByName(list);
	end
	table.sort(rows.class, Sources.ByName);

	local inBook = {};
	for _, list in ipairs({ rows.class, general, rows.pet, rows.profession }) do
		for i = 1, #list do
			if (list[i].type == Constants.SPELL) then
				inBook[list[i].name] = true;
			end
		end
	end
	AddUnlearnedSpellEntries(rows, groups, seen, inBook);

	for _, list in ipairs({ rows.class, general, rows.pet, rows.profession }) do
		for i = 1, #list do
			entries[#entries + 1] = list[i];
		end
	end
	AddExtraSpellEntries(entries, seen);
	AddUserSpellEntries(entries);
end

Sources.Register({
	key = "spell",
	source = "spellbook",
	-- Plural, as a tab holding a collection is. Not TYPE_SPELL: that is the type's name, singular, for a
	-- detail saying "this action is a Spell"; sharing the key once made the tab row read "Spell / Macro /
	-- Mounts / Toys".
	label = L["SPELL_PICKER_TAB_SPELL"],
	filters = { "offSpec" },
	Build = BuildPlayerSpells,
});
