local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants, LLL, DebindUI
Kit.OnDebind(function(private)
    DebindPrivate, Constants, LLL, DebindUI = private, private.Constants, private.L, private.DebindUI
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local PanelID = Kit.PanelID
local AddTeardown = Kit.AddTeardown
local GetTestLayer = Kit.GetTestLayer
local InsertAction = Kit.InsertAction
local CleanupActions = Kit.CleanupActions
local ApplyBindings = Kit.ApplyBindings
local KeyMapOrder = Kit.KeyMapOrder

--- One spec index of this character that is not the one being played, or nil where there is none.
local function OffSpecIndex()
    local current = C_SpecializationInfo.GetSpecialization()
    local count = C_SpecializationInfo.GetNumSpecializationsForClassID(select(3, UnitClass("player"))) or 0
    for index = 1, count do
        if index ~= current then
            return index
        end
    end
    return nil
end

-- **A row of another spec's layer draws that spec's spells** (`showing-live-bindings-in-storage.md`
-- 4-3). What the tooltip draws for a spec is asked headless (`display_spec.lua`); what only the game
-- runs is the two row mixins handing their layer to it. Both rows carry a layer **ID**, and reading
-- it as a layer table raises on every hover of the row.
RegisterTest("Panels: an off-spec row's tooltip is that spec's", {
    description = "Hovering a Layers-tab row and an order-list row of another spec's layer draws that spec's spells, without an error",
    applies = function()
        if not OffSpecIndex() then
            return false, "this character has one specialization"
        end
        return true
    end,
    run = function()
        local spec = OffSpecIndex()
        local layerID = DebindPrivate.GetLayerID(spec, true)
        local action = { type = Constants.DISPEL }

        local function TooltipText()
            local lines = {}
            for i = 1, GameTooltip:NumLines() do
                lines[#lines + 1] = _G["GameTooltipTextLeft" .. i]:GetText() or ""
            end
            return table.concat(lines, "\n")
        end

        local layerRow = CreateFrame("Button", nil, UIParent)
        Mixin(layerRow, DebindLayerRowMixin)
        layerRow.GetElementData = function() return { action = action, layer = layerID } end
        local orderLine = CreateFrame("Button", nil, UIParent)
        Mixin(orderLine, DebindOrderLineMixin)
        orderLine.GetElementData = function()
            return { row = { action = action, layerID = layerID, offWorld = true, specRank = spec } }
        end
        AddTeardown(function()
            layerRow:OnLeave()
            orderLine:OnLeave()
        end)

        for name, row in pairs({ ["Layers tab"] = layerRow, ["order list"] = orderLine }) do
            local ok, err = pcall(row.OnEnter, row)
            if not ok then
                return Fail(format("the %s row raised: %s", name, tostring(err)))
            end
            local text = TooltipText()
            row:OnLeave()
            if not text:find(LLL["LINE_TOOLTIP_SPELLS_BY_SPEC"], 1, true) then
                return Fail(format("the %s row drew the spec being played: %s", name, text))
            end
        end
        return Pass(format("both rows drew spec %d's", spec))
    end,
})

-- **The panel is always there; what can be missing is what it reads.** `EnsureStore` asks whether
-- `DebindPrivate.Store` was handed over, not whether the addon is loaded - the addon can be in
-- memory having handed over nothing, and every caller dereferences that table. Asking
-- `IsAddOnLoaded` reads as the natural thing to write (it was, first), and it turns this fallback
-- into an error on the tab.
RegisterTest("Panels: no store means no panel, not an error", {
    description = "With no Store to be had, ResolvePanel answers nil and MissingPanel stands",
    run = function()
        local saved = DebindPrivate.Store
        if not saved then
            return Fail("there is no Store to begin with, this test has nothing to measure")
        end
        AddTeardown(function() DebindPrivate.Store = saved end)

        -- Found while the store is there; with it gone the storage seat resolves to nothing.
        local storageID, overviewID = PanelID("StoragePanel"), PanelID("OverviewPanel")
        DebindPrivate.Store = nil
        local storagePanel = DebindFrame:ResolvePanel(storageID)
        local overviewPanel = DebindFrame:ResolvePanel(overviewID)
        DebindPrivate.Store = saved

        if storagePanel ~= nil then
            return Fail("no Store and it handed over the storage panel, which indexes nil behind that")
        end
        -- Overview reads none of it, so it must not be dragged down with them.
        if overviewPanel == nil then
            return Fail("the overview, which has nothing to do with Store, was blocked too")
        end

        return Pass("import is blocked and the overview stands")
    end,
})

--- **The button is the only door, so it opens the case.** It is grey exactly when the sweep finds
--- nothing, so a lit button is a promise, and `RemoveDuplicateActions` walking a second time on the
--- press is what keeps that promise from resting on a cached answer. Gate the two on different walks
--- and a lit button starts answering `REMOVE_DUPLICATES_NONE`. Both halves are frame questions:
--- what `UpdateButtons` left the button's enabled state at, and whether the press put the client's
--- confirmation up.
---
--- **This is the only path in the addon that deletes with no way back, so the kit is where it gets
--- pressed.** The headless spec stops at `CollectDuplicateActions` handing back a list
--- (`tests/identity_spec.lua`). Between that list and the profile afterwards lie the press, the
--- client's confirmation and `DeleteActions` renumbering what is left, and the reader says yes to
--- all of it at once.
---
--- **Every action here carries a condition, and the two kinds carry different ones.** The solver
--- drops a binding a higher one already covers, so two unconditional actions on one key leave a
--- single row in the key map and `KeyMapOrder` stops being able to say what survived. Different
--- axes keep both, which is what lets the last check ask whether the key still does what it did.
---
--- **Crossing layers is left to the headless spec.** A run is isolated to one layer
--- (`SetIsolated`), so a second one here would be a stand-in of my own making, measured against the
--- same walk the spec already measures against a profile that really has two.
RegisterTest("Duplicates: the clean up button is lit only for a duplicate, and its press takes the copy that never fires", {
    description = "Dark with its reason where there is no duplicate, lit where there is; pressed and confirmed, what it removes and what it leaves",
    run = function()
        local KEY = "CTRL-ALT-F8"

        if not DebindFrame:IsShown() then
            DebindFrame:Show()
            AddTeardown(function() DebindFrame:CloseWindow() end)
        end
        DebindFrame:SelectPanel(PanelID("OverviewPanel"))

        AddTeardown(function() StaticPopup_Hide("GENERIC_CONFIRMATION") end)
        AddTeardown(CleanupActions)

        local cleanUp = DebindFrame.OverviewPanel.PortraitRow.CleanUpPortrait

        --- The action while it is still in the layer, nil once it has been deleted. The table it
        --- was is still in hand either way, so asking it is no answer.
        local function Living(action)
            for _, candidate in GetTestLayer():Enumerate() do
                if candidate == action then
                    return candidate
                end
            end
            return nil
        end

        --- One group's `seq` on `KEY`, smallest first, as a string. The group is `(key, arrivalID)`.
        local function GroupSeqs(arrivalID)
            local out = {}
            for _, action in GetTestLayer():Enumerate() do
                if action.key == KEY and action.arrivalID == arrivalID then
                    out[#out + 1] = action.seq or -1
                end
            end
            table.sort(out)
            for i = 1, #out do
                out[i] = tostring(out[i])
            end
            return table.concat(out, " ")
        end

        --- Presses the button and says yes to what comes up.
        ---
        --- **The reference key is read before anything is clicked.** `GENERIC_CONFIRMATION` is the
        --- client's shared dialog and `StaticPopup_Visible` hands back whichever went up first, so
        --- pressing blind is pressing a stranger's [Yes].
        local function SweepAndAccept()
            DebindFrame:Update()
            if not cleanUp:IsEnabled() then
                return "a duplicate was stood up and the clean up button is dark"
            end
            if cleanUp.disabledReason ~= nil then
                return "the lit button is still holding the reason it was dark"
            end
            cleanUp:Click()
            if not StaticPopup_IsCustomGenericConfirmationShown("DebindDeleteConfirmation") then
                return "pressing it brought up no confirmation"
            end
            local _, dialog = StaticPopup_Visible("GENERIC_CONFIRMATION")
            if not dialog or not dialog.data
                or dialog.data.referenceKey ~= "DebindDeleteConfirmation" then
                return "a confirmation that is not ours is standing in front"
            end
            dialog:GetButton1():Click()
            ApplyBindings()
            return nil
        end

        -- 0. Nothing the sweep would find: dark, and saying why. Grey with no reason on the tooltip
        --    is a button that cannot say why.
        CleanupActions()
        DebindFrame:Update()
        if cleanUp:IsEnabled() then
            return Fail("there is no duplicate at all and the clean up button is lit")
        end
        if cleanUp.disabledReason ~= LLL["REMOVE_DUPLICATES_NONE"] then
            return Fail("the dark button is not holding a reason")
        end

        -- 1. One duplicate inside my group, and one inside the arrival group sitting on the same
        --    key. Both have to be caught at once, and afterwards neither group may have touched the
        --    other's numbers.
        CleanupActions()
        local keeper = InsertAction({ type = Constants.SPELL, value = 1, key = KEY, stealth = true })
        local twinA = InsertAction({ type = Constants.SPELL, value = 2, key = KEY, combat = true })
        local twinB = InsertAction({ type = Constants.SPELL, value = 2, key = KEY, combat = true })
        local badgedA = InsertAction({ type = Constants.SPELL, value = 3, key = KEY,
            arrivalID = 7, combat = true })
        local badgedB = InsertAction({ type = Constants.SPELL, value = 3, key = KEY,
            arrivalID = 7, combat = true })
        ApplyBindings()

        -- **The premise: each group starts at 1 of its own.** Without that there is no telling what
        -- the number checks below measure.
        if GroupSeqs(nil) ~= "1 2 3" or GroupSeqs(7) ~= "1 2" then
            return Fail(format("the board did not stand. mine [%s], arrival [%s]",
                GroupSeqs(nil), GroupSeqs(7)))
        end
        local loser, winner = twinB, twinA
        if twinB.seq < twinA.seq then
            loser, winner = twinA, twinB
        end

        local err = SweepAndAccept()
        if err then return Fail(err) end

        if Living(loser) then
            return Fail("the one with the higher seq was not deleted")
        end
        if not Living(winner) or not Living(keeper) then
            return Fail("the one that fires first was deleted")
        end
        if not Living(badgedA) or Living(badgedB) then
            return Fail("the duplicate inside the arrival group was missed, or the wrong one was caught")
        end
        -- **Each group is 1..n again within itself.** Numbered across the two together, the arrival
        -- carries 3 and my group fills 1..3.
        if GroupSeqs(nil) ~= "1 2" then
            return Fail(format("my group's numbers do not run on after the delete: [%s]", GroupSeqs(nil)))
        end
        if GroupSeqs(7) ~= "1" then
            return Fail(format("the arrival was numbered mixed in with my group: [%s]", GroupSeqs(7)))
        end
        if KeyMapOrder(KEY) ~= "1 2" then
            return Fail(format("what that key did changed after the delete: [%s]", KeyMapOrder(KEY)))
        end

        -- 2. An arrival that came as an exact copy of one of mine. **While the badge is on it
        --    reaches no key at all** (`BuildKeyMap`), so keeping that one and deleting mine takes
        --    away something the key was doing. Because each group numbers from 1, the arrival's
        --    `seq` can be lower than mine, and ordering on `seq` alone loses in exactly that way.
        CleanupActions()
        local first = InsertAction({ type = Constants.SPELL, value = 1, key = KEY, stealth = true })
        local mine = InsertAction({ type = Constants.SPELL, value = 4, key = KEY, combat = true })
        local badged = InsertAction({ type = Constants.SPELL, value = 4, key = KEY,
            arrivalID = 9, combat = true })
        ApplyBindings()

        if KeyMapOrder(KEY) ~= "1 4" then
            return Fail(format("the board did not stand. the key is [%s]", KeyMapOrder(KEY)))
        end
        if not (badged.seq and mine.seq and badged.seq < mine.seq) then
            return Fail(format("arrival %s, mine %s. not what this board set out to measure",
                tostring(badged.seq), tostring(mine.seq)))
        end

        err = SweepAndAccept()
        if err then return Fail(err) end

        if not Living(mine) or not Living(first) then
            return Fail("the badged copy was kept and my action was deleted")
        end
        if Living(badged) then
            return Fail("the arrival's copy was not deleted")
        end
        if KeyMapOrder(KEY) ~= "1 4" then
            return Fail(format("the confirmation said no key would change and one did: [%s]",
                KeyMapOrder(KEY)))
        end

        -- 3. When there is none at all. **The button cannot reach this branch** (it is greyed), so
        --    it is called outright. That it is greyed is what step 0 measures.
        CleanupActions()
        InsertAction({ type = Constants.SPELL, value = 1, key = KEY, combat = true })
        ApplyBindings()
        DebindFrame:Update()
        if cleanUp:IsEnabled() then
            return Fail("there is no duplicate and the clean up button is lit")
        end

        local said
        local realDisplay = DebindPrivate.DisplayMessage
        DebindPrivate.DisplayMessage = function(message) said = message end
        local ok, thrown = pcall(DebindUI.RemoveDuplicateActions)
        DebindPrivate.DisplayMessage = realDisplay
        if not ok then
            return Fail(format("it raised on the empty branch: %s", tostring(thrown)))
        end
        if said ~= LLL["REMOVE_DUPLICATES_NONE"] then
            return Fail(format("it did not say there was none: %s", tostring(said)))
        end
        if StaticPopup_IsCustomGenericConfirmationShown("DebindDeleteConfirmation") then
            return Fail("there is nothing to delete and a confirmation came up")
        end

        return Pass("dark then lit, the one that fires first is kept, the groups do not mix numbers, and with none it answers in one line")
    end,
})
