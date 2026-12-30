local _, DebindUI = ...;

local ItemList = DebindUI.ItemList;
local Storage = DebindUI.Storage;
local StorageDetail = DebindUI.StorageDetail;

-- The Switches side of the Storage panel's right column (`importing-switches-row-by-row.md` 2-1): every switch row
-- of the pick, under a header per switch. A switch this profile lacks is brought whole by its header's button, after a
-- question made of the core's plan (Core.GetStoreSwitchPlan, Core.ImportSwitchFromStore); one it has takes a row at a
-- time, by the row's [Add to...] on the layer of this character the reader picks (Core.ImportSwitchRowFromStore). The
-- rows are the core's records (Core.GetStoreSwitchSources).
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

-- `isNew` is a switch this profile lacks. Asked of the core at every draw: the profile's fact draws again, and a
-- snapshot's rows are not built again for it.
function StorageSwitches.HeaderView(model, elementData)
	return {
		kind = "header",
		name = elementData.group,
		isNew = DebindUI.Core.ResolveSwitchDefinition(elementData.group) == nil,
		collapsed = model.state.storage.collapsedSwitches:Has(elementData.group),
	};
end

-- A row as it is drawn: the core's record, and `held` for one this profile holds alike at the address it came from.
-- Asked at every draw, as `isNew` is. **No row of the live one is marked**: each is the profile's own, so all would be.
local function RowView(switches, id)
	local row = {};
	for field, value in pairs(switches.byRow[id]) do
		row[field] = value;
	end
	row.held = switches.source ~= Storage.LIVE and DebindUI.Core.HoldsStoreSwitchRow(row);
	return row;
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
			return RowView(switches, elementData.item);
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
-- made at; the question over a whole switch shows a plan of that pick at that revision. Asked by
-- StorageDetail.CloseStale, the one place what stands over the pick is closed.
--
-- **A write to the profile does not close the question**: a snapshot's revision does not move by one, and the answer
-- is where it is found (AddWhole).
function StorageSwitches.CloseStale(model)
	local node = model.state.storage;
	local request = node.switchMenuRequest;
	if (request ~= nil and not StorageSwitches.IsCurrent(model, request.source, request.revision)) then
		node.switchMenuRequest = nil;
	end
	local popup = model.state.staticPopup;
	local asked = popup.kind == "addStoreSwitch" and popup.switchPlan;
	if (asked and not StorageSwitches.IsCurrent(model, asked.source, asked.plan.revision)) then
		DebindUI.StaticPopup.Close(model);
	end
end

-- Asks whether to bring the switch `name` of `source` whole, over the core's plan of it. A switch this profile has
-- meanwhile and a stale `revision` ask nothing and say nothing: the column shows both already.
local function AskWhole(model, source, revision, name)
	local plan = DebindUI.Core.GetStoreSwitchPlan(source, revision, name);
	if (plan ~= nil and plan.reason == nil) then
		DebindUI.StaticPopup.Ask(model, "addStoreSwitch",
			{ switchPlan = { source = source, name = name, plan = plan } });
	end
end

-- The yes to that question, `asked` being what it showed. **Only the plan shown is written**: where the source or the
-- profile has moved past it the core writes nothing, and the question is asked again with the plan there is now.
function StorageSwitches.AddWhole(model, asked)
	local Core = DebindUI.Core;
	local plan = asked.plan;
	local result = Core.ImportSwitchFromStore(asked.source, plan.revision, asked.name, plan.profileRevision);
	if (result.reason == "STALE") then
		AskWhole(model, asked.source, plan.revision, asked.name);
	elseif (result.reason == nil) then
		local ActionText = DebindUI.ActionText;
		Core.DisplayMessage(string.format(Core.L["STORAGE_SWITCH_WHOLE_DONE"], ActionText.NameList(result.names),
			ActionText.CountText("switchSettings", result.rows)));
	end
end

-- A row's expression where its answer is the expression one, else nil: under another answer the words decide nothing.
function StorageSwitches.ExpressionOf(row)
	if (row.mode == DebindUI.Core.Constants.SWITCH_MODES.EXPR and type(row.expr) == "string") then
		return row.expr;
	end
	return nil;
end

-- Whether a layer holding `mode, resetValue, expr` (Core.GetSwitchAnswerAt's answer, no mode for a layer with no row)
-- holds what `row` says. The core compares the two, as it does for Core.HoldsStoreSwitchRow, so that this menu and that
-- answer cannot part on one row.
local function Holds(row, mode, resetValue, expr)
	return mode ~= nil and DebindUI.Core.SameSwitchAnswer(row, { mode = mode, resetValue = resetValue, expr = expr });
end

-- What [Add to...] offers on a row, asked as it opens: every layer a row can be written at (Switches.WritableLayers,
-- the Switches panel's order and names), as `{ layerID, tab, side, winner, same, holds, fills, reason, command }`,
-- then the row's macro conditional as `{ reason, command }`, grey with the reason on a row that has none. What a press
-- does to a layer is one of `same` (nothing to write), `holds` (it replaces that answer) and `fills` (no row there).
--
-- **`same` is judged layer by layer, by value** (owner, `importing-switches-row-by-row.md` 2-2), and never by whose
-- cell the row came from: this character's own cell may have moved since the snapshot, and another's may hold what
-- mine does now. For a switch this profile lacks no layer is the same and none is blue, since none decides it, and
-- every layer carries the `reason` it cannot be had: the core writes no one row of such a switch
-- (Core.ImportSwitchRowFromStore). Each command carries the request's source and revision, and acts only while they
-- are current.
function StorageSwitches.RowMenu(model, request)
	local switches = model.storageSwitches(model);
	local row = switches.byRow[request.key];
	local Switches = DebindUI.Switches;
	local name = row.name;
	local exists = DebindUI.Core.ResolveSwitchDefinition(name) ~= nil;
	local places = Switches.WritableLayers();
	local winner = exists and Switches.WinningLayerID(name, places) or nil;
	local reason = not exists and DebindUI.Core.L["STORAGE_SWITCH_ADD_NEEDS_SWITCH"] or nil;
	local function Command(type, fields)
		fields.type, fields.row, fields.source, fields.revision = type, request.key, request.source, request.revision;
		return fields;
	end
	local layers = {};
	for i, place in ipairs(places) do
		local mode, resetValue, expr;
		if (exists) then
			mode, resetValue, expr = Switches.AnswerAt(name, place.layerID, place.key);
		end
		local same = Holds(row, mode, resetValue, expr);
		layers[i] = {
			layerID = place.layerID,
			tab = place.tab,
			side = place.side,
			winner = place.layerID == winner,
			same = same,
			holds = mode ~= nil and not same and { mode = mode, resetValue = resetValue, expr = expr } or nil,
			fills = exists and mode == nil,
			reason = reason,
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

-- The line in chat after a row is written: the switch, the layer, and what the layer held where it held a row
-- (`was`). Nothing undoes the write, so that is what the reader sets it back by.
local function SayWritten(name, place, was)
	local Core = DebindUI.Core;
	local layer = DebindUI.LayerNames.LayerLabel(place.tab, place.side);
	if (was == nil) then
		Core.DisplayMessage(string.format(Core.L["STORAGE_SWITCH_SET"], name, layer));
	else
		Core.DisplayMessage(string.format(Core.L["STORAGE_SWITCH_SET_OVER"], name, layer,
			DebindUI.ActionText.DescribeSwitchRow(was.mode, was.resetValue, was.expr)));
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
	-- The button on the header of a switch this profile lacks. A name the pick no longer has asks nothing.
	RequestStorageSwitchWhole = DebindUI.Store.Intent(function(model, command)
		if (type(command.name) ~= "string") then
			error("DebindUI: RequestStorageSwitchWhole with " .. tostring(command.name) .. ", which is no switch", 0);
		end
		local switches = model.storageSwitches(model);
		if ((switches.byName or {})[command.name] ~= nil) then
			AskWhole(model, switches.source, switches.revision, command.name);
		end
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
	-- that moved the revision, every layer offered having a key. So does the reason it gives for a switch deleted since
	-- the menu opened: the menu greys every layer of a switch this profile lacks.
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
		if (result ~= nil and result.reason == nil) then
			SayWritten(row.name, place, result.was);
		end
	end),
};
