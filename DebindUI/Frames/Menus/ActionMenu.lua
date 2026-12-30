local _, DebindUI = ...;

-- The action menu drawn: ActionMenuTree's nodes turned into a Blizzard context menu, and the opening of
-- it for a right click (ListBinder's onMenu). Every row reads the values at the moment it is drawn, and
-- the client draws a row again on a refresh by running its initializers again without asking for the
-- menu to be made anew (Blizzard_Menu Menu.lua, ReinitializeAll), so a label, a colour or a count that
-- has to follow a press is set by an initializer of ours and not by the text the row was created with.
local ActionMenu = {};
DebindUI.ActionMenu = ActionMenu;

local Core = DebindUI.Core;
local L = Core.L;
local ActionMenuTree = DebindUI.ActionMenuTree;
local ActionText = DebindUI.ActionText;
local ActionTooltip = DebindUI.ActionTooltip;
local LayerNames = DebindUI.LayerNames;

local function HoldCount(node, copies)
	local count = 0;
	for i = 1, #copies do
		if (node.holds(copies[i])) then
			count = count + 1;
		end
	end
	return count;
end

-- A tick stands for every copy holding the value. A selection that splits shows none, and a press on it
-- is the menu's rule for a split.
local function AllHold(node, copies)
	return HoldCount(node, copies) == #copies;
end

local function IsSplit(node, copies)
	local count = HoldCount(node, copies);
	return count > 0 and count < #copies;
end

-- Whether a row below this one is split over the selection.
local function SplitBelow(node, copies)
	for _, child in ipairs(node.children or {}) do
		if (((child.kind == "radio" or child.kind == "checkbox") and IsSplit(child, copies)) or SplitBelow(child, copies)) then
			return true;
		end
	end
	return false;
end

-- How many of the selection have a value under a group row, where some row below it is split; nil when
-- none is. A group row without `active` has no value to count.
local function SplitCount(node, copies)
	if (#copies < 2 or node.active == nil or not SplitBelow(node, copies)) then
		return nil;
	end
	local count = 0;
	for i = 1, #copies do
		if (node.active(copies[i])) then
			count = count + 1;
		end
	end
	return count;
end

-- Every problem the copy has, asked once for each copy until a write lets the answers go
-- (state.issues): each group row picks its own out of the one list.
local function IssuesFor(state, copy)
	local issues = state.issues[copy];
	if (issues == nil) then
		issues = ActionMenuTree.IssuesOf(copy);
		state.issues[copy] = issues;
	end
	return issues;
end

-- The first problem the group has among the selection, as the code and the name its sentence takes.
local function IssueOf(node, state)
	if (node.issue == nil) then
		return nil;
	end
	for _, copy in ipairs(state.copies) do
		local code, name = node.issue(copy, IssuesFor(state, copy));
		if (code) then
			return code, name;
		end
	end
	return nil;
end

local function ColorOf(node, state)
	local code = IssueOf(node, state);
	if (code) then
		return ActionText.IssueColor(code);
	end
	if (node.active) then
		for _, copy in ipairs(state.copies) do
			if (node.active(copy)) then
				return BLUE_FONT_COLOR;
			end
		end
	end
	return HIGHLIGHT_FONT_COLOR;
end

-- The row's own lines under its label as the tooltip's title, then why it is locked, then the problem
-- the group has. Nil where it has nothing to say.
local function TooltipLinesOf(node, state)
	local lines = {};
	for _, line in ipairs(node.tooltip or {}) do
		lines[#lines + 1] = line;
	end
	local function Add(line)
		if (#lines > 0) then
			lines[#lines + 1] = { kind = "blank" };
		end
		lines[#lines + 1] = line;
	end
	if (node.blocked) then
		Add({ kind = "colored", text = node.blocked, color = RED_FONT_COLOR, wrap = true });
	end
	local code, name = IssueOf(node, state);
	if (code) then
		Add({ kind = "colored", text = ActionText.IssueSentence(code, name), color = ActionText.IssueColor(code), wrap = true });
	end
	return lines;
end

local function Decorate(description, node, state)
	local copies = state.copies;
	if (node.blocked) then
		description:SetEnabled(false);
	elseif (node.enabled) then
		description:SetEnabled(function()
			return node.enabled(copies);
		end);
	end
	if (node.kind == "submenu" or node.active or node.issue) then
		description:AddInitializer(function(frame)
			local count = SplitCount(node, copies);
			frame.fontString:SetTextToFit(count and format("%s %s", node.label, format(L["MENU_MIXED_COUNT"], count)) or node.label);
			frame.fontString:SetTextColor(ColorOf(node, state):GetRGB());
		end);
	end
	if (node.tooltip or node.blocked or node.issue) then
		description:SetTooltip(function(tooltip, elementDescription)
			GameTooltip_SetTitle(tooltip, MenuUtil.GetElementText(elementDescription));
			ActionTooltip.WriteLines(tooltip, TooltipLinesOf(node, state));
		end);
	end
end

-- What a click on the row does, as the client's responder; nil for a row that does nothing.
--
-- A row with an `apply` is written on every copy of the selection and the core is told once, after
-- them all. A box that does not hold on every copy is turned on for all of them first and off by the
-- next click. A row with a `press` calls it with the selection and leaves the core to it: the press
-- does its own writes. A button closes the menu, a radio or a box keeps it open and draws again.
--
-- **What the responder returns is the client's answer, and the press's answer is dropped**: a press
-- answers what the core did (Move to answers the copies MoveActions hands back), and a value the client
-- does not know as a response leaves the menu open. A node that has to act on its own answer does it inside its press.
--
-- A row with a `prompt` or a `confirm` asks its question and closes the menu: the write is the answer's
-- (StaticPopup.Kinds[kind].answers), never run from here. A row with a `window` asks for it and closes the
-- menu; the window stands over the selection, not over the copies of this menu. A row with a `help` hands its
-- page on and closes the menu, and a row with a `findSwitch` its name.
local function Responder(node, state)
	local copies = state.copies;
	if (node.help) then
		return function()
			state.showHelp(node.help);
		end;
	end
	if (node.findSwitch) then
		return function()
			state.findSwitch(node.findSwitch);
		end;
	end
	if (node.window) then
		return function()
			state.open(node.window);
		end;
	end
	if (node.prompt or node.confirm) then
		return function()
			state.ask((node.prompt or node.confirm).kind, copies, node.confirm and node.confirm.targets);
		end;
	end
	local keepsOpen = node.kind == "radio" or node.kind == "checkbox";
	if (node.apply) then
		return function()
			local on = node.kind ~= "checkbox" or not AllHold(node, copies);
			for i = 1, #copies do
				node.apply(copies[i], on);
			end
			Core.UpdateActions(copies);
			state.issues = {};
			return MenuResponse.Refresh;
		end;
	elseif (node.press) then
		return function()
			node.press(copies);
			state.issues = {};
			if (keepsOpen) then
				return MenuResponse.Refresh;
			end
		end;
	end
	return nil;
end

-- What a way into a help page looks like: the map's (i), and the title in the green every link in a page
-- body carries (tools/build-help.js). The icon is a glyph of the row's text, which takes no highlight; the
-- row's own highlight is what answers the mouse.
local function HelpLinkText(title)
	return CreateSimpleTextureMarkup([[Interface\common\help-i]], 28, 28) .. GREEN_FONT_COLOR:WrapTextInColorCode(title);
end

local function Add(parent, node, state)
	local kind = node.kind;
	if (kind == "title") then
		return parent:CreateTitle(node.label, node.color);
	elseif (kind == "divider") then
		return parent:CreateDivider();
	end
	local description;
	if (kind == "radio" or kind == "checkbox") then
		local function IsSelected()
			return AllHold(node, state.copies);
		end
		local respond = Responder(node, state);
		description = kind == "radio" and parent:CreateRadio(node.label, IsSelected, respond)
			or parent:CreateCheckbox(node.label, IsSelected, respond);
	elseif (node.help) then
		description = parent:CreateButton(HelpLinkText(node.label), Responder(node, state));
	else
		description = parent:CreateButton(node.label, Responder(node, state));
	end
	Decorate(description, node, state);
	for _, child in ipairs(node.children or {}) do
		Add(description, child, state);
	end
	return description;
end

-- The nodes drawn as a menu over `copies`, opened at the cursor on `owner`, which closes it when it is
-- hidden. `ask(kind, copies, targets)` is where a row with a question hands it on, `open(window)` where
-- a row that opens a window does, `showHelp(page)` where a way into a help page does, and `findSwitch(name)`
-- where a way to a switch in Storage does.
function ActionMenu.Show(owner, nodes, copies, ask, open, showHelp, findSwitch)
	local state = { copies = copies, issues = {}, ask = ask, open = open, showHelp = showHelp,
		findSwitch = findSwitch };
	return MenuUtil.CreateContextMenu(owner, function(_, root)
		for _, node in ipairs(nodes) do
			Add(root, node, state);
		end
	end);
end

-- The menu over `copies`, in the order they are to be acted on. A heading with nothing to offer opens
-- none.
function ActionMenu.Open(owner, copies, context)
	local nodes = ActionMenuTree.Build(copies, context);
	if (nodes == nil) then
		return nil;
	end
	return ActionMenu.Show(owner, nodes, copies, context.ask, context.open, context.showHelp, context.findSwitch);
end

-- The layers Move to and Copy to offer, in the order the tabs stand: the ones the reader can open, as
-- the layer tabs name them (Overview.SideTabs, LayerNames).
function ActionMenu.Destinations()
	local Overview = DebindUI.Overview;
	local destinations = {};
	for tab = 1, 2 do
		for _, sideTab in ipairs(Overview.SideTabs(tab, 0)) do
			local label = LayerNames.LayerLabel(tab, sideTab.side);
			destinations[#destinations + 1] = {
				layerID = Overview.LayerAt(tab, sideTab.side),
				label = sideTab.offSpec and format(L["INACTIVE_SPEC_LABEL"], label) or label,
			};
		end
	end
	return destinations;
end

-- What the key list's rows say of the layer they stand in, which no other list mixes: the layer's name
-- when the whole selection stands in one.
local function SharedLayerLabel(copies)
	local layerID = copies[1].layerID;
	for i = 2, #copies do
		if (copies[i].layerID ~= layerID) then
			return nil;
		end
	end
	return LayerNames.LayerLabel(DebindUI.Overview.Tabs(layerID));
end

-- What ListBinder opens a menu with: `request` is the model's (Overview.PressForMenu) and `list` the
-- list as applied. `answers` is { pick, ask, open, showHelp, findSwitch }, what the menu's rows hand their
-- results to: the window sends the copies a press made to the store as the picks (ActionMenuTree's context), a
-- question a row asks as the store's question, a window a row asks for as the store's ask to open it, a page a
-- row leads to as the store's ShowHelp, and a switch a row leads to as FindSwitchInStorage.
function ActionMenu.OpenForRequest(owner, request, list, answers)
	local copies = list.Picks();
	local isHeader = request.kind == "header";
	local context = isHeader and ActionMenuTree.HeaderContext(list.built.groupInfo[request.key]) or { kind = "row" };
	context.list = request.list;
	context.destinations = ActionMenu.Destinations();
	context.pick = answers.pick;
	context.ask = answers.ask;
	context.open = answers.open;
	context.showHelp = answers.showHelp;
	context.findSwitch = answers.findSwitch;
	if (not isHeader and request.list == "keyList") then
		context.layerLabel = SharedLayerLabel(copies);
	end
	return ActionMenu.Open(owner, copies, context);
end
