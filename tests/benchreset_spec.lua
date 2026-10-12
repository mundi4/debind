-- The harness half of the bench watching other addons: a hook the bench puts on the frames' shared
-- method table must not outlive the spec that loaded it (`wow_frames.lua`, `__restoreMethods`).
--
-- **A spec of its own**, because what it calls is the runner's whole reset: listeners, timers and
-- the recording go with it, and any test after it in the same spec would run in that wiped world.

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

    test("the frames' methods are the harness's own again after a reset", function()
        local before = getmetatable(CreateFrame("Frame")).__index.RegisterEvent;
        local bench = LoadBench(ctx);
        local hooked = getmetatable(CreateFrame("Frame")).__index.RegisterEvent;
        bench.Watch(false);
        _G.DebindBenchDB = nil;
        check(hooked ~= before, "the bench put no hook on the method table");
        frames.reset();
        check(getmetatable(CreateFrame("Frame")).__index.RegisterEvent == before, "the hook outlived the reset");
    end);

    return T;
end
