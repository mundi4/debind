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

--- **What Debind calls to tell the bench something.** A feature takes a `kind` with `OnReport`;
--- Debind names the kind and passes plain values, so a new feature never changes this file and a
--- kind nobody took costs Debind one lookup. `Ask` is the other way round.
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

local answerers = {};

--- **What Debind calls to ask the bench for a value**, such as one a developer put in place of a
--- stored option. A feature answers a `kind` with `OnAsk`. Nil is "nothing to say", and Debind goes
--- on as it would without the bench: a kind nobody took, a feature with no answer, and a feature
--- that raised all come back nil, the error going to the error handler as `Report`'s does.
function Bench.Ask(kind, ...)
    local answerer = answerers[kind];
    if (answerer) then
        local ok, answer = pcall(answerer, ...);
        if (ok) then
            return answer;
        end
        geterrorhandler()(answer);
    end
    return nil;
end

function Bench.OnAsk(kind, answerer)
    answerers[kind] = answerer;
end

--- `DebindBenchDB[field][name]`, made where it is missing. **Not before this addon's
--- `ADDON_LOADED`**: the saved table arrives after its files run, and one made here earlier would
--- be thrown away.
local function Slot(field, name)
    local db = _G.DebindBenchDB;
    if (type(db) ~= "table") then
        db = {};
        _G.DebindBenchDB = db;
    end
    db[field] = db[field] or {};
    local slot = db[field][name];
    if (not slot) then
        slot = {};
        db[field][name] = slot;
    end
    return slot;
end

--- A feature's own table under `DebindBenchDB.records`, which is what a session reads after a
--- `/reload`.
function Bench.Records(name)
    return Slot("records", name);
end

--- A feature's own table under `DebindBenchDB.settings`: what the developer chose, kept across a
--- `/reload`. **Apart from `records`**, which is what happened: the copy button hands out a
--- record, and a choice is not an observation.
function Bench.Settings(name)
    return Slot("settings", name);
end
