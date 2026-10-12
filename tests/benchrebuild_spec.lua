-- The bench's rebuild timing (`building-the-dev-tool-base.md` step 2): what `UpdateBindings` reports,
-- and what the bench keeps of it in `DebindBenchDB`.
--
-- The bench's files are the real ones, loaded the way `benchbridge_spec` loads them, and attached
-- to the addon the runner handed in.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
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

    local GUID = "Player-1-BENCHREBUILD";
    local PERIOD = 0.1;

    --- A tail key whose beat measures combat, so the rebuild wants `PERIOD` on the manager.
    local function SetUpProfile()
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = { stateDriverPeriod = PERIOD },
            layers = { account = { GENERAL = { [0] = {
                { key = "F1", type = Constants.SPELL, value = 585, seq = 1, conditions = { combat = true } },
                { key = "F1", type = Constants.GIVEBACK, seq = 2 },
            } } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    --- A clock whose reads go 0, 1, 3, 7, 15, 31, so the five stages of one rebuild take 1, 2, 4, 8
    --- and 16 and a stage reported under another's name shows.
    local function CountingClock()
        local reads = 0;
        return function()
            local now = 2 ^ reads - 1;
            reads = reads + 1;
            return now;
        end, function()
            return reads;
        end
    end

    --- Runs `fn(record)` with the bench attached, then puts back everything a test may change even
    --- when `fn` raises, so one failure stays one failure.
    local function WithBench(fn)
        local bench = shim.loadAddon(ctx.repoRoot .. "/!!DebindBench", { "Bridge.lua", "Rebuilds.lua" }, {},
            { shipped = ctx.shipped, readFile = ctx.readFile });
        _G.DebindBench = nil;
        _G.DebindBenchDB = nil;
        DebindPrivate.Bench = bench;
        bench.AttachDebind(DebindPrivate);

        local realClock = _G.debugprofilestop;
        local realSpec = C_SpecializationInfo.GetSpecialization;
        local ok, err = pcall(fn, bench, function()
            local db = _G.DebindBenchDB;
            return db and db.records and db.records.rebuild;
        end);

        _G.debugprofilestop = realClock;
        C_SpecializationInfo.GetSpecialization = realSpec;
        shim.world.inCombat = false;
        DebindPrivate.Bench = nil;
        _G.DebindBenchDB = nil;
        if (not ok) then
            error(err, 0);
        end
    end

    SetUpProfile();

    test("a rebuild reports each stage under its own name, and the period it wanted", function()
        WithBench(function(_, Record)
            _G.debugprofilestop = CountingClock();
            check(DebindPrivate.UpdateBindings() == true, "the rebuild declined");
            local last = Record() and Record().last;
            check(last, "the bench kept no rebuild");
            local expected = { collect = 1, clear = 2, build = 4, apply = 8, finish = 16 };
            for name, took in pairs(expected) do
                check(last.stages[name] == took,
                    name .. " took " .. tostring(last.stages[name]) .. ", not " .. took);
            end
            check(last.total == 31, "total " .. tostring(last.total) .. ", not 31");
            check(last.updatetime == PERIOD, "updatetime " .. tostring(last.updatetime) .. ", not " .. PERIOD);
        end);
    end);

    test("the bench keeps the last twenty, the newest last", function()
        WithBench(function(_, Record)
            for _ = 1, 23 do
                DebindPrivate.UpdateBindings();
            end
            local record = Record();
            check(#record.recent == 20, #record.recent .. " kept, not 20");
            check(record.recent[20] == record.last, "the newest is not at the end");
        end);
    end);

    test("a rebuild refused in combat is reported with its reason", function()
        WithBench(function(_, Record)
            shim.world.inCombat = true;
            DebindPrivate.UpdateBindings();
            local record = Record();
            check(record and record.refused, "the refusal was not kept");
            check(record.refused.last.why == "combat", "refused for " .. tostring(record.refused.last.why));
            check(record.refused.count == 1, "counted " .. tostring(record.refused.count));
        end);
    end);

    test("a rebuild refused for an unknown specialization is reported too", function()
        WithBench(function(_, Record)
            C_SpecializationInfo.GetSpecialization = function() return nil; end
            DebindPrivate.UpdateBindings();
            local record = Record();
            check(record and record.refused and record.refused.last.why == "spec", "the spec refusal left no trace");
        end);
    end);

    -- **A bench feature is a development tool and must never be what breaks a rebuild.** Its error
    -- goes to the error handler, where a developer sees it, and Debind carries on.
    test("a feature that raises does not stop the rebuild", function()
        WithBench(function(bench)
            bench.OnReport("rebuild", function()
                error("BENCHREBUILD-RAISES");
            end);
            local before = #shim.world.reportedErrors;
            check(DebindPrivate.UpdateBindings() == true, "the rebuild did not finish");
            local handed = shim.world.reportedErrors[before + 1];
            check(handed and handed:find("BENCHREBUILD-RAISES", 1, true), "the error never reached the error handler");
            -- Handed on as it should be; it is this test's own, not one the runner should fail on.
            table.remove(shim.world.reportedErrors, before + 1);
        end);
    end);

    test("without the bench, a rebuild reads no clock", function()
        local clock, reads = CountingClock();
        local real = _G.debugprofilestop;
        _G.debugprofilestop = clock;
        local ok, result = pcall(DebindPrivate.UpdateBindings);
        _G.debugprofilestop = real;
        check(ok and result == true, "the rebuild did not finish: " .. tostring(result));
        check(reads() == 0, "the clock was read " .. reads() .. " times");
    end);

    return T;
end
