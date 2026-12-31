local _, DebindPrivate = ...;

--- **What an action is called and what it looks like.** One resolver, because one action is named
--- in several places that must not disagree about it, and one of them is the core's own: the label
--- `MacroTextEntryOf` keeps.

local Constants              = DebindPrivate.Constants;
local LLL                    = DebindPrivate.L;

local luatype                = type;
local format                 = string.format;
local GetSpellNameAndIconID  = DebindPrivate.GetSpellNameAndIconID;

--- One equipment slot's **name and empty-slot picture**, `INVSLOT_HEAD`..`INVSLOT_TABARD`.
---
--- The name is the game's: `GetInventorySlotInfoForInvSlot` gives the frame name ("HeadSlot"), and
--- that name in capitals is the global holding the locale's word (`HEADSLOT`), which is how the
--- character frame labels its own slots.
---
--- **A name two slots share gets a number.** `TRINKET0SLOT` and `TRINKET1SLOT` are both "Trinket",
--- and so are the two fingers. The character frame tells them apart by where they sit; a list has
--- nothing that does, and the game has no numbered string of its own. Only a name that comes up
--- twice is numbered, so the number goes away by itself the day the game names the two apart.
local EquipSlotFacts;
do
	local facts;

	local function build()
		facts = {};
		local nameCount = {};

		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			local _, texture, _, frameName = C_PaperDollInfo.GetInventorySlotInfoForInvSlot(slot);
			local name = frameName and _G[strupper(frameName)];
			facts[slot] = { name = name, texture = texture };
			if (name) then
				nameCount[name] = (nameCount[name] or 0) + 1;
			end
		end

		local numbered = {};
		for slot = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
			local entry = facts[slot];
			local name = entry.name;
			if (name and nameCount[name] > 1) then
				numbered[name] = (numbered[name] or 0) + 1;
				entry.name = format(LLL["USESLOT_NUMBERED"], name, numbered[name]);
			end
		end
	end

	--- **Built on the first question.** When this file is read `_G["HEADSLOT"]` may not be there yet,
	--- and a table built then keeps every name nil.
	function EquipSlotFacts(slot)
		if (not facts) then
			build();
		end
		local entry = facts[slot];
		if (not entry) then
			return nil, nil;
		end
		return entry.name, entry.texture;
	end
end

local QUESTION_MARK_ICON_NUM = Constants.QUESTION_MARK_ICON;

--- The longest old type or value a broken action's name carries. A name is one line, and what a
--- broken action held can be a whole macro body.
local FORMER_MAX_CHARS       = 48;

local BINDING_TYPE_NAMES   = {
	[Constants.SPELL] = LLL["TYPE_SPELL"],
	[Constants.ITEM] = LLL["TYPE_ITEM"],
	[Constants.USESLOT] = LLL["TYPE_USESLOT"],
	[Constants.MACRO] = LLL["TYPE_MACRO"],
	[Constants.MACROTEXT] = LLL["TYPE_MACROTEXT"],
	[Constants.MOUNT] = LLL["TYPE_MOUNT"],
	[Constants.PETACTION] = LLL["TYPE_PETACTION"],
	[Constants.FLYOUT] = LLL["TYPE_FLYOUT"],
	[Constants.TARGET] = LLL["TYPE_TARGET"],
	[Constants.FOCUS] = LLL["TYPE_FOCUS"],
	[Constants.TOGGLEMENU] = LLL["TYPE_TOGGLEMENU"],
	[Constants.DISPEL] = LLL["TYPE_DISPEL"],
	[Constants.DISPEL2] = LLL["TYPE_DISPEL2"],
	[Constants.RAIDBUFF] = LLL["TYPE_RAIDBUFF"],
	[Constants.RESURRECT] = LLL["TYPE_RESURRECT"],
	[Constants.COMMAND] = LLL["TYPE_COMMAND"],
	[Constants.ACTIONBUTTON] = LLL["TYPE_ACTIONBUTTON"],
	[Constants.WORLDMARKER] = LLL["TYPE_WORLDMARKER"],
	[Constants.SETCUSTOM] = LLL["TYPE_SETCUSTOM"],
	-- **Three types, one answer.** Turning a switch on, off or over are all setting one. It is never
	-- printed beside the name: the `SETSWITCH_MODES` branch below raises `skipTypeName`.
	[Constants.SETSWITCH_ON] = LLL["TYPE_SETSWITCH"],
	[Constants.SETSWITCH_OFF] = LLL["TYPE_SETSWITCH"],
	[Constants.SETSWITCH_TOGGLE] = LLL["TYPE_SETSWITCH"],
	[Constants.GIVEBACK] = LLL["TYPE_GIVEBACK"],
	[Constants.BLOCK] = LLL["TYPE_BLOCK"],
	[Constants.INVALID] = LLL["TYPE_INVALID"],
};

--- The name of each type, for the door (`UI.lua`): DebindUI heads its catalog groups with them.
DebindPrivate.BINDING_TYPE_NAMES = BINDING_TYPE_NAMES;

--- **The game events after which `NameAndIconForAction` may answer something else for an action of
--- this type**, with nothing written to the profile; `false` where no event moves it. A value the client
--- loads only on request (an item's name, a held rank's subtext) does not change but arrives, and is
--- not here: whoever shows it asks for the load and is told when it is there (DebindUI's row,
--- `Frames/Templates.lua`). Kept here because the branches below are what decide it. Every stored
--- action's type is in `VALUE_SHAPES` (`SanitizeAction` turns any other into `INVALID`), and
--- `names_spec` holds a row for each. Nothing in the core registers these: a window showing names
--- does, while it is up (DebindUI's `Frames/Window.lua`), and it registers every row's events
--- together (`NAME_AND_ICON_EVENT_LIST`) whatever it shows. A row says which events move that type; it
--- does not narrow which rows are asked again.
---
--- The spell book's rows: what moves the overrides, the name index `ResolveBaseSpell` reads, and what
--- `SpecSpells.SpellForType` measures as known. `SPELLS_CHANGED` is what Blizzard's spell book
--- refreshes on while it is up; the rest are events the core rebuilds on (`Events.lua`), taken
--- unfiltered here: the core rebuilds on `TRAIT_CONFIG_UPDATED` only for the active configuration, and
--- another one (a profession's) costs a window that is up one more pass over the rows on screen.
local SPELL_BOOK_EVENTS = {
	"SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "PLAYER_PVP_TALENT_UPDATE",
	"ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "PLAYER_LEVEL_UP", "LEARNED_SPELL_IN_SKILL_LINE",
};

local SPELL_EVENTS = { "SPELL_UPDATE_ICON", "UPDATE_SHAPESHIFT_FORM" };
for _, event in ipairs(SPELL_BOOK_EVENTS) do
	SPELL_EVENTS[#SPELL_EVENTS + 1] = event;
end

DebindPrivate.NAME_AND_ICON_EVENTS = {
	-- An aura's override (`SPELL_UPDATE_ICON`, as Blizzard's action button reads it) and a form's
	-- icon (`UPDATE_SHAPESHIFT_FORM`, as its spell book item reads it) move with no spell book change.
	[Constants.SPELL] = SPELL_EVENTS,
	-- Its name arrives rather than changes. Its events come for every item the client loads anywhere.
	[Constants.ITEM] = false,
	[Constants.USESLOT] = { "PLAYER_EQUIPMENT_CHANGED" },
	[Constants.MACRO] = { "UPDATE_MACROS" },
	[Constants.MACROTEXT] = false,
	[Constants.MOUNT] = false,
	[Constants.PETACTION] = false,
	-- The icon from the book is swept again on `SPELLS_CHANGED` (`Flyout.lua`). The one borrowed from a
	-- slot follows the slots (`SPELL_FLYOUT_UPDATE`, which `Flyout.lua` rebuilds them on), the slot's
	-- override (`SPELL_UPDATE_ICON`) and the stable's empty slots.
	[Constants.FLYOUT] = { "SPELLS_CHANGED", "SPELL_FLYOUT_UPDATE", "SPELL_UPDATE_ICON", "PET_STABLE_UPDATE" },
	[Constants.TARGET] = false,
	[Constants.FOCUS] = false,
	[Constants.TOGGLEMENU] = false,
	[Constants.DISPEL] = SPELL_BOOK_EVENTS,
	[Constants.DISPEL2] = SPELL_BOOK_EVENTS,
	[Constants.RAIDBUFF] = SPELL_BOOK_EVENTS,
	-- Measures nothing as known: only the specialization picks it.
	[Constants.RESURRECT] = { "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" },
	[Constants.COMMAND] = false,
	[Constants.ACTIONBUTTON] = false,
	[Constants.WORLDMARKER] = false,
	[Constants.SETCUSTOM] = false,
	[Constants.SETSWITCH_ON] = false,
	[Constants.SETSWITCH_OFF] = false,
	[Constants.SETSWITCH_TOGGLE] = false,
	[Constants.GIVEBACK] = false,
	[Constants.BLOCK] = false,
	[Constants.INVALID] = false,
};

--- Every event the table names, each once: what a window registers.
DebindPrivate.NAME_AND_ICON_EVENT_LIST = {};
do
	local seen = {};
	for _, row in pairs(DebindPrivate.NAME_AND_ICON_EVENTS) do
		if (luatype(row) == "table") then
			for _, event in ipairs(row) do
				if (not seen[event]) then
					seen[event] = true;
					DebindPrivate.NAME_AND_ICON_EVENT_LIST[#DebindPrivate.NAME_AND_ICON_EVENT_LIST + 1] = event;
				end
			end
		end
	end
end

--- The name, the icon and the name without its type. **The action, not a list row**: a caller holding
--- a row hands over its `.action`.
---
--- The icon is **not always a texture**: the action button action answers an atlas behind an `A:`
--- prefix, which `SetTexture` draws as nothing and raises nothing for.
---
--- The third return is for a place that shows the type on its own, where "Wrath (Spell)" would say
--- "Spell" twice. It is `"?"` for a name that did not resolve.
---
--- **A stored text that stands in for a name goes through `PlainActionText`**, since the action may have come
--- in somebody else's string. A `name` is the exception: it can be what the reader typed for their own macro,
--- colours included, and nothing on the action says whose it is, so one that came in is made plain where it
--- enters (`SanitizePayload`).
function DebindPrivate.NameAndIconForAction(action)
	local type = action.type;
	local value = action.value;
	local skipTypeName;

	local actionName, actionIcon;
	if (type == Constants.SPELL) then
		-- A stored name is named as the id it resolves to, the way the button is stamped
		-- (`CollectBindingFacts`), and as the name itself where it resolves to nothing.
		if (luatype(value) == "string") then
			value = DebindPrivate.ResolveBaseSpell(value, action.resolvedSpellID) or value;
		end
		if (luatype(value) == "string") then
			actionName = DebindPrivate.PlainActionText(value);
		else
			local baseSpellID = C_SpellBook.FindBaseSpellByID(value) or value;
			local overrideID = C_SpellBook.FindSpellOverrideByID(baseSpellID) or baseSpellID;
			actionName, actionIcon = GetSpellNameAndIconID(overrideID);
		end
		-- **A held rank is named the way the button casts it** (`Healing Touch(Rank 1)`).
		local pinnedSpell = DebindPrivate.PinnedSpellOf(action);
		if (pinnedSpell ~= nil and actionName) then
			actionName = luatype(pinnedSpell) == "string" and DebindPrivate.PlainActionText(pinnedSpell)
				or DebindPrivate.PinnedCastName(pinnedSpell) or actionName;
		end
	elseif (type == Constants.MACRO) then
		local macroName;
		-- **Asked only when the value is a name.** A `MACRO` holding anything else is one the import
		-- refused the value of (`RefusedByActionType`), and `GetMacroInfo(nil)` raises.
		-- `GetMissingMacroName` reports it either way.
		if (luatype(value) == "string") then
			macroName, actionIcon = GetMacroInfo(value);
		end
		if (not macroName) then
			macroName = luatype(value) == "string" and DebindPrivate.PlainActionText(value) or value;
			actionIcon = QUESTION_MARK_ICON_NUM;
		end
		actionName = macroName;
	elseif (type == Constants.MACROTEXT) then
		-- **The stored icon, the question mark included.** That one asks whoever draws to work the
		-- icon out of the body (`QUESTION_MARK_ICON`): the label is all the core asks of this, and
		-- a search or a sort over every action would read bodies nobody draws.
		actionName = action.name;
		actionIcon = action.icon
	elseif (type == Constants.ITEM) then
		local name = C_Item.GetItemNameByID(value);
		local icon = C_Item.GetItemIconByID(value);
		-- A stored name the cache has not seen yet is named as itself.
		if (luatype(value) == "string") then
			name = name or DebindPrivate.PlainActionText(value);
		end
		actionName = name;
		actionIcon = icon;
	elseif (type == Constants.USESLOT) then
		-- **Resolved every time, never stored.** Binding a slot rather than an item is so that swapping
		-- the trinket changes what the key fires, and the icon has to follow it. An empty slot answers
		-- the character frame's own placeholder.
		local slotName, slotTexture = EquipSlotFacts(value);
		actionName = slotName;
		actionIcon = GetInventoryItemTexture("player", value) or slotTexture;
	elseif (type == Constants.MOUNT) then
		local name, icon;
		if (value == 0 or value == 268435455) then
			name, icon = GetSpellNameAndIconID(150544);
		elseif (value) then
			name, _, icon = C_MountJournal.GetMountInfoByID(value);
		end
		actionName = name;
		actionIcon = icon;
	elseif (type == Constants.PETACTION) then
		-- **Stored, unlike every other type.** A pet command's name and icon are in the pet's spell
		-- book, which is empty while there is no pet, and the profile is named without one.
		actionName = action.name;
		actionIcon = action.icon;
	elseif (type == Constants.SETCUSTOM) then
		actionName = LLL["TYPE_SETCUSTOM" .. value];
		actionIcon = 1505950;
		skipTypeName = true;
	elseif (Constants.SETSWITCH_MODES[type]) then
		-- The locale key is built off the type (`TYPE_SETSWITCH_ON`), and the switch's name goes in
		-- with its `$`, the way the Switches tab and a macro body write it (section 6-B of
		-- `redesigning-custom-states.md`).
		--
		-- **No switch picked yet fills the same sentence** with a word rather than leaving it: all
		-- three have a `%s` that raises on nil, and an action is added that way (section 6-C).
		actionName = format(LLL["TYPE_" .. strupper(type)],
			luatype(value) == "string" and DebindPrivate.PlainSwitchName(value) or LLL["TYPE_SETSWITCH_ANY"]);
		actionIcon = 254885;
		skipTypeName = true;
	elseif (type == Constants.COMMAND) then
		actionName = _G["BINDING_NAME_" .. value] or DebindPrivate.PlainActionText(value);
		actionIcon = 136235;
	elseif (type == Constants.ACTIONBUTTON) then
		actionName = _G["BINDING_NAME_" .. value] or DebindPrivate.PlainActionText(value);
		skipTypeName = true;
		actionIcon = 6383527;
	elseif (type == Constants.TARGET) then
		actionName = BINDING_TYPE_NAMES[Constants.TARGET];
		actionIcon = 132212;
		skipTypeName = true;
	elseif (type == Constants.FOCUS) then
		actionName = LLL["TYPE_FOCUS"];
		actionIcon = 132212;
		skipTypeName = true;
	elseif (type == Constants.TOGGLEMENU) then
		actionName = LLL["TYPE_TOGGLEMENU"];
		actionIcon = 134331;
		skipTypeName = true;
	elseif (Constants.SPEC_RESOLVED_TYPES[type]) then
		-- The name is the kind, which is what the action is; the icon is today's spell, the one thing
		-- about it that moves with the specialization. A specialization with nothing to cast gets the
		-- question mark, as an unknown spell does.
		actionName = BINDING_TYPE_NAMES[type];
		skipTypeName = true;
		local spellID = DebindPrivate.SpecSpells.SpellForType(type);
		local icon;
		if (spellID) then
			_, icon = GetSpellNameAndIconID(spellID);
		end
		actionIcon = icon or QUESTION_MARK_ICON_NUM;
	elseif (type == Constants.WORLDMARKER) then
		actionName = _G["WORLD_MARKER" .. value];
		actionIcon = 4238933;
		skipTypeName = true;
	elseif (type == Constants.FLYOUT) then
		-- Only the flyout's id is stored. Off-spec is allowed: a flyout set up in another
		-- specialization still needs a name and a picture.
		actionName, actionIcon = DebindPrivate.GetFlyoutNameAndIcon(value, true);
	elseif (type == Constants.GIVEBACK) then
		actionName = BINDING_TYPE_NAMES[Constants.GIVEBACK];
		actionIcon = "A:common-icon-undo";
		skipTypeName = true;
	elseif (type == Constants.BLOCK) then
		actionName = BINDING_TYPE_NAMES[Constants.BLOCK];
		actionIcon = "A:common-icon-yellowx";
		skipTypeName = true;
	elseif (type == Constants.INVALID) then
		-- **The name is what it was**: the old type's name where this build has one, its stored
		-- spelling where it has none, and the value as stored. Nothing is looked up from the value,
		-- since that is exactly what could not be read.
		--
		-- **Both are somebody else's string**, so they go through `PlainText`: a `|` would be the
		-- client's markup, and a body would run past one line.
		local formerly = action.formerly or {};
		local formerType = formerly.type ~= nil and (BINDING_TYPE_NAMES[formerly.type]
			or DebindPrivate.PlainText(tostring(formerly.type), FORMER_MAX_CHARS));
		local formerValue = formerly.value ~= nil
			and DebindPrivate.PlainText(tostring(formerly.value), FORMER_MAX_CHARS);
		if (formerType and formerValue) then
			actionName = formerType .. " " .. formerValue;
		else
			actionName = formerType or formerValue or LLL["UNNAMED_ACTION"];
		end
		actionIcon = QUESTION_MARK_ICON_NUM;
	else
		actionName = action.name or LLL["UNNAMED_ACTION"];
		actionIcon = action.icon or QUESTION_MARK_ICON_NUM;
	end

	local bareName = actionName or "?";
	if (not skipTypeName) then
		local typeName = BINDING_TYPE_NAMES[action.type];
		if (typeName) then
			actionName = format(LLL["BINDING_TITLE"], typeName, actionName or "?");
		end
	end
	actionName = actionName or "?";
	return actionName, actionIcon or QUESTION_MARK_ICON_NUM, bareName;
end
