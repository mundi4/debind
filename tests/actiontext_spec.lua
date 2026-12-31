-- The words and colours the overview draws an action in (`DebindUI/Frames/ActionText.lua`): the
-- sentence an issue code prints and its colour, a count in words, the names of the cast automatics,
-- of the units and of a bar offset, and the line a specialization condition reads as. No WoW client
-- needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local ActionText = DebindUI.ActionText;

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

    ---------------------------------------------------------------------------
    -- The colour of an issue
    ---------------------------------------------------------------------------

    --- Every issue code. A table under the same prefix is skipped, its value not being a string.
    local function ForEachIssueCode(fn)
        local seen = 0;
        for name, code in pairs(Constants) do
            if (type(name) == "string" and name:match("^BINDING_ISSUE_") and type(code) == "string") then
                seen = seen + 1;
                fn(name, code);
            end
        end
        check(seen > 0, "no issue code found - did the prefix change?");
    end

    -- **One way of drawing**: every issue means the same thing to the key, that
    -- the action is sometimes or always skipped, so every issue is drawn in one colour. `npm run check`
    -- cannot see a colour, so the value that picks it is caught here.
    test("every issue code is drawn in orange", function()
        ForEachIssueCode(function(name, code)
            check(ActionText.IssueColor(code) == _G.ORANGE_FONT_COLOR, name .. " is not orange");
        end);
    end);

    -- A code with no row anywhere is still an issue, and no issue has no colour: a caller writes
    -- `if (color)`.
    test("an unknown code is orange, and nil has no colour", function()
        check(ActionText.IssueColor("NO_SUCH_ISSUE_CODE") == _G.ORANGE_FONT_COLOR, "an unknown code is not orange");
        check(ActionText.IssueColor(nil) == nil, "no issue has a colour");
    end);

    ---------------------------------------------------------------------------
    -- The sentence of an issue
    ---------------------------------------------------------------------------

    -- A code with no string of its own prints the locale's stand-in for a missing key, which is the key.
    test("every issue code has a sentence of its own", function()
        ForEachIssueCode(function(name, code)
            local sentence = ActionText.IssueSentence(code);
            check(type(sentence) == "string" and sentence ~= "" and sentence ~= code and sentence ~= "BINDING_ERROR_" .. code,
                name .. " has no sentence: " .. tostring(sentence));
        end);
    end);

    test("the name handed over is the one the sentence prints", function()
        local sentence = ActionText.IssueSentence(Constants.BINDING_ISSUE_MISSING_MACRO, "DebindNoSuchMacro");
        check(sentence:find("DebindNoSuchMacro", 1, true), "the sentence is " .. sentence);
    end);

    test("a switch's name in a sentence is text, whatever a shared string put in it", function()
        _G.DebindVars = { dbver = Constants.DB_VERSION, layers = {}, characters = {}, migrated = {}, switches = {} };
        DebindPrivate.InitDB();
        local code = Constants.BINDING_ISSUE_UNDEFINED_SWITCH;
        local sentence = ActionText.IssueSentence(code, "$|cffff0000x|r|TInterface\\x:99|t");
        local want = format(DebindPrivate.L["BINDING_ERROR_" .. code], "$||cffff0000x||r||TInterface\\x:99||t");
        check(sentence == want, "the sentence is " .. sentence);
    end);

    test("the name in any other sentence is text too", function()
        local code = Constants.BINDING_ISSUE_MISSING_MACRO;
        local sentence = ActionText.IssueSentence(code, "|cffff0000x|r");
        check(sentence == format(DebindPrivate.L["BINDING_ERROR_" .. code], "||cffff0000x||r"), "the sentence is " .. sentence);
    end);

    -- **A code whose name is the same every time is told it where the caller has none**, so a row that
    -- raises it prints the sentence and never the `%s` in it.
    test("a code with a name of its own prints no %s without one", function()
        for _, code in ipairs({ Constants.BINDING_ISSUE_CONDITION_NEVER_ON_KEY, Constants.BINDING_ISSUE_INVALID_ACTION,
            Constants.BINDING_ISSUE_NOTHING_RUNS }) do
            local sentence = ActionText.IssueSentence(code);
            -- `%s`, and the numbered `%1$s` a sentence with two names in it is written with.
            check(not sentence:find("%%%d*%$?s"), code .. " prints: " .. sentence);
        end
    end);

    ---------------------------------------------------------------------------
    -- A count, the cast automatics and the units
    ---------------------------------------------------------------------------

    test("each thing the addon counts is counted in its own words", function()
        for _, noun in ipairs({ "actions", "keys", "classes", "characters" }) do
            local text = ActionText.CountText(noun, 3);
            check(type(text) == "string" and text:find("3", 1, true), noun .. " counts as " .. tostring(text));
        end
    end);

    test("every cast automatic row has a name, and a row that is none has none", function()
        for _, row in ipairs(DebindPrivate.CAST_AUTOMATIC_ROWS) do
            local label = ActionText.CastAutomaticLabel(row);
            check(type(label) == "string" and label ~= "", row .. " is named " .. tostring(label));
        end
        check(ActionText.CastAutomaticLabel("noSuchRow") == nil, "a row that is none has a name");
    end);

    -- A unit the menu offers and the tooltip names has a name here: one left out would print nothing.
    test("every unit that is offered has a name", function()
        for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
            local label = ActionText.UNIT_LABELS[unit];
            check(label and type(label.name) == "string" and label.name ~= "", unit .. " has no name");
        end
    end);

    ---------------------------------------------------------------------------
    -- The label of a bar offset
    ---------------------------------------------------------------------------

    -- **Offset 5 is named after the skyriding flyout, which camelot does not have and raises for.**
    -- The tooltip line and the condition menu both build these labels, so a raise there stops both.
    test("every bonus bar offset has a label", function()
        for offset = 0, Constants.MAX_BONUSBAR_OFFSET do
            local ok, label = pcall(ActionText.BonusBarLabel, offset);
            check(ok, "offset " .. offset .. " raised: " .. tostring(label));
            check(type(label) == "string" and label:find("^%[bonusbar:" .. offset .. "%]"),
                "offset " .. offset .. " is labelled " .. tostring(label));
        end
    end);

    test("an offset the client has no bar for has no label", function()
        check(ActionText.BonusBarLabel(Constants.MAX_BONUSBAR_OFFSET + 1) == nil, "an offset past the last has a label");
    end);

    ---------------------------------------------------------------------------
    -- The line a specialization condition reads as
    ---------------------------------------------------------------------------

    --- This character's class id (the shim plays a druid).
    local function MyClass()
        return (select(3, UnitClass("player")));
    end

    --- A mask out of specialization indices.
    local function Mask(...)
        local mask = 0;
        for i = 1, select("#", ...) do
            mask = mask + Constants.SpecIndexFlag((select(i, ...)));
        end
        return mask;
    end

    --- A condition holding what `picks` names: a class mapped to a mask keeps that mask, a class
    --- mapped to `true` is held whole, and **every class it does not name holds nothing.**
    local function Pick(picks)
        local specs = {};
        local catalog = DebindPrivate.ClassSpecCatalog();
        for i = 1, #catalog do
            local classID = catalog[i].id;
            local pick = picks[classID];
            if (pick == true) then
                specs[classID] = DebindPrivate.ClassSpecMask(classID);
            else
                specs[classID] = pick or 0;
            end
        end
        return specs;
    end

    --- Those specialization indices of **this character's class**, and nothing else anywhere.
    local function Specs(...)
        return Pick({ [MyClass()] = Mask(...) });
    end

    --- One whole class and nothing else.
    local function ClassSpecs(classID)
        return Pick({ [classID] = true });
    end

    --- **Read with the colour codes stripped.** What each case is about is which names are on the
    --- line and in what order; the colours are the last case.
    local function Line(specs)
        local line = ActionText.SpecConditionText(specs);
        return (line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""));
    end

    -- **The line's cases ask the default client only**: the names they expect are the
    -- specializations of the shim's druid, and the Camelot world answers with its own.
    if (require("wow_shim").world.client == "camelot") then
        return T;
    end

    -- **The reader plays one class, and only that class's specializations can ever fire.** So the
    -- line names those and says the rest by class, and what it drops when it runs out of room is
    -- other classes rather than this one's.
    --
    -- The shim plays a druid, and its classes are warrior, paladin, mage and druid.
    test("this class's specializations are named", function()
        check(Line(Specs(1, 3)) == "Balance, Guardian", "the line came out as " .. Line(Specs(1, 3)));
    end);

    -- **A class picked whole is the class.** Ticking every box under one is what "while I am a
    -- druid" is, and four names take four times the room to say something less. It is also what
    -- keeps the nameless initial specialization out of the middle of a list, where it would read
    -- as a specialization called "None chosen".
    test("this class picked whole comes out as the class", function()
        local whole = ClassSpecs(Constants.CLASS_IDS.DRUID);
        check(Line(whole) == "Druid", "the line came out as " .. Line(whole));
    end);

    test("another class is named by class however much of it was picked", function()
        local set = Pick({ [Constants.CLASS_IDS.MAGE] = Mask(1) });
        check(Line(set) == "Mage", "the line came out as " .. Line(set));
    end);

    -- **Three names fit, and past that the rest go unnamed.** No count on the end: what is named
    -- is specializations on one side and classes on the other, so a number would be counting two
    -- different things at once.
    test("a set wider than the line says so without counting", function()
        local set = Pick({
            [Constants.CLASS_IDS.WARRIOR] = true,
            [Constants.CLASS_IDS.PALADIN] = true,
            [Constants.CLASS_IDS.MAGE] = true,
            [MyClass()] = Mask(1),
        });
        check(Line(set) == format(DebindPrivate.L["LINE_TOOLTIP_SPEC_OVERFLOW"], "Balance, Warrior, Paladin"),
            "the line came out as " .. Line(set));
    end);

    -- **This character's class is never what gets dropped.** Four of a druid's five is one more
    -- than the line otherwise holds, and it is the half the reader can act on.
    test("this class keeps every name even past the limit", function()
        local set = Pick({
            [MyClass()] = Mask(1, 2, 3, 4),
            [Constants.CLASS_IDS.MAGE] = true,
        });
        check(Line(set) == format(DebindPrivate.L["LINE_TOOLTIP_SPEC_OVERFLOW"], "Balance, Feral, Guardian, Restoration"),
            "the line came out as " .. Line(set));
    end);

    -- **Nothing of this class in the set** names the classes it is for, which is what the reader has no
    -- other way to find.
    test("a set holding none of this class names the classes it is for", function()
        local set = Pick({
            [Constants.CLASS_IDS.MAGE] = true,
            [Constants.CLASS_IDS.PALADIN] = true,
        });
        check(Line(set) == "Paladin, Mage", "the line came out as " .. Line(set));
    end);

    -- **A specialization name alone does not say whose it is.** Frost is a mage's and a death
    -- knight's, Holy is a priest's and a paladin's, so the colour is the half of the name that
    -- answers which one was picked.
    test("each name is painted in its class's colour", function()
        local set = Pick({
            [MyClass()] = Mask(1),
            [Constants.CLASS_IDS.MAGE] = true,
        });
        local line = ActionText.SpecConditionText(set);
        local druid = GetClassColorObj("DRUID"):WrapTextInColorCode("Balance");
        local mage = GetClassColorObj("MAGE"):WrapTextInColorCode("Mage");
        check(line == druid .. ", " .. mage, "the line came out as " .. line);
    end);

    ---------------------------------------------------------------------------
    -- The colour of an owner
    ---------------------------------------------------------------------------

    -- The one rule for a class's colour: the client's, the normal font's for a class it has none for, and grey for a
    -- class nobody plays here whatever the client keeps for it. The specialization line reads it too, so a class the
    -- client does not colour is one colour in both. The shim plays no death knight.
    test("a class is painted in the client's colour for it, the normal font's where it has none, and grey where nobody plays it", function()
        check(ActionText.ClassColor("MAGE") == GetClassColorObj("MAGE"), "a class the client colours");
        local real = _G.GetClassColorObj;
        _G.GetClassColorObj = function() return real("MAGE"); end;
        local ok, err = pcall(function()
            check(ActionText.ClassColor("DEATHKNIGHT") == GRAY_FONT_COLOR, "a class nobody plays here, which the client colours");
            check(ActionText.ClassColor("NOTACLASS") == GRAY_FONT_COLOR, "a name that is no class");
        end);
        _G.GetClassColorObj = function() return nil; end;
        local plain = ActionText.ClassColor("MAGE");
        _G.GetClassColorObj = real;
        check(ok, tostring(err));
        check(plain == NORMAL_FONT_COLOR, "a class somebody plays here that the client has no colour for");
    end);

    test("an owner is painted by its key: the account-wide layer's colour, a class's, and white where the class is not known", function()
        check(ActionText.OwnerColor("account") == ActionText.ACCOUNT_COLOR, "the account-wide layer");
        check(ActionText.OwnerColor("MAGE") == ActionText.ClassColor("MAGE"), "a class");
        check(ActionText.OwnerColor(nil) == HIGHLIGHT_FONT_COLOR, "an owner of no class");
        for class in pairs({ WARRIOR = true, PALADIN = true, MAGE = true, DRUID = true }) do
            check(ActionText.OwnerColor(class) ~= ActionText.ACCOUNT_COLOR, "the account's colour is a class's: " .. class);
        end
    end);

    test("a specialization line paints a class the client has no colour for in the normal font's, as a class is painted anywhere", function()
        local real = _G.GetClassColorObj;
        _G.GetClassColorObj = function() return nil; end;
        local ok, line = pcall(function()
            return ActionText.SpecConditionText(Pick({ [MyClass()] = Mask(1), [Constants.CLASS_IDS.MAGE] = true }));
        end);
        _G.GetClassColorObj = real;
        check(ok, tostring(line));
        check(line == NORMAL_FONT_COLOR:WrapTextInColorCode("Balance") .. ", " .. NORMAL_FONT_COLOR:WrapTextInColorCode("Mage"),
            "the line came out as " .. tostring(line));
    end);

    return T;
end
