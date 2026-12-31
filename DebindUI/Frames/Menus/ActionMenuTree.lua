local _, DebindUI = ...;

-- The action menu as data: what it offers, built without a frame.
local ActionMenuTree = {};
DebindUI.ActionMenuTree = ActionMenuTree;

local Core = DebindUI.Core;
local Constants, L = Core.Constants, Core.L;

-- The menu's groups in the order it draws them, each by the label the issue check names the group a
-- problem is fixed in (Issues.lua's ACTION_CHECKS). The issue mark reads problems in this order too
-- (ActionTooltip.IssueLines), so the reader who opens the menu to fix one finds the groups as the mark
-- named them; written down twice, a group added to one and not the other reads out of place.
--
-- What is wrong with the action's own value comes first: a key that points at nothing is not a
-- condition on anything. A group is drawn where its first label stands, so a group that holds several
-- (Action Bars, Miscellaneous) stands at the first of them. CONDITION_LIFE, CONDITION_STEALTH and
-- CONDITION_SPELL_TO_CAST are groups no check can name: they stand here for the menu's order and the
-- issue mark never meets them.
ActionMenuTree.GROUP_ORDER = {
	"TYPE_MACRO", "TYPE_PETACTION", "TYPE_ACTIONBUTTON", "TYPE_FLYOUT", "TYPE_MACROTEXT", "TYPE_SETSWITCH",
	"KEY", "CASTING",
	"CONDITION_UNITS", "CONDITION_GROUP", "CONDITION_LIFE", "CONDITION_SPEC", "CONDITION_TALENT",
	"CONDITION_KNOWN", "CONDITION_SPELL_TO_CAST", "CONDITION_COMBAT", "CONDITION_SHAPESHIFT", "CONDITION_STEALTH",
	"CONDITION_BONUSBAR", "CONDITION_BARTAKEOVER", "CONDITION_SKYRIDING", "CONDITION_SWITCHES",
};

-- A node is one row of the menu:
--   kind      "title" | "divider" | "button" | "radio" | "checkbox" | "submenu"
--   label     the row's text
--   color     a title's colour
--   tooltip   lines in ActionTooltip's shape, under the row's label as the tooltip's title
--   blocked   why the row cannot be used, in words; a row that has one has no press and no children
--   holds     function(copy) -> boolean               (radio, checkbox)
--   apply     function(copy, on)                      (radio, checkbox) writes one copy, never calls the core
--   press     function(copies[, name]) -> the core's answer   (button; a radio too, where the write puts
--             another entry on the action and is no edit of a field: such a radio has a press in place of
--             an apply, and the drawing layer calls it and not UpdateActions) the selection this menu was
--             built over; it writes the copies and hands them to the core, and a raise there is the menu's
--             defect and is not recovered
--   confirm   { kind, targets }                       (button) a yes is asked first and the write is the answer's
--             (DebindUI.StaticPopup.Kinds[kind].answers), so the row has no press unless it is also pressed
--             without the question. targets are the copies the sentence counts
--   prompt    { kind }                                (button) a name is asked first and the write is the
--             answer's, which takes what was typed as typed: the box shows the `$` and the write adds it
--   window    "keyAssign" | "editMacro" | "convertMacro" | "replaceCatalog"
--                                                       (button) a window that stands over the selection, asked
--             for by name; the window reads the selection and not the copies this menu was built over
--   help      the name of a help page (Core.HELP_SECTIONS)  (button) leaves the menu for that page; its label
--             is the page's title, and the drawing layer dresses it as a way into a page
--   findSwitch  a switch's name                       (button) leaves the menu for a snapshot that holds it
--   enabled   function(copies) -> boolean             (any row but a title or divider) a lock drawn with no
--             reason, asked on every refresh over the selection the menu was built on: one that follows the
--             values, or one fixed when the menu is built that always answers false, where the row's own label
--             says why or nothing needs saying (the absent choice of a unit the action aims at, a talent block
--             with nothing in it).
--             `blocked` is the lock with its reason in the tooltip, fixed when the menu is built
--   active    function(copy) -> boolean               (submenu; a checkbox too, whose tick says less than its
--             colour does: a class box with some of its specializations picked) whether it has a value on it
--   issue     function(copy, issues) -> code, name    (submenu) the first problem the copy has in the
--             group, the colour and the sentence of the row; `issues` is ActionMenuTree.IssuesOf(copy),
--             asked once per copy by the caller and given to every group
--   children  { node, ... }                           (submenu; a checkbox too, for the rows that open
--             beside it)
--
-- The caller's context:
--   kind          "row" for a menu on actions picked in a list, "header" for one on a key heading
--   list          "layerList" | "keyList", the list the menu opened in
--   layerLabel    the finished text of the layer line under a row menu's name, nil for none
--   destinations  { { layerID, label }, ... } the layers Move to and Copy to offer
--   pick          function(copies) the press of Copy to hands the copies the core made, and Run sooner and Run
--                 later the action they moved, to be picked; a menu that builds one of those rows has one. The
--                 tree does not reach the store, and the drawing layer drops what a press answers, so the
--                 answer has to leave through here
--   ask           function(kind, copies, targets) where a row with a `confirm` or a `prompt` hands its
--                 question; read by the drawing layer (ActionMenu), never by the tree
--   open          function(window) where a row with a `window` hands its ask; read by the drawing layer too
--   showHelp      function(page) where a row with a `help` hands the page; read by the drawing layer too
--   findSwitch    function(name) where a row with a `findSwitch` hands the name; read by the drawing layer too
--   key          a heading's key, nil for the heap of actions with none
--   arrivalID     a heading's arrival, nil for the reader's own
-- A heading's kind, key and arrivalID are made by HeaderContext, for the menu a press opens and for the
-- tooltip that says whether there is one.
-- `pick` and `destinations` are not checked when the menu is built: a caller that leaves one out has a
-- wiring defect, and it raises where the field is read (for `pick`, at the press, after the press's write).
-- The menu the window opens always has both (ActionMenu.OpenForRequest fills `destinations`, and
-- Frames/Window.lua hands `pick`), so that raise is a defect to fix and not a state to recover from. The
-- same goes for `ask` and `open`, at the press of the row that asks.
-- The destinations arrive in the context because working them out here would give the menu a second
-- answer to which layers the reader can open.

local BadgedOf = DebindUI.ArrivalsOf;

local function AnyBadged(actions)
	return #BadgedOf(actions) > 0;
end

-- An action the order can move: a badged one is not on its key at all until it is accepted.
local function IsOrderable(copy)
	return copy.key ~= nil and copy.arrivalID == nil;
end

-- Asks for the neighbour of the copy on its key, as a copy in the direction, or nil and the reason there
-- is none. **The key's group is gathered once per call and answers both directions**; one held from
-- earlier may have been reordered since, so the press gathers it again. A copy no longer in its group
-- answers a reason through OrderSwapNeighbor's range check instead of raising: a menu stays open while
-- the action under it can be deleted.
local function OrderSwapNeighborOf(copy)
	local rows = Core.CollectCopiesForKey(copy.key);
	local index;
	for i, row in ipairs(rows) do
		if (row.action == copy) then
			index = i;
			break;
		end
	end
	return function(direction)
		local neighbor, reason = Core.OrderSwapNeighbor(rows, index, direction);
		return neighbor and neighbor.action, reason;
	end;
end

local function InstructionLines(text)
	return { { kind = "instruction", text = text } };
end

-- The only-one lock, for a group that is written one action at a time: put on a dozen at once, their
-- order among themselves stays put while their order against everything unpicked turns over, on keys the
-- reader is not looking at.
local function OnlyOneReason(actions)
	if (#actions ~= 1) then
		return L["MENU_BLOCKED_ONLY_ONE"];
	end
end

-- A locked row is a leaf even where the live one is a submenu: the submenu's arrow on a row that never
-- opens promises a step that is not there.
local function BlockedButton(label, reason)
	return { kind = "button", label = label, blocked = reason };
end

-- A way into a help page: the page's own title, which is what the help window's picker lists it by.
local function HelpRow(page)
	return { kind = "button", label = DebindUI.Help.TitleOf(page), help = page };
end

-- The ways into help pages that end a group's rows, under a divider. The pages are v1's, group by group. Added to
-- the end of `rows`.
local function AddHelpRows(rows, ...)
	rows[#rows + 1] = { kind = "divider" };
	for i = 1, select("#", ...) do
		rows[#rows + 1] = HelpRow((select(i, ...)));
	end
	return rows;
end

local Groups = {};
ActionMenuTree.Groups = Groups;

local function CountedLabel(count, oneKey, manyKey)
	if (count == 1) then
		return L[oneKey];
	end
	return format(L[manyKey], count);
end

-- Over the heap of keyless actions a heading names a state and not a key, so the labels say how many it
-- gathers; anywhere else the reader pointed at the thing itself.
local function IsKeylessHeading(context)
	return context.kind == "header" and context.key == nil;
end

function Groups.Accept(actions, context)
	local badged = BadgedOf(actions);
	if (#badged == 0) then
		return nil;
	end
	local label = L["APPROVE_IMPORT"];
	if (IsKeylessHeading(context)) then
		label = CountedLabel(#badged, "KEY_HEADER_APPROVE_ONE", "KEY_HEADER_APPROVE");
	end
	local node = {
		kind = "button",
		label = label,
		-- The copies are written before the core is asked, and a raise leaves them written: what the core
		-- refuses here is a shape this node should never have made, so it is the menu's defect to fix and
		-- not a case to undo.
		press = function(pressed)
			for i = 1, #pressed do
				pressed[i].arrivalID = nil;
			end
			return Core.UpdateActions(pressed);
		end,
	};
	-- The tooltip is written for one arrival ("this one"), so it stands only when that is all the menu is
	-- over, and says which of two things accepting does: one that came in with a key starts firing, one
	-- that came in with none does not.
	if (#actions == 1) then
		node.tooltip = InstructionLines(L[badged[1].key ~= nil and "ORDER_ACCEPT_DESC" or "ORDER_ACCEPT_NO_KEY_DESC"]);
	end
	return { node };
end

function Groups.Reject(actions, context)
	local badged = BadgedOf(actions);
	if (#badged == 0) then
		return nil;
	end
	local label = L["REJECT_IMPORT"];
	if (IsKeylessHeading(context)) then
		label = CountedLabel(#badged, "KEY_HEADER_REJECT_ONE", "KEY_HEADER_REJECT");
	end
	local node = {
		kind = "button",
		label = label,
		confirm = { kind = "reject", targets = badged },
	};
	if (#actions == 1) then
		node.tooltip = InstructionLines(format(L["REJECT_IMPORT_DESC"], L["STORAGE_TITLE"]));
	end
	return { node };
end

-- A row that opens the macro window on one action. It stands when some pick qualifies (`fits`), and
-- over several it is locked: the window is over one action's own body. Row menus only.
local function MacroWindowRow(actions, context, fits, labelKey, window)
	if (context.kind ~= "row") then
		return nil;
	end
	local any = false;
	for i = 1, #actions do
		any = any or fits(actions[i]);
	end
	if (not any) then
		return nil;
	end
	local label = L[labelKey];
	local reason = OnlyOneReason(actions);
	if (reason) then
		return { BlockedButton(label, reason) };
	end
	return { { kind = "button", label = label, window = window } };
end

local function IsMacroText(copy)
	return copy.type == Constants.MACROTEXT;
end

function Groups.EditMacro(actions, context)
	return MacroWindowRow(actions, context, IsMacroText, "EDIT_MACRO", "editMacro");
end

-- The same window, on the action as converted.
function Groups.Convert(actions, context)
	return MacroWindowRow(actions, context, Core.CanConvertToMacroText, "CONVERT_TO_MACRO_TEXT", "convertMacro");
end

-- Another thing for the picks to do, chosen in the catalog. Row menus only, and over any picks: several are
-- replaced at once, an arrival too, since replacing never touches the order numbers that moving and copying
-- would hand out again inside another group.
function Groups.Replace(_, context)
	if (context.kind ~= "row") then
		return nil;
	end
	return { { kind = "button", label = L["REPLACE_ACTION"], window = "replaceCatalog",
		tooltip = InstructionLines(L["REPLACE_ACTION_DESC"]) } };
end

-- The window that asks for one key for the selection. Over one arrival, or a heading over an arrival,
-- giving the key accepts it, and the label says so. Over the heap of keyless actions there is no set to
-- give a key: it would invent one the reader never made.
function Groups.SetKey(actions, context)
	if (IsKeylessHeading(context)) then
		return nil;
	end
	local header = context.kind == "header";
	local label = L[header and "KEY_HEADER_SET_KEY" or "ACTION_SET_KEY"];
	-- The core takes the badge off whatever is given a key, so any arrival among the picks is taken.
	local accepts = header and context.arrivalID ~= nil or (not header and AnyBadged(actions));
	if (accepts) then
		label = format(L["ACTION_SET_KEY_ACCEPT"], label, L["APPROVE_IMPORT"]);
	end
	local description;
	if (header) then
		description = accepts and "KEY_HEADER_SET_KEY_ACCEPT_DESC" or "KEY_HEADER_SET_KEY_DESC";
	elseif (#actions == 1) then
		description = accepts and "ACTION_SET_KEY_ACCEPT_DESC" or "ACTION_SET_KEY_DESC";
	else
		description = accepts and "BULK_SET_KEY_ACCEPT_DESC" or "BULK_SET_KEY_DESC";
	end
	return { { kind = "button", label = label, window = "keyAssign", tooltip = InstructionLines(L[description]) } };
end

-- Only where something has a key to take off. A heading over an arrival has none: giving the set a key
-- accepts it, and an item that only scattered it and left it waiting is the one answer that heading has no
-- use for.
function Groups.Unbind(actions, context)
	if (not DebindUI.AnyHasKey(actions) or (context.kind == "header" and context.arrivalID ~= nil)) then
		return nil;
	end
	local node = {
		kind = "button",
		label = L[context.kind == "header" and "KEY_HEADER_UNBIND" or "UNBIND"],
		press = DebindUI.StaticPopup.Unbind,
	};
	if (context.kind == "header") then
		node.tooltip = InstructionLines(L["KEY_HEADER_UNBIND_DESC"]);
	end
	local scattered = DebindUI.ScatteredByUnbinding(actions);
	if (#scattered > 0) then
		node.confirm = { kind = "unbind", targets = scattered };
	end
	return { node };
end

-- Run sooner and Run later stand over the key list only: the layer list draws one layer by name, so where
-- an action stands among the others on its key is not a question that list shows. They stand only where
-- the selection holds an action the order can move: with no key an action has no place among any, and an
-- arrival does not fire, so a place earlier or later settles nothing. A selection of only those gets
-- neither item, because "pick just one" would send the reader to a selection where they are gone.
function Groups.Order(actions, context)
	if (context.kind ~= "row" or context.list ~= "keyList") then
		return nil;
	end
	local orderable = false;
	for i = 1, #actions do
		orderable = orderable or IsOrderable(actions[i]);
	end
	if (not orderable) then
		return nil;
	end

	local reason = OnlyOneReason(actions);
	if (reason) then
		return { BlockedButton(L["ORDER_MOVE_UP"], reason), BlockedButton(L["ORDER_MOVE_DOWN"], reason) };
	end

	local ask = OrderSwapNeighborOf(actions[1]);

	local function Item(direction, labelKey, descKey)
		local label = L[labelKey];
		local neighbor, why = ask(direction);
		if (not neighbor) then
			return BlockedButton(label, L["ORDER_BLOCKED_" .. why]);
		end
		return {
			kind = "button",
			label = label,
			tooltip = InstructionLines(L[descKey]),
			-- Nothing is swapped when the neighbour is gone since the menu opened: swapping with whichever
			-- is there now would do something other than what the label promised. A swap is handed to the
			-- pick so that the key list shows the row where it went, which can be out of sight. The pick
			-- changes no selection: the only-one lock stands unless the right click that opened the menu
			-- folded onto this action, so it is picked alone already, and KeyWrites.PickMoved picks the set a
			-- key change moved again in the same way.
			press = function(pressed)
				local copy = pressed[1];
				local now = OrderSwapNeighborOf(copy)(direction);
				if (now and Core.SwapOrder(copy, now)) then
					context.pick({ copy });
				end
			end,
		};
	end

	return {
		Item(-1, "ORDER_MOVE_UP", "ORDER_MOVE_UP_DESC"),
		Item(1, "ORDER_MOVE_DOWN", "ORDER_MOVE_DOWN_DESC"),
	};
end

function Groups.Importance(actions, context)
	if (context.kind ~= "row") then
		return nil;
	end
	local label = L["IMPORTANCE"];
	local reason = OnlyOneReason(actions);
	if (reason) then
		return { BlockedButton(label, reason) };
	end

	local children = {};
	for i = Constants.MIN_IMPORTANCE, Constants.MAX_IMPORTANCE do
		local stored = Core.ImportanceToStored(i);
		children[#children + 1] = {
			kind = "radio",
			label = L["IMPORTANCE" .. i],
			holds = function(copy)
				return copy.priority == stored;
			end,
			apply = function(copy)
				copy.priority = stored;
			end,
		};
	end
	AddHelpRows(children, "ordering");
	return { {
		kind = "submenu",
		label = label,
		tooltip = InstructionLines(L["IMPORTANCE_DESC"] .. "|n|n" .. L["IMPORTANCE_SHARED_WARNING"]),
		active = function(copy)
			return copy.priority ~= nil;
		end,
		children = children,
	} };
end

-- Why moving and copying stand locked while something selected is an arrival, or nil. A move hands out a
-- fresh number at the back of a different group and the order its sender designed is gone with no sign of
-- it; a copy would leave what came in once waiting twice. With every one waiting there is nothing to take
-- out of the selection, so the way out is Accept.
local function BadgedMoveReason(actions)
	if (not AnyBadged(actions)) then
		return nil;
	end
	if (#actions == 1) then
		return L["MOVE_BLOCKED_IMPORTED"];
	end
	if (#BadgedOf(actions) == #actions) then
		return L["BULK_BLOCKED_ALL_IMPORTED"];
	end
	return L["BULK_BLOCKED_SOME_IMPORTED"];
end

-- The layer every selected action lives in, or nil when they are in more than one, or in none because
-- their originals were deleted since the menu opened: "already here" only has an answer when the
-- selection is in one place.
local function SharedLayerID(actions)
	local layerID = actions[1].layerID;
	for i = 2, #actions do
		if (actions[i].layerID ~= layerID) then
			return nil;
		end
	end
	return layerID;
end

local function MoveOrCopy(actions, context, isCopy)
	if (context.kind ~= "row") then
		return nil;
	end
	local label = L[isCopy and "COPY_TO" or "MOVE_TO"];
	local reason = BadgedMoveReason(actions);
	if (reason) then
		return { BlockedButton(label, reason) };
	end

	local fromLayerID = SharedLayerID(actions);
	local children = { { kind = "title", label = label } };
	for _, destination in ipairs(context.destinations) do
		local here = destination.layerID == fromLayerID;
		local child = {
			kind = "button",
			-- Named as every other row is, with the mark after it: a line named "current" alone would be a
			-- different kind of name in the middle of the list.
			label = here and format(L["CURRENT_TAB_SUFFIX"], destination.label) or destination.label,
		};
		-- Listed and locked, not left out, so the list has the same rows in both menus and a layer does
		-- not stand at one height under Move and another under Copy.
		if (here and not isCopy) then
			child.blocked = L["MOVE_TO_CURRENT_LAYER_BLOCKED"];
		else
			child.press = function(pressed)
				if (isCopy) then
					local made = Core.CopyActions(pressed, destination.layerID);
					-- The core makes nothing for an action that left every layer while the menu was open,
					-- and an empty pick is a command PickActions refuses.
					if (#made > 0) then
						context.pick(made);
					end
					return made;
				end
				return Core.MoveActions(pressed, destination.layerID);
			end;
		end
		children[#children + 1] = child;
	end
	return { { kind = "submenu", label = label, children = children } };
end

function Groups.MoveTo(actions, context)
	return MoveOrCopy(actions, context, false);
end

function Groups.CopyTo(actions, context)
	return MoveOrCopy(actions, context, true);
end

-- Off without deleting: the action keeps its conditions, its importance and its place on the key and
-- drops out of the rebuild ahead of every other filter.
function Groups.TurnOff(_, context)
	if (context.kind ~= "row") then
		return nil;
	end
	return { {
		kind = "checkbox",
		label = L["ACTION_DISABLED"],
		tooltip = InstructionLines(L["ACTION_DISABLED_DESC"]),
		holds = function(copy)
			return copy.disabled == true;
		end,
		apply = function(copy, on)
			copy.disabled = on and true or nil;
		end,
	} };
end

function Groups.Delete(actions, context)
	if (context.kind ~= "row") then
		return nil;
	end
	return { {
		kind = "button",
		label = L["DELETE"],
		confirm = { kind = "delete", targets = actions },
	} };
end

local band, bor = bit.band, bit.bor;

local function ConditionOf(copy, key)
	local conditions = copy.conditions;
	return conditions and conditions[key];
end

local WriteIn, WriteCondition = DebindUI.WriteIn, DebindUI.WriteCondition;

local function ConditionRadio(label, key, value)
	return {
		kind = "radio",
		label = label,
		holds = function(copy)
			return ConditionOf(copy, key) == value;
		end,
		apply = function(copy)
			WriteCondition(copy, key, value);
		end,
	};
end

-- One bit of a mask. A mask cleared of its last bit stays as 0: nothing picked is a problem the row
-- reports, not the same thing as no condition.
local function ConditionBox(label, key, flag)
	return {
		kind = "checkbox",
		label = label,
		holds = function(copy)
			return band(ConditionOf(copy, key) or 0, flag) == flag;
		end,
		apply = function(copy, on)
			local mask = ConditionOf(copy, key) or 0;
			WriteCondition(copy, key, on and bor(mask, flag) or mask - band(mask, flag));
		end,
	};
end

-- The words of a group's three radios: the group's own where the locale has them, the client's otherwise.
local function OffLabel(prefix)
	return rawget(L, prefix .. "_DISABLE") or L["DISABLE"];
end

local function YesLabel(prefix)
	return rawget(L, prefix .. "_YES") or YES;
end

local function NoLabel(prefix)
	return rawget(L, prefix .. "_NO") or NO;
end

-- Every problem the copy has: what each group row's `issue` is handed. The caller asks it once per copy
-- and gives the one answer to every group, since each group only picks its own out of the list.
function ActionMenuTree.IssuesOf(copy)
	return Core.ListBindingIssues(copy);
end

-- The first problem of `issues` under one of `labels`, the groups' own labels in GROUP_ORDER.
local function IssueIn(labels)
	if (next(labels) == nil) then
		return function() end;
	end
	return function(_, issues)
		for _, issue in ipairs(issues) do
			if (labels[issue.label]) then
				return issue.code, issue.arg;
			end
		end
	end
end

-- A group row named by words as they are: a switch, a unit, a talent. **Never looked up in the locale**,
-- since a name that happened to be a key (or a key's `_DESC` partner) would be swapped for a translation.
-- `children` are its rows under its own title; `labels` are the issue labels it answers for.
local function NamedGroupRow(label, labels, children, active, issue)
	local rows = { { kind = "title", label = label } };
	for i = 1, #children do
		rows[#rows + 1] = children[i];
	end
	return {
		kind = "submenu",
		label = label,
		active = active,
		issue = issue or IssueIn(labels),
		children = rows,
	};
end

-- A group row named by a locale key, with the `_DESC` string the locale has for it as its tooltip.
local function GroupRow(labelKey, labels, children, active, issue)
	local row = NamedGroupRow(L[labelKey], labels, children, active, issue);
	local description = rawget(L, labelKey .. "_DESC");
	if (description) then
		row.tooltip = InstructionLines(description);
	end
	return row;
end

-- A group that holds groups: it has a value or a problem when one of them has. `extra` are rows under
-- the groups that are not groups themselves.
local function ParentRow(labelKey, labels, groups, extra)
	local own = IssueIn(labels);
	local children = {};
	for i = 1, #groups do
		children[#children + 1] = groups[i];
	end
	for i = 1, #(extra or {}) do
		children[#children + 1] = extra[i];
	end
	return GroupRow(labelKey, labels, children,
		function(copy)
			for i = 1, #groups do
				if (groups[i].active(copy)) then
					return true;
				end
			end
			return false;
		end,
		function(copy, issues)
			local code, name = own(copy, issues);
			for i = 1, #groups do
				if (code) then
					break;
				end
				code, name = groups[i].issue(copy, issues);
			end
			return code, name;
		end);
end

local function HasCondition(key)
	return function(copy)
		return ConditionOf(copy, key) ~= nil;
	end
end

-- Off, yes, no: a condition that is on, off or not asked.
local function YesNoRow(labelKey, key)
	return GroupRow(labelKey, { [labelKey] = true }, {
		ConditionRadio(OffLabel(labelKey), key, nil),
		ConditionRadio(YesLabel(labelKey), key, true),
		ConditionRadio(NoLabel(labelKey), key, false),
	}, HasCondition(key));
end

-- Off, then a box for each bit.
local function MaskRow(labelKey, key, boxes)
	local children = { ConditionRadio(OffLabel(labelKey), key, nil) };
	for i = 1, #boxes do
		local box = ConditionBox(boxes[i].label, key, boxes[i].flag);
		box.tooltip = boxes[i].tooltip;
		children[#children + 1] = box;
	end
	return GroupRow(labelKey, { [labelKey] = true }, children, HasCondition(key));
end

-- The condition groups are drawn over a menu on picked rows only; a key heading has none.
local function ForRows(build)
	return function(actions, context)
		if (context.kind ~= "row") then
			return nil;
		end
		return build(actions, context);
	end;
end

-- One row for each switch the picks name that nothing defines, leading to a snapshot that holds it, then the way
-- into the page on it. Drawn with the actions' rows and not under the conditions, since a macro body names a
-- switch as well. With no Storage tab to lead to, the page stands alone: making the switch by hand is on it too.
-- No divider before it, as it goes with the rows above it and not with the whole section.
Groups.FindSwitch = ForRows(function(actions)
	local names = Core.UndefinedSwitchNames(actions);
	if (#names == 0) then
		return nil;
	end
	local nodes = {};
	if (Core.StoreEnabled()) then
		for _, name in ipairs(names) do
			nodes[#nodes + 1] = {
				kind = "button",
				label = format(L["SWITCH_FIND_IN_STORAGE"], Core.PlainSwitchName(name), L["STORAGE_TITLE"]),
				findSwitch = name,
			};
		end
	end
	nodes[#nodes + 1] = HelpRow("missing-switch");
	return nodes;
end);

Groups.Combat = ForRows(function()
	return { YesNoRow("CONDITION_COMBAT", "combat") };
end);

Groups.Stealth = ForRows(function()
	return { YesNoRow("CONDITION_STEALTH", "stealth") };
end);

-- skyriding stands here and not beside the bar offsets it reads: nobody who wants "while flying" goes
-- looking for it under an action bar setting.
Groups.Miscellaneous = ForRows(function()
	return { ParentRow("CONDITION_MISC", {}, {
		YesNoRow("CONDITION_MOUNTED", "mounted"),
		YesNoRow("CONDITION_SKYRIDING", "skyriding"),
		YesNoRow("CONDITION_FLYABLE", "flyable"),
		YesNoRow("CONDITION_ADVFLYABLE", "advflyable"),
		YesNoRow("CONDITION_FLYING", "flying"),
		YesNoRow("CONDITION_INDOORS", "indoors"),
	}) };
end);

Groups.Group = ForRows(function()
	return { MaskRow("CONDITION_GROUP", "groups", {
		{ label = L["GROUP_NONE"], flag = Constants.GROUP_NONE },
		{ label = L["GROUP_PARTY"], flag = Constants.GROUP_PARTY },
		{ label = L["GROUP_RAID"], flag = Constants.GROUP_RAID },
	}) };
end);

-- Form 0 is no form at all. A form's own name is added where the client names it.
Groups.Shapeshift = ForRows(function()
	local boxes = {};
	for formID = 0, Constants.MAX_FORM do
		local name;
		if (formID == 0) then
			name = L["NO_SHAPESHIFT"];
		else
			local _, _, _, spellID = GetShapeshiftFormInfo(formID);
			name = spellID and (Core.GetSpellNameAndIconID(spellID)) or nil;
		end
		local label = format(L["CONDITION_FORM_N"], formID);
		if (name) then
			label = format("%s (%s)", label, name);
		end
		boxes[#boxes + 1] = { label = label, flag = 2 ^ formID };
	end
	return { MaskRow("CONDITION_SHAPESHIFT", "forms", boxes) };
end);

Groups.ActionBars = ForRows(function()
	local bars = {};
	for offset = 0, Constants.MAX_BONUSBAR_OFFSET do
		bars[#bars + 1] = { label = DebindUI.ActionText.BonusBarLabel(offset), flag = 2 ^ offset };
	end
	local takeover = {};
	for _, cell in ipairs(Constants.BARTAKEOVER_CELLS) do
		local box = { label = L[cell[2]], flag = cell[1] };
		if (cell[1] == Constants.BARTAKEOVER_REPLACED) then
			box.tooltip = InstructionLines(format(L["CONDITION_BARTAKEOVER_REPLACED_DESC"], L["CONDITION_BONUSBAR"]));
		end
		takeover[#takeover + 1] = box;
	end
	return { ParentRow("CONDITION_ACTIONBARS", {}, {
		MaskRow("CONDITION_BONUSBAR", "bonusbars", bars),
		MaskRow("CONDITION_BARTAKEOVER", "bartakeover", takeover),
		YesNoRow("CONDITION_EXTRABAR", "extrabar"),
	}) };
end);

local function UnitRowOf(copy, unit)
	local units = ConditionOf(copy, "units");
	local row = units and units[unit];
	if (type(row) == "table") then
		return row;
	end
end

-- Takes a unit's row out of the copy, and the `units` table with the last row.
local function DropUnitRow(copy, unit)
	local units = ConditionOf(copy, "units");
	units[unit] = nil;
	if (next(units) == nil) then
		WriteCondition(copy, "units", nil);
	end
end

-- The reader's own life is stored as the `dead` axis of the `player` row of the unit conditions, the
-- column the solver already measures every unit by. A second condition for it would be a second box in
-- the solver for one question. A switched-off row says nothing about it: the binding ignores the whole
-- condition while `disabled` stands, so a radio drawn from its `dead` would show a value that does nothing.
local function PlayerLife(copy)
	local row = UnitRowOf(copy, "player");
	if (row and not row.disabled) then
		return row.dead;
	end
end

-- Written in the stored shape: the row goes when nothing is left in it to remember, and the `units`
-- table with the last row. **The row goes by Sanitize's rule for a unit row (`SanitizeUnitRow`): a
-- switched-off row that remembers no axis is removed there**, and the core refuses a copy the sanitize
-- would change, so leaving one behind raises. The row always exists for the reader, so it is stored as
-- existing; `disabled` goes when a value is written.
local function WritePlayerLife(copy, dead)
	if (dead == nil) then
		local row = UnitRowOf(copy, "player");
		if (row) then
			row.dead = nil;
			if (not Core.UnitConditionRemembersAxis(row) and (row.disabled or row.exists ~= false)) then
				DropUnitRow(copy, "player");
			end
		end
		return;
	end
	local units = ConditionOf(copy, "units");
	if (units == nil) then
		units = {};
		WriteCondition(copy, "units", units);
	end
	local row = UnitRowOf(copy, "player");
	if (row == nil) then
		row = {};
		units.player = row;
	end
	row.disabled = nil;
	if (row.exists == nil) then
		row.exists = true;
	end
	row.dead = dead;
end

local function LifeRadio(label, value)
	return {
		kind = "radio",
		label = label,
		holds = function(copy)
			return PlayerLife(copy) == value;
		end,
		apply = function(copy)
			WritePlayerLife(copy, value);
		end,
	};
end

Groups.Life = ForRows(function()
	return { GroupRow("CONDITION_LIFE", {}, {
		LifeRadio(OffLabel("CONDITION_LIFE"), nil),
		LifeRadio(L["LIFE_ALIVE"], false),
		LifeRadio(L["LIFE_DEAD"], true),
	}, function(copy)
		return PlayerLife(copy) ~= nil;
	end) };
end);

-- The switches that exist, then any of `named` that nothing defines, sorted: a switch deleted while an action
-- still names it has to stay a row, or what the action names could not be read off the menu or changed.
local function ListedSwitchNames(named)
	local names = Core.GetSwitchNames();
	local listed = {};
	for _, name in ipairs(names) do
		listed[name] = true;
	end
	for _, name in ipairs(named) do
		if (not listed[name] and not Core.ResolveSwitchDefinition(name)) then
			listed[name] = true;
			names[#names + 1] = name;
		end
	end
	table.sort(names);
	return names;
end

-- [New Switch...]: the box asks for the name, and the answer (StaticPopup.Kinds[kind].answers) makes the switch and
-- puts it on the selection: as a condition (`newSwitchCondition`) or as the switch an on/off/toggle action
-- works (`newSwitchEntry`).
local function NewSwitchButton(kind)
	return {
		kind = "button",
		label = L["SWITCH_CREATE"],
		tooltip = InstructionLines(L["SWITCH_CREATE_DESC"]),
		prompt = { kind = kind },
	};
end

-- Taking a condition off is done under Switches and nowhere else, so a switch deleted while an action still
-- names it would otherwise leave a condition on the action with no way to reach it.
-- Hanging a condition on a name nothing defines is never offered, since the key it is on would never
-- fire; a name is made here and put on at once instead.
Groups.Switches = ForRows(function(actions)
	local named = {};
	for _, copy in ipairs(actions) do
		for name in pairs(copy.conditions or {}) do
			if (Constants.IsSwitchName(name)) then
				named[#named + 1] = name;
			end
		end
	end
	local names = ListedSwitchNames(named);

	local rows = {};
	for _, name in ipairs(names) do
		local row = NamedGroupRow(Core.PlainSwitchName(name), {}, {
			ConditionRadio(OffLabel("CONDITION_SWITCH"), name, nil),
			ConditionRadio(YesLabel("CONDITION_SWITCH"), name, true),
			ConditionRadio(NoLabel("CONDITION_SWITCH"), name, false),
		}, HasCondition(name), function(copy)
			if (ConditionOf(copy, name) ~= nil and not Core.ResolveSwitchDefinition(name)) then
				return Constants.BINDING_ISSUE_UNDEFINED_SWITCH, name;
			end
		end);
		rows[#rows + 1] = row;
	end
	local create = NewSwitchButton("newSwitchCondition");

	local row = ParentRow("CONDITION_SWITCHES", { CONDITION_SWITCHES = true }, rows, AddHelpRows({ create }, "switches"));
	row.tooltip = InstructionLines(L["SWITCHES_DESC"]);
	row.active = function(copy)
		for name in pairs(copy.conditions or {}) do
			if (Constants.IsSwitchName(name)) then
				return true;
			end
		end
		return false;
	end;
	return { row };
end);

-- The axes a unit's row is not asked about, for a unit that has one answer to the question: your own pet
-- is always something you can help and never in a group of yours. The menu's decision, not the core's.
local AXES_LEFT_OUT = { pet = { reaction = true, group = true } };

-- The units whose row also asks for a frame type and a role: only the frame under the pointer has a
-- type, and only the unit on a group frame a role, so no other unit token can be read for either.
local POINTED_FRAME_UNITS = { unitframe = true, ["@"] = true };

-- Resolved Unit first, then each unit a condition can hang on. `player` is edited under Alive or Dead,
-- where its row is the reader's own life, and `none` is no unit at all.
local LISTED_UNITS = { "@" };
for _, unit in ipairs(Core.SORTED_UNIT_LIST) do
	if (unit ~= "player" and unit ~= "none") then
		LISTED_UNITS[#LISTED_UNITS + 1] = unit;
	end
end

-- "exists", "absent", "disabled", or nil for a unit with no row. A switched-off row is a mode of its own
-- because it keeps its axes, which `UnitConditionForBinding` cannot show: it answers nil for it as for none.
local function UnitMode(copy, unit)
	local row = UnitRowOf(copy, unit);
	if (row == nil) then
		return nil;
	elseif (row.disabled) then
		return "disabled";
	elseif (Core.UnitConditionForBinding(row) == false) then
		return "absent";
	end
	return "exists";
end

local function UnitConditionStands(copy, unit)
	local mode = UnitMode(copy, unit);
	return mode == "exists" or mode == "absent";
end

-- Moves the mode and leaves the axes where they are: going to Off and back finds them still picked. The
-- stored shape is Sanitize's: a switched-off row has no `exists`, and one that remembers no axis is not
-- stored at all.
local function WriteUnitMode(copy, unit, mode)
	local stored = UnitRowOf(copy, unit);
	local row = stored or {};
	row.disabled = mode == "disabled" or nil;
	if (mode == "disabled") then
		row.exists = nil;
		if (not Core.UnitConditionRemembersAxis(row)) then
			if (stored) then
				DropUnitRow(copy, unit);
			end
			return;
		end
	else
		row.exists = mode == "exists";
	end
	local units = ConditionOf(copy, "units");
	if (units == nil) then
		units = {};
		WriteCondition(copy, "units", units);
	end
	units[unit] = row;
end

-- The rows below a unit's mode are locked until every selected action is on "exists": only then is there
-- a row to write an axis into. Asked on every refresh, so picking the mode unlocks them.
local function EveryUnitExists(unit)
	return function(copies)
		for i = 1, #copies do
			if (UnitMode(copies[i], unit) ~= "exists") then
				return false;
			end
		end
		return true;
	end;
end

local function UnitModeRadio(label, unit, mode)
	return {
		kind = "radio",
		label = label,
		holds = function(copy)
			local now = UnitMode(copy, unit);
			if (mode == "disabled") then
				return now == nil or now == "disabled";
			end
			return now == mode;
		end,
		apply = function(copy)
			WriteUnitMode(copy, unit, mode);
		end,
	};
end

-- A mask axis of a unit's row: all on is stored as none, and 0 is stored, since nothing picked is a
-- problem the row reports and not the same as asking nothing. **`apply` indexes the row without asking
-- whether it is there**: the copies are written only through nodes, and the box is pressed only while
-- `EveryUnitExists` is true over them, so a missing row is the drawing layer pressing a locked row, and
-- raising there is how that defect is found. **`holds` here and in `UnitLifeRadio` reads the axis whatever
-- the row's mode is**: a switched-off row only remembers its axes, and the locked rows show what turning
-- the unit back on will find (unlike the player's life, which has no mode row to remember it under).
local function UnitAxisBox(unit, axis, label, flag, all)
	return {
		kind = "checkbox",
		label = label,
		holds = function(copy)
			local row = UnitRowOf(copy, unit);
			local mask = row and row[axis];
			return mask == nil or band(mask, flag) == flag;
		end,
		apply = function(copy, on)
			local row = UnitRowOf(copy, unit);
			local mask = row[axis] or all;
			mask = on and bor(mask, flag) or mask - band(mask, flag);
			row[axis] = mask ~= all and mask or nil;
		end,
	};
end

local function UnitLifeRadio(unit, label, value)
	return {
		kind = "radio",
		label = label,
		holds = function(copy)
			local row = UnitRowOf(copy, unit);
			return (row and row.dead) == value;
		end,
		apply = function(copy)
			UnitRowOf(copy, unit).dead = value;
		end,
	};
end

local function Boxes(unit, axis, all, items)
	local boxes = {};
	for i = 1, #items do
		boxes[i] = UnitAxisBox(unit, axis, L[items[i][1]], items[i][2], all);
	end
	return boxes;
end

local REACTION_BOXES = {
	{ "REACTION_HELP", Constants.REACTION_HELP }, { "REACTION_HARM", Constants.REACTION_HARM },
	{ "REACTION_OTHER", Constants.REACTION_OTHER },
};
local UNITGROUP_BOXES = {
	{ "UNITGROUP_NONE", Constants.UNITGROUP_NONE }, { "UNITGROUP_PARTY", Constants.UNITGROUP_PARTY },
	{ "UNITGROUP_RAID", Constants.UNITGROUP_RAID },
};
local FRAMETYPE_BOXES = {
	{ "FRAMETYPE_PLAYER", Constants.FRAMETYPE_PLAYER }, { "FRAMETYPE_PET", Constants.FRAMETYPE_PET },
	{ "FRAMETYPE_GROUP", Constants.FRAMETYPE_GROUP }, { "FRAMETYPE_TARGET", Constants.FRAMETYPE_TARGET },
	{ "FRAMETYPE_BOSS", Constants.FRAMETYPE_BOSS }, { "FRAMETYPE_ARENA", Constants.FRAMETYPE_ARENA },
	{ "FRAMETYPE_UNKNOWN", Constants.FRAMETYPE_UNKNOWN },
};
-- No Role is a value to pick: it is the answer for a unit nobody gave a role, and not a failure to find one.
local ROLE_BOXES = {
	{ "ROLE_TANK", Constants.ROLE_TANK }, { "ROLE_HEALER", Constants.ROLE_HEALER },
	{ "ROLE_DAMAGER", Constants.ROLE_DAMAGER }, { "ROLE_NONE", Constants.ROLE_NONE },
};

-- A divider, a title and the rows of one axis, each locked until the unit's mode is "exists".
local function AxisBlock(titleKey, rows, enabled)
	local block = { { kind = "divider" }, { kind = "title", label = L[titleKey] } };
	for i = 1, #rows do
		rows[i].enabled = rows[i].enabled or enabled;
		block[#block + 1] = rows[i];
	end
	return block;
end

-- The roles sit under the Group Frames box: only that kind of frame can answer one, so they are locked
-- with the box unticked as well. Their lock is the unit's (`enabled`) and then the box's: the mode check
-- is not written a second time here, so a change to when a unit's axes unlock is made in
-- `EveryUnitExists` alone.
local function FrameTypeBoxes(unit, enabled)
	local boxes = Boxes(unit, "frameTypes", Constants.FRAMETYPE_ALL, FRAMETYPE_BOXES);
	for i, box in ipairs(boxes) do
		box.tooltip = InstructionLines(L["CONDITION_FRAMETYPES_DESC"]);
		if (FRAMETYPE_BOXES[i][2] == Constants.FRAMETYPE_GROUP) then
			local group = box;
			box.children = { { kind = "title", label = L["CONDITION_ROLE"] } };
			for _, role in ipairs(Boxes(unit, "role", Constants.ROLE_ALL, ROLE_BOXES)) do
				role.tooltip = InstructionLines(L["CONDITION_ROLE_DESC"]);
				role.enabled = function(copies)
					if (not enabled(copies)) then
						return false;
					end
					for n = 1, #copies do
						if (not group.holds(copies[n])) then
							return false;
						end
					end
					return true;
				end;
				box.children[#box.children + 1] = role;
			end
		end
	end
	return boxes;
end

local function ResolvedUnitTooltip()
	return InstructionLines(format(L["RESOLVED_TARGET_DESC"], L["TARGET_UNIT"], AUTO_SELF_CAST_KEY_TEXT,
		FOCUS_CAST_KEY_TEXT, L["CASTING_AS_USUAL"], L["POINTED_UNIT_CAST"], L["CASTING_POINTED_CAST"],
		DebindUI.ActionText.CastAutomaticLabel("autoSelfCast"), L["CASTING_NORMAL"]));
end

local function UnitRow(unit)
	local isResolved = unit == "@";
	local enabled = EveryUnitExists(unit);
	local absent = UnitModeRadio(L["CONDITION_UNIT_DOES_NOT_EXIST"], unit, "absent");
	if (isResolved) then
		-- The row it names is what the action aims at, and a unit that is not there cannot be aimed at.
		-- Locked and not left out, so it reads as the same menu as every other unit's.
		absent.enabled = function()
			return false;
		end;
	end
	local children = {
		UnitModeRadio(L["DISABLE"], unit, "disabled"),
		UnitModeRadio(L["CONDITION_UNIT_EXISTS"], unit, "exists"),
		absent,
	};
	local skipped = AXES_LEFT_OUT[unit] or {};
	local function Add(rows)
		for i = 1, #rows do
			children[#children + 1] = rows[i];
		end
	end
	if (not skipped.reaction) then
		Add(AxisBlock("CONDITION_REACTIONS", Boxes(unit, "reaction", Constants.REACTION_ALL, REACTION_BOXES), enabled));
	end
	Add(AxisBlock("CONDITION_LIFE", {
		UnitLifeRadio(unit, L["DISABLE"], nil),
		UnitLifeRadio(unit, L["LIFE_ALIVE"], false),
		UnitLifeRadio(unit, L["LIFE_DEAD"], true),
	}, enabled));
	if (not skipped.group) then
		Add(AxisBlock("CONDITION_UNIT_GROUP", Boxes(unit, "group", Constants.UNITGROUP_ALL, UNITGROUP_BOXES), enabled));
	end
	if (POINTED_FRAME_UNITS[unit]) then
		Add(AxisBlock("CONDITION_FRAMETYPES", FrameTypeBoxes(unit, enabled), enabled));
	end
	if (isResolved) then
		-- Not locked for a unit picked under Target, where it does nothing: locking it would make the
		-- reader clear Target before they could tick it. Locked while the row is Off, as the axes are:
		-- with no condition here there is nothing for a unit to fail.
		children[#children + 1] = { kind = "divider" };
		children[#children + 1] = {
			kind = "checkbox",
			label = L["RESOLVED_TARGET_FALLBACK"],
			tooltip = InstructionLines(format(L["RESOLVED_TARGET_FALLBACK_DESC"], AUTO_SELF_CAST_KEY_TEXT,
				FOCUS_CAST_KEY_TEXT, L["TARGET_UNIT"])),
			enabled = enabled,
			holds = Core.FallsBackToSelf,
			apply = function(copy, on)
				WriteIn(copy, "casting", "fallbackToSelf", on and true or nil);
			end,
		};
	end

	local name = isResolved and L["RESOLVED_TARGET"] or DebindUI.ActionText.UNIT_LABELS[unit].name;
	local row = NamedGroupRow(name, {}, children, function(copy)
		return UnitConditionStands(copy, unit);
	end, function(copy)
		-- Not the shared list: its entries do not say which unit's row they are about, and two units with the
		-- same problem are one entry in it. The row asks the core about its own unit, as the tooltip does, and
		-- takes the strongest code, which is what its colour needs.
		return Core.GetBindingIssue(copy, "units", nil, unit);
	end);
	if (isResolved) then
		row.tooltip = ResolvedUnitTooltip();
	end
	return row;
end

Groups.Units = ForRows(function()
	local rows = { {
		kind = "radio",
		label = L["DISABLE_ALL"],
		holds = function(copy)
			for _, unit in ipairs(LISTED_UNITS) do
				if (UnitConditionStands(copy, unit)) then
					return false;
				end
			end
			return true;
		end,
		-- Turns off and does not erase: the axes stay, so turning a unit back on finds them picked.
		apply = function(copy)
			for _, unit in ipairs(LISTED_UNITS) do
				if (UnitConditionStands(copy, unit)) then
					WriteUnitMode(copy, unit, "disabled");
				end
			end
		end,
	} };
	for _, unit in ipairs(LISTED_UNITS) do
		rows[#rows + 1] = UnitRow(unit);
	end
	return { GroupRow("CONDITION_UNITS", { CONDITION_UNITS = true }, rows, function(copy)
		for _, unit in ipairs(LISTED_UNITS) do
			if (UnitConditionStands(copy, unit)) then
				return true;
			end
		end
		return false;
	end) };
end);

local function SpecsOf(copy)
	return ConditionOf(copy, "specs");
end

-- Writes one class's mask into the copy's set. The set stays standing when its last box comes off: a
-- condition holding no specialization says that nothing is picked, which the row reports
-- (`BINDING_ISSUE_SPECS_NONE_SELECTED`), and is not the same as no condition. A class left with none of
-- its own specializations' bits has no key at all, the shape Sanitize leaves and the core's own reading
-- (`SpecSetHoldsAnyOfClass`): a bit no specialization of the class has is one no character satisfies.
-- Turning a box off on an action with no set writes nothing, since there is nothing picked to take back.
local function WriteSpecs(copy, classID, on, write)
	local specs = SpecsOf(copy);
	if (specs == nil) then
		if (not on) then
			return;
		end
		specs = {};
		WriteCondition(copy, "specs", specs);
	end
	write(specs);
	if (not Core.SpecSetHoldsAnyOfClass(specs, classID)) then
		specs[classID] = nil;
	end
end

local function SpecBox(classID, spec)
	local flag = Constants.SpecIndexFlag(spec.index);
	local function Holds(copy)
		return Core.SpecSetHoldsIndex(SpecsOf(copy), classID, spec.index);
	end
	return {
		kind = "checkbox",
		label = spec.name or L["NO_SPECIALIZATION"],
		holds = Holds,
		apply = function(copy, on)
			WriteSpecs(copy, classID, on, function(specs)
				local mask = Core.SpecSetMaskFor(specs, classID) or 0;
				specs[classID] = on and bor(mask, flag) or mask - band(mask, flag);
			end);
		end,
		active = Holds,
	};
end

-- The class's own box holds when every specialization under it is picked, and it paints itself when any
-- is, since a box that holds some has no third state to show it. A class of one specialization has no
-- rows under it: the one box would write the bit the class box writes.
local function ClassBox(class)
	local classID = class.id;
	local box = {
		kind = "checkbox",
		label = Constants.CLASS_NAMES[class.classFile],
		holds = function(copy)
			return Core.SpecSetHoldsClass(SpecsOf(copy), classID);
		end,
		apply = function(copy, on)
			WriteSpecs(copy, classID, on, function(specs)
				Core.SetClassInSpecSet(specs, classID, on);
			end);
		end,
		active = function(copy)
			return Core.SpecSetHoldsAnyOfClass(SpecsOf(copy), classID);
		end,
	};
	if (#class.specs > 1) then
		box.children = {};
		for _, spec in ipairs(class.specs) do
			box.children[#box.children + 1] = SpecBox(classID, spec);
		end
	end
	return box;
end

-- Every class is offered and not just the reader's: an action in the account layer is pressed by
-- characters of other classes. A class of no specialization is not a class to pick.
Groups.Specs = ForRows(function()
	local children = { ConditionRadio(OffLabel("CONDITION_SPEC"), "specs", nil) };
	for _, class in ipairs(Core.ClassSpecCatalog()) do
		if (#class.specs > 0) then
			children[#children + 1] = ClassBox(class);
		end
	end
	local row = GroupRow("CONDITION_SPEC", { CONDITION_SPEC = true }, children, HasCondition("specs"));
	row.tooltip = InstructionLines(format(L["CONDITION_SPEC_DESC"], L["SHARED_BINDINGS"]));
	return { row };
end);

local TALENT_STATES = { "taken", "notTaken" };

-- The talents of one row, or of a whole section. **A stored id is one of them when it is the row's own or
-- carries the row's name**, as `EntryHolds` matches them: a talent has an id per specialization and the
-- row holds the first it met, so a list written elsewhere can name the talent by another.
local function TalentSet(talents)
	local set = { ids = {}, names = {} };
	for _, talent in ipairs(talents) do
		set.ids[talent.id] = true;
		set.names[talent.name] = true;
	end
	return set;
end

local function InTalentSet(set, id)
	return set.ids[id] or set.names[Core.GetSpellNameAndIconID(id)] or false;
end

local function ListHolds(list, set)
	for i = 1, list and #list or 0 do
		if (InTalentSet(set, list[i])) then
			return true;
		end
	end
	return false;
end

local function TalentEntry(copy, specID)
	local talents = ConditionOf(copy, "talents");
	return talents and talents[specID];
end

-- "taken", "notTaken" or nil for a talent that action says nothing about.
local function TalentState(copy, specID, set)
	local entry = TalentEntry(copy, specID);
	for _, state in ipairs(TALENT_STATES) do
		if (ListHolds(Core.Talents.ListOf(entry, state), set)) then
			return state;
		end
	end
end

local function TalentsTouch(copy, specID, set)
	return TalentState(copy, specID, set) ~= nil;
end

-- Puts a talent on one of the two lists or on neither. Off takes out every id that names it; a list that
-- already names it is left as it is, since a second id of the same talent would say nothing more.
local function WriteTalent(copy, specID, talent, set, state)
	local talents = ConditionOf(copy, "talents");
	if (talents == nil) then
		talents = {};
		WriteCondition(copy, "talents", talents);
	end
	local entry = talents[specID];
	if (entry == nil) then
		entry = {};
		talents[specID] = entry;
	end
	for _, name in ipairs(TALENT_STATES) do
		local list = entry[name];
		if (name == state) then
			if (not ListHolds(list, set)) then
				list = list or {};
				entry[name] = list;
				list[#list + 1] = talent.id;
			end
		else
			for i = #(list or {}), 1, -1 do
				if (InTalentSet(set, list[i])) then
					table.remove(list, i);
				end
			end
		end
	end
	WriteCondition(copy, "talents", Core.Talents.PruneCondition(talents));
end

local function TalentRow(specID, talent)
	local set = TalentSet({ talent });
	local function State(label, state)
		return {
			kind = "radio",
			label = label,
			holds = function(copy)
				return TalentState(copy, specID, set) == state;
			end,
			apply = function(copy)
				WriteTalent(copy, specID, talent, set, state);
			end,
		};
	end
	return NamedGroupRow(talent.name, {}, {
		State(L["DISABLE"], nil),
		State(L["CONDITION_TALENT_TAKEN"], "taken"),
		State(L["CONDITION_TALENT_NOT_TAKEN"], "notTaken"),
	}, function(copy)
		return TalentsTouch(copy, specID, set);
	end);
end

-- Talents set on a specialization other than the one being played: the menu lists only the one being
-- played, so they have no row of their own to be seen or taken off. With no specialization being played
-- every entry is another's, which is the same case.
local function HasOtherSpecTalents(copy, specID)
	for other in pairs(ConditionOf(copy, "talents") or {}) do
		if (other ~= specID) then
			return true;
		end
	end
	return false;
end

local function OtherSpecTalentRows(actions, specID)
	local rows = { { kind = "divider" }, { kind = "title", label = L["CONDITION_TALENT_OTHER_SPECS"] } };
	local any = false;
	for _, copy in ipairs(actions) do
		any = any or HasOtherSpecTalents(copy, specID);
	end
	-- The block stands whether or not there is anything in it: the talents of another specialization are
	-- not listed here, so a reader who has none could not tell that from the menu not saying.
	if (not any) then
		rows[#rows + 1] = {
			kind = "button",
			label = L["CONDITION_TALENT_NO_OTHERS"],
			enabled = function()
				return false;
			end,
		};
		return rows;
	end
	rows[#rows + 1] = {
		kind = "button",
		label = L["CONDITION_TALENT_CLEAR_OTHERS"],
		tooltip = InstructionLines(L["CONDITION_TALENT_CLEAR_OTHERS_DESC"]),
		press = function(pressed)
			for _, copy in ipairs(pressed) do
				local talents = ConditionOf(copy, "talents");
				for other in pairs(talents or {}) do
					if (other ~= specID) then
						talents[other] = nil;
					end
				end
				if (talents) then
					WriteCondition(copy, "talents", Core.Talents.PruneCondition(talents));
				end
			end
			return Core.UpdateActions(pressed);
		end,
	}
	return rows;
end

-- The talents of the specialization being played, and written to it alone: a row written to every
-- specialization of the class would put a setting where the reader, who opens this menu on the one
-- being played, could not see or take it off. A selection of several is fine: the rows come from the
-- character and not from an action.
Groups.Talents = ForRows(function(actions)
	local specID = Core.SpecIDForIndex(C_SpecializationInfo.GetSpecialization());
	local children = {};
	if (specID) then
		for _, section in ipairs(Core.Talents.GetSectionRows()) do
			if (#section.rows > 0) then
				local set, rows = TalentSet(section.rows), {};
				for _, talent in ipairs(section.rows) do
					rows[#rows + 1] = TalentRow(specID, talent);
				end
				-- A hero tree's name is just a name where the other sections are named after a heading the
				-- reader already reads as one (their class, their specialization, PvP).
				local label = section.name or UNKNOWNOBJECT;
				if (section.key == "hero") then
					label = format(L["CONDITION_TALENT_HERO"], label);
				end
				children[#children + 1] = NamedGroupRow(label, {}, rows, function(copy)
					return TalentsTouch(copy, specID, set);
				end);
			end
		end
	end
	for _, row in ipairs(OtherSpecTalentRows(actions, specID)) do
		children[#children + 1] = row;
	end
	return { GroupRow("CONDITION_TALENT", { CONDITION_TALENT = true }, children, HasCondition("talents")) };
end);

local function AnySpell(actions)
	for _, copy in ipairs(actions) do
		if (copy.type == Constants.SPELL) then
			return true;
		end
	end
	return false;
end

-- One row of Known Spell: the value stored and the words that name it.
local function KnownRows(copy)
	local rows, seen = {}, {};
	local function Add(value, label)
		if (value ~= nil and label ~= nil and not seen[value]) then
			seen[value] = true;
			rows[#rows + 1] = { value = value, label = label };
		end
	end
	local function NameOf(spell)
		return (Core.GetSpellNameAndIconID(spell));
	end

	-- What is stored leads, and is there when the walk does not know it: a name from another
	-- specialization, an id the client cannot name, or the `true` that asks about the action's own spell.
	local stored = ConditionOf(copy, "known");
	if (stored == true) then
		Add(true, L["CONDITION_KNOWN_YES"]);
	elseif (stored ~= nil) then
		-- An id is shown as the number: it asks about the spell book as well, which the name row for the
		-- same spell does not, and two rows with one word on them would be a choice nobody could read.
		Add(stored, Core.PlainActionText(tostring(stored)));
	end

	-- The spells that share a root with this one, root first: a talent that replaces a spell is what the
	-- reader is picking between. Rows are names because that is what the condition stores (a spell has an
	-- id per specialization).
	local root = Core.ResolveBaseSpell(copy.value, copy.resolvedSpellID);
	local family = root and Core.Spells.GetFamilies()[root];
	for i = 1, family and #family or 0 do
		local name = NameOf(family[i]);
		Add(name, name);
	end

	-- The action's own spell, last and usually already there. The walk covers only what this
	-- specialization can obtain, so an action holding another one's spell would otherwise open a menu with
	-- nothing to pick.
	local own = NameOf(copy.value);
	Add(own, own);
	return rows;
end

-- A spell's condition alone: an item or a macro is not something one can fail to know, and the
-- spec-resolved types ask the wider question under Spell to Cast. The rows come out of the action's own
-- spell, so a selection has no one list to offer.
Groups.Known = ForRows(function(actions)
	if (not AnySpell(actions)) then
		return nil;
	end
	local reason = OnlyOneReason(actions);
	if (reason) then
		return { BlockedButton(L["CONDITION_KNOWN"], reason) };
	end
	local children = { ConditionRadio(OffLabel("CONDITION_KNOWN"), "known", nil) };
	for _, row in ipairs(KnownRows(actions[1])) do
		children[#children + 1] = ConditionRadio(row.label, "known", row.value);
	end
	return { GroupRow("CONDITION_KNOWN", { CONDITION_KNOWN = true }, children, HasCondition("known")) };
end);

local function IsSpecResolved(copy)
	return Constants.SPEC_RESOLVED_TYPES[copy.type] == true;
end

-- Whether there is a spell to cast at all, for the three types that resolve theirs by specialization: a
-- resurrection can know every spell it has and still have none for a living target. **Written to the
-- spec-resolved actions alone, and an action it does not apply to holds both rows**, so a mixed selection
-- reads the way the ones it applies to do.
Groups.SpellToCast = ForRows(function(actions)
	local applies = false;
	for _, copy in ipairs(actions) do
		applies = applies or IsSpecResolved(copy);
	end
	if (not applies) then
		return nil;
	end
	local function Radio(label, value)
		return {
			kind = "radio",
			label = label,
			holds = function(copy)
				return not IsSpecResolved(copy) or (copy.skipWhenUnusable == true) == value;
			end,
			apply = function(copy)
				if (IsSpecResolved(copy)) then
					copy.skipWhenUnusable = value or nil;
				end
			end,
		};
	end
	local yes = Radio(L["CONDITION_SPELL_TO_CAST_YES"], true);
	yes.tooltip = InstructionLines(L["CONDITION_SPELL_TO_CAST_YES_DESC"]);
	return { GroupRow("CONDITION_SPELL_TO_CAST", {}, { Radio(L["DISABLE"], false), yes }, function(copy)
		return copy.skipWhenUnusable ~= nil;
	end) };
end);

-- Which rank a spell casts, on a client whose spells have ranks: the highest known, or one held on
-- purpose to spend less mana. The rows are the ranks of the action's own spell, so one action at a time,
-- and they are the client's own subtexts.
Groups.SpellRank = ForRows(function(actions)
	if (not Core.Client.SPELLS_HAVE_RANKS or not AnySpell(actions)) then
		return nil;
	end
	local label = L["SPELL_RANK"];
	local reason = OnlyOneReason(actions);
	if (reason) then
		return { BlockedButton(label, reason) };
	end

	local function Radio(rankLabel, id)
		return {
			kind = "radio",
			label = rankLabel,
			holds = function(copy)
				return copy.pinnedSpell == id;
			end,
			apply = function(copy)
				copy.pinnedSpell = id;
			end,
		};
	end
	local children = { Radio(L["SPELL_RANK_HIGHEST"], nil) };
	local ranks = Core.Client.SpellRanks(actions[1].value);
	-- The held rank stays a row where the book has it no more, as with a string brought over from a
	-- character that has learned more or a Clique binding's cast text: nothing else shows it is held.
	local held = actions[1].pinnedSpell;
	for _, rank in ipairs(ranks) do
		if (rank.id == held) then
			held = nil;
		end
	end
	if (held ~= nil) then
		ranks[#ranks + 1] = { id = held,
			subtext = type(held) == "string" and Core.PlainActionText(held) or C_Spell.GetSpellSubtext(held) };
	end
	-- The client answers "" for a spell whose text it has not loaded, and a radio with no words on it
	-- says nothing about which rank it pins.
	for _, rank in ipairs(ranks) do
		local text = rank.subtext;
		children[#children + 1] = Radio(text ~= nil and text ~= "" and text or tostring(rank.id), rank.id);
	end
	return { GroupRow("SPELL_RANK", {}, children, function(copy)
		return copy.pinnedSpell ~= nil;
	end) };
end);

local function HowManyPass(actions, passes)
	local count = 0;
	for _, copy in ipairs(actions) do
		if (passes(copy)) then
			count = count + 1;
		end
	end
	if (count == 0) then
		return "none";
	end
	return count == #actions and "all" or "some";
end

-- The three verbs of an on/off/toggle action, top to bottom. Spelled out in this order: `SETSWITCH_MODES`
-- is a lookup and would order the rows differently on every client, and a menu whose rows move is one the
-- hand cannot learn.
local SETSWITCH_VERBS = {
	{ type = Constants.SETSWITCH_ON, label = "SWITCH_ACTION_ON" },
	{ type = Constants.SETSWITCH_OFF, label = "SWITCH_ACTION_OFF" },
	{ type = Constants.SETSWITCH_TOGGLE, label = "SWITCH_ACTION_TOGGLE" },
};

local function IsSetSwitch(copy)
	return Constants.SETSWITCH_MODES[copy.type] ~= nil;
end

local ReplaceEntries, WithSwitch = DebindUI.ReplaceEntries, DebindUI.WithSwitch;

-- Which switch an on/off/toggle action works and what the key does to it, in one row: "turn $burst on" is
-- one sentence, and a reader with the verb in one menu and the switch in another would hold half of it in
-- mind while opening the other. First in the menu, since on an action just added with no switch picked it is
-- the one thing worth doing. A name no one defines stays a row while an action names it, **whatever it looks
-- like** (one from a shared string need not begin with `$`, and unlike a condition's key, a value has nothing
-- in it that is not a switch's to filter out): what that action names could not be read off the menu
-- otherwise, and no condition can simply be taken off here, since an action with no switch is the
-- unfinished state and not a clean one.
Groups.SwitchEntry = ForRows(function(actions)
	local label = L["TYPE_SETSWITCH"];
	local setting = HowManyPass(actions, IsSetSwitch);
	if (setting == "none") then
		return nil;
	elseif (setting == "some") then
		return { BlockedButton(label, L["MENU_BLOCKED_SOME_CANNOT"]) };
	end

	local named = {};
	for _, copy in ipairs(actions) do
		if (type(copy.value) == "string") then
			named[#named + 1] = copy.value;
		end
	end
	local undefined = Constants.BINDING_ISSUE_UNDEFINED_SWITCH;
	local children = {};
	for _, name in ipairs(ListedSwitchNames(named)) do
		local row = {
			kind = "radio",
			label = Core.PlainSwitchName(name),
			holds = function(copy)
				return copy.value == name;
			end,
			press = function(copies)
				return ReplaceEntries(copies, WithSwitch(name));
			end,
		};
		if (not Core.ResolveSwitchDefinition(name)) then
			local text = DebindUI.ActionText.IssueSentence(undefined, name);
			row.tooltip = { { kind = "colored", text = text, color = DebindUI.ActionText.IssueColor(undefined) } };
		end
		children[#children + 1] = row;
	end
	children[#children + 1] = NewSwitchButton("newSwitchEntry");
	children[#children + 1] = { kind = "divider" };
	children[#children + 1] = { kind = "title", label = L["SWITCH_ACTION_TITLE"] };
	for _, verb in ipairs(SETSWITCH_VERBS) do
		children[#children + 1] = {
			kind = "radio",
			label = L[verb.label],
			holds = function(copy)
				return copy.type == verb.type;
			end,
			press = function(copies)
				return ReplaceEntries(copies, function(copy)
					return { type = verb.type, value = copy.value };
				end);
			end,
		};
	end

	local row = NamedGroupRow(label, { TYPE_SETSWITCH = true }, children, function(copy)
		return type(copy.value) == "string";
	end);
	row.tooltip = InstructionLines(L["TYPE_SETSWITCH_ROW_DESC"]);
	return { row };
end);

-- These types are nothing but an aim at a unit, so with no unit picked they do nothing: Off is not offered
-- over them. What a type refuses is the core's (`ActionTakesUnit`); nothing there asks this, since a stored
-- action with no unit raises no problem.
local AIMING_TYPES = { [Constants.TARGET] = true, [Constants.FOCUS] = true, [Constants.TOGGLEMENU] = true };

-- The sentence of Target and of each of its units, with the names of the other things that move a unit.
local function TargetSentence(key)
	return format(L[key], AUTO_SELF_CAST_KEY_TEXT, FOCUS_CAST_KEY_TEXT, L["POINTED_UNIT_CAST"], ENABLE_MOUSEOVER_CAST,
		DebindUI.ActionText.CastAutomaticLabel("autoSelfCast"), L["UNIT_DISABLE"]);
end

-- A unit is a row only where every action can be sent to it: what the core refuses would be a setting the
-- binding drops. Over a selection where only some actions take a unit the row is locked and says so, rather
-- than absent, so the reader is not left to wonder where Target went.
Groups.Target = ForRows(function(actions)
	local label = L["TARGET_UNIT"];
	local taking = HowManyPass(actions, function(copy)
		return Core.ActionTakesUnit(copy);
	end);
	if (taking == "none") then
		return nil;
	elseif (taking == "some") then
		return { BlockedButton(label, L["MENU_BLOCKED_SOME_CANNOT"]) };
	end

	local function UnitRadio(name, unit)
		return {
			kind = "radio",
			label = name,
			holds = function(copy)
				return copy.unit == unit;
			end,
			apply = function(copy)
				copy.unit = unit;
			end,
		};
	end

	local children = {};
	local aims = false;
	for _, copy in ipairs(actions) do
		aims = aims or AIMING_TYPES[copy.type] == true;
	end
	if (not aims) then
		children[1] = UnitRadio(L["UNIT_DISABLE"], nil);
	end
	local fixed = TargetSentence("TARGET_UNIT_FIXED");
	for _, unit in ipairs(Core.SORTED_UNIT_LIST) do
		local offered = true;
		for _, copy in ipairs(actions) do
			offered = offered and Core.ActionTakesUnit(copy, unit);
		end
		if (offered) then
			local labels = DebindUI.ActionText.UNIT_LABELS[unit];
			local row = UnitRadio(labels.name, unit);
			row.tooltip = InstructionLines(labels.tooltipTitle and (labels.tooltipTitle .. "|n|n" .. fixed) or fixed);
			children[#children + 1] = row;
		end
	end
	AddHelpRows(children, "targeting", "custom-target");

	local row = NamedGroupRow(label, {}, children, function(copy)
		return copy.unit ~= nil;
	end);
	row.tooltip = InstructionLines(TargetSentence("TARGET_UNIT_DESC"));
	return { row };
end);

-- A unit picked on the action is moved by none of the presses below, so "the unit this key sends it to" and
-- "the usual target" come to the same cast there and both labels stop being literal. Neither row is locked
-- for it: locking one leaves the other reading as the value that still does what its label says. The note is
-- on every tooltip and not added once a unit is picked, since a tooltip read before the unit was picked would
-- never have it.
local function WithPickedNote(text)
	return text .. "|n|n" .. L["CAST_KEY_TARGET_PICKED"];
end

-- Some actions never use the unit they are sent to (Set Custom Target takes its from under the cursor), and
-- the three rows that move a unit say so and stay open: Skip and Normal Cast do what they say on them, and a
-- lock would take those too.
local function WithUnitUnusedNote(text)
	return text .. " " .. format(L["CAST_KEY_UNIT_UNUSED"], L["TYPE_SETCUSTOM"]);
end

-- A radio on a value in the copy's `casting`: `read` is the core's answer for a copy, `choice` the answer the
-- radio stands for and `stored` what it writes, nil where that answer is the default.
local function CastingRadio(label, read, field, choice, stored)
	return {
		kind = "radio",
		label = label,
		holds = function(copy)
			return read(copy) == choice;
		end,
		apply = function(copy)
			WriteIn(copy, "casting", field, stored);
		end,
	};
end

-- With the key turned off in the settings the press is not built at all, so none of the three answers means
-- anything: the row is locked and what is stored waits. **Decided once, as the menu is built**: nothing in
-- the menu changes an account setting, and the menu closes when the reader clicks anywhere else, so the
-- setting cannot move under an open menu. So it is `blocked`, which says why, and not `enabled`, which says nothing.
local function CastKeyRow(key)
	local label = key.label;
	if (not key.enabled()) then
		return BlockedButton(label, L["CAST_KEY_OFF_ACCOUNT_WIDE"]);
	end
	local function Choice(text, choice, tooltip)
		local radio = CastingRadio(text, function(copy)
			return Core.CastKeyChoiceOf(copy, key.field);
		end, key.field, choice, choice ~= "cast" and choice or nil);
		radio.tooltip = InstructionLines(tooltip);
		return radio;
	end
	-- Skip first on all three rows: which of them is the default differs, and the same value is in the same
	-- place on the next row down.
	local row = NamedGroupRow(label, {}, {
		Choice(L["CASTING_SKIP"], "skip", L["CASTING_SKIP_DESC"]),
		Choice(L[key.cast], "cast", WithPickedNote(format(L[key.castDesc], label))),
		Choice(L["CASTING_AS_USUAL"], "usual", WithPickedNote(format(L[key.usual], label))),
	}, function(copy)
		return Core.CastKeyChoiceOf(copy, key.field) ~= "cast";
	end);
	row.tooltip = InstructionLines(WithUnitUnusedNote(format(L[key.desc], label)));
	return row;
end

local function HoverCastRow(actions)
	local label = L["POINTED_UNIT_CAST"];
	local allBare = true;
	for _, copy in ipairs(actions) do
		allBare = allBare and Core.IsBareWorldClick(copy.key);
	end
	if (allBare) then
		return BlockedButton(label, L["CASTING_HOVER_BARE_CLICK"]);
	end

	-- The same sentences on every type: a tooltip that changes with the type is one the reader cannot learn.
	local function Choice(text, choice, tooltip)
		local radio = CastingRadio(text, Core.HoverCastChoiceOf, "hoverCast", choice, choice ~= "usual" and choice or nil);
		radio.tooltip = InstructionLines(tooltip);
		return radio;
	end
	local children = {
		Choice(L["CASTING_SKIP"], "skip", L["CASTING_SKIP_DESC"]),
		Choice(L["CASTING_POINTED_CAST"], "cast", WithPickedNote(L["CASTING_POINTED_CAST_DESC"])),
		Choice(L["CASTING_AS_USUAL"], "usual", WithPickedNote(L["CASTING_HOVER_USUAL_DESC"])),
		{ kind = "divider" },
	};

	-- Which units count as pointed at, kept whatever the answer above is, so going back to the pointed unit
	-- finds the mode that was picked.
	local function Mode(text, mode, tooltip)
		local radio = CastingRadio(text, function(copy)
			return copy.casting and copy.casting.hoverCastMode;
		end, "hoverCastMode", mode, mode);
		radio.tooltip = InstructionLines(tooltip);
		return radio;
	end
	-- The account row names the mode that is set now: a reader who had to open the settings to find out would
	-- have been sent away to read one word.
	local setNow = Core.AccountHoverCastMode() == "mouseover" and "POINTED_UNIT_CAST_MOUSEOVER" or "POINTED_UNIT_CAST_FRAMES";
	children[#children + 1] = Mode(L["CASTING_HOVER_ACCOUNT"], nil, format(L["CASTING_HOVER_ACCOUNT_DESC"], L[setNow]));
	children[#children + 1] = Mode(L["POINTED_UNIT_CAST_FRAMES"], "unitframe", L["POINTED_UNIT_CAST_FRAMES_DESC"]);
	children[#children + 1] = Mode(L["POINTED_UNIT_CAST_MOUSEOVER"], "mouseover", L["POINTED_UNIT_CAST_MOUSEOVER_DESC"]);

	AddHelpRows(children, "hover-cast");

	-- Read off what is stored and not off `HoverCastChoiceOf`, which answers the pointed unit for the bare
	-- click whatever is stored and would paint that row as set.
	local row = NamedGroupRow(label, {}, children, function(copy)
		local casting = copy.casting;
		return casting ~= nil and (casting.hoverCast == "cast" or casting.hoverCast == "skip"
			or casting.hoverCastMode ~= nil);
	end);
	row.tooltip = InstructionLines(WithUnitUnusedNote(L["CASTING_HOVER_CAST_DESC"]));
	return row;
end

-- The four things the game does around a cast on its own, each set for this action alone and put back the
-- moment the press is over. Not set is the game's own setting. The rows are open on every action, with
-- nothing said about the ones they do not reach: a value there is kept and does nothing, so the press comes
-- out the same whatever is picked and knowing would change nothing.
local function CastAutomaticRow(cvar)
	-- Read as the menu is built: the value is not followed while the menu stays open.
	local now = L[GetCVarBool(cvar) and "AUTOMATIC_ON" or "AUTOMATIC_OFF"];
	local function Choice(text, choice)
		return CastingRadio(text, function(copy)
			return Core.CastAutomaticOf(copy, cvar);
		end, cvar, choice, choice);
	end
	local game = Choice(L["AUTOMATIC_GAME_SETTING"], nil);
	game.tooltip = InstructionLines(format(L["AUTOMATIC_GAME_SETTING_DESC"], now));
	local row = NamedGroupRow(DebindUI.ActionText.CastAutomaticLabel(cvar), {},
		{ game, Choice(L["AUTOMATIC_ON"], true), Choice(L["AUTOMATIC_OFF"], false) }, function(copy)
			return Core.CastAutomaticOf(copy, cvar) ~= nil;
		end);
	row.tooltip = {
		{ kind = "instruction", text = format(L["AUTOMATIC_ROW_DESC"], L["AUTOMATIC_ON"], L["AUTOMATIC_OFF"]) },
		{ kind = "blank" },
		{ kind = "normal", text = format(L["AUTOMATIC_GAME_VALUE"], now) },
	};
	return row;
end

-- Whether a copy has a Cast Options value of its own: Resolved Unit's box is stored in `casting` too, and is
-- drawn and counted under Units.
local function HasCastOptions(copy)
	for name in pairs(copy.casting or {}) do
		if (name ~= "fallbackToSelf") then
			return true;
		end
	end
	return false;
end

-- The four presses an action can stand on, and where it goes on each. Over every action, not only one that
-- takes a unit: every action has all the presses, so a held key reaches a macro or a mount as well, and
-- taking one out of that press is the same choice there.
Groups.CastOptions = ForRows(function(actions)
	local children = {
		CastKeyRow({ field = "selfCastKey", label = AUTO_SELF_CAST_KEY_TEXT, desc = "CASTING_SELF_CAST_KEY_DESC",
			cast = "CASTING_SELF_CAST", castDesc = "CASTING_SELF_CAST_DESC", usual = "CASTING_SELF_USUAL_DESC",
			enabled = Core.AccountSelfCastEnabled }),
		CastKeyRow({ field = "focusCastKey", label = FOCUS_CAST_KEY_TEXT, desc = "CASTING_FOCUS_CAST_KEY_DESC",
			cast = "CASTING_FOCUS_CAST", castDesc = "CASTING_FOCUS_CAST_DESC", usual = "CASTING_FOCUS_USUAL_DESC",
			enabled = Core.AccountFocusCastEnabled }),
		HoverCastRow(actions),
		{
			kind = "checkbox",
			label = L["CASTING_NORMAL"],
			tooltip = InstructionLines(L["CASTING_NORMAL_DESC"]),
			holds = Core.NormalCastEnabled,
			-- On is the absence of a value, so ticked is nothing stored and unticked is `false`. Blue when
			-- unticked: the box is the one row here whose set value is an empty box.
			apply = function(copy, on)
				if (on) then
					WriteIn(copy, "casting", "normalCast", nil);
				else
					WriteIn(copy, "casting", "normalCast", false);
				end
			end,
			active = function(copy)
				return not Core.NormalCastEnabled(copy);
			end,
		},
		{ kind = "divider" },
	};
	for _, cvar in ipairs(Core.CAST_AUTOMATIC_ROWS) do
		children[#children + 1] = CastAutomaticRow(cvar);
	end
	AddHelpRows(children, "cast-options", "targeting");
	return { GroupRow("CASTING", { CASTING = true }, children, HasCastOptions) };
end);

local function IsResurrection(copy)
	return copy.type == Constants.RESURRECT;
end

-- A resurrection's two switches, each by the field it stores, what that field reads as while nothing is
-- stored, and the data kind that has its spell.
local RESURRECT_SWITCHES = {
	{ label = "REZ_NO_TARGET_MASS", desc = "REZ_NO_TARGET_MASS_DESC", field = "noTargetMassRez", default = true, spells = "rezMass" },
	{ label = "REZ_BATTLE_OUT_OF_COMBAT", desc = "REZ_BATTLE_OUT_OF_COMBAT_DESC", field = "battleRezOutOfCombat", default = false,
		spells = "rezBattle" },
};

-- A switch stands on every character, whatever that one can cast: an action in the account layer is set from
-- whichever character is logged in, and on a class a switch does nothing for, it does nothing. But not where
-- no specialization has the spell at all: a switch that does nothing for every character can only be misread.
-- Written to the resurrections alone, and a copy that is none holds both boxes, so a mixed selection reads as
-- the resurrections in it do.
Groups.ResurrectOptions = ForRows(function(actions)
	local any = false;
	for _, copy in ipairs(actions) do
		any = any or IsResurrection(copy);
	end
	if (not any) then
		return nil;
	end

	local children, fields = {}, {};
	for _, switch in ipairs(RESURRECT_SWITCHES) do
		if (Core.SpecSpells.AnySpecHas(switch.spells)) then
			fields[#fields + 1] = switch.field;
			children[#children + 1] = {
				kind = "checkbox",
				label = L[switch.label],
				tooltip = InstructionLines(L[switch.desc]),
				holds = function(copy)
					if (not IsResurrection(copy)) then
						return true;
					end
					local value = copy[switch.field];
					if (value == nil) then
						return switch.default;
					end
					return value;
				end,
				apply = function(copy, on)
					if (not IsResurrection(copy)) then
						return;
					end
					if (on == switch.default) then
						copy[switch.field] = nil;
					else
						copy[switch.field] = on;
					end
				end,
			};
		end
	end
	if (#children == 0) then
		return nil;
	end
	return { GroupRow("RESURRECT_OPTIONS", {}, children, function(copy)
		if (not IsResurrection(copy)) then
			return false;
		end
		for _, field in ipairs(fields) do
			if (copy[field] ~= nil) then
				return true;
			end
		end
		return false;
	end) };
end);

-- The group that answers for each condition label of GROUP_ORDER; a label with no entry draws nothing in
-- the Conditions section.
local GROUP_OF_LABEL = {
	CONDITION_SPEC = "Specs",
	CONDITION_TALENT = "Talents",
	CONDITION_KNOWN = "Known",
	CONDITION_SPELL_TO_CAST = "SpellToCast",
	CONDITION_UNITS = "Units",
	CONDITION_GROUP = "Group",
	CONDITION_LIFE = "Life",
	CONDITION_COMBAT = "Combat",
	CONDITION_SHAPESHIFT = "Shapeshift",
	CONDITION_STEALTH = "Stealth",
	CONDITION_BONUSBAR = "ActionBars",
	CONDITION_BARTAKEOVER = "ActionBars",
	CONDITION_SKYRIDING = "Miscellaneous",
	CONDITION_SWITCHES = "Switches",
};

local function ConditionGroupNames()
	local names, seen = {}, {};
	for _, label in ipairs(ActionMenuTree.GROUP_ORDER) do
		local name = GROUP_OF_LABEL[label];
		if (name and not seen[name]) then
			seen[name] = true;
			names[#names + 1] = name;
		end
	end
	return names;
end

-- The sections in the order they are drawn, each with the groups it holds; a section with a title is
-- drawn after a divider, and only when a group in it stands.
local SECTIONS = {
	{ groups = { "Accept", "Reject", "FindSwitch", "SwitchEntry", "EditMacro", "SetKey", "Unbind", "Order", "Target", "CastOptions", "ResurrectOptions", "SpellRank" } },
	{ title = "CONDITIONS", groups = ConditionGroupNames() },
	{ title = "OTHER_OPTIONS", groups = { "Importance", "MoveTo", "CopyTo", "TurnOff", "Convert", "Replace", "Delete" } },
};

-- A key heading is named by its first action, the one the key casts, so the reader can tell which of
-- several bars a click landed on; the keyless heap is named by its state, not by an action.
local function Heading(actions, context)
	local badgedColor = DebindUI.ActionText.IMPORTED_FONT_COLOR;
	if (context.kind == "header") then
		if (context.key == nil) then
			return { { kind = "title", label = L["OVERVIEW_NO_KEY"] } };
		end
		local name = (Core.NameAndIconForAction(actions[1]));
		if (#actions > 1) then
			name = format("%s %s", name, format(L["OVERVIEW_KEY_HEADER_MORE"], #actions - 1));
		end
		return { { kind = "title", label = name, color = context.arrivalID ~= nil and badgedColor or nil } };
	end

	local nodes = {};
	if (#actions == 1) then
		nodes[1] = { kind = "title", label = (Core.NameAndIconForAction(actions[1])) };
	else
		nodes[1] = { kind = "title", label = format(L["BULK_MENU_TITLE"], #actions) };
	end
	if (context.layerLabel) then
		nodes[2] = { kind = "title", label = context.layerLabel, color = AnyBadged(actions) and badgedColor or nil };
	end
	return nodes;
end

-- Walks the groups in order and hands each one that made nodes to `visit(section, nodes)`; a visit that
-- answers true ends the walk.
local function WalkGroups(actions, context, visit)
	for _, section in ipairs(SECTIONS) do
		for _, name in ipairs(section.groups) do
			local made = Groups[name](actions, context);
			if (made and #made > 0 and visit(section, made)) then
				return;
			end
		end
	end
end

-- The sections that have something to offer over `actions`, in order, each { title, nodes }.
local function OfferedSections(actions, context)
	local offered, current, currentSection = {}, nil, nil;
	WalkGroups(actions, context, function(section, made)
		if (section ~= currentSection) then
			currentSection = section;
			current = { title = section.title, nodes = {} };
			offered[#offered + 1] = current;
		end
		for i = 1, #made do
			current.nodes[#current.nodes + 1] = made[i];
		end
	end);
	return offered;
end

-- Whether a heading's menu has anything in it: the rule Build answers a heading with no menu by, asked
-- of the group's actions and the heading's context (ActionMenuTree.HeaderContext). It stops at the first
-- group that offers something, since the answer is asked again at every commit while the cursor is on the
-- heading, and the groups that stand over a heading loop over all of its actions.
function ActionMenuTree.HeaderHasMenu(actions, context)
	local has = false;
	WalkGroups(actions, context, function()
		has = true;
		return true;
	end);
	return has;
end

-- The context a heading's menu is built with, from its group's info ({ key, arrivalID }, the build's
-- groupInfo). The menu opened by a press adds what the press brings (list, destinations and the answers),
-- and the tooltip that says whether there is a menu asks with this alone.
function ActionMenuTree.HeaderContext(info)
	return { kind = "header", key = info.key, arrivalID = info.arrivalID };
end

-- The nodes of the menu over `actions`, the copies the core handed out. A heading with nothing to offer
-- builds none: the heap of keyless actions has no menu unless something in it is waiting to be accepted.
function ActionMenuTree.Build(actions, context)
	if (#actions == 0) then
		error("ActionMenuTree.Build: no actions", 2);
	end

	local nodes = Heading(actions, context);
	local offered = OfferedSections(actions, context);
	if (context.kind == "header" and #offered == 0) then
		return nil;
	end
	for _, section in ipairs(offered) do
		if (section.title) then
			nodes[#nodes + 1] = { kind = "divider" };
			nodes[#nodes + 1] = { kind = "title", label = L[section.title] };
		end
		for i = 1, #section.nodes do
			nodes[#nodes + 1] = section.nodes[i];
		end
	end
	-- Whatever a heading's menu offers, its last row is the same: the heading is a reading of the key's
	-- order, and the order is what that page says. Written once here and not in each group that stands
	-- over a heading, so that a group added later does not leave a branch without it.
	if (context.kind == "header") then
		AddHelpRows(nodes, "ordering");
	end
	return nodes;
end
