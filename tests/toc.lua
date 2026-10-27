-- Reads an addon's TOC for the files the client loads from it, so every addon the specs load comes in
-- by the lines the game reads rather than by a list of our own, which would keep loading itself after
-- the TOC changed. `run.lua` reads Debind's, DebindStorage's and DebindUI's with it, `benchaddon.lua`
-- the bench's.
--
-- **Only what can be loaded as it is.** A file is Lua, or an XML holding nothing but `Script` and
-- `Include` tags that name files. Anything else in an XML (a frame, a template, a `Script` with its
-- code inline) is something the client builds and this does not, so a spec would run against an
-- addon the game never builds: it raises, unless the caller says it builds that part itself.

local gameType = require("gametype");

local M = {};

local function SlashPath(path)
    return (path:gsub("\\", "/"));
end

--- Every file `dir/toc` names, in order, and its `##` directives, as the TOC is written. A file is
--- `{ path =, line =, conditions =, debug = }`: the path from `dir`, the TOC line it came by (itself,
--- or the XML), that line's game type conditions (`gametype.lua`), and whether it stands in a
--- `#@debug@` block, which the packager deletes (`Loads` leaves those out of a shipped build). An XML
--- line is its `Script` files in its own order, an `Include` opened where it stands. `directives` is
--- `{ [name] = { value =, debug = } }`. `opts.framesBuilt` is the caller's word that it builds what an
--- XML declares besides its scripts.
function M.Read(readFile, dir, toc, opts)
    local framesBuilt = opts and opts.framesBuilt;
    local entries, directives = {}, {};
    local inDebug = false;
    local function walkXml(rel, line, conditions)
        local xmlDir = rel:match("^(.*)/[^/]*$");
        local xml = assert(readFile(dir .. "/" .. rel), rel):gsub("<!%-%-.-%-%->", "");
        if (not framesBuilt) then
            for tag, rest in xml:gmatch("<(%a+)([^>]*)>") do
                local named = rest:match("^%s+file%s*=") ~= nil;
                if (not (tag == "Ui" or ((tag == "Script" or tag == "Include") and named))) then
                    error("toc: " .. toc .. " loads " .. rel .. ", which holds a <" .. tag .. "> this does not build", 0);
                end
            end
        end
        for tag, file in xml:gmatch("<(%a+)%s+file%s*=%s*\"([^\"]+)\"") do
            file = SlashPath(file);
            file = xmlDir and (xmlDir .. "/" .. file) or file;
            if (tag == "Include") then
                walkXml(file, line, conditions);
            elseif (tag == "Script") then
                entries[#entries + 1] = { path = file, line = line, conditions = conditions, debug = inDebug };
            end
        end
    end
    for text in assert(readFile(dir .. "/" .. toc), toc):gmatch("[^\r\n]+") do
        if (text:match("^%s*#@debug@")) then
            inDebug = true;
        elseif (text:match("^%s*#@end%-debug@")) then
            inDebug = false;
        end
        local name, value = text:match("^%s*##%s*([^:]-)%s*:%s*(.-)%s*$");
        local path, conditions = gameType.Split(text);
        if (name) then
            directives[name] = { value = value, debug = inDebug };
        elseif (path and path:match("%.xml$")) then
            walkXml(path, path, conditions);
        elseif (path and path:match("%.lua$")) then
            entries[#entries + 1] = { path = path, line = path, conditions = conditions, debug = inDebug };
        elseif (path) then
            -- Loaded as Lua it would die somewhere unrelated; the game reads it as what it is.
            error("toc: " .. toc .. " loads " .. path .. ", which is neither Lua nor XML", 0);
        end
    end
    return entries, directives;
end

--- `entries` less each whose TOC line `leftOut` names. **A name that matches no line raises**: the TOC
--- moved or renamed it, and the file would be loaded with nothing saying so.
function M.Without(entries, leftOut, toc)
    local matched, kept = {}, {};
    for _, entry in ipairs(entries) do
        if (leftOut[entry.line]) then
            matched[entry.line] = true;
        else
            kept[#kept + 1] = entry;
        end
    end
    for line in pairs(leftOut) do
        if (not matched[line]) then
            error("toc: " .. toc .. " has no line " .. line .. " to leave out", 0);
        end
    end
    return kept;
end

--- The entries `client` (the shim's `world.client`) loads, in order, and those it does not, which
--- another client does. **A `#@debug@` entry is in neither when `shipped`**: the packager deleted it.
--- `toc` names the file in an error.
function M.Loads(entries, client, toc, shipped)
    local loads, skipped = {}, {};
    for _, entry in ipairs(entries) do
        if (shipped and entry.debug) then
            -- Not in the build at all.
        elseif (gameType.Loads(entry.conditions, client, toc)) then
            loads[#loads + 1] = entry;
        else
            skipped[#skipped + 1] = entry;
        end
    end
    return loads, skipped;
end

function M.Paths(entries)
    local paths = {};
    for i, entry in ipairs(entries) do
        paths[i] = entry.path;
    end
    return paths;
end

return M;
