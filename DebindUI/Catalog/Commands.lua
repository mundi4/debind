local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- The game's own key binding commands and nothing else (owner, 2026-10-10): the key is handed to WoW
-- for that command. What Debind does with the press itself, targeting and pressing a bar button
-- included, is on the Special tab, so the tab says who handles the press.

-- The client's own order (GetNumBindings) puts the action bars first and the most used, movement and the
-- interface, far down. These go first; any heading not listed follows in the client's order, and a heading
-- with nothing under it is not drawn. Written as global names: a table of the localised values would be cut
-- short by ipairs at the first nil.
local PREFERRED_BINDING_HEADERS = {
	"BINDING_HEADER_MOVEMENT",
	"BINDING_HEADER_INTERFACE",
	"BINDING_HEADER_CHAT",
	"BINDING_HEADER_TARGETING",
	"BINDING_HEADER_RAID_TARGET",
	"BINDING_HEADER_VEHICLE",
	"BINDING_HEADER_CAMERA",
	"BINDING_HEADER_MISC",
};

-- The heading as the client's own key bindings panel resolves it (GetBindingCategoryName in
-- Blizzard_SettingsDefinitions_Frame/Keybindings.lua): the category names a global and that global's string
-- is the heading; where it answers no string the category is the heading itself. A binding with no category
-- is filed under the addon's folder name there, here under "Other". `type` and not a truth test: an addon
-- that ships its namespace table under its own name once came back as a heading.
local function HeadingOf(category)
	if (not category) then
		return BINDING_HEADER_OTHER;
	elseif (type(_G[category]) == "string") then
		return _G[category];
	end
	return category;
end

local function BuildBindingCommands(entries)
	local seen = {};
	local order, buckets = {}, {};
	local function Bucket(group)
		local bucket = buckets[group];
		if (not bucket) then
			bucket = {};
			buckets[group] = bucket;
			order[#order + 1] = group;
		end
		return bucket;
	end
	for _, key in ipairs(PREFERRED_BINDING_HEADERS) do
		if (_G[key]) then
			Bucket(_G[key]);
		end
	end
	for bindingIndex = 1, GetNumBindings() do
		local action, category = GetBinding(bindingIndex);
		-- HEADER_* is a divider in the client's list. A command the client names nothing for is left out: the
		-- core's name for it is the command string, right for an action already bound and here only a
		-- row reading "MOVEFORWARD".
		if (action and strsub(action, 1, 6) ~= "HEADER" and _G["BINDING_NAME_" .. action]) then
			local bucket = Bucket(HeadingOf(category));
			bucket[#bucket + 1] = { type = Constants.COMMAND, value = action, tooltipText = L["TYPE_COMMAND_DESC"] };
		end
	end
	for _, group in ipairs(order) do
		local bucket = buckets[group];
		for i = 1, #bucket do
			bucket[i].group = group;
			Sources.AddEntry(entries, seen, bucket[i]);
		end
	end
end

-- Always there: the client's binding list does not depend on the character.
Sources.Register({
	key = "command",
	source = "command",
	label = L["SPELL_PICKER_TAB_COMMAND"],
	Build = BuildBindingCommands,
});
