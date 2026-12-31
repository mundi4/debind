local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that holds text to copy with Ctrl-C: a share code of the ticked actions, a Custom Macro's text, or a
-- switch row's macro conditional. Before a share code that would leave Switches of the source out, the question of
-- which of them to send along stands instead, in a window of its own (Frames/StorageCopy.lua). **One node holds
-- both**, so that opening one takes the other down and whatever closes one closes the other.
-- **Only a share code is made from the pick**, so only a share code and the question before it go when another row
-- is picked, when the ticks that count (StorageDetail.TickedKeys) are not the ones it was made of, and when the
-- revision it was made at is not current. The last is what catches an action moved or rekeyed in the Overview, whose
-- copy, the tick, stays the same: a code copied later as if current goes to somebody else and cannot be taken back,
-- and closing costs a press. It is also what keeps the question from naming a Switch the source no longer holds,
-- which the core raises over. A snapshot's revision is the store's, so a write to another snapshot closes it too
-- (`inputs.store` does not say which entry moved). A macro's text and a conditional stay. All go with the main
-- window, and none with the panel. It stands apart from the name, paste and add windows, which close each other.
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
	-- A share code's, and the question's before it: the source, the revision and the ticks it is made of.
	ofTicks = false,
	source = NONE,
	revision = NONE,
	ticked = NONE,
	-- The question's: the names the code would leave out, as the core answered them; nil while the node holds text.
	switches = NONE,
	-- The names of `switches` the reader ticked to send along.
	chosen = State.Set(),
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
	node.ofTicks = false;
	node.source = nil;
	node.revision = nil;
	node.ticked = nil;
	node.switches = nil;
	node.chosen:Clear();
end

-- Closes a share code, or the question before one, that is no longer the pick's, the revision's and the ticks' it
-- was made of. Asked by StorageDetail.CloseStale.
function StorageCopy.CloseIfStale(model)
	local node = model.state.copy;
	if (not node.ofTicks) then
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

-- What the copy window draws: { shown = false } while it is closed, or the question stands.
function StorageCopy.View(model)
	local node = model.state.copy;
	if (node.opened == nil or node.switches ~= nil) then
		return { shown = false };
	end
	local L = DebindUI.Core.L;
	return { shown = true, opened = node.opened, text = node.text, title = L[node.title],
		note = node.note ~= nil and L[node.note] or nil };
end

-- What the question's window draws: { shown = false } unless the question stands.
function StorageCopy.SwitchesView(model)
	local node = model.state.copy;
	if (node.switches == nil) then
		return { shown = false };
	end
	local rows = {};
	for i, name in ipairs(node.switches) do
		rows[i] = { label = DebindUI.Core.PlainSwitchName(name), on = node.chosen:Has(name) };
	end
	return { shown = true, opened = node.opened, rows = rows };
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

local function OfTicks(node, source, revision, ticked)
	node.ofTicks = true;
	node.source = source;
	node.revision = revision;
	node.ticked = ticked;
end

-- Makes the code and puts it up to copy. A revision the core has moved past answers nil and changes nothing: the
-- fact that moved it closes what is stale. A code that cannot be made is said in chat, and takes the question
-- down, since answering it again would say the same.
local function MakeShareCode(model, source, revision, ticked, switches)
	local Core = DebindUI.Core;
	local result = Core.ShareCodeFromStore(source, revision, ticked, switches);
	if (result == nil) then
		return;
	end
	if (result.reason ~= nil) then
		if (model.state.copy.switches ~= nil) then
			StorageCopy.Close(model);
		end
		Core.DisplayMessage(ShareReasonText(result.reason), 1, 0, 0);
		return;
	end
	OfTicks(Open(model, result.code, "EXPORT_COPY_TITLE", nil), source, revision, ticked);
end

StorageCopy.handlers = {
	-- [Create share code]. Made of the ticks that count now; with none, or for a revision the core has moved past
	-- (the fact that moved it rebuilds the column), nothing is made. Where the code would leave Switches out, the
	-- question stands first.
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
		local unused = DebindUI.Core.GetStoreUnusedSwitches(source, buckets.revision, ticked);
		if (unused == nil) then
			return;
		end
		if (#unused == 0) then
			MakeShareCode(model, source, buckets.revision, ticked);
			return;
		end
		local node = Open(model);
		node.switches = unused;
		OfTicks(node, source, buckets.revision, ticked);
	end),
	-- A box of the question, named by its place in the list.
	SetStorageCopySwitch = DebindUI.Store.Intent(function(model, command)
		if (type(command.index) ~= "number" or type(command.on) ~= "boolean") then
			error("DebindUI: SetStorageCopySwitch with " .. tostring(command.index) .. ", " .. tostring(command.on), 0);
		end
		local node = model.state.copy;
		if (node.switches == nil) then
			return;
		end
		local name = node.switches[command.index];
		if (name == nil) then
			error("DebindUI: SetStorageCopySwitch with " .. command.index .. ", which is no box of the question", 0);
		end
		if (command.on) then
			node.chosen:Add(name);
		else
			node.chosen:Remove(name);
		end
	end),
	-- The question's [Create share code]. The ticks and the revision are the ones it was asked over.
	CreateStoreShareCodeWithSwitches = DebindUI.Store.Intent(function(model)
		local node = model.state.copy;
		if (node.switches == nil) then
			return;
		end
		local picked = {};
		for _, name in ipairs(node.switches) do
			if (node.chosen:Has(name)) then
				picked[#picked + 1] = name;
			end
		end
		MakeShareCode(model, node.source, node.revision, node.ticked, picked);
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
	-- [Add...]'s "View macro conditional", named by its row id: shown as a macro's text is. A row the pick no longer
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
	-- [Close], ESC in the box, and the question's [Cancel].
	CloseStorageCopy = DebindUI.Store.Intent(StorageCopy.Close),
};
