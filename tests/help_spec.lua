-- The help window's model (`DebindUI/Model/Help.lua`): how a page body is cut into blocks, which page is up
-- and which are behind it, where it is scrolled to, and what it does not depend on. It is driven the way the
-- frame drives it, by commands to a store; the pages are the ones the core generates. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Help = DebindUI.Help;
    local Views = DebindUI.Views;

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

    local function show(value)
        if (type(value) ~= "table") then
            return type(value) == "string" and string.format("%q", value) or tostring(value);
        end
        local keys = {};
        for k in pairs(value) do
            keys[#keys + 1] = k;
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b); end);
        local parts = {};
        for _, k in ipairs(keys) do
            parts[#parts + 1] = tostring(k) .. "=" .. show(value[k]);
        end
        return "{" .. table.concat(parts, ", ") .. "}";
    end

    local function same(want, got)
        if (show(want) ~= show(got)) then
            error("\n  want " .. show(want) .. "\n  got  " .. show(got), 2);
        end
    end

    local function Raises(fn, fragment)
        local ok, err = pcall(fn);
        check(not ok, "it did not raise");
        check(tostring(err):find(fragment, 1, true), "it raised something else: " .. tostring(err));
    end

    ---------------------------------------------------------------------------
    -- The shape of a body
    ---------------------------------------------------------------------------

    test("lines run together into one paragraph until a blank line", function()
        same({
            { kind = "paragraph", text = "One line and the next." },
            { kind = "paragraph", text = "Another." },
        }, Help.Parse("One line\nand the next.\n\nAnother."));
    end);

    test("a heading is one line and ends whatever came before it", function()
        same({
            { kind = "paragraph", text = "Before." },
            { kind = "heading", text = "Title" },
            { kind = "paragraph", text = "After." },
        }, Help.Parse("Before.\n# Title\nAfter."));
    end);

    test("numbered and bulleted items keep their marker, and a following line joins the item", function()
        same({
            { kind = "paragraph", text = "Intro." },
            { kind = "item", marker = "1.", level = 0, text = "First item goes on." },
            { kind = "item", marker = "2.", level = 0, text = "Second." },
            { kind = "item", marker = "-", level = 0, text = "Bullet." },
        }, Help.Parse("Intro.\n1. First item\ngoes on.\n2. Second.\n- Bullet."));
    end);

    test("two spaces of indent put an item one level deeper", function()
        same({
            { kind = "item", marker = "-", level = 0, text = "Outer." },
            { kind = "item", marker = "-", level = 1, text = "Inner." },
            { kind = "item", marker = "1.", level = 2, text = "Innermost." },
        }, Help.Parse("- Outer.\n  - Inner.\n    1. Innermost."));
    end);

    test("a note ends the block before it, and a following line joins the note", function()
        same({
            { kind = "paragraph", text = "Before." },
            { kind = "note", text = "An aside that goes on." },
            { kind = "paragraph", text = "After." },
        }, Help.Parse("Before.\n> An aside\nthat goes on.\n\nAfter."));
    end);

    test("a number that is no list marker is part of the line", function()
        same({ { kind = "paragraph", text = "It takes 1.5 seconds." } }, Help.Parse("It takes\n1.5 seconds."));
    end);

    test("a line break written CRLF cuts the same blocks", function()
        same(Help.Parse("One\n\n- Two\n  - Three"), Help.Parse("One\r\n\r\n- Two\r\n  - Three"));
    end);

    test("escapes in a body are left for the text to draw", function()
        local body = "|cnBLUE_FONT_COLOR:Cast Options|r and |cnGREEN_FONT_COLOR:|Hdebind:help:ordering|h[Order]|h|r";
        same({ { kind = "paragraph", text = body } }, Help.Parse(body));
    end);

    ---------------------------------------------------------------------------
    -- Which page is up
    ---------------------------------------------------------------------------

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    local function Start()
        store = DebindUI.NewStore();
    end

    local function State()
        return store.model.state.help;
    end

    local function Place()
        return store.model.state.helpPlace.scroll;
    end

    local function View()
        return Views.Help.View(store.model);
    end

    local function History()
        local out = {};
        for i, entry in ipairs(State().history or {}) do
            out[i] = entry.name .. "@" .. entry.scroll;
        end
        return table.concat(out, ",");
    end

    test("it is closed until a page is asked for, and says so", function()
        Start();
        check(View().shown == false, "drawn open from the start");
        check(not Help.IsOpen(store.model), "open from the start");
    end);

    test("a page asked for is up from its top, with its title and its blocks", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        local view = View();
        check(view.shown and view.topic == "ordering", "the page is not up");
        check(view.title == L["HELP_ORDERING_TITLE"], "not the page's title");
        same(Help.Parse(L["HELP_ORDERING_BODY"]), view.blocks);
        check(view.scroll == 0, "not at the top");
        check(view.canGoBack == false, "a first page has nothing behind it");
    end);

    test("a page has the title every way into it carries, and a name that is no page has none", function()
        for _, section in ipairs(DebindPrivate.HELP_SECTIONS) do
            for _, topic in ipairs(section.topics) do
                check(Help.TitleOf(topic.name) == L[topic.title], topic.name .. " is titled " .. tostring(Help.TitleOf(topic.name)));
            end
        end
        Raises(function() Help.TitleOf("no-such-page"); end, "no help page named no-such-page");
    end);

    test("a page that does not exist raises, and leaves what was up alone", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Raises(function() Send({ type = "ShowHelp", name = "no-such-page" }); end, "no help page named no-such-page");
        check(State().topic == "ordering", "the page was dropped");
    end);

    test("every page the sections list can be shown, and its words are the locale's", function()
        Start();
        local count = 0;
        for _, section in ipairs(DebindPrivate.HELP_SECTIONS) do
            for _, topic in ipairs(section.topics) do
                Send({ type = "ShowHelp", name = topic.name });
                local view = View();
                check(view.title == L[topic.title] and view.title ~= nil, topic.name .. " has no title");
                check(#view.blocks > 0, topic.name .. " has no body");
                count = count + 1;
            end
        end
        check(count >= 11, "the sections hold " .. count .. " pages");
    end);

    test("the blocks of a page are one table for as long as the page is up", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        local first = View().blocks;
        Send({ type = "ScrollHelp", offset = 40 });
        check(View().blocks == first, "the page was cut again when only the place moved");
    end);

    ---------------------------------------------------------------------------
    -- Pages behind it, and Back
    ---------------------------------------------------------------------------

    test("another page keeps the one it replaced, with where it was scrolled to", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "ScrollHelp", offset = 120 });
        Send({ type = "ShowHelp", name = "targeting" });
        check(State().topic == "targeting" and Place() == 0, "the new page is not up from its top");
        check(History() == "ordering@120", "history is " .. History());
        check(View().canGoBack == true, "Back is off");
    end);

    test("the same page again goes to its top and keeps nothing behind it", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "ScrollHelp", offset = 120 });
        Send({ type = "ShowHelp", name = "ordering" });
        check(Place() == 0, "not at the top");
        check(History() == "", "history is " .. History());
    end);

    test("Back returns to the page and the place, one page at a time", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "ScrollHelp", offset = 120 });
        Send({ type = "ShowHelp", name = "targeting" });
        Send({ type = "ScrollHelp", offset = 30 });
        Send({ type = "ShowHelp", name = "switches" });
        check(History() == "ordering@120,targeting@30", "history is " .. History());
        Send({ type = "HelpBack" });
        check(State().topic == "targeting" and Place() == 30, "not back on targeting at 30");
        Send({ type = "HelpBack" });
        check(State().topic == "ordering" and Place() == 120, "not back on ordering at 120");
        check(View().canGoBack == false, "Back is on with nothing behind");
        Send({ type = "HelpBack" });
        check(State().topic == "ordering", "a Back with nothing behind moved the page");
    end);

    test("closing forgets what was behind it, and a page opened later starts with nothing", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "ShowHelp", name = "targeting" });
        Send({ type = "CloseHelp" });
        check(View().shown == false and State().history == nil and Place() == 0, "something was kept");
        Send({ type = "ShowHelp", name = "switches" });
        check(View().canGoBack == false, "a page opened after a close has one behind it");
    end);

    test("a scroll that arrives after the close is no place on any page", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "CloseHelp" });
        Send({ type = "ScrollHelp", offset = 80 });
        check(Place() == 0, "the window closed holds a place");
    end);

    test("a place that is no place raises", function()
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        Raises(function() Send({ type = "ScrollHelp", offset = -1 }); end, "ScrollHelp");
        Raises(function() Send({ type = "ScrollHelp", offset = "40" }); end, "ScrollHelp");
    end);

    ---------------------------------------------------------------------------
    -- The login's page
    ---------------------------------------------------------------------------

    test("the login's request puts the changelog page up from its top, with nothing behind it", function()
        Start();
        Send({ type = "ShowChangelog" });
        check(State().topic == "changelog" and View().title == L["HELP_CHANGELOG_TITLE"], "the page is not up");
        check(History() == "" and Place() == 0, "a first page has something behind it");
    end);

    -- The core asks again at every zone change until the page has been on screen, so a request is not a
    -- reader's own: what the reader has up is left where it is, scroll and all.
    test("a request for the changelog while a page is up leaves that page where the reader is", function()
        for _, page in ipairs({ "changelog", "ordering" }) do
            Start();
            Send({ type = "ShowHelp", name = page });
            Send({ type = "ScrollHelp", offset = 120 });
            Send({ type = "ShowChangelog" });
            check(State().topic == page and Place() == 120 and History() == "",
                "the page up before was put back or replaced: " .. tostring(State().topic) .. "@" .. Place());
        end
    end);

    ---------------------------------------------------------------------------
    -- Toggling, and what it does not depend on
    ---------------------------------------------------------------------------

    test("an entrance pressed again closes its page, and one pressed over another page swaps to its own", function()
        Start();
        Send({ type = "ToggleHelp", name = "ordering" });
        check(State().topic == "ordering", "not opened");
        Send({ type = "ToggleHelp", name = "targeting" });
        check(State().topic == "targeting" and History() == "ordering@0", "not swapped");
        Send({ type = "ToggleHelp", name = "targeting" });
        check(View().shown == false, "not closed");
    end);

    local ME = "Player-1-HELP";
    _G.UnitGUID = function() return ME; end

    local function LoadProfile()
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
    end

    test("it opens with the main window down and stays up when the main window closes", function()
        LoadProfile();
        Start();
        Send({ type = "ShowHelp", name = "ordering" });
        check(Views.Window.View(store.model).shown == false, "the main window came up with it");
        Send({ type = "ToggleWindow" });
        Send({ type = "CloseWindow" });
        check(State().topic == "ordering", "the main window took the help down with it");
    end);

    test("ESC meant for the main window leaves the help window as it is", function()
        LoadProfile();
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "ShowHelp", name = "ordering" });
        Send({ type = "Escape" });
        check(Views.Window.View(store.model).shown == false, "the main window did not close");
        check(State().topic == "ordering", "the help window was closed by the main window's ESC");
    end);

    test("a step of a scroll draws the help window and not the main window", function()
        LoadProfile();
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "ShowHelp", name = "ordering" });
        local drawn = { window = 0, help = 0 };
        store:Subscribe({}, Views.Window.nodes, function() drawn.window = drawn.window + 1; end);
        store:Subscribe({}, Views.Help.nodes, function() drawn.help = drawn.help + 1; end);
        store:Flush();
        drawn.window, drawn.help = 0, 0;
        Send({ type = "ScrollHelp", offset = 10 });
        Send({ type = "ScrollHelp", offset = 20 });
        check(drawn.help > 0, "the help window was not drawn for a scroll");
        check(drawn.window == 0, "the main window was drawn " .. drawn.window .. " times for a scroll");
    end);

    test("the main window is told when the help window is up", function()
        LoadProfile();
        Start();
        Send({ type = "ToggleWindow" });
        check(Views.Window.View(store.model).helpOpen == false, "told up with it closed");
        Send({ type = "ShowHelp", name = "ordering" });
        check(Views.Window.View(store.model).helpOpen == true, "not told up");
        Send({ type = "CloseHelp" });
        check(Views.Window.View(store.model).helpOpen == false, "still told up after the close");
    end);

    test("every help intent gets through while the bind mode is on", function()
        LoadProfile();
        Start();
        Send({ type = "ToggleWindow" });
        Send({ type = "ToggleBindMode" });
        check(store.model.state.bindMode.on ~= nil, "the bind mode is not on");
        Send({ type = "ShowHelp", name = "ordering" });
        check(State().topic == "ordering", "ShowHelp was held back");
        Send({ type = "ShowHelp", name = "targeting" });
        Send({ type = "ScrollHelp", offset = 10 });
        check(Place() == 10, "ScrollHelp was held back");
        Send({ type = "HelpBack" });
        check(State().topic == "ordering", "HelpBack was held back");
        Send({ type = "ToggleHelp", name = "switches" });
        check(State().topic == "switches", "ToggleHelp was held back");
        Send({ type = "CloseHelp" });
        check(View().shown == false, "CloseHelp was held back, and the model would keep up a window that is down");
    end);

    ---------------------------------------------------------------------------
    -- The picker
    ---------------------------------------------------------------------------

    test("the picker lists the pages in the order of the sections, a named section under its title and a nameless one after a divider", function()
        local menu = Help.Menu();
        local at = 0;
        local sections = DebindPrivate.HELP_SECTIONS;
        for index, section in ipairs(sections) do
            if (section.title) then
                at = at + 1;
                same({ title = L[section.title] }, menu[at]);
            elseif (index > 1) then
                at = at + 1;
                same({ divider = true }, menu[at]);
            end
            for _, topic in ipairs(section.topics) do
                at = at + 1;
                same({ name = topic.name, text = L[topic.title] }, menu[at]);
            end
        end
        check(#menu == at, "the picker has " .. #menu .. " rows against " .. at);
        check(Help.Menu() == menu, "the picker was built again");
    end);

    return T;
end
