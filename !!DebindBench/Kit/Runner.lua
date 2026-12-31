local _, Bench = ...;
local Kit = Bench.Kit;

--- **Records hold what a run reported, settings what the next session reads.** `last` and
--- `lastFailures` are the report, `client` what the client answered on this build (`ClientAnswers`).
--- `pending` (the run in flight) and `autorun` (a run asked to start after [Reload, then run]) are
--- neither a choice nor an observation; they sit under settings because they have to survive the session
--- and must not be handed out by the copy button with the report.
Bench.Saves("testRun");

local DebindPrivate;
--- Why the kit is not running, or nil once it is. Set at `PLAYER_LOGIN`.
local inert = "the kit starts at login";

local tests, testOrder = Kit.tests, Kit.testOrder;

--- Verdicts by case name: `{ status = "pass"|"fail"|"error"|"skip"|"kept", detail =, ms = }`. The window,
--- the tally and the report are all made from this, so they agree before, during and after a run.
--- `kept` is a pass of an earlier run, which this one did not ask for again (`KeptAnswer`).
local results = {};
local run;

local Window = {};

local function Report()
    return Bench.Records("testRun");
end

local function Carried()
    return Bench.Settings("testRun");
end

--- **Written after every case, not at the end**, so a session that dies during a run leaves a record
--- of how far it got, the one outcome that otherwise reports nothing.
local function Persist()
    if (not run) then
        Carried().pending = nil;
        return;
    end
    Carried().pending = {
        index = run.index,
        began = run.began,
        results = results,
    };
end

--- Escape codes out, so the copy box and the window show plain text. **Every kind, not only
--- `|cAARRGGBB`**: an item name comes as a link coloured `|cnIQ1:`, and a colour left open in the box
--- runs over every line after it. **A written-out pipe (`||`) stays written out**: a case escapes
--- one on purpose to show a code as text, and turned back into `|` it would be a live code again.
local function Plain(text)
    text = tostring(text):gsub("||", "\001");
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
        :gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", "\n");
    return (text:gsub("\001", "||"));
end

local function Duration(ms)
    if (ms < 1000) then
        return format("%d ms", ms);
    end
    return format("%.1f s", ms / 1000);
end

--- What the client answered on the build it is now, by case name: `{ said =, at =, stamp = }`. **Another
--- build empties it**, so a case never reads as answered by a client that is gone. `/debbench forget
--- testRun` is how to ask everything again by hand, after changing a case's body for one.
local function ClientAnswers()
    local build = select(2, GetBuildInfo());
    local client = Report().client;
    if (not client or client.build ~= build) then
        client = { build = build, answers = {} };
        Report().client = client;
    end
    return client.answers;
end

--- The pass kept for a case marked `oncePerBuild`, or nil where it has to be asked: no pass on this build,
--- or one given to other ids than its table holds now.
local function KeptAnswer(name, test)
    local answer = test.oncePerBuild and ClientAnswers()[name];
    if (answer and answer.stamp == (test.dataStamp and test.dataStamp())) then
        return answer;
    end
    return nil;
end

--- **Passes alone are kept**: a failure is asked again on every run until it is put right.
local function KeepAnswer(name, test, said)
    ClientAnswers()[name] = {
        said = said ~= nil and Plain(said) or nil,
        at = run.began,
        stamp = test.dataStamp and test.dataStamp(),
    };
end

local STATUS_WORD = { pass = "PASS", fail = "FAIL", error = "ERROR", skip = "SKIP", kept = "KEPT" };

local function Counts(source)
    local counts = { pass = 0, fail = 0, error = 0, skip = 0, kept = 0, ms = 0 };
    for _, name in ipairs(testOrder) do
        local result = source[name];
        if (result) then
            counts[result.status] = counts[result.status] + 1;
            counts.ms = counts.ms + (result.ms or 0);
        end
    end
    counts.left = #testOrder - counts.pass - counts.fail - counts.error - counts.skip - counts.kept;
    return counts;
end

--- "39 cases: 27 passed, 1 failed, 2 skipped, 9 kept from this build, 41.3 s in the cases". Zero counts
--- are left out: the absence of "failed" is the report.
local function TallyLine(counts)
    local parts = { format("%d passed", counts.pass) };
    local function Add(count, word)
        if (count > 0) then
            parts[#parts + 1] = format("%d %s", count, word);
        end
    end
    Add(counts.fail, "failed");
    Add(counts.error, "errors");
    Add(counts.skip, "skipped");
    Add(counts.kept, "kept from this build");
    Add(counts.left, "not run");
    return format("%d cases: %s, %s in the cases", #testOrder, table.concat(parts, ", "), Duration(counts.ms));
end

--- The report the copy box hands out: when and on which client, the tally, then a case per entry in
--- run order with its verdict, its time and what it said. `onlyFailures` keeps failures and errors
--- alone, for the reader who wants what to fix rather than what the build did.
local function ReportText(source, began, onlyFailures)
    local version, build = GetBuildInfo();
    local lines = {
        format("Debind test kit, run %s on client %s (%s)", began or "?", tostring(version), tostring(build)),
        TallyLine(Counts(source)),
        "",
    };
    local any = false;
    for _, name in ipairs(testOrder) do
        local result = source[name];
        if (result and (not onlyFailures or result.status == "fail" or result.status == "error")) then
            any = true;
            lines[#lines + 1] = format("%-5s %8s  %s", STATUS_WORD[result.status], result.ms and Duration(result.ms) or "", name);
            if (result.detail and result.detail ~= "") then
                lines[#lines + 1] = "                " .. result.detail;
            end
        end
    end
    if (onlyFailures and not any) then
        lines[#lines + 1] = "No failures.";
    end
    return table.concat(lines, "\n");
end

local function StoreReport(source, began)
    Report().last = ReportText(source, began, false);
    Report().lastFailures = ReportText(source, began, true);
end

local function Record(name, status, detail)
    results[name] = {
        status = status,
        detail = detail ~= nil and Plain(detail) or nil,
        ms = run.started and debugprofilestop() - run.started,
    };
    Window.Paint(name);
end

local function FinishRun()
    pcall(Kit.CleanupActions);
    Kit.RunTeardowns();
    Kit.SetIsolated(false);

    Bench.Print(TallyLine(Counts(results)));
    StoreReport(results, run.began);

    run = nil;
    Persist();
    Window.SetRunning(false);
    Window.SetActive(nil);
end

--- A ceiling on a hung coroutine, not on a slow case; a case that sweeps raises its own with
--- `timeout`.
local TEST_TIMEOUT = 30;

local function NextCase()
    Kit.RunTeardowns();
    run.co = nil;
    run.index = run.index + 1;
    Persist();
end

--- On to the next case from one that was not started, so there is nothing to tear down.
local function PassOver(name, status, why)
    Record(name, status, why);
    run.index = run.index + 1;
    Persist();
end

--- One resume of the current case. True when the runner may go on in this frame.
local function Step()
    if (not run.co) then
        if (run.index > #testOrder) then
            FinishRun();
            return false;
        end

        -- **Nothing starts while a rebuild is queued**: it refills `States` on the next frame and
        -- wipes whatever the case stood up. One more frame after the queue empties, since the timer
        -- takes the queued reasons before it builds.
        if (DebindPrivate.IsUpdateBindingsQueued()) then
            run.settle = true;
            return false;
        end
        if (run.settle) then
            run.settle = nil;
            return false;
        end

        local name = testOrder[run.index];
        local test = tests[name];
        run.name = name;
        run.spent = 0;
        run.started = nil;
        Window.SetActive(name);

        -- Ahead of `applies`: what this character cannot be asked, an earlier run may have answered.
        local looked, kept = pcall(KeptAnswer, name, test);
        if (not looked) then
            Record(name, "error", "dataStamp raised: " .. tostring(kept));
            NextCase();
            return true;
        end
        if (kept) then
            PassOver(name, "kept", format("asked %s on build %s: %s", tostring(kept.at),
                tostring((select(2, GetBuildInfo()))), kept.said or "passed"));
            return true;
        end

        -- **Asked now, not at load**: what it depends on can be the character, its book or its settings,
        -- and the kit loads before the login that brings them. A skip and not a pass: the case has
        -- nothing to assert here.
        if (test.applies) then
            -- Raised here, it would leave the runner on this case and raise again every frame.
            local asked, ok, why = pcall(test.applies);
            if (not asked) then
                Record(name, "error", "applies raised: " .. tostring(ok));
                NextCase();
                return true;
            end
            if (not ok) then
                PassOver(name, "skip", why or "does not apply here");
                return true;
            end
        end

        pcall(Kit.CleanupActions);
        -- **After the cleanup**, so whatever answers on a key the case declared is somebody else's,
        -- unless the cleanup's rebuild was refused (in combat) and left the case before's bindings,
        -- which `Kit.KeysFree` names as ours. Raised here, it would raise again every frame.
        local asked, ready, taken = pcall(Kit.StartCase, test);
        if (not asked or not ready) then
            Record(name, asked and "fail" or "error", asked and taken or ("StartCase raised: " .. tostring(ready)));
            NextCase();
            return true;
        end
        -- From here, so the cleanup before it is not the case's.
        run.started = debugprofilestop();
        run.co = coroutine.create(test.run);
        run.timeout = test.timeout or TEST_TIMEOUT;
    end

    local ok, a, b = coroutine.resume(run.co);
    if (not ok) then
        Record(run.name, "error", a);
    elseif (coroutine.status(run.co) == "dead") then
        local status, detail = a and "pass" or "fail", b;
        if (a and tests[run.name].oncePerBuild) then
            -- Raised here, it would leave the runner on this case and raise again every frame.
            local stored, err = pcall(KeepAnswer, run.name, tests[run.name], detail);
            if (not stored) then
                status, detail = "error", "dataStamp raised: " .. tostring(err);
            end
        end
        Record(run.name, status, detail);
    else
        run.wait = tonumber(a) or 0;
        return false;
    end

    NextCase();
    return true;
end

local driver = CreateFrame("Frame");
driver:Hide();
driver:SetScript("OnUpdate", function(self, elapsed)
    if (not run) then
        self:Hide();
        return;
    end

    if (run.co) then
        run.spent = run.spent + elapsed;
        if (run.spent > run.timeout) then
            -- **Dropped, not unwound**: a coroutine cannot be unwound from outside, which is why
            -- cleanup belongs to the runner's teardowns.
            Record(run.name, "error", format("timed out after %ds", run.timeout));
            run.wait = nil;
            NextCase();
        end
    end

    if (run.wait and run.wait > 0) then
        run.wait = run.wait - elapsed;
        if (run.wait > 0) then
            return;
        end
    end
    run.wait = nil;

    while (run and Step()) do
    end
end);

--- **The reader's profile is put aside for the length of a run** (`Kit.SetIsolated`). Undoing that is
--- the runner's, so a case that fails early cannot leave it switched. **Isolated before the run
--- stands**: a swap that raises is given back and reported, rather than leaving a run no driver steps
--- and the reader's profile swapped out.
local function RunAll()
    if (run) then
        Bench.Print("a run is already going.");
        return;
    end
    Kit.StartRunProfile();
    local isolated, err = pcall(Kit.SetIsolated, true);
    if (not isolated) then
        pcall(Kit.SetIsolated, false);
        Bench.Print("putting the profile aside raised, so nothing was run: " .. tostring(err));
        return;
    end
    wipe(results);
    Kit.DropTeardowns();
    run = { index = 1, began = date("%Y-%m-%d %H:%M") };
    Persist();
    Window.PaintAll();
    Window.SetRunning(true);
    driver:Show();
end

--- **A stored run at login means the session ended under it**, and is reported as it stood, the case
--- it was on marked as where it ended. Nothing carries a run across a session.
local function ReportCutOffRun()
    local pending = Carried().pending;
    if (not pending) then
        return;
    end
    Carried().pending = nil;
    local name = testOrder[pending.index];
    Bench.Print(format("the previous run was cut off at %s.", name or "?"));
    local stored = pending.results or {};
    if (name) then
        stored[name] = { status = "error", detail = "the session ended partway through this case" };
    end
    StoreReport(stored, pending.began);
end

--- **A freshly logged-in session is not the one a tester has played in**, and a suite reading
--- restricted state and the game's binding table is where the two part. `ReloadUI` rides the click.
local function RequestFreshRun()
    if (run) then
        Bench.Print("a run is already going.");
        return;
    end
    Carried().autorun = true;
    ReloadUI();
end

--- Cleared before the run starts, so nothing the run does can ask for another login that starts it.
local function StartRequestedRun()
    if (not Carried().autorun) then
        return;
    end
    Carried().autorun = nil;
    Bench.Print("running from the top after the reload.");
    Window.Open();
    RunAll();
end

-----------------------------------------------------------
-- The window
-----------------------------------------------------------

local frame;
local rows = {};
local activeName;

--- A texture asked for an atlas either shows or is visibly wrong. `|T...|t` markup with a path that
--- moved to an atlas draws nothing, silently.
local STATUS_ATLAS = {
    pass = "UI-LFG-ReadyMark",
    fail = "UI-LFG-DeclineMark",
    error = "UI-LFG-PendingMark",
};
local STATUS_DOT = {
    skip = { 0.45, 0.45, 0.45 },
    kept = { 0.35, 0.55, 0.35 },
    pending = { 0.30, 0.30, 0.30 },
    active = { 1.00, 0.82, 0.20 },
};
--- The word after a case's name, and the colour of what the case said after it.
local STATUS_COLOR = { pass = "ff00ff00", fail = "ffff4444", error = "ffff8800", skip = "ff888888", kept = "ff88bb88" };
local DETAIL_COLOR = { pass = "ff888888", fail = "ffff8888", error = "ffff8888", skip = "ff888888", kept = "ff888888" };

local ROW_HEIGHT = 28;
local ROW_WIDTH = 590;

local function SetMark(row, status)
    local atlas = STATUS_ATLAS[status];
    if (atlas) then
        row.icon:SetSize(16, 16);
        row.icon:SetAtlas(atlas);
        return;
    end
    local dot = STATUS_DOT[status] or STATUS_DOT.pending;
    local size = status == "active" and 10 or 7;
    row.icon:SetSize(size, size);
    row.icon:SetColorTexture(dot[1], dot[2], dot[3], 1);
end

local function PaintTally()
    local counts = Counts(results);
    local parts = { format("|cffccccccTotal %d|r", #testOrder), format("|cff00ff00Pass %d|r", counts.pass) };
    if (counts.fail > 0) then
        parts[#parts + 1] = format("|cffff4444Fail %d|r", counts.fail);
    end
    if (counts.error > 0) then
        parts[#parts + 1] = format("|cffff8800Error %d|r", counts.error);
    end
    if (counts.skip > 0) then
        parts[#parts + 1] = format("|cff888888Skip %d|r", counts.skip);
    end
    if (counts.kept > 0) then
        parts[#parts + 1] = format("|cff88bb88Kept %d|r", counts.kept);
    end
    if (counts.left > 0) then
        parts[#parts + 1] = format("|cff666666Left %d|r", counts.left);
    end
    frame.tally:SetText(table.concat(parts, "   "));
end

function Window.Paint(name)
    local row = frame and rows[name];
    if (not row) then
        return;
    end
    local result = results[name];
    SetMark(row, result and result.status or (activeName == name and "active" or "pending"));

    local test = tests[name];
    local text = name;
    if (result) then
        -- **A pass is said by its time**: the mark already says it passed.
        local word = result.status == "pass" and result.ms and Duration(result.ms) or STATUS_WORD[result.status];
        text = text .. format("  |c%s%s|r", STATUS_COLOR[result.status], word);
        if (result.detail) then
            text = text .. format(" |c%s%s|r", DETAIL_COLOR[result.status], result.detail);
        end
    else
        -- Before a case runs its description is shown, so the list reads as a plan first.
        text = text .. "  |cff666666" .. (test.description or "") .. "|r";
    end
    row.text:SetText(text);
    row.highlight:SetShown(activeName == name);
    PaintTally();
end

function Window.PaintAll()
    for _, name in ipairs(testOrder) do
        Window.Paint(name);
    end
end

function Window.SetActive(name)
    local previous = activeName;
    activeName = name;
    if (previous) then
        Window.Paint(previous);
    end
    if (name) then
        Window.Paint(name);
    end
end

--- A second run cannot start while one goes, so the buttons say so.
function Window.SetRunning(running)
    if (not frame) then
        return;
    end
    frame.runButton:SetEnabled(not running);
    frame.runButton:SetText(running and "Running" or "Run");
    frame.freshButton:SetEnabled(not running);
end

local function ShowStored(field, title)
    Bench.ShowCopyBox(title, Report()[field] or "Nothing has been run yet.");
end

local function AddButton(label, width, tooltip, onClick)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate");
    button:SetSize(width, 24);
    button:SetText(label);
    button:SetScript("OnClick", onClick);
    if (tooltip) then
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP");
            GameTooltip:AddLine(label, 1, 1, 1);
            GameTooltip:AddLine(tooltip, nil, nil, nil, true);
            GameTooltip:Show();
        end);
        button:SetScript("OnLeave", GameTooltip_Hide);
    end
    return button;
end

local function BuildRow(content, name, y)
    local row = CreateFrame("Frame", nil, content);
    row:SetSize(ROW_WIDTH, ROW_HEIGHT);
    row:SetPoint("TOPLEFT", 0, -y);

    row.highlight = row:CreateTexture(nil, "BACKGROUND");
    row.highlight:SetAllPoints();
    row.highlight:SetColorTexture(0.2, 0.4, 0.1, 0.6);
    row.highlight:Hide();

    -- A fixed slot, because the mark changes size with the status and the label must not move.
    row.icon = row:CreateTexture(nil, "OVERLAY");
    row.icon:SetPoint("CENTER", row, "LEFT", 13, 0);

    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall");
    row.text:SetPoint("LEFT", 26, 0);
    row.text:SetWidth(ROW_WIDTH - 30);
    row.text:SetJustifyH("LEFT");
    row.text:SetWordWrap(false);

    row:EnableMouse(true);
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
        GameTooltip:AddLine(name, 1, 1, 1);
        GameTooltip:AddLine(tests[name].description, nil, nil, nil, true);
        local result = results[name];
        if (result and result.detail) then
            GameTooltip:AddLine(" ");
            GameTooltip:AddLine(result.detail, nil, nil, nil, true);
        end
        GameTooltip:Show();
    end);
    row:SetScript("OnLeave", GameTooltip_Hide);

    local rule = row:CreateTexture(nil, "BACKGROUND");
    rule:SetColorTexture(0.3, 0.3, 0.3, 0.3);
    rule:SetHeight(1);
    rule:SetPoint("BOTTOMLEFT");
    rule:SetPoint("BOTTOMRIGHT");
    return row;
end

local function Build()
    frame = CreateFrame("Frame", "DebindBenchKitFrame", UIParent, "BasicFrameTemplateWithInset");
    frame:SetSize(650, 500);
    frame:SetPoint("CENTER");
    frame:SetMovable(true);
    frame:EnableMouse(true);
    frame:RegisterForDrag("LeftButton");
    frame:SetScript("OnDragStart", frame.StartMoving);
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing);
    frame:SetFrameStrata("DIALOG");
    frame:SetClampedToScreen(true);
    frame.TitleText:SetText("Debind Bench: test kit");

    frame.runButton = AddButton("Run", 100, nil, function()
        RunAll();
    end);
    frame.runButton:SetPoint("TOPRIGHT", -30, -30);
    frame.freshButton = AddButton("Reload, then run", 130,
        "Reloads now and runs from the top on the way back, to measure a freshly logged-in session rather than whatever this one has gathered.",
        RequestFreshRun);
    frame.freshButton:SetPoint("TOPRIGHT", -30, -58);
    local copy = AddButton("Copy", 100, nil, function()
        ShowStored("last", "Test kit: last run");
    end);
    copy:SetPoint("RIGHT", frame.runButton, "LEFT", -6, 0);
    local copyFailures = AddButton("Copy failures", 100,
        "Just the failures and errors of the last run, under the same heading and tally. Skips are left out.", function()
            ShowStored("lastFailures", "Test kit: failures");
        end);
    copyFailures:SetPoint("TOP", copy, "BOTTOM", 0, -4);

    frame.tally = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal");
    frame.tally:SetPoint("LEFT", frame, "TOPLEFT", 16, -42);
    frame.tally:SetJustifyH("LEFT");

    local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate");
    scroll:SetPoint("TOPLEFT", 12, -86);
    scroll:SetPoint("BOTTOMRIGHT", -30, 12);
    local content = CreateFrame("Frame", nil, scroll);
    content:SetSize(ROW_WIDTH, 1);
    scroll:SetScrollChild(content);
    for i, name in ipairs(testOrder) do
        rows[name] = BuildRow(content, name, (i - 1) * ROW_HEIGHT);
    end
    content:SetHeight(#testOrder * ROW_HEIGHT);

    Window.PaintAll();
    Window.SetRunning(run ~= nil);
end

function Window.Open()
    if (not frame) then
        Build();
    end
    frame:Show();
end

-----------------------------------------------------------
-- Starting
-----------------------------------------------------------

--- `/debbench test` opens and closes the window; **opening never runs**, since the cases cast and
--- bind, and a window opened to read the last results should start none of that.
Bench.AddCommand("test", "open the in-game test kit; \"test last\" shows the last run's report", function(rest)
    if (inert) then
        Bench.Print("the test kit is off: " .. inert .. ".");
        return;
    end
    if (strlower(rest) == "last") then
        ShowStored("last", "Test kit: last run");
    elseif (frame and frame:IsShown()) then
        frame:Hide();
    else
        Window.Open();
    end
end);

--- **At login, not at Debind's `ADDON_LOADED`**: a run asked for by [Reload, then run] drives
--- bindings and unit frames at once, and the profile and the player are in place only from here.
---
--- **The run itself starts when Debind says its login is through** (`enteredWorld`, the end of
--- `Events.lua`'s `PLAYER_ENTERING_WORLD`). Nothing puts a handler of the bench's after Debind's, since
--- the bench loads first, and a run started before Debind's login is through hands that login (the
--- legacy import, the options it applies, the frames it attaches) the run's profile.
---
--- **A Debind that stood down never says so**: its login returns before it registers the event, and a
--- run would drive an addon that does nothing. The kit stays off there, and a run asked for waits for
--- a login Debind does not stand down in.
local loader = CreateFrame("Frame");
loader:RegisterEvent("PLAYER_LOGIN");
loader:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents();
    DebindPrivate = Bench.debind;
    inert = nil;
    if (not DebindPrivate) then
        inert = "Debind did not hand the bench its private table (a packaged Debind, or Debind not loaded)";
    elseif (not DebindPrivate.Constants.DEBUG) then
        inert = "the cases use hooks only a DEBUG Debind carries; turn DEBUG on in Constants.lua";
    elseif (DebindPrivate.profileIsNewer or DebindPrivate.migrationFailed) then
        inert = "Debind stood down at this login, so there is nothing running to test";
    end
    if (inert) then
        Bench.Print("the test kit is off: " .. inert .. ".");
        return;
    end
    Kit.HandDebind(DebindPrivate);
    ReportCutOffRun();
    Bench.OnReport("enteredWorld", StartRequestedRun);
end);
