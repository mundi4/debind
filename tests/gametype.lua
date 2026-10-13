-- Which TOC lines a client loads, by the game type conditions written after the path. `run.lua`
-- reads `Debind.toc` with it and `benchaddon.lua` reads `!!DebindBench.toc`, so the two TOCs are
-- read by one rule and a conditional line added to either is picked up without a list to update.

local M = {};

--- Each client's own game type and the ones it recognises. Retail does not know `camelot`, and **a
--- condition naming only game types the client does not recognise is satisfied** (`Debind.toc`
--- measured that), so a line with `AllowLoadGameType camelot` alone loads on retail here too, as it
--- does in the game.
local CLIENTS = {
    mainline = { gameType = "standard", known = { standard = true } },
    camelot = { gameType = "camelot", known = { standard = true, camelot = true } },
};

--- One TOC line as its path, slashes forward, and the text after it: `""` on a line with no
--- conditions. Nil for a blank line or a comment.
function M.Split(line)
    line = line:match("^%s*(.-)%s*$");
    if (line == "" or line:match("^#")) then
        return nil;
    end
    local path, conditions = line:match("^(%S+)(.*)$");
    return (path:gsub("\\", "/")), conditions;
end

--- Whether `client` (the shim's `world.client`: nil for retail, `"camelot"`) loads a line carrying
--- `conditions`. `toc` names the file in an error.
function M.Loads(conditions, client, toc)
    local written = CLIENTS[client or "mainline"];
    if (not written) then
        error("gametype: no game types are written down for the client " .. tostring(client), 0);
    end
    local known, current = written.known, written.gameType;
    local loads = true;
    local rest = conditions:gsub("%[(%a+)%s+([^%]]*)%]", function(directive, list)
        local recognised, named = false, false;
        for name in list:gmatch("[%w_]+") do
            recognised = recognised or known[name] ~= nil;
            named = named or name == current;
        end
        if (directive == "AllowLoadGameType") then
            loads = loads and (named or not recognised);
        elseif (directive == "ExcludeLoadGameType") then
            loads = loads and not named;
        else
            error("gametype: " .. toc .. " carries [" .. directive .. "], which this cannot read", 0);
        end
        return "";
    end);
    if (rest:match("%S")) then
        error("gametype: " .. toc .. " has " .. rest .. " after a path, which this cannot read", 0);
    end
    return loads;
end

return M;
