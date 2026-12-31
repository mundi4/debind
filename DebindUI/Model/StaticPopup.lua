local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The one question a Blizzard static popup is asking, or none. `kind` nil is closed. `id` is the question's
-- identity: Ask puts a table of its own there, and an answer or a close names the table of the question it
-- belongs to, so that one meant for a question already replaced finds another standing and is dropped (a hide
-- of the old popup lands in the flush after the new one was asked).
local StaticPopup = {};
DebindUI.StaticPopup = StaticPopup;

StaticPopup.declaration = {
	kind = NONE,
	id = NONE,
	-- What an answer writes: the selection the question was asked over.
	copies = NONE,
	-- What the sentence counts or names, where that is not all of `copies` (the arrivals of a Reject, the
	-- actions an Unbind scatters).
	targets = NONE,
	-- The key a keyConflict question is about: the one the moving set is to be given. It is held here and
	-- not written into `copies` before the answer, since a copy is what the lists draw and a cancel would
	-- leave the key standing on screen. Only the kinds that declare `needsKey` have one.
	key = NONE,
	-- What a replace question puts on the copies: { type, value, props } and the name the sentence calls it by,
	-- and the codes of the settings that would go (Core.ReplaceLosses, joined over the copies). Held here
	-- for the same reason as `key`: the copies are not written before the answer. Only the kinds that
	-- declare `needsEntry` have them.
	entry = NONE,
	lost = NONE,
	-- The switch a rename or delete question is about, and what its sentence says of it, as the core gave it when
	-- the question was asked, so that the sentence does not change under the reader:
	--   * the box of a rename: { name }
	--   * the question before a merge or a rename is written: also the other name (`into`, or `to` with
	--     `count`, the actions that use it), and what would be left marked,
	--     `opposites` actions and the switches named in `oppositeSwitches`
	--   * one about to be made under a name in use: also `count`, and `inSnapshot`, whether a snapshot the reader
	--     can go to holds it
	--   * a delete: also `others` (the names a merge could go into) and the counts
	--   * taking a layer's row away: also the `layer` (a layerID) it is of
	-- The answer acts on this name and layer and not on the pick of the Switches panel, which can have moved. Only
	-- the kinds that declare `needsSwitch` have one.
	switch = NONE,
	-- The entry of the store a deleteEntry question is about, as the row drew it when it was asked: { id, name,
	-- colorKey, received, switches }, `switches` the names of the Switches it holds that actions wait for, nil for
	-- none. The answer deletes that id and not the pick of the Storage panel, which can have moved. Only the kinds
	-- that declare `needsStoreEntry` have one.
	storeEntry = NONE,
	-- The rows of a snapshot a deleteEntryActions question is about: { source, revision, ids, count }, the ticks that
	-- counted when it was asked. The answer deletes those ids at that revision, and not what is ticked by then. Only
	-- the kinds that declare `needsStoreRows` have them.
	storeRows = NONE,
	-- What an addStoreSwitch question shows and its yes writes: { source, name, plan }, the plan as the core gave it
	-- (Core.GetStoreSwitchPlan). Only the kinds that declare `needsSwitchPlan` have it.
	switchPlan = NONE,
};

-- A raise from the core leaves the copies written.
function StaticPopup.Unbind(copies)
	for i = 1, #copies do
		copies[i].key = nil;
	end
	return DebindUI.Core.UpdateActions(copies);
end

-- The key window's [Unbind key]: the reader deciding the key, which is what accepting an arrival is, so
-- the badge comes off with the key. The set is picked again afterwards, its first action shown in the key
-- list (KeyWrites.PickMoved); the menu's Unbind does neither.
function StaticPopup.UnbindAndAccept(copies, _, model)
	for i = 1, #copies do
		copies[i].key = nil;
		copies[i].arrivalID = nil;
	end
	DebindUI.Core.UpdateActions(copies);
	DebindUI.KeyWrites.PickMoved(model, copies, nil);
end

-- Model/ may not read client globals (tools/check-model.js), so the name is trimmed with a pattern and not
-- strtrim. The box sends what was typed, as typed, and the `$` and the trimming are the write's.
function StaticPopup.TypedSwitchName(typed)
	return "$" .. typed:match("^%s*(.-)%s*$");
end

-- The switch is made first so that a name the core refuses writes nothing to any action. The name the core
-- answers is the one put on: it folds what was typed to lower case, and a name in the typed spelling would be
-- one nothing defines. A raise from `put` leaves the switch defined and on no action, which the Switches tab
-- can delete; no write can be made first, since the name it needs is the one the core answers.
--
-- The refusal is told to the reader from here, as a core call like the writes: it is not state, so no field
-- carries it to the frames.
local function NewSwitch(name, put)
	local Core = DebindUI.Core;
	local made, nameOrWhy, limit = Core.CreateSwitch(name);
	if (made) then
		put(nameOrWhy);
	else
		DebindUI.Switches.SayRefusal(nameOrWhy, limit);
	end
	return made, nameOrWhy;
end

-- The answer of a question with one answer to give, the yes of a confirm and the OK of a box.
StaticPopup.ACCEPT = "accept";

-- What the replace question asks: the entry as the core takes it, with the name the sentence uses.
local function EntryOfQuestion(question)
	local entry = question.entry;
	return { type = entry.type, value = entry.value, props = entry.props };
end

-- Every question there is, by kind: `answers` is what each answer does, by the name the popup's button
-- sends, as `write(copies, typed, model, question)`; a cancel is no answer and writes nothing (ClosePopup).
-- `question` is { key, targets, entry, lost, switch, storeEntry, storeRows, switchPlan }, what the node held when the
-- answer came.
-- `takesText` marks the ones that ask for a name in a box, `needsKey` the ones about a key, `needsActions` the ones
-- over the selection's actions (a question without it has no copies), `needsTargets` the ones whose sentence counts
-- `targets`, `needsSwitch` the ones about a switch, `needsSwitchLayer` those that name one of its layers as well,
-- `needsStoreEntry` the ones about an entry of the store, `needsStoreRows` the ones about rows of one,
-- `needsSwitchPlan` the one over a switch brought whole.
-- `panel` names the panel a question belongs to, or "settings": it is withdrawn when the window shows another
-- (Window.Shown). A write that moves the set picks it again through `model`.
StaticPopup.Kinds = {
	delete = {
		needsActions = true,
		needsTargets = true,
		answers = {
			accept = function(copies)
				return DebindUI.Core.DeleteActions(copies);
			end,
		},
	},
	reject = {
		needsActions = true,
		needsTargets = true,
		answers = {
			accept = function(copies)
				return DebindUI.Core.DeleteActions(DebindUI.ArrivalsOf(copies));
			end,
		},
	},
	-- The sentence promises that no key changes what it does, which holds only for copies that are still
	-- repeats: an action written or deleted while the question stood can turn a listed one into the only
	-- one left. So the yes deletes the listed copies the core still finds repeated, and nothing else.
	duplicates = {
		needsActions = true,
		needsTargets = true,
		answers = {
			accept = function(copies)
				local standing = {};
				for _, copy in ipairs(DebindUI.Core.CopiesOfDuplicateActions()) do
					standing[copy] = true;
				end
				local still = {};
				for i = 1, #copies do
					if (standing[copies[i]]) then
						still[#still + 1] = copies[i];
					end
				end
				if (#still > 0) then
					return DebindUI.Core.DeleteActions(still);
				end
			end,
		},
	},
	unbind = { needsActions = true, needsTargets = true, answers = { accept = StaticPopup.Unbind } },
	unbindAccept = { needsActions = true, needsTargets = true, answers = { accept = StaticPopup.UnbindAndAccept } },
	-- The key the moving set was given is held by others: `targets` are the occupants. Merge keeps them on
	-- it; Unbind them takes their key off in the same write.
	keyConflict = {
		needsActions = true,
		needsTargets = true,
		needsKey = true,
		answers = {
			merge = function(copies, _, model, question)
				DebindUI.KeyWrites.GiveKey(model, copies, question.key);
			end,
			unbind = function(copies, _, model, question)
				DebindUI.KeyWrites.GiveKey(model, copies, question.key, question.targets);
			end,
		},
	},
	-- Another thing for the actions to do, picked in the catalog: the yes writes it over the copies, keeping
	-- their keys and conditions, and the catalog goes (owner, v1: the picker closed on it).
	replace = {
		needsActions = true,
		needsTargets = true,
		needsEntry = true,
		answers = {
			accept = function(copies, _, model, question)
				local entry = EntryOfQuestion(question);
				DebindUI.Catalog.Close(model);
				DebindUI.ReplaceEntries(copies, function() return entry; end);
				-- One deleted while the question stood is left out of the write, and with all of them nothing went in.
				for _, copy in ipairs(copies) do
					if (DebindUI.Core.FindLayerID(copy) ~= nil) then
						StaticPopup.TellOfKeyGivenToGame(model, entry.type);
						return;
					end
				end
			end,
		},
	},
	-- The Add row of Spells You Added asks for a spell id. It is over no action: the id is the reader's own, the
	-- answer saves it and the spell tab is built again. An id that names no spell, or is no number, adds nothing:
	-- the box lights its button only for a spell, but the client's answer can change before the click.
	addUserSpell = {
		takesText = true,
		answers = {
			accept = function(_, typed, model)
				local digits = typed:match("^%s*(%d+)%s*$");
				local spellID = digits and #digits <= 9 and tonumber(digits);
				if (not spellID or not DebindUI.Core.GetSpellNameAndIconID(spellID)) then
					return;
				end
				DebindUI.AddUserSpell(spellID);
				DebindUI.Catalog.UserSpellsChanged(model);
			end,
		},
	},
	renameSwitch = {
		takesText = true,
		needsSwitch = true,
		panel = "switches",
		answers = {
			accept = function(_, typed, model, question)
				DebindUI.Switches.Rename(model, question.switch.name, StaticPopup.TypedSwitchName(typed));
			end,
		},
	},
	-- Taking one layer's row of one switch away. The switch and the layer are the question's own, so the
	-- answer takes that row away whatever the panel has been moved to since.
	removeSwitchOverride = {
		needsSwitch = true,
		needsSwitchLayer = true,
		panel = "switches",
		answers = {
			accept = function(_, _, model, question)
				DebindUI.Switches.RemoveOverride(model, question.switch.name, question.switch.layer);
			end,
		},
	},
	-- The delete button of a snapshot row. It is the question's entry the answer deletes, whatever the panel has
	-- been moved to since.
	deleteEntry = {
		needsStoreEntry = true,
		panel = "storage",
		answers = {
			accept = function(_, _, model, question)
				DebindUI.Storage.Delete(model, question.storeEntry.id);
			end,
		},
	},
	-- "Delete N selected" of a snapshot's rows, for two or more. The question also goes when its ids may name other
	-- actions (StorageDetail.CloseStale).
	deleteEntryActions = {
		needsStoreRows = true,
		panel = "storage",
		answers = {
			accept = function(_, _, model, question)
				local rows = question.storeRows;
				DebindUI.StorageDetail.RemoveRows(model, rows.source, rows.revision, rows.ids);
			end,
		},
	},
	-- Asked before a rename onto a name actions already use, which brings them back, and before one that
	-- leaves something marked.
	renameSwitchUsed = {
		needsSwitch = true,
		panel = "switches",
		answers = {
			accept = function(_, _, model, question)
				DebindUI.Switches.WriteRename(model, question.switch.name, question.switch.to);
			end,
		},
	},
	-- Asked before a merge, which no other press takes back.
	mergeSwitch = {
		needsSwitch = true,
		panel = "switches",
		answers = {
			accept = function(_, _, model, question)
				DebindUI.Switches.Merge(model, question.switch.name, question.switch.into);
			end,
		},
	},
	-- No question: the notice of StaticPopup.TellOfKeyGivenToGame. "remember" is [Okay] with its box ticked.
	tailNotice = {
		answers = {
			accept = function() end,
			remember = function()
				local vars = DebindUI.GetUIVars();
				vars.tipsSeen = vars.tipsSeen or {};
				vars.tipsSeen.tailNotice = true;
			end,
		},
	},
	-- The button on a switch the profile lacks, in the Storage panel. The question also goes when its pick or revision
	-- moves (StorageSwitches.CloseStale).
	addStoreSwitch = {
		needsSwitchPlan = true,
		panel = "storage",
		answers = {
			accept = function(_, _, model, question)
				DebindUI.StorageSwitches.AddWhole(model, question.switchPlan);
			end,
		},
	},
	-- Every setting back to its default.
	resetSettings = {
		panel = "settings",
		answers = {
			accept = function()
				DebindUI.Core.ResetOptions();
			end,
		},
	},
	-- Delete, or merge into another switch: the second answer opens the list of the others.
	deleteSwitch = {
		needsSwitch = true,
		panel = "switches",
		answers = {
			delete = function(_, _, model, question)
				DebindUI.Switches.Delete(model, question.switch.name);
			end,
			merge = function(_, _, model, question)
				DebindUI.Switches.RequestMerge(model, question.switch);
			end,
		},
	},
};

-- The three places a switch is made, each with what its new switch is put on: `put(name, copies, model)`.
-- A name actions already use is asked about first (`<kind>Used`), since making the switch brings them back.
-- The question keeps the name folded the way the core will store it.
local function NewSwitchKinds(kind, needsActions, panel, put)
	local function Make(name, copies, model)
		return NewSwitch(name, function(made)
			put(made, copies, model);
		end);
	end
	StaticPopup.Kinds[kind] = {
		takesText = true,
		needsActions = needsActions,
		panel = panel,
		answers = {
			accept = function(copies, typed, model)
				local name = StaticPopup.TypedSwitchName(typed);
				local count = DebindUI.Core.CountActionsAwaitingSwitch(name);
				if (count > 0) then
					name = name:lower();
					StaticPopup.Ask(model, kind .. "Used", { copies = copies, switch = { name = name, count = count,
						inSnapshot = DebindUI.Storage.SnapshotHoldingSwitch(name) ~= nil } });
					return;
				end
				return Make(name, copies, model);
			end,
		},
	};
	StaticPopup.Kinds[kind .. "Used"] = {
		needsSwitch = true,
		needsActions = needsActions,
		panel = panel,
		answers = {
			accept = function(copies, _, model, question)
				return Make(question.switch.name, copies, model);
			end,
		},
	};
end

NewSwitchKinds("newSwitchCondition", true, nil, function(name, copies)
	for i = 1, #copies do
		DebindUI.WriteCondition(copies[i], name, true);
	end
	DebindUI.Core.UpdateActions(copies);
end);
NewSwitchKinds("newSwitchEntry", true, nil, function(name, copies)
	DebindUI.ReplaceEntries(copies, DebindUI.WithSwitch(name));
end);
-- The [+] of the Switches panel: it makes the switch and picks it, and writes to no action.
NewSwitchKinds("newSwitch", nil, "switches", function(name, _, model)
	DebindUI.Switches.PickCreated(model, name);
end);

function StaticPopup.Close(model)
	local node = model.state.staticPopup;
	node.kind = nil;
	node.id = nil;
	node.copies = nil;
	node.targets = nil;
	node.key = nil;
	node.entry = nil;
	node.lost = nil;
	node.switch = nil;
	node.storeEntry = nil;
	node.storeRows = nil;
	node.switchPlan = nil;
end

-- An action of `actionType` went in from the catalog. A WoW Binding and a Give Key Back make the key the game's
-- from where they stand, which the reader is told each time until the box of the notice says not to.
function StaticPopup.TellOfKeyGivenToGame(model, actionType)
	local Constants = DebindUI.Core.Constants;
	if (actionType ~= Constants.COMMAND and actionType ~= Constants.GIVEBACK) then
		return;
	end
	local seen = DebindUI.GetUIVars().tipsSeen;
	if (not (seen and seen.tailNotice)) then
		StaticPopup.Ask(model, "tailNotice");
	end
end

-- The window now shows `panel` (Window.Shown): a question whose kind names another is withdrawn.
function StaticPopup.CloseForPanel(model, panel)
	local kind = model.state.staticPopup.kind;
	if (kind == nil) then
		return;
	end
	local owner = StaticPopup.Kinds[kind].panel;
	if (owner ~= nil and owner ~= panel) then
		StaticPopup.Close(model);
	end
end

-- The node's question when `command` belongs to it, nil when none stands or it is another's.
local function Standing(model, command)
	if (type(command.id) ~= "table") then
		error("DebindUI: " .. command.type .. " names no question", 0);
	end
	local node = model.state.staticPopup;
	if (node.kind == nil or node.id ~= command.id) then
		return nil;
	end
	return node;
end

-- A list of the node's own: a state value is replaced whole and never edited in place, and the caller's
-- table is its own to reuse.
local function Snapshot(list)
	if (list == nil) then
		return nil;
	end
	local snapshot = {};
	for i = 1, #list do
		snapshot[i] = list[i];
	end
	return snapshot;
end

-- The switch of a question as the node keeps it: the lists in it are the node's own too.
local function SnapshotSwitch(switch)
	local snapshot = {};
	for field, value in pairs(switch) do
		snapshot[field] = type(value) == "table" and Snapshot(value) or value;
	end
	return snapshot;
end

-- The entry of a question as the node keeps it: the caller's table is its own to reuse.
local function SnapshotStoreEntry(entry)
	return { id = entry.id, name = entry.name, colorKey = entry.colorKey, received = entry.received,
		switches = Snapshot(entry.switches) };
end

-- The rows of a question as the node keeps them: the ids are the node's own too.
local function SnapshotStoreRows(rows)
	return { source = rows.source, revision = rows.revision, ids = Snapshot(rows.ids), count = rows.count };
end

-- One question at a time, whichever window it comes from: a new one takes the place of the one up. A
-- handler that asks from its own work (a key given to an occupied key, the key window's [Unbind key] over a
-- set that comes apart) calls this; the AskPopup command is the menu's way to it. `subject` holds what the
-- kind asks about, by the node's fields it lands in: copies, targets, key, entry, lost, switch. A kind that
-- asks about nothing (a box for a spell id) is asked with none.
function StaticPopup.Ask(model, kind, subject)
	subject = subject or {};
	local definition = StaticPopup.Kinds[kind];
	if (definition == nil) then
		error("DebindUI: a question of kind " .. tostring(kind) .. ", which no answer writes", 0);
	end
	local copies, targets, key = subject.copies, subject.targets, subject.key;
	if (definition.needsActions and (type(copies) ~= "table" or #copies == 0)) then
		error("DebindUI: a question over no actions", 0);
	end
	if (definition.needsTargets and (type(targets) ~= "table" or #targets == 0)) then
		error("DebindUI: the question " .. kind .. " names nothing its sentence counts", 0);
	end
	if (definition.needsKey and (type(key) ~= "string" or key == "")) then
		error("DebindUI: the question " .. kind .. " names no key", 0);
	end
	if (definition.needsEntry and (type(subject.entry) ~= "table" or type(subject.lost) ~= "table")) then
		error("DebindUI: the question " .. kind .. " names no entry", 0);
	end
	if (definition.needsSwitch and (type(subject.switch) ~= "table" or type(subject.switch.name) ~= "string")) then
		error("DebindUI: the question " .. kind .. " names no switch", 0);
	end
	if (definition.needsSwitchLayer and type(subject.switch.layer) ~= "number") then
		error("DebindUI: the question " .. kind .. " names no layer of the switch", 0);
	end
	if (definition.needsStoreEntry and (type(subject.storeEntry) ~= "table" or type(subject.storeEntry.id) ~= "number")) then
		error("DebindUI: the question " .. kind .. " names no entry", 0);
	end
	local rows = subject.storeRows;
	if (definition.needsStoreRows and (type(rows) ~= "table" or type(rows.ids) ~= "table" or #rows.ids == 0
		or type(rows.revision) ~= "number" or type(rows.count) ~= "number")) then
		error("DebindUI: the question " .. kind .. " names no rows", 0);
	end
	local asked = subject.switchPlan;
	if (definition.needsSwitchPlan and (type(asked) ~= "table" or type(asked.name) ~= "string" or type(asked.plan) ~= "table")) then
		error("DebindUI: the question " .. kind .. " names no plan", 0);
	end
	local node = model.state.staticPopup;
	node.kind = kind;
	node.id = {};
	node.copies = Snapshot(copies);
	node.targets = Snapshot(targets);
	node.key = definition.needsKey and key or nil;
	node.entry = definition.needsEntry and subject.entry or nil;
	node.lost = definition.needsEntry and Snapshot(subject.lost) or nil;
	node.switch = definition.needsSwitch and SnapshotSwitch(subject.switch) or nil;
	node.storeEntry = definition.needsStoreEntry and SnapshotStoreEntry(subject.storeEntry) or nil;
	node.storeRows = definition.needsStoreRows and SnapshotStoreRows(rows) or nil;
	node.switchPlan = definition.needsSwitchPlan and asked or nil;
end

StaticPopup.handlers = {
	AskPopup = DebindUI.Store.Intent(function(model, command)
		StaticPopup.Ask(model, command.kind, { copies = command.copies, targets = command.targets, key = command.key });
	end),
	-- An answer to a question that is no longer the one standing writes nothing: it was withdrawn (the
	-- window closed between the click and the flush) or replaced. `answer` names which of the kind's
	-- answers the reader gave.
	AnswerPopup = DebindUI.Store.Intent(function(model, command)
		local node = Standing(model, command);
		if (node == nil) then
			return;
		end
		local kind, copies = node.kind, node.copies;
		local entry = StaticPopup.Kinds[kind];
		local write = entry.answers[command.answer];
		if (write == nil) then
			error("DebindUI: the question " .. kind .. " has no answer " .. tostring(command.answer), 0);
		end
		if (entry.takesText and type(command.typed) ~= "string") then
			error("DebindUI: the answer to " .. kind .. " carries no text", 0);
		end
		local question = { key = node.key, targets = node.targets, entry = node.entry, lost = node.lost, switch = node.switch,
			storeEntry = node.storeEntry, storeRows = node.storeRows, switchPlan = node.switchPlan };
		StaticPopup.Close(model);
		write(copies, command.typed, model, question);
	end),
	-- The client took the question down, or the reader cancelled it: nothing is written. A fact, since the
	-- client can do either inside the draw that shows the question (no dialog frame free) or takes down the
	-- one the draw replaced.
	ClosePopup = DebindUI.Store.Fact(function(model, command)
		if (Standing(model, command) ~= nil) then
			StaticPopup.Close(model);
		end
	end),
};
