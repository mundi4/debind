local _, DebindUI = ...;

local State = DebindUI.State;
local NONE = State.NONE;
local ItemList = DebindUI.ItemList;
local Overview = DebindUI.Overview;

-- The Switches panel. The list is the core's switch names, the ones something names first, and the pick is
-- a name: a definition stands by its name (Core.ResolveSwitchDefinition).
local Switches = {};
DebindUI.Switches = Switches;

-- The layer with no key: the account-wide row every switch answers from when no other layer does.
local ROOT_LAYER_ID = 1;

Switches.declaration = {
	-- The name picked, nil when none is. Read through Switches.Picked: a name the data lost is not a pick.
	selected = NONE,
	-- The layer the right column reads, a layerID. Picking a switch puts it on the layer that decides the
	-- switch here, which moves with the specialization and so is worked out at the pick and not kept up.
	layer = ROOT_LAYER_ID,
	-- The face of the right column, a key of Switches.DETAIL_TABS. Like the pick, it outlives the window being
	-- closed.
	detailTab = "settings",
	-- Whether a fight is on, as the panel last heard it (CombatChanged). InCombatLockdown() is still false
	-- while PLAYER_REGEN_DISABLED is being delivered, so the event's answer is the state and the client is
	-- asked only when the panel opens.
	inCombat = false,
	-- The reader's ask for the list of switches a deleted one could be merged into, { name, others } as the
	-- delete question showed them. The table's identity is the request: the frame opens the menu once for
	-- each. Withdrawn with the window and when the panel is left (Switches.CloseMergeRequest).
	mergeRequest = NONE,
};

-- The two faces of the right column, left to right: the key the state holds and the L key of the tab's name.
Switches.DETAIL_TABS = {
	{ key = "settings", title = "SWITCH_TAB_SETTINGS" },
	{ key = "usage", title = "SWITCH_TAB_USAGE" },
};

local function IsDetailTab(key)
	for _, tab in ipairs(Switches.DETAIL_TABS) do
		if (tab.key == key) then
			return true;
		end
	end
	return false;
end

-- A switch is not turned from the window in a fight. The core refuses as well (Core.ToggleSwitchByHand),
-- and this is what lets the button say so before it is pressed: a row's button is locked by the same
-- question (ListView). The answer is the event's (inCombat) and not the client's, so it can lag a
-- fight's first or last frame; the core's refusal is what holds there.
function Switches.Allows(model, command)
	return command.type ~= "ToggleSwitch" or not model.state.switches.inCombat;
end

-- The name picked while its switch stands, else nil.
function Switches.Picked(model)
	local name = model.state.switches.selected;
	if (name ~= nil and DebindUI.Core.ResolveSwitchDefinition(name) ~= nil) then
		return name;
	end
	return nil;
end

-- The layers a switch can have a row at besides the root, as { layerID, tab, side, key } in the order the
-- window's tabs stand: every layer a character reaches stands under one of the two layer tabs, whose side
-- tabs are the places to look, the specializations outside the active one included (setting a switch for
-- the one not being played is the usual use). General of the account tab is the root, which has no key. A
-- layer the core names no key for has a nil `key`; it is not one a row can be at.
function Switches.OverridableLayers()
	local places = {};
	for tab = 1, 2 do
		for _, sideTab in ipairs(Overview.SideTabs(tab)) do
			if (tab ~= 1 or sideTab.side ~= 1) then
				local layerID = Overview.LayerAt(tab, sideTab.side);
				places[#places + 1] = { layerID = layerID, tab = tab, side = sideTab.side, key = DebindUI.Core.GetSwitchLayerKey(layerID) };
			end
		end
	end
	return places;
end

-- The key a layer's row sits under in the core, and whether the core names one: the root has none and is the
-- definition itself. A layer the core can name no key for must not be asked with a nil key, which asks for
-- the root.
local function LayerKey(layerID)
	if (layerID == ROOT_LAYER_ID) then
		return nil, true;
	end
	local key = DebindUI.Core.GetSwitchLayerKey(layerID);
	return key, key ~= nil;
end

-- Every layer a row of a switch can be written at, in the order the window's tabs stand: the root, `root` set, then
-- the layers of OverridableLayers that have a key. What the Switches panel's layer list and the Storage panel's
-- [Add...] list are both built from.
function Switches.WritableLayers()
	local places = { { layerID = ROOT_LAYER_ID, root = true, tab = 1, side = 1 } };
	for _, place in ipairs(Switches.OverridableLayers()) do
		if (place.key ~= nil) then
			places[#places + 1] = place;
		end
	end
	return places;
end

-- What the layer's row says, mode and resetValue and expr, or nothing where it has no row. `key` is the layer's key
-- where the caller has read it already (a place's), so that a walk of the layers asks the core for each key once; nil
-- asks it here, and a layer the core names no key for answers nothing.
function Switches.AnswerAt(name, layerID, key)
	local named = true;
	if (key == nil) then
		key, named = LayerKey(layerID);
	end
	if (not named) then
		return nil;
	end
	return DebindUI.Core.GetSwitchAnswerAt(name, key);
end

-- The layer whose row answers for the switch here. A caller that has the layers (OverridableLayers) at hand
-- gives them and they are not walked for again.
function Switches.WinningLayerID(name, places)
	local _, _, _, winner = DebindUI.Core.ResolveSwitchAnswer(name);
	if (winner == nil) then
		return ROOT_LAYER_ID;
	end
	for _, place in ipairs(places or Switches.OverridableLayers()) do
		if (place.key == winner) then
			return place.layerID;
		end
	end
	return ROOT_LAYER_ID;
end

-- Every place the profile names a switch, gathered in one walk (Core.CollectSwitchUsage), so that the list,
-- a row's tooltip and the places of one switch read the same answer. Its inputs are the profile's counter
-- alone: the value of a switch is read by the rows and never by this.
Switches.usageSource = {
	name = "switchUsage",
	inputs = function() end,
	build = function()
		return DebindUI.Core.CollectSwitchUsage();
	end,
};

-- The names something names, then the others, each half in the core's name order. No mark stands between
-- the halves.
Switches.listSource = {
	name = "switchList",
	inputs = function(model)
		return model.switchUsage(model);
	end,
	build = function(model, previous)
		local usage = model.switchUsage(model);
		local names, items = DebindUI.Core.GetSwitchNames(), {};
		for _, used in ipairs({ true, false }) do
			for _, name in ipairs(names) do
				if ((usage[name] ~= nil) == used) then
					items[#items + 1] = name;
				end
			end
		end
		return ItemList.Items(previous, items);
	end,
};

-- The list's view, ListBinder's shape. A row is worked out when asked, for the rows on screen: what it
-- reads of the core (the answer here, the value) moves outside the state, and inputs.profile,
-- inputs.spec and inputs.switchValues are what tell the draw to ask again.
function Switches.ListView(model)
	local Core = DebindUI.Core;
	local built = model.switchList(model, true);
	local picked = Switches.Picked(model);
	return {
		built = built,
		Row = function(elementData)
			local name = elementData.item;
			local mode = Core.ResolveSwitchAnswer(name);
			if (mode == nil) then
				error("DebindUI: a row for " .. name .. ", which the core has no switch of", 0);
			end
			return {
				name = name,
				mode = mode,
				on = Core.GetSwitchValue(name),
				picked = name == picked,
				locked = not DebindUI.Allows(model, { type = "ToggleSwitch", name = name }),
				-- Asked by the row when the cursor comes on it, and again while it stays: nothing of it is
				-- worked out for a row nobody points at.
				summary = function()
					return Switches.Summary(model, name);
				end,
			};
		end,
		emptyText = #built.elements == 0 and Core.L["SWITCHES_EMPTY"] or nil,
	};
end

-- The layers this character can open, as a set: the root and every layer under a tab. A stored layer can lie
-- outside it (an import writes into the specialization slots of whatever class the string came from), and
-- there is no way to reach one from this client.
local function OpenableLayers()
	local set = { [ROOT_LAYER_ID] = true };
	for _, place in ipairs(Switches.OverridableLayers()) do
		set[place.layerID] = true;
	end
	return set;
end

-- The places on layers this character can open, by layer in the order of the layer IDs and, within a layer,
-- as the profile holds them (an expression's switches by name). The usage lists the places in the order its
-- walk of the profile meets them, which follows `pairs` over the account's owners and so says nothing; the
-- order in a group is what the reader finds a place by.
local function OpenablePlaces(places, openable)
	local kept = {};
	for i, place in ipairs(places) do
		if (openable[place.layerID]) then
			kept[#kept + 1] = { place = place, index = i };
		end
	end
	table.sort(kept, function(a, b)
		if (a.place.layerID ~= b.place.layerID) then
			return a.place.layerID < b.place.layerID;
		end
		if (a.place.name ~= b.place.name) then
			return a.place.name < b.place.name;
		end
		return a.index < b.index;
	end);
	local sorted = {};
	for i, entry in ipairs(kept) do
		sorted[i] = entry.place;
	end
	return sorted;
end

-- The three kinds of place of a switch's usage, each as OpenablePlaces gives it. The one place both the list
-- of the places and the count the tooltip of a row tells are taken from: the core files a place for this
-- character by the slots of the class (any slot up to the stored maximum), the window by the layers a tab
-- leads to, and a count made from the one next to a list made from the other disagrees.
local function PlacesOf(usage)
	local openable = OpenableLayers();
	return OpenablePlaces(usage.here, openable), OpenablePlaces(usage.exprs, openable), OpenablePlaces(usage.pending, openable);
end

-- The rows of the places list stand under a key each, kept across builds so that the box keeps their frames:
-- an action by its copy, the rest by a string. The kind of a row is read off its key.
local GENERAL_KEY, CLASS_PREFIX, CHARACTER_PREFIX, EXPR_PREFIX = "general", "class:", "character:", "expr:";

function Switches.UsageItemKind(item)
	if (type(item) == "table") then
		return "place";
	elseif (item:sub(1, #EXPR_PREFIX) == EXPR_PREFIX) then
		return "expr";
	end
	return "count";
end

-- An expression is one for each switch and layer.
local function ExprKey(place)
	return EXPR_PREFIX .. place.name .. "\30" .. place.layerID;
end

-- Never the key: a GUID names nobody to a reader.
local function CharacterLabel(identity)
	return identity and identity.name or DebindUI.Core.UNKNOWN;
end

-- The rows that say where on the account the name is written, in the order they stand: the account-wide layer,
-- then the classes by name, then the characters by name. A character is told apart from another by the name
-- the account has kept for it, written at login, so the order is not asked again when only a level moves.
local function AccountKeys(usage)
	local Core = DebindUI.Core;
	local keys = {};
	if (usage.general.actions + usage.general.exprs > 0) then
		keys[1] = GENERAL_KEY;
	end
	local function Sorted(kind, owners, labelOf)
		local built = {};
		for owner in pairs(owners) do
			built[#built + 1] = { key = kind .. owner, label = labelOf(owner) };
		end
		table.sort(built, function(a, b)
			if (a.label ~= b.label) then
				return a.label < b.label;
			end
			return a.key < b.key;
		end);
		for _, row in ipairs(built) do
			keys[#keys + 1] = row.key;
		end
	end
	Sorted(CLASS_PREFIX, usage.classes, DebindUI.ClassName);
	Sorted(CHARACTER_PREFIX, usage.characters, function(guid)
		return CharacterLabel(Core.GetCharacterIdentity(guid));
	end);
	return keys;
end

-- What one account row says: its label, the owner whose colour paints it (`colorKey`, see
-- ActionText.OwnerColor), how many actions and how many other switches' expressions are written there, and
-- whether this client can open them (`reach`): the account-wide layer, this character's class and this
-- character are, and the rest need a login there. A character with no entry is the client's unknown in white,
-- and the `identity` is what the account kept of it (door), whose fields can each be nil.
function Switches.AccountRow(usage, key)
	local Core = DebindUI.Core;
	if (key == GENERAL_KEY) then
		local bucket = usage.general;
		return { label = Core.L["GENERAL"], colorKey = "account", actions = bucket.actions, exprs = bucket.exprs, reach = true };
	elseif (key:sub(1, #CLASS_PREFIX) == CLASS_PREFIX) then
		local classKey = key:sub(#CLASS_PREFIX + 1);
		local bucket = usage.classes[classKey];
		return { label = DebindUI.ClassName(classKey), colorKey = classKey, actions = bucket.actions,
			exprs = bucket.exprs, reach = classKey == Core.Constants.PLAYER_CLASS };
	end
	local guid = key:sub(#CHARACTER_PREFIX + 1);
	local bucket, identity = usage.characters[guid], Core.GetCharacterIdentity(guid);
	return { label = CharacterLabel(identity), colorKey = identity and identity.class or nil, actions = bucket.actions,
		exprs = bucket.exprs, reach = identity ~= nil and identity.isPlayer, identity = identity };
end

-- The places of the picked switch as a list of four groups, an empty one left out with its heading
-- (ItemList). Built from the one walk of the profile the list shares (switchUsage) and from the layers this
-- character can open, which move with its specialization. What the row of an item says is asked when the
-- row is drawn (UsageView), so the build holds keys and nothing a level or a name changing would stale.
Switches.GROUPS = {
	here = "SWITCH_USAGE_HERE",
	account = "SWITCH_USAGE_ACCOUNT",
	exprs = "SWITCH_USAGE_EXPRS",
	pending = "SWITCH_USAGE_PENDING",
};

Switches.placesSource = {
	name = "switchPlaces",
	inputs = function(model)
		return Switches.Picked(model), model.state.inputs.spec, model.switchUsage(model);
	end,
	build = function(model, previous)
		local name = Switches.Picked(model);
		local usage = name ~= nil and model.switchUsage(model)[name] or nil;
		if (usage == nil) then
			return ItemList.Build(previous, {});
		end
		local herePlaces, exprPlaces, pendingPlaces = PlacesOf(usage);
		local here, exprs, pending = {}, {}, {};
		for _, place in ipairs(herePlaces) do
			here[#here + 1] = place.action;
		end
		for _, place in ipairs(exprPlaces) do
			exprs[#exprs + 1] = ExprKey(place);
		end
		for _, place in ipairs(pendingPlaces) do
			pending[#pending + 1] = place.action;
		end
		return ItemList.Build(previous, {
			{ id = "here", items = here },
			{ id = "account", items = AccountKeys(usage) },
			{ id = "exprs", items = exprs },
			{ id = "pending", items = pending },
		});
	end,
};

local NO_PLACES = ItemList.Build(nil, {});

-- The right column's list, ListBinder's shape: the places of the picked switch on the second face, and
-- nothing on the first, so that the rows of the other face are let go when the face is left. The list is read
-- from its top again when the face or the switch changes, and kept where it stands when only the data moves.
function Switches.UsageView(model)
	local Core = DebindUI.Core;
	local name = Switches.Picked(model);
	if (name == nil or model.state.switches.detailTab ~= "usage") then
		return { built = NO_PLACES, Row = function() error("DebindUI: a row of the places list, which is not shown", 0); end, scrollKey = "none" };
	end
	local built = model.switchPlaces(model, true);
	local usage = model.switchUsage(model)[name];
	local exprPlaces = {};
	for _, place in ipairs(usage and usage.exprs or {}) do
		exprPlaces[ExprKey(place)] = place;
	end
	return {
		built = built,
		Row = function(elementData)
			if (elementData.kind == "header") then
				return { label = Core.L[Switches.GROUPS[elementData.group]] };
			end
			local item = elementData.item;
			local kind = Switches.UsageItemKind(item);
			if (kind == "place") then
				local actionName, icon = Core.NameAndIconForAction(item);
				return { kind = "place", name = actionName, icon = icon, action = item, layerID = item.layerID };
			elseif (kind == "expr") then
				local place = exprPlaces[item];
				if (place == nil) then
					error("DebindUI: a row for the expression " .. item .. ", which the usage of " .. name .. " does not hold", 0);
				end
				return { kind = "expr", label = place.name, layerID = place.layerID };
			end
			local row = Switches.AccountRow(usage, item);
			row.kind = "count";
			return row;
		end,
		emptyText = #built.elements == 0 and Core.L["SWITCH_USAGE_EMPTY"] or nil,
		scrollKey = "usage:" .. name,
	};
end

-- What a switch's row in the list tells when the cursor is on it, asked of the usage the list is built
-- from. nil for a switch the data lost. `unused` is a name no action and no expression holds anywhere;
-- otherwise the three counts of this character's places are given, then the rows of the account. An
-- expression row says its expression and, when it names a switch nothing defines, that name.
function Switches.Summary(model, name)
	local Core = DebindUI.Core;
	local mode, _, expr = Core.ResolveSwitchAnswer(name);
	if (mode == nil) then
		return nil;
	end
	local summary = { name = name };
	if (mode == Core.Constants.SWITCH_MODES.EXPR) then
		summary.expr = expr or "";
		summary.undefined = Core.GetUndefinedSwitchInExpr(expr, name);
	end
	local usage = model.switchUsage(model)[name];
	if (usage == nil) then
		summary.unused = true;
		return summary;
	end
	local here, exprs, pending = PlacesOf(usage);
	summary.here, summary.exprs, summary.pending = #here, #exprs, #pending;
	summary.account = {};
	for _, key in ipairs(AccountKeys(usage)) do
		summary.account[#summary.account + 1] = Switches.AccountRow(usage, key);
	end
	return summary;
end

-- What the settings of the picked switch show, read at the layer the right column is on. The layer is the
-- pick's while its row stands, and the one that decides the switch here when it has gone, so the controls
-- never show a layer with no row. The state's `layer` is not shortened to match: it is a place the reader
-- chose, and Picked reads a name the same way, so a row made again at that layer is read again without a
-- pick, as a name that comes back is. Repairing it in the writers would make a second rule for what the
-- reader already settles. The layers come as { layerID, tab, side } (the root also `root`) and the words
-- for them are the frame's; `winner` marks the one that decides here. `unset` are the layers without a
-- row, which the creating submenu lists. A layer's text colour is named and not drawn: `issue` for an
-- expression that names a switch nothing defines, asked only where the expression is the answer, since a
-- row keeps the words it was given after the reader moves it off that answer and a name it has stopped
-- reading is no problem.
function Switches.SettingsView(model, name)
	local Core = DebindUI.Core;
	local modes = Core.Constants.SWITCH_MODES;
	local places = Switches.WritableLayers();
	local winner = Switches.WinningLayerID(name, places);
	local with, without = {}, {};
	-- Each layer's row as the core answers it, asked once here. The root always answers.
	local answers = {};
	for _, place in ipairs(places) do
		local answer = { Switches.AnswerAt(name, place.layerID, place.key) };
		if (answer[1] ~= nil) then
			answers[place.layerID] = answer;
			with[#with + 1] = place;
		else
			without[#without + 1] = place;
		end
	end
	for _, place in ipairs(with) do
		place.winner = place.layerID == winner;
	end
	local layer = model.state.switches.layer;
	if (answers[layer] == nil) then
		layer = winner;
	end
	local mode, resetValue, expr = unpack(answers[layer], 1, 3);
	local isExpr = mode == modes.EXPR;
	local color = "disabled";
	if (isExpr) then
		color = Core.GetUndefinedSwitchInExpr(expr, name) ~= nil and "issue" or "normal";
	end
	return {
		name = name,
		layer = layer,
		layers = with,
		unset = without,
		mode = mode,
		start = DebindUI.SwitchStartKey(resetValue),
		startEnabled = mode == modes.MANUAL,
		expr = expr or "",
		exprEnabled = isExpr,
		exprColor = color,
	};
end

-- The right column: the name picked, or the words for none, the strip of its two faces (shown while a switch
-- is picked) with the face the state holds, what the picked switch is set to on the first face and its places
-- on the second, and the request for the merge list. Only the face shown is worked out; the other face
-- is nil (`settings`) or an empty list (`usage`).
function Switches.DetailView(model)
	local name = Switches.Picked(model);
	local tab = model.state.switches.detailTab;
	local usage = Switches.UsageView(model);
	local emptyText = usage.emptyText;
	if (name == nil) then
		emptyText = DebindUI.Core.L["SWITCHES_DETAIL_EMPTY"];
	end
	return {
		name = name,
		emptyText = emptyText,
		tabs = name ~= nil,
		tab = tab,
		settings = name ~= nil and tab == "settings" and Switches.SettingsView(model, name) or nil,
		usage = usage,
		mergeRequest = model.state.switches.mergeRequest,
	};
end

-- Picks `name` and puts the right column on the layer that decides it here. The name is the data's: the
-- caller has just made it or found it.
function Switches.Pick(model, name)
	local node = model.state.switches;
	node.selected = name;
	node.layer = Switches.WinningLayerID(name);
end

-- The switch just made is the one the reader is about to set up, so the right column opens on its settings
-- whatever face it was on.
function Switches.PickCreated(model, name)
	Switches.Pick(model, name);
	model.state.switches.detailTab = "settings";
end

-- The switch that stands where `name` does once it has gone: the next row on screen (the two halves of
-- the list as one run), and the one before when it is the last. nil when it is the only row or not on the
-- list. Asked before the write, since after it the list is built from what the write left.
function Switches.StandInFor(model, name)
	local elements = model.switchList(model).elements;
	for i, elementData in ipairs(elements) do
		if (elementData.item == name) then
			local near = elements[i + 1] or elements[i - 1];
			return near and near.item or nil;
		end
	end
	return nil;
end

-- The pick leaves with the switch it was on and goes to `standIn`. A pick
-- on another switch stays: a question can outlive the pick it was asked on.
local function PickAfterLeaving(model, name, standIn)
	local node = model.state.switches;
	if (node.selected ~= name) then
		return;
	end
	if (standIn == nil) then
		node.selected = nil;
	else
		Switches.Pick(model, standIn);
	end
end

-- Tells the reader why the core refused: `why` is a locale key and the rest is what its text is formatted with.
function Switches.SayRefusal(why, ...)
	local Core = DebindUI.Core;
	Core.DisplayMessage(string.format(Core.L[why], ...));
end

-- Renames `name` to `typed` (with its `$`). A name actions already use is asked about first
-- (`renameSwitchUsed`), since taking it brings them back, and so is one that would leave a macro conditional
-- marked, which no action need name. **A rename the core would refuse is told instead of asked about**: a yes
-- would be answered with the refusal.
function Switches.Rename(model, name, typed)
	local Core = DebindUI.Core;
	if (Core.GetRenameRefusal(name, typed) == nil) then
		local count = Core.CountActionsAwaitingSwitch(typed);
		local opposites, oppositeSwitches = Core.CountRenameOpposites(name, typed);
		if (count > 0 or #oppositeSwitches > 0) then
			DebindUI.StaticPopup.Ask(model, "renameSwitchUsed", { switch = { name = name, to = typed:lower(), count = count,
				opposites = opposites, oppositeSwitches = oppositeSwitches } });
			return;
		end
	end
	Switches.WriteRename(model, name, typed);
end

-- A name the core refuses is told to the reader and writes nothing. The pick follows the switch in this call,
-- on the name the core filed it under, and the layer stays: it is a place, not a name.
function Switches.WriteRename(model, name, typed)
	local renamed, nameOrWhy, arg1, arg2 = DebindUI.Core.RenameSwitch(name, typed);
	if (not renamed) then
		Switches.SayRefusal(nameOrWhy, arg1, arg2);
		return;
	end
	local node = model.state.switches;
	if (node.selected == name) then
		node.selected = nameOrWhy;
	end
end

-- A switch that is gone answers false and is left alone, as a question that outlived its switch asks.
function Switches.Delete(model, name)
	local standIn = Switches.StandInFor(model, name);
	if (DebindUI.Core.DeleteSwitch(name)) then
		PickAfterLeaving(model, name, standIn);
	end
end

-- The pick that was on the merged switch goes to the switch it was merged into: what it did is done by that
-- one now. A refusal is about a question that has gone stale under the reader (a switch gone, or one whose
-- expression came to use `name`) and says nothing.
function Switches.Merge(model, name, into)
	if (DebindUI.Core.MergeSwitch(name, into)) then
		PickAfterLeaving(model, name, into);
	end
end

function Switches.RequestMerge(model, switch)
	local others = {};
	for i, other in ipairs(switch.others) do
		others[i] = other;
	end
	-- `uses` are the targets the merge list greys: the core merges into none of them.
	model.state.switches.mergeRequest = { name = switch.name, others = others,
		uses = DebindUI.Core.SwitchesCallingInExpression(switch.name) };
end

function Switches.CloseMergeRequest(model)
	model.state.switches.mergeRequest = nil;
end

-- A request for a switch the data lost has nothing to merge.
function Switches.ForgetGoneRequest(model)
	local request = model.state.switches.mergeRequest;
	if (request ~= nil and DebindUI.Core.ResolveSwitchDefinition(request.name) == nil) then
		model.state.switches.mergeRequest = nil;
	end
end

-- What a delete question says of the switch, read once when it is asked.
local function DeleteQuestion(name)
	local Core = DebindUI.Core;
	local references, _, _, pendingHere, pendingElsewhere = Core.CountSwitchReferences(name);
	local others = {};
	for _, other in ipairs(Core.GetSwitchNames()) do
		if (other ~= name) then
			others[#others + 1] = other;
		end
	end
	return {
		name = name,
		others = others,
		references = references,
		pendingHere = pendingHere,
		pendingElsewhere = pendingElsewhere,
		overrides = Core.CountSwitchOverrides(name),
	};
end

-- Takes the layer's row away. The layer read moves to the one that decides the switch now when it was the
-- one gone, and a pick on another switch or layer stays: the question this answers can outlive both, and
-- it names its own switch and layer.
function Switches.RemoveOverride(model, name, layerID)
	local key = LayerKey(layerID);
	if (key == nil) then
		error("DebindUI: a row taken away from layer " .. tostring(layerID) .. ", which has none to take", 0);
	end
	if (DebindUI.Core.RemoveSwitchOverride(name, key)) then
		local node = model.state.switches;
		if (node.selected == name and node.layer == layerID) then
			node.layer = Switches.WinningLayerID(name);
		end
	end
end

local function NameOfCommand(command)
	if (type(command.name) ~= "string") then
		error("DebindUI: " .. command.type .. " with " .. tostring(command.name) .. ", which is no name", 0);
	end
	return command.name;
end

-- The switch and layer a control of the settings was drawn for. They are what the control acts on and not
-- the pick of the panel, which can have moved to another by the time the command is run.
local function TargetOfCommand(command)
	local name = NameOfCommand(command);
	if (type(command.layer) ~= "number") then
		error("DebindUI: " .. command.type .. " at " .. tostring(command.layer) .. ", which is no layer", 0);
	end
	return name, command.layer;
end

Switches.handlers = {
	-- A name from a row of a build older than the data: the switch is gone, and the press does nothing, as
	-- a press on an action gone does (Overview.Press).
	PickSwitch = DebindUI.Store.Intent(function(model, command)
		local name = command.name;
		if (type(name) ~= "string") then
			error("DebindUI: PickSwitch with " .. tostring(name) .. ", which is no name", 0);
		end
		if (model.state.switches.selected == name or DebindUI.Core.ResolveSwitchDefinition(name) == nil) then
			return;
		end
		Switches.Pick(model, name);
	end),
	-- The strip over the right column. The same face again writes nothing, so a draw that put the tab on
	-- the strip (which does not send this) and a press on the face already shown are alike.
	PickDetailTab = DebindUI.Store.Intent(function(model, command)
		if (not IsDetailTab(command.tab)) then
			error("DebindUI: PickDetailTab with " .. tostring(command.tab) .. ", which is no face of the right column", 0);
		end
		model.state.switches.detailTab = command.tab;
	end),
	-- A place of the Where Used list: the window goes to the Overview panel (by the panel's rules, which close
	-- what stands over the other one), the layer list to the layer the action is in now, and the action
	-- becomes the pick and is shown. The layer is asked of the layers at this moment and not taken from the
	-- place, which was drawn a flush ago: an action that has left them all is gone, and a press on it does
	-- nothing, as a press on a row that is gone does (Overview.Press).
	--
	-- The reader asked to see this one action, so a search or a filter that keeps it off the list is cleared.
	-- Here and not in Overview.PickActions: the key assign window's way through it keeps the narrowing even
	-- when that hides the row (owner).
	GoToAction = DebindUI.Store.Intent(function(model, command)
		local action = command.action;
		if (type(action) ~= "table") then
			error("DebindUI: GoToAction with " .. tostring(action) .. ", which is no action", 0);
		end
		local layerID = DebindUI.Core.FindLayerID(action);
		if (layerID == nil) then
			return;
		end
		DebindUI.Window.SelectPanel(model, "overview");
		Overview.SetLayer(model.state.overview, layerID);
		if (not DebindUI.ItemList.Contains(model.lists.layerList(model), action)) then
			Overview.ClearNarrowing(model.state.overview);
		end
		Overview.PickActions(model, { action }, "layerList");
	end),
	AskNewSwitch = DebindUI.Store.Intent(function(model)
		DebindUI.StaticPopup.Ask(model, "newSwitch");
	end),
	-- The name of a switch the data lost asks nothing, as a press on one does nothing (PickSwitch).
	AskRenameSwitch = DebindUI.Store.Intent(function(model, command)
		local name = NameOfCommand(command);
		if (DebindUI.Core.ResolveSwitchDefinition(name) ~= nil) then
			DebindUI.StaticPopup.Ask(model, "renameSwitch", { switch = { name = name } });
		end
	end),
	AskDeleteSwitch = DebindUI.Store.Intent(function(model, command)
		local name = NameOfCommand(command);
		if (DebindUI.Core.ResolveSwitchDefinition(name) ~= nil) then
			DebindUI.StaticPopup.Ask(model, "deleteSwitch", { switch = DeleteQuestion(name) });
		end
	end),
	-- The pick of the merge list, asked about before it is written. The request is spent whatever becomes of
	-- it, and a merge the core would refuse by now (a switch gone, or a target whose expression came to use
	-- `name`) asks nothing.
	AskMergeSwitch = DebindUI.Store.Intent(function(model, command)
		local Core = DebindUI.Core;
		local name = NameOfCommand(command);
		local into = command.into;
		if (type(into) ~= "string") then
			error("DebindUI: AskMergeSwitch into " .. tostring(into) .. ", which is no name", 0);
		end
		Switches.CloseMergeRequest(model);
		if (Core.GetMergeRefusal(name, into) == nil) then
			-- Counted here and carried in the question: the count walks every action of the account.
			local opposites, oppositeSwitches = Core.CountMergeOpposites(name, into);
			DebindUI.StaticPopup.Ask(model, "mergeSwitch",
				{ switch = { name = name, into = into, opposites = opposites, oppositeSwitches = oppositeSwitches } });
		end
	end),
	-- The value the row drew is the one the core flips (Core.ToggleSwitchByHand reads it), so a name the
	-- data lost is the core's to leave alone. Whether the switch is worked by hand is not asked: only a
	-- row of such a switch has the button, and a key turns a computed one just the same.
	ToggleSwitch = DebindUI.Store.Intent(function(_, command)
		local name = command.name;
		if (type(name) ~= "string") then
			error("DebindUI: ToggleSwitch with " .. tostring(name) .. ", which is no name", 0);
		end
		DebindUI.Core.ToggleSwitchByHand(name);
	end),
	-- Reading another layer: writes nothing. Only a layer with a row is read, and only on the switch the
	-- control was drawn for.
	PickSwitchLayer = DebindUI.Store.Intent(function(model, command)
		local name, layer = TargetOfCommand(command);
		local node = model.state.switches;
		if (node.selected == name and Switches.AnswerAt(name, layer) ~= nil) then
			node.layer = layer;
		end
	end),
	-- The mode is written with the resetValue the row has: the starting value outlives a move to another
	-- answer. A row that has gone is not made again by a control drawn before it went.
	SetSwitchMode = DebindUI.Store.Intent(function(_, command)
		local name, layer = TargetOfCommand(command);
		local isMode = false;
		for _, mode in pairs(DebindUI.Core.Constants.SWITCH_MODES) do
			isMode = isMode or mode == command.mode;
		end
		if (not isMode) then
			error("DebindUI: SetSwitchMode with " .. tostring(command.mode) .. ", which is no mode", 0);
		end
		local mode, resetValue = Switches.AnswerAt(name, layer);
		if (mode ~= nil) then
			DebindUI.Core.SetSwitchAnswer(name, (LayerKey(layer)), command.mode, resetValue);
		end
	end),
	-- The control is lit only for a hand-worked row, so a press that finds the row on another answer was
	-- drawn before the row moved, and writing the mode back to manual would undo the move.
	SetSwitchStart = DebindUI.Store.Intent(function(_, command)
		local name, layer = TargetOfCommand(command);
		local resetValue = DebindUI.SwitchResetValue(command.start);
		local manual = DebindUI.Core.Constants.SWITCH_MODES.MANUAL;
		if (Switches.AnswerAt(name, layer) == manual) then
			DebindUI.Core.SetSwitchAnswer(name, (LayerKey(layer)), manual, resetValue);
		end
	end),
	-- The submenu of layers without a row: the row is made as a layer starts (the default mode, no starting
	-- value) and read at once. A row that stands already is left as it is and only read.
	CreateSwitchOverride = DebindUI.Store.Intent(function(model, command)
		local name, layer = TargetOfCommand(command);
		local key, named = LayerKey(layer);
		if (key == nil or not named) then
			error("DebindUI: CreateSwitchOverride at layer " .. tostring(layer) .. ", which has no row to make", 0);
		end
		local Core = DebindUI.Core;
		if (Switches.AnswerAt(name, layer) == nil and not Core.SetSwitchAnswer(name, key, Core.SWITCH_DEFAULT_MODE, nil)) then
			return;
		end
		local node = model.state.switches;
		if (node.selected == name) then
			node.layer = layer;
		end
	end),
	-- A row that has gone, or a switch, asks nothing.
	AskRemoveSwitchOverride = DebindUI.Store.Intent(function(model, command)
		local name, layer = TargetOfCommand(command);
		if (layer == ROOT_LAYER_ID) then
			error("DebindUI: AskRemoveSwitchOverride at the root, which has no row to take away", 0);
		end
		if (Switches.AnswerAt(name, layer) ~= nil) then
			DebindUI.StaticPopup.Ask(model, "removeSwitchOverride", { switch = { name = name, layer = layer } });
		end
	end),
	-- The expression box lost the focus (the reader moved on, Enter, or the draw let it go before it put
	-- another text in). A fact and not an intent: the client runs it inside the draw that released the
	-- focus. The text is the box's and the target is the one the box was drawn for. The same as stored
	-- writes nothing; the grammar is not checked, the core reads whatever is there. The box is a door, as a received
	-- string is (`SanitizePayload`), and both go by `IsValidSwitchExpression`: what the box stored would otherwise be
	-- dropped from a string made of it. **The letters are this door's alone**, and by them a longer expression the row
	-- holds already can be edited and shortened but not lengthened. Behind the doors the core writes what it is given.
	CommitSwitchExpr = DebindUI.Store.Fact(function(_, command)
		local name, layer = TargetOfCommand(command);
		if (type(command.text) ~= "string") then
			error("DebindUI: CommitSwitchExpr with " .. tostring(command.text) .. ", which is no text", 0);
		end
		local mode, _, stored = Switches.AnswerAt(name, layer);
		local typed = command.text:match("^%s*(.-)%s*$");
		local expr = typed ~= "" and typed or nil;
		local Constants = DebindUI.Core.Constants;
		if (expr ~= nil and (not Constants.IsValidSwitchExpression(expr)
			or Constants.CountSwitchExpressionLetters(expr) > Constants.SwitchExpressionLetterLimit(stored))) then
			return;
		end
		if (mode ~= nil and expr ~= stored) then
			DebindUI.Core.SetSwitchExpression(name, (LayerKey(layer)), expr);
		end
	end),
	CombatChanged = DebindUI.Store.Fact(function(model, command)
		if (type(command.inCombat) ~= "boolean") then
			error("DebindUI: CombatChanged with " .. tostring(command.inCombat) .. ", which is no answer", 0);
		end
		model.state.switches.inCombat = command.inCombat;
	end),
};
