-- What the in-game kit keeps of a case marked `oncePerBuild` (`!!DebindBench/Kit/Runner.lua`,
-- `KeptAnswer`), asked of the real runner (`benchaddon.lua`) over cases of this file's own.
--
-- **Both mistakes here look like a good run.** A pass kept too long leaves the client unasked on a build
-- that changed the answer, and one kept that never passed hides a failure; the report says "kept" either
-- way.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local frames = require("wow_frames");
    local LoadBench = dofile(ctx.root .. "/benchaddon.lua");

    local T = { passed = 0, failures = {} };

    -- A shipped build has no kit: `Runner.lua` stays inert without DEBUG.
    if (ctx.shipped) then
        return T;
    end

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

    local GUID = "Player-1-KITONCE";

    local function Load()
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    --- The real kit past its login with its cases taken out, for `fn(kit)` to register its own:
    ---
    ---   Case(name, verdict, opts)  registers one that counts itself in `asked` and answers what
    ---                              `verdict()` returns, `opts` over it
    ---   Run()                      one whole run, as [Reload, then run] starts one; its report's text
    ---   build                      the client build `GetBuildInfo` answers
    local function WithKit(fn)
        Load();
        local realPrint, realClock, realBuild = _G.print, rawget(_G, "debugprofilestop"), rawget(_G, "GetBuildInfo");
        local kit = { build = "70448", asked = {} };
        _G.print = function() end;
        _G.debugprofilestop = function() return 0; end;
        _G.GetBuildInfo = function() return "12.1.5", kit.build, "Dec 31 2026", 120105; end;

        local mark = frames.mark();
        local bench, _, Forget = LoadBench(ctx);
        local loginFrames, made = {}, {};
        for _, entry in ipairs(frames.since(mark)) do
            if (entry.kind == "RegisterEvent" and entry.name == "PLAYER_LOGIN") then
                loginFrames[#loginFrames + 1] = entry.frame;
            elseif (entry.kind == "CreateFrame") then
                made[#made + 1] = entry.frame;
            end
        end
        local Kit = bench.Kit;
        kit.bench, kit.Kit = bench, Kit;
        for name in pairs(Kit.tests) do
            Kit.tests[name] = nil;
        end
        for i = #Kit.testOrder, 1, -1 do
            Kit.testOrder[i] = nil;
        end

        function kit.Case(name, verdict, opts)
            opts = opts or {};
            opts.description = name;
            opts.run = function()
                kit.asked[name] = (kit.asked[name] or 0) + 1;
                return verdict();
            end;
            Kit.RegisterTest(name, opts);
        end

        function kit.Run()
            local records = bench.Records("testRun");
            records.last = nil;
            bench.Settings("testRun").autorun = true;
            bench.Report("enteredWorld");
            for _ = 1, 50 do
                if (records.last) then
                    return records.last;
                end
                frames.drainTimers();
                for _, frame in ipairs(made) do
                    local onUpdate = frame:IsShown() and frame:GetScript("OnUpdate");
                    if (onUpdate) then
                        onUpdate(frame, 0.02);
                    end
                end
            end
            error("the run did not end in 50 frames", 2);
        end

        bench.AttachDebind(DebindPrivate);
        local ok, err = pcall(function()
            for _, frame in ipairs(loginFrames) do
                frame:GetScript("OnEvent")(frame, "PLAYER_LOGIN");
            end
            fn(kit);
        end);
        Kit.SetIsolated(false);
        for _, frame in ipairs(loginFrames) do
            frame:UnregisterAllEvents();
        end
        Forget();
        _G.print, _G.debugprofilestop, _G.GetBuildInfo = realPrint, realClock, realBuild;
        if (not ok) then
            error(err, 0);
        end
    end

    local function Passes()
        return true, "the client said so";
    end

    --- The line a report gives a case, with its verdict's word first.
    local function LineOf(report, name)
        for line in report:gmatch("[^\n]+") do
            if (line:sub(-#name) == name) then
                return line;
            end
        end
        return "<no line>";
    end

    test("a pass is not asked for again on the same build, and an unmarked case is", function()
        WithKit(function(kit)
            kit.Case("marked", Passes, { oncePerBuild = true });
            kit.Case("unmarked", Passes);
            kit.Run();
            kit.Run();
            check(kit.asked.marked == 1, "the marked case ran " .. tostring(kit.asked.marked) .. " times");
            check(kit.asked.unmarked == 2, "the unmarked case ran " .. tostring(kit.asked.unmarked) .. " times");
        end);
    end);

    --- A kept pass is not this run's, and a reader has to see that and what was answered then.
    test("the report tells a kept pass from one of this run", function()
        WithKit(function(kit)
            kit.Case("marked", Passes, { oncePerBuild = true });
            kit.Case("unmarked", Passes);
            check(LineOf(kit.Run(), "marked"):match("^PASS"), "the run that asked did not say PASS");

            local report = kit.Run();
            check(LineOf(report, "  marked"):match("^KEPT"), "the kept case reads: " .. LineOf(report, "  marked"));
            check(LineOf(report, "unmarked"):match("^PASS"), "the case that ran reads: " .. LineOf(report, "unmarked"));
            check(report:find("1 passed, 1 kept from this build", 1, true), "the tally does not count it apart:\n" .. report);
            check(report:find("on build 70448: the client said so", 1, true), "what it said is not there:\n" .. report);
        end);
    end);

    test("another build asks again, and so does the first build after it", function()
        WithKit(function(kit)
            kit.Case("marked", Passes, { oncePerBuild = true });
            kit.Run();
            kit.build = "70501";
            kit.Run();
            check(kit.asked.marked == 2, "the new build was not asked");
            kit.Run();
            check(kit.asked.marked == 2, "the new build's pass was not kept");
            kit.build = "70448";
            kit.Run();
            check(kit.asked.marked == 3, "a pass from before the other build was still held");
        end);
    end);

    test("a failure, an error and a skip are asked again", function()
        WithKit(function(kit)
            local applies = false;
            kit.Case("fails", function() return false, "no"; end, { oncePerBuild = true });
            kit.Case("raises", function() error("broken"); end, { oncePerBuild = true });
            kit.Case("skips", Passes, { oncePerBuild = true, applies = function() return applies, "not here"; end });
            local first = kit.Run();
            check(first:find("1 failed, 1 errors, 1 skipped", 1, true), "the premise is gone:\n" .. first);

            applies = true;
            local second = kit.Run();
            check(kit.asked.fails == 2, "a failure was kept");
            check(kit.asked.raises == 2, "an error was kept");
            check(kit.asked.skips == 1, "a skip was kept");
            check(not second:find("kept", 1, true), "something reads as kept:\n" .. second);
        end);
    end);

    --- The ids the case asks about are out of a table of ours, and the build says nothing of a change there.
    test("a pass given to other ids than the table holds now is asked again", function()
        WithKit(function(kit)
            local stamp = 100;
            kit.Case("marked", Passes, { oncePerBuild = true, dataStamp = function() return stamp; end });
            kit.Run();
            kit.Run();
            check(kit.asked.marked == 1, "the same ids were asked again");
            stamp = 101;
            kit.Run();
            check(kit.asked.marked == 2, "the ids moved and the old pass was used");
            kit.Run();
            check(kit.asked.marked == 2, "the pass for the new ids was not kept");
        end);
    end);

    test("a dataStamp that raises is that case's error and the run goes on", function()
        WithKit(function(kit)
            local broken = true;
            kit.Case("marked", Passes, { oncePerBuild = true, dataStamp = function()
                if (broken) then
                    error("no table");
                end
                return 1;
            end });
            kit.Case("after", Passes);
            local function CheckReported(when)
                local report = kit.Run();
                check(LineOf(report, "marked"):match("^ERROR"), when .. ", it reads: " .. LineOf(report, "marked"));
                check(LineOf(report, "after"):match("^PASS"), when .. ", the case behind it reads: " .. LineOf(report, "after"));
            end
            CheckReported("keeping the pass");
            broken = false;
            kit.Run();
            broken = true;
            CheckReported("looking a kept pass up");
        end);
    end);

    test("/debbench forget testRun asks everything again", function()
        WithKit(function(kit)
            kit.Case("marked", Passes, { oncePerBuild = true });
            kit.Run();
            _G.SlashCmdList.DEBBENCH("forget testRun");
            kit.Run();
            check(kit.asked.marked == 2, "the pass outlived the forgetting");
        end);
    end);

    test("a dataStamp on a case that is not kept is refused", function()
        WithKit(function(kit)
            local ok, err = pcall(kit.Case, "unmarked", Passes, { dataStamp = function() return 1; end });
            check(not ok and tostring(err):find("oncePerBuild", 1, true), "it was taken: " .. tostring(err));
        end);
    end);

    return T;
end
