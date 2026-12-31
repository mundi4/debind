local _, DebindUI = ...;

-- The question of the model's `staticPopup` node drawn as a Blizzard static popup. The popup owns no
-- frame, so Bind subscribes the module itself. An answer reaches the store as AnswerPopup and a popup that
-- came down any other way as ClosePopup, each naming the question it belongs to (Model/StaticPopup.lua);
-- what the model drops is taken down here, and taking it down writes nothing.
local StaticPopups = {};
DebindUI.StaticPopups = StaticPopups;

local Core = DebindUI.Core;
local L = Core.L;
local ActionText = DebindUI.ActionText;

local function CountOf(targets)
	return ActionText.CountText("actions", #targets);
end

-- What each setting ReplaceLosses names is called where the reader meets it: the words of the menu rows,
-- and the client's for the one it has.
local REPLACE_LOST_LABELS = {
	known = "CONDITION_KNOWN",
	unit = "TARGET_UNIT",
	pinnedSpell = "SPELL_RANK",
	noTargetMassRez = "REZ_NO_TARGET_MASS",
	battleRezOutOfCombat = "REZ_BATTLE_OUT_OF_COMBAT",
	skipWhenUnusable = "CONDITION_SPELL_TO_CAST",
};

-- A yes or no over a finished sentence: it goes as a value for the reason `replace` below gives.
local function YesNo(text)
	return { text = "%s", text_arg1 = text, acceptText = YES, cancelText = NO, showAlert = true };
end

-- A Switch about to be made under a name actions already use: with the answer it would start with where a snapshot
-- holds the sender's settings of it, which is what the reader could take in its place.
local function NewSwitchUsed(_, view)
	local count = ActionText.CountText("actions", view.switch.count);
	if (not view.switch.inSnapshot) then
		return YesNo(format(L["SWITCH_CREATE_USED_CONFIRM_NO_SNAPSHOT"], count, view.switch.name));
	end
	return YesNo(format(L["SWITCH_CREATE_USED_CONFIRM"], count, view.switch.name,
		ActionText.DescribeSwitchRow(Core.SWITCH_DEFAULT_MODE), L["STORAGE_TITLE"]));
end

-- What a rename or a merge would leave marked, or nil for nothing. **A sentence of its own for one Switch and for
-- several**, and not a `|4` in one: `|4` picks by the number before it, and the number before the verb can be a digit
-- of a Switch's name.
local function OppositesText(switch)
	local names = switch.oppositeSwitches;
	local listed = ActionText.NameList(names);
	if (switch.opposites == 0) then
		if (#names == 0) then
			return nil;
		end
		return format(L[#names == 1 and "SWITCH_OPPOSITES_SWITCH" or "SWITCH_OPPOSITES_SWITCHES"], listed);
	end
	local count = ActionText.CountText("actions", switch.opposites);
	if (#names == 0) then
		return format(L["SWITCH_OPPOSITES_ACTIONS"], count);
	end
	return format(L[#names == 1 and "SWITCH_OPPOSITES_ACTIONS_AND_SWITCH" or "SWITCH_OPPOSITES_ACTIONS_AND_SWITCHES"], count, listed);
end

-- What each confirm kind asks: the sentence and the values it takes, over the copies the node names as
-- `targets`. The delete sentence names a single action and counts several, since naming a dozen would cover
-- the screen and naming a few would hide the rest.
local CONFIRMS = {
	-- The sentence names the new thing and counts what it goes over; under it, what the actions would lose.
	-- The core says which settings by code (ReplaceLosses) and the words are ours.
	replace = function(targets, view)
		-- The name goes as a value: the client formats `text` once more with text_arg1/2, and a name with a % in
		-- it inside the sentence would be read as a directive.
		local text, arg1, arg2;
		if (#targets == 1) then
			text, arg1 = L["REPLACE_CONFIRM_ONE"], view.entry.name;
		else
			text, arg1, arg2 = L["REPLACE_CONFIRM_MANY"], CountOf(targets), view.entry.name;
		end
		local lines = {};
		for _, code in ipairs(view.lost) do
			lines[#lines + 1] = "- " .. L[REPLACE_LOST_LABELS[code]];
		end
		if (#lines > 0) then
			text = text .. "|n|n" .. L["REPLACE_CONFIRM_LOSES"] .. "|n" .. table.concat(lines, "|n");
		end
		return { text = text, text_arg1 = arg1, text_arg2 = arg2, showAlert = true };
	end,
	delete = function(targets)
		if (#targets == 1) then
			return { text = L["DELETE_CONFIRM_MESSAGE"], text_arg1 = (Core.NameAndIconForAction(targets[1])), showAlert = true };
		end
		return { text = L["DELETE_CONFIRM_MESSAGE_MULTIPLE"], text_arg1 = CountOf(targets), showAlert = true };
	end,
	reject = function(targets)
		return { text = L["REJECT_IMPORT_CONFIRM"], text_arg1 = CountOf(targets), text_arg2 = L["STORAGE_TITLE"], showAlert = true };
	end,
	duplicates = function(targets)
		return { text = L["REMOVE_DUPLICATES_CONFIRM"], text_arg1 = CountOf(targets), showAlert = true };
	end,
	-- The layer is named the way the tabs name it, and both names go as values for the reason `replace` gives.
	removeSwitchOverride = function(_, view)
		local layerLabel = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(view.switch.layer));
		return { text = L["SWITCH_OVERRIDE_REMOVE_CONFIRM"], text_arg1 = layerLabel, text_arg2 = view.switch.name,
			acceptText = YES, cancelText = NO, showAlert = true };
	end,
	-- The entry goes as a value for the reason `replace` gives. The label is finished by the Storage panel's
	-- own function, so that the sentence names it as its row does.
	deleteEntry = function(_, view)
		local text, names = L["IMPORT_DELETE_CONFIRM"], nil;
		if (view.storeEntry.switches) then
			text = text .. "|n|n" .. L["IMPORT_DELETE_CONFIRM_SWITCHES"];
			names = ActionText.NameList(view.storeEntry.switches);
		end
		return { text = text, text_arg1 = DebindUI.StorageEntryLabel(view.storeEntry), text_arg2 = names,
			acceptText = YES, cancelText = NO, showAlert = true };
	end,
	-- The count the question was asked with, which is what its yes deletes.
	deleteEntryActions = function(_, view)
		return { text = L["STORAGE_DELETE_SELECTED_CONFIRM"], text_arg1 = ActionText.CountText("actions", view.storeRows.count),
			acceptText = YES, cancelText = NO, showAlert = true };
	end,
	newSwitchUsed = NewSwitchUsed,
	newSwitchConditionUsed = NewSwitchUsed,
	newSwitchEntryUsed = NewSwitchUsed,
	renameSwitchUsed = function(_, view)
		local switch, opposites = view.switch, OppositesText(view.switch);
		if (switch.count == 0) then
			return YesNo(format(L["SWITCH_RENAME_CONFIRM"], switch.name, switch.to) .. "|n|n" .. opposites);
		end
		local text = format(L["SWITCH_RENAME_USED"], ActionText.CountText("actions", switch.count), switch.to);
		if (opposites ~= nil) then
			text = text .. "|n|n" .. opposites;
		end
		return YesNo(text .. "|n|n" .. L["SWITCH_RENAME_USED_ASK"]);
	end,
	mergeSwitch = function(_, view)
		local text = format(L["SWITCH_MERGE_CONFIRM"], view.switch.name, view.switch.into);
		local opposites = OppositesText(view.switch);
		if (opposites ~= nil) then
			text = text .. "|n|n" .. opposites;
		end
		return { text = "%s", text_arg1 = text,
			acceptText = L["SWITCH_MERGE_ACCEPT"], cancelText = CANCEL, showAlert = true };
	end,
	-- The plan the core gave, a line under the question for each part of it that has something in it. Finished here and
	-- passed through "%s", since it is more than the two values the client formats.
	addStoreSwitch = function(_, view)
		local name, plan = view.switchPlan.name, view.switchPlan.plan;
		local function Count(n)
			return ActionText.CountText("switchSettings", n);
		end
		local lines = {};
		local function Line(key, ...)
			lines[#lines + 1] = format(L[key], ...);
		end
		if (#plan.names > 1) then
			Line("STORAGE_SWITCH_WHOLE_WITH", ActionText.NameList({ unpack(plan.names, 2) }));
		end
		if (#plan.mine > 0) then
			Line("STORAGE_SWITCH_WHOLE_MINE", ActionText.NameList(plan.mine));
		end
		if (#plan.absent > 0) then
			Line("STORAGE_SWITCH_WHOLE_ABSENT", ActionText.NameList(plan.absent));
		end
		if (plan.skipped > 0) then
			Line("STORAGE_SWITCH_WHOLE_SKIPPED", Count(plan.skipped));
		end
		for _, coming in ipairs(plan.defaults) do
			Line("STORAGE_SWITCH_WHOLE_NO_ROOT", DebindUI.LayerNames.SideLabel(1), coming, ActionText.DescribeSwitchRow());
		end
		local text = format(L["STORAGE_SWITCH_WHOLE_CONFIRM"], name, Count(plan.rows));
		if (#lines > 0) then
			text = text .. "|n|n" .. table.concat(lines, "|n");
		end
		return { text = "%s", text_arg1 = text, acceptText = ADD, cancelText = CANCEL };
	end,
	-- The client's own question, the one its options window asks.
	resetSettings = function()
		return YesNo(CONFIRM_RESET_SETTINGS);
	end,
	unbind = function(targets)
		return { text = L["UNBIND_SCATTERS_CONFIRM"], text_arg1 = CountOf(targets),
			acceptText = L["UNBIND_SCATTERS_CONFIRM_YES"], cancelText = CANCEL };
	end,
};
-- The key window's [Unbind key] asks the same thing; what its yes writes beyond the key is the model's.
CONFIRMS.unbindAccept = CONFIRMS.unbind;

-- What a prompt kind asks for. `prefix` is drawn beside the box and is not part of what is typed: the
-- write adds it, and a sign that is furniture cannot be deleted, doubled or left off.
local NEW_SWITCH = {
	text = L["SWITCH_CREATE_PROMPT"],
	prefix = "$",
	maxLetters = Core.Constants.MAX_SWITCH_NAME_LETTERS,
};

-- The box opens on the name the switch has, to be read or typed over, so the reader who renames by editing
-- keeps the part of it they wanted; the sign is the box's and is not part of the name it holds. A name longer
-- than new ones may be widens the box (`ShowPrompt`), and one still too long at the OK is told so by the core.
local RENAME_SWITCH = {
	text = L["SWITCH_RENAME_PROMPT"],
	prefix = "$",
	maxLetters = Core.Constants.MAX_SWITCH_NAME_LETTERS,
	initialText = function(view)
		return strsub(view.switch.name, 2);
	end,
};

local PROMPTS = {
	newSwitchCondition = NEW_SWITCH,
	newSwitchEntry = NEW_SWITCH,
	newSwitch = NEW_SWITCH,
	renameSwitch = RENAME_SWITCH,
	-- A dialog of its own (below): the line under the box answers what was typed.
	addUserSpell = { dialog = "DEBIND_ADD_USER_SPELL" },
};

-- Whether any of the occupants is in a layer shared with the account's other characters: taking the key
-- from them takes it everywhere, which the count alone does not show.
local function AnySharedOccupant(occupants)
	for _, occupant in ipairs(occupants) do
		local isCharacterSpecific = Core.GetLayerScope(occupant.layerID);
		if (not isCharacterSpecific) then
			return true;
		end
	end
	return false;
end

-- The sentence of the delete question: the name, then a line for each thing that goes with it or stops
-- working, from the counts the question was asked with. The dialog formats with the arguments it is given
-- and not with ours, so the whole text is finished here.
local function DeleteSwitchText(switch)
	local text = format(L["SWITCH_DELETE_CONFIRM"], switch.name);
	if (switch.references > 0) then
		text = text .. "\n" .. format(L["SWITCH_DELETE_CONFIRM_ACTIONS"], ActionText.CountText("actions", switch.references));
	end
	if (switch.pendingHere > 0) then
		text = text .. "\n" .. format(L["SWITCH_DELETE_CONFIRM_PENDING"], ActionText.CountText("actions", switch.pendingHere));
	end
	if (switch.pendingElsewhere > 0) then
		text = text .. "\n" .. format(L["SWITCH_DELETE_CONFIRM_PENDING_ELSEWHERE"], ActionText.CountText("actions", switch.pendingElsewhere));
	end
	if (switch.overrides > 0) then
		text = text .. "\n" .. L["SWITCH_DELETE_CONFIRM_OVERRIDES"];
	end
	if (#switch.others > 0) then
		text = text .. "\n\n" .. L["SWITCH_DELETE_CHOICES"];
	end
	return text;
end

-- "Don't show this again" as the client's BankCleanUpConfirmationPopup has it (BankFrame.xml), its box the
-- client's art template: a static popup has no checkbox of its own, and takes a frame to put under its text.
local dontShowAgain;

local function DontShowAgain()
	if (dontShowAgain == nil) then
		local row = CreateFrame("Frame");
		row:SetSize(300, 23);
		local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall");
		label:SetPoint("CENTER");
		label:SetText(CONFIRM_POPUP_DONT_SHOW_AGAIN);
		row.box = CreateFrame("CheckButton", nil, row, "MinimalCheckboxArtTemplate");
		row.box:SetSize(24, 23);
		row.box:SetPoint("RIGHT", label, "LEFT", -3, 0);
		row.box:SetScript("OnClick", function(box)
			PlaySound(box:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON
				or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF);
		end);
		dontShowAgain = row;
	end
	dontShowAgain.box:SetChecked(false);
	return dontShowAgain;
end

-- The kinds drawn by a dialog of this file: the dialog each is drawn by, and what the dialog is shown with
-- (the buttons' answers are added by ShowChoice). `insertedFrame` is handed to the client with it.
local CHOICES = {
	keyConflict = {
		dialog = "DEBIND_KEY_CONFLICT",
		data = function(view)
			return {
				label = DebindUI.KeyAssign.LabelOf(view.copies),
				keyText = Core.GetKeyDisplayText(view.key),
				count = CountOf(view.targets),
				shared = AnySharedOccupant(view.targets),
			};
		end,
	},
	deleteSwitch = {
		dialog = "DEBIND_SWITCH_DELETE",
		data = function(view)
			return { text = DeleteSwitchText(view.switch), canMerge = #view.switch.others > 0 };
		end,
	},
	tailNotice = {
		dialog = "DEBIND_TAIL_NOTICE",
		data = function()
			local row = DontShowAgain();
			return {
				text = format(L["TAIL_NOTICE"], AUTO_SELF_CAST_KEY_TEXT, FOCUS_CAST_KEY_TEXT),
				insertedFrame = row,
				checkbox = row.box,
			};
		end,
	},
};

-- A tooltip on a button of a window the client hands to the next one that wants a frame: set when the
-- question is shown and taken off when it is hidden, with `title` nil. Set and not hooked: hooks stack, and
-- this runs for every showing.
local function SetButtonTooltip(button, title, text)
	if (title == nil) then
		button:SetScript("OnEnter", nil);
		button:SetScript("OnLeave", nil);
		return;
	end
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, title);
		GameTooltip_AddNormalLine(GameTooltip, text);
		GameTooltip:Show();
	end);
	button:SetScript("OnLeave", GameTooltip_Hide);
end

-- Three buttons: the two answers and Cancel.
--
-- selectCallbackByIndex makes StaticPopup_OnClick dispatch by button number. Without it the call falls to
-- the older branch, where button 1 is OnAccept, button 3 is OnAlt and every other is OnCancel, which this
-- dialog has none of, so the second answer would close the window and write nothing. Under it a button with
-- no function neither answers nor closes (the hide is inside `if func`), so Cancel has an empty one. An
-- OnCancel in slot 2 would also be Escape's (StaticPopup_EscapePressed), and slot 2 here is an answer: with
-- every button set by number, Escape reaches hideOnEscape and closes the window without choosing.
StaticPopupDialogs["DEBIND_KEY_CONFLICT"] = {
	text = "",
	button1 = L["KEY_GROUP_CONFLICT_KEEP"],
	button2 = L["KEY_GROUP_CONFLICT_UNBIND"],
	button3 = CANCEL,
	selectCallbackByIndex = true,
	-- Three arguments, so not the text_arg1/2 the client formats for us.
	OnShow = function(dialog, data)
		local text = L["KEY_GROUP_CONFLICT"];
		if (data.shared) then
			text = text .. "|n|n" .. L["KEY_GROUP_CONFLICT_SHARED"];
		end
		dialog:SetFormattedText(text, data.label, data.keyText, data.count);
		SetButtonTooltip(dialog:GetButton(1), L["KEY_GROUP_CONFLICT_KEEP"], L["KEY_GROUP_CONFLICT_KEEP_DESC"]);
		SetButtonTooltip(dialog:GetButton(2), L["KEY_GROUP_CONFLICT_UNBIND"], L["KEY_GROUP_CONFLICT_UNBIND_DESC"]);
	end,
	OnHide = function(dialog)
		SetButtonTooltip(dialog:GetButton(1), nil);
		SetButtonTooltip(dialog:GetButton(2), nil);
	end,
	OnButton1 = function(_, data)
		data.answer("merge");
	end,
	OnButton2 = function(_, data)
		data.answer("unbind");
	end,
	OnButton3 = function() end,
	hideOnEscape = 1,
	timeout = 0,
	whileDead = 1,
	multiple = 1,
	wide = 1,
};

-- Delete, Merge into..., Cancel: set by number for the reason DEBIND_KEY_CONFLICT gives. The sentence is
-- finished text (DeleteSwitchText), put through "%s" so that nothing in it is read as a directive. Merge is
-- dark when no other switch exists, and the frame is handed on to the next window with the button lit.
StaticPopupDialogs["DEBIND_SWITCH_DELETE"] = {
	text = "",
	button1 = DELETE,
	button2 = L["SWITCH_DELETE_MERGE"],
	button3 = CANCEL,
	selectCallbackByIndex = true,
	showAlert = 1,
	OnShow = function(dialog, data)
		dialog:SetFormattedText("%s", data.text);
		dialog:GetButton(2):SetEnabled(data.canMerge);
	end,
	OnHide = function(dialog)
		dialog:GetButton(2):SetEnabled(true);
	end,
	OnButton1 = function(_, data)
		data.answer("delete");
	end,
	OnButton2 = function(_, data)
		data.answer("merge");
	end,
	OnButton3 = function() end,
	hideOnEscape = 1,
	timeout = 0,
	whileDead = 1,
	multiple = 1,
	wide = 1,
};

-- [Okay] alone, over the box of DontShowAgain. Escape is the hide, which answers nothing.
StaticPopupDialogs["DEBIND_TAIL_NOTICE"] = {
	text = "",
	button1 = OKAY,
	OnShow = function(dialog, data)
		dialog:SetFormattedText("%s", data.text);
	end,
	OnAccept = function(_, data)
		data.answer(data.checkbox:GetChecked() and "remember" or "accept");
	end,
	hideOnEscape = 1,
	timeout = 0,
	whileDead = 1,
	wide = 1,
	wideText = 1,
};

-- The spell id the box holds, and the client's info for it when it names one.
local function TypedSpell(editBox)
	local text = strtrim(editBox:GetText());
	local spellID = text:match("^%d+$") and tonumber(text);
	return spellID, spellID and C_Spell.GetSpellInfo(spellID);
end

-- The line under the sentence answers what was typed: a blank line, never an empty one, so that the window
-- keeps its height while the answer comes and goes. A found spell shows its name with no rank, since a row
-- adds the spell by name at the highest rank known. [Add] is on only for a spell.
local function ShowTypedSpell(dialog)
	local spellID, info = TypedSpell(dialog:GetEditBox());
	local line = " ";
	if (info) then
		line = info.name;
	elseif (spellID) then
		line = L["SPELL_PICKER_ADD_SPELL_NOT_FOUND"];
	end
	dialog.SubText:SetText(line);
	dialog:Resize();
	dialog:GetButton1():SetEnabled(info ~= nil);
end

-- The box of Spells You Added. The answer is sent through data.callback like the generic dialogs' (Show), and
-- nothing here writes. Nine digits stay under 2^31, so no number typed here is out of range for the client's
-- spell queries.
StaticPopupDialogs["DEBIND_ADD_USER_SPELL"] = {
	text = L["SPELL_PICKER_ADD_SPELL_PROMPT"],
	subText = " ",
	normalSizedSubText = true,
	button1 = ADD,
	button2 = CANCEL,
	hasEditBox = 1,
	maxLetters = 9,
	OnShow = function(dialog)
		dialog:GetEditBox():SetText("");
		ShowTypedSpell(dialog);
		dialog:GetEditBox():SetFocus();
	end,
	OnAccept = function(dialog, data)
		data.callback(strtrim(dialog:GetEditBox():GetText()));
	end,
	EditBoxOnTextChanged = function(editBox)
		ShowTypedSpell(editBox:GetParent());
	end,
	-- Enter goes past button1, so it has to ask whether that button is on.
	EditBoxOnEnterPressed = function(editBox)
		local dialog = editBox:GetParent();
		if (dialog:GetButton1():IsEnabled()) then
			dialog.data.callback(strtrim(editBox:GetText()));
			dialog:Hide();
		end
	end,
	EditBoxOnEscapePressed = StaticPopup_StandardEditBoxOnEscapePressed,
	hideOnEscape = 1,
	timeout = 0,
	whileDead = 1,
};

-- How this file draws the kind: "confirm", "prompt", or nil for one it cannot, for the check that every
-- kind the model asks is drawn the way it is answered.
function StaticPopups.DrawnAs(kind)
	if (CONFIRMS[kind]) then
		return "confirm";
	elseif (CHOICES[kind]) then
		return "choice";
	end
	return PROMPTS[kind] and "prompt" or nil;
end

-- What the draw last showed, { id, which, data }, nil for none: it takes down exactly that and asks
-- the screen nothing. `send` is set by Bind; nothing is drawn before it. Taking it down writes nothing:
-- StaticPopup_Hide runs the dialog's OnHide and never its OnCancel, and neither generic dialog's OnCancel
-- reaches `callback` (only OnAccept does).
local shown;
local send;

-- The prefix's font string lives on the dialog frame, which the client hands to the next window that
-- wants one. It is cleared by an OnHide hook on the edit box (the box hides with its dialog), so a window
-- of another addon never shows our sign. It is kept beside the edit box and not on it: a field written
-- onto a frame the client recycles is how two addons find out they chose the same name.
local prefixes = {};

local function PrefixOf(editBox)
	local fontString = prefixes[editBox];
	if (fontString == nil) then
		fontString = editBox:GetParent():CreateFontString(nil, "OVERLAY", "GameFontHighlight");
		-- Into the box's own left inset: InputBoxTemplate starts its text some way in, so the frame's edge
		-- leaves a gap the offset cannot see.
		fontString:SetPoint("RIGHT", editBox, "LEFT", 1, 0);
		editBox:HookScript("OnHide", function()
			fontString:SetText("");
		end);
		prefixes[editBox] = fontString;
	end
	return fontString;
end

-- What the dialog is shown with, for the question `id` names. Every way the popup can end is one of
-- these three: the accept button, the cancel button (also the client's own cancel when no dialog frame is
-- free), and any hide at all, which the client runs the dialog's customOnHideScript for (StaticPopup_OnHide:
-- Escape in the edit box, StaticPopup_HideAll and the hide of our own draw included). The ones that are no
-- answer are facts and not intents, since the client can run them inside the draw that shows the question;
-- one meant for a question already replaced is dropped by the model, which is why they carry `id`.
-- StaticPopup_Show takes the script as its sixth parameter in both clients the TOC names (12.1.0 and 1.60.1,
-- read in each Blizzard_StaticPopup/StaticPopup.lua); the Custom wrappers do not pass it on. Answers the
-- dialog, nil when the client has no frame free: it then calls the dialog's OnCancel itself and shows nothing.
-- What the client runs when the window of the question `id` names ends in any way (customOnHideScript):
-- the one place that says which question a close belongs to.
local function ClosedSender(id)
	return function()
		send({ type = "ClosePopup", id = id });
	end;
end

local function Show(which, data, id)
	local Closed = ClosedSender(id);
	data.callback = function(typed)
		send({ type = "AnswerPopup", id = id, answer = DebindUI.StaticPopup.ACCEPT, typed = typed });
	end;
	data.cancelCallback = Closed;
	return StaticPopup_Show(which, nil, nil, data, nil, Closed);
end

-- A question with more than one answer. The dialog is our own (above), whose buttons name the answer they
-- stand for and whose cancel and Escape are the hide alone.
local function ShowChoice(view)
	local id = view.id;
	local choice = CHOICES[view.kind];
	local data = choice.data(view);
	data.answer = function(answer)
		send({ type = "AnswerPopup", id = id, answer = answer });
	end;
	return StaticPopup_Show(choice.dialog, nil, nil, data, data.insertedFrame, ClosedSender(id)), choice.dialog, data;
end

local function ShowConfirm(view)
	local data = CONFIRMS[view.kind](view.targets, view);
	return Show("GENERIC_CONFIRMATION", data, view.id), "GENERIC_CONFIRMATION", data;
end

local function ShowPrompt(view)
	local prompt = PROMPTS[view.kind];
	if (prompt.dialog) then
		local boxData = {};
		return Show(prompt.dialog, boxData, view.id), prompt.dialog, boxData;
	end
	-- A box takes the whole text it opens on, even past its limit, as DebindUIEntryTextMixin.Apply says: SetText
	-- would cut it, and the OK would write the cut name.
	local initialText = prompt.initialText and prompt.initialText(view);
	local data = { text = prompt.text, maxLetters = math.max(prompt.maxLetters, initialText and strlenutf8(initialText) or 0) };
	local dialog = Show("GENERIC_INPUT_BOX", data, view.id);
	if (dialog ~= nil) then
		local editBox = dialog:GetEditBox();
		PrefixOf(editBox):SetText(prompt.prefix);
		if (initialText) then
			editBox:SetText(initialText);
			editBox:HighlightText();
		end
	end
	return dialog, "GENERIC_INPUT_BOX", data;
end

-- Each ask puts a table of its own in the node, so a node that has moved is a question not yet on screen.
function StaticPopups.Apply(view)
	if (shown ~= nil and shown.id == view.id) then
		return;
	end
	local old = shown;
	shown = nil;
	if (old ~= nil) then
		StaticPopup_Hide(old.which, old.data);
	end
	if (view.kind == nil) then
		return;
	end
	local dialog, which, data;
	if (CONFIRMS[view.kind]) then
		dialog, which, data = ShowConfirm(view);
	elseif (PROMPTS[view.kind]) then
		dialog, which, data = ShowPrompt(view);
	elseif (CHOICES[view.kind]) then
		dialog, which, data = ShowChoice(view);
	else
		error("StaticPopups: no question drawn for the kind " .. tostring(view.kind), 0);
	end
	-- Nothing is on screen when the client had no frame free, and its cancel closes the question in the model.
	if (dialog ~= nil) then
		shown = { id = view.id, which = which, data = data };
	end
end

function StaticPopups.Bind(store)
	local Views = DebindUI.Views;
	send = function(command)
		store:Dispatch(command);
	end;
	store:Subscribe(StaticPopups, Views.StaticPopup.nodes, function(model)
		StaticPopups.Apply(Views.StaticPopup.View(model));
	end);
end
