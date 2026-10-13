-- Compiles Lua and reports what 5.1 says about it. Nothing is run.
--
-- The parser has to be the game's, not one that also knows 5.2 and 5.3: a `goto` or a `//` reads
-- fine to those and leaves the client with a chunk it cannot compile. In a snippet body that shows up
-- as one key quietly not working; in a file, as one `LUA_WARNING` line at login.
--
--   lua5.1 tools/lib/syntax.lua --chunks <requestFile> <responseFile>
--       a list of sources (`records.lua`), each named `=b`; the response is one record per source,
--       its error (`b:<line>: <message>`) or empty. `check-snippets.js` sends snippet bodies,
--       `check-syntax.js` whole files: the files go as content and never as paths, since this
--       process cannot open every path a checkout may hold (`lua51.js` says why).

local mode, requestPath, responsePath = ...;
assert(mode and requestPath and responsePath, "usage: syntax.lua --chunks <request> <response>");
-- A mistyped mode refused here, rather than read as something else and answered with nonsense.
assert(mode == "--chunks", "unknown mode: " .. tostring(mode));

local here = arg and arg[0] and arg[0]:match("^(.*)[/\\][^/\\]+$") or "tools/lib";
local records = dofile(here .. "/records.lua");

local request = assert(io.open(requestPath, "rb"), requestPath .. " could not be opened");
local sources = records.decode(request:read("*a"));
request:close();

local errors = {};
for k, source in ipairs(sources) do
    local _, err = loadstring(source, "=b");
    errors[k] = err or "";
end

local out = assert(io.open(responsePath, "wb"));
out:write(records.encode(errors));
out:close();
