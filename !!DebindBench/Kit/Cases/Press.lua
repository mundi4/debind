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
local ApplyBindings = Kit.ApplyBindings
local IsOurClick = Kit.IsOurClick
local GetNthBinding = Kit.GetNthBinding
local GetKeyBindingsWithoutTwins = Kit.GetKeyBindingsWithoutTwins
local SetMockModifiedClick = Kit.SetMockModifiedClick
local probeReports = Kit.probeReports
local EnableProbes = Kit.EnableProbes
local EvalClickTimeKey = Kit.EvalClickTimeKey

-- **A chord another addon holds with an override is left to it** (`handing-the-rest-of-a-key-to-the-game.md`
-- 2-4). The decision is headless (`tests/castchord_spec.lua` N7a); what is left for the client is
-- that `GetBindingAction(key, true)` reports somebody else's override at all, which is the one
-- thing the decision reads.
RegisterTest("Cast chord: another addon's override on it is left to that addon", {
    description = "With an override of another owner on the focus chord, the rebuild does not bind that chord",
    -- **The focus modifier the rebuild binds with**, which is the game's only where the settings screen
    -- has the Focus Cast Key on (`CastKeyModifiers`).
    applies = function()
        local _, focusMod = DebindPrivate.CastKeyModifiers()
        if not focusMod then
            return false, "no Focus Cast Key: off in the settings screen, or not ALT, CTRL or SHIFT in the game"
        end
        return true
    end,
    keys = { Kit.TEST_KEYS[1] },
    run = function()
        local KEY = Kit.TEST_KEYS[1]

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end

        local _, focusMod = DebindPrivate.CastKeyModifiers()
        local chord = Kit.ChordOf(KEY, focusMod)
        local target = _G.DebindTestOverrideTarget or CreateFrame("Button", "DebindTestOverrideTarget")
        local owner = CreateFrame("Frame")
        AddTeardown(function()
            ClearOverrideBindings(owner)
        end)

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY })
        ApplyBindings()
        local free, taken = Kit.CastChordsFree(KEY, { focusMod })
        if not free then return Fail(taken) end
        local bound = Kit.KeyAnswer(chord)
        if not IsOurClick(bound) then
            return Fail(format("with nothing else on it %s answers %q, it should be our button",
                chord, bound))
        end

        SetOverrideBindingClick(owner, false, chord, target:GetName())
        ApplyBindings()
        bound = Kit.KeyAnswer(chord)
        if bound ~= "CLICK " .. target:GetName() .. ":LeftButton" then
            return Fail(format("with another owner's override %s answers %q", chord, bound))
        end

        return Pass(format("%s was ours alone and left to the other owner's override", chord))
    end,
})

local function CastKeysInForce()
    local selfMod, focusMod = DebindPrivate.CastKeyModifiers()
    return { SELFCAST = selfMod, FOCUSCAST = focusMod }
end

-- **A cast key that shows on the bare key picks the tier the way an action button does**
-- (`picking-the-cast-tier-like-an-action-button.md` §2). Every combination is headless
-- (`castchord_spec.lua`); a test cannot hold a key, so the Self Cast Key is made to show through
-- `PROBE.IsModifiedClick`, and what is left for the client is that its own `IsModifiedClick` and
-- the branch reading it run in the real restricted environment.
RegisterTest("Cast tier: a Self Cast Key on the bare key picks the self twin", {
    description = "With the Self Cast Key showing, a key with a self twin sends it and a key without one sends nothing",
    applies = function()
        if not CastKeysInForce().SELFCAST then
            return false, "the Self Cast Key is not on in both the settings screen and the game"
        end
        return true
    end,
    run = function()
        local TWIN, NO_TWIN = "F11", "F12"

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local probesOk, probesErr = EnableProbes()
        if not probesOk then return Fail(probesErr) end

        InsertAction({ type = Constants.SPELL, value = 585, key = TWIN })
        InsertAction({ type = Constants.SPELL, value = 585, key = NO_TWIN, casting = { selfCastKey = "skip" } })
        ApplyBindings()

        -- The report itself rather than `LastWinner`, which answers nil for a tier's closing block
        -- as well: that is where a press sent to a tier with no twin would end.
        local function Tier(key)
            local ran, rerr = EvalClickTimeKey(key)
            if not ran then return nil, rerr end
            local winner = probeReports[#probeReports]
            if winner == nil or winner == "block" then
                return winner or "nothing"
            end
            local record = GetNthBinding(key, winner)
            return record and (record.castModifier or Constants.CASTMOD_NONE)
        end

        local plain, perr = Tier(TWIN)
        if plain ~= Constants.CASTMOD_NONE then
            return Fail(format("nothing held, %s sent %s", TWIN, tostring(perr or plain)))
        end

        SetMockModifiedClick("SELFCAST")
        local twin, terr = Tier(TWIN)
        if twin ~= Constants.CASTMOD_SELF then
            return Fail(format("Self Cast Key held, %s sent %s", TWIN, tostring(terr or twin)))
        end
        local none, nerr = Tier(NO_TWIN)
        if none ~= "nothing" then
            return Fail(format("Self Cast Key held, %s with no self twin sent %s", NO_TWIN,
                tostring(nerr or none)))
        end
        return Pass("nothing held sends the original, held sends the self twin or nothing")
    end,
})

--- The slot `command`'s bar button shows right now, worked out on the insecure side in
--- `ActionBarController_UpdateAll`'s order.
local function ShownActionSlot(command)
    local AB = C_ActionBar
    local info = Constants.ACTION_BUTTON_COMMANDS[command]
    local page = info.page or (info.extra and AB.GetExtraBarIndex())
    if not page then
        if AB.HasVehicleActionBar() then
            page = AB.GetVehicleBarIndex()
        elseif AB.HasOverrideActionBar() then
            page = AB.GetOverrideBarIndex()
        elseif AB.HasTempShapeshiftActionBar() then
            page = AB.GetTempShapeshiftBarIndex()
        elseif AB.HasBonusActionBar() and AB.GetActionBarPage() == 1 then
            page = AB.GetBonusBarIndex()
        else
            page = AB.GetActionBarPage()
        end
    end
    return info.index + (page - 1) * 12
end

-- **The action button action works its slot out in the client** (`dropping-the-game-fallback.md`
-- §4). The page table is headless (`tests/actionbutton_spec.lua`); what is left for the client is
-- that the snippet compiles against the real bar functions and lands on the slot the bar controller
-- would pick.
RegisterTest("Action button: the press writes the slot the bar shows", {
    description = "An action button action writes *action- with the slot its bar button would fire",
    run = function()
        local cases = {
            { key = "CTRL-ALT-F9", command = "ACTIONBUTTON1" },
            { key = "CTRL-ALT-F10", command = "MULTIACTIONBAR1BUTTON1" },
        }
        if HasExtraActionBar() then
            cases[#cases + 1] = { key = "CTRL-ALT-F11", command = "EXTRAACTIONBUTTON1" }
        end

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end

        for _, case in ipairs(cases) do
            InsertAction({ type = Constants.ACTIONBUTTON, value = case.command, key = case.key })
        end
        -- The stance and pet buttons are baked at the rebuild; what the client answers is that the
        -- bar button names they rest on exist.
        InsertAction({ type = Constants.ACTIONBUTTON, value = "SHAPESHIFTBUTTON1", key = "CTRL-ALT-F12" })
        InsertAction({ type = Constants.ACTIONBUTTON, value = "BONUSACTIONBUTTON1", key = "CTRL-SHIFT-F9" })
        ApplyBindings()

        local clickFrame = DebindPrivate.DefaultClickFrame
        for _, case in ipairs(cases) do
            local binding = GetKeyBindingsWithoutTwins(case.key)
            binding = binding and binding[1]
            if not binding or not binding.clickbutton then
                return Fail(case.command .. " has no button on its key")
            end
            local expected = ShownActionSlot(case.command)
            local attribute = "*action-" .. binding.clickbutton
            clickFrame:SetAttribute(attribute, nil)

            local ran, rerr = EvalClickTimeKey(case.key)
            if not ran then return Fail(rerr) end

            -- A flyout slot opens our flyout and writes nothing, so only a plain one is asked.
            if GetActionInfo(expected) ~= "flyout" then
                local slot = clickFrame:GetAttribute(attribute)
                if slot ~= expected then
                    return Fail(format("%s wrote slot %s, the bar shows %d",
                        case.command, tostring(slot), expected))
                end
            end
        end

        local stance = GetKeyBindingsWithoutTwins("CTRL-ALT-F12")
        stance = stance and stance[1]
        if not stance or not stance.clickbutton
                or clickFrame:GetAttribute("*clickbutton-" .. stance.clickbutton) ~= _G.StanceButton1 then
            return Fail("the stance button does not click StanceButton1")
        end
        local pet = GetKeyBindingsWithoutTwins("CTRL-SHIFT-F9")
        pet = pet and pet[1]
        if not pet or not pet.clickbutton
                or clickFrame:GetAttribute("*type-" .. pet.clickbutton) ~= "pet"
                or clickFrame:GetAttribute("*action-" .. pet.clickbutton) ~= 1 then
            return Fail("the pet bar button is not pet action 1")
        end

        return Pass(format("%d buttons wrote the slot their bar shows", #cases))
    end,
})

--- The first action button command whose shown slot holds a flyout this character knows, and that
--- flyout's id. The tester's bars are read and never written, so a board with none has no case.
local function FindShownFlyoutSlot()
    local commands = {}
    for command, info in pairs(Constants.ACTION_BUTTON_COMMANDS) do
        if not info.pet and not info.stance and not info.extra then
            commands[#commands + 1] = command
        end
    end
    table.sort(commands)
    for _, command in ipairs(commands) do
        local kind, flyoutID = GetActionInfo(ShownActionSlot(command))
        if kind == "flyout" and select(4, GetFlyoutInfo(flyoutID)) then
            return command, flyoutID
        end
    end
end

-- **A flyout slot opens our own flyout.** Which button a press names is headless
-- (`tests/actionbutton_spec.lua`); what is left for the client is that the restricted
-- `GetActionInfo` hands the flyout's id over, that the real spellbook walk gave that flyout an
-- opener, and that the press answers with the button clicking it. Opening the flyout is the opener's
-- `_onclick`, which a click from the kit never runs.
RegisterTest("Action button: a flyout slot answers with our flyout's opener", {
    description = "An action button action on a slot holding a flyout answers with the click frame button that clicks that flyout's opener",
    applies = function()
        if not FindShownFlyoutSlot() then
            return false, "no slot the bars show holds a flyout this character knows"
        end
        return true
    end,
    run = function()
        local KEY = "CTRL-ALT-F9"

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        local command, flyoutID = FindShownFlyoutSlot()
        if not command then
            return Fail("the flyout slot went away before the run")
        end

        local driver = DebindPrivate.BindingDriver
        AddTeardown(function()
            driver.DebindTestFlyoutAnswer = nil
        end)

        InsertAction({ type = Constants.ACTIONBUTTON, value = command, key = KEY })
        ApplyBindings()

        local button = DebindPrivate.ClickTimeKeys and DebindPrivate.ClickTimeKeys[KEY]
        if not button then
            return Fail(command .. " has no button on its key")
        end
        local opener = DebindPrivate.GetFlyoutOpener(flyoutID)
        if not opener then
            return Fail(format("flyout %d is known but has no opener", flyoutID))
        end

        -- **The name the press answers with**, which `EvalClickTimeKey` drops.
        local answer
        driver.DebindTestFlyoutAnswer = function(_, name)
            answer = name
        end
        SecureHandlerExecute(driver, format([[
            self:CallMethod("DebindTestFlyoutAnswer", self:RunAttribute("EvalClickTimeKey", %q))
        ]], button))

        local clickFrame = DebindPrivate.DefaultClickFrame
        local clicks = answer and clickFrame:GetAttribute("*type-" .. answer) == "click"
            and clickFrame:GetAttribute("*clickbutton-" .. answer)
        if clicks ~= opener then
            return Fail(format("%s on flyout %d answered %s, which clicks %s", command, flyoutID,
                tostring(answer), tostring(clicks and (clicks:GetName() or clicks))))
        end
        return Pass(format("%s answers with flyout %d's opener", command, flyoutID))
    end,
})

-- **In a pet battle the main bar's buttons press the battle's.** Which button a press names is
-- headless (`tests/actionbutton_spec.lua`); what is left for the client is that the real battle
-- frames go onto the click frame from insecure code, that their names reach the restricted
-- environment, and that the press reads the pushed battle there and answers with one of them. A
-- battle cannot be opened on demand, so the stamp is called and the battle pushed the way the
-- events do both.
RegisterTest("Action button: a pushed pet battle hands the press to the battle's button", {
    description = "The pet battle buttons are stamped onto the click frame, and in a pushed battle ACTIONBUTTON4 answers with the switch button's name",
    applies = function()
        if not (PetBattleFrame and PetBattleFrame.BottomFrame) then
            return false, "this client has no pet battle UI"
        end
        return true
    end,
    run = function()
        local KEY = "CTRL-ALT-F9"

        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        if SecureCmdOptionParse("[petbattle] 1") == "1" then
            return Fail("run out of a pet battle")
        end

        local driver = DebindPrivate.BindingDriver
        AddTeardown(function()
            driver.DebindTestPetBattleButtons = nil
            driver.DebindTestPetBattleAnswer = nil
            if not InCombatLockdown() then
                DebindPrivate.SeedPetBattle()
            end
        end)

        InsertAction({ type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON4", key = KEY })
        ApplyBindings()
        DebindPrivate.StampPetBattleButtons()

        -- The ability buttons exist only once this session has had a battle.
        local bottom = PetBattleFrame.BottomFrame
        local ability = bottom.abilityButtons or {}
        local frames = { ability[1], ability[2], ability[3], bottom.SwitchPetButton, bottom.CatchButton }
        local clickFrame = DebindPrivate.DefaultClickFrame
        local names
        driver.DebindTestPetBattleButtons = function(_, ...)
            names = { ... }
        end
        SecureHandlerExecute(driver, [[self:CallMethod("DebindTestPetBattleButtons", PetBattleButtons[1],
            PetBattleButtons[2], PetBattleButtons[3], PetBattleButtons[4], PetBattleButtons[5])]])
        if not names then
            return Fail("the restricted environment answered nothing for PetBattleButtons")
        end
        local stamped = 0
        for n = 1, 5 do
            if frames[n] then
                local name = names[n]
                if not name or clickFrame:GetAttribute("*type-" .. name) ~= "click"
                        or clickFrame:GetAttribute("*clickbutton-" .. name) ~= frames[n] then
                    return Fail(format("pet battle button %d is not on the click frame (name %s)", n, tostring(name)))
                end
                stamped = stamped + 1
            end
        end

        local binding = GetKeyBindingsWithoutTwins(KEY)
        binding = binding and binding[1]
        local button = DebindPrivate.ClickTimeKeys and DebindPrivate.ClickTimeKeys[KEY]
        if not binding or not binding.clickbutton or not button then
            return Fail("ACTIONBUTTON4 has no button on its key")
        end

        -- **The name the press answers with**, which `EvalClickTimeKey` drops: a press that cancels
        -- and one that names the switch button leave the same attributes behind.
        local answer
        driver.DebindTestPetBattleAnswer = function(_, name, switch)
            answer = { name = name, switch = switch }
        end
        local function Answer()
            answer = nil
            SecureHandlerExecute(driver, format([[
                local name = self:RunAttribute("EvalClickTimeKey", %q)
                self:CallMethod("DebindTestPetBattleAnswer", name, PetBattleButtons[4])
            ]], button))
            return answer
        end

        SecureHandlerExecute(driver, [[self:RunAttribute("SetPetBattle", true)]])
        local inBattle = Answer()
        if not inBattle or not inBattle.switch or inBattle.name ~= inBattle.switch then
            return Fail(format("in a pushed battle the press answered %s, the switch button is %s",
                tostring(inBattle and inBattle.name), tostring(inBattle and inBattle.switch)))
        end

        SecureHandlerExecute(driver, [[self:RunAttribute("SetPetBattle", false)]])
        local outOfBattle = Answer()
        if not outOfBattle or outOfBattle.name ~= binding.clickbutton then
            return Fail(format("out of the battle the press answered %s, its own button is %s",
                tostring(outOfBattle and outOfBattle.name), tostring(binding.clickbutton)))
        end

        return Pass(format("%d battle buttons stamped, and the pushed battle sent the press to the switch button", stamped))
    end,
})
