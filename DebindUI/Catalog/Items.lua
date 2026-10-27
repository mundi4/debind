local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- Every equipment slot, empty ones included: the action uses whatever is worn in the slot, so a key can
-- be set on the cloak slot before a cloak is put on. Name and icon are the core's (NameAndIconForEntry),
-- asked once when the list is built (AddEntry). No event rebuilds the list for a swap of what is worn, so
-- the picture of a slot follows it the next time the list is built.
local function BuildEquipSlots(entries, seen)
	local group = L["SPELL_PICKER_GROUP_EQUIPPED"];
	for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
		Sources.AddEntry(entries, seen, {
			type = Constants.USESLOT,
			value = slot,
			group = group,
			tooltipText = L["TYPE_USESLOT_DESC"],
		});
	end
end

-- What is in the bags (backpack to reagent bag, not the bank) and is used by pressing it. `GetItemSpell`
-- alone is not that: a recipe gives the spell it teaches and equipment its worn effect. The usable ones
-- are those whose spell is not passive; the tooltip lines (ItemSpellTriggerOnUse) would say it directly
-- but cost one tooltip per bag item. One row per item id, however many stacks. Bag order means nothing
-- and moves when the reader moves an item, so the rows are sorted by name.
local function BuildBagItems(entries, seen)
	local group = L["SPELL_PICKER_GROUP_INVENTORY"];
	local collected, counted = {}, {};
	for bag = Enum.BagIndex.Backpack, Enum.BagIndex.ReagentBag do
		for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
			local itemID = C_Container.GetContainerItemID(bag, slot);
			if (itemID and not counted[itemID]) then
				counted[itemID] = true;
				local _, spellID = C_Item.GetItemSpell(itemID);
				if (spellID and not C_Spell.IsSpellPassive(spellID)) then
					local name = C_Item.GetItemNameByID(itemID);
					if (name) then
						collected[#collected + 1] = {
							type = Constants.ITEM,
							value = itemID,
							name = name,
							icon = C_Item.GetItemIconByID(itemID),
							group = group,
						};
					end
				end
			end
		end
	end
	table.sort(collected, Sources.ByName);
	for i = 1, #collected do
		Sources.AddEntry(entries, seen, collected[i]);
	end
end

-- The tab is always there: the nineteen equipment slots do not depend on the character.
Sources.Register({
	key = "item",
	source = "item",
	label = L["SPELL_PICKER_TAB_ITEM"],
	Build = function(entries)
		local seen = {};
		BuildEquipSlots(entries, seen);
		BuildBagItems(entries, seen);
	end,
});
