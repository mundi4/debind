std = "lua51"
max_line_length = false
codes = true
exclude_files = {
	"**/Libs",
	-- `reference/` moved out to `wow-reference`, but a worktree made before that still holds one,
	-- and what is in it is Blizzard's Lua.
	"reference/**",
	-- Code that runs against a shim handing it globals this config does not list, so a full pass is
	-- nothing but "undefined variable". `tools/check-syntax.js` still compiles it.
	"tests/**",
	"node_modules/**",
	-- `tools/luacheck.js` names the addon folders and never walks these, but `luacheck .` run by hand
	-- does. `.claude/` holds worktrees of this same repo, a second copy of everything under that
	-- copy's own rules; `.zzz/` holds throwaway addons.
	".claude/**",
	".zzz/**",
}
ignore = {
	"112", -- mutating non-standard global (Mixin method assignments)
	"212/self",
	-- **No pass for uppercase names.** "1/[A-Z][A-Z][A-Z0-9_]+" sat here as a WoW convention, and it
	-- let `MACRO_CHAR_LIMIT` and `MACRO_NAME_CHAR_LIMIT` through: neither is a client global, and the
	-- game raised on them (2026-10-23). A client constant or string is listed by name below.
	-- **211 / 231 / 311 are on.** They were off from the day this file was born
	-- (2026-04-09, the commit that added luacheck to CI) - the price of pointing a linter at a
	-- codebase that had never seen one, not a decision anybody made. An unused local is code
	-- nobody runs, and this repo treats that as evidence rather than noise: three of them
	-- survived a file split in silence before these came back on.
	--
	-- **212 / 213 / 232 stay off, and they are a different class.** An unused argument is a
	-- signature the game hands us, not code we wrote and abandoned.
	--
	-- **`dump` is exempt by name.** `DebindPrivate.dump` is a real debug facility
	-- (`Constants.lua`), and every file carries a local alias for it so a print can be dropped in
	-- and taken back out without touching the header. Deleting the aliases would only mean
	-- retyping one the next time; leaving them warning forever would teach us to skim the list,
	-- and a list nobody reads catches nothing.
	"211/dump",
	"212", -- unused argument
	"213", -- unused loop variable
	"232", -- argument never accessed
	"321", -- accessing uninitialized variable
	"432", -- shadowing upvalue
	"542", -- empty if branch
	"581", -- negation of ~= can be simplified
	"611", -- line contains only whitespace
	"612", -- line contains trailing whitespace
}
-- **Read-only, every one of them, our own included.** A name here may be read anywhere and written
-- nowhere; the files that do write one are given it under `files` below. Listed as writable,
-- `NAME = info.name` with its `local` forgotten would overwrite the client's own string and pass.
read_globals = {
	-- Lua standard (exposed as WoW globals)
	"bit",
	"floor",
	"format",
	"max",
	"min",
	"sort",
	"strfind",
	"strlower",
	"strmatch",
	"strsplit",
	"strsub",
	"strtrim",
	"strlenutf8",
	"strupper",
	"tinsert",
	"tremove",
	"wipe",
	"hooksecurefunc",
	"geterrorhandler",
	"GetLocale",

	-- WoW core API
	"Enum",
	"C_AddOns",
	"C_ClassTalents",
	"C_ClickBindings",
	"C_ActionBar",
	"C_CreatureInfo",
	"C_EncodingUtil",
	"C_Item",
	"C_KeyBindings",
	"C_MountJournal",
	"C_ToyBox",
	"C_Container",
	"C_AssistedCombat",
	"PlayerHasToy",
	"GetNumMacros",
	"C_PaperDollInfo",
	"C_Spell",
	-- The atlas a tri-state box is drawn with is asked of the client (DebindUI/Frames/StorageDetail.lua).
	"C_Texture",
	"C_Traits",
	"C_SpellBook",
	"C_SpecializationInfo",
	-- **Not under `C_SpecializationInfo`, despite naming a specialization.** A plain global, the
	-- way `Blizzard_ClassMenu` and the character create screen call it. Naming a spec of a class
	-- that is not this character's has no other route, and the namespaced spelling raised in the
	-- game while luacheck saw an ordinary field read on a known table.
	"GetNumClasses",
	"GetClassInfo",
	"GetSpecializationInfoForClassID",
	"GetInventoryItemTexture",
	"INVSLOT_FIRST_EQUIPPED",
	"INVSLOT_LAST_EQUIPPED",
	"C_Timer",
	"C_TradeSkillUI",
	"TextureKitConstants",
	"EventRegistry",
	-- The professions' spells, which sit past every skill line (`Flyout.lua`).
	"GetProfessions",
	"GetProfessionInfo",

	-- Frame / Secure handler
	"CreateFrame",
	"RegisterUnitWatch",
	"UnregisterUnitWatch",
	"RegisterAttributeDriver",
	"UnregisterAttributeDriver",
	"SecureHandlerSetFrameRef",
	"SecureHandlerExecute",
	"SecureHandlerWrapScript",
	"SecureHandlerUnwrapScript",
	"ClearOverrideBindings",
	"SetOverrideBinding",
	"SetOverrideBindingClick",

	-- Unit functions
	"UnitClass",
	"UnitName",
	"UnitGUID",
	"UnitLevel",
	"UnitRace",
	"UnitSex",
	"UnitFactionGroup",
	"GetNormalizedRealmName",
	"FormatShortDate",
	"date",
	"UnitExists",
	"UnitIsUnit",
	"UnitIsPlayer",
	"UnitInRaid",
	"UnitInParty",
	"UnitPlayerOrPetInRaid",
	"UnitPlayerOrPetInParty",
	"UnitSelectionColor",
	"InCombatLockdown",
	"SecureCmdOptionParse",
	-- The one question `[known:<id>]` cannot answer, asked on both sides of the fence
	-- (`SpecSpells.lua`). The restricted environment is handed the same global.
	"FindSpellBookSlotBySpellID",
	"IsInRaid",
	"IsInGroup",
	"GetRaidRosterInfo",
	-- 12.1 secret-value probe; nil on older clients, callers must guard
	"issecretvalue",

	-- Spell / macro / binding
	"GetFlyoutInfo",
	"GetFlyoutSlotInfo",
	-- Filters the empty slots out of the Call Pet flyout. Blizzard calls it for the same reason
	-- (`Blizzard_ActionBar/Shared/SpellFlyout.lua`).
	"GetCallPetSpellInfo",
	-- Turns the flyout's background pieces (`Blizzard_SharedXMLBase/TextureUtil.lua`).
	"SetClampedTextureRotation",
	"GetMacroInfo",
	"GetNumBindings",
	"GetBinding",
	"GetBindingKey",
	"GetBindingAction",
	"GetBindingText",
	"SecureGroupHeader_OnLoad",
	"SecureGroupHeader_Update",
	"SecureGroupPetHeader_OnLoad",
	"SecureGroupPetHeader_Update",
	"SecureUnitButton_OnLoad",
	"SecureActionButton_OnClick",
	"SecureUnitButton_OnClick",
	"UnitFrame_Initialize",
	-- HealBot's own, and the only names here that belong to another addon rather than to the
	-- client. Both are asked for by presence before they are used (`FrameRegistry.lua`), because
	-- the board they run on may not have that addon at all.
	"HealBot_Action_RegisterUnitEvents",
	"HealBot_Emerg_Button",
	"GetCVarBool",
	"GetNumBossTokens",
	"BossFrameContainer",
	"GetTime",
	"debugprofilestop",
	"debugstack",
	"time",
	-- `C_AddOns.EnableAddOn` does nothing until the next reload, so `EnableLegacyAddonAndReload`
	-- does both.
	"ReloadUI",

	-- The shapeshift forms and the client's word for "no"
	"GetShapeshiftFormInfo",
	"NO",

	-- The client's icon lists, for the macro window's own
	"CreateAndInitFromMixin",
	"ScrollingEdit_OnTextChanged",
	"ScrollingEdit_OnCursorChanged",
	"ScrollingEdit_OnUpdate",
	"EditBox_ClearFocus",
	"IconDataProviderMixin",
	"GetCursorInfo",
	"ClearCursor",
	"GetMouseFoci",
	"DoesAncestryIncludeAny",
	"C_PetJournal",
	"C_TransmogOutfitInfo",
	"ChatFontNormal",
	"GameFontHighlightSmall",
	"GameFontDisableSmall",
	"GameFontDisable",
	"GameFontHighlightMedium",
	"IconDataProviderExtraType",
	"GetLooseMacroIcons",
	"GetMacroIcons",
	"GetLooseMacroItemIcons",
	"GetMacroItemIcons",

	-- Cursor / Input
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsShiftKeyDown",
	"GetCurrentKeyBoardFocus",
	"GetConvertedKeyOrButton",
	"IsMetaKey",
	"CreateKeyChordStringUsingMetaKeyState",

	-- UI utility
	"CreateColor",
	"GetClassColorObj",
	"CopyTable",
	"CreateTableEnumerator",
	"CallbackRegistryMixin",
	"CreateFromMixins",

	-- FrameXML: panels, tooltips, menus
	"GetModifiedClick",
	"GameFontNormal",
	"GameTooltip",
	"GameTooltip_SetTitle",
	"GameTooltip_AddInstructionLine",
	"GameTooltip_AddNormalLine",
	"GameTooltip_AddHighlightLine",
	"GameTooltip_AddDisabledLine",
	"GameTooltip_AddErrorLine",
	"GameTooltip_AddColoredLine",
	"GameTooltip_AddColoredDoubleLine",
	"GameTooltip_AddBlankLineToTooltip",
	"GameTooltip_Hide",
	"DynamicResizeButton_Resize",
	"InputScrollFrame_SetInstructions",
	"InputScrollFrame_OnTextChanged",
	"MenuResponse",
	"MenuTemplates",
	"MenuUtil",
	"MenuVariants",
	"CreateAtlasMarkup",
	"CreateSimpleTextureMarkup",
	"PanelTemplates_SetNumTabs",
	"PanelTemplates_DisableTab",
	"PanelTemplates_EnableTab",
	"PanelTemplates_SetTab",
	"PanelTemplates_TabResize",
	"TabSystemButtonMixin",
	"PixelUtil",
	"PlaySound",
	"CANCEL",
	"StaticPopup_Hide",
	"StaticPopup_Show",
	"StaticPopup_StandardEditBoxOnEscapePressed",
	"StaticPopupDialogs",

	-- Settings API (`Blizzard_Settings_Shared`)


	-- FrameXML: frames
	"UIParent",
	"UISpecialFrames",
	"GameMenuFrame",
	"PlayerFrame",
	"PetFrame",
	"TargetFrame",
	"TargetFrameToT",
	"FocusFrame",
	"FocusFrameToT",
	"PartyFrame",
	"SecureStateDriverManager",
	"PetBattleFrame",
	"CompactUnitFrame_SetUpFrame",
	"SecureGroupHeader_OnEvent",
	"SecureGroupPetHeader_OnEvent",

	-- WoW constants
	"MAX_PARTY_MEMBERS",
	"MAX_RAID_MEMBERS",
	"MAX_ARENA_ENEMIES",
	"MAX_BOSS_FRAMES",
	-- MAX_ACCOUNT_MACROS / MAX_CHARACTER_MACROS are **not globals.** Blizzard's whole tree defines
	-- them nowhere; they live in Constants.MacroConsts. While they were listed here luacheck let them
	-- through, and code comparing against nil broke only in the game.
	"ChatTypeInfo",
	"DEFAULT_CHAT_FRAME",
	"ITEM_QUALITY_COLORS",
	"LIST_DELIMITER",
	"NUM_WORLD_RAID_MARKERS",
	"SOUNDKIT",
	"WORLD_RAID_MARKER_ORDER",

	-- The client's own words (`GlobalStrings`), shown where the client already has the word.
	"ADD",
	"AUTO_DISMOUNT_FLYING_TEXT",
	"AUTO_SELF_CAST_KEY_TEXT",
	"AUTO_SELF_CAST_TEXT",
	"BINDING_HEADER_OTHER",
	"CHANGE_MACRO_NAME_ICON",
	"CHARACTER_SPECIFIC_MACROS",
	"CLICK_BINDING_OPEN_MENU",
	"COVENANT_RENOWN_TOAST_REWARD_COMBINER",
	"DELETE",
	"ENABLE_MOUSEOVER_CAST",
	"FOCUS_CAST_KEY_TEXT",
	"GENERAL_MACROS",
	"HOUSING_CHEST_SORT_TYPE_ALPHABETICAL",
	"HOUSING_CHEST_SORT_TYPE_DATE_ADDED",
	"HUD_CLASS_TALENTS_IMPORT_LOADOUT_ACCEPT_BUTTON",
	"HUD_EDIT_MODE_ARENA_FRAMES_LABEL",
	"HUD_EDIT_MODE_BOSS_FRAMES_LABEL",
	"HUD_EDIT_MODE_PARTY_FRAMES_LABEL",
	"HUD_EDIT_MODE_PET_FRAME_LABEL",
	"HUD_EDIT_MODE_PLAYER_FRAME_LABEL",
	"HUD_EDIT_MODE_RAID_FRAMES_LABEL",
	"HUD_EDIT_MODE_TARGET_AND_FOCUS",
	"ICON_FILTER_ALL",
	"ICON_FILTER_ITEM",
	"ICON_FILTER_SPELL",
	"ICON_SELECTION_CLICK",
	"ICON_SELECTION_NOTINLIST",
	"LEVEL",
	"NAME",
	"NONE",
	"NOT_BOUND",
	"OFF",
	"OKAY",
	"OTHER",
	"PVP_TALENTS",
	"SAVE",
	"SET_FOCUS",
	"SHOW_PET_BATTLES_ON_MAP_TEXT",
	"SPECIALIZATION",
	"SPELLBOOK_AVAILABLE_AT",
	"TALENT",
	"TOY_BOX",
	"TRADE_SKILLS",
	"UNKNOWN",
	"UNKNOWNOBJECT",
	"VIEW",
	"YES",


	-- Slash command constants
	"SLASH_SCRIPT1",
	"SLASH_CANCELFORM1",
	"SLASH_CAST1",
	"SLASH_USE1",
	"SLASH_DEBIND1",
	"SLASH_DEBIND2",
	"SLASH_DEBIND3",

	-- Color objects
	"GRAY_FONT_COLOR",
	"ERROR_COLOR",
	"HIGHLIGHT_FONT_COLOR",
	"BRIGHTBLUE_FONT_COLOR",
	"DISABLED_FONT_COLOR",
	"INACTIVE_COLOR",
	"NORMAL_FONT_COLOR",
	"ORANGE_FONT_COLOR",
	"GREEN_FONT_COLOR",
	"BLUE_FONT_COLOR",
	"RED_FONT_COLOR",
	"WARNING_FONT_COLOR",
	"FULL_PLAYER_NAME",

	-- Libraries
	"LibStub",

	-- Addon globals (set by this addon, where `files` below says)
	"DebindPublic",
	"DebindVars",
	"DebindMigrationVars",
	"Debind_CompartmentFunc",
	"Debind_CompartmentOnEnter",
	"Debind_CompartmentOnLeave",
	-- Pre-rename globals. Being listed here does not mean we write them.
	--   DebouncePublic       - compatibility alias we still publish (Public.lua)
	--   DebounceVars(PerChar) - old saved variables, read through the dummy addon (Legacy.lua)
	--   Debounce_CompartmentFunc - only ever read, as the signal that the old real addon
	--                              is still installed alongside us (Legacy.lua)
	"DebouncePublic",
	"DebounceVars",
	"DebounceVarsPerChar",
	"Debounce_CompartmentFunc",
	"SlashCmdList",

	-- Named frames
	"DebindUIWindow",
	"DebindUIKeyAssign",
	"DebindUIEditMacro",
	"DebindUIEntryText",
	"DebindUIStorageAdd",
	"DebindUIStorageCopy",
	"DebindUIStorageCopySwitches",
	"DebindUIStoragePaste",
	"DebindUICatalog",
	"DebindUIHelp",
	-- The help plate's canvas and balloon (`DebindUI/Frames/HelpPlate.xml`).
	"DebindUIHelpPlateCanvas",
	"DebindUIHelpPlateTooltip",

	-- The font of the output box. A generated string is long and has no line breaks, so it needs
	-- a narrow font to fold into a readable number of lines inside the box.

	-- Optional third-party addons
	"Clique",
	"Grid2",
	"DevTool",
	"ViragDevTool_AddData",
}

-- **The in-game kit reaches client API Debind itself never calls.** Listed above, Debind could start
-- calling them with nothing said, so they are allowed for the kit alone.
--
-- **And it writes what nothing else may**: a case stands in for parts of the window it drives
-- (`WindowV2.lua`), and marks Blizzard's player frame as one to leave where it is (`ClickCast.lua`).
files["!!DebindBench/Kit"] = {
	globals = { "DebindUIWindow" },
	read_globals = {
		-- Whether the balloon at the gear was closed: put back as it was after the case that closes it.
		DebindUIVars2 = { other_fields = true, fields = { tipsSeen = { read_only = false, other_fields = true } } },
		PlayerFrame = { other_fields = true, fields = { debindTestLeaveAlone = { read_only = false } } },
		"CreateMacro",
		"date",
		"DeleteMacro",
		"FrameUtil",
		"GetActionInfo",
		"GetBuildInfo",
		"GetCursorPosition",
		"GetMacroIndexByName",
		"HasExtraActionBar",
		-- The client's shared help plate balloon and the text its (?) carries: what the plate cases assert we leave alone.
		"HelpPlateTooltip",
		"issecurevariable",
		"MAIN_HELP_BUTTON_TOOLTIP",
		"Menu",
		"MenuInputContext",
		"SecureCmdItemParse",
		"seterrorhandler",
		"Settings",
		"StaticPopup_EscapePressed",
		"StaticPopup_Visible",
		"UnitWatchRegistered",
	},
}

-- The bench's own windows, its feature probes and its written profile, for the same reason. It adds
-- `/debbench` to the client's `SlashCmdList`.
files["!!DebindBench/Core"] = {
	read_globals = {
		"ChatFontNormal",
		"date",
		"GameFontNormalLarge",
		"Settings",
		SlashCmdList = { other_fields = true, fields = { DEBBENCH = { read_only = false } } },
	},
}
files["!!DebindBench/Features"] = {
	read_globals = {
		"GetBuildInfo",
		"LoadBindings",
		"Settings",
	},
}
files["!!DebindBench/LoadProbe.lua"] = {
	read_globals = {
		"Item",
		"Spell",
	},
}
files["!!DebindBench/Seed"] = {
	read_globals = {
		"NO",
		"Settings",
		"StaticPopup_ShowCustomGenericConfirmation",
		"YES",
	},
}

-- The camelot probe's, for the same reason.
files["!!DebindBench/Camelot"] = {
	read_globals = {
		"C_AssistedCombat",
		"C_Container",
		"C_GameRules",
		"C_MerchantFrame",
		"C_Texture",
		"C_ToyBox",
		"C_TooltipInfo",
		"C_Trainer",
		"C_UnitAuras",
		"date",
		"GetBonusBarOffset",
		"GetBuildInfo",
		"GetMerchantItemID",
		"GetMerchantNumItems",
		"GetNumShapeshiftForms",
		"GetNumSpecGroups",
		"GetNumTrainerServices",
		"GetRealmName",
		"GetShapeshiftForm",
		"GetShapeshiftFormInfo",
		"GetTrainerServiceInfo",
		"GetTrainerServiceTypeFilter",
		"SetTrainerServiceTypeFilter",
		"Spell",
		"strjoin",
		"tostringall",
		"UnitFullName",
		"WOW_PROJECT_ID",
	},
}

-- The two addons that catch Debind's private table as they load (`Public.lua`'s `LoadWithPrivate`
-- parks it on `_G` for the length of that call and nowhere else, DEBUG included). Nothing else may
-- name it as a global.
--
-- DebindUI is handed the door instead (`LoadUIAddOn` parks it on `_G.DebindUIDoor`, and `DebindUI.lua`
-- reads it as `_G.DebindUIDoor`). It is not declared here on purpose: declared, a bare `DebindUIDoor`
-- would pass in that file, and spelled this way it is flagged everywhere.
files["DebindStorage/DebindStorage.lua"] = {
	-- Writes `Store` into it: that is how Debind finds this addon.
	globals = { "DebindPrivate" },
}
files["DebindCliqueFake/DebindCliqueFake.lua"] = {
	read_globals = { "DebindPrivate" },
}

-- DebindUI's chat window, for the same reason.
files["DebindUI/DebindUI.lua"] = {
	read_globals = {
		"Constants",
		"FCF_GetChatFrameByID",
		"FCF_IsChatWindowIndexActive",
		"FCF_OpenNewWindow",
		"GetChatWindowInfo",
	},
}

-- DebindUI's lists, and the load a row asks for, for the same reason.
--
-- **The mixins are written here and read nowhere else in Lua**: the XML templates name them. The
-- three dialogs are the entries this folder adds to the client's `StaticPopupDialogs`, and the only
-- fields of it anything here may write.
files["DebindUI/Frames"] = {
	globals = {
		"DebindUIWindowMixin",
		"DebindUIKeyAssignMixin",
		"DebindUIEditMacroMixin",
		"DebindUICatalogMixin",
		"DebindUICatalogRowMixin",
		"DebindUICatalogUserRowMixin",
		"DebindUICatalogAddRowMixin",
		"DebindUICatalogHeaderMixin",
		"DebindUICatalogHeaderBarMixin",
		"DebindUIHelpMixin",
		"DebindUISettingsPanelMixin",
		"DebindUISettingsHeaderMixin",
		"DebindUISettingsGroupMixin",
		"DebindUISettingsLinkMixin",
		"DebindUISettingsCheckMixin",
		"DebindUISettingsChoiceMixin",
		"DebindUISettingsSliderMixin",
		"DebindUIBalloonMixin",
		"DebindUIHelpLinkMixin",
		"DebindUIListColumnMixin",
		"DebindUIMovedForSessionMixin",
		"DebindUIPortraitMixin",
		"DebindUIActionRowMixin",
		"DebindUILayerRowMixin",
		"DebindUIRowMarkMixin",
		"DebindUIKeyHeaderMixin",
		"DebindUIKeyRowMixin",
		"DebindUISwitchRowMixin",
		"DebindUISwitchPlaceMixin",
		"DebindUISwitchUsageRowMixin",
		"DebindUISwitchGroupHeaderMixin",
		"DebindUITopTabMixin",
		"DebindUISwitchesPanelMixin",
		"DebindUISwitchSettingsMixin",
		"DebindUIStoragePanelMixin",
		"DebindUIStorageEntryMixin",
		"DebindUIStorageLiveMixin",
		"DebindUIStorageHeaderMixin",
		"DebindUIStorageDetailHeaderMixin",
		"DebindUIStorageDetailRowMixin",
		"DebindUIStorageSwitchHeaderMixin",
		"DebindUIStorageSwitchRowMixin",
		"DebindUIEntryTextMixin",
		"DebindUIStorageAddMixin",
		"DebindUIStorageCopyMixin",
		"DebindUIStorageCopySwitchesMixin",
		"DebindUIStoragePasteMixin",
	},
	read_globals = {
		"ALT_KEY",
		"CTRL_KEY",
		"SHIFT_KEY",
		"NONE_KEY",
		"BACK",
		"RELOADUI",
		"SETTINGS_DEFAULTS",
		"CONFIRM_RESET_SETTINGS",
		"MISCELLANEOUS",
		"REQUIRES_RELOAD",
		"HELP_TIP_BUTTON_GOT_IT",
		-- The parts of the client's settings window the settings screen is drawn with (`Frames/Settings.lua`).
		"Settings",
		"SettingsTooltip",
		"SettingsCheckboxMixin",
		"DefaultTooltipMixin",
		"ButtonStateBehaviorMixin",
		"MinimalSliderWithSteppersMixin",
		"CreateMinimalSliderFormatter",
		"Mixin",
		"CreateDataProvider",
		"CreateScrollBoxListGridView",
		"CreateScrollBoxListLinearView",
		"FrameUtil",
		-- Blizzard's tile mixin, worn by the tiles our help plate makes from their `HelpPlateTile` template;
		-- `Frames/HelpPlate.lua` says why the plate is ours and the art is theirs.
		"HelpPlateTileMixin",
		"Item",
		"ScrollBoxConstants",
		"ScrollUtil",
		"Spell",
		StaticPopupDialogs = { other_fields = true, fields = {
			DEBIND_KEY_CONFLICT = { read_only = false },
			DEBIND_SWITCH_DELETE = { read_only = false },
			DEBIND_ADD_USER_SPELL = { read_only = false },
		} },
	},
}

-- What other addons and the client reach Debind by: the public table, the addon compartment's three
-- functions and the slash command.
files["Debind/Public.lua"] = {
	globals = {
		"DebindPublic",
		"Debind_CompartmentFunc",
		"Debind_CompartmentOnEnter",
		"Debind_CompartmentOnLeave",
		"SLASH_DEBIND1",
		"SLASH_DEBIND2",
		"SLASH_DEBIND3",
	},
	read_globals = {
		SlashCmdList = { other_fields = true, fields = { DEBIND = { read_only = false } } },
	},
}
