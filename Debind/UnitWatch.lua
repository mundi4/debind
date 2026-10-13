local _, DebindPrivate              = ...;
local Constants                       = DebindPrivate.Constants;
local CUSTOM_TARGET_VALID_UNIT_TOKENS = Constants.CUSTOM_TARGET_VALID_UNIT_TOKENS;
local LLL                             = DebindPrivate.L;
local BindingDriver                   = DebindPrivate.BindingDriver;
local UnitWatch                       = CreateFrame("Frame", nil, nil, "SecureFrameTemplate,SecureHandlerAttributeTemplate");
local dump                            = DebindPrivate.dump;

--- 12.1 answers some unit APIs with secrets for units outside our access (arena enemies,
--- mostly). A secret survives being stored, but a boolean test, a compare, a concat or a
--- format on one raises - so any insecure-side read that feeds those goes through here:
--- a secret becomes nil, and the caller treats it as "no answer", which is what it is.
--- (`issecretvalue` does not exist before 12.1; the guard short-circuits away there.)
--- **Read as a global on every call, not cached in a local**, because the headless specs install
--- one after this file has loaded to drive this guard.
local function PlainOrNil(value)
    if (issecretvalue and issecretvalue(value)) then
        return nil;
    end
    return value;
end
DebindPrivate.PlainOrNil = PlainOrNil;

--- `UnitIsUnit` is marked ConditionalSecret: an identity we cannot confirm is treated as
--- "not the same unit" rather than an error.
local function SameUnit(a, b)
    return PlainOrNil(UnitIsUnit(a, b)) == true;
end

DebindPrivate.UnitWatch             = UnitWatch;
DebindPrivate.UnitWatchHeaders      = {};

--- The group headers this file builds, so `FrameRegistry`'s header door can leave them alone.
--- `SecureGroupHeader_OnLoad` and `_Update` are hooked globally there, and the hook is handed
--- whichever header the client just laid out -- ours included, because these are
--- `SecureGroupHeaderTemplate` too. Their children pass every gate `RegisterFrame` has, so without
--- this they register as click-cast frames.
---
--- Keyed by the frame rather than the alias because that is the question being asked, and because
--- the roster watcher below has no alias.
DebindPrivate.OwnGroupHeaders       = {};


SecureHandlerSetFrameRef(UnitWatch, "debind_driver", BindingDriver);
SecureHandlerExecute(UnitWatch, [=[
    unitwatch = self
    debind_driver = self:GetFrameRef("debind_driver")
    UnitwatchHeaders = newtable()
    ChildFrames = newtable()
    unitNames = newtable()
    unitMap = newtable()
    CUSTOM_TARGET_VALID_UNIT_TOKENS = newtable()
]=]);
do
    local tmp = {};
    for k, v in pairs(CUSTOM_TARGET_VALID_UNIT_TOKENS) do
        tmp[#tmp + 1] = format("CUSTOM_TARGET_VALID_UNIT_TOKENS[%q]=%q", k, v);
    end
    SecureHandlerExecute(UnitWatch, table.concat(tmp, "\n"));
end

--- The `nameList` a custom target's header has to hold to find this group member. `false` where
--- the member exists and the client has loaded no name for them yet, so the press can be turned
--- down rather than leave a bare token the next layout drops (`_onattributechanged`). nil where
--- there is no name to be had for any other reason -- a secret, or no such member -- and the
--- press keeps the bare token as it always did.
---
--- **Every spelling a header compares this member by**, the "-" one first where `UnitName` has
--- loaded (`GetGroupRosterInfo` in `SecureGroupHeaders.lua`). On retail the first two are one,
--- `FULL_PLAYER_NAME` being "%s-%s" there; on camelot they differ, and each finds the member in only
--- one kind of group (measured on 1.60.1.70338):
---
--- - `UnitName`'s two returns joined by "-": what a party's header compares. "Jathelbur-Drillmaven"
---   filled party1 and, in a raid, nobody.
--- - the name as the client shows it (`JoinUnitName`): what camelot's raid roster answers.
---   `GetRaidRosterInfo` gave "Jathelbur Drillmaven" for every member, and that spelling filled
---   raid2 and, in a party, nobody. Holding it from the start is what finds a party's pin in a
---   raid that formed in a fight, when no roster update comes to carry anything. It is also what a
---   released build saved there, through `FULL_PLAYER_NAME`, which camelot has as "%s %s".
--- - in a raid, `GetRaidRosterInfo`'s own name, read rather than taken to equal either. **The
---   index comes from `UnitInRaid`, not the token**: a member of the reader's subgroup is `partyN`
---   as well (party1 answered 2 and was raid2).
---
--- **Two members who share a spelling are two the header cannot tell apart either**: each one is
--- the client's own name for the member wherever a header compares it. So taking a shared spelling
--- to mean the same person loses nothing the header kept (`CarryNamePins`).
---
--- **`UNKNOWNOBJECT` is no name**, from `UnitName` or from the roster. The client answers it for
--- every member it has not loaded yet, so in a list it would stand for all of them and
--- `CarryNamePins` would gather each one's names. **Either side can know the name without the
--- other**: in a raid the roster's alone is enough, since it is the one the header compares there,
--- and the "-" name joins it once it loads.
local function HeaderNameList(unit)
    local name, second = DebindPrivate.PlainUnitName(unit);
    local unloaded = name == UNKNOWNOBJECT;
    local joined, shown;
    if (name and not unloaded) then
        joined = (second and second ~= "") and (name .. "-" .. second) or name;
        shown = DebindPrivate.JoinUnitName(name, second);
    end
    local index = IsInRaid() and PlainOrNil(UnitInRaid(unit));
    local roster = index and PlainOrNil((GetRaidRosterInfo(index)));
    if (roster == UNKNOWNOBJECT) then
        unloaded = true;
        roster = nil;
    end

    local list = joined;
    if (shown and shown ~= joined) then
        list = list .. "," .. shown;
    end
    if (roster and roster ~= joined and roster ~= shown) then
        list = list and (list .. "," .. roster) or roster;
    end
    if (list) then
        return list;
    end
    if (unloaded and UnitExists(unit)) then
        return false;
    end
    return nil;
end

--- The first name in a list, nil where it has none. **A list is not always ours**: `/deb
--- custom1` and the `DebindCustom` buttons take whatever they are handed, `":,Bob"` included.
local function PinKey(list)
    return list and strmatch(list, "^[^,]+");
end

--- The pin's "-" name as the client shows a name, for a chat line naming someone the group no
--- longer has. A first name holds no "-", so the first one is where the second name starts. A
--- list with no first name is shown as it is.
local function ShownNameOfList(list)
    local key = PinKey(list);
    if (not key) then
        return list;
    end
    local first, second = strmatch(key, "^([^-]+)-(.+)$");
    if (first) then
        return DebindPrivate.JoinUnitName(first, second);
    end
    return key;
end

---------------------------------------
-- UpdateGroupRoster
do
    local _prevUnitNameMap = {};

    --- **A pin held by name gains the names this roster writes for the same person.** The header
    --- looks up a different name in a raid than in a party, so a list that lacks one finds nobody
    --- once the group converts: one handed over by hand, or one a released build saved. Out of
    --- combat only, like everything here.
    ---
    --- **Any spelling the two lists share says it is the same person**, as far as a header can tell:
    --- two members who share one are two it could not tell apart either (`HeaderNameList`). So a
    --- list holding only the raid's spelling is found again in a party.
    ---
    --- **Names are added and never taken away.** A roster that cannot answer a member's raid name
    --- yet (a login into a raid) writes a list without it, and replacing with that would lose the
    --- one name the raid header reads until the next roster update -- none comes in a fight. A list
    --- handed over by hand can also name people the roster says nothing about, and they stay.
    ---
    --- **The custom headers can be missing.** The roster watcher below is shown while this file is
    --- still loading, its first layout calls `UpdateGroupRoster`, and the custom headers are made
    --- after it.
    local function CarryNamePins(unitNameMap)
        for i = 1, 2 do
            local header = DebindPrivate.UnitWatchHeaders["custom" .. i];
            local list = header and header:IsShown() and header:GetAttribute("nameList");
            if (list) then
                -- Trimmed as the header trims each name it compares (`fillTable` in
                -- `SecureGroupHeaders.lua`); a list typed by hand can carry spaces.
                local held = {};
                for entry in list:gmatch("[^,]+") do
                    held[strtrim(entry)] = true;
                end
                -- Judging against the list as it grows is safe because every spelling a roster
                -- writes names one character: on retail a name is unique on its realm and carries
                -- the realm when it is another's, and on camelot the first name and surname are
                -- unique together. Two members never share one, so a spelling added here cannot
                -- lead on to somebody else.
                local carried = list;
                for _, names in pairs(unitNameMap) do
                    local same = false;
                    if (names) then
                        for entry in names:gmatch("[^,]+") do
                            if (held[entry]) then
                                same = true;
                                break;
                            end
                        end
                    end
                    if (same) then
                        for entry in names:gmatch("[^,]+") do
                            if (not held[entry]) then
                                held[entry] = true;
                                carried = carried .. "," .. entry;
                            end
                        end
                    end
                end
                if (carried ~= list) then
                    header:SetAttribute("nameList", carried);
                end
            end
        end
    end
    function UnitWatch:UpdateGroupRoster()
        if (InCombatLockdown()) then
            return;
        end

        local unitNameMap = {};
        if (IsInRaid()) then
            for i = 1, MAX_RAID_MEMBERS do
                local unitToken = "raid" .. i;
                unitNameMap[unitToken] = HeaderNameList(unitToken);
            end
        end
        if (IsInRaid() or IsInGroup()) then
            for i = 1, MAX_PARTY_MEMBERS do
                local unitToken = "party" .. i;
                unitNameMap[unitToken] = HeaderNameList(unitToken);
            end
        end

        if (next(unitNameMap) == nil) then
            if (next(_prevUnitNameMap) ~= nil) then
                SecureHandlerExecute(UnitWatch, "wipe(unitNames)");
            end
        else
            local strArr = {};
            for k, v in pairs(unitNameMap) do
                if (_prevUnitNameMap[k] ~= v) then
                    if (v == false) then
                        strArr[#strArr + 1] = format("unitNames[%q]=false", k);
                    else
                        strArr[#strArr + 1] = format("unitNames[%q]=%q", k, v);
                    end
                end
            end
            for k in pairs(_prevUnitNameMap) do
                if (unitNameMap[k] == nil) then
                    strArr[#strArr + 1] = format("unitNames[%q]=nil", k);
                end
            end
            if (#strArr > 0) then
                SecureHandlerExecute(UnitWatch, table.concat(strArr, "\n"));
            end
        end

        _prevUnitNameMap = unitNameMap;
        CarryNamePins(unitNameMap);
        UnitWatch:SetAttribute("grouproster_uptodate", true);
        SecureHandlerExecute(UnitWatch, [[self:RunAttribute("OnGroupRosterChanged", true)]]);
    end
end

local CreateUnitWatchHeader;
do
    --- **Wrapped onto the header's last child, not onto a spare one that only ever hides.**
    ---
    --- `configureChildren` writes `unit` on every child it has -- a token to the ones it filled,
    --- `nil` to the rest -- and the last child is the last of those writes either way, so this
    --- runs once per layout with the final arrangement already in place. It leans on an unchanged
    --- write still raising the event, which is documented nowhere; that was measured in game on
    --- 2026-08-28 and the in-game kit's "Unchanged attribute writes" case is what holds it.
    ---
    --- **Nothing may be added after the last child.** The mechanism is "the highest index is
    --- written last", so a child past this one would take the hook's place silently.
    ---
    --- `isRole` is false on a header that only answers an alias, and `hasAlias` is false on
    --- `damager` -- there is no `@damager` for a lone one to be, so the search for it is not run.
    local CheckUnits = [=[
if (name ~= "unit") then
    return
end

local alias, numFrames, isRole, hasAlias = %q, %d, %s, %s
local header = UnitwatchHeaders[alias]
if (not header:IsShown()) then
    return
end

if (isRole) then
    debind_driver:RunAttribute("SetRoleUnits", alias, numFrames)
end

if (hasAlias) then
    local matchedUnit, tooMany
    for i = 1, numFrames do
        local unit = ChildFrames[alias][i]:GetAttribute("unit")
        if (not unit) then
            break
        end
        if (matchedUnit) then
            matchedUnit = nil
            tooMany = true
            break
        end
        matchedUnit = unit
    end

    if (unitMap[alias] ~= matchedUnit) then
        unitMap[alias] = matchedUnit
        debind_driver:RunAttribute("SetUnit", alias, matchedUnit)
        if (tooMany) then
            unitwatch:CallMethod("OnSpecialUnitChanging", alias, false)
        else
            unitwatch:CallMethod("OnSpecialUnitChanging", alias, matchedUnit)
        end
    end
end
]=];

    --- Which headers feed the role map, and the bit each one stands for on the condition side.
    ---
    --- **The alias is the role name**, which is what the restricted side stores: `UnitRoles`
    --- holds `"tank"` / `"healer"` / `"damager"` and nothing has to translate.
    ---
    --- `damager` is here and nowhere else: it is not a unit anyone can aim at, it exists so that
    --- **off the map means no role is assigned** rather than "we only looked for two of the
    --- three". Without it a plain party, where nobody is assigned anything, would read as all
    --- damage.
    local ROLE_HEADER_BITS = {
        tank = Constants.ROLE_TANK,
        healer = Constants.ROLE_HEALER,
        damager = Constants.ROLE_DAMAGER,
    };
    DebindPrivate.ROLE_HEADER_BITS = ROLE_HEADER_BITS;

    --- How many child slots each header has right now, which is not the same as how many the
    --- layout is allowed to fill (`unitsPerColumn`).
    local _slots = {};

    local function WireHeader(alias, header, from, to)
        for i = from, to do
            local childFrame = CreateFrame("Button", nil, header, "SecureFrameTemplate");
            header:SetAttribute("child" .. i, childFrame);
            SecureHandlerSetFrameRef(header, "child" .. i, childFrame);
        end

        SecureHandlerSetFrameRef(UnitWatch, "unitwatch_header", header);
        SecureHandlerExecute(UnitWatch, ([=[
            local alias, from, to = %q, %d, %d
            local header = self:GetFrameRef("unitwatch_header")
            UnitwatchHeaders[alias] = header
            ChildFrames[alias] = ChildFrames[alias] or newtable()
            for i = from, to do
                ChildFrames[alias][i] = header:GetFrameRef("child"..i)
            end
        ]=]):format(alias, from, to));

        -- The driver reaches the header through this rather than through an argument: a frame
        -- handle passed to `RunAttribute` arrives nil on the other side (measured in game,
        -- 2026-08-28), and `SetRoleUnits` has to walk these children from the environment the map
        -- lives in.
        if (ROLE_HEADER_BITS[alias]) then
            SecureHandlerSetFrameRef(BindingDriver, "rolehdr_" .. alias, header);
        end

        SecureHandlerWrapScript(header:GetAttribute("child" .. to), "OnAttributeChanged",
            UnitWatch, CheckUnits:format(alias, to,
                tostring(ROLE_HEADER_BITS[alias] ~= nil), tostring(alias ~= "damager")));
        _slots[alias] = to;
    end

    --- Gives a header enough slots to hold `slots` units, and lets the layout fill that many.
    ---
    --- **It only ever grows.** A frame cannot be destroyed, so coming back down would mean moving
    --- the hook onto a child the layout can fill, where it would run part way through an
    --- arrangement instead of after it. Turning the role map off lowers `unitsPerColumn` and
    --- leaves the slots; the hook's child is still the last thing `configureChildren` touches,
    --- because the tidy loop walks every child that exists.
    ---
    --- **Out of combat only.** `SecureHandlerSetFrameRef` and `SecureHandlerWrapScript` both go
    --- through the API frame, which raises during combat -- which is also why the slots have to
    --- be there before the fight rather than when the roster grows.
    function DebindPrivate.SetUnitWatchSlots(alias, slots)
        local header = DebindPrivate.UnitWatchHeaders[alias];
        if (not header or InCombatLockdown()) then
            return;
        end

        local have = _slots[alias] or 0;
        if (slots > have) then
            SecureHandlerUnwrapScript(header:GetAttribute("child" .. have), "OnAttributeChanged");
            WireHeader(alias, header, have + 1, slots);
        end
        header:SetAttribute("unitsPerColumn", slots);
    end

    function CreateUnitWatchHeader(alias, numFrames, ...)
        local header = CreateFrame("Button", nil, nil, "SecureGroupHeaderTemplate");
        DebindPrivate.UnitWatchHeaders[alias] = header;
        DebindPrivate.OwnGroupHeaders[header] = true;
        header:Hide();

        header:SetAttribute("alias", alias);
        header:SetAttribute("showParty", true);
        header:SetAttribute("showRaid", true);
        if (strsub(alias, 1, 6) ~= "custom"
                and DebindPrivate.Options.excludePlayer
                and DebindPrivate.Options.excludePlayer[alias]) then
            header:SetAttribute("showPlayer", false);
        else
            header:SetAttribute("showPlayer", true);
        end
        header:SetAttribute("showSolo", true);
        header:SetAttribute("groupingOrder", "1,2,3,4,5,6,7,8");
        header:SetAttribute("sortMethod", "NAME");
        header:SetAttribute("maxColumns", 1);
        header:SetAttribute("unitsPerColumn", numFrames);
        header:SetAttribute("template", "");
        header:SetAttribute("templateType", "Frame");

        for i = 1, select("#", ...), 2 do
            header:SetAttribute(select(i, ...), select(i + 1, ...));
        end

        WireHeader(alias, header, 1, numFrames);

        return header;
    end
end

-- Tidies custom targets when the roster changed (uptodate=false) and when it is current
-- again (uptodate=true). Name-tracked ones (their header is shown) follow the person by
-- themselves, and `UpdateGroupRoster` carries their list across a party becoming a raid, so only
-- the volatile ones (a raw token) are touched here.
--
-- A volatile one is dropped rather than carried over because we never learned who it points
-- at. `unitNames` is filled by `UpdateGroupRoster`, which bails out in combat, so from the
-- first roster change of a fight onwards a raw `raid7` has no name behind it. At the next
-- roster change there is nothing to compare against and no way to tell whether `raid7` is
-- still the same person, and aiming at the wrong one is worse than aiming at nobody.
--
-- Called explicitly instead of being hung off the attribute changed event. SetAttribute with
-- an unchanged value does fire `_onattributechanged` (measured in game), but that is not
-- documented behaviour, and if invalidation silently stops running then `@custom1` points at
-- a stranger once the roster has shifted, so nothing here leans on it.
UnitWatch:SetAttribute("OnGroupRosterChanged", [==[
    local uptodate = ...
    for i = 1, 2 do
        local alias = "custom"..i
        local unit = unitMap[alias]
        if (CUSTOM_TARGET_VALID_UNIT_TOKENS[unit] == "group") then
            if (not UnitwatchHeaders[alias]:IsShown()) then
                if (uptodate) then
                    local unitName = unitNames[unit]
                    if (unitName) then
                        self:SetAttribute(alias, ":"..unitName)
                    end
                else
                    self:SetAttribute(alias, false)
                end
            end
        end
    end
]==]);

--- **The roster watcher: one child, and every layout of it reaches `UpdateGroupRoster`**, for the
--- reason `CheckUnits` above leans on: each layout writes `unit` on the child, unchanged or not.
do
    local header = CreateFrame("Frame", nil, nil, "SecureGroupHeaderTemplate");
    DebindPrivate.OwnGroupHeaders[header] = true;
    header:SetAttribute("showParty", true);
    header:SetAttribute("showRaid", true);
    header:SetAttribute("showSolo", true);
    header:SetAttribute("groupFilter", "1,2,3,4,5,6,7,8");
    header:SetAttribute("maxColumns", 1);
    header:SetAttribute("unitsPerColumn", 1);
    header:SetAttribute("template", "");
    header:SetAttribute("templateType", "Frame");

    local childFrame = CreateFrame("Button", nil, header, "SecureFrameTemplate");
    header:SetAttribute("child1", childFrame);
    SecureHandlerSetFrameRef(header, "child1", childFrame);

    SecureHandlerWrapScript(childFrame, "OnAttributeChanged", UnitWatch, [==[
        if (name ~= "unit") then
            return
        end
        unitwatch:SetAttribute("grouproster_uptodate", false)
        unitwatch:RunAttribute("OnGroupRosterChanged", false)
        unitwatch:CallMethod("UpdateGroupRoster")
    ]==]);

    header:Show()
end

do
    local UNITWATCH_HEADER_PROPS = {
        tank = { 2, "roleFilter", "TANK", "showSolo", false },
        healer = { 2, "roleFilter", "HEALER", "showSolo", false },
        --- **Born at its full size.** The other role headers start narrow because `@tank` and
        --- `@healer` only ever need to tell one from more than one; this one answers nothing but
        --- the role map, so it is either holding the whole group or hidden.
        damager = { Constants.MAX_ROLE_SLOTS, "roleFilter", "DAMAGER", "showSolo", false },
        maintank = { 2, "roleFilter", "MAINTANK", "showSolo", false },
        mainassist = { 2, "roleFilter", "MAINASSIST", "showSolo", false },
        custom1 = { 1, "nameList", "" },
        custom2 = { 1, "nameList", "" },
    };

    --- The aliases that cannot be filled while the reader is alone, read off the table above rather
    --- than listed again. `showSolo = false` is the whole of what makes one of them empty solo, so a
    --- header added with that property joins this set without anyone remembering to.
    ---
    --- `ActionBindings.lua`'s `CannotStand` reads it to mark a binding `dead` where "only while solo" is set
    --- against a unit that needs a group.
    --- **Party and raid are not told apart here, and that is measured rather than assumed.** Main
    --- tank and main assist are assigned in a raid, but the assignment survives converting the group
    --- down: in a party `GetPartyAssignment("MAINTANK", "party1")` still answers true. Calling them
    --- raid-only would mark a binding that fires `dead`, and `BuildKeyMap` leaves it off the key --
    --- the key dies rather than going yellow.
    --- The aliases a reader may keep themselves out of. `damager` is not one: it answers the role
    --- map rather than a `@unit`, so leaving yourself out of it would leave your own role unknown
    --- to every binding that reads that map.
    DebindPrivate.EXCLUDE_PLAYER_UNITS = { "tank", "healer", "maintank", "mainassist" };

    DebindPrivate.UNITS_ABSENT_WHEN_SOLO = {};
    for alias, props in pairs(UNITWATCH_HEADER_PROPS) do
        for i = 2, #props - 1 do
            if (props[i] == "showSolo" and props[i + 1] == false) then
                DebindPrivate.UNITS_ABSENT_WHEN_SOLO[alias] = true;
            end
        end
    end

    function DebindPrivate.GetUnitWatchHeader(alias, allowCreate)
        local header = DebindPrivate.UnitWatchHeaders[alias];
        if (not header and allowCreate) then
            if (not UNITWATCH_HEADER_PROPS[alias]) then
                return;
            end
            header = CreateUnitWatchHeader(alias, unpack(UNITWATCH_HEADER_PROPS[alias]));
        end
        return header;
    end

    --- `slots` is how many units this rebuild needs the header to hold. Absent leaves it where it
    --- is, which is what every caller that only wants the alias means.
    function DebindPrivate.EnableUnitWatch(unit, slots)
        local header = DebindPrivate.UnitWatchHeaders[unit];
        if (not header) then
            if (not UNITWATCH_HEADER_PROPS[unit]) then
                return;
            end
            header = CreateUnitWatchHeader(unit, unpack(UNITWATCH_HEADER_PROPS[unit]));
        end

        if (slots) then
            DebindPrivate.SetUnitWatchSlots(unit, slots);
        end

        header:Show();
        return header;
    end

    function DebindPrivate.DisableUnitWatch(unit)
        local header = DebindPrivate.UnitWatchHeaders[unit];
        if (header and header:IsShown()) then
            header:Hide();
            SecureHandlerExecute(UnitWatch, format("unitMap[%q] = nil", unit));
            -- **A hidden header runs no tidy pass of its own.** `CheckUnits` leaves at
            -- `header:IsShown()`, and `SecureGroupHeader_Update` will not even reach it, so the
            -- rows this header put on the map have to be taken off from here or they outlive it.
            if (DebindPrivate.ROLE_HEADER_BITS[unit]) then
                SecureHandlerExecute(BindingDriver,
                    format([[self:RunAttribute("ClearRoleUnits", %q)]], unit));
            end
            UnitWatch:OnSpecialUnitChanging(unit, nil);
        end
    end
end

CreateUnitWatchHeader("custom1", 1, "nameList", "");
CreateUnitWatchHeader("custom2", 1, "nameList", "");

-- false 실패
-- nil unset
-- value
local function DoResolveUnitToken(value)
    if (strsub(value, 1, 1) == ":") then
        return value;
    end

    local unitType = CUSTOM_TARGET_VALID_UNIT_TOKENS[value];
    if (unitType) then
        return value, unitType;
    end

    if (UnitExists(value)) then
        if (SameUnit(value, "player")) then
            return "player", "player";
        elseif (SameUnit(value, "pet")) then
            return "pet", "pet";
        end

        -- target focus targettarget focustarget mouseover etc etc
        --- `UnitInRaid` is marked SecretWhenUnitIdentityRestricted, and `mouseover` over a frame
        --- we do not own in combat is exactly that: an index we cannot read is treated as not in
        --- the raid rather than concatenated into a token.
        local raidID = PlainOrNil(UnitInRaid(value));
        if (raidID) then
            return "raid" .. raidID, "group";
        elseif (UnitInParty(value)) then
            for i = 1, MAX_PARTY_MEMBERS do
                if (SameUnit("party" .. i, value)) then
                    return "party" .. i, "group";
                end
            end
        end

        for i = 1, Constants.MAX_BOSSES do
            if (SameUnit("boss" .. i, value)) then
                return "boss" .. i, "boss";
            end
        end

        for i = 1, MAX_ARENA_ENEMIES do
            if (SameUnit("arena" .. i, value)) then
                return "arena" .. i, "arena";
            end
        end

        return false;
    end

    return nil;
end

function UnitWatch:ResolveUnitToken(unitToken)
    if (InCombatLockdown()) then
        return;
    end
    local resolvedUnit = DoResolveUnitToken(unitToken);
    self:SetAttribute("resolvedUnit", resolvedUnit);
end

function UnitWatch:LoadCustomTargets()
    for i = 1, 2 do
        local alias = "custom" .. i;
        local savedValue = DebindPrivate.GetSavedCustomTarget(alias);
        if (savedValue) then
            UnitWatch:SetAttribute(alias, savedValue);
        end
    end
end

do
    local _lastSeen = {};
    local _changedAliases = {};
    local _sortedUnits = { "custom1", "custom2", "tank", "healer" };

    --- 12.1 arenas answer UnitClass (and friends) with secrets for enemy players, and
    --- neither the class-color table nor CreateColor can digest a secret - the lookup
    --- raised and took the rest of this update pass with it. The color is cosmetic, so
    --- anything unreadable falls back to gray. (GetClassColorObj can also return nil
    --- for a token it does not know; the same fallback covers that.)
    local function UnitDisplayColor(unit)
        local ok, color = pcall(function()
            if (UnitIsPlayer(unit)) then
                local _, classFilename = UnitClass(unit);
                return GetClassColorObj(classFilename);
            end
            return CreateColor(UnitSelectionColor(unit));
        end);
        return (ok and color) or GRAY_FONT_COLOR;
    end

    local function CustomTargetsChangedCallback()
        for _, alias in ipairs(_sortedUnits) do
            local info = _changedAliases[alias];
            if (info) then
                if (alias == "custom1" or alias == "custom2") then
                    local value = DebindPrivate.Units[alias];
                    local set = info.set;
                    local invalidating = info.invalidating;
                    local unitName, isVolatile, saveValue, guid;

                    if (value) then
                        local unitType = CUSTOM_TARGET_VALID_UNIT_TOKENS[value];
                        unitName = DebindPrivate.GetUnitFullName(value);
                        guid = PlainOrNil(UnitGUID(value));
                        if (unitType == "group") then
                            local header = DebindPrivate.UnitWatchHeaders[alias];
                            isVolatile = not header:IsShown();
                            local list;
                            if (isVolatile) then
                                list = HeaderNameList(value);
                            else
                                list = header:GetAttribute("nameList");
                            end
                            if (list) then
                                saveValue = ":" .. list;
                            end
                        else
                            saveValue = value;
                        end
                    elseif (DebindPrivate.UnitWatchHeaders[alias]:IsShown()) then
                        local list = DebindPrivate.UnitWatchHeaders[alias]:GetAttribute("nameList");
                        if (list) then
                            unitName = ShownNameOfList(list);
                            saveValue = ":" .. list;
                        end
                    end

                    DebindPrivate.SaveCustomTarget(alias, saveValue);

                    if (set or _lastSeen[alias] ~= guid) then
                        _lastSeen[alias] = guid;
                        if (value or unitName) then
                            local color;
                            if (value and UnitExists(value)) then
                                color = UnitDisplayColor(value);
                            else
                                color = GRAY_FONT_COLOR;
                            end
                            local colorCodedName = color:WrapTextInColorCode(unitName or value);
                            if (isVolatile) then
                                DebindPrivate.DisplayMessage(format(LLL["CUSTOM_TARGET_SET_VOLATILE"], LLL["UNIT_" .. strupper(alias)], colorCodedName));
                            else
                                DebindPrivate.DisplayMessage(format(LLL["SPECIAL_UNIT_SET_MESSAGE"], LLL["UNIT_" .. strupper(alias)], colorCodedName));
                            end
                        elseif (invalidating) then
                            DebindPrivate.DisplayMessage(format(LLL["CUSTOM_TARGET_INVALIDATED"], LLL["UNIT_" .. strupper(alias)]));
                        else
                            DebindPrivate.DisplayMessage(format(LLL["SPECIAL_UNIT_UNSET_MESSAGE"], LLL["UNIT_" .. strupper(alias)]));
                        end
                    end
                else
                    local value = DebindPrivate.Units[alias] or nil;
                    local invalidating = info.invalidating;
                    local unitName, guid;

                    if (value) then
                        unitName = DebindPrivate.GetUnitFullName(value);
                        guid = PlainOrNil(UnitGUID(value));
                    end

                    if (_lastSeen[alias] ~= guid) then
                        _lastSeen[alias] = guid;
                        if (value or unitName) then
                            local color;
                            if (value and UnitExists(value)) then
                                color = UnitDisplayColor(value);
                            else
                                color = GRAY_FONT_COLOR;
                            end
                            local colorCodedName = color:WrapTextInColorCode(unitName or value);
                            DebindPrivate.DisplayMessage(format(LLL["SPECIAL_UNIT_SET_MESSAGE"], LLL["UNIT_" .. strupper(alias)], colorCodedName));
                        elseif (invalidating) then
                            DebindPrivate.DisplayMessage(format(LLL["SPECIAL_UNIT_UNSET_MESSAGE_TOO_MANY"], LLL["UNIT_" .. strupper(alias)]));
                        else
                            DebindPrivate.DisplayMessage(format(LLL["SPECIAL_UNIT_UNSET_MESSAGE"], LLL["UNIT_" .. strupper(alias)]));
                        end
                    end
                end
            end
        end

        wipe(_changedAliases);
    end

    function UnitWatch:OnSpecialUnitChanging(alias, value, set)
        if (not next(_changedAliases)) then
            C_Timer.After(0, CustomTargetsChangedCallback);
        end
        _changedAliases[alias] = _changedAliases[alias] or {};
        _changedAliases[alias].value = value or nil;
        _changedAliases[alias].set = _changedAliases[alias].set or set;
        _changedAliases[alias].invalidating = value == false;
    end

    --- Three causes wearing one failure, and the reader can act on a different thing in each.
    ---
    --- `value` is `mouseover` only where the unitframe slot was empty, which is a unit frame whose
    --- addon kept it (the `_onattributechanged` body).
    function UnitWatch:OnSetCustomTargetFailed(alias, value, originalValue)
        --- **Combat decides before anything is looked up, because in combat the lookup is not what
        --- failed.** `DoResolveUnitToken` still answers under lockdown; what cannot happen is
        --- handing that answer back, since writing `resolvedUnit` on a protected frame is refused.
        --- So a unit it resolves perfectly well came out as "failed to set", naming a cause the
        --- reader could do nothing about.
        if (InCombatLockdown()) then
            if (originalValue == "unitframe" and value == "mouseover") then
                DebindPrivate.DisplayMessage(LLL["CUSTOM_TARGET_FRAME_NOT_OURS_IN_COMBAT"]);
            else
                DebindPrivate.DisplayMessage(LLL["CUSTOM_TARGET_UNSUPPORTED_UNIT_IN_COMBAT"]);
            end
            return;
        end

        --- `false` means the unit exists and no token points at it.
        local resolvedUnit = DoResolveUnitToken(value);
        if (resolvedUnit == false) then
            DebindPrivate.DisplayMessage(LLL["CUSTOM_TARGET_UNSUPPORTED_UNIT"]);
        else
            DebindPrivate.DisplayMessage(format(LLL["CUSTOM_TARGET_FAILED"], LLL["UNIT_" .. strupper(alias)], value));
        end
    end

    function UnitWatch:OnCustomTargetNameNotLoaded(alias)
        DebindPrivate.DisplayMessage(format(LLL["CUSTOM_TARGET_NAME_NOT_LOADED"], LLL["UNIT_" .. strupper(alias)]));
    end
end

UnitWatch:SetAttribute("_onattributechanged", [==[
    if (name == "custom1" or name == "custom2") then
        local alias, unit, nameList = name, value or nil
		if (unit) then
			unit = strtrim(unit)
            if (unit == "" or unit == "none" or unit == ":") then
                unit = nil
			elseif (unit == "unitframe") then
                unit = debind_driver:RunAttribute("GetUnitFrameUnit")
                -- The unitframe slot is filled by frames that were handed over; on every other unit
                -- frame it stays empty. Out of combat ResolveUnitToken turns mouseover into a
                -- token, so those frames still answer. In combat it cannot, and the value falls
                -- through to OnSetCustomTargetFailed below.
                if (not unit and UnitExists("mouseover")) then
                    unit = "mouseover"
                end
            end
		end

		if (unit) then
			self:SetAttribute("resolvedUnit", unit)
			self:CallMethod("ResolveUnitToken", unit)
            unit = self:GetAttribute("resolvedUnit") or unit
		end

        local header = UnitwatchHeaders[alias]
        -- A name the header holds and nobody in the group answers to leaves unitMap nil, so a
        -- clear compares nil with nil; the header is what still holds it. Only a clear asks: a
        -- press over the person the header already matched, after a roster change in combat,
        -- would come back with no nameList and turn the name into a bare token.
        if (unit ~= unitMap[alias] or (not unit and header:IsShown())) then
            if (unit) then
                if (CUSTOM_TARGET_VALID_UNIT_TOKENS[unit]) then
                    if (CUSTOM_TARGET_VALID_UNIT_TOKENS[unit] == "group") then
                        if (UnitExists(unit)) then
                            if (self:GetAttribute("grouproster_uptodate")) then
                                nameList = unitNames[unit]
                                -- false is a member the client has no name for yet (HeaderNameList).
                                -- A bare token would be dropped by the roster watcher's next layout,
                                -- which that name arriving sets off, so the press is turned down and
                                -- the pin before it stays. nil keeps the bare token.
                                if (nameList == false) then
                                    self:CallMethod("OnCustomTargetNameNotLoaded", alias)
                                    return
                                end
                            end
                        else
                            unit = nil
                        end
                    end
                elseif (strsub(unit, 1, 1) == ":") then
                    nameList = strsub(unit, 2)
                elseif (UnitExists(unit)) then
                    self:CallMethod("OnSetCustomTargetFailed", alias, unit, value)
                    return
                else
                    unit = nil
                end
            end

            if (nameList) then
                header:SetAttribute("nameList", nameList)
                header:Show()
            else
                header:Hide()
                if (unitMap[alias] ~= unit) then
                    unitMap[alias] = unit
                    debind_driver:RunAttribute("SetUnit", alias, unit or nil)
                end
            end
        end

        if (value == false) then
            self:CallMethod("OnSpecialUnitChanging", alias, false)
        else
            self:CallMethod("OnSpecialUnitChanging", alias, unit, true)
        end
	end
]==]);

--- **This PLAYER_LOGIN has to come after the one in Events.lua.** The saved custom targets
--- `LoadCustomTargets` reads are what the pre-rename import puts in (`Events.PLAYER_LOGIN` calls
--- `RunLegacyMigration`), and for a user coming across they are filled only after that call. Run
--- first, this reads nothing and attaches nothing, and a migrated character's custom targets look
--- empty for that one login.
---
--- **The file order in `Debind.xml` is the only thing making that order** (Events.lua above
--- UnitWatch.lua). Handlers on one event are called in the order they registered, so swapping
--- those two lines breaks this in silence. Remove the dependency before moving either.
UnitWatch:SetScript("OnEvent", function(_, event, arg1)
    if (event == "PLAYER_LOGIN") then
        -- Loaded first, so the roster below can carry a list saved in a party to the raid the
        -- reader logged back into (`CarryNamePins` only sees a pin whose header shows). A saved
        -- value is a name list or a token that is not a group's, and neither needs the roster.
        UnitWatch:LoadCustomTargets();
        UnitWatch:UpdateGroupRoster();
        UnitWatch:RegisterEvent("PLAYER_REGEN_ENABLED");
        UnitWatch:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT");
        UnitWatch:RegisterEvent("ARENA_OPPONENT_UPDATE");
        UnitWatch:RegisterUnitEvent("UNIT_PET", "player");
    elseif (event == "PLAYER_REGEN_ENABLED") then
        if (not UnitWatch:GetAttribute("grouproster_uptodate")) then
            UnitWatch:UpdateGroupRoster();
        end
    elseif (event == "UNIT_PET") then
        if (arg1 == "player") then
            for i = 1, 2 do
                local alias = "custom" .. i;
                if (DebindPrivate.Units[alias] == "pet") then
                    UnitWatch:OnSpecialUnitChanging(alias, "pet");
                end
            end
        end
    elseif (event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT") then
        for i = 1, 2 do
            local alias = "custom" .. i;
            local value = DebindPrivate.Units[alias];
            if (value and CUSTOM_TARGET_VALID_UNIT_TOKENS[value] == "boss") then
                UnitWatch:OnSpecialUnitChanging(alias, value);
            end
        end
    elseif (event == "ARENA_OPPONENT_UPDATE") then
        local value = arg1;
        for i = 1, 2 do
            local alias = "custom" .. i;
            if (DebindPrivate.Units[alias] == value) then
                UnitWatch:OnSpecialUnitChanging(alias, value);
            end
        end
    end
end);
UnitWatch:RegisterEvent("PLAYER_LOGIN");

for i = 1, 2 do
    local button = CreateFrame("Button", "DebindCustom" .. i, nil, "SecureActionButtonTemplate");
    button:SetAttribute("alias", "custom" .. i);
    SecureHandlerWrapScript(button, "OnClick", UnitWatch, [==[
        local alias = self:GetAttribute("alias")
        local value = button
        if (not value or value == "LeftButton") then
            value = nil
        end
        unitwatch:SetAttribute(alias, value)
    ]==]);
end

