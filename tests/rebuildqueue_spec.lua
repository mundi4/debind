-- When a rebuild runs (`giving-every-rebuild-a-reason.md`): a caller names what changed, and that
-- decides whether it builds now or on the next frame, and whether a build that runs in between
-- settles it.
--
-- Builds are counted off `OnBindingsUpdated`, which the rebuild fires once at its end and nothing
-- else fires. What each build took is read off its report to the bench, which a stand-in here
-- records.
--
-- What stays out of reach here and in the kit alike: that the client has not locked down yet in
-- `PLAYER_REGEN_DISABLED`. That is a measurement (`what-the-game-has-ready-at-login.md`), and the
-- kit cannot start a fight.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local K = Constants.REBUILD;
    local shim = require("wow_shim");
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

    local ME = "Player-1-REBUILDQUEUE";

    _G.UnitGUID = function() return ME; end
    _G.DebindVars = {
        dbver = Constants.DB_VERSION,
        options = {},
        layers = { account = { GENERAL = { [0] = {
            { key = "F1", type = Constants.SPELL, value = 585, seq = 1 },
        } } } },
        characters = { [ME] = { switches = {} } },
        migrated = {},
        switches = { account = { GENERAL = { [0] = {} } } },
    };
    DebindPrivate.InitDB();
    DebindPrivate.ShowMigrationDialogIfPending = DebindPrivate.ShowMigrationDialogIfPending or function() end;

    local built, suspendedNotices = 0, 0;
    local counter = {};
    DebindPrivate.RegisterCallback(counter, "OnBindingsUpdated", function()
        built = built + 1;
    end);
    DebindPrivate.RegisterCallback(counter, "OnBindingsSuspended", function()
        suspendedNotices = suspendedNotices + 1;
    end);

    --- What each build took, in order: `{ kinds, scope, built }`, `scope` nil for the whole profile.
    local taken = {};
    DebindPrivate.Bench = {
        Ask = function() return nil; end,
        Report = function(name, ...)
            if (name == "rebuildTaken") then
                local kinds, scope, ok = ...;
                taken[#taken + 1] = { kinds = kinds, scope = scope, built = ok };
            end
        end,
    };

    --- Every case starts out of combat, with nothing queued and nothing owed.
    local function Fresh()
        shim.world.inCombat = false;
        frames.drainTimers();
        frames.drainTimers();
        DebindPrivate.updateBindingsSuspended = nil;
        built, suspendedNotices = 0, 0;
        for i = #taken, 1, -1 do taken[i] = nil; end
    end

    local function Names(set)
        local list = {};
        for name in pairs(set or {}) do list[#list + 1] = tostring(name); end
        table.sort(list);
        return table.concat(list, ",");
    end

    -- **First, since it is the login's own build.** Login is queued like everything else: in a
    -- fight our `PLAYER_REGEN_DISABLED` builds it before the lockdown, and what it builds for is
    -- not a value that comes late, so nothing is left owed (`what-the-game-has-ready-at-login.md`).
    test("the login queues its build, and the start of a fight builds it with nothing owed", function()
        check(frames.fireEvent("PLAYER_LOGIN") > 0, "nothing is listening for PLAYER_LOGIN");
        check(built == 0, "the login built on the spot: " .. built);
        check(DebindPrivate.IsUpdateBindingsQueued(), "the login queued nothing");
        check(frames.fireEvent("PLAYER_REGEN_DISABLED") > 0, "nobody is listening for PLAYER_REGEN_DISABLED");
        check(built == 1, "the start of the fight did not build the login: " .. built);
        check(taken[1] and taken[1].kinds == K.EVERYTHING and taken[1].scope == nil,
            "the login asked for " .. tostring(taken[1] and taken[1].kinds));
        shim.world.inCombat = true;
        frames.drainTimers();
        check(built == 1, "built again in combat: " .. built);
        check(not DebindPrivate.IsUpdateBindingsQueued(), "something is still queued");
        shim.world.inCombat = false;
        frames.fireEvent("PLAYER_REGEN_ENABLED");
        frames.drainTimers();
        check(built == 1, "the end of the fight built what nobody owed: " .. built);
    end);

    test("an edit builds on the spot", function()
        Fresh();
        check(DebindPrivate.UpdateBindings(K.ACTIONS) == true, "an edit did not build");
        check(built == 1, "built " .. built .. " times");
        DebindPrivate.UpdateBindings(K.SWITCHES);
        check(built == 2, "a switch edit did not build: " .. built);
        frames.drainTimers();
        check(built == 2, "an edit built again on the next frame: " .. built);
    end);

    test("other changes queue, and changes in one frame build once", function()
        Fresh();
        check(DebindPrivate.UpdateBindings(K.OPTIONS) == nil, "a queued request answered as though it built");
        DebindPrivate.UpdateBindings(K.CVAR);
        DebindPrivate.UpdateBindings(K.OPTIONS);
        check(built == 0, "built on the spot: " .. built);
        check(DebindPrivate.IsUpdateBindingsQueued(), "nothing is queued");
        frames.drainTimers();
        check(built == 1, "three requests in one frame built " .. built .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "still queued after it built");
        check(#taken == 1 and taken[1].kinds == K.OPTIONS + K.CVAR,
            "the build took " .. tostring(taken[1] and taken[1].kinds));
    end);

    -- **One request without a scope makes the whole bundle the whole profile.** Kept as a union of
    -- the scopes alone, the request for everything would be lost.
    test("what one build takes is every kind and the union of every scope", function()
        Fresh();
        DebindPrivate.UpdateBindings(K.CVAR, { keys = { F1 = true } });
        DebindPrivate.UpdateBindings(K.FLYOUTS, { flyouts = { [5] = true }, keys = { F2 = true } });
        DebindPrivate.UpdateBindings(K.MACROS, { macros = { Heal = true } });
        frames.drainTimers();
        local first = taken[1];
        check(first and first.kinds == K.CVAR + K.FLYOUTS + K.MACROS, "kinds " .. tostring(first and first.kinds));
        check(first.scope, "three scoped requests came out as the whole profile");
        check(Names(first.scope.keys) == "F1,F2", "keys " .. Names(first.scope.keys));
        check(Names(first.scope.flyouts) == "5", "flyouts " .. Names(first.scope.flyouts));
        check(Names(first.scope.macros) == "Heal", "macros " .. Names(first.scope.macros));

        DebindPrivate.UpdateBindings(K.CVAR, { keys = { F1 = true } });
        DebindPrivate.UpdateBindings(K.OPTIONS);
        frames.drainTimers();
        check(taken[2] and taken[2].kinds == K.CVAR + K.OPTIONS, "kinds " .. tostring(taken[2] and taken[2].kinds));
        check(taken[2].scope == nil, "a request for the whole profile was folded into a scope");
    end);

    test("a forced build settles a request for a value it has already read", function()
        Fresh();
        -- `UPDATE_MACROS` queues: the macro store is read by the build, and the forced build
        -- below reads it as it stands.
        check(frames.fireEvent("UPDATE_MACROS") > 0, "nobody is listening for UPDATE_MACROS");
        check(built == 0, "the event built on the spot");
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, nil, true) == true, "the forced build declined");
        check(built == 1, "the forced build did not run: " .. built);
        frames.drainTimers();
        check(built == 1, "the queued rebuild ran again after the forced one: " .. built);
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a rebuild is still queued");
    end);

    -- **The half that keeps the one above from settling everything.** A level up can teach a spell
    -- the client has not answered for yet when the event comes, so the queued rebuild is the one that
    -- reads it, and a forced build in the same frame must leave it standing.
    test("a forced build leaves a rebuild queued for a value that may come later", function()
        Fresh();
        check(frames.fireEvent("PLAYER_LEVEL_UP") > 0, "nobody is listening for PLAYER_LEVEL_UP");
        DebindPrivate.UpdateBindings(K.OPTIONS, { keys = { F1 = true } });
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, nil, true) == true, "the forced build declined");
        check(DebindPrivate.IsUpdateBindingsQueued(), "the level up's rebuild was settled by the forced one");
        frames.drainTimers();
        check(built == 2, "built " .. built .. " times, not the forced one and the queued one");
        check(taken[2] and taken[2].kinds == K.SPELLS and taken[2].scope == nil,
            "the queued build took " .. tostring(taken[2] and taken[2].kinds));
    end);

    -- **`EVERYTHING` is not a late value**, so a forced build of it settles itself. The kit forces one
    -- before every case, and each would otherwise build a second time on the next frame.
    test("a forced build of everything leaves nothing to build after it", function()
        Fresh();
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, nil, true) == true, "the forced build declined");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a forced build queued another");
        frames.drainTimers();
        check(built == 1, "built " .. built .. " times");
    end);

    test("a specialization change waits a frame like the other values that may come later", function()
        Fresh();
        check(frames.fireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED") > 0, "nobody is listening");
        check(built == 0, "the event built on the spot: " .. built);
        DebindPrivate.UpdateBindings(K.EVERYTHING, nil, true);
        check(DebindPrivate.IsUpdateBindingsQueued(), "the forced build settled the specialization change");
        frames.drainTimers();
        check(built == 2, "built " .. built .. " times");
        check(taken[2] and taken[2].kinds == K.TALENTS, "the queued build took " .. tostring(taken[2] and taken[2].kinds));
    end);

    -- **The queued build is the one a late value waits for**, so it settles the request. Kept, the
    -- request would queue itself again every frame for good.
    test("the queued build of a value that may come later does not queue itself again", function()
        Fresh();
        frames.fireEvent("PLAYER_LEVEL_UP");
        frames.drainTimers();
        check(built == 1, "built " .. built .. " times");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "the queued build queued itself again");
        frames.drainTimers();
        check(built == 1, "built again on the frame after: " .. built);
    end);

    test("a request after a build in the same frame is queued again", function()
        Fresh();
        DebindPrivate.UpdateBindings(K.OPTIONS);
        check(DebindPrivate.UpdateBindings(K.EVERYTHING, nil, true) == true, "the forced build declined");
        DebindPrivate.UpdateBindings(K.OPTIONS);
        check(DebindPrivate.IsUpdateBindingsQueued(), "the request after the build was taken as settled");
        frames.drainTimers();
        check(built == 2, "built " .. built .. " times, not the forced one and the one after it");
    end);

    test("a build refused in combat answers false and owes the rebuild", function()
        Fresh();
        shim.world.inCombat = true;
        check(DebindPrivate.UpdateBindings(K.ACTIONS) == false, "a refused build did not answer false");
        check(built == 0, "built in combat: " .. built);
        check(DebindPrivate.updateBindingsSuspended == true, "nothing is owed after the fight");
        check(suspendedNotices == 1, "the refusal raised " .. suspendedNotices .. " notices");
        check(DebindPrivate.UpdateBindings(K.OPTIONS, nil, true) == false, "a refused forced build did not answer false");
    end);

    -- **The handler is the last moment before the lockdown** (`what-the-game-has-ready-at-login.md`):
    -- the next frame, where the queued rebuild would run, is already locked.
    test("the start of a fight builds what is queued, and nothing is owed after it", function()
        Fresh();
        DebindPrivate.UpdateBindings(K.OPTIONS);
        frames.fireEvent("PLAYER_REGEN_DISABLED");
        check(built == 1, "the queued rebuild was not built before the lockdown: " .. built);
        shim.world.inCombat = true;
        frames.drainTimers();
        check(built == 1, "built again in combat: " .. built);
        check(not DebindPrivate.updateBindingsSuspended, "a rebuild is owed after the fight");
    end);

    test("the start of a fight with nothing queued builds nothing", function()
        Fresh();
        frames.fireEvent("PLAYER_REGEN_DISABLED");
        check(built == 0, "built with nothing queued: " .. built);
    end);

    -- **Held without a word.** Nobody changed anything the window would say waits for the fight, so
    -- neither the notice nor the flag it reads goes up, and a timer would only spin through the fight
    -- refusing. The kit's runner waits on `IsUpdateBindingsQueued`, and nothing builds next frame.
    test("a value that may come later waits out the fight in silence", function()
        Fresh();
        frames.fireEvent("PLAYER_LEVEL_UP");
        frames.fireEvent("PLAYER_REGEN_DISABLED");
        check(built == 1, "the queued rebuild was not built before the lockdown: " .. built);
        shim.world.inCombat = true;
        frames.drainTimers();
        check(built == 1, "built in combat: " .. built);
        check(not DebindPrivate.updateBindingsSuspended, "the held value raised the flag the notice reads");
        check(suspendedNotices == 0, "the held value raised " .. suspendedNotices .. " notices");
        check(not DebindPrivate.IsUpdateBindingsQueued(), "a build is said to be coming in a locked frame");
        check(#frames.timers == 0, "the timer armed itself again in the fight");
        shim.world.inCombat = false;
        frames.fireEvent("PLAYER_REGEN_ENABLED");
        frames.drainTimers();
        check(built == 2, "the end of the fight did not build the held value: " .. built);
        check((bit.band(taken[2].kinds, K.SPELLS)) ~= 0, "the build after the fight took " .. tostring(taken[2].kinds));
    end);

    -- **A refusal drops the held values with the rest**: what it owes after the fight is everything.
    test("a change in the fight is refused with the held values, and everything is built after", function()
        Fresh();
        frames.fireEvent("PLAYER_LEVEL_UP");
        frames.fireEvent("PLAYER_REGEN_DISABLED");
        shim.world.inCombat = true;
        DebindPrivate.UpdateBindings(K.OPTIONS);
        frames.drainTimers();
        check(DebindPrivate.updateBindingsSuspended == true, "the change in the fight is not owed");
        check(suspendedNotices == 1, "the change in the fight raised " .. suspendedNotices .. " notices");
        shim.world.inCombat = false;
        frames.fireEvent("PLAYER_REGEN_ENABLED");
        check(built == 1, "the end of the fight built on the spot: " .. built);
        frames.drainTimers();
        check(built == 2, "the end of the fight did not build: " .. built);
        check(taken[#taken].kinds == K.EVERYTHING, "the build after the fight took " .. tostring(taken[#taken].kinds));
    end);

    test("forceSync builds whatever was asked for", function()
        Fresh();
        check(DebindPrivate.UpdateBindings(K.OPTIONS, nil, true) == true, "forceSync did not build");
        check(built == 1, "built " .. built .. " times");
    end);

    if (Constants.DEBUG) then
        test("a request naming no kind, or one outside the table, is refused", function()
            Fresh();
            for _, kinds in ipairs({ "nil", "actionsEdited", 0, 2 ^ 11, 1.5, -1 }) do
                local given = (kinds ~= "nil") and kinds or nil;
                check(not pcall(DebindPrivate.UpdateBindings, given), "took " .. tostring(kinds));
            end
            check(not pcall(DebindPrivate.UpdateBindings, K.ACTIONS, { units = {} }), "took a scope field nobody fills");
            check(not pcall(DebindPrivate.UpdateBindings, K.ACTIONS, { keys = "F1" }), "took a scope that is not a set");
            check(built == 0, "built " .. built .. " times");
            check(not DebindPrivate.IsUpdateBindingsQueued(), "a refused request was queued");
        end);
    else
        -- A user's build does not stop the edit that asked. It cannot say what changed, so it
        -- builds everything, a frame later.
        test("a request naming no kind is queued as everything", function()
            Fresh();
            check(DebindPrivate.UpdateBindings("actionsEdited") == nil, "the unknown request built on the spot");
            frames.drainTimers();
            check(built == 1, "built " .. built .. " times");
            check(taken[1].kinds == K.EVERYTHING and taken[1].scope == nil,
                "the unknown request was taken as " .. tostring(taken[1].kinds));
        end);
    end

    Fresh();
    DebindPrivate.Bench = nil;
    DebindPrivate.UnregisterCallback(counter, "OnBindingsUpdated");
    DebindPrivate.UnregisterCallback(counter, "OnBindingsSuspended");
    return T;
end
