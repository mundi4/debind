local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;

-- The window that asks how the ticked actions of the Storage panel go into this character's bindings. It is
-- about the ticks of the moment it opened, `ticked`, and goes when the ticks that count (StorageDetail.TickedKeys)
-- are not those any more, when another row is picked, when the panel is left and with the main window. **A fold
-- changes no tick and closes nothing** (a header opened or shut is how the reader looks, not what they took).
-- What the window asks was worked out when it opened (the door's `choices`), and it is asked only of the ticks it
-- opened on, which is why those and not later ones are what a press hands the core.
local StorageAdd = {};
DebindUI.StorageAdd = StorageAdd;

local Storage = DebindUI.Storage;
local StorageDetail = DebindUI.StorageDetail;

StorageAdd.declaration = {
	-- The source the window was opened on, an entry id or Storage.LIVE; nil when it is closed.
	source = NONE,
	-- The ticks it opened on: an array of what StorageDetail.TickedKeys answered, which a press hands the core.
	ticked = NONE,
	-- What the core said the ticks leave to choose (Core.GetStoreAddChoices), with the text made plain.
	choices = NONE,
	-- The question as the core put it when the window opened, in a form two answers can be compared by
	-- (SignatureOf). The window is the same window only while the core still puts it so.
	signature = NONE,
	-- The answers. For a source that is not Clique's: the two boxes and the index into `choices.characters`
	-- of the character picked, nil for none. For one that is: the layer and the answer about specializations.
	general = true,
	class = true,
	character = NONE,
	layer = "class",
	specs = "layers",
};

-- The layers a Clique snapshot can go into, and what can become of the specialization numbers it carries.
local CLIQUE_LAYERS = DebindUI.Core.Constants.STORE_CLIQUE_LAYER_SET;
local CLIQUE_SPECS = DebindUI.Core.Constants.STORE_CLIQUE_SPEC_SET;

function StorageAdd.IsOpen(model)
	return model.state.add.source ~= nil;
end

function StorageAdd.Close(model)
	local node = model.state.add;
	node.source = nil;
	node.ticked = nil;
	node.choices = nil;
	node.signature = nil;
end

-- What the core's answer asks, as text: the kind of snapshot, whether it asks about specializations, the two
-- boxes and the characters' keys in the order of the list the index of an answer points into. Keys are the core's
-- own here (the window's copies are made plain), each with its length so that none can run into the next.
local function SignatureOf(choices)
	local parts = { tostring(choices.clique), tostring(choices.hasSpecs), tostring(choices.general), tostring(choices.class) };
	for _, character in ipairs(choices.characters or {}) do
		parts[#parts + 1] = #character.key .. ":" .. character.key;
	end
	return table.concat(parts, "|");
end

-- Closes the window if what it stands over is not the pick, the ticks and the question it opened on. Asked by
-- StorageDetail.CloseStale, for everything that moves any of them: the pick, the ticks, and the facts of the profile
-- and the store, which take actions out of a source (an action deleted in the Overview is no tick any more, and a
-- snapshot's actions are cut by the store) and move them between cells. **The question is asked again and not only
-- the ticks compared**: it depends on the cell each ticked action is in, and a move in the Overview changes the cell
-- of a ticked action while its copy, which is the tick, stays the same. An answer of nil is a revision the core has
-- moved past since the model last read it; the fact that moved it comes next and asks again. **Only asked while the
-- window is open**, since the ticks that count are worked out from the core.
--
-- **The ask cannot raise here**, which is why nothing guards it: it comes after the two checks above, and
-- `TickedKeys` is empty for a source whose buckets cannot be read (an entry deleted or unreadable), so such a source
-- has closed the window already. What is left is ticks that are members of the buckets the model holds, and at the
-- core's current revision those are the members the core lists, which is all `PreviewSelection` raises over.
function StorageAdd.CloseIfStale(model)
	if (not StorageAdd.IsOpen(model)) then
		return;
	end
	local node = model.state.add;
	if (Storage.Picked(model) ~= node.source or not StorageDetail.SameTicks(node.ticked, StorageDetail.TickedKeys(model))) then
		StorageAdd.Close(model);
		return;
	end
	local asked = DebindUI.Core.GetStoreAddChoices(node.source, model.storageBuckets(model).revision, node.ticked);
	if (asked ~= nil and SignatureOf(asked) ~= node.signature) then
		StorageAdd.Close(model);
	end
end

-- The answers as the core takes them (Core.AddFromStore).
local function AnswersOf(node)
	if (node.choices.clique) then
		return { layer = node.layer, specs = node.layer ~= "general" and node.choices.hasSpecs and node.specs or nil };
	end
	return { general = node.choices.general and node.general, class = node.choices.class and node.class,
		character = node.character };
end

-- Whether a press would add anything, and when not the L key of why. A Clique snapshot always has a layer to go
-- into. Any other has nothing to choose when no ticked action sits where an add can place it, which no answer
-- changes; or the reader turned every box and the character off.
local function CannotAdd(choices, answers)
	if (choices.clique) then
		return nil;
	end
	if (not choices.general and not choices.class and #choices.characters == 0) then
		return "STORAGE_ADD_NO_PLACE";
	end
	if (not answers.general and not answers.class and answers.character == nil) then
		return "STORAGE_NOTHING_SELECTED";
	end
	return nil;
end

-- What the window draws: { shown = false } while it is closed.
function StorageAdd.View(model)
	local node = model.state.add;
	local choices = node.choices;
	if (node.source == nil) then
		return { shown = false };
	end
	local L = DebindUI.Core.L;
	local answers = AnswersOf(node);
	local why = CannotAdd(choices, answers);
	local view = {
		shown = true,
		source = node.source,
		clique = choices.clique,
		reason = why ~= nil and L[why] or nil,
		canAdd = why == nil,
	};
	if (choices.clique) then
		view.layer = node.layer;
		view.asksSpecs = choices.hasSpecs;
		-- On General a restriction can only be dropped, which is said in place of the question.
		view.specs = node.layer == "general" and "drop" or node.specs;
	else
		view.noPlace = why == "STORAGE_ADD_NO_PLACE";
		view.general = { shown = choices.general, on = node.general };
		view.class = { shown = choices.class, on = node.class };
		view.characters = choices.characters;
		view.character = node.character;
	end
	return view;
end

-- The sentence after an add: what came in, then what had nowhere to go, then the Switches that stand undefined, the
-- ones the source can bring in apart from the others, then the ones the reader's own will answer for. The live row
-- holds the reader's own profile: there is no snapshot to name, and the last line would say nothing.
local function Say(result, source)
	local Core = DebindUI.Core;
	local L = Core.L;
	if (result.reason ~= nil) then
		Core.DisplayMessage(StorageDetail.ReasonText(result.reason), 1, 0, 0);
		return;
	end
	Core.DisplayMessage(string.format(L["IMPORT_COMMITTED"], string.format(L["COUNT_ACTIONS"], result.placed)));
	if (result.skipped > 0) then
		Core.DisplayMessage(string.format(L["IMPORT_COMMITTED_SKIPPED"], string.format(L["COUNT_ACTIONS"], result.skipped)), 1, 0.5, 0);
	end
	if (#result.missingSwitches > 0) then
		local names = DebindUI.ActionText.NameList(Storage.PlainSwitchNames(result.missingSwitches));
		Core.DisplayMessage(string.format(L["IMPORT_COMMITTED_MISSING_SWITCHES"], names, L["STORAGE_TAB_SWITCHES"]), 1, 0.5, 0);
	end
	if (#result.absentSwitches > 0) then
		local one, many = "IMPORT_COMMITTED_ABSENT_SWITCH", "IMPORT_COMMITTED_ABSENT_SWITCHES";
		if (source == Storage.LIVE) then
			one, many = "IMPORT_COMMITTED_UNDEFINED_SWITCH", "IMPORT_COMMITTED_UNDEFINED_SWITCHES";
		end
		local names = DebindUI.ActionText.NameList(Storage.PlainSwitchNames(result.absentSwitches));
		Core.DisplayMessage(string.format(L[#result.absentSwitches == 1 and one or many], names), 1, 0.5, 0);
	end
	if (source ~= Storage.LIVE and #result.definedSwitches > 0) then
		local names = DebindUI.ActionText.NameList(Storage.PlainSwitchNames(result.definedSwitches));
		Core.DisplayMessage(string.format(L["IMPORT_COMMITTED_OWN_SWITCHES"], names));
	end
end

-- The window stands over an open pick: the handlers below act on nothing else.
local function OpenNode(model)
	if (not StorageAdd.IsOpen(model)) then
		return nil;
	end
	return model.state.add;
end

StorageAdd.handlers = {
	-- [Add to my bindings]. Opens on the ticks that count now; with none, or for a revision the core has moved
	-- past (the fact that moved it rebuilds the column), nothing opens.
	OpenStorageAdd = DebindUI.Store.Intent(function(model)
		local source = Storage.Picked(model);
		local buckets = model.storageBuckets(model);
		if (source == nil or buckets.revision == nil) then
			return;
		end
		local ticked = StorageDetail.TickedKeys(model);
		if (#ticked == 0) then
			return;
		end
		local choices = DebindUI.Core.GetStoreAddChoices(source, buckets.revision, ticked);
		if (choices == nil) then
			return;
		end
		local characters = {};
		for i, character in ipairs(choices.characters or {}) do
			local name, realm, key = Storage.PlainCharacter(character.name, character.realm, character.key);
			characters[i] = { index = character.index, key = key, name = name, realm = realm };
		end
		DebindUI.EntryText.Close(model);
		DebindUI.StoragePaste.Close(model);
		local node = model.state.add;
		node.source = source;
		node.ticked = ticked;
		node.signature = SignatureOf(choices);
		node.choices = { clique = choices.clique, hasSpecs = choices.hasSpecs, general = choices.general,
			class = choices.class, characters = characters };
		node.general, node.class = true, true;
		node.character = choices.character;
		-- The layer the window starts on is its own choice; the specialization answer is the store's first.
		node.layer, node.specs = "class", DebindUI.Core.Constants.STORE_CLIQUE_SPECS[1];
	end),
	CloseStorageAdd = DebindUI.Store.Intent(StorageAdd.Close),
	SetStorageAddPart = DebindUI.Store.Intent(function(model, command)
		if ((command.part ~= "general" and command.part ~= "class") or type(command.on) ~= "boolean") then
			error("DebindUI: SetStorageAddPart with " .. tostring(command.part) .. ", " .. tostring(command.on), 0);
		end
		local node = OpenNode(model);
		if (node ~= nil) then
			node[command.part] = command.on;
		end
	end),
	-- The character dropdown: an `index` of `choices.characters`, or nil for none.
	SetStorageAddCharacter = DebindUI.Store.Intent(function(model, command)
		local index = command.index;
		if (index ~= nil and type(index) ~= "number") then
			error("DebindUI: SetStorageAddCharacter with " .. tostring(index), 0);
		end
		local node = OpenNode(model);
		if (node == nil) then
			return;
		end
		if (index ~= nil and (node.choices.characters or {})[index] == nil) then
			error("DebindUI: SetStorageAddCharacter with " .. tostring(index) .. ", which is no character of the window", 0);
		end
		node.character = index;
	end),
	SetStorageAddLayer = DebindUI.Store.Intent(function(model, command)
		if (not CLIQUE_LAYERS[command.layer]) then
			error("DebindUI: SetStorageAddLayer with " .. tostring(command.layer), 0);
		end
		local node = OpenNode(model);
		if (node ~= nil) then
			node.layer = command.layer;
		end
	end),
	SetStorageAddSpecs = DebindUI.Store.Intent(function(model, command)
		if (not CLIQUE_SPECS[command.specs]) then
			error("DebindUI: SetStorageAddSpecs with " .. tostring(command.specs), 0);
		end
		local node = OpenNode(model);
		if (node ~= nil) then
			node.specs = command.specs;
		end
	end),
	-- [Add as pending]. The ticks are the ones the window opened on and the revision the model reads now. **A revision
	-- the core has moved past answers nil: nothing is written and the window stays**, and the fact that moved it
	-- (ProfileChanged, StoreChanged) decides whether the ticks changed and so whether the window goes
	-- (CloseIfStale). Closing here would drop a window over ticks that are still there.
	AddStoreSelection = DebindUI.Store.Intent(function(model)
		local node = OpenNode(model);
		if (node == nil or Storage.Picked(model) ~= node.source) then
			return;
		end
		local answers = AnswersOf(node);
		if (CannotAdd(node.choices, answers) ~= nil) then
			return;
		end
		local source = node.source;
		local result = DebindUI.Core.AddFromStore(source, model.storageBuckets(model).revision, node.ticked, answers);
		if (result == nil) then
			return;
		end
		StorageAdd.Close(model);
		Say(result, source);
	end),
};
