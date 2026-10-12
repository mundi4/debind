local _, Bench = ...;

--- How long each rebuild took, by stage (`UpdateBindings`), and the rebuilds Debind refused.
--- Kept in `DebindBenchDB.records.rebuild`: `last`, the last `KEEP` in `recent` oldest first, and
--- `refused` with its count and last reason.
local KEEP = 20;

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

--- A clock time and not an age: the window redraws only when it opens or a rebuild reports, and
--- an age would stand still in between.
local function Clock(at)
    return date("%H:%M:%S", at);
end

local function Text(record)
    local lines = {};
    local last = record.last;
    if (last) then
        lines[#lines + 1] = format("마지막: %.2f ms (%s)", last.total, Clock(last.at));
        local stages = {};
        for i = 1, #STAGES do
            stages[i] = format("%s %.2f", STAGES[i], last.stages[STAGES[i]]);
        end
        lines[#lines + 1] = "    " .. table.concat(stages, " · ");
        -- Nil where nothing is measured per beat, or the default period is wanted.
        lines[#lines + 1] = "    원한 주기: " .. (last.updatetime and tostring(last.updatetime) or "없음");
        lines[#lines + 1] = format("최근 %d번의 중앙값: %.2f ms", #record.recent, Median(record.recent));
    else
        lines[#lines + 1] = "기록된 리빌드가 없다";
    end
    local refused = record.refused;
    if (refused) then
        lines[#lines + 1] = format("거절: %d번, 마지막은 %s (%s)", refused.count, tostring(refused.last.why),
            Clock(refused.last.at));
    end
    return table.concat(lines, "\n");
end

--- **Straight to `UpdateBindings`, not through the queue**, so the time and a refusal both belong
--- to this command. In combat Debind refuses and owes itself a rebuild after it, as it does for
--- any other caller; what is printed is the reason it recorded.
local function ForceRebuild()
    local debind = Bench.debind;
    if (not debind) then
        Bench.Print("Debind가 로드되지 않았다");
        return;
    end
    local record = Bench.Records("rebuild");
    if (debind.UpdateBindings()) then
        Bench.Print(format("리빌드: %.2f ms", record.last.total));
    else
        Bench.Print("리빌드 거절: " .. tostring(record.refused and record.refused.last.why));
    end
end

Bench.AddSection({
    key = "rebuild",
    title = "리빌드",
    text = Text,
    actions = { { label = "리빌드", run = ForceRebuild } },
});

Bench.AddCommand("rebuild", "리빌드를 바로 돌리고 걸린 시간을 보인다", ForceRebuild);
