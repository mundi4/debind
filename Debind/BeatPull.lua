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

--- One parse that tells a unit's presence, reaction and life apart, for the unit put after each
--- `@`. The numbers mean nothing but "another answer".
local CLASSIFY = "[@,noexists] 1; [@,help,dead] 2; [@,help] 3; [@,harm,dead] 4; [@,harm] 5; [@,dead] 6; 7";

function BeatPull.ClassifyText(unit)
    return (CLASSIFY:gsub("@", function() return "@" .. unit; end));
end

--- `ClassifyText` by unit, for the units whose token moves. Emptied by every `Apply`.
local classifyTexts = setmetatable({}, { __index = function(texts, unit)
    local text = BeatPull.ClassifyText(unit);
    texts[unit] = text;
    return text;
end });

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
local function PointedUnit()
    local frame = pointed;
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

--- What `Rebuild.WatchList` listed, and each one's answer on the last tick.
local texts, answers, textCount = {}, {}, 0;
--- The units whose token moves, each `{ unit = , suffix = , token = , answer = }`.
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
        local answer;
        if (token) then
            answer = SecureCmdOptionParse(classifyTexts[token .. slot.suffix]);
        end
        if (token ~= slot.token or answer ~= slot.answer) then
            slot.token, slot.answer = token, answer;
            moved = true;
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
    wipe(classifyTexts);
    textCount, slotCount = 0, 0;
    if (watch) then
        textCount, slotCount = #watch.texts, #watch.units;
        for i = 1, textCount do
            texts[i] = watch.texts[i];
        end
        for i = 1, slotCount do
            slots[i] = { unit = watch.units[i].unit, suffix = watch.units[i].suffix };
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
