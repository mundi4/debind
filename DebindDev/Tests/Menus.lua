local _, Dev = ...

local DebindPrivate, Constants, LLL, DebindUI
Dev.OnDebindLoaded(function(private)
    DebindPrivate, Constants, LLL, DebindUI = private, private.Constants, private.L, private.DebindUI
end)

local RegisterTest = Dev.RegisterTest
local Pass = Dev.Pass
local Fail = Dev.Fail
local AddTeardown = Dev.AddTeardown
local GetTestLayer = Dev.GetTestLayer
local InsertAction = Dev.InsertAction
local ApplyBindings = Dev.ApplyBindings

--- The entry that opens the same window stands on a row too, and **there it must carry that row
--- alone**. It reads the same as the heading's (both say [Assign a key]), so the eye cannot tell
--- them apart, and getting it wrong is quiet: the window opens and takes a key either way.
---
--- **What this does not measure:** whether a right-click reaches the menu. "Key group: the heading's
--- right-click arms the whole group" measures that, and measuring it here would need a row frame
--- that came out of the scroll box
--- (`DebindOrderLineMixin` reads `GetElementData`, so a hand-made frame cannot open it). So the
--- menu generator runs on a real menu frame and the click is skipped.
RegisterTest("Assign a key: a row's item takes that row alone", {
    description = "[Assign a key] on an overview row's menu opens a capture window carrying that row alone",
    run = function()
        local NAME = "Row assign key"
        local KEY = "CTRL-ALT-F9"

        -- **Two on one key.** Whether only one is carried is the whole of this test, so there has
        -- to be something beside it to measure against.
        local first = InsertAction({ type = Constants.SPELL, value = 1, key = KEY, combat = true })
        InsertAction({ type = Constants.SPELL, value = 2, key = KEY, stealth = true })
        ApplyBindings()

        AddTeardown(function()
            Menu.GetManager():CloseMenus()
            DebindKeyCaptureFrame:Hide()
        end)

        MenuUtil.CreateContextMenu(UIParent, DebindUI.SetupActionDropdownMenu,
            { actions = { first }, inOrderList = true })
        local menu = Menu.GetManager():GetOpenMenu()
        if not menu then
            return Fail(NAME, "the menu did not come up")
        end

        -- Found by its wording here. This menu has several selectable entries (the two ordering
        -- ones), so it cannot be found as "the only one" the way the heading's is.
        local item
        menu:EnumerateElementDescriptions(function(_, description)
            if MenuUtil.GetElementText(description) == LLL["ACTION_SET_KEY"] then
                item = description
            end
        end)
        if not item then
            return Fail(NAME, format("no [%s] entry", LLL["ACTION_SET_KEY"]))
        end

        item:Pick(MenuInputContext.MouseButton, "LeftButton")

        if not DebindKeyCaptureFrame:IsShown() then
            return Fail(NAME, "pressed the entry and no capture window came up")
        end

        local armed = DebindKeyCaptureFrame.actions or {}
        if #armed ~= 1 or armed[1] ~= first then
            return Fail(NAME, format("what it aims at is not this row alone: %d", #armed))
        end

        return Pass(NAME, "one row alone was carried")
    end,
})

--- **Both answers in that window are the reader deciding the key** (2026-08-23, the owner), and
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
        local NAME = "Imported row unbind accepts"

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
            return Fail(NAME, "the capture window did not come up")
        end
        if not DebindKeyCaptureFrame.UnbindButton:IsEnabled() then
            return Fail(NAME, "it came carrying a real key and [Unbind] is dark")
        end

        -- Exactly what that button does: it hands the answer over as nil.
        DebindKeyCaptureFrame:Commit(nil)

        if action.key ~= nil then
            return Fail(NAME, format("the key did not come off: %s", tostring(action.key)))
        end
        if action.arrivalID ~= nil then
            return Fail(NAME, format("it was not accepted, the badge is still %s",
                tostring(action.arrivalID)))
        end

        return Pass(NAME, "the key came off and the badge came off with it")
    end,
})

--- **Needs the window.** The selection lives in `DebindUI.lua` beside the list it is drawn over, and
--- the rebuild after a key change is what folded it onto one row.
RegisterTest("Bulk key change: a selection of several stays selected", {
    description = "Taking the key off two picked rows leaves both picked; the same change sent from outside the selection still folds onto one",
    run = function()
        local NAME = "Selection after key change"

        local first = InsertAction({ type = Constants.SPELL, value = 1, key = "CTRL-ALT-F7" })
        local second = InsertAction({ type = Constants.SPELL, value = 2, key = "CTRL-ALT-F8" })
        local third = InsertAction({ type = Constants.SPELL, value = 3 })
        ApplyBindings()

        -- **The list draws the open tab's layer, and the run does not isolate that lookup.** The setup
        -- below checks the planted rows through that list, so the test layer has to be what the open
        -- tab shows.
        local realGetProfileLayer = DebindPrivate.GetProfileLayer
        DebindPrivate.GetProfileLayer = function(layerID)
            if layerID == DebindUI.GetLayerID() then
                return GetTestLayer()
            end
            return realGetProfileLayer(layerID)
        end
        AddTeardown(function() DebindPrivate.GetProfileLayer = realGetProfileLayer end)

        DebindFrame:Show()
        AddTeardown(function() DebindFrame:CloseWindow() end)
        DebindLayerPanel:Refresh(true)

        for _, action in ipairs({ first, second, third }) do
            if not DebindLayerPanel:FindElementDataByActionInfo(action) then
                return Fail(NAME, "setup: a planted row is not in the list, is a search term or filter on")
            end
        end

        DebindLayerPanel:SetSelectedAction(first)
        DebindLayerPanel:ToggleActionSelected(second)
        if DebindFrame:GetSelectionCount() ~= 2 then
            return Fail(NAME, format("setup: %d picked", DebindFrame:GetSelectionCount()))
        end

        DebindUI.UnbindActions({ first, second })
        if DebindFrame:GetSelectionCount() ~= 2
                or not DebindFrame:IsActionSelected(first) or not DebindFrame:IsActionSelected(second) then
            return Fail(NAME, format("after unbinding the picked two, %d picked", DebindFrame:GetSelectionCount()))
        end

        -- **The other half.** A set that was not the selection has no selection to keep.
        first.key, second.key = "CTRL-ALT-F7", "CTRL-ALT-F8"
        ApplyBindings()
        DebindLayerPanel:SetSelectedAction(third)
        DebindUI.UnbindActions({ first, second })
        if DebindFrame:GetSelectionCount() ~= 1 then
            return Fail(NAME, format("a set sent from outside the selection left %d picked",
                DebindFrame:GetSelectionCount()))
        end

        return Pass(NAME, "the picked two stayed picked, and an unpicked set folded onto one")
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
        local NAME = "Bind mode toggle"

        -- The window has to be up. The portrait builds itself on its first `OnShow`
        -- (`DebindPortraitMixin`), and before that neither the tooltip fields nor the textures are on it.
        DebindFrame:Show()
        AddTeardown(function()
            DebindFrame:SetBindingMode(false)
            DebindFrame:CloseWindow()
        end)

        local toggle = DebindFrame.OverviewPanel.PortraitRow.BindModePortrait
        if not toggle then
            return Fail(NAME, "no BindModePortrait, has the parentKey in the XML changed")
        end
        if DebindFrame:IsCapturingKey() then
            return Fail(NAME, "the mode was on from the start")
        end

        toggle:Click()

        if not DebindFrame:IsCapturingKey() then
            return Fail(NAME, "pressed it and the mode did not come on")
        end
        -- **The keyboard is not this button's, on or off.** It belongs to the row under the cursor
        -- while the mode is on (`DebindLayerRowMixin:Update`), because a key pressed off a row has no
        -- row to land on and eating it there costs the reader every key in the game. This button
        -- holds the keyboard from the moment it is built, so the assertion is that it was taken
        -- away and stays away (`DebindUI.xml`).
        if toggle:IsKeyboardEnabled() then
            return Fail(NAME, "the mode is on and this button is eating the keys instead of the row")
        end
        -- The lit state is the border (`SetSelectedState`): the colour comes back and the dark plate
        -- over it goes down.
        if toggle.Frame:IsDesaturated() or toggle.UnselectedFrame:IsShown() then
            return Fail(NAME, "it is on and the border is still in its dark shape")
        end
        if toggle.TooltipTitle ~= LLL["BIND_MODE_STOP"] then
            return Fail(NAME, format("the tooltip title did not change: %s", tostring(toggle.TooltipTitle)))
        end

        toggle:Click()

        if DebindFrame:IsCapturingKey() then
            return Fail(NAME, "pressed again and the mode did not go off")
        end
        if toggle:IsKeyboardEnabled() then
            return Fail(NAME, "the mode is off and this button is listening to the keyboard again")
        end
        if not toggle.Frame:IsDesaturated() or not toggle.UnselectedFrame:IsShown() then
            return Fail(NAME, "it is off and the lit state is still on it")
        end
        if toggle.TooltipTitle ~= LLL["BIND_MODE"] or toggle.TooltipText ~= LLL["BIND_MODE_DESC"] then
            return Fail(NAME, format("the tooltip did not come back: %s / %s",
                tostring(toggle.TooltipTitle), tostring(toggle.TooltipText)))
        end

        return Pass(NAME, "one toggle moved the mode, the border and the tooltip, and left the keyboard alone")
    end,
})
