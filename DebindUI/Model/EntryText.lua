local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that edits one snapshot's name and description. It carries the id of the entry it was opened
-- on, so that picking another row is no reason to close it; it goes with the main window, with the panel and
-- with its entry (Storage.ForgetGone). **The text is in the boxes, not here**: the frame writes them when the
-- window opens (Frames/EntryText.lua) and sends what they hold with [Save].
local EntryText = {};
DebindUI.EntryText = EntryText;

EntryText.declaration = {
	-- The id of the entry, nil when the window is closed.
	id = NONE,
};

function EntryText.IsOpen(model)
	return model.state.entryText.id ~= nil;
end

function EntryText.Close(model)
	model.state.entryText.id = nil;
end

-- What the window draws: { shown = false } while it is closed, else the entry and the text it holds now. The
-- frame takes the text only when the window comes up.
function EntryText.View(model)
	local id = model.state.entryText.id;
	local record = id ~= nil and model.storageEntries(model).byId[id] or nil;
	if (record == nil) then
		return { shown = false };
	end
	return { shown = true, id = id, name = record.name or "", description = record.description or "" };
end

EntryText.handlers = {
	-- The row menu's item. An entry the store lost since the row was drawn opens nothing.
	OpenEntryText = DebindUI.Store.Intent(function(model, command)
		if (type(command.id) ~= "number") then
			error("DebindUI: OpenEntryText with " .. tostring(command.id) .. ", which is no entry id", 0);
		end
		if (model.storageEntries(model).byId[command.id] ~= nil) then
			DebindUI.StorageAdd.Close(model);
			DebindUI.StoragePaste.Close(model);
			model.state.entryText.id = command.id;
		end
	end),
	-- [Cancel] and ESC: nothing is written.
	CloseEntryText = DebindUI.Store.Intent(EntryText.Close),
	-- [Save], and Enter in the name box: the text of the boxes is written to the entry the window stands over, and
	-- the window goes. A window that is not the one the boxes were read from writes nothing. An entry gone since
	-- is the door's to refuse (it answers false), which is why no guard asks the derive here (Storage.lua, on
	-- IdOfCommand, says why the derive can be behind).
	SaveEntryText = DebindUI.Store.Intent(function(model, command)
		if (type(command.id) ~= "number" or type(command.name) ~= "string" or type(command.description) ~= "string") then
			error("DebindUI: SaveEntryText with " .. tostring(command.id) .. ", " .. tostring(command.name) .. ", " .. tostring(command.description), 0);
		end
		if (model.state.entryText.id ~= command.id) then
			return;
		end
		EntryText.Close(model);
		DebindUI.Core.SetStoreEntryText(command.id, command.name, command.description);
	end),
};
