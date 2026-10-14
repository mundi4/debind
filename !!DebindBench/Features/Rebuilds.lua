local _, Bench = ...;

--- How long each rebuild took, by stage (`UpdateBindings`), and the rebuilds Debind refused.
--- Kept in `Records("rebuild")`: `last`, the last `KEEP` in `recent` oldest first, and
--- `refused` with its count and last reason.
local KEEP = 20;

Bench.Saves("rebuild");

Bench.OnReport("rebuild", function(t0, t1, t2, t3, t4, t5, updatetime)
    local record = Bench.Records("rebuild");
    local entry = {
        at = time(),
        total = t5 - t0,
        stages = {
            collect = t1 - t0,
            clear = t2 - t1,
            build = t3 - t2,
            apply = t4 - t3,
            finish = t5 - t4,
        },
        updatetime = updatetime,
    };
    record.last = entry;
    record.recent = record.recent or {};
    local recent = record.recent;
    recent[#recent + 1] = entry;
    if (#recent > KEEP) then
        tremove(recent, 1);
    end
    Bench.Refresh("rebuild");
end);

--- `Constants.REBUILD`'s names, lowest bit first. **Read off Debind's table, not written here**,
--- so a kind added there is named here without a second list to keep.
local function KindNames(kinds)
    local byBit = {};
    for name, kind in pairs(Bench.debind.Constants.REBUILD) do
        if (bit.band(kinds, kind) ~= 0) then
            byBit[#byBit + 1] = { kind = kind, name = name };
        end
    end
    table.sort(byBit, function(a, b) return a.kind < b.kind; end);
    local names = {};
    for i = 1, #byBit do
        names[i] = byBit[i].name;
    end
    return names;
end

--- What the rebuild just reported was built for: onto `last` when it built, onto `refused.last`
--- when it did not. `scope` nil is the whole profile.
Bench.OnReport("rebuildTaken", function(kinds, scope, built)
    local record = Bench.Records("rebuild");
    local entry = built and record.last or (record.refused and record.refused.last);
    if (entry) then
        entry.kinds = KindNames(kinds);
        entry.scope = scope;
    end
    Bench.Refresh("rebuild");
end);

Bench.OnReport("rebuildRefused", function(why)
    local record = Bench.Records("rebuild");
    record.refused = record.refused or { count = 0 };
    record.refused.count = record.refused.count + 1;
    record.refused.last = { at = time(), why = why };
    Bench.Refresh("rebuild");
end);

local STAGES = { "collect", "clear", "build", "apply", "finish" };

local function Median(entries)
    local totals = {};
    for i = 1, #entries do
        totals[i] = entries[i].total;
    end
    table.sort(totals);
    local n = #totals;
    if (n % 2 == 1) then
        return totals[(n + 1) / 2];
    end
    return (totals[n / 2] + totals[n / 2 + 1]) / 2;
end

local function ForWhat(entry)
    if (not entry.kinds) then
        return "not reported";
    end
    local text = table.concat(entry.kinds, ", ");
    if (not entry.scope) then
        return text .. " (whole profile)";
    end
    local fields = {};
    for field, set in pairs(entry.scope) do
        local n = 0;
        for _ in pairs(set) do
            n = n + 1;
        end
        fields[#fields + 1] = format("%s %d", field, n);
    end
    table.sort(fields);
    return text .. " (" .. table.concat(fields, ", ") .. ")";
end

local function Text(record)
    local lines = {};
    local last = record.last;
    if (last) then
        lines[#lines + 1] = format("Last: %.2f ms (%s)", last.total, Bench.Clock(last.at));
        local stages = {};
        for i = 1, #STAGES do
            stages[i] = format("%s %.2f", STAGES[i], last.stages[STAGES[i]]);
        end
        lines[#lines + 1] = "    " .. table.concat(stages, " · ");
        lines[#lines + 1] = "    Built for: " .. ForWhat(last);
        -- Nil where nothing is measured per beat, or the default period is wanted.
        lines[#lines + 1] = "    Period wanted: " .. (last.updatetime and tostring(last.updatetime) or "none");
        lines[#lines + 1] = format("Median of the last %d: %.2f ms", #record.recent, Median(record.recent));
    else
        lines[#lines + 1] = "No rebuild recorded";
    end
    local refused = record.refused;
    if (refused) then
        lines[#lines + 1] = format("Refused: %d, last for %s (%s)", refused.count, tostring(refused.last.why),
            Bench.Clock(refused.last.at));
    end
    return table.concat(lines, "\n");
end

--- **Straight to `UpdateBindings`, not through the queue**, so the time and a refusal both belong
--- to this command. In combat Debind refuses and owes itself a rebuild after it, as it does for
--- any other caller; what is printed is the reason it recorded.
local function ForceRebuild()
    local debind = Bench.debind;
    if (not debind) then
        Bench.Print("Debind is not loaded");
        return;
    end
    local record = Bench.Records("rebuild");
    if (debind.UpdateBindings(debind.Constants.REBUILD.EVERYTHING, nil, true)) then
        Bench.Print(format("Rebuild: %.2f ms", record.last.total));
    else
        Bench.Print("Rebuild refused: " .. tostring(record.refused and record.refused.last.why));
    end
end

Bench.AddSection({
    key = "rebuild",
    title = "Rebuild",
    text = Text,
    actions = { { label = "Rebuild", run = ForceRebuild } },
});

Bench.AddCommand("rebuild", "run a rebuild now and print how long it took", ForceRebuild);
