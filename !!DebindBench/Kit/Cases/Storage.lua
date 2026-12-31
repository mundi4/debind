local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown

-----------------------------------------------------------
-- Test Cases: what only the client can pack and unpack
-----------------------------------------------------------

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

--- A tester who switched `DebindStorage` off has no store to ask. One that is on and does not load fails
--- the case.
local function Applies()
    return DebindPrivate.UIDoor.StoreEnabled(), "DebindStorage is switched off"
end

--- **The client is the only thing that can read a `CL02:` code.** Headless has no deflate and no
--- JSON, so `clique_spec.lua` stands the three calls in with known answers; this makes the code the
--- way Clique 5.0.14's `GetExportString` does, with the client's own `C_EncodingUtil`, and asks
--- whether what comes back out is the binding list that went in (`importing-clique-profiles.md` §1).
RegisterTest("Clique CL02 code", {
    description = "A share code made the way Clique makes one comes in as a Clique payload",
    applies = Applies,
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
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
    applies = Applies,
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Store = DebindPrivate.Store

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

--- A snapshot of one General action and `switches` as General rows, taken out of the tester's store after the
--- case. Registered before the store is written, and found by the payload it keeps, for the reason the key view
--- case below gives.
local function SnapshotHolding(switches)
    local Store = DebindPrivate.Store
    local payload = {
        v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
        layers = { account = { GENERAL = { [0] = { { type = Constants.SPELL, value = 6603, seq = 1 } } } } },
        switches = switches and { account = { GENERAL = { [0] = switches } } },
    }
    AddTeardown(function()
        for _, stored in ipairs(Store.GetEntries()) do
            if stored.payload == payload then
                Store.DeleteEntry(stored.id)
                return
            end
        end
    end)
    return (Store.StorePayload(payload))
end

--- The window on its Storage tab, closed after the case, which takes its questions and the copy windows with it.
--- Answers a function that sends a command and waits until the store has drawn what it did, and the wait alone,
--- for after a button that sends one itself; nil where the tab could not be shown.
local function OpenStorageTab()
    if not (DebindUIWindow and DebindUIWindow:IsShown()) then
        SlashCmdList["DEBIND"]("")
    end
    if not DebindUIWindow then
        return nil
    end
    local store = DebindUIWindow.store
    local function Drawn()
        return Kit.WaitUntil(function()
            return store.phase == nil and not store.undrawn and #store.queue == 0
        end)
    end
    AddTeardown(function()
        if DebindUIWindow:IsShown() then
            DebindUIWindow.CloseButton:Click()
        end
    end)
    local function Send(command)
        store:Dispatch(command)
        return Drawn()
    end
    if not (Drawn() and Send({ type = "SelectPanel", panel = "storage" })
            and store.model.state.window.panel == "storage") then
        return nil
    end
    return Send, Drawn
end

--- Needs the game: the strip's tabs at the widths the client gives them, and the real buttons.
RegisterTest("Storage: the (i) over a snapshot's Switches stands clear of the tabs and opens its page", {
    description = "The (i) is shown on the Switches side alone, right of the two tabs and inside the window; pressing it shows the missing-switch page and pressing it again closes it",
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local entry = SnapshotHolding({ ["$debkithelp"] = { mode = Constants.SWITCH_MODES.MANUAL } })
        if not entry then
            return Fail("the snapshot was refused")
        end
        local Send, Drawn = OpenStorageTab()
        if not Send then
            return Fail("the Storage tab did not open")
        end
        local function HelpDrawn()
            local store = DebindUIHelp.store
            return Kit.WaitUntil(function()
                return store.phase == nil and not store.undrawn and #store.queue == 0
            end)
        end
        AddTeardown(function()
            if DebindUIHelp then
                DebindUIHelp.store:Dispatch({ type = "CloseHelp" })
                HelpDrawn()
            end
        end)

        local panel = DebindUIWindow.Storage
        local button = panel.SwitchDetail.HelpLink
        Send({ type = "PickStorageRow", item = entry.id })
        Send({ type = "PickStoragePreviewTab", tab = "actions" })
        if button:IsVisible() then
            return Fail("the (i) is shown over the actions")
        end
        Send({ type = "PickStoragePreviewTab", tab = "switches" })
        if not button:IsVisible() then
            return Fail("the (i) is not shown over the Switches")
        end
        for _, tab in ipairs(panel.PreviewTabs.tabs) do
            if tab:GetRight() > button:GetLeft() then
                return Fail(format("a tab ends %.1f past the (i)'s left edge", tab:GetRight() - button:GetLeft()))
            end
        end
        if button:GetRight() > DebindUIWindow:GetRight() then
            return Fail("the (i) stands outside the window")
        end
        button:Click()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the press did not show the help window")
        end
        if DebindUIHelp.topic ~= "missing-switch" then
            return Fail("the press showed " .. tostring(DebindUIHelp.topic))
        end
        button:Click()
        Drawn()
        HelpDrawn()
        if DebindUIHelp:IsShown() then
            return Fail("the second press did not close the page")
        end
        return Pass("on the Switches side alone, clear of the tabs; opened its page and closed it again")
    end,
})

--- Needs the game: the row lays its two buttons out itself, and the page is one the help window has to have.
RegisterTest("Storage: the question mark beside the [+] opens the Storage page", {
    description = "The question mark is shown right of the [+] without covering it; pressing it shows the storage page and lights it, and pressing it again closes the page",
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Send, Drawn = OpenStorageTab()
        if not Send then
            return Fail("the Storage tab did not open")
        end
        local function HelpDrawn()
            local store = DebindUIHelp.store
            return Kit.WaitUntil(function()
                return store.phase == nil and not store.undrawn and #store.queue == 0
            end)
        end
        AddTeardown(function()
            if DebindUIHelp then
                DebindUIHelp.store:Dispatch({ type = "CloseHelp" })
                HelpDrawn()
            end
        end)
        if DebindUIHelp and DebindUIHelp:IsShown() then
            DebindUIHelp.store:Dispatch({ type = "CloseHelp" })
            HelpDrawn()
        end

        local row = DebindUIWindow.Storage.PortraitRow
        local create, button = row.CreatePortrait, row.HelpPortrait
        if not button:IsVisible() then
            return Fail("the question mark is not shown")
        end
        if create:GetRight() > button:GetLeft() then
            return Fail(format("the [+] ends %.1f past the question mark's left edge", create:GetRight() - button:GetLeft()))
        end
        button:Click()
        if not Kit.WaitUntil(function() return DebindUIHelp and DebindUIHelp:IsShown() end) then
            return Fail("the press did not show the help window")
        end
        if DebindUIHelp.topic ~= "storage" then
            return Fail("the press showed " .. tostring(DebindUIHelp.topic))
        end
        button:Click()
        Drawn()
        HelpDrawn()
        if DebindUIHelp:IsShown() then
            return Fail("the second press did not close the page")
        end
        return Pass("clear of the [+]; opened its page and closed it again")
    end,
})

RegisterTest("Storage: a share code asks which Switches to send along", {
    description = "The question stands only where a Switch would be left out, and the code holds the ticked one alone",
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Store = DebindPrivate.Store
        local manual = Constants.SWITCH_MODES.MANUAL
        local entry = SnapshotHolding({ ["$debkitsent"] = { mode = manual }, ["$debkitstays"] = { mode = manual } })
        local bare = SnapshotHolding()
        if not (entry and bare) then
            return Fail("the snapshots were refused")
        end
        local Send, Drawn = OpenStorageTab()
        if not Send then
            return Fail("the Storage tab did not open")
        end

        Send({ type = "PickStorageRow", item = entry.id })
        Send({ type = "CreateStoreShareCode" })
        local question, copy = DebindUIStorageCopySwitches, DebindUIStorageCopy
        if not question:IsShown() or copy:IsShown() then
            return Fail("no question stood before the code")
        end
        local first, second = question.boxes[1], question.boxes[2]
        if not (first and second and first.Text:GetText() == "$debkitsent" and second.Text:GetText() == "$debkitstays") then
            return Fail("the question does not list the two Switches")
        end
        if first:GetChecked() or second:GetChecked() then
            return Fail("a box was ticked when the question opened")
        end
        first:Click()
        Drawn()
        question.CreateButton:Click()
        Drawn()
        if question:IsShown() or not copy:IsShown() then
            return Fail("[Create share code] did not put the code up")
        end
        local back = Store.DecodeExportString(copy.Output.EditBox:GetText())
        if not back then
            return Fail("the code did not come back")
        end
        local carried = {}
        Store.ForEachPayloadSwitchRow(back, function(_, name) carried[name] = true end)
        if not carried["$debkitsent"] or carried["$debkitstays"] then
            return Fail(format("carried: ticked %s, unticked %s", tostring(carried["$debkitsent"]), tostring(carried["$debkitstays"])))
        end

        Send({ type = "PickStorageRow", item = bare.id })
        Send({ type = "CreateStoreShareCode" })
        if question:IsShown() or not copy:IsShown() then
            return Fail("a snapshot with no Switch to leave out did not make its code at once")
        end
        return Pass("asked once, sent the ticked Switch alone, and not asked where nothing was left out")
    end,
})

RegisterTest("Storage: removing a snapshot names the Switches actions wait for", {
    description = "The delete question names the Switch an action uses and the profile lacks, and not one nothing uses",
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local manual = Constants.SWITCH_MODES.MANUAL
        Kit.InsertAction({ type = Constants.SPELL, value = 6603, conditions = { ["$debkitwanted"] = true } })
        local entry = SnapshotHolding({ ["$debkitwanted"] = { mode = manual }, ["$debkitunused"] = { mode = manual } })
        if not entry then
            return Fail("the snapshot was refused")
        end
        local Send = OpenStorageTab()
        if not Send then
            return Fail("the Storage tab did not open")
        end
        Send({ type = "AskDeleteStoreEntry", id = entry.id })
        local _, dialog = StaticPopup_Visible("GENERIC_CONFIRMATION")
        if not dialog then
            return Fail("no question was asked")
        end
        local said = dialog:GetTextFontString():GetText()
        local line = format(DebindPrivate.L["IMPORT_DELETE_CONFIRM_SWITCHES"], "$debkitwanted")
        if not said:find(line, 1, true) then
            return Fail(format("the question reads %s", said))
        end
        return Pass("the paragraph names the awaited Switch alone")
    end,
})

--- **What an address is judged by is the client's**: how it writes a GUID, which classes can be played and how many
--- specializations each has. Headless makes all three up, and a judgment that refuses one of these leaves a Switch
--- brought from a snapshot without that row. It writes nothing.
RegisterTest("Storage: a Switch row's address", {
    description = "Every playable class, and this character under its own class alone, take a Switch row at each specialization layer they have here, and none past the last",
    run = function()
        local guid = UnitGUID("player")
        local taken, own = 0, false
        for _, class in ipairs(DebindPrivate.ClassSpecCatalog()) do
            local last = DebindPrivate.SpecLayerCount(class.id)
            local isMine = class.classFile == Constants.PLAYER_CLASS
            own = own or isMine
            for _, owner in ipairs({ DebindPrivate.ACCOUNT_OWNER, guid }) do
                local takes = owner ~= guid or isMine
                for spec = 0, last do
                    if DebindPrivate.TakesSwitchRowAt(owner, class.classFile, spec) ~= takes then
                        return Fail(format("%s / %s / %d is %s", owner, class.classFile, spec, takes and "refused" or "taken"))
                    end
                    taken = taken + (takes and 1 or 0)
                end
                if DebindPrivate.TakesSwitchRowAt(owner, class.classFile, last + 1) then
                    return Fail(format("%s / %s / %d is taken", owner, class.classFile, last + 1))
                end
            end
        end
        if not own then
            return Fail(format("the client's playable classes do not name this character's, %s", tostring(Constants.PLAYER_CLASS)))
        end
        return Pass(format("%d addresses taken", taken))
    end,
})

--- The most the core may spend building a snapshot's key view for a pick. **Ours, not measured off anything**: the
--- point past which a pick visibly hitches. It means that only for the snapshot below: General, the class's cell
--- and this character's, each holding 488 keys (8 modifier sets over 61 keys) twice, 2,928 keyed actions, and 300
--- keyless ones in General. A change to that shape changes what the number is held against.
local KEY_VIEW_CORE_MS = 100

--- **The cost is the client's**: the keyless group is sorted by the names `NameAndIconForAction` asks the spell
--- book for, and each key's order is made of `MakeOrderRecord`'s bindings, at the client's Lua speed. Headless has
--- neither. What is timed is what the core is asked for a snapshot picked in the key view with every header open,
--- which is how a pick starts: the headers (`PreviewBuckets`, the first `GetEntryPayload` with it, then
--- `PreviewKeyHeaders`) and the rows of every key (`PreviewKeyRows`). **The model's own work on the answers is not
--- in it** (the members, the tally, the list it builds): timing that would mean driving the window, and putting
--- back everything a pick writes.
RegisterTest(format("Storage: the core builds a large snapshot's key view inside %d ms", KEY_VIEW_CORE_MS), {
    description = format("The core's headers and every key's rows of a snapshot of 3,228 actions take under %d ms", KEY_VIEW_CORE_MS),
    applies = Applies,
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Store = DebindPrivate.Store

        -- In `Constants.MODIFIER_ORDER`, as every key the addon writes.
        local mods = { "", "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }
        local bases = { "BUTTON3", "BUTTON4", "BUTTON5" }
        for i = 1, 12 do
            bases[#bases + 1] = "F" .. i
        end
        for i = 0, 9 do
            bases[#bases + 1] = tostring(i)
            bases[#bases + 1] = "NUMPAD" .. i
        end
        for i = string.byte("A"), string.byte("Z") do
            bases[#bases + 1] = string.char(i)
        end
        local keys = {}
        for _, mod in ipairs(mods) do
            for _, base in ipairs(bases) do
                keys[#keys + 1] = mod .. base
            end
        end
        -- Each key twice in each cell, numbered as a layer numbers a key's group.
        local function Cell()
            local list = {}
            for _, key in ipairs(keys) do
                for seq = 1, 2 do
                    list[#list + 1] = { type = Constants.SPELL, value = 6603, key = key, seq = seq }
                end
            end
            return list
        end
        local general = Cell()
        for _ = 1, 300 do
            general[#general + 1] = { type = Constants.SPELL, value = 6603 }
        end
        local guid, class = UnitGUID("player"), Constants.PLAYER_CLASS
        local payload = {
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = general }, [class] = { [0] = Cell() } },
                [guid] = { [class] = { [0] = Cell() } },
            },
            characters = { [guid] = { name = DebindPrivate.GetUnitFullName("player"), class = class } },
        }
        -- **Taken out of the tester's store however the case ends**, and so registered before the store is
        -- written: `StoreEntry` keeps the entry and then signals, and a listener that raises there would end the
        -- case before an id came back. The entry is found by the payload table it keeps.
        AddTeardown(function()
            for _, stored in ipairs(Store.GetEntries()) do
                if stored.payload == payload then
                    Store.DeleteEntry(stored.id)
                    return
                end
            end
        end)
        local entry, reason = Store.StorePayload(payload)
        if not entry then
            return Fail(format("the snapshot was refused: %s", tostring(reason)))
        end

        local start = debugprofilestop()
        local buckets = Store.PreviewBuckets(entry.id)
        local headers = buckets and Store.PreviewKeyHeaders(entry.id, buckets.revision)
        local split = debugprofilestop()
        if not headers then
            return Fail("the snapshot gave no key headers")
        end
        local actions = 0
        for _, header in ipairs(headers) do
            actions = actions + #Store.PreviewKeyRows(entry.id, buckets.revision, header.id)
        end
        local total = debugprofilestop() - start
        local said = format("headers %.1f ms, rows %.1f ms, %d actions under %d headers",
            split - start, total - (split - start), actions, #headers)
        if total > KEY_VIEW_CORE_MS then
            return Fail(format("%.1f ms, over %d: %s", total, KEY_VIEW_CORE_MS, said))
        end
        return Pass(said)
    end,
})

--- The store runs what is sent to it on a later frame, as the window's cases wait for it.
local function Settled()
    if not Kit.WaitUntil(function()
        local store = DebindUIWindow.store
        return store.phase == nil and not store.undrawn and #store.queue == 0
    end) then
        error("DebindUI's store did not run what was sent to it", 0)
    end
end

--- **The frames the specs stand in for**: the button of a Switch header is a child the XML makes and the client shows
--- or hides, and the question is the client's own static popup, pressed by its own buttons. Headless holds what each
--- is told; here they are pressed.
RegisterTest("Storage: a Switch I lack comes whole by its header's button", {
    description = "The button stands on a Switch the profile lacks and on no other, the question lists what the plan holds, a no writes nothing and a yes makes the Switch and the one it calls with their rows",
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Store, L = DebindPrivate.Store, DebindPrivate.L
        local whole, called, mine = "$debtest_whole", "$debtest_called", "$debtest_mine"
        for _, name in ipairs({ whole, called, mine }) do
            if DebindPrivate.ResolveSwitchDefinition(name) then
                return Fail(format("this profile already has %s", name))
            end
        end

        if not (DebindUIWindow and DebindUIWindow:IsShown()) then
            SlashCmdList["DEBIND"]("")
        end
        Settled()
        local store = DebindUIWindow.store
        local state = store.model.state
        local panel, tab = state.window.panel, state.storage.previewTab

        local class = Constants.PLAYER_CLASS
        local other = class == "MAGE" and "WARRIOR" or "MAGE"
        local MODES = Constants.SWITCH_MODES
        local payload = {
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } },
            switches = {
                account = {
                    GENERAL = { [0] = {
                        [whole] = { mode = MODES.EXPR, expr = "[" .. called .. "]" },
                        [mine] = { mode = MODES.MANUAL, resetValue = true },
                    } },
                    [class] = { [0] = {
                        [whole] = { mode = MODES.MANUAL, resetValue = false },
                        [called] = { mode = MODES.IGNORE },
                    } },
                },
                -- This character's cell under a class it is not: a row the profile takes nowhere.
                [UnitGUID("player")] = { [other] = { [0] = { [whole] = { mode = MODES.IGNORE } } } },
            },
        }
        AddTeardown(function()
            for _, stored in ipairs(Store.GetEntries()) do
                if stored.payload == payload then
                    Store.DeleteEntry(stored.id)
                    break
                end
            end
            for _, name in ipairs({ whole, called, mine }) do
                DebindPrivate.DeleteSwitch(name)
            end
            store:Dispatch({ type = "PickStoragePreviewTab", tab = tab })
            store:Dispatch({ type = "SelectPanel", panel = panel })
            Settled()
            DebindUIWindow.CloseButton:Click()
        end)
        DebindPrivate.CreateSwitch(mine)
        local entry, reason = Store.StorePayload(payload)
        if not entry then
            return Fail(format("the snapshot was refused: %s", tostring(reason)))
        end
        store:Dispatch({ type = "SelectPanel", panel = "storage" })
        store:Dispatch({ type = "PickStorageRow", item = entry.id })
        store:Dispatch({ type = "PickStoragePreviewTab", tab = "switches" })
        Settled()

        local function Header(name)
            local found
            DebindUIWindow.Storage.switchList.scrollBox:ForEachFrame(function(frame, elementData)
                if elementData.kind == "header" and frame.label == name then
                    found = frame
                end
            end)
            return found
        end
        if not (Header(whole) and Header(mine)) then
            return Fail("the Switches tab does not stand the snapshot's Switches")
        end
        if not Header(whole).AddButton:IsShown() then
            return Fail("a Switch the profile lacks has no button")
        end
        if Header(mine).AddButton:IsShown() then
            return Fail("a Switch the profile has has the button")
        end

        --- The question up after the button's press, or nil.
        local function Ask()
            Header(whole).AddButton:Click()
            Settled()
            local _, dialog = StaticPopup_Visible("GENERIC_CONFIRMATION")
            return dialog
        end
        local dialog = Ask()
        if not dialog then
            return Fail("the press asked nothing")
        end
        local text = dialog.data.text_arg1
        local function Count(n)
            return format(L["COUNT_SWITCH_SETTINGS"], n)
        end
        for _, line in ipairs({
            format(L["STORAGE_SWITCH_WHOLE_CONFIRM"], whole, Count(3)),
            format(L["STORAGE_SWITCH_WHOLE_WITH"], called),
            format(L["STORAGE_SWITCH_WHOLE_SKIPPED"], Count(1)),
        }) do
            if not text:find(line, 1, true) then
                return Fail(format("the question has no %q: %q", line, text))
            end
        end
        dialog:GetButton(2):Click()
        Settled()
        if DebindPrivate.ResolveSwitchDefinition(whole) or DebindPrivate.ResolveSwitchDefinition(called) then
            return Fail("a no made a Switch")
        end

        dialog = Ask()
        if not dialog then
            return Fail("the second press asked nothing")
        end
        dialog:GetButton(1):Click()
        Settled()
        local account = DebindPrivate.db.global.switches.account
        local root, cell = account.GENERAL[0][whole], account[class] and account[class][0]
        if not (root and root.expr == "[" .. called .. "]") then
            return Fail("the yes did not make the Switch with its General row")
        end
        if not (cell and cell[whole] and cell[whole].resetValue == false and cell[called] and account.GENERAL[0][called]) then
            return Fail("the class rows, or the Switch it calls, did not come")
        end
        if Header(whole).AddButton:IsShown() then
            return Fail("the button stayed on a Switch now in the profile")
        end
        return Pass("asked over 3 settings with 1 left out, a no wrote nothing and a yes made both Switches")
    end,
})

--- **Only the client lays text out and knows an atlas**: whether a layer's name is cut beside the icon, the check and
--- [Add...], whether each icon keeps its place, and whether the tooltip shows whole the longest expression
--- our box lets be typed.
RegisterTest("Storage: a Switch row's layer name stands whole", {
    description = "On a snapshot built with the longest usual layer names, no row's name is truncated, the tooltip of the other realm's row names that realm, the check and the two marked answers' icons have their atlases, a row set manually shows no icon and no icon is wider than its 20; the tooltip of a row and of a header show a 100 letter expression and a 31 letter Switch name whole",
    applies = Applies,
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local Store = DebindPrivate.Store
        --- 31 letters after the "$", the most a name has.
        local name = "$debtest_abcdefghijklmnopqrstuvw"
        if DebindPrivate.ResolveSwitchDefinition(name) then
            return Fail(format("this profile already has %s", name))
        end
        for _, atlas in ipairs({ "auctionhouse-icon-checkmark", "UI-RefreshButton", "common-icon-redx" }) do
            if not C_Texture.GetAtlasInfo(atlas) then
                return Fail(format("this client has no atlas %s", atlas))
            end
        end

        local MODES = Constants.SWITCH_MODES
        --- Exactly the most letters our box lets be typed, with no space to break a line at.
        local expr = "[nocombat" .. string.rep(",nostealth", 9) .. "]"
        if #expr ~= Constants.MAX_SWITCH_EXPR_LETTERS then
            return Fail(format("the expression built has %d letters", #expr))
        end
        local function Cell()
            return { [name] = { mode = MODES.MANUAL, resetValue = true } }
        end
        local here, away = "Player-1-DEBTESTHERE", "Player-1-DEBTESTAWAY"
        local payload = {
            v = Store.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } },
            switches = {
                account = {
                    GENERAL = { [0] = { [name] = { mode = MODES.EXPR, expr = expr } } },
                    DRUID = { [1] = Cell() },
                    DEATHKNIGHT = { [3] = Cell() },
                    HUNTER = { [1] = Cell() },
                    SHAMAN = { [2] = Cell() },
                    DEMONHUNTER = { [2] = { [name] = { mode = MODES.IGNORE } } },
                },
                [here] = { DRUID = { [4] = Cell() } },
                [away] = { SHAMAN = { [2] = Cell() } },
            },
            --- Twelve letters is the longest a character's name is.
            characters = {
                [here] = { name = "Wonderwallsx", class = "DRUID" },
                [away] = { name = "Wonderwallsx", realm = "AzjolNerub", class = "SHAMAN" },
            },
        }
        local ROWS = 8

        if not (DebindUIWindow and DebindUIWindow:IsShown()) then
            SlashCmdList["DEBIND"]("")
        end
        Settled()
        local store = DebindUIWindow.store
        local state = store.model.state
        local panel, tab = state.window.panel, state.storage.previewTab
        AddTeardown(function()
            GameTooltip:Hide()
            for _, stored in ipairs(Store.GetEntries()) do
                if stored.payload == payload then
                    Store.DeleteEntry(stored.id)
                    break
                end
            end
            store:Dispatch({ type = "PickStoragePreviewTab", tab = tab })
            store:Dispatch({ type = "SelectPanel", panel = panel })
            Settled()
            DebindUIWindow.CloseButton:Click()
        end)
        local entry, reason = Store.StorePayload(payload)
        if not entry then
            return Fail(format("the snapshot was refused: %s", tostring(reason)))
        end
        store:Dispatch({ type = "SelectPanel", panel = "storage" })
        store:Dispatch({ type = "PickStorageRow", item = entry.id })
        store:Dispatch({ type = "PickStoragePreviewTab", tab = "switches" })
        Settled()

        local header, rows
        if not Kit.WaitUntil(function()
            header, rows = nil, {}
            DebindUIWindow.Storage.switchList.scrollBox:ForEachFrame(function(frame, elementData)
                if elementData.kind == "header" then
                    header = frame
                elseif elementData.kind == "item" then
                    rows[#rows + 1] = frame
                end
            end)
            return header and #rows == ROWS and rows[1].Name:GetWidth() > 0
        end) then
            return Fail(format("the Switches tab stands %d of %d rows", rows and #rows or 0, ROWS))
        end

        local cut, widest, room, icon = {}, 0, 0, 0
        for _, row in ipairs(rows) do
            local marked = row.mode == MODES.EXPR or row.mode == MODES.IGNORE
            if row.Mode:IsShown() ~= marked then
                return Fail(format("the row of %s, mode %s, %s an icon", row.label, tostring(row.mode),
                    marked and "lacks" or "has"))
            end
            if marked then
                icon = math.max(icon, row.Mode:GetWidth())
            end
            local width = row.Name:GetUnboundedStringWidth()
            widest, room = math.max(widest, width), row.Name:GetWidth()
            if row.Name:IsTruncated() then
                cut[#cut + 1] = format("%s (%.0f)", row.label, width)
            end
        end
        if #cut > 0 then
            return Fail(format("cut in %.0f: %s", room, table.concat(cut, ", ")))
        end
        if icon > 20 then
            return Fail(format("an answer's icon is %.1f wide, over its place of 20", icon))
        end

        --- The lines of the tooltip up now, or nil and the line that is cut.
        local function TooltipLines()
            local lines = {}
            for i = 1, GameTooltip:NumLines() do
                local line = _G["GameTooltipTextLeft" .. i]
                if line:IsTruncated() then
                    return nil, line:GetText()
                end
                lines[line:GetText()] = true
            end
            return lines
        end
        local general
        for _, row in ipairs(rows) do
            if row.expr == expr then
                general = row
            end
        end
        if not general then
            return Fail("no row holds the expression")
        end
        general:ShowTooltip()
        local lines, cutLine = TooltipLines()
        if not lines then
            return Fail(format("the row's tooltip cuts %q", cutLine))
        end
        if not lines[expr] then
            return Fail("the row's tooltip does not hold the expression")
        end
        -- The rows leave a character's realm out, so the tooltip is where it is named. On a tester's realm of the
        -- same name the client's way is the bare name.
        local titled = "Wonderwallsx"
        if GetNormalizedRealmName() ~= "AzjolNerub" then
            titled = format(FULL_PLAYER_NAME, titled, "AzjolNerub")
        end
        local named = false
        for _, row in ipairs(rows) do
            row:ShowTooltip()
            lines, cutLine = TooltipLines()
            if not lines then
                return Fail(format("the row's tooltip cuts %q", cutLine))
            end
            local title = _G["GameTooltipTextLeft1"]:GetText()
            named = named or (title:find(titled, 1, true) and title:find("/", 1, true)) ~= nil
        end
        if not named then
            return Fail(format("no row's tooltip is titled %s", titled))
        end
        header:ShowTooltip()
        lines, cutLine = TooltipLines()
        if not lines then
            return Fail(format("the header's tooltip cuts %q", cutLine))
        end
        if not lines[name] then
            return Fail("the header's tooltip does not hold the name")
        end
        return Pass(format("the widest name is %.0f of %.0f; the 31 letter Switch name is %s on its header", widest, room,
            header.ButtonText:IsTruncated() and "cut" or "whole"))
    end,
})

--- Needs the game: the client makes a menu as wide as its widest line.
RegisterTest("Storage: a long macro conditional does not widen the menu that replaces it", {
    description = "The [Add...] menu of a Switch row is as wide over a layer holding a macro conditional of 900 letters as over one of 8",
    applies = Applies,
    run = function()
        if not DebindPrivate.LoadStore() then
            return Fail("DebindStorage did not load")
        end
        local MODES = Constants.SWITCH_MODES
        local name = "$debtest_wide"
        AddTeardown(function() DebindPrivate.DeleteSwitch(name) end)
        local entry = SnapshotHolding({ [name] = { mode = MODES.MANUAL, resetValue = true } })
        if not entry then
            return Fail("the snapshot was refused")
        end
        local Send, Drawn = OpenStorageTab()
        if not Send then
            return Fail("the Storage tab did not open")
        end
        AddTeardown(function() Menu.GetManager():CloseMenus() end)
        Send({ type = "PickStorageRow", item = entry.id })
        Send({ type = "PickStoragePreviewTab", tab = "switches" })

        --- The width of the menu while the profile's General row holds `expr`, or nil and what went wrong.
        local function MenuWidth(expr)
            Kit.Write(function() DebindPrivate.Switches[name] = { mode = MODES.EXPR, expr = expr } end)
            Drawn()
            local row
            if not Kit.WaitUntil(function()
                row = nil
                DebindUIWindow.Storage.switchList.scrollBox:ForEachFrame(function(frame, elementData)
                    if elementData.kind == "item" then
                        row = frame
                    end
                end)
                return row
            end) then
                return nil, "the snapshot's row does not stand"
            end
            row.AddButton:Click()
            Drawn()
            local menu
            if not Kit.WaitUntil(function()
                menu = Menu.GetManager():GetOpenMenu()
                return menu and menu:GetWidth() > 0
            end) then
                return nil, "the press opened no menu"
            end
            local replaces = false
            menu:EnumerateElementDescriptions(function(_, description)
                local text = MenuUtil.GetElementText(description)
                replaces = replaces or (text and text:find(DebindPrivate.L["SWITCH_MODE_MACRO_CONDITIONAL"], 1, true) ~= nil)
            end)
            local width = menu:GetWidth()
            Menu.GetManager():CloseMenus()
            if not replaces then
                return nil, "no line of the menu says it replaces a macro conditional"
            end
            return width
        end
        local short, why = MenuWidth("[combat]")
        if not short then
            return Fail(why)
        end
        local long
        long, why = MenuWidth("[combat" .. string.rep(",stealth", 111) .. "]")
        if not long then
            return Fail(why)
        end
        if math.abs(long - short) > 1 then
            return Fail(format("%.0f wide over the short one and %.0f over the long one", short, long))
        end
        return Pass(format("%.0f wide over both", long))
    end,
})
