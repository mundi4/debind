local _, Bench = ...
local Kit = Bench.Kit

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

--- The new window (`DebindUI`), loaded and toggled by `/deb` in a development build. The headless
--- specs stop at the model with a recording subscriber; what is held here is the frame side: `Apply`,
--- the close button, `OnHide` telling ESC from another window's sweep of `UISpecialFrames`, and the
--- client showing and hiding the lists that subscribe in their own `OnShow`.

local function ToggleV2()
    SlashCmdList["DEBIND"]("")
end

--- The parts of DebindUI this file reads (`Overview`, `ItemList`, `Settings`), which DebindUI hands the bench as it
--- loads (`DebindUI/DebindBench.lua`): asked after the window has been opened, which is what loads it.
local function UIParts()
    return Bench.debindUI or error("the bench was handed nothing of DebindUI", 0)
end

--- The store runs what is sent to it on a later frame (`Frames/Tick.lua`), so a case lets the queue
--- drain before it reads the window, and before it drives a binder that the next flush would apply
--- the store's own list over. The phase is asked too: the queue is emptied before the draw step runs,
--- so a store stopped in it holds an empty queue. So is a list not drawn yet: one that subscribed
--- outside a flush (another window's sweep) is drawn by the next. A store that never settles has
--- stopped on a failure, and the first error is the one to read.
---
--- `WaitUntil`'s half second is not a race with the tick, however long a frame takes: the tick is a
--- `C_Timer.After(0)` callback, and a frame runs those before its OnUpdate pass, where the runner
--- resumes the case (measured 2026-10-16), so the flush of the frame the case resumes in is done. A
--- case sends from that OnUpdate pass, so what it sends is flushed on the next frame.
local function Settled()
    if DebindUIWindow and not Kit.WaitUntil(function()
        local store = DebindUIWindow.store
        return store.phase == nil and not store.undrawn and #store.queue == 0
    end) then
        error("DebindUI's store did not run what was sent to it", 0)
    end
end

--- A function that sends the window's chosen layer back to where it stands now, sent through the store
--- like a press. The account tab's General or class goes back first: a case that passes through it moves
--- where the account tab comes back to.
local function LayerKept(store)
    local overview = store.model.state.overview
    local tab, side = UIParts().Overview.Tabs(overview.layer)
    local accountBase = overview.accountBase
    return function()
        store:Dispatch({ type = "PickLayerTab", tab = 1 })
        store:Dispatch({ type = "PickSideTab", side = accountBase })
        store:Dispatch({ type = "PickLayerTab", tab = tab })
        store:Dispatch({ type = "PickSideTab", side = side })
    end
end

--- Opens it whatever state it was left in, and closes it again after the case. The window keeps the panel it
--- was closed on, the layer it shows, the search and the filters, and a case reads its lists as the
--- overview's general layer draws them with nothing narrowed. The layer, search and filters are put back.
local function OpenV2()
    Settled()
    if not (DebindUIWindow and DebindUIWindow:IsShown()) then
        ToggleV2()
        Settled()
    end
    local store = DebindUIWindow.store
    local overview = store.model.state.overview
    local SendLayerBack = LayerKept(store)
    local search = overview.searchText or ""
    local filters = {}
    for name, on in overview.filters:Enumerate() do
        filters[name] = on
    end
    store:Dispatch({ type = "SelectPanel", panel = "overview" })
    store:Dispatch({ type = "PickLayerTab", tab = 1 })
    store:Dispatch({ type = "PickSideTab", side = 1 })
    store:Dispatch({ type = "OverviewSearch", text = "" })
    store:Dispatch({ type = "ResetOverviewFilters" })
    Settled()
    AddTeardown(function()
        if DebindUIWindow:IsShown() then
            DebindUIWindow.CloseButton:Click()
        end
    end)
    -- **Sent and not waited for**: a teardown runs outside the case's coroutine and cannot yield.
    AddTeardown(function()
        SendLayerBack()
        store:Dispatch({ type = "OverviewSearch", text = search })
        for name, on in pairs(filters) do
            store:Dispatch({ type = "OverviewFilter", name = name, checked = on })
        end
    end)
end

RegisterTest("UI v2: /deb opens the window and closes it again", {
    description = "The command loads DebindUI on first use and toggles its window, and the close button closes it",
    run = function()
        OpenV2()
        if not DebindUIWindow:IsShown() then
            return Fail("the first /deb did not show the window")
        end
        ToggleV2()
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("the second /deb did not close it")
        end
        ToggleV2()
        Settled()
        DebindUIWindow.CloseButton:Click()
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("the close button did not close it")
        end
        ToggleV2()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("closed by the button, the model did not know: the next /deb did not open it")
        end
        return Pass("opened, closed, closed by X, opened again")
    end,
})

--- **The bare `Hide` is the sweep**: it is the one thing `CloseSpecialWindows`
--- does to this frame. With the key stamped first in the same frame, it is ESC.
RegisterTest("UI v2: ESC closes the window, another window's sweep does not", {
    description = "OnHide with ESC stamped closes the window in the model; an unmarked hide puts it straight back",
    run = function()
        OpenV2()

        DebindUIWindow:Hide()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("swept out by somebody else's CloseSpecialWindows and stayed down")
        end

        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("ESC did not close it")
        end
        ToggleV2()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("closed by ESC, the model did not know: the next /deb did not open it")
        end
        return Pass("the sweep was undone, ESC closed it, and the model followed")
    end,
})

--- **The event, not the game menu itself**: opening the menu would take whatever else the tester had
--- up, and what the window answers is `GameMenuFrame.Shown`. Without it the sweep that comes with
--- the menu reads as somebody else's close and the window comes back over the menu.
RegisterTest("UI v2: the game menu closes the window", {
    description = "GameMenuFrame.Shown closes the window in the model, so the next /deb opens it",
    run = function()
        OpenV2()
        EventRegistry:TriggerEvent("GameMenuFrame.Shown")
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("still standing after GameMenuFrame.Shown")
        end
        ToggleV2()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("closed for the game menu, the model did not know: the next /deb did not open it")
        end
        return Pass("closed for the game menu, and opened again")
    end,
})

--- **In the client's order**: `ShowUIPanel` sweeps `UISpecialFrames` before it shows the menu, whose
--- `OnShow` fires `GameMenuFrame.Shown` (`UIParentPanelManager.lua`, `GameMenuFrame.lua`). `OnHide`
--- puts the swept window back, and the window has to be down again on the stack that shows the menu:
--- `CloseWindow` waits for the tick, and until then the window would stand over the menu.
RegisterTest("UI v2: the game menu takes the window down on the stack that shows it", {
    description = "The sweep's bare Hide, which OnHide undoes, then GameMenuFrame.Shown: the window is down before the store runs, still down after, the model closed, and the next /deb opens it",
    run = function()
        OpenV2()
        DebindUIWindow:Hide()
        if not DebindUIWindow:IsShown() then
            return Fail("the sweep was not put back")
        end
        EventRegistry:TriggerEvent("GameMenuFrame.Shown")
        if DebindUIWindow:IsShown() then
            return Fail("standing over the game menu until the store runs")
        end
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("standing over the game menu once the store ran")
        end
        if DebindUIWindow.store.model.state.window.open then
            return Fail("down on screen, but the model still holds the window open")
        end
        ToggleV2()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("closed for the game menu, the next /deb did not open it")
        end
        return Pass("put back after the sweep, down on the menu's stack and after the store ran, and opened again")
    end,
})

--- **Measurements of the client, run once and kept for the next client version.** What DebindUI's
--- store stands on that no change of ours can move, so they are left out of every run. Measured
--- 2026-10-20 on 12.1.5 (70448), from a timer callback as the tick runs:
---   * a child's OnShow runs inside its parent's Show, and its OnHide inside the parent's Hide;
---   * an error in that OnShow does not reach the Lua that called Show: the client hands it to the
---     error handler and Show returns. This is why a frame's draw never runs in its own OnShow
---     (Store:Subscribe);
---   * a parent that shows itself again in its own OnHide (the window after another window's sweep)
---     leaves its child's OnHide and OnShow alternating, ending shown.
--- Take the block comment off and run them when the client's version changes.
--[==[
--- A parent and a child of the kit's own, the child left shown, so that whether it can be seen follows
--- the parent alone, as the window's lists follow the window. Made once: a frame cannot be destroyed.
local probeParent, probeChild
local function VisibilityProbe()
    if not probeParent then
        probeParent = CreateFrame("Frame", nil, UIParent)
        probeChild = CreateFrame("Frame", nil, probeParent)
    end
    probeParent:Hide()
    probeChild:Show()
    AddTeardown(function()
        probeChild:SetScript("OnShow", nil)
        probeChild:SetScript("OnHide", nil)
        probeParent:SetScript("OnHide", nil)
        probeParent:Hide()
    end)
    return probeParent, probeChild
end

--- Runs `fn` from a `C_Timer.After(0)` callback, where the tick runs the store's flush and so the
--- window's render (`Frames/Tick.lua`), and answers what it answered.
local function InTimerCallback(fn)
    local done, answer = false, nil
    C_Timer.After(0, function()
        answer = fn()
        done = true
    end)
    if not Kit.WaitUntil(function() return done end) then
        error("the timer callback did not run", 0)
    end
    return answer
end

--- **What the lists' subscription stands on**: a list subscribes in its own `OnShow`, and the window's
--- draw only shows the window. The list is drawn further down the same draw step only if the client
--- calls the child's `OnShow` inside the parent's `Show`; called later, the list would be drawn a frame
--- late. Measured on frames of the kit's own, since a hook on the window's would stay for the session.
RegisterTest("UI v2: a child shown with its parent gets OnShow inside the parent's Show", {
    description = "From a timer callback, as the tick renders: a hidden parent's Show calls a shown child's OnShow before it returns",
    run = function()
        local parent, child = VisibilityProbe()
        local order = InTimerCallback(function()
            local steps = {}
            child:SetScript("OnShow", function() steps[#steps + 1] = "OnShow" end)
            steps[#steps + 1] = "Show"
            parent:Show()
            steps[#steps + 1] = "returned"
            return table.concat(steps, " ")
        end)
        if order ~= "Show OnShow returned" then
            return Fail(format("the child's OnShow ran %q", order))
        end
        return Pass("OnShow ran inside the parent's Show")
    end,
})

--- **The other half**: a list lets go of its subscription in its own `OnHide`, and nothing else tells
--- it that the window went down, by our render, ESC, the game menu or another window's sweep. Were
--- `OnHide` not called for a child that stays shown while its parent hides, a closed window's lists
--- would go on drawing.
RegisterTest("UI v2: a child hidden with its parent gets OnHide inside the parent's Hide", {
    description = "From a timer callback, as the tick renders: a shown parent's Hide calls a shown child's OnHide before it returns",
    run = function()
        local parent, child = VisibilityProbe()
        parent:Show()
        local order = InTimerCallback(function()
            local steps = {}
            child:SetScript("OnHide", function() steps[#steps + 1] = "OnHide" end)
            steps[#steps + 1] = "Hide"
            parent:Hide()
            steps[#steps + 1] = "returned"
            return table.concat(steps, " ")
        end)
        if order ~= "Hide OnHide returned" then
            return Fail(format("the child's OnHide ran %q", order))
        end
        if not child:IsShown() then
            return Fail("the child's own shown flag went with the parent")
        end
        return Pass("OnHide ran inside the parent's Hide, and the child stays shown")
    end,
})

--- **Why a list does not draw in its own `OnShow`** (`Store:Subscribe`). The client guards the
--- scripts it calls: an error raised in a child's `OnShow` is handed to the error handler, and the
--- parent's `Show` returns to the Lua that called it. A draw failing there would leave the flush
--- running instead of stopping the store. Passes while the client still guards it. The error handler
--- is swapped for one that records, so the error does not reach the screen; an error addon that
--- refuses the swap is reported as such.
RegisterTest("UI v2: an error in a child's OnShow is handed to the error handler, and the parent's Show returns", {
    description = "From a timer callback, as the tick renders: a hidden parent's Show inside pcall, with the shown child's OnShow raising; pcall answers true and the line after Show runs if the client guards it
    run = function()
        local parent, child = VisibilityProbe()
        local previous = geterrorhandler()
        AddTeardown(function() seterrorhandler(previous) end)
        local handled = {}
        local result = InTimerCallback(function()
            child:SetScript("OnShow", function() error("DebindKit OnShow boom", 0) end)
            local function Record(err) handled[#handled + 1] = tostring(err) end
            seterrorhandler(Record)
            local swapped = geterrorhandler() == Record
            local after = false
            local ok, err = pcall(function()
                parent:Show()
                after = true
            end)
            seterrorhandler(previous)
            return { ok = ok, err = err, after = after, swapped = swapped }
        end)
        local seen = format("pcall %s (%s), the line after Show %s, handler swapped %s, handler got %d: %s",
            tostring(result.ok), tostring(result.err), result.after and "ran" or "did not run",
            tostring(result.swapped), #handled, table.concat(handled, " / "))
        if not (result.ok and result.after) then
            return Fail("raised to the caller: " .. seen)
        end
        return Pass("guarded by the client: " .. seen)
    end,
})

--- **Whether the lists stay subscribed through another window's sweep.** `CloseSpecialWindows` hides
--- the window, and the window's `OnHide` shows it again on the spot (`Frames/Window.lua`). The lists
--- stay subscribed only if each gets its `OnHide` and then its `OnShow`, in that order, and ends
--- shown. With the parent's `OnHide` first, the child's `OnShow` could come while it is still
--- subscribed, or its `OnHide` after the parent is back.
RegisterTest("UI v2: a child's OnHide and OnShow alternate when the parent shows itself again in its own OnHide", {
    description = "From a timer callback: a shown parent whose OnHide shows it again is hidden as a sweep hides it; the shown child's events alternate, end with OnShow, and leave it visible",
    run = function()
        local parent, child = VisibilityProbe()
        parent:Show()
        local result = InTimerCallback(function()
            local steps = {}
            child:SetScript("OnShow", function() steps[#steps + 1] = "child OnShow" end)
            child:SetScript("OnHide", function() steps[#steps + 1] = "child OnHide" end)
            parent:SetScript("OnHide", function(self)
                steps[#steps + 1] = "parent OnHide"
                self:Show()
            end)
            parent:Hide()
            steps[#steps + 1] = "returned"
            return { order = table.concat(steps, ", "), steps = steps, visible = child:IsVisible() }
        end)
        local childEvents = {}
        for _, step in ipairs(result.steps) do
            if step:find("^child") then
                childEvents[#childEvents + 1] = step
            end
        end
        local alternate = #childEvents > 0 and childEvents[#childEvents] == "child OnShow"
        for i, step in ipairs(childEvents) do
            if step ~= (i % 2 == 1 and "child OnHide" or "child OnShow") then
                alternate = false
            end
        end
        local seen = format("%s; the child %s visible", result.order, result.visible and "is" or "is not")
        if not (alternate and result.visible) then
            return Fail(seen)
        end
        return Pass(seen)
    end,
})
]==]

--- The headless specs hold what a panel draws once its `OnShow` and `OnHide` run; what only the
--- game answers is the client running them for the window's own panels as the window goes up and
--- down. Read off the store's subscribers.
RegisterTest("UI v2: the window's panels are subscribed while it is up, and drawn from the store", {
    description = "Opening the window subscribes both lists and the layer tabs and draws the store's builds in the flush that opened it; another window's sweep leaves all three subscribed; closing it by /deb or ESC lets all three go",
    run = function()
        OpenV2()
        local overview, store = DebindUIWindow.Overview, DebindUIWindow.store
        local function Subscribed()
            local n = 0
            for _, panel in ipairs({ overview.LayerPanel, overview.LayerPanel.List, overview.ResultPanel }) do
                if store.subscribed[panel] then
                    n = n + 1
                end
            end
            return n
        end
        if Subscribed() ~= 3 then
            return Fail(format("open: %d of 3 panels subscribed", Subscribed()))
        end
        -- Pulled outside a flush, these build nothing: an input moves only in a handler, and Settled
        -- left no command waiting, so each hands back the build the last draw applied.
        local model = store.model
        if DebindUIWindow.layerList.built ~= model.lists.layerList(model) or DebindUIWindow.keyList.built ~= model.lists.keyList(model) then
            return Fail("open: a list does not show the store's build")
        end
        if overview.LayerPanel.layerTab ~= UIParts().Overview.LayerTabsView(model).layerTab then
            return Fail("open: the layer tabs do not show the store's layer tab")
        end
        DebindUIWindow:Hide()
        Settled()
        if Subscribed() ~= 3 then
            return Fail(format("after another window's sweep: %d of 3 panels subscribed", Subscribed()))
        end
        ToggleV2()
        Settled()
        if Subscribed() ~= 0 then
            return Fail(format("closed by /deb: %d panels still subscribed", Subscribed()))
        end
        OpenV2()
        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if Subscribed() ~= 0 then
            return Fail(format("closed by ESC: %d panels still subscribed", Subscribed()))
        end
        return Pass("both lists and the layer tabs subscribed and drawn while open and through a sweep, none after /deb or ESC")
    end,
})

--- A tab never passed to `PanelTemplates_SetTab` draws its active and inactive art on top of each other.
RegisterTest("UI v2: the layer tabs are selected when the window opens", {
    description = "The first render selects the layer tab the model holds, so the tab art is not doubled",
    run = function()
        OpenV2()
        local selected = DebindUIWindow.Overview.LayerPanel.selectedTab
        if selected ~= 1 then
            return Fail(format("selectedTab is %s, not 1", tostring(selected)))
        end
        return Pass("tab 1 selected")
    end,
})

--- **Through the store, which moves only the window's chosen layer**: nothing is written, and the
--- teardown sends back the account tab's General or class and then the layer by the same presses.
--- The headless specs hold which layer each press picks and how the side tabs are laid out; what
--- only the game answers is the client's tab template running the press, the selected tab refusing
--- one, a CheckButton turning its own check over before OnClick, and the icons the client hands the
--- side tabs.
RegisterTest("UI v2: the layer tabs and the side tabs pick the layer the list shows", {
    description = "Clicking the character tab selects it, hides General and checks the class side tab; clicking the checked side tab leaves it checked and sends nothing; clicking another checks it once drawn; every standing side tab has an icon",
    run = function()
        OpenV2()
        local panel = DebindUIWindow.Overview.LayerPanel
        local store = DebindUIWindow.store
        local overview = store.model.state.overview
        if panel.Tabs[2]:GetText() ~= DebindPrivate.GetUnitFullName("player") then
            return Fail(format("the character tab reads %q", tostring(panel.Tabs[2]:GetText())))
        end
        for _, entry in ipairs(UIParts().Overview.LayerTabsView(store.model).sideTabs) do
            if not panel.SideTabs[entry.side]:GetNormalTexture():GetTexture() then
                return Fail(format("side tab %d stands with no icon", entry.side))
            end
        end

        panel.Tabs[2]:Click()
        Settled()
        local _, sideAfter = UIParts().Overview.Tabs(overview.layer)
        if panel.selectedTab ~= 2 or not DebindPrivate.GetProfileLayer(overview.layer).isCharacterSpecific then
            return Fail(format("after the character tab: tab %s selected, layer %s", tostring(panel.selectedTab), tostring(overview.layer)))
        end
        if panel.SideTabs[1]:IsShown() then
            return Fail("General stands under the character tab")
        end
        local checkedTab = panel.SideTabs[sideAfter]
        if not (checkedTab:IsShown() and checkedTab:GetChecked()) then
            return Fail(format("side tab %d, the layer's, is not shown checked", sideAfter))
        end

        local layer = overview.layer
        checkedTab:Click()
        Settled()
        if not checkedTab:GetChecked() or overview.layer ~= layer then
            return Fail("clicking the checked side tab unchecked it or moved the layer")
        end
        -- A class of one specialization has only the class's side tab under the character tab.
        local other = panel.SideTabs[sideAfter == 2 and 3 or 2]
        if not other:IsShown() then
            return Pass("the character tab and its one side tab; no second side tab stands to move the check to")
        end
        other:Click()
        if other:GetChecked() then
            return Fail("the clicked side tab checked itself before the store drew it")
        end
        Settled()
        if not other:GetChecked() or checkedTab:GetChecked() then
            return Fail("after the store drew it, the check did not move to the clicked side tab")
        end
        return Pass("the character tab, its side tabs and the check moved by the store")
    end,
})

--- The words are the specs' (`debindui_spec`); what only the game answers is where the line lands: its
--- anchors name two frames, and whether a long one is cut short of the portraits is the client's layout.
RegisterTest("UI v2: the layers of the picks are named above the layer list, clear of the portraits", {
    description = "Two picks in two layers read General +1 above the layer list, level with the portrait row, and a line too long for the strip is cut before the first portrait",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function()
            Kit.CleanupActions()
            Settled()
        end)
        local general = InsertAction({ type = Constants.SPELL, value = 585 })
        local own = Kit.PlantIn(DebindPrivate.GetProfileLayer(DebindPrivate.GetLayerID(nil, true)),
            { type = Constants.SPELL, value = 17 })
        store:Dispatch({ type = "PickActions",
            actions = { DebindPrivate.CopyOfAction(own), DebindPrivate.CopyOfAction(general) } })
        Settled()

        local overview = DebindUIWindow.Overview
        local list, row = overview.LayerPanel.List, overview.PortraitRow
        local line = list.PickedLayers
        local want = DebindPrivate.L["GENERAL"] .. " " .. format(DebindPrivate.L["OVERVIEW_KEY_HEADER_MORE"], 1)
        if line:GetText() ~= want then
            return Fail(format("the line reads %q, not %q", tostring(line:GetText()), want))
        end
        if not (line:IsVisible() and line:GetBottom() and line:GetBottom() >= list:GetTop()) then
            return Fail("the line is not on screen above the list")
        end
        if math.abs(line:GetLeft() - list:GetLeft() - 4) > 1 then
            return Fail(format("the line starts %.1f right of the list's left edge, not 4", line:GetLeft() - list:GetLeft()))
        end
        local off = (line:GetTop() + line:GetBottom()) / 2 - (row:GetTop() + row:GetBottom()) / 2
        if math.abs(off) > 1 then
            return Fail(format("the line's middle is %.1f off the portrait row's", off))
        end

        -- Longer than any name and any language: the next draw of the list writes the model's line again.
        line:SetText(string.rep("General ", 30))
        -- The ring around a portrait reaches past its button.
        local ring = row.AddPortrait.Frame:GetLeft()
        if not (line:IsTruncated() and line:GetRight() <= ring) then
            return Fail(format("a long line ends at %.1f, the first portrait begins at %.1f, truncated %s",
                line:GetRight(), ring, tostring(line:IsTruncated())))
        end
        return Pass("General +1 above the list, level with the portraits, and a long line cut before them")
    end,
})

--- **The binder is driven with lists of its own rather than through the profile**, so the case
--- chooses each row's elementData and the name it is given again. The headless specs hold what the
--- binder does to the provider; what only the game answers is what the real ScrollBox does with it:
--- the frame it keeps for an elementData that stays, and the row template it draws.
RegisterTest("UI v2: the layer list keeps a row's frame across an edit and draws what it is given", {
    description = "A row whose elementData stays keeps its frame when a row is added above it or the order turns round, and shows the name it is given again",
    run = function()
        OpenV2()
        local ItemList = UIParts().ItemList
        local binder = DebindUIWindow.layerList
        local names = {}
        local function List(built)
            return { built = built, Row = function(elementData)
                return { name = names[elementData.item], icon = 134400 }
            end }
        end

        local first, second, added = {}, {}, {}
        names[first], names[second], names[added] = "DebindKit first", "DebindKit second", "DebindKit added"
        local built = ItemList.Items(nil, { first, second })
        binder:Apply(List(built))
        local secondData = built.itemData[second]
        local frame = binder.scrollBox:FindFrame(secondData)
        if not frame then
            return Fail("no frame on screen for the second row")
        end
        if frame.Name:GetText() ~= "DebindKit second" then
            return Fail(format("the second row reads %q", tostring(frame.Name:GetText())))
        end

        names[second] = "DebindKit renamed"
        built = ItemList.Items(built, { added, first, second })
        binder:Apply(List(built))
        if built.itemData[second] ~= secondData then
            return Fail("the build handed the second row a new elementData")
        end
        local after = binder.scrollBox:FindFrame(secondData)
        if after ~= frame then
            return Fail("the second row's frame was not kept")
        end
        if after.Name:GetText() ~= "DebindKit renamed" then
            return Fail(format("the kept frame reads %q, not the name it was given again", tostring(after.Name:GetText())))
        end
        local addedFrame = binder.scrollBox:FindFrame(built.itemData[added])
        if not (addedFrame and addedFrame.Name:GetText() == "DebindKit added") then
            return Fail("the row added above it was not drawn")
        end

        -- Counted rather than compared: a frame released and acquired again can be the same frame.
        local inits = 0
        binder.InitRow = function(self, ...)
            inits = inits + 1
            return getmetatable(self).__index.InitRow(self, ...)
        end
        AddTeardown(function() binder.InitRow = nil end)
        built = ItemList.Items(built, { second, first, added })
        binder:Apply(List(built))
        if inits ~= 0 then
            return Fail(format("turning the order round initialized %d frames", inits))
        end
        if binder.scrollBox:FindFrame(secondData) ~= frame then
            return Fail("turning the order round moved the second row to another frame")
        end
        return Pass("kept and redrawn across an insert, kept uninitialized across a reorder, and the new row drawn")
    end,
})

--- **The press is recorded at the store rather than run**: the case's rows are in no build of the
--- store's, so `Overview.Press` would find none of them and do nothing. The headless specs hold what
--- the command does, what the row reads at the click, and that the binder hands each frame it
--- initializes its press with the row's key; what only the game answers is that the template's
--- `OnClick` runs, that the window binds the layer list's press to the store, and that the template
--- has the highlight a picked row shows.
RegisterTest("UI v2: a layer row's click reaches the store, and a picked row shows its highlight", {
    description = "Clicking a row of the layer list dispatches PressRow with that row's key; a row whose view says picked shows SelectedHighlight, and hides it when it no longer does",
    run = function()
        OpenV2()
        local ItemList = UIParts().ItemList
        local binder = DebindUIWindow.layerList
        local picked = {}
        local function List(built)
            return { built = built, Row = function(elementData)
                return { name = "DebindKit row", icon = 134400, picked = picked[elementData.item] == true }
            end }
        end

        local first, second = {}, {}
        picked[second] = true
        local built = ItemList.Items(nil, { first, second })
        binder:Apply(List(built))
        local firstFrame, secondFrame = binder.scrollBox:FindFrame(built.itemData[first]), binder.scrollBox:FindFrame(built.itemData[second])
        if not (firstFrame and secondFrame) then
            return Fail("the rows are not on screen")
        end
        if not secondFrame.SelectedHighlight:IsShown() then
            return Fail("the picked row does not show its highlight")
        end
        if firstFrame.SelectedHighlight:IsShown() then
            return Fail("the row not picked shows the highlight")
        end
        picked[second] = nil
        binder:Apply(List(built))
        if secondFrame.SelectedHighlight:IsShown() then
            return Fail("applied again with the same build, the row no longer picked still shows the highlight")
        end

        local store = DebindUIWindow.store
        local commands = {}
        store.Dispatch = function(_, command)
            commands[#commands + 1] = command
        end
        AddTeardown(function() store.Dispatch = nil end)
        secondFrame:Click()
        local command = commands[1]
        if #commands ~= 1 then
            return Fail(format("one click dispatched %d commands", #commands))
        end
        if command.type ~= "PressRow" or command.list ~= "layerList" then
            return Fail(format("the click dispatched %s on %s", tostring(command.type), tostring(command.list)))
        end
        if command.kind ~= "item" or command.key ~= second then
            return Fail("the click dispatched another row's key than the one clicked")
        end
        if not (command.modifiers and command.modifiers.button == "LeftButton") then
            return Fail("the click dispatched no left button: " .. tostring(command.modifiers and command.modifiers.button))
        end
        return Pass("highlight shown, not on the other row, hidden again; the click dispatched PressRow with its row's key")
    end,
})

--- **Through the profile, which a run reaches here**: the key list is built from the run's profile,
--- so what it draws is the test layer. The headless specs hold what the list
--- holds and in what order; what only the game answers is the real ScrollBox laying the list out with
--- two templates, each at its own height, and what each draws.
RegisterTest("UI v2: the key list draws its headings and rows with their own templates", {
    description = "Actions put in the test layer reach the key list through the profile signal; a heading shows the key as the client names it and the keyless pile's word with its title across the hidden fold button's place, a row the action's name, each at its template's height",
    run = function()
        OpenV2()
        local key = Kit.TEST_KEYS[1]
        -- The window holds the copies of the planted actions (`CopyOfAction`), the core the planted ones.
        local firstStored = InsertAction({ type = Constants.SPELL, value = 585, key = key })
        local secondStored = InsertAction({ type = Constants.SPELL, value = 17, key = key })
        local keylessStored = InsertAction({ type = Constants.SPELL, value = 139 })
        local first, second = DebindPrivate.CopyOfAction(firstStored), DebindPrivate.CopyOfAction(secondStored)
        local keyless = DebindPrivate.CopyOfAction(keylessStored)
        Settled()

        local binder = DebindUIWindow.keyList
        local built = binder.built

        -- The keyless pile's heading is grey (Overview.KeyRow's `pile`). The test key's is not: its actions
        -- run, so the rebuild hands the key to us.
        local expected = {
            { header = GetBindingText(key) }, { item = first, stored = firstStored }, { item = second, stored = secondStored },
            { header = INACTIVE_COLOR:WrapTextInColorCode(DebindPrivate.L["OVERVIEW_NO_KEY"]) },
            { item = keyless, stored = keylessStored },
        }
        if #built.elements ~= #expected then
            return Fail(format("the key list holds %d rows, not %d", #built.elements, #expected))
        end
        for i, want in ipairs(expected) do
            local elementData = built.elements[i]
            local frame = binder.scrollBox:FindFrame(elementData)
            if not frame then
                return Fail(format("row %d has no frame on screen", i))
            end
            if want.header then
                if elementData.kind ~= "header" or not frame.ButtonText then
                    return Fail(format("row %d is not drawn as a heading", i))
                end
                if frame.ButtonText:GetText() ~= want.header then
                    return Fail(format("heading %d reads %q, not %q", i, tostring(frame.ButtonText:GetText()), want.header))
                end
                if math.abs(frame:GetHeight() - 26) > 0.01 then
                    return Fail(format("heading %d is %.1f high, not 26", i, frame:GetHeight()))
                end
                local short = frame:GetRight() - frame.ButtonText:GetRight()
                if math.abs(short - 8) > 0.5 then
                    return Fail(format("heading %d's title stops %.1f short of its right edge, not 8", i, short))
                end
            else
                if elementData.item ~= want.item or not frame.Name then
                    return Fail(format("row %d is not drawn as the action's row", i))
                end
                local name = DebindPrivate.NameAndIconForAction(want.stored)
                -- An action with no key does not run, and its name is grey.
                if want.stored.key == nil then
                    name = INACTIVE_COLOR:WrapTextInColorCode(name)
                end
                if frame.Name:GetText() ~= name then
                    return Fail(format("row %d reads %q, not %q", i, tostring(frame.Name:GetText()), tostring(name)))
                end
                if math.abs(frame:GetHeight() - 28) > 0.01 then
                    return Fail(format("row %d is %.1f high, not 28", i, frame:GetHeight()))
                end
            end
        end
        return Pass("two headings and three rows, each on its own template and drawn from the test layer")
    end,
})

--- Lifting isolation puts the reader's profile back under both lists, and restoring it brings the
--- run's back; the profile signal the swap sends is what reaches the store. The layer list is on the
--- general layer, where `InsertAction` plants. The headless specs hold the model's half
--- (`kitisolation_spec`); this holds the real store and binders drawing what the swap moved, an
--- off-spec row included where the class has another specialization.
RegisterTest("UI v2: the lists follow the profile the kit swaps in", {
    description = "A run action leaves both lists when isolation is lifted and comes back when it is restored; an off-spec layer's action is drawn in the key list",
    run = function()
        OpenV2()
        -- Registered after every other teardown of this case, so it runs first and the others run
        -- isolated (`Kit.SetIsolated`).
        AddTeardown(function()
            Kit.SetIsolated(true)
        end)
        -- The lists hold the copies of the planted actions (`CopyOfAction`).
        local testAction = DebindPrivate.CopyOfAction(InsertAction({ type = Constants.SPELL, value = 17, key = Kit.TEST_KEYS[1] }))
        local offSpecLayer = Kit.GetOffSpecLayer()
        local offSpec = offSpecLayer and DebindPrivate.CopyOfAction(
            Kit.PlantIn(offSpecLayer, { type = Constants.SPELL, value = 585, key = Kit.TEST_KEYS[1] }))
        Settled()
        local keyList, layerList = DebindUIWindow.keyList, DebindUIWindow.layerList
        local function Holds(action)
            return keyList.built.itemData[action] ~= nil and layerList.built.itemData[action] ~= nil
        end
        if not Holds(testAction) then
            return Fail("the lists do not hold the run's action")
        end

        Kit.SetIsolated(false)
        Settled()
        if keyList.built.itemData[testAction] or layerList.built.itemData[testAction] then
            return Fail("a list still holds the run's action once isolation is lifted")
        end
        Kit.SetIsolated(true)
        Settled()
        if not Holds(testAction) then
            return Fail("the lists do not hold the run's action once isolation is restored")
        end

        if not offSpec then
            return Pass("both lists followed isolation out and back; this class has no off-spec layer to draw")
        end
        local elementData = keyList.built.itemData[offSpec]
        if not (elementData and keyList.scrollBox:FindFrame(elementData)) then
            return Fail("the off-spec action's row is not drawn in the key list")
        end
        return Pass("both lists followed isolation out and back, and the off-spec row is drawn")
    end,
})

--- The headless specs hold the window's `Apply` and `OnHide` against a stand-in; what only the game
--- answers is the real frame registering what the core's table names (an unknown event name raises
--- here, nowhere else), and each close the client makes reaching it.
RegisterTest("UI v2: the window listens for name-and-icon events while it is up", {
    description = "Opening the window registers every event NAME_AND_ICON_EVENT_LIST holds; closing it by /deb, the close button, ESC or the game menu unregisters them all, and another window's sweep does not",
    run = function()
        local events = DebindPrivate.NAME_AND_ICON_EVENT_LIST
        local function Count()
            local n = 0
            for _, event in ipairs(events) do
                if DebindUIWindow:IsEventRegistered(event) then
                    n = n + 1
                end
            end
            return n
        end
        local closes = {
            { "/deb", ToggleV2 },
            { "the close button", function() DebindUIWindow.CloseButton:Click() end },
            { "ESC", function()
                DebindUIWindow:OnKeyDown("ESCAPE")
                DebindUIWindow:Hide()
            end },
            { "the game menu", function() EventRegistry:TriggerEvent("GameMenuFrame.Shown") end },
        }
        for _, close in ipairs(closes) do
            OpenV2()
            if Count() ~= #events then
                return Fail(format("open: %d of %d events registered", Count(), #events))
            end
            DebindUIWindow:Hide()
            Settled()
            if Count() ~= #events then
                return Fail(format("after another window's sweep: %d of %d events registered", Count(), #events))
            end
            close[2]()
            Settled()
            if DebindUIWindow:IsShown() then
                return Fail(format("%s did not close the window", close[1]))
            end
            if Count() ~= 0 then
                return Fail(format("closed by %s: %d of %d events still registered", close[1], Count(), #events))
            end
        end
        return Pass(format("%d events on while open and through a sweep, off after each of four closes", #events))
    end,
})

--- **The help plate (`DebindUI/Frames/HelpPlate.lua`).** Which plate stands is the model's and the specs hold
--- it (`helpplate_spec`); what is held here is the screen: where the tiles land on the real frames, the balloon
--- the client's templates raise, the (i)'s fly-out, and the canvas coming down on the stack of a close the
--- client made.
local function PlateCanvas()
    return DebindUIHelpPlateCanvas
end

--- Takes the plate and the window down after a case, through the model, so the next case does not find
--- either. `OpenV2`'s own teardown closes the window by its button; this one is for a case that ended with the
--- plate up.
local function PlateTeardown()
    AddTeardown(function()
        if DebindUIWindow and DebindUIWindow.store then
            DebindUIWindow.store:Dispatch({ type = "CloseWindow" })
        end
    end)
end

--- A frame's rectangle in screen units, so frames of different scales compare.
local function ScreenRect(frame)
    local scale = frame:GetEffectiveScale()
    return frame:GetLeft() * scale, frame:GetTop() * scale, frame:GetWidth() * scale, frame:GetHeight() * scale
end

--- The tiles standing on the canvas, left to right.
local function ShownTiles()
    local tiles = {}
    for _, child in ipairs({ PlateCanvas():GetChildren() }) do
        if child:IsShown() and child.Button then
            tiles[#tiles + 1] = child
        end
    end
    table.sort(tiles, function(a, b) return a:GetLeft() < b:GetLeft() end)
    return tiles
end

--- Whether two frames cover the same rectangle, to a pixel.
local function SameRect(a, b)
    local al, at, aw, ah = ScreenRect(a)
    local bl, bt, bw, bh = ScreenRect(b)
    return math.abs(al - bl) <= 1 and math.abs(at - bt) <= 1 and math.abs(aw - bw) <= 1 and math.abs(ah - bh) <= 1
end

local function PressHelpPlateButton(button)
    button:Click()
    Settled()
end

--- Needs the game: the template, the rectangles of the real frames in their real layout, and the scale the canvas
--- (a child of `UIParent`) is measured in.
RegisterTest("UI v2: the (?) lays the plate over the two columns, below the title strip", {
    description = "Clicking the overview's (?) shows the canvas 26 below the window's top, with one tile over the result column and one over the layer column",
    run = function()
        OpenV2()
        PlateTeardown()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)
        local canvas = PlateCanvas()
        if not canvas:IsShown() then
            return Fail("the canvas is not shown")
        end
        -- The offset is set in the canvas's own units, so it is 26 of them on screen.
        local _, windowTop = ScreenRect(DebindUIWindow)
        local _, canvasTop = ScreenRect(canvas)
        local scale = canvas:GetEffectiveScale()
        if math.abs((windowTop - canvasTop) - 26 * scale) > 1 then
            return Fail(format("the canvas top is %.1f below the window's, not 26", (windowTop - canvasTop) / scale))
        end
        local tiles = ShownTiles()
        if #tiles ~= 2 then
            return Fail(format("%d tiles shown, not 2", #tiles))
        end
        local overview = DebindUIWindow.Overview
        if not SameRect(tiles[1], overview.ResultPanel) then
            return Fail("the first tile is not over the result column")
        end
        if not SameRect(tiles[2], overview.LayerPanel.List) then
            return Fail("the second tile is not over the layer column")
        end
        return Pass("canvas 26 below the title, two tiles on the two columns")
    end,
})

--- Needs the game: the balloon is a frame the client's mixin lays out, and the shared `HelpPlateTooltip` is
--- the client's, which this plate must leave alone.
RegisterTest("UI v2: the plate's balloon is ours, and the client's shared one stays down", {
    description = "A tile's OnEnter shows DebindUIHelpPlateTooltip with that column's text and OnLeave hides it; the (?) does the same with the client's text; HelpPlateTooltip is never shown",
    run = function()
        OpenV2()
        PlateTeardown()
        local L = DebindPrivate.L
        local balloon = DebindUIHelpPlateTooltip
        local function SharedShown()
            return HelpPlateTooltip ~= nil and HelpPlateTooltip:IsShown()
        end
        local button = DebindUIWindow.Overview.HelpPlateButton

        button:GetScript("OnEnter")(button)
        if not balloon:IsShown() or balloon.Text:GetText() ~= MAIN_HELP_BUTTON_TOOLTIP then
            return Fail("the (?) did not raise our balloon with the client's text")
        end
        if SharedShown() then
            return Fail("the (?) raised the client's shared balloon")
        end
        button:GetScript("OnLeave")(button)
        if balloon:IsShown() then
            return Fail("the balloon stayed up after the (?) was left")
        end

        PressHelpPlateButton(button)
        local tiles = ShownTiles()
        if #tiles ~= 2 then
            return Fail(format("%d tiles shown, not 2", #tiles))
        end
        for i, text in ipairs({ L["OVERVIEW_HELP_RESULT"], L["OVERVIEW_HELP_LAYER"] }) do
            local tile = tiles[i]
            tile:GetScript("OnEnter")(tile)
            if not balloon:IsShown() or balloon.Text:GetText() ~= text then
                return Fail(format("tile %d did not raise our balloon with its text", i))
            end
            if SharedShown() then
                return Fail(format("tile %d raised the client's shared balloon", i))
            end
            tile:GetScript("OnLeave")(tile)
            if balloon:IsShown() then
                return Fail(format("the balloon stayed up after tile %d was left", i))
            end
        end

        button:GetScript("OnEnter")(button)
        button:GetScript("OnHide")(button)
        if balloon:IsShown() then
            return Fail("the (?) hiding left its balloon up")
        end
        return Pass("(?) and both tiles raise and take down our balloon with their own text; the shared one stayed down")
    end,
})

--- Needs the game: the rectangles of the Switches panel's columns. A tab press dispatches, and the canvas comes
--- down in the flush that draws it with no fly-out, so it is already down once the store has run, which a
--- fly-out would fail.
RegisterTest("UI v2: the plate follows the tabs and is carried off with a panel that has none", {
    description = "With the plate up, the Switches tab puts the tiles on its two columns, the Storage tab leaves the canvas down once the store has run, with no fly-out, and the Overview tab raises the plate again",
    applies = function()
        return DebindPrivate.UIDoor.StoreEnabled(),
            "DebindStorage is switched off, so the Storage tab cannot be picked"
    end,
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)

        DebindUIWindow.PanelTabs.Tabs[2]:Click()
        Settled()
        local tiles = ShownTiles()
        if not canvas:IsShown() or #tiles ~= 2 then
            return Fail("no plate over the Switches panel")
        end
        if not SameRect(tiles[1], DebindUIWindow.Switches.List) or not SameRect(tiles[2], DebindUIWindow.Switches.Detail) then
            return Fail("the tiles are not over the Switches panel's two columns")
        end

        DebindUIWindow.PanelTabs.Tabs[3]:Click()
        Settled()
        if DebindUIWindow.panel ~= "storage" then
            return Fail("the window did not go to the Storage panel")
        end
        if canvas:IsShown() or DebindUIHelpPlateTooltip:IsShown() then
            return Fail("the plate stood over the Storage panel, or was left flying out")
        end

        DebindUIWindow.PanelTabs.Tabs[1]:Click()
        Settled()
        tiles = ShownTiles()
        if not canvas:IsShown() or #tiles ~= 2 or not SameRect(tiles[1], DebindUIWindow.Overview.ResultPanel) then
            return Fail("the plate did not come back with the Overview tab")
        end
        return Pass("Switches' columns, nothing over Storage, the Overview's columns again")
    end,
})

--- Needs the game: the (i)'s slide is an animation group and its end is the client's, and what `Reset` leaves
--- for the next plate is read on the frames themselves.
RegisterTest("UI v2: the (?) pressed again flies the (i)s out, and the next plate starts clean", {
    description = "The canvas is still up right after the second press, hides once the fly-out ends, and a plate raised after it has its (i)s in place at full alpha",
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        local button = DebindUIWindow.Overview.HelpPlateButton
        PressHelpPlateButton(button)
        PressHelpPlateButton(button)
        if not canvas:IsShown() then
            return Fail("the canvas went at once, with no fly-out")
        end
        if not Kit.WaitUntil(function() return not canvas:IsShown() end, 3) then
            return Fail("the canvas was still up after the fly-out should have ended")
        end

        PressHelpPlateButton(button)
        local tiles = ShownTiles()
        if #tiles ~= 2 then
            return Fail(format("%d tiles on the plate after the fly-out", #tiles))
        end
        -- The slide-in plays on every show; its end is the state the buttons are left in.
        if not Kit.WaitUntil(function()
            return not tiles[1].Button.slideAnimGroup:IsPlaying() and not tiles[2].Button.slideAnimGroup:IsPlaying()
        end, 3) then
            return Fail("the slide-in did not end")
        end
        for i, tile in ipairs(tiles) do
            local tl, tt, tw, th = ScreenRect(tile)
            local bl, bt, bw, bh = ScreenRect(tile.Button)
            if math.abs((tl + tw / 2) - (bl + bw / 2)) > 1 or math.abs((tt - th / 2) - (bt - bh / 2)) > 1 then
                return Fail(format("the (i) of tile %d is not in the middle of its box", i))
            end
            if tile.Button:GetAlpha() < 0.99 then
                return Fail(format("the (i) of tile %d is at alpha %.2f", i, tile.Button:GetAlpha()))
            end
        end
        return Pass("the fly-out ended and the canvas came down; the next plate's (i)s are in place at alpha 1")
    end,
})

--- Needs the game: ESC arrives as the client's sweep of `UISpecialFrames` and `OnHide` tells it from another
--- window's.
RegisterTest("UI v2: ESC takes the plate down first and the window with the next press", {
    description = "With the plate up, ESC leaves the window up and flies the plate out; the next ESC closes the window",
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)

        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("the first ESC closed the window")
        end
        if not Kit.WaitUntil(function() return not canvas:IsShown() end, 3) then
            return Fail("the first ESC left the plate up")
        end

        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("the second ESC did not close the window")
        end
        return Pass("the first ESC took the plate, the second the window")
    end,
})

--- Needs the game: the close button is the client's template and the canvas is not the window's child.
RegisterTest("UI v2: closing the window takes the plate with it, and it does not come back", {
    description = "With the plate up, the close button hides the canvas, and the window opens again without a plate",
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)
        DebindUIWindow.CloseButton:Click()
        Settled()
        if canvas:IsShown() then
            return Fail("the canvas stayed over the screen after the window closed")
        end
        ToggleV2()
        Settled()
        if not DebindUIWindow:IsShown() then
            return Fail("the window did not open again")
        end
        if canvas:IsShown() then
            return Fail("the plate came back with the window")
        end
        return Pass("the canvas went with the window and the window opened without it")
    end,
})

--- Needs the game: the canvas is a child of `UIParent`, so the window hiding does not hide it, and the game menu's
--- event comes on the stack that shows the menu.
RegisterTest("UI v2: the game menu takes the plate down on the stack that shows it", {
    description = "With the plate up, GameMenuFrame.Shown has hidden the canvas by the time it returns, before the store runs",
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)
        EventRegistry:TriggerEvent("GameMenuFrame.Shown")
        if canvas:IsShown() then
            return Fail("the canvas stood over the game menu until the store ran")
        end
        Settled()
        if canvas:IsShown() then
            return Fail("the canvas came back when the store ran")
        end
        return Pass("hidden on the menu's stack and still hidden after the store ran")
    end,
})

--- Needs the game: the fly-out is an animation group whose end is the client's, and the canvas is not the
--- window's child. A close that arrives while the (i)s are in the air has to take the canvas down on the spot,
--- and not leave it over the screen until an `OnFinished` that may not come.
RegisterTest("UI v2: closing the window while the (i)s are flying out takes the canvas down", {
    description = "The (?) pressed twice and the close button pressed before the fly-out ends: the canvas is down once the store has run",
    run = function()
        OpenV2()
        PlateTeardown()
        local canvas = PlateCanvas()
        local button = DebindUIWindow.Overview.HelpPlateButton
        PressHelpPlateButton(button)
        PressHelpPlateButton(button)
        if not canvas:IsShown() then
            return Fail("the fly-out was over before the window could be closed in it")
        end
        DebindUIWindow.CloseButton:Click()
        Settled()
        if canvas:IsShown() then
            return Fail("the canvas stayed over the screen after the window closed in the fly-out")
        end
        return Pass("closed in the fly-out, and the canvas came down with the window")
    end,
})

--- Needs the game: the highlight is the template's own art on the tile's frames, and the case drives `OnEnter`
--- by hand with no leave after it, which is what `FinalizeHide` has to put back.
---
--- **A tile that comes up under the real cursor is lit by the client, and rightly**, so each tile is held to
--- `IsMouseMotionFocus`, the client's own answer to where the cursor is. It is asked of the box and the (i) as
--- well, which lie over the tile and pass it the motion. The cursor is on one tile at most and both were entered
--- by hand, so at least one of them is always asked to be at rest.
RegisterTest("UI v2: a plate raised again does not keep the highlight of the tile the cursor was on", {
    description = "OnEnter on both tiles, then the Switches tab raises the other plate: a tile is lit only where the real cursor is on it, and every other is back to its resting box, highlight hidden and background shown",
    run = function()
        OpenV2()
        PlateTeardown()
        PressHelpPlateButton(DebindUIWindow.Overview.HelpPlateButton)
        local entered = {}
        for i, tile in ipairs(ShownTiles()) do
            tile:GetScript("OnEnter")(tile)
            if not tile.BoxHighlight:IsShown() then
                return Fail(format("OnEnter did not light tile %d, so there is nothing to put back", i))
            end
            entered[tile] = true
        end
        DebindUIWindow.PanelTabs.Tabs[2]:Click()
        Settled()
        local atRest, underCursor = 0, 0
        for i, tile in ipairs(ShownTiles()) do
            if not entered[tile] then
                return Fail(format("tile %d of the new plate is not one of the last plate's, so nothing was asked of it", i))
            end
            local lit, plain = tile.BoxHighlight:IsShown(), tile.Box.BG:IsShown()
            if tile:IsMouseMotionFocus() or tile.Box:IsMouseMotionFocus() or tile.Button:IsMouseMotionFocus() then
                underCursor = underCursor + 1
                if not lit or plain then
                    return Fail(format("tile %d of the new plate is under the cursor and not lit", i))
                end
            elseif lit or not plain then
                return Fail(format("tile %d of the new plate is not at rest, and the cursor is not on it", i))
            else
                atRest = atRest + 1
            end
        end
        if atRest == 0 then
            return Fail(format("no tile was asked to be at rest (%d under the cursor)", underCursor))
        end
        return Pass(format("%d at rest, %d under the cursor", atRest, underCursor))
    end,
})

--- What the layer list takes from the cursor. The model's half (which layer, what is picked, when a drop is
--- refused) and the parse of the cursor are headless (`dropaction_spec`, `cursor_spec`); these are the real
--- `CURSOR_CHANGED`, the real pickup and the frames that receive the drop.
local DROP_SPELL = 6603

local function DropGlow()
    return DebindUIWindow.Overview.LayerPanel.List.Highlight
end

local function ListBox()
    return DebindUIWindow.Overview.LayerPanel.List.ContentArea.ScrollBox
end

local function ActionsOfLayer(layerID)
    return DebindPrivate.GetProfileLayer(layerID).actions
end

local function CursorHolds()
    return GetCursorInfo() ~= nil
end

--- The window open on the general layer, and whatever the case plants, picks up or holds put back after it.
local function PrepareDrop()
    OpenV2()
    AddTeardown(function()
        ClearCursor()
        Kit.CleanupActions()
    end)
    return DebindUIWindow.store
end

local function PickupAutoAttack()
    C_Spell.PickupSpell(DROP_SPELL)
end

--- Picks up with `pickup` and waits for the glow, which the window lights from `CURSOR_CHANGED`.
local function HoldAndWaitForGlow(pickup)
    pickup()
    return Kit.WaitUntil(function() return DropGlow():IsShown() end)
end

--- Needs the game: the cursor, `CURSOR_CHANGED` and the pickup are the client's.
RegisterTest("UI v2: a spell held on the cursor lights the layer list, and dropping it in the empty space adds it", {
    description = "The glow stands while the cursor holds a spell; a drop on the list's empty space adds the spell to the layer on screen as the pick, empties the cursor and puts the glow out",
    run = function()
        local store = PrepareDrop()
        if DropGlow():IsShown() then
            return Fail("the glow stood with nothing held")
        end
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        ListBox():GetScript("OnReceiveDrag")(ListBox())
        Settled()
        local actions = ActionsOfLayer(1)
        if #actions ~= 1 or actions[1].type ~= Constants.SPELL or actions[1].value ~= DROP_SPELL then
            return Fail(format("the layer holds %d actions after the drop", #actions))
        end
        local picked = UIParts().Overview.Picked(store.model)
        if picked.count ~= 1 or not picked.has[DebindPrivate.CopyOfAction(actions[1])] then
            return Fail("the new action is not the pick")
        end
        if not Kit.WaitUntil(function() return not CursorHolds() end) then
            return Fail("the cursor still held the spell after the drop")
        end
        if not Kit.WaitUntil(function() return not DropGlow():IsShown() end) then
            return Fail("the glow stood after the cursor was emptied")
        end
        return Pass("glow on while held, the drop added and picked the spell, cursor empty and glow out")
    end,
})

--- Needs the game: a click on a real row frame with the cursor loaded.
RegisterTest("UI v2: a left click on a row with a spell held is a drop and not a press", {
    description = "With a spell on the cursor, a left click on an existing row adds one more action instead of picking the row",
    run = function()
        PrepareDrop()
        local stored = InsertAction({ type = Constants.SPELL, value = 585 })
        Settled()
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        local rowFrame
        DebindUIWindow.layerList.scrollBox:ForEachFrame(function(frame)
            rowFrame = rowFrame or frame
        end)
        if not rowFrame then
            return Fail("no row was drawn to click")
        end
        rowFrame:Click("LeftButton")
        Settled()
        local actions = ActionsOfLayer(1)
        if #actions ~= 2 or actions[1] ~= stored then
            return Fail(format("the layer holds %d actions after the click", #actions))
        end
        return Pass("the click added a second action")
    end,
})

--- Needs the game: the side tab is a CheckButton the client draws and sends the drop to.
RegisterTest("UI v2: a spell dropped on a side tab goes to that tab's layer", {
    description = "OnReceiveDrag on the class's side tab with a spell held: the spell is added to the class layer and the window shows it",
    run = function()
        local store = PrepareDrop()
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        local sideTab = DebindUIWindow.Overview.LayerPanel.SideTabs[2]
        sideTab:GetScript("OnReceiveDrag")(sideTab)
        Settled()
        if #ActionsOfLayer(2) ~= 1 or #ActionsOfLayer(1) ~= 0 then
            return Fail(format("the class layer holds %d, the general layer %d", #ActionsOfLayer(2), #ActionsOfLayer(1)))
        end
        if store.model.state.overview.layer ~= 2 then
            return Fail("the window stayed on layer " .. store.model.state.overview.layer)
        end
        return Pass("added to the class layer, which the window now shows")
    end,
})

--- Needs the game: the window's own `OnKeyDown`/`OnHide` pair is how ESC reaches it.
RegisterTest("UI v2: ESC with something held empties the cursor and leaves the window up", {
    description = "OnKeyDown(ESCAPE) and the hide the client makes with a spell on the cursor: the cursor is empty afterwards and the window is still shown",
    run = function()
        PrepareDrop()
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if not Kit.WaitUntil(function() return not CursorHolds() end) then
            return Fail("the cursor still held the spell after ESC")
        end
        if not DebindUIWindow:IsShown() then
            return Fail("ESC took the window down with the cursor")
        end
        return Pass("cursor empty, window up")
    end,
})

--- Needs the game: GLOBAL_MOUSE_DOWN is the client's event, heard only while the glow stands.
RegisterTest("UI v2: a right button pressed with a spell held empties the cursor", {
    description = "GLOBAL_MOUSE_DOWN with the right button while the glow stands empties the cursor, and the window stops listening for the mouse",
    run = function()
        PrepareDrop()
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        if not DebindUIWindow:IsEventRegistered("GLOBAL_MOUSE_DOWN") then
            return Fail("the window was not listening for the mouse while the glow stood")
        end
        DebindUIWindow:OnEvent("GLOBAL_MOUSE_DOWN", "RightButton")
        if not Kit.WaitUntil(function() return not CursorHolds() end) then
            return Fail("the cursor still held the spell")
        end
        if not Kit.WaitUntil(function() return not DebindUIWindow:IsEventRegistered("GLOBAL_MOUSE_DOWN") end) then
            return Fail("the window kept listening for the mouse once the glow was out")
        end
        return Pass("cursor empty, mouse no longer heard")
    end,
})

--- Needs the game: the cursor the client keeps through the refused drop.
RegisterTest("UI v2: in the bind mode nothing lights, a drop adds nothing and the cursor is kept", {
    description = "With the bind mode on and a spell picked up: no glow, no action after a drop on the list, the spell still on the cursor",
    run = function()
        local store = PrepareDrop()
        store:Dispatch({ type = "ToggleBindMode" })
        Settled()
        AddTeardown(function()
            store:Dispatch({ type = "CancelBindMode" })
            Settled()
        end)
        local handled = 0
        local realUpdate = DebindUIWindow.UpdateDropGlow
        DebindUIWindow.UpdateDropGlow = function(window)
            handled = handled + 1
            return realUpdate(window)
        end
        AddTeardown(function() DebindUIWindow.UpdateDropGlow = realUpdate end)
        PickupAutoAttack()
        if not Kit.WaitUntil(function() return handled > 0 end) then
            return Fail("the window never heard the cursor change")
        end
        if DropGlow():IsShown() then
            return Fail("the glow stood in the bind mode")
        end
        ListBox():GetScript("OnReceiveDrag")(ListBox())
        Settled()
        for _, layerID in ipairs({ 1, 2 }) do
            if #ActionsOfLayer(layerID) ~= 0 then
                return Fail("a drop in the bind mode made an action in layer " .. layerID)
            end
        end
        if not CursorHolds() then
            return Fail("the refused drop emptied the cursor")
        end
        return Pass("no glow, no action, cursor kept")
    end,
})

--- Needs the game: the panel frames and the cursor event.
RegisterTest("UI v2: the glow stands on the overview only", {
    description = "With a spell held the glow is out on the Switches panel and stands again on the overview",
    run = function()
        local store = PrepareDrop()
        if not HoldAndWaitForGlow(PickupAutoAttack) then
            return Fail("the glow did not stand once a spell was picked up")
        end
        store:Dispatch({ type = "SelectPanel", panel = "switches" })
        Settled()
        if DebindUIWindow.glowing then
            return Fail("the window kept the glow lit on the Switches panel")
        end
        store:Dispatch({ type = "SelectPanel", panel = "overview" })
        Settled()
        if not DropGlow():IsShown() then
            return Fail("the glow did not come back on the overview")
        end
        return Pass("out on Switches, back on the overview")
    end,
})

--- The ways into the help window. Which page each leads to and what the menu rows hold are headless
--- (`help_spec`, `actionmenutree_spec`, `catalogframe_spec`); what only the game answers is the
--- client's `PLAYER_ENTERING_WORLD` load, the real buttons in their real layout, and a window shown on
--- the frame its sweep of `UISpecialFrames` can take down.

--- Waits for the help window's own store, which exists once DebindUI is loaded, however it was loaded.
local function HelpSettled()
    local store = DebindUIHelp.store
    if not Kit.WaitUntil(function()
        return store.phase == nil and not store.undrawn and #store.queue == 0
    end) then
        error("DebindUI's store did not run what was sent to it", 0)
    end
end

--- The close button when the window is up, and the model told as well: a window the client's sweep took down
--- while the model held a page leaves the model open, and a page held there is not shown again by the next
--- request for it.
local function CloseHelp()
    if not DebindUIHelp then
        return
    end
    if DebindUIHelp:IsShown() then
        DebindUIHelp.CloseButton:Click()
    end
    DebindUIHelp.store:Dispatch({ type = "CloseHelp" })
    HelpSettled()
end

--- Needs the game: the loading of the addon and the window a store draws.
RegisterTest("UI v2: the login puts the changelog up once, and counts it read when it is on screen", {
    description = "With a number behind this build's, the core loads DebindUI and the help window shows the changelog and the number is raised; closed, and asked again, it stays down",
    run = function()
        local global = DebindPrivate.db.global
        local before = global.changelogSeen
        AddTeardown(function()
            global.changelogSeen = before
            CloseHelp()
        end)
        global.changelogSeen = Constants.CHANGELOG_VERSION - 1
        DebindPrivate.ShowChangelogIfUnread()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the help window did not come up")
        end
        if DebindUIHelp.topic ~= "changelog" then
            return Fail("the window shows " .. tostring(DebindUIHelp.topic))
        end
        if not Kit.WaitUntil(function() return global.changelogSeen == Constants.CHANGELOG_VERSION end) then
            return Fail("the page is on screen and the number stayed at " .. tostring(global.changelogSeen))
        end
        CloseHelp()
        DebindPrivate.ShowChangelogIfUnread()
        HelpSettled()
        if DebindUIHelp:IsShown() then
            return Fail("a changelog read came up again")
        end
        return Pass("loaded, shown, counted read once on screen, and not shown again")
    end,
})

--- Needs the game: the number is not raised for a window the client took down before it was drawn.
RegisterTest("UI v2: a changelog the client takes down before it is drawn is not counted read", {
    description = "The sweep of UISpecialFrames hides the help window in the frame the request came: the number stays, and the next request shows the page",
    run = function()
        local global = DebindPrivate.db.global
        local before = global.changelogSeen
        local help
        AddTeardown(function()
            if help then
                rawset(help, "Show", nil)
            end
            global.changelogSeen = before
            CloseHelp()
        end)
        global.changelogSeen = Constants.CHANGELOG_VERSION - 1
        -- A first request, so that DebindUI is loaded and the frame there to be given its own Show below.
        DebindPrivate.ShowChangelogIfUnread()
        help = DebindUIHelp
        HelpSettled()
        CloseHelp()
        global.changelogSeen = Constants.CHANGELOG_VERSION - 1
        -- The frame's own Show does nothing for this one request, as a sweep that follows it would undo it.
        rawset(help, "Show", function() end)
        DebindPrivate.ShowChangelogIfUnread()
        HelpSettled()
        rawset(help, "Show", nil)
        if global.changelogSeen ~= Constants.CHANGELOG_VERSION - 1 then
            return Fail("the number moved to " .. tostring(global.changelogSeen) .. " for a page nobody saw")
        end
        CloseHelp()
        DebindPrivate.ShowChangelogIfUnread()
        if not Kit.WaitUntil(function() return help:IsShown() and global.changelogSeen == Constants.CHANGELOG_VERSION end) then
            return Fail("the next request did not show the page and count it read")
        end
        return Pass("the number stayed behind a page that never came up, and the next request showed it")
    end,
})

--- Needs the game: the macro window's frames in their real layout. The (i) stands at the far end of the line
--- the label "Enter macro text" is on, and opens the page on writing a macro.
RegisterTest("UI v2: the (i) of the macro window stands on the label's line and opens the macro page", {
    description = "With the macro window up over a macro, the (i) is shown at the content's right edge, on the label's line; pressing it shows the custom-macro page and pressing it again closes it",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function()
            Kit.CleanupActions()
            CloseHelp()
            store:Dispatch({ type = "CancelEditMacro" })
            Settled()
        end)
        local action = Kit.InsertAction({ type = Constants.MACROTEXT, value = "/say help" })
        store:Dispatch({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(action) } })
        Settled()
        store:Dispatch({ type = "OpenEditMacro" })
        Settled()
        local window = DebindUIEditMacro
        if not (window:IsShown() and window.BodyView:IsShown()) then
            return Fail("the macro window is not up on its text")
        end
        local button = window.BodyView.HelpButton
        if not button:IsShown() then
            return Fail("the (i) is not shown")
        end
        if math.abs(button:GetRight() - window.ContentArea:GetRight()) > 1 then
            return Fail(format("the (i) ends %.1f from the content's right edge", window.ContentArea:GetRight() - button:GetRight()))
        end
        local label = window.BodyView.EnterText
        local labelMiddle = (label:GetTop() + label:GetBottom()) / 2
        local buttonMiddle = (button:GetTop() + button:GetBottom()) / 2
        if math.abs(labelMiddle - buttonMiddle) > 4 then
            return Fail(format("the (i) is %.1f off the label's line", buttonMiddle - labelMiddle))
        end
        button:Click()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the press did not show the help window")
        end
        HelpSettled()
        if DebindUIHelp.topic ~= "custom-macro" then
            return Fail("the press showed " .. tostring(DebindUIHelp.topic))
        end
        button:Click()
        HelpSettled()
        if DebindUIHelp:IsShown() then
            return Fail("the second press did not close the page")
        end
        return Pass("on the label's line at the right edge; opened the macro page and closed it again")
    end,
})

--- Opens the macro window over a macro holding `body`, and answers it with its [Save] and the balloon there.
local function OpenMacroWindow(body)
    OpenV2()
    local store = DebindUIWindow.store
    AddTeardown(function()
        Kit.CleanupActions()
        store:Dispatch({ type = "CancelEditMacro" })
    end)
    local action = Kit.InsertAction({ type = Constants.MACROTEXT, value = body })
    store:Dispatch({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(action) } })
    Settled()
    store:Dispatch({ type = "OpenEditMacro" })
    Settled()
    local window = DebindUIEditMacro
    if not (window:IsShown() and window.BodyView:IsShown()) then
        error("the macro window is not up on its text", 0)
    end
    return window, window.BodyView.SaveButton, window.BodyView.SaveButton.Tip, store
end

--- Needs the game: a real edit box, whose cursor and focus a draw could move, and the balloon's real box.
RegisterTest("UI v2: the balloon at [Save] stands while the macro is not saved and leaves the typing alone", {
    description = "Typing brings it up under [Save] clear of the text and [Cancel], with the cursor and the focus where they were; taken back it goes; the name and icon view has none",
    run = function()
        local window, save, tip, store = OpenMacroWindow("/say one")
        local box = window.BodyView.Editor.EditBox
        AddTeardown(function() box:ClearFocus() end)
        if tip:IsVisible() then
            return Fail("it stands over a macro nobody changed")
        end
        box:SetFocus()
        box:SetCursorPosition(4)
        box:Insert("x")
        -- Text put in by a call is not the user's to the client, so the box's own script is run as a hand's.
        local typed = box:GetScript("OnTextChanged")
        if not typed then
            return Fail("the box has no OnTextChanged to run")
        end
        typed(box, true)
        Settled()
        if not tip:IsVisible() then
            return Fail("it does not stand over a changed text")
        end
        if not box:HasFocus() or box:GetCursorPosition() ~= 5 or box:GetText() ~= "/sayx one" then
            return Fail(format("the box holds %q with the cursor at %d, focus %s", box:GetText(), box:GetCursorPosition(), tostring(box:HasFocus())))
        end
        if not tip.Text:GetText():find(save:GetText(), 1, true) then
            return Fail(format("it does not name [Save] by the button's word: %q", tip.Text:GetText()))
        end
        local arrowX, saveX = tip.Arrow:GetCenter(), save:GetCenter()
        if math.abs(arrowX - saveX) > 2 then
            return Fail(format("the arrow is at %.1f and [Save] at %.1f", arrowX, saveX))
        end
        if tip:GetTop() > window:GetBottom() then
            return Fail(format("it reaches %.1f into the window", tip:GetTop() - window:GetBottom()))
        end
        if tip.OkayButton:IsShown() then
            return Fail("it has a button to close it")
        end
        if tip.Text:GetTop() > tip:GetTop() or tip.Text:GetBottom() < tip:GetBottom() then
            return Fail("the text runs out of the box")
        end
        store:Dispatch({ type = "ChangeEditMacroNameIcon" })
        Settled()
        if tip:IsVisible() then
            return Fail("it stands over the name and icon view")
        end
        store:Dispatch({ type = "CancelEditMacroNameIcon" })
        Settled()
        if not tip:IsVisible() then
            return Fail("it did not come back with the text")
        end
        store:Dispatch({ type = "EditMacroBody", text = "/say one" })
        Settled()
        if tip:IsVisible() then
            return Fail("it stands over a text put back as it was")
        end
        return Pass("up while changed, under [Save], and the typing left alone")
    end,
})

--- Needs the game: the client's clamping of the main window, and of the macro window beside it.
RegisterTest("UI v2: [Save] and its balloon are on the screen wherever the main window is put", {
    description = "With the main window pushed past each corner and to the middle, the macro window's [Save] and the whole balloon stay on the screen",
    run = function()
        local window, save, tip, store = OpenMacroWindow("/say one")
        local main = DebindUIWindow
        local left, top = main:GetLeft(), main:GetTop()
        AddTeardown(function()
            main:ClearAllPoints()
            main:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        end)
        store:Dispatch({ type = "EditMacroBody", text = "/say two" })
        Settled()
        for _, place in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "CENTER" }) do
            local x = place:find("LEFT") and -100 or place:find("RIGHT") and 100 or 0
            local y = place:find("BOTTOM") and -100 or place:find("TOP") and 100 or 0
            main:ClearAllPoints()
            main:SetPoint(place, UIParent, place, x, y)
            window:UpdateSide()
            for name, frame in pairs({ ["[Save]"] = save, ["the balloon"] = tip }) do
                if not frame:IsVisible() then
                    return Fail(name .. " is not shown")
                end
                if frame:GetLeft() < -1 or frame:GetRight() > UIParent:GetWidth() + 1
                    or frame:GetBottom() < -1 or frame:GetTop() > UIParent:GetHeight() + 1 then
                    return Fail(format("%s, main window at %s: %.0f..%.0f by %.0f..%.0f on a screen of %.0f by %.0f", name, place,
                        frame:GetLeft(), frame:GetRight(), frame:GetBottom(), frame:GetTop(), UIParent:GetWidth(), UIParent:GetHeight()))
                end
            end
        end
        return Pass("on the screen from every corner and the middle")
    end,
})

--- Needs the game: a real search box, which the draw has to empty, and the row's frame in the real ScrollBox.
RegisterTest("UI v2: a jump to an action the search hides empties the box and shows its row", {
    description = "With the search typed so that an action is off the list, going to it as the Switches tab does leaves the box empty and the action's row on screen",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function() Kit.CleanupActions() end)
        local action = Kit.InsertAction({ type = Constants.MACROTEXT, value = "/say jump" })
        local copy = DebindPrivate.CopyOfAction(action)
        store:Dispatch({ type = "OverviewSearch", text = "no action is called this" })
        store:Dispatch({ type = "SelectPanel", panel = "switches" })
        Settled()
        store:Dispatch({ type = "GoToAction", action = copy })
        Settled()
        local overview = DebindUIWindow.Overview
        if overview.SearchBox:GetText() ~= "" then
            return Fail(format("the box still holds %q", overview.SearchBox:GetText()))
        end
        local found
        ListBox():ForEachFrame(function(frame, elementData)
            if elementData.item == copy and frame:IsVisible() then
                found = true
            end
        end)
        if not found then
            return Fail("the action has no row on screen")
        end
        return Pass("the search emptied and the row shown")
    end,
})

--- Needs the game: the portrait is a texture of the client's frame, which nothing else reads back.
RegisterTest("UI v2: the main window and the catalog wear the addon's icon as their portrait", {
    description = "Both PortraitFrameTemplate windows hold Constants.ADDON_ICON in their portrait once opened",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function()
            store:Dispatch({ type = "CloseCatalog" })
            Settled()
        end)
        store:Dispatch({ type = "ToggleCatalog" })
        Settled()
        local icon = Constants.ADDON_ICON
        for name, window in pairs({ main = DebindUIWindow, catalog = DebindUICatalog }) do
            local texture = window:GetPortrait():GetTexture()
            if texture ~= icon then
                return Fail(format("the %s window's portrait holds %s, not %s", name, tostring(texture), tostring(icon)))
            end
        end
        return Pass("both portraits hold the addon's icon")
    end,
})

--- Needs the game: the client's reading of a Size with only a width, on the bar a heading cell holds.
RegisterTest("UI v2: a catalog heading's bar has the extent of a bar, not nothing", {
    description = "On every tab with headings, each heading's bar is shown, 484 wide and 26 high, and its title has a width",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function()
            store:Dispatch({ type = "CloseCatalog" })
            Settled()
        end)
        store:Dispatch({ type = "ToggleCatalog" })
        Settled()
        store:Dispatch({ type = "CatalogTab", tab = "special" })
        Settled()
        local seen = 0
        local bad
        DebindUICatalog.ScrollBox:ForEachFrame(function(cell)
            local bar = cell.Bar
            if bar and not bad then
                seen = seen + 1
                local width, height = bar:GetSize()
                -- The client answers a size in scaled pixels (483.99994 for 484), so an exact match is never met.
                if not bar:IsShown() or math.abs(width - 484) > 0.01 or math.abs(height - 26) > 0.01
                    or bar:GetTitleRegion():GetStringWidth() <= 0 then
                    bad = format("%s: shown %s, %sx%s", tostring(bar:GetTitleRegion():GetText()), tostring(bar:IsShown()), tostring(width), tostring(height))
                end
            end
        end)
        if seen == 0 then
            return Fail("no heading on the Special tab")
        end
        if bad then
            return Fail("a heading's bar is not drawn as a bar: " .. bad)
        end
        return Pass(format("%d heading bars, each 484x26 with a title", seen))
    end,
})

--- Needs the game: the catalog's grid of real cells, and the title's width as the client measures it.
RegisterTest("UI v2: the (i) on a catalog heading stands where its title ends and opens that group's page", {
    description = "On the Special tab each heading with a page shows an (i) just past its title; pressing it shows that page and does not fold the group",
    run = function()
        OpenV2()
        local store = DebindUIWindow.store
        AddTeardown(function()
            CloseHelp()
            store:Dispatch({ type = "CloseCatalog" })
            Settled()
        end)
        store:Dispatch({ type = "ToggleCatalog" })
        Settled()
        store:Dispatch({ type = "CatalogTab", tab = "special" })
        Settled()
        local bars = {}
        DebindUICatalog.ScrollBox:ForEachFrame(function(cell)
            if cell.Bar and cell.Bar.HelpLink then
                bars[#bars + 1] = cell.Bar
            end
        end)
        local linked = {}
        for _, bar in ipairs(bars) do
            if bar.HelpLink:IsShown() then
                linked[#linked + 1] = bar
            end
        end
        if #linked == 0 then
            return Fail(format("%d headings on the tab and none has an (i)", #bars))
        end
        for _, bar in ipairs(linked) do
            local title = bar:GetTitleRegion()
            local gap = bar.HelpLink:GetLeft() - (title:GetLeft() + title:GetStringWidth())
            if gap < 0 or gap > 12 then
                return Fail(format("the (i) of %s is %.1f past the title's end", title:GetText(), gap))
            end
        end
        local function Folded()
            local count = 0
            for _ in pairs(store.model.state.catalog.collapsed) do
                count = count + 1
            end
            return count
        end
        local foldedBefore = Folded()
        local page = linked[1].HelpLink.page
        linked[1].HelpLink:Click()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the press did not show the help window")
        end
        HelpSettled()
        if DebindUIHelp.topic ~= page then
            return Fail(format("the press showed %s, not %s", tostring(DebindUIHelp.topic), tostring(page)))
        end
        if Folded() ~= foldedBefore then
            return Fail("the press folded a group")
        end
        return Pass(format("%d headings with an (i), each just past its title; one opened %s", #linked, page))
    end,
})

--- **The questions asked before a Switch is made or merged, and the merge list.** What the model asks and
--- what an answer writes are the specs'. Needs the game: the client's popups, their buttons and the
--- context menu's rows.
local KIT_SWITCHES = { "$kitasked", "$kitkept", "$kitcaller" }

--- The Switches panel up, and the case's switches taken out again after it. Called ahead of what a case
--- makes, so that the teardown stands before anything it has to take out.
local function OpenSwitches()
    AddTeardown(function()
        for _, name in ipairs(KIT_SWITCHES) do
            DebindPrivate.DeleteSwitch(name)
        end
    end)
    OpenV2()
    DebindUIWindow.store:Dispatch({ type = "SelectPanel", panel = "switches" })
    Settled()
end

local function Send(command)
    DebindUIWindow.store:Dispatch(command)
    Settled()
end

--- Needs the game: the caption's width as the client measures it, and the (i) that hangs off its end.
RegisterTest("UI v2: the (i) of the Switches panel stands just past How it works here and opens its page", {
    description = "With a Switch picked, the (i) is shown on the caption's line just past its end, clear of the dropdown under it; pressing it shows the switch-on-or-off page and pressing it again closes it",
    run = function()
        local name = KIT_SWITCHES[1]
        OpenSwitches()
        AddTeardown(CloseHelp)
        DebindPrivate.CreateSwitch(name)
        Send({ type = "PickSwitch", name = name })
        Send({ type = "PickDetailTab", tab = "settings" })
        local settings = DebindUIWindow.Switches.Settings
        local button, label = settings.HelpLink, settings.ModeLabel
        if not button:IsVisible() then
            return Fail("the (i) is not shown")
        end
        local gap = button:GetLeft() - (label:GetLeft() + label:GetStringWidth())
        if gap < 0 or gap > 12 then
            return Fail(format("the (i) is %.1f past the caption's end", gap))
        end
        local off = (button:GetTop() + button:GetBottom()) / 2 - (label:GetTop() + label:GetBottom()) / 2
        if math.abs(off) > 4 then
            return Fail(format("the (i) is %.1f off the caption's line", off))
        end
        button:Click()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the press did not show the help window")
        end
        HelpSettled()
        if DebindUIHelp.topic ~= "switch-on-or-off" then
            return Fail("the press showed " .. tostring(DebindUIHelp.topic))
        end
        button:Click()
        HelpSettled()
        if DebindUIHelp:IsShown() then
            return Fail("the second press did not close the page")
        end
        return Pass("just past the caption; opened its page and closed it again")
    end,
})

local function Popup(which)
    local _, dialog = StaticPopup_Visible(which)
    return dialog
end

RegisterTest("UI v2: a Switch made under a name an action uses asks first", {
    description = "The name typed into the New Switch box brings up a yes or no: No makes nothing, Yes makes the Switch",
    run = function()
        local name = KIT_SWITCHES[1]
        OpenSwitches()
        InsertAction({ type = Constants.SPELL, value = 585, conditions = { [name] = true } })

        local function Type()
            Send({ type = "AskNewSwitch" })
            local box = Popup("GENERIC_INPUT_BOX")
            if not box then
                return nil
            end
            box:GetEditBox():SetText(strsub(name, 2))
            box:GetButton1():Click()
            Settled()
            return Popup("GENERIC_CONFIRMATION")
        end

        local question = Type()
        if not question then
            return Fail("no question after the name")
        end
        if DebindPrivate.Switches[name] then
            return Fail("made before the answer")
        end
        -- No snapshot holds the kit's name, so the question points at none.
        local L = DebindPrivate.L
        if question.data.text_arg1 ~= format(L["SWITCH_CREATE_USED_CONFIRM_NO_SNAPSHOT"], format(L["COUNT_ACTIONS"], 1), name) then
            return Fail("asked " .. tostring(question.data.text_arg1))
        end
        question:GetButton2():Click()
        Settled()
        if DebindPrivate.Switches[name] or Popup("GENERIC_CONFIRMATION") then
            return Fail("No did not leave it unmade")
        end

        question = Type()
        if not question then
            return Fail("no question the second time")
        end
        question:GetButton1():Click()
        Settled()
        if not DebindPrivate.Switches[name] then
            return Fail("Yes made nothing")
        end
        return Pass("asked, No made nothing, Yes made it")
    end,
})

RegisterTest("UI v2: a merge asks before it writes", {
    description = "The merge question counts the action and names the Switch asking the two for opposite things; Cancel keeps both",
    run = function()
        local loser, winner, caller = KIT_SWITCHES[1], KIT_SWITCHES[2], KIT_SWITCHES[3]
        OpenSwitches()
        DebindPrivate.CreateSwitch(loser)
        DebindPrivate.CreateSwitch(winner)
        DebindPrivate.CreateSwitch(caller)
        DebindPrivate.SetSwitchAnswer(caller, nil, Constants.SWITCH_MODES.EXPR)
        DebindPrivate.SetSwitchExpression(caller, nil, "[" .. loser .. ",no" .. winner .. "]")
        InsertAction({ type = Constants.SPELL, value = 585, conditions = { [loser] = true, [winner] = false } })
        Settled()

        Send({ type = "AskMergeSwitch", name = loser, into = winner })
        local question = Popup("GENERIC_CONFIRMATION")
        if not question then
            return Fail("no merge question")
        end
        local L = DebindPrivate.L
        local opposite = format(L["SWITCH_OPPOSITES_ACTIONS_AND_SWITCH"], format(L["COUNT_ACTIONS"], 1), caller)
        local asked = format(L["SWITCH_MERGE_CONFIRM"], loser, winner) .. "|n|n" .. opposite
        if question.data.text_arg1 ~= asked then
            return Fail("asked " .. tostring(question.data.text_arg1))
        end
        question:GetButton2():Click()
        Settled()
        if not (DebindPrivate.Switches[loser] and DebindPrivate.Switches[winner]) then
            return Fail("Cancel merged them")
        end

        Send({ type = "AskMergeSwitch", name = loser, into = winner })
        question = Popup("GENERIC_CONFIRMATION")
        if not question then
            return Fail("no merge question the second time")
        end
        question:GetButton1():Click()
        Settled()
        if DebindPrivate.Switches[loser] or not DebindPrivate.Switches[winner] then
            return Fail("Merge did not leave the one merged into alone")
        end
        return Pass("asked with the count, Cancel kept both, Merge kept the winner")
    end,
})

RegisterTest("UI v2: the merge list greys a Switch whose macro conditional uses the one merged", {
    description = "In the menu that the delete question's second answer opens, that row cannot be picked",
    run = function()
        local loser, other, caller = KIT_SWITCHES[1], KIT_SWITCHES[2], KIT_SWITCHES[3]
        OpenSwitches()
        DebindPrivate.CreateSwitch(loser)
        DebindPrivate.CreateSwitch(other)
        Kit.Write(function()
            DebindPrivate.Switches[caller] = { mode = Constants.SWITCH_MODES.EXPR, expr = "[" .. loser .. "]" }
        end)
        Settled()
        AddTeardown(function() Menu.GetManager():CloseMenus() end)

        Send({ type = "AskDeleteSwitch", name = loser })
        local question = Popup("DEBIND_SWITCH_DELETE")
        if not question then
            return Fail("no delete question")
        end
        question:GetButton2():Click()
        Settled()

        local menu = Menu.GetManager():GetOpenMenu()
        if not menu then
            return Fail("no menu of the others")
        end
        local enabled = {}
        menu:EnumerateElementDescriptions(function(_, description)
            local text = MenuUtil.GetElementText(description)
            if text then
                enabled[text] = description:IsEnabled()
            end
        end)
        if enabled[other] ~= true or enabled[caller] ~= false then
            return Fail(format("%s enabled %s, %s enabled %s", other, tostring(enabled[other]), caller, tostring(enabled[caller])))
        end
        return Pass("the caller's row is grey, the other one is not")
    end,
})

--- **Needs the game: the client's edit box cuts what `SetText` puts past the limit it has at that moment**, and the
--- limit is set by the popup's own `OnShow`. A profile from before names had a limit can hold a longer one.
RegisterTest("UI v2: the rename box opens on a 40 letter name whole", {
    description = "Renaming a Switch whose name is longer than a new one may be shows all of it, and the name cut down by a letter in the box is refused as too long and writes nothing",
    run = function()
        local bare = string.rep("kitlongone", 4)
        local name = "$" .. bare
        AddTeardown(function() DebindPrivate.DeleteSwitch(name) end)
        OpenSwitches()
        Kit.Write(function() DebindPrivate.Switches[name] = { mode = Constants.SWITCH_MODES.MANUAL } end)
        Send({ type = "PickSwitch", name = name })
        Send({ type = "AskRenameSwitch", name = name })
        local dialog = Popup("GENERIC_INPUT_BOX")
        if not dialog then
            return Fail("no box to rename in")
        end
        if dialog:GetEditBox():GetText() ~= bare then
            return Fail(format("the box opened on %q", dialog:GetEditBox():GetText()))
        end
        dialog:GetEditBox():SetText(strsub(bare, 1, -2))
        dialog:GetButton1():Click()
        Settled()
        if not DebindPrivate.Switches[name] or DebindPrivate.Switches[strsub(name, 1, -2)] then
            return Fail("a name of 39 letters was taken")
        end
        return Pass("40 letters in the box, and 39 of them refused")
    end,
})

--- Needs the game for the same cut, and for the focus: the commit is the client's `OnEditFocusLost`.
RegisterTest("UI v2: the macro conditional box keeps one longer than a reader may type", {
    description = "A stored macro conditional over 100 letters shows whole, is the same after the box is entered and left, and is stored as edited when it is made shorter",
    run = function()
        local name = KIT_SWITCHES[1]
        local long = "[nocombat" .. string.rep(",nostealth", 19) .. "]"
        local shorter = "[nocombat" .. string.rep(",nostealth", 15) .. "]"
        OpenSwitches()
        Kit.Write(function()
            DebindPrivate.Switches[name] = { mode = Constants.SWITCH_MODES.EXPR, expr = long }
        end)
        Send({ type = "PickSwitch", name = name })
        Send({ type = "PickDetailTab", tab = "settings" })
        local box = DebindUIWindow.Switches.Settings.ExprBox
        if box:GetText() ~= long then
            return Fail(format("the box shows %d of %d letters", #box:GetText(), #long))
        end
        box:SetFocus()
        if not box:HasFocus() then
            return Fail("the box did not take the focus")
        end
        box:ClearFocus()
        Settled()
        if DebindPrivate.Switches[name].expr ~= long then
            return Fail(format("entered and left, it is stored as %q", tostring(DebindPrivate.Switches[name].expr)))
        end
        box:SetFocus()
        box:SetText(shorter)
        box:ClearFocus()
        Settled()
        if DebindPrivate.Switches[name].expr ~= shorter then
            return Fail(format("made shorter, it is stored as %q", tostring(DebindPrivate.Switches[name].expr)))
        end
        return Pass(format("%d letters kept, then %d stored", #long, #shorter))
    end,
})

--- The settings screen up, on the client's own checkboxes, dropdowns and slider. What each sends and
--- when is headless (`settings_spec`), over stand-ins for the three.
local function OpenSettings()
    OpenV2()
    Send({ type = "ShowSettings" })
    return DebindUIWindow.Settings
end

--- The frame of a row by its id, with the row it was drawn from.
local function SettingsRow(panel, id)
    for i, row in ipairs(UIParts().Settings.View().rows) do
        if row.id == id and row.value ~= nil then
            return panel.rows[i], row
        end
    end
    error("no settings row " .. id, 0)
end

RegisterTest("UI v2: the settings screen stands alone in the window and [Back] leads to the panel", {
    description = "The panel, the tabs and the window's background give way to it, and the gear stands over the border",
    run = function()
        local panel = OpenSettings()
        local window = DebindUIWindow
        if not panel:IsVisible() or window.Overview:IsShown() or window.PanelTabs:IsShown() then
            return Fail("the screen does not stand alone")
        end
        if window.Bg:IsShown() or window.TopTileStreaks:IsShown() then
            return Fail("the window's background is drawn over the screen's")
        end
        if not window.SettingsButton:IsVisible() or window.SettingsButton:GetFrameLevel() <= window.NineSlice:GetFrameLevel() then
            return Fail("the border is drawn over the gear")
        end
        if window.CombatNotice:GetBottom() < panel.BackButton:GetTop() then
            return Fail("[Back] stands on the line that says changes wait for the end of the fight")
        end
        panel.BackButton:Click()
        Settled()
        if panel:IsShown() or not window.Overview:IsShown() or not window.PanelTabs:IsShown() or not window.Bg:IsShown() then
            return Fail("[Back] did not bring the panel back")
        end
        return Pass("alone, and back")
    end,
})

RegisterTest("UI v2: ESC on the settings screen goes back and leaves the window up", {
    description = "The first ESC takes the screen down, the second the window",
    run = function()
        local panel = OpenSettings()
        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if panel:IsShown() or not DebindUIWindow:IsShown() then
            return Fail("the first ESC did not go back to the panel")
        end
        DebindUIWindow:OnKeyDown("ESCAPE")
        DebindUIWindow:Hide()
        Settled()
        if DebindUIWindow:IsShown() then
            return Fail("the second ESC did not close the window")
        end
        return Pass("back, then closed")
    end,
})

RegisterTest("UI v2: nothing the settings screen says is cut", {
    description = "Every label in its row, and every choice on the button of its dropdown, in the font and the language of this client",
    run = function()
        local panel = OpenSettings()
        local rows = UIParts().Settings.View().rows
        local choices = 0
        for i, row in ipairs(rows) do
            local frame = panel.rows[i]
            local text = frame.Text:GetText()
            if frame.Text:IsTruncated() or frame.Text:GetStringHeight() > frame:GetHeight() then
                return Fail("cut: " .. tostring(text))
            end
            if row.kind == "choice" then
                local dropdown = frame.Control.Dropdown
                local room = dropdown.Text:GetWidth()
                local measure = frame:CreateFontString(nil, "ARTWORK")
                measure:SetFontObject(dropdown.Text:GetFontObject())
                local wide
                for _, description in dropdown:GetMenuDescription():EnumerateElementDescriptions() do
                    local label = MenuUtil.GetElementText(description)
                    measure:SetText(label or "")
                    choices = choices + (label and 1 or 0)
                    if measure:GetUnboundedStringWidth() > room then
                        wide = format("%s is %.0f wide in %.0f", tostring(label), measure:GetUnboundedStringWidth(), room)
                    end
                end
                measure:SetText("")
                if wide then
                    return Fail("cut: " .. wide)
                end
            end
        end
        if choices == 0 then
            return Fail("no dropdown gave its choices")
        end
        for _, button in ipairs({ panel.BackButton, panel.ReloadButton, panel.DefaultsButton }) do
            if button:GetFontString():IsTruncated() then
                return Fail("cut: " .. tostring(button:GetText()))
            end
        end
        return Pass(format("%d rows, %d choices", #rows, choices))
    end,
})

RegisterTest("UI v2: a box, a dropdown's stepper and the slider's stepper write the setting and show it", {
    description = "Each is pressed on the client's own control; the option moves, the control shows it, and the stepper goes dark at the end",
    run = function()
        local GetOption, SetOption = DebindPrivate.GetOption, DebindPrivate.SetOption
        for _, name in ipairs({ "selfCast", "hoverCastMode", "stateDriverPeriod" }) do
            local held = GetOption(name)
            AddTeardown(function() SetOption(name, held) end)
        end
        SetOption("selfCast", true)
        SetOption("hoverCastMode", "unitframe")
        SetOption("stateDriverPeriod", 0.2)
        local panel = OpenSettings()

        local box = SettingsRow(panel, "selfCast").Checkbox
        if not box:GetChecked() then
            return Fail("the box is not ticked")
        end
        box:Click()
        Settled()
        if GetOption("selfCast") ~= false or box:GetChecked() then
            return Fail("the box: " .. tostring(GetOption("selfCast")) .. ", shown " .. tostring(box:GetChecked()))
        end

        local control = SettingsRow(panel, "hoverCastMode").Control
        local before = control.Dropdown.Text:GetText()
        control.IncrementButton:Click()
        Settled()
        if GetOption("hoverCastMode") ~= "mouseover" then
            return Fail("the dropdown's stepper left " .. tostring(GetOption("hoverCastMode")))
        end
        if control.Dropdown.Text:GetText() == before or control.IncrementButton:IsEnabled() or not control.DecrementButton:IsEnabled() then
            return Fail("the dropdown or its steppers did not follow")
        end

        local period = SettingsRow(panel, "stateDriverPeriod").Control
        if period.Forward:IsEnabled() then
            return Fail("the slider does not stand at its end")
        end
        period.Back:Click()
        Settled()
        local value = GetOption("stateDriverPeriod")
        if math.abs(value - 0.19) > 0.0001 or period.RightText:GetText() ~= "0.19" then
            return Fail(format("the slider's stepper left %s, shown %s", tostring(value), tostring(period.RightText:GetText())))
        end
        period.Forward:Click()
        Settled()
        if GetOption("stateDriverPeriod") ~= 0.2 then
            return Fail("the slider's end is not the default: " .. tostring(GetOption("stateDriverPeriod")))
        end
        return Pass("all three wrote and followed")
    end,
})

RegisterTest("UI v2: the balloon at the gear stands under it until it is closed", {
    description = "Its arrow points at the gear, its text is inside it, the settings screen is clear of it, and closed it does not stand at the next opening",
    run = function()
        OpenV2()
        DebindUIWindow.CloseButton:Click()
        Settled()
        local vars = DebindUIVars2
        local held = vars.tipsSeen and vars.tipsSeen.settingsGear
        AddTeardown(function()
            vars.tipsSeen = vars.tipsSeen or {}
            vars.tipsSeen.settingsGear = held
        end)
        if vars.tipsSeen then
            vars.tipsSeen.settingsGear = nil
        end
        ToggleV2()
        Settled()
        local gear = DebindUIWindow.SettingsButton
        local tip = gear.Tip
        if not tip:IsVisible() then
            return Fail("it does not stand")
        end
        local arrowX, gearX = tip.Arrow:GetCenter(), gear:GetCenter()
        if math.abs(arrowX - gearX) > gear:GetWidth() then
            return Fail(format("the arrow is at %.1f and the gear at %.1f", arrowX, gearX))
        end
        if tip.Text:GetTop() > tip:GetTop() or tip.Text:GetBottom() < tip.OkayButton:GetTop() then
            return Fail("the text runs out of the box or over its button")
        end
        Send({ type = "ToggleSettings" })
        Settled()
        if tip:IsShown() then
            return Fail("it stands over the buttons of the settings screen")
        end
        Send({ type = "ToggleSettings" })
        Settled()
        if not tip:IsVisible() then
            return Fail("it did not come back with the panel")
        end
        tip.OkayButton:Click()
        Settled()
        if tip:IsShown() then
            return Fail("closed, it stands")
        end
        ToggleV2()
        Settled()
        ToggleV2()
        Settled()
        if tip:IsShown() then
            return Fail("closed, it came back with the window")
        end
        return Pass("under the gear, off the settings screen, and gone once closed")
    end,
})
