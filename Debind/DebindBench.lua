local _, DebindPrivate = ...;

--- `DebindPrivate.Bench` is the development bench (`!!DebindBench`) when it is installed, and nil
--- otherwise; every place that reports to it asks that first.
---
--- **First in `Debind.xml`**, so that every file after it can find `DebindPrivate.Bench` while it
--- loads, not only from a function that runs later. The bench loads ahead of every addon, so its
--- global is already up here.
---
--- **Only in a working tree.** Any addon can put a global up by this name, and a released Debind
--- has no reason to hand its private table to one.
--@debug@
local bench = _G.DebindBench;
if (type(bench) == "table") then
    DebindPrivate.Bench = bench;
    bench.AttachDebind(DebindPrivate);
end
--@end-debug@
