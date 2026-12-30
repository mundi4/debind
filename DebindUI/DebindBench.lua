local _, DebindUI = ...;

--- Hands the development bench (`!!DebindBench`) the parts of DebindUI its test kit reads
--- (`Kit/Cases/WindowV2.lua`), the way `Debind/DebindBench.lua` hands it the core's table. **Only what
--- the kit reads**, which is not DebindUI's table, so `Core`, the door, is not a field the bench is
--- given. **What it is given are the tables the window itself runs on, not copies**: the kit can change
--- them, and the functions in them reach `Core` through their own upvalues, so this keeps `Core` from
--- being handed over as a field and keeps nothing else out of reach.
---
--- **After `Overview`, `ItemList` and `Settings` in the TOC**, which this file reads as it loads. The bench loads
--- ahead of every addon and DebindUI is loaded on demand, so its global is up by now.
---
--- **Only in a working tree.** Any addon can put a global up by this name, and a released DebindUI
--- has no reason to hand its parts to one.
--@debug@
local bench = _G.DebindBench;
if (type(bench) == "table") then
	bench.AttachDebindUI({ Overview = DebindUI.Overview, ItemList = DebindUI.ItemList, Settings = DebindUI.Settings });
end
--@end-debug@
