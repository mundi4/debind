local _, Bench = ...;

--- What pulling the beat in costs (`Debind/BeatPull.lua`), in microseconds, for the profile loaded:
---
---   tick   one round of the watcher's questions (`BeatPull.Ask`), which it pays on every frame
---   call   one `C_Spell.RequestLoadSpellData`, the event it raises and every listener of that
---          event included, which it pays on a frame something moved in
---   pass   the manager's pass that call brings in, over every addon's drivers and ours
---
--- **The pass is measured from outside the manager, as a difference.** Nothing here hooks the
--- manager or calls a script of its: calling its `OnEvent` taints the timer it keeps, and every
--- driver write of every addon is then refused in a fight until a reload. Two frames stand around
--- it instead. `early` gets its `OnUpdate` when a measurement starts, so it runs ahead of every
--- frame that had one; `late` got its when this file loaded, ahead of every other addon, so it
--- runs behind them. `early` pulls on every other frame, and the time from `early` to `late` is
--- kept apart for the frames a beat ran in between and the frames none did. The difference of the
--- two means is one pass, and everything else that runs between the two frames is in both.
---
--- **That needs the manager between the two**, which holds only where it was shown after this
--- file loaded. `outside` counts the pulls whose beat did not come in between; where it is every
--- one of them, the pass line says so instead of a number.
---
--- The beat's own body is timed by Debind in a development build (`DebindPrivate.OnBeatTimed`),
--- which is also how a frame is known to have had a pass.
local KEY = "pull";

Bench.Saves(KEY);

local CALLS = 2000;
local EVENT_CALLS = 100;
local SECONDS = 5;

local measuring;

local function Micro(ms)
    return ms * 1000;
end

local early = CreateFrame("Frame");
local late = CreateFrame("Frame");
local counter = CreateFrame("Frame");
local eventsSeen = 0;
counter:SetScript("OnEvent", function()
    eventsSeen = eventsSeen + 1;
end);

local function Finish(m)
    measuring = nil;
    early:SetScript("OnUpdate", nil);
    local debind = Bench.debind;
    debind.OnBeatTimed = m.listenerBefore;

    local record = Bench.Records(KEY);
    local entry = m.entry;
    entry.frames = m.frames;
    entry.withPass, entry.withoutPass = m.withPass.n, m.withoutPass.n;
    entry.outside, entry.unasked = m.outside, m.unasked;
    if (m.withPass.n > 0 and m.withoutPass.n > 0) then
        entry.spanWithPass = Micro(m.withPass.sum / m.withPass.n);
        entry.spanWithoutPass = Micro(m.withoutPass.sum / m.withoutPass.n);
        entry.pass = entry.spanWithPass - entry.spanWithoutPass;
        entry.beat = Micro(m.beatSum / m.withPass.n);
    end
    record.last = entry;
    Bench.Refresh(KEY);
    Bench.Print("Pull: measured, see the window or DebindBench_pull");
end

local function OnLate()
    local m = measuring;
    if (not m or not m.stamp) then
        return;
    end
    local span = debugprofilestop() - m.stamp;
    m.stamp = nil;
    if (m.beat) then
        m.withPass.n = m.withPass.n + 1;
        m.withPass.sum = m.withPass.sum + span;
        m.beatSum = m.beatSum + m.beat;
        if (not m.pulled) then
            -- The manager's own timer, the watcher's pull or an event of the game's.
            m.unasked = m.unasked + 1;
        end
    else
        m.withoutPass.n = m.withoutPass.n + 1;
        m.withoutPass.sum = m.withoutPass.sum + span;
        if (m.pulled) then
            m.outside = m.outside + 1;
        end
    end
    if (GetTime() >= m.ends) then
        Finish(m);
    end
end

--- **Given as the file loads and never taken off**: its place behind the other frames is the one
--- it got here, and a script put on later would stand ahead of the manager.
late:SetScript("OnUpdate", OnLate);

local function OnEarly()
    local m = measuring;
    m.frames = m.frames + 1;
    m.pulled = m.frames % 2 == 0;
    m.beat = nil;
    if (m.pulled) then
        Bench.debind.BeatPull.Pull();
    end
    -- After the call, whose own cost is the `call` line's.
    m.stamp = debugprofilestop();
end

local function Measure(seconds)
    local debind = Bench.debind;
    if (not debind) then
        Bench.Print("Debind is not loaded");
        return;
    end
    if (measuring) then
        Bench.Print("Pull: a measurement is under way");
        return;
    end
    local BeatPull = debind.BeatPull;
    if (not BeatPull.Running()) then
        Bench.Print("Pull: the watcher is not running. It runs for a profile with a tail key the beat measures, with Update Keys Every Frame on");
        return;
    end

    local entry = { at = time() };
    entry.texts, entry.units = BeatPull.Counts();

    -- A round that sees something move has used the answer up, so the pull it owed is made here.
    local moved = false;
    local start = debugprofilestop();
    for _ = 1, CALLS do
        if (BeatPull.Ask()) then
            moved = true;
        end
    end
    entry.tick = Micro((debugprofilestop() - start) / CALLS);
    if (moved) then
        BeatPull.Pull();
    end

    local Request = C_Spell.RequestLoadSpellData;
    start = debugprofilestop();
    for _ = 1, CALLS do
        Request(6603);
    end
    entry.call = Micro((debugprofilestop() - start) / CALLS);

    -- Counted apart, so the counting listener is not in the time above.
    eventsSeen = 0;
    counter:RegisterEvent(BeatPull.EVENT);
    local inside = 0;
    for _ = 1, EVENT_CALLS do
        local before = eventsSeen;
        Request(6603);
        if (eventsSeen > before) then
            inside = inside + 1;
        end
    end
    counter:UnregisterEvent(BeatPull.EVENT);
    entry.eventInside, entry.eventCalls = inside, EVENT_CALLS;

    if (not debind.Constants.DEBUG) then
        entry.passSkipped = "not a development build, so no beat is timed";
        Bench.Records(KEY).last = entry;
        Bench.Refresh(KEY);
        Bench.Print("Pull: measured the tick and the call; the pass needs a development build");
        return;
    end

    local m = {
        entry = entry,
        frames = 0,
        ends = GetTime() + seconds,
        withPass = { n = 0, sum = 0 },
        withoutPass = { n = 0, sum = 0 },
        beatSum = 0,
        outside = 0,
        unasked = 0,
        listenerBefore = debind.OnBeatTimed,
    };
    debind.OnBeatTimed = function(ms)
        m.beat = (m.beat or 0) + ms;
        if (m.listenerBefore) then
            m.listenerBefore(ms);
        end
    end
    measuring = m;
    early:SetScript("OnUpdate", OnEarly);
    Bench.Print(format("Pull: measuring the pass for %d seconds, pulling on every other frame", seconds));
end

local function Text(record)
    local last = record.last;
    if (not last) then
        return "Not measured";
    end
    local lines = {};
    lines[#lines + 1] = format("Tick: %.2f us (%d texts, %d units)", last.tick, last.texts, last.units);
    lines[#lines + 1] = format("Call: %.2f us (event inside the call: %d of %d)", last.call, last.eventInside, last.eventCalls);
    if (last.passSkipped) then
        lines[#lines + 1] = "Pass: not measured, " .. last.passSkipped;
    elseif (last.pass) then
        lines[#lines + 1] = format("Pass: %.1f us (%.1f with one, %.1f without)", last.pass, last.spanWithPass,
            last.spanWithoutPass);
        lines[#lines + 1] = format("    of which the beat's body: %.1f us", last.beat);
    else
        lines[#lines + 1] = "Pass: not measured, the frames did not fall both ways (see the counts)";
    end
    if (last.frames) then
        lines[#lines + 1] = format("    Frames: %d, %d with a pass, %d without", last.frames, last.withPass, last.withoutPass);
        lines[#lines + 1] = format("    Pulls answered outside the two frames: %d. Passes nobody here pulled: %d",
            last.outside, last.unasked);
    end
    lines[#lines + 1] = "Measured: " .. Bench.Clock(last.at);
    return table.concat(lines, "\n");
end

Bench.AddSection({
    key = KEY,
    title = "Pulling the beat in",
    text = Text,
    actions = { { label = "Measure", run = function() Measure(SECONDS); end } },
});

Bench.AddCommand("pull", "measure one watcher tick, one pulling call and the pass it brings in; an optional number of seconds",
    function(rest)
        local seconds = tonumber(rest);
        if (rest ~= "" and not (seconds and seconds > 0 and seconds <= 60)) then
            Bench.Print("/debbench pull [seconds, up to 60]");
            return;
        end
        Measure(seconds or SECONDS);
    end);
