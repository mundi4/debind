local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window a share code is pasted into, Debind's or Clique's, from the [+] menu. It is about no pick and no
-- tick, so it goes only with the main window and the panel. **The text is in the boxes, not here**: the model
-- keeps only whether the code box is blank, which turns [Import] off, and the reason the last code was refused.
--
-- It closes the name and add windows as it opens, and they close it. **Each window keeps a node of its own and the
-- one that opens closes the others, rather than the three sharing one slot**: the rule is the same for every
-- window of ours, and a slot cannot hold it, since some of them stand together (the copy window over these three,
-- the macro window over the catalog). And the close is the opener's because only its handler knows which window
-- came last: anything that looked after the flush would find two open nodes and no order between them.
local StoragePaste = {};
DebindUI.StoragePaste = StoragePaste;

StoragePaste.declaration = {
	-- A table of its own for each opening, nil when the window is closed: the frame clears the boxes when this
	-- moves, which is the one place they are cleared.
	opened = NONE,
	blank = true,
	-- The reason code the store refused the last code with, until the reader types in the code box again.
	reason = NONE,
};

function StoragePaste.IsOpen(model)
	return model.state.paste.opened ~= nil;
end

function StoragePaste.Close(model)
	local node = model.state.paste;
	node.opened = nil;
	node.blank = true;
	node.reason = nil;
end

-- Whether a text holds anything but spaces. Model/ reads no client global, so not strtrim.
local function IsBlank(text)
	return text:find("%S") == nil;
end

-- What the window draws: { shown = false } while it is closed.
function StoragePaste.View(model)
	local node = model.state.paste;
	if (node.opened == nil) then
		return { shown = false };
	end
	return {
		shown = true,
		opened = node.opened,
		canImport = not node.blank,
		reason = node.reason ~= nil and DebindUI.StorageDetail.ReasonText(node.reason) or nil,
	};
end

StoragePaste.handlers = {
	-- The [+] menu's "From Share Code". Opened again while it stands, it starts over with empty boxes.
	OpenStoragePaste = DebindUI.Store.Intent(function(model)
		DebindUI.EntryText.Close(model);
		DebindUI.StorageAdd.Close(model);
		StoragePaste.Close(model);
		model.state.paste.opened = {};
	end),
	-- [Cancel] and ESC in a box: nothing is kept.
	CloseStoragePaste = DebindUI.Store.Intent(StoragePaste.Close),
	-- The reader typed in the code box. A refusal is about the code it was given, and is gone with it.
	StoragePasteTextChanged = DebindUI.Store.Intent(function(model, command)
		if (type(command.text) ~= "string") then
			error("DebindUI: StoragePasteTextChanged with " .. tostring(command.text), 0);
		end
		if (not StoragePaste.IsOpen(model)) then
			return;
		end
		local node = model.state.paste;
		node.blank = IsBlank(command.text);
		node.reason = nil;
	end),
	-- [Import]: what the boxes hold. **A refusal stays in the window**, which still holds the code that was
	-- refused, so the reader can put it right there; a code kept closes the window and lands on its row. A name of
	-- spaces is no name, and a code left unnamed keeps what it carries (a Clique code carries none).
	ImportStorePaste = DebindUI.Store.Intent(function(model, command)
		if (type(command.text) ~= "string" or type(command.name) ~= "string") then
			error("DebindUI: ImportStorePaste with " .. tostring(command.text) .. ", " .. tostring(command.name), 0);
		end
		if (not StoragePaste.IsOpen(model) or IsBlank(command.text)) then
			return;
		end
		local name = command.name:match("^%s*(.-)%s*$");
		local id, reason = DebindUI.Core.ImportStoreEntry(command.text, name ~= "" and name or nil);
		if (id == nil) then
			model.state.paste.reason = reason;
			return;
		end
		StoragePaste.Close(model);
		DebindUI.Storage.LandOn(model, id);
	end),
};
