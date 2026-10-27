-- The overview's search box, filter menu and sort menu (`DebindUI/Frames/Overview/Narrowing.lua`) as far as
-- they decide anything of their own: what the reader's doing reaches the store as, what a draw does to the
-- box, and what a menu shows before the draw that follows a pick. The widgets are stand-ins that record what
-- was asked of them; the model is `overviewnarrowing_spec`'s.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Controls = DebindUI.NarrowingControls;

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

    local function Dropdown()
        local dropdown = { validated = 0 };
        function dropdown:SetupMenu(generator) self.generator = generator; end
        function dropdown:SetIsDefaultCallback(fn) self.isDefault = fn; end
        function dropdown:SetDefaultCallback(fn) self.reset = fn; end
        function dropdown:ValidateResetState() self.validated = self.validated + 1; end
        return dropdown;
    end

    --- The controls as OnLoad sets them up, and what they sent.
    local function Setup()
        local sent, scripts = {}, {};
        local box = { text = "", focused = false, sets = 0 };
        function box:HookScript(name, fn) scripts[name] = fn; end
        function box:HasFocus() return self.focused; end
        function box:GetText() return self.text; end
        function box:SetText(text)
            self.text = text;
            self.sets = self.sets + 1;
            scripts.OnTextChanged(self);
        end
        local overview = {
            SearchBox = box,
            FilterDropdown = Dropdown(),
            LayerPanel = { SortDropdown = Dropdown() },
        };
        Controls.Init(overview, function(command) sent[#sent + 1] = command; end);
        return overview, sent, scripts;
    end

    local function View(fields)
        local view = {
            searchText = "",
            filters = { { name = "activeLayer", label = "Active", checked = true }, { divider = true },
                { name = "keyed", label = "Keyed", checked = false } },
            filtersAreDefault = false,
            sorts = { { name = "name", checked = true }, { name = "added", checked = false }, { name = "key", checked = false } },
        };
        for key, value in pairs(fields or {}) do
            view[key] = value;
        end
        return view;
    end

    --- A menu description that records what the generator asked of it.
    local function Describe(dropdown)
        local items = {};
        local description = {};
        function description:CreateDivider() items[#items + 1] = { divider = true }; end
        function description:CreateCheckbox(label, isChecked, onPick)
            items[#items + 1] = { label = label, IsChecked = isChecked, Pick = onPick };
        end
        function description:CreateRadio(label, isSelected, onPick)
            items[#items + 1] = { label = label, IsChecked = isSelected, Pick = onPick };
        end
        dropdown.generator(dropdown, description);
        return items;
    end

    local function Types(sent)
        local out = {};
        for i, command in ipairs(sent) do
            out[i] = command.type;
        end
        return table.concat(out, ",");
    end

    test("typing in the box sends the search, and the text a draw sets sends nothing", function()
        local overview, sent, scripts = Setup();
        overview.SearchBox.text = "fire";
        scripts.OnTextChanged(overview.SearchBox);
        check(#sent == 1 and sent[1].type == "OverviewSearch" and sent[1].text == "fire", "typing: " .. Types(sent));
        Controls.Apply(overview, View({ searchText = "frost" }));
        check(overview.SearchBox.text == "frost" and #sent == 1, "a draw's text was taken as typing: " .. Types(sent));
    end);

    test("the clear button's empty text is typing", function()
        local overview, sent = Setup();
        overview.SearchBox:SetText("");
        check(#sent == 1 and sent[1].text == "", "sent " .. Types(sent));
    end);

    test("a draw leaves the box alone while it has focus, and writes the text only when it differs", function()
        local overview = Setup();
        overview.SearchBox.focused = true;
        Controls.Apply(overview, View({ searchText = "other" }));
        check(overview.SearchBox.text == "", "the text under the reader's hands was replaced");
        overview.SearchBox.focused = false;
        Controls.Apply(overview, View({ searchText = "other" }));
        Controls.Apply(overview, View({ searchText = "other" }));
        check(overview.SearchBox.sets == 1, "set " .. overview.SearchBox.sets .. " times");
    end);

    test("the filter menu lists the view's filters and its divider, and a pick sends the opposite at once", function()
        local overview, sent = Setup();
        Controls.Apply(overview, View());
        local items = Describe(overview.FilterDropdown);
        check(#items == 3 and items[2].divider and items[1].label == "Active" and items[3].label == "Keyed", "items");
        check(items[1].IsChecked() == true and items[3].IsChecked() == false, "checked");
        items[3].Pick();
        check(#sent == 1 and sent[1].type == "OverviewFilter" and sent[1].name == "keyed" and sent[1].checked == true,
            "sent " .. Types(sent));
        check(items[3].IsChecked() == true, "not ticked before the draw");
        Controls.Apply(overview, View());
        check(items[3].IsChecked() == false, "the echo outlived the draw");
    end);

    test("before the first draw the menus list nothing and the filter button reads as default", function()
        local overview = Setup();
        check(#Describe(overview.FilterDropdown) == 0 and #Describe(overview.LayerPanel.SortDropdown) == 0, "listed");
        check(overview.FilterDropdown.isDefault() == true, "not default");
    end);

    test("the filter button's reset follows the view and sends the reset", function()
        local overview, sent = Setup();
        Controls.Apply(overview, View({ filtersAreDefault = false }));
        check(overview.FilterDropdown.isDefault() == false, "default with a box unticked");
        Controls.Apply(overview, View({ filtersAreDefault = true }));
        check(overview.FilterDropdown.isDefault() == true and overview.FilterDropdown.validated == 2, "not validated");
        overview.FilterDropdown.reset();
        check(Types(sent) == "ResetOverviewFilters", "sent " .. Types(sent));
    end);

    test("the sort menu is radios in the view's order, the checked one selected, and a pick sends it", function()
        local overview, sent = Setup();
        Controls.Apply(overview, View());
        local items = Describe(overview.LayerPanel.SortDropdown);
        check(#items == 3, "items " .. #items);
        check(items[1].IsChecked() and not items[2].IsChecked() and not items[3].IsChecked(), "selected");
        check(items[3].label == DebindUI.Core.L["SORT_BY_KEY"], "the key sort's label: " .. tostring(items[3].label));
        items[2].Pick();
        check(#sent == 1 and sent[1].type == "OverviewSort" and sent[1].sort == "added", "sent " .. Types(sent));
        check(items[2].IsChecked() and not items[1].IsChecked(), "not selected before the draw");
        items[2].Pick();
        check(#sent == 1, "the same pick twice sent twice");
        Controls.Apply(overview, View());
        check(items[1].IsChecked() and not items[2].IsChecked(), "the echo outlived the draw");
    end);

    return T;
end
