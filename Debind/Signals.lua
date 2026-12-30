local _, DebindPrivate = ...;

--- Everything inside the addons that says "this happened". The place it happened publishes and
--- whoever cares subscribes; **a publisher never names a subscriber**, so nothing that writes the
--- profile or builds the bindings knows which screens exist.
---
--- **Not `DebindPrivate.callbacks`.** That one is what other addons are handed (`DebindPublic`), and
--- one signal on two buses is two answers to who hears it. Blizzard's registry raises at a name that
--- was not declared below, where the other one sends it nowhere.
local Signals = CreateFromMixins(CallbackRegistryMixin);
Signals:OnLoad();
Signals:GenerateCallbackEvents({
    --- The profile moved (`ProfileWritten`), in a fight too. What shows the profile builds itself
    --- again on this and not on `OnBindingsUpdated`, which comes a frame later, and not until a fight
    --- ends during one.
    "OnProfileChanged",
    --- The specialization changed. The profile has not, but which layers are live and the order on
    --- every key have. Listened for in place of the game's event, so that one place announces it.
    "OnSpecializationChanged",
    --- A rebuild finished. For what reads a rebuild's results.
    "OnBindingsUpdated",
    --- A rebuild was refused in a fight and is owed until it ends (`updateBindingsSuspended`).
    "OnBindingsSuspended",
    --- An entry in `DebindStorage` was made, changed or deleted.
    "OnStoreChanged",
    --- The window was asked for (`DebindPublic:ToggleUI`), after `DebindUI` is loaded.
    "OnWindowRequested",
    --- `/deb overview`, through the same refusals: the window on its Overview panel, and never closed.
    "OnOverviewRequested",
    --- `/deb settings`, through the same refusals: the window on its settings screen, and never closed.
    "OnSettingsRequested",
    --- The login's changelog page is owed (`ShowChangelogIfUnread`), after `DebindUI` is loaded. The
    --- window opens nothing but the help window for it.
    "OnChangelogRequested",
});

DebindPrivate.Signals = Signals;
