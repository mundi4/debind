-- The list model every list in the new window shares (`DebindUI/Model/ItemList.lua`, `Selection.lua`)
-- and the overview's way of pressing it (`Overview.Press`): items and groups in drawing order, one
-- elementData per item kept across builds so that ScrollBox can keep the row's frame, and the click
-- rules (plain, CTRL, SHIFT, CTRL+SHIFT, on a row or a heading) carried over from v1's
-- `Debind/Selection.lua`.
--
-- Items are plain tables standing in for actions: the model only ever compares them by identity. The
-- selection sits in a State as the window's does; reads see writes before a Commit, so most tests
-- never commit, and the ones about "did it change" do.

return function(DebindPrivate, _, ctx)
    -- A plain press on a key list row goes to its item's layer, which is asked of the profile.
    DebindPrivate.InitDB();
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local State, Selection, ItemList, Overview, Derive = DebindUI.State, DebindUI.Selection, DebindUI.ItemList,
        DebindUI.Overview, DebindUI.Derive;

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

    local function Items(n)
        local items = {};
        for i = 1, n do
            items[i] = { name = "item" .. i, layerID = 1 };
        end
        return items;
    end

    local CTRL, SHIFT, BOTH = { ctrl = true }, { shift = true }, { ctrl = true, shift = true };

    --- A model with the overview's two lists and its selection, and the calls a test makes on it. Each
    --- list is a real derive function (`Derive.New`) whose source hands out whatever groups the test last
    --- set, with an input that moves each time it sets them; a list never set holds nothing. The picks
    --- held in a list are the overview's own (`Overview.Picked`). `exists` answers whether an
    --- item is still in the data; everything is, until a test says not.
    local function NewLists()
        local gone, goneGroups = {}, {};
        local groups, versions = {}, {};
        local function Source(name)
            return {
                name = name,
                inputs = function() return versions[name]; end,
                build = function(_, previous) return ItemList.Build(previous, groups[name] or {}); end,
            };
        end
        local model = {
            state = State.New({
                inputs = State.Fixed({ profile = 0 }),
                keyAssign = State.Fixed(DebindUI.KeyAssign.declaration),
                editMacro = State.Fixed(DebindUI.EditMacro.declaration),
                catalog = State.Fixed(DebindUI.Catalog.declaration),
                staticPopup = State.Fixed(DebindUI.StaticPopup.declaration),
                bindMode = State.Fixed(DebindUI.BindMode.declaration),
                switches = State.Fixed(DebindUI.Switches.declaration),
                storage = State.Fixed(DebindUI.Storage.declaration),
                add = State.Fixed(DebindUI.StorageAdd.declaration),
                copy = State.Fixed(DebindUI.StorageCopy.declaration),
                overview = State.Fixed({ layer = 1, accountBase = 1, selection = Selection.Declaration(), menuRequest = State.NONE,
                    layerReveal = State.NONE, keyReveal = State.NONE }),
            }),
            exists = function(item) return not gone[item]; end,
            groupExists = function(listName, group) return not goneGroups[listName .. ":" .. group]; end,
            lists = {
                layerList = Derive.New(Source("layerList")),
                keyList = Derive.New(Source("keyList")),
            },
        };
        local overview = model.state.overview;
        local L = { model = model, sel = overview.selection, gone = gone, goneGroups = goneGroups };
        local ProfileChanged = DebindUI.NewStore().handlers.ProfileChanged.run;

        function L.Built(name)
            return model.lists[name](model);
        end

        --- Builds the list at once, as the draw after the change would.
        function L.SetGroups(name, listGroups)
            groups[name] = listGroups;
            versions[name] = (versions[name] or 0) + 1;
            L.Built(name);
        end

        function L.SetItems(name, items)
            L.SetGroups(name, { { items = items } });
        end

        --- Whether the set holds exactly `keys`, no more and no fewer.
        function L.SetIs(keys)
            local want, n = {}, 0;
            for _, key in ipairs(keys) do
                want[key] = true;
            end
            for key in L.sel.set:Enumerate() do
                if (not want[key]) then
                    return false;
                end
                n = n + 1;
            end
            return n == #keys;
        end

        --- Which of `items` the picks held in a list hold, as "1,3,4".
        function L.Held(items)
            local picked, out = Overview.Picked(model), {};
            for i, item in ipairs(items) do
                if (picked.has[item]) then
                    out[#out + 1] = tostring(i);
                end
            end
            return table.concat(out, ",");
        end

        function L.Elements(name)
            return L.Built(name).elements;
        end

        function L.ElementOf(name, item)
            return L.Built(name).itemData[item];
        end

        function L.HeaderOf(name, id)
            return L.Built(name).headerData[id];
        end

        --- A press on `elementData`'s row, named by its key as the binder hands it on (ListBinder.lua).
        function L.Press(name, elementData, modifiers)
            local key = elementData.kind == "header" and elementData.group or elementData.item;
            Overview.Press(model, name, elementData.kind, key, modifiers);
        end

        --- The profile moved, as the store's handler for it takes it.
        function L.ProfileChanged()
            ProfileChanged(model);
        end

        --- Which of `items` are picked, as "1,3,4".
        function L.Picked(items)
            local out = {};
            for i, item in ipairs(items) do
                if (L.sel.set:Has(item)) then
                    out[#out + 1] = tostring(i);
                end
            end
            return table.concat(out, ",");
        end

        return L;
    end

    ---------------------------------------------------------------------------
    -- elementData
    ---------------------------------------------------------------------------

    test("an item keeps the same elementData across a rebuild", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        local before = L.ElementOf("layerList", items[2]);
        L.SetItems("layerList", { items[3], items[2], items[1] });
        check(L.ElementOf("layerList", items[2]) == before, "a new elementData for the same item");
        check(L.Elements("layerList")[2] == before, "not in its new place");
    end);

    test("a heading keeps the same elementData across a rebuild", function()
        local items = Items(2);
        local L = NewLists();
        L.SetGroups("layerList", { { id = "F1", items = { items[1] } }, { id = "F2", items = { items[2] } } });
        local before = L.HeaderOf("layerList", "F2");
        L.SetGroups("layerList", { { id = "F2", items = { items[2], items[1] } } });
        check(L.HeaderOf("layerList", "F2") == before, "a new elementData for the same group");
        check(L.HeaderOf("layerList", "F1") == nil, "a group that is gone still drawn");
    end);

    test("two lists give the same item their own elementData", function()
        local items = Items(1);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.SetItems("keyList", items);
        check(L.ElementOf("layerList", items[1]) ~= L.ElementOf("keyList", items[1]), "shared");
    end);

    test("groups draw as a heading followed by its items", function()
        local items = Items(3);
        local L = NewLists();
        L.SetGroups("layerList", { { id = "A", items = { items[1], items[2] } }, { id = "B", items = { items[3] } } });
        local kinds = {};
        for _, e in ipairs(L.Elements("layerList")) do
            kinds[#kinds + 1] = e.kind == "header" and e.group or e.item.name;
        end
        check(table.concat(kinds, " ") == "A item1 item2 B item3", table.concat(kinds, " "));
    end);

    test("a rebuild does not change the elementData the previous build handed out", function()
        local items = Items(3);
        local L = NewLists();
        L.SetGroups("layerList", { { id = "A", items = { items[1], items[2] } }, { id = "B", items = { items[3] } } });
        local seen = {};
        for _, e in ipairs(L.Elements("layerList")) do
            local copy = {};
            for k, v in pairs(e) do
                copy[k] = v;
            end
            seen[e] = copy;
        end
        L.SetGroups("layerList", { { id = "B", items = { items[3], items[1] } }, { id = "A", items = { items[2] } } });
        for e, copy in pairs(seen) do
            for k, v in pairs(e) do
                check(copy[k] == v, "field " .. tostring(k) .. " of an old elementData changed");
            end
        end
    end);

    test("an item gone from the list and back gets a fresh elementData", function()
        local items = Items(2);
        local L = NewLists();
        L.SetItems("layerList", items);
        local before = L.ElementOf("layerList", items[2]);
        L.SetItems("layerList", { items[1] });
        L.SetItems("layerList", items);
        check(L.ElementOf("layerList", items[2]) ~= before, "the cache kept an item the list had dropped");
    end);

    test("a group with no items draws no heading", function()
        local items = Items(1);
        local built = ItemList.Build(nil, { { id = "A", items = {} }, { id = "B", items = items } });
        check(built.headerData.A == nil, "a heading stands over no rows");
        check(#built.elements == 2 and built.elements[1] == built.headerData.B, "elements: " .. #built.elements);
    end);

    test("a duplicate is blamed on the code that listed it", function()
        local items = Items(1);
        -- Not a tail call: a tail call takes this frame off the stack, and the error would have no
        -- caller here to name.
        local function ListTwice()
            local built = ItemList.Items(nil, { items[1], items[1] });
            return built;
        end
        local ok, err = pcall(ListTwice);
        check(not ok, "no error");
        check(tostring(err):find("itemlist_spec", 1, true), "error: " .. tostring(err));
    end);

    test("a build does not follow a group's items table edited after it", function()
        local items = Items(3);
        local L = NewLists();
        local groupItems = { items[1], items[2] };
        L.SetGroups("keyList", { { id = "A", items = groupItems } });
        groupItems[3] = items[3];
        L.Press("keyList", L.HeaderOf("keyList", "A"));
        check(L.Picked(items) == "1,2", "picked what the build does not draw: " .. L.Picked(items));
    end);

    test("a build holds what its source said about each group, and not the source's table", function()
        local info = { key = "F1" };
        local built = ItemList.Build(nil, {
            { id = "A", items = Items(1), info = info },
            { id = "B", items = Items(1) },
        });
        info.key = "F2";
        check(built.groupInfo.A.key == "F1", "the build follows the source's table: " .. tostring(built.groupInfo.A.key));
        check(built.groupInfo.B ~= nil and next(built.groupInfo.B) == nil, "a group given nothing holds something");
    end);

    test("an item listed twice is an error", function()
        local items = Items(1);
        local ok, err = pcall(ItemList.Build, nil, { { id = "A", items = items }, { id = "B", items = items } });
        check(not ok, "no error");
        check(tostring(err):find("twice", 1, true), "error: " .. tostring(err));
    end);

    test("a group listed twice is an error even when one listing is empty", function()
        local items = Items(1);
        for _, groups in ipairs({
            { { id = "A", items = items }, { id = "A", items = {} } },
            { { id = "A", items = {} }, { id = "A", items = items } },
        }) do
            local ok, err = pcall(ItemList.Build, nil, groups);
            check(not ok, "no error");
            check(tostring(err):find("twice", 1, true), "error: " .. tostring(err));
        end
    end);

    test("a group listed twice is an error", function()
        local items = Items(2);
        local ok, err = pcall(ItemList.Build, nil,
            { { id = "A", items = { items[1] } }, { id = "A", items = { items[2] } } });
        check(not ok, "no error");
        check(tostring(err):find("twice", 1, true), "error: " .. tostring(err));
    end);

    -- The list is left as it was: the inputs a failed build was asked for are not taken as built from, and
    -- the build it failed to replace is the one the next build starts from.
    test("a list built over an item listed twice raises at every pull, and the next build keeps the rows of the one before", function()
        local items = Items(2);
        local L = NewLists();
        L.SetItems("layerList", items);
        local before = L.ElementOf("layerList", items[1]);
        check(not pcall(L.SetItems, "layerList", { items[1], items[1] }), "no error");
        check(not pcall(L.Built, "layerList"), "a second pull over the same groups raised nothing");
        L.SetItems("layerList", items);
        check(L.ElementOf("layerList", items[1]) == before, "the build after the error did not start from the one before it");
    end);

    ---------------------------------------------------------------------------
    -- clicks on rows
    ---------------------------------------------------------------------------

    test("a plain click picks that row alone", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[2]));
        check(L.Picked(items) == "2", L.Picked(items));
        check(L.sel.current == items[2], "current");
    end);

    -- The selection only: the same press asks the other list to show the row again (debindui_spec).
    test("a plain click on the one row already picked leaves the selection as it was", function()
        local items = Items(2);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.model.state:Commit();
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        check(L.sel:Commit() == false, "the selection committed as a change");
    end);

    test("a plain click on one of several picked folds onto it", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        L.Press("layerList", L.ElementOf("layerList", items[2]));
        check(L.Picked(items) == "2", L.Picked(items));
    end);

    test("CTRL takes a row in and out, and the row stays current when it goes out", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), CTRL);
        check(L.Picked(items) == "1,3", L.Picked(items));
        L.Press("layerList", L.ElementOf("layerList", items[3]), CTRL);
        check(L.Picked(items) == "1", L.Picked(items));
        check(L.sel.current == items[3], "current moved off the row CTRL just pressed");
    end);

    test("SHIFT measures from the same row each time, so a second SHIFT can shrink the range", function()
        local items = Items(5);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[2]));
        L.Press("layerList", L.ElementOf("layerList", items[5]), SHIFT);
        check(L.Picked(items) == "2,3,4,5", L.Picked(items));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        check(L.Picked(items) == "2,3", L.Picked(items));
        L.Press("layerList", L.ElementOf("layerList", items[1]), SHIFT);
        check(L.Picked(items) == "1,2", "upwards: " .. L.Picked(items));
    end);

    test("CTRL+SHIFT keeps what was picked and adds the range", function()
        local items = Items(6);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[4]), CTRL);
        L.Press("layerList", L.ElementOf("layerList", items[6]), BOTH);
        check(L.Picked(items) == "1,4,5,6", L.Picked(items));
    end);

    test("SHIFT with no anchor in this list picks that row alone", function()
        local items, other = Items(3), Items(1);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.SetItems("keyList", other);
        L.Press("keyList", L.ElementOf("keyList", other[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        check(L.Picked(items) == "3", L.Picked(items));
        check(not L.sel.set:Has(other[1]), "the row in the other list stayed picked");
    end);

    test("a row anchor is measured from in the other list that draws the same item", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.SetItems("keyList", items);
        L.Press("keyList", L.ElementOf("keyList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        check(L.Picked(items) == "1,2,3", L.Picked(items));
    end);

    test("CTRL picks across lists sharing one selection", function()
        local items, other = Items(2), Items(1);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.SetItems("keyList", other);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("keyList", L.ElementOf("keyList", other[1]), CTRL);
        check(L.SetIs({ items[1], other[1] }), "picked " .. L.Picked(items));
    end);

    -- A list or a kind nothing builds is a press wired wrong, not a row gone in the meantime.
    test("a press on a list or a kind of row there is none of is an error that names it", function()
        local items = Items(1);
        local L = NewLists();
        L.SetItems("layerList", items);
        for _, name in ipairs({ "resultList", "picked" }) do
            local ok, err = pcall(Overview.Press, L.model, name, "item", items[1]);
            check(not ok and tostring(err):find(name .. ", which is no list", 1, true), "no list " .. name .. ": " .. tostring(err));
        end
        local ok, err = pcall(Overview.Press, L.model, "layerList", "heading", items[1]);
        check(not ok and tostring(err):find("heading", 1, true), "an unknown kind: " .. tostring(err));
        check(L.Picked(items) == "", "the selection moved: " .. L.Picked(items));
    end);

    -- The lists a press can name and the lists the picks cover are one table, so a list added to it is
    -- one whose whole group CTRL can take out again.
    test("a list added to the model's lists is one a press names and the picks cover", function()
        local items = Items(2);
        local L = NewLists();
        local version = 1;
        L.model.lists.resultList = Derive.New({
            name = "resultList",
            inputs = function() return version; end,
            build = function(_, previous) return ItemList.Build(previous, { { id = "R", items = items } }); end,
        });
        local heading = L.model.lists.resultList(L.model).headerData.R;
        L.Press("resultList", heading, CTRL);
        check(L.Picked(items) == "1,2" and L.Held(items) == "1,2", "CTRL did not take the group in: " .. L.Picked(items));
        L.Press("resultList", heading, CTRL);
        check(L.sel.set:IsEmpty(), "CTRL did not take the whole group out again: " .. L.Picked(items));
    end);

    -- The press names its row by key, and the list as it is built when the press runs is asked for it:
    -- a write or a walk change ahead of the press in the same flush may have taken it out since the row
    -- was drawn. A frame handing on a row it was never given is the binder's to catch.
    test("a press on a key the list no longer holds does nothing, whatever the press", function()
        local items = Items(3);
        local L = NewLists();
        L.SetGroups("layerList", { { id = "A", items = { items[1], items[2] } }, { id = "B", items = { items[3] } } });
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        local row, heading = L.ElementOf("layerList", items[2]), L.HeaderOf("layerList", "B");
        L.SetGroups("layerList", { { id = "A", items = { items[1] } } });
        for _, pressed in ipairs({ row, heading }) do
            for _, modifiers in ipairs({ false, CTRL, SHIFT, BOTH }) do
                L.Press("layerList", pressed, modifiers or nil);
                check(L.Picked(items) == "1" and L.sel.current == items[1] and L.sel.anchorItem == items[1],
                    "a press on a " .. pressed.kind .. " that is gone, " .. (modifiers and "with a modifier" or "plain")
                    .. ", moved the selection: " .. L.Picked(items));
            end
        end
    end);

    test("a SHIFT range that picks what is already picked commits nothing", function()
        local items = Items(4);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        check(L.model.state:Commit() == true, "the first range was not a change");
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        check(L.model.state:Commit() == false, "the same range again was a change");
        L.Press("layerList", L.ElementOf("layerList", items[2]), SHIFT);
        check(L.model.state:Commit() == true, "a shrunk range was not a change");
    end);

    ---------------------------------------------------------------------------
    -- clicks on headings
    ---------------------------------------------------------------------------

    local function Grouped()
        local items = Items(5);
        local L = NewLists();
        L.SetGroups("keyList", {
            { id = "A", items = { items[1], items[2] } },
            { id = "B", items = { items[3] } },
            { id = "C", items = { items[4], items[5] } },
        });
        return items, L;
    end

    test("a heading picks its whole group, and pressed again over it lets go", function()
        local items, L = Grouped();
        L.Press("keyList", L.HeaderOf("keyList", "C"));
        check(L.Picked(items) == "4,5", L.Picked(items));
        check(L.sel.current == items[4], "current is not the group's first row");
        L.Press("keyList", L.HeaderOf("keyList", "C"));
        check(L.sel.set:IsEmpty(), "still picked: " .. L.Picked(items));
    end);

    -- The set keeps a pick no list holds now, and that pick is not one the reader can see: the group
    -- is still the whole of what is picked.
    test("a heading pressed over its whole group lets go, though the set keeps a pick no list holds", function()
        local items, L = Grouped();
        local hidden = { name = "hidden" };
        L.SetItems("layerList", { hidden });
        L.Press("keyList", L.HeaderOf("keyList", "C"));
        L.Press("layerList", L.ElementOf("layerList", hidden), CTRL);
        L.SetItems("layerList", {});
        check(L.sel.set:Has(hidden) and L.Held(items) == "4,5", "the setup did not leave the group and the hidden pick");
        L.Press("keyList", L.HeaderOf("keyList", "C"));
        check(L.Picked(items) == "" and L.sel.current == nil, "the group was picked again: " .. L.Picked(items));
    end);

    test("CTRL on a heading takes a partly picked group in whole, and a whole one out", function()
        local items, L = Grouped();
        L.Press("keyList", L.ElementOf("keyList", items[4]));
        L.Press("keyList", L.HeaderOf("keyList", "C"), CTRL);
        check(L.Picked(items) == "4,5", L.Picked(items));
        L.Press("keyList", L.HeaderOf("keyList", "C"), CTRL);
        check(L.sel.set:IsEmpty(), L.Picked(items));
    end);

    test("a heading stands for its whole group at either end of a range", function()
        local items, L = Grouped();
        L.Press("keyList", L.HeaderOf("keyList", "C"));
        L.Press("keyList", L.ElementOf("keyList", items[2]), SHIFT);
        check(L.Picked(items) == "2,3,4,5", "anchor on a group: " .. L.Picked(items));
        L.Press("keyList", L.ElementOf("keyList", items[3]));
        L.Press("keyList", L.HeaderOf("keyList", "A"), SHIFT);
        check(L.Picked(items) == "1,2,3", "heading pressed with SHIFT: " .. L.Picked(items));
    end);

    test("SHIFT on a heading with no anchor picks its group, even when it already is the selection", function()
        local items, L = Grouped();
        L.Press("keyList", L.HeaderOf("keyList", "A"));
        -- The same two rows under a new heading: the anchor's group is not drawn, the rows stay picked.
        L.SetGroups("keyList", { { id = "A2", items = { items[1], items[2] } }, { id = "B", items = { items[3] } } });
        check(L.Picked(items) == "1,2", "the rows dropped: " .. L.Picked(items));
        L.Press("keyList", L.HeaderOf("keyList", "A2"), SHIFT);
        check(L.Picked(items) == "1,2", "SHIFT let go: " .. L.Picked(items));
    end);

    test("SHIFT does not measure from a heading in the other list with the same id", function()
        local a, b = Items(3), Items(1);
        local L = NewLists();
        L.SetGroups("layerList", { { id = "F1", items = { a[1] } }, { id = "F2", items = { a[2], a[3] } } });
        L.SetGroups("keyList", { { id = "F1", items = b } });
        L.Press("keyList", L.HeaderOf("keyList", "F1"));
        L.Press("layerList", L.ElementOf("layerList", a[3]), SHIFT);
        check(L.Picked(a) == "3", "measured from the other list's heading: " .. L.Picked(a));
    end);

    ---------------------------------------------------------------------------
    -- picks no list holds, and what is gone from the data
    ---------------------------------------------------------------------------

    -- A search or another layer hides a pick; the set keeps it, and only the picks held in a list (what
    -- a row draws picked, what a bulk action may touch) leave it out while it is hidden.
    test("a pick no list holds stays in the set, out of the picks held, and is held again when a list holds it", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT);
        L.model.state:Commit();
        L.SetItems("layerList", { items[1], items[3] });
        check(L.Held(items) == "1,3", "held while one is hidden: " .. L.Held(items));
        check(L.Picked(items) == "1,2,3", "the set while one is hidden: " .. L.Picked(items));
        L.model.state:Commit();
        check(not L.sel.set:Changed(), "hiding a pick wrote the set");
        L.SetItems("layerList", items);
        check(L.Held(items) == "1,2,3", "held once it is drawn again: " .. L.Held(items));
    end);

    -- As a file explorer's plain click does: a press that replaces the selection (Fold, PickGroup, a SHIFT range
    -- without CTRL) clears the picks no list holds too, and CTRL keeps them.
    test("a press that replaces the selection lets go of a pick no list holds, and CTRL keeps it", function()
        local items = Items(4);
        local presses = {
            { "a plain press", false, function(L) L.Press("layerList", L.ElementOf("layerList", items[2])); end },
            { "SHIFT from an anchor that stands", false, function(L) L.Press("layerList", L.ElementOf("layerList", items[3]), SHIFT); end },
            { "a heading", false, function(L) L.Press("keyList", L.HeaderOf("keyList", "K")); end },
            { "CTRL", true, function(L) L.Press("layerList", L.ElementOf("layerList", items[2]), CTRL); end },
        };
        for _, press in ipairs(presses) do
            local name, keeps, Press = press[1], press[2], press[3];
            local L = NewLists();
            L.SetItems("layerList", items);
            L.SetGroups("keyList", { { id = "K", items = { items[1], items[2] } } });
            L.Press("layerList", L.ElementOf("layerList", items[4]));
            L.Press("layerList", L.ElementOf("layerList", items[1]), CTRL);
            L.SetItems("layerList", { items[1], items[2], items[3] });
            check(L.Picked(items) == "1,4" and L.Held(items) == "1", "the setup left " .. L.Picked(items));
            Press(L);
            check(L.sel.set:Has(items[4]) == keeps, name .. " left the pick no list holds at " .. tostring(L.sel.set:Has(items[4])));
            L.SetItems("layerList", items);
            check(L.Held(items):find("4", 1, true) ~= nil == keeps, name .. ": held once it is drawn again: " .. L.Held(items));
        end
    end);

    test("a pick the other list sharing the selection still holds stays held", function()
        local items, other = Items(2), Items(1);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.SetGroups("keyList", { { id = "K", items = other } });
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("keyList", L.HeaderOf("keyList", "K"), CTRL);
        L.SetItems("layerList", { items[2] });
        check(L.Held(other) == "1", "the other list's pick is not held");
        check(L.Held(items) == "", "a pick no list holds is held: " .. L.Held(items));
        check(L.sel.anchorGroup == "K", "the other list's group anchor was dropped");
    end);

    local function WithoutA(items)
        return { { id = "B", items = { items[3] } }, { id = "C", items = { items[4], items[5] } } };
    end

    local function AllThree(items)
        return {
            { id = "A", items = { items[1], items[2] } },
            { id = "B", items = { items[3] } },
            { id = "C", items = { items[4], items[5] } },
        };
    end

    test("a group anchor hidden whole and drawn again is measured from again", function()
        local items, L = Grouped();
        L.Press("keyList", L.HeaderOf("keyList", "A"));
        L.SetGroups("keyList", WithoutA(items));
        L.Press("keyList", L.ElementOf("keyList", items[5]), SHIFT);
        check(L.Picked(items) == "5", "measured from a group not drawn: " .. L.Picked(items));
        L.SetGroups("keyList", AllThree(items));
        L.Press("keyList", L.HeaderOf("keyList", "A"));
        L.SetGroups("keyList", WithoutA(items));
        L.SetGroups("keyList", AllThree(items));
        L.Press("keyList", L.ElementOf("keyList", items[3]), SHIFT);
        check(L.Picked(items) == "1,2,3", "SHIFT after the group came back: " .. L.Picked(items));
    end);

    test("a group anchor lets go once its group is gone from the data", function()
        local items, L = Grouped();
        L.Press("keyList", L.HeaderOf("keyList", "A"));
        L.goneGroups["keyList:A"] = true;
        L.SetGroups("keyList", WithoutA(items));
        L.ProfileChanged();
        check(L.sel.anchorGroup == nil, "the anchor still names the gone group");
    end);

    test("current stays on an item the lists only stop drawing", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[2]));
        L.SetItems("layerList", { items[1], items[3] });
        L.ProfileChanged();
        check(L.sel.current == items[2], "a search that hid the row took current away");
    end);

    test("a row anchor hidden and drawn again is measured from again", function()
        local items = Items(4);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[2]));
        L.SetItems("layerList", { items[1], items[3], items[4] });
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[4]), SHIFT);
        check(L.Picked(items) == "2,3,4", "SHIFT after the anchor came back: " .. L.Picked(items));
    end);

    -- R5: the set as well as current and the anchor, and only once the profile has moved.
    test("what is gone from the data leaves the set, current and the row anchor once the profile moves", function()
        local items = Items(3);
        local L = NewLists();
        L.SetItems("layerList", items);
        L.Press("layerList", L.ElementOf("layerList", items[1]));
        L.Press("layerList", L.ElementOf("layerList", items[2]), CTRL);
        L.gone[items[2]] = true;
        check(L.sel.current == items[2] and L.sel.set:Has(items[2]), "let go before the profile moved");
        L.SetItems("layerList", { items[1], items[3] });
        L.ProfileChanged();
        check(L.Picked(items) == "1", "picked after the profile moved: " .. L.Picked(items));
        check(L.sel.current == nil, "current still points at the gone item");
        check(L.sel.anchorItem == nil, "the anchor still points at the gone item");
    end);

    -- The catalog folds a group (Model/Catalog.lua): its heading stays as a row, its items are held and
    -- stand as no row.
    test("a folded group keeps its heading and holds its items without a row for them", function()
        local a, b, c = { name = "a" }, { name = "b" }, { name = "c" };
        local built = ItemList.Build(nil, {
            { id = "g1", items = { a, b }, folded = true },
            { id = "g2", items = { c } },
        });
        check(#built.elements == 3, "elements: " .. #built.elements);
        check(built.elements[1].kind == "header" and built.elements[1].group == "g1", "the first row is not g1's heading");
        check(built.elements[2].kind == "header" and built.elements[3].item == c, "g2 is not heading and row");
        check(ItemList.Contains(built, a) and ItemList.Contains(built, b), "a folded item is not held");
        check(built.itemData[a] == nil and built.itemData[b] == nil, "a folded item has a row");
        local items = ItemList.GroupItems(built, built.headerData.g1);
        check(#items == 2 and items[1] == a and items[2] == b, "the folded group's items are not its own");
        local first, last = ItemList.Span(built, built.headerData.g1);
        check(first == 1 and last == 1, "span " .. tostring(first) .. "-" .. tostring(last));
    end);

    test("a group that is not folded is spanned from its first item to its last", function()
        local a, b = { name = "a" }, { name = "b" };
        local built = ItemList.Build(nil, { { id = "g1", items = { a, b } } });
        local first, last = ItemList.Span(built, built.headerData.g1);
        check(first == 2 and last == 3, "span " .. tostring(first) .. "-" .. tostring(last));
    end);

    return T;
end
