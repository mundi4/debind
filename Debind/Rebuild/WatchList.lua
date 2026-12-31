local _, DebindPrivate = ...;
local Constants = DebindPrivate.Constants;

local SPECIAL_UNITS = Constants.SPECIAL_UNITS;
local SWITCH_MODES  = Constants.SWITCH_MODES;

local ipairs, pairs, sort = ipairs, pairs, sort;
local strsplit, strtrim   = strsplit, strtrim;

local Rebuild            = DebindPrivate.Rebuild;
local StateAlternatives  = Rebuild.StateAlternatives;
local REPLACED_BAR_WORDS = Rebuild.REPLACED_BAR_WORDS;

--- **The macro words an event already on the manager announces**: Blizzard registers these when
--- `SecureStateDriver.lua` loads, and every action bar addon on the default period rests on them.
--- The modifiers, the bar page, the bonus bar, the form, stealth, the group, and a pet coming and
--- going (`UNIT_PET`). The target and the focus changing are there too, which is why a unit is
--- asked how it is and never who it is.
local ANNOUNCED = {
    mod = true, modifier = true, bar = true, actionbar = true, bonusbar = true, form = true,
    stance = true, stealth = true, group = true, pet = true,
};

--- **Left to the zone events and the manager's own pass** (owner, 2026-12-31): a parse of these
--- costs 5 and 24 where every other word costs about 0.2, more on every frame than the frames it
--- would gain. Inside a pass they are measured behind their gates (`MeasureGates`).
local TOO_DEAR = { flyable = true, advflyable = true };

--- The words the parse that classifies a unit answers for (`BeatPull.ClassifyText`). Every other
--- word that reads a unit (`party`, `raid`, `unithasvehicleui`) is asked as its group asks it.
local CLASSIFIED = { exists = true, help = true, harm = true, dead = true };

--- The words a mask column's cell is read from. A boolean column's are `StateAlternatives`'.
local MASK_WORDS = {
    groups = { "group" }, forms = { "form" }, bonusbars = { "bonusbar" },
    -- The pet battle cell is pushed by `SetPetBattle`, whose wake judges on the spot.
    bartakeover = REPLACED_BAR_WORDS,
};

--- An alias or `unitframe` at the head of `unit`, and what follows it (`tanktarget`), or nil for a
--- unit whose token is fixed.
local function AliasOf(unit)
    for alias in pairs(SPECIAL_UNITS) do
        if (unit:sub(1, #alias) == alias) then
            local suffix = unit:sub(#alias + 1);
            if (suffix:gsub("target", ""):gsub("pet", "") == "") then
                return alias, suffix;
            end
        end
    end
    return nil;
end

--- **What the watcher asks on every frame for a rebuild's judgment columns** (`BeatPull.lua`):
--- `texts`, each a macro conditional whose answer moving pulls a pass, and `units`, each
--- `{ unit = , suffix = , classify = , words = }` for an alias or the pointed frame, whose token is
--- read where it is asked: the token moving pulls, and so does the unit it names being classified
--- another way (`classify`) or answering one of `words` another way.
--- A function of `columns` (`Judgment.Build`'s, by key) and `switches` (the rebuild's, by name)
--- alone.
---
--- **A word is asked unless something else already brings its pass in.** A word in `ANNOUNCED` has
--- an event on the manager. A switch set by hand, an alias's token and a pet battle are judged by a
--- wake of ours where they move (`JudgmentWakesOf`). Everything else is asked, a word nobody here
--- has heard of included: asking costs a parse, and leaving out a word that has no event leaves its
--- key on the old owner for up to a period.
---
--- **`combat` is asked although `PLAYER_REGEN_*` is on the manager**: `[combat]` holds on while a
--- pet alone is still fighting, and ends there with no event.
---
--- **A unit's presence, reaction and life are one parse that classifies it**
--- (`BeatPull.ClassifyText`), whichever of those cells the profile tells apart. A unit dying,
--- turning hostile or going away has no event; for `mouseover` there is one only where a unit
--- appears. **Any other word is asked as its group asks it**, on the unit the group names: which
--- words read the unit is the client's to know, and a text that kept the unit is right either way.
---
--- **A computed switch is the words of its expression**, through the computed switches it reads.
--- The composed text itself cannot be asked out here: it holds what the restricted side put in for
--- each switch and alias.
function Rebuild.WatchList(columns, switches)
    local texts, units, frame = {}, {}, false;

    local function slotOf(alias, suffix)
        local slot = units[alias .. suffix];
        if (not slot) then
            slot = { unit = alias, suffix = suffix, classify = false, words = {} };
            units[alias .. suffix] = slot;
        end
        return slot;
    end

    --- Asks `unit` the token `word`, or with none how the unit is classified. `literal` is a unit
    --- the client reads as written, an alias's name included.
    local function addUnit(unit, literal, word)
        if (unit:sub(1, 1) == "@") then
            -- The press's own unit (`@@`), which a text worked out on the beat has none of.
            return;
        end
        local alias, suffix;
        if (not literal) then
            alias, suffix = AliasOf(unit);
        end
        if (alias) then
            local slot = slotOf(alias, suffix);
            if (word) then
                slot.words[word] = true;
            else
                slot.classify = true;
            end
        elseif (word) then
            texts["[@" .. unit .. "," .. word .. "]"] = true;
        else
            texts[DebindPrivate.BeatPull.ClassifyText(unit)] = true;
        end
    end

    local seen = {};
    local addExpression;

    --- One token of a condition group. `unit` is the one the group names, nil where it names none
    --- and the client asks the target.
    local function addToken(token, unit, literal)
        if (token:sub(1, 2) == "no") then
            token = token:sub(3);
        end
        if (token:sub(1, 1) == "$") then
            local info = switches[token];
            if (info and info.mode == SWITCH_MODES.EXPR) then
                addExpression(token, info.expr);
            end
            return;
        end
        local word = token:match("^%a+");
        if (not word or ANNOUNCED[word] or TOO_DEAR[word]) then
            return;
        end
        if (CLASSIFIED[word]) then
            addUnit(unit or "target", unit == nil or literal);
        elseif (unit) then
            addUnit(unit, literal, token);
        else
            texts["[" .. token .. "]"] = true;
        end
    end

    function addExpression(name, expr)
        if (seen[name]) then
            return;
        end
        seen[name] = true;
        for _, group in ipairs(DebindPrivate.ConditionGroupsOf(expr)) do
            -- `[` parts tokens as `,` does, the way `ParseMacroText` splits a group.
            local tokens = { strsplit("[,]", group) };
            -- Only `@` names an alias (`ParseMacroText`); after `target=` the client gets the name
            -- as it is written.
            local unit, literal;
            for i, token in ipairs(tokens) do
                token = strtrim(token);
                tokens[i] = token;
                if (token:sub(1, 1) == "@") then
                    unit, literal = token:sub(2), false;
                elseif (token:sub(1, 7) == "target=") then
                    unit, literal = token:sub(8), true;
                end
            end
            for _, token in ipairs(tokens) do
                if (token ~= "" and token:sub(1, 1) ~= "@" and token:sub(1, 7) ~= "target=") then
                    addToken(token, unit, literal);
                end
            end
        end
    end

    for _, column in pairs(columns) do
        local kind, arg = column.kind, column.arg;
        if (kind == "unit") then
            addUnit(arg);
        elseif (kind == "unitgroup") then
            -- The beat reads these two by a call (`UnitPlayerOrPetInParty`, `...InRaid`), and the
            -- macro words answer as the calls do.
            addUnit(arg, false, "party");
            addUnit(arg, false, "raid");
        elseif (kind == "role" or kind == "frameType") then
            frame = true;
        elseif (kind == "switch") then
            local info = switches[arg];
            if (info and info.mode == SWITCH_MODES.EXPR) then
                addExpression(arg, info.expr);
            end
        elseif (kind == "known") then
            -- The conditional as the press parses it (`[known:<id or name>]`).
            texts[arg] = true;
        elseif (MASK_WORDS[kind]) then
            for _, word in ipairs(MASK_WORDS[kind]) do
                addToken(word);
            end
        else
            for _, alternative in ipairs(StateAlternatives(kind, true)) do
                for _, token in ipairs(alternative) do
                    addToken(token);
                end
            end
        end
    end
    if (frame) then
        -- The frame's type and role go with the frame, so its token moving is all there is to ask.
        slotOf("unitframe", "");
    end

    -- Sorted, so the same profile asks in the same order on every rebuild.
    local watch = { texts = {}, units = {} };
    for text in pairs(texts) do
        watch.texts[#watch.texts + 1] = text;
    end
    sort(watch.texts);
    local keys = {};
    for key in pairs(units) do
        keys[#keys + 1] = key;
    end
    sort(keys);
    for i, key in ipairs(keys) do
        local slot = units[key];
        local words = {};
        for word in pairs(slot.words) do
            words[#words + 1] = word;
        end
        sort(words);
        slot.words = words;
        watch.units[i] = slot;
    end
    return watch;
end
