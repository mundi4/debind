local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, DebindUI
Kit.OnDebind(function(private)
    DebindPrivate, DebindUI = private, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local GetTestLayer = Kit.GetTestLayer
local GetOffSpecLayer = Kit.GetOffSpecLayer
local UseOffSpecLayer = Kit.UseOffSpecLayer

-----------------------------------------------------------
-- Test Cases: The spell picker's two modes and its own button
--
-- **None of this is reachable headless.** `SpellPicker.lua` and the icon selector are not in
-- `tests/run.lua`'s load list: every one of these questions is about a frame - which layer a popup
-- three windows deep finally inserts into, and what the window does to a button in the one under it.
-----------------------------------------------------------

RegisterTest("Spell picker: where a new custom macro lands", {
    description = "Left click puts the new macro in the open tab; a tab named on the right-click menu gets it instead",
    run = function()
        DebindFrame:Show()
        AddTeardown(function()
            DebindIconSelectorFrame:Hide()
            DebindMacroFrame:Hide()
            DebindSpellPickerFrame:Hide()
            DebindFrame:CloseWindow()
        end)

        local openLayerID = DebindUI.GetLayerID()
        local destLayerID
        for _, tabInfo in ipairs(DebindPrivate.ActionMenu.GetTabList()) do
            if tabInfo.layerID ~= openLayerID then
                destLayerID = tabInfo.layerID
                break
            end
        end
        if not destLayerID then
            return Fail("setup: only one layer in the tab list, so there is no other tab to name")
        end

        -- **Both destinations are turned to test layers.** This path goes as far as the real `Insert`, so
        -- otherwise two macros stay in the reader's profile.
        UseOffSpecLayer()
        local named = GetOffSpecLayer()
        local open = GetTestLayer()
        local realGetProfileLayer = DebindPrivate.GetProfileLayer
        DebindPrivate.GetProfileLayer = function(layerID)
            if layerID == openLayerID then
                return open
            elseif layerID == destLayerID then
                return named
            end
            return realGetProfileLayer(layerID)
        end
        AddTeardown(function() DebindPrivate.GetProfileLayer = realGetProfileLayer end)

        -- **As far as the body editor.** That hand-off is a callback the button gives (`InitializeNewMacroButton`),
        -- and only the path naming a tab makes `AddNewAction` move the window, where that callback can be lost.
        local opened
        local function MakeMacro(name, layerID)
            opened = nil
            DebindIconSelectorFrame:OpenForNewMacro(function(elementData)
                opened = elementData
                DebindMacroFrame:Open(elementData.action)
            end, layerID)
            if not DebindIconSelectorFrame:IsShown() then
                return "the icon selector did not open"
            end
            DebindIconSelectorFrame.BorderBox.IconSelectorEditBox:SetText(name)
            DebindIconSelectorFrame:OkayButton_OnClick()
            return nil
        end

        local function Holds(layer, name)
            for _, action in ipairs(layer.actions) do
                if action.name == name then
                    return true
                end
            end
            return false
        end

        -- **The open tab goes first.** Naming a tab moves the window to that tab
        -- (`AddNewAction`'s `GoToAction`), so the other order makes "the open tab" the destination already.
        local err = MakeMacro("Picker open tab", nil)
        if err then
            return Fail("setup: " .. err)
        end
        if not Holds(open, "Picker open tab") then
            return Fail("left click did not put the macro in the open tab's layer")
        end
        if Holds(named, "Picker open tab") then
            return Fail("left click put the macro in the other tab")
        end
        if not opened or not DebindMacroFrame:IsShown() then
            return Fail("the body editor did not follow the open tab's macro")
        end

        err = MakeMacro("Picker named tab", destLayerID)
        if err then
            return Fail("setup: " .. err)
        end
        if not Holds(named, "Picker named tab") then
            return Fail("the named tab's layer did not get the macro")
        end
        if Holds(open, "Picker named tab") then
            return Fail("naming a tab still put the macro in the tab that was open")
        end
        if not opened or not DebindMacroFrame:IsShown() then
            return Fail("naming a tab left the macro without its body editor")
        end

        return Pass("left click landed in the open tab, the named tab got its own, and both reached the editor")
    end,
})
