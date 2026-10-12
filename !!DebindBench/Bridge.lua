local _, Bench = ...;

--- **The one place Debind and the bench meet.** Debind looks for this global from its own load
--- (`Debind/DebindBench.lua`); everything a tool needs from Debind comes through `Bench.debind`.
_G.DebindBench = Bench;

--- Debind's private table, from the moment Debind starts loading. Most of it is filled in only by
--- Debind's own `ADDON_LOADED` (`InitDB`). **A handler this addon puts on that same event runs
--- before `InitDB`**, since this addon registered first: it would find `Options` and the profile
--- still empty.
Bench.debind = nil;

local reporters = {};

function Bench.AttachDebind(private)
    Bench.debind = private;
end

--- **What Debind calls, and the only thing it calls on the bench after loading.** A feature takes a
--- `kind` with `OnReport`; Debind names the kind and passes plain values, so a new feature never
--- changes this file and a kind nobody took costs Debind one lookup.
---
--- **A feature's error never reaches Debind.** It goes to the error handler instead: a development
--- tool that breaks a rebuild is the tool corrupting the thing it was put there to look at.
function Bench.Report(kind, ...)
    local reporter = reporters[kind];
    if (reporter) then
        local ok, err = pcall(reporter, ...);
        if (not ok) then
            geterrorhandler()(err);
        end
    end
end

function Bench.OnReport(kind, reporter)
    reporters[kind] = reporter;
end

--- A feature's own table under `DebindBenchDB.records`, which is what a session reads after a
--- `/reload`. **Not before this addon's `ADDON_LOADED`**: the saved table arrives after its files
--- run, and one made here earlier would be thrown away.
function Bench.Records(name)
    local db = _G.DebindBenchDB;
    if (type(db) ~= "table") then
        db = {};
        _G.DebindBenchDB = db;
    end
    db.records = db.records or {};
    local record = db.records[name];
    if (not record) then
        record = {};
        db.records[name] = record;
    end
    return record;
end
