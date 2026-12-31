local _, DebindPrivate = ...;
local Constants               = DebindPrivate.Constants;

local SPECIAL_UNITS           = Constants.SPECIAL_UNITS;

local tinsert                 = tinsert;
local GetMountInfoByID        = C_MountJournal.GetMountInfoByID;
local GetSpellCastName        = DebindPrivate.GetSpellCastName;
local GetSpellNameAndIconID   = DebindPrivate.GetSpellNameAndIconID;
local GetBindingInfoForAction = DebindPrivate.GetBindingInfoForAction;
local NameAndIconForAction    = DebindPrivate.NameAndIconForAction;

local SUMMON_MOUNT_MACROTEXT = SLASH_SCRIPT1 .. " C_MountJournal.SummonByID(%d)";

--- **`autoUnshift`가 이 경로에 안 닿아서 그 줄이 CVar의 일을 대신한다** (2026-09-21, 소유자가
--- 게임에서). 주문 150544를 행동단축바에 놓고 거기서 쓰면 변신 중에도 해제하고 타는데,
--- `C_MountJournal.SummonByID`로 부르면 `autoUnshift`가 켜져 있어도 해제를 안 한다.
---
--- 드루이드가 아니면 줄 자체가 없다. 다른 직업의 변신은 탈것을 막지 않는다.
local CANCEL_FORM_LINE = select(2, UnitClass("player")) == "DRUID"
    and (SLASH_CANCELFORM1 .. " [form:1/2/5/6,nocombat]\n") or nil;

--- 이 누름이 변신을 해제하는가. 켬과 끔은 그대로 답하고, 셋째 값(게임 설정 그대로)에서는 CVar가
--- 답한다.
function DebindPrivate.UnshiftsWith(value)
    if (value ~= nil) then
        return value;
    end
    return GetCVarBool("autoUnshift") and true or false;
end

function DebindPrivate.UnshiftsForAction(action)
    return DebindPrivate.UnshiftsWith(DebindPrivate.CastAutomaticOf(action, "autoUnshift"));
end

--- The spellbook's `actionID` of a pet command -> the slash command key an action stores for it.
--- DebindUI's spell list files a pet command under that key (`GetPetActionCommandByActionID`).
---
--- **The id is the spellbook's, not a pet bar slot's.** The bar has ten slots, and a command that
--- did not fit on it (Stay and Defensive on a warlock's succubus) vanished from the list; the book
--- holds them all, and its `actionID` is the one handle it gives. The value is the same for every
--- class and pet (measured on a warlock and a hunter), and it is not a slot number: attack in slot 1
--- is `...02`, assist in slot 8 is `...03`.
---
--- It is `(family << 24) | number`, `0x07` for a command and `0x06` for a stance, and **the numbers
--- have gaps** (3 is missing among the commands, 1 and 2 among the stances), so only the ones
--- measured are written. Two reasons an id is not here, not to be mixed up: its value was not
--- measured (`PET_AGGRESSIVE`, `PET_DISMISS`), or its command is dead (`PET_DEFENSIVE`, below).
--- The autocast three (`PET_AUTOCASTON/OFF/TOGGLE`) take a spell name as an argument, so they are
--- no one pet command.
---
--- An id not in the table is not offered: an action bound to something unknown presses and does
--- nothing, the failure hardest to notice.
local PET_ACTION_SLASH_BY_ID = {
    [117440512] = "PET_STAY",     -- 0x07000000
    [117440513] = "PET_FOLLOW",   -- 0x07000001
    [117440514] = "PET_ATTACK",   -- 0x07000002
    [117440516] = "PET_MOVE_TO",  -- 0x07000004
    [100663296] = "PET_PASSIVE",  -- 0x06000000
    -- The assist stance is `PET_ASSIST`, not `PET_DEFENSIVEASSIST`: the retail button calls
    -- `C_PetInfo.PetAssistMode()`, which `PET_ASSIST` calls (`Blizzard_ChatFrameBase/Mainline/
    -- SlashCommandsOverrides.lua:1-5`). Only `PetAssistMode` moved to `C_PetInfo`, and the
    -- deprecation shim relinks the old global for it alone (`Deprecated_PetInfo.lua`).
    [100663299] = "PET_ASSIST",   -- 0x06000003

    -- The defensive stance (`0x06000004` = 100663300) is left out although its value is known.
    -- The game's bug and not ours: `/petdefensive` is still registered and its slash string is
    -- alive, but the `PetDefensiveMode()` it calls has done nothing for at least five years
    -- (measured, typed by hand in chat too). `GetPetActionMacroText`'s guard reads only that the
    -- slash string exists, so it would let the row in: listed, and pressing it does nothing.
    -- If Blizzard fixes it, restoring `[100663300] = "PET_DEFENSIVE", -- 0x06000004` is all there
    -- is to do. It does not revive itself because nothing can ask whether it works; typing it once
    -- in the game is the only test.
};

--- Spellbook `actionID` -> the slash command key an action stores, nil for one not known.
function DebindPrivate.GetPetActionCommandByActionID(actionID)
    return actionID and PET_ACTION_SLASH_BY_ID[actionID] or nil;
end

--- The pet commands that **really use** a target. Attack is the one found (`SlashCommands.lua:659`,
--- `PetAttack(target)`); the other handlers read the condition's answer and drop the target.
--- `GetBindingInfoForAction` reads this and clears `binding.unit` for the rest, since a target set
--- on a command that ignores it reads as a setting that does something.
---
--- **`PET_MOVE_TO` takes none.** It aims at the ground, which no unit fills. Its handler does pass
--- `PetMoveTo(target)` (`SlashCommands.lua:676`), and taking that as the reason to list it makes a
--- target that can be picked and does nothing.
local PET_ACTION_TAKES_UNIT = {
    PET_ATTACK = true,
};

function DebindPrivate.PetActionTakesUnit(command)
    return command ~= nil and PET_ACTION_TAKES_UNIT[command] == true;
end

--- 펫 명령 하나를 매크로 본문으로. 슬래시 명령이 없으면 nil - **부르는 쪽이 그걸로 거른다.**
--- 카탈로그도 이 함수로 걸러서, 목록에 오르는 것은 실행되는 것만 남는다.
---
--- 슬래시 문자열은 전역에서 읽는다. `SLASH_CAST1`을 쓰는 것과 같은 이유 - 로케일마다 다르다.
---
--- 대상은 `[@유닛]` 조건절로 나간다. **이 형태는 게임에서 확인했다** - 손으로 만든
--- `/petattack [@focus]` 매크로가 정상 동작한다. (한때 이 형태를 의심해 본문 형태로 바꾼 적이
--- 있는데, 진짜 원인은 `SetBindingAttributes`의 캐시였다. `refactor-candidates.md` 참고.)
---
--- 조건절의 `@유닛`은 그대로 안 나간다. `SetBindingAttributes`가 이걸 MACROTEXT와 같은 길에
--- 태우므로, `@custom1`·`@unitframe` 같은 우리 유닛은 `ParseMacroText`가 실행 시점에 진짜 토큰으로
--- 바꾼다. 여기서 할 일은 문자열을 만드는 것까지다.
function DebindPrivate.GetPetActionMacroText(command, unit)
    local slash = command and _G["SLASH_" .. command .. "1"];
    if (not slash) then
        return nil;
    end
    if (unit and unit ~= "" and DebindPrivate.PetActionTakesUnit(command)) then
        return format("%s [@%s]", slash, unit);
    end
    return slash;
end

function DebindPrivate.GetMountMacroText(value, unshift)
    if (value == 268435455) then
        value = 0;
    end
    local body = SUMMON_MOUNT_MACROTEXT:format(value);
    if (unshift and CANCEL_FORM_LINE) then
        return CANCEL_FORM_LINE .. body;
    end
    return body;
end

--- The frame an on/off/toggle action clicks, by the name it answers to in a macro body.
---
--- **The string is out there in users' profiles.** `MacroTextEntryOf` makes bodies with it, and `Legacy.lua`
--- repairs the pre-rename spelling of it inside bodies people typed by hand, so a body naming a
--- switch this way is a reference the same as a condition is. Written once because the readers
--- below have to be looking for exactly what the writer put down (`Switches.lua` gives the frame
--- this name).
local SWITCH_CLICK_TARGET = "DebindSwitch";

--- Whether the conditions this action carries can come along into a macro body.
---
--- `known` is about the action itself rather than about the world, and a body has nowhere to put
--- it. **It is dropped by `GetBindingInfoForAction` the moment the type stops being a spell**, and
--- dropped there is invisible: the row keeps drawing the condition out of storage while the key
--- fires without it. It is only offered on a type that casts a spell, and nothing takes it off a
--- type that does not (`making-known-a-spell-name.md`).
---
--- **No other condition is touched by a conversion, `"@"` included** (2026-10-23, owner): it is the
--- unit the press passes on, whether the body uses it (`[@@]`) or names another unit is the body's
--- business, and moving a condition changes the action's band and scrambles the order of its key
--- group.
local function ConditionsSurviveMacroText(action)
    local binding = GetBindingInfoForAction(action);

    -- **The binding's copy, because it is the normalized one.** A `known` that reaches nothing is
    -- already nil here (`false`, or any type but `SPELL`), and refusing over one of those would
    -- turn away a conversion that changes nothing.
    if (binding.conditions.known) then
        return false;
    end

    -- **Twins do not keep an action from converting** (2026-09-16, owner). A twin stands whether or
    -- not the action takes a unit, and takes one (`deciding-what-a-press-runs.md` §4). Whether the body
    -- reads that unit is the action's business (`implementing-focus-and-self-cast.md` §4).
    return true;
end

--- Whether the menu stands [Convert to macro text] on this action.
---
--- **What enables it and what carries it out must not part company.** `MacroTextEntryOf` does
--- nothing at all when it cannot build a body, and a menu item that does nothing when pressed says
--- why nowhere. A `MACRO` naming one that is not there is that case, and so is one holding no name.
---
--- **`WORLDMARKER` is offered although the body does half of what the key did** (2026-09-23,
--- owner). The action places or takes back, because the binding leaves `*action-` unwritten and the
--- client's default is `toggle` (`SECURE_ACTIONS.worldmarker`). `/wm` only places
--- (`SlashCommands.lua`), taking back is `/cwm`, no conditional tells the two apart, and
--- `PlaceRaidMarker` / `ClearRaidMarker` both carry `HasRestrictions` so `/run` cannot reach them
--- either. What is lost is written in the body the window opens on.
---
--- **`COMMAND` and `GIVEBACK` are not offered** (`handing-the-rest-of-a-key-to-the-game.md` 2-7).
--- They hand the key to the game or run a binding command, and a macro body does neither.
function DebindPrivate.CanConvertToMacroText(action)
    if (not ConditionsSurviveMacroText(action)) then
        return false;
    end

    if (action.type == Constants.MACRO) then
        return type(action.value) == "string" and GetMacroInfo(action.value) ~= nil;
    end

    -- An on/off/toggle action that has not been told which switch yet is the same case: the body
    -- is `/click DebindSwitch <name>-<mode>`, and there is no name to put in it (§6-C).
    if (Constants.SETSWITCH_MODES[action.type]) then
        return type(action.value) == "string";
    end

    return action.type == Constants.SPELL
        or action.type == Constants.ITEM
        or action.type == Constants.USESLOT
        or action.type == Constants.MOUNT
        or action.type == Constants.PETACTION
        or action.type == Constants.SETCUSTOM
        or action.type == Constants.WORLDMARKER;
end

--- The entry a conversion makes of `action` (`ReplaceActions`' contract), or nil where no body can
--- be built. Nothing is written: the action is read and left as it is.
---
--- **A basic body made from the action as it is, and the reader edits the rest** (2026-10-23, owner).
--- It does not try to keep what the key did before, and it never touches the conditions.
local function Convert(action)
    local macrotext;

    -- **The name is what the row called it a moment ago.** A macro text action has nowhere to work a
    -- name out from, so this is its label from now on. The third return is `"?"` for a name that did
    -- not resolve, which is nothing to store.
    local _, _, name = NameAndIconForAction(action);
    if (name == "?") then
        name = nil;
    end

    --- **The target in the body is the unit the reader picked, and only that.** A hover condition with
    --- no target chosen aims at the hovered unit, which is derived and not stored
    --- (`GetBindingInfoForAction`); it is not written into the body (2026-10-23, owner).
    --- The `"@"` condition is left as stored whatever unit the body names here
    --- (`ConditionsSurviveMacroText`): which unit the press resolves to and which the body names may
    --- differ, and that is the reader's to settle in the body.
    local unit = action.unit;
    if (type(unit) ~= "string" or unit == "" or not DebindPrivate.ActionTakesUnit(action)) then
        unit = nil;
    end

    -- **No unit picked writes no target at all** (2026-09-23, owner). This used to write `@@` so the
    -- twins kept reaching the body, but `@@` falls back to `"target"` when the press carries no unit
    -- (`COMPOSE_MACROTEXT_SNIPPET`), which nails a key that followed the client's own targeting to
    -- the current target. Losing the cast keys and Hover Cast on a body the reader now owns is the
    -- smaller change.

    if (action.type == Constants.SPELL or action.type == Constants.ITEM) then
        local slashCommand, spellOrItemName;
        if (action.type == Constants.SPELL) then
            slashCommand = SLASH_CAST1;
            -- A stored name casts as the id it resolves to, or as itself where it resolves to
            -- nothing, the way the button is stamped (`CollectBindingFacts`).
            local stored = action.value;
            if (type(stored) == "string") then
                stored = DebindPrivate.ResolveBaseSpell(stored, action.resolvedSpellID) or stored;
            end
            local pinnedSpell = DebindPrivate.PinnedSpellOf(action);
            if (pinnedSpell ~= nil) then
                -- The pinned rank, the way the button spells it.
                spellOrItemName = DebindPrivate.PinnedCastName(pinnedSpell);
            elseif (type(stored) == "string") then
                spellOrItemName = stored;
            else
                spellOrItemName = GetSpellCastName(C_SpellBook.FindBaseSpellByID(stored) or stored);
            end
        else
            slashCommand = SLASH_USE1;
            -- A stored name goes in as it is, the way the button is stamped (`DescribeBinding`).
            if (type(action.value) == "string") then
                spellOrItemName = action.value;
            else
                spellOrItemName = format("item:%d", action.value);
            end
        end

        if (spellOrItemName) then
            if (unit) then
                macrotext = format("%s [@%s] %s", slashCommand, unit, spellOrItemName);
            else
                macrotext = format("%s %s", slashCommand, spellOrItemName);
            end
        end
    elseif (action.type == Constants.USESLOT) then
        -- **The slot number is the whole body.** `SecureCmdItemParse` reads one bare number as an
        -- inventory slot, which is the same reading the binding's `*item-` gets
        -- (`ButtonAttributes.lua`).
        if (unit) then
            macrotext = format("%s [@%s] %d", SLASH_USE1, unit, action.value);
        else
            macrotext = format("%s %d", SLASH_USE1, action.value);
        end
    elseif (action.type == Constants.MACRO) then
        -- Asked only when the value is a name. Anything else is the shape `GetMissingMacroName`
        -- reports, and `GetMacroInfo(nil)` raises. Leaving it unanswered is the whole handling
        -- needed: the tail below already treats a nil body as "nothing to convert", which is also
        -- the answer for a name whose macro has since been deleted.
        if (type(action.value) == "string") then
            macrotext = select(3, GetMacroInfo(action.value));
        end
    elseif (action.type == Constants.MOUNT) then
        local mountName, spellID = GetMountInfoByID(action.value);
        if (spellID and GetSpellNameAndIconID(spellID)) then
            macrotext = SLASH_CAST1 .. " " .. mountName;
        else
            -- **No `/cancelform` line**: that would carry the action's `autoUnshift` into the body
            -- (2026-10-23, owner). The action keeps the setting, and the body stays basic. What it
            -- costs is known and accepted: `SummonByID` does not leave a form on its own, so a druid
            -- who presses a converted journal-less mount in a form does not mount until the reader
            -- writes the line into the body.
            macrotext = DebindPrivate.GetMountMacroText(action.value);
        end
    elseif (action.type == Constants.PETACTION) then
        -- The same function the binding writes its body with.
        macrotext = DebindPrivate.GetPetActionMacroText(action.value, unit);
    elseif (action.type == Constants.SETCUSTOM) then
        macrotext = format("/click DebindCustom%d unitframe", action.value);
    elseif (action.type == Constants.WORLDMARKER) then
        macrotext = format("/wm %d", action.value);
    elseif (Constants.SETSWITCH_MODES[action.type]) then
        -- **The body needs a name and a mode, and the action already holds both** -- the name in
        -- `value`, the mode decided by the type.
        macrotext = format("/click %s %s-%s", SWITCH_CLICK_TARGET, action.value,
            Constants.SETSWITCH_MODES[action.type]);
    end

    if (macrotext) then
        -- **Always the question mark** (`QUESTION_MARK_ICON`). What the action was drawn with was
        -- worked out at each draw -- the trinket worn today, the spell a talent overrides it with.
        -- No `unit`: a custom macro takes none, and the entry's write clears the one the action had.
        return {
            type = Constants.MACROTEXT,
            value = macrotext,
            props = { name = name, icon = Constants.QUESTION_MARK_ICON },
        };
    end
end

--- The entry converting `action` makes (`ReplaceActions`' contract), or nil where no body can be
--- built. Reads the action and writes nothing: the write is the caller's, through `ReplaceActions`,
--- which keeps the key, the conditions and the options and numbers the key group again.
function DebindPrivate.MacroTextEntryOf(action)
    return Convert(action);
end

--- What `EachPiece` cuts a macro body into. The two that are neither a group nor plain text are apart
--- because `ParseMacroText` normalizes the whitespace in them.
local PIECE_TEXT = 1;
--- The inside of one `[...]` in a condition position, without its brackets.
local PIECE_GROUP = 2;
--- What a clause runs once its groups end, up to the `;` or the end of the line.
local PIECE_BODY = 3;
--- The whitespace ahead of a group.
local PIECE_GAP = 4;

--- Hands `fn` the pieces of a macro body in order, each with its kind. Put together again, with the
--- brackets back around each `PIECE_GROUP`, they are `str`.
---
--- **The one place that decides which brackets are conditions.** `ParseMacroText` reads through it and
--- `RenameSwitchInMacroText` writes through it, so a rename reaches exactly the names a press reads: a
--- `[...]` further into a clause (`/say done [$burst] ok`) is text to both.
local function EachPiece(str, fn)
    local lines = { strsplit("\n", str) };
    for lineNum = 1, #lines do
        local line = lines[lineNum];
        if (lineNum > 1) then
            fn("\n", PIECE_TEXT);
        end

        -- `[` is kept out of the command's name, and the whitespace after it is optional, so that
        -- `/cast[@tank]` is read too.
        local slashcmd, idx = strmatch(line, "^(%s*/[^%s%[]+%s*)()");
        if (slashcmd) then
            fn(slashcmd, PIECE_TEXT);
        else
            idx = 1;
        end

        while (idx) do
            local gap, group, afterGroup = strmatch(line, "^(%s*)%[([^%]]*)%]()", idx);
            if (not group) then
                fn(strsub(line, idx), PIECE_TEXT);
                break;
            end
            fn(gap, PIECE_GAP);
            fn(group, PIECE_GROUP);
            idx = afterGroup;

            -- A group right after a group goes on with the same clause's conditions (an OR).
            if (not strmatch(line, "^%s*%[", idx)) then
                local body, afterBody = strmatch(line, "^([^%;]*)()", idx);
                fn(body, PIECE_BODY);
                if (strsub(line, afterBody, afterBody) ~= ";") then
                    break;
                end
                fn(";", PIECE_TEXT);
                idx = afterBody + 1;
            end
        end
    end
end

--- The inside of each `[...]` of `str` that stands in a condition position, in order.
function DebindPrivate.ConditionGroupsOf(str)
    local groups = {};
    EachPiece(str, function(piece, kind)
        if (kind == PIECE_GROUP) then
            groups[#groups + 1] = piece;
        end
    end);
    return groups;
end

do
    local UNIT_SUFFIXES = {
        target = true,
        targettarget = true,
        targettargettarget = true,
        targettargettargettarget = true,
        pet = true,
        pettarget = true,
        pettargettarget = true,
        pettargettargettarget = true,
    };

    local _parsedMacrotextCache = {};
    local _fragments;
    local _args;

    local function appendStr(s)
        if (#_fragments % 2 == 0) then
            tinsert(_fragments, s);
        else
            _fragments[#_fragments] = _fragments[#_fragments] .. s;
        end
    end

    local function lastChar()
        if (#_fragments % 2 == 1) then
            return strsub(_fragments[#_fragments], -1);
        end
    end

    local function appendArg(name, type, sourceString, reverse)
        if (#_fragments % 2 == 0) then
            tinsert(_fragments, "");
        end
        tinsert(_fragments, sourceString or name);
        local t = { name = name, type = type, sourceString = sourceString, reverse = reverse };
        _args[#_fragments / 2] = t;
        return t;
    end

    local function parseOptions(unitsOnly, ...)
        local n = select("#", ...);
        for i = 1, n do
            if (i > 1 and lastChar() ~= ",") then
                appendStr(",");
            end

            local str = select(i, ...);
            str = strtrim(str);
            local token;
            local char = strsub(str, 1, 1);

            if (strsub(str, 1, 1) == "@") then
                token = strsub(str, 2);
                if (token == "@") then
                    appendStr("@");
                    appendArg(token, Constants.MACROTEXT_ARG_PRESS_UNIT);
                elseif (strsub(token, 1, 1) == "@" and UNIT_SUFFIXES[strsub(token, 2)]) then
                    appendStr("@");
                    appendArg("@", Constants.MACROTEXT_ARG_PRESS_UNIT);
                    appendStr(strsub(token, 2));
                elseif (SPECIAL_UNITS[token]) then
                    appendStr("@");
                    appendArg(token, Constants.MACROTEXT_ARG_UNIT);
                else
                    local success;
                    for unit in pairs(SPECIAL_UNITS) do
                        if (strsub(token, 1, unit:len()) == unit) then
                            local s = strsub(token, unit:len() + 1);
                            if (UNIT_SUFFIXES[s]) then
                                appendStr("@");
                                appendArg(unit, Constants.MACROTEXT_ARG_UNIT);
                                appendStr(s);
                                success = true;
                                break;
                            end
                        end
                    end
                    if (not success) then
                        appendStr(str);
                    end
                end
            elseif (not unitsOnly) then
                token = str;

                local arg, reverse;
                if (strsub(token, 1, 2) == "no") then
                    reverse = true;
                    token = strsub(token, 3);
                    char = strsub(token, 1, 1);
                end

                if (char == "$") then
                    if (strmatch(strsub(token, 2), "^([a-zA-Z0-9_]+)$")) then
                        arg = appendArg(token, Constants.MACROTEXT_ARG_SWITCH, str, reverse);
                    end
                end

                if (not arg) then
                    appendStr(str);
                end
            else
                appendStr(str);
            end
        end
    end

    function DebindPrivate.ParseMacroText(str, unitsOnly)
        local cached = _parsedMacrotextCache[str];

        if (cached == nil) then
            _fragments = {};
            _args = {};

            EachPiece(str, function(piece, kind)
                if (kind == PIECE_GROUP) then
                    appendStr("[");
                    parseOptions(unitsOnly, strsplit("[,]", piece));
                    appendStr("]");
                elseif (kind == PIECE_BODY) then
                    appendStr(strtrim(piece));
                elseif (kind ~= PIECE_GAP) then
                    appendStr(piece);
                end
            end);

            -- Odd slots are text, even slots are argument slots. What sits in an even slot is
            -- **the source token itself** (`tank` for `@tank`, `no$state1`), and the restricted
            -- side overwrites those slots in its own copy before concatenating. Nothing touches
            -- the table cached here, so `table.concat` on it is the macro body as this parser
            -- read it, which is what a caller wanting the normalized text builds for itself.
            if (#_fragments > 1) then
                cached = { _fragments, _args };
            else
                cached = false;
            end

            _parsedMacrotextCache[str] = cached;
        end

        if (cached) then
            return cached[1], cached[2];
        else
            return str;
        end
    end

    function DebindPrivate.ClearMacroTextCache(excludes)
        for k in pairs(_parsedMacrotextCache) do
            if (not excludes or excludes[k] == nil) then
                _parsedMacrotextCache[k] = nil;
            end
        end
    end
end


do
    --- The switch one condition token names, and its `no` prefix.
    local function switchToken(token)
        local trimmed = strtrim(token);
        local prefix = "";
        if (strsub(trimmed, 1, 2) == "no") then
            prefix = "no";
            trimmed = strsub(trimmed, 3);
        end
        return trimmed, prefix;
    end

    --- The inside of one condition group, with every token naming `from` renamed to `to`.
    ---
    --- **In a group that already names `to`, a token asking the same value goes** instead of standing
    --- there twice, **and one asking the opposite value stays under the old name.** The group can never
    --- be true with both, and taking the token out would make it true more often than what the reader
    --- wrote. Nothing defines the old name once the rename or the merge is done, so the action is marked
    --- (`BINDING_ISSUE_UNDEFINED_SWITCH`) and the reader finds it.
    ---
    --- `[` parts tokens as `,` does, because `ParseMacroText` splits a group on both: `[[$burst]` reads
    --- `$burst`.
    local function renameInGroup(body, from, to)
        if (not strfind(body, from, 1, true)) then
            return body;
        end

        -- `separators[i]` is what stands ahead of `tokens[i]`.
        local tokens, separators = {}, { "" };
        local idx = 1;
        while (idx) do
            local token, separator, nextIndex = strmatch(body, "^([^%[,]*)([%[,]?)()", idx);
            tokens[#tokens + 1] = token;
            if (separator == "") then
                break;
            end
            separators[#tokens + 1] = separator;
            idx = nextIndex;
        end

        -- The prefixes `to` stands with in this group.
        local held = {};
        for i = 1, #tokens do
            local name, prefix = switchToken(tokens[i]);
            if (name == to) then
                held[prefix] = true;
            end
        end

        local out = {};
        for i = 1, #tokens do
            local token = tokens[i];
            local name, prefix = switchToken(token);
            if (name == from and next(held) == nil) then
                -- The spacing around the token is the user's and is kept. Only the name moves.
                token = (strmatch(token, "^%s*") or "") .. prefix .. to .. (strmatch(token, "%s*$") or "");
            end
            if (name ~= from or not held[prefix]) then
                out[#out + 1] = (#out > 0 and separators[i] or "") .. token;
            end
        end
        return table.concat(out);
    end

    --- Every `/click DebindSwitch <button>` in a body, button by button. `fn` is handed the raw
    --- button token and whatever it answers, if anything, is answered from here.
    ---
    --- **The button is one whitespace-run token**, because `/click` reads it that way: a third
    --- argument after it is the down/up flag and has nothing to do with which switch is worked.
    local function eachClickButton(str, fn)
        for button in str:gmatch(SWITCH_CLICK_TARGET .. "%s+(%S+)") do
            local answer = fn(button);
            if (answer) then
                return answer;
            end
        end
    end

    --- The switch one such button works, or nil where it works none.
    ---
    --- **`Switches.lua`'s `_onclick` is the grammar and this has to read it the same way.** The
    --- mode is split off at the first `-`, a bare number is shorthand for `$state<n>`, and a token
    --- that does not end up starting with `$` is one that handler quietly does nothing with.
    local function switchForClickButton(button)
        local name = strsplit("-", button, 2);
        local num = tonumber(name);
        if (num) then
            name = "$state" .. num;
        end
        if (strsub(name, 1, 1) ~= "$") then
            return nil;
        end
        return name;
    end

    --- The switch each `/click DebindSwitch …` line in this body works. `fn` is called with each
    --- name in the order they appear and the first answer it gives is handed back.
    ---
    --- **This is a fifth place a body names a switch, and we are the ones who put it there.**
    --- [Convert to macro text] opens an on/off/toggle action out into one of these lines
    --- (`MacroTextEntryOf`), so a reference that used to sit in `action.value` where every walk
    --- could see it moves inside a string where none of them could.
    function DebindPrivate.ForEachClickedSwitch(str, fn)
        if (type(str) ~= "string" or not strfind(str, SWITCH_CLICK_TARGET, 1, true)) then
            return nil;
        end
        return eachClickButton(str, function(button)
            local name = switchForClickButton(button);
            if (name) then
                return fn(name);
            end
        end);
    end

    --- The same body with every `/click DebindSwitch <from>` pointed at `to`.
    ---
    --- The mode is left exactly as it was: it is not part of the name, and a button written with a
    --- trailing `-` or with no mode at all means the same thing after the rename as before it.
    local function renameClickedSwitch(str, from, to)
        return (str:gsub("(" .. SWITCH_CLICK_TARGET .. "%s+)(%S+)", function(head, button)
            local token, mode = strsplit("-", button, 2);
            if (switchForClickButton(token) ~= from) then
                return nil;
            end
            if (mode) then
                return head .. to .. "-" .. mode;
            end
            return head .. to;
        end));
    end

    --- The same macro text with every `[$from]`, `[no$from]` and `/click DebindSwitch <from>`
    --- renamed to `to`. A group that names both already is `renameInGroup`'s to settle, and what comes
    --- back may still name `from`.
    ---
    --- **Whole tokens, never substrings.** A plain `gsub` on the name would also rewrite `$burstx`
    --- and `[@$burst]`, and what is being edited here is text the user typed by hand. Anything
    --- this touches that was not exactly this switch is a macro they have to find and fix without
    --- being told it changed.
    ---
    --- **In a group `EachPiece` answers, and after the frame name, and nowhere else.** The first
    --- because a `[$burst]` anywhere else is text. The second is a position too: what follows
    --- `DebindSwitch` is read as a switch by the handler on the other end, so a name there is as much
    --- a reference as one in a condition.
    ---
    --- Renaming a switch has to rewrite five kinds of reference and this is the one that cannot be
    --- done by moving a key: a condition, an on/off/toggle target and another switch's expression
    --- each hold the name whole, while a macro body holds it inside a sentence
    --- (`redesigning-custom-states.md` section 3).
    function DebindPrivate.RenameSwitchInMacroText(str, from, to)
        if (not str) then
            return str;
        end
        if (strfind(str, from, 1, true)) then
            local out = {};
            EachPiece(str, function(piece, kind)
                if (kind == PIECE_GROUP) then
                    piece = "[" .. renameInGroup(piece, from, to) .. "]";
                end
                out[#out + 1] = piece;
            end);
            str = table.concat(out);
        end
        -- **Asked separately, because the number shorthand carries no `$` to find.**
        -- `/click DebindSwitch 1` names `$state1` without those seven characters appearing in the
        -- body at all, so the guard above would answer no for a body that has to be rewritten.
        if (strfind(str, SWITCH_CLICK_TARGET, 1, true)) then
            str = renameClickedSwitch(str, from, to);
        end
        return str;
    end
end
