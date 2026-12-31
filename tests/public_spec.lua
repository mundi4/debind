-- `DebindPublic:ToggleUI`, the door `/deb` and the addon compartment button both come through.
-- No WoW client needed.
--
-- **Loaded with `Public.lua`** (`run.lua`, `cliqueFake`), which nothing else in the pipeline reads.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;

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

    --- **A case that holds a release back.** It is red on purpose, in both runs, with the reason, and the
    --- game raises nothing over it. `npm run check -- --release` runs the specs before a tag is packaged.
    local function Deferred(what, why)
        error("DEFERRED: " .. what .. " -- " .. why, 0);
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

    -- **DebindUI is not packaged yet** (`.pkgmeta`), so a released build has no window behind its doors,
    -- and a release like that must not go out. Settled when the window is packaged and a released
    -- build's doors open it.
    test("every door opens the window, in a development build and in a release", function()
        local shut = {};
        for _, door in ipairs(Doors()) do
            local raised, said;
            local requests = WindowRequests(function()
                raised, said = Press(door[2]);
            end);
            check(not raised, door[1] .. " raised");
            check(said == "", door[1] .. " said: " .. said);
            if (Constants.DEBUG) then
                check(requests == 1, door[1] .. " asked for the window " .. requests .. " times");
            elseif (requests ~= 1) then
                shut[#shut + 1] = door[1];
            end
        end
        if (Constants.DEBUG or #shut > 0) then
            Deferred("a released build's doors open no window",
                "DebindUI is not packaged yet, and a release without a window must not go out");
        end
    end);

    -- **DebindUI switched off in the AddOns list is the reader's choice, not a defect**: the door says so in
    -- chat and raises nothing. Any other reason a load fails (a folder gone, a file that raised) stays a raise.
    test("every door tells the reader in chat that DebindUI is turned off, and raises nothing", function()
        if (not Constants.DEBUG) then
            return;
        end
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

    test("a door over an addon that failed to load for any other reason still raises", function()
        if (not Constants.DEBUG) then
            return;
        end
        local real = C_AddOns.LoadAddOn;
        C_AddOns.LoadAddOn = function() return false, "MISSING"; end;
        local raised = Press(function() DebindPublic:ToggleUI(); end);
        C_AddOns.LoadAddOn = real;
        check(raised, "a missing DebindUI went through quietly");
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
        if (Constants.DEBUG) then
            check(counts.OnOverviewRequested == 1, "/deb overview asked for the overview " .. counts.OnOverviewRequested .. " times");
            check(said == "", "/deb overview said: " .. said);
        else
            check(counts.OnOverviewRequested == 0, "/deb overview asked for a window a released build does not have");
        end
    end);

    test("/deb settings asks for the settings screen, and never closes the window", function()
        local raised, said;
        local counts = RequestCounts(function()
            raised, said = Press(function() SlashCmdList["DEBIND"]("Settings"); end);
        end);
        check(not raised, "/deb settings raised");
        check(counts.OnWindowRequested == 0, "/deb settings asked for the toggle");
        if (Constants.DEBUG) then
            check(counts.OnSettingsRequested == 1, "/deb settings asked for the settings " .. counts.OnSettingsRequested .. " times");
            check(said == "", "/deb settings said: " .. said);
        else
            check(counts.OnSettingsRequested == 0, "/deb settings asked for a window a released build does not have");
        end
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
            if (Constants.DEBUG) then
                check(said[name]:find(DebindPrivate.L["CANNOT_OPEN_WITH_GAME_MENU"], 1, true), name .. " said: " .. said[name]);
            end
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

    test("the login asks for the changelog while the account has not read this number, and only in a development build", function()
        WithChangelogSeen(Constants.CHANGELOG_VERSION - 1, function()
            local count, raised = ChangelogRequests();
            check(not raised, "it raised");
            check(count == (Constants.DEBUG and 1 or 0), "asked " .. count .. " times");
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
        if (not Constants.DEBUG) then
            return;
        end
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
        if (not Constants.DEBUG) then
            return;
        end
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
        if (not Constants.DEBUG) then
            return;
        end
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

    return T;
end
