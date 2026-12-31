local _, DebindUI = ...;

local ActionText = {};
DebindUI.ActionText = ActionText;

local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- One place for the blue, so everything that marks an arrived action draws the same one and a second
-- copy cannot be left behind when it moves. A name says two things by its colour already (grey and
-- this blue), and a third does not go on it.
ActionText.IMPORTED_FONT_COLOR = BRIGHTBLUE_FONT_COLOR;

-- A key the bind mode holds and has not set yet. Not the blue above: an arrival is "not accepted yet" on a
-- name, and a key that is set only when [Done] is pressed is a different thing on the same row.
ActionText.PENDING_FONT_COLOR = GREEN_FONT_COLOR;

-- The account-wide layer is not a class and takes the one colour no class owns: white is a priest, gold is
-- close enough to a rogue to be read as one, and grey is what the window paints something that is off.
ActionText.ACCOUNT_COLOR = ITEM_QUALITY_COLORS[Enum.ItemQuality.Artifact].color;

-- A class's colour, the normal font's where the client has none for the name it was given. **A class nobody plays
-- here is grey** (owner, `importing-switches-row-by-row.md` 2-4), whatever colour the client keeps for it: the
-- colours are few, and a class this client adds later can be given the same one, so the name would read as that class.
function ActionText.ClassColor(classFile)
	if (not Core.PlayableClassID(classFile)) then
		return GRAY_FONT_COLOR;
	end
	return GetClassColorObj(classFile) or NORMAL_FONT_COLOR;
end

-- The colour of a row naming a layer's owner, from the key the model gave it (Switches.AccountRow): the
-- account-wide layer's, a class's, or white where the owner's class is not known.
function ActionText.OwnerColor(colorKey)
	if (colorKey == "account") then
		return ActionText.ACCOUNT_COLOR;
	elseif (colorKey == nil) then
		return HIGHLIGHT_FONT_COLOR;
	end
	return ActionText.ClassColor(colorKey);
end

-- Only the names and the tooltip titles: which type takes which unit is the core's (`ActionTakesUnit`).
ActionText.UNIT_LABELS = {
	player = { name = L["UNIT_PLAYER"] },
	pet = { name = L["UNIT_PET"] },
	target = { name = L["UNIT_TARGET"] },
	focus = { name = L["UNIT_FOCUS"] },
	mouseover = { name = L["UNIT_MOUSEOVER"] },
	tank = { name = L["UNIT_TANK"], tooltipTitle = L["UNIT_ROLE_DESC"] },
	healer = { name = L["UNIT_HEALER"], tooltipTitle = L["UNIT_ROLE_DESC"] },
	maintank = { name = L["UNIT_MAINTANK"], tooltipTitle = L["UNIT_ROLE_DESC"] },
	mainassist = { name = L["UNIT_MAINASSIST"], tooltipTitle = L["UNIT_ROLE_DESC"] },
	custom1 = { name = L["UNIT_CUSTOM1"] },
	custom2 = { name = L["UNIT_CUSTOM2"] },
	unitframe = { name = L["UNIT_HOVER"], tooltipTitle = L["UNIT_HOVER_DESC"] },
	none = { name = L["UNIT_NONE"], tooltipTitle = L["UNIT_NONE_DESC"] },
};

-- A code whose sentence has a `%s` in it, and what fills it when the caller has nothing of its own.
-- **Only for a name that is the same every time the code is raised.** A name that belongs to the
-- action (the macro it names, the switch it names) is handed over at the call site instead, because
-- two rows raising one code print two different names. A code with names of its own here is never
-- handed one by a caller: its sentence has the slots for the ones it has, and a caller's would not fit.
local ISSUE_FIXED_NAMES = {
	[Constants.BINDING_ISSUE_CONDITION_NEVER_ON_KEY] = { L["CONDITION_UNIT_DOES_NOT_EXIST"] },
	[Constants.BINDING_ISSUE_INVALID_ACTION] = { L["REPLACE_ACTION"] },
	[Constants.BINDING_ISSUE_NOTHING_RUNS] = { AUTO_SELF_CAST_KEY_TEXT, FOCUS_CAST_KEY_TEXT },
};

-- The sentence an issue code prints. **One place, because the tooltip and the menu both print it**:
-- left to each, a code with a `%s` prints the `%s` on whichever one was not told. The `name` comes as the
-- action holds it and is made safe to draw here.
function ActionText.IssueSentence(code, name)
	-- **`rawget` first, plain indexing second.** A code with a string of its own is the exception,
	-- and asking for one that is not there has to miss rather than answer with the locale table's
	-- stand-in for a missing key.
	local text = rawget(L, code) or L["BINDING_ERROR_" .. code];
	if (name ~= nil) then
		if (code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH) then
			name = Core.PlainSwitchName(name);
		else
			name = Core.PlainActionText(name);
		end
		return format(text, name);
	end
	local fixed = ISSUE_FIXED_NAMES[code];
	if (fixed) then
		return format(text, unpack(fixed));
	end
	return text;
end

-- What colour a problem is drawn in: **one for every code**. **Grey is not it**: grey says an action
-- is not running for this character, which is the other axis. A row's name is painted grey when the action
-- is inactive (no key, another specialization's layer; an arrival's is blue), and the key list's row says
-- the reason in a grey word of its own: another specialization, no spell, turned off, a specialization
-- condition that does not hold, or covered by another action (Overview.KeyRow). An action another one
-- covers keeps its name as it is. A problem is the other word of that row, and it is drawn through
-- this (`ORDER_FLAG_ISSUE`, DebindUIKeyRowMixin:Apply).
--
-- **nil for no issue**, so a caller can write `color = ActionText.IssueColor(issue)` and leave the
-- no-problem case to whatever it already had.
function ActionText.IssueColor(issue)
	if (issue == nil) then
		return nil;
	end
	return ORANGE_FONT_COLOR;
end

-- The one wording of each thing the addon counts. A sentence with a count in it takes this as a
-- `%s`, so "3 actions" is written in one string rather than once per sentence.
local COUNT_KEYS = {
	actions = "COUNT_ACTIONS",
	keys = "COUNT_KEYS",
	classes = "COUNT_CLASSES",
	characters = "COUNT_CHARACTERS",
	switchSettings = "COUNT_SWITCH_SETTINGS",
};

function ActionText.CountText(noun, n)
	return format(L[COUNT_KEYS[noun]], n);
end

-- Names as a sentence lists them, with the client's delimiter.
function ActionText.NameList(names)
	return table.concat(names, LIST_DELIMITER);
end

-- **The menu and the tooltip say the same words**: the tooltip points the reader at the menu's line,
-- and two names that differ leave the pointing meaning nothing. The client has two of the four; only
-- the two its settings panel does not give are ours.
local CAST_AUTOMATIC_LABELS = {
	autoSelfCast = AUTO_SELF_CAST_TEXT,
	autoUnshift = L["AUTO_CANCEL_FORM"],
	autoDismount = L["AUTO_DISMOUNT_TEXT"],
	autoDismountFlying = AUTO_DISMOUNT_FLYING_TEXT,
};

function ActionText.CastAutomaticLabel(row)
	return CAST_AUTOMATIC_LABELS[row];
end

-- At most this many names on the line.
local SPEC_LINE_NAME_LIMIT = 3;

-- **A specialization name alone does not say which class's it is**: Frost is a mage's and a death
-- knight's, Holy is a priest's and a paladin's, so each name is painted in its class's colour.
--
-- **No count on the overflow.** The named part is specializations on one side and classes on the
-- other, so a number after it would be counting two different things at once.
--
-- **Walked class by class rather than over the set.** `pairs` over the ids would order the names
-- differently between two draws of one action, an id this build cannot name would have nothing to
-- print, and the class a colour comes from is not in the set at all.
--
-- `viewClass` is the class whose specializations are named one by one: this character's where it is nil, or
-- the class of the layer the action is stored in when the tooltip describes one that is not this character's.
function ActionText.SpecConditionText(specs, viewClass)
	local myClass = viewClass or Constants.PLAYER_CLASS;
	local mine, others = {}, {};
	local catalog = Core.ClassSpecCatalog();
	for i = 1, #catalog do
		local class = catalog[i];
		local classSpecs = class.specs;
		local color = ActionText.ClassColor(class.classFile);
		local className = Constants.CLASS_NAMES[class.classFile];

		local picked = {};
		for j = 1, #classSpecs do
			if (Core.SpecSetHoldsIndex(specs, class.id, classSpecs[j].index)) then
				picked[#picked + 1] = classSpecs[j].name or L["NO_SPECIALIZATION"];
			end
		end
		local whole = Core.SpecSetHoldsClass(specs, class.id);

		if (#picked > 0) then
			local out = (class.classFile == myClass) and mine or others;
			if (out == others or whole) then
				out[#out + 1] = color:WrapTextInColorCode(className);
			else
				for j = 1, #picked do
					out[#out + 1] = color:WrapTextInColorCode(picked[j]);
				end
			end
		end
	end

	local shown = {};
	for i = 1, #mine do
		shown[i] = mine[i];
	end
	-- **Only the other classes are counted against the limit.** This character's are all in `shown`
	-- before the loop starts, so a class of five picked whole leaves the loop with nothing to add
	-- rather than pushing one of them out.
	for i = 1, #others do
		if (#shown >= SPEC_LINE_NAME_LIMIT) then
			break;
		end
		shown[#shown + 1] = others[i];
	end

	local line = table.concat(shown, ", ");
	if (#shown < #mine + #others) then
		return format(L["LINE_TOOLTIP_SPEC_OVERFLOW"], line);
	end
	return line;
end

-- The spell each bar offset is a form of, by class: a bar offset means a form on one class and
-- nothing on another.
local BONUSBAR_FORM_SPELLS = {
	DRUID = { [1] = 768, [3] = 5487, [4] = 24858 },
	ROGUE = { [1] = 1784 },
};

-- **Built when asked and kept nowhere**: a spell name the client cannot answer yet would otherwise
-- stay a bare "[bonusbar:1]" for the rest of the session. `class` is the one whose forms the offset
-- names: this character's where it is nil.
function ActionText.BonusBarLabel(offset, class)
	if (offset < 0 or offset > Constants.MAX_BONUSBAR_OFFSET) then
		return nil;
	end
	local text;
	if (offset == 0) then
		text = L["DEFAULT"];
	elseif (offset == 5) then
		text = (Core.Client.FlyoutInfo(229));
	else
		local spells = BONUSBAR_FORM_SPELLS[class or Constants.PLAYER_CLASS];
		local spellID = spells and spells[offset];
		text = spellID and (Core.GetSpellNameAndIconID(spellID));
	end
	local label = format("[bonusbar:%d]", offset);
	if (text) then
		return format("%s (%s)", label, text);
	end
	return label;
end

-- The three answers a layer can give a switch, in the order the mode dropdown lists them, and what a
-- hand-worked switch can start as. "Says nothing" is not an answer: a layer that is to stop deciding has
-- its row taken away. The expression answer has the words of its own rule and no key of a kind with the
-- others, so that one string is the only one to translate.
ActionText.SWITCH_ANSWERS = {
	{ key = Constants.SWITCH_MODES.MANUAL, label = L["SWITCH_ANSWER_MANUAL"], desc = L["SWITCH_ANSWER_MANUAL_DESC"] },
	{ key = Constants.SWITCH_MODES.EXPR, label = L["SWITCH_MODE_MACRO_CONDITIONAL"], desc = L["SWITCH_MODE_MACRO_CONDITIONAL_DESC"] },
	{ key = Constants.SWITCH_MODES.IGNORE, label = L["SWITCH_ANSWER_IGNORE"], desc = L["SWITCH_ANSWER_IGNORE_DESC"] },
};

ActionText.SWITCH_STARTS = {
	{ key = "on", label = L["SWITCH_ANSWER_ON"], desc = L["SWITCH_ANSWER_ON_DESC"] },
	{ key = "off", label = L["SWITCH_ANSWER_OFF"], desc = L["SWITCH_ANSWER_OFF_DESC"] },
	{ key = "remember", label = L["SWITCH_ANSWER_REMEMBER"], desc = L["SWITCH_ANSWER_REMEMBER_DESC"] },
};

local function LabelIn(list, key)
	for _, entry in ipairs(list) do
		if (entry.key == key) then
			return entry.label;
		end
	end
	return nil;
end

function ActionText.SwitchAnswerLabel(mode)
	return LabelIn(ActionText.SWITCH_ANSWERS, mode);
end

function ActionText.SwitchStartLabel(startKey)
	return LabelIn(ActionText.SWITCH_STARTS, startKey);
end

-- A row of a switch's answer in its parts: the answer's label, then the starting value's label or the
-- expression, whichever the answer has. A row that says no mode is the core's default
-- (Core.GetSwitchAnswerAt reads it so).
function ActionText.SwitchRowParts(mode, resetValue, expr)
	mode = mode or Core.SWITCH_DEFAULT_MODE;
	local answer = ActionText.SwitchAnswerLabel(mode) or ActionText.SwitchAnswerLabel(Core.SWITCH_DEFAULT_MODE);
	if (mode == Constants.SWITCH_MODES.MANUAL) then
		return answer, ActionText.SwitchStartLabel(DebindUI.SwitchStartKey(resetValue)), nil;
	elseif (mode == Constants.SWITCH_MODES.EXPR) then
		return answer, nil, expr;
	end
	return answer, nil, nil;
end

-- The same on one line, for a place with the room for it that shows a row without its editor.
function ActionText.DescribeSwitchRow(mode, resetValue, expr)
	local answer, start, shownExpr = ActionText.SwitchRowParts(mode, resetValue, expr);
	local detail = start or shownExpr;
	return detail and (answer .. " - " .. detail) or answer;
end
