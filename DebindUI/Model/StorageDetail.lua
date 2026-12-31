local _, DebindUI = ...;

local ItemList = DebindUI.ItemList;
local Storage = DebindUI.Storage;

-- The Storage panel's right column: what the pick holds, by header, with a tick on each action. The cells
-- are the core's to read (Core.GetStoreBuckets and the questions beside it, `DebindStorage/Preview.lua`): the
-- model holds headers and row references, and asks for an action's copy only for the rows on screen.
--
-- **A tick is a set of what is ticked**, so that an action that comes in later comes in unticked: the reader
-- who ticked part of an account to hand it on is not handed what they never saw. An action no layer of this
-- session holds is ticked under its row id, whose index holds while the list does (Preview.lua); one a layer
-- holds under its copy, which follows the action through a delete or a move in the Overview. What is new comes
-- in unticked.
local StorageDetail = {};
DebindUI.StorageDetail = StorageDetail;

-- What is said of a share code that could not be read or an add that placed nothing, by the core's reason. A
-- reason that is not here reads as damaged.
local REASON_KEY = {
	NOT_A_STRING = "IMPORT_FAILED_NOT_OURS",
	NOT_A_DEBIND_STRING = "IMPORT_FAILED_NOT_OURS",
	UNSUPPORTED_ENVELOPE = "IMPORT_FAILED_TOO_NEW",
	PAYLOAD_TOO_NEW = "IMPORT_FAILED_TOO_NEW",
	PAYLOAD_TOO_OLD = "IMPORT_FAILED_TOO_OLD",
	BAD_ENCODING = "IMPORT_FAILED_DAMAGED",
	BAD_COMPRESSION = "IMPORT_FAILED_DAMAGED",
	BAD_PAYLOAD = "IMPORT_FAILED_DAMAGED",
	IMPOSSIBLE_PAYLOAD = "IMPORT_FAILED_DAMAGED",
	LIBS_MISSING = "IMPORT_FAILED_LIBS_MISSING",
	-- Only an add answers this one: every ticked action had nowhere to go.
	NOTHING_TO_PLACE = "IMPORT_NOTHING_PLACED",
};

local function ReasonKey(reason)
	return REASON_KEY[reason] or "IMPORT_FAILED_DAMAGED";
end

function StorageDetail.ReasonText(reason)
	return DebindUI.Core.L[ReasonKey(reason)];
end

-- What the column says in place of rows, by the reason the core could not read a stored entry. **A damaged one has a
-- sentence of its own**: the share code's tells the reader to copy it whole and paste it again, and there is no code
-- here to paste. The version reasons hold for both.
function StorageDetail.EntryReasonText(reason)
	local key = ReasonKey(reason);
	return DebindUI.Core.L[key == "IMPORT_FAILED_DAMAGED" and "STORAGE_ENTRY_UNREADABLE" or key];
end

-- The tri-state of a header and of the box over the column.
local STATE_NONE, STATE_SOME, STATE_ALL = "none", "some", "all";
StorageDetail.STATE_NONE, StorageDetail.STATE_SOME, StorageDetail.STATE_ALL = STATE_NONE, STATE_SOME, STATE_ALL;

local function StateOf(ticked, count)
	if (ticked == 0) then
		return STATE_NONE;
	end
	return ticked == count and STATE_ALL or STATE_SOME;
end

StorageDetail.VIEWS = { layer = true, key = true };

-- The grouping the pick forces whatever the reader chose, nil where it forces none: the live row is never grouped
-- by key (`Preview.lua` says why). **The one place a grouping is forced**: ViewOf and SetStorageView ask it.
function StorageDetail.ForcedView(model)
	if (Storage.Picked(model) == Storage.LIVE) then
		return "layer";
	end
	return nil;
end

-- The grouping the column stands in: the forced one, else the reader's choice. The choice is left as it is, so the
-- next snapshot picked is grouped by it again.
function StorageDetail.ViewOf(model)
	return StorageDetail.ForcedView(model) or model.state.storage.view;
end

-- The grouping the reader chose last, read as the window opens, as Overview.LoadSort reads the sort. A value this
-- build does not know (an older or a newer one) is the layer view.
function StorageDetail.LoadView(model)
	local main = DebindUI.GetUIVars().main;
	local saved = main and main.storageView;
	model.state.storage.view = StorageDetail.VIEWS[saved] and saved or "layer";
end

-- The headers of the pick, `{ source, reason, revision, total, buckets, byId }`. The records are the core's
-- with the text made plain. `revision` is what the core's later questions are asked with: it is nil
-- for no pick and for an entry that cannot be read (`reason` says why).
StorageDetail.bucketsSource = {
	name = "storageBuckets",
	profile = false,
	inputs = Storage.SourceInputs,
	build = function(model)
		local source = Storage.Picked(model);
		if (source == nil) then
			return {};
		end
		local preview, reason = DebindUI.Core.GetStoreBuckets(source);
		if (not preview) then
			return { source = source, reason = reason };
		end
		local byId = {};
		for _, bucket in ipairs(preview.buckets) do
			bucket.ownerName, bucket.ownerRealm, bucket.ownerKey = Storage.PlainCharacter(bucket.ownerName, bucket.ownerRealm, bucket.ownerKey);
			byId[bucket.id] = bucket;
		end
		return { source = source, revision = preview.revision, total = preview.total, buckets = preview.buckets, byId = byId };
	end,
};

-- What can be ticked: `{ byBucket = { [id] = { key, ... } }, all = { [key] = id } }`, the keys being the registered
-- copies of the actions a layer holds and the row ids of the rest. Holds a copy of every action the loaded
-- layers have while the live row is picked; the account's other cells are only strings.
StorageDetail.membersSource = {
	name = "storageMembers",
	profile = false,
	inputs = function(model)
		return model.storageBuckets(model);
	end,
	build = function(model)
		local buckets = model.storageBuckets(model);
		local members = { byBucket = {}, all = {} };
		if (buckets.revision == nil) then
			return members;
		end
		local byBucket = DebindUI.Core.GetStoreMembers(buckets.source, buckets.revision);
		for id, keys in pairs(byBucket or {}) do
			members.byBucket[id] = keys;
			for _, key in ipairs(keys) do
				members.all[key] = id;
			end
		end
		return members;
	end,
};

-- The headers of the view on screen (ViewOf): `{ view, headers, byId, members = { [id] = { key, ... } }, headerOf =
-- { [key] = id } }`. In the layer view a header is the core's bucket record; in the key view `{ id, key, count }`,
-- `key` nil for the keyless one. The key view's members are row ids, as a snapshot's are in the layer view, so a
-- tick is one tick in either. The key headers are asked of the core only while the key view is on screen: they
-- read the key of every action.
StorageDetail.groupsSource = {
	name = "storageGroups",
	profile = false,
	inputs = function(model)
		return model.storageBuckets(model), model.storageMembers(model), StorageDetail.ViewOf(model);
	end,
	build = function(model)
		local buckets, members = model.storageBuckets(model), model.storageMembers(model);
		local view = StorageDetail.ViewOf(model);
		if (view == "layer") then
			return { view = view, headers = buckets.buckets or {}, byId = buckets.byId or {}, members = members.byBucket,
				headerOf = members.all };
		end
		local groups = { view = view, headers = {}, byId = {}, members = {}, headerOf = {} };
		if (buckets.revision == nil) then
			return groups;
		end
		-- Nil for a revision the core has moved past: no headers, until the store's fact rebuilds this.
		for _, header in ipairs(DebindUI.Core.GetStoreKeyHeaders(buckets.source, buckets.revision) or {}) do
			local record = { id = header.id, key = header.key, count = header.count };
			groups.headers[#groups.headers + 1] = record;
			groups.byId[header.id] = record;
			groups.members[header.id] = header.members;
			for _, key in ipairs(header.members) do
				groups.headerOf[key] = header.id;
			end
		end
		return groups;
	end,
};

-- How many of each header's members are ticked, for the view on screen: `{ byBucket = { [id] = n }, ticked, total }`.
-- `ticked` and `total` count the pick, whichever way it is grouped.
StorageDetail.tallySource = {
	name = "storageTally",
	profile = false,
	inputs = function(model)
		return model.storageMembers(model), model.storageGroups(model), model.state.storage.tickRevision;
	end,
	build = function(model)
		local members, groups = model.storageMembers(model), model.storageGroups(model);
		local tally = { byBucket = {}, ticked = 0, total = 0 };
		for _, keys in pairs(members.byBucket) do
			tally.total = tally.total + #keys;
		end
		for id in pairs(groups.members) do
			tally.byBucket[id] = 0;
		end
		for _, key in ipairs(StorageDetail.TickedKeys(model)) do
			tally.ticked = tally.ticked + 1;
			-- A member of the pick under no header of the key view is one the core has moved past, as above.
			local id = groups.headerOf[key];
			if (id ~= nil) then
				tally.byBucket[id] = tally.byBucket[id] + 1;
			end
		end
		return tally;
	end,
};

-- The rows that stand: a header each, and under an open one its rows in the order the core gives. A folded
-- header stands for its group and is given one item, which no row is drawn for (ItemList's `folded`), so that
-- the core sorts only what is open. `{ built, rowOf }`: the row reference of a row id.
StorageDetail.detailSource = {
	name = "storageDetail",
	profile = false,
	inputs = function(model)
		return model.storageGroups(model), model.state.storage.foldRevision;
	end,
	build = function(model, previous)
		local buckets, view = model.storageBuckets(model), model.storageGroups(model);
		local Core = DebindUI.Core;
		local RowsOf = view.view == "key" and Core.GetStoreKeyRows or Core.GetStoreBucketRows;
		local folds = model.state.storage.collapsed;
		local groups, rowOf = {}, {};
		for _, header in ipairs(view.headers) do
			local items = {};
			local folded = folds:Has(header.id);
			if (folded) then
				items[1] = header.id .. "#folded";
			else
				-- Nil for a revision the core has moved past: no rows, until the profile's fact rebuilds this.
				for _, row in ipairs(RowsOf(buckets.source, buckets.revision, header.id) or {}) do
					items[#items + 1] = row.id;
					rowOf[row.id] = row;
				end
			end
			groups[#groups + 1] = { id = header.id, items = items, folded = folded };
		end
		return { built = ItemList.Build(previous and previous.built, groups), rowOf = rowOf };
	end,
};

local EMPTY_BUILT = ItemList.Build(nil, {});

-- What the tooltip of a row is asked, by where the row's cell is. A cell a layer of this session holds is this
-- character's: judged as an Overview row is, off-spec when its layer is another specialization's. Any other
-- cell, and every snapshot's, is outside this character's world and is never judged (`offWorld`); what its
-- spells and talents are named for is its own class and specialization.
local function TooltipOptsOf(row, bucket)
	local opts = { instructionKeys = {} };
	if (row.loaded) then
		opts.offSpec = DebindUI.IsSpecOffSpec(row.spec);
		opts.spec = row.spec;
	else
		opts.offWorld = true;
		opts.class = row.class;
		opts.spec = row.spec;
		opts.owner = bucket.ownerKey;
	end
	return opts;
end

-- One row of the column as the frame draws it, from the `detail`, `buckets` and `groups` the list it stands in was
-- built from: a row is drawn when its frame is initialized, which can be after the model has built the next list,
-- and it must find itself in the one it was handed. `copy` is nil for a row the core can no longer answer for
-- (the revision it was listed at is past): the frame draws it empty for the frame it takes the fact to rebuild.
--
-- `bucket` is the layer header the row's cell stands under, in either view. On its right a row of the layer view
-- writes its key (`keyText`) and one of the key view, whose header says the key, its layer (`layerText`, drawn from
-- `bucket`: grouping-the-storage-preview-by-key.md 3).
function StorageDetail.RowView(model, detail, buckets, groups, elementData)
	local row = detail.rowOf[elementData.item];
	local bucket = buckets.byId[row.bucket];
	local copy, registered = DebindUI.Core.GetStoreRowCopy(buckets.source, buckets.revision, row.cell, row.index);
	if (copy == nil) then
		return { kind = "row", id = row.id };
	end
	local Core = DebindUI.Core;
	local name, icon = DebindUI.MacroIcons.NameAndIcon(copy);
	local ticks = model.state.storage.ticks;
	local byKey = groups.view == "key";
	return {
		kind = "row",
		id = row.id,
		action = copy,
		name = name,
		icon = icon,
		keyText = not byKey and (copy.key and Core.GetKeyDisplayText(copy.key) or "") or nil,
		layerText = byKey or nil,
		ticked = ticks:Has(registered and copy or row.id),
		tickKey = registered and copy or row.id,
		bucket = bucket,
		tooltip = TooltipOptsOf(row, bucket),
	};
end

-- A header of the view on screen: a layer header carries its `bucket`, which the frame names; a key header its
-- `keyLabel`, the key as the client writes it or the words for none.
function StorageDetail.HeaderView(model, groups, tally, elementData)
	local header = groups.byId[elementData.group];
	local ticked = tally.byBucket[header.id] or 0;
	local view = {
		kind = "header",
		id = header.id,
		count = header.count,
		ticked = ticked,
		state = StateOf(ticked, header.count),
		collapsed = model.state.storage.collapsed:Has(header.id),
	};
	if (groups.view == "key") then
		local Core = DebindUI.Core;
		view.keyLabel = header.key and Core.GetKeyDisplayText(header.key) or Core.L["OVERVIEW_NO_KEY"];
	else
		view.bucket = header;
	end
	return view;
end

-- Whether the pick `source` is another addon's data: no share code is made of it, and it carries no switches.
function StorageDetail.IsForeign(model, source)
	if (source == nil or source == Storage.LIVE) then
		return false;
	end
	local record = model.storageEntries(model).byId[source];
	return record ~= nil and record.foreign == true;
end

-- Why no share code is made of the pick, first of all reasons: another addon's data never goes out
-- (`ExportPayload`), and ticking something would not change that.
local function ForeignReason(model, source)
	if (not StorageDetail.IsForeign(model, source)) then
		return nil;
	end
	local L = DebindUI.Core.L;
	return string.format(L["STORAGE_COPY_FOREIGN"], L["STORAGE_ADD"]);
end

-- The column: what it says in place of rows (nothing picked, an entry that cannot be read, an entry with
-- nothing in it), the list ListBinder draws, and the box over all of it.
function StorageDetail.View(model)
	local L = DebindUI.Core.L;
	local buckets = model.storageBuckets(model, true);
	local foreign = ForeignReason(model, buckets.source);
	local live = buckets.source == Storage.LIVE;
	local view = {
		list = { built = EMPTY_BUILT, Row = function() end },
		selectAll = { shown = false, state = STATE_NONE, ticked = 0, total = 0 },
		-- The [View] menu: the grouping on screen, and why the key view cannot be picked on the live row.
		grouping = { view = StorageDetail.ViewOf(model),
			keyReason = live and string.format(L["STORAGE_VIEW_KEY_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]) or nil },
		-- [Add to my bindings] and [Create share code]: grey and saying why while nothing is ticked, not hidden.
		add = { enabled = false, reason = L["STORAGE_NOTHING_SELECTED"] },
		share = { enabled = false, reason = foreign or L["STORAGE_NOTHING_SELECTED"] },
	};
	if (buckets.source == nil) then
		view.emptyText = L["STORAGE_NOTHING_PICKED"];
		return view;
	elseif (buckets.reason ~= nil) then
		view.emptyText = StorageDetail.EntryReasonText(buckets.reason);
		return view;
	elseif (buckets.total == 0) then
		view.emptyText = L["EXPORT_EMPTY"];
		return view;
	end
	local tally, detail = model.storageTally(model, true), model.storageDetail(model, true);
	local groups = model.storageGroups(model, true);
	view.list = {
		built = detail.built,
		Row = function(elementData)
			if (elementData.kind == "header") then
				return StorageDetail.HeaderView(model, groups, tally, elementData);
			end
			return StorageDetail.RowView(model, detail, buckets, groups, elementData);
		end,
		menuRequest = model.state.storage.rowMenuRequest,
		-- Asked when the menu opens, of the model as it stands then.
		Menu = function(request)
			return StorageDetail.RowMenu(model, request);
		end,
	};
	view.selectAll = { shown = true, state = StateOf(tally.ticked, tally.total), ticked = tally.ticked, total = tally.total };
	view.add = { enabled = tally.ticked > 0, reason = tally.ticked == 0 and L["STORAGE_NOTHING_SELECTED"] or nil };
	view.share = { enabled = foreign == nil and tally.ticked > 0, reason = foreign or view.add.reason };
	return view;
end

-- The ticks, and the one place they are written (as Storage.SetSelected is for the pick): the keys of `keys`
-- become ticked or not.
function StorageDetail.SetTicked(model, keys, on)
	local node = model.state.storage;
	local changed = false;
	for i = 1, #keys do
		if (node.ticks:Has(keys[i]) ~= on) then
			changed = true;
			if (on) then
				node.ticks:Add(keys[i]);
			else
				node.ticks:Remove(keys[i]);
			end
		end
	end
	if (changed) then
		node.tickRevision = node.tickRevision + 1;
		StorageDetail.CloseStale(model);
	end
end

-- Whether two arrays of ticks hold the same keys.
function StorageDetail.SameTicks(lhs, rhs)
	if (#lhs ~= #rhs) then
		return false;
	end
	local held = {};
	for i = 1, #lhs do
		held[lhs[i]] = true;
	end
	for i = 1, #rhs do
		if (not held[rhs[i]]) then
			return false;
		end
	end
	return true;
end

-- Whether what was made of the pick `source` at `revision` still stands over the column as it is: the pick is that
-- source and the core has not moved past that revision. A row id names its row only then. **The Actions tab's one
-- test of it**, for whatever keeps row ids or text made of them; the Switches tab's is StorageSwitches.IsCurrent.
function StorageDetail.IsCurrent(model, source, revision)
	return Storage.Picked(model) == source and model.storageBuckets(model).revision == revision;
end

-- Whether a command of a row's menu, which carries the source and revision of the press it was opened for (RowMenu,
-- StorageSwitches.RowMenu), still stands by `isCurrent`, the test of the tab the row stands in. A command without a
-- revision is the menu's defect: a menu is opened only on a row the column stands, which has one.
--
-- **One that does not stand is dropped without a word, on purpose.** It is a race, a write that needed no click in
-- the panel landing while the menu was open, and the column redraws in front of the reader as it lands, so the
-- menu's row is visibly not what it was. A line in chat for it would be a sentence to write and translate for a
-- case nobody arrives at on purpose.
function StorageDetail.MenuCommandIsCurrent(model, command, isCurrent)
	if (type(command.revision) ~= "number") then
		error("DebindUI: " .. command.type .. " at " .. tostring(command.revision) .. ", which is no revision", 0);
	end
	return isCurrent(model, command.source, command.revision);
end

-- The question "Delete N selected" asked goes once its row ids may name other actions: the pick is another source,
-- or the revision it was asked at is past. **Any write to the store moves the revision**, a write to another
-- snapshot included, since `inputs.store` does not say which entry moved; the question is then asked again by the
-- reader, which costs a click where answering it could delete what nobody counted.
local function CloseStaleQuestion(model)
	local node = model.state.staticPopup;
	if (node.kind ~= "deleteEntryActions") then
		return;
	end
	local rows = node.storeRows;
	if (not StorageDetail.IsCurrent(model, rows.source, rows.revision)) then
		DebindUI.StaticPopup.Close(model);
	end
end

-- A right click on a row not yet drawn names its row by an id, which names that row only in the pick and at the
-- revision it was made at: two snapshots of one account share their ids, and a delete renumbers them. Once either
-- moves, the menu would open on whatever row has the id by then.
local function ForgetStaleRowMenu(model)
	local node = model.state.storage;
	local request = node.rowMenuRequest;
	if (request ~= nil and not StorageDetail.IsCurrent(model, request.source, request.revision)) then
		node.rowMenuRequest = nil;
	end
end

-- Closes what stands over the pick and its ticks once they are not what it stood over: the add window, a share
-- code, the question over the ticked rows, a right click on a row, a press on a switch row's [Add...] and the
-- question over a whole switch. **The one place that is asked**, by everything that moves the pick or the ticks that
-- count: SetTicked, Storage.SetSelected, and the facts of the profile and the store, which change what is a member (the
-- store's also follows the renumber of RemoveRows).
function StorageDetail.CloseStale(model)
	DebindUI.StorageAdd.CloseIfStale(model);
	DebindUI.StorageCopy.CloseIfStale(model);
	CloseStaleQuestion(model);
	ForgetStaleRowMenu(model);
	DebindUI.StorageSwitches.CloseStale(model);
end

-- The ticks after a remove took rows out of the pick: `renumbered` is the core's, `{ [row id] = new id or false }`.
-- **Applied to the stored set at once**, since the set is filtered when read and never pruned: an id past the cut
-- would otherwise tick the action that moved into its place. An id the map does not name is kept as it is.
--
-- **Not to the ids the add window and a share code hold**, on purpose: each window's ids are written only when it
-- opens, so that each has one writer, and a renumber that shifts a ticked id closes them, though they stand over
-- the same actions. v1 closed the copy window on every delete.
local function Renumber(model, renumbered)
	local node = model.state.storage;
	local kept = {};
	for key in node.ticks:Enumerate() do
		local moved = renumbered[key];
		if (moved == nil) then
			kept[#kept + 1] = key;
		elseif (moved ~= false) then
			kept[#kept + 1] = moved;
		end
	end
	node.ticks:Clear();
	for _, key in ipairs(kept) do
		node.ticks:Add(key);
	end
	node.tickRevision = node.tickRevision + 1;
end

-- Takes the rows `ids` out of the snapshot `source`, as they were listed at `revision`, and renumbers the ticks.
-- Nothing is taken at a revision the core has moved past. **What stood over the old ids is left to the store's
-- fact**, which every remove that took something ends in: it comes after the renumber, so CloseStale compares the
-- ids a window holds with the renumbered ticks before anything asks the core with them. The folds stay: what the
-- reader set up survives the cut.
function StorageDetail.RemoveRows(model, source, revision, ids)
	local result = DebindUI.Core.RemoveFromStore(source, revision, ids);
	if (result == nil) then
		return;
	end
	Renumber(model, result.renumbered);
end

-- What the row menu offers on a row, each item with the reason it is grey, nil where it can be used. **Every row
-- has every item** (`showing-live-bindings-in-storage.md` 2-5): an item that comes and goes with the row is one the
-- reader never learns is there. Nothing on the live row edits (1 of the same), so both deletes are grey there.
-- "Delete N selected" counts the ticks that count when the menu opens. `request` is the right click's
-- (rowMenuRequest): each item carries the command its click sends, with the request's source and revision, and the
-- command acts only while they are current (MenuCommandIsCurrent), since a menu stays open while a write that needs
-- no click in the panel moves what the row id names (on the live row, a specialization change).
function StorageDetail.RowMenu(model, request)
	local rowId = request.key;
	local L = DebindUI.Core.L;
	local copy = StorageDetail.CopyOfRow(model, rowId);
	local count = #StorageDetail.TickedKeys(model);
	local live = Storage.Picked(model) == Storage.LIVE;
	local notOnLive = live and string.format(L["STORAGE_MENU_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]) or nil;
	local noTicks = count == 0 and L["STORAGE_NOTHING_SELECTED"] or nil;
	local function Command(type, row)
		return { type = type, row = row, source = request.source, revision = request.revision };
	end
	return {
		viewMacro = { reason = (copy == nil or not StorageDetail.HasMacroText(copy))
			and string.format(L["STORAGE_MENU_NOT_MACRO"], L["TYPE_MACROTEXT"]) or nil,
			command = Command("OpenStorageMacroText", rowId) },
		deleteOne = { reason = notOnLive, command = Command("DeleteStoreRow", rowId) },
		deleteTicked = { count = count, reason = notOnLive or noTicks, command = Command("DeleteTickedStoreRows") },
	};
end

-- The pick changed: everything ticked and every header open, as the first Storage tab started one. The ticks
-- are filled once the pick can be read (FillTicks), which for a snapshot just made is the store's fact.
function StorageDetail.Restart(model)
	local node = model.state.storage;
	node.ticks:Clear();
	node.collapsed:Clear();
	node.tickRevision = node.tickRevision + 1;
	node.foldRevision = node.foldRevision + 1;
	node.ticksOwed = node.selected ~= nil;
	StorageDetail.FillTicks(model);
end

-- Ticks every member of the pick, if the pick was changed and they have not been yet. A snapshot the pick
-- lands on before the store has told the model of it is not readable until then.
function StorageDetail.FillTicks(model)
	local node = model.state.storage;
	if (not node.ticksOwed or Storage.Picked(model) == nil) then
		return;
	end
	-- An entry that cannot be read lists nothing to tick, and stays owed until it can be.
	if (model.storageBuckets(model).revision == nil) then
		return;
	end
	node.ticksOwed = false;
	local all = {};
	for key in pairs(model.storageMembers(model).all) do
		all[#all + 1] = key;
	end
	StorageDetail.SetTicked(model, all, true);
end

-- The ticks that count: those of keys the pick lists now. **The stored set is not pruned, it is filtered when
-- read**, as the pick is (Storage.Picked): a copy whose action left every layer is no member and so no tick, and
-- the set is left as it was. Everything that counts the ticks or hands them on reads them through here (the
-- header fractions, the box over the column, and what later slices do with the set).
function StorageDetail.TickedKeys(model)
	local members = model.storageMembers(model).all;
	local ticked = {};
	for key in model.state.storage.ticks:Enumerate() do
		if (members[key] ~= nil) then
			ticked[#ticked + 1] = key;
		end
	end
	return ticked;
end

-- The copy of the action a row id names, and whether it is a registered one; nil for a row the column does not
-- stand now, or one the core has moved past.
function StorageDetail.CopyOfRow(model, rowId)
	local row = model.storageDetail(model).rowOf[rowId];
	if (row == nil) then
		return nil;
	end
	local buckets = model.storageBuckets(model);
	return DebindUI.Core.GetStoreRowCopy(buckets.source, buckets.revision, row.cell, row.index);
end

-- Whether a row has a Custom Macro's text to show: its body is the action's `value`, which a snapshot keeps as the
-- profile does.
function StorageDetail.HasMacroText(copy)
	return copy.type == DebindUI.Core.Constants.MACROTEXT and type(copy.value) == "string";
end

-- What a row is ticked under, or nil for a row the pick does not list: the registered copy for an action a layer
-- holds (the core hands out the one it keeps), the row id for any other.
local function TickKeyOf(model, rowId)
	local row = model.storageDetail(model).rowOf[rowId];
	if (row == nil) then
		return nil;
	end
	if (not row.loaded) then
		return rowId;
	end
	local copy = StorageDetail.CopyOfRow(model, rowId);
	return copy ~= nil and model.storageMembers(model).all[copy] ~= nil and copy or nil;
end

-- A header's command names it by `bucket`, the id of a header of the view on screen, a layer's or a key's. One
-- the view no longer stands is let go.
local function BucketIdOf(model, command)
	local id = command.bucket;
	if (type(id) ~= "string") then
		error("DebindUI: " .. command.type .. " with " .. tostring(id) .. ", which is no header", 0);
	end
	return model.storageGroups(model).byId[id] ~= nil and id or nil;
end

StorageDetail.handlers = {
	-- The [View] menu's grouping, kept for the next session beside the Overview's sort. A switch moves no tick and
	-- no pick, so nothing that stands over them is closed.
	--
	-- **Nothing is written while the pick forces a grouping** (ForcedView), whatever is saved: a press then changes
	-- nothing on screen, its menu's selected radio being the forced grouping, and the client calls a radio's
	-- responder on the item already selected (MenuTemplates.CreateRadio). Taken here, it would change what the next
	-- pick is grouped by. Asked of ForcedView and not of the live row, so that a grouping forced anywhere else is
	-- covered by the same line.
	SetStorageView = DebindUI.Store.Intent(function(model, command)
		if (not StorageDetail.VIEWS[command.view]) then
			error("DebindUI: SetStorageView with " .. tostring(command.view) .. ", which is no view", 0);
		end
		if (StorageDetail.ForcedView(model) ~= nil) then
			return;
		end
		model.state.storage.view = command.view;
		local vars = DebindUI.GetUIVars();
		vars.main = vars.main or {};
		vars.main.storageView = command.view;
	end),
	-- Expand all and Collapse all: every header of the view on screen, and none of the other's.
	FoldAllStorageHeaders = DebindUI.Store.Intent(function(model, command)
		if (type(command.folded) ~= "boolean") then
			error("DebindUI: FoldAllStorageHeaders with " .. tostring(command.folded), 0);
		end
		local node = model.state.storage;
		for _, header in ipairs(model.storageGroups(model).headers) do
			if (command.folded) then
				node.collapsed:Add(header.id);
			else
				node.collapsed:Remove(header.id);
			end
		end
		node.foldRevision = node.foldRevision + 1;
	end),
	-- A press on a header: it opens or folds. Nothing is unticked by it.
	ToggleStorageFold = DebindUI.Store.Intent(function(model, command)
		local id = BucketIdOf(model, command);
		if (id == nil) then
			return;
		end
		local node = model.state.storage;
		if (node.collapsed:Has(id)) then
			node.collapsed:Remove(id);
		else
			node.collapsed:Add(id);
		end
		node.foldRevision = node.foldRevision + 1;
	end),
	-- The box on a header: all of it on unless all of it is on already, "some" counting as off.
	ToggleStorageBucketTicks = DebindUI.Store.Intent(function(model, command)
		local id = BucketIdOf(model, command);
		if (id == nil) then
			return;
		end
		-- Nothing under a header whose members the core has moved past; the fact that moved it rebuilds them.
		local keys = model.storageGroups(model).members[id] or {};
		StorageDetail.SetTicked(model, keys, model.storageTally(model).byBucket[id] ~= #keys);
	end),
	-- The box on a row, named by its row id. A row the pick no longer has is let go, as a press on an action gone
	-- is.
	ToggleStorageTick = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: ToggleStorageTick with " .. tostring(command.row) .. ", which is no row", 0);
		end
		local key = TickKeyOf(model, command.row);
		if (key == nil) then
			return;
		end
		StorageDetail.SetTicked(model, { key }, not model.state.storage.ticks:Has(key));
	end),
	-- The box over the column: everything on unless everything is on already.
	ToggleStorageAllTicks = DebindUI.Store.Intent(function(model)
		local tally = model.storageTally(model);
		local all = {};
		for key in pairs(model.storageMembers(model).all) do
			all[#all + 1] = key;
		end
		StorageDetail.SetTicked(model, all, tally.ticked ~= tally.total);
	end),
	-- A right click on a row. A row the column no longer stands asks for no menu.
	RequestStorageRowMenu = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: RequestStorageRowMenu with " .. tostring(command.row) .. ", which is no row", 0);
		end
		if (model.storageDetail(model).rowOf[command.row] ~= nil) then
			local buckets = model.storageBuckets(model);
			model.state.storage.rowMenuRequest = { kind = "item", key = command.row, source = buckets.source,
				revision = buckets.revision };
		end
	end),
	-- "Delete this action": the row the menu was opened on, at once and without a question. A row the column no
	-- longer stands is let go. **Nothing on the live row edits** (`showing-live-bindings-in-storage.md` 1): its item
	-- is grey, no path stands behind it here, and the door refuses the live source behind that.
	DeleteStoreRow = DebindUI.Store.Intent(function(model, command)
		if (type(command.row) ~= "string") then
			error("DebindUI: DeleteStoreRow with " .. tostring(command.row) .. ", which is no row", 0);
		end
		if (not StorageDetail.MenuCommandIsCurrent(model, command, StorageDetail.IsCurrent)) then
			return;
		end
		local buckets = model.storageBuckets(model);
		if (buckets.source == Storage.LIVE or model.storageDetail(model).rowOf[command.row] == nil) then
			return;
		end
		StorageDetail.RemoveRows(model, buckets.source, buckets.revision, { command.row });
	end),
	-- "Delete N selected": the ticks that count now. **Two or more are asked first**, and the question keeps the
	-- ids and the revision of this moment, so that a yes deletes what it counted and not what is ticked by then. One
	-- goes at once, as "Delete this action" does: the count on the item is warning enough while it is small. Nothing
	-- on the live row is deleted, as above.
	DeleteTickedStoreRows = DebindUI.Store.Intent(function(model, command)
		if (not StorageDetail.MenuCommandIsCurrent(model, command, StorageDetail.IsCurrent)) then
			return;
		end
		local buckets = model.storageBuckets(model);
		local ticked = StorageDetail.TickedKeys(model);
		if (buckets.source == Storage.LIVE or #ticked == 0) then
			return;
		end
		if (#ticked == 1) then
			StorageDetail.RemoveRows(model, buckets.source, buckets.revision, ticked);
			return;
		end
		DebindUI.StaticPopup.Ask(model, "deleteEntryActions", {
			storeRows = { source = buckets.source, revision = buckets.revision, ids = ticked, count = #ticked },
		});
	end),
};

