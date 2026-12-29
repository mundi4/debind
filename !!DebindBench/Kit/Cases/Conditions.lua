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
local HoldUnmatchedKeys = Kit.HoldUnmatchedKeys
local IsOurClick = Kit.IsOurClick
local EnableProbes = Kit.EnableProbes
local EvalClickTimeKey = Kit.EvalClickTimeKey
local LastWinner = Kit.LastWinner
local WaitForWinner = Kit.WaitForWinner
local ReadSecureState = Kit.ReadSecureState
local KeyAnswer = Kit.KeyAnswer

-----------------------------------------------------------
-- Test Cases: Binding Issue Detection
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

-- **A switch only a macro body's click line works comes up in `States` with its stored value.** The
-- rebuild registers it off the body (`BuildKeyRecord`); missed, the first press of a toggle flips a
-- `nil` to on and does nothing to a switch that was on. `tests/clickswitch_spec.lua` holds the press
-- for every mode; what is asked here is that the value reaches the client's own restricted side.
--
-- The press itself is not here: a `Click()` from addon code is tainted, so `_onclick` runs no body for
-- it. The toggle goes in through the attribute, where `_onclick` hands it too.
RegisterTest("Switch worked only by a macro body's click line keeps its stored value", {
    description = "A rebuild puts back the value of a switch only `/click DebindSwitch` works, and one toggle turns it off",
    run = function()
        local KEY = "CTRL-SHIFT-F7"
        local NAME = "$clickedonly"

        if InCombatLockdown() then
            return Fail("rebuilds are deferred in combat, so nothing can be judged")
        end

        local saved = DebindPrivate.Switches[NAME]
        AddTeardown(function()
            Write(function() DebindPrivate.Switches[NAME] = saved end)
            DebindPrivate.SetRememberedSwitch(NAME, nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true)
            end
        end)
        Write(function()
            DebindPrivate.Switches[NAME] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true }
        end)

        local entry = DebindPrivate.MacroTextEntryOf({ type = Constants.SETSWITCH_TOGGLE, value = NAME })
        InsertAction({ type = entry.type, value = entry.value, key = KEY })
        ApplyBindings()

        local st = ReadSecureState(NAME)
        if not (st and st.present and st.value == true) then
            return Fail(format("the switch is stored on and States says %s", tostring(st and st.value)))
        end

        DebindPrivate.SwitchesUpdaterFrame:SetAttribute(NAME, "toggle")
        st = ReadSecureState(NAME)
        if not (st and st.value == false) then
            return Fail(format("one toggle of a switch that was on left States at %s", tostring(st and st.value)))
        end

        return Pass("stored on -> on in States -> one toggle -> off")
    end,
})

-- **The window's toggle is `Core.ToggleSwitchByHand`, and its value reaches the press only through the
-- attribute frame.** `tests/switch_spec.lua` holds the three steps it takes; whether the attribute it
-- hands over moves a key is the restricted side's answer, which no headless spec gives
-- (`SetAttribute` is recorded there and `_onattributechanged` is not run for it).
--
-- **Two switches, one rebuild.** The first stands under a key, which puts it in front of the
-- restricted side. The second is bound by nothing and starts on: `BuildSwitchesSnippet` puts no value
-- for it into `States`, so a call that asked that side to flip would flip a `nil`, land on on and leave
-- the switch on until a second call. The call writes the value itself, which is why one is enough.
--
-- The refusal in a fight is not here: the kit cannot start one.
RegisterTest("Switch toggled by hand moves the key, and turns off one nothing binds", {
    description = "ToggleSwitchByHand reaches the press through the attribute frame, and one call turns off a switch no action reads",
    run = function()
        local KEY = "CTRL-SHIFT-F8"
        local BOUND, UNBOUND = "$handbound", "$handunbound"
        local MODES = Constants.SWITCH_MODES

        if InCombatLockdown() then
            return Fail("the call does nothing in a fight, so nothing can be judged")
        end

        local savedBound, savedUnbound = DebindPrivate.Switches[BOUND], DebindPrivate.Switches[UNBOUND]
        AddTeardown(function()
            Write(function()
                DebindPrivate.Switches[BOUND] = savedBound
                DebindPrivate.Switches[UNBOUND] = savedUnbound
            end)
            DebindPrivate.SetRememberedSwitch(BOUND, nil)
            DebindPrivate.SetRememberedSwitch(UNBOUND, nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true)
            end
        end)

        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        -- **`resetValue`, so each comes up as wanted** whatever this character was left holding by an
        -- earlier run (`ApplySwitchResets`).
        Write(function()
            DebindPrivate.Switches[BOUND] = { mode = MODES.MANUAL, resetValue = false }
            DebindPrivate.Switches[UNBOUND] = { mode = MODES.MANUAL, resetValue = true }
        end)
        HoldUnmatchedKeys()
        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, [BOUND] = true })
        ApplyBindings()

        local st = ReadSecureState(UNBOUND)
        if st and st.present then
            return Fail("the premise is gone: the restricted side holds a value for a switch nothing binds")
        end
        if DebindPrivate.GetSwitchValue(UNBOUND) ~= true then
            return Fail(format("the premise is gone: the unbound switch did not come up on (value=%s)",
                tostring(DebindPrivate.GetSwitchValue(UNBOUND))))
        end
        local ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail("the premise is gone: the key fires with its switch off")
        end

        DebindPrivate.ToggleSwitchByHand(BOUND)
        ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if WaitForWinner() == nil then
            return Fail("turned on by hand and the key fires nothing, the value never reached the press")
        end

        DebindPrivate.ToggleSwitchByHand(BOUND)
        ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail(format("turned off by hand and the key still fires #%d", LastWinner()))
        end

        -- Read on the spot: the call writes the value itself, and waiting a frame would pass a call
        -- that left it to a report the restricted side has no value to send.
        DebindPrivate.ToggleSwitchByHand(UNBOUND)
        if DebindPrivate.GetSwitchValue(UNBOUND) ~= false then
            return Fail(format("one call on a switch that was on and it is %s -- it takes two",
                tostring(DebindPrivate.GetSwitchValue(UNBOUND))))
        end

        -- **And still off after the report.** A call that handed the attribute frame "toggle" and not the
        -- value makes the restricted side flip its missing value to on and report it
        -- (`OnSwitchChanged`, a `C_Timer.After(0)` away), and `SwitchesChangedCallback` writes true
        -- back. The read above cannot see that; it only sees what this side wrote.
        coroutine.yield(0)
        coroutine.yield(0)
        if DebindPrivate.GetSwitchValue(UNBOUND) ~= false then
            return Fail(format("off at the call and %s after the report -- the restricted side flipped a value it did not hold",
                tostring(DebindPrivate.GetSwitchValue(UNBOUND))))
        end

        return Pass("bound: off -> fires -> off / unbound: on -> one call -> off, and still off after the report")
    end,
})

-- **The first place a name goes outside `$state1`..`$state5`.** Codegen turned back any name not in
-- `SWITCH_INDICES` at the door, so a condition naming one baked nothing at all. With the door gone,
-- the only thing that tells names apart is whether there is a definition.
--
-- All three are looked at in one place. Without the on case, the off case cannot be told from
-- "nothing was ever bound"; without the off case, the on case cannot be told from "the condition is
-- never looked at".
--
-- **What keeps this here is not those three but the last line.** `tests/boundkey_spec.lua` can see
-- the three. What it cannot see is **the path walked in combat**: writing an attribute on
-- `SwitchesUpdaterFrame` has the client call `_onattributechanged`, which sets the switch the press
-- reads, while the harness stores the attribute and never calls that handler. A spec calling the body by
-- hand changes what is measured into "is the body right", and what is asked here is **whether the
-- write calls the handler**.
RegisterTest("Switch condition on a name outside the five", {
    description = "A name outside $state1..5 stands as a condition, and nothing goes out where there is no definition",
    keys = { Kit.TEST_KEYS[1] },
    run = function()
        local KEY = "CTRL-SHIFT-F10"
        local UNDEFINED_KEY = Kit.TEST_KEYS[1]
        local MODES = Constants.SWITCH_MODES

        if InCombatLockdown() then
            return Fail("rebuilds are deferred in combat, so nothing can be judged")
        end

        -- **Only the slot is swapped.** The run's profile lasts the whole run, so writing into a
        -- definition's fields would leave them changed for the cases after; a swapped slot leaves one
        -- reference to put back, and is put back even if a case before this one defined `$burst`.
        local saved = DebindPrivate.Switches["$burst"]
        local savedStored = DebindPrivate.GetRememberedSwitch("$burst")
        AddTeardown(function()
            Write(function() DebindPrivate.Switches["$burst"] = saved end)
            DebindPrivate.SetRememberedSwitch("$burst", savedStored)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true)
            end
        end)

        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        -- Both keys are asked at the press, which a key given back would not reach.
        HoldUnmatchedKeys()
        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, ["$burst"] = true })
        InsertAction({ type = Constants.SPELL, value = 585, key = UNDEFINED_KEY, ["$nodefinition"] = true })

        -- **Defined once and then flipped**, rather than re-planted on either side. A switch's value
        -- is kept beside its definition rather than on it (`SetSwitchValue`), so writing `value` into
        -- the definition does not turn one on -- and flipping it is what the reader does anyway.
        Write(function() DebindPrivate.Switches["$burst"] = { mode = MODES.MANUAL } end)
        DebindPrivate.SetSwitchValue("$burst", true)
        ApplyBindings()

        local ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if WaitForWinner() == nil then
            return Fail("$burst is defined and on and the key fires nothing, a name outside the five never reached codegen")
        end

        DebindPrivate.SetSwitchValue("$burst", false)
        ApplyBindings()

        ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail(format(
                "$burst went off and the key still fires #%d, the name got through and the value is not compared", LastWinner()))
        end

        -- A name with no definition. Dropping the condition outright sends that action out
        -- **wider**, so a failure here reads as "fires with no condition".
        --
        -- **Two layers hold it back.** The marker takes that action out of `KeyMap` (the row is
        -- marked and the tooltip writes the name), and under it codegen bakes the condition as false.
        -- The press below does nothing with either one alive, and **which of the two held it is not
        -- a question for here**: what the marker answers is a pure function, so
        -- `tests/issue_spec.lua` looks at that.
        --
        -- **The key is still ours**, since the action is on a live layer (`Debind.lua`'s
        -- `KeysOnLiveLayers`) and `HoldUnmatchedKeys` is on, so what is asked is the press and not
        -- whether the key is bound.
        local whenUndefined = KeyAnswer(UNDEFINED_KEY)
        if not IsOurClick(whenUndefined) then
            return Fail(format(
                "an action on an undefined name handed its key back: %q", whenUndefined))
        end
        ran, rerr = EvalClickTimeKey(UNDEFINED_KEY)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail(format(
                "an action on an undefined name fires #%d, the condition is gone and it fires always", LastWinner()))
        end

        -- **The path walked in combat.** The two above are the insecure rebuild `ApplyBindings()`
        -- runs, and in combat that is deferred, so what carries a value that moves is the restricted
        -- side alone: the attribute write runs `SetSwitch`, and the press reads `States`.
        --
        -- Nothing is waited on. `SetAttribute` runs the handler on the spot
        -- (`reading-back-what-you-just-set.md`).
        DebindPrivate.SwitchesUpdaterFrame:SetAttribute("$burst", true)

        ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if WaitForWinner() == nil then
            return Fail("turned on with no rebuild and the key fires nothing, in combat it would never come back")
        end

        return Pass("$burst on: fires / off: nothing / undefined: held, fires nothing / on with no rebuild: fires")
    end,
})

-- **The specialization condition, at the key.** It never reaches the restricted side:
-- `BuildKeyMap` reads the specialization being played and leaves the bindings it rules out of the
-- key map (`Specs.lua`'s `SpecConditionHolds`).
--
-- **What the client answers here the harness cannot.** `tests/specid_spec.lua` runs the whole set
-- of cases against ids the shim was told to report; the ids read here are the ones the game hands
-- out for the character being played, including the initial specialization's, which carries an id
-- of its own that no class names and that exists nowhere but in a client.
--
-- A specialization cannot be changed from a test, so the change and the rebuild it pulls are the
-- spec's. What is left is the pair: the set holding this specialization fires, the set leaving it
-- out does not. With `giveBackWhenNoActionRuns` on, as the kit runs it, the second key is not held at all;
-- off, **both keys are ours** (`Debind.lua`'s `KeysOnLiveLayers`), so the press is what tells them
-- apart.
-- **Both halves, because on its own "fires nothing" also describes a key nothing was ever put on.**
RegisterTest("Spec condition: the specialization the character is on decides the key", {
    description = "A binding whose specialization mask holds this one fires; one whose mask leaves it out does not hold the key, and with giveBackWhenNoActionRuns off holds it and fires nothing",
    -- **A class of one specialization has nothing to leave out** (every camelot class), so the
    -- second key cannot be built there.
    applies = function()
        if #DebindPrivate.EnumerateClassSpecs(select(3, UnitClass("player"))) < 2 then
            return false, "this class has one specialization"
        end
        return true
    end,
    keys = { Kit.TEST_KEYS[1], Kit.TEST_KEYS[2] },
    run = function()
        local INSIDE, OUTSIDE = Kit.TEST_KEYS[1], Kit.TEST_KEYS[2]

        if InCombatLockdown() then
            return Fail("rebuilds are deferred in combat, so nothing can be judged")
        end

        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        local spec = C_SpecializationInfo.GetSpecialization()
        if not spec then
            return Fail("the client has not settled a specialization yet")
        end
        local classID = select(3, UnitClass("player"))

        -- **Every other class is written out at zero on both keys.** A class with no mask holds
        -- nothing, so the zeros say what leaving the class out would say anyway; they are spelled
        -- out because what this case turns on is that the two conditions differ by the played
        -- class's mask and by nothing else.
        local function Narrowed(mask)
            local specs = { [classID] = mask }
            local catalog = DebindPrivate.ClassSpecCatalog()
            for i = 1, #catalog do
                if (catalog[i].id ~= classID) then
                    specs[catalog[i].id] = 0
                end
            end
            return specs
        end

        -- Every specialization of this class but the one being played, so the second key differs
        -- from the first by which numbers the mask holds and by nothing else. The whole class
        -- rather than one other number, because a class sitting in its initial specialization has
        -- only the named ones to leave it out.
        local others = 0
        local classSpecs = DebindPrivate.EnumerateClassSpecs(classID);
        for i = 1, #classSpecs do
            if (classSpecs[i].index ~= spec) then
                others = others + Constants.SpecIndexFlag(classSpecs[i].index);
            end
        end
        if others == 0 then
            return Fail("this class has no second specialization to leave this one out with")
        end

        InsertAction({ type = Constants.SPELL, value = 585, key = INSIDE,
            specs = Narrowed(Constants.SpecIndexFlag(spec)) })
        InsertAction({ type = Constants.SPELL, value = 585, key = OUTSIDE, specs = Narrowed(others) })
        ApplyBindings()

        local inside = KeyAnswer(INSIDE)
        if not IsOurClick(inside) then
            return Fail(format("the mask holds %d and the key is %q", spec, inside))
        end
        local ran, rerr = EvalClickTimeKey(INSIDE)
        if not ran then return Fail(rerr) end
        if WaitForWinner() == nil then
            return Fail(format("the mask holds %d and the press fires nothing", spec))
        end

        -- With the option on, as the kit runs it, the key whose only action is left out is not held.
        local outside = KeyAnswer(OUTSIDE)
        if IsOurClick(outside) then
            return Fail(format("the mask leaves %d out and the key was held with the option on: %q",
                spec, outside))
        end

        HoldUnmatchedKeys()
        ApplyBindings()
        outside = KeyAnswer(OUTSIDE)
        if not IsOurClick(outside) then
            return Fail(format("the mask leaves %d out and the key was handed back: %q", spec, outside))
        end
        ran, rerr = EvalClickTimeKey(OUTSIDE)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail(format("the mask leaves %d out and the press fires #%d", spec, LastWinner()))
        end

        return Pass(format("number %d: fires / left out: held, fires nothing", spec))
    end,
})
