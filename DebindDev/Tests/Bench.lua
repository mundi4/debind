local _, Dev = ...

local RegisterTest = Dev.RegisterTest
local Pass = Dev.Pass
local Fail = Dev.Fail
local WaitUntil = Dev.WaitUntil
local AddTeardown = Dev.AddTeardown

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
    description = "draw 구획이 오류를 내면 그 자리에 오류를 적고, 다시 그려지면 오류 글이 남지 않는다",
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
