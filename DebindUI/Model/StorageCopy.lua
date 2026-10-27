local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that holds text to copy with Ctrl-C: a share code of the ticked actions, a Custom Macro's text, or a
-- switch row's macro conditional.
-- **Only a share code is made from the pick**, so only a share code goes when another row is picked, when the ticks
-- that count (StorageDetail.TickedKeys) are not the ones it was made of, and when the revision it was made at is not
-- current. The last is what catches an action moved or rekeyed in the Overview, whose copy, the tick, stays the
-- same: a code copied later as if current goes to somebody else and cannot be taken back, and closing costs a press.
-- A snapshot's revision is the store's, so a write to another snapshot closes it too (`inputs.store` does not say
-- which entry moved). A macro's text and a conditional stay. All go with the main window, and none with the panel.
-- It stands apart from the name, paste and add windows, which close each other.
local StorageCopy = {};
DebindUI.StorageCopy = StorageCopy;

local Storage = DebindUI.Storage;
local StorageDetail = DebindUI.StorageDetail;

StorageCopy.declaration = {
	-- A table of its own for each opening, nil when the window is closed: the frame selects the text and takes
	-- the cursor when this moves, and leaves what the reader did in the box alone while it does not.
	opened = NONE,
	text = NONE,
	-- The L keys of the title and of the line under the box (none for a share code).
	title = NONE,
	note = NONE,
	-- A share code's: the source, the revision and the ticks it was made of.
	holdsShareCode = false,
	source = NONE,
	revision = NONE,
	ticked = NONE,
};

function StorageCopy.IsOpen(model)
	return model.state.copy.opened ~= nil;
end

function StorageCopy.Close(model)
	local node = model.state.copy;
	node.opened = nil;
	node.text = nil;
	node.title = nil;
	node.note = nil;
	node.holdsShareCode = false;
	node.source = nil;
	node.revision = nil;
	node.ticked = nil;
end

-- Closes a share code that is no longer the pick's, the revision's and the ticks' it was made of. Asked by
-- StorageDetail.CloseStale.
function StorageCopy.CloseIfStale(model)
	local node = model.state.copy;
	if (not node.holdsShareCode) then
		return;
	end
	if (not StorageDetail.IsCurrent(model, node.source, node.revision)
		or not StorageDetail.SameTicks(node.ticked, StorageDetail.TickedKeys(model))) then
		StorageCopy.Close(model);
	end
end

-- From closed, so that a field of a share code an opening does not set cannot outlive it.
local function Open(model, text, title, note)
	StorageCopy.Close(model);
	local node = model.state.copy;
	node.opened = {};
	node.text = text;
	node.title = title;
	node.note = note;
	return node;
end

-- What the window draws: { shown = false } while it is closed.
function StorageCopy.View(model)
	local node = model.state.copy;
	if (node.opened == nil) then
		return { shown = false };
	end
	local L = DebindUI.Core.L;
	return { shown = true, opened = node.opened, text = node.text, title = L[node.title],
		note = node.note ~= nil and L[node.note] or nil };
end

-- What a share code that could not be made says in chat: a broken install is not the reader's doing, and is
-- not a string to copy, so it does not go in the window.
local function ShareReasonText(reason)
	local L = DebindUI.Core.L;
	if (reason == "LIBS_MISSING") then
		return L["EXPORT_FAILED_LIBS_MISSING"];
	elseif (reason == "FOREIGN_PAYLOAD") then
		return string.format(L["STORAGE_COPY_FOREIGN"], L["STORAGE_ADD"]);
	end
	return StorageDetail.ReasonText(reason);
end

StorageCopy.handlers = {
	-- [Create share code]. Made of the ticks that count now; with none, or for a revision the core has moved past
	-- (the fact that moved it rebuilds the column), nothing is made.
	CreateStoreShareCode = DebindUI.Store.Intent(function(model)
		local source = Storage.Picked(model);
		local buckets = model.storageBuckets(model);
		if (source == nil or buckets.revision == nil) then
			return;
		end
		local ticked = StorageDetail.TickedKeys(model);
		if (#ticked == 0) then
			return;
		end
		local Core = DebindUI.Core;
		local result = Core.ShareCodeFromStore(source, buckets.revision, ticked);
		if (result == nil) then
			return;
		end
		if (result.reason ~= nil) then
			Core.DisplayMessage(ShareReasonText(result.reason), 1, 0, 0);
			return;
		end
		local node = Open(model, result.code, "EXPORT_COPY_TITLE", nil);
		node.holdsShareCode = true;
		node.source = source;
		node.revision = buckets.revision;
		node.ticked = ticked;
	end),
	-- The row menu's "View macro text", named by its row id. A row the pick no longer has, or one that is no
	-- Custom Macro (the item is grey there), opens nothing.
	OpenStorageMacroText = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: OpenStorageMacroText with " .. tostring(command.row) .. ", which is no row", 0);
		end
		if (not StorageDetail.MenuCommandIsCurrent(model, command, StorageDetail.IsCurrent)) then
			return;
		end
		local copy = StorageDetail.CopyOfRow(model, command.row);
		if (copy ~= nil and StorageDetail.HasMacroText(copy)) then
			Open(model, copy.value, "STORAGE_MACRO_TEXT_TITLE", "STORAGE_MACRO_TEXT_NOT_SAVED");
		end
	end),
	-- [Add to...]'s "View macro conditional", named by its row id: shown as a macro's text is. A row the pick no longer
	-- has, or one with no expression to show (the item is grey there), opens nothing.
	OpenStorageSwitchExpr = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: OpenStorageSwitchExpr with " .. tostring(command.row) .. ", which is no row", 0);
		end
		local StorageSwitches = DebindUI.StorageSwitches;
		if (not StorageDetail.MenuCommandIsCurrent(model, command, StorageSwitches.IsCurrent)) then
			return;
		end
		local row = model.storageSwitches(model).byRow[command.row];
		local expr = row and StorageSwitches.ExpressionOf(row);
		if (expr ~= nil) then
			Open(model, expr, "STORAGE_SWITCH_EXPR_TITLE", "STORAGE_MACRO_TEXT_NOT_SAVED");
		end
	end),
	-- [Close], and ESC in the box.
	CloseStorageCopy = DebindUI.Store.Intent(StorageCopy.Close),
};
