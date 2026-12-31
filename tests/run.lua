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
local toc = require("toc");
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

--- **Every addon comes in by its TOC, in the order the client reads it** (`toc.lua`), so a file added
--- there, moved, or put behind a game type condition reaches the specs with nothing to update here.
--- The order is what matters most: every file takes upvalues off `DebindPrivate` when it is read --
--- `SecureBindings.lua` opens with `local BindingDriver = DebindPrivate.BindingDriver` -- so a file
--- read before the one that puts the value there binds nil and fails much later, somewhere else.
---
--- **What a spec loads is everything the TOC does, not "everything but the UI".** Section 11 of
--- `going-headless-outside-the-ui.md` says the rule is whether the function needs a frame:
--- `Flyout.lua` is UI and is in, because the pipeline asks it for a flyout opener. What stays out is
--- each line below, for the reason beside it. The locales load as they do in an enUS client.
local DEBIND_TOC = toc.Read(readFile, repoRoot .. "/Debind", "Debind.toc");
local DEBIND_FILES = toc.Without(DEBIND_TOC, {
    -- Plain Lua with no addon arguments, read once below rather than into every addon instance.
    ["libs.xml"] = true,
    -- Written per checkout by a hook and gitignored, so CI has none: loaded, the version label would
    -- read the checkout's name here and "dev" there.
    ["DevStamp.lua"] = true,
    -- What other addons call, and nothing in the pipeline does. Loaded after the addon for the specs
    -- that ask for it (`loadAddons`).
    ["Public.lua"] = true,
}, "Debind.toc");

local STORAGE_FILES = toc.Without(toc.Read(readFile, repoRoot .. "/DebindStorage", "DebindStorage.toc"), {
    -- LibSerialize and LibDeflate, which are asked for at call time: the specs test the payload
    -- without them (`GetLibs` in `Export.lua`).
    ["libs.xml"] = true,
    -- What the game runs as it loads the addon, inside a `LoadAddOn` the shim does not have.
    -- `loadAddons` does its half by hand.
    ["DebindStorage.lua"] = true,
}, "DebindStorage.toc");

-- The bundled libraries are plain Lua and the harness reads them rather than standing in for what
-- they do. `CallbackHandler-1.0` is the one that matters: `DebindPrivate.callbacks` is built out of it
-- in `Debind.lua`, and several specs used to hand-build a stub for that.
do
    local libs = {};
    for _, entry in ipairs((toc.Loads(DEBIND_TOC, nil, "Debind.toc", shipped))) do
        if (entry.line == "libs.xml") then
            libs[#libs + 1] = entry.path;
        end
    end
    shim.loadLibs(repoRoot .. "/Debind", libs);
end

--- One addon, loaded fresh. **Every spec gets its own**, which is what keeps module level
--- state from crossing between them: `BindingAttrsCache`, `KeyMap`, the switch table and the
--- counter the button names come off all start where the game starts them
--- (`going-headless-outside-the-ui.md` section 10-1). A load is 9ms, so the whole list costs
--- a fraction of one spec.
local function loadAddons(withCliqueFake)
    local client = shim.world.client;
    local DebindPrivate = shim.loadAddon(repoRoot .. "/Debind",
        toc.Paths((toc.Loads(DEBIND_FILES, client, "Debind.toc", shipped))), {}, loadOpts);

    --- `DebindStorage` is a separate addon (LoadOnDemand; see its TOC). The game gives it its own addon
    --- table and Debind hands its private table across for the length of `LoadAddOn`, so the spec
    --- stands that same shape up here rather than loading its files into Debind's table.
    local DebindStorage = shim.loadAddon(repoRoot .. "/DebindStorage",
        toc.Paths((toc.Loads(STORAGE_FILES, client, "DebindStorage.toc", shipped))),
        { DebindPrivate = DebindPrivate }, loadOpts);

    --- What `DebindStorage.lua` does the instant the game loads that addon, which `STORAGE_FILES`
    --- leaves out: the half that points Debind back at the store.
    DebindPrivate.Store = DebindStorage;

    --- `Public.lua` and `DebindCliqueFake`, for the specs that measure the doors in them.
    ---
    --- **Asked for rather than always loaded.** `Public.lua` is in the TOC after `Debind.xml`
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
    { name = "toc", path = root .. "/toc_spec.lua" },
    { name = "shell", path = root .. "/shell_spec.lua" },
    { name = "solver", path = root .. "/solver_spec.lua", slow = true },
    { name = "ordering", path = root .. "/ordering_spec.lua" },
    { name = "macrotext", path = root .. "/macrotext_spec.lua" },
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
    { name = "takesunit", path = root .. "/takesunit_spec.lua" },
    { name = "canonical", path = root .. "/canonical_spec.lua" },
    { name = "clickcast", path = root .. "/clickcast_spec.lua" },
    { name = "loopoff", path = root .. "/loopoff_spec.lua" },
    { name = "actionbutton", path = root .. "/actionbutton_spec.lua" },
    { name = "identity", path = root .. "/identity_spec.lua" },
    { name = "export", path = root .. "/export_spec.lua" },
    { name = "entry", path = root .. "/entry_spec.lua" },
    { name = "import", path = root .. "/import_spec.lua" },
    { name = "liveview", path = root .. "/liveview_spec.lua" },
    { name = "storagepreview", path = root .. "/storagepreview_spec.lua" },
    { name = "storagepreview/camelot", path = root .. "/storagepreview_spec.lua", client = "camelot" },
    { name = "pending", path = root .. "/pending_spec.lua" },
    { name = "switchimport", path = root .. "/switchimport_spec.lua" },
    { name = "keygroup", path = root .. "/keygroup_spec.lua" },
    { name = "replace", path = root .. "/replace_spec.lua" },
    { name = "renumber", path = root .. "/renumber_spec.lua" },
    { name = "switch", path = root .. "/switch_spec.lua" },
    { name = "clickswitch", path = root .. "/clickswitch_spec.lua" },
    { name = "bake", path = root .. "/bake_spec.lua" },
    { name = "emit", path = root .. "/emit_spec.lua", giveBack = true },
    { name = "emit/off", path = root .. "/emit_spec.lua", giveBack = false },
    { name = "plan", path = root .. "/plan_spec.lua" },
    { name = "benchbridge", path = root .. "/benchbridge_spec.lua" },
    { name = "benchrebuild", path = root .. "/benchrebuild_spec.lua" },
    { name = "benchjobs", path = root .. "/benchjobs_spec.lua" },
    { name = "benchwindow", path = root .. "/benchwindow_spec.lua" },
    { name = "benchpull", path = root .. "/benchpull_spec.lua" },
    { name = "rebuildqueue", path = root .. "/rebuildqueue_spec.lua" },
    { name = "profilewritten", path = root .. "/profilewritten_spec.lua" },
    { name = "actionwrites", path = root .. "/actionwrites_spec.lua" },
    { name = "updateactions", path = root .. "/updateactions_spec.lua" },
    { name = "signals", path = root .. "/signals_spec.lua" },
    { name = "benchsaved", path = root .. "/benchsaved_spec.lua" },
    { name = "benchsaved/camelot", path = root .. "/benchsaved_spec.lua", client = "camelot" },
    { name = "describe", path = root .. "/describe_spec.lua" },
    { name = "castname", path = root .. "/castname_spec.lua" },
    { name = "spellname", path = root .. "/spellname_spec.lua" },
    { name = "itemname", path = root .. "/itemname_spec.lua" },
    { name = "names", path = root .. "/names_spec.lua" },
    { name = "clique", path = root .. "/clique_spec.lua" },
    { name = "convert", path = root .. "/convert_spec.lua" },
    { name = "record", path = root .. "/record_spec.lua" },
    { name = "context", path = root .. "/context_spec.lua" },
    { name = "frames", path = root .. "/frames_spec.lua" },
    { name = "bosscovers", path = root .. "/bosscovers_spec.lua" },
    { name = "macroparse", path = root .. "/macroparse_spec.lua" },
    { name = "eval", path = root .. "/eval_spec.lua" },
    { name = "castchord", path = root .. "/castchord_spec.lua" },
    { name = "kitkeys", path = root .. "/kitkeys_spec.lua" },
    { name = "kitisolation", path = root .. "/kitisolation_spec.lua" },
    { name = "kitonce", path = root .. "/kitonce_spec.lua" },
    { name = "judgment", path = root .. "/judgment_spec.lua", slow = true },
    { name = "judgmentloop", path = root .. "/judgmentloop_spec.lua" },
    { name = "beatpull", path = root .. "/beatpull_spec.lua" },
    { name = "keymap", path = root .. "/keymap_spec.lua" },
    { name = "specid", path = root .. "/specid_spec.lua" },
    { name = "boundkey", path = root .. "/boundkey_spec.lua" },
    { name = "giveback", path = root .. "/giveback_spec.lua" },
    { name = "hover", path = root .. "/hover_spec.lua" },
    { name = "reassemble", path = root .. "/reassemble_spec.lua" },
    { name = "unitwatch", path = root .. "/unitwatch_spec.lua" },
    { name = "role", path = root .. "/role_spec.lua" },
    { name = "options", path = root .. "/options_spec.lua" },
    { name = "pet", path = root .. "/pet_spec.lua" },
    { name = "automatics", path = root .. "/automatics_spec.lua" },
    { name = "holder", path = root .. "/holder_spec.lua", cliqueFake = true },
    { name = "public", path = root .. "/public_spec.lua", cliqueFake = true },
    { name = "uidoor", path = root .. "/uidoor_spec.lua" },
    { name = "uivars", path = root .. "/uivars_spec.lua" },
    { name = "actiontext", path = root .. "/actiontext_spec.lua" },
    { name = "actiontext/camelot", path = root .. "/actiontext_spec.lua", client = "camelot" },
    { name = "actiontooltip", path = root .. "/actiontooltip_spec.lua" },
    { name = "layernames", path = root .. "/layernames_spec.lua" },
    { name = "tristate", path = root .. "/tristate_spec.lua" },
    { name = "tristate/camelot", path = root .. "/tristate_spec.lua", client = "camelot" },
    { name = "actionmenutree", path = root .. "/actionmenutree_spec.lua" },
    { name = "actionmenu", path = root .. "/actionmenu_spec.lua" },
    -- New Switch asks whether a snapshot holds the name, which loads the store (`Public.lua`).
    { name = "staticpopups", path = root .. "/staticpopups_spec.lua", cliqueFake = true },
    { name = "keyassign", path = root .. "/keyassign_spec.lua" },
    { name = "macroicons", path = root .. "/macroicons_spec.lua" },
    { name = "bindmode", path = root .. "/bindmode_spec.lua" },
    { name = "cleanup", path = root .. "/cleanup_spec.lua" },
    { name = "editmacro", path = root .. "/editmacro_spec.lua" },
    { name = "balloon", path = root .. "/balloon_spec.lua" },
    { name = "help", path = root .. "/help_spec.lua" },
    { name = "helpframe", path = root .. "/helpframe_spec.lua" },
    { name = "settings", path = root .. "/settings_spec.lua" },
    { name = "catalog", path = root .. "/catalog_spec.lua" },
    { name = "catalogsources", path = root .. "/catalogsources_spec.lua" },
    { name = "catalogframe", path = root .. "/catalogframe_spec.lua" },
    { name = "catalogunlearned", path = root .. "/catalogunlearned_spec.lua", client = "camelot" },
    { name = "debindui", path = root .. "/debindui_spec.lua" },
    -- Finding a switch in Storage asks the core to load the store (`Public.lua`).
    { name = "switchestab", path = root .. "/switchestab_spec.lua", cliqueFake = true },
    -- Storage is a panel the plate is carried across, which asks the core to load the store (`Public.lua`).
    { name = "helpplate", path = root .. "/helpplate_spec.lua", cliqueFake = true },
    { name = "dropaction", path = root .. "/dropaction_spec.lua" },
    { name = "cursor", path = root .. "/cursor_spec.lua" },
    -- The tab asks the core to load the store, which `Public.lua` answers.
    { name = "storagetab", path = root .. "/storagetab_spec.lua", cliqueFake = true },
    { name = "switchsettings", path = root .. "/switchsettings_spec.lua" },
    { name = "switchusage", path = root .. "/switchusage_spec.lua" },
    { name = "overviewnarrowing", path = root .. "/overviewnarrowing_spec.lua" },
    { name = "narrowingcontrols", path = root .. "/narrowingcontrols_spec.lua" },
    { name = "listbinder", path = root .. "/listbinder_spec.lua" },
    { name = "itemlist", path = root .. "/itemlist_spec.lua" },
    { name = "helpers", path = root .. "/helpers_spec.lua" },
    { name = "state", path = root .. "/state_spec.lua" },
    -- The client layer, once per client (`wow_shim.lua`'s `resetWorld`).
    { name = "client", path = root .. "/client_spec.lua" },
    { name = "client/camelot", path = root .. "/client_spec.lua", client = "camelot" },
    { name = "camelotdispel", path = root .. "/camelotdispel_spec.lua", client = "camelot" },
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

--- `DebindUI`, in the order its TOC loads it (`toc.lua`). **Its XML declares the window's frames and
--- templates, which the specs build themselves** (`listbinder_spec`'s `WindowShape`, its `TabButton`,
--- `world.templates`): a `Frames/` file only defines what those frames use, so it runs headless.
local UI_TOC = toc.Read(readFile, repoRoot .. "/DebindUI", "DebindUI.toc", { framesBuilt = true });
local UI_FILES = toc.Without(UI_TOC, {
    -- Binds the store to the XML's frames, which are not built here, and starts the tick and the inputs; a
    -- spec stands each of those up itself, or runs the file over stand-ins (`RunDebindUIMain`).
    ["Main.lua"] = true,
}, "DebindUI.toc");

--- Every Lua file DebindUI loads, relative to its folder: the files `uidoor_spec` reads for a way past
--- the door.
ctx.DebindUIFiles = {};
for _, entry in ipairs(UI_TOC) do
    ctx.DebindUIFiles[#ctx.DebindUIFiles + 1] = entry.path;
end

--- Runs DebindUI's files but `Main.lua` and nothing around them: the door has to be on `_G` already, and
--- no `ADDON_LOADED` follows. For a spec that has `Public.lua` load DebindUI, as the game does. `raised`
--- names a file left out, which is what one that raised on its first line leaves behind.
function ctx.RunDebindUIFiles(raised)
    local paths, found = {}, raised == nil;
    for _, path in ipairs(toc.Paths((toc.Loads(UI_FILES, shim.world.client, "DebindUI.toc", shipped)))) do
        if (path == raised) then
            found = true;
        else
            paths[#paths + 1] = path;
        end
    end
    assert(found, "DebindUI loads no " .. tostring(raised));
    return shim.loadAddon(repoRoot .. "/DebindUI", paths, {}, loadOpts);
end

--- Runs `Main.lua` over the files `RunDebindUIFiles` ran. The frames it names have to be on `_G`.
function ctx.RunDebindUIMain(ui)
    shim.loadAddon(repoRoot .. "/DebindUI", { "Main.lua" }, ui, loadOpts);
end

function ctx.LoadDebindUI(DebindPrivate)
    local previous = _G.DebindUIDoor;
    _G.DebindUIDoor = DebindPrivate.UIDoor;
    local ui = ctx.RunDebindUIFiles();
    _G.DebindUIDoor = previous;
    -- What the game fires once DebindUI's saved variables are in, after its files have run (`DebindUI/UIVars.lua`).
    ui.OnAddonLoaded("DebindUI");
    return ui;
end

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
    local result = chunk()(DebindPrivate, DebindStorage, ctx, spec);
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
