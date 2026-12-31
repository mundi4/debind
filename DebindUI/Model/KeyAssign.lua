local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that asks for one key for the selection. It holds no targets: it stands over the selection,
-- which closes it whenever the set changes (Overview.ChangeSelection), so while it is up its targets are
-- the selection's, whole and unfiltered (KeyAssign.Targets).
local KeyAssign = {};
DebindUI.KeyAssign = KeyAssign;

KeyAssign.declaration = {
	-- true while the window is up, nil when it is closed.
	open = NONE,
};

function KeyAssign.IsOpen(model)
	return model.state.keyAssign.open ~= nil;
end

-- It stands over the selection whenever it is up.
function KeyAssign.StandsOverSelection(model)
	return KeyAssign.IsOpen(model);
end

-- What it does when the picks become another set: goes.
function KeyAssign.LeaveSelection(model)
	KeyAssign.Close(model);
end

function KeyAssign.Close(model)
	model.state.keyAssign.open = nil;
end

-- Every action of the selection, in the order the key list stands them. Read from the set and not from
-- what a list holds (Overview.Picked): a layer tab or a search hides a pick from a list and the window
-- still asks for its key (opening-and-closing-our-windows-and-static-popups.md 6).
function KeyAssign.Targets(model)
	local set = model.state.overview.selection.set;
	local targets = {};
	for _, elementData in ipairs(model.everyAction(model).elements) do
		if (elementData.kind == "item" and set:Has(elementData.item)) then
			targets[#targets + 1] = elementData.item;
		end
	end
	return targets;
end

-- The key the targets share, and whether they share one: the same key and the same arrival, which is what
-- one heading of the key list is. nil is a key shared when every target has none.
function KeyAssign.SharedKey(targets)
	local first = targets[1];
	for i = 2, #targets do
		if (targets[i].key ~= first.key or targets[i].arrivalID ~= first.arrivalID) then
			return nil, false;
		end
	end
	return first.key, true;
end

-- The most target rows the window draws; what is over is said in a line of its own.
KeyAssign.MAX_ROWS = 8;

-- What the window draws: { shown = false } while it is closed, and otherwise the key line, the rows and
-- the count of the ones that did not fit.
function KeyAssign.View(model)
	if (not KeyAssign.IsOpen(model)) then
		return { shown = false };
	end
	local Core = DebindUI.Core;
	local L = Core.L;
	local targets = KeyAssign.Targets(model);
	local key, shared = KeyAssign.SharedKey(targets);
	local hasKey = DebindUI.AnyHasKey(targets);
	local current;
	if (not shared) then
		current = L["KEY_CAPTURE_CURRENT_KEY_MIXED"];
	elseif (key == nil) then
		current = L["OVERVIEW_NO_KEY"];
	else
		current = Core.GetKeyDisplayText(key);
	end
	local rows = {};
	for i = 1, math.min(#targets, KeyAssign.MAX_ROWS) do
		local copy = targets[i];
		local name, icon = DebindUI.MacroIcons.NameAndIcon(copy);
		local row = { name = name, icon = icon, hasKey = copy.key ~= nil };
		-- A column of the one key printed once per row says it twice.
		if (not shared) then
			row.keyText = copy.key ~= nil and Core.GetKeyDisplayText(copy.key) or L["OVERVIEW_NO_KEY"];
		end
		rows[i] = row;
	end
	return {
		shown = true,
		currentText = current,
		hasKey = hasKey,
		-- [Unbind key] takes the badge off with the key (UnbindKeyAssign), which its label says when
		-- there is a badge to take.
		acceptsOnUnbind = #DebindUI.ArrivalsOf(targets) > 0,
		rows = rows,
		more = #targets - #rows,
	};
end

-- What a question about the key names the moving set by: one action by its name, a set on one key by that
-- key as its heading reads it, a selection by how many. Asked while the copies are as the lists draw them,
-- before anything moves, so it is never held.
function KeyAssign.LabelOf(copies)
	local Core = DebindUI.Core;
	if (#copies == 1) then
		return (Core.NameAndIconForAction(copies[1]));
	end
	local key, shared = KeyAssign.SharedKey(copies);
	if (shared) then
		return key ~= nil and Core.GetKeyDisplayText(key) or Core.L["OVERVIEW_NO_KEY"];
	end
	return string.format(Core.L["BULK_MENU_TITLE"], #copies);
end

-- Whatever else is on the key, as copies: the reader's own set there, less the one that is moving. An
-- arrival on the key is a group of its own and holds nothing (CollectCopiesForKey).
local function OccupantsOf(targets, key)
	local moving = {};
	for i = 1, #targets do
		moving[targets[i]] = true;
	end
	local occupants = {};
	for _, row in ipairs(DebindUI.Core.CollectCopiesForKey(key)) do
		if (not moving[row.action]) then
			occupants[#occupants + 1] = row.action;
		end
	end
	return occupants;
end

KeyAssign.handlers = {
	-- A menu row asked for the window. Nothing stands to be asked about when the selection is empty
	-- (the pick the menu was built on left before the press ran).
	OpenKeyAssign = DebindUI.Store.Intent(function(model)
		if (#KeyAssign.Targets(model) == 0) then
			return;
		end
		DebindUI.EditMacro.Close(model);
		DebindUI.Catalog.CloseReplace(model);
		model.state.keyAssign.open = true;
	end),
	-- [Cancel] and ESC: nothing is written.
	CloseKeyAssign = DebindUI.Store.Intent(KeyAssign.Close),
	-- A key was pressed. A free key asks nothing; one something outside the set holds asks what should
	-- become of it, and nothing is written until it is answered.
	AssignKey = DebindUI.Store.Intent(function(model, command)
		local key = command.key;
		if (type(key) ~= "string" or key == "") then
			error("DebindUI: AssignKey with " .. tostring(key) .. ", which is no key", 0);
		end
		if (not KeyAssign.IsOpen(model)) then
			return;
		end
		local targets = KeyAssign.Targets(model);
		KeyAssign.Close(model);
		local occupants = OccupantsOf(targets, key);
		if (#occupants == 0) then
			DebindUI.KeyWrites.GiveKey(model, targets, key);
		else
			DebindUI.StaticPopup.Ask(model, "keyConflict", { copies = targets, targets = occupants, key = key });
		end
	end),
	-- [Unbind key]: it takes the key off and accepts, the other half of deciding the key, and asks first
	-- when a set comes apart. The button is lit only when some target has a key.
	UnbindKeyAssign = DebindUI.Store.Intent(function(model)
		if (not KeyAssign.IsOpen(model)) then
			return;
		end
		local targets = KeyAssign.Targets(model);
		if (not DebindUI.AnyHasKey(targets)) then
			return;
		end
		KeyAssign.Close(model);
		local scattered = DebindUI.ScatteredByUnbinding(targets);
		if (#scattered > 0) then
			DebindUI.StaticPopup.Ask(model, "unbindAccept", { copies = targets, targets = scattered });
		else
			DebindUI.StaticPopup.UnbindAndAccept(targets, nil, model);
		end
	end),
};
