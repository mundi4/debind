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

--- The parts of DebindUI the test kit reads, handed over by `DebindUI/DebindBench.lua` as DebindUI
--- loads, which is when the window is first opened and so after this addon. Not DebindUI's whole table:
--- it holds `Core`, the door onto the core.
Bench.debindUI = nil;

function Bench.AttachDebindUI(parts)
    Bench.debindUI = parts;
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

--- **Each feature saves in a global of its own, `DebindBench_<name>`**, which the TOC's
--- `## SavedVariables:` has to name; the client saves nothing it does not name. Apart, so a developer
--- puts one feature back to its first state by setting its global to nil and reloading, and leaves
--- the others alone. A feature's records and settings share its global for the same reason: going
--- back to the first state takes its choices with its observations.
---
--- **A feature declares the name it saves under as it loads** (`Saves`), and an undeclared name is
--- refused. The declarations are what lets `benchsaved_spec` hold every feature against the TOC by
--- loading the bench alone; a feature that saved without declaring would be one it cannot see.
---
--- `rawget`, because a global not there yet is an ordinary answer. **Not before this addon's
--- `ADDON_LOADED`**: the saved table arrives after its files run, and one made here earlier would
--- be thrown away.
local saves = {};

function Bench.Saves(name)
    saves[name] = true;
end

function Bench.SavedNames()
    local names = {};
    for name in pairs(saves) do
        names[#names + 1] = name;
    end
    table.sort(names);
    return names;
end

--- The declared name `typed` stands for, matched without regard to case, or nil. What a developer
--- types is lower-cased on the way in (`AddCommand`), and the names are camelCase.
function Bench.SavedName(typed)
    if (type(typed) ~= "string") then
        return nil;
    end
    local wanted = strlower(typed);
    for name in pairs(saves) do
        if (strlower(name) == wanted) then
            return name;
        end
    end
    return nil;
end

local function Declared(name, level)
    if (not saves[name]) then
        error("the bench saves nothing under " .. tostring(name) .. ": no Bench.Saves for it", level);
    end
end

local function Slot(name, field)
    Declared(name, 4);
    local global = "DebindBench_" .. name;
    local saved = rawget(_G, global);
    if (type(saved) ~= "table") then
        saved = {};
        _G[global] = saved;
    end
    saved[field] = saved[field] or {};
    return saved[field];
end

--- A feature's record, which is what a session reads from the saved variables after a `/reload`.
function Bench.Records(name)
    return Slot(name, "records");
end

--- A feature's settings: what the developer chose, kept across a `/reload`. **Apart from its
--- record**, which is what happened: the copy button hands out the record, and a choice is not an
--- observation.
function Bench.Settings(name)
    return Slot(name, "settings");
end

--- A feature back to its first state, records and settings both: what setting its global to nil
--- and reloading does, without the reload.
function Bench.Forget(name)
    Declared(name, 3);
    _G["DebindBench_" .. name] = nil;
end

--- A declaration taken back, its global with it. For a name declared for a while only, such as a
--- section the test kit stands up for one case: left declared, `/debbench forget` lists it and it
--- stands outside the TOC for the rest of the session.
function Bench.Unsave(name)
    Bench.Forget(name);
    saves[name] = nil;
end
