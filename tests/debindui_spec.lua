-- The new window's model (`DebindUI/Model/`): the store and the tick that runs it, the window's open
-- state, the layer list, the key list, and the core signals that reach them, and the subscribers the
-- store draws. The frames are a subscriber that records each view it draws. The tests run the flush
-- themselves where the tick would.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Store = DebindUI.Store;
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");

    local ME = "Player-1-DEBINDUI";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key)
        return { type = Constants.SPELL, value = value, key = key, seq = 1 };
    end

    --- A fresh profile holding `general` in the general layer, the one the layer list opens on.
    local function Load(general)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = general or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end
    Load();

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    --- Whether `set` holds exactly `keys`, no more and no fewer.
    local function SetIs(set, keys)
        local want, n = {}, 0;
        for _, key in ipairs(keys) do
            want[key] = true;
        end
        for key in set:Enumerate() do
            if (not want[key]) then
                return false;
            end
            n = n + 1;
        end
        return n == #keys;
    end

    --- Takes back every callback `Inputs.Start` registered.
    local function StopInputs()
        DebindUI.Inputs.Stop(DebindUI.Core);
    end

    --- Runs `fn` with `store` started on the core's signals, as Main.lua starts it, and takes the
    --- callbacks back after. A handler is not handed the store, so what reaches the store while one
    --- runs is a signal the handler caused through the core.
    local function WithInputs(store, fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        StopInputs();
        if (not ok) then
            error(err, 0);
        end
    end

    --- Puts `action` at the end of a layer and ends the write as an edit does, which announces it.
    --- Answers the copy of the action, the table the window holds it as.
    local function Write(layerID, action)
        DebindPrivate.GetProfileLayer(layerID):Insert(action);
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
        return DebindPrivate.CopyOfAction(action);
    end

    --- The copies of a layer's actions as the window is handed them.
    local function Copies(layerID)
        return DebindUI.Core.CopiesOfLayer(layerID);
    end

    local function Items(built)
        local out = {};
        for i, elementData in ipairs(built.elements) do
            out[i] = elementData.item;
        end
        return out;
    end

    --- Dispatches `command` and runs the flush the tick would run next.
    local function Send(store, command)
        store:Dispatch(command);
        store:Flush();
    end

    --- `Send`, answering the error that reached its caller, or nil when none did.
    local function Raised(store, command)
        local ok, err = pcall(Send, store, command);
        if (ok) then
            return nil;
        end
        return tostring(err);
    end

    local Views = DebindUI.Views;

    --- What the window, its layer tabs and its two lists draw, in one table. The panels show only while
    --- the window is open, so their views are pulled only then, and with them every list build:
    --- `overview` is nil while the window is closed.
    local function ViewOf(model)
        local view = { window = Views.Window.View(model) };
        if (model.state.window.open) then
            view.overview = {
                layerTabs = Views.LayerTabs.View(model),
                layerList = Views.LayerList.View(model),
                keyList = Views.KeyList.View(model),
            };
        end
        return view;
    end

    --- A store with one subscriber standing for the window and all its panels at once, which keeps the
    --- view each flush draws and runs `onRender` inside that render the way a frame's own script would.
    --- The first draw a subscriber gets is run here, before anything is sent, and not kept: what these
    --- tests count is what a command's flush draws.
    local function NewRecordedStore(onRender)
        local store = DebindUI.NewStore();
        local views, recording = {}, false;
        local nodes = {};
        for _, view in ipairs({ Views.Window, Views.LayerTabs, Views.LayerList, Views.KeyList }) do
            for _, name in ipairs(view.nodes) do
                nodes[#nodes + 1] = name;
            end
        end
        store:Subscribe(views, nodes, function(model)
            if (recording) then
                local view = ViewOf(model);
                views[#views + 1] = view;
                if (onRender) then
                    onRender(store, view);
                end
            end
        end);
        store:Flush();
        recording = true;
        return store, views;
    end

    test("a toggle opens the window and draws it once", function()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        check(#views == 1, "renders: " .. #views);
        check(views[1].window.shown == true, "shown after one toggle");
    end);

    test("a second toggle closes it", function()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        Send(store, { type = "ToggleWindow" });
        check(#views == 2, "renders: " .. #views);
        check(views[2].window.shown == false, "hidden after two toggles");
    end);

    test("the close button closes it", function()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        Send(store, { type = "CloseWindow" });
        check(views[#views].window.shown == false, "hidden after CloseWindow");
    end);

    test("a command that changes nothing is not drawn again", function()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        Send(store, { type = "CloseWindow" });
        check(#views == 2, "the open and the close were not drawn: " .. #views);
        Send(store, { type = "CloseWindow" });
        check(#views == 2, "drawn again with nothing changed: " .. #views);
    end);

    test("commands wait for the flush, which draws them once", function()
        local store, views = NewRecordedStore();
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "ToggleWindow" });
        check(#views == 0, "drawn before the flush: " .. #views);
        check(store.model.state.window.open == false, "a command ran before the flush");
        store:Flush();
        check(#views == 1, "renders: " .. #views);
        check(views[1].window.shown == true, "not shown after three toggles");
    end);

    --- `f`, a derive function, and a function answering how many values it has handed out that were not
    --- the one before: its builds as a reader tells them (Derive.New). Not a count of calls to the
    --- source's build, which DEBUG also calls to check a value it keeps.
    local function CountingBuilds(f)
        local last, count = nil, 0;
        return function(model, rendering)
            local value = f(model, rendering);
            if (value ~= last) then
                last = value;
                count = count + 1;
            end
            return value;
        end, function() return count; end;
    end

    --- Puts a counting derive function over the real source of `name` in `store`'s model, as
    --- DebindUI.NewModel makes it. Answers how many times it has built.
    local function CountBuilds(store, name)
        local counted, count = CountingBuilds(DebindUI.Derive.New(DebindUI.Overview[name .. "Source"]));
        store.model.lists[name] = counted;
        return count;
    end

    -- The tick calls Flush every frame, so a frame with nothing sent has to cost nothing.
    test("a flush with nothing waiting runs nothing", function()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local rendered = #views;
        local pulls = 0;
        local keyList = store.model.lists.keyList;
        store.model.lists.keyList = function(model)
            pulls = pulls + 1;
            return keyList(model);
        end;
        store:Flush();
        check(pulls == 0, "a list was pulled " .. pulls .. " times with nothing waiting");
        check(#views == rendered, "drawn with nothing waiting");
    end);

    -- Only a frame that is shown pulls a list, and a closed window shows none.
    test("a closed window builds no list, and a profile change while it is closed builds none either", function()
        Load({ Spell(585, "F1") });
        local store = NewRecordedStore();
        local LayerBuilds, KeyBuilds = CountBuilds(store, "layerList"), CountBuilds(store, "keyList");
        WithInputs(store, function()
            Send(store, { type = "CloseWindow" });
            Write(1, Spell(17, "F2"));
            store:Flush();
            check(store.model.state.inputs.profile == 1, "the profile change did not reach the store");
            check(LayerBuilds() == 0 and KeyBuilds() == 0, "built while closed: " .. LayerBuilds() .. " and " .. KeyBuilds());
            Send(store, { type = "ToggleWindow" });
            check(LayerBuilds() == 1 and KeyBuilds() == 1, "opening built " .. LayerBuilds() .. " and " .. KeyBuilds());
        end);
    end);

    -- A failure is a defect: it reaches whoever ran the flush, where it shows with its stack, and the
    -- store salvages nothing after it. A derive function runs inside the draw that pulls it.
    test("a failing handler, derive function or render is raised to the caller of Flush", function()
        --- Dispatched outside the pcall: a failure raised there fails the test rather than passing as
        --- one the flush raised.
        local function RaisedByFlush(store, command)
            store:Dispatch(command);
            local ok, err = pcall(store.Flush, store);
            return not ok and tostring(err) or nil;
        end

        local store = NewRecordedStore();
        store.handlers.Fails = Store.Intent(function()
            error("handler boom", 0);
        end);
        local err = RaisedByFlush(store, { type = "Fails" });
        check(err and err:find("handler boom", 1, true), "handler: " .. tostring(err));

        store = NewRecordedStore();
        store.model.lists.keyList = DebindUI.Derive.New({
            name = "keyList",
            inputs = function() end,
            build = function() error("derive boom", 0); end,
        });
        err = RaisedByFlush(store, { type = "ToggleWindow" });
        check(err and err:find("derive boom", 1, true), "derive function: " .. tostring(err));

        store = NewRecordedStore(function()
            error("render boom", 0);
        end);
        err = RaisedByFlush(store, { type = "ToggleWindow" });
        check(err and err:find("render boom", 1, true), "render: " .. tostring(err));
    end);

    test("the signals a handler causes are drawn once, with the handler's command", function()
        Load();
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local before, profile = #views, store.model.state.inputs.profile;
        store.handlers.WritesTwice = Store.Intent(function()
            Write(1, Spell(585, "F1"));
            Write(1, Spell(17, "F2"));
        end);
        WithInputs(store, function()
            Send(store, { type = "WritesTwice" });
        end);
        check(store.model.state.inputs.profile == profile + 2, "the profile input moved by "
            .. (store.model.state.inputs.profile - profile));
        check(#views == before + 1, "renders: " .. (#views - before));
        check(#Items(views[#views].overview.layerList.built) == 2, "the render came before the writes");
    end);

    -- Caught with pcall where it was raised: in the game the realistic sender is a script the client
    -- calls inside the draw (an EditBox echoing SetText), and whether its error reaches the draw is the
    -- client's to decide. What holds either way is what is checked.
    test("a command raised during the render is an error where it was raised, and never runs", function()
        local raise, ok, err, openInRender = true, nil, nil, nil;
        local store, views = NewRecordedStore(function(s)
            if (raise) then
                raise = false;
                ok, err = pcall(s.Dispatch, s, { type = "CloseWindow" });
                openInRender = s.model.state.window.open;
            end
        end);
        Send(store, { type = "ToggleWindow" });
        check(ok == false, "no error where the command was raised");
        check(tostring(err):find("CloseWindow", 1, true) and tostring(err):find("render", 1, true), "error: " .. tostring(err));
        check(openInRender == true, "the model moved during the render");
        check(store.model.state.window.open == true, "the command ran after the render");
        check(#views == 1, "drawn again: " .. #views);
    end);

    -- The model moves only in a handler. A write made anywhere else is read at once and drawn by nobody
    -- until something unrelated commits it, since only a Commit moves a node's revision. The shipped
    -- pass runs this with DEBUG false, where nothing looks.
    test("a write the store's state takes outside a handler raises with its field, in DEBUG only", function()
        local function Told(err, path)
            return err ~= nil and tostring(err):find("state." .. path, 1, true) ~= nil;
        end
        local function FlushRaised(store)
            local ok, err = pcall(store.Flush, store);
            return not ok and tostring(err) or nil;
        end

        local store = DebindUI.NewStore();
        store.model.state.window.helpPlateWanted = true;
        local err = FlushRaised(store);
        check(Told(err, "window.helpPlateWanted") == Constants.DEBUG,
            "a write between flushes, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. tostring(err));

        store = DebindUI.NewStore();
        store.model.state.overview.selection.set:Add({});
        err = FlushRaised(store);
        check(Told(err, "overview.selection.set") == Constants.DEBUG,
            "a set's write between flushes, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. tostring(err));

        store = NewRecordedStore(function(s)
            s.model.state.window.helpPlateWanted = true;
        end);
        err = Raised(store, { type = "ToggleWindow" });
        check(Told(err, "window.helpPlateWanted") == Constants.DEBUG,
            "a write in the render, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. tostring(err));

        store = NewRecordedStore();
        store.handlers.Writes = Store.Intent(function(model)
            model.state.window.helpPlateWanted = true;
            model.state.overview.selection.set:Add({});
        end);
        err = Raised(store, { type = "Writes" });
        check(err == nil, "a handler's writes raised: " .. tostring(err));
        check(FlushRaised(store) == nil, "a handler's writes were still waiting after its flush");
    end);

    ---------------------------------------------------------------------------
    -- Subscribing (Store:Subscribe)
    ---------------------------------------------------------------------------

    --- A store a flush has run on, its window closed, and a way to subscribe a frame that counts its
    --- draws: Subscriber(nodes, onDraw) answers the frame and its count.
    local function BuiltStore()
        Load();
        local store = DebindUI.NewStore();
        Send(store, { type = "CloseWindow" });
        local function Subscriber(nodes, onDraw)
            local frame = { draws = 0 };
            store:Subscribe(frame, nodes, function(model)
                frame.draws = frame.draws + 1;
                if (onDraw) then
                    onDraw(model);
                end
            end);
            return frame;
        end
        return store, Subscriber;
    end

    test("a frame is not drawn where it subscribes, and the next flush draws it with nothing sent", function()
        local store, Subscriber = BuiltStore();
        local open;
        local frame = Subscriber({ "window" }, function(model) open = model.state.window.open; end);
        check(frame.draws == 0, "drawn where it subscribed: " .. frame.draws);
        check(#store.queue == 0, "subscribing queued a command");
        store:Flush();
        check(frame.draws == 1 and open == false, "the next flush drew it " .. frame.draws .. " times, open " .. tostring(open));
        store:Flush();
        check(frame.draws == 1, "drawn again with nothing moved: " .. frame.draws);
    end);

    test("a flush draws only the subscribers a node they read moved for", function()
        local store, Subscriber = BuiltStore();
        local window, overview, both = Subscriber({ "window" }), Subscriber({ "overview" }), Subscriber({ "overview", "window" });
        store:Flush();
        Send(store, { type = "ToggleWindow" });
        check(window.draws == 2 and both.draws == 2, "the window moved, and drew " .. window.draws .. " and " .. both.draws);
        check(overview.draws == 1, "the overview did not move, and drew " .. overview.draws);
    end);

    -- The visible panels are drawn by the state as a whole, which includes inputs.nameAndIcon: a name the
    -- core answers moves no list, and only this brings the rows on screen up to date.
    test("a name-and-icon fact draws the lists, and not the window", function()
        local store, Subscriber = BuiltStore();
        local window, layerList, keyList = Subscriber(Views.Window.nodes), Subscriber(Views.LayerList.nodes), Subscriber(Views.KeyList.nodes);
        store:Flush();
        Send(store, { type = "NameAndIconChanged" });
        check(layerList.draws == 2 and keyList.draws == 2, "the lists drew " .. layerList.draws .. " and " .. keyList.draws);
        check(window.draws == 1, "the window drew " .. window.draws);
    end);

    -- A child's OnHide and OnShow run inside the draw that hides or shows its parent, so the draw can let
    -- go of a subscriber it has not reached yet and take one it has not drawn.
    test("a subscriber let go in a draw is not drawn, and one taken in it is drawn in the same flush", function()
        local store, Subscriber = BuiltStore();
        local later, taken;
        Subscriber({ "window" }, function(model)
            if (model.state.window.open) then
                store:Unsubscribe(later);
                taken = Subscriber({ "window" });
            end
        end);
        later = Subscriber({ "window" });
        store:Flush();
        Send(store, { type = "ToggleWindow" });
        check(later.draws == 1, "let go in the draw, drawn " .. later.draws .. " times");
        check(taken and taken.draws == 1, "taken in the draw, drawn " .. tostring(taken and taken.draws) .. " times");
        Send(store, { type = "ToggleWindow" });
        check(later.draws == 1, "let go, drawn by the next flush");
        check(taken.draws == 2, "taken in the draw, not drawn by the next flush");
    end);

    -- A list subscribes in its panel's OnShow, which the client calls and guards: an error raised inside
    -- it is handed to the error handler and the Show that caused it carries on (measured 2026-10-20). The
    -- pcall stands for that guard. Drawn there, a failing list would never reach the tick.
    test("a frame that fails to draw raises out of the flush, though it subscribed under the client's guard", function()
        local store, Subscriber = BuiltStore();
        local guarded;
        Subscriber({ "window" }, function(model)
            if (model.state.window.open and guarded == nil) then
                guarded = { pcall(Subscriber, { "overview" }, function() error("list boom", 0); end) };
            end
        end);
        store:Flush();
        local err = Raised(store, { type = "ToggleWindow" });
        check(guarded and guarded[1], "the subscribing raised under the guard: " .. tostring(guarded and guarded[2]));
        check(err and err:find("list boom", 1, true), "the flush raised " .. tostring(err));
    end);

    test("a frame subscribed twice, or let go without being subscribed, is an error", function()
        local store, Subscriber = BuiltStore();
        local frame = Subscriber({ "window" });
        local ok, err = pcall(store.Subscribe, store, frame, { "window" }, function() end);
        check(not ok and tostring(err):find("subscribed twice", 1, true), "subscribed twice: " .. tostring(err));
        ok, err = pcall(store.Unsubscribe, store, {});
        check(not ok and tostring(err):find("not subscribed", 1, true), "let go without being subscribed: " .. tostring(err));
    end);

    --- A store whose NameAndIconChanged handler counts its runs, as the real one bumps its counter.
    local function CountingStore(onRender)
        local store, views = NewRecordedStore(onRender);
        local runs = 0;
        local real = store.handlers.NameAndIconChanged.run;
        store.handlers.NameAndIconChanged = Store.Fact(function(model, command)
            runs = runs + 1;
            real(model, command);
        end);
        return store, views, function() return runs; end;
    end

    test("a fact sent many times before a flush runs each time and renders once", function()
        local store, views, Runs = CountingStore();
        Send(store, { type = "ToggleWindow" });
        local before, counter = #views, store.model.state.inputs.nameAndIcon;
        for _ = 1, 5 do
            store:Dispatch({ type = "NameAndIconChanged" });
        end
        store:Flush();
        check(Runs() == 5, "the handler ran " .. Runs() .. " times");
        check(store.model.state.inputs.nameAndIcon == counter + 5, "the counter moved by "
            .. (store.model.state.inputs.nameAndIcon - counter));
        check(#views == before + 1, "renders: " .. (#views - before));
    end);

    -- Folded into the first, the second profile change would run ahead of the press, and a press on an
    -- action the second change deleted would keep current on it.
    test("a fact of a type already waiting is queued behind what came between", function()
        local store = NewRecordedStore();
        local order = {};
        store.handlers.ProfileChanged = Store.Fact(function() order[#order + 1] = "profile"; end);
        store.handlers.PressRow = Store.Intent(function() order[#order + 1] = "press"; end);
        store:Dispatch({ type = "ProfileChanged" });
        store:Dispatch({ type = "PressRow" });
        store:Dispatch({ type = "ProfileChanged" });
        store:Flush();
        check(table.concat(order, " ") == "profile press profile", "ran " .. table.concat(order, " "));
    end);

    -- A fact the render caused is still a fact (Store:Dispatch): taken without an error, and run in the
    -- next flush, while the render it came in leaves the model as it was.
    test("a fact sent during the render runs in the next flush", function()
        local sent, counterInRender, ok, err = false, nil, nil, nil;
        local store, views, Runs = CountingStore(function(s)
            if (not sent) then
                sent = true;
                ok, err = pcall(s.Dispatch, s, { type = "NameAndIconChanged" });
                counterInRender = s.model.state.inputs.nameAndIcon;
            end
        end);
        Send(store, { type = "ToggleWindow" });
        check(ok, "the fact raised during the render: " .. tostring(err));
        check(counterInRender == 0 and Runs() == 0, "the fact ran inside the render");
        store:Flush();
        check(Runs() == 1, "the next flush ran it " .. Runs() .. " times");
        check(#views == 2, "renders: " .. #views);
    end);

    -- So a fact's sender (the kit's SetIsolated) is never stopped where it sends; the flush raises.
    test("a type with no handler is queued without an error where it is sent, the render included", function()
        local raise, ok, err = true, nil, nil;
        local store = NewRecordedStore(function(s)
            if (raise) then
                raise = false;
                ok, err = pcall(s.Dispatch, s, { type = "NoSuchCommand" });
            end
        end);
        Send(store, { type = "ToggleWindow" });
        check(ok, "raised where it was sent: " .. tostring(err));
        check(#store.queue == 1, "queued " .. #store.queue);
        local _, flushErr = pcall(store.Flush, store);
        check(tostring(flushErr):find("no handler for NoSuchCommand", 1, true), "the flush raised " .. tostring(flushErr));
    end);

    test("a handler with no kind beside it is an error when the store is built", function()
        local ok, err = pcall(Store.New, { Bare = function() end }, DebindUI.NewModel());
        check(not ok and tostring(err):find("Bare", 1, true), "built with a bare handler: " .. tostring(err));
    end);

    test("a model that does not say which intents its state lets through is an error when the store is built", function()
        local model = DebindUI.NewModel();
        model.allows = nil;
        local ok, err = pcall(Store.New, {}, model);
        check(not ok and tostring(err):find("allows", 1, true), "built with no rule: " .. tostring(err));
    end);

    -- Stopped in the render, the store refuses an intent with the render's error; a fact still goes in.
    test("a fact sent to a store stopped in the render raises nothing", function()
        local store = NewRecordedStore(function()
            error("render boom", 0);
        end);
        check(Raised(store, { type = "ToggleWindow" }), "the render did not raise");
        local ok, err = pcall(store.Dispatch, store, { type = "NameAndIconChanged" });
        check(ok, "a fact raised on a store stopped in the render: " .. tostring(err));
    end);

    -- debugstack answers what is set while it is called, so a stack taken when the command was sent
    -- reads "<the sender>" and one taken where it failed reads "<after>". A plain rethrow would show the
    -- stack of the rethrow, so the failing stack is carried too. Two senders run their command off
    -- their stack: one between flushes, and a core signal a handler causes inside a flush. The shipped
    -- pass runs this with DEBUG false.
    test("a failing command carries where it was sent from and where it failed, in DEBUG only", function()
        Load();
        local real, where = _G.debugstack, "nowhere";
        _G.debugstack = function() return "<" .. where .. ">"; end;
        local errs = {};
        local ok, perr = pcall(function()
            local store = NewRecordedStore();
            store.handlers.Fails = Store.Intent(function()
                error("boom", 0);
            end);
            where = "the sender";
            store:Dispatch({ type = "Fails" });
            where = "after";
            local _, err = pcall(store.Flush, store);
            errs["between flushes"] = tostring(err);

            store = NewRecordedStore();
            store.handlers.SpecializationChanged = Store.Fact(function()
                error("boom", 0);
            end);
            store.handlers.Signals = Store.Intent(function()
                local Signals = DebindPrivate.Signals;
                where = "the sender";
                Signals:TriggerEvent(Signals.Event.OnSpecializationChanged);
                where = "after";
            end);
            WithInputs(store, function()
                where = "nowhere";
                store:Dispatch({ type = "Signals" });
                local _, signalErr = pcall(store.Flush, store);
                errs["a signal inside a flush"] = tostring(signalErr);
            end);
        end);
        _G.debugstack = real;
        check(ok, perr);
        for sender, err in pairs(errs) do
            check(err:find("boom", 1, true), sender .. ": " .. err);
            check((err:find("<the sender>", 1, true) ~= nil) == Constants.DEBUG,
                sender .. ", sender, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. err);
            check((err:find("<after>", 1, true) ~= nil) == Constants.DEBUG,
                sender .. ", failure, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. err);
        end
    end);

    ---------------------------------------------------------------------------
    -- The tick (Frames/Tick.lua)
    ---------------------------------------------------------------------------

    --- Runs `fn(store, views, Frame, armed)` with a store on a tick, under a C_Timer of its own so that
    --- no timer of the core's runs with it. `Frame()` is the client reaching the next frame: it runs
    --- what was armed before it, and a callback that arms again is left for the frame after.
    --- `armed()` is how many callbacks wait.
    local function WithTick(fn)
        local realTimer, pending = _G.C_Timer, {};
        _G.C_Timer = { After = function(_, callback) pending[#pending + 1] = callback; end };
        local ok, err = pcall(function()
            local store, views = NewRecordedStore();
            DebindUI.Tick.Start(store);
            local function Frame()
                local due = pending;
                pending = {};
                for _, callback in ipairs(due) do
                    callback();
                end
            end
            fn(store, views, Frame, function() return #pending; end);
        end);
        _G.C_Timer = realTimer;
        if (not ok) then
            error(err, 0);
        end
    end

    test("the tick runs every frame, and draws what was sent before it", function()
        WithTick(function(store, views, Frame, armed)
            check(armed() == 1, "the tick is not running from the start");
            Frame();
            check(#views == 0 and armed() == 1, "a frame with nothing sent drew or stopped the tick");
            store:Dispatch({ type = "ToggleWindow" });
            check(#views == 0, "drawn at the Dispatch");
            Frame();
            check(#views == 1 and views[1].window.shown == true, "the next frame did not run the command");
            check(armed() == 1, "the tick stopped after a flush");
        end);
    end);

    -- The next frame is armed after the flush, so a defect that leaves the flush is raised once rather
    -- than every frame. Raised in a timer, it ends at the error handler, where the tick hands it itself.
    test("a failure that leaves the flush stops the tick, and is raised once and told once in chat", function()
        WithTick(function(store, _, Frame, armed)
            store.handlers.Fails = Store.Intent(function()
                error("tick boom", 0);
            end);
            local errors, said = shim.world.reportedErrors, {};
            local before = #errors;
            local addMessage = DEFAULT_CHAT_FRAME.AddMessage;
            DEFAULT_CHAT_FRAME.AddMessage = function(_, message) said[#said + 1] = message; end;
            store:Dispatch({ type = "Fails" });
            local ok, err = pcall(function()
                for _ = 1, 3 do
                    Frame();
                end
            end);
            DEFAULT_CHAT_FRAME.AddMessage = addMessage;
            local reported = {};
            while (#errors > before) do
                reported[#reported + 1] = table.remove(errors, before + 1);
            end
            check(ok, tostring(err));
            check(#reported == 1 and reported[1]:find("tick boom", 1, true), "reported: " .. table.concat(reported, " | "));
            check(#said == 1 and said[1]:find(DebindPrivate.L["UI_STOPPED"], 1, true), "said: " .. table.concat(said, " | "));
            check(armed() == 0, "the tick runs on after the failure");
        end);
    end);

    --- A store whose two lists are built from `layer` and `key`, functions of the state, with
    --- `builds` counting each build, and its window open, so that its lists are drawn. The inputs are
    --- the overview's layer and search text, and `inputs` (function(state)) takes their place for both
    --- lists when it is given.
    local function StoreWithLists(layer, key, inputs)
        local store, views = NewRecordedStore();
        local counts = {};
        local builds = setmetatable({}, { __index = function(_, name) return counts[name](); end });
        local function Source(name, groups)
            return {
                name = name,
                inputs = function(model)
                    if (inputs) then
                        return inputs(model.state);
                    end
                    return model.state.overview.layer, model.state.overview.searchText;
                end,
                build = function(model, previous)
                    return DebindUI.ItemList.Build(previous, groups(model.state));
                end,
            };
        end
        for name, groups in pairs({ layerList = layer, keyList = key }) do
            store.model.lists[name], counts[name] = CountingBuilds(DebindUI.Derive.New(Source(name, groups)));
        end
        store.handlers.Nothing = Store.Intent(function() end);
        store.handlers.Press = Store.Intent(function(model, command)
            DebindUI.Overview.Press(model, command.list, "item", command.item, command.modifiers);
        end);
        store.handlers.Search = Store.Intent(function(model, command)
            model.state.overview.searchText = command.text;
        end);
        store.handlers.NextLayer = Store.Intent(function(model)
            DebindUI.Overview.SetLayer(model.state.overview, model.state.overview.layer + 1);
        end);
        Send(store, { type = "ToggleWindow" });
        return store, views, builds;
    end

    local function NoGroups()
        return {};
    end

    test("a command that changes only the selection is drawn", function()
        local item = { layerID = 1 };
        local store, views = StoreWithLists(function() return { { items = { item } } }; end, NoGroups);
        local before = #views;
        Send(store, { type = "Press", list = "layerList", item = item });
        check(#views == before + 1, "not drawn: " .. (#views - before));
        check(store.model.state.overview.selection.set:Has(item), "not picked");
    end);

    test("a press that moves nothing is not drawn", function()
        local item = { layerID = 1 };
        local store, views = StoreWithLists(function() return { { items = { item } } }; end, NoGroups);
        Send(store, { type = "Press", list = "layerList", item = item });
        local before = #views;
        -- SHIFT onto the anchor itself: a plain press asks the other list to show the row, which is drawn.
        Send(store, { type = "Press", list = "layerList", item = item, modifiers = { shift = true } });
        check(#views == before, "drawn again: " .. (#views - before));
    end);

    test("an item moving from one list to the other in one flush stays picked, and is drawn picked there", function()
        local item = Write(1, Spell(585, "F1"));
        local store, views = StoreWithLists(
            function(state) return { { items = state.overview.layer == 1 and { item } or {} } }; end,
            function(state) return { { items = state.overview.layer == 1 and {} or { item } } }; end);
        Send(store, { type = "Press", list = "layerList", item = item });
        Send(store, { type = "NextLayer" });
        local keyList = views[#views].overview.keyList;
        check(store.model.state.overview.selection.set:Has(item), "let go when the lists moved");
        check(keyList.Row(keyList.built.itemData[item]).picked, "not drawn picked in the list that holds it now");
    end);

    test("a list is built again only when its inputs move", function()
        local store, _, builds = StoreWithLists(NoGroups, NoGroups);
        local before = builds.layerList;
        Send(store, { type = "Nothing" });
        check(builds.layerList == before, "built with nothing moved");
        Send(store, { type = "Search", text = "x" });
        check(builds.layerList == before + 1, "not built after the search moved");
    end);

    -- StoreWithLists' sources leave the profile out of their inputs, as a source written in a hurry would.
    test("a profile change builds the lists again, so a deleted action is drawn no more", function()
        local kept, deleted = {}, {};
        local inProfile = { [kept] = true, [deleted] = true };
        local function Profile()
            local out = {};
            for _, item in ipairs({ kept, deleted }) do
                if (inProfile[item]) then
                    out[#out + 1] = item;
                end
            end
            return { { items = out } };
        end
        local store, views = StoreWithLists(Profile, NoGroups);
        inProfile[deleted] = nil;
        Send(store, { type = "ProfileChanged" });
        local items = Items(views[#views].overview.layerList.built);
        check(#items == 1 and items[1] == kept, "the layer list drawn holds " .. #items .. " rows");
    end);

    test("inputs that differ only where another input is nil are told apart", function()
        local store, _, builds = StoreWithLists(NoGroups, NoGroups, function(state)
            return state.overview.searchText, state.bindMode.on, state.overview.iconSelector;
        end);
        -- A fact: an intent that turned the mode on would be dropped once the mode is on (Store.Run).
        store.handlers.Mode = Store.Fact(function(model, command)
            model.state.bindMode.on = command.on;
        end);
        Send(store, { type = "Mode", on = true });
        local before = builds.layerList;
        Send(store, { type = "Mode", on = nil });
        check(builds.layerList == before + 1, "not built after the mode went back to nil");
    end);

    test("two handler tables naming the same command is an error", function()
        local Window = DebindUI.Window;
        Window.handlers.ProfileChanged = function() end;
        local ok, err = pcall(DebindUI.NewStore);
        Window.handlers.ProfileChanged = nil;
        check(not ok, "one handler silently replaced the other");
        check(tostring(err):find("ProfileChanged", 1, true), "error: " .. tostring(err));
    end);

    test("an unknown command is an error", function()
        local store = NewRecordedStore();
        local err = Raised(store, { type = "NoSuchCommand" });
        check(err and err:find("NoSuchCommand", 1, true), "error: " .. tostring(err));
    end);

    test("the overview starts on the general layer, unnarrowed", function()
        local overview = DebindUI.NewModel().state.overview;
        check(overview.layer == 1, "layer " .. tostring(overview.layer));
        check(overview.searchText == nil and overview.iconSelector == nil, "search/icon selector");
        for name, on in overview.filters:Enumerate() do
            check(on == true, "filter " .. name .. " off");
        end
    end);

    test("the model's group test answers from the headings of the list as built now, and names a list it does not know", function()
        local keyless = Spell(2);
        keyless.seq = nil;
        Load({ Spell(1, "F1"), keyless });
        local model = DebindUI.NewModel();
        check(model.groupExists("keyList", "F1/nil"), "a group with a heading was not found");
        check(model.groupExists("keyList", "none"), "the keyless pile was not found");
        check(not model.groupExists("keyList", "F9/nil"), "a group no heading stands for was found");
        for _, name in ipairs({ "layerList", "bagList" }) do
            local ok, err = pcall(model.groupExists, name, "F1/nil");
            check(not ok and tostring(err):find(name, 1, true), name .. " error: " .. tostring(err));
        end
    end);

    --- How many copies of stored actions `fn` makes: the calls of Profile.lua's FillCopy. A copy still
    --- held is not made again, so the garbage goes first and nothing the caller holds is counted.
    local function CopiesMadeBy(fn)
        collectgarbage();
        collectgarbage();
        local made = 0;
        debug.sethook(function()
            local info = debug.getinfo(2, "n");
            if (info and info.name == "FillCopy") then
                made = made + 1;
            end
        end, "c");
        local ok, err = pcall(fn);
        debug.sethook();
        if (not ok) then
            error(err, 0);
        end
        return made;
    end

    -- The group test is made for every ProfileChanged while a group is picked, and the copies of the
    -- keyless actions that nothing holds would be made and thrown away to read one boolean.
    test("the model's group test makes no copy of an action", function()
        local keyless = Spell(5);
        keyless.seq = nil;
        Load({ Spell(1, "F1"), keyless });
        local model = DebindUI.NewModel();
        check(CopiesMadeBy(function() DebindPrivate.CopyOfAction(keyless); end) == 1,
            "a copy made was not seen: this count cannot tell");
        local answers = {};
        local made = CopiesMadeBy(function()
            answers = { model.groupExists("keyList", "none"), model.groupExists("keyList", "F1/nil") };
        end);
        check(answers[1] and answers[2], "the groups were not found");
        check(made == 0, "the group test made " .. made .. " copies");
    end);

    -- The test asks the data the list is built from, so it has to agree with the headings a build
    -- stands: the reader's own groups, an arrival on the same key, and the pile with no key.
    test("the model's group test agrees with the headings the key list builds", function()
        local keyless = Spell(5);
        keyless.seq = nil;
        local second = Spell(2, "F1");
        second.seq = 2;
        Load({ Spell(1, "F1"), second, Spell(3, "F2"), keyless });
        local arrival = Spell(4, "F1");
        arrival.arrivalID = 9;
        DebindPrivate.GetProfileLayer(1):Insert(arrival);
        local model = DebindUI.NewModel();
        local built = model.lists.keyList(model);
        local ids = {};
        for id in pairs(built.headerData) do
            ids[#ids + 1] = id;
            check(model.groupExists("keyList", id), id .. " has a heading and was not found");
        end
        check(#ids == 4, "headings: " .. table.concat(ids, " "));
        for _, id in ipairs({ "F1/8", "F2/9", "F3/nil", "" }) do
            check(not model.groupExists("keyList", id), id .. " has no heading and was found");
        end
        DebindPrivate.DeleteActions(DebindUI.Core.CopiesOfLayer(1));
        check(not model.groupExists("keyList", "none") and not model.groupExists("keyList", "F1/9"),
            "groups of actions that are gone were found");
    end);


    test("the window's open state is reported as changed after a toggle", function()
        local store = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        check(store.model.state:Changed("window"), "window not changed");
        check(not store.model.state:Changed("overview"), "overview changed");
    end);

    test("the core's request toggles the window", function()
        local store, views = NewRecordedStore();
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local Signals = DebindPrivate.Signals;
        Signals:TriggerEvent(Signals.Event.OnWindowRequested);
        store:Flush();
        check(#views == 1 and views[1].window.shown == true, "not opened by the first request");
        Signals:TriggerEvent(Signals.Event.OnWindowRequested);
        store:Flush();
        check(#views == 2 and views[2].window.shown == false, "not closed by the second request");
    end);

    test("the core's request for the changelog puts the page up and opens no window", function()
        local store = NewRecordedStore();
        WithInputs(store, function()
            local Signals = DebindPrivate.Signals;
            Signals:TriggerEvent(Signals.Event.OnChangelogRequested);
            store:Flush();
            check(store.model.state.help.topic == "changelog", "the page is not up");
            check(store.model.state.window.open == false, "the request opened the window");
        end);
    end);

    test("the core's request for the overview opens the window on it, and leaves an open one open on it", function()
        local store = NewRecordedStore();
        WithInputs(store, function()
            local Signals = DebindPrivate.Signals;
            local window = store.model.state.window;
            Signals:TriggerEvent(Signals.Event.OnOverviewRequested);
            store:Flush();
            check(window.open == true and window.panel == "overview", "not opened on the overview");
            Send(store, { type = "SelectPanel", panel = "switches" });
            check(window.panel == "switches", "the panel did not move");
            Signals:TriggerEvent(Signals.Event.OnOverviewRequested);
            store:Flush();
            check(window.open == true, "an open window was closed");
            check(window.panel == "overview", "left on " .. tostring(window.panel));
            Send(store, { type = "SelectPanel", panel = "switches" });
            Send(store, { type = "CloseWindow" });
            check(window.open == false and window.panel == "switches", "not closed on the Switches panel");
            Signals:TriggerEvent(Signals.Event.OnOverviewRequested);
            store:Flush();
            check(window.open == true and window.panel == "overview", "a closed window was not opened on the overview");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The layer list
    ---------------------------------------------------------------------------

    local function StoreShowingLayers()
        local store, views = NewRecordedStore();
        store.handlers.ShowLayer = Store.Intent(function(model, command)
            DebindUI.Overview.SetLayer(model.state.overview, command.layer);
        end);
        return store, views;
    end

    test("the layer list holds the layer's actions, in the order the layer stores them", function()
        Load({ Spell(585, "F1"), Spell(17, "F2"), Spell(139, "F3") });
        local actions = DebindPrivate.GetProfileLayer(1).actions;
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local items = Items(views[#views].overview.layerList.built);
        check(#items == 3, "rows: " .. #items);
        for i = 1, 3 do
            check(items[i] == DebindPrivate.CopyOfAction(actions[i]), "row " .. i .. " is not the copy of the layer's action " .. i);
            check(items[i] ~= actions[i], "row " .. i .. " is the stored action itself");
        end
    end);

    test("the layer list shows the layer the state names, and no other", function()
        Load({ Spell(585, "F1") });
        local classAction = Write(2, Spell(17, "F2"));
        local store, views = StoreShowingLayers();
        Send(store, { type = "ToggleWindow" });
        Send(store, { type = "ShowLayer", layer = 2 });
        local items = Items(views[#views].overview.layerList.built);
        check(#items == 1 and items[1] == classAction, "rows: " .. #items);
    end);

    ---------------------------------------------------------------------------
    -- The layer tabs and the side tabs
    ---------------------------------------------------------------------------

    --- The last drawn layer tab and the checked side tab.
    local function TabsDrawn(views)
        local layerTabs = views[#views].overview.layerTabs;
        local checked;
        for _, entry in ipairs(layerTabs.sideTabs) do
            if (entry.checked) then
                check(checked == nil, "two side tabs checked");
                checked = entry.side;
            end
        end
        return layerTabs.layerTab, checked;
    end

    --- The last drawn side tabs as "side" top to bottom, an off-spec one as "side*".
    local function SideTabsDrawn(views)
        local out = {};
        for i, entry in ipairs(views[#views].overview.layerTabs.sideTabs) do
            out[i] = entry.side .. (entry.offSpec and "*" or "");
        end
        return table.concat(out, " ");
    end

    local function OpenShowingLayers()
        local store, views = StoreShowingLayers();
        Send(store, { type = "ToggleWindow" });
        return store, views;
    end

    -- The shim's character is a druid of four specializations, in the first.
    test("a layer stands under the character tab or the account tab, at the side tab of its specialization", function()
        Load();
        local store, views = OpenShowingLayers();
        for _, case in ipairs({ { 1, 1, 1 }, { 2, 1, 2 }, { 3, 1, 3 }, { 6, 1, 6 }, { 7, 2, 2 }, { 8, 2, 3 }, { 11, 2, 6 } }) do
            Send(store, { type = "ShowLayer", layer = case[1] });
            local tab, side = TabsDrawn(views);
            check(tab == case[2] and side == case[3],
                "layer " .. case[1] .. " stands under tab " .. tostring(tab) .. ", side tab " .. tostring(side));
        end
    end);

    test("a layer tab press keeps a specialization's side tab, and the account tab comes back to its own General or class", function()
        Load();
        local store, views = OpenShowingLayers();
        for _, case in ipairs({ { 1, 2, 7 }, { 7, 1, 1 }, { 3, 2, 8 }, { 8, 1, 3 }, { 11, 1, 6 }, { 2, 1, 2 }, { 9, 2, 9 } }) do
            Send(store, { type = "ShowLayer", layer = case[1] });
            Send(store, { type = "PickLayerTab", tab = case[2] });
            local layer = store.model.state.overview.layer;
            check(layer == case[3], "layer " .. case[1] .. ", tab " .. case[2] .. ": layer " .. tostring(layer));
        end
        check(TabsDrawn(views) == 2, "the tab drawn is not the character's");
    end);

    test("a side tab press picks that side tab's layer under the layer tab", function()
        Load();
        local store = OpenShowingLayers();
        for _, case in ipairs({ { 1, 2, 2 }, { 2, 1, 1 }, { 1, 4, 4 }, { 7, 3, 8 }, { 10, 2, 7 }, { 8, 6, 11 } }) do
            Send(store, { type = "ShowLayer", layer = case[1] });
            Send(store, { type = "PickSideTab", side = case[2] });
            local layer = store.model.state.overview.layer;
            check(layer == case[3], "layer " .. case[1] .. ", side tab " .. case[2] .. ": layer " .. tostring(layer));
        end
    end);

    -- General stands only under the account tab, so a press on it drawn before a press on the character
    -- tab in the same flush finds no place.
    test("a General side tab pressed behind a character tab press in the same flush does nothing", function()
        Load();
        local store = OpenShowingLayers();
        Send(store, { type = "ShowLayer", layer = 3 });
        store:Dispatch({ type = "PickLayerTab", tab = 2 });
        store:Dispatch({ type = "PickSideTab", side = 1 });
        store:Flush();
        check(store.model.state.overview.layer == 8, "layer " .. tostring(store.model.state.overview.layer));
    end);

    -- The order is the core's answer, which only inputs.spec moves in the state.
    test("a specialization change draws the layer tabs again", function()
        local store, Subscriber = BuiltStore();
        local order;
        local layerTabs = Subscriber(Views.LayerTabs.nodes, function(model)
            order = Views.LayerTabs.View(model).sideTabs[3].side;
        end);
        store:Flush();
        local ok, err = pcall(function()
            shim.world.specIndex = 3;
            Send(store, { type = "SpecializationChanged" });
            check(layerTabs.draws == 2 and order == 5, "drawn " .. layerTabs.draws .. " times, side tab " .. tostring(order) .. " third");
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    test("a press on a tab or a side tab that no layer stands under is an error that names it", function()
        Load();
        for _, command in ipairs({
            { type = "PickLayerTab", tab = 3 }, { type = "PickLayerTab" },
            { type = "PickSideTab", side = 0 }, { type = "PickSideTab", side = 7 }, { type = "PickSideTab", side = 2.5 },
        }) do
            local store = OpenShowingLayers();
            local err = Raised(store, command);
            local named = tostring(command.tab or command.side);
            check(err and err:find(named, 1, true), command.type .. " " .. named .. " raised " .. tostring(err));
        end
    end);

    test("the side tabs stand General under the account tab only, the class, then the specialization the character is in", function()
        Load();
        local store, views = OpenShowingLayers();
        local ok, err = pcall(function()
            shim.world.specIndex = 2;
            Send(store, { type = "SpecializationChanged" });
            check(SideTabsDrawn(views) == "1 2 4 3* 5* 6*", "account tab, in the second: " .. SideTabsDrawn(views));
            Send(store, { type = "PickLayerTab", tab = 2 });
            check(SideTabsDrawn(views) == "2 4 3* 5* 6*", "character tab, in the second: " .. SideTabsDrawn(views));
            shim.world.specIndex = Constants.INITIAL_SPEC_INDEX;
            Send(store, { type = "SpecializationChanged" });
            check(SideTabsDrawn(views) == "2 3* 4* 5* 6*", "character tab, in the initial one: " .. SideTabsDrawn(views));
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    -- Which class has none is the core's to answer, on each client (client_spec).
    test("a character with no specialization layers has no specialization side tabs, and a press on one is an error", function()
        Load();
        local real = DebindPrivate.CharacterSpecLayers;
        DebindPrivate.CharacterSpecLayers = function() return 0, nil; end;
        local ok, err = pcall(function()
            local store, views = OpenShowingLayers();
            check(SideTabsDrawn(views) == "1 2", "side tabs: " .. SideTabsDrawn(views));
            check(Raised(store, { type = "PickSideTab", side = 3 }), "a press on the first specialization's side tab");
        end);
        DebindPrivate.CharacterSpecLayers = real;
        check(ok, err);
    end);

    test("a layer tab press shows the other tab's layer in the layer list and keeps the selection", function()
        Load({ Spell(585, "F1") });
        local mine = Write(7, Spell(17, "F2"));
        local store, views = OpenShowingLayers();
        local general = Copies(1)[1];
        Send(store, { type = "PressRow", list = "layerList", kind = "item", key = general, modifiers = { button = "LeftButton" } });
        Send(store, { type = "PickLayerTab", tab = 2 });
        local items = Items(views[#views].overview.layerList.built);
        check(#items == 1 and items[1] == mine, "rows: " .. #items);
        check(SetIs(store.model.state.overview.selection.set, { general }), "the selection did not stay");
    end);

    test("a profile write reaches the layer list through the core's signal", function()
        Load({ Spell(585, "F1") });
        local store, views = NewRecordedStore();
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            Send(store, { type = "ToggleWindow" });
            local added = Write(1, Spell(17, "F2"));
            store:Flush();
            local items = Items(views[#views].overview.layerList.built);
            check(#items == 2 and items[2] == added, "rows after the write: " .. #items);
        end);
        StopInputs();
        check(ok, err);
    end);

    test("a layer row is the core's name and icon for its action", function()
        shim.world.items[6948] = { name = "Hearthstone", icon = 134414 };
        local action = { type = Constants.ITEM, value = 6948 };
        local copy = Write(1, action);
        local model = DebindUI.NewModel();
        local row = DebindUI.Overview.ActionRow(DebindUI.Overview.Picked(model), { kind = "item", item = copy });
        local name = DebindPrivate.NameAndIconForAction(action);
        check(row.icon == 134414, "icon " .. tostring(row.icon));
        check(row.name == name, "name " .. tostring(row.name));
    end);

    ---------------------------------------------------------------------------
    -- Picking in the layer list
    ---------------------------------------------------------------------------

    --- Which rows a layer list view draws picked, as "1 3". Row reads the selection when it is asked,
    --- so this is asked inside the render: asked afterwards it would answer for a render that never ran.
    local function PickedOf(list)
        local out = {};
        for i, elementData in ipairs(list.built.elements) do
            if (list.Row(elementData).picked) then
                out[#out + 1] = tostring(i);
            end
        end
        return table.concat(out, " ");
    end

    --- The modifiers of a press as a frame sends them (ListBinder.Press): the button is always there,
    --- the left one unless `modifiers` says.
    local function WithButton(modifiers)
        local out = { button = "LeftButton" };
        for name, value in pairs(modifiers or {}) do
            out[name] = value;
        end
        return out;
    end

    --- A PressRow as the window sends it for a layer row (Frames/Window.lua): the row's key, as the
    --- binder hands it on, and the modifiers held.
    local function LayerPress(action, modifiers)
        return { type = "PressRow", list = "layerList", kind = "item", key = action, modifiers = WithButton(modifiers) };
    end

    --- The window open on a general layer of `n` spells, and a press on the layer row of the i-th.
    --- Picked() is what the last render drew.
    local function OpenOnLayer(n)
        local spells = {};
        for i = 1, n do
            spells[i] = Spell(100 + i, "F" .. i);
        end
        Load(spells);
        local drawn;
        local store, views = NewRecordedStore(function(_, view)
            drawn = PickedOf(view.overview.layerList);
        end);
        Send(store, { type = "ToggleWindow" });
        local actions = Copies(1);
        local function Press(i, modifiers)
            Send(store, LayerPress(actions[i], modifiers));
        end
        local function Picked()
            return drawn;
        end
        return store, actions, Press, Picked, views;
    end

    test("a press on a layer row picks it, and the row is drawn picked", function()
        local store, actions, Press, Picked, views = OpenOnLayer(3);
        local before = #views;
        Press(2);
        check(#views == before + 1, "drawn " .. (#views - before) .. " times");
        check(Picked() == "2", "picked rows: " .. Picked());
        check(store.model.state.overview.selection.current == actions[2], "the pressed row is not current");
    end);

    test("CTRL and SHIFT reach the layer list's picking through the press", function()
        local _, _, Press, Picked = OpenOnLayer(5);
        Press(2);
        Press(4, { ctrl = true });
        check(Picked() == "2 4", "after CTRL: " .. Picked());
        Press(2, { ctrl = true });
        check(Picked() == "4", "after CTRL on a picked row: " .. Picked());
        -- CTRL moved the anchor to row 2 although it took the row out.
        Press(1, { shift = true });
        check(Picked() == "1 2", "SHIFT did not measure from the row CTRL last pressed: " .. Picked());
        Press(5, { ctrl = true, shift = true });
        check(Picked() == "1 2 3 4 5", "after CTRL+SHIFT: " .. Picked());
        Press(3);
        check(Picked() == "3", "a plain press did not fold: " .. Picked());
    end);

    --- Deletes the action the copy stands for, as the window will.
    local function Remove(copy)
        DebindPrivate.DeleteActions({ copy });
    end

    test("an action deleted from the profile leaves the layer list's selection, current and anchor too", function()
        local store, actions, Press, Picked = OpenOnLayer(4);
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            local deleted = actions[3];
            Press(1);
            Press(3, { ctrl = true });
            Remove(deleted);
            store:Flush();
            local sel = store.model.state.overview.selection;
            check(not sel.set:Has(deleted), "the deleted action is still picked");
            check(sel.set:Has(actions[1]), "the action that stays was let go");
            check(sel.current == nil, "current is still the deleted action");
            check(sel.anchorItem == nil, "the anchor is still the deleted action");
            check(Picked() == "1", "rows drawn picked: " .. Picked());
        end);
        StopInputs();
        check(ok, err);
    end);

    test("a profile change that keeps a picked action keeps it picked, current and anchor", function()
        local store, actions, Press, Picked = OpenOnLayer(3);
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            Press(2);
            Remove(actions[3]);
            store:Flush();
            local sel = store.model.state.overview.selection;
            check(sel.current == actions[2] and sel.anchorItem == actions[2], "current or the anchor let go");
            check(Picked() == "2", "rows drawn picked: " .. Picked());
        end);
        StopInputs();
        check(ok, err);
    end);

    -- The row was drawn, then a write took its action out, and the press on it reached the store before
    -- the flush that runs the write's signal. ProfileChanged lets go of what is gone and runs first; the
    -- press finds its key in the list as it is built now, not in the one drawn.
    test("a press behind a profile write in the same flush, on the action the write deleted, does nothing", function()
        local store, actions, Press, Picked = OpenOnLayer(3);
        WithInputs(store, function()
            Press(1);
            local deleted = actions[2];
            Remove(deleted);
            store:Dispatch(LayerPress(deleted, { ctrl = true }));
            store:Flush();
            local sel = store.model.state.overview.selection;
            check(not sel.set:Has(deleted), "the deleted action was picked");
            check(sel.current == actions[1] and sel.anchorItem == actions[1], "current or the anchor moved onto the deleted action");
            check(Picked() == "1", "rows drawn picked: " .. Picked());
        end);
    end);

    -- What the pick moves on is the model as the handlers leave it, not the state committed: a handler
    -- pulling a derive function sees the writes made ahead of it in the same flush.
    test("a derive function pulled in a handler sees what was written ahead of it", function()
        Load({ Spell(585, "F1") });
        local other = Write(2, Spell(17, "F2"));
        local store = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local seen;
        store.handlers.ShowLayerAndRead = Store.Intent(function(model)
            DebindUI.Overview.SetLayer(model.state.overview, 2);
            model.state.overview.selection.set:Add(other);
            local built, picked = model.lists.layerList(model), DebindUI.Overview.Picked(model);
            seen = { held = DebindUI.ItemList.Contains(built, other) and #built.elements, picked = picked.has[other] };
        end);
        Send(store, { type = "ShowLayerAndRead" });
        check(seen.held == 1, "the layer list pulled in the handler holds " .. tostring(seen.held) .. " rows of layer 2");
        check(seen.picked == true, "the picks pulled in the handler do not hold the pick just made");
    end);

    ---------------------------------------------------------------------------
    -- A kept build checked against a new one (Derive.New)
    ---------------------------------------------------------------------------

    --- A derive function over `world`, which no input names, as a source that left an input out reads
    --- its build from; and a model to pull it from.
    local function Leaky(name)
        local world = { n = 1 };
        local f = DebindUI.Derive.New({
            name = name,
            inputs = function() end,
            build = function() return { n = world.n, inner = { n = world.n } }; end,
        });
        return f, world, DebindUI.NewModel();
    end

    test("a draw that finds a kept build out of date raises, naming the list and where", function()
        local f, world, model = Leaky("leaky");
        local kept = f(model, true);
        world.n = 2;
        local ok, err = pcall(f, model, true);
        check(ok == not Constants.DEBUG, "DEBUG " .. tostring(Constants.DEBUG) .. ", pulled in a draw: " .. tostring(err));
        if (Constants.DEBUG) then
            check(tostring(err):find("leaky", 1, true) and tostring(err):find("value.", 1, true), "error: " .. tostring(err));
        end
        check(f(model) == kept and kept.n == 1, "the kept build was not handed back");
    end);

    test("a pull that is no draw is not checked against a new build", function()
        local f, world, model = Leaky("leaky");
        f(model);
        world.n = 2;
        local ok, err = pcall(f, model);
        check(ok, "a pull outside a draw raised: " .. tostring(err));
    end);

    test("a kept build that a new one agrees with raises nothing, tables of its own or the kept ones", function()
        local model = DebindUI.NewModel();
        local f = DebindUI.Derive.New({
            name = "steady",
            inputs = function() end,
            build = function(_, previous)
                return { fresh = { 1, 2, { 3 } }, reused = previous and previous.reused or {} };
            end,
        });
        local kept = f(model, true);
        check(f(model, true) == kept, "a new build was handed back");
    end);

    test("a new build with a field the kept one lacks is told apart, and so is one that lacks a field", function()
        local model = DebindUI.NewModel();
        local world = {};
        local f = DebindUI.Derive.New({
            name = "grows",
            inputs = function() end,
            build = function() return { fixed = 1, extra = world.extra }; end,
        });
        f(model, true);
        world.extra = 1;
        local ok, err = pcall(f, model, true);
        check(ok == not Constants.DEBUG, "a field only the new build has, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. tostring(err));
        if (Constants.DEBUG) then
            check(tostring(err):find("value.extra", 1, true), "error: " .. tostring(err));
        end
        local shrinks = DebindUI.Derive.New({
            name = "shrinks",
            inputs = function() end,
            build = function() return { fixed = 1, extra = world.extra }; end,
        });
        shrinks(model, true);
        world.extra = nil;
        ok, err = pcall(shrinks, model, true);
        check(ok == not Constants.DEBUG, "a field only the kept build has, DEBUG " .. tostring(Constants.DEBUG) .. ": " .. tostring(err));
    end);

    -- The layer list's view reads the key list only for the picks (Overview.Picked), so the draw's word
    -- that it is a draw has to reach the key list through that call.
    test("a key list kept out of date is found by the layer list's view, which pulls it for the picks", function()
        local model = DebindUI.NewModel();
        local world = { item = {} };
        model.lists.keyList = DebindUI.Derive.New({
            name = "keyList",
            inputs = function() end,
            build = function(_, previous) return DebindUI.ItemList.Build(previous, { { items = { world.item } } }); end,
        });
        DebindUI.Overview.LayerListView(model);
        world.item = {};
        local ok, err = pcall(DebindUI.Overview.LayerListView, model);
        check(ok == not Constants.DEBUG, "DEBUG " .. tostring(Constants.DEBUG) .. ", error: " .. tostring(err));
        if (Constants.DEBUG) then
            check(tostring(err):find("keyList", 1, true), "error: " .. tostring(err));
        end
    end);

    -- The draw comes after every handler of its flush, so a kept build it finds out of date is a source
    -- that does not name what it reads. A handler is not held to that: it runs with the commands behind
    -- it still queued.
    test("a list whose inputs leave out what it builds from raises out of the flush that draws it", function()
        local seen = 1;
        local items = { {}, {} };
        local store = StoreWithLists(function() return { { items = { items[seen] } } }; end, NoGroups);
        seen = 2;
        local err = Raised(store, { type = "NameAndIconChanged" });
        check((err ~= nil) == Constants.DEBUG, "DEBUG " .. tostring(Constants.DEBUG) .. ", error: " .. tostring(err));
        if (Constants.DEBUG) then
            check(tostring(err):find("layerList", 1, true), "the error does not name the list: " .. tostring(err));
        end
    end);

    test("a press queued ahead of a profile write finds its row in the build kept across the write", function()
        local store, actions, _, Picked = OpenOnLayer(3);
        WithInputs(store, function()
            store:Dispatch(LayerPress(actions[1]));
            Remove(actions[2]);
            store:Flush();
            check(store.model.state.overview.selection.current == actions[1], "the press did not find its row");
            check(Picked() == "1", "rows drawn picked: " .. tostring(Picked()));
        end);
    end);

    test("a list's view is drawn again by a node of the state it does not read from", function()
        local store, Subscriber = BuiltStore();
        local layerList, keyList = Subscriber(Views.LayerList.nodes), Subscriber(Views.KeyList.nodes);
        store:Flush();
        Send(store, { type = "ToggleWindow" });
        check(layerList.draws == 2 and keyList.draws == 2, "the lists drew " .. layerList.draws .. " and " .. keyList.draws);
    end);

    ---------------------------------------------------------------------------
    -- The key list
    ---------------------------------------------------------------------------

    --- A keyless action holds no place in a key group, so it carries no `seq`.
    local function Keyed(value, key, fields)
        local action = Spell(value, key);
        if (key == nil) then
            action.seq = nil;
        end
        for name, field in pairs(fields or {}) do
            action[name] = field;
        end
        return action;
    end

    --- What the heading of the actions with no key reads.
    local NO_KEY = DebindPrivate.L["OVERVIEW_NO_KEY"];

    --- The key list a view holds, one part per heading: what the heading reads, then the spell ids
    --- under it in the order they stand.
    local function KeyListText(view)
        local list = view.overview.keyList;
        local parts, part = {}, nil;
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "header") then
                part = { list.Row(elementData).label };
                parts[#parts + 1] = part;
            else
                part[#part + 1] = tostring(elementData.item.value);
            end
        end
        for i, words in ipairs(parts) do
            parts[i] = table.concat(words, " ");
        end
        return table.concat(parts, " | ");
    end

    local function OpenKeyList()
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        return KeyListText(views[#views]), store, views;
    end

    test("the key list stands the reader's own keys in key order, then arrivals, then the actions with no key", function()
        Load({
            Keyed(1, "F2"), Keyed(2, "F1"), Keyed(3, nil), Keyed(4, "F1", { arrivalID = 2 }),
            Keyed(5, "F1", { arrivalID = 1 }), Keyed(6, "A", { arrivalID = 1 }), Keyed(7, "SHIFT-F1"),
        });
        local text = OpenKeyList();
        check(text == "F1 2 | SHIFT-F1 7 | F2 1 | F1 5 | F1 4 | A 6 | " .. NO_KEY .. " 3", text);
    end);

    test("an arrival's heading says it is one, and the reader's own heading on the same key does not", function()
        Load({ Keyed(1, "F1"), Keyed(2, "F1", { arrivalID = 1 }), Keyed(3, nil) });
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local arrivals = {};
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "header") then
                local row = list.Row(elementData);
                arrivals[#arrivals + 1] = row.label .. "=" .. tostring(row.arrival);
            end
        end
        local text = table.concat(arrivals, " ");
        check(text == "F1=false F1=true " .. NO_KEY .. "=false", text);
    end);

    --- A heading is asked for the key the last rebuild left to the game when it is drawn, so the rebuild
    --- has to have run: F2 holds only a turned-off action, and the rebuild hands that key back.
    test("a heading says its key was left to the game, for the reader's own group only", function()
        Load({
            Keyed(1, "F1"), Keyed(2, "F2", { disabled = true }), Keyed(3, "F2", { arrivalID = 1 }),
            Keyed(4, "F3", { arrivalID = 1 }), Keyed(5, nil),
        });
        check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local seen = {};
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "header") then
                local row = list.Row(elementData);
                seen[#seen + 1] = row.label .. ":" .. tostring(row.arrival) .. tostring(row.leftToGame) .. tostring(row.pile);
            end
        end
        local text = table.concat(seen, " ");
        check(text == "F1:falsefalsefalse F2:falsetruefalse F2:truefalsefalse F3:truefalsefalse " .. NO_KEY .. ":falsefalsetrue", text);
    end);

    test("a heading has the issue mark when an action under it that got into the rebuild has a problem, and only then", function()
        local function Broken(value, key, fields)
            local action = Keyed(value, key, fields);
            action.type, action.value = Constants.MACRO, "DebindNoSuchMacro" .. value;
            return action;
        end
        -- The one specialization the shim plays is not the one this condition names.
        local specs = {};
        for _, class in ipairs(DebindPrivate.ClassSpecCatalog()) do
            specs[class.id] = 0;
        end
        specs[(select(3, UnitClass("player")))] = Constants.SpecIndexFlag(2);
        Load({
            Keyed(1, "F1"), Broken(2, "F2"), Broken(3, "F3", { disabled = true }), Broken(4, "F4", { arrivalID = 1 }),
            Keyed(5, "F5"), Broken(6, "F5", { seq = 2 }), Broken(7, nil),
            Broken(8, "F6", { conditions = { specs = specs } }),
        });
        check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local seen = {};
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "header") then
                local row = list.Row(elementData);
                seen[#seen + 1] = row.label .. "=" .. tostring(row.issue);
            end
        end
        local text = table.concat(seen, " ");
        -- F3 is turned off and F6 is another specialization's: neither is in the build, so neither marks.
        check(text == "F1=false F2=true F3=false F5=true F6=false F4=false " .. NO_KEY .. "=false", text);
    end);

    test("a heading carries what its menu is asked over", function()
        Load({ Keyed(1, "F1"), Keyed(2, "F1", { arrivalID = 7 }), Keyed(3, nil) });
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local own, arrival, pile = list.Row(list.built.elements[1]), nil, nil;
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "header") then
                local row = list.Row(elementData);
                arrival = row.arrival and row or arrival;
                pile = row.pile and row or pile;
            end
        end
        local function Values(row)
            local values = {};
            for i, copy in ipairs(row.GroupActions()) do
                values[i] = copy.value;
            end
            return table.concat(values, ",");
        end
        check(own.key == "F1" and own.arrivalID == nil and Values(own) == "1", "the reader's own heading");
        check(arrival.key == "F1" and arrival.arrivalID == 7 and Values(arrival) == "2", "the arrival's heading");
        check(pile.key == nil and pile.arrivalID == nil and Values(pile) == "3", "the pile's heading");
    end);

    -- An arrival can have no key: an import keeps the key it was sent on, none included, the
    -- migration of the old badges leaves some without one, and taking a key off keeps the badge. The
    -- pile with no key is one group of the reader's own and arrivals alike, so its heading is no
    -- arrival's whichever of them the layer walk meets first.
    test("the heading of the actions with no key is no arrival's, whichever of them comes first", function()
        for _, general in ipairs({
            { Keyed(3, nil, { arrivalID = 1 }), Keyed(4, nil) },
            { Keyed(4, nil), Keyed(3, nil, { arrivalID = 1 }) },
        }) do
            Load(general);
            local _, _, views = OpenKeyList();
            local list = views[#views].overview.keyList;
            local heading = list.built.elements[1];
            check(heading.kind == "header" and #list.built.elements == 3, "the pile is not one heading over two rows");
            local row = list.Row(heading);
            check(row.label == NO_KEY and row.arrival == false,
                "first in the walk spell " .. general[1].value .. ": " .. row.label .. "=" .. tostring(row.arrival));
        end
    end);

    test("a key group's actions stand in the order they fire, across layers and within one", function()
        Load({ Keyed(10, "F1"), Keyed(20, "F3", { seq = 2 }), Keyed(21, "F3", { seq = 1 }) });
        Write(2, Keyed(11, "F1"));
        local text = OpenKeyList();
        check(text == "F1 11 10 | F3 21 20", text);
    end);

    test("the actions with no key stand in the order of the layers, and each layer's own order", function()
        Load({ Keyed(30, nil), Keyed(31, nil) });
        Write(2, Keyed(32, nil));
        Write(1, Keyed(29, nil));
        local text = OpenKeyList();
        check(text == NO_KEY .. " 30 31 29 32", text);
    end);

    test("the key list holds another specialization's actions too", function()
        Load({ Keyed(1, "F1") });
        Write(4, Keyed(40, "F4"));
        local text = OpenKeyList();
        check(text == "F1 1 | F4 40", text);
    end);

    -- Layers 3 and 4 are the class's first and second specialization. The active one's stand first on
    -- a key, and switching writes nothing to the profile.
    test("a change of specialization reorders a key group with nothing written", function()
        Load();
        Write(3, Keyed(31, "F1"));
        Write(4, Keyed(32, "F1"));
        shim.world.specIndex = 1;
        local store, views = NewRecordedStore();
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            Send(store, { type = "ToggleWindow" });
            check(KeyListText(views[#views]) == "F1 31 32", "in the first: " .. KeyListText(views[#views]));
            shim.world.specIndex = 2;
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnSpecializationChanged);
            store:Flush();
            check(KeyListText(views[#views]) == "F1 32 31", "in the second: " .. KeyListText(views[#views]));
        end);
        shim.world.specIndex = nil;
        StopInputs();
        check(ok, err);
    end);

    test("a heading reads its key as the client writes it", function()
        Load({ Keyed(1, "F1"), Keyed(2, nil) });
        local real = _G.GetBindingText;
        _G.GetBindingText = function(key) return "<" .. key .. ">"; end;
        local ok, text = pcall(OpenKeyList);
        _G.GetBindingText = real;
        check(ok, text);
        check(text == "<F1> 1 | " .. NO_KEY .. " 2", text);
    end);

    test("a key row is the core's name and icon for its action", function()
        shim.world.items[6948] = { name = "Hearthstone", icon = 134414 };
        Load({ { type = Constants.ITEM, value = 6948, key = "F1", seq = 1 } });
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local action = DebindPrivate.GetProfileLayer(1).actions[1];
        local row = list.Row(list.built.itemData[DebindPrivate.CopyOfAction(action)]);
        check(row.icon == 134414, "icon " .. tostring(row.icon));
        check(row.name == DebindPrivate.NameAndIconForAction(action), "name " .. tostring(row.name));
    end);

    --- A key row says one word about itself: the first of these that holds (Overview.KeyRow's RowReason).
    --- The three core answers the steps in the middle ask are stubbed per case, so each case holds one step
    --- on its own; what they answer is the core's own specs'.
    local function Broken(value, key, fields)
        local action = Keyed(value, key, fields);
        action.type, action.value = Constants.MACRO, "DebindNoSuchMacro" .. value;
        return action;
    end

    --- The row views of the key list, by the number a case gave its action (a broken macro's name ends in it).
    local function KeyRows()
        local _, _, views = OpenKeyList();
        local list = views[#views].overview.keyList;
        local rows = {};
        for _, elementData in ipairs(list.built.elements) do
            if (elementData.kind == "item") then
                local value = elementData.item.value;
                rows[type(value) == "number" and value or tonumber(value:match("%d+$"))] = list.Row(elementData);
            end
        end
        return rows;
    end

    --- Runs `body` with these core answers replaced, and puts them back whatever happens.
    local function WithCore(stubs, body)
        local real = {};
        for name, fn in pairs(stubs) do
            real[name], DebindPrivate[name] = DebindPrivate[name], fn;
        end
        local ok, err = pcall(body);
        for name in pairs(stubs) do
            DebindPrivate[name] = real[name];
        end
        check(ok, err);
    end

    --- The number a case gave its action, whatever its value is.
    local function NumberOf(action)
        return type(action.value) == "number" and action.value or tonumber(action.value:match("%d+$"));
    end

    local function Says(row, key)
        return row.reasonText == (key and DebindPrivate.L[key] or nil);
    end

    test("a key row of an arrival says nothing, whatever else holds of it", function()
        Load({ Broken(1, "F1", { arrivalID = 1, disabled = true }) });
        Write(4, Broken(2, "F2", { arrivalID = 1 }));
        WithCore({ ActionHasNoSpell = function() return true; end }, function()
            local rows = KeyRows();
            check(rows[1].reasonText == nil and rows[2].reasonText == nil, "an arrival said " .. tostring(rows[1].reasonText)
                .. " / " .. tostring(rows[2].reasonText));
        end);
    end);

    test("a key row of another specialization's layer says so, ahead of no spell, never runs and a problem", function()
        Load();
        Write(4, Broken(40, "F4", { disabled = true }));
        WithCore({ ActionHasNoSpell = function() return true; end }, function()
            local row = KeyRows()[40];
            check(row.offSpec, "the layer is not off-spec in this world");
            check(Says(row, "ORDER_FLAG_OFFSPEC") and row.reasonIsProblem == false, "said " .. tostring(row.reasonText));
        end);
    end);

    test("a key row with no spell says so, ahead of never runs and a problem", function()
        Load({ Broken(50, "F5", { disabled = true }), Keyed(51, "F6") });
        WithCore({ ActionHasNoSpell = function(action) return NumberOf(action) == 50; end }, function()
            local rows = KeyRows();
            check(Says(rows[50], "ORDER_FLAG_NO_SPELL") and rows[50].reasonIsProblem == false, "said " .. tostring(rows[50].reasonText));
            check(rows[51].reasonText == nil, "a row with a spell said " .. tostring(rows[51].reasonText));
        end);
    end);

    test("a key row that never runs says so for each of its three causes, ahead of a problem", function()
        Load({ Broken(60, "F7", { disabled = true }), Broken(61, "F8"), Broken(62, "F9"), Keyed(63, "F10") });
        WithCore({
            SpecConditionHolds = function(action) return NumberOf(action) ~= 61; end,
            IsUnreachableAction = function(action) return NumberOf(action) == 62; end,
        }, function()
            local rows = KeyRows();
            for _, value in ipairs({ 60, 61, 62 }) do
                check(Says(rows[value], "ORDER_FLAG_UNREACHABLE") and rows[value].reasonIsProblem == false,
                    value .. " said " .. tostring(rows[value].reasonText));
            end
            check(rows[63].reasonText == nil, "a row that runs said " .. tostring(rows[63].reasonText));
        end);
    end);

    test("a key row with a problem says so, and only the rows that take part", function()
        Load({ Broken(70, "F11"), Keyed(71, "F12"), Broken(72, nil) });
        check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        local rows = KeyRows();
        check(Says(rows[70], "ORDER_FLAG_ISSUE") and rows[70].reasonIsProblem == true, "said " .. tostring(rows[70].reasonText));
        check(rows[71].reasonText == nil, "a row without a problem said " .. tostring(rows[71].reasonText));
        check(rows[72].reasonText == nil, "the keyless pile spoke a problem: " .. tostring(rows[72].reasonText));
    end);

    test("the keyless pile's rows take the same order", function()
        Load({ Broken(80, nil, { disabled = true }), Keyed(81, nil) });
        local rows = KeyRows();
        check(Says(rows[80], "ORDER_FLAG_UNREACHABLE"), "a turned-off row in the pile said " .. tostring(rows[80].reasonText));
        check(rows[81].reasonText == nil, "a plain row in the pile said " .. tostring(rows[81].reasonText));
    end);

    -- The shim's druid has four specializations, the account's in layers 3 to 6 and the character's
    -- in 8 to 11. In the initial specialization the character is in none of them.
    test("a layer is off-spec when it is a specialization's other than the one the character is in", function()
        Load();
        local ok, err = pcall(function()
            for _, case in ipairs({ { 2, "3 5 6 8 10 11" }, { Constants.INITIAL_SPEC_INDEX, "3 4 5 6 8 9 10 11" } }) do
                shim.world.specIndex = case[1];
                local off = {};
                for layerID = 1, 11 do
                    if (DebindUI.IsLayerOffSpec(layerID)) then
                        off[#off + 1] = layerID;
                    end
                end
                check(table.concat(off, " ") == case[2], "in specialization " .. case[1] .. ": " .. table.concat(off, " "));
            end
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    -- What the tooltip says of where an action is: whether its layer is off-spec and which
    -- specialization's it is, and on the key list, which mixes layers, the layer itself. The instruction
    -- lines name the presses each list takes: the key list's left click goes to the action's layer.
    test("a row carries its layer for the tooltip, and each list the instruction lines of the presses it takes", function()
        shim.world.specIndex = 2;
        local ok, err = pcall(function()
            Load({ Spell(585, "F1") });
            local general = Copies(1)[1];
            local arcane = Write(3, Spell(17, "F2"));
            local store, views = OpenShowingLayers();
            local layerList = views[#views].overview.layerList;
            local row = layerList.Row(layerList.built.itemData[general]);
            check(row.offSpec == false and row.spec == nil and row.layerID == nil,
                "the general layer's row: " .. tostring(row.offSpec) .. " " .. tostring(row.spec) .. " " .. tostring(row.layerID));
            check(#row.instructionKeys == 2 and row.instructionKeys[1] == "LINE_TOOLTIP_INSTRUCTION_MESSAGE1"
                and row.instructionKeys[2] == "LINE_TOOLTIP_INSTRUCTION_MESSAGE2",
                "the layer list's instruction lines: " .. table.concat(row.instructionKeys, " "));
            Send(store, { type = "ShowLayer", layer = 3 });
            layerList = views[#views].overview.layerList;
            row = layerList.Row(layerList.built.itemData[arcane]);
            check(row.offSpec == true and row.spec == 1, "an off-spec layer's row: " .. tostring(row.offSpec) .. " " .. tostring(row.spec));

            local keyList = views[#views].overview.keyList;
            local keyRow = keyList.Row(keyList.built.itemData[arcane]);
            check(keyRow.layerID == 3 and keyRow.offSpec == true and keyRow.spec == 1,
                "the key list's off-spec row: " .. tostring(keyRow.layerID) .. " " .. tostring(keyRow.offSpec) .. " " .. tostring(keyRow.spec));
            keyRow = keyList.Row(keyList.built.itemData[general]);
            check(keyRow.layerID == 1 and keyRow.offSpec == false, "the key list's general row: " .. tostring(keyRow.layerID));
            check(#keyRow.instructionKeys == 2 and keyRow.instructionKeys[1] == "ORDER_LINE_TOOLTIP_INSTRUCTION_GOTO"
                and keyRow.instructionKeys[2] == "LINE_TOOLTIP_INSTRUCTION_MESSAGE2",
                "the key list's instruction lines: " .. table.concat(keyRow.instructionKeys, " "));
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    -- What a layer row says beyond the name and the icon: the key as it is read, the target, whether the
    -- action is new, and whether it takes part in what the key does for this character. The key list's
    -- rows are a line high and carry none of it.
    local function LayerRowOf(views, copy)
        local layerList = views[#views].overview.layerList;
        return layerList.Row(layerList.built.itemData[copy]);
    end

    test("a layer row reads the key as the reader reads it, and says when the action does not run for this character", function()
        shim.world.specIndex = 2;
        local ok, err = pcall(function()
            Load({ Spell(585, "F1"), { type = Constants.SPELL, value = 586 } });
            local keyed, keyless = unpack(Copies(1));
            local arrival = Write(1, { type = Constants.SPELL, value = 588, key = "F4", seq = 1, arrivalID = 1 });
            local offSpec = Write(3, Spell(17, "F2"));
            local store, views = OpenShowingLayers();

            local row = LayerRowOf(views, keyed);
            check(row.keyText == DebindUI.Core.GetKeyDisplayText("F1"), "keyText " .. tostring(row.keyText));
            check(row.inactive == false and row.keyIssue == nil and row.arrival == false,
                "a live keyed row: " .. tostring(row.inactive) .. " " .. tostring(row.keyIssue) .. " " .. tostring(row.arrival));

            row = LayerRowOf(views, keyless);
            check(row.keyText == nil and row.inactive == true, "a row with no key: " .. tostring(row.keyText) .. " " .. tostring(row.inactive));

            row = LayerRowOf(views, arrival);
            check(row.keyText == DebindUI.Core.GetKeyDisplayText("F4") and row.inactive == true and row.arrival == true,
                "an arrival: " .. tostring(row.keyText) .. " " .. tostring(row.inactive) .. " " .. tostring(row.arrival));
            local keyList = views[#views].overview.keyList;
            local keyRow = keyList.Row(keyList.built.itemData[arrival]);
            check(keyRow.arrival == true and keyRow.inactive == true, "the key list's row of an arrival: "
                .. tostring(keyRow.arrival) .. " " .. tostring(keyRow.inactive));
            keyRow = keyList.Row(keyList.built.itemData[keyed]);
            check(keyRow.arrival == false and keyRow.inactive == false, "the key list's row of a live action: "
                .. tostring(keyRow.arrival) .. " " .. tostring(keyRow.inactive));

            Send(store, { type = "ShowLayer", layer = 3 });
            row = LayerRowOf(views, offSpec);
            check(row.keyText == DebindUI.Core.GetKeyDisplayText("F2") and row.inactive == true,
                "a row of another specialization's layer: " .. tostring(row.keyText) .. " " .. tostring(row.inactive));
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    -- The issue mark needs the action's strongest problem, asked of every row that runs. The key's own is
    -- asked only of one that has a problem: a row with none, most of them, costs one question.
    test("a layer row asks the core for a problem once, and again for the key's only when there is one", function()
        Load({});
        local ruled = Write(1, { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1,
            conditions = { units = { unitframe = { exists = false } } } });
        local clean = Write(1, { type = Constants.SPELL, value = 587, key = "F5", seq = 1 });
        local keyless = Write(1, { type = Constants.SPELL, value = 586 });
        local _, views = OpenShowingLayers();
        local asked = {};
        local real = DebindPrivate.GetBindingIssue;
        DebindPrivate.GetBindingIssue = function(...)
            asked[#asked + 1] = select(2, ...) or "any";
            return real(...);
        end;
        local ok, err = pcall(function()
            LayerRowOf(views, ruled);
            check(#asked == 2 and asked[1] == "any" and asked[2] == "key", "asked of a row with a problem: " .. table.concat(asked, " "));
            asked = {};
            LayerRowOf(views, clean);
            check(#asked == 1 and asked[1] == "any", "asked of a row with none: " .. table.concat(asked, " "));
            asked = {};
            LayerRowOf(views, keyless);
            check(#asked == 0, "asked of a row that does not run: " .. table.concat(asked, " "));
        end);
        DebindPrivate.GetBindingIssue = real;
        check(ok, err);
    end);

    -- The marks a row stands: Hover Cast on the pointed unit, conditions set, and a problem. A skip is
    -- unmarked (owner, 2026-10-11), and an action that does not run has no problem told of it.
    test("a layer row says which marks stand", function()
        Load({});
        local plain = Write(1, { type = Constants.SPELL, value = 585, key = "F1", seq = 1 });
        local pointed = Write(1, { type = Constants.SPELL, value = 586, key = "F2", seq = 1, casting = { hoverCast = "cast" } });
        local skipped = Write(1, { type = Constants.SPELL, value = 587, key = "F3", seq = 1, casting = { hoverCast = "skip" } });
        local conditional = Write(1, { type = Constants.SPELL, value = 588, key = "F4", seq = 1,
            conditions = { units = { target = { exists = true } } } });
        local off = Write(1, { type = Constants.SPELL, value = 589, key = "F5", seq = 1,
            conditions = { units = { target = { disabled = true, reaction = Constants.REACTION_HARM } } } });
        local ruled = Write(1, { type = Constants.SPELL, value = 590, key = "BUTTON1", seq = 1,
            conditions = { units = { unitframe = { exists = false } } } });
        local ruledKeyless = Write(1, { type = Constants.SPELL, value = 591,
            conditions = { units = { unitframe = { exists = false } } } });
        local _, views = OpenShowingLayers();
        local function Marks(copy)
            local row = LayerRowOf(views, copy);
            return (row.hover and "h" or "-") .. (row.conditional and "c" or "-") .. (row.issue and "i" or "-");
        end
        check(Marks(plain) == "---", "a plain action: " .. Marks(plain));
        check(Marks(pointed) == "h--", "Hover Cast on the pointed unit: " .. Marks(pointed));
        check(Marks(skipped) == "---", "Hover Cast skipped: " .. Marks(skipped));
        check(Marks(conditional) == "-c-", "a condition set: " .. Marks(conditional));
        check(Marks(off) == "---", "a unit row switched off: " .. Marks(off));
        check(Marks(ruled) == "hci", "a problem, the bare click and a condition: " .. Marks(ruled));
        check(Marks(ruledKeyless) == "-c-", "a problem told of an action that does not run: " .. Marks(ruledKeyless));
    end);

    test("a layer row tells the key's own problem at the key, and only for an action that runs", function()
        local ruledOut = { type = Constants.SPELL, value = 585, key = "BUTTON1", seq = 1,
            conditions = { units = { unitframe = { exists = false } } } };
        local calm = { type = Constants.SPELL, value = 586, key = "F2", seq = 1 };
        Load({});
        local ruled, quiet = Write(1, ruledOut), Write(1, calm);
        local arrivedRuled = Write(1, { type = Constants.SPELL, value = 587, key = "BUTTON1", seq = 1, arrivalID = 1,
            conditions = { units = { unitframe = { exists = false } } } });
        local _, views = OpenShowingLayers();

        local row = LayerRowOf(views, ruled);
        check(row.keyIssue == Constants.BINDING_ISSUE_KEY_RULED_OUT and row.inactive == false,
            "the key's problem: " .. tostring(row.keyIssue));
        row = LayerRowOf(views, quiet);
        check(row.keyIssue == nil, "a problem told of a row without one: " .. tostring(row.keyIssue));
        row = LayerRowOf(views, arrivedRuled);
        check(row.inactive == true and row.keyIssue == nil, "a problem told of a row that does not run: " .. tostring(row.keyIssue));
    end);

    -- Whether a neighbour covers an action is read off the last rebuild (IsUnreachableAction), which
    -- lands a frame after the profile change that asked for it: the rows on screen are drawn again then.
    test("the core's finished rebuild reaches the store and draws the lists, and not the window", function()
        local store, Subscriber = BuiltStore();
        local window, layerList, keyList = Subscriber(Views.Window.nodes), Subscriber(Views.LayerList.nodes), Subscriber(Views.KeyList.nodes);
        store:Flush();
        local build = store.model.state.inputs.build;
        WithInputs(store, function()
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnBindingsUpdated);
            store:Flush();
        end);
        check(build ~= nil and store.model.state.inputs.build == build + 1, "the build input is " .. tostring(store.model.state.inputs.build));
        check(layerList.draws == 2 and keyList.draws == 2, "the lists drew " .. layerList.draws .. " and " .. keyList.draws);
        check(window.draws == 1, "the window drew " .. window.draws);
    end);

    -- The notice that changes wait for the end of a fight is drawn from the core's flag, which is cleared
    -- with no signal of its own: the rebuild it owes finishes with OnBindingsUpdated, and that draw is
    -- the one that reads the flag cleared.
    test("a refused rebuild reaches the store, and the notice follows the core's flag through the finished rebuild", function()
        local store = BuiltStore();
        local drawn = {};
        store:Subscribe(drawn, Views.CombatNotice.nodes, function(model)
            drawn[#drawn + 1] = Views.CombatNotice.View(model).suspended;
        end);
        store:Flush();
        check(drawn[#drawn] == false, "the notice stands with nothing owed");
        local real = DebindPrivate.updateBindingsSuspended;
        WithInputs(store, function()
            DebindPrivate.updateBindingsSuspended = true;
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnBindingsSuspended);
            store:Flush();
            check(drawn[#drawn] == true, "the notice is not drawn for a refused rebuild");
            DebindPrivate.updateBindingsSuspended = nil;
            DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnBindingsUpdated);
            store:Flush();
            check(drawn[#drawn] == false, "the notice stays after the owed rebuild finished");
        end);
        DebindPrivate.updateBindingsSuspended = real;
    end);

    -- A name the core answers arrives with nothing written: here an item the cache did not have yet,
    -- whose icon answers before the load and whose name only after it (measured 2026-10-21). The
    -- window calls Inputs.SendNameAndIconChanged for a table event (Frames/Window.lua), and a row for
    -- a load it asked for (Frames/Templates.lua). The rows are asked inside the render, as a row on
    -- screen would be.
    test("a name-and-icon fact renders the rows with the name the load brought, building no list again", function()
        shim.world.items[6949] = { name = "Scroll of Return", icon = 134414 };
        shim.world.uncachedItems[6949] = true;
        local savedMain = DebindUI.GetUIVars().main;
        local ok, err = pcall(function()
            Load({ { type = Constants.ITEM, value = 6949, key = "F1", seq = 1 } });
            local action = Copies(1)[1];
            local drawn = {};
            local store, views = NewRecordedStore(function(_, view)
                local layerList, keyList = view.overview.layerList, view.overview.keyList;
                drawn[#drawn + 1] = {
                    layer = layerList.Row(layerList.built.itemData[action]),
                    key = keyList.Row(keyList.built.itemData[action]),
                };
            end);
            -- The name sort reads names, so its list is built again by this fact (the next test).
            DebindUI.GetUIVars().main = { binSort = "added" };
            Send(store, { type = "ToggleWindow" });
            local first = drawn[1].layer;
            check(not first.name:find("Scroll of Return", 1, true) and first.icon == 134414,
                "the uncached item was drawn as " .. first.name .. " with " .. tostring(first.icon));
            local model, inputs = store.model, store.model.state.inputs;
            local layerBuild, keyBuild, profile = model.lists.layerList(model), model.lists.keyList(model), inputs.profile;
            shim.world.uncachedItems[6949] = nil;
            DebindUI.Inputs.SendNameAndIconChanged(store);
            store:Flush();
            local rows = drawn[#drawn];
            check(#views == 2, "renders: " .. #views);
            check(rows.layer.name:find("Scroll of Return", 1, true), "the layer row is drawn as " .. rows.layer.name);
            check(rows.key.name:find("Scroll of Return", 1, true), "the key row is drawn as " .. rows.key.name);
            check(model.lists.layerList(model) == layerBuild and model.lists.keyList(model) == keyBuild, "a list was built again");
            check(inputs.profile == profile, "the profile input moved");
        end);
        DebindUI.GetUIVars().main = savedMain;
        shim.world.items[6949], shim.world.uncachedItems[6949] = nil, nil;
        check(ok, err);
    end);

    --- The window open on the general layer, with a press as the layer list's rows hand it on and a
    --- way to show another layer. KeyPicked() is which spell ids the last render drew picked in the key
    --- list, asked inside the render.
    local function OpenOnBoth(general)
        Load(general);
        local drawn;
        local store, views = NewRecordedStore(function(_, view)
            local list, out = view.overview.keyList, {};
            for _, elementData in ipairs(list.built.elements) do
                if (elementData.kind == "item" and list.Row(elementData).picked) then
                    out[#out + 1] = tostring(elementData.item.value);
                end
            end
            drawn = table.concat(out, " ");
        end);
        store.handlers.ShowLayer = Store.Intent(function(model, command)
            DebindUI.Overview.SetLayer(model.state.overview, command.layer);
        end);
        Send(store, { type = "ToggleWindow" });
        local function PressLayerRow(action, modifiers)
            Send(store, LayerPress(action, modifiers));
        end
        return store, PressLayerRow, function() return drawn; end, views;
    end

    test("an action picked in the layer list is drawn picked in the key list", function()
        local store, PressLayerRow, KeyPicked = OpenOnBoth({ Keyed(1, "F1"), Keyed(2, "F2"), Keyed(3, nil) });
        local actions = Copies(1);
        PressLayerRow(actions[2]);
        check(KeyPicked() == "2", "drawn picked in the key list: " .. KeyPicked());
        PressLayerRow(actions[3], { ctrl = true });
        check(KeyPicked() == "2 3", "drawn picked in the key list: " .. KeyPicked());
        local set = store.model.state.overview.selection.set;
        check(SetIs(set, { actions[2], actions[3] }), "the set holds other picks than the two");
    end);

    -- What the layer tabs will stand on: R10, changing the layer keeps the selection.
    test("a pick in the layer list outlives a rebuild of that list that no longer holds it, as the key list still does", function()
        local store, PressLayerRow, KeyPicked = OpenOnBoth({ Keyed(1, "F1"), Keyed(2, "F2") });
        Write(2, Keyed(3, "F3"));
        -- The write is announced as ProfileWritten would: the key list kept across it is out of date.
        Send(store, { type = "ProfileChanged" });
        local picked = Copies(1)[1];
        PressLayerRow(picked);
        Send(store, { type = "ShowLayer", layer = 2 });
        local overview = store.model.state.overview;
        check(not DebindUI.ItemList.Contains(store.model.lists.layerList(store.model), picked), "the layer list still holds it");
        check(overview.selection.set:Has(picked), "the pick was let go when the layer list was built again");
        check(overview.selection.current == picked, "current was let go");
        check(KeyPicked() == "1", "drawn picked in the key list: " .. KeyPicked());
    end);

    -- ScrollBox keeps a frame only for the same elementData (ItemList.lua's header), so a heading that
    -- stays has to stay the same table when its group gains a row.
    test("a heading keeps its elementData when its group gains an action", function()
        Load({ Keyed(50, "F5") });
        local store, views = NewRecordedStore();
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(function()
            Send(store, { type = "ToggleWindow" });
            local heading = views[#views].overview.keyList.built.elements[1];
            Write(1, Keyed(51, "F5", { seq = 2 }));
            store:Flush();
            local view = views[#views];
            check(KeyListText(view) == "F5 50 51", KeyListText(view));
            check(view.overview.keyList.built.elements[1] == heading, "the heading is a new table");
        end);
        StopInputs();
        check(ok, err);
    end);

    ---------------------------------------------------------------------------
    -- The key list's presses, and the right click on either list
    ---------------------------------------------------------------------------

    local RIGHT = { button = "RightButton" };

    local function KeyPress(kind, key, modifiers)
        return { type = "PressRow", list = "keyList", kind = kind, key = key, modifiers = WithButton(modifiers) };
    end

    --- The window open on `actions` in the general layer, and their copies.
    local function OpenKeyed(actions)
        Load(actions);
        local store = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        return store, Copies(1);
    end

    local function KeyedThree()
        return { Keyed(1, "F1"), Keyed(2, "F1", { seq = 2 }), Keyed(3, "F2") };
    end

    test("a press on the key list picks by the rules the layer list picks by", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        Send(store, KeyPress("item", a[1]));
        check(SetIs(sel.set, { a[1] }) and sel.current == a[1], "a plain press did not fold onto the row");
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        check(SetIs(sel.set, { a[1], a[3] }), "CTRL did not add the row");
        Send(store, KeyPress("header", "F1/nil"));
        check(SetIs(sel.set, { a[1], a[2] }) and sel.anchorList == "keyList" and sel.anchorGroup == "F1/nil",
            "a heading did not pick its group");
        Send(store, KeyPress("header", "F1/nil"));
        check(SetIs(sel.set, {}), "a heading pressed over its whole group did not let go");
        check(store.model.state.overview.menuRequest == nil, "a left press set a menu request");
    end);

    test("a right click on a row outside what is picked folds the selection onto it and asks for its menu", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        Send(store, KeyPress("item", a[1]));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, KeyPress("item", a[2], RIGHT));
        local sel = overview.selection;
        check(SetIs(sel.set, { a[2] }) and sel.current == a[2] and sel.anchorItem == a[2],
            "the selection was not folded onto the row");
        local request = overview.menuRequest;
        check(request and request.list == "keyList" and request.kind == "item" and request.key == a[2],
            "request: " .. tostring(request and (request.list .. " " .. request.kind)));
    end);

    -- The menu aims at the set, and the pick it stands in is the one on screen: a pick of the other
    -- list counts.
    test("a right click on a row inside two or more picked leaves the selection as it is", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        Send(store, LayerPress(a[1]));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, LayerPress(a[1], RIGHT));
        local sel = overview.selection;
        check(SetIs(sel.set, { a[1], a[3] }), "the selection was folded");
        check(sel.current == a[3] and sel.anchorItem == a[3], "current or the anchor moved");
        local request = overview.menuRequest;
        check(request and request.list == "layerList" and request.key == a[1], "request: " .. tostring(request));
    end);

    -- One picked is not two or more: current and the anchor, which CTRL left on a row it took out,
    -- come to the row the menu is on.
    test("a right click on the only row picked asks for its menu, and makes the row current", function()
        local store, a = OpenKeyed(KeyedThree());
        Send(store, KeyPress("item", a[2]));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, KeyPress("item", a[2], RIGHT));
        local overview = store.model.state.overview;
        local sel = overview.selection;
        check(SetIs(sel.set, { a[2] }), "the pick moved");
        check(sel.current == a[2] and sel.anchorItem == a[2], "current or the anchor stayed where CTRL left them");
        check(overview.menuRequest and overview.menuRequest.key == a[2], "no request");
    end);

    test("a right click on a heading picks its group, and picking it already does not let it go", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        local sel = overview.selection;
        Send(store, KeyPress("item", a[3]));
        Send(store, KeyPress("header", "F1/nil", RIGHT));
        check(SetIs(sel.set, { a[1], a[2] }) and sel.anchorGroup == "F1/nil" and sel.current == a[1],
            "the group was not picked");
        local first = overview.menuRequest;
        check(first and first.list == "keyList" and first.kind == "header" and first.key == "F1/nil", "no request");
        Send(store, KeyPress("header", "F1/nil", RIGHT));
        check(SetIs(sel.set, { a[1], a[2] }), "a second right click let the group go");
        check(overview.menuRequest ~= first and overview.menuRequest.key == "F1/nil",
            "a second right click did not make a request of its own");
    end);

    test("a right click on a heading replaces several picks of rows and of the other list with its group", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        Send(store, LayerPress(a[1]));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, KeyPress("header", "F1/nil", RIGHT));
        check(SetIs(sel.set, { a[1], a[2] }), "the picks outside the group were kept");
    end);

    test("a right click on a heading does not read CTRL or SHIFT", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        Send(store, KeyPress("item", a[3]));
        Send(store, KeyPress("header", "F1/nil", { button = "RightButton", ctrl = true, shift = true }));
        check(SetIs(sel.set, { a[1], a[2] }), "the modifiers were read");
    end);

    ---------------------------------------------------------------------------
    -- The order a menu acts on the picks in (Overview.PickedInOrder)
    ---------------------------------------------------------------------------

    --- Two keyless actions in the general layer and one in the character layer. The key list meets
    --- the general layer's first, so a layer list on the character tab and the key list order the three
    --- differently. Answers the store and the copies.
    local function OpenKeylessInTwoLayers()
        Load({ Keyed(201), Keyed(202) });
        local own = Write(7, Keyed(203));
        local store = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local general = Copies(1);
        return store, general[1], general[2], own;
    end

    local function PickAll(store, g1, g2, own)
        Send(store, LayerPress(g2));
        Send(store, LayerPress(g1, { ctrl = true }));
        Send(store, KeyPress("item", own, { ctrl = true }));
    end

    test("the picks come in the order of the list the menu opened in, then the other list's", function()
        local store, g1, g2, own = OpenKeylessInTwoLayers();
        Send(store, { type = "PickLayerTab", tab = 2 });
        Send(store, LayerPress(own));
        Send(store, KeyPress("item", g2, { ctrl = true }));
        Send(store, KeyPress("item", g1, { ctrl = true }));
        local model = store.model;
        local inLayerList = DebindUI.Overview.PickedInOrder(model, "layerList");
        check(#inLayerList == 3 and inLayerList[1] == own and inLayerList[2] == g1 and inLayerList[3] == g2,
            "layer list order");
        local inKeyList = DebindUI.Overview.PickedInOrder(model, "keyList");
        check(#inKeyList == 3 and inKeyList[1] == g1 and inKeyList[2] == g2 and inKeyList[3] == own,
            "key list order");
    end);

    test("a pick both lists hold comes once, and the order does not follow the order picked", function()
        local store, g1, g2, own = OpenKeylessInTwoLayers();
        PickAll(store, g1, g2, own);
        local picked = DebindUI.Overview.PickedInOrder(store.model, "layerList");
        local seen = {};
        for _, copy in ipairs(picked) do
            check(not seen[copy], "a copy came twice");
            seen[copy] = true;
        end
        check(picked[1] == g1, "g2 was picked first and came first");
    end);

    test("PickedInOrder over a heading's group is the group in the order it fires", function()
        local store, a = OpenKeyed(KeyedThree());
        Send(store, KeyPress("header", "F1/nil", RIGHT));
        local picked = DebindUI.Overview.PickedInOrder(store.model, "keyList");
        check(#picked == 2 and picked[1] == a[1] and picked[2] == a[2], "the group was not in its order");
    end);

    -- A request is the right click's ask for a menu on what it picked. A press after it in the flush
    -- changes the picks, and a request left standing would open the menu on the row clicked first over
    -- the picks of the second.
    test("a press after a right click, in the same flush, takes the request back", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        store:Dispatch(KeyPress("item", a[1], RIGHT));
        store:Dispatch(KeyPress("item", a[1], { ctrl = true }));
        store:Flush();
        check(overview.menuRequest == nil, "a ctrl-click that took the row out left the request");
        store:Dispatch(KeyPress("item", a[1], RIGHT));
        store:Dispatch(KeyPress("item", a[3]));
        store:Flush();
        check(overview.menuRequest == nil, "a click on another row left the request on the first");
        store:Dispatch(KeyPress("header", "F1/nil", RIGHT));
        store:Dispatch(KeyPress("header", "F2/nil"));
        store:Flush();
        check(overview.menuRequest == nil, "a press on a heading left the request");
    end);

    test("a right click after a right click replaces the request, and a press before it changes nothing", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        store:Dispatch(KeyPress("item", a[3]));
        store:Dispatch(KeyPress("item", a[1], RIGHT));
        store:Dispatch(KeyPress("item", a[2], RIGHT));
        store:Flush();
        check(overview.menuRequest and overview.menuRequest.key == a[2], "the last right click is not the request");
    end);

    test("a list's view carries the request for its own list only, and the picks to open the menu over", function()
        Load(KeyedThree());
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local a = Copies(1);
        Send(store, KeyPress("item", a[3], RIGHT));
        local overview = store.model.state.overview;
        local view = views[#views].overview;
        check(view.keyList.menuRequest == overview.menuRequest and overview.menuRequest ~= nil, "the key list does not carry its request");
        check(view.layerList.menuRequest == nil, "the other list carries a request that is not its own");
        local picks = view.keyList.Picks();
        check(#picks == 1 and picks[1] == a[3], "the picks of the menu");
        Send(store, LayerPress(a[1], RIGHT));
        view = views[#views].overview;
        check(view.layerList.menuRequest == overview.menuRequest and view.keyList.menuRequest == nil, "the request did not move to the layer list");
        Send(store, { type = "CloseWindow" });
        check(overview.menuRequest == nil, "the request outlived the window");
    end);

    test("PickedInOrder refuses a list that is none", function()
        local store = OpenKeyed(KeyedThree());
        local ok, err = pcall(DebindUI.Overview.PickedInOrder, store.model, "nowhere");
        check(not ok and tostring(err):find("which is no list", 1, true), "a list that is none was taken: " .. tostring(err));
    end);

    test("a right click on a row the flush's profile write took out asks for nothing and picks nothing", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            Send(store, KeyPress("item", a[1]));
            local overview = store.model.state.overview;
            DebindPrivate.DeleteActions({ a[2] });
            store:Dispatch(KeyPress("item", a[2], RIGHT));
            store:Dispatch(KeyPress("header", "F9/nil", RIGHT));
            store:Flush();
            check(overview.menuRequest == nil, "a request was set for a row that is gone");
            check(SetIs(overview.selection.set, { a[1] }), "the selection moved");
        end);
    end);

    test("a press with a button no row takes is an error that names it", function()
        local store, a = OpenKeyed(KeyedThree());
        local err = Raised(store, KeyPress("item", a[1], { button = "MiddleButton" }));
        check(err and err:find("MiddleButton", 1, true), "error: " .. tostring(err));
    end);

    -- A frame that forgets the button would turn its right clicks into selection.
    test("a press that carries no button is an error, with modifiers or without", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        for _, modifiers in ipairs({ { ctrl = true }, false }) do
            local command = { type = "PressRow", list = "keyList", kind = "item", key = a[1], modifiers = modifiers or nil };
            local err = Raised(store, command);
            check(err and err:find("no button", 1, true), "error: " .. tostring(err));
        end
        check(SetIs(sel.set, {}), "a press with no button picked");
    end);

    -- The request is one the window's click made; nobody is left to handle it once the window is gone.
    test("a right click and a close in one flush leave no request for the window to open with", function()
        for _, close in ipairs({ "CloseWindow", "ToggleWindow" }) do
            local store, a = OpenKeyed(KeyedThree());
            local overview = store.model.state.overview;
            store:Dispatch(KeyPress("item", a[1], RIGHT));
            store:Dispatch({ type = close });
            store:Flush();
            check(not store.model.state.window.open, close .. " left the window open");
            check(overview.menuRequest == nil, close .. " left the request");
            Send(store, { type = "ToggleWindow" });
            check(overview.menuRequest == nil, "the window opened with a request standing");
        end
    end);

    test("a window closed after a request was handled leaves none either", function()
        local store, a = OpenKeyed(KeyedThree());
        Send(store, KeyPress("item", a[1], RIGHT));
        check(store.model.state.overview.menuRequest ~= nil, "no request to begin with");
        Send(store, { type = "CloseWindow" });
        check(store.model.state.overview.menuRequest == nil, "the request outlived the window");
    end);

    test("a profile change takes back a menu request on a row or a group that is gone, and keeps one that stands", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local overview = store.model.state.overview;
            Send(store, KeyPress("item", a[1], RIGHT));
            local onRow = overview.menuRequest;
            DebindPrivate.DeleteActions({ a[3] });
            store:Flush();
            check(overview.menuRequest == onRow, "a request on a row that stays was taken back");
            DebindPrivate.DeleteActions({ a[1] });
            store:Flush();
            check(overview.menuRequest == nil, "a request on a deleted row stayed");
            Send(store, KeyPress("header", "F1/nil", RIGHT));
            local onGroup = overview.menuRequest;
            Write(1, Keyed(4, "F1", { seq = 3 }));
            store:Flush();
            check(overview.menuRequest == onGroup, "a request on a group that stays was taken back");
            DebindPrivate.DeleteActions(Copies(1));
            store:Flush();
            check(overview.menuRequest == nil, "a request on a group that is gone stayed");
        end);
    end);

    test("PickActions makes the actions it is given the picks, the current one and the anchor, and lets the rest go", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        Send(store, KeyPress("item", a[1]));
        Send(store, KeyPress("item", a[3], { ctrl = true }));
        Send(store, { type = "PickActions", actions = { a[2], a[3] } });
        check(SetIs(sel.set, { a[2], a[3] }), "the picks are not the two actions");
        check(sel.current == a[2] and sel.anchorItem == a[2] and sel.anchorGroup == nil, "current or the anchor did not move to the first");
    end);

    test("PickActions takes back a menu request, as a press does", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        Send(store, KeyPress("item", a[1], RIGHT));
        check(overview.menuRequest ~= nil, "no request to begin with");
        Send(store, { type = "PickActions", actions = { a[2] } });
        check(overview.menuRequest == nil, "the request outlived the picks it was made on");
    end);

    test("PickActions with no actions is an error and picks nothing", function()
        local store, a = OpenKeyed(KeyedThree());
        local sel = store.model.state.overview.selection;
        Send(store, KeyPress("item", a[1]));
        for _, actions in ipairs({ {}, false }) do
            local err = Raised(store, { type = "PickActions", actions = actions or nil });
            check(err and err:find("PickActions with no actions", 1, true), "error: " .. tostring(err));
        end
        check(SetIs(sel.set, { a[1] }), "the picks moved");
    end);

    -- CopyActions announces the write before it answers, so ProfileChanged is queued ahead of the pick
    -- and the copies it answers are in the data when ForgetGone runs.
    test("the copies a copy made are the picks after the flush that announced the write", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local sel = store.model.state.overview.selection;
            Send(store, KeyPress("item", a[1]));
            local made = DebindPrivate.CopyActions({ a[1] }, 1);
            store:Dispatch({ type = "PickActions", actions = made });
            store:Flush();
            check(#made == 1 and made[1] ~= a[1], "the copy made no new action");
            check(SetIs(sel.set, made) and sel.current == made[1], "the picks are not the copy");
            local picked = DebindUI.Overview.PickedInOrder(store.model, "keyList", true);
            check(#picked == 1 and picked[1] == made[1], "the copy is not among the picks the lists hold");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The request to show a row (layerReveal, keyReveal), made by a copy
    ---------------------------------------------------------------------------

    --- The copies of `a[1]` and `a[2]` made in `layerID`, as Copy to answers them.
    local function CopiedTo(a, layerID)
        return DebindPrivate.CopyActions({ a[1], a[2] }, layerID);
    end

    test("a pick that names the layer list asks it to show the first copy when the copies are in the layer on screen", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local overview = store.model.state.overview;
            local made = CopiedTo(a, overview.layer);
            Send(store, { type = "PickActions", actions = made, reveal = "layerList" });
            check(overview.layerReveal and overview.layerReveal.key == made[1], "the layer list was not asked for the first copy");
            check(overview.keyReveal == nil, "the key list was asked as well");
        end);
    end);

    test("a pick that names the layer list asks for nothing when the copies went to a layer that is not on screen", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local overview = store.model.state.overview;
            local made = CopiedTo(a, 2);
            check(overview.layer ~= 2, "layer 2 is on screen");
            Send(store, { type = "PickActions", actions = made, reveal = "layerList" });
            check(overview.layerReveal == nil and overview.keyReveal == nil, "a request was made for a layer not on screen");
            check(SetIs(overview.selection.set, made), "the copies are not the picks");
        end);
    end);

    test("a pick that names the key list asks it to show the first copy whatever layer they went to", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local overview = store.model.state.overview;
            for _, layerID in ipairs({ overview.layer, 2 }) do
                local made = CopiedTo(a, layerID);
                Send(store, { type = "PickActions", actions = made, reveal = "keyList" });
                check(overview.keyReveal and overview.keyReveal.key == made[1], "the key list was not asked for the first copy in layer " .. layerID);
                check(overview.layerReveal == nil, "the layer list was asked as well");
            end
        end);
    end);

    test("a pick that names no list asks for nothing, and one that names a list that is none is an error that picks nothing", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        Send(store, KeyPress("item", a[1]));
        Send(store, { type = "PickActions", actions = { a[2] } });
        check(overview.layerReveal == nil and overview.keyReveal == nil, "a request with no list named");
        local err = Raised(store, { type = "PickActions", actions = { a[3] }, reveal = "nowhere" });
        check(err and err:find("nowhere", 1, true), "error: " .. tostring(err));
        check(SetIs(overview.selection.set, { a[2] }), "the picks moved");
    end);

    test("a list's view carries the reveal request of its own list only", function()
        Load(KeyedThree());
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local a = Copies(1);
        local overview = store.model.state.overview;
        Send(store, { type = "PickActions", actions = { a[2] }, reveal = "keyList" });
        local view = views[#views].overview;
        check(view.keyList.reveal == overview.keyReveal and overview.keyReveal ~= nil, "the key list does not carry its request");
        check(view.layerList.reveal == nil, "the layer list carries a request that is not its own");
        Send(store, { type = "PickActions", actions = { a[3] }, reveal = "layerList" });
        view = views[#views].overview;
        check(view.layerList.reveal == overview.layerReveal and overview.layerReveal ~= nil, "the layer list does not carry its request");
        check(view.keyList.reveal == nil, "the key list kept a request a later pick took back");
    end);

    test("a later press, a later pick and the window closing take back a reveal request", function()
        local store, a = OpenKeyed(KeyedThree());
        local overview = store.model.state.overview;
        local function Ask()
            Send(store, { type = "PickActions", actions = { a[2] }, reveal = "keyList" });
            check(overview.keyReveal ~= nil, "no request to begin with");
        end
        for _, modifiers in ipairs({ {}, RIGHT }) do
            Ask();
            Send(store, KeyPress("item", a[3], modifiers));
            check(overview.keyReveal == nil, "a press left the request");
        end
        Ask();
        Send(store, LayerPress(a[3], RIGHT));
        check(overview.keyReveal == nil, "a press on the layer list left the request");
        Ask();
        Send(store, { type = "PickActions", actions = { a[1] } });
        check(overview.keyReveal == nil, "a pick that names no list left the request");
        Ask();
        local first = overview.keyReveal;
        Send(store, { type = "PickActions", actions = { a[2] }, reveal = "keyList" });
        check(overview.keyReveal ~= first and overview.keyReveal.key == a[2], "a second pick did not make a request of its own");
        Send(store, { type = "PickActions", actions = { a[1] }, reveal = "layerList" });
        check(overview.keyReveal == nil and overview.layerReveal ~= nil, "a pick for the other list left the first request");
        Send(store, { type = "CloseWindow" });
        check(overview.layerReveal == nil and overview.keyReveal == nil, "the window closed with a request standing");
    end);

    -- A request is acted on at the first draw after it is set and the binder remembers the table
    -- (ListBinder), so a tab pressed later meets one already handled. Ending it here as well would
    -- change no outcome; this holds the model to leaving the table alone.
    test("a layer change leaves the menu request and each reveal request standing", function()
        local cases = {
            { "menuRequest", function(store, a) Send(store, KeyPress("item", a[3], RIGHT)); end },
            { "layerReveal", function(store, a) Send(store, { type = "PickActions", actions = { a[2] }, reveal = "layerList" }); end },
            { "keyReveal", function(store, a) Send(store, { type = "PickActions", actions = { a[2] }, reveal = "keyList" }); end },
        };
        for _, case in ipairs(cases) do
            for _, tab in ipairs({ { type = "PickLayerTab", tab = 2 }, { type = "PickSideTab", side = 2 } }) do
                local store, a = OpenKeyed(KeyedThree());
                WithInputs(store, function()
                    local overview = store.model.state.overview;
                    case[2](store, a);
                    local request, layerBefore = overview[case[1]], overview.layer;
                    check(request ~= nil, case[1] .. ": no request to begin with");
                    Send(store, tab);
                    check(overview.layer ~= layerBefore, case[1] .. ": " .. tab.type .. " did not change the layer");
                    check(overview[case[1]] == request, case[1] .. ": " .. tab.type .. " took the request back");
                end);
            end
        end
    end);

    test("a profile change takes back a reveal request on a row that is gone, and keeps one that stands", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local overview = store.model.state.overview;
            Send(store, { type = "PickActions", actions = { a[2] }, reveal = "keyList" });
            local request = overview.keyReveal;
            DebindPrivate.DeleteActions({ a[3] });
            store:Flush();
            check(overview.keyReveal == request, "a request on a row that stays was taken back");
            DebindPrivate.DeleteActions({ a[2] });
            store:Flush();
            check(overview.keyReveal == nil, "a request on a deleted row stayed");
            Send(store, { type = "PickActions", actions = { a[1] }, reveal = "layerList" });
            DebindPrivate.DeleteActions({ a[1] });
            store:Flush();
            check(overview.layerReveal == nil, "a layer list request on a deleted row stayed");
        end);
    end);

    ---------------------------------------------------------------------------
    -- A plain left click on an action shows it in the other list
    ---------------------------------------------------------------------------

    --- The window open on the general layer with `KeyedThree` in it, and one more action in layer 4.
    local function OpenOnTwoLayers()
        Load(KeyedThree());
        local there = Write(4, Keyed(4, "F3"));
        local store = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        check(store.model.state.overview.layer == 1, "the premise: the general layer is on screen");
        return store, Copies(1), there;
    end

    test("a plain click in the key list goes to the action's layer and asks the layer list for its row", function()
        local store, a, there = OpenOnTwoLayers();
        local overview = store.model.state.overview;
        Send(store, KeyPress("item", there));
        check(overview.layer == 4, "the layer is " .. overview.layer);
        check(overview.layerReveal ~= nil and overview.layerReveal.key == there, "the layer list was not asked for the row");
        check(overview.keyReveal == nil, "the list clicked was asked to scroll");
        check(SetIs(overview.selection.set, { there }), "the action is not the pick");
        -- What a click on a tab remembers: the account side tab the character tab comes back to.
        local class = Write(2, Keyed(5, "F4"));
        Send(store, { type = "ProfileChanged" });
        Send(store, KeyPress("item", class));
        check(overview.accountBase == 2, "the account tab would come back to side tab " .. overview.accountBase);
        -- SHIFT measures from the row clicked, though the layer list went elsewhere meanwhile.
        Send(store, KeyPress("item", a[1]));
        Send(store, KeyPress("item", a[3], { shift = true }));
        check(SetIs(overview.selection.set, { a[1], a[2], a[3] }), "SHIFT did not measure from the row clicked");
    end);

    test("a plain click in the layer list asks the key list for the row", function()
        local store, a = OpenOnTwoLayers();
        local overview = store.model.state.overview;
        Send(store, LayerPress(a[2]));
        check(overview.keyReveal ~= nil and overview.keyReveal.key == a[2], "the key list was not asked for the row");
        check(overview.layerReveal == nil and overview.layer == 1, "the list clicked was moved");
    end);

    test("a click on the one row already picked shows it again", function()
        local store, a, there = OpenOnTwoLayers();
        local overview = store.model.state.overview;
        Send(store, LayerPress(a[2]));
        local first = overview.keyReveal;
        Send(store, LayerPress(a[2]));
        check(overview.keyReveal ~= nil and overview.keyReveal ~= first, "the key list was not asked again");
        Send(store, KeyPress("item", there));
        first = overview.layerReveal;
        Send(store, { type = "PickLayerTab", tab = 1 });
        Send(store, KeyPress("item", there));
        check(overview.layer == 4, "the layer is " .. overview.layer);
        check(overview.layerReveal ~= nil and overview.layerReveal ~= first, "the layer list was not asked again");
    end);

    test("only a plain left click on an action moves the other list", function()
        local store, a, there = OpenOnTwoLayers();
        local overview = store.model.state.overview;
        Send(store, KeyPress("item", a[1]));
        check(overview.layerReveal ~= nil, "a plain click asked for nothing");
        for name, press in pairs({
            ["CTRL"] = KeyPress("item", there, { ctrl = true }),
            ["SHIFT"] = KeyPress("item", there, { shift = true }),
            ["CTRL and SHIFT"] = KeyPress("item", there, { ctrl = true, shift = true }),
            ["a right click"] = KeyPress("item", there, RIGHT),
            ["a heading"] = KeyPress("header", "F3/nil"),
            ["CTRL in the layer list"] = LayerPress(a[2], { ctrl = true }),
            ["SHIFT in the layer list"] = LayerPress(a[2], { shift = true }),
            ["a right click in the layer list"] = LayerPress(a[2], RIGHT),
        }) do
            Send(store, press);
            check(overview.layer == 1, name .. " went to layer " .. overview.layer);
            check(overview.layerReveal == nil and overview.keyReveal == nil, name .. " asked for a row");
        end
    end);

    -- The write is told to the store behind the press, so the list still holds the row.
    test("a plain click on an action deleted in the same flush leaves the picks and the layer", function()
        for _, Press in ipairs({ function(copy) return KeyPress("item", copy); end, LayerPress }) do
            local store, a = OpenOnTwoLayers();
            WithInputs(store, function()
                local overview = store.model.state.overview;
                Send(store, KeyPress("item", a[1]));
                store:Dispatch(Press(a[2]));
                DebindPrivate.DeleteActions({ a[2] });
                store:Flush();
                check(overview.layer == 1 and SetIs(overview.selection.set, { a[1] }), "the press on a row that is gone picked something");
            end);
        end
    end);

    -- The group test is made inside the ProfileChanged handler, and a closed window builds no list.
    test("a profile change with the window closed and a group picked builds no list", function()
        Load({ Keyed(1, "F1") });
        local store = NewRecordedStore();
        local KeyBuilds = CountBuilds(store, "keyList");
        WithInputs(store, function()
            Send(store, { type = "ToggleWindow" });
            Send(store, KeyPress("header", "F1/nil", RIGHT));
            Send(store, { type = "CloseWindow" });
            local built = KeyBuilds();
            Write(1, Keyed(2, "F2"));
            store:Flush();
            check(store.model.state.overview.selection.anchorGroup == "F1/nil", "the anchor was let go");
            check(KeyBuilds() == built, "the key list was built " .. (KeyBuilds() - built) .. " times while closed");
        end);
    end);

    -- The anchor of a group stands only while its heading does.
    test("a profile change that takes a group out lets go of the anchor on it, and keeps the anchor on another", function()
        local store, a = OpenKeyed(KeyedThree());
        WithInputs(store, function()
            local sel = store.model.state.overview.selection;
            Send(store, KeyPress("header", "F2/nil"));
            DebindPrivate.DeleteActions({ a[1], a[2] });
            store:Flush();
            check(sel.anchorGroup == "F2/nil" and sel.anchorList == "keyList", "the anchor on a group that stays was let go");
            DebindPrivate.DeleteActions({ a[3] });
            store:Flush();
            check(sel.anchorGroup == nil and sel.anchorList == nil, "the anchor stayed on a group that is gone");
        end);
    end);

    ---------------------------------------------------------------------------
    -- The layers the picks stand in, named above the layer list
    ---------------------------------------------------------------------------

    --- The window open on two keyless actions of the general layer, one of the class's and one of the
    --- character's. LayersText() is what the last draw says above the layer list.
    local function OpenPicksInThreeLayers()
        Load({ Keyed(201), Keyed(202) });
        local class = Write(2, Keyed(203));
        local own = Write(7, Keyed(204));
        local store, views = NewRecordedStore();
        Send(store, { type = "ToggleWindow" });
        local general = Copies(1);
        return store, { general[1], general[2], class, own }, function()
            return views[#views].overview.layerList.pickedLayersText;
        end;
    end

    local function PickEach(store, actions)
        for i, action in ipairs(actions) do
            Send(store, KeyPress("item", action, i > 1 and { ctrl = true } or nil));
        end
    end

    test("with nothing picked no layer is named", function()
        local store, a, LayersText = OpenPicksInThreeLayers();
        check(LayersText() == nil, "text: " .. tostring(LayersText()));
        Send(store, KeyPress("item", a[1]));
        check(LayersText() == "General", "one pick: " .. tostring(LayersText()));
        Send(store, KeyPress("item", a[1], { ctrl = true }));
        check(LayersText() == nil, "after the only pick was taken out: " .. tostring(LayersText()));
    end);

    test("picks in one layer are named by it alone", function()
        local store, a, LayersText = OpenPicksInThreeLayers();
        PickEach(store, { a[1], a[2] });
        check(LayersText() == "General", "text: " .. tostring(LayersText()));
        Send(store, KeyPress("item", a[3]));
        check(LayersText() == "Druid", "text: " .. tostring(LayersText()));
    end);

    test("picks in several layers name the broadest and count the other layers", function()
        local store, a, LayersText = OpenPicksInThreeLayers();
        -- Picked narrowest first, so that the order picked is not what names the layer.
        PickEach(store, { a[4], a[3] });
        check(LayersText() == "Druid +1", "class and character: " .. tostring(LayersText()));
        Send(store, KeyPress("item", a[2], { ctrl = true }));
        Send(store, KeyPress("item", a[1], { ctrl = true }));
        check(LayersText() == "General +2", "two general, one class, one character: " .. tostring(LayersText()));
    end);

    test("a pick a search hides, or one in a layer not on screen, is named and counted", function()
        local store, a, LayersText = OpenPicksInThreeLayers();
        PickEach(store, a);
        Send(store, { type = "PickLayerTab", tab = 2 });
        check(LayersText() == "General +2", "on the character tab: " .. tostring(LayersText()));
        Send(store, { type = "OverviewSearch", text = "no action is called this" });
        check(DebindUI.Overview.Picked(store.model).count == 0, "the search hides no pick");
        check(LayersText() == "General +2", "under a search: " .. tostring(LayersText()));
    end);

    test("a pick moved to another layer is named by the layer it is in now", function()
        local store, a, LayersText = OpenPicksInThreeLayers();
        WithInputs(store, function()
            PickEach(store, { a[3], a[4] });
            -- Hidden first: a move then changes a layer no list draws the pick from.
            Send(store, { type = "OverviewSearch", text = "no action is called this" });
            DebindPrivate.MoveActions({ a[3] }, 7);
            store:Flush();
            check(LayersText() == DebindUI.LayerNames.LayerLabel(2, 2), "both in one layer: " .. tostring(LayersText()));
            DebindPrivate.MoveActions({ a[4] }, 1);
            store:Flush();
            check(LayersText() == "General +1", "one moved to general: " .. tostring(LayersText()));
            DebindPrivate.DeleteActions({ a[4] });
            store:Flush();
            check(LayersText() == DebindUI.LayerNames.LayerLabel(2, 2), "the general one deleted: " .. tostring(LayersText()));
        end);
    end);

    return T;
end
