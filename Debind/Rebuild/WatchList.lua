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

--- The words a mask column's cell is read from. A boolean column's are `StateAlternatives`'.
local MASK_WORDS = {
    groups = { "group" }, forms = { "form" }, bonusbars = { "bonusbar" },
    -- The pet battle cell is pushed by `SetPetBattle`, whose wake judges on the spot.
    bartakeover = REPLACED_BAR_WORDS,
};

--- Stands around an alias's name where `ComposedAsWritten` puts one, so that what follows the
--- name (`target` in `@tanktarget`) is told from it.
local ALIAS_MARK = "\1";

--- A computed switch's expression as its composed text stands (`COMPOSE_MACROTEXT_SNIPPET`), but
--- for the two things only the restricted side has: an alias's token, in whose place its name
--- stands between two `ALIAS_MARK`, and a switch's value, in whose place its term stays.
---
--- **Which unit is an alias is `ParseMacroText`'s answer and no reading of ours**: the composed
--- text gets a token exactly where the parser left an argument. Everything else reaches the client
--- as written, `@@` too (`EmitMacroTextArg`).
local function ComposedAsWritten(expr)
    local fragments, args = DebindPrivate.ParseMacroText(expr);
    if (not args) then
        return expr;
    end
    local parts = {};
    for i, fragment in ipairs(fragments) do
        local arg = i % 2 == 0 and args[i / 2];
        if (arg and arg.type == Constants.MACROTEXT_ARG_UNIT) then
            parts[i] = ALIAS_MARK .. arg.name .. ALIAS_MARK;
        else
            parts[i] = fragment;
        end
    end
    return table.concat(parts);
end

local function Sorted(set)
    local list = {};
    for key in pairs(set) do
        list[#list + 1] = key;
    end
    sort(list);
    return list;
end

--- **What the watcher asks on every frame for a rebuild's judgment columns** (`BeatPull.lua`). A
--- function of `columns` (`Judgment.Build`'s, by key) and `switches` (the rebuild's, by name) alone.
---
---   `texts`    macro conditionals, each pulling a pass when its answer moves
---   `grouped`  units whose place in the party and the raid is asked
---   `units`    an alias or the pointed frame each, `{ unit = , suffix = , classify = , grouped = ,
---              words = }`. Its token is read where it is asked, and the token moving pulls. On
---              the unit the token names: `classify` asks the classifying parse, `grouped` its
---              place in the party and the raid, and `words` each word as `[@unit,word]`
---
--- **Each column is asked what the beat asks of it, the way the beat asks** (`BuildJudgeSnippet`).
--- A question put another way than the beat's has an answer that can stand still while the beat's
--- moves, and nothing pulls then.
---
---   a `unit` column       the beat's own classifying parse (`ClassifyPieces`), which leaves
---                         `exists` out where the press does (`UnitAsksExists`). An alias or the
---                         pointed frame with no token is absent with no parse, on both sides
---   a `unitgroup` column  the two calls the beat makes. `[@unit,party]` is not that question: it
---                         answers false of the player where the call answers true
---   a computed switch     each word of its expression as the composed text holds it
---                         (`ComposedAsWritten`): on the unit its group names, an alias by its
---                         token and an empty one as the stand-in the text gets. `exists` and
---                         its kin too: here the expression asks them, whatever a column would
---   every other column    its words (`StateAlternatives`, `MASK_WORDS`)
---
--- **A word is left out only where something else already brings its pass in.** A word in
--- `ANNOUNCED` has an event on the manager. A switch set by hand, an alias's token and a pet battle
--- are judged by a wake of ours where they move (`JudgmentWakesOf`). Everything else is asked, a
--- word nobody here has heard of included: asking costs a parse, and leaving out a word that has
--- no event leaves its key on the old owner for up to a period.
---
--- **`combat` is asked although `PLAYER_REGEN_*` is on the manager**: `[combat]` holds on while a
--- pet alone is still fighting, and ends there with no event.
---
--- The composed text of a computed switch cannot itself be asked out here: it holds what the
--- restricted side put in for each switch.
function Rebuild.WatchList(columns, switches)
    local texts, grouped, units = {}, {}, {};

    local function slotOf(alias, suffix)
        local slot = units[alias .. suffix];
        if (not slot) then
            slot = { unit = alias, suffix = suffix, classify = false, grouped = false, words = {} };
            units[alias .. suffix] = slot;
        end
        return slot;
    end

    local seen = {};
    local addExpression;

    --- One token of a condition group. `unit` is the one the group names as `ComposedAsWritten`
    --- left it, nil where it names none.
    local function addToken(token, unit)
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
        if (not unit) then
            texts["[" .. token .. "]"] = true;
            return;
        end
        local alias, suffix = unit:match("^" .. ALIAS_MARK .. "(.-)" .. ALIAS_MARK .. "(.*)$");
        if (alias) then
            slotOf(alias, suffix).words[token] = true;
        else
            texts["[@" .. unit .. "," .. token .. "]"] = true;
        end
    end

    function addExpression(name, expr)
        if (seen[name]) then
            return;
        end
        seen[name] = true;
        for _, group in ipairs(DebindPrivate.ConditionGroupsOf(ComposedAsWritten(expr))) do
            -- `[` parts tokens as `,` does, the way `ParseMacroText` splits a group.
            local tokens = { strsplit("[,]", group) };
            local unit;
            for i, token in ipairs(tokens) do
                token = strtrim(token);
                tokens[i] = token;
                if (token:sub(1, 1) == "@") then
                    unit = token:sub(2);
                elseif (token:sub(1, 7) == "target=") then
                    unit = token:sub(8);
                end
            end
            for _, token in ipairs(tokens) do
                if (token ~= "" and token:sub(1, 1) ~= "@" and token:sub(1, 7) ~= "target=") then
                    addToken(token, unit);
                end
            end
        end
    end

    for _, column in pairs(columns) do
        local kind, arg = column.kind, column.arg;
        if (kind == "unit") then
            if (SPECIAL_UNITS[arg]) then
                slotOf(arg, "").classify = true;
            else
                texts[DebindPrivate.BeatPull.ClassifyText(arg)] = true;
            end
        elseif (kind == "unitgroup") then
            if (SPECIAL_UNITS[arg]) then
                slotOf(arg, "").grouped = true;
            else
                grouped[arg] = true;
            end
        elseif (kind == "role" or kind == "frameType") then
            -- The frame's type and role go with the frame, so its token moving is all there is to ask.
            slotOf("unitframe", "");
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

    -- Sorted, so the same profile asks in the same order on every rebuild.
    local watch = { texts = Sorted(texts), grouped = Sorted(grouped), units = {} };
    for i, key in ipairs(Sorted(units)) do
        local slot = units[key];
        slot.words = Sorted(slot.words);
        watch.units[i] = slot;
    end
    return watch;
end
