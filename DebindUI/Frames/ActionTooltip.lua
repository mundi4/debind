local _, DebindUI = ...;

-- The tooltip an action row gets, and the tooltips of the row's two marks. The lines are worked out as
-- a table (Lines, IssueLines, HoverCastLines) and only Show puts them on GameTooltip, so what a tooltip
-- says is a value a headless spec reads.
local ActionTooltip = {};
DebindUI.ActionTooltip = ActionTooltip;

local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;
local ActionText = DebindUI.ActionText;

-- A line one step in is part of the one above it: a value under its label, a problem under its value.
local INDENT_PIXELS = 10;
-- The condition lines are unreadable narrower.
local MINIMUM_WIDTH = 140;

-- The flag names under one prefix, in the bit order of their constants: FlagNames reads the list's
-- order as the bits' order, so a constant that moves moves its entry here too.
local UNIT_FRAME_REACTIONS = { "HELP", "HARM", "OTHER" };
local UNIT_GROUPS = { "NONE", "PARTY", "RAID" };
local UNIT_ROLES = { "TANK", "HEALER", "DAMAGER", "NONE" };
local UNIT_FRAME_TYPES = { "PLAYER", "PET", "GROUP", "TARGET", "BOSS", "ARENA", "UNKNOWN" };
local GROUP_TYPES = { "NONE", "PARTY", "RAID" };

-- A Cast Options value in the menu's words, with no entry for the default: only what was changed is
-- drawn. On the two cast key rows the default is "cast"; on Hover Cast it is the usual target.
local CHOICE_TEXT = { usual = L["CASTING_AS_USUAL"], skip = L["CASTING_SKIP"] };
local HOVER_TEXT = { cast = L["CASTING_POINTED_CAST"], skip = L["CASTING_SKIP"] };

-- The conditions that are only on or off. The field is the body of all three locale keys: combat gives
-- CONDITION_COMBAT and CONDITION_COMBAT_YES and _NO.
local BOOLEAN_CONDITIONS = { "combat", "stealth", "mounted", "skyriding", "flyable", "advflyable", "flying", "indoors" };

-- Which unit row problem is said at an axis's own line rather than under the unit's.
local AXIS_OF_ISSUE = {
	[Constants.BINDING_ISSUE_HOVER_NONE_SELECTED] = "frameTypes",
	[Constants.BINDING_ISSUE_ROLES_NONE_SELECTED] = "role",
	[Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES] = "role",
};

local EMPTY = {};

-- Why an action does not run although nothing about it is wrong, or nil. A reason, not an issue: the
-- reader turned it off, and a mark on what they asked for is a mark with nothing to fix. Cast Options
-- that leave no plain press are the other way to stand still, and that one is an issue
-- (BINDING_ISSUE_NOTHING_RUNS), because turning the action off is how it is closed.
local function GetNotRunningReason(action)
	if (action.disabled) then
		return "DISABLED";
	end
	return nil;
end

local function Add(lines, kind, text, indent, wrap, color)
	lines[#lines + 1] = { kind = kind, text = text, indent = indent, wrap = wrap, color = color };
end

-- One line under the last sentence about a switch nothing defines (`lines[at]`), for all of them: where one
-- of that name can be had from. None where the window has no Storage tab to have it from.
local function AddStorageHint(lines, at)
	if (at and Core.StoreEnabled()) then
		tinsert(lines, at + 1, {
			kind = "normal",
			text = format(L["BINDING_ERROR_UNDEFINED_SWITCH_HINT"], L["STORAGE_TITLE"]),
			indent = lines[at].indent,
			wrap = true,
		});
	end
end

-- A value line names its axis ahead of the value where it stands under a label of its own block. The
-- label line's shape is not reused: that one opens a block and this one is inside it.
local function LabelledValue(label, value)
	return format("|cnWHITE_FONT_COLOR:%s:|r %s", label, value);
end

-- The names a mask has switched on, joined on one line. One prefix addresses both tables: the flag is
-- Constants[prefix .. name] and the word L[prefix .. name].
--
-- Nil for the full mask: all of them filters nothing out, which is the axis unset, and FillBinding
-- folds the one into the other before a binding is built. Nil for the empty mask too: the issue
-- check's sentence says that one, where this line would stand.
local function FlagNames(mask, names, prefix, all)
	if (mask == all or mask == 0) then
		return nil;
	end
	local out = {};
	for i = 1, #names do
		local flag = Constants[prefix .. names[i]];
		if (bit.band(mask, flag) == flag) then
			out[#out + 1] = L[prefix .. names[i]];
		end
	end
	return table.concat(out, ", ");
end

-- What one unit condition narrows, joined onto the unit's own line ("Focus - Enemy, Alive"), or nil
-- where it narrows nothing. No label on either part: what follows a unit's name can only be a
-- restriction on that unit. Existence is not written where an axis is, since an axis is only read off
-- a unit that is there.
local function UnitConditionSummary(value)
	if (type(value) ~= "table") then
		return nil;
	end
	local parts = {};
	if (value.reaction ~= nil and value.reaction ~= Constants.REACTION_ALL) then
		parts[#parts + 1] = FlagNames(value.reaction, UNIT_FRAME_REACTIONS, "REACTION_", Constants.REACTION_ALL);
	end
	if (value.dead ~= nil) then
		parts[#parts + 1] = value.dead and L["LIFE_DEAD"] or L["LIFE_ALIVE"];
	end
	if (value.group ~= nil and value.group ~= Constants.UNITGROUP_ALL) then
		parts[#parts + 1] = FlagNames(value.group, UNIT_GROUPS, "UNITGROUP_", Constants.UNITGROUP_ALL);
	end
	if (#parts == 0) then
		return nil;
	end
	return table.concat(parts, ", ");
end

-- The Hover Cast line of the Cast Options block, or nil where the action has nothing off the default.
-- Its two questions share one line as they share one submenu; the row's Hover Cast mark draws the
-- same line.
--
-- Both halves are the core's answer for the press, not what is stored: the bare left and right click
-- answer Unit Frames whatever the action holds. The mode is named only where it differs from the
-- account's, which every other action follows.
local function HoverCastLine(action)
	local mode = Core.HoverCastMode(action);
	local hover;
	if (mode ~= Core.AccountHoverCastMode()) then
		hover = mode == "mouseover" and L["POINTED_UNIT_CAST_MOUSEOVER"] or L["POINTED_UNIT_CAST_FRAMES"];
	end
	local choice = HOVER_TEXT[Core.HoverCastChoiceOf(action)];
	if (choice) then
		hover = hover and (hover .. ", " .. choice) or choice;
	end
	return hover and LabelledValue(L["POINTED_UNIT_CAST"], hover);
end

-- The specializations the spells and talents are named for when that is not the one being played, as rows
-- ({ id, index, name }), or nil for the one being played. A layer of another specialization of this character
-- is that specialization (offSpec and spec). An action stored for another class or another character
-- (offWorld, with the cell's class and spec) is the cell's specialization of that class, or every
-- specialization it has by name for a cell that holds the class as a whole (spec 0), since a condition is
-- stored by specialization and a sentence about one of them would hide what the reader came to read.
-- A cell with no class (the account's General) is read by whoever plays, so it is described as played.
local function ViewedSpecs(opts)
	local class, spec;
	if (opts.offWorld and opts.class ~= nil) then
		class, spec = opts.class, opts.spec or 0;
	elseif (opts.offSpec and opts.spec ~= nil) then
		class, spec = Constants.PLAYER_CLASS, opts.spec;
	else
		return nil;
	end
	local classID = Constants.CLASS_IDS[class];
	local rows = classID and Core.EnumerateClassSpecs(classID) or {};
	local viewed = {};
	for i = 1, #rows do
		-- The initial specialization has an id and no name, and is no row of the whole class.
		local wanted = rows[i].index == spec;
		if (spec == 0) then
			wanted = rows[i].name ~= nil;
		end
		if (wanted) then
			viewed[#viewed + 1] = rows[i];
		end
	end
	return viewed;
end

local function SpecLabel(row)
	return row.name or L["NO_SPECIALIZATION"];
end

-- The talents one list names. An id this client cannot name is dropped rather than printed as a
-- number: no talent here matches it, and the line is about what the condition asks.
local function TalentNames(list)
	local names = {};
	for i = 1, (list and #list or 0) do
		local name = type(list[i]) == "number" and Core.GetSpellNameAndIconID(list[i]);
		if (name) then
			names[#names + 1] = name;
		end
	end
	return #names > 0 and table.concat(names, ", ") or nil;
end

-- Every spell `specID` (nil: the one being played) casts for `type`, once each by name: two entries
-- can name one spell.
local function SpellNames(type, specID)
	local names, named = {}, {};
	for _, spellID in ipairs(Core.SpecSpells.ListSpellsForType(type, specID)) do
		local name = Core.GetSpellNameAndIconID(spellID);
		if (name and not named[name]) then
			named[name] = true;
			names[#names + 1] = name;
		end
	end
	return names;
end

-- **Every question the lines ask about this character's world is asked of one judge**, and the choice of judge
-- is made once, at the top of Lines. Each answers for the keys, specialization and spellbook of the character
-- playing, and the door raises on an action no layer of theirs holds; the judge of an action outside the world
-- (opts.offWorld) answers each the neutral way instead. A question added to JudgmentOf has to be added to
-- NO_JUDGMENT, and one added to Lines without either is a call to the core that raises at the first off-world
-- row drawn (actiontooltip_spec holds the two tables to the same names).
local NO_JUDGMENT = {
	Issue = function(_, _) return nil; end,
	Issues = function(_, _) return EMPTY; end,
	Unreachable = function() return false; end,
	FallbackStands = function() return false; end,
	SpecHolds = function() return true; end,
};

local function JudgmentOf(action)
	return {
		Issue = function(category, unit) return Core.GetBindingIssue(action, category, nil, unit); end,
		Issues = function(category, unit) return Core.ListBindingIssues(action, category, unit); end,
		Unreachable = function() return Core.IsUnreachableAction(action); end,
		FallbackStands = function() return Core.FallbackStands(action); end,
		SpecHolds = function() return Core.SpecConditionHolds(action); end,
	};
end
ActionTooltip.NO_JUDGMENT, ActionTooltip.JudgmentOf = NO_JUDGMENT, JudgmentOf;

-- Everything one action has to say, as lines. `opts`:
--
--   offSpec          the action's layer is another specialization's. It is not called unreachable,
--                    nor its specialization condition "not this specialization": both answers come out
--                    of the specialization in play, and are not true over there. What is wrong with
--                    the action itself has no specialization in it and stays.
--   spec             the layer's specialization index. With offSpec, the spells and talents drawn are
--                    that specialization's rather than the one being played.
--   offWorld         the action is stored where this character's world does not reach: another class's
--                    or character's cell, or an entry of the store. **The five judgments are not made**
--                    (GetBindingIssue, ListBindingIssues, IsUnreachableAction, SpecConditionHolds,
--                    FallbackStands): each answers out of this character's keys, specialization and
--                    spellbook, and for an action no layer of theirs holds the door would raise on it. The
--                    key is drawn grey, as an off-spec one is.
--   class, spec      with offWorld, the cell's class and specialization (0 for the class as a whole). The
--                    spells and talents are named for them, and the specialization condition names that
--                    class's specializations. A cell with no class is described as played. `owner` is the
--                    cell's character, for a caller that labels it.
--   layerLabel       adds a Layer line, for a list that mixes layers and says nothing else about where
--                    an action lives.
--   pending          { key, was }: the bind mode holds `key` for the action (nil for none) and it has
--                    `was` until then. The Key section says that in place of the stored key.
--   instructionKeys  locale keys of the instruction lines; none are drawn without them.
function ActionTooltip.Lines(action, opts)
	opts = opts or EMPTY;
	local lines = {};
	local conditions = action.conditions or EMPTY;
	-- Spells and talents named for the layer's specialization rather than the one being played.
	local viewed = ViewedSpecs(opts);
	local judge = opts.offWorld and NO_JUDGMENT or JudgmentOf(action);
	-- Whose class the specialization condition names one by one.
	local viewClass = opts.offWorld and opts.class or nil;

	local function GetIssue(category, unit)
		if (category ~= nil and not Constants.BINDING_ISSUE_CATEGORIES[category]) then
			return nil;
		end
		return judge.Issue(category, unit);
	end
	-- Asking each condition its own question rebuilds the bindings once per question
	-- (GetBindingsForAction), so they are asked only of an action that has a problem at all.
	local hasIssues = GetIssue() ~= nil;

	local function Label(label)
		Add(lines, "blank");
		Add(lines, "highlight", format(L["LINE_TOOLTIP_CONDITION_LABEL"], label));
	end
	local function Issue(code, name, indent, wrap)
		Add(lines, "colored", ActionText.IssueSentence(code, name), indent or 1, wrap or false, ActionText.IssueColor(code));
	end
	-- A value as the reader set it, and the code's sentence one step in under it where `issue` is one:
	-- the value is a setting the reader chose with nothing wrong in it, and the step is what tells the
	-- setting from the explanation.
	local function Value(text, issue, wrap)
		Add(lines, "normal", text, 1, wrap or false);
		if (issue) then
			Issue(issue, nil, 2, wrap);
		end
	end
	local function Values(texts, issue, wrap)
		for i = 1, #texts do
			Add(lines, "normal", texts[i], 1, wrap or false);
		end
		if (issue) then
			Issue(issue, nil, 2, wrap);
		end
	end
	local function Reason(text)
		Add(lines, "disabled", "(" .. text .. ")", 1, true);
	end

	-- The title carries none of the list's colours: they sort forty rows for an eye running down them,
	-- and here the lines say what they carry.
	Add(lines, "title", (Core.NameAndIconForAction(action)));

	-- The key, and under it what qualifies it: a neighbour taking every press, an arrival that reaches
	-- no key yet. Each is a line of its own, being a separate axis from a fault of the action's.
	--
	-- A key that reaches nothing now is grey, and its problem is said under it all the same: a key that
	-- is invalid anywhere (a META click on a unit frame) would otherwise stand off-spec as a key that
	-- cannot work with nothing said.
	Label(L["KEY"]);
	if (opts.pending) then
		-- The key the mode holds, and what the action has until then. The stored key's problems are not
		-- said: they are about a key that is about to go.
		local held, was = opts.pending.key, opts.pending.was;
		Add(lines, "colored", held and Core.GetKeyDisplayText(held) or L["OVERVIEW_NO_KEY"], 1, false, ActionText.PENDING_FONT_COLOR);
		Add(lines, "normal", format(L["LINE_TOOLTIP_BIND_PENDING"], L["BIND_MODE_STOP"],
			was and Core.GetKeyDisplayText(was) or L["OVERVIEW_NO_KEY"]), 1, true);
	elseif (action.key) then
		local keyText = Core.GetKeyDisplayText(action.key);
		local issue = hasIssues and GetIssue("key") or nil;
		if (action.arrivalID ~= nil or opts.offSpec or opts.offWorld) then
			Add(lines, "colored", keyText, 1, false, INACTIVE_COLOR);
			if (issue) then
				Issue(issue, nil, 2);
			end
		else
			Value(keyText, issue);
		end
		if (not opts.offSpec and judge.Unreachable()) then
			Add(lines, "disabled", "(" .. L["BINDING_ERROR_UNREACHABLE"] .. ")", 1, false);
		end
	else
		Add(lines, "colored", L["OVERVIEW_NO_KEY"], 1, false, INACTIVE_COLOR);
	end
	if (action.arrivalID) then
		Add(lines, "colored", L["LINE_TOOLTIP_IMPORTED"], 1, true, ActionText.IMPORTED_FONT_COLOR);
	end

	-- Under the key, because these decide which presses of it the action takes. A held key the account
	-- turns off is not built at all, so the action's value there is not drawn; nor is a cast automatic
	-- that cannot reach this action (CastAutomaticsBlockedReason).
	do
		local casting = {};
		if (Core.AccountSelfCastEnabled()) then
			local text = CHOICE_TEXT[Core.CastKeyChoiceOf(action, "selfCastKey")];
			if (text) then
				casting[#casting + 1] = LabelledValue(AUTO_SELF_CAST_KEY_TEXT, text);
			end
		end
		if (Core.AccountFocusCastEnabled()) then
			local text = CHOICE_TEXT[Core.CastKeyChoiceOf(action, "focusCastKey")];
			if (text) then
				casting[#casting + 1] = LabelledValue(FOCUS_CAST_KEY_TEXT, text);
			end
		end
		casting[#casting + 1] = HoverCastLine(action);
		if (not Core.NormalCastEnabled(action)) then
			casting[#casting + 1] = LabelledValue(L["CASTING_NORMAL"], OFF);
		end
		if (not Core.CastAutomaticsBlockedReason(action)) then
			local rows = Core.CAST_AUTOMATIC_ROWS;
			for i = 1, #rows do
				local value = Core.CastAutomaticOf(action, rows[i]);
				if (value ~= nil) then
					casting[#casting + 1] = LabelledValue(ActionText.CastAutomaticLabel(rows[i]),
						value and L["AUTOMATIC_ON"] or L["AUTOMATIC_OFF"]);
				end
			end
		end
		local notRunning = GetNotRunningReason(action);
		if (#casting > 0 or notRunning) then
			Label(L["CASTING"]);
			Values(casting, hasIssues and GetIssue("casting") or nil, true);
			if (notRunning) then
				Reason(L["LINE_TOOLTIP_NOT_RUNNING_" .. notRunning]);
			end
		end
	end

	-- The three types whose spell the specialization picks are the only actions whose value is not on
	-- the row, so the spells are named here, every one the press may cast; a specialization with none
	-- is told so, since the key still takes the press.
	if (Constants.SPEC_RESOLVED_TYPES[action.type]) then
		local none = L["LINE_TOOLTIP_SPEC_SPELL_NONE"];
		if (viewed) then
			Label(L["LINE_TOOLTIP_SPELLS_BY_SPEC"]);
			for _, row in ipairs(viewed) do
				local names = SpellNames(action.type, row.id);
				Value(LabelledValue(SpecLabel(row), #names > 0 and table.concat(names, ", ")
					or DISABLED_FONT_COLOR:WrapTextInColorCode(none)));
			end
			if (#viewed == 0) then
				Add(lines, "disabled", none, 1, false);
			end
		else
			Label(L["LINE_TOOLTIP_SPEC_SPELL"]);
			local names = SpellNames(action.type, nil);
			for i = 1, #names do
				Value(names[i]);
			end
			if (#names == 0) then
				Add(lines, "disabled", none, 1, false);
			end
		end
	end

	if (action.unit ~= nil) then
		Label(L["TARGET_UNIT"]);
		-- Asked of "@", what the target resolves to with no key held: a contradiction on that unit is one
		-- picking another target can clear.
		local label = ActionText.UNIT_LABELS[action.unit];
		Value(label and label.name or L[action.unit], hasIssues and GetIssue("unit", "@") or nil);
	end

	-- Every problem one unit row has, each said once: one about an axis with a line of its own goes to
	-- that line, the rest under the unit's. Asked of one unit, since a contradiction on one unit read on
	-- every unit's line sends the reader to edit a condition that was never wrong.
	local function UnitRowIssues(unit)
		local under, said = {}, {};
		if (hasIssues) then
			for _, issue in ipairs(judge.Issues("units", unit)) do
				local axis = AXIS_OF_ISSUE[issue.code];
				if (axis) then
					said[axis] = issue.code;
				else
					under[#under + 1] = issue.code;
				end
			end
		end
		return under, said;
	end
	local function UnitLine(text, under)
		Value(text);
		for i = 1, #under do
			Issue(under[i], nil, 2);
		end
	end
	-- The two axes only a unit frame answers, each on a labelled line of its own under the unit's: both
	-- are lists long enough that a joined line wraps somewhere arbitrary. No role line without party or
	-- raid frames, where a role is not measured and so narrows nothing.
	local function UnitFrameAxes(value, said)
		if (type(value) ~= "table") then
			return;
		end
		if (said.frameTypes) then
			Issue(said.frameTypes, nil, 1, true);
		elseif (value.frameTypes ~= nil) then
			local names = FlagNames(value.frameTypes, UNIT_FRAME_TYPES, "FRAMETYPE_", Constants.FRAMETYPE_ALL);
			if (names) then
				Value(LabelledValue(L["CONDITION_FRAMETYPES"], names), nil, true);
			end
		end
		if (said.role) then
			Issue(said.role, nil, 1, true);
		elseif (value.role ~= nil and (value.frameTypes == nil or bit.band(value.frameTypes, Constants.FRAMETYPE_GROUP) ~= 0)) then
			local names = FlagNames(value.role, UNIT_ROLES, "ROLE_", Constants.ROLE_ALL);
			if (names) then
				Value(LabelledValue(L["CONDITION_ROLE"], names), nil, true);
			end
		end
	end
	local function UnitBlock(name, value, under, said, suffix)
		suffix = suffix or "";
		if (value == false) then
			UnitLine(name .. " - " .. L["CONDITION_UNIT_DOES_NOT_EXIST"] .. suffix, under);
		else
			UnitLine(name .. " - " .. (UnitConditionSummary(value) or L["CONDITION_UNIT_EXISTS"]) .. suffix, under);
			UnitFrameAxes(value, said);
		end
	end

	if (conditions.units) then
		local labelled = false;
		local function UnitsLabel()
			if (not labelled) then
				Label(L["CONDITION_UNITS"]);
				labelled = true;
			end
		end
		-- The Resolved Unit first, as the Units menu lists it. Its box is said on this line although it
		-- is a casting value: it sits in this row's menu, and only where it reaches a binding.
		local resolved = Core.UnitConditionForBinding(conditions.units["@"]);
		if (resolved ~= nil) then
			UnitsLabel();
			local under, said = UnitRowIssues("@");
			local fallback = judge.FallbackStands() and (" (" .. L["RESOLVED_TARGET_FALLBACK"] .. ")") or nil;
			UnitBlock(L["RESOLVED_TARGET"], resolved, under, said, fallback);
		end
		-- In the one order the units are offered in, since pairs would order the lines differently
		-- between two draws. "player" is drawn beside Group below, where its menu sits.
		for _, unit in ipairs(Core.SORTED_UNIT_LIST) do
			if (unit ~= "player") then
				local value = Core.UnitConditionForBinding(conditions.units[unit]);
				if (value ~= nil) then
					UnitsLabel();
					local under, said = UnitRowIssues(unit);
					UnitBlock(ActionText.UNIT_LABELS[unit].name, value, under, said);
				end
			end
		end
	end

	-- A full mask is not drawn at all: every group on rules nothing out, which is the axis unset.
	if (conditions.groups ~= nil and conditions.groups ~= Constants.GROUP_ALL) then
		Label(L["CONDITION_GROUP"]);
		if (conditions.groups == 0) then
			Issue(Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED);
		else
			local names = {};
			for i = 1, #GROUP_TYPES do
				local flag = Constants["GROUP_" .. GROUP_TYPES[i]];
				if (bit.band(conditions.groups, flag) == flag) then
					names[#names + 1] = L["GROUP_" .. GROUP_TYPES[i]];
				end
			end
			Values(names, hasIssues and GetIssue("groups") or nil);
		end
	end

	-- The reader's own life, stored as units.player and drawn beside Group: that is where its menu sits,
	-- and the label has no subject, so the lines around it give it one. Between the units picked by name
	-- it would read as theirs.
	local own = Core.UnitConditionForBinding(conditions.units and conditions.units.player);
	if (own) then
		local summary = UnitConditionSummary(own);
		local under = UnitRowIssues("player");
		if (summary or #under > 0) then
			Label(L["CONDITION_LIFE"]);
			if (summary) then
				UnitLine(summary, under);
			else
				for i = 1, #under do
					Issue(under[i]);
				end
			end
		end
	end

	if (conditions.specs ~= nil) then
		Label(L["CONDITION_SPECS"]);
		if (Core.SpecSetIsEmpty(conditions.specs)) then
			Issue(Constants.BINDING_ISSUE_SPECS_NONE_SELECTED);
		else
			Value(ActionText.SpecConditionText(conditions.specs, viewClass), hasIssues and GetIssue("specs") or nil);
			-- Under the names, not on them: none of the names is wrong, and what this adds is that none
			-- is the one being played.
			if (not opts.offSpec and not judge.SpecHolds()) then
				Reason(L["LINE_TOOLTIP_SPEC_INACTIVE"]);
			end
		end
	end

	-- The talents of the specialization being played, or with offSpec of the layer's, each line under
	-- that one's name. Another specialization's judge nothing here, and naming them read as those
	-- talents being taken over there; a sentence says they exist, since the menu does not list them
	-- either and the action would otherwise look unconditioned.
	if (conditions.talents ~= nil) then
		-- The specialization ids whose talents are drawn, so that what is set for any other is said in a sentence.
		local shown = {};
		local talentLines = {};
		local function TalentLinesOf(specID, label)
			if (specID ~= nil) then
				shown[specID] = true;
			end
			local entry = specID and conditions.talents[specID];
			for _, pair in ipairs({ { "taken", "CONDITION_TALENT_VALUE_TAKEN" }, { "notTaken", "CONDITION_TALENT_VALUE_NOT_TAKEN" } }) do
				local names = TalentNames(Core.Talents.ListOf(entry, pair[1]));
				if (names) then
					local text = format(L[pair[2]], names);
					talentLines[#talentLines + 1] = label and LabelledValue(label, text) or text;
				end
			end
		end
		if (viewed) then
			for _, row in ipairs(viewed) do
				TalentLinesOf(row.id, SpecLabel(row));
			end
		else
			TalentLinesOf(Core.SpecIDForIndex(C_SpecializationInfo.GetSpecialization()), nil);
		end
		local elsewhere = false;
		for specID in pairs(conditions.talents) do
			if (not shown[specID]) then
				elsewhere = true;
			end
		end
		if (#talentLines > 0 or elsewhere) then
			Label(L["CONDITION_TALENT"]);
		end
		-- Two hero trees on one list are judged on the specialization being played only
		-- (TalentConditionContradicts), so off-spec there is no answer for the lines drawn.
		local issue = hasIssues and not opts.offSpec and GetIssue("talents") or nil;
		for i = 1, #talentLines do
			Value(talentLines[i], issue);
		end
		if (elsewhere) then
			local key = #talentLines > 0 and "LINE_TOOLTIP_TALENT_ALSO_OTHERS"
				or (viewed and "LINE_TOOLTIP_TALENT_ONLY_ELSEWHERE" or "LINE_TOOLTIP_TALENT_ONLY_OTHERS");
			Add(lines, "disabled", L[key], 1, false);
		end
	end

	local function BooleanCondition(field)
		if (conditions[field] == nil) then
			return;
		end
		local key = "CONDITION_" .. strupper(field);
		Label(L[key]);
		Value(conditions[field] == true and L[key .. "_YES"] or L[key .. "_NO"], hasIssues and GetIssue(field) or nil);
	end
	for i = 1, #BOOLEAN_CONDITIONS do
		BooleanCondition(BOOLEAN_CONDITIONS[i]);
	end

	-- Only one answer is drawn: the menu picks which spell is asked about rather than inverting the
	-- question. true is the three types whose spell the specialization picks, where the action itself
	-- is the answer.
	if (conditions.known) then
		Label(L["CONDITION_KNOWN"]);
		local text = conditions.known == true and L["CONDITION_KNOWN_YES"] or format(L["CONDITION_KNOWN_VALUE"],
			Core.PlainActionText(tostring(conditions.known)));
		Value(text, hasIssues and GetIssue("known") or nil);
	end

	if (conditions.forms ~= nil and conditions.forms ~= Constants.FORM_ALL) then
		Label(L["CONDITION_SHAPESHIFT"]);
		if (conditions.forms == 0) then
			Issue(Constants.BINDING_ISSUE_FORMS_NONE_SELECTED);
		else
			-- Numbers on one line: a name each would be eleven rows, most with no name on this class.
			local forms = {};
			for i = 0, Constants.MAX_FORM do
				if (bit.band(conditions.forms, 2 ^ i) ~= 0) then
					forms[#forms + 1] = i;
				end
			end
			Value(table.concat(forms, ", "), hasIssues and GetIssue("forms") or nil);
		end
	end

	if (conditions.bonusbars ~= nil and conditions.bonusbars ~= Constants.BONUSBAR_ALL) then
		Label(L["CONDITION_BONUSBAR"]);
		if (conditions.bonusbars == 0) then
			Issue(Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED);
		else
			local bars = {};
			for i = 0, Constants.MAX_BONUSBAR_OFFSET do
				if (bit.band(conditions.bonusbars, 2 ^ i) ~= 0) then
					bars[#bars + 1] = ActionText.BonusBarLabel(i, viewClass);
				end
			end
			Values(bars, hasIssues and GetIssue("bonusbars") or nil);
		end
	end

	if (conditions.bartakeover ~= nil and conditions.bartakeover ~= Constants.BARTAKEOVER_ALL) then
		Label(L["CONDITION_BARTAKEOVER"]);
		if (conditions.bartakeover == 0) then
			Issue(Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED);
		else
			local cells = {};
			for _, cell in ipairs(Constants.BARTAKEOVER_CELLS) do
				if (bit.band(conditions.bartakeover, cell[1]) ~= 0) then
					cells[#cells + 1] = L[cell[2]];
				end
			end
			Values(cells, hasIssues and GetIssue("bartakeover") or nil);
		end
	end

	BooleanCondition("extrabar");

	-- By name, since pairs would order the lines differently between two draws.
	local switches = {};
	for name in pairs(conditions) do
		if (Constants.IsSwitchName(name)) then
			switches[#switches + 1] = name;
		end
	end
	table.sort(switches);
	for i = 1, #switches do
		Label(Core.PlainSwitchName(switches[i]));
		Value(conditions[switches[i]] == true and L["CONDITION_SWITCH_YES"] or L["CONDITION_SWITCH_NO"]);
	end

	-- The names no line above can carry: a switch named in a macro body or as an on/off target, and a
	-- macro the action names. Each name once, though one name can be raised from several places.
	if (hasIssues) then
		local said = {};
		local lastUndefined;
		for _, category in ipairs({ "switches", "macro" }) do
			for _, issue in ipairs(judge.Issues(category)) do
				local named = issue.code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH
					or issue.code == Constants.BINDING_ISSUE_MISSING_MACRO;
				if (named and issue.arg ~= nil and not said[issue.arg]) then
					said[issue.arg] = true;
					Add(lines, "blank");
					Issue(issue.code, issue.arg, 1, true);
					if (issue.code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH) then
						lastUndefined = #lines;
					end
				end
			end
		end
		AddStorageHint(lines, lastUndefined);
	end

	if (action.priority and action.priority ~= Constants.DEFAULT_IMPORTANCE) then
		Label(L["IMPORTANCE"]);
		Value(L["IMPORTANCE" .. action.priority]);
	end

	-- Under Importance: both are about where the action stands, unlike the conditions.
	if (opts.layerLabel) then
		Label(L["SCOPE"]);
		Value(opts.layerLabel);
	end

	local instructionKeys = opts.instructionKeys or EMPTY;
	if (#instructionKeys > 0) then
		Add(lines, "blank");
		for i = 1, #instructionKeys do
			Add(lines, "instruction", L[instructionKeys[i]]);
		end
	end

	return lines;
end

-- A key heading's tooltip: its label as text, with no colour, then what the group's state means for the key
-- (an arrival group reaches no key; a group of the reader's own on a key the game keeps is left to it; the
-- keyless pile says neither), then the two clicks. The right click is named only where the heading has a
-- menu (`hasMenu`, ActionMenuTree.HeaderHasMenu).
function ActionTooltip.HeaderLines(view, hasMenu)
	local lines = {};
	Add(lines, "title", view.label);
	if (view.arrival) then
		Add(lines, "normal", L["KEY_HEADER_TOOLTIP_NOT_ACCEPTED"], nil, true);
	elseif (view.leftToGame) then
		Add(lines, "normal", L["KEY_HEADER_TOOLTIP_KEY_LEFT_TO_GAME"], nil, true);
	end
	Add(lines, "blank");
	Add(lines, "instruction", L["KEY_HEADER_TOOLTIP_SELECT"]);
	if (hasMenu) then
		Add(lines, "instruction", L["KEY_HEADER_TOOLTIP_INSTRUCTION"]);
	end
	return lines;
end

-- The row's Hover Cast mark, which stands only where Hover Cast is on: the action tooltip's line, in
-- its words, so the two do not read as two settings.
function ActionTooltip.HoverCastLines(action)
	return { { kind = "normal", text = HoverCastLine(action) } };
end

-- The row's conditional mark says that conditions are set and not which: the row's tooltip lists them,
-- and whether one of them is wrong is the issue mark's.
function ActionTooltip.ConditionalLines()
	local lines = {};
	Add(lines, "normal", L["MARK_TOOLTIP_CONDITIONAL"], nil, true);
	return lines;
end

-- The mark on a key's heading says that some action under it has a problem and not which: the heading
-- cannot say which action each belongs to, and the row's own mark does.
function ActionTooltip.GroupIssueLines()
	local lines = {};
	Add(lines, "title", L["ORDER_FLAG_ISSUE"]);
	Add(lines, "normal", L["MARK_TOOLTIP_GROUP_ISSUE_DESC"], nil, true);
	Add(lines, "blank");
	Add(lines, "instruction", L["MARK_TOOLTIP_GROUP_ISSUE_INSTRUCTION"], nil, true);
	return lines;
end

-- The issue mark reads problems in the order the action menu draws their groups
-- (ActionMenuTree.GROUP_ORDER), where the reader goes next to fix one. A label missing there sorts last.
local ISSUE_ORDER = {};
for i, label in ipairs(DebindUI.ActionMenuTree.GROUP_ORDER) do
	ISSUE_ORDER[label] = i;
end

-- Stable: two problems of one group would otherwise swap places between two draws.
local function ByIssueOrder(issues)
	local at = {};
	for i = 1, #issues do
		at[issues[i]] = i;
	end
	local last = #DebindUI.ActionMenuTree.GROUP_ORDER + 1;
	table.sort(issues, function(a, b)
		local rankA, rankB = ISSUE_ORDER[a.label] or last, ISSUE_ORDER[b.label] or last;
		if (rankA ~= rankB) then
			return rankA < rankB;
		end
		return at[a] < at[b];
	end);
end

-- The row's issue mark: every problem on the action, gathered under the name of the group that fixes
-- it, each group named once in the order its first problem comes.
--
-- Gathered by label rather than by walking the sorted list once: labels missing from GROUP_ORDER all
-- sort to one rank, so two of them can interleave there, and a single pass would name one group twice.
function ActionTooltip.IssueLines(action)
	local issues = Core.ListBindingIssues(action);
	ByIssueOrder(issues);
	local lines = {};
	Add(lines, "title", L["ORDER_FLAG_ISSUE"]);
	Add(lines, "normal", L["MARK_TOOLTIP_ISSUE_DESC"], nil, true);
	local done = {};
	local lastUndefined;
	for i = 1, #issues do
		if (not done[i]) then
			local label = issues[i].label;
			Add(lines, "blank");
			if (label) then
				Add(lines, "highlight", format(L["LINE_TOOLTIP_CONDITION_LABEL"], L[label]));
			end
			for j = i, #issues do
				local issue = issues[j];
				if (not done[j] and issue.label == label) then
					done[j] = true;
					Add(lines, "colored", ActionText.IssueSentence(issue.code, issue.arg), label and 1 or 0, true,
						ActionText.IssueColor(issue.code));
					if (issue.code == Constants.BINDING_ISSUE_UNDEFINED_SWITCH) then
						lastUndefined = #lines;
					end
				end
			end
		end
	end
	AddStorageHint(lines, lastUndefined);
	return lines;
end

local WRITERS = {
	title = function(tooltip, line)
		GameTooltip_SetTitle(tooltip, line.text);
	end,
	normal = function(tooltip, line, offset)
		GameTooltip_AddNormalLine(tooltip, line.text, line.wrap, offset);
	end,
	highlight = function(tooltip, line, offset)
		GameTooltip_AddHighlightLine(tooltip, line.text, line.wrap, offset);
	end,
	instruction = function(tooltip, line, offset)
		GameTooltip_AddInstructionLine(tooltip, line.text, line.wrap, offset);
	end,
	disabled = function(tooltip, line, offset)
		GameTooltip_AddDisabledLine(tooltip, line.text, line.wrap, offset);
	end,
	colored = function(tooltip, line, offset)
		GameTooltip_AddColoredLine(tooltip, line.text, line.color, line.wrap, offset);
	end,
	blank = function(tooltip)
		GameTooltip_AddBlankLineToTooltip(tooltip);
	end,
};

-- The lines in the tooltip's shape written onto `tooltip`. A menu row's tooltip writes its lines
-- through this too, so a line is drawn one way wherever it is shown.
function ActionTooltip.WriteLines(tooltip, lines)
	for _, line in ipairs(lines) do
		WRITERS[line.kind](tooltip, line, line.indent and line.indent * INDENT_PIXELS);
	end
end

-- The minimum width outlives the tooltip that asked for it, so every tooltip after it in the session,
-- the game's included, comes out as wide unless Hide puts it back.
local function ShowLines(owner, anchor, lines)
	GameTooltip:SetOwner(owner, anchor);
	GameTooltip:SetMinimumWidth(MINIMUM_WIDTH, true);
	ActionTooltip.WriteLines(GameTooltip, lines);
	GameTooltip:Show();
end

function ActionTooltip.Show(owner, anchor, action, opts)
	ShowLines(owner, anchor, ActionTooltip.Lines(action, opts));
end

function ActionTooltip.ShowHeader(owner, anchor, view)
	local hasMenu = DebindUI.ActionMenuTree.HeaderHasMenu(view.GroupActions(), DebindUI.ActionMenuTree.HeaderContext(view));
	ShowLines(owner, anchor, ActionTooltip.HeaderLines(view, hasMenu));
end

function ActionTooltip.Hide(tooltip)
	tooltip:SetMinimumWidth(0, false);
	tooltip:Hide();
end

-- A tooltip another owner took while the cursor sat on `owner` is theirs, minimum width included.
function ActionTooltip.HideIfOwned(owner)
	if (GameTooltip:IsOwned(owner)) then
		ActionTooltip.Hide(GameTooltip);
	end
end
