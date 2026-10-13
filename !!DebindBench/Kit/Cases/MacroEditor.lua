local _, Bench = ...
local Kit = Bench.Kit

local Constants, LLL
Kit.OnDebind(function(private)
    Constants, LLL = private.Constants, private.L
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local TypeInto = Kit.TypeInto

-----------------------------------------------------------
-- Test Cases: The macro editor commits by closing and by nothing else
--
-- **The one rule this window has**, and the only layer that can see it: the body reaches the
-- profile when the window hides, from every path that hides it, and no path writes it while the
-- window is up. Everything else here hangs off that -- [Cancel] can promise to put the body back
-- only because nothing moved it, and there is no [Save] because a button saying so would describe
-- the opposite of what happens.
--
-- Nothing below reads the field it is about to assert on. What it checks is `action.value`, which
-- is what the profile keeps and what the next build reads.
-----------------------------------------------------------

--- Shows the window, plants one macrotext action and opens the editor on it. Putting things back is
--- the runner's job.
---
--- **An icon goes in.** An action with no icon is a shape this addon cannot make ([New Custom
--- Macro] goes through the icon selector), and on one of those the name/icon popup opens blank.
local function OpenMacroEditor(body, cancelFunc)
    DebindFrame:Show()
    AddTeardown(function()
        DebindIconSelectorFrame:Hide()
        DebindMacroFrame:Hide()
        DebindFrame:CloseWindow()
    end)

    local action = InsertAction({ type = Constants.MACROTEXT, value = body,
        name = "Macro editor test", icon = 134400, key = "CTRL-ALT-F11" })
    ApplyBindings()

    DebindMacroFrame:Open(action, cancelFunc)
    return action, DebindMacroFrame.Editor.ScrollFrame.EditBox
end

--- **What this test protects is edit mode, not the icon list.**
---
--- Blizzard's `IconDataProvider` has the file-local `BaseIconFilenames` **built by whoever uses it
--- first and released by whoever puts it down last.** Stepping into that place makes Debind the
--- owner of that variable, and edit mode reads its value on the way in to pull a sample aura icon
--- (`GetSampleAuraIcon` -> `GetNumIcons` in `EditModeAuraDataProvider.lua`). That single read taints
--- the whole execution that enters edit mode, and the same execution goes on to update the party
--- health bars and is stopped at a secret comparison. In a session that had opened the name/icon
--- window once, the party health bars died every time edit mode was entered.
---
--- **That symptom is not something even an in-game test can measure**: taint is invisible from Lua,
--- and a test cannot press its way into edit mode. So what is measured is the **structure** that
--- produces the cause. It fails if our provider is Blizzard's own.
RegisterTest("Icon picker: the icon list is ours, not Blizzard's shared one", {
    description = "We neither create nor release Blizzard's shared IconDataProvider",
    run = function()
        DebindFrame:Show()
        AddTeardown(function()
            DebindIconSelectorFrame:Hide()
            DebindFrame:CloseWindow()
        end)

        local provider = DebindFrame:RefreshIconDataProvider()
        if not provider then
            return Fail("no provider")
        end

        -- Both the side that builds the list and the side that releases it have to be ours.
        if provider.GetNumIcons == IconDataProviderMixin.GetNumIcons then
            return Fail("GetNumIcons is Blizzard's, it reads the shared BaseIconFilenames")
        end
        if provider.Release == IconDataProviderMixin.Release then
            return Fail("Release is Blizzard's, it releases the shared BaseIconFilenames")
        end

        -- And the list still has to stand: one question mark, the spell book, and the base list.
        local numIcons = provider:GetNumIcons()
        if numIcons < 2 then
            return Fail(format("only %d icons, the list was never filled", numIcons))
        end

        local questionMark = provider:GetIconByIndex(1)
        if questionMark ~= [[INTERFACE\ICONS\INV_MISC_QUESTIONMARK]] then
            return Fail(format("slot 1 is not the question mark: %s", tostring(questionMark)))
        end

        -- A real icon has to come back for every slot including the last. Set the boundary wrong and
        -- this is where nil appears.
        local last = provider:GetIconByIndex(numIcons)
        if last == nil then
            return Fail(format("the last slot (%d) is empty, the per-type list boundary is out of step", numIcons))
        end

        -- Getting it back. The same icon can appear more than once, so this compares icons rather
        -- than indices.
        local found = provider:GetIndexOfIcon(last)
        if not found or provider:GetIconByIndex(found) ~= last then
            return Fail(format("GetIndexOfIcon cannot find %s", tostring(last)))
        end

        return Pass(format("our provider, %d icons", numIcons))
    end,
})

RegisterTest("Macro editor: the body reaches the profile when the window closes", {
    description = "Closing is what saves; a trip through the name/icon popup does not",
    run = function()
        local action, box = OpenMacroEditor("/say one")
        if not DebindMacroFrame:IsShown() then
            return Fail("it did not open")
        end
        if box:GetText() ~= "/say one" then
            return Fail(format("the body did not come up: %q", box:GetText()))
        end

        if not TypeInto(box, "/say two") then
            return Fail("the edit box has no OnTextChanged on it")
        end
        if action.value ~= "/say one" then
            return Fail("it saved while typing, the profile moved with the window still open")
        end

        -- A trip out to the name/icon editor and back. The default macro window saves at this point
        -- and we do not: saving would push the place [Cancel] returns to along, over an outing that
        -- never touched the body.
        DebindMacroFrame:EditNameIcon_OnClick()
        if not DebindIconSelectorFrame:IsShown() then
            return Fail("the name/icon popup did not open")
        end
        if action.value ~= "/say one" then
            return Fail(format("opening the popup saved: %q", action.value))
        end

        DebindIconSelectorFrame:Close(true)
        if not DebindMacroFrame:IsShown() then
            return Fail("the popup closing took the editor with it")
        end
        if box:GetText() ~= "/say two" then
            return Fail(format("the body changed while we were away: %q", box:GetText()))
        end

        -- [Close]. This button does nothing but close the window, and the closing is what saves.
        DebindMacroFrame.Editor.CloseButton:Click()
        if DebindMacroFrame:IsShown() then
            return Fail("pressed [Close] and it did not close")
        end
        if action.value ~= "/say two" then
            return Fail(format("it closed and nothing was saved: %q", action.value))
        end

        return Pass("the trip to the popup wrote nothing, the closing wrote")
    end,
})

RegisterTest("Macro editor: [Cancel] gives the conversion its action back", {
    description = "Opened by a conversion, the label reads [Cancel] and pressing it runs the function that undoes it",
    run = function()
        local reverted = false
        local action, box = OpenMacroEditor("/cast Fireball", function() reverted = true end)
        local button = DebindMacroFrame.Editor.RevertButton

        if button:GetText() ~= LLL["MACROFRAME_CANCEL"] then
            return Fail(format("the label is not [Cancel]: %q", tostring(button:GetText())))
        end
        -- What there is to revert is a conversion that already happened, so it has to be lit even
        -- with nothing typed.
        if not button:IsEnabled() then
            return Fail("opened by a conversion and the button is dark")
        end
        if not DebindMacroFrame.macroCancelFunc then
            return Fail("no cancelFunc on it, did Refresh clear it with nobody putting it back")
        end

        TypeInto(box, "/cast Frostbolt")
        button:Click()

        if not reverted then
            return Fail("pressed it and the function that puts it back never ran")
        end
        -- The body just thrown away must not be saved back over the reverted action.
        if action.value ~= "/cast Fireball" then
            return Fail(format("the body that was thrown away got saved: %q", action.value))
        end

        return Pass("[Cancel] stood, pressing it put things back, and the body did not leak")
    end,
})

-- **The filter takes the row out of the set, and a selection that changed closes the windows
-- standing on an action** (`PruneSelectionToBinFilter` -> `CommitSelection`). The rebuild itself
-- closes nothing over an undrawn row, which is why the trigger is the set and not the drawing
-- (`closing-the-windows-that-stand-on-an-action.md`).
RegisterTest("Macro editor: a row filtered out of the bin takes its editor with it", {
    description = "A row filtered out by the search closes its editor, and the body is saved",
    run = function()
        local action, box = OpenMacroEditor("/say one")
        local searchBox = DebindFrame.OverviewPanel.SearchBox
        -- The script runs here too. Without it, a search term survives the day this fails partway
        -- through and every test after it looks into an empty bin.
        AddTeardown(function() TypeInto(searchBox, "") end)

        TypeInto(box, "/say two")

        -- Text that cannot collide with this action's name. The search filters on the name.
        if not TypeInto(searchBox, "qqzzxx") then
            return Fail("the search box has no OnTextChanged on it")
        end

        if DebindMacroFrame:IsShown() then
            return Fail("the row was filtered out and the editor is still there")
        end
        if not DebindFrame:IsShown() then
            return Fail("the main window closed too")
        end
        if action.value ~= "/say two" then
            return Fail(format("it closed and nothing was saved: %q", action.value))
        end

        -- Clearing the search brings the row back. It does not bring the editor back: opening that
        -- is the user's move.
        TypeInto(searchBox, "")
        if DebindMacroFrame:IsShown() then
            return Fail("clearing the search opened the editor again on its own")
        end

        return Pass("closed as it was filtered out, the body was saved, and it did not come back on its own")
    end,
})
