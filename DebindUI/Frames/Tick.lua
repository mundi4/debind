local _, DebindUI = ...;

-- Runs the store's flush once every frame, from a C_Timer.After(0) that arms the next one. Measured
-- 2026-10-16: a frame runs its input and events, then the callbacks of timers armed on an earlier
-- frame, then the OnUpdate pass, and an After(0) never runs in the frame that armed it. A chain already
-- running is therefore the one place that comes after the frame's input and events and before every
-- OnUpdate, whatever other frames register. Armed when a command comes in instead, every click would be
-- drawn a frame late; an OnUpdate's place among the others depends on when it was registered. Where it
-- falls among the frame's other timer callbacks is not measured, so a command sent from one of those
-- may be drawn on the next frame, as one sent from an OnUpdate is.
local Tick = {};
DebindUI.Tick = Tick;

-- The next frame is armed after the flush, so a defect that leaves the flush ends the chain: it is
-- raised once rather than every frame, and the store stays stopped where it failed.
--
-- The reader is told in chat too: the client hides Lua errors by default, and from here on the window
-- answers nothing. Handed to the error handler from where it was raised and not raised again, so that the
-- report carries the failing code's stack.
function Tick.Start(store)
	local function Flush()
		store:Flush();
	end
	local function Report(err)
		geterrorhandler()(err);
	end
	local function Run()
		if (not xpcall(Flush, Report)) then
			DebindUI.Core.DisplayMessage(DebindUI.Core.L["UI_STOPPED"], 1, 0, 0);
			return;
		end
		C_Timer.After(0, Run);
	end
	C_Timer.After(0, Run);
end
