-- What the cursor holds, read as the entry a drop makes an action of (`DebindUI/Frames/Cursor.lua`). The cursor
-- is `shim.world.cursor`, the values `GetCursorInfo` returns. Which frame receives the drop and the glow are the
-- client's to show and are not asked. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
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

    --- Puts `...` on the cursor as `GetCursorInfo` returns it.
    local function Hold(...)
        local cursor = shim.world.cursor;
        for k in pairs(cursor) do cursor[k] = nil; end
        for i = 1, select("#", ...) do
            cursor[i] = (select(i, ...));
        end
    end

    local function Is(entry, entryType, value)
        check(entry ~= nil, "no entry");
        check(entry.type == entryType and entry.value == value,
            "the entry was " .. tostring(entry.type) .. " " .. tostring(entry.value));
    end

    test("an empty cursor is no entry", function()
        Hold();
        check(DebindUI.Cursor.Entry() == nil, "an entry came out of an empty cursor");
    end);

    test("a spell is its base spell: the fourth value is climbed", function()
        shim.world.baseSpells[222] = 111;
        Hold("spell", 5, "spell", 222);
        Is(DebindUI.Cursor.Entry(), Constants.SPELL, 111);
        Hold("spell", 5, "spell", 333);
        Is(DebindUI.Cursor.Entry(), Constants.SPELL, 333);
    end);

    test("a macro is its name, never the slot the cursor carries", function()
        shim.world.macros["Heal"] = { name = "Heal", icon = 1, body = "/cast Heal" };
        Hold("macro", 1);
        Is(DebindUI.Cursor.Entry(), Constants.MACRO, "Heal");
    end);

    test("a macro slot with no name is no entry", function()
        Hold("macro", 7);
        check(DebindUI.Cursor.Entry() == nil, "an entry came out of a slot with no macro");
    end);

    test("an item is its id", function()
        Hold("item", 6948, "link");
        Is(DebindUI.Cursor.Entry(), Constants.ITEM, 6948);
    end);

    test("a mount is its id, and the random favourite mount is 0", function()
        Hold("mount", 460);
        Is(DebindUI.Cursor.Entry(), Constants.MOUNT, 460);
        Hold("mount", 268435455);
        Is(DebindUI.Cursor.Entry(), Constants.MOUNT, 0);
    end);

    test("a flyout is its id", function()
        Hold("flyout", 9);
        Is(DebindUI.Cursor.Entry(), Constants.FLYOUT, 9);
    end);

    test("a thing no action is made of is no entry", function()
        Hold("money", 100);
        check(DebindUI.Cursor.Entry() == nil, "an entry came out of money");
    end);

    return T;
end
