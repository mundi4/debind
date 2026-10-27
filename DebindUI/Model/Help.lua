local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The help window: one page up at a time, the pages left behind it, and where this one is scrolled to. It
-- stands over nothing. It opens without the main window (the changelog at login), outlives it, and no close
-- of the main window or change of the selection touches it; what closes it is its own close, ESC and the
-- client's sweep (Frames/Help.lua).
--
-- The pages are the core's (Core.HELP_SECTIONS, generated from docs/ingamehelp/index.md), their words the
-- core's locale (Core.L, generated from docs/ingamehelp/<locale>/).
local Help = {};
DebindUI.Help = Help;

Help.declaration = {
	-- The name of the page up, nil when the window is closed.
	topic = NONE,
	-- The pages the reader has left, newest last: { name =, scroll = }. A value, replaced whole.
	history = NONE,
};

-- Where the page up is scrolled to, as the frame last said (ScrollHelp): the frame writes what it has here
-- and reads it back to put a page at the place a Back returns to. A node of its own, because it moves at
-- every step of a scroll and the main window, which reads only whether the help is open (Views.Window),
-- must not be drawn for each of them.
Help.placeDeclaration = {
	scroll = 0,
};

-- By name. Built at first use, since the sections are the core's. Cut once per load of this file: a page's
-- words do not change while the game runs.
local topics;

local function Topics()
	if (topics == nil) then
		topics = {};
		for _, section in ipairs(DebindUI.Core.HELP_SECTIONS) do
			for _, topic in ipairs(section.topics) do
				topics[topic.name] = topic;
			end
		end
	end
	return topics;
end

-- A page's title, which is the words every way into it carries (the picker lists the page by it): a
-- second name given at an entrance would be a second answer. Raises for a name that is no page, as the
-- intents do.
function Help.TitleOf(name)
	local topic = Topics()[name];
	if (topic == nil) then
		error("DebindUI: no help page named " .. tostring(name), 0);
	end
	return DebindUI.Core.L[topic.title];
end

function Help.IsOpen(model)
	return model.state.help.topic ~= nil;
end

function Help.Close(model)
	local node = model.state.help;
	node.topic = nil;
	node.history = nil;
	model.state.helpPlace.scroll = 0;
end

-- A page body cut into the blocks the window lays out one text each (writing-a-help-page.md, the shape of
-- a body). A line starting "# " is a heading, "> " a note, "1. " or "- " an item, each two leading
-- spaces one level of nesting. A blank line ends a block; any other line joins the block before it with a
-- space. "1.5 seconds" is no item: the marker is followed by a space. Escapes (|cn, |H) are left for the
-- text to draw.
--
-- A continuation line that itself starts "- " or "2. " would be cut as an item, and none reaches here: the
-- generator (tools/build-help.js) writes each block on one line, and cuts the source the same way.
function Help.Parse(text)
	local blocks = {};
	local current;
	for line in (text .. "\n"):gmatch("(.-)\r?\n") do
		local indent, rest = line:match("^( *)(.-)%s*$");
		local heading = rest:match("^#%s+(.*)$");
		local note = rest:match("^>%s+(.*)$");
		local marker, itemText = rest:match("^(%d+%.)%s+(.*)$");
		if (not marker) then
			marker, itemText = rest:match("^(%-)%s+(.*)$");
		end
		if (rest == "") then
			current = nil;
		elseif (heading) then
			blocks[#blocks + 1] = { kind = "heading", text = heading };
			current = nil;
		elseif (note) then
			current = { kind = "note", text = note };
			blocks[#blocks + 1] = current;
		elseif (marker) then
			current = { kind = "item", marker = marker, level = math.floor(#indent / 2), text = itemText };
			blocks[#blocks + 1] = current;
		elseif (current) then
			current.text = current.text .. " " .. rest;
		else
			current = { kind = "paragraph", text = rest };
			blocks[#blocks + 1] = current;
		end
	end
	return blocks;
end

-- A page's text does not change while the game runs, so its blocks are cut once. The window draws a page
-- from the same table every time, which is how it knows it has drawn it.
local blocksOf = {};

local function BlocksOf(name)
	local blocks = blocksOf[name];
	if (blocks == nil) then
		blocks = Help.Parse(DebindUI.Core.L[Topics()[name].body]);
		blocksOf[name] = blocks;
	end
	return blocks;
end

-- The page picker's rows in the order index.md sets: a title row for a section that has a name, a divider
-- between sections when the later one has none, and a page row for each page. One table for good, since the
-- window rebuilds its menu only when this is another table.
local menu;

function Help.Menu()
	if (menu == nil) then
		local L = DebindUI.Core.L;
		menu = {};
		for index, section in ipairs(DebindUI.Core.HELP_SECTIONS) do
			if (section.title) then
				menu[#menu + 1] = { title = L[section.title] };
			elseif (index > 1) then
				menu[#menu + 1] = { divider = true };
			end
			for _, topic in ipairs(section.topics) do
				menu[#menu + 1] = { name = topic.name, text = L[topic.title] };
			end
		end
	end
	return menu;
end

-- What the window draws: { shown = false } while it is closed, otherwise the page.
function Help.View(model)
	local node = model.state.help;
	if (node.topic == nil) then
		return { shown = false };
	end
	local history = node.history;
	return {
		shown = true,
		topic = node.topic,
		title = Help.TitleOf(node.topic),
		blocks = BlocksOf(node.topic),
		menu = Help.Menu(),
		scroll = model.state.helpPlace.scroll,
		canGoBack = history ~= nil and #history > 0,
	};
end

-- Raises, where silence would hide a typo in the name an entrance passes. A link inside a page
-- cannot name a missing page: tools/build-help.js refuses one in every locale, and static/help fails when
-- the generated files differ from what it writes.
local function CheckTopic(name)
	if (Topics()[name] == nil) then
		error("DebindUI: no help page named " .. tostring(name), 0);
	end
end

-- Another page is put on, the one it replaces is kept to go back to. The same page again is that page from
-- its top, and keeps nothing to go back to.
local function Show(model, name)
	CheckTopic(name);
	local node = model.state.help;
	if (node.topic ~= nil and node.topic ~= name) then
		local history = {};
		for i, entry in ipairs(node.history or {}) do
			history[i] = entry;
		end
		history[#history + 1] = { name = node.topic, scroll = model.state.helpPlace.scroll };
		node.history = history;
	end
	node.topic = name;
	model.state.helpPlace.scroll = 0;
end

-- The page the login opens while the account has not read it (Core.ShowChangelogIfUnread).
Help.CHANGELOG = "changelog";

Help.handlers = {
	ShowHelp = DebindUI.Store.Intent(function(model, command)
		Show(model, command.name);
	end),
	-- The core's request at login. Asked again at each zone change until the page has been on screen
	-- (DebindUIHelpMixin:Apply raises the number then), so it is a request and not a reader's own: a page
	-- the reader has up, this one or another, is left where it is. The reader who opens the changelog from
	-- the picker reads it all the same.
	ShowChangelog = DebindUI.Store.Intent(function(model)
		if (not Help.IsOpen(model)) then
			Show(model, Help.CHANGELOG);
		end
	end),
	-- An entrance pressed again closes the page it opened, and another page swaps in.
	ToggleHelp = DebindUI.Store.Intent(function(model, command)
		if (model.state.help.topic == command.name) then
			Help.Close(model);
		else
			Show(model, command.name);
		end
	end),
	HelpBack = DebindUI.Store.Intent(function(model)
		local node = model.state.help;
		local history = node.history;
		if (node.topic == nil or history == nil or #history == 0) then
			return;
		end
		local entry = history[#history];
		local rest = {};
		for i = 1, #history - 1 do
			rest[i] = history[i];
		end
		node.history = #rest > 0 and rest or nil;
		node.topic = entry.name;
		model.state.helpPlace.scroll = entry.scroll;
	end),
	CloseHelp = DebindUI.Store.Intent(Help.Close),
	-- The page was scrolled. Sent as it moves, so that a Back can return to the place it was left at. Dropped
	-- while the window is closed, when there is no page for it to be a place on.
	ScrollHelp = DebindUI.Store.Intent(function(model, command)
		if (type(command.offset) ~= "number" or command.offset < 0) then
			error("DebindUI: ScrollHelp with " .. tostring(command.offset) .. ", which is no place on a page", 0);
		end
		if (Help.IsOpen(model)) then
			model.state.helpPlace.scroll = command.offset;
		end
	end),
};
