local _, Dev = ...

local RegisterTest = Dev.RegisterTest
local Pass = Dev.Pass
local Fail = Dev.Fail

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
