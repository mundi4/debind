local _, Bench = ...
local Kit = Bench.Kit

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown

-----------------------------------------------------------
-- Test Cases: the registry the core's signals go out on
-----------------------------------------------------------

-- **What a listener that raises does to the rest.** Blizzard's registry calls each one through
-- `securecallfunction`, and whether that hands the error on or reports it and returns is not in the
-- source. The headless runner's stand-in reports it and goes on (`tests/wow_shim.lua`); this holds
-- the game to the same answer, on a registry built the way `Signals.lua` builds the core's.
RegisterTest("Signals: a send goes on past a listener that raises", {
    description = "A listener that raises is reported to the error handler, the send returns to its caller, and the listener after it is still called",
    run = function()
        local registry = CreateFromMixins(CallbackRegistryMixin)
        registry:OnLoad()
        registry:GenerateCallbackEvents({ "Probe" })

        -- **Whether the rest are reached is asked only where the one that raises goes first**, and
        -- the registry promises no order, so it is sent with fresh owners until that has happened.
        local SENDS = 16
        local caught, otherFirst, reachedAfter = 0, 0, 0
        local handler = geterrorhandler()
        AddTeardown(function() seterrorhandler(handler) end)
        seterrorhandler(function() caught = caught + 1 end)
        local returned = true
        for _ = 1, SENDS do
            local raised = false
            registry:RegisterCallback("Probe", function()
                raised = true
                error("DebindKit: a listener raising on purpose")
            end, {})
            registry:RegisterCallback("Probe", function()
                if raised then
                    reachedAfter = reachedAfter + 1
                else
                    otherFirst = otherFirst + 1
                end
            end, {})
            returned = pcall(registry.TriggerEvent, registry, "Probe") and returned
            registry:UnregisterEvents()
        end
        seterrorhandler(handler)
        -- A send where the other one did not go first: it came after the error, or never came.
        local raisedFirst = SENDS - otherFirst

        if not returned then
            return Fail("the send raised: the error went to its caller, not to the error handler")
        end
        if caught ~= SENDS then
            return Fail(format("the error handler was handed %d of the %d errors", caught, SENDS))
        end
        if raisedFirst == 0 then
            return Fail(format("the listener that raises went last in all %d sends, so nothing was asked", SENDS))
        end
        if reachedAfter ~= raisedFirst then
            return Fail(format("the other listener was reached after the error in %d of %d sends", reachedAfter, raisedFirst))
        end
        return Pass("reported, returned, and the other listener was reached after the error")
    end,
})
