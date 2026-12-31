-- The new window's frame side that runs without the game (`DebindUI/Frames/`): the binder that keeps a
-- ScrollBox's one DataProvider in step with a built list, and the layer row that applies what it is
-- handed and hands on its press. The provider is Blizzard's own (`blizzard/DataProvider.lua`); the ScrollBox is a stand-in
-- (`Box` below) that lays out and keeps frames by the rules of Blizzard's, read from its source.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local shim = require("wow_shim");
    local ItemList = DebindUI.ItemList;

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

    local function Frame()
        local frame = { applied = {}, inits = 0 };
        function frame:Apply(row)
            self.applied[#self.applied + 1] = row;
        end
        return frame;
    end

    -- What each name the window's views give builds, as its XML would: a frame keeping what it is
    -- applied. "Frame" is the key list's spacer, a plain frame.
    for _, name in ipairs({ "DebindUILayerRowTemplate", "DebindUIKeyHeaderTemplate", "DebindUIKeyRowTemplate", "Frame",
            "DebindUICatalogHeaderTemplate", "DebindUICatalogRowTemplate", "DebindUICatalogSpacerTemplate",
            "DebindUICatalogUserRowTemplate", "DebindUICatalogAddRowTemplate", "DebindUISwitchRowTemplate",
            "DebindUISwitchPlaceTemplate", "DebindUISwitchUsageRowTemplate", "DebindUISwitchGroupHeaderTemplate",
            "DebindUIStorageEntryTemplate", "DebindUIStorageLiveTemplate", "DebindUIStorageHeaderTemplate",
            "DebindUIStorageDetailHeaderTemplate", "DebindUIStorageDetailRowTemplate", "DebindUIStorageSwitchHeaderTemplate",
            "DebindUIStorageSwitchRowTemplate" }) do
        shim.world.templates[name] = Frame;
    end

    --- A ScrollBox as far as the binder reaches it, laid out by the rules of Blizzard's
    --- (`ScrollBoxListView.lua`, client 12.1.0):
    ---
    ---   * it lays out at once on a size change of its provider, unless a sort is about to follow
    ---     (`OnDataProviderSizeChanged`), and on a sort (`OnDataProviderSort`);
    ---   * a layout keeps the frame of an elementData that is still on screen, without initializing it
    ---     again, hands the rest back to the view, and then has the view acquire a frame for each
    ---     elementData new on screen and initialize them (`ValidateDataRange`);
    ---   * a layout keeps how far the box is scrolled, down to where the end of the list meets the
    ---     bottom of the box (`FullUpdateInternal`, which puts the scroll offset back after the extent
    ---     moved), so a list that shrinks under a box scrolled to its end brings earlier elements on
    ---     screen;
    ---   * while the box is update locked a layout scrolls and draws nothing (`Update` returns), and
    ---     `FullUpdate` lays out once it is not.
    ---
    --- The view comes in through Init, as `ScrollUtil` hands it over, and keeps the frames. `visible`
    --- elements are on screen, from the one after `offset` (ScrollTo). `layouts` and `inits` count both.
    --- `frame` is the shell's frame the box is made of, where the real one is a frame of its own kind (a
    --- Button, for the ScrollBox of a list column).
    local function Box(visible, frame)
        local box = frame or {};
        box.providers, box.layouts, box.inits, box.frames, box.visible, box.offset = {}, 0, 0, {}, visible or 100, 0;
        function box:Init(view)
            self.view = view;
        end
        function box:SetUpdateLocked(locked)
            self.updateLocked = locked;
        end
        function box:IsUpdateLocked()
            return self.updateLocked;
        end
        function box:FullUpdate()
            self:Layout();
        end
        function box:ScrollTo(offset)
            self.offset = offset;
            self:Layout();
        end
        function box:Layout()
            local provider = self.providers[#self.providers];
            self.offset = math.max(0, math.min(self.offset, provider:GetSize() - self.visible));
            if (self.updateLocked) then
                return;
            end
            self.layouts = self.layouts + 1;
            local kept = {};
            for _, frame in ipairs(self.frames) do
                kept[frame:GetElementData()] = frame;
            end
            local onScreen = {};
            for i = self.offset + 1, math.min(self.offset + self.visible, provider:GetSize()) do
                onScreen[#onScreen + 1] = provider:Find(i);
            end
            local stays = {};
            for _, elementData in ipairs(onScreen) do
                stays[elementData] = true;
            end
            for elementData, frame in pairs(kept) do
                if (not stays[elementData]) then
                    kept[elementData] = nil;
                    self.view:Release(frame);
                end
            end
            local frames = {};
            for i, elementData in ipairs(onScreen) do
                local frame = kept[elementData];
                if (not frame) then
                    frame = self.view:Acquire(elementData);
                    frame.inits = frame.inits + 1;
                    self.inits = self.inits + 1;
                end
                frames[i] = frame;
            end
            self.frames = frames;
            self.view:InvokeInitializers();
        end
        function box:SetDataProvider(provider)
            -- ScrollBoxListView.lua:309, which no layout ever reaches without a factory.
            if (self.view.elementFactory == nil) then
                error("SetDataProvider() elementFactory was nil. Call SetElementFactory() before setting the data provider.", 0);
            end
            self.providers[#self.providers + 1] = provider;
            provider:RegisterCallback(DataProviderMixin.Event.OnSizeChanged, function(_, pendingSort)
                if (not pendingSort) then
                    box:Layout();
                end
            end, box);
            provider:RegisterCallback(DataProviderMixin.Event.OnSort, function()
                box:Layout();
            end, box);
            self:Layout();
        end
        function box:ForEachFrame(fn)
            for _, frame in ipairs(self.frames) do
                local result = fn(frame, frame:GetElementData());
                if (result) then
                    return result;
                end
            end
        end
        function box:FrameOf(elementData)
            return self:ForEachFrame(function(frame, data)
                return data == elementData and frame or nil;
            end);
        end
        -- ScrollBoxBaseMixin:FindFrame: the frame showing the elementData, or nil.
        function box:FindFrame(elementData)
            return self:FrameOf(elementData);
        end
        -- ScrollBoxListMixin:ScrollToElementData: it finds the elementData in the provider, frame or
        -- no frame, and scrolls to it; one the provider does not hold scrolls nowhere. Every call is
        -- kept, with the provider's index it found (nil when it found none).
        box.scrolls = {};
        box.toBegin = 0;
        function box:ScrollToBegin() self.toBegin = self.toBegin + 1; end
        function box:ScrollToElementData(elementData, alignment)
            local found;
            for i, data in self.providers[#self.providers]:Enumerate() do
                if (data == elementData) then
                    found = i;
                end
            end
            self.scrolls[#self.scrolls + 1] = { elementData = elementData, alignment = alignment, index = found };
            return found and elementData or nil;
        end
        return box;
    end

    --- Gives `box` a view whose frames `binder()` initializes, as the window gives its boxes one.
    local function Viewed(box, binder)
        local view = CreateScrollBoxListLinearView();
        view:SetElementInitializer("DebindUILayerRowTemplate", function(frame, elementData)
            binder():InitRow(frame, elementData);
        end);
        ScrollUtil.InitScrollBoxListWithScrollBar(box, nil, view);
        return box;
    end

    --- A box with a binder on it, the binder initializing the box's frames as the window's view does.
    --- `presses` records what the binder's press was handed. `onMenu` is the binder's, if the test has one.
    local function Bound(visible, onMenu)
        local binder;
        local box = Viewed(Box(visible), function() return binder; end);
        local presses = {};
        binder = DebindUI.ListBinder.New(box, {
            onPress = function(kind, key, modifiers)
                presses[#presses + 1] = { kind = kind, key = key, modifiers = modifiers };
            end,
            onMenu = onMenu,
        });
        box.layouts, box.inits = 0, 0;
        return box, binder, presses;
    end

    local function Row(elementData)
        return { name = elementData.item.name };
    end

    local function List(built)
        return { built = built, Row = Row };
    end

    local function Actions(n)
        local out = {};
        for i = 1, n do
            out[i] = { name = "action " .. i };
        end
        return out;
    end

    local function Pick(from, ...)
        local out = {};
        for i = 1, select("#", ...) do
            out[i] = from[(select(i, ...))];
        end
        return out;
    end

    --- The provider holds exactly the build's elements, the same tables, in the same order.
    local function Holds(provider, built)
        check(provider:GetSize() == #built.elements,
            "provider holds " .. provider:GetSize() .. ", the build " .. #built.elements);
        for i, elementData in ipairs(built.elements) do
            check(provider:Find(i) == elementData, "element " .. i .. " is not the build's");
        end
    end

    test("the box is handed one provider for its life", function()
        local a = Actions(4);
        local box, binder = Bound();
        local built = ItemList.Items(nil, Pick(a, 1, 2, 3));
        binder:Apply(List(built));
        built = ItemList.Items(built, Pick(a, 4, 2));
        binder:Apply(List(built));
        built = ItemList.Items(built, {});
        binder:Apply(List(built));
        check(#box.providers == 1, "providers handed: " .. #box.providers);
    end);

    test("the provider follows every kind of change with the build's own tables", function()
        local a = Actions(6);
        local box, binder = Bound();
        local built;
        for _, order in ipairs({
            { 1, 2, 3 },          -- filled
            { 1, 2, 3, 4 },       -- one added at the end
            { 5, 1, 2, 3, 4 },    -- one added at the front
            { 5, 1, 3, 4 },       -- one taken out of the middle
            { 4, 1, 3, 5 },       -- reordered
            { 6, 2 },             -- all replaced
            {},                   -- emptied
            { 3, 1, 2 },          -- filled again
        }) do
            built = ItemList.Items(built, Pick(a, unpack(order)));
            binder:Apply(List(built));
            Holds(box.providers[1], built);
        end
    end);

    test("each change lays the box out no more often than it has to", function()
        local a = Actions(8);
        local box, binder = Bound();
        local function Step(order, expected, what)
            local built = ItemList.Items(binder.built, Pick(a, unpack(order)));
            local before = box.layouts;
            binder:Apply(List(built));
            check(box.layouts - before == expected,
                what .. " laid the box out " .. (box.layouts - before) .. " times, not " .. expected);
        end
        Step({ 1, 2, 3, 4, 5 }, 1, "filling an empty list");
        Step({ 1, 2, 3, 4, 5, 6, 7 }, 1, "adding two at the end");
        Step({ 1, 5, 6, 7 }, 1, "taking three in a row out");
        Step({ 7, 6, 5, 1 }, 1, "turning the order round");
        Step({ 7, 2, 6, 3, 5, 1 }, 1, "adding two between the rows that stay");
        Step({ 8, 4 }, 1, "replacing everything");
        Step({ 8, 4 }, 0, "building the same rows again");
    end);

    -- The point of keeping one provider: ScrollBox reuses a frame only for an elementData that never
    -- left it, and one that leaves for a moment comes back on a frame initialized again.
    test("a row that stays keeps its frame and is not initialized again, wherever it moves", function()
        local a = Actions(5);
        local box, binder = Bound();
        local built = ItemList.Items(nil, Pick(a, 1, 2, 3, 4));
        binder:Apply(List(built));
        local frames = {};
        for i = 1, 4 do
            frames[i] = box:FrameOf(built.itemData[a[i]]);
        end
        local before = box.inits;
        built = ItemList.Items(built, Pick(a, 4, 5, 2, 3, 1));
        binder:Apply(List(built));
        for i = 1, 4 do
            local frame = box:FrameOf(built.itemData[a[i]]);
            check(frame == frames[i], "row " .. i .. " is on another frame");
            check(frame.inits == 1, "row " .. i .. "'s frame was initialized " .. frame.inits .. " times");
        end
        check(box.inits - before == 1, "initialized " .. (box.inits - before) .. " frames for one new row");
    end);

    -- A row of the build that went has to be answered by the Row of the list it came in, and the one
    -- applied cannot answer for it (StorageDetail.HeaderView finds no header). The rows that go out
    -- leave in more than one change when rows that stay stand between them, and a box scrolled to the
    -- end of a list that shrinks brings earlier rows on screen.
    test("no frame is initialized for a row of the build that went, though the box scrolls back as it shrinks", function()
        local a = Actions(10);
        local box, binder = Bound(3);
        local built = ItemList.Items(nil, a);
        binder:Apply(List(built));
        box:ScrollTo(7);
        local after = ItemList.Items(built, Pick(a, 1, 6));
        binder:Apply({ built = after, Row = function(elementData)
            check(ItemList.Stands(after, elementData), "a row of the build that went was worked out: " .. elementData.item.name);
            return Row(elementData);
        end });
        Holds(box.providers[1], after);
        check(#box.frames == 2 and box.frames[1]:GetElementData().item == a[1] and box.frames[2]:GetElementData().item == a[6],
            "the box shows " .. #box.frames .. " rows");
    end);

    test("an apply leaves a box that was update locked locked", function()
        local a = Actions(2);
        local box, binder = Bound();
        box:SetUpdateLocked(true);
        binder:Apply(List(ItemList.Items(nil, a)));
        check(box:IsUpdateLocked(), "the apply took the box's lock off");
    end);

    test("each row on screen is worked out once in an apply", function()
        local a = Actions(4);
        local box, binder = Bound();
        local asked = {};
        local function Counting(elementData)
            asked[elementData.item] = (asked[elementData.item] or 0) + 1;
            return Row(elementData);
        end
        local built = ItemList.Items(nil, Pick(a, 1, 2));
        binder:Apply({ built = built, Row = Counting });
        for i = 1, 2 do
            check(asked[a[i]] == 1, "row " .. i .. " worked out " .. tostring(asked[a[i]]) .. " times on the first apply");
        end
        asked = {};
        built = ItemList.Items(built, Pick(a, 3, 1, 4, 2));
        binder:Apply({ built = built, Row = Counting });
        for i = 1, 4 do
            check(asked[a[i]] == 1, "row " .. i .. " worked out " .. tostring(asked[a[i]]) .. " times on the second apply");
        end
        check(box.inits == 4, "frames initialized: " .. box.inits);
    end);

    test("the same build applied again lays nothing out and initializes nothing", function()
        local a = Actions(3);
        local box, binder = Bound();
        local list = List(ItemList.Items(nil, a));
        binder:Apply(list);
        local layouts, inits = box.layouts, box.inits;
        binder:Apply({ built = list.built, Row = Row });
        check(box.layouts == layouts, "laid out again");
        check(box.inits == inits, "initialized " .. (box.inits - inits) .. " frames again");
    end);

    -- A row view reads more than the build (the selection, a name the core answers), and a render that
    -- moved only that builds nothing. The row itself writes only what differs.
    test("a row on screen is given its row again when only what it reads moved", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        local picked = {};
        local function Picking(elementData)
            return { name = elementData.item.name, picked = picked[elementData.item] == true };
        end
        binder:Apply({ built = built, Row = Picking });
        picked[a[2]] = true;
        binder:Apply({ built = built, Row = Picking });
        local first, second = box:FrameOf(built.itemData[a[1]]), box:FrameOf(built.itemData[a[2]]);
        check(second.applied[#second.applied].picked == true, "the second row was not given its row again");
        check(first.applied[#first.applied].picked == false, "the first row reads picked");
        check(#first.applied == 2 and #second.applied == 2,
            "rows applied " .. #first.applied .. " and " .. #second.applied .. " times, not twice each");
    end);

    --- A panel as far as DrawWhileShown reaches it: the scripts it is given, which the test runs where
    --- the client would.
    local function Panel()
        local panel = { scripts = {} };
        function panel:SetScript(name, fn) self.scripts[name] = fn; end
        return panel;
    end

    --- A store whose one fact moves `inputs.moved`, and a view of `built` that reads that node.
    local function StoreAndView(built)
        local State, Store = DebindUI.State, DebindUI.Store;
        local store = Store.New({
            Moved = Store.Fact(function(model) model.state.inputs.moved = model.state.inputs.moved + 1; end),
        }, { state = State.New({ inputs = State.Fixed({ moved = 0 }) }), allows = function() return true; end });
        local view = { nodes = { "inputs" }, View = function() return List(built); end };
        return store, view;
    end

    -- What the list shows is drawn only while it can be seen: nothing applies it while its panel is
    -- hidden, and the flush after the panel comes back draws it from the model. OnShow itself draws
    -- nothing: the client guards it, and a draw failing there would not stop the store.
    test("a list is drawn by the flush after its panel shows, when what it reads moves, and not once it hides", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        local store, view = StoreAndView(built);
        local panel = Panel();
        DebindUI.DrawWhileShown(panel, store, view, function(list) binder:Apply(list); end);
        check(box.providers[1]:GetSize() == 0, "drawn before the panel showed");
        panel.scripts.OnShow(panel);
        check(box.providers[1]:GetSize() == 0, "drawn inside OnShow");
        store:Flush();
        Holds(box.providers[1], built);
        local frame = box:FrameOf(built.itemData[a[1]]);
        local applied = #frame.applied;
        store:Dispatch({ type = "Moved" });
        store:Flush();
        check(#frame.applied == applied + 1, "the row was given its row " .. (#frame.applied - applied) .. " times when the node moved");
        panel.scripts.OnHide(panel);
        store:Dispatch({ type = "Moved" });
        store:Flush();
        check(#frame.applied == applied + 1, "drawn after the panel hid");
        panel.scripts.OnShow(panel);
        store:Flush();
        check(#frame.applied == applied + 2, "not drawn by the flush after the panel came back");
    end);

    -- ScrollBox does not initialize a frame again when it keeps it for the same elementData, so what
    -- the frame shows is put right here or nowhere.
    test("a row on screen is given its row again when the build moves, with what it shows now", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        binder:Apply(List(built));
        local frame = box:FrameOf(built.itemData[a[1]]);
        a[1].name = "renamed";
        built = ItemList.Items(built, a);
        binder:Apply(List(built));
        check(box:FrameOf(built.itemData[a[1]]) == frame, "the row moved to another frame");
        check(frame.applied[#frame.applied].name == "renamed",
            "the frame shows " .. tostring(frame.applied[#frame.applied].name));
    end);

    -- The row's own OnClick hands on what it was given (the layer row tests below); what the binder
    -- holds is that every frame it initializes presses through the press its list was bound with, and
    -- that the press carries the row's key rather than the row: the model finds the row in the list as
    -- built when the press runs (Overview.Press).
    test("a frame the binder initializes presses through the binder's press, with its row's key", function()
        local a = Actions(3);
        local box, binder, presses = Bound(3);
        local built = ItemList.Build(nil, { { id = "G", items = { a[1], a[2] } } });
        binder:Apply({ built = built, Row = function() return {}; end });
        local modifiers = { ctrl = true };
        for i, frame in ipairs(box.frames) do
            check(frame.onPress, "frame " .. i .. " was given no press");
            frame.onPress(frame:GetElementData(), modifiers);
        end
        check(#presses == 3, "presses reached the binder's press: " .. #presses);
        for i, want in ipairs({ { "header", "G" }, { "item", a[1] }, { "item", a[2] } }) do
            local press = presses[i];
            check(press.kind == want[1] and press.key == want[2] and press.modifiers == modifiers,
                "press " .. i .. " reached it as " .. tostring(press.kind) .. " " .. tostring(press.key)
                .. " or with other modifiers");
        end
    end);

    -- Past the binder only the key is left, and the model takes a key it does not find for a row gone
    -- in the meantime. A frame out of step with what was applied is caught here, in DEBUG; the shipped
    -- pass runs this with DEBUG false.
    test("a press on a row the binder's build does not hold is an error in DEBUG, before it is handed on", function()
        local a = Actions(2);
        local box, binder, presses = Bound();
        local built = ItemList.Items(nil, a);
        binder:Apply(List(built));
        local frame = box.frames[1];
        local stray = ItemList.Items(nil, { a[1] }).elements[1];
        local ok, err = pcall(frame.onPress, stray, {});
        if (DebindPrivate.Constants.DEBUG) then
            check(not ok and tostring(err):find("not given", 1, true), "error: " .. tostring(err));
            check(#presses == 0, "handed on after the error");
        else
            check(ok and #presses == 1 and presses[1].key == a[1], "the shipped press was not handed on: " .. tostring(err));
        end
    end);

    test("a row scrolled into view is initialized with the row the last applied list gives", function()
        local a = Actions(1);
        local _, binder = Bound();
        local built = ItemList.Items(nil, a);
        binder:Apply({ built = built, Row = function() return { name = "from the list" }; end });
        local frame = Frame();
        binder:InitRow(frame, built.elements[1]);
        check(frame.applied[1] and frame.applied[1].name == "from the list", "initialized with another row");
    end);

    ---------------------------------------------------------------------------
    -- The layer row, mixed as LayerRow.xml mixes it. Its Apply is the action row's, which the key
    -- list's row (KeyList.xml) carries too.
    ---------------------------------------------------------------------------

    local function RowFrame()
        local writes = {};
        local frame = Mixin({
            Name = { SetText = function(self, text) self.text = text; writes[#writes + 1] = { "SetText", text }; end },
            Icon = {
                SetTexture = function(_, texture) writes[#writes + 1] = { "SetTexture", texture }; end,
                SetAtlas = function(_, atlas) writes[#writes + 1] = { "SetAtlas", atlas }; end,
            },
            SelectedHighlight = {
                SetShown = function(_, shown) writes[#writes + 1] = { "SetShown", shown }; end,
            },
        }, DebindUIActionRowMixin);
        return frame, writes;
    end

    --- A key list row (KeyList.xml): the action row and the word at its right end. **The width the font would
    --- measure is `natural` here**, a number the case gives; no headless test measures a real string, so the
    --- clamp and the order of freeing and measuring are what these cases hold, not how wide a word is.
    local function KeyRowFrame(natural)
        local frame = RowFrame();
        local reason = { sets = 0 };
        function reason:SetText(text) self.sets = self.sets + 1; self.text = text; end
        function reason:SetWidth(width) self.fixed = width; end
        function reason:GetWidth() return self.fixed ~= 0 and self.fixed or natural; end
        frame.ReasonText = reason;
        frame.NewDot = { SetShown = function(self, shown) self.shown = shown; end };
        Mixin(frame, DebindUIKeyRowMixin);
        return frame;
    end

    test("a key row writes its word in grey for a reason and in the issue's colour for a problem, and nothing when it did not move", function()
        local frame = KeyRowFrame(50);
        frame:Apply({ name = "x", icon = 1 });
        check(frame.ReasonText.text == "", "a row with nothing to say wrote " .. tostring(frame.ReasonText.text));
        frame:Apply({ name = "x", icon = 1, reasonText = "Never runs", reasonIsProblem = false });
        check(frame.ReasonText.text == INACTIVE_COLOR:WrapTextInColorCode("Never runs"), "a reason: " .. tostring(frame.ReasonText.text));
        local sets = frame.ReasonText.sets;
        frame:Apply({ name = "x", icon = 1, reasonText = "Never runs", reasonIsProblem = false });
        check(frame.ReasonText.sets == sets, "the same word was written again");
        frame:Apply({ name = "x", icon = 1, reasonText = "Needs checking", reasonIsProblem = true });
        check(frame.ReasonText.text == DebindUI.ActionText.IssueColor(true):WrapTextInColorCode("Needs checking"),
            "a problem: " .. tostring(frame.ReasonText.text));
        frame:Apply({ name = "x", icon = 1 });
        check(frame.ReasonText.text == "", "the word stayed after the row had none");
    end);

    test("a key row's word is as wide as its text up to 170, measured free of the width the last text left", function()
        local frame = KeyRowFrame(60);
        frame:Apply({ name = "x", icon = 1, reasonText = "Never runs" });
        check(frame.ReasonText.fixed == 0, "a short word was given a width: " .. tostring(frame.ReasonText.fixed));
        local long = KeyRowFrame(400);
        long:Apply({ name = "x", icon = 1, reasonText = "A very long word" });
        check(long.ReasonText.fixed == 170, "a long word was not limited: " .. tostring(long.ReasonText.fixed));
        -- A row out of the pool that had the limit comes to a short word: freed, it measures its own text.
        local reused = KeyRowFrame(60);
        reused.ReasonText.fixed = 170;
        reused:Apply({ name = "x", icon = 1, reasonText = "Never runs" });
        check(reused.ReasonText.fixed == 0, "the last row's limit stayed: " .. tostring(reused.ReasonText.fixed));
    end);

    test("a key row shows the new dot for an arrival and only then", function()
        local frame = KeyRowFrame(50);
        frame:Apply({ name = "x", icon = 1, arrival = true });
        check(frame.NewDot.shown == true, "an arrival has no dot");
        frame:Apply({ name = "x", icon = 1, arrival = false });
        check(frame.NewDot.shown == false, "the dot stayed after the row stopped being an arrival");
    end);

    --- Runs `fn` on the shim's items and spells (`wow_shim.lua`). `world.item[id]` and `world.spell[id]`
    --- put one in the game and out of the cache when set to "uncached", in the cache when set to
    --- "cached", and out of the game when set to nil. `world.asked` is each load asked for, with its
    --- kind, id, callback, whether it was cancelled and whether it fails.
    local function WithLoads(fn)
        local world = shim.world;
        local function Setter(known, uncached, make)
            return setmetatable({}, { __newindex = function(_, id, state)
                known[id] = state ~= nil and make(id) or nil;
                uncached[id] = state == "uncached" or nil;
            end });
        end
        local ok, err = pcall(fn, {
            item = Setter(world.items, world.uncachedItems, function(id)
                return { name = "item " .. id, icon = 134414 };
            end),
            spell = Setter(world.spells, world.uncachedSpells, function(id)
                return { name = "spell " .. id, iconID = 136006, subtext = "Rank 1" };
            end),
            asked = world.loads,
        });
        for _, t in ipairs({ world.items, world.uncachedItems, world.spells, world.uncachedSpells, world.loads }) do
            for k in pairs(t) do t[k] = nil; end
        end
        check(ok, err);
    end

    local ITEM, SPELL = DebindPrivate.Constants.ITEM, DebindPrivate.Constants.SPELL;

    --- A row frame whose onLoaded counts, and the count.
    local function LoadingRow()
        local frame = RowFrame();
        local loaded = 0;
        frame.onLoaded = function() loaded = loaded + 1; end;
        return frame, function() return loaded; end;
    end

    local function Show(frame, action)
        frame:Apply({ name = "x", icon = 134400, action = action });
    end

    test("a row showing an item the cache lacks asks for it once, and tells onLoaded when it arrives", function()
        WithLoads(function(world)
            world.item[6948] = "uncached";
            local frame, Loaded = LoadingRow();
            local action = { type = ITEM, value = 6948 };
            Show(frame, action);
            Show(frame, action);
            check(#world.asked == 1 and world.asked[1].kind == "item" and world.asked[1].id == 6948,
                "asked " .. #world.asked .. " times");
            check(Loaded() == 0, "told loaded before the load arrived");
            world.item[6948] = "cached";
            world.asked[1].callback();
            check(Loaded() == 1, "told loaded " .. Loaded() .. " times");
            Show(frame, action);
            check(#world.asked == 1, "asked again once it was cached");
        end);
    end);

    --- Runs `fn` as on a client whose spells have ranks, where a pinned rank is read
    --- (`PinnedSpellOf`). The world here is retail's.
    local function WithRanks(fn)
        DebindPrivate.Client.SPELLS_HAVE_RANKS = true;
        local ok, err = pcall(fn);
        DebindPrivate.Client.SPELLS_HAVE_RANKS = false;
        check(ok, err);
    end

    -- A held rank's subtext is what Blizzard's spell book reads only inside the load's callback. Where no
    -- pin is read the row shows no subtext of the pinned spell's, so there is nothing to wait for.
    test("a row showing a held rank whose spell the cache lacks asks for that spell, where ranks are read", function()
        WithLoads(function(world)
            world.spell[8936] = "uncached";
            local frame, Loaded = LoadingRow();
            Show(frame, { type = SPELL, value = 8936, pinnedSpell = 8936 });
            check(#world.asked == 0, "asked for a pin without ranks");
            WithRanks(function() Show(frame, { type = SPELL, value = 8936, pinnedSpell = 8936 }); end);
            check(#world.asked == 1 and world.asked[1].kind == "spell" and world.asked[1].id == 8936,
                "asked for " .. tostring(world.asked[1] and world.asked[1].kind));
            world.spell[8936] = "cached";
            world.asked[1].callback();
            check(Loaded() == 1, "told loaded " .. Loaded() .. " times");
        end);
    end);

    -- A load that fails never calls back (AsyncCallbackSystem.lua clears its callbacks), so asking again
    -- on every render would ask the server every frame.
    test("a row whose load never arrives does not ask again while it shows that id", function()
        WithLoads(function(world)
            world.item[6948] = "uncached";
            local frame = LoadingRow();
            local action = { type = ITEM, value = 6948 };
            for _ = 1, 3 do
                Show(frame, action);
            end
            Show(frame, { type = ITEM, value = 6948 });
            check(#world.asked == 1, "asked " .. #world.asked .. " times");
        end);
    end);

    -- The core's WriteEntry edits an action in place (Profile.lua).
    test("a row whose action table comes to hold another item asks for that one", function()
        WithLoads(function(world)
            world.item[6948], world.item[6949] = "uncached", "uncached";
            local frame = LoadingRow();
            local action = { type = ITEM, value = 6948 };
            Show(frame, action);
            action.value = 6949;
            Show(frame, action);
            check(#world.asked == 2 and world.asked[2].id == 6949, "the new id was not asked for");
            check(world.asked[1].cancelled, "the load of the old id was not cancelled");
        end);
    end);

    test("a row asks again for an item the cache let go of after it arrived", function()
        WithLoads(function(world)
            world.item[6948] = "uncached";
            local frame = LoadingRow();
            local action = { type = ITEM, value = 6948 };
            Show(frame, action);
            world.item[6948] = "cached";
            world.asked[1].callback();
            world.item[6948] = "uncached";
            Show(frame, action);
            check(#world.asked == 2, "asked " .. #world.asked .. " times");
        end);
    end);

    -- ScrollBox hands a frame to another elementData by initializing it again (ListBinder.lua).
    test("a row given another action lets go of the load it was waiting on", function()
        WithLoads(function(world)
            world.item[6948], world.item[6949] = "uncached", "uncached";
            local frame = LoadingRow();
            Show(frame, { type = ITEM, value = 6948 });
            Show(frame, { type = ITEM, value = 6949 });
            check(world.asked[1].cancelled, "the first load was not cancelled");
            check(#world.asked == 2 and world.asked[2].id == 6949, "the new action was not asked for");
            Show(frame, { type = SPELL, value = 136 });
            check(world.asked[2].cancelled, "a row moved to an action with nothing to load kept waiting");
        end);
    end);

    -- An item id below 1 is the one id DoesItemExistByID refuses and Item raises on (measured
    -- 2026-10-21); a spell the game lacks is refused by DoesSpellExist and raised on by Spell.
    test("a row asks for nothing the cache holds, no item id below 1, no spell the game lacks, and no name", function()
        WithLoads(function(world)
            world.item[6948], world.spell[8936] = "cached", "cached";
            local frame = LoadingRow();
            Show(frame, { type = ITEM, value = 0 });
            Show(frame, { type = ITEM, value = -1 });
            Show(frame, { type = ITEM, value = 6948 });
            Show(frame, { type = ITEM, value = "Hearthstone" });
            WithRanks(function()
                Show(frame, { type = SPELL, value = 99999999, pinnedSpell = 99999999 });
                Show(frame, { type = SPELL, value = 8936, pinnedSpell = 8936 });
                Show(frame, { type = SPELL, value = 8936, pinnedSpell = "Healing Touch(Rank 1)" });
            end);
            Show(frame, { type = SPELL, value = 99999998 });
            check(#world.asked == 0, "asked for " .. tostring(world.asked[1] and world.asked[1].id));
        end);
    end);

    -- DoesItemExistByID answers true for every id above 0, an item the game lacks included (measured
    -- 2026-10-21), so the row cannot tell one apart before it asks. The load fails and never calls back.
    test("a row asks once for an item the game lacks, and goes on waiting on it", function()
        WithLoads(function(world)
            local frame, Loaded = LoadingRow();
            local action = { type = ITEM, value = 99999999 };
            Show(frame, action);
            Show(frame, action);
            check(#world.asked == 1 and world.asked[1].id == 99999999 and world.asked[1].fails,
                "asked " .. #world.asked .. " times");
            check(Loaded() == 0, "told loaded " .. Loaded() .. " times");
        end);
    end);

    -- The binder is built with onLoaded and the row calls it with no check (Templates.lua), so a binder
    -- that does not hand it on leaves every load that arrives raising where it arrives.
    test("a binder hands its onLoaded to each row it initializes", function()
        local binder;
        local box = Viewed(Box(), function() return binder; end);
        local function onLoaded() end
        binder = DebindUI.ListBinder.New(box, { onLoaded = onLoaded });
        binder:Apply({ built = ItemList.Items(nil, Actions(1)), Row = function() return { name = "x" }; end });
        local frame = box.frames[1];
        check(frame and frame.onLoaded == onLoaded, "the row was handed " .. tostring(frame and frame.onLoaded));
    end);

    test("a layer row draws itself picked, and writes again only when that moves", function()
        local frame, writes = RowFrame();
        frame:Apply({ name = "Wrath", icon = 136006, picked = true });
        local function Last()
            return writes[#writes];
        end
        check(Last()[1] == "SetShown" and Last()[2] == true, "a picked row did not show its highlight");
        local count = #writes;
        frame:Apply({ name = "Wrath", icon = 136006, picked = true });
        check(#writes == count, "the same picked row wrote again");
        frame:Apply({ name = "Wrath", icon = 136006, picked = false });
        check(#writes == count + 1 and Last()[1] == "SetShown" and Last()[2] == false,
            "a row no longer picked did not hide its highlight");
    end);

    test("a row the search does not find is drawn dimmed, and writes the alpha again only when that moves", function()
        local frame = RowFrame();
        local alphas = {};
        function frame:SetAlpha(alpha) alphas[#alphas + 1] = alpha; end
        frame:Apply({ name = "Wrath", icon = 136006, searchMiss = false });
        check(#alphas == 0, "a row nothing dims wrote an alpha");
        frame:Apply({ name = "Wrath", icon = 136006, searchMiss = true });
        frame:Apply({ name = "Wrath", icon = 136006, searchMiss = true });
        check(#alphas == 1 and alphas[1] < 1, "dimmed: " .. #alphas);
        frame:Apply({ name = "Wrath", icon = 136006, searchMiss = false });
        check(#alphas == 2 and alphas[2] == 1, "not given back at full strength");
    end);

    -- ScrollBox gives every frame it acquires GetElementData (ScrollBoxListViewMixin:AssignAccessors).
    --- Presses `frame` once per held-modifier set, answering what its onPress was handed each time.
    local function ClickedWith(frame, elementData)
        frame.GetElementData = function() return elementData; end;
        local pressed = {};
        frame.onPress = function(data, modifiers)
            pressed[#pressed + 1] = { data = data, modifiers = modifiers };
        end;
        local clicks = { { {}, "LeftButton" }, { { CTRL = true }, "LeftButton" }, { { SHIFT = true }, "RightButton" } };
        for _, click in ipairs(clicks) do
            shim.withModifiers(click[1], function()
                frame:OnClick(click[2]);
            end);
        end
        return pressed;
    end

    local function CheckClicks(pressed, elementData)
        check(#pressed == 3, "presses handed on: " .. #pressed);
        for i, want in ipairs({ { false, false, "LeftButton" }, { true, false, "LeftButton" }, { false, true, "RightButton" } }) do
            local press = pressed[i];
            check(press.data == elementData, "press " .. i .. " handed on another row");
            check(press.modifiers.ctrl == want[1] and press.modifiers.shift == want[2] and press.modifiers.button == want[3],
                "press " .. i .. " read ctrl " .. tostring(press.modifiers.ctrl) .. ", shift "
                .. tostring(press.modifiers.shift) .. ", button " .. tostring(press.modifiers.button));
        end
    end

    test("a pressed action row hands on its own row, the modifiers held and the button that clicked", function()
        local elementData = { kind = "item", item = {} };
        CheckClicks(ClickedWith(RowFrame(), elementData), elementData);
    end);

    test("a pressed key heading hands on its own row the way an action row does", function()
        local elementData = { kind = "header", group = "F1/nil" };
        CheckClicks(ClickedWith(Mixin({}, DebindUIKeyHeaderMixin), elementData), elementData);
    end);

    test("a layer row writes what it is given, and nothing when given the same again", function()
        local frame, writes = RowFrame();
        frame:Apply({ name = "Wrath", icon = 136006 });
        check(#writes == 2, "first apply wrote " .. #writes .. " things");
        frame:Apply({ name = "Wrath", icon = 136006 });
        check(#writes == 2, "the same row wrote again");
        frame:Apply({ name = "Moonfire", icon = 136006 });
        check(#writes == 3 and writes[3][1] == "SetText" and writes[3][2] == "Moonfire",
            "a new name wrote " .. (#writes - 2) .. " things");
    end);

    test("a layer row draws an icon behind A: as an atlas and any other as a texture", function()
        local frame, writes = RowFrame();
        frame:Apply({ name = "x", icon = "A:NPE_Icon" });
        check(writes[2][1] == "SetAtlas" and writes[2][2] == "NPE_Icon",
            "drawn with " .. writes[2][1] .. " " .. tostring(writes[2][2]));
        frame:Apply({ name = "x", icon = 134414 });
        check(writes[3][1] == "SetTexture" and writes[3][2] == 134414,
            "drawn with " .. writes[3][1] .. " " .. tostring(writes[3][2]));
    end);

    ---------------------------------------------------------------------------
    -- The action row's tooltip (Frames/ActionTooltip.lua)
    ---------------------------------------------------------------------------

    local Constants = DebindPrivate.Constants;

    --- The copies of two spells, the first in the general layer and the second in the account's first
    --- specialization layer.
    local function TwoCopies()
        _G.UnitGUID = function() return "Player-1-LISTBINDER"; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = {
                GENERAL = { [0] = { { type = Constants.SPELL, value = 585, key = "F1", seq = 1 } } },
                [Constants.PLAYER_CLASS] = { [1] = { { type = Constants.SPELL, value = 17, key = "F2", seq = 1 } } },
            } },
            characters = { ["Player-1-LISTBINDER"] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        return DebindPrivate.CopiesOfLayer(1)[1], DebindPrivate.CopiesOfLayer(DebindPrivate.GetLayerID(1, false))[1];
    end

    local function Texts(lines)
        local out = {};
        for i, line in ipairs(lines) do
            out[i] = line.kind == "blank" and "" or line.text;
        end
        return table.concat(out, "\n");
    end

    test("a row puts its action's tooltip up where its list anchors it while the cursor is on it, and takes it down after", function()
        local general = TwoCopies();
        local frame = RowFrame();
        frame.tooltipAnchor = "ANCHOR_RIGHT";
        local row = { name = "x", action = general, offSpec = false, instructionKeys = { "LINE_TOOLTIP_INSTRUCTION_MESSAGE1" } };
        frame:Apply(row);
        check(not GameTooltip.shown, "the tooltip went up before the cursor came");
        frame:OnEnter();
        check(GameTooltip.shown and GameTooltip:IsOwned(frame) and GameTooltip.anchor == "ANCHOR_RIGHT", "the tooltip is not up for the row");
        local want = DebindUI.ActionTooltip.Lines(general, { offSpec = false, instructionKeys = row.instructionKeys });
        check(Texts(GameTooltip.lines) == Texts(want), "the tooltip says:\n" .. Texts(GameTooltip.lines) .. "\nagainst:\n" .. Texts(want));
        frame:OnLeave();
        check(not GameTooltip.shown and GameTooltip.minimumWidth == 0, "leaving left the tooltip up or its width set");
    end);

    -- The tooltip reads more than the row view, and every commit hands the rows on screen their rows
    -- again (Binder:Apply), so the one under the cursor is written again then.
    test("a row applied while it owns the tooltip writes it again, and one that does not leaves it alone", function()
        local general, arcane = TwoCopies();
        local frame, other = RowFrame(), RowFrame();
        frame:Apply({ name = "x", action = general });
        other:Apply({ name = "y", action = arcane });
        frame:OnEnter();
        local before = Texts(GameTooltip.lines);
        other:Apply({ name = "y", action = arcane, offSpec = true, spec = 1 });
        check(Texts(GameTooltip.lines) == before and GameTooltip:IsOwned(frame), "a row the cursor is not on wrote the tooltip");
        frame:Apply({ name = "x", action = arcane });
        check(Texts(GameTooltip.lines) == Texts(DebindUI.ActionTooltip.Lines(arcane, {})), "the row under the cursor did not write it again");
        frame:OnLeave();
    end);

    --- Checks that `fn`, run while another owner holds GameTooltip 200 wide, leaves it theirs, shown and as wide.
    --- GameTooltip is put back however `fn` or the check ends: every case of this file shares the one tooltip.
    local function CheckAnotherOwnersTooltipKept(fn, message)
        local other = {};
        GameTooltip:SetOwner(other, "ANCHOR_CURSOR");
        GameTooltip:SetMinimumWidth(200, true);
        GameTooltip:Show();
        local ok, err = pcall(fn);
        local kept = GameTooltip.shown and GameTooltip:IsOwned(other) and GameTooltip.minimumWidth == 200;
        GameTooltip:SetMinimumWidth(0, false);
        GameTooltip:Hide();
        if (not ok) then
            error(err, 0);
        end
        check(kept, message);
    end

    -- The width put back on leaving is the row's own tooltip's: one somebody else took over while the
    -- cursor sat on the row is theirs.
    test("leaving a row takes down only a tooltip the row still owns", function()
        local general = TwoCopies();
        local frame = RowFrame();
        frame:Apply({ name = "x", action = general });
        frame:OnEnter();
        CheckAnotherOwnersTooltipKept(function()
            frame:OnLeave();
        end, "leaving the row took down or narrowed another owner's tooltip");
    end);

    -- A key row names its action's layer, which nothing else on that list says.
    test("a row that carries a layer names it in its tooltip, under the name the layer tabs give it", function()
        local _, arcane = TwoCopies();
        local frame = RowFrame();
        local layerID = DebindPrivate.GetLayerID(1, false);
        frame:Apply({ name = "x", action = arcane, layerID = layerID });
        frame:OnEnter();
        local label = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(layerID));
        local found;
        for i, line in ipairs(GameTooltip.lines) do
            if (line.text == format(DebindPrivate.L["LINE_TOOLTIP_CONDITION_LABEL"], DebindPrivate.L["SCOPE"])) then
                found = GameTooltip.lines[i + 1].text;
            end
        end
        frame:OnLeave();
        check(found == label, "the layer line reads " .. tostring(found) .. ", not " .. label);
    end);

    ---------------------------------------------------------------------------
    -- The window (Frames/Window.lua)
    ---------------------------------------------------------------------------

    --- A layer tab or side tab as far as LayerTabs reaches it, keeping what was written to it. A side
    --- tab's Click turns its check over before OnClick, as a CheckButton's does.
    local function TabButton(id, isCheckButton)
        local button = { id = id, scripts = {}, points = 0, shown = false, isCheckButton = isCheckButton };
        function button:GetID() return self.id; end
        function button:SetScript(name, fn) self.scripts[name] = fn; end
        function button:SetText(text) self.text = text; end
        button.Count = shim.frames.newFrame("FontString");
        function button:SetNormalTexture(texture) self.texture = texture; end
        function button:GetNormalTexture()
            return { SetDesaturated = function(_, desaturated) button.desaturated = desaturated; end };
        end
        function button:SetChecked(checked) self.isChecked = checked and true or false; end
        function button:GetChecked() return self.isChecked; end
        function button:SetMotionScriptsWhileDisabled(on) self.motionWhileDisabled = on; end
        function button:Enable() self.enabled = true; end
        function button:Disable() self.enabled = false; end
        function button:Show() self.shown = true; end
        function button:Hide() self.shown = false; end
        function button:ClearAllPoints() self.anchor = nil; end
        function button:SetPoint(_, relativeTo, relativePoint, _, y)
            self.points = self.points + 1;
            self.anchor = { relativeTo = relativeTo, relativePoint = relativePoint, y = y };
        end
        function button:Click()
            if (self.isCheckButton) then
                self.isChecked = not self.isChecked;
            end
            self.scripts.OnClick(self);
        end
        return button;
    end

    --- The window as Window.xml lays it out, as far as OnLoad, Bind, Apply and OnHide reach it: two layer
    --- tabs (PanelTabButtonTemplate puts each in Tabs) and six side tabs. Hide runs OnHide as the
    --- client's does, and `dispatched` records each command that reached the store. Each panel keeps
    --- the scripts set on it in `scripts`; each list's box is a `Box`.
    --- A list column as Templates.xml's DebindUIListColumnTemplate lays it out.
    local function Column()
        local newFrame = shim.frames.newFrame;
        local column = Panel();
        column.HeaderArea = newFrame("Frame");
        column.ContentArea = { ScrollBox = Box(nil, newFrame("Button")), ScrollBar = newFrame("EventFrame") };
        column.ContentArea.ScrollBox.EmptyText = newFrame("FontString");
        function column:SetHeader(height) self.headerHeight = height; end
        function column:SetShown(shown) self.shown = shown; end
        return column;
    end

    local function WindowShape()
        local visible, dispatched = false, {};
        local newFrame = shim.frames.newFrame;
        local layerPanel = Panel();
        layerPanel.Tabs, layerPanel.SideTabs = { TabButton(1), TabButton(2) }, {};
        for i = 1, 6 do
            layerPanel.SideTabs[i] = TabButton(i, true);
        end
        layerPanel.List = Column();
        layerPanel.List.PickedLayers = newFrame("FontString");
        --- A menu button that keeps the generator it was set up with and does nothing else.
        local function Dropdown()
            local dropdown = newFrame("DropdownButton");
            function dropdown:SetupMenu(generator) self.generator = generator; end
            function dropdown:SetIsDefaultCallback() end
            function dropdown:SetDefaultCallback() end
            function dropdown:ValidateResetState() end
            function dropdown:SetEnabled(enabled) self.enabled = enabled; end
            return dropdown;
        end
        layerPanel.SortDropdown = Dropdown();
        local searchBox = newFrame("EditBox");
        function searchBox:HasFocus() return false; end
        function searchBox:GetText() return self.text or ""; end
        function searchBox:SetText(text) self.text = text; end
        function searchBox:SetEnabled(enabled) self.enabled = enabled; end
        local portraitRow = Panel();
        portraitRow.AddPortrait = newFrame("Button");
        function portraitRow.AddPortrait:SetSelectedState(pressed) self.pressed = pressed; end
        portraitRow.BindModePortrait = newFrame("Button");
        function portraitRow.BindModePortrait:SetSelectedState(pressed) self.pressed = pressed; end
        function portraitRow.BindModePortrait:EnableGamePadButton(on) self.gamepad = on; end
        portraitRow.HelpPortrait = newFrame("Button");
        function portraitRow.HelpPortrait:SetSelectedState(pressed) self.pressed = pressed; end
        portraitRow.CleanUpPortrait = newFrame("Button");
        function portraitRow.CleanUpPortrait:SetEnabled(enabled) self.enabled = enabled; end
        local resultPanel = Column();
        resultPanel.BindOverlay = newFrame("Frame");
        for _, name in ipairs({ "Instruction", "UnbindHint" }) do
            resultPanel.BindOverlay[name] = newFrame("FontString");
        end
        for _, name in ipairs({ "DoneButton", "CancelButton" }) do
            resultPanel.BindOverlay[name] = newFrame("Button");
        end
        local overviewFrame = Panel();
        overviewFrame.LayerPanel, overviewFrame.ResultPanel, overviewFrame.PortraitRow = layerPanel, resultPanel, portraitRow;
        overviewFrame.SearchBox, overviewFrame.FilterDropdown = searchBox, Dropdown();
        overviewFrame.HelpPlateButton = newFrame("Button");
        --- The plate's two frames hang off UIParent and are named in the XML; a window taken down hides them.
        _G.DebindUIHelpPlateCanvas, _G.DebindUIHelpPlateTooltip = newFrame("Button"), newFrame("Frame");
        --- The Switches panel as far as the window reaches it: it is bound, its help portrait is lit with the
        --- overview's, and the window shows one panel of the two.
        local switchesFrame = Panel();
        switchesFrame.helpTopic = "switches";
        switchesFrame.PortraitRow = Panel();
        switchesFrame.HelpPlateButton = newFrame("Button");
        switchesFrame.PortraitRow.HelpPortrait = newFrame("Button");
        function switchesFrame.PortraitRow.HelpPortrait:SetSelectedState(pressed) self.pressed = pressed; end
        function switchesFrame:Bind(store) self.boundTo = store; end
        local storageFrame = Panel();
        storageFrame.helpTopic = "storage";
        storageFrame.PortraitRow = Panel();
        storageFrame.PortraitRow.HelpPortrait = newFrame("Button");
        function storageFrame.PortraitRow.HelpPortrait:SetSelectedState(pressed) self.pressed = pressed; end
        function storageFrame:Bind(store) self.boundTo = store; end
        local settingsFrame = Panel();
        function settingsFrame:Bind(store) self.boundTo = store; end
        local settingsButton = newFrame("DropdownButton");
        function settingsButton:SetEnabled(enabled) self.enabled = enabled; end
        function settingsButton:IsEnabled() return self.enabled ~= false; end
        settingsButton.Icon = newFrame("Texture");
        function settingsButton.Icon:SetDesaturated(grey) self.grey = grey; end
        settingsButton.Tip = Panel();
        settingsButton.Tip.OkayButton = newFrame("Button");
        function settingsButton.Tip:Init(text, buttonText) self.text, self.buttonText = text, buttonText; end
        local bg, streaks = newFrame("Texture"), newFrame("Texture");
        for _, panel in ipairs({ overviewFrame, switchesFrame, storageFrame, settingsFrame, settingsButton.Tip, bg, streaks }) do
            function panel:SetShown(shown) self.shown = shown; end
        end
        --- The window's own tab strip, one tab for each panel it lists. OnLoad makes the strip with CreateFrame,
        --- which here hands back the same tab as the layer tabs' and a plain panel for the strip.
        _G.CreateFrame = function(_, _, _, template, id)
            if (template == "PanelTabButtonTemplate") then
                return TabButton(id);
            end
            local strip = Panel();
            function strip:SetShown(shown) self.shown = shown; end
            return strip;
        end;
        local frame = Mixin({
            Overview = overviewFrame,
            Switches = switchesFrame,
            Storage = storageFrame,
            Settings = settingsFrame,
            SettingsButton = settingsButton,
            Bg = bg,
            TopTileStreaks = streaks,
            PanelTabs = { Tabs = { TabButton(1), TabButton(2), TabButton(3) }, numTabs = 3,
                SetShown = function(self, shown) self.shown = shown; end },
            disabledPanels = {},
            CloseButton = newFrame("Button"),
            store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end },
        }, DebindUIWindowMixin);
        frame.CombatNotice = newFrame("FontString");
        function frame.CombatNotice:SetText(text) self.text = text; end
        function frame.CombatNotice:SetShown(shown) self.shown = shown; end
        function frame:GetName() return "DebindUIWindow"; end
        function frame:SetTitle(title) self.title = title; end
        function frame:SetPortraitToAsset(texture) self.portrait = texture; end
        function frame:RegisterForDrag(button) self.dragButton = button; end
        function frame:IsShown() return visible; end
        function frame:Show() visible = true; end
        function frame:Hide()
            if (visible) then
                visible = false;
                self:OnHide();
            end
        end
        function frame:SetShown(shown)
            if (shown) then self:Show(); else self:Hide(); end
        end
        local registered = {};
        frame.registered = registered;
        function frame:RegisterEvent(event) registered[event] = true; end
        function frame:UnregisterEvent(event) registered[event] = nil; end
        return frame, dispatched;
    end

    --- The types of what reached the store, as "CloseWindow, NameAndIconChanged".
    local function Sent(dispatched)
        local types = {};
        for i, command in ipairs(dispatched) do
            types[i] = command.type;
        end
        return table.concat(types, ", ");
    end

    --- The window as Bind finds it once OnLoad has run, with binders that keep what each list was
    --- applied in `applied`.
    local function WindowFrame()
        local frame, dispatched = WindowShape();
        local function Binder()
            return { applied = {}, Apply = function(self, list) self.applied[#self.applied + 1] = list; end };
        end
        frame.layerList, frame.keyList = Binder(), Binder();
        DebindUI.NarrowingControls.Init(frame.Overview, function(command)
            dispatched[#dispatched + 1] = command;
        end);
        return frame, dispatched;
    end

    local function WindowView(shown)
        return { shown = shown, disabledPanels = {} };
    end

    -- A hidden window cannot open itself, so it subscribes from the start and never lets go; each list
    -- draws only while its own panel shows, and so do the layer tabs.
    test("the bound window draws what the store holds, and each list and the layer tabs on its own panel", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame = WindowFrame();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Flush();
        check(not frame:IsShown() and frame.shown == false, "bound, the closed window was not drawn closed by the next flush");
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(frame:IsShown(), "the flush that opened the window did not show it");
        local overview, model = frame.Overview, store.model;

        local LayerTabs, realApply, tabs = DebindUI.LayerTabs, DebindUI.LayerTabs.Apply, {};
        LayerTabs.Apply = function(panel, view) tabs[#tabs + 1] = { panel, view }; end;
        local ok, err = pcall(function()
            local panels = { overview, overview.LayerPanel, overview.LayerPanel.List, overview.ResultPanel };
            for _, panel in ipairs(panels) do
                check(panel.scripts.OnShow and panel.scripts.OnHide, "a panel subscribes nothing while it shows");
                panel.scripts.OnShow();
            end
            store:Flush();
            local layerApplied, keyApplied = frame.layerList.applied, frame.keyList.applied;
            check(#tabs == 1 and tabs[1][1] == overview.LayerPanel and tabs[1][2].layerTab == 1,
                "shown, the layer panel was not drawn the layer tabs by the next flush");
            check(#layerApplied == 1 and layerApplied[1].built == model.lists.layerList(model),
                "shown, the layer panel's list was not drawn the layer list");
            check(#keyApplied == 1 and keyApplied[1].built == model.lists.keyList(model),
                "shown, the result panel was not drawn the key list");
            for _, panel in ipairs(panels) do
                panel.scripts.OnHide();
            end
            store:Dispatch({ type = "PickLayerTab", tab = 2 });
            store:Flush();
            check(#tabs == 1 and #layerApplied == 1 and #keyApplied == 1, "hidden, a panel was drawn again");
        end);
        LayerTabs.Apply = realApply;
        check(ok, err);
    end);

    -- ESC hides the window outside Apply, and what it closes is the model's to say (Escape): the window
    -- stands again at once, and the render that draws it closed takes it down.
    test("the window ESC hid stands again, and is taken down by the render that draws it closed", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            local frame, dispatched = WindowFrame();
            frame:Apply(WindowView(true));
            check(frame:IsShown(), "the first render did not show the window");
            frame:OnKeyDown("ESCAPE");
            frame:Hide();
            check(frame:IsShown(), "ESC's hide was not put back");
            check(Sent(dispatched) == "Escape", "ESC sent " .. Sent(dispatched));
            frame:Apply(WindowView(false));
            check(not frame:IsShown(), "a render drawing the window closed left it up");
        end);
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    test("the window wears the addon's icon as its portrait once loaded", function()
        local frame = WindowFrame();
        frame:OnLoad();
        check(frame.portrait == DebindUI.Core.Constants.ADDON_ICON, "the portrait is " .. tostring(frame.portrait));
    end);

    --- The window drawn open on `panel`, with the drop allowed or not, and a spell on the cursor.
    local function DropWindow(panel, allowed, holding)
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        frame.Overview.LayerPanel.List.Highlight = shim.frames.newFrame("Frame");
        frame.panelFrames = { overview = frame.Overview, switches = frame.Switches, storage = frame.Storage };
        local view = WindowView(true);
        view.panel, view.dropAllowed = panel, allowed;
        frame:Apply(view);
        local cursor = require("wow_shim").world.cursor;
        for k in pairs(cursor) do cursor[k] = nil; end
        if (holding) then
            cursor[1], cursor[2], cursor[3], cursor[4] = "spell", 1, "spell", 6603;
        end
        return frame, dispatched;
    end

    --- Puts the cursor back to empty after a case that held something, however the case ended.
    local function EmptyCursor()
        local cursor = require("wow_shim").world.cursor;
        for k in pairs(cursor) do cursor[k] = nil; end
    end

    test("a drop is taken only on the overview, with the drop allowed and something held, and then the click is not a press", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            local frame, dispatched = DropWindow("overview", true, true);
            check(frame:Drop() == true and Sent(dispatched) == "DropAction", "an allowed drop: " .. Sent(dispatched));
            check(dispatched[1].entry.value == 6603, "the entry was not what the cursor held");
            frame, dispatched = DropWindow("overview", false, true);
            check(frame:Drop() == false and Sent(dispatched) == "", "a drop the model does not allow was offered: " .. Sent(dispatched));
            frame, dispatched = DropWindow("switches", true, true);
            check(frame:Drop() == false and Sent(dispatched) == "", "a drop on the Switches panel was offered");
            frame, dispatched = DropWindow("overview", true, false);
            check(frame:Drop() == false and Sent(dispatched) == "", "a drop of nothing was offered");
        end);
        EmptyCursor();
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    test("two scripts reading one release send one drop, and the next frame sends again", function()
        local now = 10;
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return now; end;
        local ok, err = pcall(function()
            local frame, dispatched = DropWindow("overview", true, true);
            check(frame:Drop() == true and frame:Drop() == true, "the second read was not taken for a drop");
            check(Sent(dispatched) == "DropAction", "one release sent " .. Sent(dispatched));
            now = 11;
            frame:Drop();
            check(Sent(dispatched) == "DropAction, DropAction", "the next frame sent " .. Sent(dispatched));
        end);
        EmptyCursor();
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    test("a drop reads the cursor once and sends the entry it read", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local Cursor, realEntry, reads, read = DebindUI.Cursor, DebindUI.Cursor.Entry, 0, nil;
        local ok, err = pcall(function()
            local frame, dispatched = DropWindow("overview", true, true);
            Cursor.Entry = function()
                reads = reads + 1;
                read = realEntry();
                return read;
            end;
            frame:Drop();
            check(reads == 1, "one drop read the cursor " .. reads .. " times");
            check(dispatched[#dispatched].entry == read, "the drop sent another entry than the one it read");
        end);
        Cursor.Entry = realEntry;
        EmptyCursor();
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    test("ESC says it is holding only when the window takes a drop", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            for _, case in ipairs({ { "overview", true, true, true }, { "overview", false, true, false },
                { "switches", true, true, false }, { "overview", true, false, false } }) do
                local frame, dispatched = DropWindow(case[1], case[2], case[3]);
                frame:OnKeyDown("ESCAPE");
                frame:Hide();
                check(dispatched[#dispatched].type == "Escape" and dispatched[#dispatched].holding == case[4],
                    case[1] .. " " .. tostring(case[2]) .. " " .. tostring(case[3]) .. ": holding " .. tostring(dispatched[#dispatched].holding));
            end
        end);
        EmptyCursor();
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    -- Each stamp marks the hide it went with. Once a render has shown the window again, a sweep later in
    -- the same frame is somebody else's and the window goes back up.
    test("a sweep after the window was shown again in the frame of its ESC close puts it back", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            local frame = WindowFrame();
            frame:Apply(WindowView(true));
            frame:OnKeyDown("ESCAPE");
            frame:Hide();
            frame:Apply(WindowView(true));
            check(frame:IsShown(), "the render did not show the window again");
            frame:Hide();
            check(frame:IsShown(), "the sweep took the window down for good");
        end);
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    --- The window and the popups bound to one real store, the window open and a delete question up.
    --- Answers the frame, the store and a function that takes down what the case left on screen.
    local function WindowWithQuestion()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame = WindowFrame();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        DebindUI.StaticPopups.Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        -- Two, so that the sentence counts them and names no action of the core's.
        local copies = { {}, {} };
        store:Dispatch({ type = "AskPopup", kind = "delete", copies = copies, targets = copies });
        store:Flush();
        check(frame:IsShown() and #shim.world.popups == 1, "the window and the question were not both up");
        return frame, store, function()
            for i = #shim.world.popups, 1, -1 do
                shim.world.popups[i]:Hide();
            end
        end;
    end

    -- The question lives in the model and the window frame's only part is the CloseWindow it sends, so this
    -- holds the frame's close to the popup through a real store.
    test("a question comes down with the window when ESC closes it", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local frame, store, cleanup = WindowWithQuestion();
        local ok, err = pcall(function()
            frame:OnKeyDown("ESCAPE");
            frame:Hide();
            store:Flush();
            check(#shim.world.popups == 0, "ESC's close left the question up");
            check(store.model.state.staticPopup.kind == nil, "ESC's close left the question in the model");
        end);
        _G.GetTime = realGetTime;
        cleanup();
        check(ok, err);
    end);

    test("a sweep that puts the window back leaves the question standing", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local frame, store, cleanup = WindowWithQuestion();
        local ok, err = pcall(function()
            frame:Hide();
            store:Flush();
            check(frame:IsShown(), "the sweep took the window down");
            check(#shim.world.popups == 1 and store.model.state.staticPopup.kind == "delete", "the sweep took the question down");
        end);
        _G.GetTime = realGetTime;
        cleanup();
        check(ok, err);
    end);

    --- Which of NAME_AND_ICON_EVENT_LIST (ActionNames.lua) `frame` listens for, out of how many, as
    --- "n/m", and how many events beside them. names_spec holds the list against the table.
    local function Listening(frame)
        local wanted, heard, listed = 0, 0, {};
        for _, event in ipairs(DebindPrivate.NAME_AND_ICON_EVENT_LIST) do
            listed[event] = true;
            wanted = wanted + 1;
            if (frame.registered[event]) then
                heard = heard + 1;
            end
        end
        local extra = 0;
        for event in pairs(frame.registered) do
            if (not listed[event]) then
                extra = extra + 1;
            end
        end
        return heard .. "/" .. wanted .. (extra > 0 and (" and " .. extra .. " more") or "");
    end

    -- ESC's close never reaches Apply's own branch: the render of its CloseWindow finds the window
    -- already applied as down.
    test("the window listens for every name-and-icon event while it is up, and none once Apply or ESC takes it down", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            local frame = WindowFrame();
            local all = tostring(#DebindPrivate.NAME_AND_ICON_EVENT_LIST);
            check(all ~= "0", "the table names no event");
            frame:Apply(WindowView(true));
            check(Listening(frame) == all .. "/" .. all .. " and 1 more" and frame.registered.CURSOR_CHANGED, "open: " .. Listening(frame));
            frame:Apply(WindowView(false));
            check(Listening(frame) == "0/" .. all and not frame.registered.CURSOR_CHANGED, "closed by a render: " .. Listening(frame));
            frame:Apply(WindowView(true));
            frame:OnKeyDown("ESCAPE");
            frame:Hide();
            frame:Apply(WindowView(false));
            check(Listening(frame) == "0/" .. all and not frame.registered.CURSOR_CHANGED, "closed by ESC: " .. Listening(frame));
        end);
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    test("a close of the window has the names the macro bodies chose forgotten, and a draw while it is up does not", function()
        local real, asked = DebindUI.MacroIcons.Forget, 0;
        DebindUI.MacroIcons.Forget = function() asked = asked + 1; end;
        local ok, err = pcall(function()
            local frame = WindowFrame();
            frame:Apply(WindowView(true));
            frame:Apply(WindowView(true));
            check(asked == 0, "forgotten while the window is up");
            frame:Apply(WindowView(false));
            check(asked == 1, "forgotten " .. asked .. " times by the close");
        end);
        DebindUI.MacroIcons.Forget = real;
        check(ok, err);
    end);

    -- Neither is a close, and a name that moves while the UI is hidden has to be drawn when it comes back.
    test("another window's sweep and a hidden UIParent leave the window listening", function()
        local realGetTime = _G.GetTime;
        _G.GetTime = function() return 10; end;
        local ok, err = pcall(function()
            local frame = WindowFrame();
            frame:Apply(WindowView(true));
            local open = Listening(frame);
            frame:Hide();
            check(frame:IsShown(), "the sweep was not put back");
            check(Listening(frame) == open, "after a sweep: " .. Listening(frame));
            frame:OnHide();
            check(Listening(frame) == open, "after UIParent hid: " .. Listening(frame));
        end);
        _G.GetTime = realGetTime;
        check(ok, err);
    end);

    --- The window with the geometry its position is kept by: where it hangs (`anchor`, the last SetPoint) and
    --- where StopMovingOrSizing leaves it (`dropped`). `fn` runs with the screen, the macro window and the
    --- saved position stood in for, and all of it is put back.
    local function WithMovableWindow(fn)
        local frame = WindowFrame();
        frame.dropped = { left = 310.5, top = 700.25 };
        function frame:GetWidth() return 867; end
        function frame:GetHeight() return 620; end
        function frame:ClearAllPoints() self.anchor = nil; end
        function frame:SetPoint(point, relativeTo, relativePoint, x, y)
            self.anchor = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x, y = y };
        end
        function frame:StartMoving() self.moving = true; end
        function frame:StopMovingOrSizing() self.moving = false; end
        function frame:SetUserPlaced(placed) self.userPlaced = placed; end
        function frame:GetLeft() return self.dropped.left; end
        function frame:GetTop() return self.dropped.top; end
        local sides = { n = 0 };
        local macro = { IsShown = function() return sides.shown; end, UpdateSide = function() sides.n = sides.n + 1; end };
        -- An XML frame, not built here: rawget keeps the read from counting as a spec reaching a global nothing defines.
        local realMacro, realParent = rawget(_G, "DebindUIEditMacro"), _G.UIParent;
        local vars = DebindUI.GetUIVars();
        local realMain = vars.main;
        vars.main = nil;
        _G.DebindUIEditMacro = macro;
        _G.UIParent = { GetWidth = function() return 1920; end, GetHeight = function() return 1080; end };
        local ok, err = pcall(fn, frame, vars, sides);
        _G.DebindUIEditMacro, _G.UIParent = realMacro, realParent;
        vars.main = realMain;
        check(ok, err);
    end

    test("the window is dragged by the left button", function()
        local frame = WindowFrame();
        frame:OnLoad();
        check(frame.dragButton == "LeftButton", "the window is registered for " .. tostring(frame.dragButton));
    end);

    test("a window nobody has moved is first shown centred, hanging by its top left corner", function()
        WithMovableWindow(function(frame)
            frame:OnShow();
            local anchor = frame.anchor;
            check(anchor and anchor.point == "TOPLEFT" and anchor.relativeTo == _G.UIParent and anchor.relativePoint == "BOTTOMLEFT",
                "the window is not hung by its top left corner on the screen's bottom left");
            check(anchor.x == (1920 - 867) / 2 and anchor.y == (1080 + 620) / 2,
                "the corner is at " .. tostring(anchor.x) .. ", " .. tostring(anchor.y));
        end);
    end);

    test("the saved position is where the window is first shown, and a later show leaves it where the player put it", function()
        WithMovableWindow(function(frame, vars)
            vars.main = { pos = { x = 40, y = 900 } };
            frame:OnShow();
            check(frame.anchor.x == 40 and frame.anchor.y == 900, "first shown at " .. tostring(frame.anchor.x) .. ", " .. tostring(frame.anchor.y));
            frame.anchor = nil;
            frame:OnShow();
            check(frame.anchor == nil, "a second show anchored the window again");
        end);
    end);

    test("a saved position that is not two numbers is no position", function()
        WithMovableWindow(function(frame, vars)
            vars.main = { pos = { x = "40", y = 900 } };
            frame:OnShow();
            check(frame.anchor.x == (1920 - 867) / 2, "a position with a string in it was used");
        end);
    end);

    test("a drop is saved as the top left corner, hung by it, and keeps the client from keeping a position too", function()
        WithMovableWindow(function(frame, vars)
            frame:OnDragStart();
            check(frame.moving == true, "the drag did not start moving the window");
            frame.userPlaced = true;
            frame:OnDragStop();
            check(frame.moving == false, "the drop did not stop it");
            check(frame.userPlaced == false, "the client was left keeping a position of its own");
            check(vars.main and vars.main.pos and vars.main.pos.x == 310.5 and vars.main.pos.y == 700.25, "the drop was not saved");
            check(frame.anchor and frame.anchor.point == "TOPLEFT" and frame.anchor.x == 310.5 and frame.anchor.y == 700.25,
                "the window was not hung by the corner that was saved");
        end);
    end);

    test("a close while the window is being dragged ends the drag and saves where it stood, and a close with no drag saves nothing", function()
        WithMovableWindow(function(frame, vars)
            frame:Apply(WindowView(true));
            frame:Apply(WindowView(false));
            check(vars.main == nil, "a close with no drag saved a position");
            frame:Apply(WindowView(true));
            frame:OnDragStart();
            local stoodUp;
            local realStop = frame.StopMovingOrSizing;
            function frame:StopMovingOrSizing() stoodUp = self:IsShown(); realStop(self); end
            frame:Apply(WindowView(false));
            check(frame.moving == false and stoodUp == true, "the drag was not ended while the window still stood");
            check(vars.main and vars.main.pos and vars.main.pos.x == 310.5 and vars.main.pos.y == 700.25,
                "the position of the window at its close was not saved");
        end);
    end);

    test("a drop moves the macro window to the side with room only while it is up", function()
        WithMovableWindow(function(frame, _, sides)
            frame:OnDragStop();
            check(sides.n == 0, "a macro window that is down was placed");
            sides.shown = true;
            frame:OnDragStop();
            check(sides.n == 1, "the macro window that is up was not placed again");
        end);
    end);

    test("a name-and-icon event the window hears reaches the store as NameAndIconChanged", function()
        local frame, dispatched = WindowFrame();
        frame:Apply(WindowView(true));
        frame:OnEvent("SPELLS_CHANGED");
        check(Sent(dispatched) == "NameAndIconChanged", "sent " .. Sent(dispatched));
    end);

    -- The [+] of the portrait row is the one way the catalog opens, and it stands pressed while the catalog
    -- adds: drawn from the model on its own panel, like the lists.
    test("the [+] sends ToggleCatalog and is drawn pressed while the catalog is up", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local portrait = frame.Overview.PortraitRow.AddPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "ToggleCatalog", "sent " .. Sent(dispatched));

        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(next(frame.Overview.PortraitRow.scripts) == nil, "the row's scripts were replaced: its own OnShow lays the buttons out");
        check(portrait.pressed == false, "pressed with the catalog closed");
        store:Dispatch({ type = "ToggleCatalog" });
        store:Flush();
        check(portrait.pressed == true, "not pressed while the catalog adds");
        store:Dispatch({ type = "CloseCatalog" });
        store:Flush();
        check(portrait.pressed == false, "still pressed once it closed");
    end);

    test("the help portrait toggles the first help page and is drawn pressed while the help window is up", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local portrait = frame.Overview.PortraitRow.HelpPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "ToggleHelp" and dispatched[1].name == "setting-keys-up", "sent " .. Sent(dispatched));

        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(portrait.pressed == false, "pressed with the help closed");
        store:Dispatch({ type = "ShowHelp", name = "ordering" });
        store:Flush();
        check(portrait.pressed == false, "pressed for another page than the one it opens");
        store:Dispatch({ type = "ShowHelp", name = "setting-keys-up" });
        store:Flush();
        check(portrait.pressed == true, "not pressed while its page is up");
        store:Dispatch({ type = "CloseHelp" });
        store:Flush();
        check(portrait.pressed == false, "still pressed once it closed");
    end);

    --- A database with nothing in it, for the tests of the window that draw from the store.
    local function EmptyProfile()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    test("a tab of a panel whose addon is switched off is dark, says why in its tooltip, and is lit again when it is on", function()
        EmptyProfile();
        local frame = WindowFrame();
        frame:OnLoad();
        frame:Bind(DebindUI.NewStore());
        local panels, tabs = DebindUI.Window.PANELS, frame.PanelTabs.Tabs;
        local storage;
        for i, panel in ipairs(panels) do
            storage = panel.key == "storage" and i or storage;
        end
        local function View(disabled)
            local view = WindowView(true);
            view.panel = "overview";
            view.disabledPanels = { storage = disabled };
            return view;
        end
        frame:Apply(View(true));
        check(tabs[storage].isDisabled == 1 and tabs[storage].enabled == false and tabs[1].isDisabled == nil, "the Storage tab is not the one dark");
        check(tabs[storage].motionWhileDisabled == true and not tabs[1].motionWhileDisabled, "only the dark tab hears the cursor");
        tabs[storage].scripts.OnEnter(tabs[storage]);
        check(Texts(GameTooltip.lines) == DebindPrivate.L["STORAGE_TITLE"] .. "\n" .. DebindPrivate.L["STORAGE_MENU_DESC"] .. "\n" .. DebindPrivate.L["PANEL_ADDON_MISSING"],
            "the tooltip: " .. Texts(GameTooltip.lines));
        tabs[storage].scripts.OnLeave(tabs[storage]);
        tabs[1].scripts.OnEnter(tabs[1]);
        check(Texts(GameTooltip.lines) == DebindPrivate.L["OVERVIEW"] .. "\n" .. DebindPrivate.L["OVERVIEW_DESC"], "another tab warns: " .. Texts(GameTooltip.lines));
        tabs[1].scripts.OnLeave(tabs[1]);
        frame:Apply(View(false));
        check(tabs[storage].isDisabled == nil and tabs[storage].enabled == true, "the Storage tab stays dark");
        check(tabs[storage].motionWhileDisabled == false, "a lit tab still hears the cursor while disabled");
        tabs[storage].scripts.OnEnter(tabs[storage]);
        check(not Texts(GameTooltip.lines):find(DebindPrivate.L["PANEL_ADDON_MISSING"], 1, true), "a lit tab warns");
        tabs[storage].scripts.OnLeave(tabs[storage]);
    end);

    test("the window has a tab for each panel, and the panel in view is the only one shown, with its tab chosen", function()
        EmptyProfile();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local panels, tabs = DebindUI.Window.PANELS, frame.PanelTabs.Tabs;
        check(#tabs == #panels, "the window has " .. #tabs .. " tabs for " .. #panels .. " panels");
        for i, panel in ipairs(panels) do
            check(tabs[i].text == DebindPrivate.L[panel.title], "tab " .. i .. " says " .. tostring(tabs[i].text));
            tabs[i].scripts.OnClick(tabs[i]);
            local sent = dispatched[#dispatched];
            check(sent.type == "SelectPanel" and sent.panel == panel.key, "tab " .. i .. " sent " .. tostring(sent.type) .. " " .. tostring(sent.panel));
            tabs[i].scripts.OnEnter(tabs[i]);
            check(Texts(GameTooltip.lines) == DebindPrivate.L[panel.title] .. "\n" .. DebindPrivate.L[panel.desc],
                "tab " .. i .. " says in its tooltip " .. Texts(GameTooltip.lines));
            tabs[i].scripts.OnLeave(tabs[i]);
        end

        local store = DebindUI.NewStore();
        frame:Bind(store);
        check(frame.Switches.boundTo == store, "the Switches panel was not bound");
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(frame.Overview.shown == true and frame.Switches.shown == false, "the window did not open on the overview alone");
        check(frame.PanelTabs.selectedTab == 1, "the overview's tab is not chosen: " .. tostring(frame.PanelTabs.selectedTab));
        store:Dispatch({ type = "SelectPanel", panel = "switches" });
        store:Flush();
        check(frame.Overview.shown == false and frame.Switches.shown == true, "the panel was not changed");
        check(frame.PanelTabs.selectedTab == 2, "the Switches tab is not chosen: " .. tostring(frame.PanelTabs.selectedTab));
        local chosen = #shim.world.selectedTabs;
        store:Dispatch({ type = "ShowHelp", name = "ordering" });
        store:Flush();
        check(#shim.world.selectedTabs == chosen, "the tabs were chosen again with the panel unchanged");
        check(frame.Switches.PortraitRow.HelpPortrait.pressed == false, "the help portrait of the Switches panel is lit for another page");
        store:Dispatch({ type = "ShowHelp", name = "switches" });
        store:Flush();
        check(frame.Switches.PortraitRow.HelpPortrait.pressed == true, "the help portrait of the Switches panel is not lit for its page");
        check(frame.Overview.PortraitRow.HelpPortrait.pressed == false, "the overview's help portrait is lit for the Switches page");
        check(frame.Storage.PortraitRow.HelpPortrait.pressed == false, "the help portrait of the Storage panel is lit for the Switches page");
        store:Dispatch({ type = "ShowHelp", name = "storage" });
        store:Flush();
        check(frame.Storage.PortraitRow.HelpPortrait.pressed == true, "the help portrait of the Storage panel is not lit for its page");
    end);

    test("the window's title carries the version and names the panel in view", function()
        EmptyProfile();
        local frame = WindowFrame();
        local realLabel = DebindPrivate.GetVersionLabel;
        DebindPrivate.GetVersionLabel = function() return "v9"; end;
        local ok, err = pcall(function()
            frame:OnLoad();
            local store = DebindUI.NewStore();
            frame:Bind(store);
            local function Title(command, panel)
                store:Dispatch(command);
                store:Flush();
                local expected = DebindPrivate.L["ADDON_NAME"] .. " |cff9d9d9dv9|r - " .. panel;
                check(frame.title == expected, "the title says " .. tostring(frame.title) .. ", not " .. expected);
            end
            Title({ type = "ToggleWindow" }, DebindPrivate.L["OVERVIEW"]);
            Title({ type = "SelectPanel", panel = "switches" }, DebindPrivate.L["SWITCHES"]);
            Title({ type = "ToggleSettings" }, SETTINGS);
            Title({ type = "ToggleSettings" }, DebindPrivate.L["SWITCHES"]);
        end);
        DebindPrivate.GetVersionLabel = realLabel;
        check(ok, err);
    end);

    -- The gear is on the window and not on a panel, and no tab stands for what it opens.
    test("the gear asks for the settings screen, which stands alone on a background of its own", function()
        EmptyProfile();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local gear = frame.SettingsButton;
        gear:GetScript("OnMouseUp")(gear, "LeftButton", false);
        check(#dispatched == 0, "a press let go outside the gear was taken");
        gear:SetEnabled(false);
        gear:GetScript("OnMouseUp")(gear, "LeftButton", true);
        check(#dispatched == 0, "a dark gear was taken");
        gear:SetEnabled(true);
        gear:GetScript("OnMouseUp")(gear, "LeftButton", true);
        check(Sent(dispatched) == "ToggleSettings", "the gear sent " .. Sent(dispatched));
        check(gear.Tip.text == DebindPrivate.L["SETTINGS_TIP"] and gear.Tip.buttonText == HELP_TIP_BUTTON_GOT_IT,
            "the balloon says " .. tostring(gear.Tip.text) .. " over " .. tostring(gear.Tip.buttonText));
        gear.Tip.OkayButton:GetScript("OnClick")(gear.Tip.OkayButton);
        check(Sent(dispatched) == "ToggleSettings, CloseSettingsTip", "the balloon's button sent " .. Sent(dispatched));

        local store = DebindUI.NewStore();
        frame:Bind(store);
        check(frame.Settings.boundTo == store, "the settings screen was not bound");
        local function Send(command)
            store:Dispatch(command);
            store:Flush();
        end
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleSettings" });
        check(frame.Settings.shown == true and frame.Overview.shown == false, "the screen does not stand alone");
        check(frame.PanelTabs.shown == false, "the tabs stayed");
        check(frame.Bg.shown == false and frame.TopTileStreaks.shown == false, "the window's background stayed over the screen's");
        Send({ type = "ToggleSettings" });
        check(frame.Settings.shown == false and frame.Overview.shown == true, "the panel did not come back");
        check(frame.PanelTabs.shown == true and frame.PanelTabs.selectedTab == 1, "its tab did not come back");
        check(frame.Bg.shown == true and frame.TopTileStreaks.shown == true, "the window's background did not come back");
        Send({ type = "ToggleBindMode" });
        check(gear.enabled == false and gear.Icon.grey == true, "the bind mode left the gear lit");
        Send({ type = "CancelBindMode" });
        check(gear.enabled == true and gear.Icon.grey == false, "the gear stayed dark");
    end);

    local SettingsFrames = dofile(ctx.root .. "/switchsettings_frame.lua")(shim);

    --- The strip over the right column as TabSystemTemplate makes it: Blizzard's own TabSystemMixin
    --- (`blizzard/TabSystem.lua`) over tab buttons that keep what the strip tells them. A press is what
    --- TabSystemButtonMixin:OnClick does, SetTab as a user's action. Playing the sound is the mixin's own.
    local function TabSystem()
        local strip = Mixin(shim.frames.newFrame("Frame"), TabSystemMixin);
        strip.tabs = {};
        strip.tabSelectSound = 4242;
        strip.tabPool = { Acquire = function()
            local tab = { shown = false };
            function tab:Init(tabID, text) self.tabID, self.text, self.isSelected = tabID, text, false; end
            function tab:Show() self.shown = true; end
            function tab:GetTabID() return self.tabID; end
            function tab:SetTabSelected(selected) self.isSelected = selected; end
            function tab:SetTabEnabled(enabled, errorReason) self.forceDisabled, self.errorReason = not enabled, errorReason; end
            function tab:IsForceDisabled() return self.forceDisabled, self.errorReason; end
            function tab:Click() strip:SetTab(self.tabID, true); end
            return tab;
        end };
        function strip:MarkDirty() end
        return strip;
    end

    --- The Switches panel as Switches.xml lays it out: two columns, the strip over the second, the settings frame
    --- over it, and a portrait row with the new-switch and help portraits.
    local function SwitchesPanelFrame()
        local panel = Mixin({
            List = Column(),
            Detail = Column(),
            Settings = SettingsFrames.NewSettings(),
            PortraitRow = Panel(),
            HelpPlateButton = shim.frames.newFrame("Button"),
            scripts = {},
        }, DebindUISwitchesPanelMixin);
        panel.Detail.TabSystem = TabSystem();
        panel.PortraitRow.NewPortrait = shim.frames.newFrame("Button");
        panel.PortraitRow.HelpPortrait = shim.frames.newFrame("Button");
        function panel:SetScript(name, fn) self.scripts[name] = fn; end
        return panel;
    end

    test("the Switches panel's help portrait opens the switches page", function()
        EmptyProfile();
        local panel = SwitchesPanelFrame();
        local dispatched = {};
        panel.store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end };
        panel:OnLoad();
        local portrait = panel.PortraitRow.HelpPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "ToggleHelp" and dispatched[1].name == "switches", "sent " .. Sent(dispatched));
    end);

    test("the Switches panel draws its list and its right column while it shows, and presses reach the store as picks", function()
        EmptyProfile();
        DebindPrivate.CreateSwitch("$a");
        local panel = SwitchesPanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Flush();
        local listEmpty, detailEmpty = panel.List.ContentArea.ScrollBox.EmptyText, panel.Detail.ContentArea.ScrollBox.EmptyText;
        check(listEmpty.__shown == nil and detailEmpty.__shown == nil, "a hidden panel was drawn");
        panel.List.scripts.OnShow();
        panel.Detail.scripts.OnShow();
        store:Flush();
        check(listEmpty.__shown == false, "the list says it is empty with a switch in it");
        check(detailEmpty.__shown == true and detailEmpty.text == DebindPrivate.L["SWITCHES_DETAIL_EMPTY"],
            "the right column does not say to pick one: " .. tostring(detailEmpty.text));
        local box = panel.List.ContentArea.ScrollBox;
        check(#box.frames == 1 and box.frames[1]:GetElementData().item == "$a", "the list holds " .. #box.frames .. " rows");
        box.frames[1].onPress(box.frames[1]:GetElementData(), { button = "LeftButton" });
        check(Sent(dispatched) == "PickSwitch" and dispatched[1].name == "$a", "the press sent " .. Sent(dispatched));
        panel.List.scripts.OnHide();
        panel.Detail.scripts.OnHide();
    end);

    test("a switch row writes what it is given and nothing when given the same again, and its press hands on the click", function()
        local writes = {};
        local function Text(name)
            return { SetText = function(_, text) writes[#writes + 1] = { name, text }; end,
                SetShown = function(_, shown) writes[#writes + 1] = { name .. "Shown", shown }; end,
                SetPoint = function(_, point, relativeTo, relativePoint, x)
                    writes[#writes + 1] = { name .. "Point", point, relativeTo, relativePoint, x };
                end };
        end
        local pressed;
        local frame = Mixin({
            Name = Text("Name"), Status = Text("Status"), SelectedHighlight = Text("Lit"),
            -- Its own test below reads the button; here only the name and the status are counted.
            Toggle = { SetText = function() end, SetShown = function() end, SetEnabled = function() end },
            onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end,
            GetElementData = function() return "element"; end,
        }, DebindUISwitchRowMixin);
        local MODES = DebindPrivate.Constants.SWITCH_MODES;
        local L = DebindPrivate.L;
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = true, picked = false });
        local on = "$a  " .. HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(L["SWITCH_ON"]);
        check(writes[1][1] == "Name" and writes[1][2] == on, "a switch that is on reads " .. tostring(writes[1][2]));
        local count = #writes;
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = true, picked = false });
        check(#writes == count, "the same row wrote again");
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = true });
        check(writes[count + 1][2] == "$a  " .. HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(L["SWITCH_OFF"]), "off reads " .. tostring(writes[count + 1][2]));
        writes = {};
        frame:Apply({ name = "$a", mode = MODES.EXPR, on = false, picked = true });
        check(writes[1][2] == "$a" and writes[2][1] == "StatusShown" and writes[2][2] == true and writes[3][2] == L["SWITCH_AUTOMATIC"],
            "a computed switch reads " .. tostring(writes[1][2]) .. " / " .. tostring(writes[3] and writes[3][2]));
        check(writes[4][1] == "NamePoint" and writes[4][2] == "RIGHT" and writes[4][3] == frame.Status and writes[4][4] == "LEFT",
            "the name does not stop at the status");
        writes = {};
        frame:Apply({ name = "$a", mode = MODES.IGNORE, on = false, picked = true });
        check(writes[#writes][2] == L["SWITCH_IGNORED"], "an ignored switch reads " .. tostring(writes[#writes][2]));
        for _, write in ipairs(writes) do
            check(write[1] ~= "NamePoint", "the name was anchored again for a status that stayed");
        end
        writes = {};
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = true });
        local last = writes[#writes];
        check(last[1] == "NamePoint" and last[3] == frame and last[4] == "RIGHT" and last[5] == -92,
            "the name did not go back to the room kept for a button");
        frame:OnClick("LeftButton");
        check(pressed and pressed[1] == "element" and pressed[2].button == "LeftButton", "the click was not handed on");
    end);

    --- A check button as far as the tri-state box reaches it: its two textures, its caption, and what it was told.
    local function CheckBox()
        local newFrame = shim.frames.newFrame;
        local box = newFrame("CheckButton");
        box.normalTexture, box.markTexture = newFrame("Texture"), newFrame("Texture");
        function box.markTexture:SetAtlas(atlas) self.atlas = atlas; end
        function box.markTexture:SetSize(width, height) self.width, self.height = width, height; end
        function box:GetNormalTexture() return self.normalTexture; end
        function box:GetCheckedTexture() return self.markTexture; end
        function box:SetChecked(checked) self.checked = checked; end
        function box:GetWidth() return 24; end
        function box:SetScript(name, fn) self.scripts = self.scripts or {}; self.scripts[name] = fn; end
        box.Text = newFrame("FontString");
        function box.Text:SetText(text) self.text = text; end
        function box.Text:GetStringWidth() return 40; end
        return box;
    end

    --- The right column of the Storage panel: a column and the box that stands in its band.
    --- UIPanelDynamicResizeButtonTemplate's: the XML's width and the template's padding, and a label 7 a letter.
    local function VerbButton()
        local button = shim.frames.newFrame("Button");
        button.width, button.padding = 80, 40;
        function button:GetWidth() return self.width; end
        function button:SetWidth(width) self.width = width; end
        function button:GetTextWidth() return 7 * #(self.text or ""); end
        function button:SetText(text) self.text = text; end
        function button:SetEnabled(enabled) self.enabled = enabled; end
        function button:SetScript(name, fn) self.scripts = self.scripts or {}; self.scripts[name] = fn; end
        return button;
    end

    local function DetailColumn()
        local column = Column();
        column.SelectAll = CheckBox();
        local Button = VerbButton;
        column.AddButton = Button();
        column.ShareButton = Button();
        --- A DropdownButton that keeps its label and the generator it was set up with.
        local dropdown = shim.frames.newFrame("DropdownButton");
        function dropdown:SetText(text) self.text = text; end
        function dropdown:SetupMenu(generator) self.generator = generator; end
        column.ViewDropdown = dropdown;
        return column;
    end

    --- The Storage panel as Storage.xml lays it out: two columns and the line that stands in their place, the Switches
    --- tab's column over the right one, and the strip over both.
    local function StoragePanelFrame()
        local portrait = { scripts = {} };
        function portrait:SetScript(name, fn) self.scripts[name] = fn; end
        local switchDetail = Column();
        switchDetail.HelpLink = SettingsFrames.NewHelpLink();
        local panel = Mixin({ List = Column(), Detail = DetailColumn(), SwitchDetail = switchDetail, PreviewTabs = TabSystem(),
            scripts = {}, PortraitRow = { CreatePortrait = portrait, HelpPortrait = shim.frames.newFrame("Button") } }, DebindUIStoragePanelMixin);
        function panel:SetScript(name, fn) self.scripts[name] = fn; end
        return panel;
    end

    test("the Storage panel's help portrait opens the storage page", function()
        EmptyProfile();
        local panel = StoragePanelFrame();
        local dispatched = {};
        panel.store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end };
        panel:OnLoad();
        local portrait = panel.PortraitRow.HelpPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "ToggleHelp" and dispatched[1].name == "storage", "sent " .. Sent(dispatched));
    end);

    test("the Storage panel draws the live row, the heading and the snapshots while it shows, and a press reaches the store as a pick", function()
        EmptyProfile();
        -- The store's saved globals outlive a spec; the rows asked for here are those of the entry made below.
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Flush();
        check(panel.List.on == nil, "a hidden panel was drawn");
        panel.scripts.OnShow();
        store:Flush();
        local box = panel.List.ContentArea.ScrollBox;
        check(#box.frames == 3 and box.frames[1]:GetElementData().item == DebindUI.Storage.LIVE
            and box.frames[2]:GetElementData().item == DebindUI.Storage.SNAPSHOTS_HEADER
            and box.frames[3]:GetElementData().item == entry.id, "the list holds " .. #box.frames .. " rows");
        local detailEmpty = panel.Detail.ContentArea.ScrollBox.EmptyText;
        check(detailEmpty.__shown == true and detailEmpty.text == DebindPrivate.L["STORAGE_NOTHING_PICKED"],
            "the right column does not say to pick one: " .. tostring(detailEmpty.text));
        box.frames[3].onPress(box.frames[3]:GetElementData(), { button = "LeftButton" });
        check(Sent(dispatched) == "PickStorageRow" and dispatched[1].item == entry.id, "the press sent " .. Sent(dispatched));
        panel.scripts.OnHide();
    end);

    --- A fontstring, texture or highlight that keeps what it was told and how often.
    local function Recorder(writes, name)
        return { SetText = function(_, text) writes[#writes + 1] = { name, text }; end,
            SetShown = function(_, shown) writes[#writes + 1] = { name .. "Shown", shown }; end,
            SetTexture = function(_, texture) writes[#writes + 1] = { name .. "Texture", texture }; end,
            SetPoint = function(_, point, relativeTo, relativePoint, x, y)
                writes[#writes + 1] = { name .. "Point", point, relativeTo, relativePoint, x, y };
            end };
    end

    test("a snapshot row writes what it is given and nothing when given the same again, and its press hands on the click", function()
        local writes = {};
        local pressed;
        local frame = Mixin({
            Name = Recorder(writes, "Name"), Counts = Recorder(writes, "Counts"), SourceIcon = Recorder(writes, "Icon"),
            SelectedHighlight = Recorder(writes, "Lit"),
            onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end,
            GetElementData = function() return "element"; end,
        }, DebindUIStorageEntryMixin);
        local L = DebindPrivate.L;
        local record = { source = "made", classes = {}, characters = {}, keys = 1, actions = 2 };
        local function Row(changes)
            local row = { kind = "entry", id = 3, name = "Mine", colorKey = nil, received = 86400 * 400, counts = { classes = 0, characters = 0, keys = 1, actions = 2 },
                record = record, picked = false };
            for k, v in pairs(changes or {}) do
                row[k] = v;
            end
            return row;
        end
        frame:Apply(Row());
        check(writes[1][1] == "Name" and writes[1][2] == "Mine", "the title: " .. tostring(writes[1][2]));
        local counts;
        for _, write in ipairs(writes) do
            counts = write[1] == "Counts" and write[2] or counts;
        end
        check(counts and counts:find(DebindUI.ActionText.CountText("keys", 1), 1, true) and counts:find(DebindUI.ActionText.CountText("actions", 2), 1, true),
            "the counts: " .. tostring(counts));
        local count = #writes;
        frame:Apply(Row());
        check(#writes == count, "the same row wrote again");
        writes[#writes + 1] = "mark";
        -- false and not nil: a field set to nil in `changes` is no field and leaves the name as it was.
        frame:Apply(Row({ name = false }));
        check(writes[#writes][1] == "Name" and writes[#writes][2] == L["STORAGE_ENTRY_UNNAMED"], "an unnamed entry reads " .. tostring(writes[#writes][2]));
        frame:Apply(Row({ name = false, colorKey = "account" }));
        check(writes[#writes][2] == DebindUI.ActionText.ACCOUNT_COLOR:WrapTextInColorCode(L["STORAGE_ENTRY_UNNAMED"]), "the account's colour: " .. tostring(writes[#writes][2]));
        record = { source = "clique", classes = {}, characters = {}, keys = 1, actions = 2 };
        writes[#writes + 1] = "mark";
        frame:Apply(Row());
        local anchored;
        for _, write in ipairs(writes) do
            anchored = write[1] == "NamePoint" and write or anchored;
        end
        check(anchored and anchored[2] == "LEFT" and anchored[3] == frame.SourceIcon, "the name does not stand beside the Clique icon");
        frame:Apply(Row({ picked = true }));
        check(writes[#writes][1] == "LitShown" and writes[#writes][2] == true, "the picked row is not lit");
        frame:OnClick("LeftButton");
        check(pressed and pressed[1] == "element" and pressed[2].button == "LeftButton", "the click was not handed on");
        frame:OnClick("RightButton");
        check(pressed[2].button == "RightButton", "the right button was not handed on");
    end);

    test("the Storage panel turns a right click into a menu request, the delete button into a question, and opens the one menu once", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        store:Flush();
        local row = panel.List.ContentArea.ScrollBox.frames[3];
        row.onPress(row:GetElementData(), { button = "LeftButton", action = "delete" });
        check(Sent(dispatched) == "AskDeleteStoreEntry" and dispatched[1].id == entry.id, "the delete button sent " .. Sent(dispatched));
        dispatched[1] = nil;
        local menus = #shim.world.menus;
        row.onPress(row:GetElementData(), { button = "RightButton" });
        check(dispatched[1].type == "RequestStorageMenu" and dispatched[1].id == entry.id, "the right click sent " .. Sent(dispatched));
        store:Flush();
        check(#shim.world.menus == menus + 1, "the menu opened " .. (#shim.world.menus - menus) .. " times");
        store:Dispatch({ type = "NameAndIconChanged" });
        store:Flush();
        check(#shim.world.menus == menus + 1, "a draw with the same request opened it again");
        local menu = shim.world.menus[#shim.world.menus];
        local rows = menu:Rows();
        check(#rows == 1 and menu:TextOf(rows[1]) == DebindPrivate.L["STORAGE_ENTRY_EDIT"], "the menu is not the one item");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        menu:Pick(rows[1]);
        check(Sent(dispatched) == "OpenEntryText" and dispatched[1].id == entry.id, "the item sent " .. Sent(dispatched));
        -- The live row has the same menu, its item grey and saying why.
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        local live = panel.List.ContentArea.ScrollBox.frames[1];
        live.onPress(live:GetElementData(), { button = "RightButton" });
        check(dispatched[1].type == "RequestStorageMenu" and dispatched[1].id == DebindUI.Storage.LIVE, "the live row's right click sent " .. Sent(dispatched));
        store:Flush();
        check(#shim.world.menus == menus + 2, "the live row's menu opened " .. (#shim.world.menus - menus - 1) .. " times");
        menu = shim.world.menus[#shim.world.menus];
        rows = menu:Rows();
        check(#rows == 1 and menu:TextOf(rows[1]) == DebindPrivate.L["STORAGE_ENTRY_EDIT"] and not rows[1]:IsEnabled(),
            "the live row's menu is not the one grey item");
        menu:Hover(rows[1]);
        check(Texts(GameTooltip.lines):find(DebindPrivate.L["STORAGE_ENTRY_EDIT_NOT_ON_LIVE"], 1, true), "the grey item does not say why");
        panel.scripts.OnHide();
    end);

    -- Typed into, the text would be dropped: an entry with no payload has nowhere to keep it.
    test("the name of a snapshot with nothing in it cannot be edited", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        entry.payload = nil;
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        panel.scripts.OnShow();
        store:Flush();
        local row = panel.List.ContentArea.ScrollBox.frames[3];
        local menus = #shim.world.menus;
        row.onPress(row:GetElementData(), { button = "RightButton" });
        store:Flush();
        check(#shim.world.menus == menus + 1, "the menu did not open");
        local menu = shim.world.menus[#shim.world.menus];
        local item = menu:Rows()[1];
        check(not item:IsEnabled(), "its name can be edited");
        menu:Hover(item);
        check(Texts(GameTooltip.lines):find(DebindPrivate.L["STORAGE_ENTRY_UNREADABLE"], 1, true), "the grey item does not say why");
        panel.scripts.OnHide();
    end);

    test("the live row hands on the button it was clicked with", function()
        local pressed;
        local frame = Mixin({
            onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end,
            GetElementData = function() return "element"; end,
        }, DebindUIStorageLiveMixin);
        frame:OnClick("RightButton");
        check(pressed and pressed[1] == "element" and pressed[2].button == "RightButton", "the right button was not handed on");
    end);

    --- The Storage panel shown, with its draws reaching the frame and its presses kept in `dispatched`.
    local function ShownStoragePanel()
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        panel.scripts.OnShow();
        store:Flush();
        local dispatched = {};
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
        end
        return panel, dispatched;
    end

    -- A panel's OnHide also runs when another window's sweep hides ours and puts it back, while the cursor and the
    -- tooltip may be anywhere: the tooltip then is no business of the panel's.
    test("the Storage panel going out of sight leaves another owner's tooltip up and as wide as they made it", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local panel = ShownStoragePanel();
        CheckAnotherOwnersTooltipKept(function()
            panel.scripts.OnHide();
        end, "hiding the panel took down or narrowed another owner's tooltip");
    end);

    local function OpenCreateMenu(panel)
        local menus = #shim.world.menus;
        panel.PortraitRow.CreatePortrait.scripts.OnClick(panel.PortraitRow.CreatePortrait);
        check(#shim.world.menus == menus + 1, "no menu opened");
        return shim.world.menus[#shim.world.menus];
    end

    local function TooltipTexts()
        local texts = {};
        for i, line in ipairs(GameTooltip.lines) do
            texts[i] = tostring(line.text);
        end
        return table.concat(texts, "\n");
    end

    test("the [+] of the Storage panel offers the four places to make one from, Clique's grey with why while it is not loaded", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local keptDetected = DebindPrivate.CliqueDetected;
        DebindPrivate.CliqueDetected = false;
        local ok, err = pcall(function()
            local panel, dispatched = ShownStoragePanel();
            local menu = OpenCreateMenu(panel);
            local rows = menu:Rows();
            local L = DebindPrivate.L;
            check(#rows == 4 and menu:TextOf(rows[1]) == L["STORAGE_CREATE_FROM_CHARACTER"] and menu:TextOf(rows[2]) == L["STORAGE_CREATE_FROM_ACCOUNT"]
                and menu:TextOf(rows[3]) == L["STORAGE_CREATE_FROM_CODE"] and menu:TextOf(rows[4]) == L["STORAGE_CREATE_FROM_CLIQUE"], "the rows");
            check(not rows[4]:IsEnabled(), "Clique's item is not grey");
            menu:Hover(rows[4]);
            check(TooltipTexts():find(L["STORAGE_CREATE_FROM_CLIQUE_UNAVAILABLE"], 1, true), "the tooltip says:\n" .. TooltipTexts());
            menu:Pick(rows[1]);
            menu:Pick(rows[2]);
            menu:Pick(rows[3]);
            check(Sent(dispatched) == "CreateStoreEntry, CreateStoreEntry, OpenStoragePaste" and dispatched[1].source == "character"
                and dispatched[2].source == "account", "the picks sent " .. Sent(dispatched));
        end);
        DebindPrivate.CliqueDetected = keptDetected;
        check(ok, tostring(err));
    end);

    test("with Clique loaded the [+] lists its profiles by their plain names, says who uses each and what it holds, and a pick names it", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local keptDetected, keptDB = DebindPrivate.CliqueDetected, rawget(_G, "CliqueDB3");
        local binding = { type = "spell", spell = "Rejuvenation", key = "F", sets = { default = true } };
        DebindPrivate.CliqueDetected = true;
        _G.CliqueDB3 = { profileKeys = { ["Arill - Fyrakk"] = "My |cffff0000heals" },
            profiles = { ["My |cffff0000heals"] = { bindings = { binding, binding } }, Spare = { bindings = {} } } };
        local ok, err = pcall(function()
            local panel, dispatched = ShownStoragePanel();
            local menu = OpenCreateMenu(panel);
            local rows = menu:Rows();
            local L = DebindPrivate.L;
            check(#rows == 6 and rows[4]:IsEnabled(), "the rows: " .. #rows);
            local heals, spare = rows[5], rows[6];
            check(menu:TextOf(heals) == "My ||cffff0000heals" and menu:TextOf(spare) == "Spare", "the names: " .. tostring(menu:TextOf(heals)));
            menu:Hover(heals);
            check(TooltipTexts():find(format(L["STORAGE_CLIQUE_PROFILE_USERS"], "Arill - Fyrakk"), 1, true)
                and TooltipTexts():find(DebindUI.ActionText.CountText("actions", 2), 1, true), "the tooltip says:\n" .. TooltipTexts());
            menu:Hover(spare);
            check(TooltipTexts():find(L["STORAGE_CLIQUE_PROFILE_NO_USERS"], 1, true), "the unused one's tooltip says:\n" .. TooltipTexts());
            -- Spare holds no binding, so it becomes no action.
            check(heals:IsEnabled() and not spare:IsEnabled(), "the profile with no action is not the grey one");
            check(TooltipTexts():find(L["STORAGE_CLIQUE_PROFILE_NO_ACTIONS"], 1, true), "the grey one does not say why:\n" .. TooltipTexts());
            menu:Pick(heals);
            check(Sent(dispatched) == "CreateStoreEntry" and dispatched[1].source == "clique" and dispatched[1].profile == "My |cffff0000heals",
                "the pick sent " .. Sent(dispatched) .. " " .. tostring(dispatched[1] and dispatched[1].profile));
        end);
        DebindPrivate.CliqueDetected, _G.CliqueDB3 = keptDetected, keptDB;
        check(ok, tostring(err));
    end);

    --- The Storage panel's right column, drawn: a header for each place, the rows under it indented, the box
    --- over it, and what each press sends. The profile has an action in General and one in the account's first
    --- specialization layer, both of which a layer of this session holds.
    test("the Storage panel's right column draws the pick's headers and rows, and each press sends its command", function()
        TwoCopies();
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        store:Flush();
        local box = panel.Detail.ContentArea.ScrollBox;
        local all = panel.Detail.SelectAll;
        check(#box.frames == 0 and not all.__shown, "something is drawn before a pick: " .. #box.frames);
        -- [Add to my bindings] is grey and says why while nothing is ticked, and opens the add window once something is.
        local add = panel.Detail.AddButton;
        check(add.text == DebindPrivate.L["STORAGE_ADD"] and add.enabled == false, "the button before a pick");
        add.scripts.OnEnter(add);
        check(Texts(GameTooltip.lines):find(DebindPrivate.L["STORAGE_NOTHING_SELECTED"], 1, true), "the grey button does not say why");
        add.scripts.OnLeave(add);
        local shareButton = panel.Detail.ShareButton;
        check(shareButton.text == DebindPrivate.L["STORAGE_COPY"] and shareButton.enabled == false, "the share button before a pick");
        for _, button in ipairs({ add, shareButton }) do
            check(button.width >= button:GetTextWidth() + button.padding, button.text .. " is narrower than its label: " .. button.width);
        end
        -- A grey button gets no OnEnter from the client without this, so its reason would never show.
        local xml = assert(ctx.readFile(ctx.repoRoot .. "/DebindUI/Frames/Storage.xml"));
        for _, key in ipairs({ "ShareButton", "AddButton" }) do
            check(xml:find('<Button parentKey="' .. key .. '"[^>]*motionScriptsWhileDisabled="true"'),
                key .. " does not answer the cursor while grey");
        end
        shareButton.scripts.OnEnter(shareButton);
        check(Texts(GameTooltip.lines):find(DebindPrivate.L["STORAGE_NOTHING_SELECTED"], 1, true), "the grey share button does not say why");
        shareButton.scripts.OnLeave(shareButton);
        local indent = box.view.elementIndentCalculator;
        check(indent({ kind = "item" }) == 18 and indent({ kind = "header" }) == 0 and indent({ kind = "spacer" }) == 0,
            "the rows are set in 18, and the headers and the gaps not at all");

        store:Dispatch({ type = "PickStorageRow", item = DebindUI.Storage.LIVE });
        store:Flush();
        local headers, rows = {}, {};
        for _, frame in ipairs(box.frames) do
            local elementData = frame:GetElementData();
            if (elementData.kind == "header") then
                headers[#headers + 1] = frame;
            elseif (elementData.kind == "item") then
                rows[#rows + 1] = frame;
            end
        end
        check(#headers == 2 and #rows == 2 and #box.frames == 5, "headers " .. #headers .. ", rows " .. #rows .. ", frames " .. #box.frames);
        local shown = headers[1].applied[#headers[1].applied];
        check(shown.kind == "header" and shown.state == "all" and shown.ticked == 1 and shown.count == 1, "the header's row");
        check(all.__shown == true and all.checked == true and all.Text.text == format(DebindPrivate.L["EXPORT_SELECTED_COUNT"], 2, 2),
            "the box over the column: " .. tostring(all.Text.text));
        check(add.enabled == true and shareButton.enabled == true, "a button is grey with everything ticked");
        add.scripts.OnEnter(add);
        check(not Texts(GameTooltip.lines):find(DebindPrivate.L["STORAGE_NOTHING_SELECTED"], 1, true), "a live button gives a reason");
        add.scripts.OnLeave(add);

        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        headers[1].onPress(headers[1]:GetElementData(), { button = "LeftButton" });
        headers[1].onPress(headers[1]:GetElementData(), { button = "LeftButton", action = "check" });
        rows[1].onPress(rows[1]:GetElementData(), { button = "LeftButton" });
        -- The client's box turns itself over before its script runs; what it shows is the model's to say.
        all.checked = false;
        all.scripts.OnClick(all);
        check(all.checked == true, "the box over the column was left as it turned itself over");
        add.scripts.OnClick(add);
        local share = panel.Detail.ShareButton;
        share.scripts.OnClick(share);
        rows[1].onPress(rows[1]:GetElementData(), { button = "RightButton" });
        check(Sent(dispatched) == "ToggleStorageFold, ToggleStorageBucketTicks, ToggleStorageTick, ToggleStorageAllTicks, OpenStorageAdd, "
            .. "CreateStoreShareCode, RequestStorageRowMenu", "the presses sent " .. Sent(dispatched));
        check(dispatched[7].row == rows[1]:GetElementData().item, "the right click named " .. tostring(dispatched[7].row));
        check(dispatched[1].bucket == headers[1]:GetElementData().group and dispatched[2].bucket == dispatched[1].bucket
            and dispatched[3].row == rows[1]:GetElementData().item, "what they named");
        panel.scripts.OnHide();
    end);

    test("the Storage panel's tabs put the Switches face in place of the Actions one, grey it for another addon's data, and its presses send their commands", function()
        TwoCopies();
        _G.DebindStorageVars = nil;
        local MODES = DebindPrivate.Constants.SWITCH_MODES;
        local ours = DebindPrivate.Store.CreateAccountEntry();
        ours.payload.switches = { account = { GENERAL = { [0] = { ["$fresh"] = { mode = MODES.MANUAL, resetValue = true } } } } };
        local foreign = DebindPrivate.Store.CreateAccountEntry();
        foreign.payload.fromAddon = DebindPrivate.Store.FROM_ADDON_CLIQUE;
        local L = DebindPrivate.L;
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        local strip = panel.PreviewTabs;
        check(#strip.tabs == 2 and strip.tabs[1].text == L["STORAGE_TAB_ACTIONS"] and strip.tabs[2].text == L["STORAGE_TAB_SWITCHES"],
            "the tabs are " .. #strip.tabs);
        store:Flush();
        check(strip.__shown == false, "the strip stands with nothing picked");
        store:Dispatch({ type = "PickStorageRow", item = ours.id });
        store:Flush();
        check(strip.__shown == true and strip.tabs[1].isSelected and panel.Detail.shown == true and panel.SwitchDetail.shown == false,
            "the Actions face does not stand under the strip");
        strip.tabs[2]:Click();
        check(dispatched[#dispatched].type == "PickStoragePreviewTab" and dispatched[#dispatched].tab == "switches",
            "the press sent " .. Sent(dispatched));
        check(not strip.tabs[2].isSelected, "the picture followed the press before the state did");
        store:Flush();
        check(strip.tabs[2].isSelected and panel.Detail.shown == false and panel.SwitchDetail.shown == true,
            "the Switches face does not stand in place of the Actions one");
        local box = panel.SwitchDetail.ContentArea.ScrollBox;
        local header, row;
        for _, frame in ipairs(box.frames) do
            local kind = frame:GetElementData().kind;
            if (kind == "header") then
                header = frame;
            elseif (kind == "item") then
                row = row or frame;
            end
        end
        check(header and row and header.applied[#header.applied].name == "$fresh", "the switch is not drawn");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        header.onPress(header:GetElementData(), { button = "LeftButton" });
        check(Sent(dispatched) == "ToggleStorageSwitchFold" and dispatched[1].name == "$fresh", "the press sent " .. Sent(dispatched));
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        header.onPress(header:GetElementData(), { button = "LeftButton", action = "add" });
        check(Sent(dispatched) == "RequestStorageSwitchWhole" and dispatched[1].name == "$fresh",
            "the header's button sent " .. Sent(dispatched));
        check(row.applied[#row.applied].scope == "general", "the row is not the snapshot's root");

        store:Dispatch({ type = "PickStorageRow", item = foreign.id });
        store:Flush();
        local disabled, reason = strip.tabs[2]:IsForceDisabled();
        check(disabled and reason == L["STORAGE_SWITCHES_FOREIGN"], "the Switches tab is not grey with its reason");
        check(strip.tabs[1].isSelected and panel.Detail.shown == true and panel.SwitchDetail.shown == false,
            "another addon's data stood on the Switches face");
        store:Dispatch({ type = "PickStorageRow", item = ours.id });
        store:Flush();
        check(not strip.tabs[2]:IsForceDisabled(), "the Switches tab stayed grey for a snapshot of ours");
        panel.scripts.OnHide();
    end);

    -- The Switches face is a list of switches and nothing over it: no band above, and its rows stand at their
    -- headings' edge. The Actions face keeps both (the test above).
    test("the Storage panel's Switches face has no band over its list and sets its rows in by nothing", function()
        local panel = StoragePanelFrame();
        panel:OnLoad();
        check(panel.SwitchDetail.headerHeight == nil, "the Switches face has a band of " .. tostring(panel.SwitchDetail.headerHeight));
        check(panel.Detail.headerHeight ~= nil, "the Actions face lost its band");
        local view = panel.SwitchDetail.ContentArea.ScrollBox.view;
        check(view.elementIndentCalculator == nil, "the Switches face sets its rows in");
        -- Its bottom is the panel's own, 10 up, where the Actions face's would be without the two verbs it leaves
        -- room for (35 more).
        local xml = assert(ctx.readFile(ctx.repoRoot .. "/DebindUI/Frames/Storage.xml"));
        local face = xml:match('<Frame parentKey="SwitchDetail".-</Frame>');
        check(face and face:find('<Anchor point="BOTTOMRIGHT" x="%-31" y="10"/>'),
            "the Switches face does not reach the bottom the two verbs would have taken");
    end);

    test("the (i) of the Storage panel's Switches face opens the page on a switch the reader lacks, and closes it", function()
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local link = panel.SwitchDetail.HelpLink;
        check(link.page == "missing-switch", "it leads to " .. tostring(link.page));
        link.press(link.page);
        store:Flush();
        check(store.model.state.help.topic == "missing-switch", "the press opened " .. tostring(store.model.state.help.topic));
        link.press(link.page);
        store:Flush();
        check(store.model.state.help.topic == nil, "the second press left " .. tostring(store.model.state.help.topic));
    end);

    test("a switch row's [Add...] opens its list once, a layer holding the row grey and saying so on its line, every layer grey with the reason for a switch I lack, and the conditional grey with its reason", function()
        TwoCopies();
        _G.DebindStorageVars = nil;
        local MODES = DebindPrivate.Constants.SWITCH_MODES;
        DebindPrivate.CreateSwitch("$burst");
        local entry = DebindPrivate.Store.CreateAccountEntry();
        entry.payload.switches = { account = { GENERAL = { [0] = {
            ["$burst"] = { mode = DebindPrivate.SWITCH_DEFAULTS.mode },
            ["$fresh"] = { mode = MODES.MANUAL, resetValue = true },
        } } } };
        local L = DebindPrivate.L;
        local LayerNames = DebindUI.LayerNames;
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        store:Dispatch({ type = "PickStorageRow", item = entry.id });
        store:Dispatch({ type = "PickStoragePreviewTab", tab = "switches" });
        store:Flush();
        local rows = {};
        for _, frame in ipairs(panel.SwitchDetail.ContentArea.ScrollBox.frames) do
            if (frame:GetElementData().kind == "item") then
                rows[frame.applied[#frame.applied].name] = frame;
            end
        end
        check(rows["$burst"] and rows["$fresh"], "the rows are not drawn");

        --- [Add...] on `frame` pressed: the command it sent and the menu that opened.
        local function Open(frame)
            for i = #dispatched, 1, -1 do
                dispatched[i] = nil;
            end
            local menus = #shim.world.menus;
            frame.onPress(frame:GetElementData(), { button = "LeftButton", action = "add" });
            local sent = dispatched[1];
            store:Flush();
            check(#shim.world.menus == menus + 1, "the list opened " .. (#shim.world.menus - menus) .. " times");
            store:Dispatch({ type = "NameAndIconChanged" });
            store:Flush();
            check(#shim.world.menus == menus + 1, "a draw with the same request opened it again");
            return sent, shim.world.menus[#shim.world.menus];
        end

        local sent, menu = Open(rows["$burst"]);
        check(sent.type == "RequestStorageSwitchMenu" and sent.row == rows["$burst"].applied[1].id, "the press sent " .. Sent(dispatched));
        local items = menu:Rows();
        local general = LayerNames.LayerLabel(1, 1);
        -- General decides a switch nothing overrides, and is not blue here: a colour code in the text would beat the
        -- grey the menu gives a line that is off.
        local same = general .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode(L["STORAGE_SWITCH_SAME"]);
        check(menu:TextOf(items[1]) == same and not items[1]:IsEnabled(),
            "General, which holds the row: " .. tostring(menu:TextOf(items[1])) .. ", not " .. same);
        local second = DebindUI.Switches.WritableLayers()[2];
        local filled = LayerNames.LayerLabel(second.tab, second.side) .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode(L["STORAGE_SWITCH_FILLS"]);
        check(items[2]:IsEnabled() and menu:TextOf(items[2]) == filled, "the next layer: " .. tostring(menu:TextOf(items[2])));
        local last = items[#items];
        check(menu:TextOf(last) == L["STORAGE_VIEW_SWITCH_EXPR"] and not last:IsEnabled(), "the last item: " .. tostring(menu:TextOf(last)));
        menu:Hover(last);
        check(Texts(GameTooltip.lines):find(L["STORAGE_MENU_NOT_EXPR"], 1, true), "the grey conditional does not say why");
        -- General holding another answer than the row's: still the one that decides, and a line that can be pressed.
        DebindPrivate.SetSwitchAnswer("$burst", nil, MODES.IGNORE);
        store:Flush();
        local _, other = Open(rows["$burst"]);
        local first = other:Rows()[1];
        local replaces = BLUE_FONT_COLOR:WrapTextInColorCode(general) .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode(
            format(L["STORAGE_SWITCH_REPLACES"], DebindUI.ActionText.DescribeSwitchRow(MODES.IGNORE)));
        check(other:TextOf(first) == replaces and first:IsEnabled(),
            "General, which decides and does not hold the row: " .. tostring(other:TextOf(first)));
        -- A macro conditional there: the menu is as wide as its widest line, so the line names the answer alone.
        local long = "[combat]" .. string.rep("[mod:shift,combat]", 20) .. "[stealth]";
        DebindPrivate.SetSwitchAnswer("$burst", nil, MODES.EXPR);
        check(DebindPrivate.SetSwitchExpression("$burst", nil, long), "setup: the conditional was refused");
        store:Flush();
        local _, over = Open(rows["$burst"]);
        first = over:Rows()[1];
        replaces = BLUE_FONT_COLOR:WrapTextInColorCode(general) .. " " .. GRAY_FONT_COLOR:WrapTextInColorCode(
            format(L["STORAGE_SWITCH_REPLACES"], L["SWITCH_MODE_MACRO_CONDITIONAL"]));
        check(over:TextOf(first) == replaces and first:IsEnabled(),
            "General, which decides by a macro conditional: " .. tostring(over:TextOf(first)));
        over:Hover(first);
        check(Texts(GameTooltip.lines):find(long, 1, true), "the conditional is not whole in the tooltip: " .. Texts(GameTooltip.lines));
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        menu:Pick(items[2]);
        check(Sent(dispatched) == "AddStoreSwitchRow" and dispatched[1].row == sent.row and dispatched[1].layer ~= 1,
            "the layer sent " .. Sent(dispatched));

        sent, menu = Open(rows["$fresh"]);
        items = menu:Rows();
        for i = 1, 2 do
            check(not items[i]:IsEnabled(), "a layer of a switch I lack can be pressed: " .. tostring(menu:TextOf(items[i])));
            menu:Hover(items[i]);
            check(Texts(GameTooltip.lines):find(L["STORAGE_SWITCH_ADD_NEEDS_SWITCH"], 1, true), "the grey layer does not say why");
        end
        panel.scripts.OnHide();
    end);

    test("a switch row's [Add...] hands on the row's press, and a header of a switch I lack alone has the button that brings it whole, its tooltip naming that button", function()
        local frame = Mixin(shim.frames.newFrame("Button"), DebindUIStorageSwitchRowMixin);
        local function Text()
            return { SetText = function() end };
        end
        frame.Name, frame.AddButton = Text(), VerbButton();
        frame:OnLoad();
        local pressed;
        frame.onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end;
        function frame:GetElementData() return "element"; end
        frame.AddButton.scripts.OnClick(frame.AddButton, "LeftButton");
        check(pressed and pressed[1] == "element" and pressed[2].action == "add", "the button's press was not handed on");

        local header = Mixin(shim.frames.newFrame("Button"), DebindUIStorageSwitchHeaderMixin);
        header.CollapseButton = { UpdateCollapsedState = function() end };
        function header:SetHeaderText() end
        function header:SetTitleColor() end
        local texture = { SetDesaturated = function() end, SetAlpha = function() end };
        function header:GetNormalTexture() return texture; end
        function header:GetHighlightTexture() return texture; end
        header.AddButton = VerbButton();
        function header.AddButton:SetShown(shown) self.shown = shown; end
        -- The client's template ends the title at the fold button (ListHeaderVisualTemplate).
        header.ButtonText = { SetPoint = function(self, _, relativeTo) self.endsAt = relativeTo; end };
        header:OnLoad();
        check(header.AddButton.text == DebindPrivate.L["STORAGE_SWITCH_ADD_WHOLE"], "the button: " .. tostring(header.AddButton.text));
        local bar;
        header.onPress = function(_, modifiers) bar = modifiers; end;
        function header:GetElementData() return "element"; end
        header.AddButton.scripts.OnClick(header.AddButton, "LeftButton");
        check(bar and bar.action == "add", "the button's press was not handed on");
        header:Apply({ kind = "header", name = "$burst", isNew = false, collapsed = false });
        check(header.AddButton.shown == false and header.ButtonText.endsAt == header.CollapseButton, "a switch I have has the button");
        header:OnEnter();
        check(not GameTooltip:IsOwned(header), "a switch I have put a tooltip up");
        header:Apply({ kind = "header", name = "$fresh", isNew = true, collapsed = false });
        check(header.AddButton.shown == true and header.ButtonText.endsAt == header.AddButton,
            "a switch I lack has no button, or its name runs under it");
        header:OnEnter();
        local says = format(DebindPrivate.L["STORAGE_SWITCH_NEW"], DebindPrivate.L["STORAGE_SWITCH_ADD_WHOLE"]);
        check(GameTooltip:IsOwned(header) and Texts(GameTooltip.lines):find(says, 1, true),
            "the tooltip of a switch I lack:\n" .. Texts(GameTooltip.lines));
        header:OnLeave();
        header.AddButton.scripts.OnEnter(header.AddButton);
        check(GameTooltip:IsOwned(header), "the button took the header's tooltip away");
        header.AddButton.scripts.OnLeave(header.AddButton);
        check(not GameTooltip:IsOwned(header), "the tooltip stayed up after the button");
        header:OnEnter();
        header:Apply({ kind = "header", name = "$fresh", isNew = false, collapsed = false });
        check(not GameTooltip:IsOwned(header), "the switch made under the cursor kept its tooltip up");
        header:OnLeave();
    end);

    test("a right click on a row of the right column opens its menu once, every item there, grey with its reason where it does not apply", function()
        TwoCopies();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = { type = DebindPrivate.Constants.MACROTEXT, value = "/say hi", key = "Q", seq = 9 };
        local L = DebindPrivate.L;
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        local box = panel.Detail.ContentArea.ScrollBox;
        --- The row frame of the action whose value is `value`, the first row for nil.
        local function RowFrame(value)
            for _, frame in ipairs(box.frames) do
                if (frame:GetElementData().kind == "item") then
                    local applied = frame.applied[#frame.applied];
                    if (value == nil or (applied.action and applied.action.value == value)) then
                        return frame;
                    end
                end
            end
            error("no row of " .. tostring(value));
        end
        local function MenuOn(item, value)
            store:Dispatch({ type = "PickStorageRow", item = item });
            store:Flush();
            local row = RowFrame(value);
            local menus = #shim.world.menus;
            row.onPress(row:GetElementData(), { button = "RightButton" });
            store:Flush();
            check(#shim.world.menus == menus + 1, "the menu opened " .. (#shim.world.menus - menus) .. " times");
            store:Dispatch({ type = "NameAndIconChanged" });
            store:Flush();
            check(#shim.world.menus == menus + 1, "a draw with the same request opened it again");
            return shim.world.menus[#shim.world.menus], row:GetElementData().item;
        end

        -- The live row: the actions are spells, and nothing on the row edits.
        local menu = MenuOn(DebindUI.Storage.LIVE);
        local rows = menu:Rows();
        check(#rows == 3 and menu:TextOf(rows[1]) == L["STORAGE_VIEW_MACRO_TEXT"] and menu:TextOf(rows[2]) == L["STORAGE_DELETE_ACTION"]
            and menu:TextOf(rows[3]) == format(L["STORAGE_DELETE_SELECTED"], 2), "the items");
        check(not rows[1]:IsEnabled() and not rows[2]:IsEnabled() and not rows[3]:IsEnabled(), "an item that does not apply is on");
        menu:Hover(rows[2]);
        check(Texts(GameTooltip.lines):find(format(L["STORAGE_MENU_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]), 1, true), "the grey delete does not say why");
        menu:Hover(rows[1]);
        check(Texts(GameTooltip.lines):find(format(L["STORAGE_MENU_NOT_MACRO"], L["TYPE_MACROTEXT"]), 1, true), "the grey macro item does not say why");

        -- A snapshot, on its Custom Macro: every item sends its command, naming the row and where the menu was opened.
        local item;
        menu, item = MenuOn(entry.id, "/say hi");
        local revision = store.model.storageBuckets(store.model).revision;
        rows = menu:Rows();
        check(rows[1]:IsEnabled() and rows[2]:IsEnabled() and rows[3]:IsEnabled(), "an item of a snapshot's macro is grey");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        menu:Pick(rows[1]);
        check(menu.closed, "the menu stayed open");
        menu:Pick(rows[2]);
        menu:Pick(rows[3]);
        check(Sent(dispatched) == "OpenStorageMacroText, DeleteStoreRow, DeleteTickedStoreRows", "the items sent " .. Sent(dispatched));
        for i = 1, 3 do
            local command = dispatched[i];
            check(command.source == entry.id and command.revision == revision, command.type .. " does not carry where the menu was opened");
            check(command.row == (i < 3 and item or nil), command.type .. " names " .. tostring(command.row));
        end
        panel.scripts.OnHide();
    end);

    test("the [View] menu offers the two groupings and the folds, the key view grey with why on the live row", function()
        TwoCopies();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local L = DebindPrivate.L;
        local panel = StoragePanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.scripts.OnShow();
        local dropdown = panel.Detail.ViewDropdown;
        check(dropdown.text == VIEW, "the label: " .. tostring(dropdown.text));
        local function Open(item)
            store:Dispatch({ type = "PickStorageRow", item = item });
            store:Flush();
            local menu = MenuUtil.CreateContextMenu(dropdown, dropdown.generator);
            return menu, menu:Rows();
        end

        local menu, rows = Open(DebindUI.Storage.LIVE);
        check(#rows == 5 and menu:TextOf(rows[1]) == L["STORAGE_VIEW_LAYER"] and menu:TextOf(rows[2]) == L["SORT_BY_KEY"]
            and rows[3].kind == "divider" and menu:TextOf(rows[4]) == L["STORAGE_EXPAND_ALL"]
            and menu:TextOf(rows[5]) == L["STORAGE_COLLAPSE_ALL"], "the items");
        check(menu:IsTicked(rows[1]) and not menu:IsTicked(rows[2]), "the layer view is not the one selected");
        check(not rows[2]:IsEnabled(), "the key view is on for the live row");
        menu:Hover(rows[2]);
        check(Texts(GameTooltip.lines):find(format(L["STORAGE_VIEW_KEY_NOT_ON_LIVE"], L["STORAGE_LIVE_TITLE"]), 1, true),
            "the grey key view does not say why");

        menu, rows = Open(entry.id);
        check(rows[2]:IsEnabled(), "the key view is grey for a snapshot");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        menu:Pick(rows[2]);
        check(menu.closed, "the menu stayed open over the grouping it changed");
        store:Flush();
        menu, rows = MenuUtil.CreateContextMenu(dropdown, dropdown.generator), nil;
        rows = menu:Rows();
        check(menu:IsTicked(rows[2]) and not menu:IsTicked(rows[1]), "the key view is not selected once picked");
        menu:Pick(rows[4]);
        menu:Pick(rows[5]);
        menu:Pick(rows[1]);
        check(Sent(dispatched) == "SetStorageView, FoldAllStorageHeaders, FoldAllStorageHeaders, SetStorageView", "sent " .. Sent(dispatched));
        check(dispatched[1].view == "key" and dispatched[2].folded == false and dispatched[3].folded == true and dispatched[4].view == "layer",
            "what they named");
        store:Flush();
        panel.scripts.OnHide();
    end);

    --- The copy window as StorageCopy.xml lays it out: a box that keeps what it is told and how often.
    local function StorageCopyFrame()
        local box = { text = "", focus = false, scripts = {}, texts = 0 };
        function box:SetText(text) self.text = text; self.texts = self.texts + 1; end
        function box:SetFocus() self.focus = true; end
        function box:ClearFocus() self.focus = false; end
        function box:HighlightText() self.highlighted = true; end
        function box:SetFontObject() end
        function box:SetScript(name, fn) self.scripts[name] = fn; end
        local close = { scripts = {} };
        function close:SetScript(name, fn) self.scripts[name] = fn; end
        local function Label()
            local label = {};
            function label:SetText(text) self.text = text; end
            function label:SetShown(shown) self.shown = shown; end
            return label;
        end
        local frame = Mixin({ Title = Label(), Note = Label(), Output = { EditBox = box }, CloseButton = close, shown = false,
            height = 185 }, DebindUIStorageCopyMixin);
        function frame:Show() self.shown = true; end
        function frame:Hide() self.shown = false; end
        function frame:GetHeight() return self.height; end
        function frame:SetHeight(height) self.height = height; end
        return frame;
    end

    test("the copy window writes its box when it opens on new text and never again, and ESC and [Close] send the close", function()
        TwoCopies();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = { type = DebindPrivate.Constants.MACROTEXT, value = "/say hi", key = "Q", seq = 9 };
        local L = DebindPrivate.L;
        local frame = StorageCopyFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "PickStorageRow", item = entry.id });
        store:Flush();
        local macroRow;
        for rowId, row in pairs(store.model.storageDetail(store.model).rowOf) do
            local copy = DebindUI.StorageDetail.CopyOfRow(store.model, rowId);
            macroRow = copy.value == "/say hi" and rowId or macroRow;
        end
        store:Dispatch({ type = "OpenStorageMacroText", row = macroRow, source = entry.id, revision = store.model.storageBuckets(store.model).revision });
        store:Flush();
        local box = frame.Output.EditBox;
        check(frame.shown and box.text == "/say hi" and box.focus and box.highlighted, "the box on opening");
        check(frame.Title.text == L["STORAGE_MACRO_TEXT_TITLE"] and frame.Note.shown and frame.Note.text == L["STORAGE_MACRO_TEXT_NOT_SAVED"]
            and frame.height == 185 + 18, "the title, the note and the height");
        box:SetText("edited");
        local writes = box.texts;
        store:Dispatch({ type = "ToggleStorageAllTicks" });
        store:Flush();
        check(box.texts == writes and box.text == "edited", "a draw wrote over what the reader did in the box");

        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        box.scripts.OnEscapePressed();
        store:Flush();
        check(not frame.shown and not box.focus and Sent(dispatched) == "CloseStorageCopy", "ESC sent " .. Sent(dispatched));
        store:Dispatch({ type = "OpenStorageMacroText", row = macroRow, source = entry.id, revision = store.model.storageBuckets(store.model).revision });
        store:Flush();
        check(frame.shown and box.text == "/say hi", "the window did not open again on the text");
        frame.CloseButton.scripts.OnClick();
        store:Flush();
        check(not frame.shown, "[Close] left the window up");
        -- Closed with the main window, with the cursor still in the box.
        store:Dispatch({ type = "OpenStorageMacroText", row = macroRow, source = entry.id, revision = store.model.storageBuckets(store.model).revision });
        store:Flush();
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(not frame.shown and not box.focus, "the box kept the keyboard after the window went");
    end);

    --- A header as Storage.xml lays it out, keeping what it is told.
    local function DetailHeaderFrame()
        local newFrame = shim.frames.newFrame;
        local frame = Mixin(newFrame("Button"), DebindUIStorageDetailHeaderMixin);
        local writes = {};
        frame.Check = CheckBox();
        frame.ButtonText = newFrame("FontString");
        frame.CollapseButton = { UpdateCollapsedState = function(_, collapsed) writes[#writes + 1] = { "collapsed", collapsed }; end };
        function frame:SetHeaderText(text) writes[#writes + 1] = { "text", text }; end
        function frame:SetTitleColor() end
        local texture = { SetDesaturated = function() end, SetAlpha = function() end };
        function frame:GetNormalTexture() return texture; end
        function frame:GetHighlightTexture() return texture; end
        return frame, writes;
    end

    test("a header of the right column writes its label, its count and its mark, and nothing when given the same again", function()
        local frame, writes = DetailHeaderFrame();
        frame:OnLoad();
        local pressed;
        frame.onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end;
        function frame:GetElementData() return "element"; end
        local bucket = { id = "owner|account|MAGE|3", kind = "layer", scope = "class", class = "MAGE", spec = 2, ownerKind = "account", count = 4 };
        local function Row(changes)
            local row = { kind = "header", id = bucket.id, bucket = bucket, count = 4, ticked = 4, state = "all", collapsed = false };
            for k, v in pairs(changes or {}) do
                row[k] = v;
            end
            return row;
        end
        frame:Apply(Row());
        local label = DebindUI.LayerNames.BucketLabel(bucket);
        check(writes[1][1] == "text" and writes[1][2] == format(DebindPrivate.L["EXPORT_LAYER_HEADER"], label, 4, 4), "the text: " .. tostring(writes[1][2]));
        check(frame.Check.checked == true and frame.Check.markTexture.atlas == "checkmark-minimal", "the mark of all: " .. tostring(frame.Check.markTexture.atlas));
        local count = #writes;
        frame:Apply(Row());
        check(#writes == count, "the same header wrote again");
        frame:Apply(Row({ ticked = 1, state = "some" }));
        check(frame.Check.checked == true and frame.Check.markTexture.atlas ~= "checkmark-minimal", "some is a dash, not a tick: " .. tostring(frame.Check.markTexture.atlas));
        check(writes[#writes][2]:find("(1/4)", 1, true), "the fraction: " .. tostring(writes[#writes][2]));
        frame:Apply(Row({ ticked = 0, state = "none" }));
        check(frame.Check.checked == false, "none is empty");
        frame:Apply(Row({ ticked = 0, state = "none", collapsed = true }));
        check(writes[#writes][1] == "collapsed" and writes[#writes][2] == true, "the fold button");
        frame:OnClick("LeftButton");
        check(pressed and pressed[2].button == "LeftButton" and pressed[2].action == nil, "the bar's press");
        -- The client's box turns itself over before its script runs.
        frame.Check.checked = true;
        frame.Check.scripts.OnClick();
        check(pressed[2].action == "check", "the box's press");
        check(frame.Check.checked == false, "the box was left as it turned itself over");
    end);

    test("a header of the key view writes its key where a layer header writes its place", function()
        local frame, writes = DetailHeaderFrame();
        frame:OnLoad();
        frame:Apply({ kind = "header", id = "key|s1:A", keyLabel = "A", count = 2, ticked = 1, state = "some", collapsed = false });
        check(writes[1][1] == "text" and writes[1][2] == format(DebindPrivate.L["EXPORT_LAYER_HEADER"], "A", 1, 2),
            "the text: " .. tostring(writes[1][2]));
    end);

    test("a row of the right column writes its key, its box and its action's name, and a row the core could not answer for is empty", function()
        local general = TwoCopies();
        local frame, writes = RowFrame();
        frame = Mixin(frame, DebindUIStorageDetailRowMixin);
        frame.Key = { SetText = function(_, text) writes[#writes + 1] = { "Key", text }; end,
            SetWidth = function(_, width) writes[#writes + 1] = { "KeyWidth", width }; end,
            GetUnboundedStringWidth = function() return 300; end };
        frame.Check = CheckBox();
        frame.tooltipAnchor = "ANCHOR_RIGHT";
        frame:OnLoad();
        local bucket = { id = "owner|account|nil|1", kind = "layer", scope = "general", ownerKind = "account", count = 1 };
        local function Row(changes)
            local row = { kind = "row", id = "x#1", action = general, name = "Bolt", keyText = "F1", ticked = true,
                bucket = bucket, tooltip = { offWorld = true, class = "MAGE", spec = 2, instructionKeys = {} } };
            for k, v in pairs(changes or {}) do
                row[k] = v;
            end
            return row;
        end
        frame:Apply(Row());
        local keyWidth;
        for _, write in ipairs(writes) do
            keyWidth = write[1] == "KeyWidth" and write[2] or keyWidth;
        end
        check(frame.Check.checked == true and keyWidth == 120, "the box " .. tostring(frame.Check.checked) .. ", the key's width " .. tostring(keyWidth));
        local count = #writes;
        frame:Apply(Row());
        check(#writes == count, "the same row wrote again");
        frame:Apply(Row({ ticked = false, keyText = "" }));
        check(frame.Check.checked == false and writes[#writes][1] == "KeyWidth", "the next row");

        frame:OnEnter();
        local lines = DebindUI.ActionTooltip.Lines(general, { offWorld = true, class = "MAGE", spec = 2,
            layerLabel = DebindUI.LayerNames.BucketLabel(bucket), instructionKeys = {} });
        check(GameTooltip.shown and GameTooltip:IsOwned(frame) and GameTooltip.anchor == "ANCHOR_RIGHT", "the tooltip is not up");
        check(Texts(GameTooltip.lines) == Texts(lines), "the tooltip says:\n" .. Texts(GameTooltip.lines) .. "\nagainst:\n" .. Texts(lines));
        frame:OnLeave();

        frame:Apply({ kind = "row", id = "x#1", name = "" });
        frame:OnEnter();
        check(not GameTooltip.shown or not GameTooltip:IsOwned(frame), "a row with no action put a tooltip up");
        frame:OnLeave();

        -- The key view's row says its layer on the right, with the room the longer text needs.
        frame:Apply(Row({ keyText = nil, layerText = true }));
        local text, width;
        for _, write in ipairs(writes) do
            text = write[1] == "Key" and write[2] or text;
            width = write[1] == "KeyWidth" and write[2] or width;
        end
        check(text == DebindUI.LayerNames.BucketLabel(bucket) and width == 180, "the layer: " .. tostring(text) .. ", " .. tostring(width));
    end);

    test("a switch's header writes its name and its fold, nothing when given the same again, and a press on the bar folds", function()
        local frame = Mixin(shim.frames.newFrame("Button"), DebindUIStorageSwitchHeaderMixin);
        local writes = {};
        frame.CollapseButton = { UpdateCollapsedState = function(_, collapsed) writes[#writes + 1] = { "collapsed", collapsed }; end };
        function frame:SetHeaderText(text) writes[#writes + 1] = { "text", text }; end
        function frame:SetTitleColor() end
        local texture = { SetDesaturated = function() end, SetAlpha = function() end };
        function frame:GetNormalTexture() return texture; end
        function frame:GetHighlightTexture() return texture; end
        frame.AddButton = VerbButton();
        function frame.AddButton:SetShown() end
        frame.ButtonText = { SetPoint = function() end };
        frame:OnLoad();
        local pressed;
        frame.onPress = function(_, modifiers) pressed = modifiers; end;
        function frame:GetElementData() return "element"; end
        frame:Apply({ kind = "header", name = "$burst", collapsed = false });
        check(writes[1][1] == "text" and writes[1][2] == "$burst", "the text: " .. tostring(writes[1][2]));
        local count = #writes;
        frame:Apply({ kind = "header", name = "$burst", collapsed = false });
        check(#writes == count, "the same header wrote again");
        frame:Apply({ kind = "header", name = "$burst", collapsed = true });
        check(#writes == count + 1 and writes[#writes][1] == "collapsed" and writes[#writes][2] == true, "the fold button");
        frame:OnClick("LeftButton");
        check(pressed and pressed.button == "LeftButton" and pressed.action == nil, "the bar's press");
    end);

    test("a switch row names the cell it came from, shows the check only where I hold it alike, writes nothing when given the same again, and its tooltip holds what it sets", function()
        local writes = {};
        local frame = Mixin(shim.frames.newFrame("Button"), DebindUIStorageSwitchRowMixin);
        frame.Name = { SetText = function(self, value) self.text = value; writes[#writes + 1] = value; end };
        frame.Held = { SetShown = function(self, shown) self.shown = shown; writes[#writes + 1] = tostring(shown); end };
        frame.Mode = {
            -- A texture the XML does not hide, so the row has to take it down itself.
            shown = true,
            SetShown = function(self, shown) self.shown = shown; writes[#writes + 1] = tostring(shown); end,
            SetAtlas = function(self, atlas) self.atlas = atlas; writes[#writes + 1] = atlas; end,
            SetSize = function(self, width, height) self.width, self.height = width, height; end,
        };
        frame.AddButton = VerbButton();
        frame:OnLoad();
        local button = frame.AddButton;
        local L = DebindPrivate.L;
        check(button.text == L["STORAGE_SWITCH_ADD"] and button.width >= button:GetTextWidth() + button.padding,
            "the button: " .. tostring(button.text) .. ", " .. tostring(button.width));
        local MODES = DebindPrivate.Constants.SWITCH_MODES;
        local function Row(changes)
            local row = { id = "x", scope = "class", class = "MAGE", spec = 2, known = true, ownerKey = "account",
                mode = MODES.MANUAL, resetValue = true, held = false };
            for k, v in pairs(changes or {}) do
                row[k] = v;
            end
            return row;
        end
        frame:Apply(Row());
        check(frame.Name.text == DebindUI.LayerNames.SourceLabel(Row()), "the name: " .. tostring(frame.Name.text));
        check(frame.Held.shown == false, "a row I do not hold has the check");
        check(frame.Mode.shown == false, "set manually has an icon: " .. tostring(frame.Mode.atlas));
        local count = #writes;
        frame:Apply(Row());
        check(#writes == count, "the same row wrote again");

        --- The tooltip's title and lines as the cursor on the row would have them.
        local function Says(want)
            frame:OnEnter();
            check(GameTooltip.shown and GameTooltip:IsOwned(frame), "the tooltip is not up");
            local got = Texts(GameTooltip.lines);
            want = frame.label .. "\n" .. table.concat(want, "\n");
            check(got == want, "the tooltip:\n" .. got .. "\nnot:\n" .. want);
            frame:OnLeave();
            check(not GameTooltip:IsOwned(frame), "the tooltip stayed up");
        end
        local function Start(label)
            return L["SWITCH_START_VALUE"] .. ": " .. label;
        end
        Says({ L["SWITCH_ANSWER_MANUAL"], Start(L["SWITCH_ANSWER_ON"]) });
        frame:Apply(Row({ resetValue = false, held = true }));
        check(frame.Held.shown == true, "a row I hold alike has no check");
        Says({ L["SWITCH_ANSWER_MANUAL"], Start(L["SWITCH_ANSWER_OFF"]), L["STORAGE_SWITCH_ROW_HELD"] });
        local remembered = Row();
        remembered.resetValue = nil;
        frame:Apply(remembered);
        check(frame.Held.shown == false, "the check stayed");
        Says({ L["SWITCH_ANSWER_MANUAL"], Start(L["SWITCH_ANSWER_REMEMBER"]) });
        local long = "[combat]" .. string.rep(",nostealth", 9);
        frame:Apply(Row({ mode = MODES.EXPR, expr = long }));
        Says({ L["SWITCH_MODE_MACRO_CONDITIONAL"], long });
        check(frame.Mode.shown == true and frame.Mode.atlas == "UI-RefreshButton",
            "set automatically: " .. tostring(frame.Mode.shown) .. " " .. tostring(frame.Mode.atlas));
        frame:Apply(Row({ mode = MODES.IGNORE }));
        Says({ L["SWITCH_ANSWER_IGNORE"] });
        check(frame.Mode.atlas == "common-icon-redx", "ignored: " .. tostring(frame.Mode.atlas));
        check(frame.Mode.shown == true, "ignored has no icon");
        -- The frame is used again: a row set manually, saying so or saying no mode, takes the icon of the last off.
        frame:Apply(Row());
        check(frame.Mode.shown == false, "set manually kept the icon of the row before");
        frame:Apply(Row({ mode = MODES.IGNORE }));
        frame:Apply(Row({ mode = false }));
        check(frame.Mode.shown == false, "a row with no mode kept the icon of the row before");
        -- Each at one height and in its atlas's proportions.
        local atlasInfo = C_Texture.GetAtlasInfo;
        C_Texture.GetAtlasInfo = function() return { width = 30, height = 24 }; end;
        local ok, err = pcall(function()
            frame:Apply(Row({ mode = MODES.EXPR, expr = long }));
        end);
        C_Texture.GetAtlasInfo = atlasInfo;
        check(ok, tostring(err));
        check(frame.Mode.height == 16 and frame.Mode.width == 20, "the icon: " .. tostring(frame.Mode.width) .. " by " .. tostring(frame.Mode.height));
        -- A row applied under the cursor redraws the tooltip.
        frame:OnEnter();
        frame:Apply(Row({ mode = MODES.IGNORE, held = true }));
        check(Texts(GameTooltip.lines):find(L["STORAGE_SWITCH_ROW_HELD"], 1, true), "the tooltip under the cursor was not redrawn");
        frame:OnLeave();
        -- A character of another realm: the row leaves the realm out and the tooltip's title has it.
        local CellLabel = DebindUI.LayerNames.CellLabel;
        local function Away(realm)
            return Row({ scope = "character", class = "DRUID", spec = 1, ownerName = "Mate", ownerRealm = realm, ownerKey = "k" });
        end
        local function Title()
            return GameTooltip.lines[1].text;
        end
        frame:Apply(Away("Elsewhere"));
        check(frame.Name.text == CellLabel("character", "DRUID", 1, "Mate"), "the row: " .. tostring(frame.Name.text));
        frame:OnEnter();
        check(Title() == CellLabel("character", "DRUID", 1, "Mate-Elsewhere"), "the title: " .. tostring(Title()));
        -- The same name on another realm reads alike on the row, and the title follows it.
        frame:Apply(Away("Faraway"));
        check(Title() == CellLabel("character", "DRUID", 1, "Mate-Faraway"), "the title after: " .. tostring(Title()));
        frame:OnLeave();
    end);

    --- The name window as EntryText.xml lays it out, boxes that keep their text and their focus.
    local function EntryTextFrame()
        local function Box()
            local box = { text = "", focus = false, scripts = {}, texts = 0 };
            -- As the client's: a text set past the box's limit is cut to it (ASCII here, so a letter is a byte).
            function box:SetText(text) self.text = self.max and text:sub(1, self.max) or text; self.texts = self.texts + 1; end
            function box:GetText() return self.text; end
            function box:SetFocus() self.focus = true; end
            function box:ClearFocus() self.focus = false; end
            function box:HasFocus() return self.focus; end
            function box:HighlightText() self.highlighted = true; end
            function box:SetMaxLetters(n) self.max = n; end
            function box:SetFontObject() end
            function box:SetScript(name, fn) self.scripts[name] = fn; end
            return box;
        end
        local function Button()
            local button = { scripts = {} };
            function button:SetText() end
            function button:SetScript(name, fn) self.scripts[name] = fn; end
            return button;
        end
        local function Label()
            return { SetText = function() end };
        end
        local frame = Mixin({ Title = Label(), InputLabel = Label(), NameBox = Box(), Input = { EditBox = Box() },
            CancelButton = Button(), SaveButton = Button(), shown = false }, DebindUIEntryTextMixin);
        frame.NameBox.Label = Label();
        function frame:Show() self.shown = true; end
        function frame:Hide() self.shown = false; end
        return frame;
    end

    test("the name window writes its boxes when it comes up and never again, and Enter sends what they hold for its entry", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        DebindPrivate.Store.SetEntryText(entry, "Mine", "Words");
        local frame = EntryTextFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "OpenEntryText", id = entry.id });
        store:Flush();
        check(frame.shown and frame.NameBox.text == "Mine" and frame.Input.EditBox.text == "Words", "the boxes on opening");
        check(frame.NameBox.max == DebindUI.Storage.NAME_MAX_CHARS and frame.Input.EditBox.max == DebindUI.Storage.DESCRIPTION_MAX_CHARS,
            "the boxes of an entry within the limits do not take the limits the rows draw to");
        check(frame.NameBox.focus and frame.NameBox.highlighted, "the name is not selected");
        frame.NameBox:SetText("Typed");
        local writes = frame.NameBox.texts;
        DebindPrivate.Store.SetEntryText(entry, "Elsewhere", "Else");
        store:Dispatch({ type = "StoreChanged" });
        store:Flush();
        check(frame.NameBox.texts == writes and frame.NameBox.text == "Typed", "a draw wrote over what was typed");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        frame.NameBox.scripts.OnEnterPressed();
        check(dispatched[1].type == "SaveEntryText" and dispatched[1].id == entry.id and dispatched[1].name == "Typed"
            and dispatched[1].description == "Words", "Enter sent " .. tostring(dispatched[1] and dispatched[1].type));
        store:Flush();
        check(not frame.shown, "the window stands after a save");
        local sent = #dispatched;
        frame.NameBox.scripts.OnEnterPressed();
        check(#dispatched == sent, "a closed window sent a save");
    end);

    -- A pasted code, a Clique profile or v1 can store a text past the limits; the row cuts it and says "...".
    test("the name window opens a text past its limits whole, and a save of the name alone keeps the description", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local longName, longDescription = string.rep("n", 60), string.rep("d", 400);
        entry.payload.name, entry.payload.description = longName, longDescription;
        local frame = EntryTextFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "OpenEntryText", id = entry.id });
        store:Flush();
        check(frame.NameBox.text == longName and frame.Input.EditBox.text == longDescription,
            "the boxes cut what they were opened on: " .. #frame.NameBox.text .. ", " .. #frame.Input.EditBox.text);
        frame.NameBox.text = "Renamed";
        frame.SaveButton.scripts.OnClick();
        local save = dispatched[#dispatched];
        check(save.type == "SaveEntryText" and save.name == "Renamed" and save.description == longDescription,
            "the save sent a description of " .. #tostring(save.description));
    end);

    test("the name window's Cancel and ESC in a box send the close", function()
        EmptyProfile();
        local frame = EntryTextFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
        end
        frame.CancelButton.scripts.OnClick();
        frame.NameBox.scripts.OnEscapePressed();
        frame.Input.EditBox.scripts.OnEscapePressed();
        check(Sent(dispatched) == "CloseEntryText, CloseEntryText, CloseEntryText", "sent " .. Sent(dispatched));
    end);

    --- The paste window as StoragePaste.xml lays it out: the code box with its placeholder, the name box, the
    --- refusal and the two buttons.
    local function StoragePasteFrame()
        local function Part()
            local part = { scripts = {}, shown = true };
            function part:SetText(text) self.text = text; end
            function part:SetShown(shown) self.shown = shown == true; end
            function part:SetEnabled(enabled) self.enabled = enabled; end
            function part:SetScript(name, fn) self.scripts[name] = fn; end
            return part;
        end
        local function Box()
            local box = Part();
            box.text, box.focus, box.texts = "", false, 0;
            function box:SetText(text) self.text = text; self.texts = self.texts + 1; end
            function box:GetText() return self.text; end
            function box:SetFocus() self.focus = true; end
            function box:ClearFocus() self.focus = false; end
            function box:SetMaxLetters(n) self.max = n; end
            function box:SetFontObject() end
            return box;
        end
        local frame = Mixin({ Title = Part(), InputLabel = Part(), NameBox = Box(), Input = { EditBox = Box() },
            CancelButton = Part(), ImportButton = Part(), ErrorText = Part(), shown = false, height = 315 }, DebindUIStoragePasteMixin);
        frame.NameBox.Label = Part();
        frame.Input.EditBox.Instructions = Part();
        -- The client wraps the text to the width the anchors give; here a spec says how tall it came out.
        frame.ErrorText.stringHeight = 12;
        function frame.ErrorText:GetStringHeight() return self.stringHeight; end
        -- StoragePaste.xml's layout, the window's top at 1000: the name box ends 228 below it, and the refusal's
        -- bottom stands 53 over the window's bottom (25 inset, 22 of button, 6 over it).
        function frame.NameBox:GetBottom() return 1000 - 228; end
        function frame.ErrorText:GetBottom() return 1000 - frame.height + 53; end
        function frame:Show() self.shown = true; end
        function frame:Hide() self.shown = false; end
        function frame:GetHeight() return self.height; end
        function frame:SetHeight(height) self.height = height; end
        function frame:ClearAllPoints() self.points = {}; end
        function frame:SetPoint(...) self.points[#self.points + 1] = { ... }; end
        return frame;
    end

    test("the paste window clears its boxes when it opens and never again, and sends what the reader typed and pressed", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local frame = StoragePasteFrame();
        frame:OnLoad();
        local codeBox, nameBox = frame.Input.EditBox, frame.NameBox;
        local L = DebindPrivate.L;
        check(nameBox.max == DebindUI.Storage.NAME_MAX_CHARS, "the name box takes another limit than the name window's: " .. tostring(nameBox.max));
        check(codeBox.Instructions.text == L["IMPORT_PASTE_INSTRUCTIONS"], "no placeholder");
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Dispatch({ type = "ToggleWindow" });
        codeBox.text, nameBox.text = "left over", "left";
        store:Dispatch({ type = "OpenStoragePaste" });
        store:Flush();
        check(frame.shown and codeBox.text == "" and nameBox.text == "" and codeBox.focus, "the window on opening");
        check(frame.ImportButton.enabled == false and frame.ErrorText.text == "", "[Import] or the refusal on opening");

        -- The draw's own clearing is no typing.
        local sent = #dispatched;
        codeBox.scripts.OnTextChanged(codeBox, false);
        check(#dispatched == sent, "a change the reader did not make was sent");
        codeBox.text = "junk";
        codeBox.Instructions.shown = true;
        codeBox.scripts.OnTextChanged(codeBox, true);
        check(not codeBox.Instructions.shown, "the template's handler did not run: the placeholder stands over the code");
        check(dispatched[#dispatched].type == "StoragePasteTextChanged" and dispatched[#dispatched].text == "junk", "the typing was not sent");
        store:Flush();
        check(frame.ImportButton.enabled == true, "[Import] is off over a code");

        nameBox.text = "Mine";
        local writes = codeBox.texts + nameBox.texts;
        frame.ImportButton.scripts.OnClick();
        check(dispatched[#dispatched].type == "ImportStorePaste" and dispatched[#dispatched].text == "junk" and dispatched[#dispatched].name == "Mine",
            "[Import] sent " .. tostring(dispatched[#dispatched].type));
        store:Flush();
        check(frame.shown and frame.ErrorText.text == DebindUI.StorageDetail.ReasonText("NOT_A_DEBIND_STRING"),
            "the refusal: " .. tostring(frame.ErrorText.text));
        check(frame.height == 315, "a one-line refusal grew the window to " .. tostring(frame.height));
        check(codeBox.texts + nameBox.texts == writes and codeBox.text == "junk" and nameBox.text == "Mine", "a draw wrote over what was typed");
        -- A refusal that wraps to several lines takes the room it needs, and gives it back when it goes.
        codeBox.text = "junk2";
        codeBox.scripts.OnTextChanged(codeBox, true);
        store:Flush();
        frame.ErrorText.stringHeight = 60;
        frame.ImportButton.scripts.OnClick();
        store:Flush();
        -- 60 of text and 8 of gap in the 34 the layout leaves.
        check(frame.height == 315 + 34, "a refusal of three lines left the window " .. tostring(frame.height) .. " tall");
        frame:Apply({ shown = true, opened = frame.opened, reason = frame.ErrorText.text, canImport = true });
        check(frame.height == 315 + 34, "the same refusal drawn again moved the window to " .. tostring(frame.height));
        local hung = frame.points[1];
        check(#frame.points == 1 and hung[1] == "TOP" and hung[3] == "CENTER" and hung[5] == 315 / 2,
            "the window does not hang by its top where the template centred it");
        codeBox.text = "junk3";
        codeBox.scripts.OnTextChanged(codeBox, true);
        store:Flush();
        check(frame.ErrorText.text == "" and frame.height == 315, "typing left the refusal up, or its room: " .. tostring(frame.height));

        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        frame.CancelButton.scripts.OnClick();
        codeBox.scripts.OnEscapePressed();
        nameBox.scripts.OnEscapePressed();
        check(Sent(dispatched) == "CloseStoragePaste, CloseStoragePaste, CloseStoragePaste", "sent " .. Sent(dispatched));
        -- [Cancel] leaves the focus where it was; the draw that hides the window takes it.
        codeBox.focus, nameBox.focus = true, true;
        store:Flush();
        check(not frame.shown and not codeBox.focus and not nameBox.focus, "the window stands, or a box keeps the keyboard, after it closed");
    end);

    --- The add window as StorageAdd.xml lays it out: parts that keep what they were told.
    local function StorageAddFrame()
        local function Part()
            local part = { shown = true, scripts = {}, points = 0, menus = 0 };
            function part:SetText(text) self.text = text; end
            function part:SetShown(shown) self.shown = shown == true; end
            function part:IsShown() return self.shown; end
            function part:SetScript(name, fn) self.scripts[name] = fn; end
            function part:SetEnabled(enabled) self.enabled = enabled; end
            function part:SetTextColor(r, g, b) self.color = { r, g, b }; end
            function part:GetStringHeight() return 20; end
            function part:GetHeight() return 22; end
            function part:SetWidth() end
            function part:ClearAllPoints() end
            function part:SetPoint() self.points = self.points + 1; end
            function part:SetupMenu(generator) self.generator = generator; end
            function part:GenerateMenu() self.menus = self.menus + 1; end
            return part;
        end
        local function Check()
            local box = CheckBox();
            box.shown = true;
            function box:SetShown(shown) self.shown = shown == true; end
            function box:IsShown() return self.shown; end
            function box:GetChecked() return self.checked; end
            function box:SetHitRectInsets() end
            return box;
        end
        local frame = Mixin({ Title = Part(), Text = Part(), CharacterLabel = Part(), LayerLabel = Part(), SpecsText = Part(),
            SpecsLabel = Part(), GeneralCheck = Check(), ClassCheck = Check(), CharacterDropdown = Part(),
            LayerDropdown = Part(), SpecsDropdown = Part(), CancelButton = Part(), AddButton = Part(),
            ContentArea = { GetWidth = function() return 380; end }, shown = false }, DebindUIStorageAddMixin);
        function frame:Show() self.shown = true; end
        function frame:Hide() self.shown = false; end
        function frame:SetHeight(height) self.height = height; end
        -- A frame that is not shown yet can report a width of 0 for the part its anchors size, which would
        -- unwrap every line of the text laid out against it.
        local layout = frame.Layout;
        function frame:Layout()
            self.shownAtLayout = self.shown;
            return layout(self);
        end
        return frame;
    end

    test("the add window draws what the model says and sends each answer, and its menus read the view drawn last", function()
        TwoCopies();
        local frame = StorageAddFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        local dispatched = {};
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        store:Dispatch({ type = "ToggleWindow" });
        store:Dispatch({ type = "PickStorageRow", item = DebindUI.Storage.LIVE });
        store:Flush();
        check(not frame.shown, "the window stands over no request");

        store:Dispatch({ type = "OpenStorageAdd" });
        store:Flush();
        local L = DebindPrivate.L;
        check(frame.shown and frame.Text.text == L["STORAGE_ADD_TEXT"] and frame.AddButton.enabled == true, "the window");
        check(frame.GeneralCheck.shown and frame.GeneralCheck.checked == true and frame.ClassCheck.shown and frame.ClassCheck.checked == true,
            "the boxes");
        check(not frame.CharacterDropdown.shown and not frame.LayerDropdown.shown and not frame.SpecsDropdown.shown, "a menu stands");
        check(frame.height ~= nil and frame.Text.points > 0, "the parts were not stacked");
        check(frame.shownAtLayout == true, "the parts were laid out before the window was shown");

        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        frame.GeneralCheck.checked = false;
        frame.GeneralCheck.scripts.OnClick(frame.GeneralCheck);
        check(dispatched[1].type == "SetStorageAddPart" and dispatched[1].part == "general" and dispatched[1].on == false,
            "the box sent " .. tostring(dispatched[1] and dispatched[1].type));
        store:Flush();
        check(frame.GeneralCheck.checked == false, "the box was not drawn from the view");

        frame.AddButton.scripts.OnEnter(frame.AddButton);
        check(Texts(GameTooltip.lines):find(L["STORAGE_ADD_QUARANTINED_DESC"], 1, true), "the button does not say what it does");
        frame.AddButton.scripts.OnLeave(frame.AddButton);
        frame.CancelButton.scripts.OnClick();
        frame.AddButton.scripts.OnClick();
        check(Sent(dispatched):find("CloseStorageAdd, AddStoreSelection", 1, true), "the buttons sent " .. Sent(dispatched));
        store:Flush();
        check(not frame.shown, "the window stands after a close");
    end);

    test("the delete question names the entry as its row does: the colour, the name or the unnamed words, and the date", function()
        local label = DebindUI.StorageEntryLabel({ name = "Mine", colorKey = "account", received = 86400 * 400 });
        local row = DebindUI.ActionText.ACCOUNT_COLOR:WrapTextInColorCode("Mine");
        check(label:find(row, 1, true) == 1 and label:find("/1971", 1, true), "the label: " .. label);
        local unnamed = DebindUI.StorageEntryLabel({ name = nil, colorKey = nil, received = 86400 * 400 });
        check(unnamed:find(DebindPrivate.L["STORAGE_ENTRY_UNNAMED"], 1, true) == 1, "the unnamed label: " .. unnamed);
    end);

    test("a snapshot row's tooltip draws the names a string gave its characters and classes as text, not as markup", function()
        EmptyProfile();
        _G.DebindStorageVars = nil;
        local Constants = DebindPrivate.Constants;
        local entry = DebindPrivate.Store.CreateAccountEntry();
        local BAD = "Player-1-BADGUY";
        entry.payload.characters = { [BAD] = { name = "|cffff0000Bad|r", realm = "|HBad|h" } };
        entry.payload.layers[BAD] = { ["|TBad|t"] = { [1] = { { type = Constants.SPELL, value = 7, key = "Q", seq = 1 } } } };
        local store = DebindUI.NewStore();
        local list = DebindUI.Views.Storage.View(store.model).list;
        local frame = Mixin(shim.frames.newFrame("Button"), DebindUIStorageEntryMixin);
        frame.row = list.Row(list.built.itemData[entry.id]);
        frame:ShowTooltip();
        local text = Texts(GameTooltip.lines);
        GameTooltip:Hide();
        -- A doubled bar draws as itself; what is left after taking those out is markup the client reads.
        local live = text:gsub("||", "");
        for _, raw in ipairs({ "|cffff0000Bad", "|HBad|h", "|TBad|t" }) do
            check(not live:find(raw, 1, true), "the tooltip draws " .. raw .. " as markup: " .. text);
        end
        check(text:find("||cffff0000Bad||r", 1, true), "the character's name is not in the tooltip: " .. text);
    end);

    test("the Switches panel sends a toggle press as ToggleSwitch, and hears the fight from the client's events, asked once when it opens", function()
        EmptyProfile();
        DebindPrivate.CreateSwitch("$a");
        local panel = SwitchesPanelFrame();
        panel:OnLoad();
        local store = DebindUI.NewStore();
        panel:Bind(store);
        local dispatched = {};
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
        end
        panel.List.scripts.OnShow();
        store:Flush();
        local box = panel.List.ContentArea.ScrollBox;
        box.frames[1].onPress(box.frames[1]:GetElementData(), { button = "LeftButton", action = "toggle" });
        check(Sent(dispatched) == "ToggleSwitch" and dispatched[1].name == "$a", "the toggle press sent " .. Sent(dispatched));
        panel.List.scripts.OnHide();

        local registered = {};
        function panel:RegisterEvent(event) registered[event] = true; end
        function panel:UnregisterEvent(event) registered[event] = nil; end
        dispatched = {};
        local world = shim.world;
        world.inCombat = true;
        panel:OnShow();
        world.inCombat = false;
        check(dispatched[#dispatched].type == "CombatChanged" and dispatched[#dispatched].inCombat == true, "opening in a fight did not say so");
        check(registered.PLAYER_REGEN_DISABLED and registered.PLAYER_REGEN_ENABLED, "the events are not registered while it shows");
        panel:OnEvent("PLAYER_REGEN_DISABLED");
        check(dispatched[#dispatched].inCombat == true, "the start of a fight was not told, with InCombatLockdown() still false");
        panel:OnEvent("PLAYER_REGEN_ENABLED");
        check(dispatched[#dispatched].inCombat == false, "the end of a fight was not told");
        panel:OnHide();
        check(next(registered) == nil, "the events stay registered after it hides");
    end);

    --- The panel loaded and bound to a store whose commands are kept in `dispatched` and still run.
    local function LivePanel()
        local panel = SwitchesPanelFrame();
        local dispatched = {};
        local store = DebindUI.NewStore();
        local realDispatch = store.Dispatch;
        function store:Dispatch(command)
            dispatched[#dispatched + 1] = command;
            return realDispatch(self, command);
        end
        panel.store = store;
        panel:OnLoad();
        panel:Bind(store);
        panel.List.scripts.OnShow();
        panel.Detail.scripts.OnShow();
        store:Flush();
        return panel, store, dispatched;
    end

    --- `fn` with the store hearing the core's signals, as it does in the game, and not after.
    local function WithInputs(store, fn)
        DebindUI.Inputs.Start(store, DebindUI.Core);
        local ok, err = pcall(fn);
        DebindUI.Inputs.Stop(DebindUI.Core);
        if (not ok) then
            error(err, 0);
        end
    end

    test("the [+] portrait asks for a new switch, and says in its tooltip that a name is asked for", function()
        EmptyProfile();
        local panel, _, dispatched = LivePanel();
        local portrait = panel.PortraitRow.NewPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "AskNewSwitch", "the press sent " .. Sent(dispatched));
        local L = DebindPrivate.L;
        portrait:GetScript("OnEnter")(portrait);
        check(GameTooltip.lines[1].text == L["SWITCH_CREATE_BUTTON"] and GameTooltip.lines[2].text == L["SWITCH_CREATE_BUTTON_INSTRUCTION"],
            "the tooltip: " .. tostring(GameTooltip.lines[1].text) .. " / " .. tostring(GameTooltip.lines[2] and GameTooltip.lines[2].text));
        portrait:GetScript("OnLeave")(portrait);
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    test("the right column shows the picked name with Rename and Delete, and each button asks about it", function()
        EmptyProfile();
        DebindPrivate.CreateSwitch("$a");
        DebindPrivate.CreateSwitch("$b");
        local panel, store, dispatched = LivePanel();
        local settings = panel.Settings;
        check(not settings:IsShown(), "the settings stand with nothing picked");
        store:Dispatch({ type = "PickSwitch", name = "$a" });
        store:Flush();
        local L = DebindPrivate.L;
        check(settings:IsShown() and settings.NameText.text == "$a", "the name: " .. tostring(settings.NameText.text));
        check(settings.RenameButton.text == L["SWITCH_RENAME"] and settings.DeleteButton.text == DELETE, "the buttons' words");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        settings.RenameButton:GetScript("OnClick")(settings.RenameButton);
        settings.DeleteButton:GetScript("OnClick")(settings.DeleteButton);
        check(Sent(dispatched) == "AskRenameSwitch, AskDeleteSwitch" and dispatched[1].name == "$a" and dispatched[2].name == "$a",
            "sent " .. Sent(dispatched) .. " for " .. tostring(dispatched[1] and dispatched[1].name));
        store:Dispatch({ type = "PickSwitch", name = "$b" });
        store:Flush();
        check(settings.NameText.text == "$b" and settings.switchName == "$b", "the name was not drawn again");
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    test("a request for the list of the others opens one menu of them, once, and a pick in it is AskMergeSwitch", function()
        EmptyProfile();
        for _, name in ipairs({ "$a", "$b", "$c" }) do
            DebindPrivate.CreateSwitch(name);
        end
        local panel, store, dispatched = LivePanel();
        local menus = #shim.world.menus;
        store:Dispatch({ type = "PickSwitch", name = "$a" });
        store:Dispatch({ type = "AskDeleteSwitch", name = "$a" });
        store:Flush();
        check(#shim.world.menus == menus, "the list stood before the answer");
        store:Dispatch({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = "merge" });
        store:Flush();
        check(#shim.world.menus == menus + 1, "the list opened " .. (#shim.world.menus - menus) .. " times");
        local menu = shim.world.menus[#shim.world.menus];
        check(menu.owner == panel.Detail, "the list stands on another frame");
        local rows = menu:Rows();
        check(#rows == 3 and menu:TextOf(rows[1]) == format(DebindPrivate.L["SWITCH_MERGE_MENU_TITLE"], "$a")
            and menu:TextOf(rows[2]) == "$b" and menu:TextOf(rows[3]) == "$c", "the rows are not the title and the others");
        store:Dispatch({ type = "SwitchValuesMoved" });
        store:Flush();
        check(#shim.world.menus == menus + 1, "a draw with the same request opened it again");
        for i = #dispatched, 1, -1 do
            dispatched[i] = nil;
        end
        menu:Pick(rows[2]);
        check(Sent(dispatched) == "AskMergeSwitch" and dispatched[1].name == "$a" and dispatched[1].into == "$b", "the pick sent " .. Sent(dispatched));
        store:Flush();
        check(DebindPrivate.ResolveSwitchDefinition("$a") ~= nil, "merged before the answer");
        store:Dispatch({ type = "AnswerPopup", id = store.model.state.staticPopup.id, answer = "accept" });
        WithInputs(store, function()
            store:Flush();
        end);
        check(DebindPrivate.ResolveSwitchDefinition("$a") == nil and DebindPrivate.ResolveSwitchDefinition("$b") ~= nil, "the merge did not happen");
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    --- A switch row with a real button for its Toggle: the button keeps what it was told.
    local function ToggleRow()
        local function Stub()
            return { SetText = function() end, SetShown = function() end, SetPoint = function() end };
        end
        local toggle = shim.frames.newFrame("Button");
        function toggle:SetEnabled(enabled) self.enabled = enabled; end
        function toggle:SetText(text) self.text = text; end
        local pressed = {};
        local frame = Mixin({
            Name = Stub(), Status = Stub(), SelectedHighlight = Stub(), Toggle = toggle,
            onPress = function(elementData, modifiers) pressed[#pressed + 1] = { elementData, modifiers }; end,
            GetElementData = function() return "element"; end,
        }, DebindUISwitchRowMixin);
        frame:OnLoad();
        return frame, toggle, pressed;
    end

    test("a switch row shows the button for a switch worked by hand, labelled by what a click does, and its click is a toggle press", function()
        local frame, toggle, pressed = ToggleRow();
        local MODES, L = DebindPrivate.Constants.SWITCH_MODES, DebindPrivate.L;
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = false });
        check(toggle:IsShown() and toggle.text == L["SWITCH_TURN_ON"] and toggle.enabled == true,
            "an off switch has " .. tostring(toggle.text) .. " / " .. tostring(toggle.enabled));
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = true, picked = false, locked = false });
        check(toggle.text == L["SWITCH_TURN_OFF"], "an on switch reads " .. tostring(toggle.text));
        toggle:GetScript("OnClick")(toggle);
        check(#pressed == 1 and pressed[1][2].action == "toggle", "the click was not a toggle press");
        frame:Apply({ name = "$a", mode = MODES.EXPR, on = true, picked = false, locked = false });
        check(not toggle:IsShown(), "a computed switch has the button");
        frame:Apply({ name = "$a", mode = MODES.IGNORE, on = true, picked = false, locked = false });
        check(not toggle:IsShown(), "an ignored switch has the button");
    end);

    test("a locked switch row's button is disabled and says why, and a fight that starts under the cursor changes the tooltip at once", function()
        local frame, toggle = ToggleRow();
        local MODES, L = DebindPrivate.Constants.SWITCH_MODES, DebindPrivate.L;
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = false });
        toggle:GetScript("OnEnter")(toggle);
        check(GameTooltip:IsOwned(toggle) and GameTooltip.lines[1].text == "$a", "the title is not the switch's name");
        check(GameTooltip.lines[2].kind == "instruction" and GameTooltip.lines[2].text == L["SWITCH_TOGGLE_INSTRUCTION"],
            "the open button does not carry the instruction");
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = true });
        check(toggle.enabled == false, "the button stays enabled in a fight");
        check(GameTooltip:IsOwned(toggle) and GameTooltip.lines[2].kind == "error" and GameTooltip.lines[2].text == L["SWITCH_TOGGLE_IN_COMBAT"],
            "the tooltip under the cursor was not redrawn: " .. tostring(GameTooltip.lines[2] and GameTooltip.lines[2].text));
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = false });
        check(toggle.enabled == true and GameTooltip.lines[2].kind == "instruction", "the fight's end left the button locked");
        toggle:GetScript("OnLeave")(toggle);
        check(not GameTooltip.shown, "leaving the button left its tooltip up");
        GameTooltip:SetOwner({}, "ANCHOR_RIGHT");
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = true });
        check(#GameTooltip.lines == 0, "a tooltip of another owner was taken over");
        GameTooltip:Hide();
    end);

    test("a row given a switch with no button takes the button's tooltip down", function()
        local frame, toggle = ToggleRow();
        local MODES = DebindPrivate.Constants.SWITCH_MODES;
        frame:Apply({ name = "$a", mode = MODES.MANUAL, on = false, picked = false, locked = false });
        toggle:GetScript("OnEnter")(toggle);
        check(GameTooltip:IsOwned(toggle), "the premise: the tooltip is up");
        frame:Apply({ name = "$b", mode = MODES.EXPR, on = false, picked = false, locked = false });
        check(not toggle:IsShown() and not GameTooltip:IsOwned(toggle) and not GameTooltip.shown,
            "the tooltip stays on a hidden button");
    end);

    test("the clean up portrait sends its press, is lit only for a repeat, and says why when it is dark", function()
        local twin = { type = DebindPrivate.Constants.SPELL, value = 1, key = "F1", seq = 1 };
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = { twin } } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local portrait = frame.Overview.PortraitRow.CleanUpPortrait;
        portrait:GetScript("OnClick")(portrait);
        check(Sent(dispatched) == "RemoveDuplicates", "sent " .. Sent(dispatched));

        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(portrait.enabled == false and portrait.none == true, "lit with no repeat");
        portrait:GetScript("OnEnter")(portrait);
        local said = Texts(GameTooltip.lines);
        check(said:find(DebindPrivate.L["REMOVE_DUPLICATES_NONE"], 1, true), "the dark portrait does not say why:\n" .. said);
        portrait:GetScript("OnLeave")(portrait);

        local layer = DebindPrivate.GetProfileLayer(1);
        layer:Insert({ type = DebindPrivate.Constants.SPELL, value = 1, key = "F1" });
        store:Dispatch({ type = "ProfileChanged" });
        store:Flush();
        check(portrait.enabled == true and portrait.none == false, "dark with a repeat");
        portrait:GetScript("OnEnter")(portrait);
        said = Texts(GameTooltip.lines);
        check(not said:find(DebindPrivate.L["REMOVE_DUPLICATES_NONE"], 1, true), "the lit portrait says it is dark:\n" .. said);
        portrait:GetScript("OnLeave")(portrait);

        store:Dispatch({ type = "ToggleBindMode" });
        store:Flush();
        check(portrait.enabled == false and portrait.none == false, "lit while the bind mode holds keys");
    end);

    test("the window says changes wait for the end of the fight while a rebuild is owed, and no longer after", function()
        local frame = WindowFrame();
        frame:OnLoad();
        local notice = frame.CombatNotice;
        check(notice.text == DebindPrivate.L["CHANGES_APPLY_AFTER_COMBAT"], "the notice reads " .. tostring(notice.text));
        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Flush();
        check(notice.shown == false, "the notice stands with nothing owed");
        local real = DebindPrivate.updateBindingsSuspended;
        DebindPrivate.updateBindingsSuspended = true;
        store:Dispatch({ type = "BindingsSuspended" });
        store:Flush();
        check(notice.shown == true, "the notice is not up for a refused rebuild");
        DebindPrivate.updateBindingsSuspended = nil;
        store:Dispatch({ type = "BindingsUpdated" });
        store:Flush();
        DebindPrivate.updateBindingsSuspended = real;
        check(notice.shown == false, "the notice stays after the owed rebuild");
    end);

    test("ESC is the window's only while the help window is not up", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame = WindowFrame();
        frame:OnLoad();
        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        frame:OnKeyDown("ESCAPE");
        check(frame.escAt ~= nil, "an ESC with no help window up was not stamped as the window's");
        frame.escAt = nil;
        store:Dispatch({ type = "ShowHelp", name = "ordering" });
        store:Flush();
        frame:OnKeyDown("ESCAPE");
        check(frame.escAt == nil, "an ESC with the help window up was stamped as the window's");
        frame:OnKeyDown("A");
        store:Dispatch({ type = "CloseHelp" });
        store:Flush();
        frame:OnKeyDown("ESCAPE");
        check(frame.escAt ~= nil, "an ESC after the help window closed was not stamped");
    end);

    -- The toggle turns the mode on and the cover's two buttons end it. What the cover and the toggle show,
    -- and whether the search box and the filter menu are usable, is drawn from the model.
    test("the bind mode's toggle and cover send their commands, and are drawn from the model", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local toggle = frame.Overview.PortraitRow.BindModePortrait;
        local cover = frame.Overview.ResultPanel.BindOverlay;
        toggle:GetScript("OnClick")(toggle);
        cover.DoneButton:GetScript("OnClick")(cover.DoneButton);
        cover.CancelButton:GetScript("OnClick")(cover.CancelButton);
        check(Sent(dispatched) == "ToggleBindMode, FinishBindMode, CancelBindMode", "sent " .. Sent(dispatched));

        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        frame.Overview.scripts.OnShow();
        store:Flush();
        check(toggle.pressed == false and cover:IsShown() == false, "drawn on with the mode off");
        check(frame.Overview.SearchBox.enabled == true and frame.Overview.FilterDropdown.enabled == true,
            "the search box or the filter menu was locked with the mode off");
        store:Dispatch({ type = "ToggleBindMode" });
        store:Flush();
        check(toggle.pressed == true and cover:IsShown() == true, "not drawn on with the mode on");
        check(frame.Overview.SearchBox.enabled == false and frame.Overview.FilterDropdown.enabled == false,
            "the search box or the filter menu was usable with the mode on");
        store:Dispatch({ type = "CancelBindMode" });
        store:Flush();
        check(toggle.pressed == false and cover:IsShown() == false, "still drawn on once it ended");
        check(frame.Overview.SearchBox.enabled == true and frame.Overview.FilterDropdown.enabled == true,
            "the search box or the filter menu stayed locked once the mode ended");
    end);

    -- A row hands its key to the list's binder, which the window made with the way to the store; the gamepad
    -- comes on the toggle, which looks the row up.
    test("a key a layer row hands on reaches the store as StageBindKey, and the toggle gives the gamepad to the row under the cursor", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = {},
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local frame, dispatched = WindowFrame();
        frame:OnLoad();
        local a = Actions(2);
        local binder = frame.layerList;
        binder:Apply(List(ItemList.Items(nil, a)));
        local rows = binder.scrollBox.frames;
        check(#rows == 2, #rows .. " rows");
        rows[1].onKey(a[1], "F5");
        rows[1].onKey(a[2], nil);
        check(Sent(dispatched) == "StageBindKey, StageBindKey", "sent " .. Sent(dispatched));
        check(dispatched[1].action == a[1] and dispatched[1].key == "F5" and dispatched[2].action == a[2] and dispatched[2].key == nil,
            "what the commands named is not what the row handed on");

        local toggle = frame.Overview.PortraitRow.BindModePortrait;
        local captured = {};
        for _, row in ipairs(rows) do
            function row:HasCursor() return self == rows[2]; end
            function row:Capture(input) captured[#captured + 1] = { row = self, input = input }; end
        end
        toggle:GetScript("OnGamePadButtonUp")(toggle, "PAD1");
        check(#captured == 1 and captured[1].row == rows[2] and captured[1].input == "PAD1", "the button did not reach the row under the cursor");
        for _, row in ipairs(rows) do
            function row:HasCursor() return false; end
        end
        toggle:GetScript("OnGamePadButtonUp")(toggle, "PAD2");
        check(#captured == 1, "a button reached a row with the cursor on none");

        local store = DebindUI.NewStore();
        frame:Bind(store);
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        check(toggle.gamepad == false, "the gamepad was the toggle's with the mode off");
        store:Dispatch({ type = "ToggleBindMode" });
        store:Flush();
        check(toggle.gamepad == true, "the gamepad was not the toggle's with the mode on");
        store:Dispatch({ type = "CancelBindMode" });
        store:Flush();
        check(toggle.gamepad == false, "the gamepad stayed the toggle's once the mode ended");
    end);

    -- OnLoad builds both binders and hands each the onLoaded their rows call once a load arrives
    -- (Templates.lua): the one way a load reaches the store.
    test("a load a row of either list asked for reaches the store as NameAndIconChanged", function()
        local frame, dispatched = WindowShape();
        frame:OnLoad();
        for _, binder in ipairs({ frame.layerList, frame.keyList }) do
            binder:Apply({ built = ItemList.Items(nil, Actions(1)), Row = function() return { name = "x" }; end });
            binder.scrollBox.frames[1].onLoaded();
        end
        check(Sent(dispatched) == "NameAndIconChanged, NameAndIconChanged", "sent " .. Sent(dispatched));
    end);

    -- Each binder is bound with the press of its own list, and a heading's press goes the same way as a
    -- row's.
    test("a press on a row or a heading of either list reaches the store as PressRow naming that list", function()
        local frame, dispatched = WindowShape();
        frame:OnLoad();
        local a = Actions(1);
        for listName, binder in pairs({ layerList = frame.layerList, keyList = frame.keyList }) do
            binder:Apply({
                built = ItemList.Build(nil, { { id = "G", items = { a[1] } } }),
                Row = function() return { name = "x", label = "x" }; end,
            });
            for _, row in ipairs(binder.scrollBox.frames) do
                local elementData = row:GetElementData();
                if (elementData.kind ~= "spacer") then
                    local before = #dispatched;
                    local modifiers = { button = "RightButton" };
                    row.onPress(elementData, modifiers);
                    local sent = dispatched[before + 1];
                    local key = elementData.kind == "header" and elementData.group or elementData.item;
                    check(#dispatched == before + 1 and sent.type == "PressRow" and sent.list == listName
                        and sent.kind == elementData.kind and sent.key == key and sent.modifiers == modifiers,
                        listName .. " " .. elementData.kind .. " pressed as " .. tostring(sent and sent.list));
                end
            end
        end
    end);

    -- A copy the menu makes is picked by the store and a question a row asks is the store's, so the menu of
    -- either list is opened with the way to each.
    test("the menu either list opens is given a pick that reaches the store as PickActions, and an ask that reaches it as AskPopup", function()
        local frame, dispatched = WindowShape();
        frame:OnLoad();
        local ActionMenu, real = DebindUI.ActionMenu, DebindUI.ActionMenu.OpenForRequest;
        local ok, err = pcall(function()
            for listName, binder in pairs({ layerList = frame.layerList, keyList = frame.keyList }) do
                local seen;
                ActionMenu.OpenForRequest = function(owner, request, list, answers)
                    seen = { owner = owner, request = request, list = list, answers = answers };
                end;
                local owner, request, list, copies = {}, { list = listName }, {}, { {} };
                binder.onMenu(owner, request, list);
                check(seen and seen.owner == owner and seen.request == request and seen.list == list, listName .. " did not hand the menu what it was asked with");
                local before = #dispatched;
                seen.answers.pick(copies);
                local sent = dispatched[before + 1];
                check(#dispatched == before + 1 and sent.type == "PickActions" and sent.actions == copies and sent.reveal == listName, listName .. " picked as " .. tostring(sent and sent.type));
                local targets = { {} };
                before = #dispatched;
                seen.answers.ask("delete", copies, targets);
                sent = dispatched[before + 1];
                check(#dispatched == before + 1 and sent.type == "AskPopup" and sent.kind == "delete" and sent.copies == copies and sent.targets == targets,
                    listName .. " asked as " .. tostring(sent and sent.type));
                for window, intent in pairs({ keyAssign = "OpenKeyAssign", editMacro = "OpenEditMacro", convertMacro = "OpenConvertMacro",
                        replaceCatalog = "OpenReplaceCatalog" }) do
                    before = #dispatched;
                    seen.answers.open(window);
                    check(#dispatched == before + 1 and dispatched[before + 1].type == intent, window .. " asked as " .. tostring(dispatched[before + 1] and dispatched[before + 1].type));
                end
            end
        end);
        ActionMenu.OpenForRequest = real;
        check(ok, err);
    end);

    -- The key view's element factory names a template by the element's kind (Window.lua), and the
    -- view keeps frames per template, so a frame let go by a row is never handed to a heading. The
    -- second build lets two rows go and stands two new headings with their spacers.
    test("the key list draws headings, rows and spacers each on its own template's frames", function()
        local frame = WindowShape();
        frame:OnLoad();
        local binder = frame.keyList;
        local TEMPLATES = { header = "DebindUIKeyHeaderTemplate", item = "DebindUIKeyRowTemplate", spacer = "Frame" };
        local function Drawn()
            local out = {};
            for i, row in ipairs(binder.scrollBox.frames) do
                local kind = row:GetElementData().kind;
                check(row.template == TEMPLATES[kind], "a " .. kind .. " stands on " .. tostring(row.template));
                out[i] = kind;
            end
            return table.concat(out, " ");
        end
        local a, b, c, d, e = unpack(Actions(5));
        local function KeyRow() return { label = "x", name = "x" }; end
        binder:Apply({ built = ItemList.Build(nil, { { id = "F1", items = { a, b, c } } }), Row = KeyRow });
        check(Drawn() == "header item item item", "first build: " .. Drawn());
        binder:Apply({ built = ItemList.Build(binder.built, {
            { id = "F1", items = { a } }, { id = "F2", items = { d } }, { id = "F3", items = { e } },
        }), Row = KeyRow });
        check(Drawn() == "header item spacer header item spacer header item", "second build: " .. Drawn());
    end);

    -- A grid puts the elements in cells in order, one size for every cell, so a heading's line is made by
    -- spacers: the heading begins a line, the rest of its line is spacers, and what the group before left on
    -- its last line is filled up. The catalog's lists are these (Frames/Catalog.lua).
    test("a list of two columns pads the cells so that every heading begins a line and owns it", function()
        local box = Box();
        local binder = DebindUI.ListBinder.NewGrouped({ ScrollBox = box }, {
            header = "DebindUICatalogHeaderTemplate", item = "DebindUICatalogRowTemplate", spacer = "DebindUICatalogSpacerTemplate",
        }, { columns = 2 });
        local function Drawn()
            local out = {};
            for i, row in ipairs(box.frames) do
                local kind = row:GetElementData().kind;
                out[i] = kind == "header" and "H" or (kind == "spacer" and "." or "r");
            end
            return table.concat(out);
        end
        local a, b, c, d = unpack(Actions(4));
        local function KeyRow() return { label = "x", name = "x" }; end
        binder:Apply({ built = ItemList.Build(nil, { { id = "G1", items = { a, b, c } }, { id = "G2", items = { d } } }), Row = KeyRow });
        -- Three rows leave a cell free on the second line, which the next heading's line begins after.
        check(Drawn() == "H.rr" .. "r" .. "." .. "H.r", "two groups: " .. Drawn());
        -- A spacer that stands in the same place in the next build is the same table, so the box keeps its frame.
        local spacerBefore = box.frames[6]:GetElementData();
        binder:Apply({ built = ItemList.Build(binder.built, { { id = "G1", items = { a, b, c } }, { id = "G2", items = { d } } }), Row = KeyRow });
        check(box.frames[6]:GetElementData() == spacerBefore, "the spacer before G2 is a new table: its frame is not kept");
        binder:Apply({ built = ItemList.Build(binder.built, { { id = "G1", items = { a, b } }, { id = "G2", items = { d } } }), Row = KeyRow });
        check(Drawn() == "H.rrH.r", "G1 shrunk: " .. Drawn());
        for i, row in ipairs(box.frames) do
            local kind = row:GetElementData().kind;
            check(row.template == (kind == "header" and "DebindUICatalogHeaderTemplate" or kind == "spacer" and "DebindUICatalogSpacerTemplate"
                or "DebindUICatalogRowTemplate"), "cell " .. i .. " stands on " .. tostring(row.template));
        end
    end);

    -- A list whose rows are not all one kind names the template of each (`itemOf`): the view keeps frames per
    -- template, and a grid reads one cell size from the first frame, so the templates share a size.
    test("a list draws a row on the template the list names for it and a heading on its own, and a click inside a row says so", function()
        local box = Box();
        local binder = DebindUI.ListBinder.NewGrouped({ ScrollBox = box }, {
            header = "DebindUICatalogHeaderTemplate", item = "DebindUICatalogRowTemplate", spacer = "DebindUICatalogSpacerTemplate",
            itemOf = function(item)
                return item.special and "DebindUICatalogUserRowTemplate" or nil;
            end,
        }, { columns = 2 });
        local a, b, c = unpack(Actions(3));
        b.special = true;
        binder:Apply({ built = ItemList.Build(nil, { { id = "G1", items = { a, b, c } } }), Row = function() return { label = "x", name = "x" }; end });
        local out = {};
        for i, row in ipairs(box.frames) do
            out[i] = row.template;
        end
        check(table.concat(out, ",") == "DebindUICatalogHeaderTemplate,DebindUICatalogSpacerTemplate,DebindUICatalogRowTemplate,"
            .. "DebindUICatalogUserRowTemplate,DebindUICatalogRowTemplate", table.concat(out, ","));

        local got;
        local row = { onPress = function(elementData, modifiers) got = { elementData = elementData, modifiers = modifiers }; end,
            GetElementData = function() return "element"; end };
        DebindUI.ListBinder.Press(row, "LeftButton");
        check(got.elementData == "element" and got.modifiers.button == "LeftButton" and got.modifiers.action == nil, "a click on the row");
        DebindUI.ListBinder.Press(row, "LeftButton", "remove");
        check(got.modifiers.button == "LeftButton" and got.modifiers.action == "remove", "a click on a button inside the row");
    end);

    -- The shim's view releases as the client's does (ScrollBoxListViewMixin:Release): the frame's
    -- initializer and its element go with it.
    test("a frame the view lets go is not initialized after, answers no element, and one it never gave is refused", function()
        local view = CreateScrollBoxListLinearView();
        local inits = 0;
        view:SetElementInitializer("DebindUILayerRowTemplate", function() inits = inits + 1; end);
        local elementData = { kind = "item", item = {} };
        local row = view:Acquire(elementData);
        check(row:GetElementData() == elementData, "an acquired frame does not answer its element");
        view:Release(row);
        view:InvokeInitializers();
        check(inits == 0, "a frame let go was initialized " .. inits .. " times");
        check(row.GetElementData == nil, "a frame let go still answers an element");
        local ok, err = pcall(view.Release, view, Frame());
        check(not ok and tostring(err):find("did not acquire", 1, true), "a frame the view never gave was taken: " .. tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- The layer tabs and the side tabs (Frames/Overview/LayerTabs.lua)
    ---------------------------------------------------------------------------

    --- The window's layer panel as OnLoad leaves it, which is where LayerTabs.Init runs. `dispatched`
    --- holds what reached the store, and the shim's `sounds` and `selectedTabs`, emptied after OnLoad,
    --- what was played and each PanelTemplates_SetTab.
    local function LayerPanel()
        local frame, dispatched = WindowShape();
        frame:OnLoad();
        local sounds, selectedTabs = shim.world.sounds, shim.world.selectedTabs;
        wipe(sounds);
        wipe(selectedTabs);
        return frame.Overview.LayerPanel, dispatched, sounds, selectedTabs;
    end

    --- The shown side tabs, top to bottom by their anchors, as "side" with "*" when desaturated and
    --- "+" when checked. The head is the first side tab on its XML anchor, or one put in its place.
    local function ShownSideTabs(panel)
        local top;
        for _, sideTab in ipairs(panel.SideTabs) do
            local anchor = sideTab.anchor;
            if (sideTab.shown and (anchor == nil or (anchor.relativeTo == panel.SideTabs[1] and anchor.relativePoint == "TOP"))) then
                check(top == nil, "two side tabs head the column");
                top = sideTab;
            end
        end
        local out, sideTab = {}, top;
        while (sideTab) do
            out[#out + 1] = sideTab.id .. (sideTab.desaturated and "*" or "") .. (sideTab.isChecked and "+" or "");
            local below;
            for _, other in ipairs(panel.SideTabs) do
                if (other.shown and other.anchor and other.anchor.relativeTo == sideTab) then
                    below = other;
                end
            end
            sideTab = below;
        end
        return table.concat(out, " ");
    end

    local function SideTabsView(layerTab, ...)
        local sideTabs = {};
        for i, entry in ipairs({ ... }) do
            sideTabs[i] = { side = entry[1], offSpec = entry[2] or false, checked = entry[3] or false, count = 0 };
        end
        return { layerTab = layerTab, tabs = { { count = 12 }, { count = 3 } }, sideTabs = sideTabs };
    end

    test("the layer tabs are named the account and the character, and a press on one dispatches its tab with one sound", function()
        local panel, dispatched, sounds = LayerPanel();
        DebindUI.LayerTabs.Apply(panel, SideTabsView(1, { 1, false, true }));
        check(panel.Tabs[1].text == DebindPrivate.L["SHARED_BINDINGS"] .. " (12)", "tab 1 reads " .. tostring(panel.Tabs[1].text));
        check(panel.Tabs[2].text == DebindPrivate.GetUnitFullName("player") .. " (3)", "tab 2 reads " .. tostring(panel.Tabs[2].text));
        panel.Tabs[2]:Click();
        check(#dispatched == 1 and dispatched[1].type == "PickLayerTab" and dispatched[1].tab == 2,
            "the press dispatched " .. #dispatched .. " commands");
        check(#sounds == 1 and sounds[1] == SOUNDKIT.IG_SPELLBOOK_OPEN, "the press played " .. #sounds .. " sounds");
    end);

    -- SetNormalTexture takes no nil (SimpleButtonAPIDocumentation), and both answers may be missing:
    -- GetSpecializationInfo's icon is nilable and GetSpellBookSkillLineInfo may return nothing. The
    -- shim answers them from `world.specIcons` and `world.skillLineIcons`, empty here.
    test("a side tab the client hands no icon is drawn with the question mark", function()
        check(next(shim.world.specIcons) == nil and next(shim.world.skillLineIcons) == nil,
            "bad premise: the world hands icons");
        local panel = LayerPanel();
        local count = DebindPrivate.CharacterSpecLayers();
        check(count > 0, "the character has no specialization side tabs to ask about");
        for side = 1, 2 + count do
            local texture = panel.SideTabs[side].texture;
            check(texture == DebindPrivate.Constants.QUESTION_MARK_ICON, "side tab " .. side .. " drawn with " .. tostring(texture));
        end
    end);

    -- The retail book the shim stands up has one line, General's, so the class side tab has no line
    -- to take an icon from and stays the question mark.
    test("a side tab the client hands an icon is drawn with it", function()
        local world = shim.world;
        local ok, err = pcall(function()
            world.skillLineIcons[1] = 136830;
            for spec, icon in ipairs({ 136096, 132115, 132276, 136041 }) do
                world.specIcons[spec] = icon;
            end
            local panel = LayerPanel();
            local want = { 136830, DebindPrivate.Constants.QUESTION_MARK_ICON, 136096, 132115, 132276, 136041 };
            for side = 1, 2 + DebindPrivate.CharacterSpecLayers() do
                check(panel.SideTabs[side].texture == want[side],
                    "side tab " .. side .. " drawn with " .. tostring(panel.SideTabs[side].texture));
            end
        end);
        wipe(world.skillLineIcons);
        wipe(world.specIcons);
        check(ok, err);
    end);

    test("a side tab press keeps the check where the model drew it, and dispatches only off the checked one", function()
        local panel, dispatched, sounds = LayerPanel();
        DebindUI.LayerTabs.Apply(panel, SideTabsView(1, { 1, false, true }, { 2 }, { 3 }));
        panel.SideTabs[1]:Click();
        check(panel.SideTabs[1].isChecked, "the checked side tab was unchecked by its own press");
        check(#dispatched == 0 and #sounds == 0, "the checked side tab's press dispatched or played");
        panel.SideTabs[3]:Click();
        check(not panel.SideTabs[3].isChecked, "the press checked the side tab before the model drew it");
        check(#dispatched == 1 and dispatched[1].type == "PickSideTab" and dispatched[1].side == 3,
            "the press dispatched " .. #dispatched .. " commands");
        check(#sounds == 1 and sounds[1] == SOUNDKIT.IG_ABILITY_PAGE_TURN, "the press played " .. #sounds .. " sounds");
    end);

    -- LayerTabs.Init's press reaches only the tab not chosen because PanelTemplates_SetTab disables
    -- the chosen one (PanelTemplates_SelectTab) and enables the other.
    test("the chosen layer tab is disabled and the other enabled, each time the choice moves", function()
        local panel = LayerPanel();
        DebindUI.LayerTabs.Apply(panel, SideTabsView(1, { 1, false, true }, { 2 }));
        check(panel.Tabs[1].enabled == false and panel.Tabs[2].enabled == true,
            "account tab chosen: " .. tostring(panel.Tabs[1].enabled) .. ", " .. tostring(panel.Tabs[2].enabled));
        DebindUI.LayerTabs.Apply(panel, SideTabsView(2, { 2, false, true }));
        check(panel.Tabs[1].enabled == true and panel.Tabs[2].enabled == false,
            "character tab chosen: " .. tostring(panel.Tabs[1].enabled) .. ", " .. tostring(panel.Tabs[2].enabled));
    end);

    test("the side tabs drawn are the view's, in its order, the off-spec ones apart and desaturated", function()
        local panel, _, _, selectedTabs = LayerPanel();
        local function Selected(i)
            local selected = selectedTabs[i];
            return selected and selected.frame == panel and selected.id;
        end
        DebindUI.LayerTabs.Apply(panel, SideTabsView(1, { 1 }, { 2, false, true }, { 4 }, { 3, true }, { 5, true }));
        check(ShownSideTabs(panel) == "1 2+ 4 3* 5*", "account tab: " .. ShownSideTabs(panel));
        check(panel.SideTabs[3].anchor.y == -40 and panel.SideTabs[5].anchor.y == -17,
            "the off-spec ones stand at " .. panel.SideTabs[3].anchor.y .. " and " .. panel.SideTabs[5].anchor.y);
        check(#selectedTabs == 1 and Selected(1) == 1, "the layer tab was not selected");
        DebindUI.LayerTabs.Apply(panel, SideTabsView(2, { 2, false, true }, { 4 }, { 3, true }));
        check(ShownSideTabs(panel) == "2+ 4 3*", "character tab: " .. ShownSideTabs(panel));
        check(not panel.SideTabs[1].shown and not panel.SideTabs[5].shown, "a side tab the view left out still shows");
        check(#selectedTabs == 2 and Selected(2) == 2, "the layer tab was not selected again");
        local points = 0;
        for _, sideTab in ipairs(panel.SideTabs) do
            points = points + sideTab.points;
        end
        DebindUI.LayerTabs.Apply(panel, SideTabsView(2, { 2, false, true }, { 4 }, { 3, true }));
        local again = 0;
        for _, sideTab in ipairs(panel.SideTabs) do
            again = again + sideTab.points;
        end
        check(again == points and #selectedTabs == 2, "the same view laid the tabs out again");
    end);

    ---------------------------------------------------------------------------
    -- The right column's two faces and the Where Used list (Frames/Switches.lua)
    ---------------------------------------------------------------------------

    local ME_USAGE = "Player-1-LISTBINDER";

    --- `$a` is named by an action of the account's General layer and by one of another class (Mage), `$b` by
    --- nothing.
    local function UsageProfile()
        _G.UnitGUID = function() return ME_USAGE; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = {
                GENERAL = { [0] = { { type = Constants.SPELL, value = 585, key = "F1", seq = 1, conditions = { ["$a"] = true } } } },
                MAGE = { [0] = { { type = Constants.SPELL, value = 17, key = "F2", seq = 1, conditions = { ["$a"] = true } } } },
            } },
            characters = { [ME_USAGE] = { name = "Me-Realm", realm = "Realm", class = "DRUID", level = 70 } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {
                ["$a"] = { mode = Constants.SWITCH_MODES.MANUAL },
                ["$b"] = { mode = Constants.SWITCH_MODES.MANUAL },
            } } } },
        };
        DebindPrivate.InitDB();
    end

    local function CountOf(dispatched, type)
        local n = 0;
        for _, command in ipairs(dispatched) do
            n = n + (command.type == type and 1 or 0);
        end
        return n;
    end

    test("the strip over the right column stands while a switch is picked, shows the face the state holds without sending it, and a press sends it once", function()
        UsageProfile();
        local panel, store, dispatched = LivePanel();
        local strip, L = panel.Detail.TabSystem, DebindPrivate.L;
        check(#strip.tabs == 2 and strip.tabs[1].text == L["SWITCH_TAB_SETTINGS"] and strip.tabs[2].text == L["SWITCH_TAB_USAGE"],
            "the tabs are " .. #strip.tabs);
        check(strip.__shown == false, "the strip stands with nothing picked");
        store:Dispatch({ type = "PickSwitch", name = "$a" });
        store:Flush();
        check(strip.__shown == true, "the strip does not stand with a switch picked");
        check(strip.tabs[1].isSelected and not strip.tabs[2].isSelected, "the first face is not the one drawn");
        check(CountOf(dispatched, "PickDetailTab") == 0, "drawing the face sent a command");
        wipe(shim.world.sounds);
        strip.tabs[2]:Click();
        check(CountOf(dispatched, "PickDetailTab") == 1 and dispatched[#dispatched].tab == "usage", "the press sent " .. Sent(dispatched));
        check(not strip.tabs[2].isSelected, "the picture followed the press before the state did");
        check(shim.world.sounds[#shim.world.sounds] == 4242, "the tab's sound was not played");
        store:Flush();
        check(strip.tabs[2].isSelected and not strip.tabs[1].isSelected, "the draw did not move the picture");
        check(CountOf(dispatched, "PickDetailTab") == 1, "the draw sent the command again: " .. Sent(dispatched));
        store:Dispatch({ type = "PickDetailTab", tab = "settings" });
        store:Flush();
        check(strip.tabs[1].isSelected and CountOf(dispatched, "PickDetailTab") == 2, "the way back, or a command sent by the draw");
        store:Dispatch({ type = "PickSwitch", name = "$b" });
        store:Dispatch({ type = "ToggleWindow" });
        store:Flush();
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    local function TemplatesOf(box)
        local out = {};
        for i, frame in ipairs(box.frames) do
            out[i] = frame.template;
        end
        return table.concat(out, ",");
    end

    test("the Where Used face puts the groups in the column's list by the kind of each row, a press on an action goes to it, and the settings face empties the list", function()
        UsageProfile();
        local panel, store, dispatched = LivePanel();
        local box = panel.Detail.ContentArea.ScrollBox;
        store:Dispatch({ type = "PickSwitch", name = "$a" });
        store:Dispatch({ type = "PickDetailTab", tab = "usage" });
        store:Flush();
        check(TemplatesOf(box) == "DebindUISwitchGroupHeaderTemplate,DebindUISwitchPlaceTemplate,Frame,DebindUISwitchGroupHeaderTemplate,"
            .. "DebindUISwitchUsageRowTemplate,DebindUISwitchUsageRowTemplate", "the rows are built from " .. TemplatesOf(box));
        local L = DebindPrivate.L;
        local header, place, _, accountHeader, general, mage = unpack(box.frames);
        check(header.applied[#header.applied].label == L["SWITCH_USAGE_HERE"] and accountHeader.applied[#accountHeader.applied].label == L["SWITCH_USAGE_ACCOUNT"],
            "the headings");
        local placeRow = place.applied[#place.applied];
        check(placeRow.kind == "place" and placeRow.action == DebindPrivate.CopiesOfLayer(1)[1], "the action row");
        check(general.applied[#general.applied].kind == "count" and mage.applied[#mage.applied].kind == "count", "the tally rows");
        place.onPress(place:GetElementData(), { button = "LeftButton" });
        check(Sent(dispatched):find("GoToAction$") and dispatched[#dispatched].action == placeRow.action, "the press sent " .. Sent(dispatched));
        local before = #dispatched;
        general.onPress(general:GetElementData(), { button = "LeftButton" });
        header.onPress(header:GetElementData(), { button = "LeftButton" });
        check(#dispatched == before, "a tally or a heading was a press");
        store:Dispatch({ type = "PickDetailTab", tab = "settings" });
        store:Flush();
        check(#box.frames == 0, "the places stand on the settings face");
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    test("a switch nothing names says so over the empty list, and the column says nothing of the kind on the settings face", function()
        UsageProfile();
        local panel, store = LivePanel();
        local empty = panel.Detail.ContentArea.ScrollBox.EmptyText;
        store:Dispatch({ type = "PickSwitch", name = "$b" });
        store:Flush();
        check(empty.__shown == false, "the words stand on the settings face");
        store:Dispatch({ type = "PickDetailTab", tab = "usage" });
        store:Flush();
        check(empty.__shown == true and empty.text == DebindPrivate.L["SWITCH_USAGE_EMPTY"], "the words: " .. tostring(empty.text));
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    -- The ScrollBox keeps its offset through the edits of its provider; what moves it is ScrollToBegin.
    test("the list is read from its top again when the face or the switch changes, and keeps its place when the data moves", function()
        UsageProfile();
        local panel, store = LivePanel();
        local box = panel.Detail.ContentArea.ScrollBox;
        store:Dispatch({ type = "PickSwitch", name = "$a" });
        store:Dispatch({ type = "PickDetailTab", tab = "usage" });
        store:Flush();
        local tops = box.toBegin;
        WithInputs(store, function()
            local action = { type = Constants.SPELL, value = 133, key = "F3", seq = 1, conditions = { ["$a"] = true } };
            DebindPrivate.GetProfileLayer(1):Insert(action);
            DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
            store:Flush();
        end);
        check(box.toBegin == tops, "a write took the reader back to the top");
        store:Dispatch({ type = "PickDetailTab", tab = "settings" });
        store:Dispatch({ type = "PickDetailTab", tab = "usage" });
        store:Flush();
        check(box.toBegin == tops, "going and coming back within a flush is the same face");
        store:Dispatch({ type = "PickDetailTab", tab = "settings" });
        store:Flush();
        check(box.toBegin == tops + 1, "leaving the face kept the place");
        store:Dispatch({ type = "PickDetailTab", tab = "usage" });
        store:Flush();
        check(box.toBegin == tops + 2, "coming back kept the place");
        panel.Detail.scripts.OnHide();
        panel.List.scripts.OnHide();
    end);

    --- An action row of the places list as its template lays it out: the action row's parts and the line
    --- under the name.
    local function PlaceFrame()
        local writes = {};
        local function Part(name)
            return { SetText = function(_, text) writes[#writes + 1] = { name, text }; end };
        end
        local frame = Mixin({
            Name = Part("Name"),
            LayerText = Part("LayerText"),
            Icon = { SetTexture = function() end, SetAtlas = function() end },
            SelectedHighlight = { SetShown = function() end },
            tooltipAnchor = "ANCHOR_RIGHT",
            GetElementData = function() return "element"; end,
        }, DebindUIActionRowMixin, DebindUISwitchPlaceMixin);
        return frame, writes;
    end

    test("an action row of the places list says the action over the layer in grey, writes nothing for the same again, and its press is handed on", function()
        local general = TwoCopies();
        local frame, writes = PlaceFrame();
        local pressed;
        frame.onPress = function(elementData, modifiers) pressed = { elementData, modifiers }; end;
        local row = { kind = "place", name = "Fireball", icon = 1, action = general, layerID = 1 };
        frame:Apply(row);
        local label = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(1));
        local layerWrite;
        for _, write in ipairs(writes) do
            if (write[1] == "LayerText") then
                layerWrite = write[2];
            end
        end
        check(layerWrite == GRAY_FONT_COLOR:WrapTextInColorCode(label), "the second line reads " .. tostring(layerWrite));
        local count = #writes;
        frame:Apply(row);
        check(#writes == count, "the same row wrote again");
        frame:OnClick("LeftButton");
        check(pressed and pressed[1] == "element" and pressed[2].button == "LeftButton", "the click was not handed on");
    end);

    test("the tooltip of an action row of the places list names the action and says the click goes to it, and leaving takes down only its own", function()
        local general = TwoCopies();
        local frame = PlaceFrame();
        frame:Apply({ kind = "place", name = "Fireball", icon = 1, action = general, layerID = 1 });
        frame:OnEnter();
        check(GameTooltip.shown and GameTooltip:IsOwned(frame) and GameTooltip.anchor == "ANCHOR_RIGHT", "the tooltip is not up for the row");
        check(GameTooltip.lines[1].text == "Fireball" and GameTooltip.lines[#GameTooltip.lines].text == DebindPrivate.L["SWITCH_USAGE_GOTO"],
            "the tooltip says " .. Texts(GameTooltip.lines));
        check(GameTooltip.lines[#GameTooltip.lines].kind == "instruction", "the click is not told as an instruction");
        CheckAnotherOwnersTooltipKept(function()
            frame:OnLeave();
        end, "leaving took down or narrowed another owner's tooltip");
        frame:OnEnter();
        frame:OnLeave();
        check(not GameTooltip.shown, "leaving left the tooltip up");
    end);

    --- A name and a number of the places list as its template lays it out.
    local function UsageRowFrame(truncated)
        local writes = {};
        local frame = Mixin({
            Name = { SetText = function(self, text) self.text = text; writes[#writes + 1] = { "Name", text }; end,
                GetText = function(self) return self.text; end, IsTruncated = function() return truncated; end },
            Count = { SetText = function(_, text) writes[#writes + 1] = { "Count", text }; end },
            FrameHighlight = { SetAlpha = function(self, alpha) self.alpha = alpha; end },
        }, DebindUISwitchUsageRowMixin);
        return frame, writes;
    end

    test("a tally or expression row takes no hover light, since it takes no click", function()
        local frame = UsageRowFrame();
        frame:OnLoad();
        check(frame.FrameHighlight.alpha == 0, "the bar still lights under the cursor");
    end);

    local function Tally(extra)
        local row = { kind = "count", label = "Oreo", colorKey = "MAGE", actions = 3, exprs = 1, reach = false };
        for key, value in pairs(extra or {}) do
            row[key] = value;
        end
        return row;
    end

    test("a tally row says the owner in the colour of its class and the sum of its two counts, and writes nothing for the same again", function()
        local frame, writes = UsageRowFrame();
        frame:Apply(Tally());
        check(writes[1][2] == GetClassColorObj("MAGE"):WrapTextInColorCode("Oreo") and writes[2][2] == "4", "the row reads " .. tostring(writes[1][2]) .. " / " .. tostring(writes[2][2]));
        frame:Apply(Tally());
        check(#writes == 2, "the same row wrote again");
        frame:Apply(Tally({ colorKey = "account", label = "General" }));
        check(writes[3][2] == DebindUI.ActionText.ACCOUNT_COLOR:WrapTextInColorCode("General"), "the account-wide row: " .. tostring(writes[3][2]));
        local noClass = Tally({ label = "Player-1-X" });
        noClass.colorKey = nil;
        frame:Apply(noClass);
        check(writes[4][2] == HIGHLIGHT_FONT_COLOR:WrapTextInColorCode("Player-1-X"), "an owner of no class: " .. tostring(writes[4][2]));
    end);

    test("an expression row says the switch and its layer in grey and no number", function()
        local frame, writes = UsageRowFrame();
        frame:Apply({ kind = "expr", label = "$b", layerID = 1 });
        local label = DebindUI.LayerNames.LayerLabel(DebindUI.Overview.Tabs(1));
        check(writes[1][2] == "$b  " .. GRAY_FONT_COLOR:WrapTextInColorCode(label) and writes[2][2] == "", "the row reads " .. tostring(writes[1][2]) .. " / " .. tostring(writes[2][2]));
    end);

    test("the tooltip of a tally row tells the realm, the level, the two counts and whether it can be opened from here", function()
        local L = DebindPrivate.L;
        local frame = UsageRowFrame();
        frame:Apply(Tally({ identity = { realm = "Realm", level = 60 }, reach = true }));
        frame:OnEnter();
        check(Texts(GameTooltip.lines) == table.concat({ frame.Name.text, "Realm", LEVEL .. "\t60", L["SWITCH_USAGE_ACTIONS"] .. "\t3",
            L["SWITCH_USAGE_EXPRS"] .. "\t1", "", L["SWITCH_USAGE_OPENABLE"] }, "\n"), "the tooltip says:\n" .. Texts(GameTooltip.lines));
        frame:Apply(Tally({ reach = false }));
        check(GameTooltip.lines[#GameTooltip.lines].text == L["SWITCH_USAGE_LOG_IN"], "the last line of one that needs a login: " .. Texts(GameTooltip.lines));
        check(#GameTooltip.lines == 5, "a character with no entry has lines for the realm or the level: " .. Texts(GameTooltip.lines));
        frame:OnLeave();
        check(not GameTooltip.shown, "leaving left the tooltip up");
        local partial = UsageRowFrame();
        partial:Apply(Tally({ identity = { level = 5 } }));
        partial:OnEnter();
        check(GameTooltip.lines[2].text == LEVEL .. "\t5", "an entry with no realm: " .. Texts(GameTooltip.lines));
        partial:OnLeave();
    end);

    test("an expression row has a tooltip only where the column cut its name off", function()
        local fits = UsageRowFrame(false);
        fits:Apply({ kind = "expr", label = "$b", layerID = 1 });
        fits:OnEnter();
        check(not GameTooltip.shown, "a name that fits has a tooltip");
        local cut = UsageRowFrame(true);
        cut:Apply({ kind = "expr", label = "$b", layerID = 1 });
        cut:OnEnter();
        check(GameTooltip.shown and #GameTooltip.lines == 1 and GameTooltip.lines[1].text == cut.Name.text, "the cut name's tooltip: " .. Texts(GameTooltip.lines));
        cut:OnLeave();
    end);

    test("the heading of a group takes no mouse and no fold, is white either way, and writes its name once", function()
        local writes, colors, mouse = {}, {}, nil;
        local texture = { SetDesaturated = function() end, SetAlpha = function() end };
        local frame = Mixin({
            GetNormalTexture = function() return texture; end,
            GetHighlightTexture = function() return texture; end,
            ButtonText = { points = {}, SetPoint = function(self, ...) self.points[#self.points + 1] = { ... }; end },
            CollapseButton = { Hide = function(self) self.hidden = true; end },
            SetTitleColor = function(_, useHighlight, color) colors[useHighlight] = color; end,
            SetHeaderText = function(_, text) writes[#writes + 1] = text; end,
            EnableMouse = function(_, on) mouse = on; end,
        }, DebindUISwitchGroupHeaderMixin);
        frame:OnLoad();
        check(mouse == false and frame.CollapseButton.hidden, "the heading takes the mouse or shows a fold");
        check(#frame.ButtonText.points == 1 and frame.ButtonText.points[1][1] == "RIGHT", "the title is not brought over the fold's place, as the key list's is");
        check(colors[false] == HIGHLIGHT_FONT_COLOR and colors[true] == HIGHLIGHT_FONT_COLOR, "the title is not white both ways");
        frame:Apply({ label = "Pending" });
        frame:Apply({ label = "Pending" });
        check(#writes == 1 and writes[1] == "Pending", "writes: " .. table.concat(writes, ", "));
    end);

    --- A row of the switch list with the parts its Apply and its tooltip reach, given a summary to ask for.
    local function SwitchRowWithSummary(summaryOf)
        local noop = { SetText = function() end, SetShown = function() end, SetPoint = function() end, SetEnabled = function() end };
        local frame = Mixin({ Name = noop, Status = noop, SelectedHighlight = noop, Toggle = noop }, DebindUISwitchRowMixin);
        frame:Apply({ name = "$a", mode = DebindPrivate.Constants.SWITCH_MODES.EXPR, on = false, picked = false, summary = summaryOf });
        return frame;
    end

    test("the tooltip of a switch row names the switch, its expression and a switch the expression names that nothing defines", function()
        local Constants = DebindPrivate.Constants;
        local L = DebindPrivate.L;
        local frame = SwitchRowWithSummary(function()
            return { name = "$a", expr = "[$gone]", undefined = "$gone", unused = true };
        end);
        frame:OnEnter();
        local lines = GameTooltip.lines;
        check(lines[1].text == "$a" and lines[2].text == "[$gone]", "the first lines: " .. Texts(lines));
        check(lines[3].kind == "colored" and lines[3].color == DebindUI.ActionText.IssueColor(Constants.BINDING_ISSUE_UNDEFINED_SWITCH)
            and lines[3].text == DebindUI.ActionText.IssueSentence(Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "$gone"), "the issue line: " .. tostring(lines[3].text));
        check(lines[#lines].text == L["SWITCH_USAGE_EMPTY"], "a switch nothing uses does not say so: " .. Texts(lines));
        frame:OnLeave();
        check(not GameTooltip.shown, "leaving left the tooltip up");
    end);

    test("the tooltip of a switch row tells the counts and the account's rows indented under the heading for them", function()
        local L = DebindPrivate.L;
        local frame = SwitchRowWithSummary(function()
            return { name = "$a", here = 2, exprs = 1, pending = 0, account = {
                { label = "General", colorKey = "account", actions = 2, exprs = 1 },
                { label = "Oreo", colorKey = "MAGE", actions = 4, exprs = 0 },
            } };
        end);
        frame:OnEnter();
        local indent = "   ";
        check(Texts(GameTooltip.lines) == table.concat({ "$a", "", L["SWITCH_USAGE_HERE"] .. "\t2", L["SWITCH_USAGE_EXPRS"] .. "\t1",
            L["SWITCH_USAGE_PENDING"] .. "\t0", "", L["SWITCH_USAGE_ACCOUNT"],
            indent .. DebindUI.ActionText.ACCOUNT_COLOR:WrapTextInColorCode("General") .. "\t3",
            indent .. GetClassColorObj("MAGE"):WrapTextInColorCode("Oreo") .. "\t4" }, "\n"), "the tooltip says:\n" .. Texts(GameTooltip.lines));
        frame:OnLeave();
    end);

    test("a switch row given another usage under the cursor tells it again, a row elsewhere does not, and a switch gone takes the tooltip down", function()
        local summary = { name = "$a", unused = true };
        local frame = SwitchRowWithSummary(function() return summary; end);
        frame:OnEnter();
        check(GameTooltip.lines[#GameTooltip.lines].text == DebindPrivate.L["SWITCH_USAGE_EMPTY"], "the premise");
        summary = { name = "$a", here = 1, exprs = 0, pending = 0, account = {} };
        local noop = { SetText = function() end, SetShown = function() end, SetPoint = function() end, SetEnabled = function() end };
        local other = Mixin({ Name = noop, Status = noop, SelectedHighlight = noop, Toggle = noop }, DebindUISwitchRowMixin);
        other:Apply({ name = "$b", mode = DebindPrivate.Constants.SWITCH_MODES.EXPR, on = false, picked = false, summary = function() return summary; end });
        check(GameTooltip.lines[#GameTooltip.lines].text == DebindPrivate.L["SWITCH_USAGE_EMPTY"], "a row the cursor is not on wrote the tooltip");
        frame:Apply({ name = "$a", mode = DebindPrivate.Constants.SWITCH_MODES.EXPR, on = false, picked = false, summary = function() return summary; end });
        check(GameTooltip.lines[3].text == DebindPrivate.L["SWITCH_USAGE_HERE"] .. "\t1", "the row under the cursor did not tell it again: " .. Texts(GameTooltip.lines));
        summary = nil;
        frame:Apply({ name = "$a", mode = DebindPrivate.Constants.SWITCH_MODES.EXPR, on = false, picked = false, summary = function() return summary; end });
        check(not GameTooltip.shown, "a switch the data lost left its tooltip up");
    end);

    ---------------------------------------------------------------------------
    -- The key list's heading
    ---------------------------------------------------------------------------

    local function HeaderFrame()
        local writes, colors = {}, {};
        local texture = { SetDesaturated = function() end, SetAlpha = function() end };
        local icon = {
            SetSize = function() end, ClearAllPoints = function() end, SetPoint = function() end,
            SetTexture = function(self, file) self.file = file; end, SetAtlas = function(self, atlas) self.atlas = atlas; end,
            SetDesaturated = function() end, SetVertexColor = function() end,
        };
        local mark = Mixin({ kind = "groupIssue", Icon = icon, SetSize = function() end,
            IsMouseMotionFocus = function(self) return self.cursor == true and self.shown ~= false; end,
            SetShown = function(self, shown) self.shown = shown; end }, DebindUIRowMarkMixin);
        mark:OnLoad();
        local frame = Mixin({
            IssueMark = mark,
            IsMouseMotionFocus = function(self) return self.cursor == true; end,
            GetNormalTexture = function() return texture; end,
            GetHighlightTexture = function() return texture; end,
            CollapseButton = { Hide = function(self) self.hidden = true; end },
            ButtonText = { points = {}, SetPoint = function(self, ...) self.points[#self.points + 1] = { ... }; end },
            SetTitleColor = function(_, useHighlight, color) colors[useHighlight] = color; end,
            SetHeaderText = function(_, text) writes[#writes + 1] = text; end,
        }, DebindUIKeyHeaderMixin);
        mark.GetParent = function() return frame; end;
        return frame, writes, colors;
    end

    test("a key heading writes its label, and nothing when given the same again", function()
        local frame, writes = HeaderFrame();
        frame:Apply({ label = "F1" });
        frame:Apply({ label = "F1" });
        check(#writes == 1 and writes[1] == "F1", "writes: " .. table.concat(writes, ", "));
        frame:Apply({ label = "SHIFT-F1" });
        check(#writes == 2 and writes[2] == "SHIFT-F1", "writes: " .. table.concat(writes, ", "));
    end);

    -- SetHeaderText colours the title by whether the cursor is on the heading as it writes, grey when it
    -- is not (ListTemplates.lua), and nothing folds yet. The title is anchored to the fold button
    -- (ListTemplates.xml), so hiding the button alone leaves it short.
    test("a key heading's title is white either way, and reaches over the fold button it does not show", function()
        local frame, _, colors = HeaderFrame();
        frame:OnLoad();
        check(HIGHLIGHT_FONT_COLOR and colors[false] == HIGHLIGHT_FONT_COLOR and colors[true] == HIGHLIGHT_FONT_COLOR,
            "the title is not white both ways");
        check(frame.CollapseButton.hidden, "the fold button shows");
        -- The fold button stands at RIGHT -6 and is 20 wide, so the title reaches over its place only
        -- right of -26, and stays inside the heading at 0 or left of it.
        local points = frame.ButtonText.points;
        local x = #points == 1 and points[1][1] == "RIGHT" and points[1][2];
        check(type(x) == "number" and x > -26 and x <= 0,
            "the title's right edge is not over the fold button's place inside the heading: " .. tostring(x));
    end);

    test("an arrival's heading is drawn blue, and drawn again when only that moves", function()
        local frame, writes = HeaderFrame();
        frame:Apply({ label = "F1", arrival = false });
        frame:Apply({ label = "F1", arrival = true });
        check(#writes == 2, "writes: " .. table.concat(writes, ", "));
        check(writes[1] == "F1", "the reader's own heading reads " .. writes[1]);
        check(writes[2] == BRIGHTBLUE_FONT_COLOR:WrapTextInColorCode("F1"), "the arrival's heading reads " .. writes[2]);
    end);

    test("a heading is grey for a key left to the game and for the pile, blue for an arrival over either, and drawn again when only that moves", function()
        local frame, writes = HeaderFrame();
        frame:Apply({ label = "F1" });
        frame:Apply({ label = "F1", leftToGame = true });
        frame:Apply({ label = "F1", leftToGame = true });
        check(#writes == 2 and writes[2] == INACTIVE_COLOR:WrapTextInColorCode("F1"), "a key left to the game: " .. table.concat(writes, ", "));
        frame:Apply({ label = "None", pile = true });
        check(writes[3] == INACTIVE_COLOR:WrapTextInColorCode("None"), "the pile: " .. tostring(writes[3]));
        frame:Apply({ label = "None", pile = true, arrival = true });
        check(writes[4] == BRIGHTBLUE_FONT_COLOR:WrapTextInColorCode("None"), "an arrival over grey: " .. tostring(writes[4]));
        frame:Apply({ label = "None" });
        check(#writes == 5 and writes[5] == "None", "back to plain: " .. table.concat(writes, ", "));
    end);

    test("a heading shows the issue mark with the issue picture of the rows, and its tooltip is the group's", function()
        local frame = HeaderFrame();
        local mark = frame.IssueMark;
        check(mark.Icon.atlas == "icons_16x16_important", "the mark is another picture than the row's issue mark: " .. tostring(mark.Icon.atlas));
        frame:Apply({ label = "F1" });
        check(mark.shown == false, "a heading with no problem shows the mark");
        local view = { label = "F1", issue = true };
        frame:Apply(view);
        check(mark.shown == true and mark.action == view, "a heading with a problem does not show the mark");
        mark:OnEnter();
        local texts = {};
        for i, line in ipairs(GameTooltip.lines) do
            texts[i] = line.text or "";
        end
        check(texts[1] == DebindPrivate.L["ORDER_FLAG_ISSUE"] and texts[2] == DebindPrivate.L["MARK_TOOLTIP_GROUP_ISSUE_DESC"]
            and texts[4] == DebindPrivate.L["MARK_TOOLTIP_GROUP_ISSUE_INSTRUCTION"], "the mark's tooltip: " .. table.concat(texts, " | "));
        frame:Apply({ label = "F1" });
        check(mark.shown == false, "the mark stayed after the problem went");
    end);

    --- A mark owns the one tooltip frame while the cursor is on it, and the host's minimum width is still on
    --- it. Leaving the mark, or the mark being hidden under the cursor, puts the width back and shows the
    --- host's tooltip again where the cursor is still on the host.
    test("a mark's tooltip comes down with the width put back, and the host's is shown again where the cursor is on it", function()
        -- Leaving the mark moves the cursor, so the host has the focus by then. Hiding the mark does not move
        -- it, and nothing says the host has the focus right after: the case is the host answering false while
        -- the mark is the one that had it.
        for _, case in ipairs({
            { "the cursor leaves the mark", function(mark, frame)
                frame.cursor, mark.cursor = true, false;
                mark:OnLeave();
            end },
            { "the mark is hidden under the cursor", function(mark, frame)
                frame.cursor, mark.cursor = false, true;
                frame:Apply({ label = "F1" });
            end },
        }) do
            local frame = HeaderFrame();
            local mark = frame.IssueMark;
            frame:Apply({ label = "F1", issue = true });
            local given = 0;
            frame.ShowTooltip = function() given = given + 1; end;
            GameTooltip:SetMinimumWidth(140, true);
            mark:OnEnter();
            case[2](mark, frame);
            check(not GameTooltip.shown and GameTooltip.minimumWidth == 0, case[1] .. ": the width stayed on the tooltip");
            check(given == 1, case[1] .. ": the heading's tooltip was shown " .. given .. " times");
            GameTooltip:Hide();
        end
        local frame = HeaderFrame();
        frame.ShowTooltip = function() error("shown with the cursor elsewhere"); end;
        frame:Apply({ label = "F1", issue = true });
        frame.IssueMark:OnEnter();
        frame.IssueMark:OnLeave();
        -- The mark takes the mouse for the heading, so the cursor on the mark alone is still the heading's.
        frame.IssueMark.cursor = true;
        check(frame:HasCursor(), "the cursor on the heading's mark is not the heading's");
        frame.IssueMark.cursor = false;
        check(not frame:HasCursor(), "a heading with the cursor elsewhere has it");
    end);

    test("a row's mark finds its row above the marks' layout frame", function()
        local row, layout = { ShowTooltip = function() end }, {};
        layout.GetParent = function() return row; end;
        row.GetParent = function() return nil; end;
        local shown = 0;
        row.HasCursor = function() return true; end;
        row.ShowTooltip = function() shown = shown + 1; end;
        local mark = Mixin({ kind = "issue", action = {}, GetParent = function() return layout; end }, DebindUIRowMarkMixin);
        GameTooltip:SetOwner(mark, "ANCHOR_RIGHT");
        mark:OnLeave();
        check(shown == 1, "the row's tooltip was not given back: " .. shown);
        GameTooltip:Hide();
    end);

    test("a heading takes its tooltip down as the cursor leaves it, width included, and not another owner's", function()
        local frame = HeaderFrame();
        GameTooltip:SetOwner({}, "ANCHOR_LEFT");
        GameTooltip:SetMinimumWidth(140, true);
        GameTooltip:Show();
        frame:OnLeave();
        check(GameTooltip.shown, "the leave took another owner's tooltip down");
        GameTooltip:SetOwner(frame, "ANCHOR_LEFT");
        frame:OnLeave();
        check(not GameTooltip.shown and GameTooltip.minimumWidth == 0, "the heading's tooltip stayed up or kept its width");
    end);

    test("a heading under the cursor writes its tooltip again when it is applied, and one the cursor is not on does not", function()
        local frame = HeaderFrame();
        frame.tooltipAnchor = "ANCHOR_LEFT";
        local view = { label = "F1", key = "F1", GroupActions = function() return {}; end };
        frame:Apply(view);
        check(not GameTooltip.shown or not GameTooltip:IsOwned(frame), "a heading the cursor is not on wrote the tooltip");
        local calls = 0;
        local real = DebindUI.ActionTooltip.ShowHeader;
        DebindUI.ActionTooltip.ShowHeader = function(owner, anchor, shown)
            calls = calls + 1;
            check(owner == frame and anchor == "ANCHOR_LEFT" and shown == view, "ShowHeader was given another heading");
        end;
        GameTooltip:SetOwner(frame, "ANCHOR_LEFT");
        frame:Apply(view);
        DebindUI.ActionTooltip.ShowHeader = real;
        GameTooltip:Hide();
        check(calls == 1, "the heading under the cursor wrote the tooltip " .. calls .. " times");
    end);

    ---------------------------------------------------------------------------
    -- The menu a request opens
    ---------------------------------------------------------------------------

    --- A binder that records the menus it is asked to open: the frame, the request and the list.
    local function MenuBound()
        local opened = {};
        local box, binder = Bound(nil, function(frame, request, list)
            opened[#opened + 1] = { frame = frame, request = request, list = list };
        end);
        return box, binder, opened;
    end

    local function AskingFor(built, request)
        return { built = built, Row = Row, menuRequest = request };
    end

    test("a request opens the menu on the pressed row's frame, once", function()
        local a = Actions(3);
        local box, binder, opened = MenuBound();
        local built = ItemList.Items(nil, a);
        local request = { list = "layerList", kind = "item", key = a[2] };
        binder:Apply(AskingFor(built, request));
        check(#opened == 1, "menus opened: " .. #opened);
        check(opened[1].frame == box:FrameOf(built.itemData[a[2]]), "not on the pressed row's frame");
        check(opened[1].request == request and opened[1].list.built == built, "the request or the list is not handed on");
        binder:Apply(AskingFor(built, request));
        check(#opened == 1, "the same request opened a menu again");
    end);

    test("a new request table is a new right click, on the same row too", function()
        local a = Actions(2);
        local _, binder, opened = MenuBound();
        local built = ItemList.Items(nil, a);
        binder:Apply(AskingFor(built, { list = "layerList", kind = "item", key = a[1] }));
        binder:Apply(AskingFor(built, nil));
        binder:Apply(AskingFor(built, { list = "layerList", kind = "item", key = a[1] }));
        check(#opened == 2, "menus opened: " .. #opened);
    end);

    test("a request for a row the build does not hold opens no menu and is not asked again", function()
        local a = Actions(2);
        local _, binder, opened = MenuBound();
        local built = ItemList.Items(nil, { a[1] });
        local request = { list = "layerList", kind = "item", key = a[2] };
        binder:Apply(AskingFor(built, request));
        binder:Apply(AskingFor(ItemList.Items(built, a), request));
        check(#opened == 0, "a menu opened for a row that was not there");
    end);

    test("a request for a row scrolled out of the box opens no menu", function()
        local a = Actions(3);
        local opened = 0;
        local _, binder = Bound(1, function()
            opened = opened + 1;
        end);
        local built = ItemList.Items(nil, a);
        binder:Apply(AskingFor(built, { list = "layerList", kind = "item", key = a[3] }));
        check(opened == 0, "a menu opened without a frame to stand on");
    end);

    test("a request reaching a binder with no menu is an error", function()
        local a = Actions(1);
        local _, binder = Bound();
        local ok, err = pcall(binder.Apply, binder, AskingFor(ItemList.Items(nil, a), { list = "layerList", kind = "item", key = a[1] }));
        check(not ok and tostring(err):find("opens none", 1, true), "no error: " .. tostring(err));
    end);

    test("a heading's request is looked up among the headings only", function()
        local a = Actions(2);
        local _, binder, opened = MenuBound();
        local built = ItemList.Items(nil, a);
        binder:Apply(AskingFor(built, { list = "keyList", kind = "header", key = a[1] }));
        check(#opened == 0, "a heading that is gone opened the menu of the item that shares its key");
    end);

    test("a heading's request opens on the heading's frame", function()
        local a = Actions(2);
        local box, binder, opened = MenuBound();
        local built = ItemList.Build(nil, { { id = "G", items = a, info = {} } });
        local list = AskingFor(built, { list = "keyList", kind = "header", key = "G" });
        list.Row = function() return {}; end;
        binder:Apply(list);
        check(#opened == 1 and opened[1].frame == box:FrameOf(built.headerData.G), "not on the heading's frame");
    end);

    ---------------------------------------------------------------------------
    -- The row a reveal request asks to be shown
    ---------------------------------------------------------------------------

    local function Revealing(built, request)
        return { built = built, Row = Row, reveal = request };
    end

    test("a reveal request scrolls the box to the row, nearest, once", function()
        local a = Actions(3);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        local request = { key = a[2] };
        binder:Apply(Revealing(built, request));
        check(#box.scrolls == 1, "scrolls: " .. #box.scrolls);
        check(box.scrolls[1].elementData == built.itemData[a[2]], "not to the row");
        check(box.scrolls[1].alignment == ScrollBoxConstants.AlignNearest, "the row is not brought in as near as it goes");
        binder:Apply(Revealing(built, request));
        check(#box.scrolls == 1, "the same request scrolled again");
    end);

    -- A narrowing or another order is a list read from the top (scrollKey); a list that does not name one
    -- keeps its place.
    test("a list is scrolled to its top when its scrollKey moves, and only then", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        local function Keyed(key)
            return { built = built, Row = Row, scrollKey = key };
        end
        binder:Apply(Keyed("a"));
        check(box.toBegin == 1, "the first draw of a list with a key: " .. box.toBegin);
        binder:Apply(Keyed("a"));
        check(box.toBegin == 1, "scrolled with the key where it was");
        binder:Apply(Keyed("b"));
        check(box.toBegin == 2, "not scrolled when the key moved");
        binder:Apply(List(built));
        binder:Apply(List(built));
        check(box.toBegin == 3, "a list with no key was scrolled again");
    end);

    test("a reveal wins over the scroll to the top", function()
        local a = Actions(3);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        binder:Apply({ built = built, Row = Row, scrollKey = "a", reveal = { key = a[3] } });
        check(#box.scrolls == 1 and box.toBegin == 1, "the order of the two: the reveal comes after the top");
    end);

    test("a new request table is a new ask, for the same row too", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        binder:Apply(Revealing(built, { key = a[1] }));
        binder:Apply(Revealing(built, nil));
        binder:Apply(Revealing(built, { key = a[1] }));
        check(#box.scrolls == 2, "scrolls: " .. #box.scrolls);
    end);

    -- A row new in the build is in the provider only once the build has been synced to it.
    test("a request for a row that is new in the build scrolls to it once it is in the box", function()
        local a = Actions(3);
        local box, binder = Bound();
        local built = ItemList.Items(nil, { a[1], a[2] });
        binder:Apply(List(built));
        built = ItemList.Items(built, a);
        binder:Apply(Revealing(built, { key = a[3] }));
        check(#box.scrolls == 1 and box.scrolls[1].index == 3, "the row was not in the box when the scroll was asked");
    end);

    test("a request for a row scrolled out of the box scrolls to it", function()
        local a = Actions(3);
        local box, binder = Bound(1);
        local built = ItemList.Items(nil, a);
        binder:Apply(Revealing(built, { key = a[3] }));
        check(#box.scrolls == 1 and box.scrolls[1].elementData == built.itemData[a[3]], "no scroll to a row off screen");
    end);

    -- The request stands in the model through a layer change, whose build lacks the row and then has it
    -- again when the reader comes back.
    test("a handled request is not asked again when the build loses the row and gets it back", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, a);
        local request = { key = a[2] };
        binder:Apply(Revealing(built, request));
        local other = ItemList.Items(built, { a[1] });
        binder:Apply(Revealing(other, request));
        binder:Apply(Revealing(ItemList.Items(other, a), request));
        check(#box.scrolls == 1, "scrolls: " .. #box.scrolls);
    end);

    test("a request for a row the build does not hold scrolls nowhere and is not asked again", function()
        local a = Actions(2);
        local box, binder = Bound();
        local built = ItemList.Items(nil, { a[1] });
        local request = { key = a[2] };
        binder:Apply(Revealing(built, request));
        binder:Apply(Revealing(ItemList.Items(built, a), request));
        check(#box.scrolls == 0, "a scroll was asked for a row that was not there");
    end);

    ---------------------------------------------------------------------------
    -- The layer row's two lines (LayerRow.xml), on top of the action row's Apply
    ---------------------------------------------------------------------------

    --- A layer row whose children keep what they were last given, and `writes`, how many times any of
    --- them was written.
    local function LayerRowFrame()
        local writes = { n = 0 };
        local function Text()
            local text = { width = 0 };
            function text:SetText(value)
                writes.n = writes.n + 1;
                self.text = value;
                self.width = #value;
            end
            function text:GetStringWidth() return self.width; end
            return text;
        end
        local function Shown(self, shown)
            writes.n = writes.n + 1;
            self.shown = shown;
        end
        -- A mark as RowMarks stands it: the mixin over an icon that keeps what it was given.
        local function Mark(kind)
            local icon = {};
            function icon:SetSize() end
            function icon:ClearAllPoints() end
            function icon:SetPoint() end
            function icon:SetTexture(file) self.file = file; end
            function icon:SetAtlas(atlas) self.atlas = atlas; end
            function icon:SetDesaturated(desaturated)
                writes.n = writes.n + 1;
                self.desaturated = desaturated;
            end
            function icon:SetVertexColor(r) writes.n = writes.n + 1; self.red = r; end
            local mark = Mixin({ kind = kind, Icon = icon, SetSize = function() end, SetShown = Shown }, DebindUIRowMarkMixin);
            mark:OnLoad();
            return mark;
        end
        local marks = { Hover = Mark("hover"), Conditional = Mark("conditional"), Issue = Mark("issue") };
        marks.layouts = 0;
        function marks:Layout() self.layouts = self.layouts + 1; end
        local frame = Mixin({
            Marks = marks,
            Name = Text(),
            Icon = { SetTexture = function() end, SetAtlas = function() end },
            SelectedHighlight = { SetShown = function() end },
            BindingText = Text(),
            InfoText = Text(),
            NewDot = { SetShown = Shown },
            KeyWarning = {
                SetShown = Shown,
                ClearAllPoints = function(self) self.point = nil; end,
                SetPoint = function(self, ...) self.point = { ... }; end,
            },
        }, DebindUIActionRowMixin, DebindUILayerRowMixin);
        -- What the bind mode asks of the client: where the cursor is, which clicks and which inputs the row takes.
        function frame:IsMouseMotionFocus() return self.cursor == true; end
        function frame:RegisterForClicks(...) self.clicks = { ... }; end
        function frame:EnableKeyboard(on) self.keyboardEnabled = on; end
        function frame:EnableMouseWheel(on) self.wheelEnabled = on; end
        function marks:GetParent() return frame; end
        for _, mark in pairs({ marks.Hover, marks.Conditional, marks.Issue }) do
            function mark:GetParent() return marks; end
            function mark:IsMouseMotionFocus() return self.cursor == true and self.shown ~= false; end
        end
        function frame:CreateTexture()
            local texture = { SetPoint = function() end, SetDrawLayer = function() end };
            function texture:SetAtlas(atlas, useAtlasSize)
                writes.n = writes.n + 1;
                self.atlas, self.useAtlasSize = atlas, useAtlasSize;
            end
            texture.SetShown = Shown;
            self.created = (self.created or 0) + 1;
            return texture;
        end
        return frame, writes;
    end

    local function LayerRowOfCopy(copy, extra)
        local row = { name = "x", icon = 134400, action = copy, offSpec = false, inactive = false, arrival = false,
            keyText = copy.key };
        for k, v in pairs(extra or {}) do
            row[k] = v;
        end
        return row;
    end

    -- The action row's name carries the one thing nothing else in the row does: whether the action runs.
    -- An arrival is not running either, and its colour wins, so that "no key" and "not taken yet" differ.
    test("a row's name is blue for an arrival and grey for an action that does not run, in either list", function()
        local general = TwoCopies();
        for _, case in ipairs({ { "layer", LayerRowFrame }, { "key", RowFrame } }) do
            local frame = case[2]();
            local function NameOf(extra)
                local row = LayerRowOfCopy(general, extra);
                frame:Apply(row);
                return frame.Name.text;
            end
            check(NameOf({}) == "x", case[1] .. " list: a live name was coloured");
            check(NameOf({ inactive = true }) == INACTIVE_COLOR:WrapTextInColorCode("x"), case[1] .. " list: an inactive name is not grey");
            check(NameOf({ inactive = true, arrival = true }) == DebindUI.ActionText.IMPORTED_FONT_COLOR:WrapTextInColorCode("x"),
                case[1] .. " list: an arrival's name is not blue");
        end
    end);

    test("a layer row writes the key in the colour of what is true of it, and a problem beside it", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        frame:Apply(LayerRowOfCopy(general, { keyText = "F1" }));
        check(frame.BindingText.text == "F1" and frame.KeyWarning.shown == false, "a live key: " .. tostring(frame.BindingText.text));
        frame:Apply(LayerRowOfCopy(general, { keyText = "F1", inactive = true }));
        check(frame.BindingText.text == INACTIVE_COLOR:WrapTextInColorCode("F1"), "an inactive key: " .. tostring(frame.BindingText.text));
        local code = DebindPrivate.Constants.BINDING_ISSUE_KEY_RULED_OUT;
        frame:Apply(LayerRowOfCopy(general, { keyText = "F1", keyIssue = code }));
        check(frame.BindingText.text == ORANGE_FONT_COLOR:WrapTextInColorCode("F1"), "a key with a problem: " .. tostring(frame.BindingText.text));
        check(frame.KeyWarning.shown == true and frame.KeyWarning.point[1] == "LEFT" and frame.KeyWarning.point[2] == frame.BindingText
            and frame.KeyWarning.point[3] == "LEFT" and frame.KeyWarning.point[4] == #frame.BindingText.text + 4,
            "the warning is not right behind the key");
        frame:Apply(LayerRowOfCopy(general, { keyText = "SHIFT-F10", keyIssue = code }));
        check(frame.KeyWarning.point[4] == #frame.BindingText.text + 4, "the warning stayed where the shorter key ended");
        local keyless = LayerRowOfCopy(general, { inactive = true });
        keyless.keyText = nil;
        frame:Apply(keyless);
        check(frame.BindingText.text == "" and frame.KeyWarning.shown == false, "no key: " .. tostring(frame.BindingText.text));
    end);

    test("a layer row writes a key the bind mode holds in green, over the grey of an action with no key", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local green = DebindUI.ActionText.PENDING_FONT_COLOR;
        frame:Apply(LayerRowOfCopy(general, { keyText = "F5", pending = true, inactive = true }));
        check(frame.BindingText.text == green:WrapTextInColorCode("F5"), "a held key: " .. tostring(frame.BindingText.text));
        frame:Apply(LayerRowOfCopy(general, { keyText = "F5", inactive = true }));
        check(frame.BindingText.text == INACTIVE_COLOR:WrapTextInColorCode("F5"), "the held key's colour stayed after the mode let go");
    end);

    test("a layer row takes every button and the wheel while the mode is on, and the keyboard only with the cursor on it", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local function Binding(on) return LayerRowOfCopy(general, { binding = on }); end
        frame:Apply(Binding(false));
        check(frame.clicks[1] == "LeftButtonUp" and frame.clicks[2] == "RightButtonUp" and frame.clicks[3] == nil,
            "the row takes " .. table.concat(frame.clicks, ", ") .. " with the mode off");
        check(frame.wheelEnabled == false and frame.keyboardEnabled == false, "the wheel or the keyboard was on with the mode off");
        frame:Apply(Binding(true));
        check(frame.clicks[1] == "AnyUp" and frame.clicks[2] == nil, "the row takes " .. table.concat(frame.clicks, ", ") .. " with the mode on");
        check(frame.wheelEnabled == true, "the wheel was not the row's");
        check(frame.keyboardEnabled == false, "the keyboard was the row's with the cursor off it");
        -- The cursor was on the row when the mode came on, so no OnEnter came.
        frame.cursor = true;
        frame:Apply(Binding(true));
        check(frame.keyboardEnabled == true, "a row under the cursor did not take the keyboard when the mode came on");
        frame.cursor = false;
        frame:OnLeave();
        check(frame.keyboardEnabled == false, "the keyboard stayed with a row the cursor left");
        frame:OnEnter();
        check(frame.keyboardEnabled == true, "the keyboard did not come with the cursor");
        frame.cursor = false;
        frame.Marks.Hover.shown, frame.Marks.Hover.cursor = true, true;
        frame:OnLeave();
        check(frame.keyboardEnabled == true, "the cursor going onto a mark took the keyboard away from the row");
        frame.cursor = true;
        frame:Apply(Binding(false));
        check(frame.clicks[1] == "LeftButtonUp" and frame.clicks[3] == nil and frame.wheelEnabled == false and frame.keyboardEnabled == false,
            "the row kept taking what the mode gave it once the mode was off");
    end);

    test("a row in the mode hands the key of every input to its list, ESC over it as none", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local got = {};
        frame.onKey = function(action, key)
            got[#got + 1] = { action = action, key = key };
        end;
        frame:Apply(LayerRowOfCopy(general, { binding = true }));
        local function Last() return got[#got]; end
        shim.withModifiers({ SHIFT = true }, function() frame:OnKeyDown("F5"); end);
        check(#got == 1 and Last().action == general and Last().key == "SHIFT-F5", "a key read as " .. tostring(Last() and Last().key));
        shim.withModifiers({ ALT = true, CTRL = true }, function() frame:OnClick("LeftButton"); end);
        check(Last().key == "ALT-CTRL-BUTTON1", "the left button read as " .. tostring(Last().key));
        frame:OnClick("MiddleButton");
        check(Last().key == "BUTTON3", "the middle button read as " .. tostring(Last().key));
        frame:OnClick("Button4");
        check(Last().key == "BUTTON4", "the fourth button read as " .. tostring(Last().key));
        frame:OnMouseWheel(1);
        check(Last().key == "MOUSEWHEELUP", "the wheel up read as " .. tostring(Last().key));
        frame:OnMouseWheel(-1);
        check(Last().key == "MOUSEWHEELDOWN", "the wheel down read as " .. tostring(Last().key));
        local count = #got;
        frame:OnKeyDown("LSHIFT");
        frame:OnKeyDown("UNKNOWN");
        check(#got == count, "a modifier alone or an unnamed key was handed on");
        frame:OnKeyDown("ESCAPE");
        check(#got == count + 1 and Last().action == general and Last().key == nil, "ESC was read as " .. tostring(Last().key));
    end);

    test("a click on a row with the mode off is a press and no key", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local keys, presses = {}, {};
        frame.onKey = function(_, key) keys[#keys + 1] = key; end;
        frame.onPress = function(_, modifiers) presses[#presses + 1] = modifiers.button; end;
        function frame:GetElementData() return {}; end
        frame:Apply(LayerRowOfCopy(general, {}));
        frame:OnClick("RightButton");
        check(#keys == 0 and presses[1] == "RightButton", "keys " .. #keys .. ", presses " .. #presses);
    end);

    test("a binder refuses an option it has no name for, and a grouped list refuses to be told its spacers", function()
        local box = Viewed(Box(), function() end);
        local ok, err = pcall(DebindUI.ListBinder.New, box, { onpress = function() end });
        check(not ok and tostring(err):find("onpress", 1, true), "a misspelled option was taken: " .. tostring(err));
        ok, err = pcall(DebindUI.ListBinder.NewGrouped, { ScrollBox = Box() }, { header = "H", item = "I" }, { spaceGroups = true });
        check(not ok and tostring(err):find("spaceGroups", 1, true), "spaceGroups was taken by a grouped list: " .. tostring(err));
    end);

    test("a binder gives its rows the way to hand on a key, and finds the row the cursor is on", function()
        local a = Actions(3);
        local binder;
        local box = Viewed(Box(), function() return binder; end);
        local function onKey() end
        binder = DebindUI.ListBinder.New(box, { onPress = function() end, onKey = onKey });
        binder:Apply(List(ItemList.Items(nil, a)));
        check(#box.frames == 3, #box.frames .. " frames");
        for _, frame in ipairs(box.frames) do
            check(frame.onKey == onKey, "a row was not given the way to hand on a key");
            function frame:HasCursor() return self == box.frames[2]; end
        end
        check(binder:CursorFrame() == box.frames[2], "the row under the cursor was not found");
        for _, frame in ipairs(box.frames) do
            function frame:HasCursor() return false; end
        end
        check(binder:CursorFrame() == nil, "a row was found with the cursor on none");
    end);

    test("a layer row names the target of its action, grey when the action does not run", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local aimed = setmetatable({ unit = "player" }, { __index = general });
        local name = DebindUI.ActionText.UNIT_LABELS.player.name;
        frame:Apply(LayerRowOfCopy(aimed));
        check(frame.InfoText.text == "@" .. name, "the target: " .. tostring(frame.InfoText.text));
        frame:Apply(LayerRowOfCopy(aimed, { inactive = true }));
        check(frame.InfoText.text == INACTIVE_COLOR:WrapTextInColorCode("@" .. name), "an inactive target: " .. tostring(frame.InfoText.text));
        frame:Apply(LayerRowOfCopy(general));
        check(frame.InfoText.text == "", "no target: " .. tostring(frame.InfoText.text));
    end);

    test("a layer row shows the new dot of an arrival and nothing of it otherwise", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        frame:Apply(LayerRowOfCopy(general, { arrival = true }));
        check(frame.NewDot.shown == true, "no dot on an arrival");
        frame:Apply(LayerRowOfCopy(general));
        check(frame.NewDot.shown == false, "a dot on a row that came with the profile");
    end);

    test("a layer row stands the marks its row view names and lays them out again only when one moved", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local marks = frame.Marks;
        frame:Apply(LayerRowOfCopy(general, { hover = true, conditional = true }));
        check(marks.Hover.shown == true and marks.Conditional.shown == true and marks.Issue.shown == false, "the marks standing");
        check(marks.Hover.action == general and marks.Issue.action == general, "a mark does not know its action");
        check(marks.layouts == 1, "laid out " .. marks.layouts .. " times");
        frame:Apply(LayerRowOfCopy(general, { hover = true, conditional = true }));
        check(marks.layouts == 1, "laid out again though no mark moved");
        frame:Apply(LayerRowOfCopy(general, { conditional = true, issue = true }));
        check(marks.Hover.shown == false and marks.Conditional.shown == true and marks.Issue.shown == true, "the marks after a change");
        check(marks.layouts == 2, "laid out " .. marks.layouts .. " times after the change");
    end);

    test("a layer row dims the marks of an action that does not run, and gives them back at full colour after", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        local hover = frame.Marks.Hover;
        frame:Apply(LayerRowOfCopy(general, { hover = true, conditional = true, inactive = true }));
        check(hover.Icon.desaturated == true and hover.Icon.red == select(1, INACTIVE_COLOR:GetRGBA()), "an inactive action's mark");
        frame:Apply(LayerRowOfCopy(general, { hover = true, conditional = true }));
        check(hover.Icon.desaturated == false and hover.Icon.red == 1, "the mark of an action that runs again");
    end);

    -- The marks pass the mouse's motion on to the row (Templates.xml), so the row never sees the cursor
    -- leave it for a mark and keeps its highlight, and sees no second enter when the cursor comes back.
    -- The mark's tooltip stood in for the row's, so the row's is given back when the cursor leaves the
    -- mark for the row.
    test("a mark gives the tooltip back to its row when the cursor leaves it for the row, and to nobody off the row", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        frame.tooltipAnchor = "ANCHOR_RIGHT";
        frame:Apply(LayerRowOfCopy(general, { conditional = true }));
        local mark = frame.Marks.Conditional;
        mark:OnEnter();
        check(GameTooltip:IsOwned(mark), "the mark's tooltip is not up");
        frame.cursor = true;
        mark:OnLeave();
        check(GameTooltip.shown and GameTooltip:IsOwned(frame), "the row's tooltip did not come back");
        mark:OnEnter();
        frame.cursor = false;
        mark:OnLeave();
        check(not GameTooltip.shown, "a tooltip stood with the cursor off the row");
    end);

    test("a heading whose mark is hidden under the cursor writes its tooltip once", function()
        local frame = HeaderFrame();
        frame.tooltipAnchor = "ANCHOR_LEFT";
        frame:Apply({ label = "F1", issue = true, GroupActions = function() return {}; end });
        frame.IssueMark:OnEnter();
        frame.IssueMark.cursor = true;
        local shown, real = 0, DebindUI.ActionTooltip.ShowHeader;
        DebindUI.ActionTooltip.ShowHeader = function(...) shown = shown + 1; return real(...); end;
        frame:Apply({ label = "F1", GroupActions = function() return {}; end });
        DebindUI.ActionTooltip.ShowHeader = real;
        GameTooltip:Hide();
        check(shown == 1, "the heading's tooltip was written " .. shown .. " times");
    end);

    test("a row without marks has the cursor where the client says the motion focus is", function()
        for _, focus in ipairs({ true, false }) do
            local row = Mixin({ IsMouseMotionFocus = function() return focus; end }, DebindUIActionRowMixin);
            check(row:HasCursor() == focus, "HasCursor answered " .. tostring(row:HasCursor()) .. " with the motion focus " .. tostring(focus));
        end
    end);

    --- Through the real LayerRow Apply. **The parent chain here is the stand-in's** (LayerRowFrame), not
    --- Templates.xml's: no headless test runs the real XML hierarchy.
    test("a row's mark hidden under the cursor gives the tooltip to the row once, with the cursor elsewhere it leaves none and no width", function()
        local general = TwoCopies();
        for _, onRow in ipairs({ true, false }) do
            local frame = LayerRowFrame();
            frame.tooltipAnchor = "ANCHOR_RIGHT";
            frame:Apply(LayerRowOfCopy(general, { issue = true }));
            local mark = frame.Marks.Issue;
            mark:OnEnter();
            check(GameTooltip:IsOwned(mark), "the mark's tooltip is not up");
            GameTooltip:SetMinimumWidth(140, true);
            -- The hide does not move the cursor: the mark had the focus, and the row may not answer for it yet.
            mark.cursor = onRow;
            frame.cursor = false;
            local shown, real = 0, DebindUI.ActionTooltip.Show;
            DebindUI.ActionTooltip.Show = function(...) shown = shown + 1; return real(...); end;
            frame:Apply(LayerRowOfCopy(general, {}));
            DebindUI.ActionTooltip.Show = real;
            if (onRow) then
                check(shown == 1 and GameTooltip.shown and GameTooltip:IsOwned(frame), "the row's tooltip was written " .. shown .. " times");
            else
                check(shown == 0 and not GameTooltip.shown and GameTooltip.minimumWidth == 0, "a tooltip or its width stayed with the cursor off the row");
            end
            GameTooltip:Hide();
        end
    end);

    test("a mark puts its own tooltip up where the cursor is on it and takes it down after", function()
        local general = TwoCopies();
        local frame = LayerRowFrame();
        frame:Apply(LayerRowOfCopy(general, { hover = true, conditional = true, issue = true }));
        local ActionTooltip = DebindUI.ActionTooltip;
        for _, case in ipairs({
            { frame.Marks.Hover, ActionTooltip.HoverCastLines },
            { frame.Marks.Conditional, ActionTooltip.ConditionalLines },
            { frame.Marks.Issue, ActionTooltip.IssueLines },
        }) do
            local mark, Lines = case[1], case[2];
            mark:OnEnter();
            check(GameTooltip.shown and GameTooltip:IsOwned(mark) and GameTooltip.anchor == "ANCHOR_RIGHT", mark.kind .. ": the tooltip is not up for the mark");
            check(Texts(GameTooltip.lines) == Texts(Lines(general)), mark.kind .. ": the tooltip says:\n" .. Texts(GameTooltip.lines));
            mark:OnLeave();
            check(not GameTooltip.shown, mark.kind .. ": the tooltip stayed up");
        end
    end);

    test("a mark applied while it owns the tooltip writes it again, and a mark taken down lets it go", function()
        local general, arcane = TwoCopies();
        local frame = LayerRowFrame();
        frame:Apply(LayerRowOfCopy(general, { conditional = true }));
        frame.Marks.Conditional:OnEnter();
        frame:Apply(LayerRowOfCopy(arcane, { conditional = true }));
        check(frame.Marks.Conditional.action == arcane and GameTooltip.shown, "the mark was not given the new action");
        frame:Apply(LayerRowOfCopy(arcane, {}));
        check(not GameTooltip.shown, "a mark that went down left its tooltip up");
    end);

    test("a layer row writes nothing when it is applied again with what it shows", function()
        local general = TwoCopies();
        local frame, writes = LayerRowFrame();
        local row = LayerRowOfCopy(general, { keyText = "F1", arrival = true });
        frame:Apply(row);
        local before = writes.n;
        frame:Apply(LayerRowOfCopy(general, { keyText = "F1", arrival = true }));
        check(writes.n == before, "written again: " .. (writes.n - before));
    end);

    --- The quality mark of a profession reagent, the client's own atlas for it (`iconInventory`), in the
    --- corner the client puts it in. An item with no quality, and a client without the question, show none.
    test("a layer row marks a reagent with the client's quality atlas, and nothing for an item without one", function()
        local general = TwoCopies();
        local world = shim.world;
        world.reagentQualities[6948] = "Professions-Icon-Quality-Tier2-Inv";
        local ok, err = pcall(function()
            local frame = LayerRowFrame();
            local reagent = setmetatable({ type = ITEM, value = 6948 }, { __index = general });
            frame:Apply(LayerRowOfCopy(reagent));
            check(frame.Quality and frame.Quality.atlas == "Professions-Icon-Quality-Tier2-Inv" and frame.Quality.shown == true
                and frame.Quality.useAtlasSize == TextureKitConstants.UseAtlasSize, "the mark: " .. tostring(frame.Quality and frame.Quality.atlas));
            frame:Apply(LayerRowOfCopy(general));
            check(frame.Quality.shown == false, "the mark stayed on a spell");
            frame:Apply(LayerRowOfCopy(reagent));
            check(frame.Quality.shown == true and frame.created == 1, "the mark was made again: " .. tostring(frame.created));
            local plain = setmetatable({ type = ITEM, value = 6949 }, { __index = general });
            frame:Apply(LayerRowOfCopy(plain));
            check(frame.Quality.shown == false, "a mark on an item with no quality");
        end);
        world.reagentQualities[6948] = nil;
        check(ok, err);
    end);


    return T;
end
