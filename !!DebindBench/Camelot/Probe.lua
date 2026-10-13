-- Everything about the camelot (Forever) client that `shipping-on-the-camelot-client.md` and
-- `preparing-the-code-for-camelot.md` could not settle from the interface source.
--
-- **It runs by itself**, with one command for the one measurement that is asked for rather than
-- waited for (`/debbench classspells`, below). Only the camelot client loads it (the TOC). Its
-- record is `Bench.Records("camelotProbe")`. Two kinds of value, two cadences:
--
--   the client       the same for every character: each section measured once per build at login,
--                    kept under `builds[<build>][<section>]`
--   the character    what playing changes (level, talents, spec group, spellbook, professions,
--                    forms): measured at login and again a moment after any event that can change
--                    it, kept under `characters[<build> <name-realm>][<level>][<section>]`
--
-- plus a running log of the events a dual spec swap or a new profession raises, under `events`.
--
-- **Nothing in here touches `Bench.debind`.** What it measures is the client, so it measures with
-- Debind disabled, broken, or a released build, none of which hands the bench `Bench.debind`
-- (`Debind/DebindBench.lua`).
--
-- **A conditional is asked twice, positive and negative.** `SecureCmdOptionParse("[combat] y")`
-- answering nothing means either "not in combat" or "this client has no such conditional", and
-- those two are the whole question. Exactly one of `[x]` and `[nox]` holds on a client that knows
-- `x`, so both coming back empty is the client saying it does not. Unit clauses (`[@focus]`) carry
-- no negative form and are read off the **second** return instead, which is the unit the clause
-- resolved to.
--
-- **The restricted environment is asked by running one expression per snippet.** A missing function
-- raises inside the body rather than answering nil, so each call gets its own `SecureHandlerExecute`
-- and the failure names it. **On 1.60.1.69913 and 69977 every one of them raises**, because those
-- builds never hand the restricted environment its compiler (`shipping-on-the-camelot-client.md`
-- §3); 70009 answers all of them.
-- A raise leaves the attribute unset, which reads back as "nil" just like a nil answer. The raise lands in the error frame, which is why this is part of
-- the once-per-build record: one error per build rather than one per login.
--
-- **Blizzard templates are not in here.** `npm run check -- templates` answers that one without the
-- game: `WOW_UI_BRANCH=forever` judged all 58 of our inherited templates against this client's
-- branch on 2026-09-22 and found every one of them.

local _, Bench = ...;

-- **`/debbench forget camelotProbe` empties all of it**, the trainer and book records that cost a
-- visit each to get back included, and that is on purpose (2026-10-13, owner): somebody who typed
-- the name meant it. "Never cleared" below is about the probe, not the developer.
Bench.Saves("camelotProbe");

Bench.Camelot = Bench.Camelot or {};
local Camelot = Bench.Camelot;

local Lines = {};

local function Emit(fmt, ...)
    Lines[#Lines + 1] = select("#", ...) > 0 and format(fmt, ...) or fmt;
end

local function Yes(v)
    return v and "yes" or "no";
end

--- The atlases our UI asks the client for. We ship no art of our own, so a name this client does
--- not have is a control that draws nothing.
local ATLASES = {
    "!UI-HUD-ActionBar-IconFrame-FlyoutMid",
    "ClickCastList-ButtonBackground",
    "ClickCastList-ButtonHighlight",
    "Options_HorizontalDivider",
    "Transmog-nav-slot-selected",
    "UI-HUD-ActionBar-IconFrame",
    "UI-HUD-ActionBar-IconFrame-Background",
    "UI-HUD-ActionBar-IconFrame-Down",
    "UI-HUD-ActionBar-IconFrame-Mouseover",
    "auctionhouse-ui-row-select",
    "bags-roundhighlight",
    "plunderstorm-new-dot-lg",
    "transmog-icon-warning-small",
    "UI-HUD-ActionBar-IconFrame-FlyoutButton",
    "editmode-new-layout-plus",
    "questlog-questtypeicon-quest",
    "icons_16x16_important",
    "checkmark-minimal",
    "common-icon-minus",
    "NPE_Icon",
    "Professions-Icon-Quality-Tier1-Inv",
};

--- Conditionals with a negative form, so the pair test applies. The first group is what the binding
--- builder and the give-back driver actually write; the rest are the axes the reader sets and the
--- custom conditional box lets through.
local CONDITIONALS = {
    "petbattle", "vehicleui", "possessbar", "overridebar", "shapeshift", "bonusbar:1", "extrabar",
    "combat", "stealth", "mounted", "flying", "indoors", "outdoors", "swimming", "resting",
    "group:party", "group:raid", "pet", "channeling", "dead", "exists", "help", "harm",
    "mod:shift", "actionbar:1", "form:1", "stance:1", "spec:1", "talent:1/1", "equipped:Shields",
    "canexitvehicle", "cursor", "flyable", "advflyable", "known:1459",
};

--- Unit clauses, read off the resolved unit rather than a truth value.
local UNIT_CLAUSES = {
    "@player", "@target", "@focus", "@mouseover", "@pet", "@party1", "@raid1", "@arena1", "@boss1",
    "@vehicle", "@none",
};

--- One expression per restricted-environment function our snippet bodies call, with arguments the
--- body would actually pass. `SetBindingClick` and `ClearBinding` are left out on purpose: calling
--- them would move the reader's keys, and they sit in the same byte-identical file as the rest.
local RESTRICTED = {
    "IsIndoors()", "IsOutdoors()", "IsFlyableArea()", "IsAdvancedFlyableArea()", "IsFlying()",
    "IsMounted()", "IsStealthed()", "PlayerInCombat()", "PlayerIsChanneling()",
    "GetShapeshiftForm()", "GetBonusBarOffset()", "GetBonusBarIndex()", "GetActionBarPage()",
    "GetOverrideBarIndex()", "GetTempShapeshiftBarIndex()", "GetVehicleBarIndex()",
    "HasVehicleActionBar()", "HasOverrideActionBar()", "HasTempShapeshiftActionBar()",
    "HasExtraActionBar()", "HasBonusActionBar()", "HasAction(1)",
    "GetActionInfo(1)", "UnitExists('player')", "UnitIsDead('player')", "UnitIsGhost('player')",
    "UnitPlayerOrPetInParty('player')", "UnitPlayerOrPetInRaid('player')",
    "PlayerCanAssist('player')", "PlayerCanAttack('target')", "IsShiftKeyDown()",
    "IsControlKeyDown()", "IsAltKeyDown()", "IsModifiedClick('SELFCAST')",
    "SecureCmdOptionParse('[petbattle]')", "FindSpellBookSlotBySpellID(1459)",
};

--- The insecure calls whose absence would break a whole screen rather than one value. Not the whole
--- list of what we call: the generated API documentation of this client's own build already carries
--- every namespace we use, and these are the ones a wrong reading of it would show up in first.
local APIS = {
    "C_SpecializationInfo.GetSpecialization", "C_SpecializationInfo.GetNumSpecializationsForClassID",
    "C_ClassTalents.GetActiveConfigID", "C_ClassTalents.GetHeroTalentSpecsForClassSpec",
    "C_Traits.GetTreeNodes", "C_Traits.GetNodeInfo", "C_Traits.GetSubTreeInfo",
    "C_SpellBook.GetSpellBookItemInfo", "C_SpellBook.HasPetSpells", "C_Spell.GetSpellInfo",
    "C_Spell.GetOverrideSpell", "C_Spell.IsPressHoldReleaseSpell", "C_Item.GetItemInfo",
    "C_MountJournal.GetMountIDs", "C_ToyBox.GetToyInfo", "C_Container.GetContainerNumSlots",
    "C_KeyBindings.GetBindingContextForAction", "C_AssistedCombat.GetActionSpell",
    "C_UnitAuras.SwitchAuraDataProvider", "C_ClickBindings.GetProfileInfo",
    "C_PaperDollInfo.GetInventorySlotInfoForInvSlot", "C_CreatureInfo.GetClassInfo",
    "C_Texture.GetAtlasInfo", "issecretvalue", "GetNumClasses", "GetClassInfo",
    "GetSpecializationInfoForClassID", "SecureCmdOptionParse", "SetBindingClick",
    "RegisterAttributeDriver", "SecureHandlerExecute", "SecureHandlerWrapScript",
};

--- What `SpecSpells.lua` would want for the nine classes this client has, as the retail ids it
--- holds today. The question each row asks is whether that spell exists here at all; the number a
--- camelot key needs is whatever the answer names.
local SPEC_RESOLVED = {
    PRIEST = { { "dispel", 527 }, { "dispel/shadow", 213634 }, { "raidbuff", 21562 } },
    PALADIN = { { "dispel/holy", 4987 }, { "dispel/other", 213644 } },
    DRUID = { { "dispel/resto", 88423 }, { "dispel/other", 2782 }, { "raidbuff", 1126 } },
    SHAMAN = { { "dispel/resto", 77130 }, { "dispel/other", 51886 }, { "raidbuff", 462854 } },
    MAGE = { { "dispel", 475 }, { "raidbuff", 1459 } },
    WARLOCK = { { "dispel", 132411 }, { "dispel/pet", 119905 } },
    WARRIOR = { { "raidbuff", 6673 } },
    HUNTER = {},
    ROGUE = {},
};

local probeFrame;

local function RestrictedAnswer(expr)
    if (not probeFrame) then
        probeFrame = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate");
    end
    probeFrame:SetAttribute("debprobe", nil);
    -- The parentheses cut the call to one value: a call that returns nothing at all (an unmatched
    -- `SecureCmdOptionParse`) would otherwise leave `tostring` with no argument, and it raises.
    local body = format("self:SetAttribute('debprobe', tostring((%s)));", expr);
    local ok, err = pcall(SecureHandlerExecute, probeFrame, body);
    if (not ok) then
        return nil, tostring(err);
    end
    local answer = probeFrame:GetAttribute("debprobe");
    if (answer == nil) then
        return nil, "the body wrote nothing back; the error frame has why";
    end
    return answer;
end

local function Conditional(cond)
    local okYes, yes = pcall(SecureCmdOptionParse, "[" .. cond .. "] y");
    local okNo, no = pcall(SecureCmdOptionParse, "[no" .. cond .. "] y");
    if (not okYes or not okNo) then
        return "raised";
    end
    if (yes == "y") then
        return "true";
    elseif (no == "y") then
        return "false";
    end
    return "UNKNOWN";
end

local function UnitClause(clause)
    local ok, action, unit = pcall(SecureCmdOptionParse, "[" .. clause .. "] y");
    if (not ok) then
        return "raised";
    end
    if (action ~= "y") then
        return "UNKNOWN";
    end
    return unit or "(no unit)";
end

local function Client()
    local version, build, date, tocversion = GetBuildInfo();
    Emit("== client");
    Emit("  GetBuildInfo  %s  build %s  %s  toc %s",
        tostring(version), tostring(build), tostring(date), tostring(tocversion));
    if (C_GameRules and C_GameRules.GetActiveGameMode) then
        Emit("  game mode     %s", tostring(C_GameRules.GetActiveGameMode()));
    end
    Emit("  WOW_PROJECT_ID %s", tostring(WOW_PROJECT_ID));
    Emit("  locale        %s", GetLocale());
end

local function Classes()
    Emit("== classes and specializations");
    -- **`GetNumClasses` is a count and not the last index.** On 1.60.1 it answers 9 while indices 6
    -- and 10 are empty and Druid sits at 11, so every index is walked for its answer.
    local last = 0;
    for index = 1, 30 do
        if (select(3, GetClassInfo(index))) then
            last = index;
        end
    end
    for index = 1, last do
        local className, classFile, classID = GetClassInfo(index);
        if (classID) then
            local count = C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 0;
            local specs = {};
            for i = 1, count do
                local id, name = GetSpecializationInfoForClassID(classID, i);
                specs[#specs + 1] = format("%s=%s", tostring(id), tostring(name));
            end
            -- Index 5 is where retail keeps the initial specialization, which is a state a
            -- character can actually stand in (`Specs.lua`'s `EnumerateClassSpecs`).
            local initialID, initialName = GetSpecializationInfoForClassID(classID, 5);
            if (initialID) then
                specs[#specs + 1] = format("initial(5) %s=%s",
                    tostring(initialID), tostring(initialName));
            end
            Emit("  idx %2d  id %2d  %-13s count %d  %s", index, classID,
                classFile or className or "?", count, table.concat(specs, "  "));
        else
            Emit("  idx %2d  (empty)", index);
        end
    end
    Emit("  GetNumClasses %s, highest index answering %d", tostring(GetNumClasses()), last);
    -- Blizzard's own class loops on this client walk this list instead of `1..GetNumClasses()`
    -- (`Blizzard_ClassMenu.lua`).
    local allClassIDs = C_SpecializationInfo.GetAllClassIDs and C_SpecializationInfo.GetAllClassIDs();
    Emit("  GetAllClassIDs %s", allClassIDs and table.concat(allClassIDs, ",") or "nil");
end

--- One specialization per class, but two spec groups (dual spec), each with its own talent config
--- (`Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua`). Debind keys layers and talents on the
--- spec, so whether the config it reads follows the active group is the question.
local function SpecGroups()
    Emit("== spec groups");
    local index = C_SpecializationInfo.GetSpecialization();
    Emit("  specialization index %s  id %s", tostring(index),
        index and tostring((C_SpecializationInfo.GetSpecializationInfo(index))) or "nil");
    Emit("  GetNumSpecGroups %s  active %s", tostring(GetNumSpecGroups and GetNumSpecGroups()),
        tostring(C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup()));
    for group = 1, 2 do
        local configID = C_SpecializationInfo.GetCombatConfigIDForSpecGroup
            and C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group);
        Emit("  group %d config %s", group, tostring(configID));
    end
    Emit("  C_ClassTalents.GetActiveConfigID %s", tostring(C_ClassTalents.GetActiveConfigID()));
end

local function Conditionals()
    Emit("== conditionals (UNKNOWN means this client has no such conditional)");
    for i = 1, #CONDITIONALS do
        Emit("  %-18s %s", CONDITIONALS[i], Conditional(CONDITIONALS[i]));
    end
    Emit("== unit clauses");
    for i = 1, #UNIT_CLAUSES do
        Emit("  %-18s %s", UNIT_CLAUSES[i], UnitClause(UNIT_CLAUSES[i]));
    end
end

-- **`pcall` does not catch this one.** The raise happens inside the secure call, so the call
-- returns normally and only the error frame shows it; what comes back is an attribute nobody wrote.
-- So the gate reads the answer rather than the failure: one body is tried, and nothing written
-- means no body compiles on this client (§3), so the rest are not asked.
local function Restricted()
    Emit("== restricted environment");
    local value, err = RestrictedAnswer("1");
    if (value == nil) then
        Emit("  no snippet compiles on this client, so the rest was not asked");
        Emit("  %s", tostring(err));
        return;
    end
    for i = 1, #RESTRICTED do
        local answer, raised = RestrictedAnswer(RESTRICTED[i]);
        Emit("  %-40s %s", RESTRICTED[i], answer or ("RAISED " .. tostring(raised)));
    end
end

local function Atlases()
    Emit("== atlases");
    for i = 1, #ATLASES do
        Emit("  %-42s %s", ATLASES[i], C_Texture.GetAtlasInfo(ATLASES[i]) and "ok" or "MISSING");
    end
end

--- Stand-ins for `common-icon-minus`, the tri-state checkbox's middle mark (`StorageUI.lua`'s
--- `CHECK_SOME`), which this client does not have. Each is a dash the interface source uses; the
--- source proves nothing about the client's atlas data, so they are asked. Sizes are asked too,
--- since the mark is scaled against the box.
local MINUS_CANDIDATES = {
    "common-button-list-minus", "voicechat-channellist-category-minus", "communities-icon-minus",
    "UI-HUD-Minimap-Zoom-Out", "Campaign_HeaderIcon_Minus", "common-icon-minus",
};

local function MinusCandidates()
    Emit("== atlas candidates for the middle mark");
    for i = 1, #MINUS_CANDIDATES do
        local info = C_Texture.GetAtlasInfo(MINUS_CANDIDATES[i]);
        Emit("  %-42s %s", MINUS_CANDIDATES[i],
            info and format("ok %dx%d", info.width or 0, info.height or 0) or "MISSING");
    end
end

local function Talents()
    Emit("== talent tree");
    local configID = C_ClassTalents.GetActiveConfigID();
    Emit("  active config %s", tostring(configID));
    if (not configID) then
        return;
    end
    local info = C_Traits.GetConfigInfo(configID);
    local treeID = info and info.treeIDs and info.treeIDs[1];
    Emit("  tree          %s", tostring(treeID));
    if (not treeID) then
        return;
    end
    local nodes = C_Traits.GetTreeNodes(treeID) or {};
    Emit("  nodes         %d", #nodes);
    local subTrees, visible = 0, 0;
    for i = 1, #nodes do
        local node = C_Traits.GetNodeInfo(configID, nodes[i]);
        if (node) then
            if (node.isVisible) then
                visible = visible + 1;
            end
            if (node.subTreeID) then
                subTrees = subTrees + 1;
            end
        end
    end
    Emit("  visible %d, carrying a subTreeID %d", visible, subTrees);
    -- `Talents.lua`'s `BuildMenu` splits the tree into class and spec by the first tree currency.
    -- This client's talent frame splits it by trait group instead, and each group carries a skill
    -- line, so how many currencies there are and how the nodes fall into groups decides which of
    -- the two splits a menu can be built from here.
    local currencies = C_Traits.GetTreeCurrencyInfo(configID, treeID, false) or {};
    for i = 1, #currencies do
        local c = currencies[i];
        Emit("  currency %d   id %s  max %s  spent %s", i, tostring(c.traitCurrencyID),
            tostring(c.maxQuantity), tostring(c.spent));
    end
    local byGroup, noGroup, byCostCurrency = {}, 0, {};
    for i = 1, #nodes do
        local node = C_Traits.GetNodeInfo(configID, nodes[i]);
        if (node) then
            local groups = node.groupIDs or {};
            if (#groups == 0) then
                noGroup = noGroup + 1;
            end
            for g = 1, #groups do
                byGroup[groups[g]] = (byGroup[groups[g]] or 0) + 1;
            end
            local cost = C_Traits.GetNodeCost(configID, nodes[i]);
            local currencyID = cost and cost[1] and cost[1].ID;
            byCostCurrency[tostring(currencyID)] = (byCostCurrency[tostring(currencyID)] or 0) + 1;
        end
    end
    for currencyID, count in pairs(byCostCurrency) do
        Emit("  nodes costing currency %s: %d", currencyID, count);
    end
    Emit("  nodes in no group %d", noGroup);
    local displays = C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupDisplayInfoByTreeID(treeID);
    if (not displays) then
        Emit("  GetGroupDisplayInfoByTreeID nil");
    else
        for i = 1, #displays do
            local d = displays[i];
            Emit("  group %s  order %s  skill line %s  %s  nodes %d", tostring(d.groupID),
                tostring(d.orderIndex), tostring(d.skillLineID), tostring(d.displayName),
                byGroup[d.groupID] or 0);
        end
    end
    for groupID, count in pairs(byGroup) do
        local listed = false;
        for i = 1, #(displays or {}) do
            listed = listed or displays[i].groupID == groupID;
        end
        if (not listed) then
            Emit("  group %s (no display info)  nodes %d", tostring(groupID), count);
        end
    end
    local specID = C_SpecializationInfo.GetSpecialization();
    specID = specID and (C_SpecializationInfo.GetSpecializationInfo(specID));
    local heroSpecs = specID and C_ClassTalents.GetHeroTalentSpecsForClassSpec(configID, specID);
    Emit("  hero specs    %s", heroSpecs and #heroSpecs or "nil");
    local slots = C_SpecializationInfo.GetPvpTalentSlotInfo and C_SpecializationInfo.GetPvpTalentSlotInfo(1);
    Emit("  pvp slot 1    %s", slots and "present" or "nil");
end

--- Every talent's spell by id and name, walked through the talent tree's nodes. With
--- the spellbook section this is every spell a class learns, which is where `SpecSpells.lua`'s ids
--- for this client come from. Groups stand where retail's panels do (`Client.TalentSections`).
local function TalentEntryName(definition)
    if (not definition) then
        return "?";
    end
    if (definition.overrideName) then
        return definition.overrideName;
    end
    if (definition.spellID) then
        return tostring(C_Spell.GetSpellName(definition.spellID));
    end
    return "?";
end

local function TalentSpells()
    Emit("== talent spells");
    local configID = C_ClassTalents.GetActiveConfigID();
    local configInfo = configID and C_Traits.GetConfigInfo(configID);
    local treeIDs = configInfo and configInfo.treeIDs;
    if (not treeIDs) then
        Emit("  no talent config");
        return;
    end
    for i = 1, #treeIDs do
        local nodes = C_Traits.GetTreeNodes(treeIDs[i]) or {};
        for j = 1, #nodes do
            local nodeID = nodes[j];
            local node = C_Traits.GetNodeInfo(configID, nodeID);
            local entryIDs = node and node.entryIDs;
            if (entryIDs and #entryIDs > 0) then
                local groups = node.groupIDs or {};
                -- **Every entry, not only the bought one.** A selection node offers two.
                for k = 1, #entryIDs do
                    local entryID = entryIDs[k];
                    local entry = C_Traits.GetEntryInfo(configID, entryID);
                    local definition = entry and entry.definitionID
                        and C_Traits.GetDefinitionInfo(entry.definitionID);
                    -- **`activeEntry` is there on a node nobody bought** (a mage on 70009: every
                    -- node, every rank 0), so the rank is what says it is taken.
                    local taken = node.activeEntry and node.activeEntry.entryID == entryID
                        and (node.activeEntry.rank or 0) > 0;
                    Emit("  node=%d entry=%d spell=%s %s | group %s  rank %d/%d%s", nodeID, entryID,
                        definition and tostring(definition.spellID) or "nil", TalentEntryName(definition),
                        tostring(groups[1]), node.currentRank or 0, node.maxRanks or 0,
                        taken and " *taken" or "");
                end
            end
        end
    end

    local slot = 1;
    while (true) do
        local info = C_SpecializationInfo.GetPvpTalentSlotInfo(slot);
        if (not info) then
            break;
        end
        local available = info.availableTalentIDs or {};
        for i = 1, #available do
            local talent = C_SpecializationInfo.GetPvpTalentInfo(available[i]);
            if (talent) then
                Emit("  pvp slot=%d talent=%d spell=%s %s%s", slot, available[i],
                    tostring(talent.spellID), tostring(talent.name), talent.selected and " *taken" or "");
            end
        end
        slot = slot + 1;
    end
end

--- Talent spell id -> which talent it is, for the spellbook section to say where a spell comes from.
local function TalentsBySpell()
    local out = {};
    local configID = C_ClassTalents.GetActiveConfigID();
    local configInfo = configID and C_Traits.GetConfigInfo(configID);
    for _, treeID in ipairs(configInfo and configInfo.treeIDs or {}) do
        for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
            local node = C_Traits.GetNodeInfo(configID, nodeID);
            for _, entryID in ipairs(node and node.entryIDs or {}) do
                local entry = C_Traits.GetEntryInfo(configID, entryID);
                local definition = entry and entry.definitionID
                    and C_Traits.GetDefinitionInfo(entry.definitionID);
                if (definition and definition.spellID) then
                    out[definition.spellID] = format("talent node=%d %s, group %s", nodeID,
                        TalentEntryName(definition), tostring(node.groupIDs and node.groupIDs[1]));
                end
            end
        end
    end
    return out;
end

--- `LayerDisplay.lua` takes skill line 2 as the class line (`GetSpellTabNameAndIcon(2)`). This
--- client's spellbook is classic-style, one skill line per talent tree, and borrows the class line
--- from `GetClassSkillLineInfo`. Spell ranks: each rank is its own book item, and the subtext our
--- cast name appends may be the rank.
local function SkillLines()
    Emit("== spellbook skill lines");
    local bank = Enum.SpellBookSpellBank.Player;
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line);
        if (info) then
            local lowRanks = 0;
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                if (C_SpellBook.IsSpellBookItemLowRank and C_SpellBook.IsSpellBookItemLowRank(slot, bank)) then
                    lowRanks = lowRanks + 1;
                end
            end
            Emit("  line %d  %-20s items %3d  low ranks %d  spec %s  offspec %s  hide %s", line,
                tostring(info.name), info.numSpellBookItems, lowRanks, tostring(info.specID),
                tostring(info.offSpecID), Yes(info.shouldHide));
            local first = C_SpellBook.GetSpellBookItemInfo(info.itemIndexOffset + 1, bank);
            if (first and first.spellID) then
                Emit("          first %s %d  subtext %s", tostring(first.name), first.spellID,
                    tostring(C_Spell.GetSpellSubtext(first.spellID)));
            end
        end
    end
    local classLine = C_SpellBook.GetClassSkillLineInfo and C_SpellBook.GetClassSkillLineInfo();
    Emit("  GetClassSkillLineInfo %s", classLine and tostring(classLine.name) or "nil");
end

--- Every item in the player's book, not only each line's first: the ids `SpecSpells.lua` needs for
--- this client's dispels, buffs and resurrections are in here once a character of that class has
--- them. A future spell is listed with its id too, so a low character already shows what it will
--- learn.
local ITEM_TYPE_NAMES = {};
for name, value in pairs(Enum.SpellBookItemType or {}) do
    ITEM_TYPE_NAMES[value] = name;
end

local function Spellbook()
    Emit("== spellbook, every item: type, id, name, subtext, level learned, where from");
    local bank = Enum.SpellBookSpellBank.Player;
    local talents = TalentsBySpell();
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line);
        if (info) then
            Emit("  line %d  %s", line, tostring(info.name));
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = C_SpellBook.GetSpellBookItemInfo(slot, bank);
                if (item) then
                    local low = C_SpellBook.IsSpellBookItemLowRank
                        and C_SpellBook.IsSpellBookItemLowRank(slot, bank);
                    local level = C_SpellBook.GetSpellBookItemLevelLearned
                        and C_SpellBook.GetSpellBookItemLevelLearned(slot, bank);
                    Emit("    %-8s %-7s %-28s %-8s lv %-3s %s%s",
                        tostring(ITEM_TYPE_NAMES[item.itemType] or item.itemType),
                        tostring(item.spellID or item.actionID), tostring(item.name),
                        tostring(item.spellID and C_Spell.GetSpellSubtext(item.spellID) or ""),
                        tostring(level), item.spellID and talents[item.spellID] or "",
                        low and "  (low rank)" or "");
                end
            end
        end
    end
end

--- This client's `GetProfessions` answers seven slots (two primary, five secondary) where retail
--- answers fewer (`Camelot/Blizzard_ProfessionsFrame.lua`), and a profession's spells sit at
--- `spellOffset` in the player's book. Whether they also show up as a skill line above decides
--- whether the spell list already offers them.
--- Defined after `Store`, which it writes through.
local RecordProfessionSpell;

local function Professions()
    Emit("== professions");
    local slots = { GetProfessions() };
    Emit("  GetProfessions %d returns", select("#", GetProfessions()));
    local bank = Enum.SpellBookSpellBank.Player;
    for slot = 1, select("#", GetProfessions()) do
        local index = slots[slot];
        if (index) then
            local name, _, rank, maxRank, numSpells, spellOffset, skillLine = GetProfessionInfo(index);
            Emit("  slot %d  index %s  %s  %s/%s  skill line %s  spells %s at offset %s", slot,
                tostring(index), tostring(name), tostring(rank), tostring(maxRank), tostring(skillLine),
                tostring(numSpells), tostring(spellOffset));
            for i = 1, numSpells or 0 do
                local item = C_SpellBook.GetSpellBookItemInfo(spellOffset + i, bank);
                Emit("          %s %s", tostring(item and item.name), tostring(item and item.spellID));
                if (item and item.spellID) then
                    RecordProfessionSpell(item.spellID, item.name, name);
                end
            end
        end
    end
end

--- `MacroText.lua`'s `CANCEL_FORM_LINE` writes druid forms as retail form indices, and the bonus bar
--- labels read skyriding off flyout 229 and `GetBonusBarOffset() == 5`.
local function FormsAndBars()
    Emit("== forms and bars");
    for i = 1, GetNumShapeshiftForms() do
        local _, active, _, spellID = GetShapeshiftFormInfo(i);
        Emit("  form %d  %s %s%s", i, tostring(spellID), tostring(spellID and C_Spell.GetSpellName(spellID)),
            active and "  (active)" or "");
    end
    Emit("  GetBonusBarOffset %s  GetShapeshiftForm %s", tostring(GetBonusBarOffset()),
        tostring(GetShapeshiftForm()));
    -- **69977 raised for a flyout it does not have** rather than answering nil (70009 answers nil),
    -- and the raise used to end the section before the lines below.
    local okFlyout, flyoutName = pcall(GetFlyoutInfo, 229);
    Emit("  GetFlyoutInfo(229) %s", okFlyout and tostring(flyoutName) or "RAISED");
    Emit("  CompactArenaFrame %s", Yes(_G.CompactArenaFrame));
end

local function SpecResolved()
    local _, classFile = UnitClass("player");
    Emit("== spell ids SpecSpells would want (this character's class: %s)", tostring(classFile));
    for class, rows in pairs(SPEC_RESOLVED) do
        for i = 1, #rows do
            local kind, id = rows[i][1], rows[i][2];
            local name = C_Spell.GetSpellName(id);
            Emit("  %-9s %-16s %-7d %s", class, kind, id, name or "MISSING");
        end
    end
end

local function Apis()
    Emit("== insecure calls");
    for i = 1, #APIS do
        local name = APIS[i];
        local namespace, fn = name:match("^(C_%a+)%.(%a+)$");
        local value;
        if (namespace) then
            value = _G[namespace] and _G[namespace][fn];
        else
            value = _G[name];
        end
        Emit("  %-52s %s", name, Yes(value ~= nil));
    end
end

--- `reshaping-stored-layers.md` §1-2 packs the payload with `C_EncodingUtil` in CBOR, and the shape
--- it packs leans on keys JSON would turn into strings: the `[0]` spec slot, specs with a hole where
--- a two-specialization class has no 3 and 4, number and string keys side by side. Retail kept every
--- case on 12.1.5.69952; this client's build is the one still unmeasured.
---
--- Each case goes through the whole string path (serialize, compress, base64, and back), and the
--- first difference is recorded by path with both types, since a key coming back as `"2"` instead
--- of `2` is exactly the failure being looked for.
local function CborAction(name)
    return { type = "spell", value = name, key = "SHIFT-1", seq = 1, conditions = { combat = true } };
end

local CBOR_CASES = {
    { "spec 0..4", { [0] = { CborAction("a") }, [1] = { CborAction("b") }, [2] = { CborAction("c") },
        [3] = { CborAction("d") }, [4] = { CborAction("e") } } },
    { "spec 0,1,2,5", { [0] = { CborAction("a") }, [1] = { CborAction("b") }, [2] = { CborAction("c") },
        [5] = { CborAction("f") } } },
    { "spec 1,2,5", { [1] = { CborAction("b") }, [2] = { CborAction("c") }, [5] = { CborAction("f") } } },
    { "spec 0 only", { [0] = { CborAction("a") } } },
    { "spec 2 only", { [2] = { CborAction("c") } } },
    { "number and string key", { [1] = "number", ["1"] = "string" } },
    { "string key only", { ["1"] = { CborAction("a") } } },
    { "empty table", {} },
    { "empty table inside", { list = {}, spec = { [0] = {} } } },
    { "array with hole", { 1, nil, 3 } },
    { "class id keys", { specs = { [11] = 5, [8] = 2, [102] = 1 } } },
    { "negative and float keys", { [-1] = "neg", [1.5] = "float" } },
    { "values", { f = 1.5, big = 2 ^ 40, neg = -7, no = false, yes = true,
        nul = "a\0b", utf8 = "가나다", long = string.rep("x", 300) } },
    { "layers shape", {
        v = 3, dbver = 8,
        layers = {
            account = {
                GENERAL = { [0] = { CborAction("g") } },
                MAGE = { [0] = { CborAction("m0") }, [2] = { CborAction("m2") } },
                DRUID = { [1] = { CborAction("d1") }, [5] = { CborAction("d5") } },
            },
            ["Player-3041-0A1B2C3D"] = { MAGE = { [0] = { CborAction("c0") } } },
            [1] = { MAGE = { [2] = { CborAction("n2") } } },
            ["*"] = { ["*"] = { [4] = { CborAction("s4") } } },
        },
    } },
};

local function Describe(v)
    return format("%s(%s)", type(v), tostring(v));
end

--- The first place `got` differs from `want`, or nil. Keys are compared by value and type, so
--- a number key answered by a string key is reported as missing on one side and extra on the other.
local function FirstDiff(want, got, path)
    if (type(want) ~= type(got)) then
        return format("%s: want %s, got %s", path, Describe(want), Describe(got));
    end
    if (type(want) ~= "table") then
        if (want ~= got) then
            return format("%s: want %s, got %s", path, Describe(want), Describe(got));
        end
        return nil;
    end
    for k, v in pairs(want) do
        local diff = FirstDiff(v, rawget(got, k), path .. "[" .. Describe(k) .. "]");
        if (diff) then
            return diff;
        end
    end
    for k, v in pairs(got) do
        if (rawget(want, k) == nil) then
            return format("%s[%s]: extra, got %s", path, Describe(k), Describe(v));
        end
    end
    return nil;
end

local function CborRoundTrip(value)
    local util = C_EncodingUtil;
    local packed = util.EncodeBase64(util.CompressString(util.SerializeCBOR(value),
        Enum.CompressionMethod.Deflate, Enum.CompressionLevel.OptimizeForSize));
    local back = util.DeserializeCBOR(util.DecompressString(util.DecodeBase64(packed),
        Enum.CompressionMethod.Deflate));
    return back, #packed;
end

local function Cbor()
    Emit("== cbor round trip");
    if (not C_EncodingUtil or not C_EncodingUtil.SerializeCBOR) then
        Emit("  this client has no C_EncodingUtil CBOR");
        return;
    end
    local passed = 0;
    for i = 1, #CBOR_CASES do
        local name, value = CBOR_CASES[i][1], CBOR_CASES[i][2];
        local ok, back, size = pcall(CborRoundTrip, value);
        local result;
        if (not ok) then
            result = "raised: " .. tostring(back);
        else
            local diff = FirstDiff(value, back, "");
            if (not diff) then
                passed = passed + 1;
            end
            result = format("%s (%d chars)", diff or "ok", size);
        end
        Emit("  %02d %-24s %s", i, name, result);
    end
    Emit("  %d/%d cases round-trip", passed, #CBOR_CASES);
end

--- **Records are kept per section, under the section's name, and a later change to this file only
--- ever adds.** A client section is measured once per build: a record already holding it is never
--- measured again, so a section added later is measured on the next login on its own and nothing
--- recorded before it is redone. The same goes for changing what a section measures: give it a new
--- name here rather than editing the old one, and the old records keep meaning what they meant.
local CLIENT_SECTIONS = {
    "client", Client, "classes", Classes, "conditionals", Conditionals,
    "restricted", Restricted, "atlases", Atlases, "specspells", SpecResolved, "apis", Apis,
    "minus candidates", MinusCandidates, "cbor", Cbor,
};

local CHARACTER_SECTIONS = {
    "spec groups", SpecGroups, "talents", Talents, "skill lines", SkillLines,
    "professions", Professions, "forms", FormsAndBars, "spellbook", Spellbook,
    "talent spells", TalentSpells,
};

--- One section's text, stamped with when it was taken. A section that raises records the raise
--- rather than taking anything else down with it.
local function Measure(name, fn)
    Lines = {};
    Emit("%s, %s", name, date("%Y-%m-%d %H:%M"));
    local ok, err = pcall(fn);
    if (not ok) then
        Emit("  !! raised: %s", tostring(err));
    end
    return table.concat(Lines, "\n");
end

local function BuildKey()
    local version, build = GetBuildInfo();
    return version .. "." .. build;
end

local function Store()
    local store = Bench.Records("camelotProbe");
    store.builds = store.builds or {};
    store.characters = store.characters or {};
    store.events = store.events or {};
    return store;
end

local function MeasureClient()
    local store, key = Store(), BuildKey();
    local record = store.builds[key] or {};
    store.builds[key] = record;
    local added = {};
    for i = 1, #CLIENT_SECTIONS, 2 do
        local name = CLIENT_SECTIONS[i];
        if (record[name] == nil) then
            record[name] = Measure(name, CLIENT_SECTIONS[i + 1]);
            added[#added + 1] = name;
        end
    end
    if (#added > 0) then
        Bench.Print(format("camelot probe: %s measured on %s", table.concat(added, ", "), key));
    end
end

--- Unlike the client, the character is measured again every time: what it records is how the
--- character stands now. One record per level keeps what an earlier level looked like.
local function CharacterRecord()
    local name, realm = UnitFullName("player");
    local key = format("%s %s-%s", BuildKey(), tostring(name), tostring(realm or GetRealmName()));
    local characters = Store().characters;
    local record = characters[key] or {};
    characters[key] = record;
    local level = UnitLevel("player");
    local atLevel = record[level] or {};
    record[level] = atLevel;
    return atLevel;
end

local function MeasureCharacter()
    local atLevel = CharacterRecord();
    for i = 1, #CHARACTER_SECTIONS, 2 do
        atLevel[CHARACTER_SECTIONS[i]] = Measure(CHARACTER_SECTIONS[i], CHARACTER_SECTIONS[i + 1]);
    end
end

--- **What a trainer sells, which the book does not hold until it is bought** (a level 1 warrior on
--- 70009 had no Battle Shout in the book). Every service with the level it needs and, off its
--- tooltip, the spell id: with that, one visit per class gives every spell the class trains.
---
--- The window lists only what its filters let through, so all three are turned on for the read and
--- put back after. The read waits a moment for the list the filters produce.
local TRAINER_FILTERS = { "available", "unavailable", "used" };

local function MeasureTrainer()
    local npc = UnitName("npc");
    local trainerType = C_Trainer and C_Trainer.GetTrainerType and C_Trainer.GetTrainerType();
    local saved = {};
    for _, filter in ipairs(TRAINER_FILTERS) do
        saved[filter] = GetTrainerServiceTypeFilter(filter);
        SetTrainerServiceTypeFilter(filter, true);
    end
    C_Timer.After(0.5, function()
        CharacterRecord()["trainer " .. tostring(npc)] = Measure("trainer " .. tostring(npc), function()
            Emit("== trainer %s, type %s: index, spell id, name, rank, level required, service type",
                tostring(npc), tostring(trainerType));
            for i = 1, GetNumTrainerServices() do
                local name, serviceType, _, reqLevel, subText = GetTrainerServiceInfo(i);
                local data = C_TooltipInfo and C_TooltipInfo.GetTrainerService(i);
                Emit("  %3d %-7s %-28s %-8s lv %-3s %s", i, tostring(data and data.id), tostring(name),
                    tostring(subText), tostring(reqLevel), tostring(serviceType));
            end
        end);
        for filter, value in pairs(saved) do
            SetTrainerServiceTypeFilter(filter, value);
        end
    end);
end

--- **What a merchant sells that teaches a spell** (a Demon Trainer's grimoires, 2026-10-01, owner:
--- a merchant window, not a trainer one). Neither the event nor the merchant API says what kind of
--- merchant this is, so every merchant is read: each item with its class and subclass, the spell
--- `GetItemSpell` names, and for a recipe-class item every tooltip line, since which of those
--- carries the spell the book teaches is the question. The read waits a moment, as the trainer's
--- does, for items the client has not cached.
--- **A profession's own spell, kept for a tool to read** (2026-10-01, owner): what Debind offers a
--- character who has not learned that profession yet, built by `tools/build-camelot-class-spells.js`.
--- Under the record's `professionSpells[spellID]`, from every character, added to and never
--- cleared. Whether it is passive is the client's answer, asked here.
function RecordProfessionSpell(spellID, spellName, professionName)
    local store = Store();
    store.professionSpells = store.professionSpells or {};
    store.professionSpells[spellID] = {
        name = spellName,
        profession = professionName,
        passive = C_Spell.IsSpellPassive(spellID) and true or false,
        build = BuildKey(),
    };
end

--- **A book a merchant sells, kept for a tool to read** (2026-10-01, owner): a Demon Trainer's
--- grimoires are the case. `GetItemSpell` names only the spell that does the teaching (20270 for
--- Grimoire of Firebolt (Rank 2), measured), never the one taught (7799, the imp's), and no client
--- call reaches that; the tool takes the first to wowhead for the second. Under
--- the record's `books[itemID]`, added to and never cleared.
---
--- The "Teaches …" tooltip line is kept where the client shows one: a check on the tool's answer, not
--- a source. It shows once the item is cached, so a first visit can lack it (five of 38 on 70124,
--- all 38 on the next).
local function RecordBook(index, itemID, name, spellID, spellName, npc)
    local store = Store();
    store.books = store.books or {};
    local _, _, _, _, minLevel = C_Item.GetItemInfo(itemID);
    local teaches;
    local data = C_TooltipInfo.GetMerchantItem(index);
    for _, line in ipairs(data and data.lines or {}) do
        if (line.leftText and line.leftText:find("^Use: Teaches ")) then
            teaches = line.leftText;
        end
    end
    local held = store.books[itemID] or {};
    store.books[itemID] = {
        name = name or held.name,
        learnSpell = spellID,
        learnSpellName = spellName,
        minLevel = minLevel or held.minLevel,
        class = select(2, UnitClass("player")),
        merchant = npc,
        teaches = teaches or held.teaches,
        build = BuildKey(),
    };
end

local function MeasureMerchant()
    local npc = UnitName("npc");
    local guid = UnitGUID("npc");
    C_Timer.After(0.5, function()
        CharacterRecord()["merchant " .. tostring(npc)] = Measure("merchant " .. tostring(npc), function()
            Emit("== merchant %s, guid %s: index, item id, name, class/subclass, item spell", tostring(npc),
                tostring(guid));
            for i = 1, GetMerchantNumItems() do
                local itemID = GetMerchantItemID(i);
                local info = C_MerchantFrame.GetItemInfo(i);
                local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID or 0);
                local spellName, spellID = C_Item.GetItemSpell(itemID or 0);
                Emit("  %3d %-7s %-32s %s/%s  spell %s %s", i, tostring(itemID), tostring(info and info.name),
                    tostring(classID), tostring(subClassID), tostring(spellID), tostring(spellName));
                if (classID == Enum.ItemClass.Recipe) then
                    local data = C_TooltipInfo.GetMerchantItem(i);
                    for _, line in ipairs(data and data.lines or {}) do
                        Emit("        line type %s  id %s  %s", tostring(line.type), tostring(line.id),
                            tostring(line.leftText));
                    end
                end
                if (classID == Enum.ItemClass.Recipe and subClassID == Enum.ItemRecipeSubclass.Book and spellID) then
                    RecordBook(i, itemID, info and info.name, spellID, spellName, npc);
                end
            end
        end);
    end);
end

--- What playing can change about the character. Each of these schedules one measurement a moment
--- later, so a burst (a level up raises several) is measured once, after it settles.
local CHARACTER_EVENTS = {
    "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORMS", "TRAIT_CONFIG_UPDATED",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "SKILL_LINES_CHANGED",
    "LEARNED_SPELL_IN_SKILL_LINE",
};

--- Which events a dual spec swap or a new profession raises, with the group and the active config at
--- each. Debind
--- rebuilds on `ACTIVE_PLAYER_SPECIALIZATION_CHANGED` and on `TRAIT_CONFIG_UPDATED` for the active
--- config only.
local LOGGED_EVENTS = {
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_PLAYER_SPECIALIZATION_CHANGED", "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED",
    "PLAYER_TALENT_UPDATE",
    -- Learning a profession: which spell and skill line arrive, for a condition on the profession.
    "SKILL_LINES_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE",
};
local LOG_LIMIT = 200;

local function LogEvent(event, ...)
    local log = Store().events;
    local group = C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup();
    local line = format("%s %s %s  args %s  group %s  config %s", BuildKey(), date("%m-%d %H:%M:%S"),
        event, strjoin(",", tostringall(...)), tostring(group), tostring(C_ClassTalents.GetActiveConfigID()));
    log[#log + 1] = line;
    while (#log > LOG_LIMIT) do
        table.remove(log, 1);
    end
end

local pending = false;
local function ScheduleCharacter()
    if (pending) then
        return;
    end
    pending = true;
    C_Timer.After(2, function()
        pending = false;
        MeasureCharacter();
    end);
end

local frame = CreateFrame("Frame");
frame:RegisterEvent("PLAYER_LOGIN");
frame:RegisterEvent("TRAINER_SHOW");
frame:RegisterEvent("MERCHANT_SHOW");
local logged, measured = {}, {};
for i = 1, #LOGGED_EVENTS do
    logged[LOGGED_EVENTS[i]] = true;
end
for i = 1, #CHARACTER_EVENTS do
    measured[CHARACTER_EVENTS[i]] = true;
end
for event in pairs(logged) do
    pcall(frame.RegisterEvent, frame, event);
end
for event in pairs(measured) do
    pcall(frame.RegisterEvent, frame, event);
end
local loggedIn = false;
frame:SetScript("OnEvent", function(_, event, ...)
    if (event == "PLAYER_LOGIN") then
        loggedIn = true;
        MeasureClient();
        ScheduleCharacter();
        return;
    end
    -- Events before login would be written into a table the saved one is about to replace.
    if (not loggedIn) then
        return;
    end
    if (event == "TRAINER_SHOW") then
        MeasureTrainer();
        return;
    end
    if (event == "MERCHANT_SHOW") then
        MeasureMerchant();
        return;
    end
    if (logged[event]) then
        LogEvent(event, ...);
    end
    if (measured[event]) then
        ScheduleCharacter();
    end
end);

--- **Every spell of `ClassSpells.lua` put to the client**: its name here and whether it is passive,
--- with what it came with (its first rank, its level or where it comes from, its class), under
--- the record's `classSpells`. That record is all `tools/build-camelot-class-spells.js` reads
--- to write the release table (2026-10-01, owner), so a passive is judged once, by the client, and
--- never in the release code.
---
--- **Any class, any character**: the questions are about spell data and not about who asks, which
--- `IsSpellPassive` answering for spells nobody has learned showed (measured 2026-10-01). Each run
--- replaces the last.
---
--- **Its description too, once the spell's data has loaded** (2026-10-01, owner: one with none, a
--- bat's Summoning, is not a spell a key casts). Read before that, every description is empty, so
--- each spell is waited for (`ContinueOnSpellLoad`) and the closing line says when all have come.
local function MeasureClassSpells()
    local spells, count, passives, missing = {}, 0, 0, 0;
    local waiting, empty = 0, 0;
    local record = { build = BuildKey(), measured = date("%Y-%m-%d %H:%M"), version = 2, spells = spells };
    -- Stamped only once every answer is in, so a run cut short is asked again at the next login.
    local function Done()
        record.list = Camelot.SpellsVersion;
        Bench.Print(format("camelot probe: %d spells asked, %d passive, %d unknown to this client, %d with no"
            .. " description. /reload to save.", count, passives, missing, empty));
    end
    for spellID, entry in pairs(Camelot.Spells or {}) do
        local name = C_Spell.GetSpellName(spellID);
        local passive = name and C_Spell.IsSpellPassive(spellID) or false;
        local answer = { first = entry.first, source = entry.source, class = entry.class or false,
            name = name or false, passive = passive };
        spells[spellID] = answer;
        count = count + 1;
        if (not name) then
            missing = missing + 1;
        else
            if (passive) then
                passives = passives + 1;
            end
            waiting = waiting + 1;
            Spell:CreateFromSpellID(spellID):ContinueOnSpellLoad(function()
                answer.description = C_Spell.GetSpellDescription(spellID) or "";
                if (answer.description == "") then
                    empty = empty + 1;
                end
                waiting = waiting - 1;
                if (waiting == 0) then
                    Done();
                end
            end);
        end
    end
    Store().classSpells = record;
    Bench.Print(format("camelot probe: %d spells asked, waiting for %d descriptions.", count, waiting));
    if (waiting == 0) then
        Done();
    end
end

--- **On its own at login when `ClassSpells.lua` has moved on** from the list the record was asked
--- from (`Camelot.SpellsVersion`, raised by the tool only when the list changes).
local classSpellsFrame = CreateFrame("Frame");
classSpellsFrame:RegisterEvent("PLAYER_LOGIN");
classSpellsFrame:SetScript("OnEvent", function()
    local record = Store().classSpells;
    if (Camelot.SpellsVersion and not (record and record.list == Camelot.SpellsVersion)) then
        MeasureClassSpells();
    end
end);

Bench.AddCommand("classspells", "ask the camelot client about every spell the class spell list holds",
    MeasureClassSpells);
