local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants, DebindUI
Kit.OnDebind(function(private)
    DebindPrivate, Constants, DebindUI = private, private.Constants, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local PanelID = Kit.PanelID
local WaitUntil = Kit.WaitUntil
local AddTeardown = Kit.AddTeardown
local NarrowestLayerHere = Kit.NarrowestLayerHere
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local EnableProbes = Kit.EnableProbes
local EvalClickTimeKey = Kit.EvalClickTimeKey
local LastWinner = Kit.LastWinner
local WaitForWinner = Kit.WaitForWinner
local ReadSecureState = Kit.ReadSecureState
local TypeInto = Kit.TypeInto

-----------------------------------------------------------
-- Test Cases: The Switches tab
--
-- **Everything here is a wire that fails without a word.** A row's toggle writes a value that only
-- means something once codegen has been past it; a rename rewrites four kinds of reference and the
-- ones it misses are silent by construction, since a condition that stops matching draws exactly
-- like one that matches. Headless specs check that the rename moves the stored strings
-- (`tests/switch_spec.lua`); what only the game answers is whether the key still fires afterwards.
--
-- **The definition is put in by hand rather than made through the menu.** A run must not leave a
-- switch in the tester's profile, and the definitions table is the account's. So the slot is
-- swapped and put back, as the switch cases in `Cases/Conditions.lua` do it.
-----------------------------------------------------------

--- The row drawn for one switch, once the list has laid itself out.
---
--- **Whatever is in view**, like every other walk over a scroll box here: `ForEachFrame` reaches
--- the frames that exist, so a caller matches on the name rather than on a position in the list.
local function SwitchRow(panel, name)
    local found
    panel.List.ContentArea.ScrollBox:ForEachFrame(function(frame)
        if frame.switchName == name then
            found = frame
        end
    end)
    return found
end

--- Opens the tab and hands back the panel with its rows built. Puts the reader back on Overview
--- and closes the window afterwards, however the test ends.
---
--- **The list is refreshed here rather than left to `OnShow`.** Showing a frame that is already
--- shown fires nothing, and `SelectPanel` turns back when its tab is already the current one, so a
--- tester who left this tab open gets neither. The rows would then be the ones drawn before the
--- test planted anything, which reads as "the list does not list switches" -- it measured a stale
--- draw. Build the precondition, do not hope for it.
local function OpenSwitchesTab()
    DebindFrame:Show()
    AddTeardown(function()
        DebindFrame:SelectPanel(PanelID("OverviewPanel"))
        DebindFrame:CloseWindow()
    end)
    DebindFrame:SelectPanel(PanelID("SwitchesPanel"))

    local panel = DebindFrame.SwitchesPanel
    panel:RefreshRows()
    -- **The detail tab is part of that precondition.** It is not reset when the window closes, so
    -- a test that moved it hands the next one a right column drawing the other face - which is
    -- what the settings tests read as "the block did not come up", on the second run of the kit
    -- and never on the first.
    panel.Detail.TabSystem:SetTab(panel.settingsTabID)
    return panel
end

RegisterTest("Switches tab: the toggle on a row moves the key", {
    description = "The on/off button on a row really does turn on and off the key that switch stands on",
    run = function()
        local KEY = "CTRL-SHIFT-F7"
        local SWITCH = "$rowtoggle"

        if InCombatLockdown() then
            return Fail("this button is disabled in combat, so nothing can be judged")
        end

        local probesOk, probesErr = EnableProbes()
        if not probesOk then
            return Fail("rebake failed: " .. tostring(probesErr))
        end

        local saved = DebindPrivate.Switches[SWITCH]
        AddTeardown(function()
            DebindPrivate.Switches[SWITCH] = saved
            DebindPrivate.SetRememberedSwitch(SWITCH, nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true)
            end
        end)
        -- **`resetValue`, not `value`.** The second is derived - a rebuild recomputes it from
        -- the answer in effect and from what this character remembers (`ApplySwitchResets`), so
        -- a setup that writes it is writing something the first rebuild may overwrite. What is
        -- wanted here is the answer "comes up off", and that is a `resetValue`.
        DebindPrivate.Switches[SWITCH] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = false }

        InsertAction({ type = Constants.SPELL, value = 585, key = KEY, [SWITCH] = true })
        ApplyBindings()

        local panel = OpenSwitchesTab()
        -- The list lays itself out on a later frame, so the row is waited for rather than assumed.
        -- What is waited on is the widget existing, not the answer this test is about.
        local row = WaitUntil(function() return SwitchRow(panel, SWITCH) end, 2)
        if not row then
            -- What the list did hold, because "no row" has two very different causes: the name
            -- never reached `GetSwitchNames`, or it did and no frame was built for it.
            local names = table.concat(DebindPrivate.GetSwitchNames(), " ")
            return Fail(format("no row for that switch in the list. names: [%s]", names))
        end
        if not row.ToggleButton:IsEnabled() then
            return Fail("a switch turned on and off by hand and the button is disabled")
        end

        -- **Pressed, not called.** `OnToggleClick` reached directly would pass on a row whose XML
        -- lost its `OnClick`, which is exactly the wiring this test is here for.
        row.ToggleButton:Click()

        local ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if WaitForWinner() == nil then
            return Fail("turned on and the key fires nothing, the value never reached the press")
        end

        row.ToggleButton:Click()

        ran, rerr = EvalClickTimeKey(KEY)
        if not ran then return Fail(rerr) end
        if LastWinner() ~= nil then
            return Fail(format("turned off and the key still fires #%d", LastWinner()))
        end

        return Pass("pressed on -> fires / pressed off -> fires nothing")
    end,
})

-- **A switch nothing binds has no value on the restricted side**, and the press has to work
-- anyway. `States` is filled only for the names the compile put in front of that side
-- (`IsSwitchTracked`), and the second half of this list is made of exactly the names it did not.
-- A press that asked that side to flip what it holds flipped a `nil`, landed on on, and left a
-- switch that was already on sitting there until it was pressed a second time.
--
-- **The one above cannot see this.** Its switch stands under a key, which is what puts it in front
-- of the restricted side, so the value the press flips is really there.
RegisterTest("Switches tab: the toggle turns off a switch nothing binds", {
    description = "A switch no action reads goes off on the first press, not the second",
    run = function()
        local SWITCH = "$rowunbound"

        if InCombatLockdown() then
            return Fail("this button is disabled in combat, so nothing can be judged")
        end

        local saved = DebindPrivate.Switches[SWITCH]
        AddTeardown(function()
            DebindPrivate.Switches[SWITCH] = saved
            DebindPrivate.SetRememberedSwitch(SWITCH, nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true)
            end
        end)
        -- **`resetValue`, so it comes up on** whatever this character was left holding from an
        -- earlier run of this test (`ApplySwitchResets`).
        DebindPrivate.Switches[SWITCH] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true }

        -- No action names it. That is the whole of the setup, and it is what the test is about.
        ApplyBindings()

        if not DebindPrivate.ResolveSwitchDefinition(SWITCH)
                or DebindPrivate.GetSwitchValue(SWITCH) ~= true then
            return Fail(format("the premise is gone: the switch did not come up on (value=%s)",
                tostring(DebindPrivate.GetSwitchValue(SWITCH))))
        end
        if DebindPrivate.IsSwitchTracked(SWITCH) then
            return Fail("the premise is gone: nothing binds this switch and the compile tracked it anyway")
        end
        local st = ReadSecureState(SWITCH)
        if st and st.present then
            return Fail("the premise is gone: the restricted side holds a value for a switch nothing binds")
        end

        local panel = OpenSwitchesTab()
        local row = WaitUntil(function() return SwitchRow(panel, SWITCH) end, 2)
        if not row then
            local names = table.concat(DebindPrivate.GetSwitchNames(), " ")
            return Fail(format("no row for that switch in the list. names: [%s]", names))
        end
        if not row.ToggleButton:IsEnabled() then
            return Fail("a switch turned on and off by hand and the button is disabled")
        end

        -- Pressed rather than called, for the reason the test above is pressed.
        row.ToggleButton:Click()

        -- **Read on the spot and not after a frame.** The press writes the value itself
        -- (`OnToggleClick`), and waiting here would pass on a press that left it to a report the
        -- restricted side has no value to send.
        if DebindPrivate.GetSwitchValue(SWITCH) ~= false then
            return Fail(format(
                "one press on a switch that was on and it is %s -- it takes two",
                tostring(DebindPrivate.GetSwitchValue(SWITCH))))
        end

        return Pass("on -> one press -> off")
    end,
})

--- Types `text` into the standing input box and presses [Done]. Answers a failure, or nil.
---
--- **[Done] is pressed, not the callback called.** It stays disabled until the box has text
--- (`StaticPopup_StandardNonEmptyTextHandler`), so pressing it also says `TypeInto` reached the
--- handler a hand would have.
local function TypeAndAccept(dialog, text)
    local editBox = dialog:GetEditBox()
    if not editBox then
        return "the box has no edit field. the client has renamed it again"
    end
    if not TypeInto(editBox, text) then
        return "the edit box has no OnTextChanged"
    end
    local accept = dialog:GetButton1()
    if not accept:IsEnabled() then
        return "a name was typed and [Done] is disabled"
    end
    accept:Click()
    return nil
end

-- **Every place that makes a switch goes through `DebindUI.ShowNewSwitchBox`**: the button under
-- the list, the condition menu and an on/off/toggle action's own menu.
--
-- **Pressed and typed into, not called.** `ShowNewSwitchBox` reached directly passes on a panel
-- whose XML lost the `OnClick`, and `SetText` without the box's own accept path passes on a dialog
-- whose button does nothing.
--
-- **The two menus write the name they are handed straight onto an action** (the condition key, the
-- target of on/off/toggle, `DropDownMenus.lua`), and names are folded to lower case when made
-- (`CreateSwitch`). If the typed spelling and the name it sits under come apart, that action points
-- at a name with no definition and is marked on the spot. The button opens with no callback, so the
-- name handed back is asked where a menu stands: a callback of exactly the menus' shape. Headless
-- goes as far as `CreateSwitch`'s return value (`tests/switch_spec.lua`).
RegisterTest("Switches tab: a new switch is made from the box, and a name typed in capitals reaches the caller folded", {
    description = "The button under the list raises a box and the name typed makes a switch with a row; made from a menu's callback, a name typed in capitals is handed back under the name it sits on",
    run = function()
        local SWITCH = "$madehere"
        local TYPED = "ZzKit"
        local STORED = "$zzkit"

        AddTeardown(function()
            for _, name in ipairs({ SWITCH, STORED }) do
                DebindPrivate.Switches[name] = nil
                DebindPrivate.SetRememberedSwitch(name, nil)
            end
            local _, dialog = StaticPopup_Visible("GENERIC_INPUT_BOX")
            if dialog then
                -- Focus first: a hidden box that still holds the keyboard swallows what the next
                -- test types.
                local editBox = dialog:GetEditBox()
                if editBox then
                    editBox:ClearFocus()
                end
                dialog:Hide()
            end
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true)
            end
        end)

        if DebindPrivate.Switches[SWITCH] or DebindPrivate.Switches[STORED] then
            return Fail("the premise is gone: a switch of that name already exists")
        end

        local panel = OpenSwitchesTab()
        local newButton = panel.PortraitRow and panel.PortraitRow.NewPortrait
        if not newButton then
            return Fail("no NewPortrait on the panel, the XML was not loaded")
        end
        if not newButton:IsEnabled() then
            return Fail("the button is disabled")
        end
        newButton:Click()

        local _, dialog = StaticPopup_Visible("GENERIC_INPUT_BOX")
        if not dialog then
            return Fail("pressed the button and the box did not come up")
        end
        -- **The box opens empty, and `$` is drawn beside it.** The sigil cannot be typed over,
        -- deleted or doubled, and what the reader types is joined to it by the caller, so the box
        -- holding anything at all is the failure, and the switch coming out named `$madehere` is
        -- what says the two were joined.
        local typed = dialog:GetEditBox() and dialog:GetEditBox():GetText()
        if typed and typed ~= "" then
            return Fail(format("the box opened holding %q. it should open empty", typed))
        end
        local failure = TypeAndAccept(dialog, strsub(SWITCH, 2))
        if failure then return Fail(failure) end

        if not DebindPrivate.Switches[SWITCH] then
            local names = table.concat(DebindPrivate.GetSwitchNames(), " ")
            return Fail(format("no switch was made. what is there: [%s]", names))
        end
        -- Making one fires `OnSwitchesChanged` and the panel rebuilds off that, so a row missing
        -- here is that callback not reaching an open tab.
        if not WaitUntil(function() return SwitchRow(panel, SWITCH) end, 2) then
            return Fail("the switch was made and no row stood in the list")
        end

        local called, handed
        DebindUI.ShowNewSwitchBox(function(name)
            called = true
            handed = name
        end)
        _, dialog = StaticPopup_Visible("GENERIC_INPUT_BOX")
        if not dialog then
            return Fail("opened with a callback, the box did not come up")
        end
        failure = TypeAndAccept(dialog, TYPED)
        if failure then return Fail(failure) end

        if not DebindPrivate.Switches[STORED] then
            local names = table.concat(DebindPrivate.GetSwitchNames(), " ")
            return Fail(format("it did not sit down as %s. what is there: [%s]", STORED, names))
        end
        if not called then
            return Fail("the switch was made and the caller was never called. made from a menu, the condition never lands")
        end
        if handed ~= STORED then
            return Fail(format(
                "the caller was handed %s. written down as a condition or an on-target, that action is marked",
                tostring(handed)))
        end
        if not DebindPrivate.ResolveSwitchDefinition(handed) then
            return Fail(format("the definition does not open under %s", tostring(handed)))
        end

        return Pass(format("%s made with a row; %s -> %s", SWITCH, TYPED, handed))
    end,
})

-- **The right column opens on the layer that is deciding the switch**, and that is the one thing
-- it cannot get wrong without lying. Every field under the dropdown is read at whatever layer the
-- dropdown is on, so opening on the account-wide row while a specialization is overriding it shows
-- the reader an answer their keys are not using, with nothing on screen saying so.
--
-- **Both halves are the test.** Opening on the right layer says nothing on a switch that has only
-- one, so the override is put on first and the answer read back has to be the override's and not
-- the account-wide one.
--
-- Headless goes as far as `ResolveSwitchAnswer` naming the winning layer (`tests/switch_spec.lua`).
-- What only this layer can answer is whether the column is standing on that layer when it opens.
RegisterTest("Switches tab: the right column opens on the layer in force", {
    description = "Picking a switch that one specialization overrides opens the column on that layer, holding its answer",
    run = function()
        local SWITCH = "$rowlayers"
        local MODES = Constants.SWITCH_MODES

        local saved = DebindPrivate.Switches[SWITCH]
        local layerID = NarrowestLayerHere(true)
        local layerKey = DebindPrivate.GetSwitchLayerKey(layerID)
        AddTeardown(function()
            -- **The override row is saved account-wide**, so it goes too, and before the definition
            -- is put back: `RemoveSwitchOverride` takes nothing off a switch with no definition.
            DebindPrivate.RemoveSwitchOverride(SWITCH, layerKey)
            DebindPrivate.Switches[SWITCH] = saved
            DebindPrivate.SetRememberedSwitch(SWITCH, nil)
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true)
            end
        end)
        -- `resetValue` and not `value`, for the reason the toggle test above spells out. The
        -- account-wide row starts off and the override starts on, so which of the two the column
        -- is reading comes apart on the starting value it shows.
        DebindPrivate.Switches[SWITCH] = { mode = MODES.MANUAL, resetValue = false }

        if not layerKey then
            return Fail("no layer key for this character and this spec")
        end
        DebindPrivate.SetSwitchAnswer(SWITCH, layerKey, MODES.MANUAL, true)

        local panel = OpenSwitchesTab()
        local row = WaitUntil(function() return SwitchRow(panel, SWITCH) end, 2)
        if not row then
            return Fail(format("%s did not stand in the list", SWITCH))
        end
        row:Click()

        if panel.layerID ~= layerID then
            return Fail(format(
                "the column opened on layer %s and layer %s is the one deciding the switch",
                tostring(panel.layerID), tostring(layerID)))
        end

        local settings = panel.settingsFrame
        if not settings then
            return Fail("a row was clicked and the settings block did not come up")
        end
        if panel:CurrentStartValue() ~= "on" then
            return Fail(format(
                "the override says it starts on and the column reads %s",
                tostring(panel:CurrentStartValue())))
        end
        -- The dropdown's own text, because that is where the reader reads the layer off. A column
        -- standing on the right layer with the wrong name on the button is the same fault seen
        -- from the other side. **In blue**, since this layer is the one in force and the closed
        -- button keeps the colour the menu puts on it (`BuildLayerMenu`).
        local shown = settings.LayerDropdown:GetText()
        local want = BLUE_FONT_COLOR:WrapTextInColorCode(DebindUI.GetLayerLabel(layerID))
        if shown ~= want then
            -- `||` so the colour codes print as text rather than being drawn: two strings that
            -- differ only in a colour code otherwise read as the same line.
            return Fail(format("the dropdown says %q, the layer is %q",
                (tostring(shown):gsub("|", "||")), (want:gsub("|", "||"))))
        end

        return Pass(format("%s -> %s", SWITCH, want))
    end,
})

-- **Measured on another switch's expression**, the one reference a run can watch: test actions sit
-- in the run's own layer, which the account walk a merge goes through does not see.
RegisterTest("Switches tab: deleting can merge into another switch", {
    description = "The delete dialog's [Merge Into...] opens a list of switches, and picking one merges into it",
    run = function()
        local MODES = Constants.SWITCH_MODES
        local LOSER, WINNER, READER = "$mergeloser", "$mergewinner", "$mergereader"

        local saved = {}
        for _, name in ipairs({ LOSER, WINNER, READER }) do
            saved[name] = DebindPrivate.Switches[name]
        end
        AddTeardown(function()
            Menu.GetManager():CloseMenus()
            StaticPopup_Hide("DEBIND_SWITCH_DELETE")
            for name, definition in pairs(saved) do
                DebindPrivate.Switches[name] = definition
            end
            if not InCombatLockdown() then
                DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, nil, true)
            end
        end)
        DebindPrivate.Switches[LOSER] = { mode = MODES.MANUAL }
        DebindPrivate.Switches[WINNER] = { mode = MODES.MANUAL, resetValue = true }
        DebindPrivate.Switches[READER] = { mode = MODES.EXPR, expr = format("[%s]", LOSER) }

        local panel = OpenSwitchesTab()
        local row = WaitUntil(function() return SwitchRow(panel, LOSER) end, 2)
        if not row then
            return Fail(format("%s did not stand in the list", LOSER))
        end
        row:Click()
        panel:OnDeleteClick()

        local _, dialog = StaticPopup_Visible("DEBIND_SWITCH_DELETE")
        if not dialog then
            return Fail("deleting brought up no dialog of ours")
        end
        if not dialog:GetButton(2):IsEnabled() then
            return Fail("there are other switches and [Merge Into...] is dark")
        end
        dialog:GetButton(2):Click()

        local menu = Menu.GetManager():GetOpenMenu()
        if not menu then
            return Fail("[Merge Into...] opened no list")
        end
        local item
        menu:EnumerateElementDescriptions(function(_, description)
            if MenuUtil.GetElementText(description) == WINNER then
                item = description
            end
        end)
        if not item then
            return Fail(format("%s is not in the list", WINNER))
        end
        item:Pick(MenuInputContext.MouseButton, "LeftButton")

        if DebindPrivate.Switches[LOSER] then
            return Fail("picked a switch and the deleted one is still there")
        end
        if not DebindPrivate.Switches[WINNER] then
            return Fail("the switch merged into is gone")
        end
        local expr = DebindPrivate.Switches[READER].expr
        if expr ~= format("[%s]", WINNER) then
            return Fail(format("another switch's expression is %s", tostring(expr)))
        end
        return Pass(format("%s -> %s", LOSER, WINNER))
    end,
})
