local _, Bench = ...;

--- **A job spreads its work over frames, and the frame's time is shared.** Each frame runs steps
--- of the first job that may run until `JOB_BUDGET_MS` is spent, then hands the frame back.
--- A measurement that ran to the end in one go froze the game for as long as it took. The budget
--- is the frame's and not each job's, so queueing more jobs never makes a frame longer.
---
--- `job.step(job)` does one slice and returns true when the job is finished; `job.finish(job)`
--- runs once after that. A job keeps its own state on its table. `job.pausesInCombat` holds that
--- job, and only that one, while the player is in combat, for a job whose numbers combat would
--- spoil.
---
--- A quarter of a frame at 60 fps: small enough that a running job does not show on screen.
Bench.JOB_BUDGET_MS = 4;

local queue = {};
local scheduled = false;

--- **While every job left is paused, no frame is asked for.** Asking each frame only to find them
--- still paused would put a timer and a call into every frame of a fight, inside the frames the
--- bench is there to measure; the end of combat asks again instead.
local combatEnd = CreateFrame("Frame");

--- A step or a finish that raises goes to the error handler and its job is dropped, so one broken
--- job never stalls the ones queued behind it.
local function Call(fn, job)
    local ok, result = pcall(fn, job);
    if (not ok) then
        geterrorhandler()(result);
        return false;
    end
    return true, result;
end

local function Runnable()
    local inCombat = InCombatLockdown();
    for i = 1, #queue do
        if (not (inCombat and queue[i].pausesInCombat)) then
            return i;
        end
    end
end

local Tick;

local function Continue()
    if (Runnable()) then
        if (not scheduled) then
            scheduled = true;
            C_Timer.After(0, Tick);
        end
    elseif (queue[1]) then
        combatEnd:RegisterEvent("PLAYER_REGEN_ENABLED");
    end
end

combatEnd:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED");
    Continue();
end);

--- A job started from inside a step or a finish asks for a frame of its own while this one runs,
--- so a frame can come with nothing left to do.
Tick = function()
    scheduled = false;
    local started = debugprofilestop();
    local index = Runnable();
    -- At least one step a frame, however long a step takes: a step longer than the budget still
    -- moves forward rather than waiting for a frame that never has room for it.
    while (index) do
        local job = queue[index];
        local ok, finished = Call(job.step, job);
        if (not ok or finished) then
            tremove(queue, index);
            if (ok and job.finish) then
                Call(job.finish, job);
            end
        end
        if (debugprofilestop() - started >= Bench.JOB_BUDGET_MS) then
            break;
        end
        index = Runnable();
    end
    Continue();
end

function Bench.StartJob(job)
    queue[#queue + 1] = job;
    Continue();
    return job;
end
