-- **The overview's selection rule** (`Selection.lua`): where SHIFT measures from, what a heading
-- stands for, and when an anchor lets go. The two lists hand the rule what they draw as an array,
-- so the column is written out here in the shape the left column draws it: a heading carrying its
-- group's rows, the rows under it, and a spacer between two groups.
--
-- **Pressing and drawing are not asked.** Which press reaches which function is the window's, and
-- what a picked row looks like is not a thing a test holds.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local Selection = DebindPrivate.DebindUI.Selection;

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        Selection.Fold(nil);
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

    local ME = "Player-1-SELECTION";

    --- Three key groups in the general layer, the middle one holding two rows, and the profile's own
    --- tables for them by spell id. The group anchor is let go by walking the profile, so the rows
    --- have to be the tables it holds.
    local function PlantThreeGroups()
        _G.UnitGUID = function() return ME; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = {
                    { type = Constants.SPELL, value = 1, key = "CTRL-ALT-F5", seq = 1 },
                    { type = Constants.SPELL, value = 2, key = "CTRL-ALT-F6", seq = 1,
                        conditions = { combat = true } },
                    { type = Constants.SPELL, value = 3, key = "CTRL-ALT-F6", seq = 2 },
                    { type = Constants.SPELL, value = 4, key = "CTRL-ALT-F7", seq = 1 },
                } } },
                [ME] = { [Constants.PLAYER_CLASS] = {} },
            },
            characters = { [ME] = {} },
            migrated = {},
        };
        DebindPrivate.InitDB();

        local byValue = {};
        for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
            for _, action in layer:Enumerate() do
                byValue[action.value] = action;
            end
        end
        return byValue[1], byValue[2], byValue[3], byValue[4];
    end

    local function Row(action)
        return { row = { action = action } };
    end

    local function Heading(key, ...)
        local rows = {};
        for i = 1, select("#", ...) do
            rows[i] = { action = (select(i, ...)) };
        end
        return { isHeader = true, key = key, rows = rows };
    end

    --- The left column as drawn: heading, rows, a spacer before every heading but the first.
    --- `hidden` leaves a group out, the way a search does.
    local function Column(a, b1, b2, c, hidden)
        local groups = {
            { heading = Heading("CTRL-ALT-F5", a), actions = { a } },
            { heading = Heading("CTRL-ALT-F6", b1, b2), actions = { b1, b2 } },
            { heading = Heading("CTRL-ALT-F7", c), actions = { c } },
        };
        local elements, headings, rows = {}, {}, {};
        for _, group in ipairs(groups) do
            if (not (hidden and hidden[group.heading.key])) then
                if (#elements > 0) then
                    elements[#elements + 1] = { isSpacer = true };
                end
                elements[#elements + 1] = group.heading;
                headings[group.heading.key] = group.heading;
                for _, action in ipairs(group.actions) do
                    local row = Row(action);
                    elements[#elements + 1] = row;
                    rows[action] = row;
                end
            end
        end
        return elements, headings, rows;
    end

    --- The picked set, as the sorted spell ids it holds.
    local function Picked(...)
        local ids = {};
        for i = 1, select("#", ...) do
            local action = select(i, ...);
            if (Selection.Has(action)) then
                ids[#ids + 1] = action.value;
            end
        end
        table.sort(ids);
        return table.concat(ids, " ") .. " (" .. Selection.Count() .. ")";
    end

    test("SHIFT measures from the same row each time, so a second SHIFT can shrink the range", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, _, rows = Column(a, b1, b2, c);

        Selection.Toggle(a);
        check(Selection.RangeInColumn(elements, rows[c], false) == "changed", "the range was not taken");
        check(Picked(a, b1, b2, c) == "1 2 3 4 (4)", "across three groups: " .. Picked(a, b1, b2, c));

        check(Selection.RangeInColumn(elements, rows[b1], false) == "changed", "the second range was not taken");
        check(Picked(a, b1, b2, c) == "1 2 (2)", "SHIFT again, the anchor moved: " .. Picked(a, b1, b2, c));
    end);

    test("CTRL+SHIFT keeps what was picked and adds the range", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, _, rows = Column(a, b1, b2, c);

        Selection.Toggle(c);
        Selection.Toggle(a);
        Selection.RangeInColumn(elements, rows[b1], true);
        check(Picked(a, b1, b2, c) == "1 2 4 (3)", "additive: " .. Picked(a, b1, b2, c));
    end);

    test("a heading stands for its whole group at either end of a range", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, headings, rows = Column(a, b1, b2, c);
        local heading = headings["CTRL-ALT-F6"];

        check(Selection.PressGroup(heading) == "changed", "pressing the heading picked nothing");
        check(Picked(a, b1, b2, c) == "2 3 (2)", "pressing the heading: " .. Picked(a, b1, b2, c));
        check(Selection.Current() == b1, "the heading talks about its first row");

        Selection.RangeInColumn(elements, rows[a], false);
        check(Picked(a, b1, b2, c) == "1 2 3 (3)", "SHIFT to the row above: " .. Picked(a, b1, b2, c));
        Selection.RangeInColumn(elements, rows[c], false);
        check(Picked(a, b1, b2, c) == "2 3 4 (3)", "SHIFT to the row below: " .. Picked(a, b1, b2, c));

        -- The other way round: a row anchor, and a heading pressed with SHIFT on the far side.
        Selection.Toggle(a);
        Selection.Toggle(a);
        Selection.RangeInColumn(elements, heading, false);
        check(Picked(a, b1, b2, c) == "1 2 3 (3)", "SHIFT from a row to the heading: " .. Picked(a, b1, b2, c));
    end);

    test("a heading pressed again over its own whole group lets go, and CTRL on it takes the group out", function()
        local a, b1, b2, c = PlantThreeGroups();
        local _, headings = Column(a, b1, b2, c);
        local heading = headings["CTRL-ALT-F6"];

        Selection.PressGroup(heading);
        check(Selection.PressGroup(heading) == "fold", "pressing the heading of the whole selection did not let go");

        Selection.ToggleGroup(heading);
        check(Picked(a, b1, b2, c) == " (0)", "CTRL on a heading whose group was all picked: " .. Picked(a, b1, b2, c));
        -- Half of it picked goes in whole.
        Selection.Toggle(b1);
        Selection.ToggleGroup(heading);
        check(Picked(a, b1, b2, c) == "2 3 (2)", "CTRL on a half-picked group: " .. Picked(a, b1, b2, c));
    end);

    test("a group anchor goes with its group, so the next SHIFT picks only the row pressed", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, headings, rows = Column(a, b1, b2, c);
        Selection.PressGroup(headings["CTRL-ALT-F6"]);

        -- **The group still drawn keeps it.** Without this half, an anchor that is always let go passes.
        local all = { [a] = true, [b1] = true, [b2] = true, [c] = true };
        Selection.Prune(all, function() return nil; end);
        check(Selection.RangeInColumn(elements, rows[c], false) == "changed", "a drawn group anchor was let go");
        check(Picked(a, b1, b2, c) == "2 3 4 (3)", "SHIFT from a drawn group: " .. Picked(a, b1, b2, c));

        Selection.PressGroup(headings["CTRL-ALT-F6"]);
        -- A search narrowed to the first key hides the two-row group, and clearing it brings it back.
        Selection.Prune({ [a] = true }, function() return nil; end);
        check(Selection.RangeInColumn(elements, rows[c], false) == "fold",
            "SHIFT measured from a group the search had let go: " .. Picked(a, b1, b2, c));
    end);

    test("the group anchor is let go even when nothing is picked", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, headings, rows = Column(a, b1, b2, c);
        local heading = headings["CTRL-ALT-F6"];
        Selection.PressGroup(heading);
        Selection.ToggleGroup(heading);
        check(Selection.Count() == 0, "setup: the group is still picked");

        local asked = 0;
        Selection.Prune(nil, function() asked = asked + 1; return { [a] = true }; end);
        check(asked == 1, "what the bin shows was worked out " .. asked .. " times");
        check(Selection.RangeInColumn(elements, rows[c], false) == "fold", "the empty set kept a hidden group's anchor");
    end);

    test("what the bin shows is worked out once a prune, even when nothing narrows it", function()
        local a, b1, b2, c = PlantThreeGroups();
        local elements, headings, rows = Column(a, b1, b2, c);
        Selection.PressGroup(headings["CTRL-ALT-F6"]);

        local asked = 0;
        check(Selection.Prune(nil, function() asked = asked + 1; return nil; end) == false,
            "nothing narrows the bin and something was dropped");
        check(asked == 1, "what the bin shows was worked out " .. asked .. " times");
        check(Selection.RangeInColumn(elements, rows[c], false) == "changed",
            "an unnarrowed bin let the group anchor go");
    end);

    test("SHIFT with no anchor drawn keeps a heading that already is the selection", function()
        local a, b1, b2, c = PlantThreeGroups();

        -- The anchor ends on `a` and the set is the two-row group alone.
        Selection.Toggle(b1);
        Selection.Toggle(b2);
        Selection.Toggle(a);
        Selection.Toggle(a);
        check(Picked(a, b1, b2, c) == "2 3 (2)", "setup: " .. Picked(a, b1, b2, c));

        local elements, headings = Column(a, b1, b2, c, { ["CTRL-ALT-F5"] = true });
        check(Selection.RangeInColumn(elements, headings["CTRL-ALT-F6"], false) == "changed",
            "SHIFT on the heading with no anchor drawn did not pick its group");
        check(Picked(a, b1, b2, c) == "2 3 (2)", "SHIFT on the heading of the picked group: " .. Picked(a, b1, b2, c));
    end);

    test("SHIFT on a row with no anchor drawn picks that row alone", function()
        local a, b1, b2, c = PlantThreeGroups();
        Selection.Toggle(a);
        local elements, _, rows = Column(a, b1, b2, c, { ["CTRL-ALT-F5"] = true });
        check(Selection.RangeInColumn(elements, rows[c], false) == "fold", "a range came out with no anchor drawn");
        check(Selection.RangeInColumn(elements, Row({}), false) == nil, "a row nothing draws was answered");
    end);

    test("the layer list measures from the same row and takes the range in either direction", function()
        local a, b1, b2, c = PlantThreeGroups();
        local list = { { action = a }, { action = b1 }, { action = b2 }, { action = c } };

        Selection.Toggle(b2);
        check(Selection.RangeInList(list, a, false) == "changed", "the range upward was not taken");
        check(Picked(a, b1, b2, c) == "1 2 3 (3)", "upward: " .. Picked(a, b1, b2, c));
        Selection.RangeInList(list, c, false);
        check(Picked(a, b1, b2, c) == "3 4 (2)", "downward from the same anchor: " .. Picked(a, b1, b2, c));
        Selection.Toggle(a);
        Selection.RangeInList(list, b1, true);
        check(Picked(a, b1, b2, c) == "1 2 3 4 (4)", "additive: " .. Picked(a, b1, b2, c));

        -- A group anchor is no row in this list.
        Selection.PressGroup({ key = "CTRL-ALT-F6", rows = { { action = b1 }, { action = b2 } } });
        check(Selection.RangeInList(list, c, false) == "fold", "a group anchor measured a range in the layer list");
    end);

    test("folding onto the one row already picked changes nothing", function()
        local a, b1, b2, c = PlantThreeGroups();
        check(Selection.Fold(a) == true, "the first fold changed nothing");
        check(Selection.Fold(a) == false, "folding onto the same lone row changed the set");
        Selection.Toggle(b1);
        check(Selection.Fold(a) == true, "with two picked the fold changed nothing");
        check(Picked(a, b1, b2, c) == "1 (1)", "after the fold: " .. Picked(a, b1, b2, c));
        check(Selection.Fold(nil) == true and Selection.Fold(nil) == false, "letting go twice");
    end);

    return T;
end
