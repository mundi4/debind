-- How the specs read a TOC (`toc.lua`), which is what every addon they load comes in by. Its refusals
-- are what keep a spec from running against an addon the game does not build, so each is held here
-- on a TOC of its own.

return function()
    local toc = require("toc");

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

    local BS = string.char(92);

    --- A reader over `files`, keyed by path under "x".
    local function Reader(files)
        return function(path)
            return files[path];
        end;
    end

    local function Raised(fn, ...)
        local ok, err = pcall(fn, ...);
        return not ok and tostring(err) or nil;
    end

    local ADDON = {
        ["x/A.toc"] = table.concat({
            "## Title: A",
            "First.lua",
            "Only.lua [AllowLoadGameType camelot] [ExcludeLoadGameType standard]",
            "#@debug@",
            "## SavedVariables: ADebug",
            "Dev.lua",
            "#@end-debug@",
            "Main.xml",
            "Last.lua",
        }, "\n"),
        ["x/Main.xml"] = '<Ui><Script file="M1.lua"/><!-- <Script file="Gone.lua"/> -->'
            .. '<Include file="Sub' .. BS .. 'Sub.xml"/><Script file="M2.lua"/></Ui>',
        ["x/Sub/Sub.xml"] = '<Ui><Script file="S.lua"/></Ui>',
    };

    test("a TOC's files come in its order, an XML's in its own and an Include where it stands", function()
        local entries = toc.Read(Reader(ADDON), "x", "A.toc");
        local loads = toc.Loads(entries, nil, "A.toc", false);
        check(table.concat(toc.Paths(loads), " ") == "First.lua Dev.lua M1.lua Sub/S.lua M2.lua Last.lua",
            "loaded " .. table.concat(toc.Paths(loads), " "));
    end);

    test("a line on a condition loads on the client it names, and a debug block not in a shipped build", function()
        local entries = toc.Read(Reader(ADDON), "x", "A.toc");
        local _, skipped = toc.Loads(entries, nil, "A.toc", false);
        check(table.concat(toc.Paths(skipped), " ") == "Only.lua", "retail skipped " .. table.concat(toc.Paths(skipped), " "));
        local camelot = toc.Loads(entries, "camelot", "A.toc", false);
        check(table.concat(toc.Paths(camelot), " ") == "First.lua Only.lua Dev.lua M1.lua Sub/S.lua M2.lua Last.lua",
            "camelot loaded " .. table.concat(toc.Paths(camelot), " "));
        local shipped = toc.Loads(entries, nil, "A.toc", true);
        check(table.concat(toc.Paths(shipped), " ") == "First.lua M1.lua Sub/S.lua M2.lua Last.lua",
            "shipped loaded " .. table.concat(toc.Paths(shipped), " "));
    end);

    test("the directives are read, with whether a debug block holds them", function()
        local _, directives = toc.Read(Reader(ADDON), "x", "A.toc");
        check(directives.Title and directives.Title.value == "A" and not directives.Title.debug, "Title");
        check(directives.SavedVariables and directives.SavedVariables.value == "ADebug"
            and directives.SavedVariables.debug, "SavedVariables");
    end);

    -- A line left out by a name the TOC no longer has would let the file load with nothing saying so.
    -- Asked of the TOC as written, so a line in a debug block is one it has.
    test("a line left out is taken out, and one the TOC does not have raises", function()
        local entries = toc.Read(Reader(ADDON), "x", "A.toc");
        local kept = toc.Without(entries, { ["Dev.lua"] = true, ["Main.xml"] = true }, "A.toc");
        check(table.concat(toc.Paths(kept), " ") == "First.lua Only.lua Last.lua", "kept " .. table.concat(toc.Paths(kept), " "));
        local err = Raised(toc.Without, entries, { ["Moved.lua"] = true }, "A.toc");
        check(err and err:find("no line Moved.lua", 1, true), "an unknown line was left out quietly: " .. tostring(err));
    end);

    test("a line that is neither Lua nor XML raises", function()
        local err = Raised(toc.Read, Reader({ ["x/A.toc"] = "First.lua\nArt.blp\n" }), "x", "A.toc");
        check(err and err:find("Art.blp", 1, true), "a .blp line was read: " .. tostring(err));
    end);

    -- The client builds what an XML declares; this loads its scripts only.
    test("an XML declaring a frame or holding code inline raises, unless the caller builds its frames", function()
        local function With(xml)
            return Reader({ ["x/A.toc"] = "Main.xml\n", ["x/Main.xml"] = xml });
        end
        local frame = '<Ui><Script file="M1.lua"/><Frame name="AFrame"/></Ui>';
        local err = Raised(toc.Read, With(frame), "x", "A.toc");
        check(err and err:find("<Frame>", 1, true), "a frame was read past: " .. tostring(err));
        err = Raised(toc.Read, With('<Ui><Script>print(1)</Script></Ui>'), "x", "A.toc");
        check(err and err:find("<Script>", 1, true), "inline code was read past: " .. tostring(err));
        local entries = toc.Read(With(frame), "x", "A.toc", { framesBuilt = true });
        check(#entries == 1 and entries[1].path == "M1.lua", "the scripts of a frame-built XML were not read");
    end);

    test("a file the TOC names that is not there raises", function()
        local err = Raised(toc.Read, Reader({ ["x/A.toc"] = "Main.xml\n" }), "x", "A.toc");
        check(err and err:find("Main.xml", 1, true), "a missing XML was read past: " .. tostring(err));
    end);

    return T;
end
