-- Loads `!!DebindBench` the way the client does: every file its TOC lists for the client the shim
-- answers as (`shim.world.client`), in that order. A spec that named the files itself would keep
-- loading its own list after the TOC changed, and test a bench the game never builds.
--
-- The bench's global and its saved globals are cleared again, so what a spec holds is the bench's
-- own table and every record starts empty. `Forget`, the third value, clears the saved globals once
-- more: a spec calls it when it is done, so nothing it saved reaches the next. **Every
-- `DebindBench_` global, not only the ones the TOC names**: a section a spec stands up for itself
-- saves under its own key too. The fourth value is the globals the TOC's `## SavedVariables:` names,
-- and the fifth the files the TOC loads on some other client only.

local shim = require("wow_shim");
local toc = require("toc");

return function(ctx)
    local dir = ctx.repoRoot .. "/!!DebindBench";
    local entries, directives = toc.Read(ctx.readFile, dir, "!!DebindBench.toc");
    local saved = {};
    local declared = directives.SavedVariables;
    if (declared and not (ctx.shipped and declared.debug)) then
        for name in declared.value:gmatch("[%w_]+") do
            saved[#saved + 1] = name;
        end
    end
    local loads, others = toc.Loads(entries, shim.world.client, "!!DebindBench.toc", ctx.shipped);
    local files, skipped = toc.Paths(loads), toc.Paths(others);

    local function Forget()
        local standing = {};
        for name in pairs(_G) do
            if (type(name) == "string" and name:match("^DebindBench_")) then
                standing[#standing + 1] = name;
            end
        end
        for i = 1, #standing do
            _G[standing[i]] = nil;
        end
    end

    local bench = shim.loadAddon(dir, files, {}, { shipped = ctx.shipped, readFile = ctx.readFile });
    _G.DebindBench = nil;
    Forget();
    return bench, files, Forget, saved, skipped;
end
