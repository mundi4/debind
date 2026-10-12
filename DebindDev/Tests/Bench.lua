local _, Dev = ...

local RegisterTest = Dev.RegisterTest
local Pass = Dev.Pass
local Fail = Dev.Fail
local WaitUntil = Dev.WaitUntil
local AddTeardown = Dev.AddTeardown
local OVERVIEW_PANEL_ID = Dev.OVERVIEW_PANEL_ID
local SETTINGS_PANEL_ID = Dev.SETTINGS_PANEL_ID
local PeriodKit = Dev.PeriodKit
local ApplyBindings = Dev.ApplyBindings

local DebindPrivate
Dev.OnDebindLoaded(function(private)
    DebindPrivate = private
end)

-----------------------------------------------------------
-- The door to !!DebindBench
-----------------------------------------------------------

-- **In the kit because only the client orders addons.** `benchbridge_spec` loads both halves in the
-- order it chooses; whether the bench's global really stands before Debind's first file is a
-- question about the folder name and the TOC, and the client is what answers it.
RegisterTest("Bench: Debind takes the bench as it loads", {
    description = "!!DebindBench가 Debind보다 먼저 로드되어 Debind가 다리를 받는다",
    applies = function()
        return C_AddOns.IsAddOnLoaded("!!DebindBench")
    end,
    run = function()
        local NAME = "the bench door"

        local bench = _G.DebindBench
        if type(bench) ~= "table" then
            return Fail(NAME, "the bench is loaded but put no DebindBench global up")
        end
        if DebindPrivate.Bench ~= bench then
            return Fail(NAME, "Debind has no Bench: the global was not there when DebindBench.lua ran")
        end
        if bench.debind ~= DebindPrivate then
            return Fail(NAME, "the bench was not handed Debind's private table")
        end

        return Pass(NAME, "Debind found the bench at load and handed it its private table")
    end,
})

-----------------------------------------------------------
-- The bench's window and job runner
-----------------------------------------------------------

local function BenchLoaded()
    if not C_AddOns.IsAddOnLoaded("!!DebindBench") then
        return false, "!!DebindBench is not loaded"
    end
    return true
end

--- Opens the bench window for the length of the test, unless the tester already had it open.
local function OpenBenchWindow(bench)
    if not bench.IsWindowShown() then
        bench.ToggleWindow()
        AddTeardown(function()
            if bench.IsWindowShown() then
                bench.ToggleWindow()
            end
        end)
    end
    local holders = _G.DebindBenchFrame and _G.DebindBenchFrame.holders
    return holders and holders.rebuild
end

-- **In the kit because the drawing is the client's.** `benchwindow_spec` holds what the section
-- says for a record; whether the window draws it, and draws it again when a rebuild reports, takes
-- real frames.
RegisterTest("Bench: the window draws a rebuild as it is reported", {
    description = "/debbench 창이 열린 채로 리빌드를 돌리면 리빌드 구획이 그 리빌드를 그린다",
    applies = BenchLoaded,
    run = function()
        local NAME = "the rebuild section"
        local bench = _G.DebindBench

        local holder = OpenBenchWindow(bench)
        if not (holder and holder:IsVisible()) then
            return Fail(NAME, "the open window shows no rebuild section")
        end

        local before = bench.Records("rebuild").last
        SlashCmdList.DEBBENCH("rebuild")
        local record = bench.Records("rebuild")
        if record.last == before then
            return Fail(NAME, "/debbench rebuild recorded no rebuild")
        end

        local shown = holder.body.benchText:GetText() or ""
        local wanted = format("마지막: %.2f ms ", record.last.total)
        if shown:sub(1, #wanted) ~= wanted then
            return Fail(NAME, format("the section was not redrawn: it shows %q, the rebuild took %.2f ms",
                shown, record.last.total))
        end
        if holder.body:GetHeight() < 10 then
            return Fail(NAME, "the section was drawn with no height")
        end

        return Pass(NAME, shown:match("^[^\n]*"))
    end,
})

-- **In the kit because the box is a client widget.** `benchwindow_spec` holds that the text reads
-- back as the record; this holds that the button puts that text in the box, selected.
RegisterTest("Bench: the copy button hands out the section's record", {
    description = "리빌드 구획의 [복사]를 누르면 복사 상자에 그 기록이 Lua 표로 선택된 채 나온다",
    applies = BenchLoaded,
    run = function()
        local NAME = "the copy button"
        local bench = _G.DebindBench

        local holder = OpenBenchWindow(bench)
        if not holder then
            return Fail(NAME, "the open window shows no rebuild section")
        end
        local copy
        for _, child in ipairs({ holder:GetChildren() }) do
            if child:GetObjectType() == "Button" and child:GetText() == "복사" then
                copy = child
            end
        end
        if not copy then
            return Fail(NAME, "the rebuild section has no copy button")
        end

        copy:Click()
        local box = _G.DebindBenchCopyFrame
        if not (box and box:IsShown()) then
            return Fail(NAME, "the copy box did not open")
        end
        AddTeardown(function()
            box:Hide()
        end)

        local text = box.edit:GetText()
        if text ~= bench.Serialize(bench.Records("rebuild")) then
            return Fail(NAME, "the box does not hold the rebuild record: " .. text:sub(1, 120))
        end
        if not loadstring("return " .. text) then
            return Fail(NAME, "the box holds text that is not Lua")
        end
        if not box.edit:HasFocus() then
            return Fail(NAME, "the box opened without focus, so Ctrl+C copies nothing")
        end

        return Pass(NAME, format("%d characters, focused", #text))
    end,
})

-- **In the kit because the error text is a client widget.** A `draw` section never writes the
-- string an error is written to, so once it draws again, that string has to be cleared for it.
RegisterTest("Bench: a section that raised draws cleanly once it recovers", {
    description = "draw 구획이 오류를 내면 그 자리에 적고 오류 처리기에는 한 번만 넘기며, 다시 그려지면 오류 글이 남지 않는다",
    applies = BenchLoaded,
    run = function()
        local NAME = "a section's error"
        local bench = _G.DebindBench
        local KEY = "kitRaisingSection"
        local HEIGHT = 20

        -- Swapped for the test: the client's would put the test's own error on screen.
        local handed = {}
        local realHandler = _G.geterrorhandler
        _G.geterrorhandler = function()
            return function(err)
                handed[#handed + 1] = tostring(err)
            end
        end
        AddTeardown(function()
            _G.geterrorhandler = realHandler
        end)

        local raising = true
        bench.AddSection({ key = KEY, title = "kit", draw = function()
            if raising then
                error("BENCH-KIT-DRAW")
            end
            return HEIGHT
        end })
        AddTeardown(function()
            bench.RemoveSection(KEY)
            local db = _G.DebindBenchDB
            if db and db.records then
                db.records[KEY] = nil
            end
        end)

        OpenBenchWindow(bench)
        bench.Refresh(KEY)
        local holder = _G.DebindBenchFrame.holders[KEY]
        if not holder then
            return Fail(NAME, "the section was never drawn")
        end
        local text = holder.body.benchText
        if not (text and (text:GetText() or ""):find("BENCH-KIT-DRAW", 1, true)) then
            return Fail(NAME, "the section does not show its error")
        end
        if not (handed[1] and handed[1]:find("BENCH-KIT-DRAW", 1, true)) then
            return Fail(NAME, "the error never reached the error handler")
        end
        -- The same error drawn again, as a ticker would draw it, is not handed on again.
        bench.Refresh(KEY)
        if #handed ~= 1 then
            return Fail(NAME, format("the same error was handed on %d times", #handed))
        end

        raising = false
        bench.Refresh(KEY)
        if (text:GetText() or "") ~= "" then
            return Fail(NAME, format("the old error stays over the section: %q", text:GetText()))
        end
        if math.abs(holder.body:GetHeight() - HEIGHT) > 0.5 then
            return Fail(NAME, format("the section is %.1f high, not the %d it drew", holder.body:GetHeight(), HEIGHT))
        end

        return Pass(NAME, "the error showed, then cleared when the section drew again")
    end,
})

-- **In the kit because the ticker is the client's.** A section added while the window is open has
-- no `OnShow` coming to start its ticker, and one removed while it is open has no `OnHide` coming to
-- stop it; both are the section's own to start and stop.
RegisterTest("Bench: a section added to the open window ticks, and stops once removed", {
    description = "창이 열린 채로 붙인 every 구획은 바로 그려지고 저절로 다시 그려지며, 떼면 멈춘다",
    applies = BenchLoaded,
    timeout = 10,
    run = function()
        local NAME = "a section's own ticker"
        local bench = _G.DebindBench
        local KEY = "kitTickingSection"

        OpenBenchWindow(bench)
        local draws = 0
        bench.AddSection({ key = KEY, title = "kit", every = 0.2, text = function()
            draws = draws + 1
            return "kit"
        end })
        local removed = false
        AddTeardown(function()
            if not removed then
                bench.RemoveSection(KEY)
            end
            local db = _G.DebindBenchDB
            if db and db.records then
                db.records[KEY] = nil
            end
        end)

        if draws ~= 1 then
            return Fail(NAME, format("adding the section drew it %d times, not once", draws))
        end
        if not WaitUntil(function() return draws >= 3 end, 2) then
            return Fail(NAME, format("drawn %d times in two seconds on a 0.2s ticker", draws))
        end

        bench.RemoveSection(KEY)
        removed = true
        local after = draws
        -- Five ticks' worth.
        local watchedUntil = GetTime() + 1
        WaitUntil(function() return GetTime() >= watchedUntil end, 2)
        if draws ~= after then
            return Fail(NAME, format("drawn %d more times after it was removed", draws - after))
        end

        return Pass(NAME, format("drawn %d times while it stood", after))
    end,
})

-- **In the kit because only the client has frames and a clock that moves on its own.**
-- `benchjobs_spec` drives the runner with a clock it sets; this burns real time in each step and
-- reads the frame each step ran in off `GetTime`, which holds still within a frame.
RegisterTest("Bench: a job runs over frames inside the budget", {
    description = "1 ms짜리 단계로 된 작업이 여러 프레임에 나눠 돌고, 예산을 다 쓴 프레임에서는 새 단계를 시작하지 않는다",
    applies = BenchLoaded,
    timeout = 10,
    run = function()
        local NAME = "the job runner"
        local bench = _G.DebindBench
        local budget = bench.JOB_BUDGET_MS
        local STEP_MS = 1
        local STEPS = 4 * budget

        -- **What is held is that no step starts once the frame's budget is spent**, not how long a
        -- frame took: a GC step or a context switch inside one busy loop makes that step long
        -- without the runner having done anything wrong. The steps' own time is less than what
        -- the runner counts from the start of its frame, so a correct runner never trips this.
        local spent, frames = {}, {}
        local steps, finished, late = 0, false, nil
        bench.StartJob({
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
            return Fail(NAME, format("the job never finished: %d of %d steps", steps, STEPS))
        end
        if #frames < 2 then
            return Fail(NAME, format("%d steps of %d ms all ran in one frame", STEPS, STEP_MS))
        end
        if late then
            return Fail(NAME, format("a step started after the frame had spent %.2f ms of a %d ms budget", late, budget))
        end

        return Pass(NAME, format("%d steps over %d frames", STEPS, #frames))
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
    description = "주기를 bench가 덮어쓰는 동안 설정 탭을 열어도 저장된 주기는 그대로다",
    applies = BenchLoaded,
    run = function()
        local NAME = "the period slider"
        local bench = _G.DebindBench
        local Period = DebindPrivate.StateDriverPeriod

        local stored = DebindPrivate.Options.stateDriverPeriod
        local settings = bench.Settings("stateDriverPeriod")
        local override = settings.override
        AddTeardown(function()
            settings.override = override
            if DebindPrivate.Options.stateDriverPeriod ~= stored then
                DebindPrivate.Options.stateDriverPeriod = stored
            end
            DebindPrivate.QueueUpdateBindings()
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
            return Fail(NAME, format("Debind does not go by the override: Chosen answers %s", tostring(chosen)))
        end

        local frameWasShown = DebindFrame:IsShown()
        AddTeardown(function()
            DebindFrame:SelectPanel(OVERVIEW_PANEL_ID)
            if not frameWasShown and DebindFrame:IsShown() then
                DebindFrame:CloseWindow()
            end
        end)
        if not DebindFrame:IsShown() then
            DebindFrame:Show()
        end
        -- Through another tab: selecting the tab already up returns early, and the slider is set
        -- up only as the settings panel shows.
        DebindFrame:SelectPanel(OVERVIEW_PANEL_ID)
        DebindFrame:SelectPanel(SETTINGS_PANEL_ID)
        if not DebindFrame.SettingsPanel:IsShown() then
            return Fail(NAME, "the settings tab did not open")
        end

        if DebindPrivate.Options.stateDriverPeriod ~= stored then
            return Fail(NAME, format("the stored period went from %s to %s",
                tostring(stored), tostring(DebindPrivate.Options.stateDriverPeriod)))
        end
        return Pass(NAME, format("stored %s, overridden with %s", tostring(stored), tostring(settings.override)))
    end,
})

-- **In the kit because the ticker is the client's.** A section with `every` is drawn again on a
-- `C_Timer` ticker that stands only while the window is open; the harness's tickers never fire.
RegisterTest("Bench: the period section is drawn again while the window is open, and not once it closes", {
    description = "주기 구획은 창이 열려 있는 동안 저절로 다시 그려지고, 창을 닫으면 멈춘다",
    applies = BenchLoaded,
    timeout = 10,
    run = function()
        local NAME = "the period section's ticker"
        local bench = _G.DebindBench
        local record = bench.Records("stateDriverPeriod")

        -- Opened by this test, so its tickers are the ones this test starts.
        if bench.IsWindowShown() then
            bench.ToggleWindow()
            AddTeardown(function()
                if not bench.IsWindowShown() then
                    bench.ToggleWindow()
                end
            end)
        end
        -- The record outlives the session, so a time left in it would read as this opening's.
        record.at = nil
        OpenBenchWindow(bench)
        local opened = record.at
        if not opened then
            return Fail(NAME, "opening the window did not draw the period section")
        end
        if not WaitUntil(function() return record.at > opened end, 3) then
            return Fail(NAME, "the section was not drawn again while the window stood open")
        end

        bench.ToggleWindow()
        local closed = record.at
        -- Long enough for `time()` to move twice; the section would have been drawn four times.
        WaitUntil(function() return time() >= closed + 2 end, 3)
        if record.at ~= closed then
            return Fail(NAME, "the section was drawn again after the window closed")
        end

        return Pass(NAME, "drawn again while open, and not after closing")
    end,
})

-----------------------------------------------------------
-- Watching other addons
-----------------------------------------------------------

--- **The records are the tester's.** What a case registers is not something the tester's session did,
--- so both records go back as they were, and the setting with them.
local function WatchForTest(bench)
    local was = bench.Settings("watch").on == true
    local saved = {
        addonEvents = CopyTable(bench.Records("addonEvents")),
        stateDriverManager = CopyTable(bench.Records("stateDriverManager")),
    }
    local records = _G.DebindBenchDB.records
    bench.Watch(true)
    AddTeardown(function()
        bench.Watch(was)
        for key, record in pairs(saved) do
            records[key] = record
        end
    end)
end

--- Who the record puts `event` down to, for a failure message.
local function WhoHas(addons, event)
    local who = {}
    for addon, events in pairs(addons or {}) do
        if events[event] then
            who[#who + 1] = addon
        end
    end
    return #who > 0 and table.concat(who, ", ") or "nobody"
end

-- **In the kit because the stack is the client's.** `benchwatch_spec` hands the hook stacks of its
-- own writing; which addon a real `debugstack` names, and whether the hook is on the method table a
-- `Button` uses as well as a `Frame`'s, only the client answers.
RegisterTest("Bench: an event the kit registers is put down to DebindDev", {
    description = "벤치가 보는 동안 킷이 Frame과 Button에 등록하고 푼 이벤트가 DebindDev 몫으로 남는다",
    applies = BenchLoaded,
    run = function()
        local NAME = "the caller of a registration"
        local bench = _G.DebindBench
        local EVENT = "BAG_UPDATE_DELAYED"
        WatchForTest(bench)

        local record = bench.Records("addonEvents")
        record.addons = record.addons or {}
        local function Counts()
            local entry = record.addons.DebindDev and record.addons.DebindDev[EVENT]
            return entry and entry.registered or 0, entry and entry.unregistered or 0
        end
        local registered, unregistered = Counts()

        local frame = CreateFrame("Frame")
        local button = CreateFrame("Button")
        frame:RegisterEvent(EVENT)
        button:RegisterEvent(EVENT)
        frame:UnregisterEvent(EVENT)
        button:UnregisterEvent(EVENT)

        local nowRegistered, nowUnregistered = Counts()
        if nowRegistered - registered ~= 2 then
            return Fail(NAME, format("%d of 2 registrations put down to DebindDev; %s has %s",
                nowRegistered - registered, WhoHas(record.addons, EVENT), EVENT))
        end
        if nowUnregistered - unregistered ~= 2 then
            return Fail(NAME, format("%d of 2 unregistrations put down to DebindDev", nowUnregistered - unregistered))
        end
        return Pass(NAME, "a Frame's and a Button's, both ways")
    end,
})

-- **In the kit because the helper is Blizzard's.** A rebuild hands its drivers to the manager through
-- `RegisterAttributeDriver`, whose `SetAttribute` call sits in Blizzard's folder; the record has to
-- pass over it to Debind, and only a real stack can say whether it does.
RegisterTest("Bench: a driver a rebuild hands the manager is put down to Debind", {
    description = "벤치가 보는 동안 리빌드가 매니저에 넘긴 드라이버가 Blizzard 몫이 아니라 Debind 몫으로 남는다",
    applies = BenchLoaded,
    run = function()
        local NAME = "the caller of a manager write"
        local bench = _G.DebindBench
        WatchForTest(bench)

        -- Read at each count: turning watching on starts the record afresh.
        local function Count()
            local attributes = bench.Records("stateDriverManager").attributes or {}
            local count, key = 0, nil
            for addon, names in pairs(attributes) do
                if (addon == "Debind" or addon:match("^Debind via Blizzard_")) and names.setframe then
                    count, key = count + names.setframe.count, addon
                end
            end
            return count, key
        end
        local before = Count()

        ApplyBindings()

        local after, key = Count()
        if after <= before then
            return Fail(NAME, format("no setframe put down to Debind; setframe is with %s",
                WhoHas(bench.Records("stateDriverManager").attributes, "setframe")))
        end
        return Pass(NAME, format("%d setframe writes put down to %s", after - before, key))
    end,
})
