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
local InsertAction = Kit.InsertAction
local CleanupActions = Kit.CleanupActions
local ApplyBindings = Kit.ApplyBindings
local GetKeyBindings = Kit.GetKeyBindings
local GetNthBinding = Kit.GetNthBinding
local GetKeyBindingsWithoutTwins = Kit.GetKeyBindingsWithoutTwins
local PlaceWithoutTwins = Kit.PlaceWithoutTwins
local SetMockState = Kit.SetMockState
local EnableProbes = Kit.EnableProbes
local EvalClickTimeButton = Kit.EvalClickTimeButton
local EvalClickTimeKey = Kit.EvalClickTimeKey
local LastEvalUnit = Kit.LastEvalUnit
local WaitForWinner = Kit.WaitForWinner
local CreateTestUnitFrame = Kit.CreateTestUnitFrame
local SetFrameUnit = Kit.SetFrameUnit
local HoverEnter = Kit.HoverEnter
local WaitForHoverSlot = Kit.WaitForHoverSlot

-- **`EQUIPSLOT` reaches the game as an item, and the shape of the value is the whole of it.**
-- `tests/eval_spec.lua` already holds the emitted attribute byte for byte, so what is left for the
-- game is the half no headless run can see: that `SecureCmdItemParse` really reads a bare number
-- as an inventory slot rather than an item id. Getting that wrong fires item 13 -- a real item,
-- with a real effect -- instead of the trinket, and nothing raises.
RegisterTest("Equipment slot: the attribute names a slot, not an item", {
    description = "An equipment slot action is read as a slot by the game's own parser",
    run = function()
        local KEY = "CTRL-SHIFT-F8"
        local SLOT = 13

        InsertAction({ type = Constants.USESLOT, value = SLOT, key = KEY })
        ApplyBindings()

        local binding = GetNthBinding(KEY, 1)
        local button = binding and binding.clickbutton
        if not button then
            return Fail("the action got no click button name")
        end

        local attr = DebindPrivate.DefaultClickFrame:GetAttribute("*item-" .. button)
        if attr ~= tostring(SLOT) then
            return Fail(format("*item- is %q, it should be %q", tostring(attr), tostring(SLOT)))
        end

        -- **The game's own parser, asked directly.** This is the claim the whole type rests on and
        -- the only place it can be checked: `name` comes back as the link of what is worn in that
        -- slot, `bag` as nil, and `slot` as the number we passed. An item id would answer the
        -- other way round.
        local name, bag, slot = SecureCmdItemParse(attr)
        if bag ~= nil or tostring(slot) ~= tostring(SLOT) then
            return Fail(format("parsed as bag=%s slot=%s, it should be bag=nil slot=%d",
                tostring(bag), tostring(slot), SLOT))
        end

        -- `name` is nil when nothing is worn there, and that is not a fault -- the binding is still
        -- correct, it just has nothing to fire today. Reported so a run in an empty slot reads as
        -- what it is rather than as a pass that measured nothing.
        return Pass(format("slot %d, worn=%s", SLOT, tostring(name)))
    end,
})

-----------------------------------------------------------
-- Test Cases: Click-time keys (what the press decides)
-----------------------------------------------------------

-- **The three axes added in 3.4, at the press.** Which record wins is headless
-- (`tests/eval_spec.lua`'s axis table), so what is answerable only here is the half that is
-- silent: `IsMounted`, `IsIndoors` and `GetBonusBarOffset` have to be **callable inside the
-- restricted environment**. A name that is not on Blizzard's whitelist raises nothing anybody can
-- see -- the body fails to compile, the snippet never attaches, and the key stops working.
--
-- `SetMockState` overrides the value the press lands on but not the call that produced it: the
-- probe sits after the measurement, so the real function still runs and a missing one still
-- fails here.
RegisterTest("Click-time key: mounted, indoors and skyriding decide the press", {
    description = "The three axes are really read in the restricted environment, and their values at the press pick the winner",
    run = function()
        local KEY = "CTRL-SHIFT-F7"

        if InCombatLockdown() then
            return Fail("nothing can be rebaked in combat")
        end

        local ok, err = EnableProbes()
        if not ok then
            return Fail("rebake failed: " .. tostring(err))
        end

        local seen = {}
        for _, axis in ipairs({ "mounted", "indoors", "skyriding" }) do
            CleanupActions()

            InsertAction({ type = Constants.MACROTEXT, value = '/run local _ = "on"',
                key = KEY, name = axis .. " on", [axis] = true })
            InsertAction({ type = Constants.MACROTEXT, value = '/run local _ = "off"',
                key = KEY, name = axis .. " off", [axis] = false })
            ApplyBindings()

            -- Both sides, for the reason the combat test above gives: on one alone, an
            -- implementation that never reads the condition also passes.
            local picked = {}
            for _, want in ipairs({ true, false }) do
                SetMockState(axis, want)

                -- Read again every pass. `SetMockState` ends in a rebuild, which replaces the
                -- KeyMap array.
                local records = GetKeyBindingsWithoutTwins(KEY)
                if not records or #records ~= 2 then
                    return Fail(format("%s: there should be 2 records, there are %d",
                        axis, records and #records or 0))
                end

                local ran, rerr = EvalClickTimeKey(KEY)
                if not ran then return Fail(axis .. ": " .. tostring(rerr)) end

                -- **This is where a missing whitelist entry lands.** The body would not have
                -- compiled, so nothing answers rather than something answering wrong.
                local idx = WaitForWinner()
                if idx == nil then
                    return Fail(format(
                        "%s=%s: the evaluation ran and no record matched -- if the body did not "
                        .. "compile, that function is not readable in the restricted environment",
                        axis, tostring(want)))
                end

                local place = PlaceWithoutTwins(KEY, idx)
                local got = place and records[place]
                if not got then
                    return Fail(format("%s=%s gave index %d and there is no record there",
                        axis, tostring(want), idx))
                end
                if got.conditions[axis] ~= want then
                    return Fail(format("%s=%s and it picked the %s=%s record (#%d)",
                        axis, tostring(want), axis, tostring(got.conditions[axis]), idx))
                end
                picked[#picked + 1] = idx

                SetMockState(axis, nil)
            end

            if picked[1] == picked[2] then
                return Fail(format(
                    "%s: both picked #%d, it is picking the same one without reading the condition",
                    axis, picked[1]))
            end
            seen[#seen + 1] = format("%s #%d/#%d", axis, picked[1], picked[2])
        end

        return Pass(table.concat(seen, ", "))
    end,
})

-- **The click bakes the macro body** (`trimming-the-restricted-hot-paths.md`, item 2).
-- A body that goes on a button is baked by nobody when a state moves, and by the click that
-- picks that button.
--
-- The value itself is headless (`tests/hover_spec.lua`). **What is answerable only here is
-- whether that write goes through**: inside the wrapper it sets an attribute on a protected
-- frame, and the game reads the same name a moment later. If it does not go through, nothing
-- raises and the old body fires.
--- Raised once per run of the test below, so the body it binds is one no earlier run has bound.
--- Why that matters is on the line that uses it.
local macroBodySeq = 0

RegisterTest("Click bakes the deferred macro body", {
    description = "The click bakes an @unitframe macro body, which is also whether SetAttribute carries in the restricted environment",
    run = function()
        local KEY = "CTRL-SHIFT-F9"

        if InCombatLockdown() then
            return Fail("rebuilds are deferred in combat, so nothing can be judged")
        end

        AddTeardown(CleanupActions)

        local frame, why = CreateTestUnitFrame("player", "unit")
        if not frame then
            return Fail("the test frame registration was refused: " .. tostring(why))
        end

        -- **A body no run has used before, and that is what makes the check below mean anything.**
        -- `BindingAttrsCache` is keyed by (type, body) and never cleared, and a hit means
        -- `StampBinding` writes no attribute at all (`ButtonAttributes.lua`). The click further down
        -- bakes `*macrotext-` itself, so on a second run in one session the same body would come
        -- back to a button still carrying what the first run's click baked -- and the assertion
        -- would read that instead of what `StampBinding` wrote. In play nothing is wrong with
        -- that: every press composes the body afresh before running it.
        macroBodySeq = macroBodySeq + 1
        local body = format("/cast [@unitframe] Debind%d", macroBodySeq)

        -- **The usual target with Normal Cast off, so the press over the frame reaches this action's
        -- twin** and nothing else of it, while the twin still aims where the original would.
        InsertAction({ type = Constants.MACROTEXT, value = body, key = KEY,
            casting = { hoverCast = "usual", normalCast = false } })
        ApplyBindings()

        local binding = GetNthBinding(KEY, 1)
        local button = binding and binding.clickbutton
        if not button then
            return Fail("the premise is gone: this action has no click button name on it")
        end

        SetFrameUnit(frame, "player")
        HoverEnter(frame)
        WaitForHoverSlot(true)

        -- **Nobody should have baked it yet.** What is here is what `StampBinding` wrote, and
        -- `@unitframe` still standing in it is the proof that nothing bakes this body before a click.
        local raw = DebindPrivate.DefaultClickFrame:GetAttribute("*macrotext-" .. button)
        if not (raw and raw:find("@unitframe", 1, true)) then
            return Fail(format("the premise is gone: the body is already %q before any click", tostring(raw)))
        end

        local ok, evalWhy = EvalClickTimeKey(KEY)
        if not ok then
            return Fail(evalWhy)
        end
        WaitForWinner()

        local baked = DebindPrivate.DefaultClickFrame:GetAttribute("*macrotext-" .. button)
        if not (baked and baked:find("@player", 1, true)) then
            return Fail(format("the click did not bake the body (%q)", tostring(baked)))
        end

        return Pass(baked)
    end,
})

-- **Needs the game.** Which twin a chord picks is headless (`tests/castchord_spec.lua`); what only the
-- client can show is that it takes our binding on a chord built from its own Self Cast and Focus Cast
-- settings, and that the snippet picks the tier from the name that binding carries
-- (`handing-the-rest-of-a-key-to-the-game.md` 2-3). A table the sandbox does not hold raises inside
-- the snippet, and the key does nothing with nothing said.
--
-- What no press made from here can show is the client sending a real chord to that binding. The
-- binding table is asked instead, which is what the press reads.
RegisterTest("Self and focus cast: the chord's own binding picks the twin at the press", {
    description = "A chord built from the game's Self Cast and Focus Cast settings is bound to our button, and that button's name picks the self or focus twin",
    -- **The premise is the tester's game options, which a test may not write** (the binding table
    -- rule in `Harness.lua`), and the settings screen's Self and Focus Cast Keys. Without two different
    -- cast keys there is nothing to assert, so the run is skipped with what they hold rather than
    -- failed. Asked of `CastKeyModifiers`, which is what the rebuild binds the chords with.
    applies = function()
        local selfMod, focusMod = DebindPrivate.CastKeyModifiers()
        if not selfMod or not focusMod or selfMod == focusMod then
            return false, format("needs two different cast keys, on in the settings screen and set in the game's "
                .. "options; the rebuild has self %s, focus %s", tostring(selfMod), tostring(focusMod))
        end
        return true
    end,
    keys = { Kit.TEST_KEYS[1] },
    run = function()
        local KEY = Kit.TEST_KEYS[1]

        if InCombatLockdown() then
            return Fail("nothing can be rebaked in combat")
        end

        local probesOk, perr = EnableProbes()
        if not probesOk then return Fail(perr) end

        local selfMod, focusMod = DebindPrivate.CastKeyModifiers()

        -- **No target picked**, since a held key moves nothing else. The original then settles on no
        -- unit at all, so its row reads the winner's own `unit` rather than what the press reported.
        InsertAction({ type = Constants.SPELL, value = 585, key = KEY })
        ApplyBindings()
        local free, taken = Kit.CastChordsFree(KEY, { selfMod, focusMod })
        if not free then return Fail(taken) end

        local records = GetKeyBindings(KEY)
        if not records or #records ~= 3 then
            return Fail(format("the premise is gone: %d record(s) on the key, there should be 3",
                records and #records or 0))
        end

        local clickFrame = DebindPrivate.DefaultClickFrame:GetName()
        local seen = {}
        for _, case in ipairs({
            { Constants.CASTMOD_SELF, "player", Kit.ChordOf(KEY, selfMod) },
            { Constants.CASTMOD_FOCUS, "focus", Kit.ChordOf(KEY, focusMod) },
            { Constants.CASTMOD_NONE, nil, KEY },
        }) do
            local bound = Kit.KeyAnswer(case[3])
            local button = strmatch(bound, "^CLICK " .. clickFrame .. ":(.+)$")
            if not button then
                return Fail(format("%s is bound to %q, not to our button", case[3], bound))
            end

            local ran, rerr = EvalClickTimeButton(KEY, button)
            if not ran then return Fail(rerr) end
            local got = WaitForWinner()
            if got == nil then
                return Fail(format("%s (%s): nothing won -- if `ClickTimeTiers` is not in the "
                    .. "restricted environment the snippet stops there", case[3], button))
            end

            local record = records[got]
            if not record or record.castModifier ~= case[1] then
                return Fail(format("%s: record %d won, which carries %s", case[3], got,
                    tostring(record and record.castModifier)))
            end

            local unit
            if case[2] then
                unit = LastEvalUnit()
                if unit ~= case[2] then
                    return Fail(format("%s: the press settled on %s, it should be %s",
                        case[3], tostring(unit), case[2]))
                end
            elseif record.unit ~= nil then
                return Fail(format("%s: the winner carries %s, it should carry no unit",
                    case[3], tostring(record.unit)))
            end
            seen[#seen + 1] = format("%s->#%d@%s", case[3], got, tostring(unit))
        end

        return Pass(table.concat(seen, ", "))
    end,
})
