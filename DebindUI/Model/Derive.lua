local _, DebindUI = ...;

local DEBUG = DebindUI.Core.Constants.DEBUG;

-- What is worked out from the state is never kept in it. A derive function builds its value when it is
-- pulled, by a frame drawing or a handler running, so nothing is built while no frame that reads it is
-- shown, and the store knows nothing of it.
local Derive = {};
DebindUI.Derive = Derive;

-- Counted, because an input that reads nil leaves # undefined in Lua 5.1.
local function PackInputs(...)
	return { n = select("#", ...), ... };
end

local function SameInputs(a, b)
	if (a.n ~= b.n) then
		return false;
	end
	for i = 1, a.n do
		if (a[i] ~= b[i]) then
			return false;
		end
	end
	return true;
end

-- The first place two builds differ, as a path, or nil. One table that is in both is the same, whatever
-- it holds: ItemList.Build hands back the previous build's elementData for an item that stays.
local function Difference(a, b, path)
	if (a == b) then
		return nil;
	end
	if (type(a) ~= "table" or type(b) ~= "table") then
		return path;
	end
	for key, value in pairs(a) do
		local found = Difference(value, b[key], path .. "." .. tostring(key));
		if (found) then
			return found;
		end
	end
	for key in pairs(b) do
		if (a[key] == nil) then
			return path .. "." .. tostring(key);
		end
	end
	return nil;
end

-- source = { name = string, inputs = function(model) return ... end, build = function(model, previous) ... end }:
-- inputs answers every value build reads, and build runs only when one of them differs from those the
-- value held was built from; otherwise the same table comes back, so a reader tells a new build by its
-- identity. build is handed the value it replaces (ItemList.Build keeps its elementData). The value is
-- plain tables and plain values: the check below compares by value, so a function in it differs from
-- its own rebuild, and a table that holds itself never finishes. Whatever is
-- worked out stands on the profile, so the profile input is put in here rather than left to each
-- source: one that forgot it would keep a deleted action drawn and picked. What it holds is one
-- model's, so a model makes its own (DebindUI.NewModel).
--
-- rendering is the caller's word that it is drawing, after every handler of the flush has run. Only then
-- does DEBUG build again when the value is kept, handing the kept value on as `previous`, and raise if
-- the second build differs: an input was left out of `inputs`, in the state or the core, and the draw
-- would show a build that is out of date. Every move of the core reaches the model as a command queued
-- in the call that made it (a profile write ends in ProfileWritten, which announces it), and a draw
-- comes after every queued command has run. So a stale kept build here is a move that
-- went unannounced or an input that is missing, and either is a defect, never a transient. The second
-- build is thrown away. A handler is not checked: with
-- [PressRow, ProfileChanged] queued the profile has moved while its counter waits behind the press, and
-- a build kept across that is allowed (the press looks its row up in it).
function Derive.New(source)
	if (type(source.name) ~= "string") then
		error("DebindUI: a derive function needs a name to be told by in an error", 2);
	end
	local from, value;
	-- `profile = false` is for a source that reads nothing of the profile: the catalog's entries are the
	-- client's spells, macros and mounts, and building them again on every write the reader makes (adding
	-- from the catalog is one) would cost thousands of client calls for the same answer.
	local readsProfile = source.profile ~= false;
	return function(model, rendering)
		local inputs = PackInputs(readsProfile and model.state.inputs.profile or nil, source.inputs(model));
		if (not (from and SameInputs(from, inputs))) then
			value = source.build(model, value);
			from = inputs;
		elseif (DEBUG and rendering) then
			local found = Difference(value, source.build(model, value), "value");
			if (found) then
				error("DebindUI: " .. source.name .. " was kept for inputs that did not move, but building it again"
					.. " gives something else at " .. found .. ": something it reads is missing from its inputs, or a move"
					.. " of the state or the core did not reach the model as a command", 2);
			end
		end
		return value;
	end;
end
