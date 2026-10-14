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
	"1/[A-Z][A-Z][A-Z0-9_]+", -- three letter+ uppercase constants (WoW convention)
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
globals = {
	-- Lua standard (exposed as WoW globals)
	"abs",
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
	"strupper",
	"tinsert",
	"tremove",
	"wipe",
	"hooksecurefunc",
	"securecall",
	"geterrorhandler",
	"GenerateClosure",
	"MergeTable",
	"GetLocale",

	-- WoW core API
	"Enum",
	"C_AddOns",
	"C_Container",
	"C_AssistedCombat",
	"C_ClassTalents",
	"C_ActionBar",
	"C_CreatureInfo",
	"C_EncodingUtil",
	"C_Item",
	"C_KeyBindings",
	"C_MountJournal",
	"C_PaperDollInfo",
	"C_PetBattles",
	"C_Spell",
	"C_Texture",
	"C_Traits",
	"C_UnitAuras",
	"C_ToyBox",
	"C_SpellBook",
	"C_SpecializationInfo",
	-- **Not under `C_SpecializationInfo`, despite naming a specialization.** A plain global, the
	-- way `Blizzard_ClassMenu` and the character create screen call it. Naming a spec of a class
	-- that is not this character's has no other route, and the namespaced spelling raised in the
	-- game while luacheck saw an ordinary field read on a known table.
	"ALL_SPECS",
	"UNCHECK_ALL",
	"GetNumClasses",
	"GetClassInfo",
	"GetSpecializationInfoForClassID",
	"SecureCmdItemParse",
	"GetInventoryItemTexture",
	"INVSLOT_FIRST_EQUIPPED",
	"INVSLOT_LAST_EQUIPPED",
	"C_Timer",
	"EventRegistry",
	"C_TradeSkillUI",
	-- The professions' spells, which sit past every skill line (`ActionCatalog.lua`).
	"GetProfessions",
	"GetProfessionInfo",
	"C_TooltipInfo",

	-- Frame / Secure handler
	"CreateFrame",
	"RegisterUnitWatch",
	"UnregisterUnitWatch",
	"UnitWatchRegistered",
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
	"GetRealmName",
	"UnitExists",
	"UnitIsUnit",
	"UnitIsPlayer",
	"UnitInRaid",
	"UnitInParty",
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
	"GetShapeshiftFormInfo",
	"PlayerHasToy",
	"GetFlyoutInfo",
	"GetFlyoutSlotInfo",
	-- Filters the empty slots out of the Call Pet flyout. Blizzard calls it for the same reason
	-- (`Blizzard_ActionBar/Shared/SpellFlyout.lua`).
	"GetCallPetSpellInfo",
	-- Turns the flyout's background pieces (`Blizzard_SharedXMLBase/TextureUtil.lua`).
	"SetClampedTextureRotation",
	"GetMacroInfo",
	"GetMacroIndexByName",
	"GetNumMacros",
	"CreateMacro",
	"EditMacro",
	"DeleteMacro",
	"GetNumBindings",
	"GetBinding",
	"GetActionTexture",
	"GetPetActionInfo",
	"GetBindingKey",
	"GetBindingAction",
	"GetBindingText",
	"GetConvertedKeyOrButton",
	"CreateKeyChordStringFromTable",
	"IsMetaKey",
	"SecureGroupHeader_OnLoad",
	"SecureGroupHeader_Update",
	"SecureGroupPetHeader_OnLoad",
	"SecureGroupPetHeader_Update",
	"SecureUnitButton_OnLoad",
	"SecureUnitButton_OnClick",
	"UnitFrame_Initialize",
	-- HealBot's own, and the only names here that belong to another addon rather than to the
	-- client. Both are asked for by presence before they are used (`FrameRegistry.lua`), because
	-- the board they run on may not have that addon at all.
	"HealBot_Action_RegisterUnitEvents",
	"HealBot_Emerg_Button",
	"GetCVarBool",
	"ACTION_BUTTON_USE_KEY_DOWN",
	"GetTime",
	"debugprofilestop",
	"debugstack",
	"time",
	"date",
	-- `C_AddOns.EnableAddOn` does nothing until the next reload, so the migration overlay's
	-- enable-and-reload button does both (Legacy.lua).
	"ReloadUI",

	-- Cursor / Input
	"GetCursorInfo",
	"GetCursorPosition",
	"ClearCursor",
	"GetMouseFoci",
	"GetCurrentKeyBoardFocus",
	"DoesAncestryInclude",
	"IsAltKeyDown",
	"IsControlKeyDown",
	"IsShiftKeyDown",
	"IsMetaKeyDown",
	"IsLeftAltKeyDown",
	"IsRightAltKeyDown",
	"IsLeftControlKeyDown",
	"IsRightControlKeyDown",
	"IsLeftShiftKeyDown",
	"IsRightShiftKeyDown",
	"PlaySound",

	-- UI utility
	"CreateColor",
	"GetClassColorObj",
	-- The class icon on a storage row, built out of the class name and drawn inline in the text.
	"GetClassAtlas",
	"CreateAtlasMarkup",
	"CreateSimpleTextureMarkup",
	"CopyTable",
	"CreateTableEnumerator",
	"CreateDataProvider",
	"CreateScrollBoxListLinearView",
	"CreateScrollBoxListGridView",
	-- InputScrollFrameTemplate's own setter for the placeholder inside the box. The XML KeyValue
	-- the template documents resolves a global name, and our strings are `L` keys.
	"InputScrollFrame_SetInstructions",
	-- The same template's `OnTextChanged`. Chained rather than replaced: it is what hides that
	-- placeholder once anything is typed.
	"InputScrollFrame_OnTextChanged",
	-- `UIPanelDynamicResizeButtonTemplate`'s own sizer. The template calls it from an `OnLoad`,
	-- which is before a panel's `OnLoad` has put a label on the button, so the two storage buttons
	-- call it again once they have one.
	"DynamicResizeButton_Resize",
	"CreateAndInitFromMixin",
	"CreateFromMixins",
	"TextureKitConstants",
	"PixelUtil",

	-- FrameXML: panels, tooltips, menus
	"AUTO_SELF_CAST_KEY_TEXT",
	"FOCUS_CAST_KEY_TEXT",
	"OFF",
	"GetModifiedClick",
	"ALT_KEY",
	"CTRL_KEY",
	"SHIFT_KEY",
	"NONE_KEY",
	"GameFontHighlightSmall",
	"GameFontHighlightLarge",
	"GameFontNormalLarge",
	"GameFontNormal",
	"GameFontHighlightMedium",
	"GameFontDisable",
	"GameTooltip",
	"GameTooltip_SetTitle",
	"GameTooltip_AddErrorLine",
	"GameTooltip_AddDisabledLine",
	"GameTooltip_AddNormalLine",
	"GameTooltip_AddHighlightLine",
	"GameTooltip_AddInstructionLine",
	"SquareButton_SetIcon",
	"SetPortraitTexture",
	"GameTooltip_AddBlankLineToTooltip",
	"GameTooltip_AddColoredLine",
	"GameTooltip_AddColoredDoubleLine",
	"GameTooltip_Hide",
	-- **The client's own `HelpTip` is deliberately not here.** We keep a copy of it
	-- (`Debind/HelpTip.lua`) because its frame pool is one table for the whole game, and taking a
	-- frame out of it from here taints what the action bar reads. Listing the global would let the
	-- next call go straight back to theirs without anyone noticing.
	"StaticPopup_Show",
	"StaticPopupSpecial_Show",
	"StaticPopupSpecial_Hide",
	"StaticPopup_ShowCustomGenericConfirmation",
	"StaticPopup_ShowCustomGenericInputBox",
	"StaticPopup_FindVisible",
	"StaticPopup_Hide",
	"StaticPopup_ForEachShownDialog",
	"StaticPopup_IsCustomGenericConfirmationShown",
	"StaticPopup_StandardEditBoxOnEscapePressed",
	"PanelTemplates_SelectTab",
	"PanelTemplates_TabResize",
	"PanelTemplates_SetNumTabs",
	"PanelTemplates_SetTab",
	"PanelTemplates_SetTabEnabled",
	"ScrollUtil",
	"ScrollBoxConstants",

	-- Settings API (`Blizzard_Settings_Shared`)
	"Settings",
	"SettingsPanel",
	"SettingsListSectionHeaderMixin",
	"CreateSettingsButtonInitializer",
	"CreateSettingsCheckboxDropdownInitializer",
	"CreateMinimalSliderFormatter",
	"SettingsCheckboxMixin",
	"SettingsTooltip",
	"DefaultTooltipMixin",
	"ButtonStateBehaviorMixin",
	"TabSystemButtonMixin",
	"Mixin",
	"CreateSettingsListSectionHeaderInitializer",
	"MinimalSliderWithSteppersMixin",

	-- Menu API
	"Menu",
	"MenuUtil",
	"MenuResponse",
	"MenuTemplates",
	"MenuVariants",
	"IconSelectorPopupFrameModes",
	"IconSelectorPopupFrameIconFilterTypes",
	"IconSelectorPopupFrameTemplateMixin",
	"IconDataProviderMixin",
	"IconDataProviderExtraType",
	"IconDataProviderIconType",
	"GetLooseMacroIcons",
	"GetLooseMacroItemIcons",
	"GetMacroIcons",
	"GetMacroItemIcons",
	"DropdownButtonMixin",
	"ListHeaderMixin",
	"InputBoxInstructions_OnTextChanged",
	"SearchBoxTemplate_OnEditFocusLost",
	"SearchBoxTemplate_OnEditFocusGained",
	"SearchBoxTemplateClearButton_OnClick",
	"HideAllInputBoxes",

	-- FrameXML: frames
	"UIParent",
	-- Blizzard's tile mixin, worn by the tiles our own plate makes from their `HelpPlateTile`
	-- template (`Debind/HelpPlate.lua` says why the plate is ours and the art is theirs).
	"HelpPlateTileMixin",
	"UISpecialFrames",
	"RegisterGameMenuEscHandler", -- 12.1+
	"GameMenuEscPriority",        -- 12.1+
	"GameMenuFrame",
	"MacroFrame",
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
	"ScrollingEdit_OnTextChanged",

	-- WoW constants
	"MAX_PARTY_MEMBERS",
	"MAX_RAID_MEMBERS",
	"MAX_ARENA_ENEMIES",
	"MAX_BOSS_FRAMES",
	-- MAX_ACCOUNT_MACROS / MAX_CHARACTER_MACROS are **not globals.** Blizzard's whole tree defines
	-- them nowhere; they live in Constants.MacroConsts now. While they were listed here luacheck let
	-- them through, and code comparing against nil broke only in the game. Use
	-- DebindPrivate.GetMacroSlotLimits().
	"NUM_WORLD_RAID_MARKERS",
	"WORLD_RAID_MARKER_ORDER",
	"SOUNDKIT",
	"ChatTypeInfo",
	"DEFAULT_CHAT_FRAME",

	-- Binding headers
	"BINDING_HEADER_MOVEMENT",
	"BINDING_HEADER_INTERFACE",
	"BINDING_HEADER_CHAT",
	"BINDING_HEADER_TARGETING",
	"BINDING_HEADER_RAID_TARGET",
	"BINDING_HEADER_VEHICLE",
	"BINDING_HEADER_CAMERA",
	"BINDING_HEADER_MISC",
	"BINDING_HEADER_OTHER",

	-- Slash command constants
	"SLASH_SCRIPT1",
	"SLASH_CANCELFORM1",
	"SLASH_CAST1",
	"SLASH_USE1",

	-- Color objects
	"GRAY_FONT_COLOR",
	"DISABLED_FONT_COLOR",
	"ERROR_COLOR",
	"INACTIVE_COLOR",
	"HIGHLIGHT_FONT_COLOR",
	"HELP_TIP_BUTTON_GOT_IT",
	"BLUE_FONT_COLOR",
	"BRIGHTBLUE_FONT_COLOR",
	"WARNING_FONT_COLOR",
	"ORANGE_FONT_COLOR",
	"GREEN_FONT_COLOR",
	"FULL_PLAYER_NAME",
	"YES",
	"NO",
	"OTHER",
	-- Per-class localized names, for saying which class a received string came from.
	-- The drawer's rows carry the date a string arrived. **The client owns the field order** -
	-- enUS puts the month first and koKR the year, and both are in its own globals.
	"FormatShortDate",

	-- Libraries
	"LibStub",

	-- Addon globals (set by this addon)
	"DebindPublic",
	"DebindPrivate",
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

	-- Mixin globals (for XML templates)
	"DebindDialogMixin",
	"DebindLayerRowMixin",
	"DebindKeyHeaderMixin",
	"DebindRowMarkMixin",
	"DebindOrderLineMixin",
	"DebindTabMixin",
	"DebindPanelTabMixin",
	"DebindSideTabMixin",
	"DebindOptionsButtonMixin",
	"DebindPortraitMixin",
	"DebindFrameMixin",
	"DebindMigrationDialogMixin",
	"DebindTailNoticeMixin",
	"DebindLayerPanelMixin",
	"DebindResultPanelMixin",
	"DebindMacroFrameMixin",
	"DebindHelpLinkMixin",
	"DebindHelpTipMixin",
	"DebindIconSelectorFrameMixin",
	"DebindSpellPickerFrameMixin",
	"DebindMessageFrameMixin",
	-- Blizzard's, mixed into `DebindFrame` (`SharedUIPanelTemplates.lua`).
	"CallbackRegistryMixin",
	"DebindStoragePanelMixin",
	"DebindStorageEntryRowMixin",
	"DebindStorageLiveRowMixin",
	"DebindStoragePreviewRowMixin",
	"DebindStoragePreviewLayerMixin",
	"DebindCopyFrameMixin",
	"DebindPasteFrameMixin",
	"DebindEntryTextFrameMixin",
	"DebindAddFrameMixin",
	"DebindKeyCaptureFrameMixin",
	"DebindStorageSwitchHeaderMixin",
	"DebindStorageSwitchRowMixin",
	"DebindSpellPickerHeaderMixin",
	"DebindSpellPickerRowMixin",
	"DebindSpellPickerUserRowMixin",
	"DebindSpellPickerAddRowMixin",
	"DebindSpellPickerTabMixin",
	"DebindSwitchesPanelMixin",
	"DebindSwitchRowMixin",
	"DebindSwitchUsageRowMixin",
	"DebindSwitchUsageActionMixin",
	"DebindSwitchSettingsMixin",
	"DebindSwitchGroupHeaderMixin",
	"DebindTopTabMixin",

	-- Named frames
	"DebindFrame",
	"DebindMigrationDialog",
	"DebindTailNotice",
	"DebindLayerPanel",
	"DebindResultPanel",
	"DebindMacroFrame",
	"DebindIconSelectorFrame",
	"DebindActionPlacerFrame",
	"DebindSpellPickerFrame",
	"DebindSwitchesPanel",
	"DebindStoragePanel",
	"DebindCopyFrame",
	"DebindPasteFrame",
	"DebindEntryTextFrame",
	"DebindAddFrame",
	"DebindKeyCaptureFrame",
	"DebindMessageFrame",
	"DebindHelpPlateCanvas",
	"DebindHelpPlateTooltip",

	-- The font of the output box. A generated string is long and has no line breaks, so it needs
	-- a narrow font to fold into a readable number of lines inside the box.
	"ChatFontNormal",

	-- Optional third-party addons
	"Clique",
	"Grid2",
	"DevTool",
	"ViragDevTool_AddData",
}

-- **The in-game kit reaches client API Debind itself never calls.** Listed above, Debind could start
-- calling them with nothing said, so they are allowed for the kit alone.
files["!!DebindBench/Kit"] = {
	read_globals = {
		"GetActionInfo",
		"GetBuildInfo",
		"HasExtraActionBar",
		"issecurevariable",
		"MenuInputContext",
		"StaticPopup_EscapePressed",
		"StaticPopup_Visible",
	},
}

-- The camelot probe's, for the same reason.
files["!!DebindBench/Camelot"] = {
	read_globals = {
		"C_GameRules",
		"C_MerchantFrame",
		"C_Trainer",
		"GetBonusBarOffset",
		"GetBuildInfo",
		"GetMerchantItemID",
		"GetMerchantNumItems",
		"GetNumShapeshiftForms",
		"GetNumSpecGroups",
		"GetNumTrainerServices",
		"GetShapeshiftForm",
		"GetTrainerServiceInfo",
		"GetTrainerServiceTypeFilter",
		"SetTrainerServiceTypeFilter",
		"Spell",
		"strjoin",
		"tostringall",
		"UnitFullName",
	},
}
