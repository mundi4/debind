-- **What an action is called** (`NameAndIconForAction`). No WoW client needed.
--
-- A broken action is reached the way a stored one is: the load turns it into `INVALID`
-- (`SanitizeAction`), and what it was rides in `formerly`.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local LLL = DebindPrivate.L;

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

    local ME = "Player-1-NAMES";

    --- The actions as the load leaves them, in the order they were stored.
    local function Load(actions)
        _G.UnitGUID = function() return ME; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    local function BareName(action)
        return select(3, DebindPrivate.NameAndIconForAction(action));
    end

    --- **A broken action is named by what it was** (`SanitizeAction`, section 6-6 item 2 of
    --- `sanitizing-actions-with-one-function.md`): the old type's own name where this build has one.
    test("a broken action is named by what it was", function()
        local loaded = Load({ { type = Constants.MACRO, value = 4, key = "F1", seq = 1 } })[1];
        check(loaded and loaded.type == Constants.INVALID, "the action did not load as a broken one");
        local name = BareName(loaded);
        check(name == LLL["TYPE_MACRO"] .. " 4", "named " .. tostring(name));
    end);

    --- **What it was came from somebody else's string**, so it is named as text: a `|` is the
    --- client's markup, and a long body would run past one line.
    test("a broken action's old type and value are text, on one short line", function()
        local loaded = Load({
            { type = "|cffff0000bad", value = "|Hitem:1|h[x]|h", key = "F1", seq = 1 },
            { type = "zz", value = string.rep("a", 200) .. "\nsecond line", key = "F2", seq = 1 },
        });
        local marked = BareName(loaded[1]);
        check(marked == "||cffff0000bad ||Hitem:1||h[x]||h", "markup reached the name: " .. tostring(marked));
        local long = BareName(loaded[2]);
        check(#long < 100, "a long value made a name of " .. #long .. " bytes");
        check(not long:find("\n", 1, true), "the name broke onto a second line");
    end);

    --- An on/off/toggle action out of somebody else's string holds any text as its target.
    test("the switch an on/off/toggle action names is text in the action's name", function()
        for _, actionType in ipairs({ Constants.SETSWITCH_ON, Constants.SETSWITCH_OFF, Constants.SETSWITCH_TOGGLE }) do
            local loaded = Load({ { type = actionType, value = "$|cffff0000x|r", key = "F1", seq = 1 } })[1];
            local name = DebindPrivate.NameAndIconForAction(loaded);
            check(name == LLL["TYPE_" .. actionType:upper()]:format("$||cffff0000x||r"), actionType .. " is named " .. tostring(name));
        end
    end);

    test("a switch's name is cut past what a name may hold, and never where the profile has the switch", function()
        Load({});
        local Plain = DebindPrivate.PlainSwitchName;
        local fits = "$" .. string.rep("a", Constants.MAX_SWITCH_NAME_LETTERS);
        check(Plain(fits) == fits, "a name within the limit came out as " .. Plain(fits));
        check(Plain(fits .. "a") == fits .. "...", "a longer one came out as " .. Plain(fits .. "a"));
        -- A cut made after the doubling could split a pair and leave one mark live.
        local markup = "$" .. string.rep("|", 60);
        check(Plain(markup) == "$" .. string.rep("|", Constants.MAX_SWITCH_NAME_LETTERS + 1) .. "...", "marks came out as " .. Plain(markup));

        local stored = "$" .. string.rep("b", 60);
        _G.DebindVars.switches = { account = { GENERAL = { [0] = { [stored] = { mode = DebindPrivate.SWITCH_DEFAULTS.mode } } } } };
        DebindPrivate.InitDB();
        check(Plain(stored) == stored, "a switch the profile has was cut to " .. Plain(stored));
        check(Plain(stored .. "c") ~= stored .. "c", "one it does not have was not cut");
    end);

    --- A value is the stored text wherever the client finds nothing by it, and the action may have come in
    --- somebody else's string. What is stored is what the key looks up, so it stays.
    test("a value that stands in for a name is text, and is stored as it came", function()
        local raw, plain = "|cffff0000x|r", "||cffff0000x||r";
        for _, actionType in ipairs({ Constants.SPELL, Constants.ITEM, Constants.MACRO, Constants.COMMAND, Constants.ACTIONBUTTON }) do
            local loaded = Load({ { type = actionType, value = raw, key = "F1", seq = 1 } })[1];
            check(BareName(loaded) == plain, actionType .. " is named " .. tostring(BareName(loaded)));
            check(loaded.value == raw, actionType .. " now holds " .. tostring(loaded.value));
        end
        local pinned = Load({ { type = Constants.SPELL, value = "Rejuvenation", pinnedSpell = raw, key = "F1", seq = 1 } })[1];
        DebindPrivate.Client.SPELLS_HAVE_RANKS = true;
        local ok, name = pcall(BareName, pinned);
        DebindPrivate.Client.SPELLS_HAVE_RANKS = false;
        check(ok and name == plain, "a held rank is named " .. tostring(name));
    end);

    test("a custom macro in the profile is named as its name was typed, colours included", function()
        local loaded = Load({ { type = Constants.MACROTEXT, value = "/say hi", name = "|cffff0000Mine|r", key = "F1", seq = 1 } })[1];
        check(BareName(loaded) == "|cffff0000Mine|r", "named " .. tostring(BareName(loaded)));
    end);

    --- A stored entry's names go through it on every read of the entry.
    test("an action's text made plain a second time stays the same", function()
        local Plain = DebindPrivate.PlainActionText;
        check(Plain("a||b") == "a||b", "a bar the edit box had made safe came out as " .. Plain("a||b"));
        check(Plain("a|||cx") == "a||||cx", "a live bar behind a safe one came out as " .. Plain("a|||cx"));
        for _, text in ipairs({ "|cffff0000x|r\n", string.rep("|", 301), string.rep("ab ", 100), string.rep("a", 95) .. " |cdef", "a" .. string.rep("|", 299), "  " }) do
            local once = Plain(text);
            check(Plain(once) == once, "once " .. once .. ", twice " .. Plain(once));
            check(not once:gsub("||", ""):find("[|%c]"), "markup is left in " .. once);
            check(#once <= 100, "it is " .. #once .. " letters long");
        end
    end);

    --- **Every type has a row**, `false` included: a window registers what the table names and
    --- nothing else, so a type missing from it would have its names never followed, with nothing to say so.
    test("every action type says which events move its name and icon, and no other type is named", function()
        local events = DebindPrivate.NAME_AND_ICON_EVENTS;
        for actionType in pairs(Constants.VALUE_SHAPES) do
            local row = events[actionType];
            local isList = type(row) == "table" and #row > 0;
            check(row == false or isList, "no row for " .. tostring(actionType));
            for _, event in ipairs(isList and row or {}) do
                check(type(event) == "string" and event:match("^[A-Z_]+$"), tostring(actionType) .. " names " .. tostring(event));
            end
        end
        for actionType in pairs(events) do
            check(Constants.VALUE_SHAPES[actionType] ~= nil, "a row for " .. tostring(actionType) .. ", which is no type");
        end
    end);

    test("the event list a window registers holds every event the table names, once, and nothing else", function()
        local named = {};
        for _, row in pairs(DebindPrivate.NAME_AND_ICON_EVENTS) do
            if (type(row) == "table") then
                for _, event in ipairs(row) do
                    named[event] = true;
                end
            end
        end
        local listed = {};
        for _, event in ipairs(DebindPrivate.NAME_AND_ICON_EVENT_LIST) do
            check(not listed[event], event .. " is listed twice");
            check(named[event], event .. " is listed and no row names it");
            listed[event] = true;
        end
        for event in pairs(named) do
            check(listed[event], event .. " is named and not listed");
        end
    end);

    return T;
end
