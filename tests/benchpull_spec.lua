-- The bench's measurement of the pull (`!!DebindBench/Features/Pull.lua`): what it times, and how it
-- tells a frame a pass ran in from one none did.
--
-- The bench is the real one (`benchaddon.lua`). The clock is this file's, so every number has one
-- right answer: a round of the watcher's questions, a pulling call and a pass each move it by an
-- amount of their own. The frames are the shell's (`wow_frames.lua`, `runFrame`), in the client's
-- order, and the pass is `Interp:beat()`, whose body reports its own time as it does in the game.
--
-- What is **not** here: the numbers themselves. Those are the game's.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local restricted = require("restricted");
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

    local GUID = "Player-1-BENCHPULL";
    local manager = _G.SecureStateDriverManager;
    local BeatPull = DebindPrivate.BeatPull;

    -- In milliseconds, as `debugprofilestop` answers.
    local TICK, CALL, PASS, BEAT, REST = 0.002, 0.003, 0.050, 0.020, 0.010;

    local function Profile(actions, on)
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = { updateKeysEveryFrame = on or nil },
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    local function Tail()
        return {
            { key = "F1", type = Constants.SPELL, value = 585, seq = 1, conditions = { mounted = true } },
            { key = "F1", type = Constants.GIVEBACK, seq = 2 },
        };
    end

    --- Runs `fn(bench, printed, world)` with the bench attached, the clock and the frames this
    --- file's, and everything put back however `fn` ends. `managerAhead` is where the manager came
    --- to get its `OnUpdate`: after the bench loaded, as the feature needs, or before it.
    local function WithBench(managerAhead, actions, on, fn)
        local clock, now = 0, 0;
        local real = {
            print = _G.print, debugprofilestop = _G.debugprofilestop, GetTime = _G.GetTime,
            Ask = BeatPull.Ask, Pull = BeatPull.Pull, Request = _G.C_Spell.RequestLoadSpellData,
        };
        local printed = {};
        _G.print = function(text)
            printed[#printed + 1] = (tostring(text):gsub("^.-|r ", ""));
        end
        _G.debugprofilestop = function() return clock; end
        _G.GetTime = function() return now; end
        BeatPull.Ask = function()
            clock = clock + TICK;
            return real.Ask();
        end
        _G.C_Spell.RequestLoadSpellData = function(...)
            clock = clock + CALL;
            return real.Request(...);
        end
        -- `Pull` kept the client's function when its file loaded, so its call is clocked here.
        BeatPull.Pull = function()
            clock = clock + CALL;
            return real.Pull();
        end

        local bench, _, Forget = LoadBench(ctx);
        DebindPrivate.Bench = bench;
        bench.AttachDebind(DebindPrivate);
        if (managerAhead) then
            -- Shown again, it takes a place after the bench's frames, and so runs ahead of them.
            manager:Hide();
            manager:Show();
        end

        Profile(actions, on);
        local mark = frames.mark();
        DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true);
        local interp = restricted.new(DebindPrivate, shim.world);
        interp:replay(frames.since(mark));
        frames.managerPass = function()
            clock = clock + (PASS - BEAT);
            -- The beat's own body, between the two stamps Debind takes around it.
            local start = DebindPrivate.BindingDriver.DebindBeatStart;
            DebindPrivate.BindingDriver.DebindBeatStart = function(...)
                start(...);
                clock = clock + BEAT;
            end
            interp:beat();
            DebindPrivate.BindingDriver.DebindBeatStart = start;
        end
        -- Something every frame pays between the two frames, a pass or none.
        local other = frames.newFrame("Frame");
        other:SetScript("OnUpdate", function() clock = clock + REST; end);

        local world = {};
        function world.Frames(n)
            for _ = 1, n do
                now = now + 0.01;
                frames.runFrame(0.01);
            end
        end
        local ok, err = pcall(fn, bench, printed, world);

        other:SetScript("OnUpdate", nil);
        frames.managerPass = nil;
        for name, value in pairs(real) do
            if (name == "Ask" or name == "Pull") then
                BeatPull[name] = value;
            elseif (name == "Request") then
                _G.C_Spell.RequestLoadSpellData = value;
            else
                _G[name] = value;
            end
        end
        DebindPrivate.Bench = nil;
        DebindPrivate.OnBeatTimed = nil;
        Forget();
        frames.drainTimers();
        if (not ok) then
            error(err, 0);
        end
    end

    local function Near(a, b)
        return a and math.abs(a - b) < 1e-6;
    end

    test("the tick, the call and the pass each come out as what the clock was moved by", function()
        WithBench(true, Tail(), true, function(bench, printed, world)
            check(BeatPull.Running(), "the watcher is not running -- bad premise");
            SlashCmdList.DEBBENCH("pull 1");
            local last = bench.Records("pull").last;
            if (not Constants.DEBUG) then
                check(last and last.passSkipped, "a build that times no beat started the pass measurement");
                check(Near(last.tick, TICK * 1000), "the tick is " .. tostring(last.tick));
                return;
            end
            check(last == nil, "a record was written before the pass was measured");
            world.Frames(120);
            last = bench.Records("pull").last;
            check(last, "the measurement never finished: " .. table.concat(printed, " / "));
            check(Near(last.tick, TICK * 1000), "the tick is " .. tostring(last.tick));
            check(Near(last.call, CALL * 1000), "the call is " .. tostring(last.call));
            check(last.eventInside == last.eventCalls and last.eventCalls > 0,
                "the event came inside " .. tostring(last.eventInside) .. " of " .. tostring(last.eventCalls));
            check(last.texts == 1 and last.units == 0, "the watch is " .. tostring(last.texts) .. " and " .. tostring(last.units));
            check(last.withPass > 0 and last.withoutPass > 0,
                "the frames fell " .. tostring(last.withPass) .. " and " .. tostring(last.withoutPass));
            check(last.outside == 0, tostring(last.outside) .. " pulls were answered outside the two frames");
            check(Near(last.pass, PASS * 1000), "the pass is " .. tostring(last.pass));
            check(Near(last.beat, BEAT * 1000), "the beat's body is " .. tostring(last.beat));
            -- The pulling call is in neither span: the stamp is taken after it.
            check(Near(last.spanWithoutPass, REST * 1000), "a frame without a pass is " .. tostring(last.spanWithoutPass));
            check(DebindPrivate.OnBeatTimed == nil, "the listener was left on the beat");

            local text = bench.Section("pull").text(bench.Records("pull"));
            check(text:find("^Tick: 2%.00 us %(1 texts, 0 units%)\nCall: 3%.00 us %(event inside the call: 100 of 100%)\nPass: 50%.0 us"),
                "the section says:\n" .. text);
        end);
    end);

    -- The feature's own account of where it cannot see the pass, which is every frame of this
    -- harness unless the manager is put ahead: the bench loads here after the manager was shown.
    test("with the manager behind both frames the pass is said to be unmeasured, and the pulls counted", function()
        if (not Constants.DEBUG) then
            return;
        end
        WithBench(false, Tail(), true, function(bench, _, world)
            SlashCmdList.DEBBENCH("pull 1");
            world.Frames(120);
            local last = bench.Records("pull").last;
            check(last, "the measurement never finished");
            check(last.pass == nil, "a pass of " .. tostring(last.pass) .. " was reported");
            check(last.withPass == 0, tostring(last.withPass) .. " frames had a pass between the two");
            check(last.outside > 0, "no pull was counted as answered outside");
            local text = bench.Section("pull").text(bench.Records("pull"));
            check(text:find("\nPass: not measured, ", 1, true), "the section says:\n" .. text);
        end);
    end);

    test("with no watcher running nothing is measured", function()
        WithBench(true, Tail(), false, function(bench, printed)
            check(not BeatPull.Running(), "the watcher runs with the option off -- bad premise");
            SlashCmdList.DEBBENCH("pull");
            check(bench.Records("pull").last == nil, "a record was written");
            check(printed[#printed]:find("the watcher is not running", 1, true), "said: " .. tostring(printed[#printed]));
        end);
    end);

    return T;
end
