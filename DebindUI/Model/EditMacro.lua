local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that edits one custom macro's body, name and icon, or a conversion to one. It holds no
-- target: it stands over the selection, which closes it whenever the set changes
-- (Overview.ChangeSelection), so while it is up its target is the one pick (EditMacro.Target). What it
-- holds is the reader's draft. **Only [Save] writes**; every other way out (ESC, [Cancel], a selection
-- change, the main window going, another window opening) drops the draft, so a close never needs to know
-- which action it stood over. Saving on close, as the client's own macro window does, was tried by us in
-- 4.2 and caused several problems in the window (owner, 2026-12-31).
local EditMacro = {};
DebindUI.EditMacro = EditMacro;

EditMacro.declaration = {
	-- "body", "nameIcon", or nil when the window is closed.
	view = NONE,
	-- Who opened it: "main" (a menu row on the selection) or "catalog" ([New Custom Macro], which stands over
	-- no selection). Read by the catalog's Close, so that it closes the window it opened and no other.
	owner = NONE,
	-- The draft: the body as typed, and the name and icon [Okay] of the nameIcon view took.
	body = NONE,
	draftName = NONE,
	draftIcon = NONE,
	-- The nameIcon view's own edits, kept apart from the draft until [Okay], and which icons its list
	-- holds: "all", "spell" or "item".
	name = NONE,
	icon = NONE,
	iconFilter = NONE,
	-- What the window opened on: { body, name, icon }. [Save] writes only what the reader changed from
	-- this, so a write made elsewhere while the window was up is not overwritten by a field nobody
	-- typed in.
	base = NONE,
	-- Set while the window stands over a conversion: { type, value }, the type and value of the action it
	-- was made from. [Save] writes the whole draft as the entry; nothing is written before.
	convert = NONE,
	-- Set while the window makes a macro that does not exist yet: the layer [Save] makes it in. Nothing is
	-- written before [Save], so cancelling it leaves nothing behind (section 5 of the opening-and-closing
	-- document, which differs from v1, where the name and icon [Okay] made the action).
	newIn = NONE,
};

function EditMacro.IsOpen(model)
	return model.state.editMacro.view ~= nil;
end

-- Every field with the view, so that no draft outlives the window it was typed in.
local function Clear(node)
	node.view = nil;
	node.owner = nil;
	node.body = nil;
	node.draftName = nil;
	node.draftIcon = nil;
	node.name = nil;
	node.icon = nil;
	node.iconFilter = nil;
	node.base = nil;
	node.convert = nil;
	node.newIn = nil;
end

-- The one pick, or nil.
function EditMacro.Target(model)
	local target, count = nil, 0;
	for item in model.state.overview.selection.set:Enumerate() do
		target = item;
		count = count + 1;
	end
	return count == 1 and target or nil;
end

-- Whether `target` is still what the window was opened on: a custom macro, or, over a conversion, the
-- action it was made from, as it was. A write elsewhere that changed either leaves nothing to save into.
local function StandsOver(model, convert, target)
	if (target == nil or not model.exists(target)) then
		return false;
	end
	if (convert ~= nil) then
		return target.type == convert.type and target.value == convert.value;
	end
	return target.type == DebindUI.Core.Constants.MACROTEXT;
end

-- The window goes and the draft with it; nothing is written.
function EditMacro.Close(model)
	Clear(model.state.editMacro);
end

-- Whether the window stands over the selection, which closes it when the set of picks becomes another one
-- (Overview.ChangeSelection). A window that makes a new macro stands over nothing: the picks have no part
-- in it, and the reader adds from the catalog beside it with the selection moving each time.
function EditMacro.StandsOverSelection(model)
	return EditMacro.IsOpen(model) and model.state.editMacro.newIn == nil;
end

-- What it does when the picks become another set: goes, and its draft with it.
function EditMacro.LeaveSelection(model)
	EditMacro.Close(model);
end

-- A write elsewhere left the pick other than what the window was opened on (or the window stands over no
-- single pick): there is nothing to save the draft into. A window making a new macro has no pick to be
-- stale against.
function EditMacro.CloseIfStale(model)
	local node = model.state.editMacro;
	if (EditMacro.StandsOverSelection(model) and not StandsOver(model, node.convert, EditMacro.Target(model))) then
		Clear(node);
	end
end

-- [Cancel] of the nameIcon view, and ESC over it: the view's edits are dropped, the draft stays.
local function ShowBody(node)
	node.view = "body";
	node.name = nil;
	node.icon = nil;
	node.iconFilter = nil;
end

-- Whether the nameIcon view is the first thing a new macro shows: no name taken yet, so there is no body view
-- behind it to go back to and leaving it is leaving the window.
local function IsFirstView(node)
	return node.newIn ~= nil and node.draftName == "";
end

-- What ESC does to this window: the nameIcon view goes back to the body (a new macro's first view has none
-- and closes), the body view closes the window.
function EditMacro.Escape(model)
	local node = model.state.editMacro;
	if (node.view == "nameIcon" and not IsFirstView(node)) then
		ShowBody(node);
	else
		EditMacro.Close(model);
	end
end

-- The draft as the one entry the core takes. No check on the body: the core limits a custom macro's body
-- nowhere and any string passes the stored-shape check, so the write cannot raise on what was typed. The
-- box's own limit (SetMaxLetters) is the only bound.
local function EntryOf(node)
	local name = node.draftName;
	return {
		type = DebindUI.Core.Constants.MACROTEXT,
		value = node.body,
		props = { name = name ~= "" and name or nil, icon = node.draftIcon },
	};
end

-- What [Save] would write now, or nil for nothing: { entry, layer } for a macro to be made, { entry, copy } for
-- one written over. [Save] and the balloon that says the changes are not saved (View's `unsaved`) both ask
-- this, so neither can say what the other does not do.
--
-- A new macro and a conversion are written whole, with nothing typed as well: the macro is not made and the
-- action not converted until then. An edit writes the fields the reader changed from what the window opened on
-- and leaves the rest as the macro holds them now, so a window the reader never typed in does not put its old
-- text over a newer one.
local function PendingWrite(model)
	local node = model.state.editMacro;
	if (node.view ~= "body") then
		return nil;
	end
	local entry = EntryOf(node);
	if (node.newIn ~= nil) then
		return { entry = entry, layer = node.newIn };
	end
	local target = EditMacro.Target(model);
	if (not StandsOver(model, node.convert, target)) then
		return nil;
	end
	if (node.convert == nil) then
		local base = node.base;
		local bodyChanged = entry.value ~= base.body;
		local nameChanged = node.draftName ~= base.name;
		local iconChanged = entry.props.icon ~= base.icon;
		if (not (bodyChanged or nameChanged or iconChanged)) then
			return nil;
		end
		if (not bodyChanged) then
			entry.value = target.value or "";
		end
		if (not nameChanged) then
			entry.props.name = target.name;
		end
		if (not iconChanged) then
			entry.props.icon = target.icon;
		end
	end
	return { entry = entry, copy = target };
end

-- What the window draws: { shown = false } while it is closed. The body view has the draft, and whether [Save]
-- has something to write; the nameIcon view has its own edits of the name and icon.
function EditMacro.View(model)
	local node = model.state.editMacro;
	if (node.view == nil) then
		return { shown = false };
	end
	if (node.view == "nameIcon") then
		-- [Okay] needs a name, as the client's own picker does: a macro with none is nameless in the lists.
		return {
			shown = true,
			view = "nameIcon",
			name = node.name,
			icon = node.icon,
			iconFilter = node.iconFilter,
			canOkay = node.name ~= "",
			owner = node.owner,
		};
	end
	-- A name can be nil: Convert stores none for a name that did not resolve, and the written macro draws
	-- the same blank (NameAndIconForAction answers the stored name of a macro text).
	return { shown = true, view = "body", name = node.draftName, icon = node.draftIcon, body = node.body,
		owner = node.owner, unsaved = PendingWrite(model) ~= nil };
end

-- A `"` in a name would end the string the macro is written as.
local function NameOf(text)
	return (text:gsub('"', ""));
end

local function Open(model, body, name, icon, convert)
	DebindUI.KeyAssign.Close(model);
	DebindUI.Catalog.CloseReplace(model);
	local node = model.state.editMacro;
	node.view = "body";
	node.owner = "main";
	node.newIn = nil;
	node.body = body;
	node.draftName = name or "";
	node.draftIcon = icon;
	node.base = { body = body, name = node.draftName, icon = icon };
	node.convert = convert;
end

EditMacro.handlers = {
	-- A menu row asked for the window. It opens over one custom macro and nothing else.
	OpenEditMacro = DebindUI.Store.Intent(function(model)
		if (EditMacro.IsOpen(model)) then
			return;
		end
		local target = EditMacro.Target(model);
		if (not StandsOver(model, nil, target)) then
			return;
		end
		Open(model, target.value or "", target.name, target.icon, nil);
	end),
	-- The convert row asked for the window. Nothing is written: the window opens on the entry the
	-- conversion would make, and [Save] is what writes it.
	OpenConvertMacro = DebindUI.Store.Intent(function(model)
		if (EditMacro.IsOpen(model)) then
			return;
		end
		local target = EditMacro.Target(model);
		if (target == nil or not model.exists(target) or not DebindUI.Core.CanConvertToMacroText(target)) then
			return;
		end
		local entry = DebindUI.Core.MacroTextEntryOf(target);
		if (entry == nil) then
			return;
		end
		Open(model, entry.value, entry.props.name, entry.props.icon, { type = target.type, value = target.value });
	end),
	-- [Cancel]: the draft is dropped and nothing is written.
	CancelEditMacro = DebindUI.Store.Intent(function(model)
		EditMacro.Close(model);
	end),
	-- [Save]: the draft is written, in one write (PendingWrite), and the window goes. A macro that did not exist
	-- becomes the pick, its row shown, as an action added from the catalog does.
	SaveEditMacro = DebindUI.Store.Intent(function(model)
		local node = model.state.editMacro;
		if (node.view ~= "body") then
			return;
		end
		local write = PendingWrite(model);
		Clear(node);
		if (write == nil) then
			return;
		end
		if (write.copy ~= nil) then
			DebindUI.Core.ReplaceActions({ { copy = write.copy, entry = write.entry } });
			return;
		end
		local overview = model.state.overview;
		local copy = DebindUI.Core.CreateAction(write.entry, write.layer, nil);
		if (write.layer ~= overview.layer) then
			DebindUI.Overview.SetLayer(overview, write.layer);
		end
		DebindUI.Overview.PickActions(model, { copy }, "layerList");
	end),
	-- The text the box holds, as typed.
	EditMacroBody = DebindUI.Store.Intent(function(model, command)
		if (type(command.text) ~= "string") then
			error("DebindUI: EditMacroBody with " .. tostring(command.text) .. ", which is no text", 0);
		end
		local node = model.state.editMacro;
		if (node.view == "body") then
			node.body = command.text;
		end
	end),
	-- [Change] beside the name and icon.
	ChangeEditMacroNameIcon = DebindUI.Store.Intent(function(model)
		local node = model.state.editMacro;
		if (node.view ~= "body") then
			return;
		end
		node.view = "nameIcon";
		node.name = node.draftName;
		node.icon = node.draftIcon;
		node.iconFilter = "all";
	end),
	-- The dropdown over the grid: which icons the list holds.
	EditMacroIconFilter = DebindUI.Store.Intent(function(model, command)
		if (command.filter ~= "all" and command.filter ~= "spell" and command.filter ~= "item") then
			error("DebindUI: EditMacroIconFilter with " .. tostring(command.filter) .. ", which is no filter", 0);
		end
		local node = model.state.editMacro;
		if (node.view == "nameIcon") then
			node.iconFilter = command.filter;
		end
	end),
	EditMacroName = DebindUI.Store.Intent(function(model, command)
		if (type(command.text) ~= "string") then
			error("DebindUI: EditMacroName with " .. tostring(command.text) .. ", which is no text", 0);
		end
		local node = model.state.editMacro;
		if (node.view == "nameIcon") then
			node.name = NameOf(command.text);
		end
	end),
	EditMacroIcon = DebindUI.Store.Intent(function(model, command)
		local node = model.state.editMacro;
		if (node.view == "nameIcon") then
			node.icon = command.icon;
		end
	end),
	-- [Okay]: the name and the icon go into the draft, which [Save] writes.
	OkayEditMacroNameIcon = DebindUI.Store.Intent(function(model)
		local node = model.state.editMacro;
		if (node.view ~= "nameIcon" or node.name == "") then
			return;
		end
		node.draftName = node.name;
		node.draftIcon = node.icon;
		ShowBody(node);
	end),
	-- [Cancel] of the nameIcon view: back to the body, or out of the window for the first view of a new macro.
	CancelEditMacroNameIcon = DebindUI.Store.Intent(function(model)
		local node = model.state.editMacro;
		if (node.view ~= "nameIcon") then
			return;
		end
		if (IsFirstView(node)) then
			Clear(node);
		else
			ShowBody(node);
		end
	end),
	-- [New Custom Macro] of the catalog, with the layer its right click picked or none for the layer on
	-- screen. The window opens on the name and icon of a macro that is not made until [Save]. The one a
	-- new macro already has open is kept as it is; any other window of this kind is replaced, since the
	-- draft of a window is dropped by whatever opens beside it (opening the key assign window does the same).
	OpenNewMacro = DebindUI.Store.Intent(function(model, command)
		-- The button is lit only while the catalog adds: replacing stands over the picks, which this window does not.
		if (model.state.catalog.mode ~= "add") then
			return;
		end
		local node = model.state.editMacro;
		if (node.newIn ~= nil) then
			return;
		end
		DebindUI.KeyAssign.Close(model);
		Clear(node);
		node.view = "nameIcon";
		node.owner = "catalog";
		node.newIn = command.layerID or model.state.overview.layer;
		node.body = "";
		node.draftName = "";
		node.name = "";
		node.iconFilter = "all";
		node.base = { body = "", name = "", icon = nil };
	end),
};
