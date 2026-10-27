-- The state object the new window's model is made of (`DebindUI/Model/State.lua`): fields declared
-- up front, writes caught by `__newindex` into a pending table, and one `Commit` that merges them and
-- says which fields changed. Fixed children are state objects of their own; anything else is a value
-- replaced whole.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local State = DebindUI.State;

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

    local function raises(fn, needle)
        local ok, err = pcall(fn);
        check(not ok, "no error");
        check(tostring(err):find(needle, 1, true), "error: " .. tostring(err));
    end

    local function New()
        return State.New({
            count = 0,
            name = State.NONE,
            list = {},
            filters = State.Fixed({ a = true, b = false }),
        });
    end

    test("fields start at their declared values, NONE as nil", function()
        local s = New();
        check(s.count == 0, "count");
        check(s.name == nil, "name");
        check(type(s.list) == "table", "list");
        check(s.filters.a == true and s.filters.b == false, "filters");
    end);

    test("an undeclared field cannot be read or written", function()
        local s = New();
        raises(function() return s.cuont; end, "cuont");
        raises(function() s.cuont = 1; end, "cuont");
        raises(function() s.filters.c = true; end, "c");
    end);

    test("a write is read back before the commit", function()
        local s = New();
        s.count = 3;
        check(s.count == 3, "count " .. tostring(s.count));
        s.name = "x";
        s.name = nil;
        check(s.name == nil, "a nil write read back as " .. tostring(s.name));
    end);

    test("the commit says which fields changed, and only until the next commit", function()
        local s = New();
        s.count = 1;
        check(s:Commit() == true, "commit reported nothing");
        check(s:Changed("count"), "count not changed");
        check(not s:Changed("name"), "name changed");
        check(s:Commit() == false, "an empty commit reported a change");
        check(not s:Changed("count"), "count still changed after an empty commit");
    end);

    test("writing the value already there is not a change", function()
        local s = New();
        s.count = 0;
        check(s:Commit() == false, "reported a change");
        check(not s:Changed("count"), "count changed");
    end);

    test("a field written away and back before the commit is not a change", function()
        local s = New();
        s.count = 1;
        s:Commit();
        s.count = 2;
        s.count = 1;
        check(s:Commit() == false, "reported a change");
        check(not s:Changed("count"), "count changed");
    end);

    test("writing nil over a value is a change, and the value is gone after the commit", function()
        local s = New();
        s.name = "x";
        s:Commit();
        s.name = nil;
        check(s:Commit() == true, "not reported");
        check(s:Changed("name"), "name not changed");
        check(s.name == nil, "name " .. tostring(s.name));
    end);

    test("a change inside a fixed child marks the child changed in its parent", function()
        local s = New();
        s.filters.b = true;
        s:Commit();
        check(s:Changed("filters"), "filters not changed in the parent");
        check(s.filters:Changed("b"), "b not changed in the child");
        check(not s.filters:Changed("a"), "a changed");
        check(s:Changed(), "nothing changed at all");
    end);

    -- The store calls a subscriber again only when a node it reads has moved its revision, so a
    -- change anywhere under a node has to reach that node's revision, and nothing else may move one.
    test("a commit moves the revision of each node it changed and of their parents, and no other", function()
        local s = State.New({
            count = 0,
            a = State.Fixed({ x = 0, picked = State.Fixed({ set = State.Set() }) }),
            b = State.Fixed({ y = 0 }),
        });
        local function Revisions()
            return { root = s:Revision(), a = s.a:Revision(), picked = s.a.picked:Revision(), b = s.b:Revision() };
        end
        local function Moved(before)
            local after, out = Revisions(), {};
            for _, name in ipairs({ "root", "a", "picked", "b" }) do
                if (after[name] ~= before[name]) then
                    out[#out + 1] = name;
                end
            end
            return table.concat(out, " ");
        end
        local before = Revisions();
        s.a.picked.set:Add("item");
        s:Commit();
        check(Moved(before) == "root a picked", "a set's add moved: " .. Moved(before));
        before = Revisions();
        s.b.y = 1;
        s:Commit();
        check(Moved(before) == "root b", "a child's field moved: " .. Moved(before));
        before = Revisions();
        s.count = 1;
        s:Commit();
        check(Moved(before) == "root", "the root's own field moved: " .. Moved(before));
        before = Revisions();
        s.b.y = 1;
        s:Commit();
        check(Moved(before) == "", "a commit that changed nothing moved: " .. Moved(before));
    end);

    test("a fixed child cannot be replaced", function()
        local s = New();
        raises(function() s.filters = {}; end, "filters");
    end);

    test("a value field is replaced whole and seen as a change", function()
        local s = New();
        local before = s.list;
        s.list = { 1 };
        s:Commit();
        check(s:Changed("list"), "list not changed");
        check(s.list ~= before and s.list[1] == 1, "not replaced");
    end);

    test("Enumerate walks every declared field with its value", function()
        local s = New();
        s.count = 2;
        local seen = {};
        for name, value in s:Enumerate() do
            seen[name] = value;
        end
        check(seen.count == 2, "count " .. tostring(seen.count));
        check(seen.filters == s.filters, "filters");
        check(seen.name == nil and seen.list ~= nil, "name/list");
    end);

    test("a field named like a method cannot be declared", function()
        raises(function() State.New({ Commit = 1 }); end, "Commit");
    end);

    ---------------------------------------------------------------------------
    -- set children: keys no declaration can name
    ---------------------------------------------------------------------------

    local function WithSet()
        return State.New({ picked = State.Set(), other = 0 });
    end

    local function Keys(set)
        local out = {};
        for key in set:Enumerate() do
            out[#out + 1] = key.name;
        end
        table.sort(out);
        return table.concat(out, ",");
    end

    test("a set reads its writes before the commit, and the commit reports them", function()
        local s = WithSet();
        local a, b = { name = "a" }, { name = "b" };
        s.picked:Add(a);
        s.picked:Add(b);
        s.picked:Add(a);
        check(Keys(s.picked) == "a,b", "keys " .. Keys(s.picked));
        check(s:Commit() == true, "commit reported nothing");
        check(s:Changed("picked") and s.picked:Changed(), "picked not changed");
        check(not s:Changed("other"), "other changed");
    end);

    test("keys put back as they were before the commit are not a change", function()
        local s = WithSet();
        local a, b, c = { name = "a" }, { name = "b" }, { name = "c" };
        s.picked:Add(a);
        s.picked:Add(b);
        s:Commit();
        s.picked:Add(c);
        s.picked:Remove(c);
        s.picked:Remove(a);
        s.picked:Add(a);
        s.picked:Clear();
        s.picked:Add(b);
        s.picked:Add(a);
        check(Keys(s.picked) == "a,b", "keys " .. Keys(s.picked));
        check(s:Commit() == false, "reported a change");
        check(not s:Changed("picked"), "picked changed");
    end);

    test("Enumerate walks the keys as they read before the commit", function()
        local s = WithSet();
        local a, b, c = { name = "a" }, { name = "b" }, { name = "c" };
        s.picked:Add(a);
        s.picked:Add(b);
        s:Commit();
        s.picked:Remove(a);
        s.picked:Add(c);
        check(Keys(s.picked) == "b,c", Keys(s.picked));
        s:Commit();
        check(Keys(s.picked) == "b,c", "after the commit: " .. Keys(s.picked));
    end);

    test("a set is written only through its methods and cannot be replaced", function()
        local s = WithSet();
        raises(function() s.picked.x = true; end, "Add");
        raises(function() s.picked = {}; end, "picked");
    end);

    test("the object itself holds nothing, so every write reaches __newindex", function()
        local s = New();
        s.count = 1;
        s.count = 2;
        check(next(s) == nil, "the proxy holds a key");
        s:Commit();
        check(s.count == 2, "count " .. tostring(s.count));
    end);

    return T;
end
