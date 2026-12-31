local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local Write = Kit.Write
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local ReadSecureState = Kit.ReadSecureState

-----------------------------------------------------------
-- Test Cases: Switches
-----------------------------------------------------------

-- **Does one toggle flip the value once.** The chain is: write the `$state4` attribute ->
-- `_onattributechanged` (`Switches.lua`) -> `ToggleSwitch` -> `States` -> the mirror.
-- Broken at any link, it is silent.
--
-- **Pressing twice is the point.** The second write carries the **same** `"toggle"` the first one
-- did, so on a client that skips `OnAttributeChanged` for an unchanged value the first press works
-- and every one after it is dead. Measured, it does fire (`.zzz/findings.md` §12-2) -- this is what
-- catches that answer changing.
--
-- What it does not prove: that a real keypress arrives. `tests/boundkey_spec.lua` asks that, with
-- `GetBindingAction` ("an action that only sets a switch still registers it").
RegisterTest("Switch toggle flips the value", {
    description = "The toggle flips States and what the window reads together, twice running",
    run = function()
        local KEY = "ALT-F7"
        local MODES = Constants.SWITCH_MODES

        if InCombatLockdown() then
            return Fail("rebuilds are deferred in combat, so nothing can be judged")
        end

        local saved = DebindPrivate.Switches["$state4"]
        AddTeardown(function()
            Write(function() DebindPrivate.Switches["$state4"] = saved end)
            DebindPrivate.SetRememberedSwitch("$state4", nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true)
            end
        end)
        -- **`resetValue` and not `value`**, which is what makes the premise below hold on a
        -- second run: written as a value it is recomputed from what this character remembers,
        -- and this test leaves a remembered value behind every time it toggles.
        local options = { mode = MODES.MANUAL, resetValue = false }
        Write(function() DebindPrivate.Switches["$state4"] = options end)

        -- Registered through a condition. What this test looks at is the toggle, not registration,
        -- and if a broken registration marked this one as well neither could be read off the
        -- result. Macrotext rather than a spell because it binds whoever the character is.
        InsertAction({ type = Constants.MACROTEXT, value = "/say toggle test", key = KEY, ["$state4"] = false })
        ApplyBindings()

        local st = ReadSecureState("$state4")
        if not (st and st.present) then
            return Fail("the premise is gone: the state used as the condition is not in States either")
        end
        if st.value ~= false then
            return Fail(format("the premise is gone: the stored value is off and States says %s", tostring(st.value)))
        end

        local frame = DebindPrivate.SwitchesUpdaterFrame
        frame:SetAttribute("$state4", "toggle")
        st = ReadSecureState("$state4")
        if not (st and st.value == true) then
            return Fail("the first toggle did not turn States over")
        end

        frame:SetAttribute("$state4", "toggle")
        st = ReadSecureState("$state4")
        if not (st and st.value == false) then
            return Fail("the second toggle did not take, writing the same attribute value again does not carry")
        end

        -- The mirror arrives on `C_Timer.After(0)` (`OnSwitchChanged`). It is what
        -- the window reads, so a mirror that does not follow leaves the restricted side right and
        -- the screen lying.
        coroutine.yield(0)
        local value = DebindPrivate.GetSwitchValue("$state4")
        if value ~= false then
            return Fail(format("what the window reads did not follow (value=%s)", tostring(value)))
        end

        return Pass("off -> on -> off, mirror included")
    end,
})
