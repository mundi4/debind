local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The mode in which a key pressed over a row is held for that row, and written only by [Done]. Nothing
-- is written to the profile while it is on, so ending it any other way has nothing to put back.
local BindMode = {};
DebindUI.BindMode = BindMode;

BindMode.declaration = {
	-- true while the mode is on, nil when it is off.
	on = NONE,
	-- { [copy] = the key it is to have, or false for none }, a value that is replaced whole. It holds only
	-- the actions whose held key is not the stored one. The key is held here and not on the copy, which the
	-- core makes equal to its original at the end of every write (SyncCopies).
	staged = NONE,
};

function BindMode.IsOn(model)
	return model.state.bindMode.on ~= nil;
end

-- What gets through while the mode is on: its own commands, closing, the layer and side tabs (the row to point
-- at may be on another layer) and the sort. Every other intent is dropped, so one added later is held back
-- until it is named here. The window's panel and the settings screen are among those: the keys the mode holds
-- are written only by [Done], and a tab or the gear pressed by mistake would drop them.
local ALLOWED_WHILE_ON = {
	ToggleBindMode = true, FinishBindMode = true, CancelBindMode = true, StageBindKey = true,
	ToggleWindow = true, CloseWindow = true, Escape = true,
	PickLayerTab = true, PickSideTab = true, OverviewSort = true,
	-- The help window reads and binds nothing. A close the client made (ESC, the game menu) has to get
	-- through as well, or the model would keep a window up that is down.
	ShowHelp = true, ToggleHelp = true, HelpBack = true, CloseHelp = true, ScrollHelp = true, ShowChangelog = true,
	-- The help plate reads and binds nothing either. ESC takes it down before it ends the mode (Window's Escape).
	ToggleHelpPlate = true,
	-- The balloon at the gear stands over the mode as over everything else, and closing it only remembers that.
	CloseSettingsTip = true,
};

function BindMode.Allows(model, command)
	return not BindMode.IsOn(model) or ALLOWED_WHILE_ON[command.type] == true;
end

-- Whether the action's key is to change when [Done] is pressed, and the key it has until then.
function DebindUI.PendingKey(model, action)
	local staged = model.state.bindMode.staged;
	if (staged == nil or staged[action] == nil) then
		return false;
	end
	return true, action.key;
end

-- The key the window shows for the action: the held one while the mode holds one, the stored one otherwise.
-- nil is no key.
function DebindUI.ShownKey(model, action)
	local staged = model.state.bindMode.staged;
	local held = staged and staged[action];
	if (held == nil) then
		return action.key;
	end
	return held or nil;
end

-- `key` is held for the action, nil for none. A key the action already has holds nothing: it is no change.
function BindMode.Stage(model, action, key)
	local node = model.state.bindMode;
	local now = {};
	for held, value in pairs(node.staged) do
		now[held] = value;
	end
	if (action.key == key) then
		now[action] = nil;
	else
		now[action] = key or false;
	end
	node.staged = now;
end

-- What the mode no longer has to hold: an action the data lost, and one whose stored key became the held
-- one while the mode was on (a write from outside).
function BindMode.ForgetGone(model)
	local node = model.state.bindMode;
	if (node.staged == nil) then
		return;
	end
	local now, changed = {}, false;
	for action, held in pairs(node.staged) do
		if (model.exists(action) and action.key ~= (held or nil)) then
			now[action] = held;
		else
			changed = true;
		end
	end
	if (changed) then
		node.staged = now;
	end
end

-- No window stands over the mode and no question is asked in it, and the picks are let go: a press on a
-- row gives it a key, and no longer picks it. The key window and the macro window opened over an action
-- go with the picks (they stand over them, Overview.ChangeSelection); the catalog, which closes the macro
-- window it opened, the question and the copy window with the question before a share code, which outlive
-- their panel and whose commands the mode drops, are closed here.
function BindMode.Enter(model)
	if (BindMode.IsOn(model)) then
		return;
	end
	DebindUI.Catalog.Close(model);
	DebindUI.StaticPopup.Close(model);
	DebindUI.StorageCopy.Close(model);
	local overview = model.state.overview;
	overview.menuRequest = nil;
	DebindUI.Overview.ClearReveals(overview);
	DebindUI.Overview.ChangeSelection(model, function()
		DebindUI.Selection.Fold(overview.selection, nil);
	end);
	model.state.bindMode.on = true;
	model.state.bindMode.staged = {};
end

-- Whatever the mode held is let go.
function BindMode.Cancel(model)
	local node = model.state.bindMode;
	node.on = nil;
	node.staged = nil;
end

-- The held keys written as one write, in the order the lists stand the actions, so that the result is the
-- same whichever order the keys were pressed in. Among actions that end on one key the core ranks them by
-- the order they already had (UpdateActions places a set by its `seq`), not by when each key was pressed:
-- what the reader arranged before is kept. A key another action holds is shared and nothing is asked: the
-- mode gives ten keys in a row and cannot stop for each, and [Cancel] puts everything back.
--
-- The lists are where the order comes from, and every held copy stands in them: a held one that does not is a
-- defect, raised before any copy is touched and not left out of the write.
function BindMode.Finish(model)
	local staged = model.state.bindMode.staged;
	if (staged ~= nil and next(staged) ~= nil) then
		local written, held = {}, 0;
		for _ in pairs(staged) do
			held = held + 1;
		end
		for _, elementData in ipairs(model.everyAction(model).elements) do
			local copy = elementData.kind == "item" and elementData.item;
			if (copy and staged[copy] ~= nil) then
				written[#written + 1] = copy;
			end
		end
		if (#written ~= held) then
			error("DebindUI: the bind mode holds a key for an action no list stands", 0);
		end
		for _, copy in ipairs(written) do
			copy.key = staged[copy] or nil;
		end
		DebindUI.Core.UpdateActions(written);
	end
	BindMode.Cancel(model);
end

BindMode.handlers = {
	-- Pressed while the mode is on it does nothing: [Done] and [Cancel] are what end it.
	ToggleBindMode = DebindUI.Store.Intent(BindMode.Enter),
	FinishBindMode = DebindUI.Store.Intent(function(model)
		if (BindMode.IsOn(model)) then
			BindMode.Finish(model);
		end
	end),
	CancelBindMode = DebindUI.Store.Intent(BindMode.Cancel),
	-- A key was pressed over the row of `action` (nil key: Escape over it). One that arrives after the mode
	-- ended, or for an action the data lost, holds nothing.
	StageBindKey = DebindUI.Store.Intent(function(model, command)
		local action, key = command.action, command.key;
		if (type(action) ~= "table" or (key ~= nil and (type(key) ~= "string" or key == ""))) then
			error("DebindUI: StageBindKey with " .. tostring(action) .. ", " .. tostring(key), 0);
		end
		if (BindMode.IsOn(model) and model.exists(action)) then
			BindMode.Stage(model, action, key);
		end
	end),
};
