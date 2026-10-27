local _, DebindUI = ...;

-- What every screen reads off an action or a layer to decide how to draw it. Hung straight off DebindUI
-- so that a function can move without a caller changing.

-- What a search box compares with: trimmed and lower-cased, so that a space typed after the word moves nothing.
-- Done here and not by the box: Model/ reads no client global (tools/check-model.js).
function DebindUI.NormalizeSearch(text)
	if (text == nil) then
		return "";
	end
	return (text:match("^%s*(.-)%s*$"):lower());
end

-- A layer's spec (GetLayerScope) names a specialization other than the one the character is in: every
-- one in the initial specialization, which has no layer (CharacterSpecLayers). A class layer's is 0 and
-- the general layer's nil.
function DebindUI.IsSpecOffSpec(spec)
	if (spec == nil or spec == 0) then
		return false;
	end
	local _, current = DebindUI.Core.CharacterSpecLayers();
	return spec ~= current;
end

-- Retail's classes camelot lacks, by the L key of the name retail gives each: that client has no name for them.
local OTHER_CLASS_NAMES = {
	DEATHKNIGHT = "CLASS_NAME_DEATHKNIGHT",
	MONK = "CLASS_NAME_MONK",
	DEMONHUNTER = "CLASS_NAME_DEMONHUNTER",
	EVOKER = "CLASS_NAME_EVOKER",
};

-- What a class key is called: the client's name, else retail's in our locale, else the words for a class nobody has
-- a name for (owner, `importing-switches-row-by-row.md` 2-4). **Never the key**, which a string or the saved data
-- filed the class under and which drawn could be markup. The table above is looked up rather than L by a key built
-- of the class: L answers a key it lacks with the key itself.
function DebindUI.ClassName(class)
	local L = DebindUI.Core.L;
	local name = DebindUI.Core.Constants.CLASS_NAMES[class];
	if (name ~= nil) then
		return name;
	end
	local key = OTHER_CLASS_NAMES[class];
	return L[key or "STORAGE_PREVIEW_UNKNOWN_CLASS"];
end

-- Takes the layer's ID where the caller has no spec at hand; a caller that has one asks IsSpecOffSpec,
-- since GetLayerScope is a call per layer.
function DebindUI.IsLayerOffSpec(layerID)
	local _, spec = DebindUI.Core.GetLayerScope(layerID);
	return DebindUI.IsSpecOffSpec(spec);
end

-- Whether the reader set a condition on the action, in the stored shape (a copy, or a payload's action).
-- Not the emptiness of `conditions`: a unit row switched off is stored with its axes remembered, which
-- is no condition (UnitConditionForBinding answers nil for it). Nor the binding's conditions, which the
-- rebuild folds (an Ignored Switch is left out) and adds to (known, for skipWhenUnusable).
--
-- Every other key is a condition by being there: storage keeps no value on one that says nothing (a
-- mask of 0 and an empty `specs` say "nothing picked", `known = false` and an empty `talents` are
-- dropped by SanitizeAction, and the write refuses a copy the sanitize would change). Only `units`
-- has a state that is stored and is not a condition, so only it is looked into.
function DebindUI.HasStoredCondition(action)
	local conditions = action.conditions;
	if (conditions == nil) then
		return false;
	end
	for key, value in pairs(conditions) do
		if (key ~= "units") then
			return true;
		end
		for _, row in pairs(value) do
			if (DebindUI.Core.UnitConditionForBinding(row) ~= nil) then
				return true;
			end
		end
	end
	return false;
end

-- Whether the action takes no part in what its key does for this character: no key, an arrival the
-- reader has not taken, or a layer of a specialization not being played (offSpec, which the caller has
-- from IsSpecOffSpec). A condition on the action is no part of it: the reader set it like any other.
function DebindUI.IsActionInactive(action, offSpec)
	return action.key == nil or action.arrivalID ~= nil or offSpec == true;
end

-- The actions that arrived (an import waiting to be taken), in the order given.
function DebindUI.ArrivalsOf(actions)
	local arrivals = {};
	for i = 1, #actions do
		if (actions[i].arrivalID ~= nil) then
			arrivals[#arrivals + 1] = actions[i];
		end
	end
	return arrivals;
end

function DebindUI.AnyHasKey(actions)
	for i = 1, #actions do
		if (actions[i].key ~= nil) then
			return true;
		end
	end
	return false;
end

-- The actions in a (key, arrivalID) group with another of `actions`, the whole group or part of it. Taking
-- the key off leaves them as separate actions with no key, and nothing records that they went together; one
-- alone was never together with anything. The group is the one the key list names a heading by.
function DebindUI.ScatteredByUnbinding(actions)
	local sizes = {};
	for i = 1, #actions do
		if (actions[i].key ~= nil) then
			local id = DebindUI.Overview.KeyGroupID(actions[i]);
			sizes[id] = (sizes[id] or 0) + 1;
		end
	end
	local scattered = {};
	for i = 1, #actions do
		if (actions[i].key ~= nil and sizes[DebindUI.Overview.KeyGroupID(actions[i])] >= 2) then
			scattered[#scattered + 1] = actions[i];
		end
	end
	return scattered;
end

-- A value in one of the copy's tables (`conditions`, `casting`) in the stored shape: nil leaves nothing
-- behind, and the table goes with its last value. The core refuses a copy the sanitize would still change.
function DebindUI.WriteIn(copy, field, key, value)
	if (value == nil) then
		local held = copy[field];
		if (held) then
			held[key] = nil;
			if (next(held) == nil) then
				copy[field] = nil;
			end
		end
		return;
	end
	copy[field] = copy[field] or {};
	copy[field][key] = value;
end

function DebindUI.WriteCondition(copy, key, value)
	DebindUI.WriteIn(copy, "conditions", key, value);
end

-- Puts a new entry on each copy, as one write: `entryOf(copy)` is the type and the value it ends with. The
-- name and the icon are not in it, so they are written nil: `NameAndIconForAction` draws the name from the
-- type and the value, and one stored on an action that came in from a shared string would go on saying the
-- old switch after the switch moved.
function DebindUI.ReplaceEntries(copies, entryOf)
	local items = {};
	for i = 1, #copies do
		items[i] = { copy = copies[i], entry = entryOf(copies[i]) };
	end
	return DebindUI.Core.ReplaceActions(items);
end

-- The entry that names another switch and keeps the verb each action has.
function DebindUI.WithSwitch(name)
	return function(copy)
		return { type = copy.type, value = name };
	end;
end

-- Which of the three starting values a hand-worked switch's resetValue is. "remember" is an answer and not
-- an absence: it is nil in the stored row, "come back the way this character left it".
function DebindUI.SwitchStartKey(resetValue)
	if (resetValue == true) then
		return "on";
	elseif (resetValue == false) then
		return "off";
	end
	return "remember";
end

-- The resetValue a starting value is stored as: the other way of SwitchStartKey.
function DebindUI.SwitchResetValue(startKey)
	if (startKey == "on") then
		return true;
	elseif (startKey == "off") then
		return false;
	elseif (startKey == "remember") then
		return nil;
	end
	error("DebindUI: " .. tostring(startKey) .. " is no starting value of a switch", 2);
end
