local _, DebindUI = ...;

-- The settings screen: what stands on it, in order, and what each row reads and writes of the core's options
-- (`OPTIONS` in Debind/Options.lua). It keeps nothing: a value is asked of the core at every draw, and a
-- change goes to `SetOption`, whose write comes back as ProfileChanged and draws the row again. Whether the
-- screen is up is the window's (`state.window.settings`).
--
-- What a row says is the frame's (Frames/Settings.lua), by the row's `id`: most of the words are the client's
-- own, which a model file may not read (tools/check-model.js).
local Settings = {};
DebindUI.Settings = Settings;

-- One dropdown over two options: when the keys bound to the action buttons go back. The two situations do not
-- depend on each other, so each value names an answer to both.
local ACTION_BUTTON_KEYS = {
	{ value = "replacedBar", giveBackOnReplacedBar = true, giveBackInPetBattle = false },
	{ value = "petBattles", giveBackOnReplacedBar = false, giveBackInPetBattle = true },
	{ value = "both", giveBackOnReplacedBar = true, giveBackInPetBattle = true },
	{ value = "never", giveBackOnReplacedBar = false, giveBackInPetBattle = false },
};

local function ReadActionButtonKeys()
	local Core = DebindUI.Core;
	local replacedBar, petBattle = Core.GetOption("giveBackOnReplacedBar"), Core.GetOption("giveBackInPetBattle");
	for _, choice in ipairs(ACTION_BUTTON_KEYS) do
		if (choice.giveBackOnReplacedBar == replacedBar and choice.giveBackInPetBattle == petBattle) then
			return choice.value;
		end
	end
end

local function WriteActionButtonKeys(value)
	for _, choice in ipairs(ACTION_BUTTON_KEYS) do
		if (choice.value == value) then
			DebindUI.Core.SetOption("giveBackOnReplacedBar", choice.giveBackOnReplacedBar);
			DebindUI.Core.SetOption("giveBackInPetBattle", choice.giveBackInPetBattle);
			return;
		end
	end
	error("DebindUI: actionButtonKeys does not take " .. tostring(value), 0);
end

-- The rows by section. A row of `option` is that option's, its values the core's; `each` makes one row for each
-- name the option has. `page` is the help page a link opens: under the section it explains, since a reader who
-- has not met a setting's name yet cannot know to look for its page among the help window's titles.
--
-- **The mode and nothing else of Hover Cast.** It is turned off per action, not here
-- (`which-action-a-key-runs.md` section 1): an account-wide off would have to be beaten by the actions carried over
-- from the unit frame condition, and a value the account cannot hold is one value fewer than a value every one
-- of those actions has to override.
local LAYOUT = {
	{ kind = "header", id = "casting" },
	{ kind = "check", option = "selfCast" },
	{ kind = "check", option = "focusCast" },
	{ kind = "choice", option = "hoverCastMode" },
	{ kind = "link", page = "hover-cast" },
	{ kind = "link", page = "targeting" },
	{ kind = "header", id = "keysGivenBack" },
	{ kind = "choice", option = "giveBackWhenNoActionRuns", values = { true, false } },
	{ kind = "choice", id = "actionButtonKeys", values = { "replacedBar", "petBattles", "both", "never" },
		read = ReadActionButtonKeys, write = WriteActionButtonKeys },
	{ kind = "check", option = "giveBackInBindingContext" },
	{ kind = "link", page = "keys-given-back" },
	{ kind = "header", id = "excludePlayer" },
	{ kind = "check", option = "excludePlayer", each = "members" },
	{ kind = "header", id = "unitFrames" },
	{ kind = "choice", option = "unitframeUseMouseDown" },
	{ kind = "group", id = "blizzardFrames" },
	{ kind = "check", option = "blizzardFrames", each = "members", indent = true },
	{ kind = "group", id = "addonFrames" },
	{ kind = "check", option = "addonFrames", each = "packs", indent = true },
	{ kind = "check", option = "otherAddonFrames", indent = true },
	{ kind = "header", id = "miscellaneous" },
	{ kind = "check", option = "switchMessages" },
	{ kind = "slider", option = "stateDriverPeriod" },
};

-- The rows without their values, made once: the option table does not change while the game runs, and neither
-- does which addons are installed.
local rows;

local function NewRow(built, entry, member, label)
	local row = { kind = entry.kind, id = entry.id or entry.option, option = entry.option, member = member, label = label,
		page = entry.page, indent = entry.indent, values = entry.values, read = entry.read, write = entry.write };
	if (entry.option ~= nil) then
		local about = DebindUI.Core.DescribeOption(entry.option);
		row.values = row.values or about.values;
		row.min, row.max, row.step = about.min, about.max, about.step;
	end
	built[#built + 1] = row;
end

local function Rows()
	if (rows == nil) then
		local built = {};
		for _, entry in ipairs(LAYOUT) do
			if (entry.each == "members") then
				for _, member in ipairs(DebindUI.Core.DescribeOption(entry.option).members) do
					NewRow(built, entry, member);
				end
			elseif (entry.each == "packs") then
				for _, pack in ipairs(DebindUI.Core.InstalledKnownPacks()) do
					NewRow(built, entry, pack.addon, pack.title);
				end
			else
				NewRow(built, entry);
			end
		end
		rows = built;
	end
	return rows;
end

local function ValueOf(row)
	if (row.read) then
		return row.read();
	elseif (row.option) then
		return DebindUI.Core.GetOption(row.option, row.member);
	end
	return nil;
end

-- { rows, reload }: every row in order with its `value`, the same rows in the same places at every draw, and
-- whether a change waits for the UI to be reloaded.
function Settings.View()
	local view = { rows = {}, reload = DebindUI.Core.IsReloadRequired() };
	for i, row in ipairs(Rows()) do
		view.rows[i] = { kind = row.kind, id = row.id, member = row.member, label = row.label, page = row.page, indent = row.indent,
			values = row.values, min = row.min, max = row.max, step = row.step, value = ValueOf(row) };
	end
	return view;
end

Settings.handlers = {
	-- The reader gave the row of `id` (and `member`) another value. A value the row does not take raises, here
	-- or in the core: a control only offers what the row holds.
	ChangeSetting = DebindUI.Store.Intent(function(_, command)
		for _, row in ipairs(Rows()) do
			if (row.id == command.id and row.member == command.member and ValueOf(row) ~= nil) then
				if (row.write) then
					row.write(command.value);
				else
					DebindUI.Core.SetOption(row.option, command.value, row.member);
				end
				return;
			end
		end
		error("DebindUI: ChangeSetting names no setting: " .. tostring(command.id) .. ", " .. tostring(command.member), 0);
	end),
	-- What a row says of the game's own settings may have moved (Frames/Settings.lua). Nothing is worked out
	-- from it: it commits so that the screen, which reads the client as it draws, is drawn again.
	GameSettingsChanged = DebindUI.Store.Fact(function(model)
		model.state.inputs.gameSettings = model.state.inputs.gameSettings + 1;
	end),
};
