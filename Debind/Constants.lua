local _, DebindPrivate                  = ...;
DebindPrivate.Constants                 = {};
local Constants                           = DebindPrivate.Constants;

Constants.DEBUG                           = false;
--@debug@
Constants.DEBUG                           = true;
--@end-debug@
Constants.NIL                             = "\0";
--- **Read the last tag's value before raising this** (`git show v<tag>:Debind/Constants.lua`).
--- Anything above it is a number nobody has ever stored, so **the unreleased span is one step, not
--- a ladder**: every change to the stored shape that lands in it goes into that one step. What has
--- to move together when a change joins it is in `cutting-a-release.md`.
Constants.DB_VERSION                      = 8;

--- The shape of `DebindUIVars2`, DebindUI's own saved variable, which does not ride the ladder: when this
--- goes up, everything in it but `tipsSeen` and `userSpells` is dropped (`PrepareUIVars` in
--- `DebindUI/UIVars.lua`).
Constants.UI_VARS_VERSION                 = 1;

--- The changelog page's number. Raise it by one whenever that page has something a reader has to
--- be shown: a profile behind it has not been shown the page (`changelogSeen`,
--- `showing-the-changelog-on-login.md`).
---
--- **Not the addon's version.** A release with nothing to say leaves this where it is.
Constants.CHANGELOG_VERSION               = 3;

Constants.MAX_NUM_ACTIONS_PER_LAYER       = 1000;
Constants.CLICKBINDING_NON_MOD_PREFIX     = ""; -- "" or "*"
Constants.STATE_DRIVER_UPDATETIME_DEFAULT = 0.2;
Constants.PLAYER_CLASS                    = select(2, UnitClass("player"));
--- The source of the Storage tab's live row, as the store's preview questions and the window both name it: an entry's
--- source is its id, a number, so a string cannot be one.
Constants.STORE_LIVE_SOURCE               = "live";
--- The layers a snapshot made from Clique's profile can be added into (`PlanArrival`'s `options.layer`), in the
--- order the layers stand everywhere in the window, and what can become of the specialization numbers it carries
--- (`options.specs`), whose first is the one a reader is meant to want: a specialization's actions belong on its
--- own layer. **One list each for the store, which checks an answer against it, and the window, which offers it
--- and checks what it sends**; the layer the window starts on is the window's.
Constants.STORE_CLIQUE_LAYERS             = { "general", "class", "character" };
Constants.STORE_CLIQUE_SPECS              = { "layers", "convert", "drop" };
--- The same two lists as sets, for what checks an answer against them.
Constants.STORE_CLIQUE_LAYER_SET          = {};
Constants.STORE_CLIQUE_SPEC_SET           = {};
for _, layer in ipairs(Constants.STORE_CLIQUE_LAYERS) do
    Constants.STORE_CLIQUE_LAYER_SET[layer] = true;
end
for _, specs in ipairs(Constants.STORE_CLIQUE_SPECS) do
    Constants.STORE_CLIQUE_SPEC_SET[specs] = true;
end

--- The client's game type in the TOC's own words (`AllowLoadGameType`): `"standard"` or `"camelot"`.
--- Set by whichever of `GameType_*.lua` the client loaded, under the same `Debind.toc` conditions
--- that pick the locale and spell data files, so it cannot disagree with what actually loaded.
--- `WOW_PROJECT_ID` would be a second answer, and it read 1 on camelot until build 70170.
---
--- **Written into a payload, never branched on**: this says where a string was made, for the reader
--- of that string. What differs between the clients is asked by the name of the difference
--- (`Client.SPELLS_HAVE_RANKS`), which the same `GameType_*.lua` answers, so that a reader says which
--- difference it means.
Constants.GAME_TYPE                       = DebindPrivate.GAME_TYPE;

--- **`Debind.toc`'s `## IconTexture` is the same number and cannot read this one.** The client
--- parses the toc before any of our Lua runs, so changing the picture stays two edits.
Constants.ADDON_ICON                      = 133015;

--- The client's question mark. `NameAndIconForAction` answers it where an action has no icon of its
--- own, and `MacroTextEntryOf` gives it to every entry it makes. **On a macro text action it is not
--- a fallback**: it says the icon is to be worked out of the body each time it is drawn, the way the
--- client does for its own macros, since an icon stored at the conversion would be that moment's for
--- good. No code in the core does that work out; whatever draws the action has to.
--- **A drawer that does it by putting the body in a macro slot has to take its `$` switch tokens
--- out first**: the client prints "Unknown macro option: $state1" to chat for every option it does
--- not know, and a bracket left open (`[combat [$state1]`) must not hide the group after it.
Constants.QUESTION_MARK_ICON              = 134400;

--- What changed, which is what a caller hands `UpdateBindings` (`giving-every-rebuild-a-reason.md`
--- 2-1). One bit each, so requests that pile up in a frame OR into one number. **Named for the input
--- the build reads, not for who asked**: whether it builds now or waits a frame is the build's
--- decision, made off these in `UpdateBindings.lua`.
---
--- `EVERYTHING` is for a caller that cannot say what changed: the login, the build owed after a
--- fight, a forced build from the kit, the bench and the specs.
Constants.REBUILD = {
    ACTIONS       = 2 ^ 0,
    SWITCHES      = 2 ^ 1,
    OPTIONS       = 2 ^ 2,
    FLYOUTS       = 2 ^ 3,
    MACROS        = 2 ^ 4,
    -- `SetModifiedClick` and another addon's override bindings: both move which cast chord is free.
    CAST_CHORDS   = 2 ^ 5,
    CVAR          = 2 ^ 6,
    -- A specialization change too: it moves the talents and, a frame later, the spell book.
    TALENTS       = 2 ^ 7,
    SPELLS        = 2 ^ 8,
    GAME_BINDINGS = 2 ^ 9,
    EVERYTHING    = 2 ^ 10,
};

--- What a write to the profile may answer that it changed (`ProfileWritten`). Every other kind moves
--- without the reader writing anything.
---
--- **Added rather than OR-ed**: `tools/lib/bake.lua` runs this file under a plain lua5.1, which has
--- no `bit`.
Constants.PROFILE_WRITES = Constants.REBUILD.ACTIONS + Constants.REBUILD.SWITCHES + Constants.REBUILD.OPTIONS;

--- What a write answers when it moved only what no rebuild reads: actions that arrived with their
--- badge on, which `BuildKeyMap` skips.
---
--- **A table of its own and not 0.** 0 is also what a mask comes to when it was OR-ed together out of
--- none of its kinds; read as "nothing to rebuild", that mistake would lose the rebuild without a word.
Constants.NOTHING_TO_REBUILD = {};

--- Every class this client has: `classFile` (`"DRUID"`) -> `classID`.
---
--- **The one enumeration.** The loop stood written out in three places -- the pre-rename import,
--- the payload gate and the layer labels -- each asking the same question of the same API and each
--- keeping a table of its own. Two of them only wanted "is this a real class name" and read the
--- value as a flag, which the id answers as well.
---
--- `classFile` is the key because that is what the profile files a class under
--- (`layers.account[class]`) and what a payload carries. The id is what the client wants back when
--- something has to be named -- a specialization of a class that is not this character's has no
--- other way in (`GetSpecializationInfoForClassID`, a global rather than one of `C_SpecializationInfo`'s).
---
--- **20 rather than a count the client hands out.** The range is walked and everything that
--- answers is filed, which is more than the playable classes: `Adventurer` answers too. That is
--- right for what this table is asked -- whether a name a profile or a payload carries is a class
--- this client knows -- and wrong for a list somebody picks from, which walks `GetNumClasses`
--- instead (`Specs.lua`'s `ClassSpecCatalog`).
---
--- Here rather than beside any one caller because `Constants.lua` is the first file read
--- (`Debind.xml`) and the load-on-demand addon reads this table too.
Constants.CLASS_IDS                       = {};

--- The same classes by the name a reader sees: `classFile` (`"DRUID"`) -> `"Druid"`.
---
--- **The one place the client's names for classes are kept.** The call above hands the name over
--- with the id and it used to be thrown away, so three screens read `LOCALIZED_CLASS_NAMES_MALE`
--- instead and each carried its own fallback for the day that global is not there -- a fallback that
--- puts `DRUID` on screen. Taking what the call already returned leaves nothing to fall back from.
---
--- **Read directly only for a class the client lists** (the catalog, this character's). A class key
--- out of a string or the saved data can be one this client lacks, which has no entry here: that is
--- named by `DebindUI.ClassName`, the one place that falls back, and never by the key.
Constants.CLASS_NAMES                     = {};
for classID = 1, 20 do
    local classInfo = C_CreatureInfo.GetClassInfo(classID);
    if (classInfo and classInfo.classFile) then
        Constants.CLASS_IDS[classInfo.classFile] = classID;
        Constants.CLASS_NAMES[classInfo.classFile] = classInfo.className;
    end
end

-- 클릭 시점 키를 클릭 프레임에 걸 때 쓰는 버튼 이름의 접두사. 래퍼가 이 이름을 보고
-- 자기 키인지 가른 다음 이긴 액션의 이름으로 바꿔 반환한다.
-- `NextButtonName`의 "deb<n>"과 겹치지 않기만 하면 된다.
Constants.CLICKTIME_BUTTON_PREFIX         = "@";


-- Action Types
Constants.SPELL                           = "spell";
Constants.ITEM                            = "item";
--- Use whatever is worn in one equipment slot. `value` is the slot number (`INVSLOT_*`).
---
--- **Not `ITEM` with a slot number in `value`.** That field carries an item id there, and 13 is a
--- perfectly good item id -- stored, the two would be indistinguishable, and nothing could migrate
--- them apart later.
---
--- What goes to the game is still an item: `*type-` is `"item"` and `*item-` is the bare number,
--- which `SecureCmdItemParse` reads as an inventory slot rather than a bag pair
--- (`ChatFrameUtil.lua`). The split is in our storage vocabulary, not in the attributes.
Constants.USESLOT                         = "useslot";
Constants.MACRO                           = "macro";
Constants.MACROTEXT                       = "macrotext";
Constants.MOUNT                           = "mount";
Constants.PETACTION                       = "petaction";
Constants.FLYOUT                          = "flyout";
Constants.TARGET                          = "target";
Constants.FOCUS                           = "focus";
Constants.TOGGLEMENU                      = "togglemenu";
--- Types that carry no value: the spell is decided by the class and specialization at rebuild
--- time (`SpecSpells.lua`, `adding-spec-resolved-actions.md`).
Constants.DISPEL                          = "dispel";
--- The second kind of friendly dispel, where a client's dispels come in two kinds: magic and
--- poison, while `DISPEL` is curse and disease. On a client whose table has one list for both
--- they cast the same spell (`splitting-the-camelot-dispel.md`).
Constants.DISPEL2                         = "dispel2";
Constants.RAIDBUFF                        = "raidbuff";
--- Several spells, one per branch, each picked by the target and combat
--- (`adding-spec-resolved-actions.md` §6).
Constants.RESURRECT                       = "resurrect";
Constants.COMMAND                         = "command";
Constants.WORLDMARKER                     = "worldmarker";
Constants.SETCUSTOM                       = "setcustom";
--- **On, off and toggle are three verbs, not one verb with a parameter.** Every other type has a
--- verb in `type` and an object in `value`; this one folded the verb into the value as a
--- `mode | index` bitpack. With the mode moved up, `value` carries one switch name and nothing else
--- (`redesigning-custom-states.md` §9-1).
---
--- **Three types rather than a `mode` field, because that adds no surface to validate.** A mode
--- nothing wrote is simply an unknown type, and what to do about an unknown type is a question that
--- has to be answered anyway. A `mode` field would have to turn away a sender's `mode = "explode"`
--- on its own, and it would sit in `ACTION_FIELDS` -- a whitelist every action passes through --
--- meaning nothing at all to the other fourteen types.
---
--- **Underscored.** The other type constants run words together (`"macrotext"`), but those read as
--- one word and `setswitchon` does not. `-` is out: the runtime already uses that character to join
--- a name to a mode (`/click DebindSwitch $state3-on`).
Constants.SETSWITCH_ON                    = "setswitch_on";
Constants.SETSWITCH_OFF                   = "setswitch_off";
Constants.SETSWITCH_TOGGLE                = "setswitch_toggle";
--- Gives the key back: Debind clears its own binding and whatever else is bound to the key takes it.
--- **Stored as `"unused"` up to version 7**, a name that read as an action turned off; the
--- `dbver <= 7` step turns those into blocks, so `"giveback"` is only ever a tail added since.
Constants.GIVEBACK                        = "giveback";
--- A record that wins the press and does nothing: what closes the self and focus tiers of a key that
--- holds one, and the whole key while `giveBackWhenNoActionRuns` is off, so no press falls through
--- to the game there (`dropping-the-game-fallback.md` §3, `giving-keys-back-when-no-action-runs.md`).
---
--- It is three things at once. The reader can pick it, `GIVEBACK` and `COMMAND` turn into it on the
--- binding (`FillBinding`), and the self and focus twins are built out of it.
Constants.BLOCK                           = "block";
--- Presses one action bar button the way its binding command would. `value` is that command's
--- name, so the row reads with the client's own `BINDING_NAME_*` and a saved `COMMAND` moves over
--- by changing its type (`dropping-the-game-fallback.md` §4).
Constants.ACTIONBUTTON                    = "actionbutton";
--- **An action whose type or value nothing can run on**, kept rather than deleted: `SanitizeAction`
--- moves what it held into `formerly` and the row stays with its key, place and conditions, so
--- [Replace] can bring it back with nothing else lost (`sanitizing-actions-with-one-function.md`
--- §6-6 item 2). `INVALID_ACTION` keeps it off the key.
Constants.INVALID                         = "invalid";

--- The binding commands `ACTIONBUTTON` takes, and where each one's slot is.
---
---   `index`     the button's place on its bar
---   `page`      a page that never moves; absent on the main bar, whose page the press works out
---   `extra`     on the page `GetExtraBarIndex()` answers, and nothing while `HasExtraActionBar()` is false
---   `pet`       the pet bar's `index`th action, which is `CastPetAction(index)` and no slot at all;
---               nothing while there is no pet
---   `stance`    the `index`th stance, pressed through `button` (`StanceBar:Select` is plain Lua)
---   `petBattle` the pet battle button pressed in its place during a pet battle, as
---               `PetBattleFrame_ButtonDown(id)` numbers them. Past the fifth there is none, and the
---               press does nothing, as the binding's own does (`SecureBindings.lua`'s
---               `StampPetBattleButtons`)
---
--- The pages are the `actionpage` each bar has in `MultiActionBars.xml`.
Constants.ACTION_BUTTON_COMMANDS          = {};
do
    local commands = Constants.ACTION_BUTTON_COMMANDS;
    for i = 1, 12 do
        commands["ACTIONBUTTON" .. i] = { index = i, petBattle = i };
    end
    local FIXED_BAR_PAGES = { 6, 5, 3, 4, 13, 14, 15 };
    for bar = 1, #FIXED_BAR_PAGES do
        for i = 1, 12 do
            commands["MULTIACTIONBAR" .. bar .. "BUTTON" .. i] = { index = i, page = FIXED_BAR_PAGES[bar] };
        end
    end
    commands.EXTRAACTIONBUTTON1 = { index = 1, extra = true };
    for i = 1, 10 do
        commands["BONUSACTIONBUTTON" .. i] = { index = i, pet = true };
        commands["SHAPESHIFTBUTTON" .. i] = { index = i, stance = true, button = "StanceButton" .. i };
    end
end

--- The action types that can take a unit.
---
--- **Written in one place.** `FillBinding` reads it (a type not on it has `binding.unit` cleared)
--- and so does the menu's Target row, through `ActionTakesUnit` (a type not on it gets no Target).
--- When it was copied by hand into the two, pet commands went into the menu's copy only, and **a
--- target could be picked and was then quietly dropped on the way to the binding**: the screen said
--- "Focus" and the macro that went out had none. Fixing one copy shows nothing, which is why there
--- is one value.
Constants.TYPES_WITH_UNIT                 = {
    [Constants.SPELL] = true,
    [Constants.ITEM] = true,
    -- **Same execution path as `ITEM`, so the same answer.** `SECURE_ACTIONS.item` hands its
    -- `unit` to `SecureCmdUseItem`, which passes it into `UseInventoryItem(slot, target)`. A
    -- healing trinket bound to a slot aims the way the item bound by id does.
    [Constants.USESLOT] = true,
    [Constants.PETACTION] = true,
    -- `SECURE_ACTIONS.action` hands its `unit` to `UseAction`.
    [Constants.ACTIONBUTTON] = true,
    [Constants.TARGET] = true,
    [Constants.FOCUS] = true,
    [Constants.TOGGLEMENU] = true,
    [Constants.DISPEL] = true,
    [Constants.DISPEL2] = true,
    [Constants.RAIDBUFF] = true,
    [Constants.RESURRECT] = true,
};

--- The types whose spell the class and specialization decide (`SpecSpells.lua`). They resolve to
--- a `SPELL` at rebuild time and carry no value of their own.
Constants.SPEC_RESOLVED_TYPES             = {
    [Constants.DISPEL] = true,
    [Constants.DISPEL2] = true,
    [Constants.RAIDBUFF] = true,
    [Constants.RESURRECT] = true,
};

--- What `value` is, per action type: the Lua types it may be, `|`-separated. **`false` is "this type
--- has no value"**, spelled out so that a type missing here is one nobody knows rather than one
--- with nothing to hold. `SanitizeAction` turns an action whose value does not fit into `INVALID`.
---
--- Every entry was taken from what the binding builder does with the value (`ButtonAttributes.lua`):
--- `item` goes through `format("item:%d", …)` as a number and onto `*item-` as it is as a string,
--- `worldmarker` through `_G["WORLD_MARKER" .. value]`, `petaction` through
--- `_G["SLASH_" .. value .. "1"]`, `macro` straight into the `*macro-` attribute.
Constants.VALUE_SHAPES = {
    -- A name is what a Clique profile stores (`importing-clique-profiles.md` §4).
    [Constants.SPELL]       = "number|string",
    -- A name, or a string of digits for a slot, is what a Clique profile stores
    -- (`importing-clique-profiles.md` §4). Both go on `*item-` as they are.
    [Constants.ITEM]        = "number|string",
    -- An `INVSLOT_*` number, which reaches the `*item-` attribute as a bare string and is read
    -- there as an inventory slot rather than an item id (`ButtonAttributes.lua`).
    [Constants.USESLOT]     = "number",
    [Constants.MOUNT]       = "number",
    [Constants.FLYOUT]      = "number",
    [Constants.WORLDMARKER] = "number",
    [Constants.SETCUSTOM]   = "number",
    -- A switch name, or none yet: the picker adds the row with no target and the switch is picked
    -- in the action's own menu afterwards (`redesigning-custom-states.md` §6-C). It is marked
    -- (`BINDING_ISSUE_SWITCH_NONE_SELECTED`) and does not bind.
    [Constants.SETSWITCH_ON]     = "string|nil",
    [Constants.SETSWITCH_OFF]    = "string|nil",
    [Constants.SETSWITCH_TOGGLE] = "string|nil",
    [Constants.MACRO]       = "string",
    [Constants.MACROTEXT]   = "string",
    [Constants.COMMAND]     = "string",
    -- A command nobody knows is not asked about here: it raises nothing and is marked
    -- (`UNKNOWN_ACTION_BUTTON`).
    [Constants.ACTIONBUTTON] = "string",
    [Constants.PETACTION]   = "string",
    [Constants.TARGET]      = false,
    [Constants.FOCUS]       = false,
    [Constants.TOGGLEMENU]  = false,
    [Constants.GIVEBACK]    = false,
    [Constants.BLOCK]       = false,
    -- The spell is the receiving character's class and specialization's to decide (`SpecSpells.lua`).
    [Constants.DISPEL]      = false,
    [Constants.DISPEL2]     = false,
    [Constants.RAIDBUFF]    = false,
    [Constants.RESURRECT]   = false,
    -- What it held is in `formerly`.
    [Constants.INVALID]     = false,
};

--- Which of the client's cast modifiers the press is holding, as one value: the self-cast one wins
--- where both are held, which is `SecureButton_GetModifiedUnit`'s order. Bits, because the solver
--- reads the column as a mask (`Solver.lua`), and a binding that has the column at all holds exactly
--- one of the three (`implementing-focus-and-self-cast.md` §3-5).
Constants.CASTMOD_NONE  = 1;
Constants.CASTMOD_SELF  = 2;
Constants.CASTMOD_FOCUS = 4;
Constants.CASTMOD_ALL   = 7;


--- Which of an action's fields are **conditions**. Conditions live inside `action.conditions`, and
--- what stays outside says nothing about when the action fires: `unit` is what it aims at and
--- `casting` is which press's row it stands in. Why the two heights split is carried by the
--- `dbver <= 5` step in `Migration.lua`.
---
--- **Do not read this table to ask whether a name is a condition, or what it holds.** Ask
--- `IsConditionField` or `ConditionFieldType`; only they also answer for the names that start with
--- a dollar sign, which are booleans.
---
--- **The value is the Lua type the condition is stored as**, `|`-separated where more than one is
--- real, and `SanitizeAction` drops a value that is not one of them.
Constants.CONDITION_FIELDS = {
    -- One row per unit name; what a row holds is `UNIT_CONDITION_FIELDS`.
    units = "table",
    groups = "number",
    -- **A mask of specialization indices per class id** (`Specs.lua`'s `MaskFor`). Keyed by class
    -- so that "while I am a warrior" needs no axis of its own and an action does not follow its
    -- indices to another class's tab (`giving-the-spec-condition-a-class-key.md`).
    specs = "table",
    -- **A table of specialization ids, each holding two lists of spell ids**: the talents that have
    -- to be taken and the ones that have to not be. A specialization with no key here is one the
    -- condition says nothing about (`adding-a-talent-condition.md` §2), which is what lets one action
    -- carry another class's talents without dying on this character.
    talents = "table",
    forms = "number",
    bonusbars = "number",
    bartakeover = "number",
    extrabar = "boolean",
    combat = "boolean",
    stealth = "boolean",
    -- The name of a spell, the id where the client could not name it, or `true` on a spec-resolved
    -- type (`making-known-a-spell-name.md`).
    known = "boolean|number|string",
    mounted = "boolean",
    indoors = "boolean",
    -- **지역이 무엇을 허락하는가지 내가 무엇을 하고 있는가가 아니다.** 나머지 불리언들과
    -- 결이 다른데, 탈것 액션 여럿을 한 키에 얹어 자리에 맞는 것이 나가게 하려면 이 둘이
    -- 있어야 갈라진다. 그게 이 축들이 있는 이유다.
    flyable = "boolean",
    advflyable = "boolean",
    -- **`flyable` asks what the zone allows; this asks whether the reader is off the ground.**
    -- One is the choice a mount key makes and the other is what happened after it.
    flying = "boolean",
    -- **Reads the same value as `bonusbars`**, and that is deliberate rather than a duplicate.
    -- Nobody looking for "while flying" finds it behind a bar offset, so the one offset worth
    -- naming gets its own axis. The pair a user can set that never holds is what
    -- `GetBindingIssue` reports (`Issues.lua`).
    skyriding = "boolean",
};

--- What one row of `conditions.units` holds, by name and Lua type. The menus write these and
--- nothing else (`ActionMenuTree.lua`'s `WriteUnitMode`, `UnitAxisBox`); the headless net holds the
--- spec fixtures to it (`tests/canonical.lua`).
---
--- `disabled` and `exists` are the row's mode, and the axes stay under a mode that does not read
--- them, remembered for when it is turned back (`UnitConditionForBinding`).
Constants.UNIT_CONDITION_FIELDS = {
    disabled = "boolean",
    exists = "boolean",
    reaction = "number",
    dead = "boolean",
    group = "number",
    role = "number",
    frameTypes = "number",
};

--- What may sit inside `casting`, by name and Lua type. Every value is a scalar. A spelling nobody
--- knows passes when it is a string, since every reader compares it against a spelling it does know
--- (`ActionBindings.lua`'s `CastingValue`) and so reads it as the default.
Constants.CASTING_FIELDS = {
    selfCastKey = "string",
    focusCastKey = "string",
    hoverCast = "string",
    hoverCastMode = "string",
    normalCast = "boolean",
    fallbackToSelf = "boolean",
    -- **네 이름은 클라이언트 CVar 이름 그대로다**, 그 값을 누르는 동안만 그 값으로 두는 줄들이라
    -- (`setting-the-clients-cast-automatics-per-action.md`). 셋째 값인 "게임 설정 그대로"는
    -- 이름이 없다: 값이 없는 것이 그것이다.
    autoSelfCast = "boolean",
    autoUnshift = "boolean",
    autoDismount = "boolean",
    autoDismountFlying = "boolean",
};

--- The issue categories. **Each names a control to mark, not a field.** Some, like `macro`,
--- have no action field of that name at all, and some conditions have no category.
---
--- **The table is here for one reason.** Asked with a category it does not hold, every `if` in
--- `EvaluateIssues` steps past it and the answer is always nil, which cannot be told from
--- "no issue".
Constants.BINDING_ISSUE_CATEGORIES = {
    key = true,
    groups = true,
    specs = true,
    -- 영웅 특성 둘을 한 조건에 같이 건 경우. 동시에 설 수 없으므로 어떤 상태에서도 안 맞는다.
    talents = true,
    forms = true,
    bonusbars = true,
    bartakeover = true,
    skyriding = true,
    units = true,
    -- 필드 이름이 아닌 하나. 액션이 **겨누는** 대상을 고르는 메뉴이고, 그 유닛에 걸린 조건이
    -- 아니다.
    unit = true,
    -- 매크로 이름이 가리키는 것이 없다. 조건이 아니라 액션 자체가 틀린 경우라 짚어 묻는
    -- 호출자가 없고, 갈래를 끄기 위한 이름으로만 쓰인다.
    macro = true,
    -- The command or flyout the action names is not one this client has (`UNKNOWN_PET_COMMAND`,
    -- `UNKNOWN_ACTION_BUTTON`, `UNKNOWN_FLYOUT`). The same kind of place as `macro`.
    command = true,
    -- 액션이 스위치를 잘못 가리킨다. 정의가 없는 이름을 부르거나(매크로 본문·조건·켜기 대상),
    -- 켜기/끄기/전환인데 아직 어느 스위치인지 안 골랐거나. 위와 같은 자리다.
    switches = true,
    -- 묻는 주문 이름이 조건문 파서를 못 탄다(`making-known-a-spell-name.md`).
    known = true,
    -- Cast Options: Hover Cast and Normal Cast leaving the plain presses nothing, by themselves
    -- (`NOTHING_RUNS`) or against a condition on the pointed unit (`CONDITIONS_NEVER`, which the
    -- unit's row carries as well).
    casting = true,
};

--- Is this a switch's name? **The `$` is the whole test.** A switch condition is stored under the
--- switch's own name (`action.conditions["$burst"]`) rather than in a field this file could list,
--- so nothing else tells one apart from the fixed condition names above.
---
--- Asked wherever a condition table is walked to pick the switches out of it: the solver's columns,
--- codegen's condition loop, the action tooltip, and the migration that decides which definitions
--- are still in use.
function Constants.IsSwitchName(name)
    return type(name) == "string" and strsub(name, 1, 1) == "$";
end

--- The most letters a switch's name may hold after its `$`: the boxes a name is typed in take no more
--- (`StaticPopups.lua`), but for the one that opens on a longer name a profile holds already. A row under a
--- longer one is dropped from a payload (`SanitizePayload`).
Constants.MAX_SWITCH_NAME_LETTERS = 31;

--- Is this a name a switch may be given? **Stricter than `IsSwitchName`**, which asks what a stored
--- key is and has to answer yes to whatever is already in a profile. A name that is stored already is
--- never asked this: one past the limit stands, and is renamed, merged and deleted like any other.
---
--- The pattern is `ParseMacroText`'s, and it is the same pattern for a reason that is not tidiness:
--- a name outside it cannot be written into a macro body at all. The parser drops the token and
--- the condition goes to the game as literal text. So a name this refuses is one the user could
--- never type where the list tells them to (section 6-B of `redesigning-custom-states.md`).
function Constants.IsValidSwitchName(name)
    -- Bytes are letters here: the pattern takes ASCII alone.
    return Constants.HasSwitchNameLetters(name) and #name - 1 <= Constants.MAX_SWITCH_NAME_LETTERS;
end

--- `IsValidSwitchName` but for the length.
function Constants.HasSwitchNameLetters(name)
    return type(name) == "string" and strmatch(name, "^%$[a-zA-Z0-9_]+$") ~= nil;
end

--- The most letters the Switches tab's box takes for a switch's expression, typed there. **A limit on
--- typing and not on what a row may hold**: a rename lengthens the expressions that call the switch, a shared
--- string carries its sender's, and nothing that reads one stops at a length.
Constants.MAX_SWITCH_EXPR_LETTERS = 100;

--- The letters of an expression, **counted as the box counts them**, `||` as one: the Switches tab's
--- box is set to count no invisible letters (`InitExprBox`), and such a box counts the `||` a typed `|`
--- becomes as one letter. Counted as two, a full box with a `|` in it would be refused.
function Constants.CountSwitchExpressionLetters(expr)
    return strlenutf8((expr:gsub("||", "|")));
end

--- The letters the box may hold when it opens on `stored` (nil for none), which are also the most a commit
--- out of it is taken with (`CommitSwitchExpr`). **Never fewer than `stored` has**: the box cuts a longer text
--- as it is put in (`SetText`), and writes back what it holds when the focus leaves it, so a reader who only
--- clicked in and out would lose the end of it.
function Constants.SwitchExpressionLetterLimit(stored)
    return math.max(Constants.MAX_SWITCH_EXPR_LETTERS, stored and Constants.CountSwitchExpressionLetters(stored) or 0);
end

--- Is this an expression a switch row may hold? Asked at the two doors an expression comes in by:
--- the Switches tab's box stores no other (`CommitSwitchExpr`), and a payload row holding another
--- is dropped (`SanitizePayload`). The box asks its letters besides (`SwitchExpressionLetterLimit`).
---
--- **A `|` has to come doubled, not be absent.** A lone one is the client's markup (the row's tooltip
--- draws the expression as it is); `||` draws as one `|`. Our box hands a typed `|` back as `||`, so
--- refusing every `|` would refuse what the box itself wrote and drop it again from a string we made.
function Constants.IsValidSwitchExpression(expr)
    return type(expr) == "string" and not strfind(expr, "%c")
        and not strfind((expr:gsub("||", "")), "|", 1, true);
end

--- The Lua type a condition under `name` is stored as, or nil where `name` is no condition. A
--- switch's name is a condition of its own, held as a boolean.
function Constants.ConditionFieldType(name)
    return Constants.CONDITION_FIELDS[name] or (Constants.IsSwitchName(name) and "boolean") or nil;
end

--- 이 이름이 조건 필드인가. 스위치 이름까지 같이 답한다.
function Constants.IsConditionField(name)
    return Constants.ConditionFieldType(name) ~= nil;
end

--- **The names the five numbered rows became.** Nothing here says how many switches there can be:
--- everything that used to walk `1..MAX_NUM_SWITCHES` looking for switches walks what is actually
--- there. A binding's conditions and the definitions that exist are what get walked, so a name
--- outside this list reaches the solver and codegen like any other. Stage 3c took the last count
--- off the creating end as well, so there is no upper bound anywhere any more
--- (`redesigning-custom-states.md` §6-C).
---
--- **Storage does not use this.** A definition is filed under its own name, so a number is no
--- longer an identity a switch has. §6-B's list took that away and the `dbver` 6 step moved the
--- numbered rows over.
---
--- **One job is left, and it belongs to migration.** `MigrateSwitches` in `Migration.lua` reads a
--- stored number and needs the name that row becomes, and the `dbver` 5 `setstate` bitpack carries an
--- index that needs the same. Nothing on the live path asks: a profile holding `$state3` holds it
--- exactly the way it holds `$burst`, and every list, menu and tooltip calls it by the name it is
--- filed under.
---
--- **`SWITCH_INDICES` went with the count** (3c). It answered "is this one of the five" for two
--- callers. One was the create gate, which was the whole of what kept a profile to five switches.
--- The other was a numbered label the Switches tab already contradicted by drawing `$state3`
--- beside it.
Constants.SWITCH_NAMES = { "$state1", "$state2", "$state3", "$state4", "$state5" };

--- **Strings, so a mode nothing wrote matches nothing.** A number carries neighbours: one that is
--- off by one is a different mode, and a gap in the numbering can never be closed without silently
--- reinterpreting every stored definition. A name that is none of these three matches no reader,
--- and every reader compares with `==` -- no arithmetic, no index, no sort.
---
--- **`IGNORE` is not a value the switch has, it is the condition going away.** The other two answer
--- true or false; this one takes the term out of the binding (`GetBindingInfoForAction`) and out of
--- the macro conditional (`EmitMacroTextArg`), so what was written `[$name]` reads as if nothing had
--- been written there. Off and ignored are opposite answers for a binding carrying only that one
--- condition: off kills it, ignored makes it unconditional.
---
--- The old numbers live on in three places, all of which have to keep speaking a language this
--- table no longer does: `MigrateSwitches` in `Migration.lua`, the v1 step in `Export.lua` that
--- raises a shared string's manifest, and the `dbver` 5 builder in `DevSeed.lua` that plants what
--- those two read.
Constants.SWITCH_MODES = {
    MANUAL = "manual",
    EXPR   = "expr",
    IGNORE = "ignore",
};

--- The three types, to the mode string the restricted side is handed. **Telling the type and
--- reading the mode out of it are one lookup.
---
--- The values are attribute values, not locale keys. Where they go out is the second half of
--- `/click DebindSwitch $state3-on` (`ButtonAttributes.lua`); what goes on screen is keyed off the
--- type name instead.
Constants.SETSWITCH_MODES = {
    [Constants.SETSWITCH_ON]     = "on",
    [Constants.SETSWITCH_OFF]    = "off",
    [Constants.SETSWITCH_TOGGLE] = "toggle",
};


Constants.MACROTEXT_ARG_UNIT   = 1;
Constants.MACROTEXT_ARG_SWITCH = 2;
--- `@@`, the unit the press aims at. Not a `MACROTEXT_ARG_UNIT` named `@`: every reader of those
--- takes the name for an alias (`_unitsSeen`).
Constants.MACROTEXT_ARG_PRESS_UNIT = 3;


-- Importance Values
Constants.DEFAULT_IMPORTANCE           = 3;
Constants.MIN_IMPORTANCE               = 1;
Constants.MAX_IMPORTANCE               = 5;

Constants.GROUP_NONE                 = 2 ^ 0;
Constants.GROUP_PARTY                = 2 ^ 1;
Constants.GROUP_RAID                 = 2 ^ 2;
Constants.GROUP_ALL                  = 2 ^ 3 - 1;

--- The last form a condition can name. A form past it is no form, as `[noform:1/…/10]` holds there.
Constants.MAX_FORM                   = 10;
Constants.FORM_ALL                   = 2 ^ (Constants.MAX_FORM + 1) - 1;

-- **The index the initial specialization sits at, for every class.** It is not the count of a
-- class's specializations and no loop may run to it: a class with two specializations has 1, 2 and
-- 5, and nothing at 3 or 4 (measured 2026-09-09). A class's specializations are counted with
-- `C_SpecializationInfo.GetNumSpecializationsForClassID` and this index is visited on top of that.
--
-- The initial specialization carries no name, and it carries a real specialization id of its own
-- that differs by class (the druid's is 1447 and the rogue's 1453, measured the same day).
-- `C_SpecializationInfo.GetSpecialization()` answers 5 on a character sitting in one.
--
-- **This axis is filtered out before the solver and never reaches the restricted environment**
-- (`Debind.lua`'s `BuildKeyMap`). It is the one condition that cannot change while the reader is
-- in combat, and the change fires `ACTIVE_PLAYER_SPECIALIZATION_CHANGED`, which rebuilds.
Constants.INITIAL_SPEC_INDEX         = 5;

--- The bit that stands for one specialization index, 1..`INITIAL_SPEC_INDEX`. **A class held whole
--- carries every bit it has**, and how many that is differs by class, so what stands for all of
--- them is `ClassSpecMask` rather than a constant.
function Constants.SpecIndexFlag(index)
    return 2 ^ (index - 1);
end

--- Every bit a stored specialization mask can hold on any client, 1..`INITIAL_SPEC_INDEX`. **Not what
--- a class holds whole**, which is `ClassSpecMask` and differs by client. A bit past this one stands
--- for no specialization anywhere, so `SanitizeAction` takes it off without asking which client wrote
--- the value.
Constants.SPEC_INDEX_ALL             = 2 ^ Constants.INITIAL_SPEC_INDEX - 1;

-- **The one place this number is written.** It was two: this, and a
-- `MAX_BONUS_ACTIONBAR_OFFSET` that the window and the condition menu drew their checkboxes
-- from. Same fact, two names, and only this one reaching `BONUSBAR_ALL` -- so raising the
-- window's would offer a box whose bit no mask here spans, and raising this one would leave
-- "every box ticked" no longer meaning "no condition". The same duplication `TYPES_WITH_UNIT`
-- above was made single for, in the same file.
Constants.MAX_BONUSBAR_OFFSET        = 5;
Constants.BONUSBAR_ALL               = 2 ^ (Constants.MAX_BONUSBAR_OFFSET + 1) - 1;

-- Which offset the skyriding bar comes up on.
Constants.BONUSBAR_SKYRIDING         = 5;

-- **What has taken the main action bar over** (`turning-replaced-action-bar-into-bar-takeover.md`).
-- One axis with a box per cell, because conditions only AND: "a replaced bar or a pet battle" on one
-- action is two cells of one axis, and two axes could not say it.
--
-- **A pet battle is asked first, and that order is what makes this a partition.** Whether a
-- vehicle's bar can be up in a battle was never measured; asked first, a battle is its own cell
-- either way. `REPLACED` is the four bars `[vehicleui][possessbar][overridebar][shapeshift]` answer,
-- told apart nowhere: which one a fight uses cannot be seen on screen.
Constants.BARTAKEOVER_NONE           = 2 ^ 0;
Constants.BARTAKEOVER_REPLACED       = 2 ^ 1;
Constants.BARTAKEOVER_PETBATTLE      = 2 ^ 2;
Constants.BARTAKEOVER_ALL            = 2 ^ 3 - 1;
--- Each cell and its label, in the order the condition menu draws its boxes and the tooltip its lines.
Constants.BARTAKEOVER_CELLS = {
    { Constants.BARTAKEOVER_NONE, "CONDITION_BARTAKEOVER_NONE" },
    { Constants.BARTAKEOVER_REPLACED, "CONDITION_BARTAKEOVER_REPLACED" },
    { Constants.BARTAKEOVER_PETBATTLE, "CONDITION_BARTAKEOVER_PETBATTLE" },
};


-- Unit Frame Reactions
Constants.REACTION_HELP  = 2 ^ 0;
Constants.REACTION_HARM  = 2 ^ 1;
Constants.REACTION_OTHER = 2 ^ 2;
Constants.REACTION_ALL   = 2 ^ 3 - 1;
Constants.REACTION_NONE  = 2 ^ 4;


-- Unit Frame Types
Constants.FRAMETYPE_UNKNOWN = 2 ^ 0;
Constants.FRAMETYPE_PLAYER  = 2 ^ 1;
Constants.FRAMETYPE_PET     = 2 ^ 2;
Constants.FRAMETYPE_GROUP   = 2 ^ 3;
Constants.FRAMETYPE_TARGET  = 2 ^ 4;
Constants.FRAMETYPE_BOSS    = 2 ^ 5;
Constants.FRAMETYPE_ARENA   = 2 ^ 6;
Constants.FRAMETYPE_ALL     = 2 ^ 7 - 1;


-- Judgment Cells
--
-- The cells of a judgment item's columns that no condition axis has (`Judgment.lua`). Here rather
-- than there because the loop measures them in the restricted environment, and the numbers it bakes
-- have to be the ones the items were built with.
Constants.JUDGMENT_TRUE          = 2 ^ 0;
Constants.JUDGMENT_FALSE         = 2 ^ 1;
-- A switch nobody has written answers neither value at the press (`States[name] ~= v`).
Constants.JUDGMENT_SWITCH_UNSET  = 2 ^ 2;
-- Off a party or raid frame, or with no role map up, the press does not test a role at all.
Constants.JUDGMENT_ROLE_UNMEASURED = 2 ^ 4;
-- With nothing pointed at, or a frame whose unit is gone, `t.frameTypes` fails whatever it holds.
Constants.JUDGMENT_FRAMETYPE_NOFRAME = 2 ^ 7;


-- Unit States
--
-- What one unit can be, as a single axis: absent, or present in one of three ways. Exactly
-- one is true of a unit at any moment, which is what lets `Solver.lua` treat a unit condition
-- as a set on this axis and reason about coverage with plain bit ops.
--
-- The pointed frame's unit rides this axis under the name "unitframe" (`BuildUnitStates`),
-- so a `unitframe` condition and a unit condition aimed at the same unit cannot describe it two
-- different ways.
--
-- **The axis is a product**: absent, or (one of three reactions) x (alive or dead). Life is
-- folded in here rather than given a column of its own, because "absent, or present and alive"
-- is not a rectangle in (reaction, life) -- absent has no life value to constrain, so a life
-- column of {alive} would drop half of that condition and the box would come out narrower than
-- the condition it stands for. Narrow boxes get deleted for reasons they never asked for.
--
-- **A per-unit condition does not widen this enumeration**, and the group axis is the one that
-- settled it (`UNITGROUP_*` below). A product taken over every axis the addon has runs out of
-- room quickly: the ceiling is 31 bits, since `bit.bnot` returns a signed 32-bit value and bit 31
-- turns a mask negative. The product belongs to a key, not to the codebase -- `Solver.lua` builds
-- its columns per key already, so it only has to span the axes that key's bindings actually
-- constrain, and storage keeps one mask per axis instead of one packed value. A key that never
-- asks where a unit stands in the group pays nothing for that axis existing.
--
-- Only the solver sees the product. The runtime keeps one field per axis and compares them
-- separately, because it never has to reason about coverage -- it only asks whether the unit's
-- current value is in the condition. `BuildUnitStates` is the seam between the two.
Constants.UNITSTATE_NONE        = 2 ^ 0;
Constants.UNITSTATE_HELP_ALIVE  = 2 ^ 1;
Constants.UNITSTATE_HELP_DEAD   = 2 ^ 2;
Constants.UNITSTATE_HARM_ALIVE  = 2 ^ 3;
Constants.UNITSTATE_HARM_DEAD   = 2 ^ 4;
Constants.UNITSTATE_OTHER_ALIVE = 2 ^ 5;
Constants.UNITSTATE_OTHER_DEAD  = 2 ^ 6;

-- Named sets over that product. **`UNITSTATE_HELP` still means "friendly, either way"**, which is
-- what it meant when life was not on the axis -- so anything already written against it keeps its
-- meaning as the axis widens. That is the property to preserve when the next axis arrives.
Constants.UNITSTATE_HELP   = Constants.UNITSTATE_HELP_ALIVE + Constants.UNITSTATE_HELP_DEAD;
Constants.UNITSTATE_HARM   = Constants.UNITSTATE_HARM_ALIVE + Constants.UNITSTATE_HARM_DEAD;
Constants.UNITSTATE_OTHER  = Constants.UNITSTATE_OTHER_ALIVE + Constants.UNITSTATE_OTHER_DEAD;

Constants.UNITSTATE_ALIVE  = Constants.UNITSTATE_HELP_ALIVE + Constants.UNITSTATE_HARM_ALIVE
                           + Constants.UNITSTATE_OTHER_ALIVE;
Constants.UNITSTATE_DEAD   = Constants.UNITSTATE_HELP_DEAD + Constants.UNITSTATE_HARM_DEAD
                           + Constants.UNITSTATE_OTHER_DEAD;

Constants.UNITSTATE_EXISTS = Constants.UNITSTATE_ALIVE + Constants.UNITSTATE_DEAD;
Constants.UNITSTATE_ALL    = Constants.UNITSTATE_EXISTS + Constants.UNITSTATE_NONE;


-- The group role of the hovered frame's unit. **Its own column, not a wider product above** --
-- the paragraph over `UNITSTATE_NONE` says why, and this is the axis it was written for.
--
-- **Only the hovered frame's unit can answer.** The map that backs this is keyed by group unit
-- tokens (`UnitWatch.lua`), and a group frame is the only thing that hands us one: the same person
-- reached as `target` arrives under a token the map has never heard of. `player` is not a way
-- round it either -- in a raid the client enumerates the reader as `raidN`, so that token is in
-- the map in a party and missing in a raid.
--
-- `UNKNOWN` is a value on the axis and not the absence of one. A unit off the map is one we
-- cannot answer for, and a reader who asks for it is asking for exactly that case.
Constants.ROLE_TANK    = 2 ^ 0;
Constants.ROLE_HEALER  = 2 ^ 1;
Constants.ROLE_DAMAGER = 2 ^ 2;
Constants.ROLE_NONE    = 2 ^ 3;

Constants.ROLE_ALL     = Constants.ROLE_TANK + Constants.ROLE_HEALER
                       + Constants.ROLE_DAMAGER + Constants.ROLE_NONE;

-- How many slots a role header gets while the map is on. A raid holds forty, and
-- `SecureGroupHeaders` truncates at `maxColumns * unitsPerColumn` anyway, so this is the whole
-- group and there is no case above it.
Constants.MAX_ROLE_SLOTS   = MAX_RAID_MEMBERS;


-- Where a unit stands in the reader's own group.
--
-- **`GROUP_*` above is a different axis.** That one asks about the reader and lives in
-- `conditions.groups`; this asks about a named unit and lives in `conditions.units[unit].group`.
-- The prefix is what keeps them apart, and `UNITSTATE_*` set the precedent for naming the unit
-- side that way.
--
-- **These three overlap, which is what parts them from every other mask here.** A raid member in
-- the reader's own subgroup answers true to both `UnitPlayerOrPetInParty` and
-- `UnitPlayerOrPetInRaid` (measured 2026-09-07). So they are not a partition and cannot be a
-- solver column: what the solver gets is `UNITGROUPCELL_*` below, and `BuildUnitStates` is
-- the seam.
--
-- That overlap is the whole point of the axis. Ticking `PARTY` alone still reaches the people
-- beside you once the party becomes a raid, which an exclusive three-value axis could not say.
Constants.UNITGROUP_NONE  = 2 ^ 0;
Constants.UNITGROUP_PARTY = 2 ^ 1;
Constants.UNITGROUP_RAID  = 2 ^ 2;
Constants.UNITGROUP_ALL   = 2 ^ 3 - 1;

-- The same axis as a partition, for `Solver.lua` and nothing else. **Never on screen**: the last
-- two would have to be explained in terms of subgroups, and the checkbox the reader ticks is the
-- overlapping form above.
--
-- Named for which of the two predicates hold, because that is all they are. A name that tried to
-- carry "in the raid but not in my subgroup" in one word did not read.
--
--   NEITHER  not in the reader's group at all
--   PARTY    in the party, which is not a raid
--   RAID     in the raid, in another subgroup
--   BOTH     in the raid, in the reader's own subgroup
--
-- **No chain makes these exclusive**; both predicates are read and the pair picks the cell. So
-- this axis is not on `Solver.lua`'s list of columns that a reordering would quietly break.
Constants.UNITGROUPCELL_NEITHER = 2 ^ 0;
Constants.UNITGROUPCELL_PARTY   = 2 ^ 1;
Constants.UNITGROUPCELL_RAID    = 2 ^ 2;
Constants.UNITGROUPCELL_BOTH    = 2 ^ 3;
Constants.UNITGROUPCELL_ALL     = 2 ^ 4 - 1;

-- Which cells one ticked box covers. The overlap lives here and nowhere else.
Constants.UNITGROUP_TO_CELLS = {
    [Constants.UNITGROUP_NONE]  = Constants.UNITGROUPCELL_NEITHER,
    [Constants.UNITGROUP_PARTY] = Constants.UNITGROUPCELL_PARTY + Constants.UNITGROUPCELL_BOTH,
    [Constants.UNITGROUP_RAID]  = Constants.UNITGROUPCELL_RAID + Constants.UNITGROUPCELL_BOTH,
};

--- The mask conditions, each to every bit it can hold. A bit past that is no box in any menu.
Constants.CONDITION_MASKS = {
    groups = Constants.GROUP_ALL,
    forms = Constants.FORM_ALL,
    bonusbars = Constants.BONUSBAR_ALL,
    bartakeover = Constants.BARTAKEOVER_ALL,
};

--- The same for the masks inside one row of `conditions.units`. **All-on is stored as none there**
--- (`ActionMenuTree.lua`'s `UnitAxisBox`), where the four above keep it.
Constants.UNIT_CONDITION_MASKS = {
    reaction = Constants.REACTION_ALL,
    group = Constants.UNITGROUP_ALL,
    role = Constants.ROLE_ALL,
    frameTypes = Constants.FRAMETYPE_ALL,
};


-- Binding Issues
--- The restricted environment has no `IsMetaKeyDown` (`RestrictedEnvironment.lua` lists Alt, Ctrl
--- and Shift and stops), so the snippet that picks a click's list cannot tell META apart, and
--- `GetModifierIndex` folds the prefix to 0 -- the unmodified click's slot.
Constants.BINDING_ISSUE_NOT_SUPPORTED_META_CLICK          = "NOT_SUPPORTED_META_CLICK";
Constants.BINDING_ISSUE_CONDITIONS_NEVER                  = "CONDITIONS_NEVER";
Constants.BINDING_ISSUE_FORMS_NONE_SELECTED               = "FORMS_NONE_SELECTED";
Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED           = "BONUSBARS_NONE_SELECTED";
Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED         = "BARTAKEOVER_NONE_SELECTED";
Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED              = "GROUPS_NONE_SELECTED";
Constants.BINDING_ISSUE_SPECS_NONE_SELECTED               = "SPECS_NONE_SELECTED";
Constants.BINDING_ISSUE_HOVER_NONE_SELECTED               = "HOVER_NONE_SELECTED";
-- **The name goes into a macro conditional as it stands**, so a comma ends the condition and a
-- `]` ends the group. Neither raises anything: the conditional parses into something else and the
-- key answers a question nobody asked (`making-known-a-spell-name.md`).
Constants.BINDING_ISSUE_KNOWN_NAME_UNPARSABLE             = "KNOWN_NAME_UNPARSABLE";
-- No box ticked in a unit's group block. **Its own code, on the same categories the unit's other
-- axes use.** The category picks which control is marked and the block lives in those menus, so it
-- is the right one; what a shared code would get wrong is the sentence, because a zero here is one
-- axis empty rather than the unit having no state left at all.
--
-- Read off the stored row, not off a binding: a row with its group block empty is empty whatever
-- unit its bindings aim at, so the answer needs none of them.
Constants.BINDING_ISSUE_UNITGROUPS_NONE_SELECTED          = "UNITGROUPS_NONE_SELECTED";
-- No reaction, and no role on the pointed frame's row. **One axis, one code**, for the reason the
-- group block above has its own: a zero on one axis is nothing picked, and `CONDITIONS_NEVER` says
-- two menus disagree, which sends the reader looking for a contradiction that is not there.
Constants.BINDING_ISSUE_REACTIONS_NONE_SELECTED           = "REACTIONS_NONE_SELECTED";
-- **A role is only measured on a party or raid frame** (`SecureBindings.lua`), so no role picked
-- is three answers by the frame types beside it. With party and raid frames only, nothing is left:
-- this code. Beside other frame types, the action still runs over those: the one below. Without
-- party and raid frames, the role narrows nothing and there is no code at all.
Constants.BINDING_ISSUE_ROLES_NONE_SELECTED               = "ROLES_NONE_SELECTED";
Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES        = "ROLES_NONE_ON_GROUP_FRAMES";
-- The Resolved Unit row empty on one of those two axes, on an action with a fallback that stands
-- (`fallbackToSelf`), which does not ask the row. **Kept, the way the role code above is**: the
-- fallback still runs, and the reader is still told, since an empty row is not what anybody meant
-- (`falling-back-when-the-resolved-unit-fails.md` 3-5).
Constants.BINDING_ISSUE_REACTIONS_NONE_FALLS_BACK         = "REACTIONS_NONE_FALLS_BACK";
Constants.BINDING_ISSUE_UNITGROUPS_NONE_FALLS_BACK        = "UNITGROUPS_NONE_FALLS_BACK";
Constants.BINDING_ISSUE_UNDEFINED_SWITCH                  = "UNDEFINED_SWITCH";
-- An on/off/toggle action that does not say **which** switch yet. The picker adds exactly one of
-- these. It offers one row instead of three per switch, and the switch is chosen in the action's
-- own menu afterwards (§6-C of `redesigning-custom-states.md`).
--
-- **A fourth `*_NONE_SELECTED`, not a variant of the code above.** "You have not picked one" and
-- "the one you picked is gone" send the reader to two different places, and the three existing
-- members of that family are the shape a half-made action already has here.
Constants.BINDING_ISSUE_SWITCH_NONE_SELECTED              = "SWITCH_NONE_SELECTED";
-- The action names a macro that is in neither this account's nor this character's macro store. The
-- only issue code about **what the action points at** rather than the conditions around it.
Constants.BINDING_ISSUE_MISSING_MACRO                     = "MISSING_MACRO";
-- Hover Cast's "don't run while pointing" with Normal Cast off: no plain press is left, so the action
-- makes no binding at all, the held twins included (`deciding-what-a-press-runs.md` §3-2). **An issue
-- and left out** (2026-10-04, owner): only those twins would be left, and they vary a press the
-- action no longer has. Turning the action off closes it too, and keeps what it was set with.
Constants.BINDING_ISSUE_NOTHING_RUNS                      = "NOTHING_RUNS";
-- A left or right click with no modifier answers one press, a click on a unit frame, and the action
-- carries [when there is none] on a unit that is always there on such a click: the frame's own unit,
-- or `mouseover`, which the client sets to that same unit (`deciding-what-a-press-runs.md` §0, §6 #48,
-- #49). **Not `CONDITIONS_NEVER`**, which says the conditions cannot all be true at once. Here one
-- condition is enough and nothing is wrong with it; what it cannot meet is the key.
--
-- **One state, two codes, because the sentence has two readers.** They are raised together by one
-- check and carry the same outcome; what differs is what the reader is looking at
-- when they meet it, the key or the condition. A code is how a sentence is found (`BINDING_ERROR_`
-- plus the code, in the tooltip and in the menu alike), so two sentences need two codes.
Constants.BINDING_ISSUE_KEY_RULED_OUT                     = "KEY_RULED_OUT";
Constants.BINDING_ISSUE_CONDITION_NEVER_ON_KEY            = "CONDITION_NEVER_ON_KEY";
-- The value names a command this client does not have: a pet command with no slash command, a
-- binding command that presses no action button. **Wrong in itself, so the action is skipped**
-- (owner, 2026-10-07). A command the game merely has nothing to do for right now -- no pet out --
-- is not one of these: it is sent, and the game answers it.
Constants.BINDING_ISSUE_UNKNOWN_PET_COMMAND               = "UNKNOWN_PET_COMMAND";
Constants.BINDING_ISSUE_UNKNOWN_ACTION_BUTTON             = "UNKNOWN_ACTION_BUTTON";
-- The same for a flyout id this client has no flyout for at all. One it has and this character has
-- not learned, or has emptied, is not this: it goes out and opens nothing (`DescribeBinding`).
Constants.BINDING_ISSUE_UNKNOWN_FLYOUT                    = "UNKNOWN_FLYOUT";
-- **A value no build of this addon writes**: only hand-made data holds one, a SavedVariables or a
-- share string edited by hand. One code for all of them and no menu painted (2026-10-08, owner):
-- what was typed is not ours to explain, and not ours to repair either.
Constants.BINDING_ISSUE_INVALID_ACTION                    = "INVALID_ACTION";


-- **Every issue is drawn the same way** (owner, 2026-10-07; `giving-keys-back-when-no-action-runs.md`
-- 1-1). What happens to the action is the code's outcome below, and either outcome is the action
-- being skipped sometimes or always, so there is nothing left for a second way of drawing to say.
--
-- **A state the reader may have meant is not an issue at all.** A mark they can only clear by
-- choosing a value they do not want is a mark they cannot clear, so an action the reader turned
-- off says so as a reason it does not run (the window's `GetNotRunningReason`), not as a code
-- (`reorganizing-binding-issues.md` section 2-3).
--
-- **Every code is a fault of the action itself, and why an action is not firing right now is a
-- separate axis** (2026-09-06, owner). Being covered by a neighbour on the same key (`Solver.lua`'s
-- `IsUnreachableAction`) and having a specialization condition that does not hold
-- (`SpecConditionHolds`) are each answered on their own, so that neither can take the slot the
-- other needs.

-- What an issue does to its action. **The one place `BuildKeyMap` asks**, so the category does not
-- decide it: a code painted on the key box need not let go of the key.
--
--   OMIT     left out of `KeyMap`: the next action on the key takes the press, and with none left
--            the key's end does (`giving-keys-back-when-no-action-runs.md`)
--   KEEP     on the key as the bindings it makes
--
-- **No outcome takes the key itself** (owner, 2026-10-07). An issue is about its action alone. The
-- one that did, the game menu key, went when Escape stopped being kept as a key at all
-- (`MigrateLayer`'s 7 -> 8 step, `SanitizeAction`).
--
-- **Lower is stronger**, and an action carrying several issues reports the strongest.
Constants.ISSUE_OUTCOME_OMIT    = 1;
Constants.ISSUE_OUTCOME_KEEP    = 2;

--- **A code with no row here is OMIT** (`Issues.lua`'s `IssueOutcome`): leaving the action out is the
--- direction that cannot fire something nobody meant.
Constants.BINDING_ISSUE_OUTCOMES = {
    -- The key is fine; this action cannot go out on it. Left out, the key writes no click-casting
    -- list, which is what stops it taking the unmodified click's slot.
    [Constants.BINDING_ISSUE_NOT_SUPPORTED_META_CLICK]          = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_CONDITIONS_NEVER]                  = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_FORMS_NONE_SELECTED]               = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED]           = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED]         = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED]              = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_SPECS_NONE_SELECTED]               = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_HOVER_NONE_SELECTED]               = Constants.ISSUE_OUTCOME_OMIT,
    -- Left in, the key answers a question nobody asked.
    [Constants.BINDING_ISSUE_KNOWN_NAME_UNPARSABLE]             = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_UNITGROUPS_NONE_SELECTED]          = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_REACTIONS_NONE_SELECTED]           = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_ROLES_NONE_SELECTED]               = Constants.ISSUE_OUTCOME_OMIT,
    -- It still runs over every frame that is not a party or raid frame.
    [Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES]        = Constants.ISSUE_OUTCOME_KEEP,
    [Constants.BINDING_ISSUE_REACTIONS_NONE_FALLS_BACK]         = Constants.ISSUE_OUTCOME_KEEP,
    [Constants.BINDING_ISSUE_UNITGROUPS_NONE_FALLS_BACK]        = Constants.ISSUE_OUTCOME_KEEP,
    [Constants.BINDING_ISSUE_UNDEFINED_SWITCH]                   = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_SWITCH_NONE_SELECTED]              = Constants.ISSUE_OUTCOME_OMIT,
    -- Left in, the press finds no macro and does nothing where the next action could have run.
    [Constants.BINDING_ISSUE_MISSING_MACRO]                     = Constants.ISSUE_OUTCOME_OMIT,
    -- There is nothing to leave in or out; the key stays held, so the next action on it answers.
    [Constants.BINDING_ISSUE_NOTHING_RUNS]                      = Constants.ISSUE_OUTCOME_OMIT,
    -- The binding the solver keeps could never match at the press, so it is left off the key and the
    -- click reaches the frame rather than doing nothing.
    [Constants.BINDING_ISSUE_KEY_RULED_OUT]                     = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_CONDITION_NEVER_ON_KEY]            = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_UNKNOWN_PET_COMMAND]               = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_UNKNOWN_ACTION_BUTTON]             = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_UNKNOWN_FLYOUT]                    = Constants.ISSUE_OUTCOME_OMIT,
    [Constants.BINDING_ISSUE_INVALID_ACTION]                    = Constants.ISSUE_OUTCOME_OMIT,
};


--- Both of these are **sets**. They carried a number each until the macro parser stopped baking
--- `%N$s` templates keyed by the number, and a number nobody reads is read by a person as an
--- order that means something.
local BASIC_UNITS                                   = {
    mouseover = true,
    player = true,
    pet = true,
    target = true,
    focus = true,
    none = true,
};

local SPECIAL_UNITS                                 = {
    tank = true,
    healer = true,
    maintank = true,
    mainassist = true,
    custom1 = true,
    custom2 = true,
    unitframe = true,
};

Constants.BASIC_UNITS                               = BASIC_UNITS;
Constants.SPECIAL_UNITS                             = SPECIAL_UNITS;


-- 키 문자열 파싱. 순수 Lua라 와우 없이도 돌고, Solver.lua가 unitframe 컬럼에서 쓴다.
-- Solver.lua는 Misc.lua보다 먼저 로드되므로 여기에 둔다.
local MOUSE_BUTTONS = {};
for i = 1, 5 do
    MOUSE_BUTTONS["BUTTON" .. i] = i;
end

--- **The order a binding string spells its modifiers in**, the one the client drops them in when
--- a chord has no binding of its own (`handing-the-rest-of-a-key-to-the-game.md` section 6-2, measured).
Constants.MODIFIER_ORDER = { "ALT", "CTRL", "SHIFT", "META" };
local IS_KEY_MODIFIER = { ALT = true, CTRL = true, SHIFT = true, META = true };

--- A key's modifiers into `mods` as a set, and the key under them. `CTRL--` is the minus key under
--- CTRL.
function DebindPrivate.SplitKeyModifiers(key, mods)
    wipe(mods);
    local rest = key;
    while (true) do
        local mod, after = rest:match("^(%u+)%-(.+)$");
        if (not mod or not IS_KEY_MODIFIER[mod]) then
            return rest;
        end
        mods[mod] = true;
        rest = after;
    end
end

--- The binding string for the modifiers set in `mods` over `base`, in `MODIFIER_ORDER`.
function DebindPrivate.JoinKeyModifiers(mods, base)
    local prefix = "";
    for _, mod in ipairs(Constants.MODIFIER_ORDER) do
        if (mods[mod]) then
            prefix = prefix .. mod .. "-";
        end
    end
    return prefix .. base;
end

--- 수식어 접두사를 **와우의 정규 순서**(`ALT-CTRL-SHIFT-`)로 다시 쓴다.
---
--- 저장된 키에서 떼어낸 접두사는 순서가 뒤집혀 있을 수 있다(손으로 고친 프로필, 가져온
--- 프로필). 그러면 두 가지가 어긋난다:
---
---   속성 이름   게임은 정규 순서로만 조회하므로 `SHIFT-ALT-type2`는 **아무도 안 본다.**
---               그 바인딩은 원래부터 안 나갔다
---   색인        `GetModifierIndex`는 순서를 안 보므로 `ALT-SHIFT-`와 같은 칸을 쓴다.
---               그래서 **안 나가던 키가 멀쩡한 키의 칸을 덮어쓴다**
---
--- 둘을 같은 접두사에서 뽑으면 둘 다 닫힌다. 덤으로 비정규 접두사로 저장된 키도 살아난다.
local function CanonicalModifierPrefix(prefix)
    if (not prefix or prefix == "") then
        return nil;
    end
    local canonical = "";
    if (prefix:find("ALT-", 1, true)) then
        canonical = canonical .. "ALT-";
    end
    if (prefix:find("CTRL-", 1, true)) then
        canonical = canonical .. "CTRL-";
    end
    if (prefix:find("SHIFT-", 1, true)) then
        canonical = canonical .. "SHIFT-";
    end
    -- 아는 수식어가 하나도 없으면 우리가 모르는 접두사다. 건드리지 않고 그대로 돌려준다 -
    -- 지어내면 엉뚱한 자리에 걸린다.
    return canonical ~= "" and canonical or prefix;
end

local _mousebuttonCache = {};
function DebindPrivate.GetMouseButtonAndPrefix(key)
    -- **A key is a string or it is nothing** (`building-export-import.md` 12절), and nil has
    -- no `:match` to ask with. This is the funnel both the `unitframe` derivation and key validity come
    -- through, so the guard belongs here rather than at each of them.
    if (type(key) ~= "string") then
        return nil;
    end

    local cached = _mousebuttonCache[key];
    if (cached == nil) then
        if (MOUSE_BUTTONS[key]) then
            cached = { MOUSE_BUTTONS[key], nil };
            _mousebuttonCache[key] = cached;
        else
            local idx = key:match(".*%-()");
            if (idx) then
                local button = MOUSE_BUTTONS[key:sub(idx)];
                if (button) then
                    local prefix = CanonicalModifierPrefix(key:sub(1, idx - 1));
                    cached = { button, prefix };
                    _mousebuttonCache[key] = cached;
                else
                    _mousebuttonCache[key] = false;
                end
            end
        end
    end
    if (cached) then
        return cached[1], cached[2];
    else
        return nil, nil;
    end
end

--- `GetMouseButtonAndPrefix`가 떼어낸 접두사("SHIFT-", "ALT-CTRL-", nil)를 수식어 번호
--- 0~7로 접는다.
---
--- 클릭캐스팅은 `type="click"`으로 넘어오는데 그 길은 **버튼 이름을 못 싣는다**
--- (`SECURE_ACTIONS.click`이 `delegate:Click(button)`이라 원래 마우스 버튼만 온다).
--- 그래서 도착한 버튼과 지금 눌린 수식어로 어느 키였는지를 되찾는데, 이 함수가 그 색인의
--- 굽는 쪽이다.
---
--- **푸는 쪽이 `SecureBindings.lua`의 OnClick 래퍼에 따로 있다.** 그쪽은 제한 환경이라 이
--- 함수를 못 부르므로 손계산이 하나 더 있는데, 자릿값만은 아래 상수를 양쪽이 같이 쓴다 -
--- 래퍼는 `CONSTANTS.MOD_ALT` 꼴로 적고 `BakeSnippet`이 빌드 시점에 치환한다. 이름이
--- 틀리면 거기 `assert`에서 터지므로, 어긋난 채로 나가는 길이 없다.
---
--- 자릿값이 갈리면 **수식어가 걸린 클릭캐스팅만** 조용히 다른 목록을 찾는다. 오류도 로그도
--- 안 나므로 값을 한 군데 두는 것이 유일한 방어다.
---
--- 순서를 안 보고 부분 문자열로 찾는 이유는 와우의 정규 순서(`ALT-CTRL-SHIFT-`)에 기대지
--- 않기 위해서다. 접두사는 우리가 만든 것이 아니라 저장된 키 문자열에서 떼어낸 것이다.
Constants.MOD_ALT   = 1;
Constants.MOD_CTRL  = 2;
Constants.MOD_SHIFT = 4;

function DebindPrivate.GetModifierIndex(buttonPrefix)
    if (not buttonPrefix or buttonPrefix == "") then
        return 0;
    end
    local mod = 0;
    if (buttonPrefix:find("ALT-", 1, true)) then
        mod = mod + Constants.MOD_ALT;
    end
    if (buttonPrefix:find("CTRL-", 1, true)) then
        mod = mod + Constants.MOD_CTRL;
    end
    if (buttonPrefix:find("SHIFT-", 1, true)) then
        mod = mod + Constants.MOD_SHIFT;
    end
    return mod;
end

Constants.MAX_BOSSES                                = 8;

Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS           = {};
Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["player"] = "player";
Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["pet"]    = "pet";
for i = 1, MAX_PARTY_MEMBERS do
    Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["party" .. i] = "group"
end
for i = 1, MAX_RAID_MEMBERS do
    Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["raid" .. i] = "group"
end
for i = 1, Constants.MAX_BOSSES do
    Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["boss" .. i] = "boss"
end
for i = 1, MAX_ARENA_ENEMIES do
    Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS["arena" .. i] = "arena"
end


if (Constants.DEBUG) then
    if (_G.DevTool and _G.DevTool.AddData) then
        local DevTool = _G.DevTool;
        function DebindPrivate.dump(strName, tData)
            DevTool:AddData(tData, "[" .. GetTime() .. "] " .. (strName or ""));
        end
    elseif (_G.ViragDevTool_AddData) then
        local ViragDevTool_AddData = _G.ViragDevTool_AddData;
        function DebindPrivate.dump(strName, tData)
            ViragDevTool_AddData(tData, "[" .. GetTime() .. "] " .. (strName or ""));
        end
    end
end

DebindPrivate.dump = DebindPrivate.dump or function() end
DebindPrivate.dump("DebindPrivate", DebindPrivate);

--- **Never goes to chat, with or without DevTool.** One line per binding makes a rebuild dozens of
--- lines, which pushes the login messages, warnings and what the game says out of view.
---
--- A DevTool entry per line would flood DevTool the same way, so **one table is registered once and
--- lines pile into it**: DevTool holds the reference, and expanding the entry shows everything so far.
do
    local MAX_LINES = 500;
    local lines = {};
    local registered = false;

    DebindPrivate.logLines = lines;

    if (not Constants.DEBUG) then
        DebindPrivate.log = function() end;
    else
        function DebindPrivate.log(...)
            local parts = {};
            for i = 1, select("#", ...) do
                parts[i] = tostring((select(i, ...)));
            end
            lines[#lines + 1] = format("[%.3f] %s", GetTime(), table.concat(parts, " "));
            -- The one table here with no other bound; a long dev session would grow it forever.
            if (#lines > MAX_LINES) then
                tremove(lines, 1);
            end

            if (not registered) then
                registered = true;
                DebindPrivate.dump("Debind log", lines);
            end
        end
    end
end


--- **How each kind of condition is measured, one way for the press and the loop alike** (Q2d of
--- `implementing-the-cuts-inside-the-beat-handler.md`). The loop binds a key to what the press would
--- answer, and two ways of asking one condition need not answer alike (7-1 of
--- `trimming-the-tail-key-beat.md`: `[swimming]` against `IsSwimming()`). Keyed by the record's
--- field, which is the judgment column's kind. A spec builds a kind both ways by setting its row and
--- rebuilding.
---
---   parse   the macro conditional. The press parses a record's state axes as one `expr`
---           (`StateExpression`), the loop a column's clauses (`StateCellText`)
---   call    a function, its answer turned into the cell, as `STATE_EVAL_EXPRESSIONS` spells it
---   read    a value put in place elsewhere
Constants.MEASURED_BY = {
    groups = "parse", combat = "parse", stealth = "parse", mounted = "parse", indoors = "parse",
    flying = "parse", skyriding = "parse", bonusbars = "parse",
    extrabar = "parse", flyable = "parse", advflyable = "parse",
    -- `GetShapeshiftForm()` once and a bit test (owner, 2026-10-06). On a druid `form` cost 1.07 a
    -- token, so the loop's ten clauses were 11.08 against 1.18 for the call, and the press with four
    -- records 5.13 against 2.51; a press with one record pays about 0.4 more, on any class (7-1).
    forms = "call",
    -- The loop's pet battle cell is parsed on the insecure side at the battle's events and pushed
    -- (`SetPetBattle`); only the bars are parsed on the beat.
    bartakeover = "parse",
    -- With `knownID` the spell book is asked as well, on both sides: `[known:<id>]` answers false
    -- for a spell the book holds under an override (`SpecSpells.lua`).
    known = "parse",
    unit = "parse",
    -- No conditional asks whether a unit is in the player's group.
    unitgroup = "call",
    -- `States`. A computed switch is worked out into it from its own expression, which is parsed.
    switch = "read",
    -- The pointed frame's, read once per body (`READ_UNITFRAME_SNIPPET`).
    frameType = "read", role = "read",
};

--- How each state is worked out through the API, as snippet source, keyed as `MEASURED_BY`.
---
--- **`tools/check-state-eval.js` holds `EVAL_SNIPPET` to the entry of every state `MEASURED_BY` calls, and
--- to no other**: a press reading a state through the API while the loop parses it reads the world
--- one way and binds keys by another, and nothing in a run of the game says so. `Probe_BeatCost.lua`
--- prices them. The order inside a chain is the part that cannot be read off the result: ask party
--- before raid and the group column stops being a partition with nothing raising anything
--- (`Solver.lua`'s header).
---
--- These are the states a value can be *derived* for. What cannot be derived at a press -- which
--- unit the cursor is over, what a user's custom conditional evaluates to -- is not in here.
Constants.STATE_EVAL_EXPRESSIONS = {
    -- **Raid is asked first, and that order is what makes the group column a partition.** A raid
    -- member is also in a party, so the two overlap in reality; the chain is the only reason one
    -- runtime state lights exactly one bit. Ask about party first and `Solver.lua`'s set algebra
    -- stops holding, with nothing on either side raising anything (`Solver.lua`'s header).
    groups = format(
        [[(UnitPlayerOrPetInRaid("player") and %d) or (UnitPlayerOrPetInParty("player") and %d) or %d]],
        Constants.GROUP_RAID,
        Constants.GROUP_PARTY,
        Constants.GROUP_NONE),
    combat = "PlayerInCombat()",
    stealth = "IsStealthed()",
    mounted = "IsMounted()",
    -- `IsOutdoors()` is whitelisted too and is not read here. One function read as a boolean
    -- partitions on its own; asking both would leave a runtime state that lights neither bit, and
    -- `Solver.lua`'s column invariant has no room for one.
    indoors = "IsIndoors()",
    -- **These two lag the world and that is the game, not us.** Stepping outdoors does not make
    -- mounting legal on the same frame, and a player crossing the other way can run some distance
    -- still mounted. Every mount macro ever written has answered off the same delay.
    flyable = "IsFlyableArea()",
    advflyable = "IsAdvancedFlyableArea()",
    flying = "IsFlying()",
    forms = "GetShapeshiftForm()",
    bonusbars = "GetBonusBarOffset()",
    -- Not derived from `bonusbars` above. `EVAL_SNIPPET` spells every measurement out as a literal
    -- and `tools/check-state-eval.js` matches these strings against it, so an expression built out of
    -- another entry is one that check cannot find.
    skyriding = format("GetBonusBarOffset() == %d", Constants.BONUSBAR_SKYRIDING),
    extrabar = "HasExtraActionBar()",
    -- **The one parse in here**: the restricted environment has nothing that answers a pet battle or
    -- a possess bar, so no call could tell this axis's cells apart.
    --
    -- No `PROBE.` token in any of these: what this table holds is the form to compare against, and
    -- the probes belong to the body that does the measuring (`EVAL_SNIPPET`), which is where
    -- `tools/check-state-eval.js` looks for these strings inside.
    bartakeover = format([[SecureCmdOptionParse("[petbattle] %d; [vehicleui][possessbar][overridebar][shapeshift] %d; %d") + 0]],
        Constants.BARTAKEOVER_PETBATTLE, Constants.BARTAKEOVER_REPLACED, Constants.BARTAKEOVER_NONE),
};
