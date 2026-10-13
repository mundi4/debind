local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local PanelID = Kit.PanelID
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings

-----------------------------------------------------------
-- Test Cases: The storage tab counts what actually leaves
--
-- **This is the one the headless specs cannot reach.** They check the payload, and separately the
-- panel's list is built by code that never runs outside the game. What can go wrong is the two
-- disagreeing - the panel says "12 selected" and nine leave - and neither half is wrong on its
-- own, so only asking both at once finds it.
--
-- Nothing here reads a field to decide what it expects: the string is decoded the way any receiver
-- would decode it, and the count in it is set against the count the window drew.
-----------------------------------------------------------

--- The payload inside an exported string, undone by the door a pasted string goes through.
local function DecodeExportedString(str)
    local payload, why = DebindPrivate.Store.DecodeExportString(str)
    if not payload then
        return nil, tostring(why)
    end
    return payload
end

--- Every action in a payload, whatever layer it sits under. The nesting is the address, so this is
--- the walk a reader makes (`building-export-import.md`).
local function PayloadActions(payload)
    local out = {}
    for _, classes in pairs(payload.layers or {}) do
        for _, specTbl in pairs(classes) do
            for _, list in pairs(specTbl) do
                for _, action in ipairs(list) do
                    out[#out + 1] = action
                end
            end
        end
    end
    return out
end

--- **Three numbers, and they have to agree.** What the preview counts, what the string carries, and
--- what adding it back would put in the profile. The tick set feeds all three (`FilterPayload`,
--- `PlanArrival`), so a filter read in one place and not another is silent everywhere else: the
--- window says 12, the string carries 9, and nobody sees the difference until somebody else opens
--- it (section 12 of `building-export-import.md`).
RegisterTest("Storage: the preview, the string and the add all count the same", {
    description = "What the preview counts, what the string carries and what Add places are one number, and the badge is left out",
    run = function()
        -- Two the tester owns and one still quarantined. A key with both on it is the sharpest
        -- case: the group goes out half, which is right, and a filter that worked per key rather
        -- than per action would send three or one.
        InsertAction({ type = Constants.SPELL, value = 585, key = "CTRL-ALT-F5", combat = true })
        InsertAction({ type = Constants.SPELL, value = 589, key = "CTRL-ALT-F5" })
        local badged = InsertAction({ type = Constants.SPELL, value = 6603, key = "CTRL-ALT-F6" })
        badged.arrivalID = 99
        ApplyBindings()

        -- **The panel is fetched, not opened.** `ResolvePanel` is what the tab calls to bring
        -- `DebindStorage` in, and stopping there is enough: nothing below needs a frame on screen.
        --
        -- The run's own layer has an id past every real one (`GetTestLayer`), and that used to be a
        -- reason not to build the list at all. It is not one any more: the preview names a layer by
        -- the **payload's address** rather than by that id, and `BuildExportPayload` files a layer
        -- with no character flag and no spec under the class block -- an address every client has.
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end

        -- **The entry is real and it stays until teardown.** Making one is the only way into the
        -- list, and a row the runner leaves behind is a row the tester finds later - so it goes,
        -- along with the panel's own view state, which `OnHide` would normally clear and cannot on
        -- a panel that was never shown.
        --
        -- The copy dialog goes too: it takes keyboard focus when it opens, which is what it is for,
        -- and it must not hold it over whatever runs next.
        local entry = DebindPrivate.Store.CreateEntry()
        AddTeardown(function()
            DebindCopyFrame.Output.EditBox:ClearFocus()
            DebindCopyFrame:Hide()
            panel:SelectEntry(nil)
            DebindPrivate.Store.DeleteEntry(entry.id)
        end)

        -- What `OnShow` does: pick the row, which builds the preview and ticks all of it.
        panel:SelectEntry(entry)

        -- What the window says, counted twice the way the window counts it: the [select all] total
        -- walks every listed action, and each header prints its own layer's length.
        local listed = panel:EnumerateListedActions()
        local headerTotal = 0
        for _, layer in ipairs(panel.previewLayers or {}) do
            headerTotal = headerTotal + #layer.actions
        end
        if headerTotal ~= #listed then
            return Fail(format("headings total %d, whole list %d", headerTotal, #listed))
        end

        for _, action in ipairs(listed) do
            if action == badged then
                return Fail("an isolated action is in the list")
            end
        end

        -- And what leaves. `OnCopyClicked` is the button, and the box it fills is the one the
        -- reader copies out of. **The dialog keeps no copy of the string beside that box**, so the
        -- box is the only place to read it from (`ShowText`).
        panel:OnCopyClicked()
        local payload, why = DecodeExportedString(DebindCopyFrame.Output.EditBox:GetText())
        if not payload then
            return Fail(format("could not read the string: %s", why))
        end

        local sent = PayloadActions(payload)
        if #sent ~= #listed then
            return Fail(format("the window said %d and it sent %d", #listed, #sent))
        end
        for _, action in ipairs(sent) do
            if action.value == badged.value then
                return Fail("an isolated action was carried into the string")
            end
        end

        -- **The third number.** Adding puts the same set into the profile and gets there through
        -- `PlanArrival` rather than through the string, so this is what catches a tick set one of the
        -- two reads and the other does not. Planned rather than placed: the count is what is being
        -- asked, and placing would leave the run's layer holding a second copy of everything.
        --
        -- **The entry's own payload, not the one decoded above.** A tick is the action table
        -- itself, so a payload built by decoding holds a second set of tables that nothing has
        -- ticked, and planning against it places nothing. `OnAddClicked` reaches `PlanArrival`
        -- through `CommitEntry`, which opens the entry the same way the preview did
        -- (`GetEntryPayload`).
        local stored = DebindPrivate.Store.GetEntryPayload(entry)
        if not stored then
            return Fail("could not open the entry payload")
        end

        local planned, skipped = DebindPrivate.Store.PlanArrival(stored, { selection = panel.selected })
        if #planned ~= #listed then
            return Fail(format("the window said %d and it places %d", #listed, #planned))
        end
        if skipped ~= 0 then
            return Fail(format("%d came back with nowhere to go, those are addresses this board made", skipped))
        end

        return Pass(format("%d = %d = %d, and the badge did not go out", #listed, #sent, #planned))
    end,
})

--- **The client is the only thing that can read a `CL02:` code.** Headless has no deflate and no
--- JSON, so `clique_spec.lua` stands the three calls in with known answers; this makes the code the
--- way Clique 5.0.14's `GetExportString` does, with the client's own `C_EncodingUtil`, and asks
--- whether what comes back out is the binding list that went in (`importing-clique-profiles.md` §1).
RegisterTest("Clique CL02 code", {
    description = "A share code made the way Clique makes one comes in as a Clique payload",
    run = function()
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not DebindPrivate.Store then
            return Fail("could not load the storage, check the tab number or LoadAddOn")
        end
        if not C_EncodingUtil then
            return Fail("this client has no C_EncodingUtil")
        end

        local bindings = {
            { type = "spell", spell = "Rejuvenation", key = "SHIFT-BUTTON1",
                sets = { default = true, spec3 = true } },
            { type = "item", item = "13", key = "ALT-F", sets = { global = true } },
        }
        local code = "CL02:" .. C_EncodingUtil.EncodeHex(C_EncodingUtil.CompressString(
            C_EncodingUtil.SerializeJSON(bindings)))

        local entry, reason = DebindPrivate.Store.ImportEntry(code)
        if not entry then
            return Fail(format("the code was refused: %s", tostring(reason)))
        end
        AddTeardown(function() DebindPrivate.Store.DeleteEntry(entry.id) end)

        local actions = PayloadActions(entry.payload)
        if #actions ~= 2 then
            return Fail(format("%d actions came out of 2 bindings", #actions))
        end
        local spell, slot = actions[1], actions[2]
        if spell.type ~= Constants.SPELL or spell.value ~= "Rejuvenation" or spell.key ~= "SHIFT-BUTTON1" then
            return Fail(format("the spell came out as %s / %s / %s",
                tostring(spell.type), tostring(spell.value), tostring(spell.key)))
        end
        if not (spell.untranslated and spell.untranslated.spec3 == true) then
            return Fail("the specialization number did not survive the JSON")
        end
        if slot.type ~= Constants.USESLOT or slot.value ~= 13 then
            return Fail(format("the trinket came out as %s / %s", tostring(slot.type), tostring(slot.value)))
        end
        return Pass("the client reads it back into the bindings that went in")
    end,
})

--- **`DEB2:` is packed by the client**, and headless stands a library in for it (`export_spec.lua`).
--- The probes measured the client's CBOR on hand-built tables; this puts a payload through the
--- addon's own `EncodeExportPayload` and `DecodeExportString`, so the calls and the enum names they
--- pass are the ones that ship. The cell keys are the part that can go wrong in silence: a spec
--- number or the guid coming back as another type puts every action somewhere else.
RegisterTest("Storage: a DEB2 string keeps its cells", {
    description = "A string packed by the client comes back with its spec numbers, its guid cell and who it is, and a numbered cell nobody names at its number",
    run = function()
        local Store = DebindPrivate.Store
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not Store then
            return Fail("could not load the storage, check the tab number or LoadAddOn")
        end

        local guid, class = UnitGUID("player"), Constants.PLAYER_CLASS
        local function Spell(value)
            return { { type = Constants.SPELL, value = value, key = "CTRL-ALT-F7", seq = 1 } }
        end
        local payload = {
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = Spell(1) }, [class] = { [0] = Spell(2), [2] = Spell(3) } },
                [guid] = { [class] = { [0] = Spell(4), [5] = Spell(5) } },
            },
            characters = { [guid] = { name = DebindPrivate.GetUnitFullName("player"), class = class } },
        }

        local back, why = Store.DecodeExportString(Store.EncodeExportPayload(payload))
        if not back then
            return Fail(format("the string did not come back: %s", tostring(why)))
        end
        local account, mine = back.layers.account, back.layers[guid]
        if not (account and account.GENERAL and account.GENERAL[0]) then
            return Fail("the general cell is not at [0] any more")
        end
        if not (account[class] and account[class][2] and account[class][2][1].value == 3) then
            return Fail("the class spec 2 cell is not at the number 2 any more")
        end
        if not (mine and mine[class] and mine[class][5] and mine[class][5][1].value == 5) then
            return Fail("the guid cell or its spec 5 did not come back")
        end
        if not (back.characters and back.characters[guid] and back.characters[guid].name == DebindPrivate.GetUnitFullName("player")) then
            return Fail("who the cell is did not come back")
        end

        -- A v2 string's character layer is stored under "1" (`RaiseV2`), and a row holding one can
        -- go back out. A numeric string key is the one CBOR could hand back as a number.
        local numbered = {
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { ["1"] = { [class] = { [5] = Spell(5) } } },
        }
        local back1 = Store.DecodeExportString(Store.EncodeExportPayload(numbered))
        if not back1 then
            return Fail("the string with a numbered cell did not come back")
        end
        if not (back1.layers["1"] and back1.layers["1"][class] and back1.layers["1"][class][5]) then
            return Fail("the numbered cell is not at \"1\"")
        end

        return Pass("every cell came back at its own key, and the numbered one at \"1\"")
    end,
})

--- **The second door to the same outcome asks the same question** (2026-08-23, the owner). [Add and
--- Accept] used to reach down into the plan and leave the badge off, which put the arrivals live on
--- the sender's keys with nothing asked - and on a key the reader already uses, that is a merge
--- they never chose. It lands badged now and runs the approval, so the prompt [Accept all] raises
--- stands here too.
---
--- **Until the prompt is answered the arrivals are pending**, which is what makes its [Cancel] a
--- whole answer: nothing is half done, the actions are in and waiting like any other arrival.
---
--- `StaticPopup_Show` is the game's, so nothing outside it can see this.
RegisterTest("Storage: adding and accepting asks about a key I am using", {
    description = "[Add and Accept] raises the bulk approval confirmation for a key that clashes",
    run = function()
        local KEY = "CTRL-ALT-F4"

        AddTeardown(function() StaticPopup_Hide("DEBIND_APPROVE_ALL_OCCUPIED") end)

        -- One of mine already stands on that key. The payload is lifted from the profile, so it
        -- comes back carrying the same key.
        InsertAction({ type = Constants.SPELL, value = 585, key = KEY })
        ApplyBindings()

        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end

        local entry = DebindPrivate.Store.CreateEntry()
        AddTeardown(function()
            panel:SelectEntry(nil)
            DebindPrivate.Store.DeleteEntry(entry.id)
        end)

        panel:SelectEntry(entry)
        local listed = panel:EnumerateListedActions()
        if #listed == 0 then
            return Fail("the premise is gone: the entry holds no action at all")
        end

        -- The press, then the button in the dialog it opens (`DebindAddFrame`).
        AddTeardown(function() DebindAddFrame:CloseDialog() end)
        panel:OnAddClicked()
        if not DebindAddFrame:IsShown() then
            return Fail("[Add to My Bindings] did not open the add dialog")
        end
        DebindAddFrame.AcceptedButton:Click()

        local dialog = StaticPopup_FindVisible("DEBIND_APPROVE_ALL_OCCUPIED")
        if not dialog then
            return Fail("it came in on a key I use and nothing was asked")
        end

        -- **What the window is holding is what gets read.** `CollectArrivedActions` cannot see it:
        -- the payload cannot carry the address of a layer this board made (`ImportAddress`), so the
        -- arrivals settle into the **real** class layer, and the kit swaps the three enumerators out
        -- and does not show that one. In the game they are the same thing, and here this list is
        -- where it is.
        local pending = dialog.data and dialog.data.arrivals or {}
        if #pending == 0 then
            return Fail("the confirmation stood holding nothing")
        end

        -- **They are pending for as long as the question stands.** With the badge already off, the
        -- window would be asking about something that has already happened.
        for _, action in ipairs(pending) do
            if action.arrivalID == nil then
                return Fail("the confirmation is up and something has already lost its badge")
            end
            if action.key ~= KEY then
                return Fail(format("the arrival lost the key it was sent on: %s", tostring(action.key)))
            end
        end

        return Pass(format("the confirmation stood and %d are pending", #pending))
    end,
})

--- **A preview row's tooltip answers for the cell the action is stored in**
--- (`showing-live-bindings-in-storage.md` 4-1). What the tooltip draws for a given cell is asked
--- headless (`display_spec.lua`); what only the game runs is the panel handing each row's cell to
--- the row's `OnEnter`, and `GameTooltip` is the client's.
---
--- Another class's character cell holds an action whose specialization condition picks that class's
--- first specialization. Read as this character's, it got "not the one being played" and the class
--- name; read as the cell's, it gets the specialization's name and no such line.
RegisterTest("Storage: a preview row's tooltip is the cell's", {
    description = "Hovering another class's action in a stored entry names that class's specialization and does not call it inactive here",
    run = function()
        local Store = DebindPrivate.Store
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry or not Store then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end

        local class = Constants.PLAYER_CLASS == "MAGE" and "PRIEST" or "MAGE"
        local classID = Constants.CLASS_IDS[class]
        local _, specName = GetSpecializationInfoForClassID(classID, 1)
        local action = { type = Constants.SPELL, value = 585, key = "CTRL-ALT-F10", seq = 1,
            conditions = { specs = { [classID] = Constants.SpecIndexFlag(1) } } }
        local entry = Store.StorePayload({
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { ["Player-0-KITCELL"] = { [class] = { [1] = { action } } } },
        })
        if not entry then
            return Fail("the entry was refused")
        end

        local row = CreateFrame("Button", nil, UIParent)
        Mixin(row, DebindStoragePreviewRowMixin)
        AddTeardown(function()
            row:OnLeave()
            panel:SelectEntry(nil)
            Store.DeleteEntry(entry.id)
        end)

        panel:SelectEntry(entry)
        local listed = panel:EnumerateListedActions()
        if #listed ~= 1 then
            return Fail(format("the premise is gone: the entry lists %d actions", #listed))
        end
        row.elementData = { action = listed[1] }
        row:OnEnter()

        local lines = {}
        for i = 1, GameTooltip:NumLines() do
            local text = _G["GameTooltipTextLeft" .. i]:GetText()
            lines[#lines + 1] = text or ""
        end
        local text = table.concat(lines, "\n")
        if text:find(DebindPrivate.L["LINE_TOOLTIP_SPEC_INACTIVE"], 1, true) then
            return Fail("it was called inactive for this character")
        end
        if not (specName and text:find(specName, 1, true)) then
            return Fail(format("%s is not named: %s", tostring(specName), text))
        end
        return Pass(format("%s's %s, and no inactive line", class, specName))
    end,
})

--- **The live row stays picked and follows the profile** (`showing-live-bindings-in-storage.md` 2-4).
--- Which ticks survive a rebuild is asked headless (`PruneSelection`, `liveview_spec.lua`); what only
--- the game runs is the panel's wiring around it: the list redrawn under a picked live row, a return
--- to the tab, and a rebuild announced while the tab is up.
---
--- **The account walk is swapped for a list this case owns.** The kit's layer swap does not reach
--- `ForEachAccountLayer`, which walks the stored file, and a test may not write the tester's
--- profile; so the live row is shown two actions that exist nowhere else.
RegisterTest("Storage: the live row stays picked and drops what left", {
    description = "The live row survives a redraw of the list, and an action taken out of the profile leaves its row and its tick on a return to the tab and on a rebuild",
    run = function()
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry or not panel.IsLive then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end

        local list = {
            { type = Constants.SPELL, value = 585, key = "CTRL-ALT-F11", seq = 1 },
            { type = Constants.SPELL, value = 589, key = "CTRL-ALT-F12", seq = 1 },
            { type = Constants.SPELL, value = 17, key = "CTRL-ALT-F12", seq = 2 },
        }
        -- **One real build first.** The first build of a session sanitizes the account's cells and
        -- remembers that it did (`BuildLiveView`); made over the swapped walk, it would remember
        -- having cleaned the real file after cleaning only this list. It is what opening the
        -- Storage tab does anyway.
        DebindPrivate.Store.BuildLiveView()
        local walk = DebindPrivate.ForEachAccountLayer
        DebindPrivate.ForEachAccountLayer = function(fn) fn(list, "account", "GENERAL", 0) end

        DebindFrame:Show()
        local row = CreateFrame("Button", nil, UIParent)
        Mixin(row, DebindStorageLiveRowMixin)
        AddTeardown(function()
            DebindPrivate.ForEachAccountLayer = walk
            panel:SelectEntry(nil)
            panel:OnHide()
            DebindFrame:CloseWindow()
        end)

        panel:OnShow()
        row:OnClick()
        if not panel:IsLive() then
            return Fail("clicking the live row did not pick it")
        end
        local first, gone, later = list[1], list[2], list[3]
        if #panel:EnumerateListedActions() ~= 3 or not panel.selected[first] then
            return Fail(format("the premise is gone: %d listed", #panel:EnumerateListedActions()))
        end

        panel:RefreshEntries()
        if not panel:IsLive() then
            return Fail("redrawing the list let go of the live row")
        end

        -- What another tab's delete leaves: the action out of its list. The return is `OnShow`.
        table.remove(list, 2)
        panel:OnHide()
        panel:OnShow()
        if not panel:IsLive() then
            return Fail("a return to the tab let go of the live row")
        end
        if #panel:EnumerateListedActions() ~= 2 or panel.selected[gone] then
            return Fail(format("after a return: %d listed, the gone one ticked: %s",
                #panel:EnumerateListedActions(), tostring(panel.selected[gone])))
        end

        -- And while the tab is up, a rebuild announces the change.
        table.remove(list, 2)
        DebindPrivate.callbacks:Fire("OnBindingsUpdated")
        if #panel:EnumerateListedActions() ~= 1 or panel.selected[later] then
            return Fail(format("after a rebuild: %d listed, the gone one ticked: %s",
                #panel:EnumerateListedActions(), tostring(panel.selected[later])))
        end
        if not panel.selected[first] then
            return Fail("the tick of the action that stayed was dropped")
        end
        return Pass("picked through a redraw, a return and a rebuild, and only what stayed is ticked")
    end,
})

--- The menu a right-click on `row` opens for `action`, as its item descriptions in order, or nil.
local function OpenPreviewMenu(row, action)
    Menu.GetManager():CloseMenus()
    row.elementData = { action = action }
    row:Click("RightButton")
    local menu = Menu.GetManager():GetOpenMenu()
    if not menu then
        return nil
    end
    local items = {}
    menu:EnumerateElementDescriptions(function(_, description)
        items[#items + 1] = description
    end)
    return items
end

--- The lines under an item's title in the tooltip its hover draws, or nil for an item with none.
local function ItemTooltipBody(item, owner)
    local onEnter = item:GetOnEnter()
    if not onEnter then
        return nil
    end
    onEnter(owner)
    local lines = {}
    for i = 2, GameTooltip:NumLines() do
        lines[#lines + 1] = _G["GameTooltipTextLeft" .. i]:GetText() or ""
    end
    GameTooltip:Hide()
    return table.concat(lines, "\n")
end

--- **Every preview row gets every menu item, and a disabled one says why** (`SetupPreviewRowMenu`).
--- An item that comes and goes with the row is one the reader never learns is there, so what the
--- live row and a non-macro action cannot do stands disabled with its reason as the tooltip.
---
--- The copy dialog rides along: opened for a macro's text it carries the line saying edits are not
--- saved and grows to fit it, and opened for a share code it carries neither.
RegisterTest("Storage: a preview row's menu always opens and says why an item is off", {
    description = "On the live row and on a snapshot, the preview row menu holds all three items; the ones that cannot run are disabled with their reason, the add and share code buttons say why they are off, and the macro text dialog shows its note only for a macro",
    run = function()
        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry or not panel.IsLive then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end
        local LLL = DebindPrivate.L

        local spell = { type = Constants.SPELL, value = 585, key = "CTRL-ALT-F11", seq = 1 }
        local macro = { type = Constants.MACROTEXT, value = "/say kit", key = "CTRL-ALT-F12", seq = 1 }
        local list = { spell, macro }
        -- One real build first, for the reason the live row case above gives.
        DebindPrivate.Store.BuildLiveView()
        local walk = DebindPrivate.ForEachAccountLayer
        DebindPrivate.ForEachAccountLayer = function(fn) fn(list, "account", "GENERAL", 0) end

        DebindFrame:Show()
        local liveRow = CreateFrame("Button", nil, UIParent)
        Mixin(liveRow, DebindStorageLiveRowMixin)
        local row = CreateFrame("Button", nil, UIParent, "DebindStoragePreviewRowTemplate")
        row:SetPoint("CENTER")
        local entry
        AddTeardown(function()
            Menu.GetManager():CloseMenus()
            GameTooltip:Hide()
            DebindPrivate.DebindUI.HideConfirmations("DebindDeleteEntryActions")
            DebindCopyFrame.Output.EditBox:ClearFocus()
            DebindCopyFrame:CloseDialog()
            DebindPrivate.ForEachAccountLayer = walk
            panel:SelectEntry(nil)
            if entry then
                DebindPrivate.Store.DeleteEntry(entry.id)
            end
            panel:OnHide()
            DebindFrame:CloseWindow()
            row:Hide()
            row:SetParent(nil)
            liveRow:Hide()
            liveRow:SetParent(nil)
        end)

        panel:OnShow()
        -- The click toggles, and `OnShow` keeps whatever the tester left picked.
        panel:SelectEntry(nil)
        liveRow:OnClick()
        if not panel:IsLive() then
            return Fail("clicking the live row did not pick it")
        end

        local viewText = LLL["STORAGE_VIEW_MACRO_TEXT"]
        local deleteText = LLL["STORAGE_DELETE_ACTION"]
        local notMacro = format(LLL["STORAGE_MENU_NOT_MACRO"], LLL["TYPE_MACROTEXT"])
        local notOnLive = format(LLL["STORAGE_MENU_NOT_ON_LIVE"],
            BLUE_FONT_COLOR:WrapTextInColorCode(LLL["STORAGE_LIVE_TITLE"]))

        --- Checks one opened menu against `expect`, three `{ text, enabled, reason }` in order.
        local function Check(where, items, expect)
            if not items then
                return format("%s: the right-click brought up no menu", where)
            end
            if #items ~= #expect then
                return format("%s: %d items, expected %d", where, #items, #expect)
            end
            for i, want in ipairs(expect) do
                local item = items[i]
                local text = MenuUtil.GetElementText(item)
                if text ~= want[1] then
                    return format("%s: item %d reads %q, expected %q", where, i, tostring(text), want[1])
                end
                if item:IsEnabled() ~= want[2] then
                    return format("%s: [%s] enabled is %s", where, text, tostring(item:IsEnabled()))
                end
                if want[3] and ItemTooltipBody(item, row) ~= want[3] then
                    return format("%s: [%s] says %q, expected %q", where, text,
                        tostring(ItemTooltipBody(item, row)), want[3])
                end
            end
            return nil
        end

        local selectedText = format(LLL["STORAGE_DELETE_SELECTED"], 2)
        local failure = Check("live row, spell", OpenPreviewMenu(row, spell), {
            { viewText, false, notMacro },
            { deleteText, false, notOnLive },
            { selectedText, false, notOnLive },
        })
        if failure then return Fail(failure) end

        local items = OpenPreviewMenu(row, macro)
        failure = Check("live row, macro", items, {
            { viewText, true },
            { deleteText, false, notOnLive },
            { selectedText, false, notOnLive },
        })
        if failure then return Fail(failure) end

        items[1]:Pick(MenuInputContext.MouseButton, "LeftButton")
        if not DebindCopyFrame:IsShown() then
            return Fail("picking the macro item opened no dialog")
        end
        if DebindCopyFrame.Output.EditBox:GetText() ~= macro.value then
            return Fail(format("the dialog holds %q", DebindCopyFrame.Output.EditBox:GetText()))
        end
        if DebindCopyFrame.Title:GetText() ~= LLL["STORAGE_MACRO_TEXT_TITLE"]
            or not DebindCopyFrame.Note:IsShown()
            or DebindCopyFrame.Note:GetText() ~= LLL["STORAGE_MACRO_TEXT_NOT_SAVED"] then
            return Fail("the macro text dialog lacks its title or its note")
        end
        -- A macro's text is not made from the ticks, so a tick change leaves it up; a share code is,
        -- so a tick change takes it down (`DropStaleDialogs`).
        panel:ToggleAction(macro)
        panel:ToggleAction(macro)
        if not DebindCopyFrame:IsShown() then
            return Fail("a tick change closed the macro text dialog")
        end
        local macroHeight = DebindCopyFrame:GetHeight()
        DebindCopyFrame:ShowShareCode("DEBIND-TEST")
        if DebindCopyFrame.Note:IsShown() or DebindCopyFrame:GetHeight() >= macroHeight then
            return Fail("opened for a share code, the dialog kept the macro note or its height")
        end
        panel:ToggleAction(macro)
        panel:ToggleAction(macro)
        if DebindCopyFrame:IsShown() then
            return Fail("a tick change left a share code standing for a set that changed")
        end
        DebindCopyFrame.Output.EditBox:ClearFocus()

        -- A snapshot with nothing ticked: deleting the one row stands, the ticked set has nothing.
        InsertAction({ type = Constants.SPELL, value = 589, key = "CTRL-ALT-F9" })
        InsertAction({ type = Constants.SPELL, value = 17, key = "CTRL-ALT-F8" })
        entry = DebindPrivate.Store.CreateEntry()
        panel:SelectEntry(entry)
        local inserted, second
        for _, listedAction in ipairs(panel:EnumerateListedActions()) do
            if listedAction.type == Constants.SPELL and listedAction.value == 589 then
                inserted = listedAction
            elseif listedAction.type == Constants.SPELL and listedAction.value == 17 then
                second = listedAction
            end
        end
        if not inserted or not second then
            return Fail("the premise is gone: the snapshot does not list both inserted spells")
        end
        wipe(panel.selected)
        panel:UpdateSelectionState()
        for _, button in ipairs({ panel.Preview.AddButton, panel.Preview.CopyButton }) do
            if button:IsEnabled() or button:GetDisabledTooltip() ~= LLL["STORAGE_NOTHING_SELECTED"] then
                return Fail(format("with nothing ticked, [%s] is enabled: %s, says: %s", button:GetText(),
                    tostring(button:IsEnabled()), tostring(button:GetDisabledTooltip())))
            end
        end
        failure = Check("snapshot, nothing ticked", OpenPreviewMenu(row, inserted), {
            { viewText, false, notMacro },
            { deleteText, true },
            { format(LLL["STORAGE_DELETE_SELECTED"], 0), false, LLL["STORAGE_NOTHING_SELECTED"] },
        })
        if failure then return Fail(failure) end

        -- The confirmation goes when another entry is picked, and its Yes deletes the set counted
        -- when the menu opened, not the ticks as they are by then (`SetupPreviewRowMenu`).
        local function Confirmation()
            local found
            StaticPopup_ForEachShownDialog(function(dialog)
                if dialog.which == "GENERIC_CONFIRMATION" and dialog.data
                    and dialog.data.referenceKey == "DebindDeleteEntryActions" then
                    found = dialog
                end
            end)
            return found
        end
        local function AskToDeleteBoth()
            wipe(panel.selected)
            panel.selected[inserted] = true
            panel.selected[second] = true
            panel:UpdateSelectionState()
            local menu = OpenPreviewMenu(row, inserted)
            if not menu or MenuUtil.GetElementText(menu[3]) ~= format(LLL["STORAGE_DELETE_SELECTED"], 2) then
                return false
            end
            menu[3]:Pick(MenuInputContext.MouseButton, "LeftButton")
            return Confirmation() ~= nil
        end

        if not AskToDeleteBoth() then
            return Fail("ticking two and picking the delete item brought up no confirmation")
        end
        panel:SelectEntry(nil)
        if Confirmation() then
            return Fail("picking another entry left the delete confirmation standing")
        end

        panel:SelectEntry(entry)
        if not AskToDeleteBoth() then
            return Fail("the second ask brought up no confirmation")
        end
        panel:ToggleAction(second)
        Confirmation():GetButton1():Click()
        for _, listedAction in ipairs(panel:EnumerateListedActions()) do
            if listedAction == inserted or listedAction == second then
                return Fail("Yes left an action of the counted set in the snapshot")
            end
        end

        return Pass("all three items on every row, each disabled one with its reason, the note only for a macro, and the delete confirmation keeps to its count and its entry")
    end,
})

--- **Leaving the tab is not the same as picking a different entry** (2026-08-23, the owner). What is
--- ticked and which layers are open are the reader's answers, and `OnShow` used to throw both away
--- and start the entry over - so a glance at Overview undid however many clicks they had spent
--- setting up what to bring.
---
--- **What makes keeping them safe is that the tables do not move.** A tick is keyed by the action
--- table itself, and both walks that open a stored payload write into the tables rather than
--- replacing them (`GetEntryPayload`, `MigrateLayer`). Nothing headless can see that, because what
--- is being asked is what two frame scripts do in sequence.
RegisterTest("Storage: a tab change keeps what is ticked and what is open", {
    description = "Leaving the tab and coming back keeps what is ticked and what is open",
    run = function()
        InsertAction({ type = Constants.SPELL, value = 585, key = "CTRL-ALT-F8" })
        InsertAction({ type = Constants.SPELL, value = 589, key = "CTRL-ALT-F9" })

        local panel = DebindFrame:ResolvePanel(PanelID("StoragePanel"))
        if not panel or not panel.SelectEntry then
            return Fail("could not get the storage panel, check the tab number or LoadAddOn")
        end

        -- **The window is stood up first.** The panel's `OnShow` registers on the window's callback
        -- bus, that bus is made by `DebindFrameMixin:OnLoad`, and what calls that is the window's
        -- first `OnShow`. Called without standing it up, `DebindFrame.Event` is nil.
        DebindFrame:Show()

        local entry = DebindPrivate.Store.CreateEntry()
        AddTeardown(function()
            panel:SelectEntry(nil)
            panel:OnHide()
            DebindPrivate.Store.DeleteEntry(entry.id)
            DebindFrame:CloseWindow()
        end)

        panel:OnShow()
        panel:SelectEntry(entry)

        local listed = panel:EnumerateListedActions()
        local layer = (panel.previewLayers or {})[1]
        if #listed < 2 or not layer then
            return Fail(format("the premise is gone: %d action(s), layer %s",
                #listed, tostring(layer and layer.key)))
        end

        -- Straight after picking, everything is ticked. This turns over one of each of the things a
        -- reader would touch. **Which way a layer starts is not assumed**: whatever it was, the
        -- tab change has to keep the other way.
        local untickedAction = listed[1]
        local collapsedAfterToggle = not panel:IsLayerCollapsed(layer.key)
        panel:ToggleAction(untickedAction)
        panel:ToggleLayerCollapsed(layer.key)
        if panel.selected[untickedAction] or panel:IsLayerCollapsed(layer.key) ~= collapsedAfterToggle then
            return Fail("the premise is gone: what was touched did not turn over on the spot")
        end

        -- Leaves the tab and comes back. These two are what run when the window swaps panels.
        panel:OnHide()
        panel:OnShow()

        if panel:GetSelectedEntry() ~= entry then
            return Fail("the picked entry changed while we were away")
        end
        if panel.selected[untickedAction] then
            return Fail("a tick that was cleared is back on")
        end
        if panel:IsLayerCollapsed(layer.key) ~= collapsedAfterToggle then
            return Fail("a layer that was opened or collapsed went back")
        end

        -- It also checks that the rest stayed as they were. On the two above alone, "everything went
        -- off" passes too.
        local stillTicked = 0
        for _, action in ipairs(panel:EnumerateListedActions()) do
            if panel.selected[action] then
                stillTicked = stillTicked + 1
            end
        end
        if stillTicked ~= #listed - 1 then
            return Fail(format("%d ticks should be left and there are %d", #listed - 1, stillTicked))
        end

        return Pass(format("%d ticks and the toggled layer survived the tab change", stillTicked))
    end,
})
