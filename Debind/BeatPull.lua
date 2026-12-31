local _, DebindPrivate = ...;
local Constants = DebindPrivate.Constants;

local PlainOrNil = DebindPrivate.PlainOrNil;

--[[
    **Pulls the state driver manager's pass into the frame a state moved in**, with the manager's
    period left as Blizzard set it. The tail-key beat rides that pass (`BuildJudgeSnippet`), and
    most of what it measures moves with no event on the manager: a unit dying, a mouseover going
    away, the unit of a frame under a still cursor.

    **The pull is an event raised inside our own call.** The manager listens for `EVENT` while a
    rebuild has a beat, `C_Spell.RequestLoadSpellData` raises it before it returns, and the
    manager's `OnEvent` puts its timer to 0, so its `OnUpdate` of the same frame runs the pass.
    Measured 2026-12-31 on 12.2.0.71601 and 1.60.2.71567: the event came inside the call on every
    one of 5241 and 4788 calls, also for a spell already loaded, and in a fight every pass pulled
    this way wrote its protected frames with nothing refused.

    **The manager's `OnEvent` is never called directly.** The same measurement: that taints the
    `timer` local of `SecureStateDriver.lua`, and from then until a reload every driver write of
    every addon is refused in a fight.

    **The watcher asks only what no event on the manager announces** (`Rebuild.WatchList`). It
    does not have to be exact: a pull too many costs one pass, and a move it misses is judged by
    the manager's own pass up to a period later, as it was before this file.
]]

local BeatPull = {};
DebindPrivate.BeatPull = BeatPull;

BeatPull.EVENT = "SPELL_DATA_LOAD_RESULT";

--- Auto Attack, which every character on both clients has loaded.
local PULL_SPELL = 6603;

local RequestLoadSpellData = C_Spell.RequestLoadSpellData;
local SecureCmdOptionParse = SecureCmdOptionParse;

--- **Does the watcher run where a rebuild has a beat?** Asked here and nowhere else: the plan, the
--- event on the manager, the watcher's `OnUpdate` and the form of the hover bodies
--- (`SETUP_ONENTER_SNIPPET`) all follow `plan.watch`, which is built only where this holds. With it
--- off, the manager's own pass and its events are all that judge.
function BeatPull.Enabled()
    return DebindPrivate.GetOption("updateKeysEveryFrame");
end

function BeatPull.Pull()
    RequestLoadSpellData(PULL_SPELL);
    if (Constants.DEBUG) then
        local listener = DebindPrivate.OnBeatPulled;
        if (listener) then
            listener();
        end
    end
end

--- A template of `ClassifyPieces` with `token` put in for the unit.
local function Filled(template, token)
    local parts = { template[1] };
    for k = 2, #template, 2 do
        parts[#parts + 1] = "@" .. token .. template[k].text .. template[k + 1];
    end
    return table.concat(parts);
end

--- **The parse that tells a unit's presence, reaction and life apart is the beat's own**
--- (`ClassifyPieces` in `JudgeLoop.lua`), with no cells merged. It leaves `exists` out where the
--- press does (`UnitAsksExists`): the player's stays false for a whole vehicle ride, and a text
--- that asked it would answer alike there whatever became of the player.
---
--- For a unit whose token is fixed.
function BeatPull.ClassifyText(unit)
    return Filled(DebindPrivate.ClassifyPieces(unit), unit);
end

--- **What the composed text of a computed switch holds for an alias with no unit**
--- (`COMPOSE_MACROTEXT_SNIPPET`), a raid slot no raid has. A word asked on it can still move: only
--- some words read their unit.
local EMPTY_UNIT = "raid41";

--- What a slot's `classify` and `words` ask while it stands on `token`, nil for none, kept on the
--- slot by token. With no token nothing is classified: the unit is absent without a parse, as on
--- the beat.
local function SlotTexts(slot, token)
    local list = slot.texts[token or false];
    if (not list) then
        list = {};
        if (token and slot.classify) then
            list[1] = Filled(DebindPrivate.ClassifyPieces(slot.unit), token);
        end
        local name = (token or EMPTY_UNIT) .. slot.suffix;
        for _, word in ipairs(slot.words) do
            list[#list + 1] = "[@" .. name .. "," .. word .. "]";
        end
        slot.texts[token or false] = list;
    end
    return list;
end

--- A unit's place in the party and the raid as one number, by the two calls the beat's group cell
--- makes (`unitGroupCell` in `JudgeLoop.lua`). A unit that is not there answers both false, which
--- is the cell the beat writes for it.
---
--- **A secret answer counts as false.** It says the watcher cannot tell, not that the unit left:
--- the restricted side may be reading a value this side is refused. So a pull comes once where
--- the secrecy starts and once where it ends, and none between: what moves under it is left to
--- the manager's own pass, a period later at most.
local function GroupOf(unit)
    return (PlainOrNil(UnitPlayerOrPetInRaid(unit)) and 2 or 0) + (PlainOrNil(UnitPlayerOrPetInParty(unit)) and 1 or 0);
end

--- The registered frame the cursor is on, as its own `OnEnter` and `OnLeave` said
--- (`FrameRegistry.lua`, `ReassembleBody`). The restricted side keeps its own (`States.unitframe`)
--- and reports nothing of it.
local pointed;
--- Whether an enter or a leave was heard since the last tick. **Each one is a move of its own,
--- whatever the frame and its unit**: while the watcher runs the hover bodies judge nothing
--- (`SETUP_ONENTER_SNIPPET`), so the pass has to come for every one of them. The frame it left
--- `pointed` on says too little: the restricted side may have emptied its slot with no leave
--- (`setup_onleave`), and the cursor then comes back to the frame this side never let go of.
local crossed = false;

function BeatPull.OnFrameEnter(frame)
    pointed = frame;
    crossed = true;
end

function BeatPull.OnFrameLeave(frame)
    if (pointed == frame) then
        pointed = nil;
    end
    crossed = true;
end

function BeatPull.Pointed()
    return pointed;
end

--- The unit the pointed frame's press would be for, the frame's own or the one it takes from its
--- parent, as `GetEffectiveAttribute("unit")` answers the restricted side (`setup_onenter`). A unit
--- under a modifier or a button (`alt-unit`) is not followed.
---
--- **Read here and not through `SecureButton_GetModifiedAttribute`**: 12.1 answers a secret for
--- some frames' attributes, and that function's own test on one raises for a caller like us.
local function ReadUnit(frame)
    -- A few frames up is as far as anything hands a unit down; the count only ends a loop of parents.
    for _ = 1, 4 do
        if (not frame) then
            return nil;
        end
        local unit = PlainOrNil(frame:GetAttribute("unit"));
        if (unit) then
            return unit;
        end
        if (not (PlainOrNil(frame:GetAttribute("useparent-unit")) or PlainOrNil(frame:GetAttribute("useparent*")))) then
            return nil;
        end
        frame = frame:GetParent();
    end
    return nil;
end

--- **Under `pcall`**, for the reason `SetPropagateOne` gives (`FrameRegistry.lua`): on 12.1 a frame
--- we registered can come to raise on a call from us. Unguarded, that would be an error on every
--- rendered frame the cursor stays there, and a rebuild cut short in `Apply`. A frame that cannot
--- be read has no unit to ask about.
---
--- **A unit that is not there is no unit**, as the beat and the press read the frame
--- (`READ_UNITFRAME_SNIPPET`): they drop the frame's type and role with it, so a frame that keeps
--- its token while its unit goes (`targettarget`) moves their cells with the token standing.
--- Only a plain false is that: a secret answer says this side cannot tell, and the token stays
--- so that what can still be asked of the unit is.
local function PointedUnit()
    if (not pointed) then
        return nil;
    end
    local ok, unit = pcall(ReadUnit, pointed);
    if (not ok or not unit or PlainOrNil(UnitExists(unit)) == false) then
        return nil;
    end
    return unit;
end

--- What `Rebuild.WatchList` listed, and each one's answer on the last tick.
local texts, answers, textCount = {}, {}, 0;
local grouped, groupedAnswers, groupedCount = {}, {}, 0;
--- The units whose token moves, each `Rebuild.WatchList`'s entry with `token`, the answers on the
--- last tick (`answers`, `group`) and `texts` (`SlotTexts`).
local slots, slotCount = {}, 0;

--- Asks everything listed. True where an answer differs from the last tick's.
local function Ask()
    local moved = false;
    for i = 1, textCount do
        local answer = SecureCmdOptionParse(texts[i]);
        if (answer ~= answers[i]) then
            answers[i] = answer;
            moved = true;
        end
    end
    for i = 1, groupedCount do
        local answer = GroupOf(grouped[i]);
        if (answer ~= groupedAnswers[i]) then
            groupedAnswers[i] = answer;
            moved = true;
        end
    end
    for i = 1, slotCount do
        local slot = slots[i];
        local token;
        if (slot.unit ~= "unitframe") then
            token = DebindPrivate.Units[slot.unit];
        else
            token = PointedUnit();
            moved = moved or crossed;
        end
        if (token ~= slot.token) then
            slot.token = token;
            wipe(slot.answers);
            moved = true;
        end
        local asked, slotAnswers = SlotTexts(slot, token), slot.answers;
        for k = 1, #asked do
            local answer = SecureCmdOptionParse(asked[k]);
            if (answer ~= slotAnswers[k]) then
                slotAnswers[k] = answer;
                moved = true;
            end
        end
        if (slot.grouped) then
            local group = token and GroupOf(token) or nil;
            if (group ~= slot.group) then
                slot.group = group;
                moved = true;
            end
        end
    end
    crossed = false;
    return moved;
end
BeatPull.Ask = Ask;

local function OnUpdate()
    if (Ask()) then
        BeatPull.Pull();
    end
end

local watcher = CreateFrame("Frame");
local running = false;

--- Takes a rebuild's `plan.watch`, nil for a rebuild the watcher does not run for.
---
--- **Called after the beat's driver is registered** (`ApplyBindingPlan`). A frame that gets its
--- `OnUpdate` after the manager was shown runs ahead of the manager within a frame, and one that
--- had it before runs after (measured 2026-12-31, 138 of 138 and 0 of 142 pulled passes in the
--- frame of the pull). Registering a driver shows the manager, so the `OnUpdate` goes on here and
--- not when this file loads; behind the manager every pull would be answered a frame late.
function BeatPull.Apply(watch)
    wipe(texts);
    wipe(answers);
    wipe(slots);
    wipe(grouped);
    wipe(groupedAnswers);
    textCount, groupedCount, slotCount = 0, 0, 0;
    if (watch) then
        textCount, groupedCount, slotCount = #watch.texts, #watch.grouped, #watch.units;
        for i = 1, textCount do
            texts[i] = watch.texts[i];
        end
        for i = 1, groupedCount do
            grouped[i] = watch.grouped[i];
        end
        for i = 1, slotCount do
            local unit = watch.units[i];
            slots[i] = {
                unit = unit.unit, suffix = unit.suffix, classify = unit.classify, grouped = unit.grouped,
                words = unit.words,
                answers = {}, texts = {},
            };
        end
        -- The rebuild's own pass has just judged this world, so its answers are the ones to start
        -- from: left unasked, the first tick would differ on every one and pull for nothing.
        Ask();
    end

    local run = watch ~= nil;
    if (run ~= running) then
        running = run;
        watcher:SetScript("OnUpdate", run and OnUpdate or nil);
    end
end

function BeatPull.Running()
    return running;
end

--- How much a tick asks: the texts, and the units asked beside them.
function BeatPull.Counts()
    return textCount, slotCount + groupedCount;
end
