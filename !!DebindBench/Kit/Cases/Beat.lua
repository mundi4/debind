local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local WaitUntil = Kit.WaitUntil
local AddTeardown = Kit.AddTeardown
local Write = Kit.Write
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local IsOurClick = Kit.IsOurClick
local MockBody = Kit.MockBody
local SetMockState = Kit.SetMockState
local watchMisses = Kit.watchMisses
local EnableProbes = Kit.EnableProbes
local BeatWitness = Kit.BeatWitness
local KeyAnswer = Kit.KeyAnswer
local KEY_A, KEY_B = Kit.TEST_KEYS[1], Kit.TEST_KEYS[2]

-----------------------------------------------------------
-- Test Cases: the tail-key loop on the beat
-----------------------------------------------------------

--- How many rebuilds have run since the first ask. **Off the build's own signal, not the request**:
--- a queued rebuild runs from a timer and never passes through `UpdateBindings` again.
local rebuilds
local counter = {}
local function RebuildCount()
    if not rebuilds then
        rebuilds = 0
        local Signals = DebindPrivate.Signals
        Signals:RegisterCallback(Signals.Event.OnBindingsUpdated, function() rebuilds = rebuilds + 1 end, counter)
    end
    return rebuilds
end

--- Waits for `pred` after a value was moved with no rebuild behind it, and answers whether the
--- beat is what moved the key. **A rebuild in the wait judges every key itself**, so one that ran
--- leaves the answer saying nothing about the beat, and that is a failure with its own reason.
local function WaitOnBeat(pred)
    local from = RebuildCount()
    local ok = WaitUntil(pred, 2)
    if RebuildCount() ~= from then
        return false, "a rebuild ran during the wait, so the beat is not shown to have moved the key"
    end
    return ok, nil
end

-- **The loop runs on Blizzard's beat** (`handing-the-rest-of-a-key-to-the-game.md` 2-5). What a
-- tail key is bound to in each state is headless (`tests/judgment_spec.lua`,
-- `tests/judgmentloop_spec.lua`), where the beat is a spec writing the attribute. What is left for
-- the client is that the unit watch on the driver delivers it at all, and that the restricted
-- `SetBinding` and `ClearBinding` take.
RegisterTest("Tail: the beat takes the key and hands it back to the command", {
    description = "A key holding a command under a combat action follows the injected combat on the beat alone",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local COMMAND = "TOGGLEWORLDMAP"

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end

        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, combat = true })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = KEY })
        ApplyBindings()

        -- Ends in a rebuild, whose own pass judges the key at peace.
        SetMockState("combat", false)
        local bound = KeyAnswer(KEY)
        if bound ~= COMMAND then
            return Fail(format("at peace the key answers %q, it should be the command", bound))
        end

        -- **Written past `SetMockState`, which ends in a rebuild.** A rebuild judges every tail key
        -- itself, so only a value moved with none behind it is one the beat has to carry.
        SecureHandlerExecute(DebindPrivate.BindingDriver, MockBody("combat", true))
        local moved, why = WaitOnBeat(function() return IsOurClick(KeyAnswer(KEY)) end)
        if not moved then
            return Fail(why or format("no beat took the key in combat, it answers %q",
                KeyAnswer(KEY)))
        end

        SecureHandlerExecute(DebindPrivate.BindingDriver, MockBody("combat", false))
        moved, why = WaitOnBeat(function() return KeyAnswer(KEY) == COMMAND end)
        if not moved then
            return Fail(why or format("no beat handed the key back at peace, it answers %q",
                KeyAnswer(KEY)))
        end

        return Pass("the beat took the key in combat and handed it back to the command")
    end,
})

-- **The watch in the restricted environment** (`WatchFragments`, `implementing-the-cuts-inside-the-
-- beat-handler.md` Q2). Which key the loop binds at every point and after every one-column move is
-- headless (`tests/judgment_spec.lua`). What only the client shows is the watch's text parsed there
-- and its fragments written and joined there: a body that fails at it raises nothing and leaves
-- every carried column where it stood. Two words moved one after the other with no rebuild, then
-- two beats with nothing moved, and the development check (`PROBE.WatchCheck`) reporting no column
-- that moved on a beat the watch let pass.
RegisterTest("Tail: the watch follows two state words one after the other", {
    description = "With no rebuild, combat and then stealth move a tail key through the watch, a quiet beat leaves it, and the watch's check finds no column it missed",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local COMMAND = "TOGGLEWORLDMAP"
        local driver = DebindPrivate.BindingDriver

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, combat = true })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = KEY, stealth = true })
        InsertAction({ type = Constants.GIVEBACK, key = KEY })
        ApplyBindings()
        -- Each ends in a rebuild, whose pass judges the key with neither held.
        SetMockState("combat", false)
        SetMockState("stealth", false)
        local function Bound() return KeyAnswer(KEY) end
        if IsOurClick(Bound()) or Bound() == COMMAND then
            return Fail(format("with neither held the key answers %q, it should be let go", Bound()))
        end

        local witness = BeatWitness()
        local function WaitTicks(n)
            local from = witness:GetAttribute("ticks") or 0
            return WaitUntil(function() return (witness:GetAttribute("ticks") or 0) >= from + n end, 2)
        end

        -- **Past `SetMockState`, which ends in a rebuild**: only a value moved with none behind it
        -- is one the watch has to see.
        SecureHandlerExecute(driver, MockBody("combat", true))
        local moved, why = WaitOnBeat(function() return IsOurClick(Bound()) end)
        if not moved then
            return Fail(why or format("in combat no beat took the key, it answers %q", Bound()))
        end
        SecureHandlerExecute(driver, MockBody("stealth", true))
        SecureHandlerExecute(driver, MockBody("combat", false))
        moved, why = WaitOnBeat(function() return Bound() == COMMAND end)
        if not moved then
            return Fail(why or format("stealthed at peace no beat moved the key, it answers %q", Bound()))
        end
        if not WaitTicks(2) then
            return Fail("the manager did not tick for the witness")
        end
        if Bound() ~= COMMAND then
            return Fail(format("a quiet beat moved the key to %q", Bound()))
        end
        if #watchMisses > 0 then
            return Fail(format("the watch let a beat pass with column %d moved", watchMisses[1]))
        end
        return Pass("two words moved the key through the watch, and a quiet beat held it")
    end,
})

-- **The units on the watch** (Q3 of `implementing-the-cuts-inside-the-beat-handler.md`). Which key
-- the loop binds at every point, a token moved under a wake included, is headless
-- (`tests/judgment_spec.lua`). What only the client shows is an alias's fragment built from its token
-- where the wake writes it, and a development build asking each unit's fragment beside its own
-- `unit` (`PROBE.ParseUnit`): a body that fails at either raises nothing and leaves the key where it
-- stood. One fixed unit and one alias pointed at it, so a life held for the player moves both.
RegisterTest("Tail: the units' watch follows a token and a life", {
    description = "With no rebuild, pointing @custom1 at the player takes its tail key, and holding the player dead lets go of both that key and one on the player, through the watch",
    keys = { KEY_A, KEY_B },
    run = function()
        local KEY, KEY2 = KEY_A, KEY_B
        local driver, unitWatch = DebindPrivate.BindingDriver, DebindPrivate.UnitWatch

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end
        local previous = DebindPrivate.Units and DebindPrivate.Units.custom1
        AddTeardown(function()
            if not InCombatLockdown() then
                unitWatch:SetAttribute("custom1", previous or "none")
            end
        end)
        unitWatch:SetAttribute("custom1", "none")

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, units = { custom1 = { dead = false } } })
        InsertAction({ type = Constants.GIVEBACK, key = KEY })
        InsertAction({ type = Constants.SPELL, value = 585, key = KEY2, units = { player = { dead = false } } })
        InsertAction({ type = Constants.GIVEBACK, key = KEY2 })
        ApplyBindings()
        -- Ends in a rebuild, whose pass judges both keys with the player alive.
        SetMockState("player-dead", false)
        local function Taken(key) return IsOurClick(KeyAnswer(key)) end
        if Taken(KEY) then
            return Fail("with @custom1 pointing at nothing its key is taken")
        end
        if not Taken(KEY2) then
            return Fail("with the player alive the key on the player is not taken")
        end

        local witness = BeatWitness()
        local function WaitTicks(n)
            local from = witness:GetAttribute("ticks") or 0
            return WaitUntil(function() return (witness:GetAttribute("ticks") or 0) >= from + n end, 2)
        end

        -- The token moves under the alias's wake.
        unitWatch:SetAttribute("custom1", "player")
        local moved, why = WaitOnBeat(function() return Taken(KEY) end)
        if not moved then
            return Fail(why or "@custom1 pointed at the player and its key was not taken")
        end
        -- Past `SetMockState`, which ends in a rebuild: only a beat moves the keys from here.
        SecureHandlerExecute(driver, MockBody("player-dead", true))
        moved, why = WaitOnBeat(function() return not Taken(KEY) and not Taken(KEY2) end)
        if not moved then
            return Fail(why or format("the player held dead and no beat let go: @custom1's key %s, the player's %s",
                tostring(Taken(KEY)), tostring(Taken(KEY2))))
        end
        if not WaitTicks(2) then
            return Fail("the manager did not tick for the witness")
        end
        if Taken(KEY) or Taken(KEY2) then
            return Fail("a quiet beat took a key back")
        end
        SecureHandlerExecute(driver, MockBody("player-dead", false))
        moved, why = WaitOnBeat(function() return Taken(KEY) and Taken(KEY2) end)
        if not moved then
            return Fail(why or "the player alive again and no beat took both keys back")
        end
        if #watchMisses > 0 then
            return Fail(format("the watch let a beat pass with column %d moved", watchMisses[1]))
        end
        return Pass("a token and a life moved both keys through the units' watch")
    end,
})

-- **The loop measures the form by the call** (`Constants.MEASURED_BY`, Q2d of
-- `implementing-the-cuts-inside-the-beat-handler.md`). Which key that binds, the press and the loop
-- alike, is headless (`tests/judgment_spec.lua`). What only the client shows is the beat's body
-- calling `GetShapeshiftForm()` and turning it into the cell there, under a watch whose fragments
-- are still the word's: a body that fails at it raises nothing and the key stays where it was.
RegisterTest("Tail: the form moves the key by the call", {
    description = "With no rebuild, the form held at 1 and then 2 moves a tail key through the beat's call, a quiet beat leaves it, and the watch's check finds no column it missed",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local COMMAND = "TOGGLEWORLDMAP"
        local driver = DebindPrivate.BindingDriver

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, forms = 2 ^ 1 })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = KEY, forms = 2 ^ 2 })
        InsertAction({ type = Constants.GIVEBACK, key = KEY })
        ApplyBindings()
        -- Ends in a rebuild, whose pass judges the key in no form.
        SetMockState("form", 0)
        local function Bound() return KeyAnswer(KEY) end
        if IsOurClick(Bound()) or Bound() == COMMAND then
            return Fail(format("in no form the key answers %q, it should be let go", Bound()))
        end

        local witness = BeatWitness()
        local function WaitTicks(n)
            local from = witness:GetAttribute("ticks") or 0
            return WaitUntil(function() return (witness:GetAttribute("ticks") or 0) >= from + n end, 2)
        end

        -- Past `SetMockState`, which ends in a rebuild: only a beat moves the key from here.
        SecureHandlerExecute(driver, MockBody("form", 1))
        local moved, why = WaitOnBeat(function() return IsOurClick(Bound()) end)
        if not moved then
            return Fail(why or format("in form 1 no beat took the key, it answers %q", Bound()))
        end
        SecureHandlerExecute(driver, MockBody("form", 2))
        moved, why = WaitOnBeat(function() return Bound() == COMMAND end)
        if not moved then
            return Fail(why or format("in form 2 no beat moved the key, it answers %q", Bound()))
        end
        if not WaitTicks(2) then
            return Fail("the manager did not tick for the witness")
        end
        if Bound() ~= COMMAND then
            return Fail(format("a quiet beat moved the key to %q", Bound()))
        end
        if #watchMisses > 0 then
            return Fail(format("the watch let a beat pass with column %d moved", watchMisses[1]))
        end
        return Pass("the form moved the key through the beat's call, and a quiet beat held it")
    end,
})

-- **`flyable` is measured behind `nocombat`, after the watch** (`MeasureGates`). Which key that
-- binds at every point is headless (`tests/judgment_spec.lua`); what only the client shows is the
-- generated gate running in the restricted environment, where one that does not attach leaves the
-- key quietly where it was. In combat the zone turning flyable moves nothing, and the beat combat
-- ends in takes the key.
RegisterTest("Tail: flyable in combat waits behind nocombat", {
    description = "A mount key on [nocombat,flyable]: flyable turning on in combat leaves the key, and the beat combat ends in takes it, with no rebuild",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local driver = DebindPrivate.BindingDriver

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, combat = false, flyable = true })
        InsertAction({ type = Constants.GIVEBACK, key = KEY })
        ApplyBindings()
        SetMockState("combat", false)
        -- Ends in a rebuild, whose pass judges the key out of combat on the ground.
        SetMockState("flyable", false)
        local function Taken() return IsOurClick(KeyAnswer(KEY)) end
        if Taken() then
            return Fail("on the ground the key is taken")
        end
        -- The watch's text as the restricted side holds it: `combat` is in it and `flyable` is not.
        local text
        driver.DebindTestJudgeText = function(_, value) text = value end
        AddTeardown(function() driver.DebindTestJudgeText = nil end)
        SecureHandlerExecute(driver, [[self:CallMethod("DebindTestJudgeText", Judge and Judge.text or "")]])
        if not (text or ""):find("combat", 1, true) or text:find("flyable", 1, true) then
            return Fail(format("the watch is not combat without flyable: %q", tostring(text)))
        end

        local witness = BeatWitness()
        local function WaitTicks(n)
            local from = witness:GetAttribute("ticks") or 0
            return WaitUntil(function() return (witness:GetAttribute("ticks") or 0) >= from + n end, 2)
        end

        -- Past `SetMockState`, which ends in a rebuild: only a beat moves the key from here.
        SecureHandlerExecute(driver, MockBody("combat", true))
        SecureHandlerExecute(driver, MockBody("flyable", true))
        if not WaitTicks(2) then
            return Fail("the manager did not tick for the witness")
        end
        if Taken() then
            return Fail("in combat the zone turning flyable took the key")
        end
        SecureHandlerExecute(driver, MockBody("combat", false))
        local moved, why = WaitOnBeat(Taken)
        if not moved then
            return Fail(why or "combat ended where it can fly and no beat took the key")
        end
        if #watchMisses > 0 then
            return Fail(format("the watch let a beat pass with column %d moved", watchMisses[1]))
        end
        return Pass("flyable in combat moved nothing, and the beat combat ended in took the key")
    end,
})

-- **The loop composes a computed switch's text only when a name it reads moves**
-- (`trimming-the-tail-key-beat.md` 8-6). Which key that binds is headless
-- (`tests/judgment_spec.lua`); what is left for the client is that the bodies composing and clearing
-- the texts run in the restricted environment, where one that does not attach leaves the key
-- quietly where it was. A switch set by hand under two computed ones walks all of it on one wake:
-- the wake clears the first text, and the first switch flipping clears the second.
RegisterTest("Tail: a switch set by hand moves the key through two computed switches", {
    description = "Setting a switch by hand rebinds a tail key read through two computed switches, on its wake and with no rebuild",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local COMMAND = "TOGGLEWORLDMAP"
        local HAND, FIRST, SECOND = "$tailhand", "$tailfirst", "$tailsecond"
        local MODES = Constants.SWITCH_MODES

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end

        local saved = {}
        for _, name in ipairs({ HAND, FIRST, SECOND }) do
            saved[name] = DebindPrivate.Switches[name] or false
        end
        local savedStored = DebindPrivate.GetRememberedSwitch(HAND)
        AddTeardown(function()
            Write(function()
                for name, definition in pairs(saved) do
                    DebindPrivate.Switches[name] = definition or nil
                end
            end)
            DebindPrivate.SetRememberedSwitch(HAND, savedStored)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true)
            end
        end)
        Write(function()
            DebindPrivate.Switches[HAND] = { mode = MODES.MANUAL }
            DebindPrivate.Switches[FIRST] = { mode = MODES.EXPR, expr = "[" .. HAND .. "]" }
            DebindPrivate.Switches[SECOND] = { mode = MODES.EXPR, expr = "[" .. FIRST .. "]" }
        end)
        DebindPrivate.SetRememberedSwitch(HAND, nil)

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, [SECOND] = true })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = KEY })
        ApplyBindings()

        local bound = KeyAnswer(KEY)
        if bound ~= COMMAND then
            return Fail(format("with %s unset the key answers %q, it should be the command", HAND, bound))
        end

        -- **Nothing is waited on**: the attribute write runs `SetSwitch`, and its wake binds on the
        -- spot. A beat between could not stand in for it, since nothing but the wake clears the text.
        DebindPrivate.SwitchesUpdaterFrame:SetAttribute(HAND, true)
        bound = KeyAnswer(KEY)
        if not IsOurClick(bound) then
            return Fail(format("%s went on and the key answers %q, it should be ours", HAND, bound))
        end

        DebindPrivate.SwitchesUpdaterFrame:SetAttribute(HAND, false)
        bound = KeyAnswer(KEY)
        if bound ~= COMMAND then
            return Fail(format("%s went off and the key answers %q, it should be the command", HAND, bound))
        end

        return Pass("the switch's wake took the key and handed it back, through both computed switches")
    end,
})

-- **A pet battle is pushed to the loop, not measured on the beat** (`trimming-the-tail-key-beat.md`
-- 3-3). What the events push is headless (`tests/judgment_spec.lua`); what is left for the client is
-- that `SetPetBattle` and the wake it runs work in the restricted environment. The two keys share
-- one `bartakeover` column, so it parses the bars beside the pushed battle; a column that only asks
-- about a battle writes a literal instead, and that body is run headless (`judgment_spec.lua`'s pet
-- battle cases). A battle cannot be started on demand, so the value is pushed the way the events
-- push it.
RegisterTest("Tail: a pushed pet battle moves the key on its wake", {
    description = "SetPetBattle rebinds a key on Pet Battles and one on None with no beat, and SeedPetBattle puts the world's value back",
    keys = { KEY_A, KEY_B },
    run = function()
        local BATTLE_KEY = KEY_A
        local BAR_KEY = KEY_B
        local COMMAND = "TOGGLEWORLDMAP"

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        if SecureCmdOptionParse("[petbattle][vehicleui][possessbar][overridebar][shapeshift] 1") == "1" then
            return Fail("run out of a pet battle and on the usual bar")
        end

        local driver = DebindPrivate.BindingDriver
        AddTeardown(function()
            if not InCombatLockdown() then
                DebindPrivate.SeedPetBattle()
            end
        end)

        InsertAction({ type = Constants.SPELL, value = 585, key = BATTLE_KEY,
            bartakeover = Constants.BARTAKEOVER_PETBATTLE })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = BATTLE_KEY })
        InsertAction({ type = Constants.SPELL, value = 585, key = BAR_KEY,
            bartakeover = Constants.BARTAKEOVER_NONE })
        InsertAction({ type = Constants.COMMAND, value = COMMAND, key = BAR_KEY })
        ApplyBindings()

        local function Bound(key)
            local bound = KeyAnswer(key)
            return IsOurClick(bound) and "ours" or bound
        end
        if Bound(BATTLE_KEY) ~= COMMAND or Bound(BAR_KEY) ~= "ours" then
            return Fail(format("out of a battle the keys answer %q and %q, they should be the command and ours",
                Bound(BATTLE_KEY), Bound(BAR_KEY)))
        end

        -- **Nothing is waited on**: the beat no longer reads a battle, so only the wake can move these.
        SecureHandlerExecute(driver, [[self:RunAttribute("SetPetBattle", true)]])
        if Bound(BATTLE_KEY) ~= "ours" or Bound(BAR_KEY) ~= COMMAND then
            return Fail(format("in a pushed battle the keys answer %q and %q, they should be ours and the command",
                Bound(BATTLE_KEY), Bound(BAR_KEY)))
        end

        SecureHandlerExecute(driver, [[self:RunAttribute("SetPetBattle", false)]])
        if Bound(BATTLE_KEY) ~= COMMAND or Bound(BAR_KEY) ~= "ours" then
            return Fail(format("after a pushed close the keys answer %q and %q, they should be the command and ours",
                Bound(BATTLE_KEY), Bound(BAR_KEY)))
        end

        -- **The login's seed puts the world back over a value pushed from here**, which its own
        -- record of what it pushed never saw.
        SecureHandlerExecute(driver, [[self:RunAttribute("SetPetBattle", true)]])
        DebindPrivate.SeedPetBattle()
        if Bound(BATTLE_KEY) ~= COMMAND or Bound(BAR_KEY) ~= "ours" then
            return Fail(format("after the seed the keys answer %q and %q, they should be the command and ours",
                Bound(BATTLE_KEY), Bound(BAR_KEY)))
        end

        return Pass("the pushed battle took both keys over on the wake and gave them back, and the seed put the world back")
    end,
})
