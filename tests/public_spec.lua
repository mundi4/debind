-- `DebindPublic:ToggleUI`, the door `/deb` and the addon compartment button both come through.
-- No WoW client needed.
--
-- **Loaded with `Public.lua`** (`run.lua`, `cliqueFake`), which nothing else in the pipeline reads.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local frames = require("wow_frames");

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

    --- **DebindUI as a load that went well leaves it**: it has said it stands. The cases below measure the
    --- doors alone, so nothing of it is loaded; the ones at the end load it.
    DebindPrivate.UIDoor.WindowStands();

    --- Presses the door and answers whether it raised and every chat line it printed.
    local function Press(door)
        local said = {};
        local addMessage = DEFAULT_CHAT_FRAME.AddMessage;
        DEFAULT_CHAT_FRAME.AddMessage = function(_, message)
            said[#said + 1] = message;
        end;
        local ok = pcall(door);
        DEFAULT_CHAT_FRAME.AddMessage = addMessage;
        return not ok, table.concat(said, " | ");
    end

    local function Doors()
        return {
            { "ToggleUI", function() DebindPublic:ToggleUI(); end },
            { "the compartment button", function() Debind_CompartmentFunc(); end },
            { "/deb", function() SlashCmdList["DEBIND"](""); end },
            { "/deb overview", function() SlashCmdList["DEBIND"]("overview"); end },
            { "/deb settings", function() SlashCmdList["DEBIND"]("settings"); end },
        };
    end

    --- How many times each of the requests for the window was sent while `fn` ran.
    local function RequestCounts(fn)
        local Signals, owner, counts = DebindPrivate.Signals, {}, {};
        for _, name in ipairs({ "OnWindowRequested", "OnOverviewRequested", "OnSettingsRequested" }) do
            counts[name] = 0;
            Signals:RegisterCallback(Signals.Event[name], function()
                counts[name] = counts[name] + 1;
            end, owner);
        end
        fn();
        for name in pairs(counts) do
            Signals:UnregisterCallback(Signals.Event[name], owner);
        end
        return counts;
    end

    --- How many times the window was asked for while `fn` ran, by any of the requests.
    local function WindowRequests(fn)
        local counts = RequestCounts(fn);
        return counts.OnWindowRequested + counts.OnOverviewRequested + counts.OnSettingsRequested;
    end

    -- **A failed ladder is loud in a development build, and a released build tells the reader at the
    -- door**, in the words the login used.
    test("after a failed ladder the door raises in a development build and tells the reader in a release", function()
        local restore = DebindPrivate.migrationFailed;
        DebindPrivate.migrationFailed = true;
        local ok, err = pcall(function()
            for _, door in ipairs(Doors()) do
                local raised, said = Press(door[2]);
                if (Constants.DEBUG) then
                    check(raised, door[1] .. " went through quietly");
                else
                    check(not raised, door[1] .. " raised");
                    check(said:find(DebindPrivate.L["MIGRATION_FAILED_MESSAGE"], 1, true), door[1] .. " said: " .. said);
                end
            end
        end);
        DebindPrivate.migrationFailed = restore;
        check(ok, tostring(err));
    end);

    -- The door raises in a development build after a failed ladder, so the command has to be taken
    -- ahead of it.
    test("/deb reset is taken in both stood-down states, and says what to type next", function()
        for _, flag in ipairs({ "profileIsNewer", "migrationFailed" }) do
            local restore = DebindPrivate[flag];
            DebindPrivate[flag] = true;
            local raised, said = Press(function() SlashCmdList["DEBIND"]("reset"); end);
            DebindPrivate[flag] = restore;
            check(not raised, flag .. ": raised");
            check(said:find("/deb reset confirm", 1, true), flag .. ": said " .. said);
        end
    end);

    test("every door asks for the window once, in a development build and in a release", function()
        for _, door in ipairs(Doors()) do
            local raised, said;
            local requests = WindowRequests(function()
                raised, said = Press(door[2]);
            end);
            check(not raised, door[1] .. " raised");
            check(said == "", door[1] .. " said: " .. said);
            check(requests == 1, door[1] .. " asked for the window " .. requests .. " times");
        end
    end);

    -- **DebindUI switched off in the AddOns list is the reader's choice, not a defect**: the door says so in
    -- chat and raises nothing. Any other reason a load fails (a folder gone, a file that raised) stays a raise.
    test("every door tells the reader in chat that DebindUI is turned off, and raises nothing", function()
        local real = C_AddOns.LoadAddOn;
        C_AddOns.LoadAddOn = function() return nil, "DISABLED"; end;
        local problems = {};
        local ok, err = pcall(function()
            for _, door in ipairs(Doors()) do
                local requests, raised, said;
                requests = WindowRequests(function()
                    raised, said = Press(door[2]);
                end);
                if (raised) then
                    problems[#problems + 1] = door[1] .. " raised";
                elseif (not said:find(DebindPrivate.L["UI_ADDON_DISABLED"], 1, true)) then
                    problems[#problems + 1] = door[1] .. " said: " .. said;
                elseif (requests ~= 0) then
                    problems[#problems + 1] = door[1] .. " asked for a window that did not load";
                end
            end
        end);
        C_AddOns.LoadAddOn = real;
        check(ok, tostring(err));
        check(#problems == 0, table.concat(problems, "; "));
    end);

    test("a door over an addon that failed to load for any other reason raises, and tells the reader in chat", function()
        local real = C_AddOns.LoadAddOn;
        C_AddOns.LoadAddOn = function() return false, "MISSING"; end;
        local raised, said = Press(function() DebindPublic:ToggleUI(); end);
        C_AddOns.LoadAddOn = real;
        check(raised, "a missing DebindUI went through quietly");
        check(said:find(DebindPrivate.L["UI_ADDON_LOAD_FAILED"], 1, true), "said: " .. said);
    end);

    -- `/deb overview` is typed to see the overview, so the toggle, which closes a window already up, is not
    -- what it asks for.
    test("/deb overview asks for the overview and never for the toggle", function()
        check(DebindPrivate.Signals.Event.OnOverviewRequested ~= nil, "the core has no request for the overview");
        local raised, said;
        local counts = RequestCounts(function()
            raised, said = Press(function() SlashCmdList["DEBIND"]("OVERVIEW"); end);
        end);
        check(not raised, "/deb overview raised");
        check(counts.OnWindowRequested == 0, "/deb overview asked for the toggle");
        check(counts.OnOverviewRequested == 1, "/deb overview asked for the overview " .. counts.OnOverviewRequested .. " times");
        check(said == "", "/deb overview said: " .. said);
    end);

    test("/deb settings asks for the settings screen, and never closes the window", function()
        local raised, said;
        local counts = RequestCounts(function()
            raised, said = Press(function() SlashCmdList["DEBIND"]("Settings"); end);
        end);
        check(not raised, "/deb settings raised");
        check(counts.OnWindowRequested == 0, "/deb settings asked for the toggle");
        check(counts.OnSettingsRequested == 1, "/deb settings asked for the settings " .. counts.OnSettingsRequested .. " times");
        check(said == "", "/deb settings said: " .. said);
    end);

    -- **One door, so one place that keeps it shut.** The profile a stood-down addon holds is the empty
    -- one `StandDown` handed out, which saves nothing.
    test("a stood-down addon opens the window at no door", function()
        for _, flag in ipairs({ "profileIsNewer", "migrationFailed" }) do
            local restore = DebindPrivate[flag];
            DebindPrivate[flag] = true;
            local requests = {};
            local ok, err = pcall(function()
                for _, door in ipairs(Doors()) do
                    requests[door[1]] = WindowRequests(function()
                        Press(door[2]);
                    end);
                end
            end);
            DebindPrivate[flag] = restore;
            check(ok, tostring(err));
            for name, count in pairs(requests) do
                check(count == 0, name .. " asked for the window with " .. flag .. " set");
            end
        end
    end);

    test("the game menu keeps the window shut, and the door says why", function()
        GameMenuFrame:Show();
        local said, requests = {}, {};
        local ok, err = pcall(function()
            for _, door in ipairs(Doors()) do
                requests[door[1]] = WindowRequests(function()
                    local _;
                    _, said[door[1]] = Press(door[2]);
                end);
            end
        end);
        GameMenuFrame:Hide();
        check(ok, tostring(err));
        for name, count in pairs(requests) do
            check(count == 0, name .. " asked for the window over the game menu");
            check(said[name]:find(DebindPrivate.L["CANNOT_OPEN_WITH_GAME_MENU"], 1, true), name .. " said: " .. said[name]);
        end
    end);

    --- What `_G` carries at the moment `LoadAddOn(name)` runs, for the one call `load` makes.
    local function SeenByLoad(load)
        local real, seen = C_AddOns.LoadAddOn, nil;
        C_AddOns.LoadAddOn = function(name)
            seen = { name = name, door = _G.DebindUIDoor, private = _G.DebindPrivate };
            return true;
        end;
        local ok, err = pcall(load);
        C_AddOns.LoadAddOn = real;
        check(ok, tostring(err));
        return seen;
    end

    --- Runs `fn` with something already on both globals a load parks a value on, and puts the real ones
    --- back. A load has to give back what it found there, which a nil never shows.
    local PREVIOUS_DOOR, PREVIOUS_PRIVATE = "the door before", "the table before";
    local function WithPreviousGlobals(fn)
        local door, private = _G.DebindUIDoor, _G.DebindPrivate;
        _G.DebindUIDoor, _G.DebindPrivate = PREVIOUS_DOOR, PREVIOUS_PRIVATE;
        local ok, err = pcall(fn);
        _G.DebindUIDoor, _G.DebindPrivate = door, private;
        check(ok, tostring(err));
    end

    -- **DebindUI is closed off from the core by what it is handed**, so what stands on `_G` while it
    -- loads is the door and not the private table, and what was there before is back once it returns.
    test("DebindUI loads with the door on _G and without the private table", function()
        WithPreviousGlobals(function()
            local seen = SeenByLoad(function() DebindPrivate.LoadUIAddOn(); end);
            check(seen and seen.name == "DebindUI", "DebindUI was not the addon loaded");
            check(seen.door == DebindPrivate.UIDoor, "the door was not on _G during the load");
            check(seen.private ~= DebindPrivate, "the private table was on _G during the load");
            check(_G.DebindUIDoor == PREVIOUS_DOOR, "the door's global was left changed");
            check(_G.DebindPrivate == PREVIOUS_PRIVATE, "the private table's global was left changed");
        end);
    end);

    -- **A load that raises is reported to the error handler, which carries the stack of the failure,
    -- and answers as a load that failed**: it takes what it was handed off `_G` all the same, and a
    -- raise out of `Public.lua`'s own top level would take the file down with it.
    test("a load that raises is reported, answered as a failed load, and takes what it was handed off _G", function()
        local real, store = C_AddOns.LoadAddOn, DebindPrivate.Store;
        C_AddOns.LoadAddOn = function() error("boom", 0); end;
        DebindPrivate.Store = nil;
        local errors = require("wow_shim").world.reportedErrors;
        local before = #errors;
        local answers = {};
        local ok, err = pcall(function()
            WithPreviousGlobals(function()
                answers.ui = { DebindPrivate.LoadUIAddOn() };
                answers.store = { DebindPrivate.LoadStore() };
                check(_G.DebindUIDoor == PREVIOUS_DOOR, "the door stayed on _G after a load that raised");
                check(_G.DebindPrivate == PREVIOUS_PRIVATE, "the private table stayed on _G after a load that raised");
            end);
        end);
        C_AddOns.LoadAddOn, DebindPrivate.Store = real, store;
        local reported = {};
        while (#errors > before) do
            reported[#reported + 1] = table.remove(errors, before + 1);
        end
        check(ok, tostring(err));
        check(answers.ui[1] == false and answers.ui[2] == "boom", "LoadUIAddOn answered " .. tostring(answers.ui[1]) .. ", " .. tostring(answers.ui[2]));
        check(answers.store[1] == false, "LoadStore answered " .. tostring(answers.store[1]));
        check(#reported == 2 and reported[1] == "boom" and reported[2] == "boom", "the error handler was told: " .. table.concat(reported, " | "));
    end);

    test("DebindStorage is still handed the private table and no door", function()
        local store = DebindPrivate.Store;
        DebindPrivate.Store = nil;
        local seen;
        local ok, err = pcall(function()
            seen = SeenByLoad(function() DebindPrivate.LoadStore(); end);
        end);
        DebindPrivate.Store = store;
        check(ok, tostring(err));
        check(seen and seen.name == "DebindStorage", "DebindStorage was not the addon loaded");
        check(seen.private == DebindPrivate, "the private table was not on _G during the load");
        check(seen.door == nil, "the door was on _G during the load");
    end);

    ---------------------------------------------------------------------------
    -- The changelog at login (`showing-the-changelog-on-login.md`)
    ---------------------------------------------------------------------------

    --- Runs `fn` over a profile whose account has read the changelog up to `seen`, and puts the real one back.
    local function WithChangelogSeen(seen, fn)
        local real = DebindPrivate.db;
        DebindPrivate.db = { global = { changelogSeen = seen } };
        local ok, err = pcall(fn);
        local after = DebindPrivate.db.global.changelogSeen;
        DebindPrivate.db = real;
        check(ok, tostring(err));
        return after;
    end

    --- How many times the changelog was asked for while `ShowChangelogIfUnread` ran, and whether it raised.
    local function ChangelogRequests()
        local Signals, owner, count = DebindPrivate.Signals, {}, 0;
        Signals:RegisterCallback(Signals.Event.OnChangelogRequested, function()
            count = count + 1;
        end, owner);
        local ok = pcall(DebindPrivate.ShowChangelogIfUnread);
        Signals:UnregisterCallback(Signals.Event.OnChangelogRequested, owner);
        return count, not ok;
    end

    test("the login asks for the changelog while the account has not read this number", function()
        WithChangelogSeen(Constants.CHANGELOG_VERSION - 1, function()
            local count, raised = ChangelogRequests();
            check(not raised, "it raised");
            check(count == 1, "asked " .. count .. " times");
        end);
    end);

    test("the login does not ask for a changelog the account has read, whether it read this number or a later one", function()
        for _, seen in ipairs({ Constants.CHANGELOG_VERSION, Constants.CHANGELOG_VERSION + 1 }) do
            WithChangelogSeen(seen, function()
                local count, raised = ChangelogRequests();
                check(not raised and count == 0, "read up to " .. seen .. ": asked " .. count .. " times");
            end);
        end
    end);

    -- The same refusal as every door, and said nothing of: a login is nobody's press.
    test("a stood-down addon does not ask for the changelog at login, and says nothing", function()
        for _, flag in ipairs({ "profileIsNewer", "migrationFailed" }) do
            local restore = DebindPrivate[flag];
            DebindPrivate[flag] = true;
            local said, count, raised;
            local ok, err = pcall(function()
                WithChangelogSeen(0, function()
                    local _;
                    _, said = Press(function()
                        count, raised = ChangelogRequests();
                    end);
                end);
            end);
            DebindPrivate[flag] = restore;
            check(ok, tostring(err));
            check(not raised and count == 0, flag .. ": asked " .. tostring(count) .. " times, raised " .. tostring(raised));
            check(said == "", flag .. ": said " .. said);
        end
    end);

    test("the number is raised by the one that showed the page, to this build's and never lower", function()
        check(WithChangelogSeen(0, DebindPrivate.MarkChangelogSeen) == Constants.CHANGELOG_VERSION, "0 was not raised");
        check(WithChangelogSeen(Constants.CHANGELOG_VERSION + 4, DebindPrivate.MarkChangelogSeen) == Constants.CHANGELOG_VERSION + 4,
            "a number from a later build was lowered");
    end);

    -- The login's remaining work (the bench's report) comes after this in the same handler, so a failed load
    -- is told to the error handler and does not end it.
    test("a changelog request that finds DebindUI unable to load reports it, raises nothing, and the number stays", function()
        local real = C_AddOns.LoadAddOn;
        local errors = require("wow_shim").world.reportedErrors;
        local before = #errors;
        C_AddOns.LoadAddOn = function() return false, "MISSING"; end;
        local count, raised;
        local after = WithChangelogSeen(0, function()
            count, raised = ChangelogRequests();
        end);
        C_AddOns.LoadAddOn = real;
        DebindPrivate.changelogLoadFailed = nil;
        local reported = {};
        while (#errors > before) do
            reported[#reported + 1] = table.remove(errors, before + 1);
        end
        check(not raised, "it raised");
        check(count == 0, "the page was asked for over an addon that did not load");
        check(#reported == 1 and reported[1]:find("MISSING", 1, true), "reported: " .. table.concat(reported, " | "));
        check(after == 0, "the number moved to " .. tostring(after));
    end);

    -- A reader who switched DebindUI off has no use for an error at every login, or for a line in chat they did not ask for.
    test("a changelog request over a DebindUI that is turned off reports nothing and is not made again", function()
        local real, loads = C_AddOns.LoadAddOn, 0;
        local errors = require("wow_shim").world.reportedErrors;
        local before = #errors;
        C_AddOns.LoadAddOn = function() loads = loads + 1; return nil, "DISABLED"; end;
        local said, raised, count;
        WithChangelogSeen(0, function()
            local _;
            _, said = Press(function()
                for _ = 1, 3 do
                    local c, r = ChangelogRequests();
                    count, raised = (count or 0) + c, raised or r;
                end
            end);
        end);
        C_AddOns.LoadAddOn = real;
        DebindPrivate.changelogLoadFailed = nil;
        local told = #errors - before;
        while (#errors > before) do
            table.remove(errors, before + 1);
        end
        check(not raised, "it raised");
        check(count == 0, "the page was asked for over an addon that did not load");
        check(told == 0, "the error handler was told " .. told .. " times");
        check(said == "", "it said " .. said);
        check(loads == 1, "the load was tried " .. loads .. " times");
    end);

    -- The login asks again at every zone change; an addon that did not load has not changed by the next one.
    test("a changelog request after one whose load failed is not made, and the failure is told once", function()
        local real, loads = C_AddOns.LoadAddOn, 0;
        local errors = require("wow_shim").world.reportedErrors;
        local before = #errors;
        C_AddOns.LoadAddOn = function() loads = loads + 1; return false, "MISSING"; end;
        local ok, err = pcall(function()
            WithChangelogSeen(0, function()
                for _ = 1, 3 do
                    ChangelogRequests();
                end
            end);
        end);
        C_AddOns.LoadAddOn = real;
        DebindPrivate.changelogLoadFailed = nil;
        local told = #errors - before;
        while (#errors > before) do
            table.remove(errors, before + 1);
        end
        check(ok, tostring(err));
        check(loads == 1, "the load was tried " .. loads .. " times");
        check(told == 1, "the failure was told " .. told .. " times");
    end);

    ---------------------------------------------------------------------------
    -- The doors over DebindUI itself
    ---------------------------------------------------------------------------

    --- The frames `Main.lua` binds the store to, which DebindUI's XML declares and the specs do not build.
    local BOUND_FRAMES = { "DebindUIWindow", "DebindUIKeyAssign", "DebindUIEditMacro", "DebindUIEntryText", "DebindUIStorageAdd",
        "DebindUIStorageCopy", "DebindUIStorageCopySwitches", "DebindUIStoragePaste", "DebindUICatalog", "DebindUIHelp" };

    --- Runs `fn(state)` with DebindUI brought in by the first `LoadAddOn` that names it, in the client's
    --- order: its files, `Main.lua` last, then its ADDON_LOADED. `state()` runs the flush the tick would
    --- and answers the store's state, or nil while nothing has loaded DebindUI. `uiVars` is the
    --- `DebindUIVars` the last build left. `raised` names a file that raised as it loaded, over which the
    --- client goes on and answers success.
    local function WithDebindUI(uiVars, fn, raised)
        local real = C_AddOns.LoadAddOn;
        local held, held2, heldStands = _G.DebindUIVars, _G.DebindUIVars2, DebindPrivate.windowStands;
        _G.DebindUIVars, _G.DebindUIVars2, DebindPrivate.windowStands = uiVars, nil, nil;
        local heldFrames, ui, store = {}, nil, nil;
        for _, name in ipairs(BOUND_FRAMES) do
            heldFrames[name] = rawget(_G, name);
            _G[name] = { Bind = function(_, bound) store = bound; end };
        end
        C_AddOns.LoadAddOn = function(name)
            if (name == "DebindUI" and ui == nil) then
                ui = ctx.RunDebindUIFiles(raised);
                local ok, err = pcall(ctx.RunDebindUIMain, ui);
                check(ok or raised, "Main.lua raised: " .. tostring(err));
                frames.fireEvent("ADDON_LOADED", "DebindUI");
            end
            return true;
        end;
        local ok, err = pcall(fn, function()
            if (store) then
                store:Flush();
                return store.model.state, ui;
            end
        end);
        C_AddOns.LoadAddOn = real;
        if (ui and ui.Inputs) then
            ui.Inputs.Stop(ui.Core);
        end
        for _, name in ipairs(BOUND_FRAMES) do
            _G[name] = heldFrames[name];
        end
        _G.DebindUIVars, _G.DebindUIVars2, DebindPrivate.windowStands = held, held2, heldStands;
        check(ok, tostring(err));
    end

    -- A signal sent is not a window: this one has the listener on the other end be DebindUI's own, from
    -- the files the build being tested has.
    test("every door loads DebindUI and has it open the window, on the panel the door names", function()
        for _, door in ipairs(Doors()) do
            WithDebindUI(nil, function(state)
                check(state() == nil, "DebindUI was in before " .. door[1]);
                local raised, said = Press(door[2]);
                check(not raised and said == "", door[1] .. " raised or said: " .. said);
                local now = state();
                check(now and now.window.open == true, door[1] .. " opened no window");
                check(now.window.settings == (door[1] == "/deb settings"), door[1] .. ": settings " .. tostring(now.window.settings));
                check(now.window.panel == "overview", door[1] .. " opened on " .. tostring(now.window.panel));
            end);
        end
    end);

    test("a login behind on the changelog loads DebindUI and has it show the page and no window", function()
        WithDebindUI(nil, function(state)
            WithChangelogSeen(Constants.CHANGELOG_VERSION - 1, function()
                DebindPrivate.ShowChangelogIfUnread();
                local now = state();
                check(now and now.help.topic == "changelog", "the page is not up");
                check(now.window.open == false, "the window opened with it");
            end);
        end);
    end);

    --- The files a raise in which left every door sending its signal to nobody: one the store is built of,
    --- the one that listens, and one `Main.lua` calls into.
    local BREAKS_THE_WINDOW = { "Model/Root.lua", "Model/Inputs.lua", "Frames/StaticPopups.lua" };

    test("a door over a DebindUI one of whose files raised tells the reader in chat and raises, at every press", function()
        for _, file in ipairs(BREAKS_THE_WINDOW) do
            WithDebindUI(nil, function()
                for _, door in ipairs(Doors()) do
                    local raised, said;
                    local requests = WindowRequests(function()
                        raised, said = Press(door[2]);
                    end);
                    local where = file .. ", " .. door[1];
                    check(raised, where .. " went through quietly");
                    check(said:find(DebindPrivate.L["UI_ADDON_LOAD_FAILED"], 1, true), where .. " said: " .. said);
                    check(requests == 0, where .. " asked for a window that does not stand");
                end
            end, file);
        end
    end);

    test("a login over a DebindUI one of whose files raised reports it once and says nothing in chat", function()
        local errors = require("wow_shim").world.reportedErrors;
        for _, file in ipairs(BREAKS_THE_WINDOW) do
            local before, asked = #errors, 0;
            local ok, err = pcall(WithDebindUI, nil, function()
                WithChangelogSeen(0, function()
                    local raised, said = Press(function()
                        for _ = 1, 3 do
                            asked = asked + ChangelogRequests();
                        end
                    end);
                    check(not raised and said == "", file .. ": raised or said " .. said);
                end);
            end, file);
            DebindPrivate.changelogLoadFailed = nil;
            local reported = {};
            while (#errors > before) do
                reported[#reported + 1] = table.remove(errors, before + 1);
            end
            check(ok, tostring(err));
            check(asked == 0, file .. ": asked for the page " .. asked .. " times");
            check(#reported == 1 and reported[1]:find("INCOMPLETE", 1, true), file .. ": reported " .. table.concat(reported, " | "));
        end
    end);

    --- **What a reader coming from 4.2 has on disk**: a profile at dbver 8, and the window's table in the
    --- core's `DebindUIVars` with every field 4.2 writes. `DebindUIVars2` is in no file yet.
    test("the first window after 4.2 keeps the closed tips and the added spells, and nothing else of its table", function()
        local uiVars = {
            version = 1,
            main = { pos = { x = 10, y = 20 }, binSort = "key", storageView = "key" },
            spellPicker = { pos = { x = 3, y = 4 }, filters = { spell = { showOffSpec = true } } },
            tipsSeen = { settingsGear = true },
            userSpells = { [8690] = true },
        };
        local db = _G.DebindVars;
        WithDebindUI(uiVars, function(state)
            _G.DebindVars = { dbver = 8, options = {}, layers = {}, characters = {}, migrated = {} };
            DebindPrivate.InitDB();
            check(not DebindPrivate.migrationFailed and _G.DebindVars.dbver == Constants.DB_VERSION, "the profile did not migrate");
            DebindPublic:ToggleUI();
            local now, ui = state();
            check(now and now.window.open == true, "the window did not open");
            local vars = _G.DebindUIVars2;
            check(type(vars) == "table" and ui.GetUIVars() == vars, "DebindUIVars2 is not what the window holds");
            check(vars.version == Constants.UI_VARS_VERSION, "version " .. tostring(vars.version));
            check(vars.tipsSeen and vars.tipsSeen.settingsGear == true, "the closed tip was lost");
            check(vars.userSpells and vars.userSpells[8690] == true, "the added spell was lost");
            check(vars.main == nil and vars.spellPicker == nil, "a position or a filter came across");
            check(_G.DebindUIVars == nil, "DebindUIVars was left to be carried again");
        end);
        _G.DebindVars = db;
        DebindPrivate.InitDB();
    end);

    return T;
end
