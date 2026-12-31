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

--- The words that ask about the group's unit, `target` where the group names none.
local UNIT_WORDS = { exists = true, help = true, harm = true, dead = true, party = true, raid = true };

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
--- `{ unit = , suffix = }` for an alias or the pointed frame, whose token is read where it is asked.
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
--- **A unit is one parse that classifies it** (`BeatPull.ClassifyText`), whichever of its cells the
--- profile tells apart. A unit dying, turning hostile or going away has no event; for `mouseover`
--- there is one only where a unit appears.
---
--- **A computed switch is the words of its expression**, through the computed switches it reads.
--- The composed text itself cannot be asked out here: it holds what the restricted side put in for
--- each switch and alias.
function Rebuild.WatchList(columns, switches)
    local texts, units, frame = {}, {}, false;

    --- `literal` is a unit the client reads as written, an alias's name included.
    local function addUnit(unit, literal)
        if (unit:sub(1, 1) == "@") then
            -- The press's own unit (`@@`), which a text worked out on the beat has none of.
            return;
        end
        local alias, suffix;
        if (not literal) then
            alias, suffix = AliasOf(unit);
        end
        if (alias) then
            units[alias .. suffix] = { unit = alias, suffix = suffix };
        else
            texts[DebindPrivate.BeatPull.ClassifyText(unit)] = true;
        end
    end

    local seen = {};
    local addExpression;

    --- One token of a condition group, asked about `unit`.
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
        if (UNIT_WORDS[word]) then
            addUnit(unit, literal);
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
            local unit, literal = "target", true;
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
        if (kind == "unit" or kind == "unitgroup") then
            addUnit(arg);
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
        units.unitframe = units.unitframe or { unit = "unitframe", suffix = "" };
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
        watch.units[i] = units[key];
    end
    return watch;
end
