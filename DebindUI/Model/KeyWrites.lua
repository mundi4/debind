local _, DebindUI = ...;

-- The writes that move a set onto a key or off every key, and the pick that follows them. The key window
-- (KeyAssign) and the answers of the questions it asks (StaticPopup.Kinds) both end here, so neither has
-- to reach into the other.
local KeyWrites = {};
DebindUI.KeyWrites = KeyWrites;

-- The set a write moved, picked again, and the key list asked to show the first of it as the list stands
-- it after the write (Overview.PickActions). With no key the set has no group to stand in, and the first
-- is the first given. Either way only what is still in the data is picked: a target whose action left
-- every layer before the write was skipped by it (UpdateActions), and when every target was, the write
-- announces nothing, so no ProfileChanged comes after it to take a gone action out of the picks again
-- (Selection.ForgetGone).
function KeyWrites.PickMoved(model, targets, key)
	local order = {};
	if (key ~= nil) then
		local moved = {};
		for i = 1, #targets do
			moved[targets[i]] = true;
		end
		for _, row in ipairs(DebindUI.Core.CollectCopiesForKey(key)) do
			if (moved[row.action]) then
				order[#order + 1] = row.action;
			end
		end
	else
		for i = 1, #targets do
			if (model.exists(targets[i])) then
				order[#order + 1] = targets[i];
			end
		end
	end
	if (#order > 0) then
		DebindUI.Overview.PickActions(model, order, "keyList");
	end
end

-- The key onto the moving set, in one write, and the set picked again. Giving a key is deciding it, which
-- is what accepting an arrival is, so the badge comes off with it (UpdateActions does that for a key that
-- changed, and this for one that did not). `occupants` are copies whose key comes off in the same write:
-- every key is let go before any is taken, so the set finds the key free.
function KeyWrites.GiveKey(model, targets, key, occupants)
	local written = targets;
	for i = 1, #targets do
		targets[i].key = key;
		targets[i].arrivalID = nil;
	end
	if (occupants ~= nil) then
		written = {};
		for i = 1, #targets do
			written[#written + 1] = targets[i];
		end
		for i = 1, #occupants do
			occupants[i].key = nil;
			written[#written + 1] = occupants[i];
		end
	end
	DebindUI.Core.UpdateActions(written);
	KeyWrites.PickMoved(model, targets, key);
end
