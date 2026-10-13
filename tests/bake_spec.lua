-- `BakeSnippet` on bodies made to the point, rather than through what ships.
--
-- The snippet golden (`tools/check-snippets.js`) locks the bytes of the bodies written in the source, which only says that
-- those come out the same. What a bake does with a string, a nested argument or a reserved word is
-- asked here, because the user's text reaches a baked body too: a computed switch's expression goes
-- into a judgment body through `%q` (`JudgeLoop.lua`).
return function(DebindPrivate)
    local T = { passed = 0, failures = {} };
    local Constants = DebindPrivate.Constants;
    local Bake = DebindPrivate.BakeSnippet;

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function bakes(body, want)
        local ok, got = pcall(Bake, body);
        if (not ok) then
            error(("raised %s\n  baking %q"):format(tostring(got), body), 2);
        end
        if (got ~= want) then
            error(("got %q\n  want %q"):format(got, want), 2);
        end
    end

    local function raises(body, fragment)
        local ok, err = pcall(Bake, body);
        if (ok) then
            error(("baked to %q, want an error mentioning %q"):format(err, fragment), 2);
        end
        if (not tostring(err):find(fragment, 1, true)) then
            error(("raised %q, want one mentioning %q"):format(tostring(err), fragment), 2);
        end
    end

    -- **Text inside a string is data.** None of these may be read as a token.

    test("a known constant inside a quoted string stays", function()
        bakes([[local s = "a CONSTANTS.MAX_FORM b"]], [[local s = "a CONSTANTS.MAX_FORM b"]]);
    end);

    test("an unknown constant inside a quoted string stays, and raises nothing", function()
        bakes([[local s = 'CONSTANTS.NOPE']], [[local s = 'CONSTANTS.NOPE']]);
    end);

    test("a probe name inside a quoted string stays, and raises nothing", function()
        bakes([[local s = "PROBE.Foo"]], [[local s = "PROBE.Foo"]]);
    end);

    test("an escaped quote does not end the string early", function()
        bakes([[local s = "a\"CONSTANTS.MAX_FORM"]], [[local s = "a\"CONSTANTS.MAX_FORM"]]);
    end);

    test("tokens inside a long string stay", function()
        bakes("local s = [==[PROBE.UnitExists(x) CONSTANTS.MAX_FORM]==]",
            "local s = [==[PROBE.UnitExists(x) CONSTANTS.MAX_FORM]==]");
    end);

    -- **A probe's arguments end at its own closing parenthesis**, not at one inside a string
    -- argument or a nested call.

    test("a probe whose string argument holds parentheses", function()
        bakes([[local c = PROBE.SecureCmdOptionParse("[known:A (B)]")]],
            [[local c = SecureCmdOptionParse("[known:A (B)]")]]);
    end);

    test("a probe whose argument is a call", function()
        bakes("local e = PROBE.UnitExists(f(x))", "local e = UnitExists(f(x))");
    end);

    test("tokens inside a probe's arguments are substituted too", function()
        bakes("x = PROBE.UnitExists(CONSTANTS.MAX_FORM)",
            ("x = UnitExists(%d)"):format(Constants.MAX_FORM));
    end);

    test("a probe that disappears leaves the lines its arguments took", function()
        bakes("PROBE.Winner(\n  f(a,\n  b)) x = 1", "\n\n x = 1");
    end);

    test("a probe that disappears still has its arguments checked", function()
        raises("x = PROBE.Winner(PROBE.Nope(1))", "unknown probe: Nope");
    end);

    -- **`%q` writes a newline as a backslash and a real newline.** The line after it begins inside
    -- the string, and every later line keeps its own answer, so a long string's data line that
    -- opens with `--` is data.

    test("a newline escaped by %q is still counted as a line", function()
        local body = "local a = " .. string.format("%q", "x\ny")
            .. "\nlocal b = [[\n-- data]]\nx = 1";
        bakes(body, body);
    end);

    -- **`PROBE` and `CONSTANTS` are reserved for the tokens.** Anywhere else in code they can only
    -- be a mistake, so the bake refuses them rather than passing them on unreplaced.

    test("a field named CONSTANTS raises", function()
        raises("x = self.CONSTANTS.MAX_FORM", "reserved");
    end);

    test("a name ending in CONSTANTS raises", function()
        raises("x = MYCONSTANTS.MAX_FORM", "reserved");
    end);

    test("a name ending in PROBE raises", function()
        raises("x = XPROBE.UnitExists(a)", "reserved");
    end);

    test("a method named PROBE raises", function()
        raises("x = t:PROBE.UnitExists(a)", "reserved");
    end);

    test("PROBE reached with a colon raises", function()
        raises("x = PROBE:UnitExists(u)", "reserved");
    end);

    test("PROBE indexed with brackets raises", function()
        raises([[x = PROBE["Winner"](i)]], "reserved");
    end);

    test("CONSTANTS with a space before the name raises", function()
        raises("x = CONSTANTS. MAX_FORM", "reserved");
    end);

    test("a local named PROBE raises", function()
        raises("local PROBE = 1", "reserved");
    end);

    test("a longer name that merely contains the word is the body's own", function()
        bakes("x = PROBES + MYPROBE + CONSTANTS_X", "x = PROBES + MYPROBE + CONSTANTS_X");
    end);

    test("the reservation holds in the tools' bake, which leaves constants alone", function()
        local ok, err = pcall(DebindPrivate.BakeSnippetForTools, "x = self.CONSTANTS.MAX_FORM",
            DebindPrivate.SNIPPET_PROBES_LIVE);
        if (ok or not tostring(err):find("reserved", 1, true)) then
            error(("want a reservation error, got %s"):format(ok and ("%q"):format(err) or tostring(err)));
        end
    end);

    test("a token after an operator or a parenthesis is still one", function()
        bakes("x = -CONSTANTS.MAX_FORM + (CONSTANTS.MAX_FORM)",
            ("x = -%d + (%d)"):format(Constants.MAX_FORM, Constants.MAX_FORM));
    end);

    test("a token after `..` is still one", function()
        bakes([[x = "a"..CONSTANTS.MAX_FORM..PROBE.UnitExists(u)]],
            ([[x = "a"..%d..UnitExists(u)]]):format(Constants.MAX_FORM));
    end);

    -- **In code, tokens are replaced and checked**, and comments go. What telling strings apart must
    -- not cost.

    test("a constant in code becomes its value", function()
        bakes("x = CONSTANTS.MAX_FORM", "x = " .. tostring(Constants.MAX_FORM));
    end);

    test("a string constant in code becomes a quoted string", function()
        bakes("x = CONSTANTS.NIL", "x = " .. string.format("%q", Constants.NIL));
    end);

    test("a probe in code becomes its live form", function()
        bakes("if PROBE.UnitExists(u) then end", "if UnitExists(u) then end");
    end);

    test("a probe mapped to false disappears", function()
        bakes("PROBE.Winner(i) x = 1", " x = 1");
    end);

    test("an unknown constant in code raises", function()
        raises("x = CONSTANTS.NOPE", "NOPE");
    end);

    test("an unknown probe in code raises", function()
        raises("PROBE.Nope(x)", "unknown probe: Nope");
    end);

    test("a probe without its argument list raises", function()
        raises("x = PROBE.UnitExists", "followed directly by its argument list");
    end);

    test("a line-leading comment is emptied, tokens and all, and the line stays", function()
        bakes("a = 1\n  -- CONSTANTS.NOPE PROBE.Foo(\nb = 2", "a = 1\n\nb = 2");
    end);

    test("a spaced long-bracket comment is a plain comment, and code follows it", function()
        bakes("-- [[ x\nb = CONSTANTS.MAX_FORM", "\nb = " .. tostring(Constants.MAX_FORM));
    end);

    test("a line-leading long comment raises", function()
        raises("--[[ x\n]]", "long-bracket comment");
    end);

    test("a trailing newline survives", function()
        bakes("a = 1\n", "a = 1\n");
    end);

    test("a comment line inside a long string is data", function()
        bakes("local s = [[\n-- data\n]]", "local s = [[\n-- data\n]]");
    end);

    return T;
end
