-- The bench's state driver period (`building-the-dev-tool-base.md` step 4): a period a developer puts
-- in place of the stored one, how it reaches the manager, and what the section says about it.
--
-- The bench is the real one (`benchaddon.lua`), attached to the addon the runner handed in. The
-- manager is the harness's shell, which keeps the attributes written to it.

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

    local GUID = "Player-1-BENCHPERIOD";
    local DEFAULT = Constants.STATE_DRIVER_UPDATETIME_DEFAULT;
    local STORED = 0.1;
    local manager = _G.SecureStateDriverManager;
    local Period = DebindPrivate.StateDriverPeriod;

    --- A tail key whose beat measures combat, with `STORED` as the reader's period.
    local function SetUpProfile()
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = { stateDriverPeriod = STORED },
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

    --- Runs `fn(bench, printed, loadMark)` with the bench attached and `print` caught, then puts back
    --- everything a test may change even when `fn` raises. `loadMark` is the recording from just
    --- before the bench loaded.
    local function WithBench(fn)
        local loadMark = frames.mark();
        local bench, _, Forget = LoadBench(ctx);
        DebindPrivate.Bench = bench;
        bench.AttachDebind(DebindPrivate);

        local printed = {};
        local realPrint = _G.print;
        _G.print = function(text)
            printed[#printed + 1] = (tostring(text):gsub("^.-|r ", ""));
        end
        local ok, err = pcall(fn, bench, printed, loadMark);

        _G.print = realPrint;
        DebindPrivate.Bench = nil;
        Forget();
        frames.drainTimers();
        -- What a test left on the manager goes back to the stored period, with the bench gone.
        DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
        if (not ok) then
            error(err, 0);
        end
    end

    --- The rebuild the bench queued, run.
    local function RunQueued()
        check(DebindPrivate.IsUpdateBindingsQueued(), "nothing queued a rebuild");
        frames.drainTimers();
    end

    SetUpProfile();

    test("an override reaches the manager through a rebuild, and the stored period stays", function()
        WithBench(function()
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            check(manager:GetAttribute("updatetime") == STORED, "the stored period was not on the manager first");

            SlashCmdList.DEBBENCH("period 0.05");
            check(Period.Chosen() == 0.05, "a rebuild would go by " .. tostring(Period.Chosen()));
            RunQueued();
            check(manager:GetAttribute("updatetime") == 0.05, "the manager runs on " .. tostring(manager:GetAttribute("updatetime")));
            check(DebindPrivate.Options.stateDriverPeriod == STORED,
                "the stored option became " .. tostring(DebindPrivate.Options.stateDriverPeriod));
            check(Period.Stored() == STORED, "Stored answers " .. tostring(Period.Stored()));
        end);
    end);

    -- **Forgetting a feature stands in for setting its global to nil and reloading**, and a reload
    -- rebuilds: an override forgotten without one stays on the manager until something else
    -- rebuilds. The other features' globals stay where they are.
    test("forget puts one feature back, rebuilds, and leaves the others", function()
        WithBench(function(_, printed)
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            check(rawget(_G, "DebindBench_rebuild") ~= nil, "setup: the rebuild record was never written");
            SlashCmdList.DEBBENCH("period 0.05");
            RunQueued();

            -- Typed the way a hand types it: the names are camelCase and the command is not.
            SlashCmdList.DEBBENCH("forget statedriverperiod");
            check(rawget(_G, "DebindBench_stateDriverPeriod") == nil, "the period's global is still there");
            check(rawget(_G, "DebindBench_rebuild") ~= nil, "forgetting the period took the rebuild record too");
            RunQueued();
            check(manager:GetAttribute("updatetime") == STORED,
                "after forgetting, the manager runs on " .. tostring(manager:GetAttribute("updatetime")));
            check(printed[#printed] == "stateDriverPeriod is back to its first state.", "said: " .. tostring(printed[#printed]));
        end);
    end);

    test("forget with no name, or a name nothing saves under, lists the names and forgets nothing", function()
        WithBench(function(bench, printed)
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            local names = table.concat(bench.SavedNames(), ", ");
            for _, line in ipairs({ "forget", "forget nosuchfeature" }) do
                SlashCmdList.DEBBENCH(line);
                check(printed[#printed] == "saved: " .. names, line .. ": said " .. tostring(printed[#printed]));
            end
            check(rawget(_G, "DebindBench_rebuild") ~= nil, "a forget with no name took a record");
            check(not DebindPrivate.IsUpdateBindingsQueued(), "a forget that forgot nothing queued a rebuild");
        end);
    end);

    -- **Forgetting goes through the same gate as saving.** A name no feature declared is refused,
    -- rather than a global of that name quietly cleared and reported as done.
    test("Forget refuses a name nothing declared", function()
        WithBench(function(bench)
            local standing = {};
            _G.DebindBench_rebuilds = standing;
            local ok, err = pcall(bench.Forget, "rebuilds");
            check(not ok and tostring(err):find("no Bench.Saves", 1, true), "an undeclared name was forgotten");
            check(rawget(_G, "DebindBench_rebuilds") == standing, "the undeclared name's global was cleared");
        end);
    end);

    test("off goes back to the stored period", function()
        WithBench(function()
            SlashCmdList.DEBBENCH("period 0.05");
            RunQueued();
            SlashCmdList.DEBBENCH("period off");
            RunQueued();
            check(manager:GetAttribute("updatetime") == STORED, "the manager runs on " .. tostring(manager:GetAttribute("updatetime")));
        end);
    end);

    -- **0.2 is not "no override".** It is the default, which leaves the manager alone, whatever the
    -- reader stored.
    test("an override of the default takes the stored period off the manager", function()
        WithBench(function()
            DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true);
            SlashCmdList.DEBBENCH("period " .. DEFAULT);
            RunQueued();
            check(manager:GetAttribute("updatetime") == DEFAULT, "the manager runs on " .. tostring(manager:GetAttribute("updatetime")));
        end);
    end);

    test("a period out of range is refused and changes nothing", function()
        WithBench(function(bench, printed)
            for _, given in ipairs({ "5", "-1", "fast", "" }) do
                SlashCmdList.DEBBENCH("period " .. given);
                check(bench.Settings("stateDriverPeriod").override == nil, "\"" .. given .. "\" was taken");
            end
            check(not DebindPrivate.IsUpdateBindingsQueued(), "a refused period queued a rebuild");
            check(#printed == 4 and printed[1]:match("^/debbench period "), "no usage was printed: " .. tostring(printed[1]));
        end);
    end);

    -- **NaN passes every range check**, since it compares false with everything. The client's
    -- `tonumber` is believed to read "nan" (its `strtod` does); this interpreter's answers nil, so
    -- the spec stands one in that reads it the way the client would.
    test("nan is refused as a period", function()
        WithBench(function(bench)
            local realToNumber = _G.tonumber;
            _G.tonumber = function(text, ...)
                if (text == "nan") then
                    return 0 / 0;
                end
                return realToNumber(text, ...);
            end
            local ok, err = pcall(SlashCmdList.DEBBENCH, "period nan");
            _G.tonumber = realToNumber;
            check(ok, err);
            local override = bench.Settings("stateDriverPeriod").override;
            check(override == nil, "nan was taken as " .. tostring(override));
        end);
    end);

    test("a NaN answered by the bench reads as the default", function()
        WithBench(function(bench)
            bench.OnAsk("stateDriverPeriod", function()
                return 0 / 0;
            end);
            local chosen = Period.Chosen();
            check(chosen == DEFAULT, "Chosen answers " .. tostring(chosen));
        end);
    end);

    test("without the bench, the period is the stored one", function()
        check(DebindPrivate.Bench == nil, "a bench is attached");
        check(Period.Chosen() == STORED, "Chosen answers " .. tostring(Period.Chosen()));
    end);

    -- **A bench feature never breaks Debind.** An answer that raises is no answer, and the rebuild
    -- goes by the stored period.
    test("an override that raises goes to the error handler and the stored period stands", function()
        WithBench(function(bench)
            bench.OnAsk("stateDriverPeriod", function()
                error("BENCHPERIOD-RAISES");
            end);
            local before = #shim.world.reportedErrors;
            local chosen = Period.Chosen();
            local handed = shim.world.reportedErrors[before + 1];
            table.remove(shim.world.reportedErrors, before + 1);
            check(chosen == STORED, "Chosen answers " .. tostring(chosen));
            check(handed and handed:find("BENCHPERIOD-RAISES", 1, true), "the error never reached the error handler");
        end);
    end);

    test("the section shows the override, what each side wants and what the manager runs on", function()
        WithBench(function(bench)
            local section = bench.Section("stateDriverPeriod");
            local record = bench.Records("stateDriverPeriod");

            section.sample(record);
            local text = section.text(record);
            check(text:match("^Not overriding\n"), "no override:\n" .. text);
            check(text:find("\nWanted by the last rebuild: no rebuild recorded\n", 1, true), "before any rebuild:\n" .. text);

            SlashCmdList.DEBBENCH("period 0.05");
            RunQueued();
            section.sample(record);
            text = section.text(record);
            local wanted = table.concat({
                "|cffffd200Overriding: 0.05|r",
                "Chosen: 0.05 (stored 0.1)",
                "Wanted by the last rebuild: 0.05",
                "Manager updatetime: 0.05",
                "Sampled: " .. date("%H:%M:%S", record.at),
            }, "\n");
            check(text == wanted, "with an override:\n" .. text);

            -- What the manager runs on is read off the manager: another addon's write shows as it is.
            manager.__attributes.updatetime = 0.12;
            section.sample(record);
            text = section.text(record);
            check(text:find("\nManager updatetime: 0.12\n", 1, true), "a foreign period:\n" .. text);

            SlashCmdList.DEBBENCH("period 0");
            RunQueued();
            section.sample(record);
            text = section.text(record);
            check(text:find("\nManager updatetime: 0 (0 put there by Debind)\n", 1, true), "a 0 of ours:\n" .. text);
        end);
    end);

    -- **An override left from an earlier session is said at login.** Nothing else on screen shows
    -- it, and every key with a beat runs on it.
    --
    -- Every frame of the bench's that listens for the login hears it, as in the client: the test kit
    -- listens too and may say why it is off, so what is asked about is the override's line alone.
    test("a standing override is said at login, and nothing is said without one", function()
        WithBench(function(bench, printed, loadMark)
            local logins = {};
            for _, entry in ipairs(frames.since(loadMark)) do
                if (entry.kind == "RegisterEvent" and entry.name == "PLAYER_LOGIN") then
                    logins[#logins + 1] = entry.frame;
                end
            end
            check(#logins > 0, "the bench listens for no login");
            local function Login()
                for _, frame in ipairs(logins) do
                    frame:GetScript("OnEvent")(frame, "PLAYER_LOGIN");
                end
            end
            local function SaidOverride()
                for _, line in ipairs(printed) do
                    if (line:find("state driver period", 1, true)) then
                        return line;
                    end
                end
                return nil;
            end

            Login();
            check(not SaidOverride(), "said at login with no override: " .. tostring(SaidOverride()));

            bench.Settings("stateDriverPeriod").override = 0.05;
            Login();
            local said = SaidOverride();
            check(said and said:find("0.05", 1, true), "the override was not said at login");
        end);
    end);

    return T;
end
