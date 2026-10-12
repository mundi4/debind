-- The bench watching other addons (`building-the-dev-tool-base.md` step 5): which addon registers which
-- events, and what reaches Blizzard's state driver manager.
--
-- **The stacks here are written, not the client's.** `debugstack` is the client's and its line form
-- was not measured, so the spec hands the hook stacks in the forms a line plausibly takes, and the
-- kit holds what the client actually prints (`DebindDev/Tests/Bench.lua`).

return function(_, _, ctx)
    local frames = require("wow_frames");
    local LoadBench = dofile(ctx.root .. "/benchaddon.lua");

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

    local function Stack(addon)
        return table.concat({
            "[Interface/AddOns/!!DebindBench/Watch.lua]:40: in function <Interface/AddOns/!!DebindBench/Watch.lua:38>",
            "[Interface/AddOns/" .. addon .. "/Core.lua]:12: in function 'Init'",
        }, "\n");
    end

    --- Runs `fn(bench, run)` with a fresh bench and a `debugstack` that answers `run.stack`, then
    --- puts back what a test may change even when `fn` raises. `run.loadMark` is the recording from
    --- just before the bench loaded; `run.stacks` counts the `debugstack` calls.
    local function WithBench(fn)
        local run = { stacks = 0, stack = Stack("Foo") };
        run.early = CreateFrame("Frame");
        run.loadMark = frames.mark();
        local bench = LoadBench(ctx);
        local realPrint, realStack = _G.print, _G.debugstack;
        run.printed = {};
        _G.print = function(text)
            run.printed[#run.printed + 1] = (tostring(text):gsub("^.-|r ", ""));
        end
        _G.debugstack = function()
            run.stacks = run.stacks + 1;
            return run.stack;
        end
        function run.Loaded(addon)
            for _, entry in ipairs(frames.since(run.loadMark)) do
                if (entry.kind == "RegisterEvent" and entry.name == "ADDON_LOADED") then
                    entry.frame:GetScript("OnEvent")(entry.frame, "ADDON_LOADED", addon);
                    return;
                end
            end
            error("the bench listens for no ADDON_LOADED");
        end
        function run.Events()
            local db = _G.DebindBenchDB;
            local record = db and db.records and db.records.addonEvents;
            return record and record.addons;
        end
        function run.Manager()
            local db = _G.DebindBenchDB;
            return db and db.records and db.records.stateDriverManager;
        end

        local ok, err = pcall(fn, bench, run);

        bench.Watch(false);
        _G.debugstack = realStack;
        _G.print = realPrint;
        _G.DebindBenchDB = nil;
        if (not ok) then
            error(err, 0);
        end
    end

    -- **An addon's own call is put down to it; one Blizzard's code made on its behalf names both**, so
    -- a Blizzard addon it loaded or a template it used does not swell its own count, and a driver
    -- handed over through `RegisterAttributeDriver` still says whose it is.
    test("the caller is the innermost addon, and Blizzard's code between says it came through", function()
        local bench = LoadBench(ctx);
        local cases = {
            { "[Interface/AddOns/Foo/Core.lua]:12: in function 'Init'", "Foo" },
            { "Interface\\AddOns\\Foo\\Core.lua:12: in function <Interface\\AddOns\\Foo\\Core.lua:10>", "Foo" },
            { "[string \"@Interface/AddOns/Foo/Core.lua\"]:12: in main chunk", "Foo" },
            { Stack("Foo"), "Foo" },
            { table.concat({
                "[Interface/AddOns/!!DebindBench/Watch.lua]:40: in function",
                "[Interface/AddOns/Blizzard_FrameXMLBase/SecureStateDriver.lua]:10: in function 'RegisterAttributeDriver'",
                "[Interface/AddOns/Debind/UpdateBindings.lua]:457: in function",
                "[Interface/AddOns/DebindDev/TestHarness.lua]:99: in function",
            }, "\n"), "Debind via Blizzard_FrameXMLBase" },
            { table.concat({
                "[Interface/AddOns/!!DebindBench/Watch.lua]:40: in function",
                "[Interface/AddOns/Blizzard_EncounterJournal/Blizzard_EncounterJournal.lua]:30: in main chunk",
                "[C]: in function 'LoadAddOn'",
                "[Interface/AddOns/Foo/Core.lua]:12: in function",
            }, "\n"), "Foo via Blizzard_EncounterJournal" },
            { "[Interface/AddOns/Blizzard_UIParent/UIParent.lua]:5: in function", "Blizzard_UIParent" },
            { "[Interface/AddOns/!!DebindBench/Watch.lua]:40: in function", "?" },
            { table.concat({
                "[string \"*Foo.xml:12_OnLoad\"]:1: in function <[string \"*Foo.xml:12_OnLoad\"]:1>",
                "[Interface/AddOns/Foo/Core.lua]:12: in function",
            }, "\n"), "Foo" },
            -- **A path cut short is not read past.** Lua 5.1 cuts a long source name to its tail;
            -- whose it was is lost, and the addon deeper down did not make this call.
            { table.concat({
                "[...ules/UnitFrames/Groups/Party.lua]:12: in function",
                "[Interface/AddOns/Deep/Core.lua]:3: in function",
            }, "\n"), "?" },
            { "[...ace/AddOns/Foo/Modules/UnitFrames/Groups/Party.lua]:12: in function", "Foo" },
        };
        for _, case in ipairs(cases) do
            local got = bench.CallerAddon(case[1]);
            check(got == case[2], case[2] .. " read as " .. tostring(got) .. " from:\n" .. case[1]);
        end
        _G.DebindBenchDB = nil;
    end);

    test("while watching is off, a registration records nothing and takes no stack", function()
        WithBench(function(_, run)
            CreateFrame("Frame"):RegisterEvent("BENCHWATCH_EVENT");
            check(run.Events() == nil, "an event was recorded with watching off");
            check(run.stacks == 0, "a stack was taken " .. run.stacks .. " times");
        end);
    end);

    test("registrations are counted by the addon that made them", function()
        WithBench(function(bench, run)
            bench.Watch(true);
            local frame = CreateFrame("Frame");
            frame:RegisterEvent("BENCHWATCH_A");
            frame:RegisterEvent("BENCHWATCH_A");
            frame:UnregisterEvent("BENCHWATCH_A");
            frame:RegisterUnitEvent("UNIT_HEALTH", "player", "target");
            run.stack = Stack("Bar");
            frame:RegisterAllEvents();
            frame:UnregisterAllEvents();

            local foo = run.Events() and run.Events().Foo;
            check(foo, "nothing was recorded for Foo");
            check(foo.BENCHWATCH_A.registered == 2 and foo.BENCHWATCH_A.unregistered == 1,
                "BENCHWATCH_A: +" .. tostring(foo.BENCHWATCH_A.registered) .. " -" .. tostring(foo.BENCHWATCH_A.unregistered));
            check(foo.UNIT_HEALTH.units and foo.UNIT_HEALTH.units.player and foo.UNIT_HEALTH.units.target,
                "the units of a unit event were not kept");
            local bar = run.Events().Bar;
            check(bar and bar["*"] and bar["*"].registered == 1, "RegisterAllEvents was not put down to Bar");
            check(bar["*"].unregistered == 1, "UnregisterAllEvents was not put down to Bar");
        end);
    end);

    -- **The hook is on the frames' shared method table**, not on `CreateFrame`, so a frame made
    -- before the bench loaded is watched as well.
    test("a frame made before the bench loaded is watched too", function()
        WithBench(function(bench, run)
            bench.Watch(true);
            run.early:RegisterEvent("BENCHWATCH_EARLY");
            local foo = run.Events() and run.Events().Foo;
            check(foo and foo.BENCHWATCH_EARLY and foo.BENCHWATCH_EARLY.registered == 1,
                "a registration on a frame made before the bench was not seen");
        end);
    end);

    test("what reaches the state driver manager is kept by the addon that sent it", function()
        WithBench(function(bench, run)
            bench.Watch(true);
            local manager = _G.SecureStateDriverManager;
            -- **The harness loads Debind before the bench, the game the other way round.** Debind
            -- hooks the manager's own `RegisterEvent` (`StateDriverPeriod.lua`), which here captured
            -- the method from before the bench's hook and shadows it; in the game Debind's hook wraps
            -- the bench's. Taken off for this test, the manager reaches the shared method again.
            local debindHook = rawget(manager, "RegisterEvent");
            manager.RegisterEvent = nil;
            local driven = CreateFrame("Frame", "BenchWatchDriven");
            manager:SetAttribute("setframe", driven);
            manager:SetAttribute("updatetime", 0.1);
            manager:SetAttribute("updatetime", 0.05);
            manager:RegisterEvent("BENCHWATCH_ON_MANAGER");
            manager.RegisterEvent = debindHook;

            local record = run.Manager();
            local foo = record and record.attributes and record.attributes.Foo;
            check(foo, "nothing was kept for Foo");
            check(foo.setframe and foo.setframe.count == 1 and foo.setframe.last == "BenchWatchDriven",
                "setframe: " .. tostring(foo.setframe and foo.setframe.last));
            check(foo.updatetime and foo.updatetime.count == 2 and foo.updatetime.last == "0.05",
                "updatetime: " .. tostring(foo.updatetime and foo.updatetime.last));
            local events = record.events and record.events.Foo;
            check(events and events.BENCHWATCH_ON_MANAGER and events.BENCHWATCH_ON_MANAGER.registered == 1,
                "an event registered on the manager was not kept with it");
        end);
    end);

    test("a session's watch starts empty, and starts only if watching was left on", function()
        WithBench(function(bench, run)
            bench.Records("addonEvents").addons = { Old = { OLD_EVENT = { registered = 9 } } };
            bench.Settings("watch").on = true;
            run.Loaded("SomethingElse");
            check(run.Events().Old, "another addon's ADDON_LOADED cleared the watch");
            run.Loaded("!!DebindBench");
            check(run.Events() == nil, "the last session's counts were kept");
            check(bench.Records("addonEvents").since == time(), "the start of the watch was not kept");
            CreateFrame("Frame"):RegisterEvent("BENCHWATCH_LOADED");
            check(run.Events() and run.Events().Foo, "watching did not start");
        end);
    end);

    -- **Every start is empty, not only a login's.** Turned on in the middle of a session, a watch
    -- that kept an earlier session's counts would hand them out as one observation.
    test("turning watching on starts an empty record, and turning it on again keeps it", function()
        WithBench(function(bench, run)
            bench.Records("addonEvents").addons = { Old = { OLD_EVENT = { registered = 9 } } };
            bench.Records("stateDriverManager").attributes = { Old = { updatetime = { count = 1 } } };
            bench.Watch(true);
            check(run.Events() == nil, "an earlier session's counts were kept");
            check(run.Manager().attributes == nil, "an earlier session's manager writes were kept");
            check(bench.Records("addonEvents").since == time(), "the start of the watch was not kept");

            CreateFrame("Frame"):RegisterEvent("BENCHWATCH_KEPT");
            bench.Watch(true);
            check(run.Events() and run.Events().Foo, "turning on what was on cleared it");
        end);
    end);

    test("/debbench watch turns watching on and off and keeps the choice", function()
        WithBench(function(bench, run)
            SlashCmdList.DEBBENCH("watch on");
            check(bench.Settings("watch").on == true, "on was not kept");
            CreateFrame("Frame"):RegisterEvent("BENCHWATCH_ON");
            check(run.Events() and run.Events().Foo, "watching did not start");

            SlashCmdList.DEBBENCH("watch off");
            check(bench.Settings("watch").on == nil, "off was not kept");
            CreateFrame("Frame"):RegisterEvent("BENCHWATCH_OFF");
            check(run.Events().Foo.BENCHWATCH_OFF == nil, "watching did not stop");

            SlashCmdList.DEBBENCH("watch maybe");
            check(run.printed[#run.printed] == "/debbench watch on | off", "printed " .. tostring(run.printed[#run.printed]));
        end);
    end);

    test("the sections say who registered how much, and who touched the manager", function()
        WithBench(function(bench, run)
            bench.Watch(true);
            local frame = CreateFrame("Frame");
            frame:RegisterEvent("BENCHWATCH_1");
            frame:RegisterEvent("BENCHWATCH_2");
            _G.SecureStateDriverManager:SetAttribute("updatetime", 0.1);

            run.stack = Stack("Bar");
            frame:UnregisterAllEvents();

            local events = bench.Section("addonEvents").text(bench.Records("addonEvents"));
            -- Whole lines, so "이벤트 2개" cannot pass as the head of "이벤트 20개".
            local padded = events .. "\n";
            check(padded:find("\nFoo: 이벤트 2개\n", 1, true), "events:\n" .. events);
            -- "All of them" is not one more event.
            check(padded:find("\nBar: 이벤트 0개, 전부 해제 1번\n", 1, true), "all at once:\n" .. events);
            local manager = bench.Section("stateDriverManager").text(bench.Records("stateDriverManager"));
            check(manager:find("\nFoo: updatetime 1번, 마지막 0.1", 1, true), "manager:\n" .. manager);

            bench.Watch(false);
            events = bench.Section("addonEvents").text(bench.Records("addonEvents"));
            check(events:match("^보지 않는 중"), "watching off was not said:\n" .. events);
            bench.Watch(true);
            events = bench.Section("addonEvents").text(bench.Records("addonEvents"));
            check(events:find("시간을 잴 때는 끈다", 1, true), "the cost of watching was not said:\n" .. events);
        end);
    end);

    return T;
end
