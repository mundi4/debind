local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;
local ItemList = DebindUI.ItemList;

-- The Storage panel. The left column is the live row ("This Account"), the heading over the snapshots and
-- the snapshots the store keeps, newest first; the pick is an entry id or the live row.
local Storage = {};
DebindUI.Storage = Storage;

-- What the pick holds for the live row, the name the core's preview questions know it by. Ids are numbers, so a
-- string cannot be one.
Storage.LIVE = DebindUI.Core.Constants.STORE_LIVE_SOURCE;

-- The heading stands in the list as an item of its own, so that it is there with no snapshot under it
-- (a group with no items is left out of a list with its heading, ItemList).
local SNAPSHOTS_HEADER = "snapshotsHeader";
Storage.SNAPSHOTS_HEADER = SNAPSHOTS_HEADER;

Storage.declaration = {
	-- An entry id, Storage.LIVE, or nil. Read through Storage.Picked: an id the store no longer holds is not a
	-- pick, and the value is not shortened to match (Overview.Picked reads a selection the same way). Like the
	-- window's panel it outlives the window being closed.
	selected = NONE,
	-- The reader's right click on a snapshot row or the live row, { kind = "item", key = the id or Storage.LIVE }.
	-- The table's identity is the request: the list opens the row's menu once for each (ListBinder). Withdrawn with
	-- the window, when the panel is left and when its snapshot is gone (Storage.ForgetGone).
	menuRequest = NONE,
	-- The reader's right click on a row of the right column, { kind = "item", key = the row id, source, revision },
	-- handled once by that list as menuRequest is by the left. Withdrawn with the window, when the panel is left, and
	-- when the pick or the revision is not the one it was made at (StorageDetail.CloseStale).
	rowMenuRequest = NONE,
	-- The ask to show a row, { key = the id }: the entry just made, which goes in at the top of the snapshots
	-- and is out of sight when the list stands scrolled down. Handled once by the list (ListBinder), like
	-- menuRequest, and withdrawn with it.
	reveal = NONE,
	-- What is ticked in the pick (StorageDetail.lua): the registered copies of the actions a layer holds and the
	-- row ids of the rest. The ticks and the folds stay when the panel is left and the window closed (Y38), and the
	-- pick throws them away.
	ticks = State.Set(),
	-- The headers folded, by id. A layer header's id and a key header's are never one, so the two views keep
	-- their folds apart in the one set.
	collapsed = State.Set(),
	-- How the right column is grouped, as the reader chose it: "layer" or "key" (StorageDetail.VIEWS). It
	-- outlives the session (StorageDetail.LoadView, SetStorageView). The live row stands in layers whatever this
	-- holds (StorageDetail.ViewOf), and leaves it as it is.
	view = "layer",
	-- Raised by every change of the ticks and of the folds, for the derives that read them.
	tickRevision = 0,
	foldRevision = 0,
	-- The pick was changed and its members are not ticked yet (StorageDetail.FillTicks).
	ticksOwed = false,
	-- The tab over the right column the reader chose, a key of StorageSwitches.TABS. It outlives the pick and the
	-- window, and is left as it is while the pick cannot have it (StorageSwitches.TabOf).
	previewTab = "actions",
	-- On the Switches tab, the switches folded, by name, and a revision raised by every change of them. The pick
	-- throws them away.
	collapsedSwitches = State.Set(),
	switchFoldRevision = 0,
	-- A press on a Switches tab row's [Add...], { kind = "item", key = the row id, source, revision }, handled once
	-- by that list as rowMenuRequest is by the Actions tab's, and withdrawn the same way (StorageSwitches.CloseStale).
	switchMenuRequest = NONE,
};

-- The entries of the store as the door makes them (Core.GetStoreEntries), { array, byId }. Asked only with the
-- store loaded: the panel is shown once Window.SelectPanel has loaded it, and the door raises before that.
Storage.entriesSource = {
	name = "storageEntries",
	profile = false,
	inputs = function(model)
		return model.state.inputs.store;
	end,
	build = function()
		local records = { array = DebindUI.Core.GetStoreEntries(), byId = {} };
		for _, record in ipairs(records.array) do
			records.byId[record.id] = record;
		end
		return records;
	end,
};

-- The counts on the live row. Counted over the profile, which is the derive's own input.
Storage.liveSource = {
	name = "storageLive",
	inputs = function() end,
	build = function()
		return DebindUI.Core.CountLive();
	end,
};

-- The rows of the left column in the order they stand.
Storage.listSource = {
	name = "storageList",
	profile = false,
	inputs = function(model)
		return model.storageEntries(model);
	end,
	build = function(model, previous)
		local items = { Storage.LIVE, SNAPSHOTS_HEADER };
		for _, record in ipairs(model.storageEntries(model).array) do
			items[#items + 1] = record.id;
		end
		return ItemList.Items(previous, items);
	end,
};

-- The id picked while the store holds it, the live row, else nil.
function Storage.Picked(model)
	local selected = model.state.storage.selected;
	if (selected == Storage.LIVE) then
		return selected;
	end
	if (selected ~= nil and model.storageEntries(model).byId[selected] ~= nil) then
		return selected;
	end
	return nil;
end

-- The pick as the core names a source, and what moves what it holds: the profile for the live row, the store for a
-- snapshot. Neither reads the other's counter, so a store write does not rebuild the live row. The inputs of what
-- both tabs of the right column build from the pick.
function Storage.SourceInputs(model)
	local picked = Storage.Picked(model);
	local inputs = model.state.inputs;
	if (picked == Storage.LIVE) then
		return picked, inputs.profile, nil;
	end
	return picked, nil, inputs.store;
end

-- Shared with the boxes of the name window (Frames/EntryText.lua): what is typed is what shows.
Storage.NAME_MAX_CHARS = 48;
Storage.DESCRIPTION_MAX_CHARS = 300;
local NAME_MAX_CHARS, DESCRIPTION_MAX_CHARS = Storage.NAME_MAX_CHARS, Storage.DESCRIPTION_MAX_CHARS;
-- A character's name or realm, and a class key the client has no name for: all three come out of a string
-- somebody else wrote, and nothing at import looks at them. A name in the client is 12 letters and a realm 30.
local IDENTITY_MAX_CHARS = 32;

-- A character as a snapshot names it: its name, its realm and its key, made plain. The key comes back as text even
-- where nothing is left of it, since a character no string named is called by its key (LayerNames.CharacterName).
function Storage.PlainCharacter(name, realm, key)
	local PlainText = DebindUI.Core.PlainText;
	return PlainText(name, IDENTITY_MAX_CHARS), PlainText(realm, IDENTITY_MAX_CHARS), PlainText(key, IDENTITY_MAX_CHARS) or "";
end

function Storage.PlainSwitchNames(names)
	local out = {};
	for i, name in ipairs(names) do
		out[i] = DebindUI.Core.PlainSwitchName(name);
	end
	return out;
end

-- The id of the newest snapshot that holds a row of the switch `name`, where the reader can go to it: nil with the
-- Storage tab not there.
function Storage.SnapshotHoldingSwitch(name)
	local Core = DebindUI.Core;
	if (not Core.StoreEnabled() or not Core.LoadStore()) then
		return nil;
	end
	return Core.FindStoreSwitchSnapshot(name);
end

-- What the tooltip names: the classes the entry holds, each by ClassName, and the characters, each field made
-- plain. A character no string named has its key in place of a name, made plain as well.
local function ClassesOf(record)
	local classes = {};
	for i, class in ipairs(record.classes) do
		classes[i] = { class = class, name = DebindUI.ClassName(class) };
	end
	return classes;
end

local function CharactersOf(record)
	local characters = {};
	for i, character in ipairs(record.characters) do
		local name, realm, owner = Storage.PlainCharacter(character.name, character.realm, tostring(character.owner));
		characters[i] = { owner = owner, name = name, realm = realm };
	end
	return characters;
end

-- What a row of the snapshots says: the door's record, with the name and description made plain (they are
-- somebody else's text), and the colour key the title is painted by. `colorKey` is "account" for an entry that
-- holds the account-wide layer alone, else the class it is of (the only one it names, or the one every cell
-- names), else nil, which is no colour.
local function ColorKeyOf(record)
	local only = record.only;
	if (only ~= nil and only.kind == "general") then
		return "account";
	end
	return only ~= nil and only.class or record.class;
end

-- What the row and the delete question call an entry (Frames/Storage.lua, TitleOf paints it): one function, so
-- that the question cannot name it otherwise than its row.
local function TitleFieldsOf(record)
	return { name = DebindUI.Core.PlainText(record.name, NAME_MAX_CHARS), colorKey = ColorKeyOf(record) };
end

local function EntryRow(record, picked)
	local Core = DebindUI.Core;
	local title = TitleFieldsOf(record);
	return {
		kind = "entry",
		id = record.id,
		name = title.name,
		description = Core.PlainText(record.description, DESCRIPTION_MAX_CHARS, true),
		colorKey = title.colorKey,
		received = record.received,
		counts = { classes = #record.classes, characters = #record.characters, keys = record.keys, actions = record.actions },
		classes = ClassesOf(record),
		characters = CharactersOf(record),
		record = record,
		picked = record.id == picked,
	};
end

-- The left column, ListBinder's shape. A row is worked out when asked, for the rows on screen.
function Storage.ListView(model)
	local built = model.storageList(model, true);
	local picked = Storage.Picked(model);
	local byId = model.storageEntries(model, true).byId;
	local live = model.storageLive(model, true);
	return {
		built = built,
		Row = function(elementData)
			local item = elementData.item;
			if (item == Storage.LIVE) then
				return { kind = "live", picked = picked == Storage.LIVE, counts = live };
			elseif (item == SNAPSHOTS_HEADER) then
				return { kind = "header" };
			end
			local record = byId[item];
			if (record == nil) then
				error("DebindUI: a row for the entry " .. tostring(item) .. ", which the store does not hold", 0);
			end
			return EntryRow(record, picked);
		end,
		emptyText = #built.elements == 2 and DebindUI.Core.L["IMPORT_DRAWER_EMPTY"] or nil,
		menuRequest = model.state.storage.menuRequest,
		-- Asked when the menu opens, of the model as it stands then.
		Menu = function(request)
			return Storage.EntryMenu(model, request);
		end,
		reveal = model.state.storage.reveal,
	};
end

-- What a left row's menu offers, each item with the reason it is grey, nil where it can be used. The live row has
-- the snapshot's items, grey (`showing-live-bindings-in-storage.md` 2-5): it has no name or description to edit.
-- Nor has a damaged snapshot with nowhere to keep them, where the text typed would be dropped in silence.
function Storage.EntryMenu(model, request)
	if (request.key == Storage.LIVE) then
		return { edit = { reason = DebindUI.Core.L["STORAGE_ENTRY_EDIT_NOT_ON_LIVE"] } };
	end
	local record = model.storageEntries(model).byId[request.key];
	if (record ~= nil and not record.editable) then
		return { edit = { reason = DebindUI.Core.L["STORAGE_ENTRY_UNREADABLE"] } };
	end
	return { edit = { command = { type = "OpenEntryText", id = request.key } } };
end

-- Clique keys a character as "Name - Realm".
local CLIQUE_USER_MAX_CHARS = IDENTITY_MAX_CHARS * 2 + #" - ";

-- What the [+] menu's "From Clique..." holds: `{ cliqueReason }`, the L text of why it is grey, while Clique is not
-- loaded or holds no profile; else `{ cliqueProfiles }`, each profile with its name and its users made plain (they
-- are Clique's text), how many actions it becomes, `key`, the name as Clique keeps it, which a press names it
-- back by, and `reason`, why it is grey, for a profile that becomes no action and would make an empty snapshot.
function Storage.CreateMenu()
	local Core = DebindUI.Core;
	local profiles = Core.GetCliqueProfiles();
	if (profiles == nil) then
		return { cliqueReason = Core.L["STORAGE_CREATE_FROM_CLIQUE_UNAVAILABLE"] };
	elseif (#profiles == 0) then
		return { cliqueReason = Core.L["STORAGE_CREATE_FROM_CLIQUE_NO_PROFILES"] };
	end
	local rows = {};
	for i, profile in ipairs(profiles) do
		local users = {};
		for j, character in ipairs(profile.characters) do
			users[j] = Core.PlainText(character, CLIQUE_USER_MAX_CHARS) or "";
		end
		rows[i] = { key = profile.name, name = Core.PlainText(profile.name, NAME_MAX_CHARS) or "", users = users,
			actions = profile.actions, reason = profile.actions == 0 and Core.L["STORAGE_CLIQUE_PROFILE_NO_ACTIONS"] or nil };
	end
	return { cliqueProfiles = rows };
end

-- The panel as one value: the left column and the right, which shows what the pick holds on the tab it stands on
-- (StorageDetail.View, StorageSwitches.View); the face not on screen is not worked out. The [+] menu is asked for
-- when it opens: Clique's profiles are read off its saved variables and converted to be counted, which no draw
-- should pay for.
function Storage.View(model)
	local StorageSwitches = DebindUI.StorageSwitches;
	local tabs = StorageSwitches.TabsView(model);
	local onSwitches = tabs.tab == "switches";
	return {
		list = Storage.ListView(model),
		tabs = tabs,
		detail = not onSwitches and DebindUI.StorageDetail.View(model) or nil,
		switches = onSwitches and StorageSwitches.View(model) or nil,
		CreateMenu = Storage.CreateMenu,
	};
end

-- The pick, and the one place it is written: a press, and a snapshot just made that the reader is landed on. A
-- window or a question over a snapshot carries its own id, so changing the pick closes none of them; what stands
-- over the ticks of the pick is the exception (StorageDetail.CloseStale). A new pick starts with everything
-- ticked and every header open.
function Storage.SetSelected(model, item)
	model.state.storage.selected = item;
	DebindUI.StorageDetail.Restart(model);
	DebindUI.StorageSwitches.Restart(model);
	-- After the restart, which ticks nothing for a pick that cannot be read yet or for none.
	DebindUI.StorageDetail.CloseStale(model);
end

-- A press on a row: the picked row lets go, any other row is picked. The heading is no row to pick, and an id
-- the store lost since the row was drawn is left alone, as a press on an action gone is (Overview.Press).
function Storage.Press(model, item)
	if (item == SNAPSHOTS_HEADER) then
		return;
	end
	if (item ~= Storage.LIVE and model.storageEntries(model).byId[item] == nil) then
		return;
	end
	if (Storage.Picked(model) == item) then
		Storage.SetSelected(model, nil);
	else
		Storage.SetSelected(model, item);
	end
end

-- A snapshot just made, by the [+] menu or the paste window, is picked and asked to be shown (`reveal`).
function Storage.LandOn(model, id)
	Storage.SetSelected(model, id);
	model.state.storage.reveal = { key = id };
end

function Storage.ForgetRequests(model)
	local node = model.state.storage;
	node.menuRequest = nil;
	node.rowMenuRequest = nil;
	node.switchMenuRequest = nil;
	node.reveal = nil;
end

-- What the store lost: the right click or the ask to show a row it no longer holds, and the name window over it. Run by the
-- fact that the store changed.
function Storage.ForgetGone(model)
	local held = model.storageEntries(model).byId;
	local node = model.state.storage;
	local menuOn = node.menuRequest and node.menuRequest.key;
	if (menuOn ~= nil and menuOn ~= Storage.LIVE and held[menuOn] == nil) then
		node.menuRequest = nil;
	end
	if (node.reveal ~= nil and held[node.reveal.key] == nil) then
		node.reveal = nil;
	end
	local target = model.state.entryText.id;
	if (target ~= nil and held[target] == nil) then
		DebindUI.EntryText.Close(model);
	end
end

-- What the delete question says of the entry, as the row draws it now: kept in the question, so that the
-- sentence does not change under the reader.
local function QuestionOf(record)
	local title = TitleFieldsOf(record);
	return { id = record.id, name = title.name, colorKey = title.colorKey, received = record.received };
end

-- An entry that is gone answers false and is left alone, as a question that outlived its entry asks. The pick
-- that was on it reads as none (Storage.Picked).
function Storage.Delete(model, id)
	if (model.storageEntries(model).byId[id] ~= nil) then
		DebindUI.Core.DeleteStoreEntry(id);
	end
end

-- The guards of these handlers and of EntryText ask the derive whether an entry stands. A deletion earlier in
-- the same flush has its StoreChanged queued behind them, so the derive can still hold the entry: a request or a
-- window made for it then is withdrawn by that StoreChanged (ForgetGone), and a write is refused by the door.
local function IdOfCommand(command)
	if (type(command.id) ~= "number") then
		error("DebindUI: " .. command.type .. " with " .. tostring(command.id) .. ", which is no entry id", 0);
	end
	return command.id;
end

Storage.handlers = {
	PickStorageRow = DebindUI.Store.Intent(function(model, command)
		local item = command.item;
		if (item ~= Storage.LIVE and item ~= SNAPSHOTS_HEADER and type(item) ~= "number") then
			error("DebindUI: PickStorageRow with " .. tostring(item) .. ", which is no row", 0);
		end
		Storage.Press(model, item);
	end),
	-- A right click on a snapshot row or the live row. The row is picked first, so that the lit row is the one the
	-- menu stands over (the Overview's right click settles its picks for the same reason), and a row already picked
	-- stays so, where a left press lets it go. An id the store lost since the row was drawn asks for no menu and
	-- picks nothing.
	RequestStorageMenu = DebindUI.Store.Intent(function(model, command)
		local id = command.id;
		if (id ~= Storage.LIVE) then
			id = IdOfCommand(command);
			if (model.storageEntries(model).byId[id] == nil) then
				return;
			end
		end
		if (Storage.Picked(model) ~= id) then
			Storage.SetSelected(model, id);
		end
		model.state.storage.menuRequest = { kind = "item", key = id };
	end),
	-- An action's menu leads to the newest snapshot that holds a switch nothing defines, on its Switches tab.
	-- With none holding it the chat is told and the window stays where it is.
	FindSwitchInStorage = DebindUI.Store.Intent(function(model, command)
		local Core = DebindUI.Core;
		if (not Core.LoadStore()) then
			return;
		end
		local id = Core.FindStoreSwitchSnapshot(command.name);
		if (id == nil) then
			Core.DisplayMessage(string.format(Core.L["SWITCH_NOT_IN_STORAGE"], Core.PlainSwitchName(command.name)));
			return;
		end
		DebindUI.Window.SelectPanel(model, "storage");
		if (model.state.window.panel ~= "storage") then
			return;
		end
		-- Only another row: picking one starts its ticks over.
		if (Storage.Picked(model) ~= id) then
			Storage.SetSelected(model, id);
		end
		-- After SelectPanel, which forgets the requests standing (ForgetRequests).
		local node = model.state.storage;
		node.reveal = { key = id };
		node.previewTab = "switches";
	end),
	-- The [+] menu. The new entry is landed on. A Clique profile is named by `profile`, the name Clique keeps it
	-- under (CreateMenu's `key`).
	CreateStoreEntry = DebindUI.Store.Intent(function(model, command)
		local Core = DebindUI.Core;
		local id;
		if (command.source == "character") then
			id = Core.CreateStoreEntryFromCharacter();
		elseif (command.source == "account") then
			id = Core.CreateStoreEntryFromAccount();
		elseif (command.source == "clique") then
			if (type(command.profile) ~= "string") then
				error("DebindUI: CreateStoreEntry from Clique with " .. tostring(command.profile) .. ", which is no profile", 0);
			end
			local reason;
			id, reason = Core.CreateStoreEntryFromClique(command.profile);
			-- One sentence whatever the reason, and not StorageDetail's: ReasonText's are about a share code and
			-- EntryReasonText's about a snapshot in the list, and this path has neither. Right while IMPOSSIBLE_PAYLOAD is
			-- the only reason StorePayload answers (StoreCheckedPayload, DebindStorage/Import.lua); a new reason there
			-- needs its own sentence here.
			if (reason ~= nil) then
				Core.DisplayMessage(Core.L["STORAGE_CLIQUE_PROFILE_IMPOSSIBLE"], 1, 0, 0);
			end
			-- Nil with no reason is a profile Clique no longer holds: the menu that offered it has closed, so
			-- there is nothing in front of the reader for a line to be about, and nothing is written.
			if (id == nil) then
				return;
			end
		else
			error("DebindUI: CreateStoreEntry from " .. tostring(command.source) .. ", which is no source", 0);
		end
		Storage.LandOn(model, id);
	end),
	AskDeleteStoreEntry = DebindUI.Store.Intent(function(model, command)
		local record = model.storageEntries(model).byId[IdOfCommand(command)];
		if (record ~= nil) then
			local question = QuestionOf(record);
			local awaited = DebindUI.Core.GetStoreAwaitedSwitches(record.id);
			if (#awaited > 0) then
				question.switches = Storage.PlainSwitchNames(awaited);
			end
			DebindUI.StaticPopup.Ask(model, "deleteEntry", { storeEntry = question });
		end
	end),
};
