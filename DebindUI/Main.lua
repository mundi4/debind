local _, DebindUI = ...;

local store = DebindUI.NewStore();
DebindUIWindow:Bind(store);
DebindUIKeyAssign:Bind(store);
DebindUIEditMacro:Bind(store);
DebindUIEntryText:Bind(store);
DebindUIStorageAdd:Bind(store);
DebindUIStorageCopy:Bind(store);
DebindUIStorageCopySwitches:Bind(store);
DebindUIStoragePaste:Bind(store);
DebindUICatalog:Bind(store);
DebindUIHelp:Bind(store);
DebindUI.StaticPopups.Bind(store);
DebindUI.Tick.Start(store);
DebindUI.Inputs.Start(store, DebindUI.Core);
-- Last, so that a raise in any line above or in a file they need leaves it unsaid.
DebindUI.Core.WindowStands();
