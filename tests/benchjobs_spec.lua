-- The bench's job runner (`building-the-dev-tool-base.md` step 3): a job spread over frames inside
-- a per-frame time budget.
--
-- A frame is one `drainTimers`: the runner asks for the next frame with `C_Timer.After(0, ...)`,
-- which the harness queues and runs only when drained. The clock is the spec's, and each step moves
-- it by what that step is meant to cost.

return function(_, _, ctx)
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local LoadBench = dofile(ctx.root .. "/benchaddon.lua");

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    --- Runs `fn(bench, run)` against a fresh bench and the spec's clock, then puts back what a test
    --- may change even when `fn` raises. `run.frame` is the frame now running, and
    --- `run.Frame()` runs the next one.
    local function WithRunner(fn)
        local bench = LoadBench(ctx);
        local realClock = _G.debugprofilestop;
        local run = { now = 0, frame = 0 };
        _G.debugprofilestop = function()
            return run.now;
        end
        function run.Frame()
            run.frame = run.frame + 1;
            return frames.drainTimers();
        end
        --- A job of `count` steps costing `cost` each. `job.frames[n]` is how many steps ran in
        --- frame `n`.
        function run.Job(count, cost, extra)
            local job = extra or {};
            job.done, job.frames = 0, {};
            job.step = function(self)
                run.now = run.now + cost;
                self.done = self.done + 1;
                self.frames[run.frame] = (self.frames[run.frame] or 0) + 1;
                return self.done == count;
            end
            return job;
        end

        local ok, err = pcall(fn, bench, run);

        _G.debugprofilestop = realClock;
        shim.world.inCombat = false;
        frames.__clearTimers();
        if (not ok) then
            error(err, 0);
        end
    end

    local function Finished(job)
        return job.finishedIn ~= nil;
    end

    local function UntilFinished(run, job)
        while (not Finished(job) and run.frame < 100) do
            run.Frame();
        end
        check(Finished(job), "the job never finished");
    end

    test("a job longer than the budget is spread over frames, each one using the budget", function()
        WithRunner(function(bench, run)
            local budget = bench.JOB_BUDGET_MS;
            local job = run.Job(3 * budget + 1, 1, { finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(job);
            check(job.done == 0, "the job ran inside the call that started it");
            UntilFinished(run, job);
            check(job.finishedIn == 4, "finished in frame " .. tostring(job.finishedIn) .. ", not 4");
            for frame = 1, 3 do
                check(job.frames[frame] == budget,
                    "frame " .. frame .. " ran " .. tostring(job.frames[frame]) .. " steps, not " .. budget);
            end
        end);
    end);

    test("a step longer than the whole budget still runs, one a frame", function()
        WithRunner(function(bench, run)
            local job = run.Job(3, 3 * bench.JOB_BUDGET_MS, { finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(job);
            UntilFinished(run, job);
            check(job.finishedIn == 3, "finished in frame " .. tostring(job.finishedIn) .. ", not 3");
        end);
    end);

    -- **The budget is the frame's.** A job finishing mid-frame hands what is left to the next one,
    -- and no more than what is left.
    test("jobs queued together share one frame's budget", function()
        WithRunner(function(bench, run)
            local budget = bench.JOB_BUDGET_MS;
            local first = run.Job(budget + budget / 2, 1);
            local second = run.Job(2 * budget, 1, { finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(first);
            bench.StartJob(second);
            UntilFinished(run, second);
            for frame = 1, run.frame do
                local steps = (first.frames[frame] or 0) + (second.frames[frame] or 0);
                check(steps <= budget, "frame " .. frame .. " ran " .. steps .. " steps, over the budget of " .. budget);
            end
            check(second.frames[2] == budget / 2,
                "the second job ran " .. tostring(second.frames[2]) .. " steps in the frame the first one finished");
        end);
    end);

    test("finish runs once, after the last step", function()
        WithRunner(function(bench, run)
            local calls, stepsAtFinish = 0, nil;
            local job = run.Job(2 * bench.JOB_BUDGET_MS, 1, { finish = function(self)
                calls = calls + 1;
                stepsAtFinish = self.done;
            end });
            bench.StartJob(job);
            for _ = 1, 5 do
                run.Frame();
            end
            check(calls == 1, "finish ran " .. calls .. " times");
            check(stepsAtFinish == 2 * bench.JOB_BUDGET_MS, "finish ran after " .. tostring(stepsAtFinish) .. " steps");
        end);
    end);

    test("a job that raises goes to the error handler and the next job still runs", function()
        WithRunner(function(bench, run)
            local broken = { step = function()
                -- Time passes as it would in the game, so a runner that kept this job would fail
                -- the test rather than spin inside one frame of a clock that never moves.
                run.now = run.now + 1;
                error("BENCHJOBS-RAISES");
            end, finish = function(self) self.finishedIn = run.frame; end };
            local next = run.Job(2, 1, { finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(broken);
            bench.StartJob(next);
            local before = #shim.world.reportedErrors;
            UntilFinished(run, next);
            local handed = shim.world.reportedErrors[before + 1];
            check(handed and handed:find("BENCHJOBS-RAISES", 1, true), "the error never reached the error handler");
            check(#shim.world.reportedErrors == before + 1, "the broken job raised more than once: it was not dropped");
            check(not Finished(broken), "a job that raised was finished as though it had completed");
            -- Handed on as it should be; this test's own, not one the runner should fail on.
            table.remove(shim.world.reportedErrors, before + 1);
        end);
    end);

    -- **Waiting asks for no frames.** A job paused through a whole fight would otherwise put a timer
    -- and a call into every frame of it, inside the frames the bench is there to measure.
    test("a job that pauses in combat waits it out without asking for frames, and resumes after", function()
        WithRunner(function(bench, run)
            shim.world.inCombat = true;
            local paused = run.Job(2, 1, { pausesInCombat = true,
                finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(paused);
            run.Frame();
            check(paused.done == 0, "ran " .. paused.done .. " steps in combat");
            check(#frames.timers == 0, "a paused job asked for another frame");

            shim.world.inCombat = false;
            frames.fireEvent("PLAYER_REGEN_ENABLED");
            UntilFinished(run, paused);
            check(paused.finishedIn == 2, "finished in frame " .. tostring(paused.finishedIn) .. ", not the first after combat");
        end);
    end);

    -- **The flag is the job's own.** A job that does not pause is not held behind one that does.
    test("in combat, a job that does not pause runs past one that does", function()
        WithRunner(function(bench, run)
            shim.world.inCombat = true;
            local paused = run.Job(2, 1, { pausesInCombat = true });
            local through = run.Job(2, 1, { finish = function(self) self.finishedIn = run.frame; end });
            bench.StartJob(paused);
            bench.StartJob(through);
            run.Frame();
            check(through.finishedIn == 1, "a job that does not pause waited behind one that does");
            check(paused.done == 0, "the paused job ran " .. paused.done .. " steps in combat");
        end);
    end);

    -- A job started from inside a step or a finish asks for a frame of its own while one is already
    -- running; that request must still find a queue to work on, or nothing.
    test("a job started from a finish runs, and the frame after it finds nothing to trip on", function()
        WithRunner(function(bench, run)
            local second = run.Job(1, 1, { finish = function(self) self.finishedIn = run.frame; end });
            local first = run.Job(1, 1, { finish = function()
                bench.StartJob(second);
            end });
            bench.StartJob(first);
            run.Frame();
            check(second.finishedIn == 1, "the job started from a finish did not run in the time left");
            run.Frame();
        end);
    end);

    return T;
end
