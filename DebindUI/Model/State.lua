local _, DebindUI = ...;

-- Declared fields behind an empty proxy, so every write reaches __newindex. Writes wait in `next`
-- until the store's Commit merges them and records which fields changed. A fixed child is a State of
-- its own, a set child holds keys no declaration can name (action tables), and any other table is a
-- value, replaced whole and never edited in place.
local State = {};
DebindUI.State = State;

local NONE = setmetatable({}, { __tostring = function() return "State.NONE"; end });
State.NONE = NONE;

local FIXED = {};
local SET = {};

function State.Fixed(declaration)
	return { [FIXED] = declaration };
end

function State.Set()
	return { [SET] = true };
end

local REMOVED = {};

-- The root keeps where the first write since its last Commit landed, for the store to look at
-- (Methods:Uncommitted).
local function Wrote(root, path)
	if (root.uncommitted == nil) then
		root.uncommitted = path;
	end
end

local sets = setmetatable({}, { __mode = "k" });
local SetMethods = {};
local SetMeta = {
	__index = SetMethods,
	__newindex = function()
		error("State: a set is written through Add, Remove and Clear", 2);
	end,
};

local function NewSet(root, path)
	local proxy = setmetatable({}, SetMeta);
	sets[proxy] = { current = {}, next = {}, changed = false, root = root, path = path };
	return proxy;
end

function SetMethods:Has(key)
	local inner = sets[self];
	local pending = inner.next[key];
	if (pending ~= nil) then
		return pending == true;
	end
	return inner.current[key] == true;
end

function SetMethods:Add(key)
	if (self:Has(key)) then
		return;
	end
	local inner = sets[self];
	inner.next[key] = (not inner.current[key]) or nil;
	Wrote(inner.root, inner.path);
end

function SetMethods:Remove(key)
	if (not self:Has(key)) then
		return;
	end
	local inner = sets[self];
	inner.next[key] = inner.current[key] and REMOVED or nil;
	Wrote(inner.root, inner.path);
end

-- Whether no key reads as held, writes since the last Commit included.
function SetMethods:IsEmpty()
	return self:Enumerate()() == nil;
end

function SetMethods:Clear()
	if (self:IsEmpty()) then
		return;
	end
	local inner = sets[self];
	for key in pairs(inner.next) do
		inner.next[key] = nil;
	end
	for key in pairs(inner.current) do
		inner.next[key] = REMOVED;
	end
	Wrote(inner.root, inner.path);
end

-- The keys as they read now, writes since the last Commit included. Writing to the set while
-- walking it is not supported.
function SetMethods:Enumerate()
	local inner = sets[self];
	local current, pending = inner.current, inner.next;
	local key, inCurrent = nil, true;
	return function()
		while (inCurrent) do
			key = next(current, key);
			if (key == nil) then
				inCurrent = false;
			elseif (pending[key] ~= REMOVED) then
				return key;
			end
		end
		repeat
			key = next(pending, key);
		until (key == nil or pending[key] == true);
		return key;
	end;
end

function SetMethods:Commit()
	local inner = sets[self];
	local current, any = inner.current, false;
	for key, pending in pairs(inner.next) do
		if (pending == true) then
			current[key] = true;
		else
			current[key] = nil;
		end
		any = true;
		inner.next[key] = nil;
	end
	inner.changed = any;
	return any;
end

function SetMethods:Changed()
	return sets[self].changed;
end

local inners = setmetatable({}, { __mode = "k" });
local Methods = {};
local Meta = {};

function Meta.__index(proxy, key)
	local method = Methods[key];
	if (method) then
		return method;
	end
	local inner = inners[proxy];
	if (not inner.declared[key]) then
		error("State: no field " .. tostring(key), 2);
	end
	local child = inner.children[key];
	if (child) then
		return child;
	end
	local value = inner.next[key];
	if (value == nil) then
		value = inner.current[key];
	end
	if (value == NONE) then
		return nil;
	end
	return value;
end

function Meta.__newindex(proxy, key, value)
	local inner = inners[proxy];
	if (not inner.declared[key]) then
		error("State: no field " .. tostring(key), 2);
	end
	if (inner.children[key]) then
		error("State: " .. tostring(key) .. " is a child and cannot be replaced; write through it", 2);
	end
	if (value == nil) then
		value = NONE;
	end
	inner.next[key] = value;
	Wrote(inner.root, inner.path .. tostring(key));
end

-- path is the node's place under the root, ending in a dot when it is not the root.
local function NewNode(declaration, root, path)
	local inner = { declared = {}, names = {}, current = {}, next = {}, changed = {}, children = {}, revision = 0, path = path };
	inner.root = root or inner;
	for name, default in pairs(declaration) do
		if (Methods[name]) then
			error("State: field " .. tostring(name) .. " is a method name", 3);
		end
		inner.declared[name] = true;
		inner.names[#inner.names + 1] = name;
		if (type(default) == "table" and default[FIXED]) then
			inner.children[name] = NewNode(default[FIXED], inner.root, path .. name .. ".");
		elseif (type(default) == "table" and default[SET]) then
			inner.children[name] = NewSet(inner.root, path .. name);
		else
			inner.current[name] = default;
		end
	end
	table.sort(inner.names);
	local proxy = setmetatable({}, Meta);
	inners[proxy] = inner;
	return proxy;
end

function State.New(declaration)
	return NewNode(declaration, nil, "");
end

-- Where the first write since the root's last Commit landed ("overview.layer"), or nil. A child
-- answers for its root, since one Commit at the root is what takes every write in.
function Methods:Uncommitted()
	return inners[self].root.uncommitted;
end

-- Answers whether anything changed, here or in a fixed child.
function Methods:Commit()
	local inner = inners[self];
	local changed, current = inner.changed, inner.current;
	for name in pairs(changed) do
		changed[name] = nil;
	end
	local any = false;
	for name, value in pairs(inner.next) do
		if (current[name] ~= value) then
			current[name] = value;
			changed[name] = true;
			any = true;
		end
		inner.next[name] = nil;
	end
	for name, child in pairs(inner.children) do
		if (child:Commit()) then
			changed[name] = true;
			any = true;
		end
	end
	if (any) then
		inner.revision = inner.revision + 1;
	end
	if (inner.root == inner) then
		inner.uncommitted = nil;
	end
	return any;
end

-- Moves with every Commit that changed something here or in a child. The store calls a subscriber
-- again only when a node it reads has moved (Store:Subscribe).
function Methods:Revision()
	return inners[self].revision;
end

-- Whether the last Commit changed this field, or with no name anything at all.
function Methods:Changed(name)
	local changed = inners[self].changed;
	if (name == nil) then
		return next(changed) ~= nil;
	end
	return changed[name] == true;
end

function Methods:Enumerate()
	local names, i = inners[self].names, 0;
	return function()
		i = i + 1;
		local name = names[i];
		if (name ~= nil) then
			return name, self[name];
		end
	end;
end
