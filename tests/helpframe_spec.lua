-- The help window's frame (`DebindUI/Frames/Help.lua`) as far as it decides anything of its own: what it
-- sends the store, what a draw does and does not do to the scroll frame, and which hides it takes for the
-- client's. The widgets are stand-ins that record what was asked of them; the model is `help_spec`'s.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Help = DebindUI.Help;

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
        local stub = { calls = {}, counts = {} };
        for key, value in pairs(fields or {}) do
            stub[key] = value;
        end
        return setmetatable(stub, { __index = function(self, name)
            if (not name:find("^%u")) then
                return nil;
            end
            local fn = function(_, ...)
                self.calls[name] = { ... };
                self.counts[name] = (self.counts[name] or 0) + 1;
            end;
            rawset(self, name, fn);
            return fn;
        end });
    end

    --- The frame as XML builds it and OnLoad has wired it, as far as Apply, the hooks and the picker reach it.
    local function NewFrame()
        local dispatched = {};
        local scroll, range = 0, 1000;
        local made = {};
        local content = Stub({
            Title = Stub({ GetStringHeight = function() return 20; end }),
            GetWidth = function() return 502; end,
            CreateFontString = function()
                local fontString = Stub({ GetStringHeight = function() return 14; end });
                made[#made + 1] = fontString;
                return fontString;
            end,
        });
        local scrollFrame = Stub({
            Content = content,
            ScrollBar = Stub(),
            GetVerticalScroll = function() return scroll; end,
            GetVerticalScrollRange = function() return range; end,
        });
        function scrollFrame:SetVerticalScroll(offset)
            scroll = offset;
            self.counts.SetVerticalScroll = (self.counts.SetVerticalScroll or 0) + 1;
            -- The client says so as it moves, from inside the call.
            self.calls.HookScript[2](self, offset);
        end
        local shown = false;
        local self = Mixin(Stub({
            ScrollFrame = scrollFrame,
            Dropdown = Stub(),
            BackButton = Stub(),
            store = { Dispatch = function(_, command) dispatched[#dispatched + 1] = command; end },
            GetName = function() return "DebindUIHelpUnderTest"; end,
            IsShown = function() return shown; end,
            -- Shown and under a parent that is hidden (UIParent under Alt-Z) is shown and not on screen.
            IsVisible = function(frame) return shown and not frame.parentHidden; end,
        }), DebindUIHelpMixin);
        function self:Show() shown = true; self.counts.Show = (self.counts.Show or 0) + 1; end
        function self:Hide()
            shown = false;
            self.counts.Hide = (self.counts.Hide or 0) + 1;
            self:OnHide();
        end
        function self:SetShownByParent(value) shown = value; end
        self:OnLoad();
        return self, dispatched, made, function(value) range = value; end;
    end

    local function Sent(dispatched)
        local types = {};
        for i, command in ipairs(dispatched) do
            types[i] = command.type;
        end
        return table.concat(types, ",");
    end

    local BLOCKS = {
        { kind = "paragraph", text = "One." },
        { kind = "item", marker = "-", level = 0, text = "Two." },
        { kind = "note", text = "Three." },
    };
    local MENU = { { title = "Help" }, { name = "a", text = "A" }, { divider = true }, { name = "b", text = "B" } };

    local function View(extra)
        local view = { shown = true, topic = "a", title = "A", blocks = BLOCKS, menu = MENU, scroll = 0, canGoBack = false };
        for key, value in pairs(extra or {}) do
            view[key] = value;
        end
        return view;
    end

    ---------------------------------------------------------------------------
    -- What it sends
    ---------------------------------------------------------------------------

    test("ESC and the game menu reach it through the client's sweep of UISpecialFrames", function()
        local count = 0;
        for _, name in ipairs(UISpecialFrames) do
            if (name == "DebindUIHelpUnderTest") then
                count = count + 1;
            end
        end
        NewFrame();
        local after = 0;
        for _, name in ipairs(UISpecialFrames) do
            if (name == "DebindUIHelpUnderTest") then
                after = after + 1;
            end
        end
        check(after == count + 1, "it was not put in the list once");
    end);

    test("a scroll the reader made reaches the store as the place", function()
        local self, dispatched = NewFrame();
        self.ScrollFrame.calls.HookScript[2](self.ScrollFrame, 42);
        check(Sent(dispatched) == "ScrollHelp" and dispatched[1].offset == 42, "sent " .. Sent(dispatched));
    end);

    test("a scroll the draw made itself sends nothing: a command from inside a draw is an error", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        self:Apply(View({ scroll = 300 }));
        check(self.ScrollFrame.counts.SetVerticalScroll == 1, "the place was put once");
        check(Sent(dispatched) == "", "sent " .. Sent(dispatched));
    end);

    test("a link to a page reaches the store, and any other link does not", function()
        local self, dispatched = NewFrame();
        self.ScrollFrame.Content.calls.SetScript[2](self.ScrollFrame.Content, "debind:help:ordering");
        self.ScrollFrame.Content.calls.SetScript[2](self.ScrollFrame.Content, "item:1234");
        self.ScrollFrame.Content.calls.SetScript[2](self.ScrollFrame.Content, nil);
        check(Sent(dispatched) == "ShowHelp" and dispatched[1].name == "ordering", "sent " .. Sent(dispatched));
    end);

    test("Back reaches the store", function()
        local self, dispatched = NewFrame();
        self.BackButton.calls.SetOnClickHandler[1]();
        check(Sent(dispatched) == "HelpBack", "sent " .. Sent(dispatched));
    end);

    test("the picker lists what the view says and marks the page that is up", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        local rows = {};
        local root = {
            CreateTitle = function(_, text) rows[#rows + 1] = "title:" .. text; end,
            CreateDivider = function() rows[#rows + 1] = "divider"; end,
            CreateRadio = function(_, text, isSelected, setSelected)
                rows[#rows + 1] = text .. (isSelected() and "*" or "");
                if (text == "B") then
                    setSelected();
                end
            end,
        };
        self.Dropdown.calls.SetupMenu[1](self.Dropdown, root);
        check(table.concat(rows, ",") == "title:Help,A*,divider,B", "rows " .. table.concat(rows, ","));
        check(Sent(dispatched) == "ShowHelp" and dispatched[1].name == "b", "sent " .. Sent(dispatched));
    end);

    ---------------------------------------------------------------------------
    -- What a draw does
    ---------------------------------------------------------------------------

    test("a page is laid out once and not again for a draw of the same page", function()
        local self, _, made = NewFrame();
        self:Apply(View());
        local first = #made;
        check(first == 4, "a paragraph, an item with its marker and a note make four texts, made " .. first);
        self:Apply(View({ scroll = 20 }));
        check(#made == first and self.ScrollFrame.Content.counts.SetHeight == 1, "it was laid out again");
    end);

    test("a page of fewer blocks hides the texts the one before it left over", function()
        local self, _, made = NewFrame();
        self:Apply(View());
        self:Apply(View({ topic = "b", blocks = { { kind = "paragraph", text = "Only." } } }));
        check(made[1].counts.Show == 2 and made[2].counts.Hide == 1 and made[4].counts.Hide == 1, "the rest were not hidden");
    end);

    test("the place is put only where the page is not already, and is cut to the page's own length", function()
        local self, _, _, setRange = NewFrame();
        setRange(100);
        self:Apply(View({ scroll = 500 }));
        check(self.ScrollFrame.GetVerticalScroll() == 100, "not cut to the range");
        self:Apply(View({ scroll = 500 }));
        check(self.ScrollFrame.counts.SetVerticalScroll == 1, "put again where it already was");
    end);

    test("Back is lit only while there is a page behind", function()
        local self = NewFrame();
        self:Apply(View({ canGoBack = true }));
        check(self.BackButton.calls.SetEnabledState[1] == true, "off with a page behind");
        self:Apply(View({ canGoBack = false }));
        check(self.BackButton.calls.SetEnabledState[1] == false, "on with nothing behind");
    end);

    test("the picker is made again only for another page or another list", function()
        local self = NewFrame();
        self:Apply(View());
        self:Apply(View({ scroll = 9 }));
        check(self.Dropdown.counts.GenerateMenu == 1, "made " .. tostring(self.Dropdown.counts.GenerateMenu) .. " times");
        self:Apply(View({ topic = "b" }));
        check(self.Dropdown.counts.GenerateMenu == 2, "not made for another page");
    end);

    ---------------------------------------------------------------------------
    -- Which hides are the client's
    ---------------------------------------------------------------------------

    test("the draw shows it once and hides it once, and neither hide tells the model", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        self:Apply(View());
        check(self.counts.Show == 1 and self:IsShown(), "shown " .. tostring(self.counts.Show));
        self:Apply({ shown = false });
        self:Apply({ shown = false });
        check(self.counts.Hide == 1 and not self:IsShown(), "hidden " .. tostring(self.counts.Hide));
        check(Sent(dispatched) == "", "sent " .. Sent(dispatched));
    end);

    test("a hide the client made tells the model to close", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        self:Hide();
        check(Sent(dispatched) == "CloseHelp", "sent " .. Sent(dispatched));
    end);

    test("a frame still shown that gets OnHide was hidden through its parent, and is no close", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        self:OnHide();
        check(Sent(dispatched) == "", "sent " .. Sent(dispatched));
    end);

    test("a window the client took down comes up again when the model still says it is up and is told once", function()
        local self, dispatched = NewFrame();
        self:Apply(View());
        self:Hide();
        self:Apply(View({ scroll = 5 }));
        check(self:IsShown(), "it stayed down against a model that says it is up");
        check(Sent(dispatched) == "CloseHelp", "sent " .. Sent(dispatched));
    end);

    ---------------------------------------------------------------------------
    -- The changelog counts as read once it is on screen
    ---------------------------------------------------------------------------

    --- Runs `fn` with the core's `MarkChangelogSeen` counting, and answers how many times it was called.
    local function Marks(fn)
        local real, marks = DebindUI.Core.MarkChangelogSeen, 0;
        DebindUI.Core.MarkChangelogSeen = function() marks = marks + 1; end;
        local ok, err = pcall(fn);
        DebindUI.Core.MarkChangelogSeen = real;
        check(ok, tostring(err));
        return marks;
    end

    test("the changelog page is marked read when the draw has put it on screen, and no other page is", function()
        check(Marks(function()
            local self = NewFrame();
            self:Apply(View({ topic = "changelog" }));
            check(self:IsShown(), "the page is not on screen");
        end) == 1, "the changelog on screen was not marked once");
        check(Marks(function()
            local self = NewFrame();
            self:Apply(View({ topic = "ordering" }));
        end) == 0, "another page was marked");
    end);

    -- The client's sweep of UISpecialFrames can take the window down on the way out of a loading screen, and a
    -- number raised for a page nobody saw is a page nobody gets (showing-the-changelog-on-login.md).
    test("a changelog page the client took down before it was on screen is not marked", function()
        check(Marks(function()
            local self = NewFrame();
            function self:Show() end;
            self:Apply(View({ topic = "changelog" }));
            check(not self:IsShown(), "the premise: the window is down");
        end) == 0, "a page that was not on screen was marked");
    end);

    test("a changelog page shown under a hidden parent is not on screen and is not marked", function()
        check(Marks(function()
            local self = NewFrame();
            self.parentHidden = true;
            self:Apply(View({ topic = "changelog" }));
            check(self:IsShown() and not self:IsVisible(), "the premise: shown, and not on screen");
        end) == 0, "a page nobody could see was marked");
    end);

    -- The model does not change when the parent shows again, so no draw follows: the window's own OnShow, which
    -- the client runs inside that Show, is what finds the page on screen.
    test("a changelog page drawn under a hidden parent is marked when the parent shows again", function()
        check(Marks(function()
            local self = NewFrame();
            self.parentHidden = true;
            self:Apply(View({ topic = "changelog" }));
            self.parentHidden = false;
            self:OnShow();
        end) == 1, "the page that came on screen was not marked once");
        check(Marks(function()
            local self = NewFrame();
            self.parentHidden = true;
            self:Apply(View({ topic = "changelog" }));
            self:OnShow();
        end) == 0, "an OnShow with the page still off screen marked it");
        check(Marks(function()
            local self = NewFrame();
            self:Apply(View({ topic = "ordering" }));
            self:OnShow();
        end) == 0, "an OnShow over another page marked the changelog");
    end);

    test("the reader who opens the changelog from the picker has read it, and a closed window has not", function()
        check(Marks(function()
            local self = NewFrame();
            self:Apply(View({ topic = "ordering" }));
            self:Apply(View({ topic = "changelog" }));
        end) == 1, "the page swapped in was not marked");
        check(Marks(function()
            local self = NewFrame();
            self:Apply(View({ topic = "changelog" }));
            self:Apply({ shown = false });
        end) == 1, "closing marked it again");
    end);

    ---------------------------------------------------------------------------
    -- The (i) that leads to a page (DebindUIHelpLinkTemplate)
    ---------------------------------------------------------------------------

    local function NewLink(size)
        local highlight = Stub();
        local link = Mixin(Stub({
            iconSize = size,
            HelpI = Stub(),
            highlight = highlight,
            GetHighlightTexture = function() return highlight; end,
        }), DebindUIHelpLinkMixin);
        return link;
    end

    test("the (i) is its icon's size, ring and button included", function()
        local link = NewLink(24);
        link:OnLoad();
        check(link.calls.SetSize[1] == 24 and link.calls.SetSize[2] == 24, "the button");
        check(link.HelpI.calls.SetSize[1] == 24, "the icon");
        check(link.highlight.calls.SetSize[1] == 24, "the ring");
    end);

    test("a press hands its page to the press the owner gave, and takes its tooltip down", function()
        local link = NewLink(28);
        local got = {};
        link:SetPage("custom-macro", function(page) got[#got + 1] = page; end);
        link:OnEnter();
        check(GameTooltip:IsOwned(link) and GameTooltip.shown, "no tooltip stood for the (i)");
        link:OnClick();
        check(#got == 1 and got[1] == "custom-macro", "the press got " .. table.concat(got, ","));
        check(not GameTooltip.shown, "the tooltip stayed over the page");
    end);

    test("the tooltip says the page's title and that it can be read", function()
        local link = NewLink(28);
        link:SetPage("ordering", function() end);
        link:OnEnter();
        local lines = GameTooltip.lines;
        check(lines[1].text == DebindUI.Help.TitleOf("ordering"), "title: " .. tostring(lines[1].text));
        check(lines[2].text == DebindPrivate.L["HELP_TIP_OPEN"], "second line: " .. tostring(lines[2].text));
        link:OnLeave();
        check(not GameTooltip.shown, "the tooltip stayed after the cursor left");
    end);

    test("an (i) the cursor leaves does not take down a tooltip that is another frame's", function()
        local link, other = NewLink(28), {};
        link:SetPage("ordering", function() end);
        link:OnEnter();
        GameTooltip:SetOwner(other, "ANCHOR_RIGHT");
        link:OnLeave();
        check(GameTooltip:IsOwned(other), "the other owner's tooltip was taken down");
    end);

    -- Help is read so the spec fails to load, not to run, if the model's name moves.
    check(Help ~= nil, "no Help model");

    return T;
end
