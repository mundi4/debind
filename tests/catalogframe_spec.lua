-- The catalog window's frame (`DebindUI/Frames/Catalog.lua`) as far as it decides anything of its own: what a
-- press on the list sends, how the game's events are folded into facts, and what a draw does to the search
-- box, the filter button and the tabs. The widgets are stand-ins that record what was asked of them; the
-- model is `catalog_spec`'s.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Sources = DebindUI.CatalogSources;
    local frames = require("wow_frames");
    local shim = require("wow_shim");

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

    --- A widget that does nothing and keeps what it was told: any method (a capitalised name, as the client's
    --- are) may be called, and `calls` holds the last arguments of each. A lower-case name is a field of the
    --- frame's own and is nil until it is set. `fields` are what the code under test reads off it.
    local function Stub(fields)
        local stub = { calls = {} };
        for key, value in pairs(fields or {}) do
            stub[key] = value;
        end
        return setmetatable(stub, { __index = function(self, name)
            if (not name:find("^%u")) then
                return nil;
            end
            local fn = function(_, ...)
                self.calls[name] = { ... };
            end;
            rawset(self, name, fn);
            return fn;
        end });
    end

    --- The frame as XML builds it, as far as Apply, Press and the events reach it.
    local function NewFrame()
        local dispatched = {};
        local tabs = {};
        for i = 1, #Sources.tabs do
            tabs[i] = Stub();
        end
        local shown = false;
        local self = Mixin(Stub({
            Tabs = tabs,
            numTabs = #tabs,
            FilterDropdown = Stub(),
            SearchBox = Stub({ text = "", HasFocus = function() return false; end }),
            ScrollBox = Stub({ EmptyText = Stub() }),
            ListInset = Stub(),
            NewMacroButton = Stub(),
            binder = { applied = {}, Apply = function(binder, list) binder.applied[#binder.applied + 1] = list; end },
            store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end },
            IsShown = function() return shown; end,
            Show = function() shown = true; end,
            Hide = function() shown = false; end,
        }), DebindUICatalogMixin);
        function self.SearchBox:GetText() return self.text; end
        function self.SearchBox:SetText(text) self.text = text; self.setCount = (self.setCount or 0) + 1; end
        return self, dispatched;
    end

    local function Sent(dispatched)
        local types = {};
        for i, command in ipairs(dispatched) do
            types[i] = command.type .. (command.source and (":" .. command.source) or "");
        end
        return table.concat(types, ",");
    end

    local function View(fields)
        local view = {
            shown = true, mode = "add", title = "Add an action", searchText = "", activeTab = "spell", filters = {},
            filtersAreDefault = true, tabs = {}, built = {}, Row = function() return {}; end, layerID = 1,
        };
        for key, value in pairs(fields or {}) do
            view[key] = value;
        end
        if (#view.tabs == 0) then
            for _, def in ipairs(Sources.tabs) do
                view.tabs[#view.tabs + 1] = { key = def.key, label = def.label, checked = def.key == view.activeTab };
            end
        end
        return view;
    end

    test("a frame with fewer tabs than there are sources is refused where it loads", function()
        local ok, err = pcall(DebindUICatalogMixin.OnLoad, { Tabs = {} });
        check(not ok and tostring(err):find("tabs", 1, true), "it loaded: " .. tostring(err));
    end);

    ---------------------------------------------------------------------------
    -- Presses
    ---------------------------------------------------------------------------

    test("a heading folds its group and a left click on a row adds its entry", function()
        local self, dispatched = NewFrame();
        local entry = {};
        self:Press("header", "Fire", { button = "LeftButton" });
        self:Press("item", entry, { button = "LeftButton" });
        check(Sent(dispatched) == "ToggleCatalogGroup,AddFromCatalog", Sent(dispatched));
        check(dispatched[1].group == "Fire" and dispatched[2].entry == entry, "what they name");
    end);

    test("the (i) on a heading opens the group's help page and folds nothing", function()
        local self, dispatched = NewFrame();
        self.view = View({ built = { groupInfo = { Fire = { helpPage = "custom-target" } } } });
        self:Press("header", "Fire", { button = "LeftButton", action = "help" });
        check(Sent(dispatched) == "ToggleHelp" and dispatched[1].name == "custom-target", "sent " .. Sent(dispatched));
    end);

    -- A group a rebuild took away between the press and its handling has no row to name a page for.
    test("the (i) of a heading whose group has no page, or is gone, sends nothing", function()
        local self, dispatched = NewFrame();
        self.view = View({ built = { groupInfo = { Fire = {} } } });
        self:Press("header", "Fire", { button = "LeftButton", action = "help" });
        self:Press("header", "Gone", { button = "LeftButton", action = "help" });
        check(Sent(dispatched) == "", "sent " .. Sent(dispatched));
    end);

    --- A heading cell as XML builds it, with a title `width` wide, and the press it hands on.
    local function NewHeader(width)
        local pressed = {};
        local link = Stub();
        local title = Stub({ GetStringWidth = function() return width; end });
        local bar = Stub({
            HelpLink = link,
            CollapseButton = Stub(),
            GetTitleRegion = function() return title; end,
        });
        local cell = Mixin(Stub({
            Bar = bar,
            onPress = function(elementData, modifiers) pressed[#pressed + 1] = { elementData, modifiers }; end,
            GetElementData = function() return "the row"; end,
        }), DebindUICatalogHeaderMixin);
        return cell, link, title, pressed;
    end

    test("a heading with a page has its (i) where the title ends, and pressing it presses the heading as a help press", function()
        local cell, link, title, pressed = NewHeader(60);
        cell:Apply({ label = "Special", collapsed = false, helpPage = "switches" });
        check(link.calls.Show and not link.calls.Hide, "the (i) is not shown");
        check(link.calls.SetPage[1] == "switches", "it leads to " .. tostring(link.calls.SetPage[1]));
        local point = link.calls.SetPoint;
        check(point[1] == "LEFT" and point[2] == title and point[3] == "LEFT" and point[4] == 64 and point[5] == 0,
            "placed at " .. table.concat({ tostring(point[1]), tostring(point[3]), tostring(point[4]), tostring(point[5]) }, ","));
        link.calls.SetPage[2]("switches");
        check(#pressed == 1 and pressed[1][1] == "the row" and pressed[1][2].action == "help" and pressed[1][2].button == "LeftButton",
            "the heading was not pressed as a help press");
    end);

    test("a heading without a page hides its (i), and a cell reused for one that has none hides what the last one showed", function()
        local cell, link = NewHeader(60);
        cell:Apply({ label = "Special", collapsed = false });
        check(link.calls.Hide and not link.calls.Show, "an (i) stands on a heading with no page");
        local reused, reusedLink = NewHeader(60);
        reused:Apply({ label = "Special", collapsed = false, helpPage = "switches" });
        reused:Apply({ label = "Spells", collapsed = false });
        check(reusedLink.calls.Hide, "the (i) of the last group stayed");
    end);

    test("the (i) follows the title when the title changes, and is not placed again for a draw of the same row", function()
        local cell, link, title = NewHeader(60);
        local row = { label = "Special", collapsed = false, helpPage = "switches" };
        cell:Apply(row);
        link.calls.SetPoint = nil;
        cell:Apply(row);
        check(link.calls.SetPoint == nil, "placed again for the same row");
        title.GetStringWidth = function() return 90; end;
        cell:Apply({ label = "Spells You Added", collapsed = false, helpPage = "switches" });
        check(link.calls.SetPoint and link.calls.SetPoint[4] == 94, "not moved to the new title's end");
    end);

    test("the X of an added spell asks to remove it, adding or replacing", function()
        local self, dispatched = NewFrame();
        local entry = { userSpellID = 901 };
        self.view = View({ mode = "add" });
        self:Press("item", entry, { button = "LeftButton", action = "remove" });
        self.view = View({ mode = "replace" });
        self:Press("item", entry, { button = "LeftButton", action = "remove" });
        check(Sent(dispatched) == "RemoveUserSpell,RemoveUserSpell" and dispatched[1].spellID == 901 and dispatched[2].spellID == 901,
            "sent " .. Sent(dispatched));
    end);

    test("the add row asks for the box with a left click, adding or replacing, and the right click asks for nothing", function()
        local self, dispatched = NewFrame();
        local row = { isAddRow = true };
        self.view = View({ mode = "add" });
        self:Press("item", row, { button = "LeftButton" });
        self.view = View({ mode = "replace" });
        self:Press("item", row, { button = "LeftButton" });
        check(Sent(dispatched) == "OpenAddUserSpell,OpenAddUserSpell", "sent " .. Sent(dispatched));
        local before = #dispatched;
        local menus = #shim.world.menus;
        self:Press("item", row, { button = "RightButton" });
        check(#dispatched == before and #shim.world.menus == menus, "the right click sent " .. Sent(dispatched));
    end);

    test("the catalog names a template for the rows that are not plain: an added spell and the add row", function()
        check(DebindUICatalogMixin.TemplateOf({}) == nil and DebindUICatalogMixin.TemplateOf({ userSpellID = 9 }) == "DebindUICatalogUserRowTemplate"
            and DebindUICatalogMixin.TemplateOf({ isAddRow = true }) == "DebindUICatalogAddRowTemplate", "the templates");
    end);

    -- The client runs the generator inside SetupMenu, when no view has been drawn.
    test("the filter menu is set up before any view, lists the view's filters when opened, and a pick sends the new value", function()
        local self, dispatched = NewFrame();
        local generator, root = nil, { children = {} };
        function root:CreateCheckbox(label, isSelected, setSelected)
            self.children[#self.children + 1] = { label = label, isSelected = isSelected, setSelected = setSelected };
        end
        self.FilterDropdown = Stub();
        function self.FilterDropdown:SetupMenu(fn)
            generator = fn;
            fn(self, root);
        end
        self:InitFilterMenu();
        check(#root.children == 0, "a menu with no view listed something");
        self.view = View({ filters = { { name = "offSpec", label = "Inactive", checked = true, isDefault = true } } });
        root.children = {};
        generator(self.FilterDropdown, root);
        check(#root.children == 1 and root.children[1].label == "Inactive" and root.children[1].isSelected() == true, "the opened menu");
        root.children[1].setSelected();
        check(Sent(dispatched) == "CatalogFilter" and dispatched[1].name == "offSpec" and dispatched[1].checked == false, "the pick: " .. Sent(dispatched));
        check(root.children[1].isSelected() == false, "the box is not drawn ticked at once");
        self:Apply(self.view);
        check(root.children[1].isSelected() == true, "the echo outlived the draw");
    end);

    test("[New Custom Macro] asks for a macro in the layer on screen, and its right click asks for the one picked from the menu", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION, options = {}, layers = { account = { GENERAL = { [0] = {} } } },
            characters = {}, migrated = {}, switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local self, dispatched = NewFrame();
        self.view = View({ layerID = 1 });
        local scripts = {};
        self.NewMacroButton = Stub({ GetFontString = function() return Stub({ GetStringWidth = function() return 40; end }); end });
        function self.NewMacroButton:SetScript(name, fn) scripts[name] = fn; end
        self:InitNewMacroButton();
        check(self.NewMacroButton.calls.SetWidth[1] == 120, "the button is narrower than its floor");
        scripts.OnClick(self.NewMacroButton, "LeftButton");
        check(Sent(dispatched) == "OpenNewMacro" and dispatched[1].layerID == nil, "the left click: " .. Sent(dispatched));
        local before = #shim.world.menus;
        scripts.OnClick(self.NewMacroButton, "RightButton");
        check(#shim.world.menus == before + 1 and #dispatched == 1, "the right click did not open a menu alone");
        local menu = shim.world.menus[#shim.world.menus];
        local rows = menu:Rows();
        check(menu:TextOf(rows[1]) == DebindPrivate.L["SPELL_PICKER_NEW_MACROTEXT"], "the menu's title");
        local destinations = DebindUI.ActionMenu.Destinations();
        menu:Pick(rows[2 + 3]);
        check(#dispatched == 2 and dispatched[2].type == "OpenNewMacro" and dispatched[2].layerID == destinations[3].layerID,
            "the pick: " .. Sent(dispatched));
    end);

    test("the button that makes a macro is lit while the catalog adds and not otherwise", function()
        local self = NewFrame();
        self:Apply(View({ mode = "add" }));
        check(self.NewMacroButton.calls.SetEnabled[1] == true, "off while adding");
        self:Apply(View({ mode = "replace" }));
        check(self.NewMacroButton.calls.SetEnabled[1] == false, "lit while replacing");
    end);

    test("while replacing, a left click on a row asks to replace and the right click sends nothing", function()
        local self, dispatched = NewFrame();
        self.view = View({ mode = "replace" });
        local entry = {};
        self:Press("item", entry, { button = "LeftButton" });
        local before = #shim.world.menus;
        self:Press("item", entry, { button = "RightButton" });
        check(Sent(dispatched) == "ReplaceFromCatalog" and dispatched[1].entry == entry, "sent " .. Sent(dispatched));
        check(#shim.world.menus == before, "a menu opened over a replacing row");
        self:Press("header", "Fire", { button = "LeftButton" });
        check(dispatched[2].type == "ToggleCatalogGroup", "a heading does not fold while replacing");
    end);

    -- The layers a row can go to are the ones Move to and Copy to list, in the tabs' order, the one on screen
    -- marked; a pick adds there, and nothing is written by opening the menu.
    test("the right click on a row opens a menu of the layers, the current one marked, and a pick adds to that one", function()
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION, options = {}, layers = { account = { GENERAL = { [0] = {} } } },
            characters = {}, migrated = {}, switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local self, dispatched = NewFrame();
        self.view = View({ layerID = 1 });
        local entry = { name = "Fireball" };
        local before = #shim.world.menus;
        self:Press("item", entry, { button = "RightButton" });
        check(#shim.world.menus == before + 1 and #dispatched == 0, "the menu did not open alone");
        local menu = shim.world.menus[#shim.world.menus];
        local rows = menu:Rows();
        local L = DebindPrivate.L;
        check(menu:TextOf(rows[1]) == "Fireball" and menu:TextOf(rows[2]) == L["SPELL_PICKER_ADD_TO"], "the titles");
        local destinations = DebindUI.ActionMenu.Destinations();
        check(#rows == 2 + #destinations, #rows .. " rows for " .. #destinations .. " layers");
        for i, destination in ipairs(destinations) do
            local text = menu:TextOf(rows[2 + i]);
            check((destination.layerID == 1) == (text ~= destination.label), "layer " .. destination.layerID .. " reads " .. text);
        end
        menu:Pick(rows[2 + 2]);
        check(Sent(dispatched) == "AddFromCatalog" and dispatched[1].entry == entry
            and dispatched[1].layerID == destinations[2].layerID, "the pick: " .. Sent(dispatched));
    end);

    ---------------------------------------------------------------------------
    -- The game's events
    ---------------------------------------------------------------------------

    local function WithClock(fn)
        local real, now = _G.GetTime, 0;
        _G.GetTime = function() return now; end;
        frames.__clearTimers();
        local ok, err = pcall(fn, function(to) now = to; end);
        _G.GetTime = real;
        frames.__clearTimers();
        if (not ok) then
            error(err, 0);
        end
    end

    test("the events the window listens to are the sources' own, and every source named is a tab's", function()
        local named = {};
        for _, def in ipairs(Sources.tabs) do
            named[def.source] = true;
        end
        local count = 0;
        for event, source in pairs(Sources.EVENT_SOURCES) do
            count = count + 1;
            check(named[source], event .. " moves " .. tostring(source) .. ", which no tab builds from");
        end
        check(count > 0, "no event is listened to");
    end);

    test("a burst of events is one fact for each source that moved, sent when it has been quiet", function()
        WithClock(function(setNow)
            local self, dispatched = NewFrame();
            self:OnEvent("SPELLS_CHANGED");
            self:OnEvent("SPELLS_CHANGED");
            self:OnEvent("UPDATE_MACROS");
            check(#dispatched == 0, "sent before the wait is over");
            setNow(0.2);
            frames.drainTimers();
            local sent = Sent(dispatched);
            check(#dispatched == 2 and sent:find("CatalogSourceChanged:spellbook", 1, true)
                and sent:find("CatalogSourceChanged:macro", 1, true), "sent " .. sent);
        end);
    end);

    test("a talent change waits longer, and an earlier timer does not shorten a later one", function()
        WithClock(function(setNow)
            local self, dispatched = NewFrame();
            self:OnEvent("TRAIT_CONFIG_UPDATED");
            self:OnEvent("SPELLS_CHANGED");
            local queued = #frames.timers;
            check(queued == 1 and frames.timers[1].delay == 1, "timers: " .. queued .. ", first of " .. tostring(frames.timers[1] and frames.timers[1].delay));
            setNow(1);
            frames.drainTimers();
            check(Sent(dispatched) == "CatalogSourceChanged:spellbook", Sent(dispatched));
        end);
    end);

    test("a later event replaces the timer that was waiting: the first one finds it is no longer the one", function()
        WithClock(function(setNow)
            local self, dispatched = NewFrame();
            self:OnEvent("SPELLS_CHANGED");
            self:OnEvent("TRAIT_CONFIG_UPDATED");
            check(#frames.timers == 2, "timers: " .. #frames.timers);
            -- The first one fires first, and finds itself replaced.
            frames.timers[1].fn();
            check(#dispatched == 0, "the replaced timer sent " .. Sent(dispatched));
            setNow(1);
            frames.drainTimers();
            check(Sent(dispatched) == "CatalogSourceChanged:spellbook", "the spellbook was told " .. #dispatched .. " times: " .. Sent(dispatched));
        end);
    end);

    test("hiding the window drops what was waiting, and an event it did not register for is a defect", function()
        WithClock(function(setNow)
            local self, dispatched = NewFrame();
            self:OnEvent("SPELLS_CHANGED");
            self:OnHide();
            setNow(5);
            frames.drainTimers();
            check(#dispatched == 0, "a fact came after the window went: " .. Sent(dispatched));
            local ok = pcall(self.OnEvent, self, "PLAYER_LOGIN");
            check(not ok, "an event outside the table was taken");
        end);
    end);

    ---------------------------------------------------------------------------
    -- A draw
    ---------------------------------------------------------------------------

    -- A SetText of the draw is no typing, and the clear button of the box sets "" the same way: so the script
    -- cannot tell by userInput, and the draw says it is the one writing. The box stand-in fires the script
    -- from inside SetText, as the client does.
    test("the draw sets the search text without sending it, and not while the box has focus; the reader's typing is sent", function()
        local self, dispatched = NewFrame();
        local box = self.SearchBox;
        function box:SetText(text)
            self.text = text;
            self.setCount = (self.setCount or 0) + 1;
            self:GetParent():OnSearchChanged(self);
        end
        function box:GetParent() return self.frame; end
        box.frame = self;
        self:Apply(View({ searchText = "fire" }));
        check(box.text == "fire" and box.setCount == 1, "the draw did not write the search text");
        check(#dispatched == 0, "the draw sent " .. Sent(dispatched));
        self:Apply(View({ searchText = "fire" }));
        check(box.setCount == 1, "an unchanged text was written again");
        box.text = "frost";
        self:OnSearchChanged(box);
        check(Sent(dispatched) == "CatalogSearch" and dispatched[1].text == "frost", "the reader's typing: " .. Sent(dispatched));
        function box:HasFocus() return true; end
        self:Apply(View({ searchText = "arcane" }));
        check(box.text == "frost" and box.setCount == 1, "a box being typed in was overwritten");
    end);

    test("the filter button stands only on a tab that lists a filter, and the search box takes its place when it does not", function()
        local self = NewFrame();
        self:Apply(View({ filters = { { name = "offSpec", label = "x", checked = true, isDefault = true } } }));
        check(self.FilterDropdown.calls.SetShown[1] == true, "no filter button on a tab with a filter");
        self:Apply(View({ activeTab = "item", filters = {} }));
        check(self.FilterDropdown.calls.SetShown[1] == false, "a filter button on a tab with none");
        check(self.SearchBox.calls.SetPoint[1] == "BOTTOMRIGHT", "the search box did not take the button's place");
    end);

    local function IndexOf(key)
        for i, def in ipairs(Sources.tabs) do
            if (def.key == key) then
                return i;
            end
        end
    end

    test("a tab with nothing behind it is not shown, and the chosen tab is the one told to the panel", function()
        local self = NewFrame();
        local view = View({ activeTab = "item" });
        for i = #view.tabs, 1, -1 do
            if (view.tabs[i].key == "macro") then
                table.remove(view.tabs, i);
            end
        end
        self:Apply(view);
        for i, def in ipairs(Sources.tabs) do
            check(self.Tabs[i].calls.SetShown[1] == (def.key ~= "macro"), def.key .. " shown wrongly");
        end
        local last = shim.world.selectedTabs[#shim.world.selectedTabs];
        check(last and last.frame == self and last.id == IndexOf("item"), "the panel was told tab " .. tostring(last and last.id));
    end);

    test("the tabs that stand are chained from the first, so that a missing one leaves no gap", function()
        local self = NewFrame();
        local view = View({ activeTab = "spell" });
        for i = #view.tabs, 1, -1 do
            if (view.tabs[i].key == "macro") then
                table.remove(view.tabs, i);
            end
        end
        self:Apply(view);
        local item = self.Tabs[IndexOf("item")];
        check(item.calls.SetPoint[2] == self.Tabs[IndexOf("spell")], "the items tab hangs on " .. tostring(item.calls.SetPoint[2]));
        check(self.Tabs[1].calls.SetPoint[2] == self, "the first tab hangs on the window");
    end);

    test("a window that is not shown is hidden, and one that is gets a title", function()
        local self = NewFrame();
        self:Apply(View());
        check(self:IsShown() and self.calls.SetTitle[1] == "Add an action", "not shown with a title");
        self:Apply({ shown = false });
        check(not self:IsShown(), "still shown");
    end);

    ---------------------------------------------------------------------------
    -- Where the window opens
    ---------------------------------------------------------------------------

    test("the window opens where it was put, and a place of another shape is read as none", function()
        local main = { IsShown = function() return true; end };
        local held = rawget(_G, "DebindUIWindow");
        _G.DebindUIWindow = main;
        local function OpenedAt(saved)
            DebindUI.GetUIVars().catalog = saved;
            local self = NewFrame();
            self:OnShow();
            return self.calls.SetPoint;
        end
        local ok, err = pcall(function()
            for _, broken in ipairs({ "junk", { pos = "junk" }, { pos = { x = "10", y = 500 } }, { pos = { x = 10 } } }) do
                local at = OpenedAt(broken);
                check(at[1] == "TOPLEFT" and at[2] == main and at[3] == "TOPRIGHT", "not beside the main window");
            end
            local at = OpenedAt({ pos = { x = 10, y = 500 } });
            check(at[1] == "TOPLEFT" and at[2] == UIParent and at[3] == "BOTTOMLEFT" and at[4] == 10 and at[5] == 500,
                "opened at " .. tostring(at[1]) .. " " .. tostring(at[4]) .. " " .. tostring(at[5]));
        end);
        _G.DebindUIWindow = held;
        DebindUI.GetUIVars().catalog = nil;
        if (not ok) then
            error(err, 0);
        end
    end);

    return T;
end
