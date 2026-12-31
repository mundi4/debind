local _, DebindUI = ...;

local Store = {};
DebindUI.Store = Store;

local DEBUG = DebindUI.Core.Constants.DEBUG;

local INTENT, FACT = {}, {};

-- A handler is one of these two, written beside it once: whether its command is something our own UI
-- means to happen, or a fact from outside the window. Whether a command arriving during the render is
-- a defect depends on which it is (Dispatch), and the type knows that, not whoever sends it.
function Store.Intent(run)
	return { kind = INTENT, run = run };
end

function Store.Fact(run)
	return { kind = FACT, run = run };
end

-- model.state is a State; handlers get the whole model. A handler without a kind is an error here
-- rather than a default, so none goes the wrong way by being left out.
function Store.New(handlers, model)
	for name, handler in pairs(handlers) do
		if (type(handler) ~= "table" or (handler.kind ~= INTENT and handler.kind ~= FACT)) then
			error("DebindUI: the handler for " .. tostring(name) .. " is neither Store.Intent nor Store.Fact", 2);
		end
	end
	if (type(model.allows) ~= "function") then
		error("DebindUI: a model has to say which intents its state lets through (model.allows)", 2);
	end
	return setmetatable({
		handlers = handlers,
		model = model,
		queue = {},
		-- "handlers" or "render" while a flush runs, nil between flushes. A failure leaves it where the
		-- flush stopped.
		phase = nil,
		-- In the order they subscribed, and by subscriber. One let go stays in the list, passed over,
		-- until the next draw step drops it. That is at most one per frame: a frame lets go again only
		-- after it subscribes again, which sets undrawn, so the next flush runs a draw step.
		subscribers = {},
		subscribed = {},
		-- A subscriber not drawn yet: one subscribed outside a flush is drawn by the next, with nothing sent.
		undrawn = false,
	}, { __index = Store });
end

-- An intent the state does not let through is dropped where it would run, so the state it is asked of is the
-- one it would have changed. A fact reports what has happened and is not asked.
local function Run(self, command)
	local handler = self.handlers[command.type];
	if (not handler) then
		error("DebindUI: no handler for " .. tostring(command.type), 0);
	end
	if (handler.kind == INTENT and not self.model.allows(self.model, command)) then
		return;
	end
	handler.run(self.model, command);
end

-- A failure is a defect and is raised where it happened; nothing here catches it to carry on. The one
-- exception is DEBUG, where every command has waited in the queue off its sender's stack: its error is
-- caught only to add where it failed and where it was sent from, and raised again. Raised plainly, it
-- would show the stack of the rethrow instead of the failing code's.
local function RunEntry(self, entry)
	if (not entry.sentFrom) then
		Run(self, entry.command);
		return;
	end
	local ok, err = xpcall(function()
		Run(self, entry.command);
	end, function(err)
		return tostring(err) .. "\n" .. debugstack(2);
	end);
	if (not ok) then
		error(err .. "\nSent from:\n" .. entry.sentFrom, 0);
	end
end

-- Named among Subscribe's nodes for the state as a whole, whose revision moves with any node's.
Store.WHOLE = setmetatable({}, { __tostring = function() return "Store.WHOLE"; end });

local function Node(self, name)
	if (name == Store.WHOLE) then
		return self.model.state;
	end
	return self.model.state[name];
end

-- The revisions are taken before the draw, which cannot move them: nothing commits while it runs.
local function Draw(self, subscription)
	local drawn = subscription.drawn or {};
	for i, name in ipairs(subscription.nodes) do
		drawn[i] = Node(self, name):Revision();
	end
	subscription.drawn = drawn;
	subscription.render(self.model);
end

local function Moved(self, subscription)
	local drawn = subscription.drawn;
	if (not drawn) then
		return true;
	end
	for i, name in ipairs(subscription.nodes) do
		if (Node(self, name):Revision() ~= drawn[i]) then
			return true;
		end
	end
	return false;
end

local function Subscribed(self, subscription)
	return self.subscribed[subscription.subscriber] == subscription;
end

-- The model moves only in a handler, and nothing commits but the flush's one Commit. A write made
-- anywhere else waits uncommitted: it is read at once and moves no revision, so nobody draws it until
-- something unrelated commits. Looked at before the flush's own work, for a write made between
-- flushes, and after each draw, for one made in it.
local function RaiseUncommitted(self, where)
	local path = self.model.state:Uncommitted();
	if (path) then
		error("DebindUI: state." .. path .. " was written " .. where .. ", where the model does not move", 0);
	end
end

-- Every queued command, those the handlers cause included, then one Commit, then a draw for each
-- subscriber not drawn yet or that a node it reads moved for. A failure stops the store there. The
-- tick calls this every frame (Frames/Tick.lua), so a frame nothing was sent in and nothing subscribed
-- in returns here.
--
-- The list is walked to its end as it grows. A draw that hides a frame lets go of it before it is
-- reached (its OnHide), and one let go is passed over. A frame a draw shows subscribes in its OnShow
-- and is drawn further down the same walk.
function Store:Flush()
	if (DEBUG) then
		RaiseUncommitted(self, "between flushes");
	end
	if (not (self.queue[1] or self.undrawn)) then
		return;
	end
	if (self.queue[1]) then
		self.phase = "handlers";
		local queue, i = self.queue, 1;
		while (queue[i]) do
			RunEntry(self, queue[i]);
			i = i + 1;
		end
		self.queue = {};
	end
	if (self.model.state:Commit() or self.undrawn) then
		self.phase = "render";
		local subscriptions, i = self.subscribers, 1;
		while (subscriptions[i]) do
			local subscription = subscriptions[i];
			if (Subscribed(self, subscription) and Moved(self, subscription)) then
				Draw(self, subscription);
				if (DEBUG) then
					RaiseUncommitted(self, "in a draw");
				end
			end
			i = i + 1;
		end
		local kept = {};
		for _, subscription in ipairs(subscriptions) do
			if (Subscribed(self, subscription)) then
				kept[#kept + 1] = subscription;
			end
		end
		self.subscribers = kept;
		self.undrawn = false;
	end
	self.phase = nil;
end

-- nodes names the fields of model.state, each a fixed child, or Store.WHOLE, that render reads: it is
-- called again only when one of them has moved. Nothing is drawn here; the flush draws it, the one running if this
-- comes inside its draw step, the next one otherwise. A frame subscribes in its OnShow, which the client
-- calls and guards: an error raised there is handed to the error handler and the Show that caused it
-- carries on (measured 2026-10-20), so a draw failing inside it would leave the flush running instead
-- of stopping the store. A subscriber is subscribed once at a time, so that one OnHide lets it go. No
-- draw may count on another having run first: which runs first is the order the frames were shown in.
-- A parent shows and hides its children and leaves what they draw to them.
--
-- **The client runs a child's OnShow and OnHide inside the parent's Show and Hide** (measured 2026-10-20 on
-- 12.1.5, 70448), so a panel the window's draw shows is subscribed before that draw returns and drawn in the
-- same step. A parent that shows itself again in its own OnHide leaves the child's OnHide and OnShow
-- alternating and ending shown, never two of one kind in a row, which is what the two errors here rest on.
--
-- The errors here and in Unsubscribe are raised before anything is changed, so the client guarding
-- OnShow and OnHide leaves the store as it was, and the error handler shows the first one.
function Store:Subscribe(subscriber, nodes, render)
	if (self.subscribed[subscriber]) then
		error("DebindUI: subscribed twice", 2);
	end
	local subscription = { subscriber = subscriber, nodes = nodes, render = render };
	self.subscribed[subscriber] = subscription;
	self.subscribers[#self.subscribers + 1] = subscription;
	self.undrawn = true;
end

function Store:Unsubscribe(subscriber)
	if (not self.subscribed[subscriber]) then
		error("DebindUI: let go of a subscriber that is not subscribed", 2);
	end
	self.subscribed[subscriber] = nil;
end

-- Queued in the order it comes, a command of the same type already waiting included: folded, a fact
-- would run ahead of the intents that came between, and a press after a walk change would miss the
-- ForgetGone of the second. During the draw step an intent raises where it was sent: people do not act
-- while our Lua runs, so it is a frame echoing what the draw applied, and the model holds still while it
-- is drawn. Every draw runs in the draw step (Subscribe). A derive function runs where it is pulled, a
-- draw or a handler, and sends nothing: a build reads the state and the core and touches no frame,
-- which is where an intent comes from. A fact is queued for the next flush: the draw's own calls can
-- cause one (a client event or a core signal comes inside the call that raised it), and the
-- model still moves only in its handler. A type with no handler has no kind; it is queued and raises
-- "no handler" in the flush, so a fact's sender is never stopped where it sends. A failure leaves the
-- phase set, so the error says so too.
function Store:Dispatch(command)
	local handler = self.handlers[command.type];
	if (handler and handler.kind == INTENT and self.phase == "render") then
		error("DebindUI: " .. tostring(command.type)
			.. " was raised during the render, or after the store stopped on a failure in it", 2);
	end
	local queue = self.queue;
	queue[#queue + 1] = {
		command = command,
		sentFrom = DEBUG and debugstack(2) or nil,
	};
end
