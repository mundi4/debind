local _, DebindUI = ...;

local Sources = DebindUI.CatalogSources;
local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- The number of account and character macro slots. The globals MAX_ACCOUNT_MACROS and
-- MAX_CHARACTER_MACROS are defined nowhere in Blizzard's tree; its own macro window reads
-- Constants.MacroConsts, the client's table and not the addon's. Adding a nil raises where it stands, so
-- a client without the table gets the documented values (120 and 30) rather than a tab that is gone.
local function MacroSlotLimits()
	local macroConsts = _G.Constants and _G.Constants.MacroConsts;
	local account = (macroConsts and macroConsts.MAX_ACCOUNT_MACROS) or 120;
	local character = (macroConsts and macroConsts.MAX_CHARACTER_MACROS) or 30;
	return account, character;
end

-- The value stored is the macro's name, not its index: deleting one macro moves every index after it,
-- and a stored index would point at somebody else's. The account's and the character's macros keep their
-- own `seen`, since a name can be in both and an action stored by name reaches one of them; which one
-- runs is not decided here, only that both are offered. The tooltip is the body: the name alone often
-- does not say which macro it is.
local function BuildMacros(entries)
	local numAccount, numCharacter = GetNumMacros();
	local seen = {};
	local function Add(index, group)
		local name, icon, body = GetMacroInfo(index);
		if (not name) then
			return;
		end
		Sources.AddEntry(entries, seen, {
			type = Constants.MACRO,
			value = name,
			name = name,
			icon = icon,
			group = group,
			tooltipText = body,
		});
	end
	for index = 1, (numAccount or 0) do
		Add(index, L["SPELL_PICKER_GROUP_ACCOUNT_MACROS"]);
	end
	-- The character's macros start at the slot after the account's whole range, however few it holds.
	seen = {};
	local accountSlots = MacroSlotLimits();
	local characterGroup = format(L["SPELL_PICKER_GROUP_CHARACTER_MACROS"], UnitName("player"));
	for index = accountSlots + 1, accountSlots + (numCharacter or 0) do
		Add(index, characterGroup);
	end
end

Sources.Register({
	key = "macro",
	source = "macro",
	label = L["SPELL_PICKER_TAB_MACRO"],
	IsAvailable = function()
		local numAccount, numCharacter = GetNumMacros();
		return ((numAccount or 0) + (numCharacter or 0)) > 0;
	end,
	Build = BuildMacros,
});
