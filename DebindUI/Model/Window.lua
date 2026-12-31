local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

local Window = {};
DebindUI.Window = Window;

Window.declaration = {
	open = false,
	-- The panel the window shows, a key of Window.PANELS. It outlives the window being closed.
	panel = "overview",
	-- Whether the settings screen is up. It stands over `panel`, which stays the panel to go back to. It is no
	-- panel of its own (Window.PANELS): the tabs hold what the reader made, and this is how the addon runs.
	settings = false,
	-- Whether the balloon that points at the gear is still to be read, which is not whether it stands
	-- (Window.SettingsTip): from the window opening until the reader closes it once for the account
	-- (`tipsSeen.settingsGear`).
	settingsTip = false,
	-- The panels whose tab is dark, { [key] = true }, read from the client when the window first opens and not
	-- again: what the session was started with is what the tabs stand on.
	disabledPanels = NONE,
	-- Whether the reader asked for the help plate, which is not whether one stands (Window.HelpPlate): the plate
	-- is one panel's, and the asking crosses to the next panel that has one. A reader who asked for the plate is
	-- asking about the window, so it stands on every panel that has one, and the Storage panel, which has none to
	-- show, does not withdraw the asking. Only the (?) pressed again, ESC on a plate that stands and the window
	-- closing clear it.
	helpPlateWanted = false,
	-- A request to empty the cursor, made when a drop was taken (Overview's DropAction). One-shot: the table's
	-- identity is the request, a new table each time, and the window's Apply empties the cursor when it sees a
	-- table it has not handled. Handling it does not clear it. A close discards a request not yet carried out:
	-- one left over a close could be carried out at a later Apply and empty whatever is held then. The cost is a
	-- drop and a close folded into one flush, which leaves the cursor loaded.
	clearCursor = NONE,
};

-- The tabs along the bottom of the window, left to right: the panel each opens, the name on the tab (an
-- L key) and what the tab's tooltip says. `helpPlate` is set on the panels that have a (?) and a plate
-- (Frames/HelpPlate.lua holds what each one points at).
Window.PANELS = {
	{ key = "overview", title = "OVERVIEW", desc = "OVERVIEW_DESC", helpPlate = true },
	{ key = "switches", title = "SWITCHES", desc = "SWITCHES_DESC", helpPlate = true },
	{ key = "storage", title = "STORAGE_TITLE", desc = "STORAGE_MENU_DESC" },
};

-- The panels whose tab cannot be picked, asked of the client. The Storage panel reads what DebindStorage
-- keeps, so its tab is dark while the client has that addon switched off or does not have it.
local function ReadDisabledPanels()
	local disabled = {};
	if (not DebindUI.Core.StoreEnabled()) then
		disabled.storage = true;
	end
	return disabled;
end

-- Whether the tab of a panel can be picked, as the window was opened on it.
function Window.PanelEnabled(model, key)
	local disabled = model.state.window.disabledPanels;
	return not (disabled ~= nil and disabled[key]);
end

local function PanelOf(key)
	for _, panel in ipairs(Window.PANELS) do
		if (panel.key == key) then
			return panel;
		end
	end
	return nil;
end

local function IsPanel(key)
	return PanelOf(key) ~= nil;
end

-- What the window shows: "settings", or the panel, a key of Window.PANELS.
function Window.Shown(model)
	local node = model.state.window;
	return node.settings and "settings" or node.panel;
end

-- The panel whose plate stands, a key of Window.PANELS, or nil. Worked out and not kept: the plate stands
-- while the window is up on a panel that has one and the reader has asked for it.
function Window.HelpPlate(model)
	local node = model.state.window;
	if (not (node.open and node.helpPlateWanted) or node.settings) then
		return nil;
	end
	local panel = PanelOf(node.panel);
	if (panel ~= nil and panel.helpPlate) then
		return panel.key;
	end
	return nil;
end

-- Whether the balloon at the gear stands. Not over the settings screen: it hangs from the gear down over that
-- screen's [Defaults] and [Reload UI] and would take their clicks. Pressing the gear is not closing the balloon,
-- so it stands again on the panel the reader goes back to.
function Window.SettingsTip(model)
	local node = model.state.window;
	return node.settingsTip and not node.settings;
end

-- A request for a menu (Overview.PressForMenu) or to show a row is one the window's click made, and
-- nothing is left to handle it once the window is gone: left standing, the window opening again would
-- open a menu nobody asked for. The question a static popup asks is withdrawn the same way, and no
-- answer is written. The popup comes down with the flush after this, one frame after the window, and
-- nothing closes it sooner on purpose: a person cannot answer inside that frame (ESC goes to the popup
-- before the window, and the game menu is a click of its own), and an answer that does arrive names a
-- question already withdrawn, which AnswerPopup drops. The help plate is not owed to the window's next
-- opening either.
local function Close(model)
	model.state.window.open = false;
	model.state.window.settings = false;
	-- Going down with the window is not being closed: the balloon has not been read, and stands again.
	model.state.window.settingsTip = false;
	model.state.window.helpPlateWanted = false;
	model.state.window.clearCursor = nil;
	model.state.overview.menuRequest = nil;
	DebindUI.Overview.ClearReveals(model.state.overview);
	DebindUI.StaticPopup.Close(model);
	DebindUI.Switches.CloseMergeRequest(model);
	DebindUI.KeyAssign.Close(model);
	DebindUI.EditMacro.Close(model);
	DebindUI.Catalog.Close(model);
	DebindUI.BindMode.Cancel(model);
	DebindUI.EntryText.Close(model);
	DebindUI.StorageAdd.Close(model);
	DebindUI.StoragePaste.Close(model);
	DebindUI.StorageCopy.Close(model);
	DebindUI.Storage.ForgetRequests(model);
end

-- What stands over the overview's picks or points at its rows goes with it: the windows over the selection
-- would be on a panel nobody sees. The question a static popup asks is not the panel's, and stays, unless
-- its kind names the panel it belongs to: a switch question left over the overview would answer into a
-- list nobody is looking at. The bind mode lets the window show nothing else (BindMode.Allows), so it is never
-- on here.
local function LeaveShown(model)
	DebindUI.StaticPopup.CloseForPanel(model, Window.Shown(model));
	DebindUI.Switches.CloseMergeRequest(model);
	model.state.overview.menuRequest = nil;
	DebindUI.Overview.ClearReveals(model.state.overview);
	DebindUI.KeyAssign.Close(model);
	DebindUI.EditMacro.Close(model);
	DebindUI.Catalog.Close(model);
	DebindUI.EntryText.Close(model);
	DebindUI.StorageAdd.Close(model);
	DebindUI.StoragePaste.Close(model);
	DebindUI.Storage.ForgetRequests(model);
end

-- A function and not only the handler's body: a command that takes the window to a panel on its way (Switches'
-- GoToAction) goes by the same rules.
function Window.SelectPanel(model, panel)
	if (not IsPanel(panel)) then
		error("DebindUI: SelectPanel with " .. tostring(panel) .. ", which is no panel", 0);
	end
	local node = model.state.window;
	if (Window.Shown(model) == panel) then
		return;
	end
	if (not Window.PanelEnabled(model, panel)) then
		return;
	end
	-- The store is a load-on-demand addon, loaded when its panel is first asked for. A panel is not shown
	-- without the store: one that cannot be loaded leaves the window where it was.
	if (panel == "storage" and not DebindUI.Core.LoadStore()) then
		return;
	end
	node.panel = panel;
	node.settings = false;
	-- helpPlateWanted is left alone: it crosses to the next panel with a plate (its declaration says why).
	LeaveShown(model);
end

local function SetSettings(model, up)
	if (model.state.window.settings ~= up) then
		model.state.window.settings = up;
		LeaveShown(model);
	end
end

local function Open(model)
	model.state.window.open = true;
	if (model.state.window.disabledPanels == nil) then
		model.state.window.disabledPanels = ReadDisabledPanels();
	end
	local seen = DebindUI.GetUIVars().tipsSeen;
	model.state.window.settingsTip = not (seen and seen.settingsGear);
	DebindUI.Overview.LoadSort(model);
	DebindUI.StorageDetail.LoadView(model);
	DebindUI.Catalog.LoadFilters(model);
end

Window.handlers = {
	ToggleWindow = DebindUI.Store.Intent(function(model)
		if (model.state.window.open) then
			Close(model);
		else
			Open(model);
		end
	end),
	-- The panel is taken as its tab takes it, so what stands over another panel goes the same way.
	ShowOverview = DebindUI.Store.Intent(function(model)
		if (not model.state.window.open) then
			Open(model);
		end
		Window.SelectPanel(model, "overview");
	end),
	-- `/deb settings`. Opening the window over it leaves the panel the reader was on to go back to.
	ShowSettings = DebindUI.Store.Intent(function(model)
		if (not model.state.window.open) then
			Open(model);
		end
		SetSettings(model, true);
	end),
	-- The gear, and the screen's own [Back]. One that arrives for a closed window is dropped, and the screen is
	-- not owed to its next opening.
	ToggleSettings = DebindUI.Store.Intent(function(model)
		if (model.state.window.open) then
			SetSettings(model, not model.state.window.settings);
		end
	end),
	-- The reader closed the balloon at the gear. Kept with the window's own variables and for the account: it
	-- belongs to the person reading, so another character is not told the same thing again.
	CloseSettingsTip = DebindUI.Store.Intent(function(model)
		model.state.window.settingsTip = false;
		local vars = DebindUI.GetUIVars();
		vars.tipsSeen = vars.tipsSeen or {};
		vars.tipsSeen.settingsGear = true;
	end),
	CloseWindow = DebindUI.Store.Intent(Close),
	-- The (?) of a panel that has a plate. A closed window has no (?) to press, so a command that arrives for
	-- one is dropped and the plate is not owed to its next opening.
	ToggleHelpPlate = DebindUI.Store.Intent(function(model)
		local node = model.state.window;
		if (node.open) then
			node.helpPlateWanted = not node.helpPlateWanted;
		end
	end),
	SelectPanel = DebindUI.Store.Intent(function(model, command)
		Window.SelectPanel(model, command.panel);
	end),
	-- ESC reached the main window. It closes the first window of ours that stands, in this order, and the
	-- main window when none does. The copy window comes first: it opens from a press made over the name, the
	-- paste or the add window as readily as over the panel, so it is the one most likely put up last, and it
	-- outlives the panel, so it can stand alone over another. The name, paste and add windows of the Storage
	-- panel come next: they stand on a panel the others never stand on and each closes the other two as it
	-- opens, so at most one of them stands and their order among themselves is only a choice. The static popup
	-- takes ESC before this (hideOnEscape). The key assign window reads the keyboard itself and takes ESC before
	-- it gets here; it is in the order all the same, so that an ESC that does reach this does not take the main
	-- window down with it. The catalog is last of them, after the macro window as in v1. The bind mode stands
	-- with none of them, and ESC with nothing else to close ends it without writing what it held. The settings
	-- screen is after all of them, since showing it closes what stood over the panel, and ESC there goes back to
	-- the panel. The help
	-- plate is before all of them, as in v1: its canvas covers the window, so while it stands nothing under it
	-- can be pressed and it is what the reader is looking at. A window opened beside the main one after the
	-- plate went up (the catalog stands outside the canvas, and its rows open the macro window) still comes after
	-- it here. Asked of the plate that stands and not of the asking: on a panel with no plate the asking is only
	-- owed to the next panel, and ESC there is the next rung's. What the window is taking from the cursor is the
	-- next rung, `holding` as the frame found it when ESC was pressed (PressRow's modifiers are carried the same
	-- way): true only while the window offers to take a drop (Window:DropEntry), which is when the glow stands, so
	-- a cursor the window is not offering for (the bind mode, another panel) leaves ESC to the rungs below. With
	-- the plate gone nothing under it can be pressed, and the thing in the hand is what the reader is looking at
	-- after it. The rung empties the cursor by the clearCursor request.
	Escape = DebindUI.Store.Intent(function(model, command)
		if (Window.HelpPlate(model) ~= nil) then
			model.state.window.helpPlateWanted = false;
		elseif (command.holding) then
			model.state.window.clearCursor = {};
		elseif (DebindUI.StorageCopy.IsOpen(model)) then
			DebindUI.StorageCopy.Close(model);
		elseif (DebindUI.EntryText.IsOpen(model)) then
			DebindUI.EntryText.Close(model);
		elseif (DebindUI.StoragePaste.IsOpen(model)) then
			DebindUI.StoragePaste.Close(model);
		elseif (DebindUI.StorageAdd.IsOpen(model)) then
			DebindUI.StorageAdd.Close(model);
		elseif (DebindUI.EditMacro.IsOpen(model)) then
			DebindUI.EditMacro.Escape(model);
		elseif (DebindUI.KeyAssign.IsOpen(model)) then
			DebindUI.KeyAssign.Close(model);
		elseif (DebindUI.Catalog.IsOpen(model)) then
			DebindUI.Catalog.Close(model);
		elseif (DebindUI.BindMode.IsOn(model)) then
			DebindUI.BindMode.Cancel(model);
		elseif (model.state.window.settings) then
			SetSettings(model, false);
		else
			Close(model);
		end
	end),
};
