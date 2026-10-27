local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- What Debind does with the press itself (owner, 2026-10-10): targeting, custom targets, the unit menu,
-- world markers, setting a switch, handing the key back or taking it for nothing, and pressing a bar
-- button. The WoW Bindings tab has the commands WoW runs; spells outside the book (the random favourite
-- mount and the like) are on the Spells tab, in its last group.
--
-- Every row carries a tooltip body: a spell or a mount explains itself, "Custom Target 1" says nothing
-- to someone new. The body is the type's own TYPE_*_DESC, the sentence the menu uses, so the two cannot drift.

-- One row per unit under the type's name. The name is the unit's: the core names the type alone, and
-- thirteen rows would read the same. A pair the type cannot take (the unit menu on the hovered frame) is
-- left out, by the core's own rule (EntryTakesUnit). Only the tooltip title carries the type again: the
-- row has the unit alone, the heading says the type, and a tooltip stands away from the heading.
local function AddUnitRows(entries, seen, actionType)
	local typeName = Core.BINDING_TYPE_NAMES[actionType];
	local labels = DebindUI.ActionText.UNIT_LABELS;
	for _, unit in ipairs(Core.SORTED_UNIT_LIST) do
		local label = labels[unit];
		if (label and Core.EntryTakesUnit({ type = actionType }, unit)) then
			Sources.AddEntry(entries, seen, {
				type = actionType,
				name = label.name,
				group = typeName,
				tooltipTitle = format(L["BINDING_TITLE"], typeName, label.name),
				tooltipText = label.tooltipTitle,
				props = { unit = unit },
			});
		end
	end
end

local function BuildSpecialActions(entries)
	local seen = {};
	local names = Core.BINDING_TYPE_NAMES;

	for i = 1, 2 do
		Sources.AddEntry(entries, seen, {
			type = Constants.SETCUSTOM,
			value = i,
			group = names[Constants.SETCUSTOM],
			tooltipText = L["TYPE_SETCUSTOM_DESC"],
			helpPage = "custom-target",
		});
	end

	-- Setting a switch: one row, and it names no switch. It adds an action with no switch, which starts
	-- marked as having none and binds nothing until the reader picks one in its menu. Toggle is the verb
	-- because it is the only one that finishes on one key; on and off take two.
	Sources.AddEntry(entries, seen, {
		type = Constants.SETSWITCH_TOGGLE,
		group = names[Constants.SETSWITCH_TOGGLE],
		tooltipText = L["TYPE_SETSWITCH_DESC"],
		helpPage = "switches",
	});

	Sources.AddEntry(entries, seen, {
		type = Constants.GIVEBACK,
		group = OTHER,
		tooltipText = L["TYPE_GIVEBACK_DESC"],
	});

	-- Taking a key and doing nothing with it. It stores no value; what makes it worth a row is the
	-- conditions that go on afterwards, which turn it into "not in this case".
	Sources.AddEntry(entries, seen, {
		type = Constants.BLOCK,
		group = OTHER,
		tooltipText = L["TYPE_BLOCK_DESC"],
	});

	AddUnitRows(entries, seen, Constants.TARGET);
	AddUnitRows(entries, seen, Constants.FOCUS);
	AddUnitRows(entries, seen, Constants.TOGGLEMENU);

	-- Not the game's BINDING_HEADER_RAID_TARGET: that puts an icon on a target, these are the markers on
	-- the ground.
	local markerGroup = names[Constants.WORLDMARKER];
	for i = 1, NUM_WORLD_RAID_MARKERS do
		Sources.AddEntry(entries, seen, {
			type = Constants.WORLDMARKER,
			value = WORLD_RAID_MARKER_ORDER[i],
			group = markerGroup,
		});
	end

	-- Walked in the client's binding order and not over ACTION_BUTTON_COMMANDS, a hash that would scramble
	-- the bars. A command the client names nothing for is left out, as on the WoW Bindings tab.
	local buttonGroup = names[Constants.ACTIONBUTTON];
	for bindingIndex = 1, GetNumBindings() do
		local action = GetBinding(bindingIndex);
		if (action and Constants.ACTION_BUTTON_COMMANDS[action] and _G["BINDING_NAME_" .. action]) then
			Sources.AddEntry(entries, seen, {
				type = Constants.ACTIONBUTTON,
				value = action,
				group = buttonGroup,
			});
		end
	end
end

-- Last: the tabs before it are what the reader already has. Always there, since these are the addon's own.
Sources.Register({
	key = "special",
	source = "special",
	label = L["SPELL_PICKER_TAB_SPECIAL"],
	Build = BuildSpecialActions,
});
