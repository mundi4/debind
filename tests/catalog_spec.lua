-- The catalog window's model (`DebindUI/Model/Catalog.lua`): when it opens and closes, which tab it shows, what
-- the search and the filters leave, the groups and their folding, what a press on a row writes, and when its
-- entries are built again. The entries come from fake sources the cases set, so nothing here depends on a
-- client: what the real sources build is `catalogsources_spec`. It is driven the way the frames drive it, by
-- commands to a store; the core is the real one.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Catalog, Sources = DebindUI.Catalog, DebindUI.CatalogSources;
    local Views = DebindUI.Views;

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

    local ME = "Player-1-CATALOG";
    _G.UnitGUID = function() return ME; end

    local function Load(first)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        DebindUI.GetUIVars().catalog = nil;
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    --- One entry the way a source builds it: the lower-cased copies the search reads are filled in.
    local function Entry(name, fields)
        local entry = fields or {};
        entry.type = entry.type or Constants.SPELL;
        entry.value = entry.value or name;
        entry.name = name;
        entry.icon = entry.icon or 1;
        entry.searchName = name:lower();
        entry.searchSubName = entry.subName and entry.subName:lower() or nil;
        return entry;
    end

    --- What each tab builds and how often: `builds[key]` counts the calls. Put back by `Restore`.
    local saved, builds = {}, {};
    local function Fake(key, makeEntries, extra)
        local def = Sources.byKey[key];
        saved[key] = saved[key] or { Build = def.Build, IsAvailable = def.IsAvailable };
        builds[key] = 0;
        def.Build = function(entries)
            builds[key] = builds[key] + 1;
            for _, entry in ipairs(makeEntries()) do
                entries[#entries + 1] = entry;
            end
        end;
        if (extra and extra.IsAvailable ~= nil) then
            def.IsAvailable = extra.IsAvailable or nil;
        end
    end

    local function Restore()
        for key, original in pairs(saved) do
            Sources.byKey[key].Build = original.Build;
            Sources.byKey[key].IsAvailable = original.IsAvailable;
        end
        saved = {};
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Start()
        store = DebindUI.NewStore();
        -- What the catalog frame is: subscribed to the view while the window is up, so the flush draws it.
        store:Subscribe("viewer", Views.Catalog.nodes, function(model)
            Views.Catalog.View(model);
        end);
        Send({ type = "ToggleWindow" });
    end

    local function Node()
        return store.model.state.catalog;
    end

    local function IsOpen()
        return Node().mode ~= nil;
    end

    local function View()
        return Views.Catalog.View(store.model);
    end

    --- The names of the rows in the list now: headings in brackets.
    local function Rows()
        local out = {};
        for i, elementData in ipairs(store.model.catalogList(store.model).elements) do
            out[i] = elementData.kind == "header" and ("[" .. elementData.group .. "]") or elementData.item.name;
        end
        return table.concat(out, ",");
    end

    local function Names(list)
        local out = {};
        for i = 1, #list do
            out[i] = list[i].name;
        end
        return table.concat(out, ",");
    end

    local function CountingCreate(fn)
        local Core = DebindUI.Core;
        local original = Core.CreateAction;
        local writes = 0;
        Core.CreateAction = function(...)
            writes = writes + 1;
            return original(...);
        end;
        local ok, err = pcall(fn);
        Core.CreateAction = original;
        if (not ok) then
            error(err, 0);
        end
        return writes;
    end

    --- New tables each call, as a source builds new ones each time: an entry of the build before must not
    --- be the same table as the one of the build after.
    local function Mage()
        return {
            Entry("Fireball", { group = "Fire" }),
            Entry("Frostbolt", { group = "Frost", subName = "Rank 2" }),
            Entry("Ice Block", { group = "Frost", isOffSpec = true }),
            Entry("Arcane Blast (Instant)", { group = "Arcane" }),
        };
    end
    local MAGE = Mage();

    ---------------------------------------------------------------------------
    -- The filter on its own
    ---------------------------------------------------------------------------

    test("the defaults: another specialization's spells come in, favourites only is off", function()
        check(Catalog.FILTERS.offSpec.default == true, "offSpec default " .. tostring(Catalog.FILTERS.offSpec.default));
        check(Catalog.FILTERS.favorites.default == false, "favorites default " .. tostring(Catalog.FILTERS.favorites.default));
        check(Names(Catalog.Filter(MAGE, "", true, false)) == "Fireball,Frostbolt,Ice Block,Arcane Blast (Instant)", "the order");
    end);

    test("with the off-spec filter off, another specialization's spells are left out", function()
        check(Names(Catalog.Filter(MAGE, "", false, false)) == "Fireball,Frostbolt,Arcane Blast (Instant)", "off");
    end);

    test("the search finds a part of the name or of the subtitle", function()
        check(Names(Catalog.Filter(MAGE, "bol", true, false)) == "Frostbolt", "name");
        check(Names(Catalog.Filter(MAGE, "rank 2", true, false)) == "Frostbolt", "subtitle");
    end);

    -- A pattern would make "(in" an unfinished capture and "." any letter.
    test("the search is a plain find, not a pattern", function()
        check(Names(Catalog.Filter(MAGE, "(in", true, false)) == "Arcane Blast (Instant)", "(in");
        check(#Catalog.Filter(MAGE, ".", true, false) == 0, ". matched");
    end);

    test("the search and the filter hold together", function()
        check(Names(Catalog.Filter(MAGE, "ice", true, false)) == "Ice Block", "on");
        check(#Catalog.Filter(MAGE, "ice", false, false) == 0, "off");
    end);

    -- Only `false` is turned away: an entry with no favourite state is nil, and the option set on the
    -- Collections tab must not empty the Spells tab.
    test("favourites only turns away what is marked not a favourite and leaves what has no such mark", function()
        local list = { Entry("Mount A", { isFavorite = true }), Entry("Mount B", { isFavorite = false }), Entry("Spell") };
        check(Names(Catalog.Filter(list, "", true, true)) == "Mount A,Spell", Names(Catalog.Filter(list, "", true, true)));
    end);

    test("an add row stands only with no search", function()
        local list = { Entry("Spell"), { isAddRow = true, name = "Add", searchName = "add" } };
        check(#Catalog.Filter(list, "", true, false) == 2, "without a search");
        check(#Catalog.Filter(list, "spell", true, false) == 1, "with one");
    end);

    ---------------------------------------------------------------------------
    -- Opening and closing
    ---------------------------------------------------------------------------

    test("the [+] opens it and the next press closes it", function()
        Load();
        Start();
        check(not IsOpen(), "open before the press");
        Send({ type = "ToggleCatalog" });
        check(Node().mode == "add", "mode " .. tostring(Node().mode));
        Send({ type = "ToggleCatalog" });
        check(not IsOpen(), "still open");
    end);

    test("closing the window takes the search with it, and the main window closing closes the catalog", function()
        Load();
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogSearch", text = "fire" });
        check(Node().searchText == "fire", "search not kept");
        Send({ type = "CloseCatalog" });
        check(not IsOpen() and Node().searchText == nil, "the search outlived the window");
        Send({ type = "ToggleCatalog" });
        Send({ type = "CloseWindow" });
        check(not IsOpen(), "the main window closed and the catalog stood");
    end);

    test("ESC closes the catalog before the main window, and the macro window before the catalog", function()
        local stored = Load({ { type = Constants.MACROTEXT, value = "/cast A", key = "F1", seq = 1 } });
        Start();
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[1]) } });
        Send({ type = "ToggleCatalog" });
        Send({ type = "OpenEditMacro" });
        check(store.model.state.editMacro.view ~= nil and IsOpen(), "setup");
        Send({ type = "Escape" });
        check(store.model.state.editMacro.view == nil and IsOpen(), "the macro window did not go first");
        Send({ type = "Escape" });
        check(not IsOpen() and store.model.state.window.open, "the catalog did not go before the main window");
        Send({ type = "Escape" });
        check(not store.model.state.window.open, "the main window stood");
    end);

    ---------------------------------------------------------------------------
    -- Tabs
    ---------------------------------------------------------------------------

    test("a tab that is no tab is a defect, and a press on one switches the tab", function()
        Load();
        Start();
        Send({ type = "ToggleCatalog" });
        local ok = pcall(function() Send({ type = "CatalogTab", tab = "nonsense" }); end);
        check(not ok, "a tab that does not exist was taken");
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogTab", tab = "item" });
        check(Node().tab == "item" and View().activeTab == "item", "not on the items tab");
    end);

    test("the tabs are the registered ones in order, and one that is unavailable is not offered and not shown", function()
        Load();
        Fake("spell", Mage);
        Fake("macro", function() return { Entry("M", { group = "G" }) }; end, { IsAvailable = function() return false; end });
        Start();
        Send({ type = "ToggleCatalog" });
        local keys = {};
        for i, tab in ipairs(View().tabs) do
            keys[i] = tab.key;
        end
        check(table.concat(keys, ",") == "spell,item,collectible,command,special", table.concat(keys, ","));
        Send({ type = "CatalogTab", tab = "macro" });
        check(Node().tab == "macro" and View().activeTab == "spell", "an unavailable tab was shown: " .. View().activeTab);
        Sources.byKey.macro.IsAvailable = function() return true; end;
        Send({ type = "CatalogSourceChanged", source = "macro" });
        check(View().activeTab == "macro", "the tab did not come back with its macros");
        Restore();
    end);

    ---------------------------------------------------------------------------
    -- When the entries are built
    ---------------------------------------------------------------------------

    test("a tab is built when first shown, and not again by going back to it", function()
        Load();
        Fake("spell", Mage);
        Fake("item", function() return { Entry("Potion", { group = "Bag" }) }; end);
        Start();
        Send({ type = "ToggleCatalog" });
        check(builds.spell == 1 and builds.item == 0, "built: " .. builds.spell .. "/" .. builds.item);
        Send({ type = "CatalogTab", tab = "item" });
        Send({ type = "CatalogTab", tab = "spell" });
        Send({ type = "CatalogTab", tab = "item" });
        check(builds.spell == 1 and builds.item == 1, "built: " .. builds.spell .. "/" .. builds.item);
        Restore();
    end);

    test("a source that changed rebuilds its own tab only, the next time it is shown", function()
        Load();
        Fake("spell", Mage);
        Fake("item", function() return { Entry("Potion", { group = "Bag" }) }; end);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogTab", tab = "item" });
        Send({ type = "CatalogSourceChanged", source = "item" });
        check(builds.item == 2 and builds.spell == 1, "built: " .. builds.spell .. "/" .. builds.item);
        Send({ type = "CatalogSourceChanged", source = "collectible" });
        Send({ type = "CatalogSourceChanged", source = "spellbook" });
        check(builds.item == 2 and builds.spell == 1, "an event of another source built a tab that was not shown");
        Send({ type = "CatalogTab", tab = "spell" });
        check(builds.spell == 2, "the spellbook's event did not reach the Spells tab: " .. builds.spell);
        local ok = pcall(function() Send({ type = "CatalogSourceChanged", source = "mounts" }); end);
        check(not ok, "a source that does not exist was taken");
        Restore();
    end);

    -- The game's events are listened to only while the window is up, so what moved while it was down is not
    -- known: opening it builds the tab it shows again.
    test("opening the window builds the tab again, since the events were not heard while it was down", function()
        Load();
        Fake("spell", function() return Mage(); end);
        Start();
        Send({ type = "ToggleCatalog" });
        check(builds.spell == 1, "built: " .. builds.spell);
        Send({ type = "ToggleCatalog" });
        Send({ type = "ToggleCatalog" });
        check(builds.spell == 2, "reopened, built: " .. builds.spell);
        Restore();
    end);

    test("a write the reader makes builds no tab again", function()
        Load();
        Fake("spell", Mage);
        Start();
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            Send({ type = "ToggleCatalog" });
            Send({ type = "AddFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
            check(store.model.state.inputs.profile > 0, "setup: the write did not reach the model as a profile move");
            check(builds.spell == 1, "adding built the tab again: " .. builds.spell);
        end);
        DebindUI.Inputs.Stop(DebindUI.Core);
        Restore();
        check(ok, tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- The list
    ---------------------------------------------------------------------------

    test("the list is grouped in the order each group first appeared, an interleaved group under its first heading", function()
        Load();
        Fake("spell", function()
            return { Entry("a1", { group = "A" }), Entry("b1", { group = "B" }), Entry("a2", { group = "A" }) };
        end);
        Start();
        Send({ type = "ToggleCatalog" });
        check(Rows() == "[A],a1,a2,[B],b1", Rows());
        Restore();
    end);

    test("the search and the off-spec filter narrow the list and take the heading of a group left empty", function()
        Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        check(Rows() == "[Fire],Fireball,[Frost],Frostbolt,Ice Block,[Arcane],Arcane Blast (Instant)", Rows());
        Send({ type = "CatalogSearch", text = "  ICE " });
        check(Rows() == "[Frost],Ice Block", Rows());
        Send({ type = "CatalogFilter", name = "offSpec", checked = false });
        check(Rows() == "", Rows());
        check(View().emptyText == DebindUI.Core.L["SPELL_PICKER_NO_MATCH"], "the empty list says " .. tostring(View().emptyText));
        Restore();
    end);

    test("a folded group is its heading alone, and a search does not open it", function()
        Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "ToggleCatalogGroup", group = "Frost" });
        check(Rows() == "[Fire],Fireball,[Frost],[Arcane],Arcane Blast (Instant)", Rows());
        Send({ type = "CatalogSearch", text = "ice" });
        check(Rows() == "[Frost]" and View().emptyText == nil, "a search opened the group: " .. Rows());
        Send({ type = "ToggleCatalogGroup", group = "Frost" });
        check(Rows() == "[Frost],Ice Block", Rows());
        Restore();
    end);

    -- A source lists entries and no groups: the page rides on them, and a search that leaves some of a group
    -- leaves the heading the page its entries name (the entries of a group all name the same one).
    test("a heading leads to the page its group's entries name, whatever a search leaves of the group", function()
        Load();
        Fake("spell", function()
            return {
                Entry("Aaa", { group = "Special", helpPage = "switches" }),
                Entry("Bbb", { group = "Special", helpPage = "switches" }),
                Entry("Other", { group = "Other" }),
            };
        end);
        Start();
        Send({ type = "ToggleCatalog" });
        local function Pages()
            local pages = {};
            for _, elementData in ipairs(store.model.catalogList(store.model).elements) do
                if (elementData.kind == "header") then
                    pages[elementData.group] = View().Row(elementData).helpPage;
                end
            end
            return pages;
        end
        local pages = Pages();
        check(pages.Special == "switches" and pages.Other == nil, "Special: " .. tostring(pages.Special) .. ", Other: " .. tostring(pages.Other));
        Send({ type = "CatalogSearch", text = "bbb" });
        check(Pages().Special == "switches", "a search that left one entry changed the heading's page to " .. tostring(Pages().Special));
        Restore();
    end);

    test("folding is a tab's own, and a heading the list does not hold is no press", function()
        Load();
        Fake("spell", Mage);
        Fake("item", function() return { Entry("Potion", { group = "Frost" }) }; end);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "ToggleCatalogGroup", group = "Frost" });
        Send({ type = "CatalogTab", tab = "item" });
        check(Rows() == "[Frost],Potion", "another tab's group was folded: " .. Rows());
        local before = Node().collapsed;
        Send({ type = "ToggleCatalogGroup", group = "Nothing" });
        check(Node().collapsed == before, "a heading that is not there changed the folds");
        Restore();
    end);

    test("an empty tab says what fills it, and a search that finds nothing says so instead", function()
        Load();
        Fake("collectible", function() return {}; end);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogTab", tab = "collectible" });
        check(View().emptyText == Sources.byKey.collectible.EmptyText() and View().emptyText ~= nil, "the tab's own text");
        Send({ type = "CatalogSearch", text = "x" });
        check(View().emptyText == DebindUI.Core.L["SPELL_PICKER_NO_MATCH"], "the search's text");
        Restore();
    end);

    test("each tab lists the filters that mean something there, and the reset puts them back", function()
        Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        check(#View().filters == 1 and View().filters[1].name == "offSpec" and View().filtersAreDefault, "the Spells tab's filters");
        Send({ type = "CatalogFilter", name = "offSpec", checked = false });
        check(not View().filtersAreDefault and not View().filters[1].checked, "not changed");
        Send({ type = "ResetCatalogFilters" });
        check(View().filtersAreDefault and Node().offSpec == true, "not reset");
        Send({ type = "CatalogTab", tab = "item" });
        check(#View().filters == 0, "the Items tab has a filter");
        Restore();
    end);

    -- A second Start is a second session: a new model over the saved variables the first one left.
    test("the ticks of the filters come back in the next session", function()
        Load();
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogFilter", name = "offSpec", checked = false });
        Send({ type = "CatalogFilter", name = "favorites", checked = true });
        Start();
        check(Node().offSpec == false and Node().favoritesOnly == true,
            "came back as " .. tostring(Node().offSpec) .. ", " .. tostring(Node().favoritesOnly));
    end);

    test("a reset is remembered, for the filters of the tab it was made on", function()
        Load();
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "CatalogFilter", name = "offSpec", checked = false });
        Send({ type = "CatalogFilter", name = "favorites", checked = true });
        Send({ type = "ResetCatalogFilters" });
        Start();
        check(Node().offSpec == true and Node().favoritesOnly == true,
            "came back as " .. tostring(Node().offSpec) .. ", " .. tostring(Node().favoritesOnly));
    end);

    test("a saved filter of another shape is read as nothing saved, and written over", function()
        Load();
        DebindUI.GetUIVars().catalog = { filters = { offSpec = "no", favoritesOnly = true } };
        Start();
        check(Node().offSpec == true and Node().favoritesOnly == true,
            "one broken value: " .. tostring(Node().offSpec) .. ", " .. tostring(Node().favoritesOnly));
        for _, broken in ipairs({ "junk", { filters = "junk" } }) do
            DebindUI.GetUIVars().catalog = broken;
            Start();
            check(Node().offSpec == true and Node().favoritesOnly == false, "a broken table was read");
            Send({ type = "ToggleCatalog" });
            Send({ type = "CatalogFilter", name = "favorites", checked = true });
            Start();
            check(Node().favoritesOnly == true, "a tick was not written over a broken table");
        end
    end);

    ---------------------------------------------------------------------------
    -- Adding
    ---------------------------------------------------------------------------

    test("a row adds one action with no key to the layer on screen, picks it, shows its row, and the window stays", function()
        local stored = Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        local entry = store.model.catalogList(store.model).elements[2].item;
        local writes = CountingCreate(function()
            Send({ type = "AddFromCatalog", entry = entry });
        end);
        check(writes == 1 and #stored == 1, writes .. " writes, " .. #stored .. " stored");
        check(stored[1].type == Constants.SPELL and stored[1].value == "Fireball" and stored[1].key == nil, "what was stored");
        local overview = store.model.state.overview;
        local picked = DebindUI.Overview.Picked(store.model);
        check(picked.count == 1 and picked.has[DebindPrivate.CopyOfAction(stored[1])], "the new action is not the pick");
        check(overview.layerReveal ~= nil and overview.layerReveal.key == DebindPrivate.CopyOfAction(stored[1]), "its row is not asked for");
        check(IsOpen(), "the window closed");
        Restore();
    end);

    test("a row adds to the layer it is given, and the window goes there", function()
        local stored = Load();
        local other = DebindPrivate.GetProfileLayer(2).actions;
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "AddFromCatalog", entry = store.model.catalogList(store.model).elements[2].item, layerID = 2 });
        check(#stored == 0 and #other == 1, "stored " .. #stored .. " / " .. #other);
        check(store.model.state.overview.layer == 2, "the window stayed on layer " .. store.model.state.overview.layer);
        check(store.model.state.overview.layerReveal ~= nil, "its row is not asked for");
        Restore();
    end);

    test("what is written is the entry and nothing of what the list draws", function()
        local stored = Load();
        Fake("spell", function()
            return { Entry("Growl", { type = Constants.PETACTION, value = "PET_ATTACK", group = "Pet", subName = "x",
                props = { name = "Growl", icon = 5 }, tooltipText = "t", isOffSpec = true }) };
        end);
        Start();
        Send({ type = "ToggleCatalog" });
        Send({ type = "AddFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
        check(stored[1].type == Constants.PETACTION and stored[1].value == "PET_ATTACK" and stored[1].name == "Growl"
            and stored[1].icon == 5, "the pet command: " .. tostring(stored[1].name));
        check(stored[1].subName == nil and stored[1].group == nil and stored[1].tooltipText == nil and stored[1].isOffSpec == nil,
            "a field of the row was stored");
        Restore();
    end);

    -- A menu stays open for seconds, and a rebuild can come between the row it was opened on and its
    -- answer: the thing is added all the same if it is still there, from the build now.
    test("a press on a row of the build before adds the same thing from the build now, and one that is gone adds nothing", function()
        local stored = Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        local old = store.model.catalogList(store.model).elements[2].item;
        Send({ type = "CatalogSourceChanged", source = "spellbook" });
        check(store.model.catalogList(store.model).elements[2].item ~= old, "setup: the build did not make new entries");
        Send({ type = "AddFromCatalog", entry = old });
        check(#stored == 1 and stored[1].value == "Fireball", "a row of the build before was not added");
        Fake("spell", function() return { Entry("Other", { group = "G" }) }; end);
        Send({ type = "CatalogSourceChanged", source = "spellbook" });
        Send({ type = "AddFromCatalog", entry = old });
        check(#stored == 1, "a thing that is gone was added");
        Restore();
    end);

    test("a press while the window is closed writes nothing", function()
        local stored = Load();
        Fake("spell", Mage);
        Start();
        Send({ type = "ToggleCatalog" });
        local entry = store.model.catalogList(store.model).elements[2].item;
        Send({ type = "CloseCatalog" });
        Send({ type = "AddFromCatalog", entry = entry });
        check(#stored == 0, "a closed window added");
        Restore();
    end);

    ---------------------------------------------------------------------------
    -- Spells You Added
    ---------------------------------------------------------------------------

    -- No question: an id is cheap to type again, and nothing made from the row goes with it (v1).
    test("the X of an added spell takes it out of the saved ones and builds the spell tab again, without asking", function()
        Load();
        local vars = DebindUI.GetUIVars();
        local before = vars.userSpells;
        vars.userSpells = { [901] = true, [903] = true };
        Fake("spell", function()
            local out = {};
            for id in pairs(DebindUI.UserSpells()) do
                out[#out + 1] = Entry("S" .. id, { group = "G", value = id, userSpellID = id });
            end
            table.sort(out, function(a, b) return a.value < b.value; end);
            return out;
        end);
        local ok, err = pcall(function()
            Start();
            Send({ type = "ToggleCatalog" });
            check(Rows() == "[G],S901,S903", Rows());
            local view = View();
            check(view.Row(store.model.catalogList(store.model).elements[2]).userSpellID == 901, "the row does not say it is an added spell");
            local built = builds.spell;
            Send({ type = "RemoveUserSpell", spellID = 901 });
            check(Rows() == "[G],S903" and vars.userSpells[901] == nil and vars.userSpells[903] == true, "after the X: " .. Rows());
            check(builds.spell == built + 1, "the tab was built " .. (builds.spell - built) .. " times");
            check(store.model.state.staticPopup.kind == nil, "the X asked");
            Send({ type = "RemoveUserSpell", spellID = 901 });
            check(builds.spell == built + 1, "an id that was not there built the tab again");
            Send({ type = "CloseCatalog" });
            Send({ type = "RemoveUserSpell", spellID = 903 });
            check(vars.userSpells[903] == true, "a closed window removed");
            -- Last: a store that raised is not used again.
            check(not pcall(Send, { type = "RemoveUserSpell", spellID = "903" }), "an id that is no number was taken");
        end);
        vars.userSpells = before;
        Restore();
        check(ok, tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- [New Custom Macro]
    ---------------------------------------------------------------------------

    local function Macro()
        return store.model.state.editMacro;
    end

    local function OpenNew(layerID)
        Send({ type = "OpenNewMacro", layerID = layerID });
    end

    test("[New Custom Macro] opens the name and icon of a macro that does not exist, for the catalog, and writes nothing", function()
        local stored = Load();
        Start();
        OpenNew();
        check(Macro().view == nil, "opened with the catalog closed");
        Send({ type = "ToggleCatalog" });
        OpenNew();
        check(Macro().view == "nameIcon" and Macro().owner == "catalog" and Macro().newIn == 1, "not open on the name and icon for layer 1");
        check(#stored == 0, "something was made before [Save]");
        Send({ type = "EditMacroName", text = "Burst" });
        Send({ type = "OkayEditMacroNameIcon" });
        check(Macro().view == "body" and Macro().draftName == "Burst" and #stored == 0, "[Okay] did not go to the body or wrote");
    end);

    test("[Cancel] and ESC on the first view close the window, and on a view reached by [Change] go back to the body", function()
        local stored = Load();
        Start();
        Send({ type = "ToggleCatalog" });
        OpenNew();
        Send({ type = "CancelEditMacroNameIcon" });
        check(Macro().view == nil and #stored == 0, "[Cancel] left the window up");
        OpenNew();
        Send({ type = "Escape" });
        check(Macro().view == nil and IsOpen(), "ESC closed the catalog and not just the macro window, or left it up");
        OpenNew();
        Send({ type = "EditMacroName", text = "Burst" });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "Escape" });
        check(Macro().view == "body" and Macro().draftName == "Burst", "ESC from [Change] did not go back to the body");
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "CancelEditMacroNameIcon" });
        check(Macro().view == "body", "[Cancel] from [Change] did not go back to the body");
        check(#stored == 0, "something was made");
    end);

    test("[Save] makes the macro in the layer, once, picks it and shows its row; the right click's layer is the one", function()
        local stored = Load();
        local other = DebindPrivate.GetProfileLayer(2).actions;
        Start();
        Send({ type = "ToggleCatalog" });
        OpenNew();
        Send({ type = "EditMacroName", text = "Burst" });
        Send({ type = "EditMacroIcon", icon = 135000 });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "EditMacroBody", text = "/cast A" });
        local writes = CountingCreate(function()
            Send({ type = "SaveEditMacro" });
        end);
        check(writes == 1 and #stored == 1, writes .. " writes, " .. #stored .. " stored");
        check(stored[1].type == Constants.MACROTEXT and stored[1].value == "/cast A" and stored[1].name == "Burst"
            and stored[1].icon == 135000 and stored[1].key == nil, "what was made");
        check(Macro().view == nil and Macro().newIn == nil, "the window or its layer is left");
        local picked = DebindUI.Overview.Picked(store.model);
        check(picked.count == 1 and picked.has[DebindPrivate.CopyOfAction(stored[1])], "not the pick");
        check(store.model.state.overview.layerReveal ~= nil, "its row is not asked for");
        check(IsOpen(), "the catalog closed");
        OpenNew(2);
        Send({ type = "EditMacroName", text = "Other" });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "SaveEditMacro" });
        check(#other == 1 and #stored == 1 and store.model.state.overview.layer == 2, "the layer the right click named was not the one");
    end);

    test("the window of a new macro stands over no selection: the picks and the profile moving leave it up", function()
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 } });
        Start();
        Send({ type = "ToggleCatalog" });
        OpenNew();
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[1]) } });
        check(Macro().view == "nameIcon", "a pick closed it");
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[2]) } });
        check(Macro().view == "nameIcon", "another pick closed it");
        DebindPrivate.UpdateActions({ DebindPrivate.CopyOfAction(stored[1]) });
        Send({ type = "ProfileChanged" });
        check(Macro().view == "nameIcon", "a write elsewhere closed it");
    end);

    test("closing the catalog closes the macro window it opened and not the one the main window opened", function()
        local stored = Load({ { type = Constants.MACROTEXT, value = "/cast A", key = "F1", seq = 1 } });
        Start();
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[1]) } });
        Send({ type = "OpenEditMacro" });
        Send({ type = "ToggleCatalog" });
        Send({ type = "CloseCatalog" });
        check(Macro().view == "body" and Macro().owner == "main", "the main window's macro window went with the catalog");
        Send({ type = "CancelEditMacro" });
        Send({ type = "ToggleCatalog" });
        OpenNew();
        Send({ type = "CloseCatalog" });
        check(Macro().view == nil, "the catalog's own macro window stayed");
    end);

    test("opening the key assign window closes the new macro's window, and its button replaces the macro window the main window opened", function()
        local stored = Load({ { type = Constants.MACROTEXT, value = "/cast A", key = "F1", seq = 1 } });
        Start();
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[1]) } });
        Send({ type = "OpenEditMacro" });
        Send({ type = "ToggleCatalog" });
        OpenNew();
        check(Macro().owner == "catalog" and Macro().newIn == 1, "the main window's macro window was not replaced");
        Send({ type = "OpenKeyAssign" });
        check(Macro().view == nil and store.model.state.keyAssign.open, "the key window did not replace it");
    end);

    -- 64: the window opened by one door and opened again by the other took the second one's mode and kept the
    -- name and icon the first was showing, and [Okay] wrote them where they did not belong.
    test("the window [New Custom Macro] replaces starts with nothing it was showing, and the macro it makes has none of it", function()
        local stored = Load({ { type = Constants.MACROTEXT, value = "/cast A", key = "F1", seq = 1, name = "Old", icon = 135000 } });
        local old = stored[1];
        Start();
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(old) } });
        Send({ type = "OpenEditMacro" });
        Send({ type = "ChangeEditMacroNameIcon" });
        Send({ type = "EditMacroName", text = "Typed" });
        Send({ type = "EditMacroIcon", icon = 136000 });
        Send({ type = "ToggleCatalog" });
        OpenNew();
        check(Macro().name == "" and Macro().icon == nil and Macro().draftName == "" and Macro().draftIcon == nil,
            "the new macro's window opened on " .. tostring(Macro().name) .. ", " .. tostring(Macro().icon) .. ", "
            .. tostring(Macro().draftName) .. ", " .. tostring(Macro().draftIcon));
        Send({ type = "EditMacroName", text = "New" });
        Send({ type = "OkayEditMacroNameIcon" });
        Send({ type = "SaveEditMacro" });
        local made;
        for _, action in ipairs(stored) do
            if (action ~= old) then
                made = action;
            end
        end
        check(#stored == 2 and made.name == "New" and made.icon == nil, "what was made: " .. #stored .. ", " .. tostring(made and made.icon));
    end);

    ---------------------------------------------------------------------------
    -- Replacing
    ---------------------------------------------------------------------------

    local function PickSpells(n)
        local stored = Load({ { type = Constants.SPELL, value = 1, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1 } });
        local copies = {};
        for i = 1, n do
            copies[i] = DebindPrivate.CopyOfAction(stored[i]);
        end
        Fake("spell", Mage);
        Start();
        Send({ type = "PickActions", actions = copies });
        return stored, copies;
    end

    test("[Replace...] opens the catalog in replace mode over the picks; with no pick it opens nothing", function()
        Load();
        Start();
        Send({ type = "OpenReplaceCatalog" });
        check(not IsOpen(), "opened over nothing");
        PickSpells(1);
        Send({ type = "OpenReplaceCatalog" });
        check(Node().mode == "replace" and View().title == DebindUI.Core.L["SPELL_PICKER_REPLACE_TITLE"], "not replacing: " .. tostring(Node().mode));
        Restore();
    end);

    test("replace mode and the key assign or macro windows exclude one another, both ways; adding does not", function()
        local stored = PickSpells(1);
        Send({ type = "OpenKeyAssign" });
        Send({ type = "OpenReplaceCatalog" });
        check(Node().mode == "replace" and not store.model.state.keyAssign.open, "replace did not take the key window down");
        Send({ type = "OpenKeyAssign" });
        check(not IsOpen() and store.model.state.keyAssign.open, "the key window did not take replace down");
        Send({ type = "CloseKeyAssign" });
        Send({ type = "ToggleCatalog" });
        Send({ type = "OpenKeyAssign" });
        check(Node().mode == "add" and store.model.state.keyAssign.open, "the key window took the adding catalog down");
        Send({ type = "OpenReplaceCatalog" });
        OpenNew();
        check(Macro().view == nil, "a new macro opened while replacing");
        check(stored, "the world");
        Restore();
    end);

    test("the [+] takes replace mode back to adding with the window up, and closes the window from adding", function()
        PickSpells(1);
        Send({ type = "OpenReplaceCatalog" });
        Send({ type = "ToggleCatalog" });
        check(Node().mode == "add", "mode " .. tostring(Node().mode));
        Send({ type = "ToggleCatalog" });
        check(not IsOpen(), "still open");
        Restore();
    end);

    test("a selection that moves takes replace mode back to adding, and the question with it", function()
        local stored, copies = PickSpells(1);
        Send({ type = "OpenReplaceCatalog" });
        Send({ type = "ReplaceFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
        check(store.model.state.staticPopup.kind == "replace", "no question was asked");
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[2]) } });
        check(Node().mode == "add" and store.model.state.staticPopup.kind == nil, "mode " .. tostring(Node().mode));
        check(copies and stored[1].type == Constants.SPELL, "a write");
        -- The same set picked again moves nothing.
        Send({ type = "OpenReplaceCatalog" });
        Send({ type = "PickActions", actions = { DebindPrivate.CopyOfAction(stored[2]) } });
        check(Node().mode == "replace", "the same pick left replace mode");
        Restore();
    end);

    test("what is replaced is the whole selection, whatever the tab or the search hides, and a pressed row that is gone asks nothing", function()
        local stored = PickSpells(2);
        Send({ type = "OpenReplaceCatalog" });
        local entry = store.model.catalogList(store.model).elements[2].item;
        Send({ type = "CatalogSearch", text = "nomatch" });
        Send({ type = "ReplaceFromCatalog", entry = entry });
        check(store.model.state.staticPopup.kind == nil, "a row the search hides was replaced with");
        Send({ type = "CatalogSearch", text = "" });
        Send({ type = "ReplaceFromCatalog", entry = entry });
        check(#store.model.state.staticPopup.copies == 2, "the question is over " .. tostring(#(store.model.state.staticPopup.copies or {})));
        check(stored[1].type == Constants.SPELL, "asking wrote");
        Restore();
    end);

    test("a press to replace while adding asks nothing", function()
        PickSpells(1);
        Send({ type = "ToggleCatalog" });
        Send({ type = "ReplaceFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
        check(store.model.state.staticPopup.kind == nil, "asked while adding");
        Restore();
    end);

    test("the add row is no action", function()
        Load();
        Fake("spell", function() return { { isAddRow = true, name = "Add", group = "G", searchName = "add" } }; end);
        Start();
        Send({ type = "ToggleCatalog" });
        local ok = pcall(function()
            Send({ type = "AddFromCatalog", entry = store.model.catalogList(store.model).elements[2].item });
        end);
        check(not ok, "an add row was written");
        Restore();
    end);

    return T;
end
