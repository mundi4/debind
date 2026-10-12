-- Loads `!!DebindBench` the way the client does: every file its TOC lists, in that order. A spec
-- that named the files itself would keep loading its own list after the TOC changed, and test a
-- bench the game never builds.
--
-- The global and the saved variables the bench puts up are cleared again, so what a spec holds is
-- the bench's own table and the record starts empty.

local shim = require("wow_shim");

return function(ctx)
    local dir = ctx.repoRoot .. "/!!DebindBench";
    local toc = assert(ctx.readFile(dir .. "/!!DebindBench.toc"));
    local files = {};
    for line in toc:gmatch("[^\r\n]+") do
        line = line:match("^%s*(.-)%s*$");
        if (line:match("%.lua$")) then
            files[#files + 1] = line;
        elseif (line ~= "" and not line:match("^#")) then
            -- The client would load it and this would not; better no bench than a different one.
            error("benchaddon: !!DebindBench.toc lists " .. line .. ", which this loader cannot load", 0);
        end
    end
    local bench = shim.loadAddon(dir, files, {}, { shipped = ctx.shipped, readFile = ctx.readFile });
    _G.DebindBench = nil;
    _G.DebindBenchDB = nil;
    return bench, files;
end
