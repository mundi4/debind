-- The in-game kit's isolation (`Kit.SetIsolated`, `!!DebindBench/Kit/Harness.lua`), asked of the real
-- kit (`benchaddon.lua`) and the real DebindUI store: that a run reads and writes a profile of its own,
-- what it lets a reader of the profile see, the new window included, that the reader's saved profile
-- comes out of a run as it went in.
--
-- The window is the store the kit reaches as `DebindUIWindow.store`, with one subscriber standing for
-- its panels; the tests run the flush themselves where the tick would.

return function(DebindPrivate, _, ctx)
    local Copies = require("copies")(DebindPrivate);
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local LoadBench = dofile(ctx.root .. "/benchaddon.lua");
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

    local GUID = "Player-1-KITISOLATION";

    local function Spell(value, key)
        return { type = Constants.SPELL, value = value, key = key, seq = 1 };
    end

    --- A profile holding `general` in the general layer and `class` in the class's, the reader's own.
    --- This character's state and layers are in it already and hold something, as for a character
    --- that saved some: empty ones are detached at load (`AttachCharacterTables`), and a write into a
    --- detached one would never show in the saved profile.
    local function Load(general, class)
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = {
                account = {
                    GENERAL = { [0] = general },
                    [Constants.PLAYER_CLASS] = { [0] = class },
                },
                [GUID] = { [Constants.PLAYER_CLASS] = { [0] = { Spell(8936, "F3") } } },
            },
            characters = { [GUID] = { switches = {} } },
            states = { [GUID] = { switches = { ["$remembered"] = true } } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    local function Items(built)
        local out = {};
        for i, elementData in ipairs(built.elements) do
            out[i] = elementData.item;
        end
        return out;
    end

    local function Holds(built, action)
        return built.itemData[action] ~= nil;
    end

    --- Takes back every callback `Inputs.Start` registered.
    local function StopInputs()
        DebindUI.Inputs.Stop(DebindUI.Core);
    end

    --- The window open on the store the kit sends to, started on the core's signals as Main.lua starts
    --- it, with the last draw of its two lists and its tabs kept in `drawn`. Runs
    --- `fn(Kit, store, drawn, Flush)`, then lifts isolation and takes the window, its signals and the
    --- bench down again even when it raises.
    local function WithOpenWindow(fn)
        local bench, _, Forget = LoadBench(ctx);
        local Kit = bench.Kit;
        Kit.HandDebind(DebindPrivate);
        local store = DebindUI.NewStore();
        local drawn = {};
        store:Subscribe(drawn, { DebindUI.Store.WHOLE }, function(model)
            if (model.state.window.open) then
                drawn.layerList = Views.LayerList.View(model).built;
                drawn.keyList = Views.KeyList.View(model).built;
                drawn.tabs = Views.LayerTabs.View(model);
            end
        end);
        store.handlers.ShowLayer = DebindUI.Store.Intent(function(model, command)
            DebindUI.Overview.SetLayer(model.state.overview, command.layer);
        end);
        _G.DebindUIWindow = { store = store };
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local function Flush()
            store:Flush();
        end
        store:Dispatch({ type = "ToggleWindow" });
        Flush();
        local ok, err = pcall(fn, Kit, store, drawn, Flush);
        Kit.SetIsolated(false);
        StopInputs();
        _G.DebindUIWindow = nil;
        Forget();
        if (not ok) then
            error(err, 0);
        end
    end

    test("a window open when a run starts draws the run's layers, and the reader's again once it ends", function()
        local mine, mineInClass = Spell(585, "F1"), Spell(17, "F2");
        Load({ mine }, { mineInClass });
        -- The window is handed copies, so it holds the reader's actions as these.
        local mineCopy, classCopy = DebindPrivate.CopyOfAction(mine), DebindPrivate.CopyOfAction(mineInClass);
        WithOpenWindow(function(Kit, store, drawn, Flush)
            check(Holds(drawn.layerList, mineCopy), "before the run, the layer list does not hold the reader's action");

            Kit.SetIsolated(true);
            Flush();
            check(#Items(drawn.layerList) == 0, "the run's general layer is drawn with " .. #Items(drawn.layerList) .. " row(s)");
            check(not Holds(drawn.keyList, mineCopy) and not Holds(drawn.keyList, classCopy),
                "the key list still holds the reader's actions");

            local planted = Kit.InsertAction({ type = Constants.SPELL, value = 139, key = Kit.TEST_KEYS[1] });
            Flush();
            local plantedCopy = DebindPrivate.CopyOfAction(planted);
            local items = Items(drawn.layerList);
            check(#items == 1 and items[1] == plantedCopy, "the layer list does not hold the planted action alone");
            check(Holds(drawn.keyList, plantedCopy), "the key list does not hold the planted action");

            store:Dispatch({ type = "ShowLayer", layer = 2 });
            Flush();
            check(#Items(drawn.layerList) == 0, "the run's class layer is drawn with the reader's rows");
            check(drawn.tabs.layerTab == 1, "the class layer stands under tab " .. tostring(drawn.tabs.layerTab));

            Kit.SetIsolated(false);
            Flush();
            items = Items(drawn.layerList);
            check(#items == 1 and items[1] == classCopy, "after the run, the class layer is not the reader's again");
            check(Holds(drawn.keyList, mineCopy) and not Holds(drawn.keyList, plantedCopy),
                "after the run, the key list is not the reader's again");
        end);
    end);

    test("a reader's action picked before a run is let go when it starts, and no layer is found for it during it", function()
        local mine = Spell(585, "F1");
        Load({ mine }, {});
        local mineCopy = DebindPrivate.CopyOfAction(mine);
        WithOpenWindow(function(Kit, store, _, Flush)
            store:Dispatch({ type = "PressRow", list = "layerList", kind = "item", key = mineCopy, modifiers = { button = "LeftButton" } });
            Flush();
            local selection = store.model.state.overview.selection;
            check(selection.set:Has(mineCopy), "the setup did not pick the reader's action");

            Kit.SetIsolated(true);
            Flush();
            check(DebindPrivate.FindLayerID(mine) == nil, "a layer is found for the reader's action during the run");
            check(mineCopy.layerID == nil, "the reader's copy still says it is in layer " .. tostring(mineCopy.layerID));
            check(not selection.set:Has(mineCopy) and selection.current == nil, "the reader's action is still picked");
        end);
    end);

    -- One run for each way a run writes the profile, so each is held to the saved profile on its own.
    local RUN_WRITES = {
        { "an account layer, and a core writer on what it planted", function(Kit)
            local planted = Kit.InsertAction({ type = Constants.SPELL, value = 139, key = Kit.TEST_KEYS[1] });
            Copies.ClearKey({ planted });
        end },
        { "this character's layer", function(Kit)
            Kit.PlantIn(DebindPrivate.GetProfileLayer(DebindPrivate.GetLayerID(nil, true)),
                { type = Constants.SPELL, value = 139, key = Kit.TEST_KEYS[1] });
        end },
        { "a switch definition", function(Kit)
            Kit.Write(function()
                DebindPrivate.Switches["$kitisolation"] = { mode = Constants.SWITCH_MODES.MANUAL };
            end);
        end },
        { "an option", function(Kit)
            Kit.Write(function()
                DebindPrivate.Options.hoverCastMode = "mouseover";
            end);
        end },
        { "a switch value's memory", function()
            DebindPrivate.db.charState.switches["$kitisolation"] = true;
        end },
    };
    for _, entry in ipairs(RUN_WRITES) do
        test("the reader's saved profile comes out of a run that wrote " .. entry[1] .. " as it went in", function()
            Load({ Spell(585, "F1") }, { Spell(17, "F2") });
            local Canonical = DebindPrivate.CanonicalValue;
            local before = Canonical(_G.DebindVars);
            WithOpenWindow(function(Kit)
                Kit.SetIsolated(true);
                entry[2](Kit);
                Kit.SetIsolated(false);
            end);
            check(Canonical(_G.DebindVars) == before, "the run wrote into the reader's saved profile");
        end);
    end

    -- A case's teardown isolates again whether or not the case lifted it, and the runner lifts it
    -- at the end whether or not a teardown did.
    test("isolating while isolated, or lifting while lifted, asks for no rebuild", function()
        Load({ Spell(585, "F1") }, {});
        WithOpenWindow(function(Kit)
            local real, asked = DebindPrivate.UpdateBindings, {};
            DebindPrivate.UpdateBindings = function(kinds, forceSync)
                asked[#asked + 1] = forceSync == true;
                return real(kinds, forceSync);
            end;
            local counts = {};
            local ok, err = pcall(function()
                for _, isolated in ipairs({ true, true, false, false }) do
                    Kit.SetIsolated(isolated);
                    counts[#counts + 1] = #asked;
                end
            end);
            DebindPrivate.UpdateBindings = real;
            check(ok, err);
            check(table.concat(counts, " ") == "1 1 2 2", "rebuilds asked for after each call: " .. table.concat(counts, " "));
            check(asked[1] and asked[2], "a swap's rebuild was not forced");
        end);
    end);

    -- Refused in a fight, the swap's rebuild is owed until the fight ends rather than not asked for.
    test("swapping the profile in a fight leaves the rebuild owed for its end", function()
        Load({ Spell(585, "F1") }, {});
        WithOpenWindow(function(Kit)
            DebindPrivate.updateBindingsSuspended = false;
            shim.world.inCombat = true;
            local ok, err = pcall(Kit.SetIsolated, true);
            shim.world.inCombat = false;
            check(ok, err);
            check(DebindPrivate.updateBindingsSuspended == true, "no rebuild is owed for the end of the fight");
        end);
    end);

    --- A profile whose character has an imported action still waiting in its share, which the load
    --- merges into the shared general layer and the logout's settle puts back.
    local function LoadWithPending()
        Load({ Spell(585, "F1") }, {});
        _G.DebindVars.pendingActions = { [GUID] = { [DebindPrivate.ACCOUNT_OWNER] = { GENERAL = {
            [0] = { { type = Constants.SPELL, value = 139, key = "F4", seq = 1, arrivalID = 1 } },
        } } } };
        DebindPrivate.InitDB();
    end

    --- What a logout with no kit run saves for that profile.
    local function SettledWithoutARun()
        LoadWithPending();
        DebindPrivate.SettleForLogout();
        return DebindPrivate.CanonicalValue(_G.DebindVars);
    end

    -- Which of Debind's handler and the kit's runs first at PLAYER_LOGOUT is not known; Debind's is
    -- stood in for by its SettleForLogout, ahead of or behind the kit's.
    for _, debindFirst in ipairs({ false, true }) do
        test("a session ending during a run saves the reader's profile settled as a logout without one would, Debind's settle "
            .. (debindFirst and "first" or "last"), function()
            local expected = SettledWithoutARun();
            LoadWithPending();
            WithOpenWindow(function(Kit)
                Kit.SetIsolated(true);
                Kit.InsertAction({ type = Constants.SPELL, value = 17, key = Kit.TEST_KEYS[1] });
                if (debindFirst) then
                    DebindPrivate.SettleForLogout();
                end
                require("wow_frames").fireEvent("PLAYER_LOGOUT");
                if (not debindFirst) then
                    DebindPrivate.SettleForLogout();
                end
            end);
            check(DebindPrivate.CanonicalValue(_G.DebindVars) == expected,
                "the saved profile is not what a logout without a run saves");
        end);
    end

    -- **A run asked for across a reload takes the profile only once Debind's login has run**, its
    -- `PLAYER_ENTERING_WORLD` included. Nothing puts a handler of the bench's after Debind's, and a run
    -- started ahead of either hands Debind's login the run's profile. So each event goes to the bench's
    -- frames first, alone, and then to everyone, the way the client hands them to an addon that loaded
    -- first. A shipped build has no kit (`Runner.lua` stays inert without DEBUG, and Debind's half of the
    -- bridge is cut out), so the case is the working tree's.
    if (not ctx.shipped) then
        test("a run asked for across a reload starts once Debind's login has run, its PLAYER_ENTERING_WORLD included", function()
            Load({ Spell(585, "F1") }, {});
            local frames = require("wow_frames");
            local mark = frames.mark();
            local bench, _, Forget = LoadBench(ctx);
            local listening, seen = {}, {};
            for _, entry in ipairs(frames.since(mark)) do
                if (entry.kind == "RegisterEvent" and not seen[entry.frame]) then
                    seen[entry.frame] = true;
                    listening[#listening + 1] = entry.frame;
                end
            end
            local function Deliver(event)
                for _, frame in ipairs(listening) do
                    if (frame.__events[event]) then
                        frame:GetScript("OnEvent")(frame, event);
                    end
                end
            end
            -- Both halves of the bridge, as `Debind/DebindBench.lua` joins them when the bench is there first.
            bench.AttachDebind(DebindPrivate);
            DebindPrivate.Bench = bench;
            local readers = DebindPrivate.db;
            local realPrint = _G.print;
            _G.print = function() end;
            -- `Public.lua`'s, which this spec does not load: what the login shows is not what is asked here.
            local realChangelog = DebindPrivate.ShowChangelogIfUnread;
            DebindPrivate.ShowChangelogIfUnread = function() end;
            local ok, err = pcall(function()
                bench.Settings("testRun").autorun = true;
                Deliver("PLAYER_LOGIN");
                check(DebindPrivate.db == readers, "the run took the profile inside the bench's PLAYER_LOGIN");
                frames.fireEvent("PLAYER_LOGIN");
                check(DebindPrivate.db == readers, "the run took the profile inside Debind's PLAYER_LOGIN");
                Deliver("PLAYER_ENTERING_WORLD");
                check(DebindPrivate.db == readers, "the run took the profile ahead of Debind's PLAYER_ENTERING_WORLD");
                frames.fireEvent("PLAYER_ENTERING_WORLD");
                check(DebindPrivate.db ~= readers, "the run did not start once Debind's login was through");
            end);
            DebindPrivate.ShowChangelogIfUnread = realChangelog;
            _G.print = realPrint;
            DebindPrivate.Bench = nil;
            bench.Kit.SetIsolated(false);
            for _, frame in ipairs(listening) do
                frame:UnregisterAllEvents();
            end
            Forget();
            if (not ok) then
                error(err, 0);
            end
        end);

        -- **A Debind that stood down is no addon to run cases on.** Its login never sends `enteredWorld`;
        -- the kit has to stay off on its own, so the report is sent by hand here to ask it.
        test("a Debind that stood down at login leaves the kit off, and a run asked for unstarted", function()
            Load({ Spell(585, "F1") }, {});
            local frames = require("wow_frames");
            local mark = frames.mark();
            local bench, _, Forget = LoadBench(ctx);
            local listening = {};
            for _, entry in ipairs(frames.since(mark)) do
                if (entry.kind == "RegisterEvent" and entry.name == "PLAYER_LOGIN") then
                    listening[#listening + 1] = entry.frame;
                end
            end
            bench.AttachDebind(DebindPrivate);
            local readers = DebindPrivate.db;
            local printed, realPrint = {}, _G.print;
            _G.print = function(text) printed[#printed + 1] = tostring(text); end;
            local ok, err = pcall(function()
                DebindPrivate.profileIsNewer = true;
                bench.Settings("testRun").autorun = true;
                for _, frame in ipairs(listening) do
                    frame:GetScript("OnEvent")(frame, "PLAYER_LOGIN");
                end
                bench.Report("enteredWorld");
                check(DebindPrivate.db == readers, "a run started over a Debind that stood down");
                check(bench.Settings("testRun").autorun == true, "the run asked for was dropped");
                check(table.concat(printed, "\n"):find("stood down", 1, true), "nothing said why the kit is off");
            end);
            _G.print = realPrint;
            DebindPrivate.profileIsNewer = false;
            bench.Kit.SetIsolated(false);
            for _, frame in ipairs(listening) do
                frame:UnregisterAllEvents();
            end
            Forget();
            if (not ok) then
                error(err, 0);
            end
        end);
    end

    return T;
end
