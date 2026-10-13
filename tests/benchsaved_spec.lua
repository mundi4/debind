-- Where the bench keeps what it saves (`building-the-dev-tool-base.md` section 1): one saved global per
-- feature, so a developer resets one feature by setting its global to nil and reloading.
--
-- **The TOC is the other half.** The client saves only the globals `## SavedVariables:` names, so a
-- feature whose global is missing there loses everything at logout and says nothing. A feature
-- declares the name it saves under as it loads (`Bench.Saves`), so loading the bench is enough to
-- hold every feature against that line, without running any of them.

local shim = require("wow_shim");

return function(_, _, ctx)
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

    local client = shim.world.client or "mainline";

    --- Runs `fn(bench, declared, skipped)` against a fresh bench, `declared` being the TOC's saved
    --- globals as a set and `skipped` the files it loads on another client only, and forgets what it
    --- saved even when `fn` raises.
    local function WithBench(fn)
        local bench, _, Forget, saved, skipped = LoadBench(ctx);
        local declared = {};
        for i = 1, #saved do
            declared[saved[i]] = true;
        end
        local ok, err = pcall(fn, bench, declared, skipped);
        Forget();
        if (not ok) then
            error(err, 0);
        end
    end

    -- **The TOC's line is one for every client, while a file it loads on one client only (the camelot
    -- probe) declares its name on that client alone.** This spec runs once per client (`run.lua`), and
    -- a name nothing declared here passes only when a file this client skips declares it. That file
    -- is read rather than run: its client is the other run's.
    test("every feature's saved global is named in the TOC, and the TOC names no other", function()
        WithBench(function(bench, declared, skipped)
            local names = bench.SavedNames();
            check(#names > 0, "no feature declared what it saves on " .. client .. ", so this measured nothing");
            local wanted = {};
            for _, name in ipairs(names) do
                wanted["DebindBench_" .. name] = true;
                check(declared["DebindBench_" .. name], "DebindBench_" .. name .. " is saved by a feature on "
                    .. client .. " but not named in ## SavedVariables");
            end
            for _, path in ipairs(skipped) do
                local text = assert(ctx.readFile(ctx.repoRoot .. "/!!DebindBench/" .. path));
                for name in text:gmatch("Bench%.Saves%(%s*\"([%w_]+)\"%s*%)") do
                    wanted["DebindBench_" .. name] = true;
                end
            end
            for global in pairs(declared) do
                check(wanted[global], global .. " is named in ## SavedVariables but no feature saves it");
            end
        end);
    end);

    test("the camelot probe loads on camelot and nowhere else", function()
        WithBench(function(bench)
            local loaded = bench.SavedName("camelotProbe") ~= nil;
            check(loaded == (client == "camelot"), "on " .. client .. " the probe loaded: " .. tostring(loaded));
        end);
    end);

    -- **The declaration is what makes the check above whole.** A feature that saved under a name it
    -- never declared would be one the check cannot see.
    test("saving under a name nobody declared is refused", function()
        WithBench(function(bench)
            local ok, err = pcall(bench.Records, "benchsavedUndeclared");
            check(not ok, "an undeclared name was given a record");
            check(tostring(err):find("benchsavedUndeclared", 1, true), "the refusal does not name it: " .. tostring(err));
            check(rawget(_G, "DebindBench_benchsavedUndeclared") == nil, "an undeclared name was given a global");
        end);
    end);

    -- **The reason for the split.** One feature's global going is that feature back to its first
    -- state, its choices with its records, and every other feature untouched.
    test("clearing one feature's global resets that feature alone", function()
        WithBench(function(bench)
            bench.Report("rebuild", 0, 1, 2, 3, 4, 5, nil);
            bench.Settings("stateDriverPeriod").override = 0.05;
            bench.Records("stateDriverPeriod").at = 1;

            bench.Forget("stateDriverPeriod");

            check(bench.Settings("stateDriverPeriod").override == nil, "the period's choice outlived its global");
            check(bench.Records("stateDriverPeriod").at == nil, "the period's record outlived its global");
            check(bench.Records("rebuild").last, "clearing the period's global took the rebuilds with it");
        end);
    end);

    -- **A name declared for a while only** (the section the test kit stands up for one case) has to
    -- be taken back whole: left declared, it is listed by `/debbench forget` and stands outside the
    -- TOC for the rest of the session.
    test("a name taken back is no longer declared, and its global is gone", function()
        WithBench(function(bench)
            bench.Saves("benchsavedForAWhile");
            bench.Records("benchsavedForAWhile").at = 1;

            bench.Unsave("benchsavedForAWhile");

            for _, name in ipairs(bench.SavedNames()) do
                check(name ~= "benchsavedForAWhile", "a name taken back is still listed");
            end
            check(rawget(_G, "DebindBench_benchsavedForAWhile") == nil, "a name taken back left its global");
            check(not pcall(bench.Records, "benchsavedForAWhile"), "a name taken back still saves");
        end);
    end);

    return T;
end
