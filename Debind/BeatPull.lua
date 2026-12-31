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
--- event on the manager and the watcher's `OnUpdate` all follow `plan.watch`, which is built only
--- where this holds. Under any other period the rebuild goes by that period alone.
function BeatPull.Enabled()
    return DebindPrivate.StateDriverPeriod.Chosen() == Constants.STATE_DRIVER_UPDATETIME_DEFAULT;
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

--- **The one parse that tells a unit's presence, reaction and life apart is the beat's own**
--- (`ClassifyPieces` in `JudgeLoop.lua`), with no cells merged: a text written here beside it once
--- asked the player `exists`, which stays false for a whole vehicle ride (`UnitAsksExists`), and
--- so never saw the player die there.
---
--- For a unit whose token is fixed.
function BeatPull.ClassifyText(unit)
    return DebindPrivate.ClassifyPieces(unit)[1];
end

--- For an alias or the pointed frame standing on `token`. With something after the alias
--- (`tanktarget`) the unit is no longer the one the token names, and is asked as a fixed one.
local function ClassifyTextAt(alias, suffix, token)
    if (suffix ~= "") then
        return BeatPull.ClassifyText(token .. suffix);
    end
    local template = DebindPrivate.ClassifyPieces(alias);
    local parts = { template[1] };
    for k = 2, #template, 2 do
        parts[#parts + 1] = "@" .. token .. template[k].text .. template[k + 1];
    end
    return table.concat(parts);
end

--- What a slot asks while it stands on the unit `name` (`Rebuild.WatchList`'s `classify` and
--- `words`), kept by `name` on the slot.
local function SlotTexts(slot, token)
    local name = token .. slot.suffix;
    local list = slot.texts[name];
    if (not list) then
        list = {};
        if (slot.classify) then
            list[1] = ClassifyTextAt(slot.unit, slot.suffix, token);
        end
        for _, word in ipairs(slot.words) do
            list[#list + 1] = "[@" .. name .. "," .. word .. "]";
        end
        slot.texts[name] = list;
    end
    return list;
end

--- The registered frame the cursor is on, as its own `OnEnter` and `OnLeave` said
--- (`FrameRegistry.lua`, `ReassembleBody`). The restricted side keeps its own (`States.unitframe`)
--- and reports nothing of it.
local pointed;

function BeatPull.OnFrameEnter(frame)
    pointed = frame;
end

function BeatPull.OnFrameLeave(frame)
    if (pointed == frame) then
        pointed = nil;
    end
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
local function PointedUnit()
    if (not pointed) then
        return nil;
    end
    local ok, unit = pcall(ReadUnit, pointed);
    return ok and unit or nil;
end

--- What `Rebuild.WatchList` listed, and each one's answer on the last tick.
local texts, answers, textCount = {}, {}, 0;
--- The units whose token moves, each `Rebuild.WatchList`'s entry with `token`, the answers on the
--- last tick and `texts` (`SlotTexts`).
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
    for i = 1, slotCount do
        local slot = slots[i];
        local token;
        if (slot.unit ~= "unitframe") then
            token = DebindPrivate.Units[slot.unit];
        else
            token = PointedUnit();
        end
        if (token ~= slot.token) then
            slot.token = token;
            wipe(slot.answers);
            moved = true;
        end
        if (token) then
            local asked, slotAnswers = SlotTexts(slot, token), slot.answers;
            for k = 1, #asked do
                local answer = SecureCmdOptionParse(asked[k]);
                if (answer ~= slotAnswers[k]) then
                    slotAnswers[k] = answer;
                    moved = true;
                end
            end
        end
    end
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
    textCount, slotCount = 0, 0;
    if (watch) then
        textCount, slotCount = #watch.texts, #watch.units;
        for i = 1, textCount do
            texts[i] = watch.texts[i];
        end
        for i = 1, slotCount do
            local unit = watch.units[i];
            slots[i] = {
                unit = unit.unit, suffix = unit.suffix, classify = unit.classify, words = unit.words,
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

--- How much a tick asks: the texts, and the units whose token moves.
function BeatPull.Counts()
    return textCount, slotCount;
end
