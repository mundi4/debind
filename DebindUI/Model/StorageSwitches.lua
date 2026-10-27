local _, DebindUI = ...;

local ItemList = DebindUI.ItemList;
local Storage = DebindUI.Storage;
local StorageDetail = DebindUI.StorageDetail;

-- The Switches side of the Storage panel's right column (`importing-switches-row-by-row.md` 2-1): every switch row
-- of the pick, under a header per switch, each written by its [Add to...] on the layer of this character the reader
-- picks. The rows are the core's records (Core.GetStoreSwitchSources), and the write is the core's
-- (Core.ImportSwitchRowFromStore).
local StorageSwitches = {};
DebindUI.StorageSwitches = StorageSwitches;

-- The two tabs over the right column, left to right: the key `previewTab` holds and the L key of the tab's name.
StorageSwitches.TABS = {
	{ key = "actions", title = "STORAGE_TAB_ACTIONS" },
	{ key = "switches", title = "STORAGE_TAB_SWITCHES" },
};

local function IsTab(key)
	for _, tab in ipairs(StorageSwitches.TABS) do
		if (tab.key == key) then
			return true;
		end
	end
	return false;
end

-- Why the Switches tab cannot be had for the pick, nil where it can: another addon's data carries no switches.
function StorageSwitches.TabReason(model)
	if (StorageDetail.IsForeign(model, Storage.Picked(model))) then
		return DebindUI.Core.L["STORAGE_SWITCHES_FOREIGN"];
	end
	return nil;
end

-- The tab the column stands on: the Actions tab while the Switches tab cannot be had, else the reader's. **The
-- reader's choice is left as it is**, as the grouping is (StorageDetail.ViewOf), so the next snapshot picked opens on
-- it again.
function StorageSwitches.TabOf(model)
	if (StorageSwitches.TabReason(model) ~= nil) then
		return "actions";
	end
	return model.state.storage.previewTab;
end

-- The pick's switches: `{ source, reason, revision, items, byName, byRow }`, the core's records with somebody else's
-- text made plain, a row as the frame draws it. `byRow` finds a row by its id, the item it stands in the list under.
StorageSwitches.switchesSource = {
	name = "storageSwitches",
	profile = false,
	inputs = Storage.SourceInputs,
	build = function(model)
		local source = Storage.Picked(model);
		if (source == nil) then
			return {};
		end
		local answer, reason = DebindUI.Core.GetStoreSwitchSources(source);
		if (not answer) then
			return { source = source, reason = reason };
		end
		local byName, byRow = {}, {};
		for _, item in ipairs(answer.items) do
			byName[item.name] = item;
			for _, row in ipairs(item.rows) do
				row.ownerName, row.ownerRealm, row.ownerKey = Storage.PlainCharacter(row.ownerName, row.ownerRealm, row.ownerKey);
				byRow[row.id] = row;
			end
		end
		return { source = source, revision = answer.revision, items = answer.items, byName = byName, byRow = byRow };
	end,
};

-- The rows that stand: a header per switch, and under an open one its rows. A folded header is given one item, which
-- no row is drawn for (ItemList's `folded`).
StorageSwitches.listSource = {
	name = "storageSwitchList",
	profile = false,
	inputs = function(model)
		return model.storageSwitches(model), model.state.storage.switchFoldRevision;
	end,
	build = function(model, previous)
		local folds = model.state.storage.collapsedSwitches;
		local groups = {};
		for _, item in ipairs(model.storageSwitches(model).items or {}) do
			local items = {};
			local folded = folds:Has(item.name);
			if (folded) then
				items[1] = item.name .. "#folded";
			else
				for i, row in ipairs(item.rows) do
					items[i] = row.id;
				end
			end
			groups[#groups + 1] = { id = item.name, items = items, folded = folded };
		end
		return ItemList.Build(previous, groups);
	end,
};

-- `isNew` is a switch this profile lacks, which any row's [Add to...] makes. Asked of the core at every draw: the
-- profile's fact draws again, and a snapshot's rows are not built again for it.
function StorageSwitches.HeaderView(model, elementData)
	return {
		kind = "header",
		name = elementData.group,
		isNew = DebindUI.Core.ResolveSwitchDefinition(elementData.group) == nil,
		collapsed = model.state.storage.collapsedSwitches:Has(elementData.group),
	};
end

local EMPTY_BUILT = ItemList.Build(nil, {});

-- The Switches face of the column: the list, or what it says in place of rows (nothing picked, an entry that cannot
-- be read, nothing that uses a switch).
function StorageSwitches.View(model)
	local L = DebindUI.Core.L;
	local switches = model.storageSwitches(model, true);
	local view = { list = { built = EMPTY_BUILT, Row = function() end } };
	if (switches.source == nil) then
		view.emptyText = L["STORAGE_NOTHING_PICKED"];
		return view;
	elseif (switches.reason ~= nil) then
		view.emptyText = StorageDetail.ReasonText(switches.reason);
		return view;
	elseif (#switches.items == 0) then
		view.emptyText = L["STORAGE_SWITCHES_EMPTY"];
		return view;
	end
	view.list = {
		built = model.storageSwitchList(model, true),
		Row = function(elementData)
			if (elementData.kind == "header") then
				return StorageSwitches.HeaderView(model, elementData);
			end
			return switches.byRow[elementData.item];
		end,
		menuRequest = model.state.storage.switchMenuRequest,
		-- Asked when the menu opens, of the model as it stands then.
		Menu = function(request)
			return StorageSwitches.RowMenu(model, request);
		end,
	};
	return view;
end

-- Whether what was made of the pick `source` at `revision` still stands over the column: a row id names its row only
-- then. The Actions tab's test (StorageDetail.IsCurrent) reads that tab's headers, which this tab does not build.
function StorageSwitches.IsCurrent(model, source, revision)
	return Storage.Picked(model) == source and model.storageSwitches(model).revision == revision;
end

-- A press on [Add to...] names its row by an id, which names that row only in the pick and at the revision it was
-- made at. Asked by StorageDetail.CloseStale, the one place what stands over the pick is closed.
function StorageSwitches.ForgetStaleMenu(model)
	local node = model.state.storage;
	local request = node.switchMenuRequest;
	if (request ~= nil and not StorageSwitches.IsCurrent(model, request.source, request.revision)) then
		node.switchMenuRequest = nil;
	end
end

-- A row's expression where its answer is the expression one, else nil: under another answer the words decide nothing.
function StorageSwitches.ExpressionOf(row)
	if (row.mode == DebindUI.Core.Constants.SWITCH_MODES.EXPR and type(row.expr) == "string") then
		return row.expr;
	end
	return nil;
end

-- Whether a layer holding `mode, resetValue, expr` (Core.GetSwitchAnswerAt's answer) holds what `row` says. **Each
-- field is compared only under the answer that reads it**: resetValue under the manual one, expr under the expression
-- one. Choosing another answer leaves both behind on a layer's row (Core.SetSwitchAnswer), where they decide nothing;
-- compared anyway, a layer that does what the row says would be offered as a change.
local function Holds(row, mode, resetValue, expr)
	local modes = DebindUI.Core.Constants.SWITCH_MODES;
	if (mode == nil or (row.mode or DebindUI.Core.SWITCH_DEFAULT_MODE) ~= mode) then
		return false;
	elseif (mode == modes.MANUAL) then
		return row.resetValue == resetValue;
	end
	return mode ~= modes.EXPR or row.expr == expr;
end

-- Whether the pick holds the General row of switch `name`, which making that switch writes.
local function HoldsRoot(switches, name)
	for _, row in ipairs(switches.byName[name].rows) do
		if (row.scope == "general") then
			return true;
		end
	end
	return false;
end

-- What [Add to...] offers on a row, asked as it opens: every layer a row can be written at (Switches.WritableLayers,
-- the Switches panel's order and names), as `{ layerID, tab, side, winner, same, alsoRoot, command }`, then the row's
-- macro conditional as `{ reason, command }`, grey with the reason on a row that has none.
--
-- **`same` is judged layer by layer, by value** (owner, `importing-switches-row-by-row.md` 2-2), and never by whose
-- cell the row came from: this character's own cell may have moved since the snapshot, and another's may hold what
-- mine does now. For a switch this profile lacks no layer is the same and none is blue, since none decides it, and
-- `alsoRoot` marks every layer but the root where the pick holds the switch's General row, which making it writes too
-- (2-3). Each command carries the request's source and revision, and acts only while they are current.
function StorageSwitches.RowMenu(model, request)
	local switches = model.storageSwitches(model);
	local row = switches.byRow[request.key];
	local Switches = DebindUI.Switches;
	local name = row.name;
	local exists = DebindUI.Core.ResolveSwitchDefinition(name) ~= nil;
	local places = Switches.WritableLayers();
	local winner = exists and Switches.WinningLayerID(name, places) or nil;
	local withRoot = not exists and HoldsRoot(switches, name);
	local function Command(type, fields)
		fields.type, fields.row, fields.source, fields.revision = type, request.key, request.source, request.revision;
		return fields;
	end
	local layers = {};
	for i, place in ipairs(places) do
		layers[i] = {
			layerID = place.layerID,
			tab = place.tab,
			side = place.side,
			winner = place.layerID == winner,
			same = exists and Holds(row, Switches.AnswerAt(name, place.layerID, place.key)),
			alsoRoot = withRoot and not place.root,
			command = Command("AddStoreSwitchRow", { layer = place.layerID }),
		};
	end
	return {
		layers = layers,
		viewExpr = { reason = StorageSwitches.ExpressionOf(row) == nil and DebindUI.Core.L["STORAGE_MENU_NOT_EXPR"] or nil,
			command = Command("OpenStorageSwitchExpr", {}) },
	};
end

local function WritablePlace(layerID)
	for _, place in ipairs(DebindUI.Switches.WritableLayers()) do
		if (place.layerID == layerID) then
			return place;
		end
	end
	return nil;
end

-- The line in chat after a row is written: the switch, the layer, and General as well where the switch was made with
-- the pick's General row.
local function SayWritten(name, place, result)
	local Core, LayerNames = DebindUI.Core, DebindUI.LayerNames;
	local L = Core.L;
	local label = LayerNames.LayerLabel(place.tab, place.side);
	if (result.withRoot) then
		Core.DisplayMessage(string.format(L["STORAGE_SWITCH_MADE_WITH_ROOT"], name, LayerNames.LayerLabel(1, 1), label));
	elseif (result.made) then
		Core.DisplayMessage(string.format(L["STORAGE_SWITCH_MADE"], name, label));
	else
		Core.DisplayMessage(string.format(L["STORAGE_SWITCH_SET"], name, label));
	end
end

-- The strip over the column: shown while something is picked, on the tab the column stands on, the Switches tab grey
-- with its reason where it cannot be had.
function StorageSwitches.TabsView(model)
	return {
		shown = Storage.Picked(model) ~= nil,
		tab = StorageSwitches.TabOf(model),
		switchesReason = StorageSwitches.TabReason(model),
	};
end

-- The pick changed: every switch open, as v1 started a pick. The tab stays.
function StorageSwitches.Restart(model)
	local node = model.state.storage;
	node.collapsedSwitches:Clear();
	node.switchFoldRevision = node.switchFoldRevision + 1;
end

StorageSwitches.handlers = {
	-- The strip over the column. A switch of tab moves no tick and no pick, so nothing that stands over them is
	-- closed. The Switches tab is not taken while it cannot be had: the strip greys it, and a press that reached
	-- here anyway would be left standing on a tab the column does not show.
	PickStoragePreviewTab = DebindUI.Store.Intent(function(model, command)
		if (not IsTab(command.tab)) then
			error("DebindUI: PickStoragePreviewTab with " .. tostring(command.tab) .. ", which is no tab", 0);
		end
		if (command.tab == "switches" and StorageSwitches.TabReason(model) ~= nil) then
			return;
		end
		model.state.storage.previewTab = command.tab;
	end),
	-- A press on a switch's header: it opens or folds. A name the pick no longer has is let go, as a press on an
	-- action gone is.
	ToggleStorageSwitchFold = DebindUI.Store.Intent(function(model, command)
		if (type(command.name) ~= "string") then
			error("DebindUI: ToggleStorageSwitchFold with " .. tostring(command.name) .. ", which is no switch", 0);
		end
		if ((model.storageSwitches(model).byName or {})[command.name] == nil) then
			return;
		end
		local node = model.state.storage;
		if (node.collapsedSwitches:Has(command.name)) then
			node.collapsedSwitches:Remove(command.name);
		else
			node.collapsedSwitches:Add(command.name);
		end
		node.switchFoldRevision = node.switchFoldRevision + 1;
	end),
	-- [Add to...] on a row, named by its id. A row the column no longer stands asks for no menu.
	RequestStorageSwitchMenu = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: RequestStorageSwitchMenu with " .. tostring(command.row) .. ", which is no row", 0);
		end
		local switches = model.storageSwitches(model);
		if ((switches.byRow or {})[command.row] ~= nil) then
			model.state.storage.switchMenuRequest = { kind = "item", key = command.row, source = switches.source,
				revision = switches.revision };
		end
	end),
	-- A layer of [Add to...]: the row written there by the core, which reads the row again and ends in ProfileWritten,
	-- so what the column and the menu say next is the profile fact's.
	--
	-- **A layer the menu never offers is its defect, and asked before the revision**: the layers it offers are the same
	-- for the whole session, so a stale command names one of them too. How many specialization layers a character has
	-- is read once, as Debind loads (Core.CharacterSpecLayers), a specialization change moves only their order, and a
	-- character layer's key is made of the GUID, which is set at ADDON_LOADED.
	--
	-- **Nil from the core says nothing, on purpose**, as a stale command does: it comes of a write in the same flush
	-- that moved the revision, every layer offered having a key.
	AddStoreSwitchRow = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: AddStoreSwitchRow with " .. tostring(command.row) .. ", which is no row", 0);
		end
		local place = WritablePlace(command.layer);
		if (place == nil) then
			error("DebindUI: AddStoreSwitchRow to " .. tostring(command.layer) .. ", which is no layer a row is written at", 0);
		end
		if (not StorageDetail.MenuCommandIsCurrent(model, command, StorageSwitches.IsCurrent)) then
			return;
		end
		local switches = model.storageSwitches(model);
		local row = switches.byRow[command.row];
		if (row == nil) then
			return;
		end
		local result = DebindUI.Core.ImportSwitchRowFromStore(switches.source, switches.revision, command.row, command.layer);
		if (result ~= nil) then
			SayWritten(row.name, place, result);
		end
	end),
};
