-- The core's own signals (`Signals.lua`): who announces what, and the registry rules a listener can
-- trip over. The registry here is a copy of Blizzard's (`blizzard/CallbackRegistry.lua`), and the
-- order it calls listeners in and what it does with one that raises are the shim's stand-ins for
-- `secureexecuterange` and `securecallfunction` (`wow_shim.lua`); the rules below are what keeps
-- those from parting from the game where no other spec would see it.

return function(DebindPrivate, DebindStorage)
    local Constants = DebindPrivate.Constants;
    local K = Constants.REBUILD;
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local Signals = DebindPrivate.Signals;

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

    local ME = "Player-1-SIGNALS";
    _G.UnitGUID = function() return ME; end
    _G.DebindVars = {
        dbver = Constants.DB_VERSION,
        options = {},
        layers = { account = { GENERAL = { [0] = {
            { type = Constants.SPELL, value = 585, key = "F1", seq = 1 },
        } } } },
        characters = { [ME] = { switches = {} } },
        migrated = {},
        switches = { account = { GENERAL = { [0] = {} } } },
    };
    DebindPrivate.InitDB();

    --- How many times each declared signal went out while `fn` ran, by name.
    local function Heard(fn)
        local counts, owner = {}, {};
        for name in pairs(Signals.Event) do
            counts[name] = 0;
            Signals:RegisterCallback(name, function() counts[name] = counts[name] + 1; end, owner);
        end
        local ok, err = pcall(fn);
        for name in pairs(Signals.Event) do
            Signals:UnregisterCallback(name, owner);
        end
        if (not ok) then
            error(err, 0);
        end
        return counts;
    end

    --- The signals in `counts` that went out, other than those named in `expected`, as a string.
    local function Others(counts, expected)
        local list = {};
        for name, count in pairs(counts) do
            if (count > 0 and not expected[name]) then
                list[#list + 1] = name .. " x" .. count;
            end
        end
        table.sort(list);
        return table.concat(list, ", ");
    end

    ---------------------------------------------------------------------------
    -- Who announces what
    ---------------------------------------------------------------------------

    -- **First, since the login's own build is the queued one this asks about.**
    --
    -- **Defect 5 of the gate's first build**: every build of `EVERYTHING` -- the login's, the one owed
    -- after a fight -- also announced that the names the game gives actions may have moved, and every
    -- list listening rebuilt itself after every fight that owed a rebuild. Nothing on this branch
    -- shows a name a build could move, so no such signal goes out at all.
    test("a build of everything announces that it built and nothing else", function()
        local counts = Heard(function()
            check(frames.fireEvent("PLAYER_LOGIN") > 0, "nothing is listening for PLAYER_LOGIN");
            frames.drainTimers();
            check(DebindPrivate.UpdateBindings(K.EVERYTHING, true) == true, "the forced build declined");
        end);
        check(counts.OnBindingsUpdated == 2, "built " .. counts.OnBindingsUpdated .. " times");
        local others = Others(counts, { OnBindingsUpdated = true });
        check(others == "", "a build of everything also announced " .. others);
    end);

    test("a specialization change is announced at the event, ahead of its rebuild", function()
        frames.drainTimers();
        local built;
        local counts = Heard(function()
            check(frames.fireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED") > 0, "nobody is listening");
            built = DebindPrivate.IsUpdateBindingsQueued();
        end);
        check(counts.OnSpecializationChanged == 1, "announced " .. counts.OnSpecializationChanged .. " times");
        check(counts.OnBindingsUpdated == 0, "the rebuild ran at the event");
        check(built, "the event queued no rebuild");
        frames.drainTimers();
    end);

    test("a rebuild refused in a fight announces that it is owed", function()
        frames.drainTimers();
        shim.world.inCombat = true;
        local counts = Heard(function()
            DebindPrivate.UpdateBindings(K.OPTIONS);
            frames.drainTimers();
        end);
        shim.world.inCombat = false;
        DebindPrivate.RebuildAfterCombat();
        frames.drainTimers();
        check(counts.OnBindingsSuspended == 1, "announced " .. counts.OnBindingsSuspended .. " times");
        check(counts.OnBindingsUpdated == 0, "a refused rebuild announced it had built");
    end);

    -- **What a screen's "changes wait for the fight" notice stands on**: the flag has no signal of its own
    -- for being cleared, so the rebuild it owes has to end in one of the two signals, whichever way the
    -- next frame falls. DebindUI reads the flag when OnBindingsUpdated or OnBindingsSuspended moves it.
    test("a rebuild owed by a fight ends in OnBindingsUpdated with the flag cleared, or in OnBindingsSuspended with it kept", function()
        frames.drainTimers();
        shim.world.inCombat = true;
        DebindPrivate.UpdateBindings(K.OPTIONS);
        frames.drainTimers();
        check(DebindPrivate.updateBindingsSuspended == true, "bad premise: nothing is owed");

        shim.world.inCombat = false;
        local counts = Heard(function()
            DebindPrivate.RebuildAfterCombat();
            frames.drainTimers();
        end);
        check(counts.OnBindingsUpdated == 1, "the owed rebuild announced " .. counts.OnBindingsUpdated .. " builds");
        check(not DebindPrivate.updateBindingsSuspended, "the flag stands after the owed rebuild built");

        shim.world.inCombat = true;
        DebindPrivate.UpdateBindings(K.OPTIONS);
        frames.drainTimers();
        shim.world.inCombat = false;
        DebindPrivate.RebuildAfterCombat();
        shim.world.inCombat = true;
        counts = Heard(function()
            frames.drainTimers();
        end);
        shim.world.inCombat = false;
        check(counts.OnBindingsSuspended == 1 and counts.OnBindingsUpdated == 0,
            "a fight back in before the owed rebuild announced " .. counts.OnBindingsSuspended .. " refusals and "
            .. counts.OnBindingsUpdated .. " builds");
        check(DebindPrivate.updateBindingsSuspended == true, "the flag was dropped by a refusal");
        DebindPrivate.RebuildAfterCombat();
        frames.drainTimers();
    end);

    -- **The store announces its own writes**, whatever reached them: nothing on this branch draws
    -- the entries, and the screen that will must not have to know every door into them.
    test("each write to the stored entries announces once, and a write that moved nothing does not", function()
        local entry;
        local function Store(fn)
            return Heard(fn).OnStoreChanged;
        end
        check(Store(function() entry = DebindStorage.CreateEntry(); end) == 1, "making an entry");
        check(entry, "no entry was made");
        check(Store(function() DebindStorage.SetEntryText(entry, "Named", nil); end) == 1, "naming it");
        check(Store(function() DebindStorage.SetEntryText(entry, " Named ", ""); end) == 0,
            "naming it the same again announced");
        check(Store(function() DebindStorage.RemoveEntryActions(entry, {}); end) == 0,
            "removing nothing announced");
        local actions = {};
        DebindStorage.ForEachPayloadLayer(entry.payload, function(_, _, _, _, list)
            for _, action in ipairs(list) do
                actions[action] = true;
            end
        end);
        check(next(actions) ~= nil, "the premise is gone: the entry holds no action");
        check(Store(function() DebindStorage.RemoveEntryActions(entry, actions); end) == 1, "removing its actions");
        check(Store(function() DebindStorage.DeleteEntry(entry.id); end) == 1, "deleting it");
        check(Store(function() DebindStorage.DeleteEntry(entry.id); end) == 0, "deleting it again announced");
    end);

    ---------------------------------------------------------------------------
    -- The registry
    ---------------------------------------------------------------------------

    -- **A name nobody declared raises at the call**, which is what makes a typo in a publisher or a
    -- listener loud instead of a signal going nowhere.
    test("a signal that was never declared raises", function()
        local ok = pcall(Signals.TriggerEvent, Signals, "OnProfileChanges");
        check(not ok, "an undeclared signal went out without a word");
    end);

    test("a listener that raises is reported, and the others are still called", function()
        local first, second = {}, {};
        local heard = 0;
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function() error("listener failed"); end, first);
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function() heard = heard + 1; end, second);
        local before = #shim.world.reportedErrors;
        local ok = pcall(Signals.TriggerEvent, Signals, Signals.Event.OnStoreChanged);
        local reported = #shim.world.reportedErrors - before;
        while (#shim.world.reportedErrors > before) do
            table.remove(shim.world.reportedErrors);
        end
        Signals:UnregisterCallback(Signals.Event.OnStoreChanged, first);
        Signals:UnregisterCallback(Signals.Event.OnStoreChanged, second);
        check(ok, "the send raised at its caller");
        check(heard == 1, "the other listener heard " .. heard .. " times");
        check(reported == 1, "the raise was reported " .. reported .. " times");
    end);

    test("an owner holds one callback for a signal, and registering again replaces it", function()
        local owner = {};
        local old, new = 0, 0;
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function() old = old + 1; end, owner);
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function() new = new + 1; end, owner);
        Signals:TriggerEvent(Signals.Event.OnStoreChanged);
        Signals:UnregisterCallback(Signals.Event.OnStoreChanged, owner);
        check(old == 0 and new == 1, "the first was called " .. old .. " times and the second " .. new);
    end);

    -- **Sent several times, so the two listeners come in either order at least once**: the order is
    -- not promised.
    test("a callback registered during a send, new or again, waits for the next send", function()
        local registrar, registered = {}, {};
        local send, inItsOwnSend, later = 0, 0, 0;
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function() end, registered);
        Signals:RegisterCallback(Signals.Event.OnStoreChanged, function()
            local madeIn = send;
            Signals:RegisterCallback(Signals.Event.OnStoreChanged, function()
                if (madeIn == send) then
                    inItsOwnSend = inItsOwnSend + 1;
                else
                    later = later + 1;
                end
            end, registered);
        end, registrar);
        for i = 1, 4 do
            send = i;
            Signals:TriggerEvent(Signals.Event.OnStoreChanged);
        end
        Signals:UnregisterCallback(Signals.Event.OnStoreChanged, registrar);
        Signals:UnregisterCallback(Signals.Event.OnStoreChanged, registered);
        check(inItsOwnSend == 0, "called by the send it was registered in " .. inItsOwnSend .. " times");
        check(later > 0, "never called after the send it was registered in");
    end);

    -- Sent several times for the same reason as the one above: the case that matters is the send in
    -- which the one taking the other off goes first.
    test("a callback taken off during a send is not called after it", function()
        local remover, removed = {}, {};
        local removerWentFirst, calledAfter = 0, 0;
        for _ = 1, 4 do
            local calls, gone = 0, false;
            Signals:RegisterCallback(Signals.Event.OnStoreChanged, function()
                calls = calls + 1;
                if (gone) then
                    calledAfter = calledAfter + 1;
                end
            end, removed);
            Signals:RegisterCallback(Signals.Event.OnStoreChanged, function()
                if (calls == 0) then
                    removerWentFirst = removerWentFirst + 1;
                end
                Signals:UnregisterCallback(Signals.Event.OnStoreChanged, removed);
                gone = true;
            end, remover);
            Signals:TriggerEvent(Signals.Event.OnStoreChanged);
            Signals:TriggerEvent(Signals.Event.OnStoreChanged);
            Signals:UnregisterCallback(Signals.Event.OnStoreChanged, remover);
        end
        check(removerWentFirst > 0, "the premise is gone: the one taking the other off never went first");
        check(calledAfter == 0, "called " .. calledAfter .. " times after it was taken off");
    end);

    return T;
end
