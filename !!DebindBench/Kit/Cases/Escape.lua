local _, Bench = ...
local Kit = Bench.Kit

local Constants, DebindUI
Kit.OnDebind(function(private)
    Constants, DebindUI = private.Constants, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local PanelID = Kit.PanelID
local AddTeardown = Kit.AddTeardown
local PressEscape = Kit.PressEscape
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local TypeInto = Kit.TypeInto

--- One rung of the ladder: what stands over the main window, ESC by ESC, and the main window last.
--- Answers a failure, or nil.
local function WalkDown(name, steps)
    for i, step in ipairs(steps) do
        PressEscape()
        if step.frame:IsShown() then
            return format("[%s] ESC number %d did not close %s", name, i, step.name)
        end
        -- **The window closing here is the bug this holds off**: what is still above it would be
        -- left standing over nothing.
        if not DebindFrame:IsShown() then
            return format("[%s] the ESC that should have closed %s closed the window", name, step.name)
        end
        -- One rung at a time. Taking one whose turn has not come makes a single press remove two.
        for j = i + 1, #steps do
            if not steps[j].frame:IsShown() then
                return format("[%s] the ESC that closes %s took %s with it", name, step.name, steps[j].name)
            end
        end
    end
    -- **The window closes only after the rest.** Without this, the walk above is explained just as
    -- well by "ESC does nothing".
    PressEscape()
    if DebindFrame:IsShown() then
        return format("[%s] everything above it closed and the window does not close on ESC", name)
    end
    return nil
end

--- **One press is one rung, and everything registered in `UISpecialFrames` goes down together.**
--- The window, the sharing dialogs and the help are all in that table, so the sweep behind one
--- ESCAPE hides them all at once; what puts the rest back and closes exactly one is the pair
--- `DebindDialogMixin:OnDialogHide` and `DebindFrameMixin:OnHide`. Break either and one press takes
--- a dialog and the window together, or leaves a dialog standing over nothing.
---
--- The order is the half that cannot be read off one dialog: the sharing dialogs can stand at once,
--- since the copy dialog outlives the tab it came from on purpose (`DebindStoragePanelMixin:OnHide`).
---
--- `PressEscape` is why this is not a real key press; its comment carries that.
RegisterTest("Escape: what stands over the window closes first, one at a time", {
    description = "ESC closes the sharing dialogs one at a time, then the help, then the macro editor's popup and the editor (keeping the body), each before the window",
    run = function()
        -- A frame apart from the `closeAt` the previous case's teardown left (`PressEscape`).
        coroutine.yield(0)

        DebindFrame:Show()
        AddTeardown(function()
            DebindCopyFrame.Output.EditBox:ClearFocus()
            DebindPasteFrame.Input.EditBox:ClearFocus()
            DebindAddFrame:CloseDialog()
            DebindPasteFrame:CloseDialog()
            DebindCopyFrame:CloseDialog()
            DebindFrame:CloseWindow()
        end)

        -- All three are stood up. **The add dialog is a top-level frame**, so a missing rung does
        -- not just take two at once: the window goes and the dialog stays up over nothing.
        DebindCopyFrame:ShowText("DEBIND-TEST")
        DebindPasteFrame:Open()
        DebindAddFrame:Open({ fromClique = true, hasSpecs = true })

        local steps = {
            { frame = DebindAddFrame,   name = "the add dialog" },
            { frame = DebindPasteFrame, name = "the paste dialog" },
            { frame = DebindCopyFrame,  name = "the copy dialog" },
        }
        for _, step in ipairs(steps) do
            if not step.frame:IsShown() then
                return Fail(format("could not even stand %s up", step.name))
            end
        end
        local failure = WalkDown("sharing", steps)
        if failure then return Fail(failure) end

        -- The help over the window.
        coroutine.yield(0)
        DebindFrame:Show()
        AddTeardown(function() DebindMessageFrame:Hide() end)
        DebindUI.ShowHelp("ordering")
        if not DebindMessageFrame:IsShown() then
            return Fail("the help did not open")
        end
        failure = WalkDown("help", { { frame = DebindMessageFrame, name = "the help" } })
        if failure then return Fail(failure) end

        -- The macro editor and its name/icon popup over the window. **The ESC that closes the editor
        -- is one of the paths that save** (closing is what saves), so the body typed has to be kept.
        coroutine.yield(0)
        DebindFrame:Show()
        AddTeardown(function()
            DebindIconSelectorFrame:Hide()
            DebindMacroFrame:Hide()
        end)
        local action = InsertAction({ type = Constants.MACROTEXT, value = "/say one",
            name = "Escape test", icon = 134400, key = "CTRL-ALT-F11" })
        ApplyBindings()
        DebindMacroFrame:Open(action)
        if not TypeInto(DebindMacroFrame.Editor.ScrollFrame.EditBox, "/say two") then
            return Fail("the macro edit box has no OnTextChanged on it")
        end
        DebindMacroFrame:EditNameIcon_OnClick()
        if not DebindIconSelectorFrame:IsShown() then
            return Fail("the name/icon popup did not open")
        end
        failure = WalkDown("macro editor", {
            { frame = DebindIconSelectorFrame, name = "the name/icon popup" },
            { frame = DebindMacroFrame,        name = "the macro editor" },
        })
        if failure then return Fail(failure) end
        if action.value ~= "/say two" then
            return Fail(format("the editor closed by ESC and the body was not kept: %q", action.value))
        end

        return Pass("add, paste, copy; the help; the popup and the editor, body kept; the window last each time")
    end,
})

--- **Being in `UISpecialFrames` costs the window every close it did not ask for.** That table is
--- not an ESCAPE-only net: `ShowUIPanel` goes through `CloseWindows` too, so opening the spellbook
--- with P sweeps this window out -- and the spellbook is the very thing a reader opens to drag a
--- spell in here. What holds that off is `DebindFrameMixin:OnHide` recognising an unmarked close
--- and putting the window straight back.
---
--- **The sweep, not `ShowUIPanel`.** Opening a real panel would measure the panel manager and take
--- whatever else the reader had up; the bare `Hide` is the one thing `CloseSpecialWindows` does to
--- this frame.
---
--- Both halves are here because either alone passes for the wrong reason: a window that comes back
--- from everything can never be closed, and one that stays down is the bug.
RegisterTest("Escape: a close the window did not ask for is undone", {
    description = "Opening a panel sweeps UISpecialFrames; the window comes back, and its own close still closes",
    run = function()
        -- A frame apart from the `closeAt` the previous case's teardown left (`PressEscape`).
        coroutine.yield(0)

        DebindFrame:Show()
        AddTeardown(function()
            DebindPasteFrame:CloseDialog()
            DebindFrame:CloseWindow()
        end)

        -- **What the sweep must not take with it.** Every descendant's `OnHide` fires on it, so any
        -- of them treating "hidden" as "the reader left" loses something for a keypress that was
        -- meant for the spellbook. Bind mode did (and `SetBindingMode(false)` is the commit path,
        -- so its undo list went too); the paste box did; the list scroll did.
        DebindFrame:ToggleBindMode()
        AddTeardown(function() DebindFrame:SetBindingMode(false) end)

        DebindFrame:Hide()
        if not DebindFrame:IsCapturingKey() then
            return Fail("the sweep ended bind mode, which throws away its undo list")
        end

        if not DebindFrame:IsShown() then
            return Fail("swept out by somebody else's CloseSpecialWindows and stayed down")
        end

        -- **A dialog is swept by the same call and comes back the same way**, and what it has to
        -- bring back with it is what the reader typed: the reset moved to `Open` for this
        -- (`DebindPasteFrameMixin:Open`).
        DebindPasteFrame:Open()
        DebindPasteFrame.Input.EditBox:SetText("DEBIND-TEST")
        DebindPasteFrame:Hide()
        if not DebindPasteFrame:IsShown() then
            return Fail("the paste dialog was swept out and stayed down")
        end
        if DebindPasteFrame.Input.EditBox:GetText() ~= "DEBIND-TEST" then
            return Fail("the paste dialog came back empty, so a sweep throws away what was typed")
        end
        -- **The tab it belongs to is a second way to lose it.** `DebindStoragePanelMixin:OnHide`
        -- drops the paste box, and that script runs for a sweep as well, so the drop had to move
        -- to the two moments that mean it. Leaving the tab is one of them; this checks the other
        -- side of that move.
        DebindFrame:SelectPanel(PanelID("StoragePanel"))
        AddTeardown(function() DebindFrame:SelectPanel(PanelID("OverviewPanel")) end)
        DebindFrame:Hide()
        if DebindPasteFrame.Input.EditBox:GetText() ~= "DEBIND-TEST" then
            return Fail("a sweep with the Sharing tab up threw away what was typed")
        end

        -- The add dialog belongs to the tab the same way, and a sweep brings it back the same way.
        DebindAddFrame:Open({ fromClique = false })
        AddTeardown(function() DebindAddFrame:CloseDialog() end)
        DebindAddFrame:Hide()
        if not DebindAddFrame:IsShown() then
            return Fail("the add dialog was swept out and stayed down")
        end

        DebindFrame:SelectPanel(PanelID("OverviewPanel"))
        if DebindPasteFrame:IsShown() then
            return Fail("leaving the tab left the paste box up")
        end
        if DebindAddFrame:IsShown() then
            return Fail("leaving the tab left the add dialog up")
        end

        DebindPasteFrame.Input.EditBox:ClearFocus()
        DebindPasteFrame:CloseDialog()
        if DebindPasteFrame:IsShown() then
            return Fail("the dialog's own close did not close it")
        end

        DebindFrame:CloseWindow()
        if DebindFrame:IsShown() then
            return Fail("the window's own close did not close it")
        end

        return Pass("somebody else's close is undone, our own close stands")
    end,
})
