-- The bench's window, command and copy box (`building-the-dev-tool-base.md` step 3), as far as they
-- are functions of their inputs: what the rebuild section says, what `/debbench` does, what the copy
-- box is given. Drawing is the client's, and nothing tests it.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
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

    local GUID = "Player-1-BENCHWINDOW";

    local function SetUpProfile()
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {
                { key = "F1", type = Constants.SPELL, value = 585, seq = 1 },
            } } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    --- A clock under which each rebuild takes the next of `totals`: a rebuild reads it six times,
    --- and only the last read moves.
    local function RebuildClock(totals)
        local reads, base = 0, 0;
        return function()
            reads = reads + 1;
            local within = (reads - 1) % 6;
            if (within == 5) then
                local total = totals[(reads - within - 1) / 6 + 1];
                return base + total;
            end
            if (within == 0 and reads > 1) then
                base = base + 1000;
            end
            return base;
        end
    end

    --- Runs `fn(bench, Record, printed)` with the bench attached and `print` caught, then puts back
    --- everything a test may change even when `fn` raises.
    local function WithBench(fn)
        local bench, _, Forget = LoadBench(ctx);
        DebindPrivate.Bench = bench;
        bench.AttachDebind(DebindPrivate);

        local printed = {};
        local realPrint, realClock = _G.print, _G.debugprofilestop;
        _G.print = function(text)
            -- The prefix is the bench's name in colour; what a test reads is the message after it.
            printed[#printed + 1] = (tostring(text):gsub("^.-|r ", ""));
        end
        local suspended = DebindPrivate.updateBindingsSuspended;
        local ok, err = pcall(fn, bench, function()
            return bench.Records("rebuild");
        end, printed);

        _G.print, _G.debugprofilestop = realPrint, realClock;
        DebindPrivate.updateBindingsSuspended = suspended;
        shim.world.inCombat = false;
        DebindPrivate.Bench = nil;
        Forget();
        if (not ok) then
            error(err, 0);
        end
    end

    local function Lines(text)
        local lines = {};
        for line in (text .. "\n"):gmatch("([^\n]*)\n") do
            lines[#lines + 1] = line;
        end
        return lines;
    end

    local function HasLine(text, wanted)
        for _, line in ipairs(Lines(text)) do
            if (line == wanted) then
                return true;
            end
        end
        return false;
    end

    SetUpProfile();

    test("the rebuild section shows the last rebuild and the median of the recent ones", function()
        WithBench(function(bench, Record)
            local section = bench.Section("rebuild");
            check(section and section.text, "no rebuild section to read");

            _G.debugprofilestop = RebuildClock({ 5, 1, 3 });
            for _ = 1, 3 do
                DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            end
            local text = section.text(Record());
            check(HasLine(text, "Median of the last 3: 3.00 ms"), "odd count:\n" .. text);
            -- A clock time and not an age: the window redraws only when it opens or a rebuild
            -- reports, and an age would stand still in between.
            check(HasLine(text, "Last: 3.00 ms (" .. date("%H:%M:%S", Record().last.at) .. ")"), "the last rebuild:\n" .. text);
            -- This profile measures nothing per beat, so the rebuild wants no period.
            check(Record().last.updatetime == nil, "the profile made the rebuild want a period");
            check(HasLine(text, "    Period wanted: none"), "no period wanted:\n" .. text);

            _G.debugprofilestop = RebuildClock({ 2 });
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            text = section.text(Record());
            check(HasLine(text, "Median of the last 4: 2.50 ms"), "even count:\n" .. text);
        end);
    end);

    test("the rebuild section shows a refusal and its reason", function()
        WithBench(function(bench, Record)
            shim.world.inCombat = true;
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            local text = bench.Section("rebuild").text(Record());
            check(HasLine(text, "No rebuild recorded"), "a refused rebuild was shown as one that ran:\n" .. text);
            check(HasLine(text, "Refused: 2, last for combat (" .. date("%H:%M:%S", Record().refused.last.at) .. ")"),
                "the refusal:\n" .. text);
        end);
    end);

    -- **The rebuild runs inside the command.** Queued, it would land in a later frame and the time
    -- printed would be the one before it.
    test("/debbench rebuild runs a rebuild there and then and prints its time", function()
        WithBench(function(_, Record, printed)
            _G.debugprofilestop = RebuildClock({ 7 });
            SlashCmdList.DEBBENCH("rebuild");
            check(Record() and Record().last and Record().last.total == 7, "no rebuild was recorded by the time it returned");
            check(printed[1] == "Rebuild: 7.00 ms", "printed " .. tostring(printed[1]));
        end);
    end);

    test("/debbench rebuild in combat prints the refusal Debind recorded", function()
        WithBench(function(_, Record, printed)
            shim.world.inCombat = true;
            SlashCmdList.DEBBENCH("rebuild");
            check(printed[1] == "Rebuild refused: combat", "printed " .. tostring(printed[1]));
            check(not (Record() and Record().last), "a rebuild ran in combat");
            check(DebindPrivate.updateBindingsSuspended == true, "Debind does not owe itself the rebuild after combat");
        end);
    end);

    test("an unknown subcommand lists the ones there are", function()
        WithBench(function(_, _, printed)
            SlashCmdList.DEBBENCH("nosuchthing");
            local listed = false;
            for _, line in ipairs(printed) do
                if (line:match("^/debbench rebuild: ")) then
                    listed = true;
                end
            end
            check(listed, "the rebuild subcommand was not listed:\n" .. table.concat(printed, "\n"));
        end);
    end);

    test("a removed section is gone", function()
        WithBench(function(bench)
            bench.AddSection({ key = "benchwindowSpec", title = "spec", text = function() return ""; end });
            check(bench.Section("benchwindowSpec"), "the section was never added");
            bench.RemoveSection("benchwindowSpec");
            check(bench.Section("benchwindowSpec") == nil, "the section is still there");
            check(bench.Section("rebuild"), "removing one section took another with it");
        end);
    end);

    test("nothing is built while the window is closed", function()
        WithBench(function(bench)
            local mark = frames.mark();
            bench.Report("rebuild", 0, 1, 2, 3, 4, 5, 0);
            bench.Refresh("rebuild");
            for _, entry in ipairs(frames.since(mark)) do
                check(entry.kind ~= "CreateFrame", "a closed window built " .. tostring(entry.target));
            end
        end);
    end);

    --- **The copy box shows a record as Lua that reads back to the same table**: a key that is a
    --- reserved word, and a time no 14-digit rendering gives back, included.
    test("a record copied out reads back as the same table", function()
        WithBench(function(bench)
            local record = {
                last = { total = 0.1 + 0.2, stages = { collect = 1 / 3, finish = 2 }, updatetime = 0.1 },
                recent = { { total = 3 }, { total = 4 } },
                refused = { count = 2, last = { why = "say \"combat\"\nnext line" } },
                [7] = true,
                ["not a name"] = false,
                ["end"] = { ["and"] = 1, ["function"] = 2 },
            };
            local text = bench.Serialize(record);
            local chunk = loadstring("return " .. text);
            check(chunk, "not Lua:\n" .. text);
            local back = chunk();

            local function Same(a, b, path)
                check(type(a) == type(b), path .. " is a " .. type(b) .. ", not a " .. type(a));
                if (type(a) ~= "table") then
                    check(a == b, path .. " is " .. tostring(b) .. ", not " .. tostring(a));
                    return;
                end
                for key, value in pairs(a) do
                    Same(value, b[key], path .. "." .. tostring(key));
                end
                for key in pairs(b) do
                    check(a[key] ~= nil, path .. "." .. tostring(key) .. " is extra");
                end
            end
            Same(record, back, "record");
            -- Full precision only where it is needed: a reader is shown 0.1, not 0.10000000000000001.
            check(text:find("updatetime = 0.1,", 1, true), "0.1 was not written as 0.1:\n" .. text);
        end);
    end);

    test("a record copied out lists its keys in order, whatever order they were written in", function()
        WithBench(function(bench)
            local record = {};
            for _, key in ipairs({ "zeta", "alpha", "mu", "beta", "omega", "kappa" }) do
                record[key] = 1;
            end
            record[3], record[1] = 1, 1;
            local keys = {};
            for line in bench.Serialize(record):gmatch("\n    ([^ ]+) =") do
                keys[#keys + 1] = line;
            end
            local wanted = "[1] [3] alpha beta kappa mu omega zeta";
            check(table.concat(keys, " ") == wanted, "keys came out as " .. table.concat(keys, " "));
        end);
    end);

    return T;
end
