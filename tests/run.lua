-- The headless spec runner, run from the repository root:
--   lua5.1 tests/run.lua

-- **5.1, and nothing newer.** The client is 5.1 and so is CI. What a newer interpreter answers
-- differently lands in places nothing else guards: a bare `%f` printed one way here and another
-- there, `2 ^ 2` rendered as "4.0" into bytes a golden locks, `loadstring` gone. Every one of
-- those cost a compensation in this harness while the specs also ran on 5.3. LuaJIT says 5.1 and
-- is welcome.
if (_VERSION ~= "Lua 5.1") then
    error("These specs run on Lua 5.1 only (this is " .. tostring(_VERSION) .. "). Run them with lua5.1.", 0);
end

local root = arg and arg[0] and arg[0]:match("^(.*)[/\\]run%.lua$") or "tests";
local repoRoot = root:match("^(.*)[/\\][^/\\]+$") or ".";

package.path = root .. "/?.lua;" .. package.path;

local shim = require("wow_shim");
local gameType = require("gametype");
shim.install();
-- **From here on, a global nothing defined is remembered rather than silently nil.** The run fails
-- on the list at the end; `wow_shim.lua`'s `ALLOWED_ABSENT` says what may be missing and why.
shim.watchGlobals();

local function readFile(path)
    local file = io.open(path, "rb");
    if (not file) then return nil, path .. " could not be opened"; end
    local contents = file:read("*a");
    file:close();
    return contents;
end

local function writeFile(path, contents)
    local file = assert(io.open(path, "wb"));
    file:write(contents);
    file:close();
end

local bench = false;
--- What a beat of the tail-key loop costs, priced from counts (`beatbench.lua`).
local benchBeat = false;
--- Rewrite the recorded files instead of comparing against them. The emission golden is a net for
--- a refactor and not a specification (`going-headless-outside-the-ui.md` section 6), so a
--- deliberate change to what a rebuild emits is answered by updating it and reading the diff --
--- the same discipline `tools/snippet-golden.txt` already runs on.
local updateGolden = false;
--- Read the shape a user gets rather than the one in the working tree: the `--@debug@` blocks come
--- out, `Constants.DEBUG` stops being true, and every branch under it changes answer
--- (`going-headless-outside-the-ui.md` section 10-2). **This has to be known before the addon is loaded**,
--- which is why the argument walk sits up here rather than beside the spec list.
local shipped = false;
--- Run the specs marked `slow` as well (the spec list says which and why).
local all = false;
--- `--only a,b`: exactly these specs, slow or not. A name that is not on the list stops the run
--- before any spec runs, since a misspelt one would otherwise run nothing and pass.
local only;
for i = 1, #(arg or {}) do
    if (arg[i] == "--bench") then bench = true; end
    if (arg[i] == "--bench-beat") then benchBeat = true; end
    if (arg[i] == "--update-golden") then updateGolden = true; end
    if (arg[i] == "--shipped") then shipped = true; end
    if (arg[i] == "--all") then all = true; end
    if (arg[i] == "--only") then
        only = {};
        for name in (arg[i + 1] or ""):gmatch("[^,]+") do
            only[name] = true;
        end
    end
end

local loadOpts = { shipped = shipped, readFile = readFile };

-- Two of the bundled libraries are plain Lua and the harness reads them rather than standing in
-- for what they do. `CallbackHandler-1.0` is the one that matters: `DebindPrivate.callbacks` is
-- built out of it in `Debind.lua`, and several specs used to hand-build a stub for that.
shim.loadLibs(repoRoot .. "/Debind/Libs", {
    "LibStub/LibStub.lua",
    "CallbackHandler-1.0/CallbackHandler-1.0.lua",
});

--- **The load order is `Debind/Debind.xml`'s, and it has to stay that way.** Every file here takes
--- upvalues off `DebindPrivate` when it is read -- `SecureBindings.lua` opens with
--- `local BindingDriver = DebindPrivate.BindingDriver` -- so a file read before the one that puts
--- the value there binds nil and fails much later, somewhere else.
---
--- **This is `Debind.xml` plus part of `DebindUI.xml`, and it is not "everything but the UI".** Section 11 of
--- `going-headless-outside-the-ui.md` says which rule decides: whether the
--- **function** needs a frame, not whether the file is UI.
---
---   `ActionDisplay.lua` and `ActionTooltip.lua` are `DebindUI.xml`'s and are here, in that XML's
---     order. Neither calls `CreateFrame` or touches the screen: the first resolves what an action
---     is called, the second **takes the tooltip as an argument** and puts its lines through the
---     client's `GameTooltip_Add...` functions. Everything drawn anywhere reads through them, so
---     leaving them out put the words a reader sees out of reach of every spec -- and put
---     `ActionCatalog` out of reach too, since it asks the first one to name a row
---   `LayerDisplay.lua` sits between them in that XML and needs no frame either: it names a layer
---     out of what the client answers, which is where a client's extra return value leaks through
---   `Selection.lua` follows them in that XML and needs no frame: the lists hand it what they draw
---     as an array, so the selection rule is asked about tables (`selection_spec.lua`)
---   `MenuKit.lua` is `DebindUI.xml`'s too, and only its drawing half needs a frame. The value
---     handlers and the issue rollup are asked about tables, which is what `menukit_spec.lua`
---     reaches; `Registry:Build` makes rows on a description and is out of reach here
---   `ActionMenuModel.lua`, `ActionMenuNodes.lua`, `ActionMenuItems.lua` and `DropDownMenus.lua`
---     are the whole action menu. A menu is rows built on a description, and what each row reads
---     and writes is decided here rather than by the client's menu, so `actionmenutree_spec.lua`
---     builds the real one on a stand-in and reads every row. `KeyCapture.lua` comes along for
---     `AnyRealKey`, which the [Unbind] row asks while it is built
---   `Flyout.lua` is UI and is here anyway. `SetBindingAttributes` asks it for a flyout opener
---     and that opener is a frame, so by that rule it sits on the in-game side; the file comes
---     along because the pipeline calls into it
---   `StorageUI.lua` is UI and is **not** here any more. It was, for two functions that decided
---     which layers the bring dialog offered; the tick moved onto the action and both went with
---     the dialog (`building-export-import.md` section 12)
---   `Public.lua` is **not** UI and is **not** here. It is in the TOC after `DebindUI.xml`
---     rather than in this XML, and nothing in the pipeline calls it - it is what other addons
---     call
---   `HelpText.lua` is in the TOC ahead of `DebindMessageFrame.lua` and needs no frame: it only
---     cuts a help page into blocks
---   `DevSeed.lua` is not Debind's at all any more - it is `!!DebindBench`'s, a separate addon that
---     loads ahead of Debind in the game and is on no list here (`benchaddon.lua` loads it)
local DEBIND_FILES = {
    "DebindBench.lua",
    "Constants.lua",
    "Client/Classes.lua",
    "Client/SpellBook.lua",
    "Client/TalentTree.lua",
    "Client/Atlases.lua",
    "SpecSpells.lua",
    "Spells.lua",
    "Conditions/Talents.lua",
    "Snippets.lua",
    "Ordering.lua",
    "Solver.lua",
    "Misc.lua",
    "Conditions/Units.lua",
    "Conditions/Specs.lua",
    "Conditions/Known.lua",
    "ActionBindings.lua",
    "Issues.lua",
    "MacroText.lua",
    "ActionCatalog.lua",
    "BindingContexts.lua",
    "Debind.lua",
    "ActionDisplay.lua",
    "LayerDisplay.lua",
    "ActionTooltip.lua",
    "Selection.lua",
    "Menus/MenuKit.lua",
    "Menus/ActionMenuModel.lua",
    "Menus/ActionMenuNodes.lua",
    "Menus/ActionMenuItems.lua",
    "Menus/DropDownMenus.lua",
    "KeyCapture.lua",
    "Flyout.lua",
    "Profile.lua",
    "Sanitize.lua",
    "Migration.lua",
    "Legacy.lua",
    "SecureBindings.lua",
    "Events.lua",
    "UnitWatch.lua",
    "FrameRegistry.lua",
    "ClickCastTable.lua",
    "Judgment.lua",
    "StateDriverPeriod.lua",
    "Rebuild/Rebuild.lua",
    "Rebuild/ButtonAttributes.lua",
    "Rebuild/ConditionText.lua",
    "Rebuild/KeyRecords.lua",
    "Rebuild/CastChords.lua",
    "Rebuild/JudgeLoop.lua",
    "UpdateBindings.lua",
    "Switches.lua",
    "Help/HelpText.lua",
};

--- **The list above is held against what the game loads, because nothing else would notice it
--- drift.** A file added to `Debind.xml` and not here, or moved into a folder, leaves every spec
--- running without it and still green. Three things are asked:
---
---   every file `Debind.xml` loads is on the list
---   every file on the list is one the game loads, by the path the game loads it from
---   files that come from the same XML keep that XML's order
---
--- The last one is all the order there is to hold. The files from `DebindUI.xml` and friends sit
--- earlier here than in the game on purpose (the block above says why), so the order across XMLs
--- is this list's own.
local function CheckLoadList(list)
    local origin = {};
    local function walkXml(rel)
        local dir = rel:match("^(.*)/[^/]*$");
        local xml = assert(readFile(repoRoot .. "/Debind/" .. rel), rel):gsub("<!%-%-.-%-%->", "");
        local position = 0;
        for tag, file in xml:gmatch("<(%a+)%s+file%s*=%s*\"([^\"]+)\"") do
            file = file:gsub("\\", "/");
            file = dir and (dir .. "/" .. file) or file;
            if (tag == "Include") then
                walkXml(file);
            elseif (tag == "Script") then
                position = position + 1;
                origin[file] = { xml = rel, position = position };
            end
        end
    end
    local toc = assert(readFile(repoRoot .. "/Debind/Debind.toc"));
    local tocPosition = 0;
    for line in toc:gmatch("[^\r\n]+") do
        -- A game type condition after the path is the client's to read, not part of the path.
        line = line:gsub("\\", "/"):gsub("%s*%[[%a]+LoadGameType[^%]]*%]", ""):match("^%s*(.-)%s*$");
        if (line ~= "" and not line:match("^#")) then
            if (line:match("%.xml$")) then
                walkXml(line);
            else
                tocPosition = tocPosition + 1;
                origin[line] = { xml = "Debind.toc", position = tocPosition };
            end
        end
    end

    local problems = {};
    local listed, lastInXml = {}, {};
    for _, file in ipairs(list) do
        listed[file] = true;
        local from = origin[file];
        if (not from) then
            problems[#problems + 1] = file .. " is not loaded by the game under that path";
        elseif ((lastInXml[from.xml] or 0) > from.position) then
            problems[#problems + 1] = file .. " comes earlier in " .. from.xml .. " than the file above it here";
        else
            lastInXml[from.xml] = from.position;
        end
    end
    for file, from in pairs(origin) do
        if (from.xml == "Debind.xml" and not listed[file]) then
            problems[#problems + 1] = file .. " is in Debind.xml and not on the list";
        end
    end
    if (#problems > 0) then
        table.sort(problems);
        error("tests/run.lua's file list has drifted from the game's:\n  "
            .. table.concat(problems, "\n  "), 0);
    end
end
CheckLoadList(DEBIND_FILES);

--- **The files the game loads for one game type only**, every `Debind.toc` line with a condition
--- after its path, in the TOC's order. A spec loads the ones the world it runs in would
--- (`gametype.lua`), so a conditional line added to the TOC reaches the specs with no list here.
---
--- **`Locales/` is left out**: no locale loads headless, `locales.xml` included, so the one locale
--- file the TOC loads on its own condition stays out with the rest. **So is a `#@debug@` block under
--- `--shipped`**, which the packager deletes from the TOC.
local GAME_TYPE_LINES = {};
do
    local inDebug = false;
    for line in assert(readFile(repoRoot .. "/Debind/Debind.toc")):gmatch("[^\r\n]+") do
        if (line:match("^%s*#@debug@")) then
            inDebug = true;
        elseif (line:match("^%s*#@end%-debug@")) then
            inDebug = false;
        end
        local path, conditions = gameType.Split(line);
        if (path and conditions:match("%S") and not path:match("^Locales/") and not (shipped and inDebug)) then
            if (not path:match("%.lua$")) then
                -- Loaded as Lua it would die somewhere unrelated; the game reads it as what it is.
                error("tests/run.lua: Debind.toc loads " .. path .. " on a condition, and only a .lua file can be", 0);
            end
            GAME_TYPE_LINES[#GAME_TYPE_LINES + 1] = { path = path, conditions = conditions };
        end
    end
end

--- One addon, loaded fresh. **Every spec gets its own**, which is what keeps module level
--- state from crossing between them: `BindingAttrsCache`, `KeyMap`, the switch table and the
--- counter the button names come off all start where the game starts them
--- (`going-headless-outside-the-ui.md` section 10-1). A load is 9ms, so the whole list costs
--- a fraction of one spec.
local function loadAddons(withCliqueFake)
    local files = {};
    for _, line in ipairs(GAME_TYPE_LINES) do
        if (gameType.Loads(line.conditions, shim.world.client, "Debind.toc")) then
            files[#files + 1] = line.path;
        end
    end
    for _, file in ipairs(DEBIND_FILES) do
        files[#files + 1] = file;
    end
    local DebindPrivate = shim.loadAddon(repoRoot .. "/Debind", files, nil, loadOpts);

    --- `DebindStorage` is a separate addon (LoadOnDemand; see its TOC). The game gives it its own addon
    --- table and Debind hands its private table across for the length of `LoadAddOn`, so the spec
    --- stands that same shape up here rather than loading its files into Debind's table.
    local DebindStorage = shim.loadAddon(repoRoot .. "/DebindStorage", {
    "Export.lua",
    "Import.lua",
    "Clique.lua",
    }, { DebindPrivate = DebindPrivate }, loadOpts);

    --- What `DebindStorage.lua` does the instant the game loads that addon. It is not in the list
    --- above, because the shim has no `LoadAddOn` for it to run inside, so the half that points
    --- Debind back at the store is done here.
    DebindPrivate.Store = DebindStorage;

    --- `Public.lua` and `DebindCliqueFake`, for the one spec that measures the door between them.
    ---
    --- **Asked for rather than always loaded.** `Public.lua` is in the TOC after `DebindUI.xml`
    --- and nothing in the pipeline calls it; the fake is a separate LoadOnDemand addon Debind
    --- opens only when Clique is absent. Loading both for every spec would put a `hooksecurefunc`
    --- on `SecureHandlerWrapScript` in front of specs that have no reason to carry one.
    ---
    --- **The private table is parked on `_G` for the length of the load**, which is what
    --- `Public.lua` itself does around its `LoadAddOn` call: the fake reads the global at its top.
    if (withCliqueFake) then
        shim.loadAddon(repoRoot .. "/Debind", { "Public.lua" }, DebindPrivate, loadOpts);
        local previous = _G.DebindPrivate;
        _G.DebindPrivate = DebindPrivate;
        shim.loadAddon(repoRoot .. "/DebindCliqueFake", { "DebindCliqueFake.lua" }, {}, loadOpts);
        _G.DebindPrivate = previous;
    end

    return DebindPrivate, DebindStorage;
end

if (bench) then
    assert(loadfile(root .. "/bench.lua"))()((loadAddons()));
    return;
end

if (benchBeat) then
    assert(loadfile(root .. "/beatbench.lua"))()((loadAddons()));
    return;
end

--- **The order here does not matter.** Every spec is handed an addon loaded a moment earlier and a
--- client reset to empty, so nothing one leaves behind reaches the next: not
--- `BindingAttrsCache`, not the counter the button names come off, not a `_G` stub a spec put up
--- for itself. Reversing this list is a run that has to pass, and it is how the last of that was
--- found -- `emit_fixture` had never installed a macro store and was passing on one another spec
--- had left in `_G` (`going-headless-outside-the-ui.md` section 10-1).
---
--- The order is still worth keeping readable: cheapest first, and the ones that run a whole
--- rebuild after the ones that measure a single function.
---
--- **`slow` runs only under `--all`.** Each sweeps a cross product, and on 2026-10-10 the two took
--- 7.6 of a run's 10.8 seconds (judgment 6.4, solver 1.2) while a change was being checked against
--- one spec that needed neither. CI passes `--all`.
local specs = {
    -- The shim itself. It stands in for the client, so what it gets wrong every spec below
    -- inherits (`wow_shim.lua`, the `CopyTable` comment).
    { name = "format", path = root .. "/format_spec.lua" },
    { name = "solver", path = root .. "/solver_spec.lua", slow = true },
    { name = "ordering", path = root .. "/ordering_spec.lua" },
    { name = "helptext", path = root .. "/helptext_spec.lua" },
    { name = "macrotext", path = root .. "/macrotext_spec.lua" },
    { name = "catalog", path = root .. "/catalog_spec.lua" },
    { name = "migration", path = root .. "/migration_spec.lua" },
    { name = "orderupgrade", path = root .. "/orderupgrade_spec.lua" },
    { name = "changelog", path = root .. "/changelog_spec.lua" },
    { name = "issue", path = root .. "/issue_spec.lua" },
    { name = "hovertwin", path = root .. "/hovertwin_spec.lua" },
    { name = "specspells", path = root .. "/specspells_spec.lua" },
    { name = "resurrect", path = root .. "/resurrect_spec.lua" },
    { name = "knownspells", path = root .. "/knownspells_spec.lua" },
    { name = "talents", path = root .. "/talents_spec.lua" },
    { name = "issuemark", path = root .. "/issuemark_spec.lua" },
    { name = "overview", path = root .. "/overview_spec.lua" },
    { name = "normalize", path = root .. "/normalize_spec.lua" },
    { name = "sanitize", path = root .. "/sanitize_spec.lua" },
    { name = "canonical", path = root .. "/canonical_spec.lua" },
    { name = "clickcast", path = root .. "/clickcast_spec.lua" },
    { name = "loopoff", path = root .. "/loopoff_spec.lua" },
    { name = "actionbutton", path = root .. "/actionbutton_spec.lua" },
    { name = "identity", path = root .. "/identity_spec.lua" },
    { name = "export", path = root .. "/export_spec.lua" },
    { name = "entry", path = root .. "/entry_spec.lua" },
    { name = "import", path = root .. "/import_spec.lua" },
    { name = "liveview", path = root .. "/liveview_spec.lua" },
    { name = "pending", path = root .. "/pending_spec.lua" },
    { name = "switchimport", path = root .. "/switchimport_spec.lua" },
    { name = "keygroup", path = root .. "/keygroup_spec.lua" },
    { name = "replace", path = root .. "/replace_spec.lua" },
    { name = "renumber", path = root .. "/renumber_spec.lua" },
    { name = "switch", path = root .. "/switch_spec.lua" },
    { name = "clickswitch", path = root .. "/clickswitch_spec.lua" },
    { name = "bake", path = root .. "/bake_spec.lua" },
    { name = "emit", path = root .. "/emit_spec.lua" },
    { name = "plan", path = root .. "/plan_spec.lua" },
    { name = "period", path = root .. "/period_spec.lua" },
    { name = "benchbridge", path = root .. "/benchbridge_spec.lua" },
    { name = "benchrebuild", path = root .. "/benchrebuild_spec.lua" },
    { name = "benchjobs", path = root .. "/benchjobs_spec.lua" },
    { name = "benchwindow", path = root .. "/benchwindow_spec.lua" },
    { name = "benchperiod", path = root .. "/benchperiod_spec.lua" },
    { name = "rebuildqueue", path = root .. "/rebuildqueue_spec.lua" },
    { name = "benchsaved", path = root .. "/benchsaved_spec.lua" },
    { name = "benchsaved/camelot", path = root .. "/benchsaved_spec.lua", client = "camelot" },
    { name = "describe", path = root .. "/describe_spec.lua" },
    { name = "castname", path = root .. "/castname_spec.lua" },
    { name = "spellname", path = root .. "/spellname_spec.lua" },
    { name = "itemname", path = root .. "/itemname_spec.lua" },
    { name = "clique", path = root .. "/clique_spec.lua" },
    { name = "convert", path = root .. "/convert_spec.lua" },
    { name = "record", path = root .. "/record_spec.lua" },
    { name = "context", path = root .. "/context_spec.lua" },
    { name = "frames", path = root .. "/frames_spec.lua" },
    { name = "macroparse", path = root .. "/macroparse_spec.lua" },
    { name = "eval", path = root .. "/eval_spec.lua" },
    { name = "castchord", path = root .. "/castchord_spec.lua" },
    { name = "kitkeys", path = root .. "/kitkeys_spec.lua" },
    { name = "judgment", path = root .. "/judgment_spec.lua", slow = true },
    { name = "judgmentloop", path = root .. "/judgmentloop_spec.lua" },
    { name = "keymap", path = root .. "/keymap_spec.lua" },
    { name = "specid", path = root .. "/specid_spec.lua" },
    { name = "boundkey", path = root .. "/boundkey_spec.lua" },
    { name = "giveback", path = root .. "/giveback_spec.lua" },
    { name = "display", path = root .. "/display_spec.lua" },
    { name = "selection", path = root .. "/selection_spec.lua" },
    { name = "hover", path = root .. "/hover_spec.lua" },
    { name = "reassemble", path = root .. "/reassemble_spec.lua" },
    { name = "unitwatch", path = root .. "/unitwatch_spec.lua" },
    { name = "role", path = root .. "/role_spec.lua" },
    { name = "options", path = root .. "/options_spec.lua" },
    { name = "menukit", path = root .. "/menukit_spec.lua" },
    { name = "actionmenu", path = root .. "/actionmenu_spec.lua" },
    { name = "actionmenutree", path = root .. "/actionmenutree_spec.lua" },
    { name = "pet", path = root .. "/pet_spec.lua" },
    { name = "automatics", path = root .. "/automatics_spec.lua" },
    { name = "holder", path = root .. "/holder_spec.lua", cliqueFake = true },
    -- The client layer, once per client (`wow_shim.lua`'s `resetWorld`).
    { name = "client", path = root .. "/client_spec.lua" },
    { name = "client/camelot", path = root .. "/client_spec.lua", client = "camelot" },
    { name = "camelotdispel", path = root .. "/camelotdispel_spec.lua", client = "camelot" },
    { name = "unlearned", path = root .. "/unlearned_spec.lua", client = "camelot" },
    { name = "actionmenutree/camelot", path = root .. "/actionmenutree_spec.lua", client = "camelot" },
    { name = "customtarget", path = root .. "/customtarget_spec.lua" },
    { name = "customtarget/camelot", path = root .. "/customtarget_spec.lua", client = "camelot" },
};

--- What a spec is handed besides the addon. Only the golden reads it so far, and what it needs is
--- the repository root -- a spec is loaded with `loadfile` and has no idea where it lives.
local ctx = {
    repoRoot = repoRoot,
    root = root,
    updateGolden = updateGolden,
    shipped = shipped,
    readFile = readFile,
    writeFile = writeFile,
};

local canonical = dofile(root .. "/canonical.lua");
ctx.HandMade = canonical.HandMade;
ctx.Numbered = canonical.Numbered;
ctx.CanonicalFindings = canonical.Findings;
ctx.CanonicalInstall = canonical.Install;

local totalPassed, totalFailures = 0, {};

local function RunSpec(spec)
    local chunk = assert(loadfile(spec.path));
    shim.resetWorld(spec.client);
    require("wow_frames").reset();
    local DebindPrivate, DebindStorage = loadAddons(spec.cliqueFake);
    canonical.Install(DebindPrivate, DebindStorage, function(message)
        totalFailures[#totalFailures + 1] = spec.name .. " / canonical: " .. message;
    end);
    local result = chunk()(DebindPrivate, DebindStorage, ctx);
    totalPassed = totalPassed + result.passed;
    for _, f in ipairs(result.failures) do
        totalFailures[#totalFailures + 1] = spec.name .. " / " .. f;
    end
    -- **An error the addon caught is still an error.** What it catches it hands on rather than
    -- raising (`TryMigrateDB`), so without this a ladder that broke under some other spec's profile
    -- would stand that spec down and fail it somewhere far from the cause, or not at all.
    for _, err in ipairs(shim.world.reportedErrors) do
        totalFailures[#totalFailures + 1] = spec.name .. " / handed to the error handler: " .. err;
    end
end

if (only) then
    local known = {};
    for _, spec in ipairs(specs) do
        known[spec.name] = true;
    end
    local unknown = {};
    for name in pairs(only) do
        if (not known[name]) then
            unknown[#unknown + 1] = name;
        end
    end
    if (next(only) == nil) then
        unknown[1] = "(none given)";
    end
    if (#unknown > 0) then
        table.sort(unknown);
        io.write(("error: no spec named %s, nothing was run\n"):format(table.concat(unknown, ", ")));
        os.exit(2);
    end
end

local skipped = {};
for _, spec in ipairs(specs) do
    if (only) then
        if (only[spec.name]) then
            RunSpec(spec);
        end
    elseif (spec.slow and not all) then
        skipped[#skipped + 1] = spec.name;
    else
        RunSpec(spec);
    end
end

-- **A global nothing answered is a failure of the run, not of one spec.** Which spec touched it is
-- not the useful question -- the value was nil for every one of them, and what each of those then
-- certified was the addon running against a client that does not exist. `SLASH_CAST1` is the case
-- this came from: the macro body read `nil /cast`-less and a spec passed it.
local absent = shim.absentGlobals();
for i = 1, #absent do
    totalFailures[#totalFailures + 1] =
        "shim / nothing defined `" .. absent[i] .. "`, so every spec read it as nil"
        .. " (define it in `wow_shim.lua`, or say why it may be absent in `ALLOWED_ABSENT`)";
end

for _, f in ipairs(totalFailures) do
    io.write("FAIL  ", f, "\n");
end

io.write(("\n%d passed, %d failed\n"):format(totalPassed, #totalFailures));
if (#skipped > 0) then
    io.write(("not run (slow, --all runs them): %s\n"):format(table.concat(skipped, ", ")));
end

if (#totalFailures > 0) then
    os.exit(1);
end
