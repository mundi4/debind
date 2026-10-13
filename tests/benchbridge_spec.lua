-- The door between Debind and `!!DebindBench` (`building-the-dev-tool-base.md` 2-1).
--
-- **Both halves are the real files**, loaded through the same `shim.loadAddon` the runner uses: the
-- bench's `Bridge.lua` puts its global up, the way it does when the game loads that addon first, and
-- Debind's `DebindBench.lua` is then loaded against it. A stand-in for either half would be the spec
-- agreeing with itself about a contract nothing else reads.

return function(DebindPrivate, _, ctx)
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

    local shim = require("wow_shim");
    local loadOpts = { shipped = ctx.shipped, readFile = ctx.readFile };

    local function loadBench()
        return shim.loadAddon(ctx.repoRoot .. "/!!DebindBench", { "Core/Bridge.lua" }, {}, loadOpts);
    end

    local function loadDoor()
        return shim.loadAddon(ctx.repoRoot .. "/Debind", { "DebindBench.lua" }, {}, loadOpts);
    end

    test("without the bench installed, Debind has no Bench", function()
        check(DebindPrivate.Bench == nil, "Bench is set with no bench installed");
    end);

    test("the bench puts its global up when it loads", function()
        local bench = loadBench();
        local up = _G.DebindBench;
        _G.DebindBench = nil;
        check(up == bench, "_G.DebindBench is not the bench's own table");
    end);

    test("a development Debind takes the bench and hands it its private table", function()
        local bench = loadBench();
        local private = loadDoor();
        _G.DebindBench = nil;
        if (ctx.shipped) then
            return;
        end
        check(private.Bench == bench, "Debind did not take the bench");
        check(bench.debind == private, "the bench was not handed Debind's private table");
    end);

    -- **A released Debind never hands its private table to a global.** Anything can set one by that
    -- name; only a working tree has a reason to look for it.
    test("a shipped Debind ignores the bench", function()
        if (not ctx.shipped) then
            return;
        end
        local bench = loadBench();
        local private = loadDoor();
        _G.DebindBench = nil;
        check(private.Bench == nil, "a shipped Debind took the bench");
        check(bench.debind == nil, "a shipped Debind handed the bench its private table");
    end);

    return T;
end
