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
end);

Bench.OnReport("rebuildRefused", function(why)
    local record = Bench.Records("rebuild");
    record.refused = record.refused or { count = 0 };
    record.refused.count = record.refused.count + 1;
    record.refused.last = { at = time(), why = why };
end);
