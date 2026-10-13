local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants, DebindUI
Kit.OnDebind(function(private)
    DebindPrivate, Constants, DebindUI = private, private.Constants, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local GetTestLayer = Kit.GetTestLayer
local GetOffSpecLayer = Kit.GetOffSpecLayer
local InsertAction = Kit.InsertAction
local UseOffSpecLayer = Kit.UseOffSpecLayer
local ApplyBindings = Kit.ApplyBindings
local LeftRowOf = Kit.LeftRowOf
local OpenOverviewWithNothingPicked = Kit.OpenOverviewWithNothingPicked

-----------------------------------------------------------
-- Left column: picking across layers
--
-- **Needs the window.** The selection rule is `Selection.lua` and `tests/selection_spec.lua` asks
-- it; what is measured here is the window around it.
--
-- **What these cannot reach**: CTRL held by a hand. `OnClick` reads the client's own
-- `IsControlKeyDown`, and a test may not write over a client global, so the modifier branch is
-- driven through the function it calls. A row of the test layers cannot be hovered, pressed plainly
-- or right-clicked: each names the row's layer or opens its tab, and the test layers' ids name no
-- tab.
-----------------------------------------------------------

RegisterTest("Left column: a selection spans layers and outlives a tab switch", {
    description = "Two rows from two layers picked in the left column are both picked, both handed to the menu, and still picked after the side tab, the layer tab, Switches and back, and Settings and Back",
    run = function()
        local InsertOffSpec = UseOffSpecLayer()
        local mine = InsertAction({ type = Constants.SPELL, value = 1, key = "CTRL-ALT-F5" })
        local other = InsertOffSpec({ type = Constants.SPELL, value = 2, key = "CTRL-ALT-F6" })
        ApplyBindings()
        OpenOverviewWithNothingPicked()

        if not LeftRowOf(mine) or not LeftRowOf(other) then
            return Fail("setup: a planted row is not in the left column, is a search term or filter on")
        end

        DebindLayerPanel:ToggleActionSelected(mine)
        DebindLayerPanel:ToggleActionSelected(other)
        if DebindFrame:GetSelectionCount() ~= 2
                or not DebindFrame:IsActionSelected(mine) or not DebindFrame:IsActionSelected(other) then
            return Fail(format("%d picked after two rows from two layers", DebindFrame:GetSelectionCount()))
        end

        -- **What the menu is handed**, which is where a selection read out of one layer's list dropped
        -- the other layer's row without a word.
        local handed = DebindFrame:GetSelectedActions()
        if #handed ~= 2 then
            return Fail(format("the menu would be handed %d of 2", #handed))
        end

        -- Before the tab switch, so that its teardown runs after the tab is back and the side tab it
        -- clicks is one that tab shows.
        local checkedSideTab, otherSideTab
        for _, sideTab in ipairs(DebindFrame.LayerPanel.SideTabs) do
            if sideTab:IsShown() then
                if sideTab:GetChecked() then
                    checkedSideTab = sideTab
                elseif not otherSideTab then
                    otherSideTab = sideTab
                end
            end
        end
        if not checkedSideTab or not otherSideTab then
            return Fail("setup: no second side tab is shown to switch to")
        end
        AddTeardown(function() checkedSideTab:Click() end)
        otherSideTab:Click()
        if DebindFrame:GetSelectionCount() ~= 2 then
            return Fail(format("switching the side tab left %d picked", DebindFrame:GetSelectionCount()))
        end

        local tab = DebindFrame.LayerPanel.selectedTab
        AddTeardown(function() DebindFrame:SetTab(tab) end)
        DebindFrame:SetTab(tab == 1 and 2 or 1)
        if DebindFrame:GetSelectionCount() ~= 2 then
            return Fail(format("switching the tab left %d picked", DebindFrame:GetSelectionCount()))
        end

        AddTeardown(function() DebindFrame.OverviewTab:Click() end)
        DebindFrame.SwitchesTab:Click()
        DebindFrame.OverviewTab:Click()
        if DebindFrame:GetSelectionCount() ~= 2 then
            return Fail(format("Switches and back left %d picked", DebindFrame:GetSelectionCount()))
        end

        -- The gear's second press is the settings panel's Back (`LeaveSettings`).
        local gear = DebindFrame.OptionsButton
        local gearScript = gear:GetScript("OnMouseUp")
        if not gearScript then
            return Fail("the gear has no OnMouseUp, so the XML wiring is gone")
        end
        gearScript(gear, "LeftButton", true)
        if not DebindFrame.SettingsPanel:IsShown() then
            return Fail("setup: the gear did not open the settings tab")
        end
        gearScript(gear, "LeftButton", true)
        if not DebindFrame.OverviewPanel:IsShown() then
            return Fail("setup: Back did not return to the overview")
        end
        if DebindFrame:GetSelectionCount() ~= 2 then
            return Fail(format("Settings and Back left %d picked", DebindFrame:GetSelectionCount()))
        end

        DebindLayerPanel:ToggleActionSelected(other)
        if DebindFrame:GetSelectionCount() ~= 1 or DebindFrame:IsActionSelected(other) then
            return Fail("CTRL on a picked row of another layer did not take it out")
        end

        return Pass("two layers picked, handed over whole, kept across every tab")
    end,
})

RegisterTest("Move: a moved action is the same action, still picked", {
    description = "Moving a picked action to another layer puts that same table in the destination, and the selection still holds it",
    run = function()
        local mine = InsertAction({ type = Constants.SPELL, value = 1, key = "CTRL-ALT-F5" })
        UseOffSpecLayer()
        local destination = GetOffSpecLayer()
        ApplyBindings()

        -- `MoveAction` finds both layers by id, and the test layers' ids are in no profile.
        local realGetProfileLayer = DebindPrivate.GetProfileLayer
        DebindPrivate.GetProfileLayer = function(layerID)
            if layerID == GetTestLayer().layerID then
                return GetTestLayer()
            elseif layerID == destination.layerID then
                return destination
            end
            return realGetProfileLayer(layerID)
        end
        AddTeardown(function() DebindPrivate.GetProfileLayer = realGetProfileLayer end)

        OpenOverviewWithNothingPicked()
        DebindLayerPanel:ToggleActionSelected(mine)

        DebindUI.MoveActions({ mine }, destination.layerID, false)

        local layerID = DebindPrivate.FindLayerID(mine)
        if layerID ~= destination.layerID then
            return Fail(format("the picked table is in layer %s after the move, not the destination",
                tostring(layerID)))
        end
        if DebindFrame:GetSelectionCount() ~= 1 or not DebindFrame:IsActionSelected(mine) then
            return Fail(format("%d picked after the move", DebindFrame:GetSelectionCount()))
        end

        return Pass("the same table moved and stayed picked")
    end,
})
