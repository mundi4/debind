local _, DebindUI = ...;

local State = DebindUI.State;
local Store = DebindUI.Store;
local Derive = DebindUI.Derive;
local Window = DebindUI.Window;
local Overview = DebindUI.Overview;
local Selection = DebindUI.Selection;
local StaticPopup = DebindUI.StaticPopup;
local KeyAssign = DebindUI.KeyAssign;
local EditMacro = DebindUI.EditMacro;
local Catalog = DebindUI.Catalog;
local BindMode = DebindUI.BindMode;
local Help = DebindUI.Help;
local Settings = DebindUI.Settings;
local CleanUp = DebindUI.CleanUp;
local Switches = DebindUI.Switches;
local Storage = DebindUI.Storage;
local StorageDetail = DebindUI.StorageDetail;
local StorageSwitches = DebindUI.StorageSwitches;
local EntryText = DebindUI.EntryText;
local StorageAdd = DebindUI.StorageAdd;
local StorageCopy = DebindUI.StorageCopy;
local StoragePaste = DebindUI.StoragePaste;

-- What each frame that subscribes draws, and the nodes of the state it reads (Store:Subscribe). The
-- lists name the whole state: no build is kept in the state to move a node, so a list is drawn again
-- only by a node moving, and which node an input of its derive functions sits in is then not for anyone
-- to keep up with. A list left out of one would keep its old build on screen, which no draw sees.
DebindUI.Views = {
	Window = {
		nodes = { "window", "catalog", "bindMode", "help" },
		-- The catalog's mode is read as it stands: the [+] is drawn pressed while it is "add". The bind mode
		-- turns its toggle and the cover of the key column on. The help portrait is drawn pressed while the
		-- help window is up, and an ESC the window is not to take is one the help window is up for. The help
		-- plate is drawn here too, at the end of the window's Apply, and not on a subscription of its own: laying
		-- it over a panel measures that panel's frames, and it is the window's Apply that shows the panel, so a
		-- draw of its own would count on the window's having run first (Store:Subscribe).
		View = function(model)
			return { shown = model.state.window.open, catalogMode = model.state.catalog.mode, bindMode = BindMode.IsOn(model),
				helpOpen = Help.IsOpen(model), helpTopic = model.state.help.topic, panel = Window.Shown(model),
				disabledPanels = model.state.window.disabledPanels or {}, helpPlate = Window.HelpPlate(model),
				clearCursor = model.state.window.clearCursor, dropAllowed = DebindUI.Allows(model, { type = "DropAction" }),
				settingsTip = Window.SettingsTip(model), settingsAllowed = DebindUI.Allows(model, { type = "ToggleSettings" }) };
		end,
	},
	-- Drawn by the window (Frames/Window.lua) on a subscription of its own: the portrait is lit by the profile,
	-- and "inputs" moves for a name or a finished rebuild as well, which are not the window's to be drawn for.
	CleanUp = {
		nodes = { "window", "bindMode", "inputs" },
		View = CleanUp.View,
	},
	-- Drawn by the window on a subscription of its own, like CleanUp: the notice is on the window and not on
	-- a tab, and stands wherever the window does.
	CombatNotice = {
		nodes = { "inputs" },
		View = function()
			return { suspended = DebindUI.Core.BindingsSuspended() };
		end,
	},
	-- Drawn by Frames/Help.lua.
	Help = {
		nodes = { "help", "helpPlace" },
		View = Help.View,
	},
	-- Drawn by Frames/Settings.lua. Every value is the core's, whose writes move the profile.
	Settings = {
		nodes = { "inputs" },
		View = Settings.View,
	},
	-- Drawn by Frames/StaticPopups.lua, which owns no frame to show and hide it with.
	StaticPopup = {
		nodes = { "staticPopup" },
		View = function(model)
			local node = model.state.staticPopup;
			return { kind = node.kind, id = node.id, copies = node.copies, targets = node.targets, key = node.key,
				entry = node.entry, lost = node.lost, switch = node.switch, storeEntry = node.storeEntry, storeRows = node.storeRows,
				switchPlan = node.switchPlan };
		end,
	},
	-- Drawn by Frames/KeyAssign.lua. The profile moves the keys its rows print.
	KeyAssign = {
		nodes = { "keyAssign", "inputs" },
		View = KeyAssign.View,
	},
	-- Drawn by Frames/EditMacro.lua. The profile moves the name and icon the window opened on, and whether
	-- [Save] has something to write is asked of the one pick (EditMacro.Target).
	EditMacro = {
		nodes = { "editMacro", "inputs", "overview" },
		View = EditMacro.View,
	},
	-- Drawn by Frames/Catalog.lua. The layer on screen is what a row's tooltip says it adds to.
	Catalog = {
		nodes = { "catalog", "overview" },
		View = Catalog.View,
	},
	-- The side tabs are ordered by the specialization the character is in (CharacterSpecLayers),
	-- which moves only inputs.spec; without "inputs" a specialization change would leave the old
	-- order on screen. A node is a whole field of the state, so a pick, a profile write or a name
	-- moving draws these too. That costs a few small tables per draw, beside the lists, which those
	-- same commits draw from the whole state, and LayerTabs.Apply writes nothing when the view comes
	-- out the same. The counts are taken off the key list's build (Overview.layerCountsSource), and what
	-- moves that build is in these two nodes.
	LayerTabs = {
		nodes = { "overview", "inputs" },
		View = Overview.LayerTabsView,
	},
	-- The search box, the filter menu and the sort menu: what the reader set and nothing built from it.
	Narrowing = {
		nodes = { "overview", "bindMode" },
		View = Overview.NarrowingView,
	},
	-- Both columns of the Switches panel. The profile moves what the list holds and what a pick still
	-- stands for, the specialization the answer a row says, and the values what a row says it is.
	SwitchList = {
		nodes = { "switches", "inputs" },
		View = Switches.ListView,
	},
	SwitchDetail = {
		nodes = { "switches", "inputs" },
		View = Switches.DetailView,
	},
	-- The Storage panel: the pick, and the store's counter and the profile's (the live row's counts) in "inputs".
	Storage = {
		nodes = { "storage", "inputs" },
		View = Storage.View,
	},
	-- Drawn by Frames/EntryText.lua. The store moves the text the window opened on.
	EntryText = {
		nodes = { "entryText", "inputs" },
		View = EntryText.View,
	},
	-- Drawn by Frames/StorageAdd.lua. The view reads the `add` node alone: what the window asks is worked out
	-- when it opens and kept there, and what moves the pick, the ticks, the profile or the store closes it by
	-- writing `add` (StorageAdd.CloseIfStale).
	StorageAdd = {
		nodes = { "add" },
		View = StorageAdd.View,
	},
	-- Drawn by Frames/StorageCopy.lua, from the `copy` node alone: the text is the moment's, kept there.
	StorageCopy = {
		nodes = { "copy" },
		View = StorageCopy.View,
	},
	-- The question before a share code, drawn by the same file from the same node.
	StorageCopySwitches = {
		nodes = { "copy" },
		View = StorageCopy.SwitchesView,
	},
	-- Drawn by Frames/StoragePaste.lua, from the `paste` node alone: the text is the boxes'.
	StoragePaste = {
		nodes = { "paste" },
		View = StoragePaste.View,
	},
	LayerList = {
		nodes = { Store.WHOLE },
		View = Overview.LayerListView,
	},
	KeyList = {
		nodes = { Store.WHOLE },
		View = Overview.KeyListView,
	},
};

-- Whether the state lets an intent through (Store.Run), and what a view locks a control by: asked of the
-- command the control would send.
function DebindUI.Allows(model, command)
	return BindMode.Allows(model, command) and Switches.Allows(model, command);
end

local function Exists(action)
	return DebindUI.Core.FindLayerID(action) ~= nil;
end

-- Only the key list has groups. Asked of the data, as Exists is, not of a built list.
local function GroupExists(listName, group)
	if (listName ~= "keyList") then
		error("DebindUI: a group test on " .. tostring(listName) .. ", which has no groups", 2);
	end
	return Overview.KeyGroupStands(group);
end

local handlers = {
	-- The profile moved: what the lists are built from may have, and an action may be gone.
	ProfileChanged = Store.Fact(function(model)
		model.state.inputs.profile = model.state.inputs.profile + 1;
		StorageDetail.CloseStale(model);
		Overview.ChangeSelection(model, function()
			Selection.ForgetGone(model.state.overview.selection, model.exists, model.groupExists);
		end);
		Overview.ForgetGoneRequests(model);
		Switches.ForgetGoneRequest(model);
		BindMode.ForgetGone(model);
		EditMacro.CloseIfStale(model);
	end),
	SpecializationChanged = Store.Fact(function(model)
		model.state.inputs.spec = model.state.inputs.spec + 1;
	end),
	-- A rebuild finished. It lands a frame after the ProfileChanged that asked for it, and what a row's
	-- tooltip reads of it (IsUnreachableAction) is the last build's until then. No list is built from it: it
	-- commits so that the lists, drawn by any commit, ask the rows on screen again.
	BindingsUpdated = Store.Fact(function(model)
		model.state.inputs.build = model.state.inputs.build + 1;
	end),
	-- A rebuild was refused in a fight. The flag itself is the core's (Core.BindingsSuspended) and is cleared
	-- at the end of the fight with no signal of its own. The rebuild it owes is queued, and that build ends in
	-- OnBindingsUpdated, or in OnBindingsSuspended if a fight is back in by then (signals_spec): either one
	-- moves "inputs", and the notice is drawn from the flag as it stands then.
	BindingsSuspended = Store.Fact(function(model)
		model.state.inputs.suspended = model.state.inputs.suspended + 1;
	end),
	-- A name or an icon the core answers may have moved (NAME_AND_ICON_EVENTS, ActionNames.lua), or a
	-- value a row asked the client to load has arrived (Frames/Templates.lua). No list is built from
	-- nameAndIcon, since no list reads a name: it commits only so that the lists, which are drawn by
	-- any commit (DebindUI.Views), draw and ask the rows on screen again.
	NameAndIconChanged = Store.Fact(function(model)
		model.state.inputs.nameAndIcon = model.state.inputs.nameAndIcon + 1;
	end),
	-- A switch value moved (Core.SwitchValueSerial, polled by Frames/Switches.lua). No list is built from a
	-- value: it commits so that the rows on screen, drawn by any commit, ask their value again.
	SwitchValuesMoved = Store.Fact(function(model)
		model.state.inputs.switchValues = model.state.inputs.switchValues + 1;
	end),
	-- The stored entries changed (OnStoreChanged): the snapshots are built again from the store.
	StoreChanged = Store.Fact(function(model)
		model.state.inputs.store = model.state.inputs.store + 1;
		Storage.ForgetGone(model);
		StorageDetail.FillTicks(model);
		StorageDetail.CloseStale(model);
	end),
};

-- What the model reads outside the state: exists and groupExists answer whether an item or a group is
-- still in the data. What is worked out from the state is pulled as a derive function (Derive.lua):
-- lists holds every list sharing the selection, by the name a press gives (model.lists.layerList(model)).
function DebindUI.NewModel()
	local catalogEntries = {};
	for _, def in ipairs(DebindUI.CatalogSources.tabs) do
		catalogEntries[def.key] = Derive.New(Catalog.entriesSource(def));
	end
	return {
		state = State.New({
			inputs = State.Fixed({ profile = 0, spec = 0, nameAndIcon = 0, build = 0, suspended = 0, switchValues = 0, store = 0, gameSettings = 0 }),
			switches = State.Fixed(Switches.declaration),
			storage = State.Fixed(Storage.declaration),
			entryText = State.Fixed(EntryText.declaration),
			add = State.Fixed(StorageAdd.declaration),
			copy = State.Fixed(StorageCopy.declaration),
			paste = State.Fixed(StoragePaste.declaration),
			window = State.Fixed(Window.declaration),
			staticPopup = State.Fixed(StaticPopup.declaration),
			keyAssign = State.Fixed(KeyAssign.declaration),
			editMacro = State.Fixed(EditMacro.declaration),
			catalog = State.Fixed(Catalog.declaration),
			bindMode = State.Fixed(BindMode.declaration),
			help = State.Fixed(Help.declaration),
			helpPlace = State.Fixed(Help.placeDeclaration),
			overview = State.Fixed(Overview.declaration),
		}),
		allows = DebindUI.Allows,
		exists = Exists,
		groupExists = GroupExists,
		everyAction = Derive.New(Overview.everyActionSource),
		layerCounts = Derive.New(Overview.layerCountsSource),
		duplicates = Derive.New(CleanUp.countSource),
		catalogEntries = catalogEntries,
		catalogList = Derive.New(Catalog.listSource),
		switchUsage = Derive.New(Switches.usageSource),
		switchList = Derive.New(Switches.listSource),
		switchPlaces = Derive.New(Switches.placesSource),
		storageEntries = Derive.New(Storage.entriesSource),
		storageLive = Derive.New(Storage.liveSource),
		storageList = Derive.New(Storage.listSource),
		storageBuckets = Derive.New(StorageDetail.bucketsSource),
		storageMembers = Derive.New(StorageDetail.membersSource),
		storageGroups = Derive.New(StorageDetail.groupsSource),
		storageTally = Derive.New(StorageDetail.tallySource),
		storageDetail = Derive.New(StorageDetail.detailSource),
		storageSwitches = Derive.New(StorageSwitches.switchesSource),
		storageSwitchList = Derive.New(StorageSwitches.listSource),
		lists = {
			layerList = Derive.New(Overview.layerListSource),
			keyList = Derive.New(Overview.keyListSource),
		},
	};
end

function DebindUI.NewStore()
	local all = {};
	for _, set in ipairs({ handlers, Window.handlers, StaticPopup.handlers, KeyAssign.handlers, EditMacro.handlers, Catalog.handlers, BindMode.handlers, Help.handlers, CleanUp.handlers, Settings.handlers, Overview.handlers, Switches.handlers, Storage.handlers, StorageDetail.handlers, StorageSwitches.handlers, EntryText.handlers, StorageAdd.handlers, StorageCopy.handlers, StoragePaste.handlers }) do
		for name, handler in pairs(set) do
			if (all[name]) then
				error("DebindUI: two handlers for " .. name, 0);
			end
			all[name] = handler;
		end
	end
	return DebindUI.Store.New(all, DebindUI.NewModel());
end
