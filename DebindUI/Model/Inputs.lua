local _, DebindUI = ...;

local Inputs = {};
DebindUI.Inputs = Inputs;

-- The core's signals the store hears, and the command each one is. One list for Start and Stop, so that a
-- signal added here is let go of by every caller of Stop.
local SIGNALS = {
	{ event = "OnWindowRequested", command = "ToggleWindow" },
	{ event = "OnOverviewRequested", command = "ShowOverview" },
	{ event = "OnSettingsRequested", command = "ShowSettings" },
	{ event = "OnChangelogRequested", command = "ShowChangelog" },
	{ event = "OnProfileChanged", command = "ProfileChanged" },
	{ event = "OnSpecializationChanged", command = "SpecializationChanged" },
	{ event = "OnBindingsUpdated", command = "BindingsUpdated" },
	{ event = "OnBindingsSuspended", command = "BindingsSuspended" },
	{ event = "OnStoreChanged", command = "StoreChanged" },
};

function Inputs.Start(store, Core)
	local Signals = Core.Signals;
	for _, signal in ipairs(SIGNALS) do
		Signals:RegisterCallback(Signals.Event[signal.event], function()
			store:Dispatch({ type = signal.command });
		end, Inputs);
	end
end

-- Lets go of what Start registered. The game never does; a spec that starts a store again on the same core
-- has to, since a callback is registered once for its owner.
function Inputs.Stop(Core)
	local Signals = Core.Signals;
	for _, signal in ipairs(SIGNALS) do
		Signals:UnregisterCallback(Signals.Event[signal.event], Inputs);
	end
end

-- One of NAME_AND_ICON_EVENTS came, or a value a row asked the client to load arrived. Sent from here and
-- not by the frames themselves, so that every fact the window sends stands in this file. A fact is
-- taken during the render, so nothing in the store tells a widget script that sends one to echo our
-- own apply from a real fact: the only place that can be checked is where facts are sent, which is
-- here.
function Inputs.SendNameAndIconChanged(store)
	store:Dispatch({ type = "NameAndIconChanged" });
end

-- The Switches panel's: whether a fight is on, as the client's event or the panel opening answers it.
function Inputs.SendCombatChanged(store, inCombat)
	store:Dispatch({ type = "CombatChanged", inCombat = inCombat });
end

-- The settings screen's: a setting of the game that it shows the answer of was changed.
function Inputs.SendGameSettingsChanged(store)
	store:Dispatch({ type = "GameSettingsChanged" });
end

-- The Switches panel's: a switch value moved (it polls Core.SwitchValueSerial).
function Inputs.SendSwitchValuesMoved(store)
	store:Dispatch({ type = "SwitchValuesMoved" });
end
