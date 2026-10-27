local _, DebindStorage = ...;

--- Debind's internals, caught as this addon loads.
---
--- Debind parks its private table on `_G` for the length of the `LoadAddOn` call and takes it back
--- down the moment that call returns, so this line runs inside the only window where the global
--- exists. Reading it later would find nothing. `DebindCliqueFake` reaches across the same way.
DebindStorage.DebindPrivate = DebindPrivate;

--- And back the other way, in the same instant.
---
--- **Debind is read at login and this addon is load on demand** (`LoadStore`), so nothing in Debind
--- can hold a local to this table; it reads `DebindPrivate.Store` at the moment of the call, and the
--- moment this line runs is what makes that answer.
---
--- `Store` names the job and not the addon, so the folder is free to be renamed without a call site
--- moving (`building-export-import.md`).
DebindPrivate.Store = DebindStorage;
