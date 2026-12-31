-- The Storage panel's left column (`DebindUI/Model/Storage.lua`): the rows the store and the profile make, the
-- pick and its filtering, the signal that moves the snapshots, and the tab when the store cannot be had. It
-- is driven the way the frames drive it, by commands to a store; the core and the store are the real ones. No
-- WoW client needed.

return function(DebindPrivate, DebindStorage, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;
    local Storage = DebindUI.Storage;
    local shim = require("wow_shim");

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    local ME = "Player-1-STORAGETAB";
    local OTHER = "Player-1-STORAGEOTHER";
    local CLASS = Constants.PLAYER_CLASS;
    _G.UnitGUID = function() return ME; end

    --- A profile with an action on the general layer, one on this class's layer and one of another
    --- character, and an empty store.
    local function Load()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = {
                account = {
                    GENERAL = { [0] = N({ { type = Constants.SPELL, value = 1, key = "G" } }) },
                    [CLASS] = { [0] = N({ { type = Constants.SPELL, value = 2, key = "C" }, { type = Constants.SPELL, value = 3 } }) },
                },
                [OTHER] = { PRIEST = { [1] = N({ { type = Constants.SPELL, value = 4, key = "O" } }) } },
            },
            characters = {
                [ME] = { name = "Tester", realm = "TestRealm", class = CLASS, switches = {} },
                [OTHER] = { name = "Other", realm = "TestRealm", class = "PRIEST" },
            },
            switches = { account = { GENERAL = { [0] = {} } } },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- `fn` with the store hearing the core's signals, as it does in the game.
    local function WithInputs(fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    local function Start()
        -- The saved grouping outlives a store, as it outlives a session: a test that picked the key view would
        -- otherwise open the next one in it.
        local main = DebindUI.GetUIVars().main;
        if (main) then
            main.storageView = nil;
        end
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
        Send({ type = "SelectPanel", panel = "storage" });
    end

    local function ViewOf()
        return Views.Storage.View(store.model);
    end

    --- The items of the left column in the order they stand.
    local function Items()
        local out = {};
        for i, elementData in ipairs(ViewOf().list.built.elements) do
            out[i] = elementData.item;
        end
        return out;
    end

    local function RowOf(item)
        local list = ViewOf().list;
        return list.Row(list.built.itemData[item]);
    end

    local function Joined(items)
        local out = {};
        for i, item in ipairs(items) do
            out[i] = tostring(item);
        end
        return table.concat(out, ",");
    end

    ---------------------------------------------------------------------------
    -- The rows
    ---------------------------------------------------------------------------

    test("the live row and the heading stand above the snapshots, which come newest first", function()
        Load();
        local first = DebindStorage.CreateAccountEntry();
        local second = DebindStorage.CreateAccountEntry();
        Start();
        check(Joined(Items()) == "live,snapshotsHeader," .. second.id .. "," .. first.id, "the rows: " .. Joined(Items()));
        check(ViewOf().list.emptyText == nil, "the list says it is empty");
    end);

    test("with no snapshot the list says so, and the live row and the heading still stand", function()
        Load();
        Start();
        check(Joined(Items()) == "live,snapshotsHeader", "the rows: " .. Joined(Items()));
        check(ViewOf().list.emptyText == DebindUI.Core.L["IMPORT_DRAWER_EMPTY"], "no empty text");
    end);

    test("a snapshot's row carries its plain name, its colour key, its date and its counts", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        DebindStorage.SetEntryText(entry, "My |cffff0000backup", "Before the patch");
        Start();
        local row = RowOf(entry.id);
        check(row.kind == "entry" and row.id == entry.id, "not the entry's row");
        check(row.name == "My ||cffff0000backup", "the name was not made plain: " .. tostring(row.name));
        check(row.description == "Before the patch", "description: " .. tostring(row.description));
        check(row.received == entry.received, "the date is not when it arrived");
        check(row.counts.keys == 3 and row.counts.actions == 4, "counts: " .. row.counts.keys .. " keys, " .. row.counts.actions .. " actions");
        check(row.counts.classes == 2 and row.counts.characters == 1, "who: " .. row.counts.classes .. ", " .. row.counts.characters);
        check(row.colorKey == nil, "an entry of two classes has no colour: " .. tostring(row.colorKey));
    end);

    --- `text` with every doubled bar taken out: what is left of a bar is markup the client would read.
    local function LiveBars(text)
        return (text:gsub("||", "")):find("|", 1, true) ~= nil;
    end

    test("the names a string gave its characters and classes come to the row made plain and short", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local payload = entry.payload;
        payload.characters[OTHER].name = "|cffff0000Bad|r";
        payload.characters[OTHER].realm = string.rep("x", 100);
        payload.layers[OTHER]["|TInterface\\Icons\\X:0|t"] = { [1] = { { type = Constants.SPELL, value = 7, key = "Q", seq = 1 } } };
        Start();
        local row = RowOf(entry.id);
        check(#row.characters == 1, "characters: " .. #row.characters);
        local character = row.characters[1];
        check(character.name == "||cffff0000Bad||r", "the character's name: " .. tostring(character.name));
        check(not LiveBars(character.name), "a live bar in the character's name");
        check(#character.realm <= 35 and character.realm:sub(1, 32) == string.rep("x", 32), "the realm was not cut: " .. #character.realm);
        check(#row.classes == 3, "classes: " .. #row.classes);
        for _, class in ipairs(row.classes) do
            check(not LiveBars(class.name), "a live bar in the class name " .. class.name);
        end
    end);

    -- The shim's death knight is a class nobody plays here, as retail's are on camelot.
    test("a class nobody plays here is named by retail's name, and a class key nobody has a name for never by the key", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local layers = entry.payload.layers;
        layers.account.DEATHKNIGHT = { [0] = { { type = Constants.SPELL, value = 7, key = "Q", seq = 1 } } };
        layers.account.NOSUCHCLASS = { [0] = { { type = Constants.SPELL, value = 8, key = "R", seq = 1 } } };
        Start();
        local names = {};
        for _, class in ipairs(RowOf(entry.id).classes) do
            names[class.class] = class.name;
        end
        check(names.DEATHKNIGHT == "Death Knight", "the death knight: " .. tostring(names.DEATHKNIGHT));
        check(names.NOSUCHCLASS == DebindPrivate.L["STORAGE_PREVIEW_UNKNOWN_CLASS"], "a key nobody has: " .. tostring(names.NOSUCHCLASS));
        check(names[CLASS] == Constants.CLASS_NAMES[CLASS], "this class: " .. tostring(names[CLASS]));
    end);

    test("a character no string named is called by its key, made plain", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.characters[OTHER] = nil;
        entry.payload.layers["|cffff0000Nobody|r"] = entry.payload.layers[OTHER];
        entry.payload.layers[OTHER] = nil;
        Start();
        local row = RowOf(entry.id);
        check(#row.characters == 1 and row.characters[1].name == nil, "the character has a name");
        check(row.characters[1].owner == "||cffff0000Nobody||r", "the key: " .. tostring(row.characters[1].owner));
    end);

    test("an entry of one class is painted by it, and one of the account-wide layer alone by the account", function()
        Load();
        local mage = DebindStorage.CreateEntry();
        -- Down to the account-wide layer alone, through the one edit an entry has.
        local general, classActions = DebindStorage.CreateEntry(), {};
        DebindStorage.ForEachPayloadLayer(general.payload, function(actions, _, class)
            if (class ~= "GENERAL") then
                for _, action in ipairs(actions) do
                    classActions[action] = true;
                end
            end
        end);
        check(DebindStorage.RemoveEntryActions(general, classActions) == 2, "the class layer's two actions did not go");
        Start();
        check(RowOf(mage.id).colorKey == CLASS, "class: " .. tostring(RowOf(mage.id).colorKey));
        check(RowOf(general.id).colorKey == "account", "general: " .. tostring(RowOf(general.id).colorKey));
    end);

    test("the live row's counts are what an entry made from the account would count", function()
        Load();
        Start();
        local payload = DebindStorage.BuildAccountPayload();
        local held = DebindStorage.DescribePayload(payload);
        local keys, actions = DebindStorage.CountEntry({ payload = payload });
        local counts = RowOf(Storage.LIVE).counts;
        check(counts.classes == #held.classes and counts.characters == #held.characters, "who: " .. counts.classes .. ", " .. counts.characters);
        check(counts.keys == keys and counts.actions == actions, "what: " .. counts.keys .. ", " .. counts.actions);
        check(counts.actions == 4, "the fixture holds four actions: " .. counts.actions);
    end);

    ---------------------------------------------------------------------------
    -- The signal
    ---------------------------------------------------------------------------

    test("an entry stored, renamed or deleted moves inputs.store, and the rows follow it", function()
        Load();
        Start();
        WithInputs(function()
            local before = store.model.state.inputs.store;
            local entry = DebindStorage.CreateAccountEntry();
            store:Flush();
            check(store.model.state.inputs.store == before + 1, "storing did not move the counter");
            check(Joined(Items()) == "live,snapshotsHeader," .. entry.id, "the new entry is not a row: " .. Joined(Items()));
            DebindStorage.SetEntryText(entry, "Named", nil);
            store:Flush();
            check(store.model.state.inputs.store == before + 2, "renaming did not move the counter");
            check(RowOf(entry.id).name == "Named", "the row did not follow the name");
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(store.model.state.inputs.store == before + 3, "deleting did not move the counter");
            check(Joined(Items()) == "live,snapshotsHeader", "the deleted entry is still a row: " .. Joined(Items()));
        end);
    end);

    test("the live row's counts follow the profile", function()
        Load();
        Start();
        WithInputs(function()
            check(RowOf(Storage.LIVE).counts.actions == 4, "before");
            local added = { type = Constants.SPELL, value = 9, key = "Z", seq = 2 };
            DebindPrivate.GetProfileLayer(1):Insert(added);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ added }));
            store:Flush();
            check(RowOf(Storage.LIVE).counts.actions == 5, "after: " .. RowOf(Storage.LIVE).counts.actions);
        end);
    end);

    ---------------------------------------------------------------------------
    -- The pick
    ---------------------------------------------------------------------------

    test("a press picks a row, a press on the picked row lets it go, and another row takes the pick", function()
        Load();
        local first = DebindStorage.CreateAccountEntry();
        local second = DebindStorage.CreateAccountEntry();
        Start();
        Send({ type = "PickStorageRow", item = first.id });
        check(RowOf(first.id).picked and not RowOf(second.id).picked, "the first is not the pick");
        Send({ type = "PickStorageRow", item = second.id });
        check(RowOf(second.id).picked and not RowOf(first.id).picked, "the pick did not move");
        Send({ type = "PickStorageRow", item = second.id });
        check(store.model.state.storage.selected == nil and not RowOf(second.id).picked, "the picked row was not let go");
        Send({ type = "PickStorageRow", item = Storage.LIVE });
        check(RowOf(Storage.LIVE).picked, "the live row is not the pick");
        Send({ type = "PickStorageRow", item = Storage.LIVE });
        check(not RowOf(Storage.LIVE).picked, "the live row was not let go");
    end);

    test("a press on the heading, or on an id the store lost, picks nothing", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        Send({ type = "PickStorageRow", item = Storage.SNAPSHOTS_HEADER });
        check(store.model.state.storage.selected == nil, "the heading was picked");
        Send({ type = "PickStorageRow", item = entry.id + 100 });
        check(store.model.state.storage.selected == nil, "an id the store does not hold was picked");
    end);

    test("a pick whose entry was deleted reads as none, and the state is left as it was", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            check(Storage.Picked(store.model) == entry.id, "the pick is not read");
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(Storage.Picked(store.model) == nil, "a pick of a deleted entry is read");
            check(store.model.state.storage.selected == entry.id, "the state was shortened");
        end);
    end);

    test("the pick outlives the window being closed", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        Send({ type = "PickStorageRow", item = entry.id });
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleWindow" });
        check(Storage.Picked(store.model) == entry.id, "the pick was lost");
    end);

    ---------------------------------------------------------------------------
    -- The panel and the store being there
    ---------------------------------------------------------------------------

    --- `fn` with `DebindStorage` switched off, or on with a store that will not load: `Store` unset and `LoadStore`
    --- answering false. Answers how many times `LoadStore` was asked.
    local function WithStoreMissing(fn, switchedOff)
        local kept, keptLoad = DebindPrivate.Store, DebindPrivate.LoadStore;
        local keptStates = shim.world.addOnStates;
        local asked = 0;
        DebindPrivate.Store = nil;
        DebindPrivate.LoadStore = function()
            asked = asked + 1;
            return false;
        end;
        if (switchedOff) then
            shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
        end
        local ok, err = pcall(fn);
        DebindPrivate.Store, DebindPrivate.LoadStore = kept, keptLoad;
        shim.world.addOnStates = keptStates;
        if (not ok) then
            error(err, 0);
        end
        return function() return asked; end;
    end

    test("with DebindStorage switched off the tab is dark, and picking it neither loads nor moves the window", function()
        Load();
        local asked = WithStoreMissing(function()
            store = DebindUI.NewStore();
            Send({ type = "ToggleWindow" });
            check(Views.Window.View(store.model).disabledPanels.storage == true, "the tab is not dark");
            check(Views.Window.View(store.model).disabledPanels.overview == nil, "another tab is dark");
            Send({ type = "SelectPanel", panel = "storage" });
            check(Views.Window.View(store.model).panel == "overview", "the window moved to the tab");
        end, true);
        check(asked() == 0, "the store was asked for " .. asked() .. " times");
    end);

    test("the client is asked whether DebindStorage is on when the window first opens, and never again", function()
        Load();
        store = DebindUI.NewStore();
        local asked = 0;
        local kept = _G.C_AddOns.GetAddOnEnableState;
        _G.C_AddOns.GetAddOnEnableState = function(...) asked = asked + 1; return kept(...); end;
        local ok, err = pcall(function()
            Send({ type = "ToggleWindow" });
            check(asked == 1, "asked " .. asked .. " times at the opening");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Views.Window.View(store.model);
            Send({ type = "SelectPanel", panel = "overview" });
            check(asked == 1, "asked " .. asked .. " times in all");
            shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
            check(Views.Window.View(store.model).disabledPanels.storage == nil, "a switch made while the window stands was read");
            Send({ type = "ToggleWindow" });
            Send({ type = "ToggleWindow" });
            check(asked == 1 and Views.Window.View(store.model).disabledPanels.storage == nil, "the window opened again read it");
        end);
        _G.C_AddOns.GetAddOnEnableState = kept;
        shim.world.addOnStates = {};
        check(ok, tostring(err));
    end);

    test("with DebindStorage on but not loading, the window stays where it was", function()
        Load();
        local asked = WithStoreMissing(function()
            store = DebindUI.NewStore();
            Send({ type = "ToggleWindow" });
            check(Views.Window.View(store.model).disabledPanels.storage == nil, "the tab is dark");
            Send({ type = "SelectPanel", panel = "storage" });
            check(Views.Window.View(store.model).panel == "overview", "the window moved without a store");
        end);
        check(asked() == 1, "the store was asked for " .. asked() .. " times");
    end);

    test("the tab asks for the store when it is picked and moves the window once it is there", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local asked = 0;
        local keptLoad = DebindPrivate.LoadStore;
        DebindPrivate.LoadStore = function() asked = asked + 1; return keptLoad(); end;
        local ok, err = pcall(function()
            store = DebindUI.NewStore();
            Send({ type = "ToggleWindow" });
            check(asked == 0, "the store was asked for before the tab was picked");
            Send({ type = "SelectPanel", panel = "storage" });
            check(Views.Window.View(store.model).panel == "storage" and asked == 1, "the window did not move: " .. asked);
            check(Joined(Items()) == "live,snapshotsHeader," .. entry.id, "the rows: " .. Joined(Items()));
        end);
        DebindPrivate.LoadStore = keptLoad;
        check(ok, tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- Making
    ---------------------------------------------------------------------------

    test("making from this character and from this account each adds a row and lands on it", function()
        Load();
        Start();
        WithInputs(function()
            Send({ type = "CreateStoreEntry", source = "character" });
            local first = store.model.state.storage.selected;
            check(type(first) == "number" and Storage.Picked(store.model) == first, "no landing on the made entry: " .. tostring(first));
            check(RowOf(first).picked and RowOf(first).colorKey == CLASS, "the row of this character's entry");
            Send({ type = "CreateStoreEntry", source = "account" });
            local second = store.model.state.storage.selected;
            check(second ~= first and Storage.Picked(store.model) == second, "no landing on the second");
            check(Joined(Items()) == "live,snapshotsHeader," .. second .. "," .. first, "the rows: " .. Joined(Items()));
            check(RowOf(second).counts.actions == 4, "the account entry holds the account: " .. RowOf(second).counts.actions);
            check(not RowOf(first).picked, "the first is still picked");
            check(ViewOf().list.reveal ~= nil and ViewOf().list.reveal.key == second, "the list is not asked to show the new row");
            Send({ type = "ToggleWindow" });
            check(store.model.state.storage.reveal == nil, "the ask stands after the window closed");
            Send({ type = "ToggleWindow" });
            Send({ type = "CreateStoreEntry", source = "character" });
            Send({ type = "SelectPanel", panel = "overview" });
            check(store.model.state.storage.reveal == nil, "the ask stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "CreateStoreEntry", source = "character" });
            local made = ViewOf().list.reveal.key;
            DebindStorage.DeleteEntry(made);
            store:Flush();
            check(store.model.state.storage.reveal == nil, "the ask stands for a row that is gone");
        end);
    end);

    test("every change of the pick goes through Storage.SetSelected", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        local kept, calls = Storage.SetSelected, { n = 0 };
        Storage.SetSelected = function(model, item)
            calls.n = calls.n + 1;
            calls[calls.n] = item;
            return kept(model, item);
        end;
        local ok, err = pcall(function()
            WithInputs(function()
                Send({ type = "PickStorageRow", item = entry.id });
                Send({ type = "PickStorageRow", item = entry.id });
                Send({ type = "CreateStoreEntry", source = "character" });
            end);
        end);
        Storage.SetSelected = kept;
        check(ok, tostring(err));
        check(calls.n == 3 and calls[1] == entry.id and calls[2] == nil and type(calls[3]) == "number", "calls: " .. calls.n);
    end);

    ---------------------------------------------------------------------------
    -- Deleting
    ---------------------------------------------------------------------------

    local function Popup()
        return store.model.state.staticPopup;
    end

    test("the delete question carries the entry as the row drew it, and deletes that one after the pick has moved", function()
        Load();
        local first = DebindStorage.CreateAccountEntry();
        local second = DebindStorage.CreateAccountEntry();
        DebindStorage.SetEntryText(first, "Old |cffff0000name", nil);
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = first.id });
            Send({ type = "AskDeleteStoreEntry", id = first.id });
            local asked = Popup().storeEntry;
            check(Popup().kind == "deleteEntry" and asked.id == first.id, "the question: " .. tostring(Popup().kind));
            check(asked.name == "Old ||cffff0000name" and asked.received == first.received, "what the row drew: " .. tostring(asked.name));
            DebindStorage.SetEntryText(first, "Renamed", nil);
            Send({ type = "PickStorageRow", item = second.id });
            check(Popup().storeEntry.name == "Old ||cffff0000name", "the sentence changed under the reader");
            Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
            check(DebindStorage.GetEntry(first.id) == nil and DebindStorage.GetEntry(second.id) ~= nil, "the wrong entry was deleted");
            check(Popup().kind == nil, "the question stands");
            check(Storage.Picked(store.model) == second.id, "the pick moved");
        end);
    end);

    test("deleting the picked entry leaves no pick, and an answer for an entry already gone writes nothing", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local other = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "AskDeleteStoreEntry", id = entry.id });
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(Popup().kind == "deleteEntry", "the question was withdrawn by the entry going");
            Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
            check(Storage.Picked(store.model) == nil, "the pick reads a deleted entry");
            check(DebindStorage.GetEntry(other.id) ~= nil, "another entry went");
        end);
    end);

    test("the delete question goes when the reader leaves the tab, and when the window closes", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "AskDeleteStoreEntry", id = entry.id });
            check(Popup().kind == "deleteEntry", "not asked");
            Send({ type = "SelectPanel", panel = "overview" });
            check(Popup().kind == nil and Popup().storeEntry == nil, "the question stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "AskDeleteStoreEntry", id = entry.id });
            Send({ type = "ToggleWindow" });
            check(Popup().kind == nil and Popup().storeEntry == nil, "the question stands after the window closed");
            check(DebindStorage.GetEntry(entry.id) ~= nil, "a withdrawn question deleted");
        end);
    end);

    test("a snapshot whose read raises is still asked about, with no paragraph, and can be removed", function()
        Load();
        _G.DebindVars.layers.account.GENERAL[0][1].conditions = { ["$wait"] = true };
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.switches = { account = { GENERAL = { [0] = { ["$wait"] = { mode = Constants.SWITCH_MODES.MANUAL } } } } };
        Start();
        WithInputs(function()
            local reported = shim.world.reportedErrors;
            local before = #reported;
            local real = DebindStorage.BringPayloadForward;
            DebindStorage.BringPayloadForward = function(payload)
                if (payload == entry.payload) then
                    error("a step raised");
                end
                return real(payload);
            end;
            local ok, err = pcall(function()
                Send({ type = "AskDeleteStoreEntry", id = entry.id });
                check(Popup().kind == "deleteEntry" and Popup().storeEntry.switches == nil, "asked: " .. tostring(Popup().kind));
                Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
                check(DebindStorage.GetEntry(entry.id) == nil, "the entry stayed");
            end);
            DebindStorage.BringPayloadForward = real;
            -- The raise is still reported: a step that raises is ours to fix.
            local said = reported[before + 1];
            for i = #reported, before + 1, -1 do
                reported[i] = nil;
            end
            check(ok, err);
            check(said ~= nil and said:find("a step raised", 1, true), "reported: " .. tostring(said));
        end);
    end);

    test("the delete question names the Switches a snapshot holds that the reader's actions wait for", function()
        Load();
        DebindUI.Core.CreateSwitch("$have");
        _G.DebindVars.layers.account.GENERAL[0][1].conditions = { ["$wait"] = true, ["$have"] = true };
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.switches = { account = { GENERAL = { [0] = {
            ["$wait"] = { mode = Constants.SWITCH_MODES.MANUAL },
            ["$have"] = { mode = Constants.SWITCH_MODES.MANUAL },
            ["$unused"] = { mode = Constants.SWITCH_MODES.MANUAL },
        } } } };
        local other = DebindStorage.CreateAccountEntry();
        other.payload.switches = nil;
        Start();
        WithInputs(function()
            Send({ type = "AskDeleteStoreEntry", id = entry.id });
            local names = Popup().storeEntry.switches;
            check(names ~= nil and table.concat(names, ",") == "$wait", "named " .. tostring(names and table.concat(names, ",")));
            Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
            check(DebindStorage.GetEntry(entry.id) == nil, "the delete changed");
            Send({ type = "AskDeleteStoreEntry", id = other.id });
            check(Popup().kind == "deleteEntry" and Popup().storeEntry.switches == nil, "a snapshot with no Switches names some");
        end);
    end);

    test("asking to delete an entry the store lost asks nothing", function()
        Load();
        Start();
        Send({ type = "AskDeleteStoreEntry", id = 99 });
        check(Popup().kind == nil, "asked");
    end);

    ---------------------------------------------------------------------------
    -- Naming
    ---------------------------------------------------------------------------

    local function NameWindow()
        return store.model.state.entryText;
    end

    test("the name window opens on an entry, and shows its text as the store holds it", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        DebindStorage.SetEntryText(entry, "My |cffff0000one", "Words");
        Start();
        Send({ type = "OpenEntryText", id = entry.id });
        local view = Views.EntryText.View(store.model);
        check(view.shown and view.id == entry.id and view.name == "My |cffff0000one" and view.description == "Words", "the view: " .. tostring(view.name));
        Send({ type = "OpenEntryText", id = 99 });
        check(NameWindow().id == entry.id, "an entry the store lost replaced it");
    end);

    test("picking another row does not close the name window (need-fixing 49)", function()
        Load();
        local first = DebindStorage.CreateAccountEntry();
        local second = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = first.id });
            Send({ type = "OpenEntryText", id = first.id });
            Send({ type = "PickStorageRow", item = second.id });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(NameWindow().id == first.id, "the window went with the pick");
        end);
    end);

    test("the name window goes with its entry, with the tab and with the main window", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local other = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "OpenEntryText", id = entry.id });
            DebindStorage.DeleteEntry(other.id);
            store:Flush();
            check(NameWindow().id == entry.id, "another entry going closed it");
            DebindStorage.SetEntryText(entry, "Renamed", nil);
            store:Flush();
            check(NameWindow().id == entry.id, "a rename closed it");
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(NameWindow().id == nil, "its entry went and it stands");
            local again = DebindStorage.CreateAccountEntry();
            store:Flush();
            Send({ type = "OpenEntryText", id = again.id });
            Send({ type = "SelectPanel", panel = "overview" });
            check(NameWindow().id == nil, "it stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "OpenEntryText", id = again.id });
            Send({ type = "ToggleWindow" });
            check(NameWindow().id == nil, "it stands after the window closed");
        end);
    end);

    test("saving writes the name and the description, closes, and the row follows", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "OpenEntryText", id = entry.id });
            Send({ type = "SaveEntryText", id = entry.id, name = "  New name ", description = "A line" });
            check(NameWindow().id == nil, "the window stands");
            check(RowOf(entry.id).name == "New name" and RowOf(entry.id).description == "A line", "the row: " .. tostring(RowOf(entry.id).name));
            Send({ type = "OpenEntryText", id = entry.id });
            Send({ type = "SaveEntryText", id = entry.id, name = "New name", description = "A line" });
            check(NameWindow().id == nil, "a save that changes nothing leaves the window up");
        end);
    end);

    test("a save writes nothing for a window that is not up, and an entry gone in the same flush is refused by the door", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local other = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "SaveEntryText", id = entry.id, name = "Late", description = "" });
            check(RowOf(entry.id).name == nil, "a closed window wrote");
            Send({ type = "OpenEntryText", id = entry.id });
            -- The answer and the save come in one flush: the signal of the deletion is behind both.
            Send({ type = "AskDeleteStoreEntry", id = entry.id });
            store:Dispatch({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
            store:Dispatch({ type = "SaveEntryText", id = entry.id, name = "Late", description = "" });
            store:Flush();
            check(DebindStorage.GetEntry(entry.id) == nil and NameWindow().id == nil, "the setup: the entry or the window stands");
            check(DebindStorage.GetEntry(other.id).payload.name == nil, "another entry was written");
        end);
    end);

    test("ESC closes the name window before the main window", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        Send({ type = "OpenEntryText", id = entry.id });
        Send({ type = "Escape" });
        check(NameWindow().id == nil and store.model.state.window.open, "the first ESC");
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "the second ESC");
    end);

    ---------------------------------------------------------------------------
    -- The right click
    ---------------------------------------------------------------------------

    test("a right click picks the row and asks for its menu, and the request goes with the tab, the window and the row", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        local Storage = DebindUI.Storage;
        Start();
        WithInputs(function()
            Send({ type = "RequestStorageMenu", id = 99 });
            check(ViewOf().list.menuRequest == nil and Storage.Picked(store.model) == nil, "a row the store lost asked for a menu or was picked");
            Send({ type = "RequestStorageMenu", id = entry.id });
            local request = ViewOf().list.menuRequest;
            check(request ~= nil and request.key == entry.id and Storage.Picked(store.model) == entry.id, "the request, or the pick");
            local ticks = store.model.state.storage.tickRevision;
            Send({ type = "RequestStorageMenu", id = entry.id });
            check(ViewOf().list.menuRequest ~= request and Storage.Picked(store.model) == entry.id, "a right click on the picked row let it go");
            check(store.model.state.storage.tickRevision == ticks, "a right click on the picked row picked it again, ticks and folds");
            Send({ type = "RequestStorageMenu", id = Storage.LIVE });
            check(ViewOf().list.menuRequest.key == Storage.LIVE and Storage.Picked(store.model) == Storage.LIVE, "the live row");
            -- The live row is no entry of the store: a write to the store leaves its request standing.
            DebindStorage.DeleteEntry(DebindStorage.CreateAccountEntry().id);
            store:Flush();
            check(store.model.state.storage.menuRequest ~= nil, "a write to the store took the live row's request back");
            Send({ type = "SelectPanel", panel = "overview" });
            check(ViewOf().list.menuRequest == nil, "it stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "RequestStorageMenu", id = entry.id });
            Send({ type = "ToggleWindow" });
            check(store.model.state.storage.menuRequest == nil, "it stands after the window closed");
            Send({ type = "ToggleWindow" });
            Send({ type = "RequestStorageMenu", id = entry.id });
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(store.model.state.storage.menuRequest == nil, "its row went and it stands");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The right column
    ---------------------------------------------------------------------------

    local MATE = "Player-1-STORAGEMATE";
    local UI = DebindPrivate.UIDoor;

    --- An account with a General action, this class's account cell, this character's own cell, and a mage's
    --- cell of another character (which no layer of this session holds).
    local function LoadWide()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = {
                account = {
                    GENERAL = { [0] = N({ { type = Constants.SPELL, value = "Gen", key = "G" } }) },
                    [CLASS] = { [0] = N({ { type = Constants.SPELL, value = "Cls", key = "C" }, { type = Constants.SPELL, value = "Free" } }) },
                },
                [ME] = { [CLASS] = { [0] = N({
                    { type = Constants.SPELL, value = "Own1", key = "A" },
                    { type = Constants.SPELL, value = "Own2", key = "B" },
                    { type = Constants.SPELL, value = "Own3", key = "D" },
                }) } },
                [MATE] = { MAGE = { [1] = N({
                    { type = Constants.SPELL, value = "Mage1", key = "M" },
                    { type = Constants.SPELL, value = "Mage2", key = "N" },
                }) } },
            },
            characters = {
                [ME] = { name = "Tester", realm = "TestRealm", class = CLASS, switches = {} },
                [MATE] = { name = "Mate", realm = "TestRealm", class = "MAGE" },
            },
            switches = { account = { GENERAL = { [0] = {} } } },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    local function DetailOf()
        return ViewOf().detail;
    end

    --- The headers of the column in order, each as the frame is handed it, with its rows under it.
    local function Headers()
        local out, current = {}, nil;
        local detail = DetailOf();
        for _, elementData in ipairs(detail.list.built.elements) do
            local row = detail.list.Row(elementData);
            if (row.kind == "header") then
                current = row;
                current.rows = {};
                out[#out + 1] = current;
            else
                current.rows[#current.rows + 1] = row;
            end
        end
        return out;
    end

    local function HeaderFor(ownerKind, class, spec)
        for _, header in ipairs(Headers()) do
            local bucket = header.bucket;
            if (bucket.ownerKind == ownerKind and bucket.class == class and bucket.spec == spec) then
                return header;
            end
        end
        error("no header for " .. ownerKind .. "/" .. tostring(class) .. "/" .. tostring(spec), 2);
    end

    --- The row of a header whose action is `value`.
    local function RowFor(header, value)
        for _, row in ipairs(header.rows) do
            if (row.action and row.action.value == value) then
                return row;
            end
        end
        error("no row for " .. value, 2);
    end

    local function Ticks()
        return store.model.state.storage.ticks;
    end

    --- The ticks that count (StorageDetail.TickedKeys), where TickCount is the set as stored.
    local function TickedCount()
        return #DebindUI.StorageDetail.TickedKeys(store.model);
    end

    local function TickCount()
        local n = 0;
        for _ in Ticks():Enumerate() do
            n = n + 1;
        end
        return n;
    end

    local function CopyOf(layerID, value)
        for _, copy in ipairs(UI.CopiesOfLayer(layerID)) do
            if (copy.value == value) then
                return copy;
            end
        end
        error("no copy of " .. value, 2);
    end

    test("picking a row starts with everything ticked and every header open", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local detail = DetailOf();
            check(detail.emptyText == nil and detail.selectAll.shown and detail.selectAll.state == "all"
                and detail.selectAll.ticked == 8 and detail.selectAll.total == 8, "the box over the column: "
                .. detail.selectAll.ticked .. " of " .. detail.selectAll.total .. " " .. detail.selectAll.state);
            local headers = Headers();
            check(#headers == 4, "headers " .. #headers);
            for _, header in ipairs(headers) do
                check(header.state == "all" and header.collapsed == false and header.ticked == header.count and #header.rows == header.count,
                    "a header: " .. header.ticked .. "/" .. header.count .. " " .. header.state .. " rows " .. #header.rows);
            end
            check(TickCount() == 8, "ticks " .. TickCount());
        end);
    end);

    test("with nothing picked the column says so, and the box over it is gone", function()
        LoadWide();
        Start();
        local detail = DetailOf();
        check(detail.emptyText == DebindPrivate.L["STORAGE_NOTHING_PICKED"] and not detail.selectAll.shown, "nothing picked");
        check(#detail.list.built.elements == 0, "the column holds rows");
    end);

    test("the rows of a place follow the order of the core, and each carries the copy its tick is kept under", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local own = HeaderFor("self", CLASS, 0);
            local names = {};
            for i, row in ipairs(own.rows) do
                names[i] = row.action.value;
            end
            check(table.concat(names, ",") == "Own1,Own2,Own3", "rows " .. table.concat(names, ","));
            check(own.rows[1].tickKey == CopyOf(DebindPrivate.GetLayerID(0, true), "Own1"), "a loaded row is ticked under its copy");
            local mate = HeaderFor("other", "MAGE", 1);
            check(mate.rows[1].tickKey == mate.rows[1].id and type(mate.rows[1].tickKey) == "string", "an unloaded row is ticked under its id");
            check(mate.rows[1].tooltip.offWorld == true and mate.rows[1].tooltip.class == "MAGE" and mate.rows[1].tooltip.spec == 1,
                "the tooltip of an unloaded cell");
            check(own.rows[1].tooltip.offWorld == nil and own.rows[1].tooltip.offSpec == false, "the tooltip of a loaded cell is judged");
        end);
    end);

    test("the box on a row ticks that action alone, and a header's box turns all of it on unless all of it is on", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local row = RowFor(HeaderFor("self", CLASS, 0), "Own2");
            Send({ type = "ToggleStorageTick", row = row.id });
            local own = HeaderFor("self", CLASS, 0);
            check(own.ticked == 2 and own.state == "some" and not RowFor(own, "Own2").ticked and RowFor(own, "Own1").ticked, "one off");
            Send({ type = "ToggleStorageBucketTicks", bucket = own.id });
            own = HeaderFor("self", CLASS, 0);
            check(own.ticked == 3 and own.state == "all", "some counts as off, so the box turned it all on: " .. own.ticked);
            Send({ type = "ToggleStorageBucketTicks", bucket = own.id });
            own = HeaderFor("self", CLASS, 0);
            check(own.ticked == 0 and own.state == "none", "all on, so it turned it all off: " .. own.ticked);
            check(DetailOf().selectAll.ticked == 5 and DetailOf().selectAll.state == "some", "the box over the column: " .. DetailOf().selectAll.ticked);
            Send({ type = "ToggleStorageAllTicks" });
            check(DetailOf().selectAll.ticked == 8 and DetailOf().selectAll.state == "all", "some counts as off there too");
            Send({ type = "ToggleStorageAllTicks" });
            check(DetailOf().selectAll.ticked == 0 and DetailOf().selectAll.state == "none" and TickCount() == 0, "all on, so all off");
            local mate = HeaderFor("other", "MAGE", 1);
            Send({ type = "ToggleStorageTick", row = mate.rows[2].id });
            check(HeaderFor("other", "MAGE", 1).ticked == 1 and Ticks():Has(mate.rows[2].id), "an unloaded row is ticked under its id");
        end);
    end);

    test("a tick, a header and a row that the pick no longer has are let go, and a wrong kind of thing is a defect", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local before = TickCount();
            Send({ type = "ToggleStorageTick", row = "s:nobody|s:X|n:0#1" });
            Send({ type = "ToggleStorageBucketTicks", bucket = "owner|nobody" });
            Send({ type = "ToggleStorageFold", bucket = "owner|nobody" });
            check(TickCount() == before and not store.model.state.storage.collapsed:Has("owner|nobody"), "something was written");
            local ok, err = pcall(function() Send({ type = "ToggleStorageTick", row = 5 }); end);
            check(not ok and tostring(err):find("is no row", 1, true), "a row that is no id: " .. tostring(err));
        end);
    end);

    -- The members and the headers are built together, but the core can have moved past the revision between the
    -- one asking and the next answer, and then it answers nil for the members.
    test("the box on a header does nothing while the core has moved past the members it was built from", function()
        LoadWide();
        Start();
        Send({ type = "PickStorageRow", item = Storage.LIVE });
        local own = HeaderFor("self", CLASS, 0);
        local real = DebindUI.Core.GetStoreMembers;
        DebindUI.Core.GetStoreMembers = function() return nil; end;
        local ok, err = pcall(function()
            Send({ type = "ProfileChanged" });
            Send({ type = "ToggleStorageBucketTicks", bucket = own.id });
        end);
        DebindUI.Core.GetStoreMembers = real;
        check(ok, err);
    end);

    test("a folded header takes its rows away and keeps their ticks and its count", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local own = HeaderFor("self", CLASS, 0);
            -- The core sorts what is open and nothing else.
            local asked, real = {}, DebindUI.Core.GetStoreBucketRows;
            DebindUI.Core.GetStoreBucketRows = function(source, revision, bucketId)
                asked[bucketId] = true;
                return real(source, revision, bucketId);
            end;
            local ok, err = pcall(function()
                Send({ type = "ToggleStorageFold", bucket = own.id });
                DetailOf();
            end);
            DebindUI.Core.GetStoreBucketRows = real;
            check(ok, err);
            check(not asked[own.id], "the rows of a folded header were asked for");
            own = HeaderFor("self", CLASS, 0);
            check(own.collapsed and #own.rows == 0 and own.ticked == 3 and own.count == 3, "folded: rows " .. #own.rows .. ", ticked " .. own.ticked);
            check(DetailOf().selectAll.ticked == 8, "the box over the column counts a folded header");
            Send({ type = "ToggleStorageBucketTicks", bucket = own.id });
            check(HeaderFor("self", CLASS, 0).ticked == 0, "a folded header's box did not work");
            Send({ type = "ToggleStorageFold", bucket = own.id });
            own = HeaderFor("self", CLASS, 0);
            check(not own.collapsed and #own.rows == 3 and own.ticked == 0, "opened again: rows " .. #own.rows);
        end);
    end);

    test("the ticks and the folds outlive the tab and the window, and picking another row starts over", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local mate = HeaderFor("other", "MAGE", 1);
            Send({ type = "ToggleStorageTick", row = mate.rows[1].id });
            Send({ type = "ToggleStorageFold", bucket = HeaderFor("account", nil, 0).id });
            local ticked = TickCount();
            Send({ type = "SelectPanel", panel = "overview" });
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "ToggleWindow" });
            Send({ type = "ToggleWindow" });
            Send({ type = "SelectPanel", panel = "storage" });
            check(TickCount() == ticked and ticked == 7, "ticks " .. TickCount());
            check(HeaderFor("account", nil, 0).collapsed and not HeaderFor("self", CLASS, 0).collapsed, "the folds");
            check(not HeaderFor("other", "MAGE", 1).rows[1].ticked, "the unticked row is ticked again");
            Send({ type = "PickStorageRow", item = entry.id });
            check(DetailOf().selectAll.state == "all" and not HeaderFor("account", nil, 0).collapsed, "the next pick did not start over");
            Send({ type = "PickStorageRow", item = entry.id });
            check(TickCount() == 0 and DetailOf().emptyText == DebindPrivate.L["STORAGE_NOTHING_PICKED"], "letting go left ticks");
        end);
    end);

    test("a snapshot just made is picked with everything ticked, though the store's fact comes after the pick", function()
        LoadWide();
        Start();
        WithInputs(function()
            -- The snapshots are drawn already, so the pick finds a list that does not hold the new one yet.
            Items();
            Send({ type = "CreateStoreEntry", source = "account" });
            local detail = DetailOf();
            check(detail.selectAll.shown and detail.selectAll.state == "all" and detail.selectAll.total == 8
                and detail.selectAll.ticked == 8, "the new snapshot: " .. detail.selectAll.ticked .. " of " .. detail.selectAll.total);
            check(not store.model.state.storage.ticksOwed, "the ticks are still owed");
        end);
    end);

    test("a tick follows its action through an overview delete that shifts the indices", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local layerID = DebindPrivate.GetLayerID(0, true);
            local second = RowFor(HeaderFor("self", CLASS, 0), "Own2");
            Send({ type = "ToggleStorageTick", row = second.id });
            local third = CopyOf(layerID, "Own3");
            check(Ticks():Has(third) and not Ticks():Has(CopyOf(layerID, "Own2")), "the setup");
            UI.DeleteActions({ CopyOf(layerID, "Own1") });
            store:Flush();
            local own = HeaderFor("self", CLASS, 0);
            check(#own.rows == 2 and own.count == 2, "rows " .. #own.rows);
            check(RowFor(own, "Own3").ticked and not RowFor(own, "Own2").ticked, "the ticks moved onto other actions");
            check(own.ticked == 1 and TickedCount() == 6, "ticks " .. TickedCount());
            check(HeaderFor("other", "MAGE", 1).ticked == 2, "an unloaded cell lost a tick");
        end);
    end);

    -- **Filtered when read, never pruned** (as the pick is): the tick of an action that left every layer is
    -- left in the set and counts for nothing.
    test("what the profile takes away is no tick, the stored set is left as it was, and what it gives comes in unticked", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local layerID = DebindPrivate.GetLayerID(0, true);
            local gone = CopyOf(layerID, "Own1");
            check(Ticks():Has(gone), "the setup");
            local stored = TickCount();
            UI.DeleteActions({ gone });
            store:Flush();
            check(Ticks():Has(gone) and TickCount() == stored, "the stored set was pruned");
            check(TickedCount() == stored - 1, "the tick of an action that left every layer still counts: " .. TickedCount());
            check(DetailOf().selectAll.ticked == stored - 1 and DetailOf().selectAll.total == stored - 1, "the box over the column");
            local new = UI.CreateAction({ type = Constants.SPELL, value = "Fresh" }, layerID, "Z");
            store:Flush();
            local own = HeaderFor("self", CLASS, 0);
            check(own.count == 3 and own.ticked == 2 and not RowFor(own, "Fresh").ticked and not Ticks():Has(new),
                "a new action came in ticked: " .. own.ticked .. "/" .. own.count);
            check(DetailOf().selectAll.state == "some", "the box over the column");
        end);
    end);

    test("a header of a snapshot names its character as plain text, and its rows are field copies no write takes", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.characters[MATE].name = "|cffff0000Bad|r";
        entry.payload.characters[MATE].realm = string.rep("x", 100);
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local mate = HeaderFor("other", "MAGE", 1);
            check(mate.bucket.ownerName == "||cffff0000Bad||r", "the name: " .. tostring(mate.bucket.ownerName));
            check(#mate.bucket.ownerRealm <= 35 and mate.bucket.ownerRealm:sub(1, 32) == string.rep("x", 32), "the realm");
            local row = mate.rows[1];
            check(row.tooltip.offWorld == true and type(row.tickKey) == "string" and row.ticked == true, "a snapshot's row");
            local ok = pcall(UI.DeleteActions, { row.action });
            check(not ok, "a write took a snapshot's action");
            local own = HeaderFor("self", CLASS, 0);
            -- Never judged, as it is in no profile; what it describes follows the cell's class.
            check(own.rows[1].tooltip.offWorld == true and own.rows[1].tooltip.class == CLASS and own.rows[1].tooltip.spec == 0,
                "a snapshot of this character's own cell: " .. tostring(own.rows[1].tooltip.offWorld));
        end);
    end);

    test("a switch renamed in a cell nobody loaded sorts that cell again in the column", function()
        LoadWide();
        local db = DebindPrivate.db.global;
        db.switches.account.GENERAL[0]["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL };
        db.layers[MATE].MAGE[1][1] = { type = Constants.SPELL, value = "Toggle $state1m", key = "M", seq = 1 };
        db.layers[MATE].MAGE[1][2] = { type = Constants.SETSWITCH_TOGGLE, value = "$state1", key = "N", seq = 1 };
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local mate = HeaderFor("other", "MAGE", 1);
            check(mate.rows[1].action.type == Constants.SETSWITCH_TOGGLE, "the setup: " .. tostring(mate.rows[1].action.type));
            check(DebindPrivate.RenameSwitch("$state1", "$zzz"), "the rename was refused");
            store:Flush();
            mate = HeaderFor("other", "MAGE", 1);
            check(mate.rows[1].action.type == Constants.SPELL, "the order stayed");
        end);
    end);

    test("what the column says in place of rows: an entry that cannot be read, and one with nothing in it", function()
        LoadWide();
        local unreadable = DebindStorage.CreateAccountEntry();
        unreadable.payload.v = 99999;
        local empty = DebindStorage.CreateAccountEntry();
        empty.payload.layers = {};
        local L = DebindPrivate.L;
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = unreadable.id });
            check(DetailOf().emptyText == L["IMPORT_FAILED_TOO_NEW"] and not DetailOf().selectAll.shown, "unreadable: " .. tostring(DetailOf().emptyText));
            check(TickCount() == 0, "ticks for an entry that cannot be read");
            Send({ type = "PickStorageRow", item = empty.id });
            check(DetailOf().emptyText == L["EXPORT_EMPTY"], "empty: " .. tostring(DetailOf().emptyText));
        end);
    end);

    -- The reader has no share code here to copy again, which is what the paste box tells them.
    test("a damaged snapshot says so on both tabs, says nothing of a share code, and can be deleted", function()
        LoadWide();
        local L = DebindPrivate.L;
        for _, damage in ipairs({ "raises", "is refused" }) do
            local entry = DebindStorage.CreateAccountEntry();
            local before = #shim.world.reportedErrors;
            local door = damage == "raises" and "BringPayloadForward" or "PayloadIsImpossible";
            local real = DebindStorage[door];
            DebindStorage[door] = function(payload)
                if (payload == entry.payload) then
                    if (damage == "raises") then
                        error("a step raised");
                    end
                    return true;
                end
                return real(payload);
            end;
            Start();
            local ok, err = pcall(WithInputs, function()
                Send({ type = "PickStorageRow", item = entry.id });
                check(DetailOf().emptyText == L["STORAGE_ENTRY_UNREADABLE"], "the Actions tab says " .. tostring(DetailOf().emptyText));
                check(TickCount() == 0 and not DetailOf().add.enabled and not DetailOf().share.enabled, "something can be done with it");
                Send({ type = "PickStoragePreviewTab", tab = "switches" });
                local switches = Views.Storage.View(store.model).switches;
                check(switches.emptyText == L["STORAGE_ENTRY_UNREADABLE"], "the Switches tab says " .. tostring(switches.emptyText));
                Send({ type = "AskDeleteStoreEntry", id = entry.id });
                Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
                check(DebindStorage.GetEntry(entry.id) == nil, "the entry stayed");
            end);
            DebindStorage[door] = real;
            while (#shim.world.reportedErrors > before) do
                table.remove(shim.world.reportedErrors);
            end
            check(ok, "a read that " .. damage .. ": " .. tostring(err));
        end
    end);

    -- Drawn through the model: the General cell of a snapshot is an unloaded cell, and it is of no class, so its
    -- tooltip names the spells as played.
    test("the tooltip of a snapshot's General row reads it as played, not as the class GENERAL", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = { type = Constants.DISPEL, key = "Z", seq = 1 };
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local header = HeaderFor("account", nil, 0);
            local row;
            for _, candidate in ipairs(header.rows) do
                row = candidate.action.type == Constants.DISPEL and candidate or row;
            end
            check(row, "the dispel is no row of General");
            check(row.tooltip.offWorld == true and row.tooltip.class == nil, "the tooltip is asked about class " .. tostring(row.tooltip.class));
            local found = false;
            for _, line in ipairs(DebindUI.ActionTooltip.Lines(row.action, row.tooltip)) do
                found = found or (line.text ~= nil and line.text:find(DebindPrivate.L["LINE_TOOLTIP_SPEC_SPELL"], 1, true) ~= nil);
            end
            check(found, "the spells are not named as played");
        end);
    end);

    test("an entry that cannot be read when picked is ticked in full once it can be", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local version = entry.payload.v;
        entry.payload.v = 99999;
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            check(TickedCount() == 0 and DetailOf().emptyText == DebindPrivate.L["IMPORT_FAILED_TOO_NEW"], "the setup");
            entry.payload.v = version;
            DebindStorage.SetEntryText(entry, "Readable", nil);
            store:Flush();
            local detail = DetailOf();
            check(detail.emptyText == nil and detail.selectAll.state == "all" and detail.selectAll.ticked == 8
                and detail.selectAll.total == 8, "ticks " .. detail.selectAll.ticked .. " of " .. detail.selectAll.total);
        end);
    end);

    -- A row is drawn when its frame is initialized, which can be after the model has built the next list.
    test("a row of the list that was handed over is drawn from that list after the model has built the next", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local detail = DetailOf();
            local own = HeaderFor("self", CLASS, 0);
            -- A row that is in the list handed over.
            local last = own.rows[#own.rows];
            local elementData = detail.list.built.itemData[last.id];
            local header = detail.list.built.headerData[own.id];
            -- All three: the header goes with them.
            local layerID = DebindPrivate.GetLayerID(0, true);
            UI.DeleteActions({ CopyOf(layerID, "Own1"), CopyOf(layerID, "Own2"), CopyOf(layerID, "Own3") });
            store:Flush();
            check(DetailOf().list.built.itemData[last.id] == nil and DetailOf().list.built.headerData[own.id] == nil,
                "the setup: the next list still holds the row or its header");
            local row = detail.list.Row(elementData);
            check(row.kind == "row" and row.action == nil, "the row of the old list: " .. tostring(row.action));
            check(detail.list.Row(header).kind == "header", "the header of the old list");
        end);
    end);

    test("a row the core can no longer answer for is drawn empty for the frame it takes the fact to rebuild", function()
        LoadWide();
        Start();
        Send({ type = "PickStorageRow", item = Storage.LIVE });
        local own = HeaderFor("self", CLASS, 0);
        local detail = DetailOf();
        UI.DeleteActions({ CopyOf(DebindPrivate.GetLayerID(0, true), "Own1") });
        local row = detail.list.Row(detail.list.built.itemData[own.rows[1].id]);
        check(row.kind == "row" and row.action == nil and row.id == own.rows[1].id, "a stale row names an action");
    end);

    ---------------------------------------------------------------------------
    -- Adding the ticked actions to this character's bindings
    ---------------------------------------------------------------------------

    local L = DebindPrivate.L;

    --- `fn` with what the add says in chat collected: answers the lines `{ text, r, g, b }` in order.
    local function Said(fn)
        local lines = {};
        local real = DebindPrivate.DisplayMessage;
        DebindPrivate.DisplayMessage = function(text, r, g, b)
            lines[#lines + 1] = { text = text, r = r, g = g, b = b };
        end;
        local ok, err = pcall(fn);
        DebindPrivate.DisplayMessage = real;
        if (not ok) then
            error(err, 0);
        end
        return lines;
    end

    local function AddOf()
        return Views.StorageAdd.View(store.model);
    end

    --- The values of the actions an add has placed, in the profile, badged.
    local function ArrivedValues()
        local values = {};
        for _, action in ipairs(DebindPrivate.CollectArrivedActions()) do
            values[#values + 1] = tostring(action.value);
        end
        table.sort(values);
        return table.concat(values, ",");
    end

    local function Count(n)
        return string.format(L["COUNT_ACTIONS"], n);
    end

    test("[Add to my bindings] is grey and says why while nothing is ticked, and opens nothing", function()
        LoadWide();
        Start();
        WithInputs(function()
            check(DetailOf().add.enabled == false and DetailOf().add.reason == L["STORAGE_NOTHING_SELECTED"], "nothing picked");
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(DetailOf().add.enabled == true and DetailOf().add.reason == nil, "everything ticked");
            Send({ type = "ToggleStorageAllTicks" });
            check(DetailOf().add.enabled == false and DetailOf().add.reason == L["STORAGE_NOTHING_SELECTED"], "nothing ticked");
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown == false, "the window opened over no tick");
        end);
    end);

    test("an add from the live row places what is ticked and says what came in and what had nowhere to go", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            local view = AddOf();
            check(view.shown and not view.clique and view.general.shown and view.general.on and view.class.shown and view.class.on
                and #view.characters == 1 and view.characters[1].name == "Tester" and view.character == 1, "the window");
            check(view.canAdd and view.reason == nil, "the window cannot add");
            local lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(AddOf().shown == false, "the window stays");
            check(#lines == 2, "lines " .. #lines);
            check(lines[1].text == string.format(L["IMPORT_COMMITTED"], Count(6)), "the first line: " .. lines[1].text);
            check(lines[2].text == string.format(L["IMPORT_COMMITTED_SKIPPED"], Count(2)) and lines[2].g == 0.5,
                "the second line: " .. lines[2].text);
            check(ArrivedValues() == "Cls,Free,Gen,Own1,Own2,Own3", "arrived: " .. ArrivedValues());
        end);
    end);

    test("an action left unticked is neither placed nor counted", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "ToggleStorageBucketTicks", bucket = HeaderFor("other", "MAGE", 1).id });
            Send({ type = "ToggleStorageTick", row = HeaderFor("account", nil, 0).rows[1].id });
            Send({ type = "OpenStorageAdd" });
            local lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(#lines == 1 and lines[1].text == string.format(L["IMPORT_COMMITTED"], Count(5)), "lines " .. #lines);
            check(ArrivedValues() == "Cls,Free,Own1,Own2,Own3", "arrived: " .. ArrivedValues());
        end);
    end);

    -- 51: every tick is where an add puts nothing, so there is nothing to choose and a press would only say so.
    test("with nothing to choose the window says so and [Add as pending] is off", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "ToggleStorageAllTicks" });
            Send({ type = "ToggleStorageBucketTicks", bucket = HeaderFor("other", "MAGE", 1).id });
            Send({ type = "OpenStorageAdd" });
            local view = AddOf();
            check(view.shown and view.noPlace and view.canAdd == false and view.reason == L["STORAGE_ADD_NO_PLACE"],
                "the window: " .. tostring(view.reason));
            local lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(#lines == 0 and AddOf().shown and ArrivedValues() == "", "a press with nothing to choose did something");
        end);
    end);

    test("turning every box and the character off turns [Add as pending] off", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            Send({ type = "SetStorageAddPart", part = "general", on = false });
            Send({ type = "SetStorageAddPart", part = "class", on = false });
            check(AddOf().canAdd, "the character alone does not add");
            Send({ type = "SetStorageAddCharacter", index = nil });
            check(not AddOf().canAdd and AddOf().reason == L["STORAGE_NOTHING_SELECTED"], "adding nothing");
            local lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(#lines == 0 and ArrivedValues() == "", "a press added");
            Send({ type = "SetStorageAddPart", part = "class", on = true });
            lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(ArrivedValues() == "Cls,Free", "arrived: " .. ArrivedValues());
        end);
    end);

    test("a switch the sender named is made plain before the line is said, and a reason reads as the column reads it", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            local real = DebindUI.Core.AddFromStore;
            local lines = Said(function()
                DebindUI.Core.AddFromStore = function()
                    return { placed = 1, skipped = 0, missingSwitches = {},
                        absentSwitches = { "$|cffff0000red|r", "$|Hitem:1|hlink|h" }, definedSwitches = {} };
                end;
                Send({ type = "AddStoreSelection" });
            end);
            DebindUI.Core.AddFromStore = real;
            check(#lines == 2, "lines " .. #lines);
            check(lines[2].text == string.format(L["IMPORT_COMMITTED_UNDEFINED_SWITCHES"],
                "$||cffff0000red||r" .. LIST_DELIMITER .. "$||Hitem:1||hlink||h"), "the names: " .. lines[2].text);

            Send({ type = "OpenStorageAdd" });
            lines = Said(function()
                DebindUI.Core.AddFromStore = function() return { reason = "NOTHING_TO_PLACE" }; end;
                Send({ type = "AddStoreSelection" });
                DebindUI.Core.AddFromStore = function() return { reason = "PAYLOAD_TOO_NEW" }; end;
                Send({ type = "OpenStorageAdd" });
                Send({ type = "AddStoreSelection" });
            end);
            DebindUI.Core.AddFromStore = real;
            check(#lines == 2 and lines[1].text == L["IMPORT_NOTHING_PLACED"] and lines[1].g == 0
                and lines[2].text == L["IMPORT_FAILED_TOO_NEW"], "the reasons");
        end);
    end);

    test("after an add, the Switches the reader already has are said after the missing ones, and not from the live row", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            local function AddFrom(source, missing, defined, absent)
                if (Storage.Picked(store.model) ~= source) then
                    Send({ type = "PickStorageRow", item = source });
                end
                Send({ type = "OpenStorageAdd" });
                local real = DebindUI.Core.AddFromStore;
                DebindUI.Core.AddFromStore = function()
                    return { placed = 1, skipped = 0, missingSwitches = missing, absentSwitches = absent or {},
                        definedSwitches = defined };
                end;
                local ok, lines = pcall(Said, function()
                    Send({ type = "AddStoreSelection" });
                end);
                DebindUI.Core.AddFromStore = real;
                if (not ok) then
                    error(lines, 0);
                end
                return lines;
            end

            local lines = AddFrom(entry.id, { "$gone" }, { "$mine", "$|cffred" });
            check(#lines == 3, "lines " .. #lines);
            check(lines[2].text == string.format(L["IMPORT_COMMITTED_MISSING_SWITCHES"], "$gone", L["STORAGE_TAB_SWITCHES"]),
                "the second line: " .. lines[2].text);
            check(lines[3].text == string.format(L["IMPORT_COMMITTED_OWN_SWITCHES"], "$mine" .. LIST_DELIMITER .. "$||cffred"),
                "the third line: " .. lines[3].text);

            lines = AddFrom(entry.id, {}, { "$mine" });
            check(#lines == 2 and lines[2].text == string.format(L["IMPORT_COMMITTED_OWN_SWITCHES"], "$mine"),
                "with none missing, lines " .. #lines);

            -- The names the snapshot does not hold go on a line of their own, after the ones it does.
            lines = AddFrom(entry.id, { "$there" }, { "$mine" }, { "$gone" });
            check(#lines == 4 and lines[2].text == string.format(L["IMPORT_COMMITTED_MISSING_SWITCHES"], "$there", L["STORAGE_TAB_SWITCHES"]),
                "with one of each, lines " .. #lines);
            check(lines[3].g == 0.5 and lines[3].text
                == "Not in this snapshot either: $gone. Actions that use it do nothing until you make a Switch by that name.",
                "the name it lacks: " .. lines[3].text);
            lines = AddFrom(entry.id, {}, {}, { "$gone", "$|cffred" });
            check(#lines == 2 and lines[2].text == "Not in this snapshot either: $gone" .. LIST_DELIMITER .. "$||cffred. "
                .. "Actions that use them do nothing until you make Switches by those names.", "the names it lacks: " .. lines[2].text);

            lines = AddFrom(Storage.LIVE, {}, { "$mine" });
            check(#lines == 1, "the live row said its own names back: " .. #lines);
            lines = AddFrom(Storage.LIVE, {}, {}, { "$gone" });
            check(#lines == 2 and lines[2].text == "Actions that use $gone do nothing until you make a Switch by that name.",
                "the live row spoke of a snapshot: " .. lines[2].text);

            -- The cut is the core's limit for a name, whatever a character's name is cut at.
            local limit = Constants.MAX_SWITCH_NAME_LETTERS;
            Constants.MAX_SWITCH_NAME_LETTERS = 40;
            local long = "$" .. string.rep("a", 40);
            local ok, said = pcall(AddFrom, entry.id, { long }, { long });
            Constants.MAX_SWITCH_NAME_LETTERS = limit;
            check(ok, said);
            check(said[2].text == string.format(L["IMPORT_COMMITTED_MISSING_SWITCHES"], long, L["STORAGE_TAB_SWITCHES"]),
                "the missing name was cut: " .. said[2].text);
            check(said[3].text == string.format(L["IMPORT_COMMITTED_OWN_SWITCHES"], long), "the own name was cut: " .. said[3].text);
        end);
    end);

    test("the window goes with a tick, a pick, the panel and the main window, and stays for a fold", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            local function Open(item)
                -- A press on the picked row lets it go.
                if (Storage.Picked(store.model) ~= item) then
                    Send({ type = "PickStorageRow", item = item });
                end
                Send({ type = "OpenStorageAdd" });
                check(AddOf().shown, "the window did not open");
            end
            Open(Storage.LIVE);
            Send({ type = "ToggleStorageFold", bucket = HeaderFor("self", CLASS, 0).id });
            check(AddOf().shown, "a fold closed the window");
            Send({ type = "ToggleStorageTick", row = HeaderFor("account", nil, 0).rows[1].id });
            check(not AddOf().shown, "a tick left the window up");

            Open(Storage.LIVE);
            Send({ type = "PickStorageRow", item = entry.id });
            check(not AddOf().shown, "another pick left the window up");

            -- Letting the pick go leaves no ticks to compare, so it is the pick that has to close the window.
            Open(Storage.LIVE);
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(Storage.Picked(store.model) == nil and not AddOf().shown, "letting the pick go left the window up");

            Open(Storage.LIVE);
            Send({ type = "SelectPanel", panel = "overview" });
            check(not AddOf().shown, "leaving the panel left the window up");

            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown, "the window did not open");
            Send({ type = "ToggleWindow" });
            check(not AddOf().shown, "the main window closed over the window");
        end);
    end);

    test("the window goes when the profile takes a ticked action away, and stays for one it gives", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            local layerID = DebindPrivate.GetLayerID(0, true);
            UI.CreateAction({ type = Constants.SPELL, value = "Fresh" }, layerID, "Z");
            store:Flush();
            check(AddOf().shown, "an action that came in unticked closed the window");
            UI.DeleteActions({ CopyOf(layerID, "Fresh") });
            store:Flush();
            check(AddOf().shown, "an action that was never ticked closed the window");
            UI.DeleteActions({ CopyOf(layerID, "Own1") });
            store:Flush();
            check(not AddOf().shown, "a ticked action went and the window stayed");
        end);
    end);

    test("the window goes when the store takes a ticked action out of the snapshot, and stays for a write that does not", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local other = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenStorageAdd" });
            DebindStorage.SetEntryText(other, "Renamed", nil);
            store:Flush();
            check(AddOf().shown, "a write to another snapshot closed the window");
            local payload = DebindStorage.GetEntryPayload(entry);
            DebindStorage.RemoveEntryActions(entry, { [payload.layers.account.GENERAL[0][1]] = true });
            store:Flush();
            check(not AddOf().shown, "a ticked action was taken out and the window stayed");
        end);
    end);

    test("a press the core has moved past writes nothing and leaves the window to the fact that moved it", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            local layerID = DebindPrivate.GetLayerID(0, true);
            -- The press is queued ahead of the fact the delete will queue.
            store:Dispatch({ type = "AddStoreSelection" });
            local lines = Said(function()
                UI.DeleteActions({ CopyOf(layerID, "Own1") });
                check(AddOf().shown, "the setup: the window went before the fact");
                store:Flush();
            end);
            check(#lines == 0 and ArrivedValues() == "", "a press at a revision the core had moved past wrote: " .. ArrivedValues());
            check(not AddOf().shown, "the fact that took the tick away did not close the window");
        end);
    end);

    -- Only the fact that moved the revision knows whether the ticks changed, so a press that outran it leaves the
    -- window where it is.
    test("a press the core has moved past, with the ticks unchanged, writes nothing and leaves the window up", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            store:Dispatch({ type = "AddStoreSelection" });
            local lines = Said(function()
                -- An action that comes in unticked moves the profile and none of the ticks.
                UI.CreateAction({ type = Constants.SPELL, value = "Fresh" }, DebindPrivate.GetLayerID(0, true), "Z");
                store:Flush();
            end);
            check(#lines == 0 and ArrivedValues() == "", "a press at a revision the core had moved past wrote");
            check(AddOf().shown, "the window went with nothing changed in the ticks");
            lines = Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            check(#lines > 0 and ArrivedValues() ~= "", "the press, asked again at the revision the model has now, wrote nothing");
        end);
    end);

    -- What the window asks depends on where the ticked actions sit, and a move in the Overview changes that with
    -- every tick (the copy) unchanged.
    test("the window goes when a ticked action is moved to a layer the question is different for", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "ToggleStorageAllTicks" });
            Send({ type = "ToggleStorageTick", row = HeaderFor("self", CLASS, 0).rows[1].id });
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown and not AddOf().class.shown and #AddOf().characters == 1, "the setup: the question");
            -- The only tick is in this character's own cell. Move it to the account's class layer.
            UI.MoveActions({ CopyOf(DebindPrivate.GetLayerID(0, true), "Own1") }, DebindPrivate.GetLayerID(0, false));
            store:Flush();
            check(not AddOf().shown, "the window stands over a question that has changed");
        end);
    end);

    test("a move that takes a character out of the window's list closes it, so that no index names another", function()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = {
                account = { GENERAL = { [0] = N({ { type = Constants.SPELL, value = "Gen", key = "G" } }) } },
                [ME] = { [CLASS] = { [0] = N({ { type = Constants.SPELL, value = "Mine", key = "A" } }) } },
                [MATE] = { [CLASS] = { [1] = N({ { type = Constants.SPELL, value = "Theirs", key = "B" } }) } },
            },
            characters = {
                [ME] = { name = "Tester", realm = "TestRealm", class = CLASS, switches = {} },
                [MATE] = { name = "Mate", realm = "TestRealm", class = CLASS },
            },
            switches = { account = { GENERAL = { [0] = {} } } },
            migrated = {},
        };
        DebindPrivate.InitDB();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "OpenStorageAdd" });
            -- Sorted by key, the mate stands first, and is the one picked.
            check(#AddOf().characters == 2 and AddOf().characters[1].key == MATE, "the setup: the list");
            Send({ type = "SetStorageAddCharacter", index = 1 });
            -- Mine moves to the class layer, which is not a character's: the list is the mate alone.
            UI.MoveActions({ CopyOf(DebindPrivate.GetLayerID(0, true), "Mine") }, DebindPrivate.GetLayerID(0, false));
            store:Flush();
            check(not AddOf().shown, "the window stands with an index that names another character");
        end);
    end);

    -- One comparison covers both kinds of source: whether a Clique snapshot asks about specializations is part of
    -- the question too.
    test("a Clique snapshot whose ticked action loses its restriction closes the window, which asked about it", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.fromAddon = "clique";
        entry.payload.characters, entry.payload.switches = nil, nil;
        local restricted = { type = Constants.SPELL, value = "Restricted", key = "Q", seq = 1, untranslated = { spec1 = true } };
        entry.payload.layers = { account = { GENERAL = { [0] = { restricted } } } };
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown and AddOf().asksSpecs, "the setup: the question");
            restricted.untranslated = nil;
            DebindStorage.SetEntryText(entry, "Renamed", nil);
            store:Flush();
            check(not AddOf().shown, "the window stands asking about a restriction that is gone");
        end);
    end);

    test("the name window and the add window close each other, and ESC closes the one that stands before the main window", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenStorageAdd" });
            Send({ type = "OpenEntryText", id = entry.id });
            check(store.model.state.entryText.id == entry.id and not AddOf().shown, "the name window did not take over");
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown and store.model.state.entryText.id == nil, "the add window did not take over");
            Send({ type = "Escape" });
            check(not AddOf().shown and store.model.state.window.open, "ESC took the main window with the add window");
            Send({ type = "Escape" });
            check(not store.model.state.window.open, "ESC did not close the main window with no window up");
        end);
    end);

    -- A Clique snapshot has no layers to show: it is asked which layer, and about specializations only for a
    -- ticked action that still carries a restriction.
    test("a Clique snapshot is asked a layer and the specializations only when asked, and its answers reach the add", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        entry.payload.fromAddon = "clique";
        entry.payload.characters, entry.payload.switches = nil, nil;
        entry.payload.layers = { account = { GENERAL = { [0] = {
            { type = Constants.SPELL, value = "Restricted", key = "Q", seq = 1, untranslated = { spec1 = true } },
            { type = Constants.SPELL, value = "Free", key = "R", seq = 2 },
        } } } };
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenStorageAdd" });
            local view = AddOf();
            check(view.clique and view.layer == "class" and view.asksSpecs and view.canAdd, "the window");
            -- The first of the store's list is the answer a reader is meant to want.
            check(view.specs == Constants.STORE_CLIQUE_SPECS[1], "the window opens on " .. tostring(view.specs));
            Send({ type = "SetStorageAddLayer", layer = "general" });
            check(AddOf().specs == "drop", "General can only drop");
            Send({ type = "SetStorageAddLayer", layer = "character" });
            Send({ type = "SetStorageAddSpecs", specs = "drop" });
            Said(function()
                Send({ type = "AddStoreSelection" });
            end);
            local mine = DebindPrivate.GetProfileLayer(DebindPrivate.GetLayerID(0, true));
            local values = {};
            for _, action in mine:Enumerate() do
                if (action.arrivalID) then
                    values[#values + 1] = action.value;
                end
            end
            table.sort(values);
            check(table.concat(values, ",") == "Free,Restricted", "the character layer holds " .. table.concat(values, ","));
        end);
    end);

    ---------------------------------------------------------------------------
    -- The share code and the copy window
    ---------------------------------------------------------------------------

    local function CopyView()
        return Views.StorageCopy.View(store.model);
    end

    --- `fields` with the source and the revision the column stands at now, for a command no right click can be made
    --- for: one naming a row already gone.
    local function Menu(fields)
        local buckets = store.model.storageBuckets(store.model);
        fields.source, fields.revision = buckets.source, buckets.revision;
        return fields;
    end

    --- The row menu of `rowId` as a right click opens it: the request the model keeps, handed to the column's Menu.
    local function RowMenuOf(rowId)
        Send({ type = "RequestStorageRowMenu", row = rowId });
        local request = store.model.state.storage.rowMenuRequest;
        assert(request ~= nil and request.key == rowId, "no menu was asked for on " .. tostring(rowId));
        return ViewOf().detail.list.Menu(request);
    end

    --- The command the row menu's `item` sends, as the model built it. `rowId` nil is any row the column stands,
    --- for "Delete N selected", which is on every row's menu alike.
    local function MenuCommand(rowId, item)
        return RowMenuOf(rowId or next(store.model.storageDetail(store.model).rowOf))[item].command;
    end

    --- Runs `fn` with the share code made as "CODE" and the payload handed to the encoder kept, which it answers.
    --- The client's encoding is export_spec's; `reason` makes the encoder refuse with it instead.
    local function Encoding(fn, reason)
        local real, handed = DebindStorage.EncodeExportPayload, nil;
        DebindStorage.EncodeExportPayload = function(payload)
            handed = payload;
            if (reason) then
                return nil, reason;
            end
            return "CODE";
        end;
        local ok, err = pcall(fn);
        DebindStorage.EncodeExportPayload = real;
        if (not ok) then
            error(err, 0);
        end
        return handed;
    end

    --- A snapshot of the account with a Custom Macro in its General cell.
    local function EntryWithMacro()
        local entry = DebindStorage.CreateAccountEntry();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = { type = Constants.MACROTEXT, value = "/say hi", key = "Q", seq = 2 };
        return entry;
    end

    test("[Create share code] is grey and says why, another addon's snapshot before nothing ticked", function()
        LoadWide();
        local foreign = DebindStorage.CreateAccountEntry();
        foreign.payload.fromAddon = "clique";
        local refused = string.format(L["STORAGE_COPY_FOREIGN"], L["STORAGE_ADD"]);
        Start();
        WithInputs(function()
            check(DetailOf().share.enabled == false and DetailOf().share.reason == L["STORAGE_NOTHING_SELECTED"], "nothing picked");
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(DetailOf().share.enabled == true and DetailOf().share.reason == nil, "everything ticked");
            Send({ type = "ToggleStorageAllTicks" });
            check(DetailOf().share.enabled == false and DetailOf().share.reason == L["STORAGE_NOTHING_SELECTED"], "nothing ticked");
            local handed = Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            check(handed == nil and not CopyView().shown, "a share code was made of nothing ticked");
            Send({ type = "PickStorageRow", item = foreign.id });
            check(TickedCount() > 0 and DetailOf().add.enabled, "the setup: the snapshot is ticked and can be added");
            check(DetailOf().share.enabled == false and DetailOf().share.reason == refused, "ticked: " .. tostring(DetailOf().share.reason));
            Send({ type = "ToggleStorageAllTicks" });
            check(DetailOf().share.reason == refused, "nothing ticked: " .. tostring(DetailOf().share.reason));
        end);
    end);

    test("a share code is made of what is ticked and put up to copy; one that cannot be made is said in chat", function()
        LoadWide();
        local foreign = DebindStorage.CreateAccountEntry();
        foreign.payload.fromAddon = "clique";
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(RowFor(HeaderFor("account", nil, 0), "Gen"), "the setup: General holds Gen");
            Send({ type = "ToggleStorageTick", row = RowFor(HeaderFor("account", nil, 0), "Gen").id });
            local handed = Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            local count, gen = 0, false;
            DebindStorage.ForEachPayloadLayer(handed, function(actions)
                count = count + #actions;
                for _, action in ipairs(actions) do
                    gen = gen or action.value == "Gen";
                end
            end);
            check(count == TickedCount() and not gen, "the code carries " .. count .. " of " .. TickedCount() .. ", Gen " .. tostring(gen));
            local view = CopyView();
            check(view.shown and view.text == "CODE" and view.title == L["EXPORT_COPY_TITLE"] and view.note == nil, "the window");

            Send({ type = "CloseStorageCopy" });
            local lines = Said(function()
                Encoding(function()
                    Send({ type = "CreateStoreShareCode" });
                end, "LIBS_MISSING");
            end);
            check(#lines == 1 and lines[1].text == L["EXPORT_FAILED_LIBS_MISSING"] and not CopyView().shown, "no libraries");

            Send({ type = "PickStorageRow", item = foreign.id });
            lines = Said(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            check(#lines == 1 and lines[1].text == string.format(L["STORAGE_COPY_FOREIGN"], L["STORAGE_ADD"]) and not CopyView().shown,
                "another addon's snapshot");
        end);
    end);

    test("a share code goes with a tick, a pick and a revision that moves, and stays for a fold and the tab", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local twin = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            local function Open(item)
                if (Storage.Picked(store.model) ~= item) then
                    Send({ type = "PickStorageRow", item = item });
                end
                Encoding(function()
                    Send({ type = "CreateStoreShareCode" });
                end);
                check(CopyView().shown, "the window did not open");
            end
            Open(Storage.LIVE);
            Send({ type = "ToggleStorageFold", bucket = HeaderFor("self", CLASS, 0).id });
            check(CopyView().shown, "a fold closed the window");
            Send({ type = "SelectPanel", panel = "overview" });
            Send({ type = "SelectPanel", panel = "storage" });
            check(CopyView().shown, "leaving the tab closed the window");
            Send({ type = "ToggleStorageTick", row = HeaderFor("account", nil, 0).rows[1].id });
            check(not CopyView().shown, "a tick left the window up");

            Open(Storage.LIVE);
            Send({ type = "PickStorageRow", item = entry.id });
            check(not CopyView().shown, "another pick left the window up");

            -- Two snapshots of one account tick under the same row ids, so only the pick tells them apart.
            Open(entry.id);
            Send({ type = "PickStorageRow", item = twin.id });
            check(not CopyView().shown, "a pick of a snapshot with the same ticks left the window up");

            Open(Storage.LIVE);
            UI.DeleteActions({ CopyOf(DebindPrivate.GetLayerID(0, true), "Own1") });
            store:Flush();
            check(not CopyView().shown, "a ticked action went from the profile and the window stayed");

            -- The tick is the action's copy, which a move leaves as it is: the ticks match and the code does not.
            -- The live row's revision is the profile's: a write to the store asks again and leaves the code up.
            Open(Storage.LIVE);
            DebindStorage.SetEntryText(twin, "Renamed", nil);
            store:Flush();
            check(CopyView().shown, "a write to the store closed a code of the live row");

            local ticked = TickedCount();
            UI.MoveActions({ CopyOf(DebindPrivate.GetLayerID(0, true), "Own2") }, DebindPrivate.GetLayerID(0, false));
            store:Flush();
            check(TickedCount() == ticked, "the setup: the move changed the ticks");
            check(not CopyView().shown, "a ticked action moved in the Overview and the code made before it stayed");

            -- A snapshot's revision is the store's, so a write to another snapshot closes the code as well.
            Open(entry.id);
            DebindStorage.SetEntryText(twin, "Renamed again", nil);
            store:Flush();
            check(not CopyView().shown, "a write to the store left a code of an older revision up");

            Open(Storage.LIVE);
            Send({ type = "ToggleWindow" });
            check(not CopyView().shown, "the main window closed over the window");
        end);
    end);

    -- The two picks after which nothing is ticked: one on a snapshot that cannot be read, and letting the pick go. The
    -- code goes because the pick is no longer the source it was made of (StorageDetail.IsCurrent, asked by CloseStale on
    -- every pick). v1 took it down only on a pick that ticked rows, so these two left it up.
    test("a share code goes when the pick lands on a snapshot that cannot be read, and when the pick is let go", function()
        LoadWide();
        local unreadable = DebindStorage.CreateAccountEntry();
        unreadable.payload.v = 99999;
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            Send({ type = "PickStorageRow", item = unreadable.id });
            check(DetailOf().emptyText == L["IMPORT_FAILED_TOO_NEW"], "the setup: the snapshot cannot be read");
            check(not CopyView().shown, "a snapshot that cannot be read left the share code up");

            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(Storage.Picked(store.model) == nil and not CopyView().shown, "letting the pick go left the share code up");
        end);
    end);

    test("a macro's text is shown as one, and stays for a tick and a pick; it goes with the main window", function()
        LoadWide();
        local entry = EntryWithMacro();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local general = HeaderFor("account", nil, 0);
            Send(MenuCommand(RowFor(general, "Gen").id, "viewMacro"));
            check(not CopyView().shown, "a spell's row showed a macro's text");
            -- Over a share code, which it replaces whole.
            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            Send(MenuCommand(RowFor(general, "/say hi").id, "viewMacro"));
            local view = CopyView();
            check(view.shown and view.text == "/say hi" and view.title == L["STORAGE_MACRO_TEXT_TITLE"]
                and view.note == L["STORAGE_MACRO_TEXT_NOT_SAVED"], "the window");
            Send({ type = "ToggleStorageAllTicks" });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(CopyView().shown and CopyView().opened == view.opened, "a tick or a pick closed a macro's text");
            Send({ type = "ToggleWindow" });
            check(not CopyView().shown, "the main window closed over the window");
        end);
    end);

    local function SwitchesView()
        return Views.StorageCopySwitches.View(store.model);
    end

    --- The labels of the question's boxes, a ticked one marked.
    local function Boxes()
        local out = {};
        for i, row in ipairs(SwitchesView().rows or {}) do
            out[i] = row.label .. (row.on and "*" or "");
        end
        return table.concat(out, ",");
    end

    --- LoadWide with three Switches: General's action is conditioned on "$used", and no action uses the other two.
    local function LoadSpare()
        LoadWide();
        for _, name in ipairs({ "$kept", "$other", "$used" }) do
            DebindUI.Core.CreateSwitch(name);
        end
        _G.DebindVars.layers.account.GENERAL[0][1].conditions = { ["$used"] = true };
    end

    local function CarriedSwitches(payload)
        local names = {};
        DebindStorage.ForEachPayloadSwitchRow(payload, function(_, name)
            names[#names + 1] = name;
        end);
        table.sort(names);
        return table.concat(names, ",");
    end

    test("[Create share code] asks which Switches to send along where the code would leave some out", function()
        LoadSpare();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local handed = Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            check(handed == nil and not CopyView().shown, "a code was made before the question");
            check(SwitchesView().shown and Boxes() == "$kept,$other", "the boxes: " .. Boxes());
            Send({ type = "SetStorageCopySwitch", index = 1, on = true });
            check(Boxes() == "$kept*,$other", "after a tick: " .. Boxes());
            Send({ type = "SetStorageCopySwitch", index = 1, on = false });
            check(Boxes() == "$kept,$other", "after the tick went: " .. Boxes());
            Send({ type = "SetStorageCopySwitch", index = 2, on = true });
            handed = Encoding(function()
                Send({ type = "CreateStoreShareCodeWithSwitches" });
            end);
            check(CarriedSwitches(handed) == "$other,$used", "carried " .. CarriedSwitches(handed));
            local view = CopyView();
            check(view.shown and view.text == "CODE" and view.title == L["EXPORT_COPY_TITLE"], "the copy window");
            check(not SwitchesView().shown, "the question stayed");

            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            check(not CopyView().shown and Boxes() == "$kept,$other", "a second press: " .. Boxes());
        end);
    end);

    test("with no Switch left out the share code is made at once", function()
        LoadWide();
        DebindUI.Core.CreateSwitch("$used");
        _G.DebindVars.layers.account.GENERAL[0][1].conditions = { ["$used"] = true };
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local handed = Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            check(CopyView().shown and not SwitchesView().shown and CarriedSwitches(handed) == "$used", "the code was not made at once");
        end);
    end);

    -- The mode drops the commands of these windows, so one left up would show a tick the model never took and
    -- buttons that do nothing.
    test("entering key bind mode takes down the Switch question and the copy window", function()
        LoadSpare();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "CreateStoreShareCode" });
            check(SwitchesView().shown, "the question did not open");
            Send({ type = "SelectPanel", panel = "overview" });
            Send({ type = "ToggleBindMode" });
            check(DebindUI.BindMode.IsOn(store.model), "the setup: the mode is not on");
            check(not SwitchesView().shown, "the question stands in the mode");
            Send({ type = "CancelBindMode" });

            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "CreateStoreShareCode" });
            Encoding(function()
                Send({ type = "CreateStoreShareCodeWithSwitches" });
            end);
            check(CopyView().shown, "the copy window did not open");
            Send({ type = "SelectPanel", panel = "overview" });
            Send({ type = "ToggleBindMode" });
            check(DebindUI.BindMode.IsOn(store.model) and not CopyView().shown, "the share code stands in the mode");
        end);
    end);

    test("the Switch question goes as a share code does, and is one window with the copy window", function()
        LoadSpare();
        local entry = EntryWithMacro();
        Start();
        WithInputs(function()
            local function Ask(item)
                if (Storage.Picked(store.model) ~= item) then
                    Send({ type = "PickStorageRow", item = item });
                end
                Send({ type = "CreateStoreShareCode" });
                check(SwitchesView().shown, "the question did not open");
            end
            Ask(Storage.LIVE);
            Send({ type = "ToggleStorageFold", bucket = HeaderFor("self", CLASS, 0).id });
            Send({ type = "SelectPanel", panel = "overview" });
            Send({ type = "SelectPanel", panel = "storage" });
            check(SwitchesView().shown, "a fold or the tab closed the question");
            Send({ type = "ToggleStorageTick", row = HeaderFor("account", nil, 0).rows[1].id });
            check(not SwitchesView().shown, "a tick left the question up");

            Ask(Storage.LIVE);
            Send({ type = "PickStorageRow", item = entry.id });
            check(not SwitchesView().shown, "another pick left the question up");

            -- A Switch that goes moves the profile's revision: the list would name one the source no longer holds.
            Ask(Storage.LIVE);
            UI.DeleteSwitch("$other");
            store:Flush();
            check(not SwitchesView().shown, "a Switch deleted left the question up");
            DebindUI.Core.CreateSwitch("$other");
            store:Flush();

            Ask(Storage.LIVE);
            Send({ type = "CloseStorageCopy" });
            check(not SwitchesView().shown, "[Cancel] left the question up");

            Ask(Storage.LIVE);
            Send({ type = "Escape" });
            check(not SwitchesView().shown and store.model.state.window.open, "ESC");

            Ask(Storage.LIVE);
            Send({ type = "ToggleWindow" });
            check(not SwitchesView().shown, "the main window closed over the question");
            Send({ type = "ToggleWindow" });

            -- A macro's text takes its place.
            Ask(entry.id);
            Send(MenuCommand(RowFor(HeaderFor("account", nil, 0), "/say hi").id, "viewMacro"));
            check(CopyView().shown and not SwitchesView().shown, "both windows stand");

            Ask(Storage.LIVE);
            local lines = Said(function()
                Encoding(function()
                    Send({ type = "CreateStoreShareCodeWithSwitches" });
                end, "LIBS_MISSING");
            end);
            check(#lines == 1 and lines[1].text == L["EXPORT_FAILED_LIBS_MISSING"], "no libraries: " .. #lines);
            check(not CopyView().shown and not SwitchesView().shown, "a code that could not be made left the question up");
        end);
    end);

    --- The question's window as StorageCopy.xml lays it out.
    local function SwitchesFrame()
        local function Region()
            local region = { scripts = {} };
            function region:SetText(text) self.text = text; end
            function region:SetScript(name, fn) self.scripts[name] = fn; end
            function region:SetHeight(height) self.height = height; end
            function region:SetPoint() end
            function region:SetVerticalScroll(offset) self.offset = offset; end
            return region;
        end
        local frame = Mixin({ Title = Region(), Text = Region(), CancelButton = Region(), CreateButton = Region(),
            List = Region(), shown = false }, DebindUIStorageCopySwitchesMixin);
        frame.List.Content = Region();
        function frame:Show() self.shown = true; end
        function frame:Hide() self.shown = false; end
        return frame;
    end

    --- A box of the question's list, as its template makes it.
    local function SwitchBox()
        local box = { scripts = {}, shown = true, checked = false, Text = {} };
        function box.Text:SetText(text) self.text = text; end
        function box.Text:GetStringWidth() return 40; end
        local art = { SetAtlas = function() end, SetSize = function() end, ClearAllPoints = function() end,
            SetPoint = function() end };
        function box:GetCheckedTexture() return art; end
        function box:GetNormalTexture() return art; end
        function box:GetWidth() return 24; end
        function box:SetPoint() end
        function box:SetHitRectInsets() end
        function box:SetScript(name, fn) self.scripts[name] = fn; end
        function box:SetChecked(on) self.checked = on and true or false; end
        function box:GetChecked() return self.checked; end
        function box:SetShown(shown) self.shown = shown; end
        function box:Click()
            self.checked = not self.checked;
            self.scripts.OnClick(self);
        end
        return box;
    end

    test("the Switch question draws a box a name, sends its ticks and its buttons, and drops the boxes it no longer needs", function()
        LoadSpare();
        Start();
        local realCreateFrame = _G.CreateFrame;
        local boxes = {};
        _G.CreateFrame = function()
            boxes[#boxes + 1] = SwitchBox();
            return boxes[#boxes];
        end;
        local ok, err = pcall(WithInputs, function()
            local frame = SwitchesFrame();
            frame:OnLoad();
            frame:Bind(store);
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "CreateStoreShareCode" });
            check(frame.shown and #boxes == 2 and boxes[1].Text.text == "$kept" and boxes[2].Text.text == "$other"
                and not boxes[1].checked and frame.Title.text == L["STORAGE_COPY_SWITCHES_TITLE"]
                and frame.Text.text == L["STORAGE_COPY_SWITCHES_TEXT"] and frame.CreateButton.text == L["STORAGE_COPY"], "the window");
            boxes[1]:Click();
            store:Flush();
            check(Boxes() == "$kept*,$other" and boxes[1].checked, "the tick: " .. Boxes());
            local handed = Encoding(function()
                frame.CreateButton.scripts.OnClick();
                store:Flush();
            end);
            check(CarriedSwitches(handed) == "$kept,$used" and not frame.shown, "[Create share code]");

            -- One Switch fewer: the second box goes, and the first is off again.
            UI.DeleteSwitch("$other");
            store:Flush();
            Send({ type = "CreateStoreShareCode" });
            check(frame.shown and #boxes == 2 and boxes[1].shown and not boxes[1].checked and not boxes[2].shown,
                "the next opening");
            frame.CancelButton.scripts.OnClick();
            store:Flush();
            check(not frame.shown, "[Cancel]");
        end);
        _G.CreateFrame = realCreateFrame;
        check(ok, err);
    end);

    ---------------------------------------------------------------------------
    -- The row menu and the deletes
    ---------------------------------------------------------------------------

    local function Question()
        return store.model.state.staticPopup;
    end

    local function Yes()
        Send({ type = "AnswerPopup", id = Question().id, answer = DebindUI.StaticPopup.ACCEPT });
    end

    --- The values of a header's rows in the order they stand, and which are ticked.
    local function Rows(header)
        local out = {};
        for i, row in ipairs(header.rows) do
            out[i] = row.action.value .. (row.ticked and "+" or "-");
        end
        return table.concat(out, ",");
    end

    test("the row menu offers every item on every row, grey with its reason where it does not apply", function()
        LoadWide();
        local entry = EntryWithMacro();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local general = HeaderFor("account", nil, 0);
            local spell, macro = RowFor(general, "Gen").id, RowFor(general, "/say hi").id;
            local menu = RowMenuOf(macro);
            check(menu.viewMacro.reason == nil and menu.deleteOne.reason == nil and menu.deleteTicked.reason == nil
                and menu.deleteTicked.count == TickedCount(), "a macro row of a snapshot");
            menu = RowMenuOf(spell);
            check(menu.viewMacro.reason == string.format(L["STORAGE_MENU_NOT_MACRO"], L["TYPE_MACROTEXT"]), "a spell row offers its text");
            Send({ type = "ToggleStorageAllTicks" });
            menu = RowMenuOf(spell);
            check(menu.deleteTicked.count == 0 and menu.deleteTicked.reason == L["STORAGE_NOTHING_SELECTED"]
                and menu.deleteOne.reason == nil, "nothing ticked");

            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local notOnLive = string.format(L["STORAGE_MENU_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]);
            menu = RowMenuOf(HeaderFor("self", CLASS, 0).rows[1].id);
            check(menu.deleteOne.reason == notOnLive and menu.deleteTicked.reason == notOnLive and menu.deleteTicked.count > 0,
                "the live row: " .. tostring(menu.deleteOne.reason));
            Send({ type = "ToggleStorageAllTicks" });
            menu = RowMenuOf(HeaderFor("self", CLASS, 0).rows[1].id);
            check(menu.deleteTicked.reason == notOnLive, "the live row with nothing ticked: " .. tostring(menu.deleteTicked.reason));
        end);
    end);

    test("a right click on a row asks for its menu, which goes with the tab and the window", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "RequestStorageRowMenu", row = "no|such#1" });
            check(DetailOf().list.menuRequest == nil, "a row the column does not stand asked for a menu");
            local row = HeaderFor("self", CLASS, 0).rows[1].id;
            Send({ type = "RequestStorageRowMenu", row = row });
            check(DetailOf().list.menuRequest.key == row and TickedCount() > 0, "the request");
            Send({ type = "SelectPanel", panel = "overview" });
            check(store.model.state.storage.rowMenuRequest == nil, "it stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "RequestStorageRowMenu", row = row });
            Send({ type = "ToggleWindow" });
            check(store.model.state.storage.rowMenuRequest == nil, "it stands after the window closed");
        end);
    end);

    -- A row id names a row of the pick at a revision: two snapshots of one account share their ids, and a delete
    -- renumbers them. A request not yet drawn would open its menu on whatever row has the id by then.
    test("a right click on a row is withdrawn by a pick and by a write that moves the revision", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local twin = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local own = HeaderFor("self", CLASS, 0);
            Send({ type = "RequestStorageRowMenu", row = RowFor(own, "Own3").id });
            Send({ type = "PickStorageRow", item = twin.id });
            check(store.model.state.storage.rowMenuRequest == nil, "the request stands over a snapshot with the same ids");
            Send({ type = "PickStorageRow", item = entry.id });
            own = HeaderFor("self", CLASS, 0);
            Send({ type = "RequestStorageRowMenu", row = RowFor(own, "Own3").id });
            Send(MenuCommand(RowFor(own, "Own1").id, "deleteOne"));
            check(store.model.state.storage.rowMenuRequest == nil, "the request stands over ids a delete renumbered");
        end);
    end);

    -- A menu stays open while a write that needs no click in the panel moves what its row id names.
    test("a row menu's command made at an older revision or for another pick does nothing", function()
        LoadWide();
        local entry = EntryWithMacro();
        local twin = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local own = HeaderFor("self", CLASS, 0);
            -- Own2's id names Own3 once Own1 is gone.
            local stale = MenuCommand(RowFor(own, "Own2").id, "deleteOne");
            local staleTicked = MenuCommand(nil, "deleteTicked");
            local staleMacro = MenuCommand(RowFor(HeaderFor("account", nil, 0), "/say hi").id, "viewMacro");
            Send(MenuCommand(RowFor(own, "Own1").id, "deleteOne"));
            Send(stale);
            Send(staleTicked);
            Send(staleMacro);
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own2+,Own3+", "the cell holds " .. Rows(HeaderFor("self", CLASS, 0)));
            check(Question().kind == nil and not CopyView().shown, "a stale command asked or opened");

            local forEntry = MenuCommand(RowFor(HeaderFor("self", CLASS, 0), "Own2").id, "deleteOne");
            Send({ type = "PickStorageRow", item = twin.id });
            local before = Rows(HeaderFor("self", CLASS, 0));
            Send(forEntry);
            check(Rows(HeaderFor("self", CLASS, 0)) == before, "a command for another pick deleted from this one");
        end);
    end);

    test("a row menu's command that carries no revision is the menu's defect and raises", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local row = RowFor(HeaderFor("self", CLASS, 0), "Own1").id;
            check(not pcall(Send, { type = "DeleteStoreRow", row = row, source = entry.id }), "it was dropped in silence");
        end);
    end);

    test("\"Delete this action\" takes that row out without asking, and leaves the other ticks as they were", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local before = TickedCount();
            local own3 = RowFor(HeaderFor("self", CLASS, 0), "Own3").id;
            Send(MenuCommand(own3, "deleteOne"));
            check(Question().kind == nil, "it asked");
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own1+,Own2+", "the cell holds " .. Rows(HeaderFor("self", CLASS, 0)));
            check(TickedCount() == before - 1, "ticked " .. TickedCount() .. " of " .. before);
            -- The menu of a row gone since it opened, made at the revision that stands now so that only the row is gone.
            Send(Menu({ type = "DeleteStoreRow", row = own3 }));
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own1+,Own2+", "a row gone took another with it");
        end);
    end);

    -- The ticks are filtered when read and never pruned: without the renumber, the id of Own3, unticked, would be
    -- taken by nothing, and Own3 itself would move into the id Own2 was ticked under.
    test("after a delete in the middle of a cell an action that was not ticked does not come out ticked", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local own = HeaderFor("self", CLASS, 0);
            Send({ type = "ToggleStorageTick", row = RowFor(own, "Own3").id });
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own1+,Own2+,Own3-", "the setup");
            Send(MenuCommand(RowFor(own, "Own1").id, "deleteOne"));
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own2+,Own3-", "the cell holds " .. Rows(HeaderFor("self", CLASS, 0)));
        end);
    end);

    test("\"Delete N selected\" asks for two or more, and the yes deletes what it counted after the ticks have moved", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "ToggleStorageAllTicks" });
            local own = HeaderFor("self", CLASS, 0);
            Send({ type = "ToggleStorageTick", row = RowFor(own, "Own1").id });
            Send(MenuCommand(nil, "deleteTicked"));
            check(Question().kind == nil and Rows(HeaderFor("self", CLASS, 0)) == "Own2-,Own3-", "one was asked about, or not deleted");

            own = HeaderFor("self", CLASS, 0);
            Send({ type = "ToggleStorageTick", row = RowFor(own, "Own2").id });
            Send({ type = "ToggleStorageTick", row = RowFor(HeaderFor("account", nil, 0), "Gen").id });
            Send(MenuCommand(nil, "deleteTicked"));
            check(Question().kind == "deleteEntryActions" and Question().storeRows.count == 2, "two were not asked about");
            check(DebindStorage.GetEntryPayload(entry).layers.account.GENERAL ~= nil, "deleted before the yes");
            Send({ type = "ToggleStorageTick", row = RowFor(HeaderFor("self", CLASS, 0), "Own2").id });
            Send({ type = "ToggleStorageTick", row = RowFor(HeaderFor("self", CLASS, 0), "Own3").id });
            check(Question().kind == "deleteEntryActions", "a tick took the question down");
            Yes();
            check(Rows(HeaderFor("self", CLASS, 0)) == "Own3+", "the cell holds " .. Rows(HeaderFor("self", CLASS, 0)));
            check(DebindStorage.GetEntryPayload(entry).layers.account.GENERAL == nil, "Gen was not deleted");
        end);
    end);

    -- Nothing on the live row edits: its items are grey, and no path stands behind them either.
    test("the deletes do nothing on the live row, asked with one tick or with several", function()
        LoadWide();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local before = TickedCount();
            local row = RowFor(HeaderFor("self", CLASS, 0), "Own1").id;
            local ok, err = pcall(Send, MenuCommand(row, "deleteOne"));
            check(ok, "one row: " .. tostring(err));
            ok, err = pcall(Send, MenuCommand(nil, "deleteTicked"));
            check(ok and Question().kind == nil, "several: " .. tostring(err) .. ", asked " .. tostring(Question().kind));
            Send({ type = "ToggleStorageAllTicks" });
            Send({ type = "ToggleStorageTick", row = row });
            ok, err = pcall(Send, MenuCommand(nil, "deleteTicked"));
            check(ok, "one tick: " .. tostring(err));
            check(DetailOf().selectAll.total == before and RowFor(HeaderFor("self", CLASS, 0), "Own1"), "the profile lost an action");
        end);
    end);

    test("a delete that empties a cell takes its header away and leaves the other ticks", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local before = TickedCount();
            Send(MenuCommand(RowFor(HeaderFor("other", "MAGE", 1), "Mage1").id, "deleteOne"));
            Send(MenuCommand(RowFor(HeaderFor("other", "MAGE", 1), "Mage2").id, "deleteOne"));
            check(not pcall(HeaderFor, "other", "MAGE", 1), "the emptied cell's header stands");
            check(TickedCount() == before - 2 and DetailOf().selectAll.total == before - 2, "ticked " .. TickedCount() .. " of " .. before);
        end);
    end);

    test("the delete question goes when its revision does, with a pick, with the tab and with the window", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        local other = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            local function Ask()
                if (Storage.Picked(store.model) ~= entry.id) then
                    Send({ type = "PickStorageRow", item = entry.id });
                end
                Send(MenuCommand(nil, "deleteTicked"));
                check(Question().kind == "deleteEntryActions", "not asked");
            end
            Ask();
            -- A write to another snapshot moves the revision too: `inputs.store` does not say which entry moved.
            DebindStorage.SetEntryText(other, "Renamed", nil);
            store:Flush();
            check(Question().kind == nil, "the question outlived its revision");
            Ask();
            Send({ type = "PickStorageRow", item = other.id });
            check(Question().kind == nil, "the question outlived the pick");
            Ask();
            Send({ type = "SelectPanel", panel = "overview" });
            check(Question().kind == nil, "the question stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Ask();
            Send({ type = "ToggleWindow" });
            check(Question().kind == nil and Question().storeRows == nil, "the question outlived the window");
            check(TickedCount() > 0 and #DebindStorage.GetEntryPayload(entry).layers.account.GENERAL[0] == 1, "a withdrawn question deleted");
        end);
    end);

    -- The add window holds the row ids it opened on. A delete ahead of a ticked row renumbers the ticks, so those ids
    -- are compared first and the window goes before any of them reaches the core, where they would name other actions.
    test("a delete ahead of a ticked row closes the add window, and the core is never asked with the old ids", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            local own = HeaderFor("self", CLASS, 0);
            Send({ type = "ToggleStorageTick", row = RowFor(own, "Own1").id });
            Send({ type = "OpenStorageAdd" });
            local opened = store.model.state.add.ticked;
            check(AddOf().shown and opened ~= nil, "the setup: the window is up");
            local real, stale = DebindStorage.PreviewAddChoices, 0;
            DebindStorage.PreviewAddChoices = function(source, revision, ticked)
                if (ticked == opened) then
                    stale = stale + 1;
                end
                return real(source, revision, ticked);
            end;
            local ok, err = pcall(Send, MenuCommand(RowFor(own, "Own1").id, "deleteOne"));
            store:Flush();
            DebindStorage.PreviewAddChoices = real;
            check(ok, err);
            check(not AddOf().shown, "the window stands over ids that name other actions");
            check(stale == 0, "the core was asked " .. stale .. " times with the old ids");
        end);
    end);

    test("ESC closes the copy window first, then the add or the name window, then the main window", function()
        LoadWide();
        local entry = EntryWithMacro();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenEntryText", id = entry.id });
            Send(MenuCommand(RowFor(HeaderFor("account", nil, 0), "/say hi").id, "viewMacro"));
            Send({ type = "Escape" });
            check(not CopyView().shown and store.model.state.entryText.id == entry.id, "ESC took the name window before the copy window");
            Send({ type = "CloseEntryText" });
            Send({ type = "OpenStorageAdd" });
            Send(MenuCommand(RowFor(HeaderFor("account", nil, 0), "/say hi").id, "viewMacro"));
            check(CopyView().shown and AddOf().shown, "the setup: both windows up");
            Send({ type = "Escape" });
            check(not CopyView().shown and AddOf().shown, "ESC did not take the copy window first");
            Send({ type = "Escape" });
            check(not AddOf().shown and store.model.state.window.open, "ESC did not take the add window next");
            Send({ type = "Escape" });
            check(not store.model.state.window.open, "ESC did not close the main window last");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The key view
    ---------------------------------------------------------------------------

    --- The headers as the frame is handed them, by what each says: a key header by its label, a layer header as
    --- "layer".
    local function HeaderLabels()
        local out = {};
        for i, header in ipairs(Headers()) do
            out[i] = header.keyLabel or "layer";
        end
        return table.concat(out, ",");
    end

    local function KeyHeaderOf(label)
        for _, header in ipairs(Headers()) do
            if (header.keyLabel == label) then
                return header;
            end
        end
        error("no key header " .. label, 2);
    end

    test("the key view stands a snapshot's actions under their keys, each row naming its layer; the live row stays in layers", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "SetStorageView", view = "key" });
            check(DebindUI.GetUIVars().main.storageView == "key", "a snapshot's press was not kept");
            check(HeaderLabels() == "A,B,C,D,G,M,N," .. L["OVERVIEW_NO_KEY"], "headers: " .. HeaderLabels());
            local mage = KeyHeaderOf("M");
            check(mage.count == 1 and mage.bucket == nil and #mage.rows == 1, "M: " .. mage.count .. " rows " .. #mage.rows);
            local row = mage.rows[1];
            check(row.layerText == true and row.keyText == nil, "a row of the key view writes its key");
            check(row.bucket.ownerKind == "other" and row.bucket.class == "MAGE" and row.bucket.spec == 1,
                "the row's layer: " .. tostring(row.bucket.ownerKind) .. "/" .. tostring(row.bucket.class));
            check(DetailOf().grouping.view == "key" and DetailOf().grouping.keyReason == nil, "the menu of a snapshot");

            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(not HeaderLabels():find("A", 1, true) and HeaderFor("self", CLASS, 0).rows[1].keyText == "A",
                "the live row is grouped by key: " .. HeaderLabels());
            local grouping = DetailOf().grouping;
            check(grouping.view == "layer" and grouping.keyReason == string.format(L["STORAGE_VIEW_KEY_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]),
                "the menu of the live row: " .. tostring(grouping.view) .. ", " .. tostring(grouping.keyReason));
            check(store.model.state.storage.view == "key", "the live row changed the choice");
            -- The client calls a radio's responder on the item already selected: [Layer] pressed here changes
            -- nothing on screen, and must not change the choice the next snapshot is grouped by.
            Send({ type = "SetStorageView", view = "layer" });
            check(store.model.state.storage.view == "key" and DebindUI.GetUIVars().main.storageView == "key",
                "the live row's [Layer] wrote over the choice");
            Send({ type = "PickStorageRow", item = entry.id });
            check(KeyHeaderOf("M").count == 1, "the snapshot is not grouped by key again");

            -- The live row forces layers whatever is saved, "layer" included: a press there is no choice either way.
            Send({ type = "SetStorageView", view = "layer" });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "SetStorageView", view = "key" });
            check(store.model.state.storage.view == "layer" and DebindUI.GetUIVars().main.storageView == "layer",
                "a key press on the live row was kept over a saved \"layer\"");
        end);
    end);

    test("the ticks hold across a switch of view, both ways, and a key header counts its key's ticks", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "ToggleStorageTick", row = RowFor(HeaderFor("other", "MAGE", 1), "Mage1").id });
            Send({ type = "SetStorageView", view = "key" });
            local m, n = KeyHeaderOf("M"), KeyHeaderOf("N");
            check(m.ticked == 0 and m.state == "none" and not m.rows[1].ticked, "M: " .. m.ticked .. " " .. m.state);
            check(n.ticked == 1 and n.state == "all", "N: " .. n.ticked);
            check(DetailOf().selectAll.ticked == 7 and DetailOf().selectAll.total == 8, "the box over the column: "
                .. DetailOf().selectAll.ticked .. " of " .. DetailOf().selectAll.total);
            Send({ type = "ToggleStorageTick", row = KeyHeaderOf("A").rows[1].id });
            Send({ type = "SetStorageView", view = "layer" });
            local own = HeaderFor("self", CLASS, 0);
            check(own.ticked == 2 and not RowFor(own, "Own1").ticked and not RowFor(HeaderFor("other", "MAGE", 1), "Mage1").ticked,
                "the layer view's ticks: own " .. own.ticked);
            Send({ type = "SetStorageView", view = "key" });
            Send({ type = "ToggleStorageBucketTicks", bucket = KeyHeaderOf("M").id });
            check(KeyHeaderOf("M").ticked == 1 and TickedCount() == 7, "a key header's box: " .. TickedCount());
            Send({ type = "SetStorageView", view = "layer" });
            check(HeaderFor("other", "MAGE", 1).ticked == 2, "the mage's ticks after the key header's box");
        end);
    end);

    test("the choice is kept for the next time the window opens, and one this build does not know is the layer view", function()
        LoadWide();
        Start();
        Send({ type = "SetStorageView", view = "key" });
        check(DebindUI.GetUIVars().main.storageView == "key", "not kept");
        local again = DebindUI.NewStore();
        again:Dispatch({ type = "ToggleWindow" });
        again:Flush();
        check(again.model.state.storage.view == "key", "not read back: " .. tostring(again.model.state.storage.view));
        DebindUI.GetUIVars().main.storageView = "nonsense";
        local last = DebindUI.NewStore();
        last:Dispatch({ type = "ToggleWindow" });
        last:Flush();
        check(last.model.state.storage.view == "layer", "an unknown view was taken: " .. tostring(last.model.state.storage.view));
        local ok, err = pcall(Send, { type = "SetStorageView", view = "nonsense" });
        check(not ok and tostring(err):find("is no view", 1, true), "a view that is none: " .. tostring(err));
    end);

    test("Expand all and Collapse all touch the headers of the view on screen and no other", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "SetStorageView", view = "key" });
            Send({ type = "FoldAllStorageHeaders", folded = true });
            for _, header in ipairs(Headers()) do
                check(header.collapsed and #header.rows == 0, "a key header stands open: " .. tostring(header.keyLabel));
            end
            Send({ type = "SetStorageView", view = "layer" });
            for _, header in ipairs(Headers()) do
                check(not header.collapsed and #header.rows == header.count, "Collapse all folded a layer header");
            end
            Send({ type = "FoldAllStorageHeaders", folded = true });
            Send({ type = "SetStorageView", view = "key" });
            Send({ type = "FoldAllStorageHeaders", folded = false });
            for _, header in ipairs(Headers()) do
                check(not header.collapsed, "Expand all left a key header folded: " .. tostring(header.keyLabel));
            end
            Send({ type = "SetStorageView", view = "layer" });
            for _, header in ipairs(Headers()) do
                check(header.collapsed, "Expand all opened a layer header");
            end
            Send({ type = "SetStorageView", view = "layer" });
        end);
    end);

    test("switching the view leaves the add window and a share code standing", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            Send({ type = "OpenStorageAdd" });
            check(CopyView().shown and AddOf().shown, "the setup: both windows stand");
            Send({ type = "SetStorageView", view = "key" });
            Send({ type = "SetStorageView", view = "layer" });
            check(CopyView().shown and AddOf().shown, "a switch of view closed a window");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The paste window
    ---------------------------------------------------------------------------

    local function PasteView()
        return Views.StoragePaste.View(store.model);
    end

    --- `fn` with the store's two decoders answering `codes` (text => payload, or bindings for a Clique
    --- code): the client's encoder is not in the shim, and how a code is read is clique_spec's and
    --- export_spec's. Any other text goes to the real decoders.
    local function WithCodes(codes, fn)
        local keptDebind, keptClique = DebindStorage.DecodeExportString, DebindStorage.DecodeCliqueString;
        DebindStorage.DecodeExportString = function(text)
            if (codes[text] ~= nil) then
                return codes[text]();
            end
            return keptDebind(text);
        end;
        DebindStorage.DecodeCliqueString = function(text)
            if (codes[text] ~= nil) then
                return codes[text]();
            end
            return keptClique(text);
        end;
        local ok, err = pcall(fn);
        DebindStorage.DecodeExportString, DebindStorage.DecodeCliqueString = keptDebind, keptClique;
        check(ok, tostring(err));
    end

    local CODES = {
        ["DEB2:code"] = function() return DebindStorage.BuildAccountPayload(); end,
        ["CL02:code"] = function() return { { type = "spell", spell = "Rejuvenation", key = "F", sets = { default = true } } }; end,
    };

    test("a Debind code and a Clique code each become a row that is landed on, named by the box or left unnamed", function()
        Load();
        Start();
        WithInputs(function()
            WithCodes(CODES, function()
                Send({ type = "OpenStoragePaste" });
                Send({ type = "StoragePasteTextChanged", text = "DEB2:code" });
                Send({ type = "ImportStorePaste", text = "DEB2:code", name = "  Mine  " });
                local first = store.model.state.storage.selected;
                check(type(first) == "number" and Storage.Picked(store.model) == first, "no landing: " .. tostring(first));
                check(ViewOf().list.reveal.key == first and not PasteView().shown, "not shown, or the window stands");
                -- Read off the store: the row makes its name plain, which trims it as well.
                check(DebindStorage.GetEntry(first).payload.name == "Mine" and RowOf(first).counts.actions == 4,
                    "the name kept: [" .. tostring(DebindStorage.GetEntry(first).payload.name) .. "]");
                Send({ type = "ImportStorePaste", text = "DEB2:code", name = "" });
                check(#DebindStorage.GetEntries() == 1, "a closed window imported");
                Send({ type = "OpenStoragePaste" });
                Send({ type = "ImportStorePaste", text = "CL02:code", name = "   " });
                local second = store.model.state.storage.selected;
                check(second ~= first and Storage.Picked(store.model) == second and ViewOf().list.reveal.key == second, "no landing on the second");
                check(DebindStorage.GetEntry(second).payload.name == nil and RowOf(second).record.foreign,
                    "the Clique entry's name: [" .. tostring(DebindStorage.GetEntry(second).payload.name) .. "]");
            end);
        end);
    end);

    test("a refusal is said in the window, which stays up and keeps no entry, and typing takes it away", function()
        Load();
        Start();
        WithInputs(function()
            Send({ type = "OpenStoragePaste" });
            Send({ type = "StoragePasteTextChanged", text = "junk" });
            Send({ type = "ImportStorePaste", text = "junk", name = "" });
            check(PasteView().shown and PasteView().reason == DebindUI.StorageDetail.ReasonText("NOT_A_DEBIND_STRING"),
                "the window says " .. tostring(PasteView().reason));
            check(#DebindStorage.GetEntries() == 0 and store.model.state.storage.selected == nil, "an entry was kept or picked");
            Send({ type = "StoragePasteTextChanged", text = "junk2" });
            check(PasteView().shown and PasteView().reason == nil, "typing left the refusal up");
        end);
    end);

    test("[Import] is off while the box is empty or holds only spaces, and an import of spaces does nothing", function()
        Load();
        Start();
        WithInputs(function()
            Send({ type = "OpenStoragePaste" });
            check(PasteView().canImport == false, "on over an empty box");
            Send({ type = "StoragePasteTextChanged", text = " \n\t " });
            check(PasteView().canImport == false, "on over spaces");
            Send({ type = "StoragePasteTextChanged", text = " x " });
            check(PasteView().canImport == true, "off over a code");
            Send({ type = "ImportStorePaste", text = " \n ", name = "" });
            check(PasteView().shown and PasteView().reason == nil and #DebindStorage.GetEntries() == 0, "spaces were imported");
            Send({ type = "OpenStoragePaste" });
            check(PasteView().canImport == false, "opening again kept the last box's state");
        end);
    end);

    test("the name, paste and add windows close each other, and ESC closes the one that stands before the main window (need-fixing 48)", function()
        LoadWide();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = entry.id });
            Send({ type = "OpenEntryText", id = entry.id });
            Send({ type = "OpenStoragePaste" });
            check(PasteView().shown and store.model.state.entryText.id == nil, "the paste window did not take over from the name window");
            Send({ type = "OpenStorageAdd" });
            check(AddOf().shown and not PasteView().shown, "the add window did not take over from the paste window");
            Send({ type = "OpenStoragePaste" });
            check(PasteView().shown and not AddOf().shown, "the paste window did not take over from the add window");
            Send({ type = "OpenEntryText", id = entry.id });
            check(store.model.state.entryText.id == entry.id and not PasteView().shown, "the name window did not take over from the paste window");
            Send({ type = "OpenStoragePaste" });
            Send({ type = "Escape" });
            check(not PasteView().shown and store.model.state.window.open, "ESC took the main window with the paste window");
            Send({ type = "Escape" });
            check(not store.model.state.window.open, "ESC did not close the main window with no window up");
        end);
    end);

    test("the paste window goes with the main window and the tab, and stays for a pick and for a write to the store", function()
        Load();
        local entry = DebindStorage.CreateAccountEntry();
        Start();
        WithInputs(function()
            Send({ type = "OpenStoragePaste" });
            Send({ type = "PickStorageRow", item = entry.id });
            DebindStorage.SetEntryText(entry, "Renamed", nil);
            store:Flush();
            check(PasteView().shown, "a pick or a store write closed it");
            Send({ type = "SelectPanel", panel = "overview" });
            check(not PasteView().shown, "it stands over the other tab");
            Send({ type = "SelectPanel", panel = "storage" });
            Send({ type = "OpenStoragePaste" });
            Send({ type = "ToggleWindow" });
            check(not PasteView().shown, "it stands after the window closed");
            Send({ type = "StoragePasteTextChanged", text = "x" });
            check(store.model.state.paste.blank == true, "a closed window took the typing");
        end);
    end);

    ---------------------------------------------------------------------------
    -- From Clique
    ---------------------------------------------------------------------------

    --- `fn` with Clique loaded or not and holding `db` as its saved variables.
    local function WithClique(loaded, db, fn)
        local keptDetected, keptDB = DebindPrivate.CliqueDetected, rawget(_G, "CliqueDB3");
        DebindPrivate.CliqueDetected, _G.CliqueDB3 = loaded, db;
        local ok, err = pcall(fn);
        DebindPrivate.CliqueDetected, _G.CliqueDB3 = keptDetected, keptDB;
        check(ok, tostring(err));
    end

    local function CliqueDB()
        local binding = { type = "spell", spell = "Rejuvenation", key = "F", sets = { default = true } };
        return { profileKeys = { ["Arill - |cffff0000Fyrakk"] = "My |cffff0000heals" },
            profiles = { ["My |cffff0000heals"] = { bindings = { binding } } } };
    end

    test("the [+] menu has Clique's reason while it is not loaded, and its profiles made plain while it is", function()
        Load();
        Start();
        local db = CliqueDB();
        WithClique(false, db, function()
            local menu = ViewOf().CreateMenu();
            check(menu.cliqueReason == DebindUI.Core.L["STORAGE_CREATE_FROM_CLIQUE_UNAVAILABLE"] and menu.cliqueProfiles == nil, "not loaded");
        end);
        WithClique(true, db, function()
            local menu = ViewOf().CreateMenu();
            local profile = menu.cliqueProfiles[1];
            check(menu.cliqueReason == nil and #menu.cliqueProfiles == 1, "loaded");
            check(profile.key == "My |cffff0000heals" and profile.name == "My ||cffff0000heals" and profile.actions == 1,
                "the profile: " .. tostring(profile.name));
            check(#profile.users == 1 and profile.users[1] == "Arill - ||cffff0000Fyrakk", "the users: " .. tostring(profile.users[1]));
            check(profile.reason == nil, "a profile that becomes an action has a reason: " .. tostring(profile.reason));
        end);
    end);

    -- Clique's two starting bindings become nothing (nothing of ours stands in for them), so a profile holding only
    -- those, or none, would make an empty snapshot.
    test("a Clique profile that becomes no action is offered with why it cannot be picked", function()
        Load();
        Start();
        local db = CliqueDB();
        db.profiles.Spare = { bindings = {} };
        WithClique(true, db, function()
            local spare;
            for _, profile in ipairs(ViewOf().CreateMenu().cliqueProfiles) do
                spare = profile.key == "Spare" and profile or spare;
            end
            check(spare and spare.actions == 0 and spare.reason == DebindUI.Core.L["STORAGE_CLIQUE_PROFILE_NO_ACTIONS"],
                "the empty profile: " .. tostring(spare and spare.reason));
        end);
    end);

    test("with Clique loaded and holding no profile, the [+] menu has its own reason in place of an empty list", function()
        Load();
        Start();
        WithClique(true, { profiles = { Broken = {} } }, function()
            local menu = ViewOf().CreateMenu();
            check(menu.cliqueReason == DebindUI.Core.L["STORAGE_CREATE_FROM_CLIQUE_NO_PROFILES"] and menu.cliqueProfiles == nil,
                "the menu: " .. tostring(menu.cliqueReason) .. ", " .. tostring(menu.cliqueProfiles and #menu.cliqueProfiles));
        end);
    end);

    test("a Clique profile becomes a row that is landed on; one gone before the press keeps and says nothing", function()
        Load();
        Start();
        local db = CliqueDB();
        WithInputs(function()
            WithClique(true, db, function()
                local said = Said(function()
                    Send({ type = "CreateStoreEntry", source = "clique", profile = "My |cffff0000heals" });
                end);
                local id = store.model.state.storage.selected;
                check(#said == 0 and type(id) == "number" and Storage.Picked(store.model) == id and ViewOf().list.reveal.key == id,
                    "no landing: " .. tostring(id));
                check(RowOf(id).record.source == "clique" and RowOf(id).name == "My ||cffff0000heals", "the row: " .. tostring(RowOf(id).name));
                db.profiles["My |cffff0000heals"] = nil;
                said = Said(function()
                    Send({ type = "CreateStoreEntry", source = "clique", profile = "My |cffff0000heals" });
                end);
                check(#said == 0 and #DebindStorage.GetEntries() == 1 and store.model.state.storage.selected == id,
                    "a gone profile kept " .. #DebindStorage.GetEntries() .. " or said " .. #said);
            end);
        end);
    end);

    test("a Clique profile the store turns away says so in its own sentence, not the share code's (need-fixing 50)", function()
        Load();
        Start();
        WithInputs(function()
            WithClique(true, CliqueDB(), function()
                local kept = DebindStorage.PayloadIsImpossible;
                DebindStorage.PayloadIsImpossible = function() return true; end;
                local ok, said = pcall(Said, function()
                    Send({ type = "CreateStoreEntry", source = "clique", profile = "My |cffff0000heals" });
                end);
                DebindStorage.PayloadIsImpossible = kept;
                check(ok, tostring(said));
                check(#said == 1 and said[1].text == L["STORAGE_CLIQUE_PROFILE_IMPOSSIBLE"] and said[1].r == 1 and said[1].g == 0,
                    "said: " .. tostring(said[1] and said[1].text));
                check(#DebindStorage.GetEntries() == 0 and store.model.state.storage.selected == nil, "something was kept or picked");
            end);
        end);
    end);

    ---------------------------------------------------------------------------
    -- The Switches tab (`DebindUI/Model/StorageSwitches.lua`)
    ---------------------------------------------------------------------------

    local MODES = Constants.SWITCH_MODES;
    local ALT = "Player-1-STORAGEALT";

    --- Mine: `$burst` on at the root, off on this class's first specialization, and an action that uses it (so the live
    --- row carries it).
    local function LoadSwitches()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = {
                GENERAL = { [0] = N({ { type = Constants.SPELL, value = 1, key = "G", conditions = { ["$burst"] = true } } }) },
            } },
            characters = {
                [ME] = { name = "Tester", realm = "TestRealm", class = CLASS, switches = {} },
            },
            switches = { account = {
                GENERAL = { [0] = { ["$burst"] = { mode = MODES.MANUAL, resetValue = true } } },
                [CLASS] = { [1] = { ["$burst"] = { mode = MODES.MANUAL, resetValue = false } } },
            } },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    --- A snapshot of somebody's switches: `$burst` at the root, on this class's specializations 1 and 2 and on an alt of
    --- this class; `$fresh`, which I lack, at the root and on this class. Kept while the store is heard, and picked.
    local function PickSwitchSnapshot(edit)
        local payload = {
            v = DebindStorage.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } },
            switches = {
                account = {
                    GENERAL = { [0] = {
                        ["$burst"] = { mode = MODES.MANUAL, resetValue = false },
                        ["$fresh"] = { mode = MODES.MANUAL, resetValue = true },
                    } },
                    [CLASS] = {
                        [0] = { ["$fresh"] = { mode = MODES.IGNORE } },
                        [1] = { ["$burst"] = { mode = MODES.MANUAL, resetValue = false } },
                        [2] = { ["$burst"] = { mode = MODES.IGNORE } },
                    },
                },
                [ALT] = { [CLASS] = { [0] = { ["$burst"] = { mode = MODES.IGNORE } } } },
            },
            characters = { [ALT] = { name = "Alt", class = CLASS } },
        };
        if (edit) then
            edit(payload);
        end
        local entry = DebindStorage.StorePayload(payload, "switches");
        Send({ type = "PickStorageRow", item = entry.id });
        return entry;
    end

    local function SwitchesOf()
        return ViewOf().switches;
    end

    --- A switch as the frame is handed it, by name, with its rows in the order they stand.
    local function Switch(name)
        local view = SwitchesOf();
        local found;
        for _, elementData in ipairs(view.list.built.elements) do
            local row = view.list.Row(elementData);
            if (row.kind == "header") then
                if (found ~= nil) then
                    break;
                end
                if (row.name == name) then
                    found = row;
                    found.rows = {};
                end
            elseif (found ~= nil) then
                found.rows[#found.rows + 1] = row;
            end
        end
        if (found == nil) then
            error("no switch " .. name, 2);
        end
        return found;
    end

    local function OnSwitches()
        Send({ type = "PickStoragePreviewTab", tab = "switches" });
    end

    --- Where each of `rows` came from, in their order: the owner's key, the class and the specialization.
    local function Where(rows)
        local parts = {};
        for i, row in ipairs(rows) do
            parts[i] = row.ownerKey .. ":" .. tostring(row.class) .. ":" .. row.spec;
        end
        return table.concat(parts, " ");
    end

    test("the Switches tab stands every row of the snapshot under its switch, the alt's too", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            check(ViewOf().detail == nil and ViewOf().tabs.tab == "switches", "the column is not on the Switches tab");
            local burst = Switch("$burst");
            check(not burst.collapsed, "the switch stands folded");
            local want = "account:nil:0 account:" .. CLASS .. ":1 account:" .. CLASS .. ":2 " .. ALT .. ":" .. CLASS .. ":0";
            check(Where(burst.rows) == want, "the rows of $burst: " .. Where(burst.rows));
            local alt = burst.rows[4];
            check(alt.scope == "character" and alt.ownerName == "Alt" and alt.mode == MODES.IGNORE,
                "the alt's row");
            check(burst.rows[1].mode == MODES.MANUAL and burst.rows[1].resetValue == false, "the root's value");
            check(Where(Switch("$fresh").rows) == "account:nil:0 account:" .. CLASS .. ":0", "the rows of $fresh: " .. Where(Switch("$fresh").rows));
        end);
    end);

    -- `SanitizePayload` drops the row before anything draws it.
    test("an expression in the snapshot that would draw as markup never reaches the tab", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot(function(payload)
                payload.switches.account[CLASS][0]["$fresh"] = { mode = MODES.EXPR, expr = "[combat]|cffff0000" };
            end);
            OnSwitches();
            check(Where(Switch("$fresh").rows) == "account:nil:0", "the row with a lone | was drawn");
        end);
    end);

    -- Drawn as the Switches panel draws them: the snapshot's came past `SanitizePayload`, so it is not escaped here (a
    -- "||" stays one "|" on screen in both tabs); and what the reader takes is all of it, so it is not cut.
    test("the snapshot's expression is drawn as stored, and not cut", function()
        LoadSwitches();
        -- As long as the sanitize lets one be, "||" counted as one letter.
        local full = "[combat]||" .. string.rep("x", Constants.MAX_SWITCH_EXPR_LETTERS - 9);
        Start();
        WithInputs(function()
            PickSwitchSnapshot(function(payload)
                payload.switches.account[CLASS][2]["$burst"] = { mode = MODES.EXPR, expr = full };
            end);
            OnSwitches();
            local row = Switch("$burst").rows[3];
            check(row.mode == MODES.EXPR and row.expr == full, "the snapshot's expression was cut to " .. #tostring(row.expr));
        end);
    end);

    -- A string somebody else wrote can key a character by a blank, which made plain is nothing; the label names the
    -- character by its key where no identity names it (LayerNames.CharacterName), so the key has to be text.
    test("a character keyed by a blank and named by nothing comes to its row under an empty key, not none", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot(function(payload)
                payload.switches[" "] = payload.switches[ALT];
                payload.switches[ALT] = nil;
                payload.characters = {};
            end);
            OnSwitches();
            local row = Switch("$burst").rows[4];
            check(row.scope == "character" and row.ownerName == nil and row.ownerKey == "", "the blank key is " .. tostring(row.ownerKey));
        end);
    end);

    test("a header folds and opens its switch, a name the pick does not have folds nothing, and another pick opens them all", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            local first = PickSwitchSnapshot();
            OnSwitches();
            Send({ type = "ToggleStorageSwitchFold", name = "$fresh" });
            check(Switch("$fresh").collapsed and #Switch("$fresh").rows == 0, "the fold did not take");
            check(not Switch("$burst").collapsed and #Switch("$burst").rows == 4, "the fold took the other switch");
            local revision = store.model.state.storage.switchFoldRevision;
            Send({ type = "ToggleStorageSwitchFold", name = "$nosuch" });
            check(store.model.state.storage.switchFoldRevision == revision and not store.model.state.storage.collapsedSwitches:Has("$nosuch"),
                "a name the pick does not have was folded");
            Send({ type = "ToggleStorageSwitchFold", name = "$fresh" });
            check(not Switch("$fresh").collapsed and #Switch("$fresh").rows == 2, "the switch did not open again");
            Send({ type = "ToggleStorageSwitchFold", name = "$fresh" });
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send({ type = "PickStorageRow", item = first.id });
            check(ViewOf().tabs.tab == "switches", "the tab did not outlive the pick");
            check(not Switch("$fresh").collapsed, "the fold outlived the pick");
        end);
    end);

    test("another addon's snapshot greys the Switches tab with its reason, and a reader on it stands on Actions", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            local ours = PickSwitchSnapshot();
            OnSwitches();
            local foreign = PickSwitchSnapshot(function(payload)
                payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
            end);
            local tabs = ViewOf().tabs;
            check(tabs.switchesReason == L["STORAGE_SWITCHES_FOREIGN"], "the Switches tab carries no reason");
            check(tabs.tab == "actions" and ViewOf().detail ~= nil and ViewOf().switches == nil, "the reader was left on the Switches tab");
            -- From the Actions tab, a press on the grey one is not taken.
            Send({ type = "PickStorageRow", item = ours.id });
            Send({ type = "PickStoragePreviewTab", tab = "actions" });
            Send({ type = "PickStorageRow", item = foreign.id });
            OnSwitches();
            check(store.model.state.storage.previewTab == "actions", "a press on the grey tab was taken");
        end);
    end);

    -- The live row is the profile, so a write to it is a move of what the tab stands; a snapshot holds still under one.
    test("the live row stands the account's rows, and follows a write to the profile", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local before = store.model.storageSwitches(store.model);
            DebindPrivate.SetSwitchAnswer("$burst", DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(2, false)), MODES.IGNORE);
            store:Flush();
            check(store.model.storageSwitches(store.model) == before, "a snapshot's rows were built again for a write to the profile");
            check(Switch("$burst").rows[1].resetValue == false, "the snapshot's root moved with the profile");
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            local want = "account:nil:0 account:" .. CLASS .. ":1 account:" .. CLASS .. ":2";
            check(Where(Switch("$burst").rows) == want, "the live row's rows: " .. Where(Switch("$burst").rows));
            check(Switch("$burst").rows[1].resetValue == true, "the live row's root is not the profile's");
            DebindPrivate.SetSwitchAnswer("$burst", nil, MODES.MANUAL, false);
            store:Flush();
            check(Switch("$burst").rows[1].resetValue == false, "the live row did not follow a write to the profile");
        end);
    end);

    ---------------------------------------------------------------------------
    -- [Add...] (`importing-switches-row-by-row.md` 2-1 to 2-3)
    ---------------------------------------------------------------------------

    local Switches = DebindUI.Switches;
    local CLASS1, CLASS2 = DebindPrivate.GetLayerID(1, false), DebindPrivate.GetLayerID(2, false);

    --- The row of switch `name` that came from `where`, as Where names one.
    local function SwitchRow(name, where)
        for _, row in ipairs(Switch(name).rows) do
            if (Where({ row }) == where) then
                return row;
            end
        end
        error("no row " .. name .. " " .. where, 2);
    end

    --- [Add...] on that row as a press on its button opens it: the request the model keeps, handed to the column's
    --- Menu.
    local function SwitchMenuOf(name, where)
        local id = SwitchRow(name, where).id;
        Send({ type = "RequestStorageSwitchMenu", row = id });
        local request = store.model.state.storage.switchMenuRequest;
        assert(request ~= nil and request.key == id, "no menu was asked for on " .. id);
        return SwitchesOf().list.Menu(request);
    end

    local function LayerIn(menu, layerID)
        for _, layer in ipairs(menu.layers) do
            if (layer.layerID == layerID) then
                return layer;
            end
        end
        error("the menu has no layer " .. layerID, 2);
    end

    local function At(name, layerID)
        local key = layerID ~= 1 and DebindPrivate.GetSwitchLayerKey(layerID) or nil;
        local mode, resetValue, expr = DebindPrivate.GetSwitchAnswerAt(name, key);
        return tostring(mode) .. "/" .. tostring(resetValue) .. "/" .. tostring(expr);
    end

    local function LayerLabel(layerID)
        return DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(layerID));
    end

    test("[Add...] lists the layers the Switches panel does, the one deciding here marked, and a layer holding the row by value marked the same", function()
        LoadSwitches();
        -- A row that moved between answers keeps the fields of the one it left, which the one it is on does not read:
        -- ignore reads neither, the manual answer no expression.
        DebindPrivate.db.global.switches.account[CLASS][2] = { ["$burst"] = { mode = MODES.IGNORE, resetValue = true } };
        DebindPrivate.db.global.switches.account[CLASS][1]["$burst"].expr = "[combat]";
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local menu = SwitchMenuOf("$burst", "account:" .. CLASS .. ":1");
            local ids, want = {}, {};
            for i, layer in ipairs(menu.layers) do
                ids[i] = layer.layerID .. ":" .. layer.tab .. ":" .. layer.side;
            end
            for i, place in ipairs(Switches.WritableLayers()) do
                want[i] = place.layerID .. ":" .. place.tab .. ":" .. place.side;
            end
            check(table.concat(ids, " ") == table.concat(want, " ") and ids[1] == "1:1:1",
                "the layers: " .. table.concat(ids, " ") .. ", not " .. table.concat(want, " "));
            local winner = Switches.WinningLayerID("$burst");
            for _, layer in ipairs(menu.layers) do
                check(layer.winner == (layer.layerID == winner), "layer " .. layer.layerID .. " winner " .. tostring(layer.winner));
                check(layer.reason == nil, "a switch I have cannot be had on " .. layer.layerID);
            end
            -- Off on my first specialization as in the snapshot's row, and on at my root where the row is off.
            check(LayerIn(menu, CLASS1).same and not LayerIn(menu, 1).same and not LayerIn(menu, CLASS2).same,
                "the same: " .. tostring(LayerIn(menu, CLASS1).same) .. ", " .. tostring(LayerIn(menu, 1).same));
            -- Ignore at my second, whoever's the row: the snapshot's own cell and the alt's.
            check(LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":2"), CLASS2).same,
                "an ignore row against my ignore row with a starting value left on it");
            check(LayerIn(SwitchMenuOf("$burst", ALT .. ":" .. CLASS .. ":0"), CLASS2).same, "the alt's row against mine");
            check(menu.viewExpr.reason == L["STORAGE_MENU_NOT_EXPR"], "a row of no expression offers one: " .. tostring(menu.viewExpr.reason));
        end);
    end);

    -- One row against one layer, asked through both doors: the menu's mark, and the core's answer at the row's own
    -- address. `says` is what a row does, so two rows are the same answer where theirs match.
    test("the menu's same as now and the core's HoldsStoreSwitchRow agree on a row under every answer", function()
        local rows = {
            { says = "starts on", mode = MODES.MANUAL, resetValue = true },
            { says = "starts on", resetValue = true },
            { says = "starts on", mode = MODES.MANUAL, resetValue = true, expr = "[combat]" },
            { says = "starts off", mode = MODES.MANUAL, resetValue = false },
            { says = "as I left it", mode = MODES.MANUAL },
            { says = "ignored", mode = MODES.IGNORE },
            { says = "ignored", mode = MODES.IGNORE, resetValue = true, expr = "[combat]" },
            { says = "combat", mode = MODES.EXPR, expr = "[combat]" },
            { says = "combat", mode = MODES.EXPR, resetValue = true, expr = "[combat]" },
            { says = "stealth", mode = MODES.EXPR, expr = "[stealth]" },
        };
        local where = "account:" .. CLASS .. ":1";
        LoadSwitches();
        local cell = DebindPrivate.db.global.switches.account[CLASS][1];
        Start();
        WithInputs(function()
            for i, theirs in ipairs(rows) do
                PickSwitchSnapshot(function(payload)
                    payload.switches.account[CLASS][1]["$burst"] = { mode = theirs.mode, resetValue = theirs.resetValue, expr = theirs.expr };
                end);
                OnSwitches();
                local function Ask(mine, want)
                    local same = LayerIn(SwitchMenuOf("$burst", where), CLASS1).same;
                    local held = DebindUI.Core.HoldsStoreSwitchRow(SwitchRow("$burst", where));
                    check(same == want and held == want, "row " .. i .. " against " .. mine .. ": the menu says " .. tostring(same)
                        .. ", the core " .. tostring(held));
                end
                for j, mine in ipairs(rows) do
                    cell["$burst"] = { mode = mine.mode, resetValue = mine.resetValue, expr = mine.expr };
                    Ask("mine " .. j, mine.says == theirs.says);
                end
                cell["$burst"] = nil;
                Ask("no row", false);
            end
        end);
    end);

    test("[Add...] on a switch I lack marks no layer and gives every one the reason it cannot be had", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local menu = SwitchMenuOf("$fresh", "account:" .. CLASS .. ":0");
            for _, layer in ipairs(menu.layers) do
                check(not layer.same and not layer.winner, "layer " .. layer.layerID .. " is marked");
                check(layer.reason == L["STORAGE_SWITCH_ADD_NEEDS_SWITCH"], "layer " .. layer.layerID .. " says " .. tostring(layer.reason));
            end
        end);
    end);

    test("a layer picked takes the row and says so in chat, one of a switch I lack writes and says nothing, and a switch made stops its header saying it is new", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            check(Switch("$fresh").isNew and not Switch("$burst").isNew, "the headers' isNew");
            local lines = Said(function()
                Send(LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":2"), CLASS1).command);
            end);
            check(At("$burst", CLASS1) == MODES.IGNORE .. "/nil/nil", "the layer holds " .. At("$burst", CLASS1));
            check(#lines == 1 and lines[1].text == string.format(L["STORAGE_SWITCH_SET_OVER"], "$burst", LayerLabel(CLASS1),
                DebindUI.ActionText.DescribeSwitchRow(MODES.MANUAL, false)), "said: " .. tostring(lines[1] and lines[1].text));
            lines = Said(function()
                Send(LayerIn(SwitchMenuOf("$fresh", "account:" .. CLASS .. ":0"), CLASS2).command);
            end);
            check(#lines == 0, "said: " .. tostring(lines[1] and lines[1].text));
            check(DebindPrivate.Switches["$fresh"] == nil and Switch("$fresh").isNew, "one row made the switch");
            DebindPrivate.CreateSwitch("$fresh");
            store:Flush();
            check(not Switch("$fresh").isNew, "the header of the switch made still says it is new");
        end);
    end);

    -- A menu stays open while a write that needs no click in the panel moves the revision or the pick.
    test("a command of [Add...] made at an older revision or for another pick writes nothing, and one with no revision or to a layer it never offers raises", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            local entry = PickSwitchSnapshot();
            OnSwitches();
            local stale = LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":2"), CLASS2).command;
            DebindStorage.CreateAccountEntry();
            store:Flush();
            local lines = Said(function()
                Send(stale);
            end);
            check(At("$burst", CLASS2) == "nil/nil/nil" and #lines == 0, "a command at an older revision wrote " .. At("$burst", CLASS2));

            local other = LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":2"), CLASS2).command;
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Send(other);
            check(At("$burst", CLASS2) == "nil/nil/nil", "a command for another pick wrote " .. At("$burst", CLASS2));

            Send({ type = "PickStorageRow", item = entry.id });
            local good = LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":2"), CLASS2).command;
            local ok, err = pcall(Send, { type = "AddStoreSwitchRow", row = good.row, layer = 99, source = good.source, revision = good.revision });
            check(not ok and tostring(err):find("which is no layer a row is written at", 1, true), "a layer no list offers: " .. tostring(err));
            -- A store whose flush raised keeps the command; the next check stands on a store of its own.
            Start();
            Send({ type = "PickStorageRow", item = entry.id });
            ok, err = pcall(Send, { type = "AddStoreSwitchRow", row = good.row, layer = CLASS2, source = good.source });
            check(not ok and tostring(err):find("which is no revision", 1, true), "a command with no revision: " .. tostring(err));
            check(At("$burst", CLASS2) == "nil/nil/nil", "a refused command wrote");
        end);
    end);

    test("a press on [Add...] is withdrawn by a pick, by a write that moves the revision, and with the window; a row not stood asks for none", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            local entry = PickSwitchSnapshot();
            OnSwitches();
            Send({ type = "RequestStorageSwitchMenu", row = "no|such#row" });
            check(store.model.state.storage.switchMenuRequest == nil, "a row the column does not stand asked for a menu");
            SwitchMenuOf("$burst", "account:" .. CLASS .. ":2");
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(store.model.state.storage.switchMenuRequest == nil, "the request stands over another pick");
            SwitchMenuOf("$burst", "account:nil:0");
            DebindPrivate.SetSwitchAnswer("$burst", nil, MODES.MANUAL, false);
            store:Flush();
            check(store.model.state.storage.switchMenuRequest == nil, "the request stands over the live row a write moved");
            Send({ type = "PickStorageRow", item = entry.id });
            SwitchMenuOf("$burst", "account:nil:0");
            Send({ type = "ToggleWindow" });
            check(store.model.state.storage.switchMenuRequest == nil, "the request stands after the window closed");
        end);
    end);

    test("\"View macro conditional\" shows the row's expression as a macro's text is shown, and a row of another answer shows nothing", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot(function(payload)
                payload.switches.account[CLASS][2]["$burst"] = { mode = MODES.EXPR, expr = "[stealth]" };
                payload.switches.account[CLASS][1]["$burst"] = { mode = MODES.MANUAL, resetValue = false, expr = "[combat]" };
            end);
            OnSwitches();
            local off = SwitchMenuOf("$burst", "account:" .. CLASS .. ":1").viewExpr;
            check(off.reason == L["STORAGE_MENU_NOT_EXPR"], "a row whose expression decides nothing offers it");
            Send(off.command);
            check(not CopyView().shown, "a row of another answer showed its expression");
            local menu = SwitchMenuOf("$burst", "account:" .. CLASS .. ":2");
            check(menu.viewExpr.reason == nil, "an expression row's item is grey: " .. tostring(menu.viewExpr.reason));
            Send(menu.viewExpr.command);
            local view = CopyView();
            check(view.shown and view.text == "[stealth]" and view.title == L["STORAGE_SWITCH_EXPR_TITLE"]
                and view.note == L["STORAGE_MACRO_TEXT_NOT_SAVED"], "the window: " .. tostring(view.text));
        end);
    end);

    test("switching tabs leaves the add window and a share code standing", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            Encoding(function()
                Send({ type = "CreateStoreShareCode" });
            end);
            Send({ type = "OpenStorageAdd" });
            local add, copy = store.model.state.add.source, store.model.state.copy.opened;
            check(add ~= nil and copy ~= nil, "the add window or the share code did not open");
            local ticked = TickedCount();
            OnSwitches();
            Send({ type = "PickStoragePreviewTab", tab = "actions" });
            check(store.model.state.add.source == add and store.model.state.copy.opened == copy, "a tab switch closed a window");
            check(TickedCount() == ticked, "a tab switch moved the ticks");
        end);
    end);

    ---------------------------------------------------------------------------
    -- A switch I lack, whole (artifact rules 2 to 3), and what a write does to a layer (rules 4 and 5)
    ---------------------------------------------------------------------------

    --- `$fresh` calling a switch I have, one nobody has and one that comes along with no root of its own, and holding a
    --- row past this class's specializations.
    local function Calling(payload)
        payload.switches.account[CLASS][0]["$fresh"] = { mode = MODES.EXPR, expr = "[$burst,$gone,$other]" };
        payload.switches.account[CLASS][1]["$other"] = { mode = MODES.MANUAL, resetValue = true };
        payload.switches.account.MAGE = { [4] = { ["$fresh"] = { mode = MODES.IGNORE } } };
    end

    local function AskWhole(name)
        Send({ type = "RequestStorageSwitchWhole", name = name });
        return Popup().switchPlan;
    end

    local function Accept()
        Send({ type = "AnswerPopup", id = Popup().id, answer = DebindUI.StaticPopup.ACCEPT });
    end

    test("the button of a switch I lack asks over the core's plan, and the yes writes that plan and says what came", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot(Calling);
            OnSwitches();
            local asked = AskWhole("$fresh");
            check(Popup().kind == "addStoreSwitch" and asked.name == "$fresh", "the question: " .. tostring(Popup().kind));
            local plan = asked.plan;
            check(table.concat(plan.names, " ") == "$fresh $other" and table.concat(plan.mine, " ") == "$burst"
                and table.concat(plan.absent, " ") == "$gone" and table.concat(plan.defaults, " ") == "$other",
                "the plan's names: " .. table.concat(plan.names, " "));
            check(plan.rows == 3 and plan.skipped == 1, "the plan counts " .. plan.rows .. " and " .. plan.skipped);
            check(DebindPrivate.Switches["$fresh"] == nil, "asking wrote");
            local lines = Said(Accept);
            check(Popup().kind == nil, "the question stands");
            check(DebindPrivate.Switches["$fresh"] ~= nil and DebindPrivate.Switches["$other"] ~= nil, "the switches were not made");
            check(At("$fresh", CLASS1) == "nil/nil/nil" and At("$other", CLASS1) == MODES.MANUAL .. "/true/nil",
                "the rows: " .. At("$fresh", CLASS1) .. ", " .. At("$other", CLASS1));
            check(#lines == 1 and lines[1].text == string.format(L["STORAGE_SWITCH_WHOLE_DONE"], "$fresh" .. LIST_DELIMITER .. "$other",
                string.format(L["COUNT_SWITCH_SETTINGS"], 3)), "said: " .. tostring(lines[1] and lines[1].text));
            check(not Switch("$fresh").isNew, "the header still says it is new");
        end);
    end);

    test("the button of a switch I have asks nothing, and a no writes nothing", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            AskWhole("$burst");
            check(Popup().kind == nil, "a switch I have was asked about");
            AskWhole("$nosuch");
            check(Popup().kind == nil, "a name the pick does not have was asked about");
            AskWhole("$fresh");
            local lines = Said(function()
                Send({ type = "ClosePopup", id = Popup().id });
            end);
            check(DebindPrivate.Switches["$fresh"] == nil and #lines == 0, "a no wrote");
        end);
    end);

    test("a profile that moved under the question is asked again with the new plan, and nothing is written until that one is answered", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot(Calling);
            OnSwitches();
            AskWhole("$fresh");
            local first = Popup().id;
            DebindPrivate.CreateSwitch("$gone");
            store:Flush();
            check(Popup().id == first, "the question was taken down by a write to the profile");
            local lines = Said(Accept);
            local asked = Popup().switchPlan;
            check(Popup().kind == "addStoreSwitch" and Popup().id ~= first, "not asked again: " .. tostring(Popup().kind));
            check(table.concat(asked.plan.mine, " ") == "$burst $gone" and #asked.plan.absent == 0, "the plan is the old one");
            check(DebindPrivate.Switches["$fresh"] == nil and #lines == 0, "a plan the reader did not see was written");
            Accept();
            check(DebindPrivate.Switches["$fresh"] ~= nil, "the second yes wrote nothing");
        end);
    end);

    test("a switch made by hand under the question closes it without a word", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            AskWhole("$fresh");
            DebindPrivate.CreateSwitch("$fresh");
            store:Flush();
            local lines = Said(Accept);
            check(Popup().kind == nil and #lines == 0, "the question: " .. tostring(Popup().kind));
            check(At("$fresh", 1) == MODES.MANUAL .. "/nil/nil", "my new switch was written over: " .. At("$fresh", 1));
        end);
    end);

    test("the question over a switch goes with its pick, its revision and its panel", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            local entry = PickSwitchSnapshot();
            OnSwitches();
            AskWhole("$fresh");
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(Popup().kind == nil, "the question stands over another pick");
            Send({ type = "PickStorageRow", item = entry.id });
            AskWhole("$fresh");
            DebindStorage.CreateAccountEntry();
            store:Flush();
            check(Popup().kind == nil, "the question stands over a revision past its plan's");
            AskWhole("$fresh");
            DebindStorage.DeleteEntry(entry.id);
            store:Flush();
            check(Popup().kind == nil, "the question stands over a deleted snapshot");
            PickSwitchSnapshot();
            AskWhole("$fresh");
            Send({ type = "SelectPanel", panel = "overview" });
            check(Popup().kind == nil, "the question stands over another panel");
        end);
    end);

    test("[Add...] on a switch I have says for each layer what it holds, or that it holds nothing", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local menu = SwitchMenuOf("$burst", "account:" .. CLASS .. ":1");
            local root, same, empty = LayerIn(menu, 1), LayerIn(menu, CLASS1), LayerIn(menu, CLASS2);
            check(root.holds and root.holds.mode == MODES.MANUAL and root.holds.resetValue == true and not root.fills,
                "the root's row");
            check(same.same and not same.holds and not same.fills, "the layer holding the row");
            check(empty.fills and not empty.holds and not empty.same, "the empty layer");
            for _, layer in ipairs(SwitchMenuOf("$fresh", "account:" .. CLASS .. ":0").layers) do
                check(not layer.holds and not layer.fills, "a switch I lack is marked at " .. layer.layerID);
            end
        end);
    end);

    test("the line after a row is written says what the layer held, where it held anything", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local lines = Said(function()
                Send(LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":1"), 1).command);
            end);
            local held = DebindUI.ActionText.DescribeSwitchRow(MODES.MANUAL, true);
            check(#lines == 1 and lines[1].text == string.format(L["STORAGE_SWITCH_SET_OVER"], "$burst", LayerLabel(1), held),
                "over: " .. tostring(lines[1] and lines[1].text));
            lines = Said(function()
                Send(LayerIn(SwitchMenuOf("$burst", "account:" .. CLASS .. ":1"), CLASS2).command);
            end);
            check(#lines == 1 and lines[1].text == string.format(L["STORAGE_SWITCH_SET"], "$burst", LayerLabel(CLASS2)),
                "filled: " .. tostring(lines[1] and lines[1].text));
        end);
    end);

    test("a row my profile holds alike at its own address is marked, as the profile stands at each draw, and no row of the live one is", function()
        LoadSwitches();
        Start();
        WithInputs(function()
            PickSwitchSnapshot();
            OnSwitches();
            local function Held()
                local parts = {};
                for i, row in ipairs(Switch("$burst").rows) do
                    parts[i] = row.held and "1" or "0";
                end
                return table.concat(parts);
            end
            check(Held() == "0100", "the marks: " .. Held());
            DebindPrivate.SetSwitchAnswer("$burst", nil, MODES.MANUAL, false);
            store:Flush();
            check(Held() == "1100", "after my root moved: " .. Held());
            Send({ type = "PickStorageRow", item = Storage.LIVE });
            check(not Held():find("1"), "the live row's rows are marked: " .. Held());
        end);
    end);

    return T;
end
