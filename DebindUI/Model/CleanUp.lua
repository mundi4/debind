local _, DebindUI = ...;

local Store = DebindUI.Store;

-- The clean up portrait: removing the actions that repeat another one in the same layer of the loaded profile
-- (CollectDuplicateActions says which). It holds no state: how many there are is worked out from the profile
-- when the window draws, and the question it asks is the static popup's.
local CleanUp = {};
DebindUI.CleanUp = CleanUp;

-- Only the count is kept. The press and the answer ask the core again, since a build kept across a
-- ProfileChanged still waiting in the queue is allowed to be a step behind (Derive.New).
CleanUp.countSource = {
	name = "duplicateCount",
	inputs = function() end,
	build = function()
		return #DebindUI.Core.CopiesOfDuplicateActions();
	end,
};

-- What the window draws the portrait from: the walk is made only while the window is open, and the
-- intent is asked of the state as the portrait's own press would be.
function CleanUp.View(model)
	local count = 0;
	if (model.state.window.open) then
		count = model.duplicates(model);
	end
	return { duplicates = count, locked = not DebindUI.Allows(model, { type = "RemoveDuplicates" }) };
end

CleanUp.handlers = {
	-- Nothing is asked when there is nothing to remove: the portrait is dark then.
	RemoveDuplicates = Store.Intent(function(model)
		local copies = DebindUI.Core.CopiesOfDuplicateActions();
		if (#copies == 0) then
			return;
		end
		DebindUI.StaticPopup.Ask(model, "duplicates", { copies = copies, targets = copies });
	end),
};
