-- Loads `!!DebindBench` the way the client does: every file its TOC lists, in that order. A spec
-- that named the files itself would keep loading its own list after the TOC changed, and test a
-- bench the game never builds.
--
-- The bench's global and its saved globals are cleared again, so what a spec holds is the bench's
-- own table and every record starts empty. `Forget`, the third value, clears the saved globals once
-- more: a spec calls it when it is done, so nothing it saved reaches the next. **Every
-- `DebindBench_` global, not only the ones the TOC names**: a section a spec stands up for itself
-- saves under its own key too. The fourth value is the globals the TOC's `## SavedVariables:` names.

local shim = require("wow_shim");

return function(ctx)
    local dir = ctx.repoRoot .. "/!!DebindBench";
    local toc = assert(ctx.readFile(dir .. "/!!DebindBench.toc"));
    local files, saved = {}, {};
    for line in toc:gmatch("[^\r\n]+") do
        line = line:match("^%s*(.-)%s*$");
        local declared = line:match("^## SavedVariables:(.*)$");
        if (declared) then
            for name in declared:gmatch("[%w_]+") do
                saved[#saved + 1] = name;
            end
        elseif (line:match("%.lua$")) then
            files[#files + 1] = line;
        elseif (line ~= "" and not line:match("^#")) then
            -- The client would load it and this would not; better no bench than a different one.
            error("benchaddon: !!DebindBench.toc lists " .. line .. ", which this loader cannot load", 0);
        end
    end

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
    return bench, files, Forget, saved;
end
