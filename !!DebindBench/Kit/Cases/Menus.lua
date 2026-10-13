local _, Bench = ...
local Kit = Bench.Kit

local Constants, LLL, DebindUI
Kit.OnDebind(function(private)
    Constants, LLL, DebindUI = private.Constants, private.L, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings

--- **Both answers in the window [Assign a key & Accept] opens are the reader deciding the key**
--- (2026-08-23, the owner), and
--- deciding the key is what accepting an arrival is (`DebindFrameMixin:SetActionKey`). The item that
--- opened it says so on its face, so pressing the button on the window it opened has to keep the
--- promise: [Unbind key] used to leave the arrival with no key **and** still waiting, which is
--- neither half of what the label said.
---
--- The menu's own [Unbind] is not this and does not accept - it is aimed at a row rather than opened
--- over a question, and one function serves both, so nothing but the flag tells them apart.
RegisterTest("Assign a key: unbinding from that window accepts too", {
    description = "[Unbind] in a window opened by [Assign a key & Accept] still accepts",
    run = function()
        local action = InsertAction({
            type = Constants.SPELL,
            value = 1,
            key = "SHIFT-Q",
            arrivalID = 1,
        })
        ApplyBindings()

        AddTeardown(function()
            Menu.GetManager():CloseMenus()
            DebindKeyCaptureFrame:Hide()
        end)

        DebindUI.BeginKeyCapture({ action })
        if not DebindKeyCaptureFrame:IsShown() then
            return Fail("the capture window did not come up")
        end
        if not DebindKeyCaptureFrame.UnbindButton:IsEnabled() then
            return Fail("it came carrying a real key and [Unbind] is dark")
        end

        -- Exactly what that button does: it hands the answer over as nil.
        DebindKeyCaptureFrame:Commit(nil)

        if action.key ~= nil then
            return Fail(format("the key did not come off: %s", tostring(action.key)))
        end
        if action.arrivalID ~= nil then
            return Fail(format("it was not accepted, the badge is still %s",
                tostring(action.arrivalID)))
        end

        return Pass("the key came off and the badge came off with it")
    end,
})

--- The mode's own way in. **Four things have to line up for one press, and three of them are silent
--- when they do not**: the widget key the frame reaches for (`BindModePortrait` -- a wrong one is a
--- nil index, but only when someone presses it), the XML `OnClick`, the keyboard staying off this
--- button (it holds one from birth, and the mode's keys belong to the row under the cursor), and
--- the lit ring that is the only thing on screen saying selecting and the menu have stopped.
---
--- All four moved on the same day the toggle became a portrait: it used to be a labelled button
--- above the left column, wearing a square silver texture and carrying its state in its text.
---
--- **This does not measure what `RegisterForClicks` receives.** `Click()` reaches `OnClick`
--- whatever the registration says (the same limit the key group popup test writes down).
RegisterTest("Bind mode: the portrait toggle turns the mode on and off", {
    description = "The toggle on the portrait row turns the mode on, and the keyboard and the lit state follow",
    run = function()
        -- The window has to be up. The portrait builds itself on its first `OnShow`
        -- (`DebindPortraitMixin`), and before that neither the tooltip fields nor the textures are on it.
        DebindFrame:Show()
        AddTeardown(function()
            DebindFrame:SetBindingMode(false)
            DebindFrame:CloseWindow()
        end)

        local toggle = DebindFrame.OverviewPanel.PortraitRow.BindModePortrait
        if not toggle then
            return Fail("no BindModePortrait, has the parentKey in the XML changed")
        end
        if DebindFrame:IsCapturingKey() then
            return Fail("the mode was on from the start")
        end

        toggle:Click()

        if not DebindFrame:IsCapturingKey() then
            return Fail("pressed it and the mode did not come on")
        end
        -- **The keyboard is not this button's, on or off.** It belongs to the row under the cursor
        -- while the mode is on (`DebindLayerRowMixin:Update`), because a key pressed off a row has no
        -- row to land on and eating it there costs the reader every key in the game. This button
        -- holds the keyboard from the moment it is built, so the assertion is that it was taken
        -- away and stays away (`DebindUI.xml`).
        if toggle:IsKeyboardEnabled() then
            return Fail("the mode is on and this button is eating the keys instead of the row")
        end
        -- The lit state is the border (`SetSelectedState`): the colour comes back and the dark plate
        -- over it goes down.
        if toggle.Frame:IsDesaturated() or toggle.UnselectedFrame:IsShown() then
            return Fail("it is on and the border is still in its dark shape")
        end
        if toggle.TooltipTitle ~= LLL["BIND_MODE_STOP"] then
            return Fail(format("the tooltip title did not change: %s", tostring(toggle.TooltipTitle)))
        end

        toggle:Click()

        if DebindFrame:IsCapturingKey() then
            return Fail("pressed again and the mode did not go off")
        end
        if toggle:IsKeyboardEnabled() then
            return Fail("the mode is off and this button is listening to the keyboard again")
        end
        if not toggle.Frame:IsDesaturated() or not toggle.UnselectedFrame:IsShown() then
            return Fail("it is off and the lit state is still on it")
        end
        if toggle.TooltipTitle ~= LLL["BIND_MODE"] or toggle.TooltipText ~= LLL["BIND_MODE_DESC"] then
            return Fail(format("the tooltip did not come back: %s / %s",
                tostring(toggle.TooltipTitle), tostring(toggle.TooltipText)))
        end

        return Pass("one toggle moved the mode, the border and the tooltip, and left the keyboard alone")
    end,
})
