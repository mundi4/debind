local _, Bench = ...
local Kit = Bench.Kit

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local PanelID = Kit.PanelID
local WaitUntil = Kit.WaitUntil
local AddTeardown = Kit.AddTeardown
local PeriodKit = Kit.PeriodKit

local DebindPrivate
Kit.OnDebind(function(private)
    DebindPrivate = private
end)

-- **Whether Debind takes the bench as it loads is not a case.** The kit reaches Debind through that
-- bridge, so with the bridge broken there is no kit to run one: what says so is the kit's line at
-- login, "Debind did not hand the bench its private table".

-----------------------------------------------------------
-- The bench's window and job runner
-----------------------------------------------------------

--- Opens the bench window for the length of the test, unless the tester already had it open.
local function OpenBenchWindow()
    if not Bench.IsWindowShown() then
        Bench.ToggleWindow()
        AddTeardown(function()
            if Bench.IsWindowShown() then
                Bench.ToggleWindow()
            end
        end)
    end
end

-- **In the kit because the ticker is the client's**; the harness's tickers never fire. A section
-- with `every` is drawn again on its own ticker while the window is open. One added while the window
-- is open has no `OnShow` coming to start its ticker, and one removed has no `OnHide` coming to stop
-- it, so both are the section's own; the window closing stops the rest.
RegisterTest("Bench: an every section ticks while the window is open, and stops once removed or closed", {
    description = "An every section added to the open window is drawn at once and again on its ticker, and stops when removed; the period section stops when the window closes",
    timeout = 15,
    run = function()
        local KEY = "kitTickingSection"
        local record = Bench.Records("stateDriverPeriod")

        -- Opened by this test, so its tickers are the ones this test starts.
        if Bench.IsWindowShown() then
            Bench.ToggleWindow()
            AddTeardown(function()
                if not Bench.IsWindowShown() then
                    Bench.ToggleWindow()
                end
            end)
        end
        -- The record outlives the session, so a time left in it would read as this opening's.
        record.at = nil
        OpenBenchWindow()
        local opened = record.at
        if not opened then
            return Fail("opening the window did not draw the period section")
        end

        local draws = 0
        -- Drawing a section saves under its key, and the bench refuses a key nobody declared.
        Bench.Saves(KEY)
        Bench.AddSection({ key = KEY, title = "kit", every = 0.2, text = function()
            draws = draws + 1
            return "kit"
        end })
        local removed = false
        AddTeardown(function()
            if not removed then
                Bench.RemoveSection(KEY)
            end
            Bench.Unsave(KEY)
        end)

        if draws ~= 1 then
            return Fail(format("adding the section drew it %d times, not once", draws))
        end
        if not WaitUntil(function() return draws >= 3 end, 2) then
            return Fail(format("drawn %d times in two seconds on a 0.2s ticker", draws))
        end

        Bench.RemoveSection(KEY)
        removed = true
        local after = draws
        -- Five ticks' worth.
        local watchedUntil = GetTime() + 1
        WaitUntil(function() return GetTime() >= watchedUntil end, 2)
        if draws ~= after then
            return Fail(format("drawn %d more times after it was removed", draws - after))
        end

        if not WaitUntil(function() return record.at > opened end, 3) then
            return Fail("the period section was not drawn again while the window stood open")
        end

        Bench.ToggleWindow()
        local closed = record.at
        -- Long enough for `time()` to move twice; the section would have been drawn four times.
        WaitUntil(function() return time() >= closed + 2 end, 3)
        if record.at ~= closed then
            return Fail("the period section was drawn again after the window closed")
        end

        return Pass(format("drawn %d times while it stood, and the period section stopped with the window", after))
    end,
})

-- **In the kit because only the client has frames and a clock that moves on its own.**
-- `benchjobs_spec` drives the runner with a clock it sets; this burns real time in each step and
-- reads the frame each step ran in off `GetTime`, which holds still within a frame.
RegisterTest("Bench: a job runs over frames inside the budget", {
    description = "A job of 1 ms steps runs over several frames, and no step starts in a frame that has spent its budget",
    timeout = 10,
    run = function()
        local budget = Bench.JOB_BUDGET_MS
        local STEP_MS = 1
        local STEPS = 4 * budget

        -- **What is held is that no step starts once the frame's budget is spent**, not how long a
        -- frame took: a GC step or a context switch inside one busy loop makes that step long
        -- without the runner having done anything wrong. The steps' own time is less than what
        -- the runner counts from the start of its frame, so a correct runner never trips this.
        local spent, frames = {}, {}
        local steps, finished, late = 0, false, nil
        Bench.StartJob({
            step = function()
                local frame = GetTime()
                if not spent[frame] then
                    spent[frame] = 0
                    frames[#frames + 1] = frame
                end
                if spent[frame] >= budget and not late then
                    late = spent[frame]
                end
                local start = debugprofilestop()
                while debugprofilestop() - start < STEP_MS do
                end
                spent[frame] = spent[frame] + debugprofilestop() - start
                steps = steps + 1
                return steps == STEPS
            end,
            finish = function()
                finished = true
            end,
        })

        if not WaitUntil(function() return finished end, 5) then
            return Fail(format("the job never finished: %d of %d steps", steps, STEPS))
        end
        if #frames < 2 then
            return Fail(format("%d steps of %d ms all ran in one frame", STEPS, STEP_MS))
        end
        if late then
            return Fail(format("a step started after the frame had spent %.2f ms of a %d ms budget", late, budget))
        end

        return Pass(format("%d steps over %d frames", STEPS, #frames))
    end,
})

-----------------------------------------------------------
-- The state driver period
-----------------------------------------------------------

-- **In the kit because the slider is the client's.** Setting the slider up commits the value it is
-- given (`SettingsTab.lua`), so a slider shown the bench's period would write it into the reader's
-- options. Headless, `benchperiod_spec` holds that the period reaches the manager and the stored
-- option stays; only the client's slider can say what opening the settings tab does.
RegisterTest("Bench: opening the settings tab under a period override writes nothing", {
    description = "With the bench overriding the period, opening the settings tab leaves the stored period as it was",
    run = function()
        local Period = DebindPrivate.StateDriverPeriod

        local stored = DebindPrivate.Options.stateDriverPeriod
        local settings = Bench.Settings("stateDriverPeriod")
        local override = settings.override
        AddTeardown(function()
            settings.override = override
            if DebindPrivate.Options.stateDriverPeriod ~= stored then
                DebindPrivate.Options.stateDriverPeriod = stored
            end
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.OPTIONS)
        end)
        -- **The real `Chosen` for this case.** A run swaps in `PeriodKit`'s, which never asks the
        -- bench, and a slider set up from that would be shown the kit's period, not the override.
        local isolatedChosen = Period.Chosen
        if PeriodKit.real then
            Period.Chosen = PeriodKit.real
            AddTeardown(function()
                Period.Chosen = isolatedChosen
            end)
        end
        -- One the slider is not already showing, so setting it up would move it.
        settings.override = Period.Stored() == 0.05 and 0.1 or 0.05
        local chosen = Period.Chosen()
        if chosen ~= settings.override then
            return Fail(format("Debind does not go by the override: Chosen answers %s", tostring(chosen)))
        end

        local frameWasShown = DebindFrame:IsShown()
        AddTeardown(function()
            DebindFrame:SelectPanel(PanelID("OverviewPanel"))
            if not frameWasShown and DebindFrame:IsShown() then
                DebindFrame:CloseWindow()
            end
        end)
        if not DebindFrame:IsShown() then
            DebindFrame:Show()
        end
        -- Through another tab: selecting the tab already up returns early, and the slider is set
        -- up only as the settings panel shows.
        DebindFrame:SelectPanel(PanelID("OverviewPanel"))
        DebindFrame:SelectPanel(PanelID("SettingsPanel"))
        if not DebindFrame.SettingsPanel:IsShown() then
            return Fail("the settings tab did not open")
        end

        if DebindPrivate.Options.stateDriverPeriod ~= stored then
            return Fail(format("the stored period went from %s to %s",
                tostring(stored), tostring(DebindPrivate.Options.stateDriverPeriod)))
        end
        return Pass(format("stored %s, overridden with %s", tostring(stored), tostring(settings.override)))
    end,
})
