-- The option table (`Debind/Options.lua`): what each option reads as and is stored as, what a write
-- answers, the reset, the login snapshot and the copy a backup carries.
--
-- **And what carries a stored option across.** `SetOption` only writes the profile and asks for a
-- rebuild, so `ApplyOptions` is the one hand that reaches a secure frame with the answer.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
    local frames = require("wow_frames");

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

    _G.DebindVars = {
        dbver = Constants.DB_VERSION,
        layers = { account = { GENERAL = { [0] = {} } } },
        characters = { ["Player-1-TESTGUID"] = { switches = {} } },
        migrated = {},
        switches = {},
    };
    DebindPrivate.InitDB();

    local function exclude(unit, on)
        local excluded = DebindPrivate.Options.excludePlayer or {};
        DebindPrivate.Options.excludePlayer = excluded;
        excluded[unit] = on or nil;
    end

    --- **A rebuild is the only hand that writes `showPlayer`**, and a value written to the profile
    --- with nothing carrying it is a setting that reads as set and does nothing.
    test("ApplyOptions writes showPlayer from the stored exclusions", function()
        local header = DebindPrivate.EnableUnitWatch("tank");
        check(header ~= nil, "no header to write on");

        exclude("tank", true);
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == false,
            "the exclusion never reached the header");

        exclude("tank", false);
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == true,
            "taking the exclusion back never reached the header");
    end);

    --- **And it stays off the header during a fight**: the header is a `SecureGroupHeaderTemplate`
    --- and the write would raise.
    test("ApplyOptions leaves the header alone during a fight", function()
        local header = DebindPrivate.EnableUnitWatch("healer");
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == true, "not the value this starts from");

        shim.world.inCombat = true;
        exclude("healer", true);
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == true,
            "the header was written during a fight");

        shim.world.inCombat = false;
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == false,
            "the fight ended and the answer never crossed");
        exclude("healer", false);
    end);

    --- **The blacklist is read once at login, so a rebuild may not carry it anywhere.** It used to,
    --- and only in one direction: ticking a box could not take a wired frame back and so really did
    --- need the reload its tooltip promises, while unticking one reached `UpdateBlizzardFrames`
    --- from here and registered on the spot. `tools/check-reload-options.js` asks the same thing of the
    --- source; this asks it of what runs.
    test("a rebuild does not carry the frame blacklist anywhere", function()
        local reached = false;
        local real = DebindPrivate.UpdateBlizzardFrames;
        DebindPrivate.UpdateBlizzardFrames = function() reached = true; end;

        DebindPrivate.Options.frameBlacklist.blizzard.party = false;
        DebindPrivate.ApplyOptions();
        DebindPrivate.Options.frameBlacklist.blizzard.party = nil;
        DebindPrivate.ApplyOptions();

        DebindPrivate.UpdateBlizzardFrames = real;
        check(not reached, "a rebuild still registers the Blizzard frames");
    end);

    --- **Every option comes back to its default, and the blacklist keeps its shape**: its two kinds of
    --- name stay tables, which every reader of them indexes outright.
    test("ResetOptions puts every option back to its default", function()
        local options = DebindPrivate.Options;
        options.selfCast = false;
        options.hoverCastMode = "unitframe";
        options.stateDriverPeriod = 0.1;
        options.giveBackWhenNoActionRuns = false;
        exclude("tank", true);
        options.frameBlacklist.blizzard.raid = true;
        options.frameBlacklist.addons.Grid2 = true;
        options.frameBlacklist.other = true;

        DebindPrivate.ResetOptions();

        for _, name in ipairs({ "selfCast", "hoverCastMode", "stateDriverPeriod",
                "giveBackWhenNoActionRuns", "excludePlayer" }) do
            check(options[name] == nil, name .. " stayed at " .. tostring(options[name]));
        end
        local blacklist = options.frameBlacklist;
        check(type(blacklist.blizzard) == "table" and next(blacklist.blizzard) == nil,
            "the Blizzard side was not emptied in place");
        check(type(blacklist.addons) == "table" and next(blacklist.addons) == nil,
            "the addon side was not emptied in place");
        check(blacklist.other == nil, "other stayed");
    end);

    ---------------------------------------------------------------------------
    -- The table
    ---------------------------------------------------------------------------

    local GetOption, SetOption = DebindPrivate.GetOption, DebindPrivate.SetOption;
    local REBUILD, NOTHING = Constants.REBUILD.OPTIONS, Constants.NOTHING_TO_REBUILD;

    --- Every option, as a profile stores one that is off its default: the value written, and the raw one
    --- the profile then holds at `path`. **Written out by hand**, since the shape on disk is older than the
    --- table and may not move with it.
    local STORED = {
        { "selfCast", nil, true, false, { "selfCast" }, false, "rebuild" },
        { "focusCast", nil, true, false, { "focusCast" }, false, "rebuild" },
        { "hoverCastMode", nil, "unitframe", "mouseover", { "hoverCastMode" }, "mouseover", "rebuild" },
        { "giveBackWhenNoActionRuns", nil, false, true, { "giveBackWhenNoActionRuns" }, true, "rebuild" },
        { "giveBackOnReplacedBar", nil, false, true, { "giveBackOnReplacedBar" }, true, "rebuild" },
        { "giveBackInPetBattle", nil, true, false, { "giveBackInPetBattle" }, false, "rebuild" },
        { "giveBackInBindingContext", nil, true, false, { "giveBackInBindingContext" }, false, "rebuild" },
        { "excludePlayer", "tank", false, true, { "excludePlayer", "tank" }, true, "rebuild" },
        { "excludePlayer", "mainassist", false, true, { "excludePlayer", "mainassist" }, true, "rebuild" },
        { "unitframeUseMouseDown", nil, "game", "down", { "unitframeUseMouseDown" }, true, "rebuild" },
        { "unitframeUseMouseDown", nil, "game", "up", { "unitframeUseMouseDown" }, false, "rebuild" },
        { "blizzardFrames", "raid", true, false, { "frameBlacklist", "blizzard", "raid" }, false, "reload" },
        { "addonFrames", "Grid2", true, false, { "frameBlacklist", "addons", "Grid2" }, false, "reload" },
        { "otherAddonFrames", nil, true, false, { "frameBlacklist", "other" }, false, "reload" },
        { "switchMessages", nil, true, false, { "switchMessages" }, false, nil },
        { "stateDriverPeriod", nil, Constants.STATE_DRIVER_UPDATETIME_DEFAULT, 0, { "stateDriverPeriod" }, 0, "rebuild" },
    };

    local function RawAt(options, path)
        local holder = options;
        for i = 1, #path - 1 do
            holder = holder and holder[path[i]];
        end
        return holder and holder[path[#path]];
    end

    local function Same(a, b)
        if (type(a) ~= "table" or type(b) ~= "table") then
            return a == b;
        end
        for key, value in pairs(a) do
            if (not Same(value, b[key])) then
                return false;
            end
        end
        for key in pairs(b) do
            if (a[key] == nil) then
                return false;
            end
        end
        return true;
    end

    --- A profile with no option stored and the login snapshot taken of it. Answers the stored table.
    local function Fresh(options)
        DebindPrivate.Options = options or {};
        DebindPrivate.EnsureOptionsShape(DebindPrivate.Options);
        DebindPrivate.TakeOptionsSnapshot(DebindPrivate.Options);
        return DebindPrivate.Options;
    end

    --- What `fn` answers, and what each write in it asked to be rebuilt.
    local function Writes(fn)
        local asked, real = {}, DebindPrivate.ProfileWritten;
        DebindPrivate.ProfileWritten = function(kinds) asked[#asked + 1] = kinds; end;
        local ok, answer = pcall(fn);
        DebindPrivate.ProfileWritten = real;
        check(ok, tostring(answer));
        return answer, asked;
    end

    local function Label(case)
        return case[1] .. (case[2] and "." .. case[2] or "") .. " = " .. tostring(case[4]);
    end

    -- **Both ways through the table**: a profile written before it reads as it did, and what is written
    -- now is what such a profile holds.
    test("each option is stored as it always was, and one at its default stores nothing", function()
        for _, case in ipairs(STORED) do
            local name, member, default, value, path, raw, after = unpack(case, 1, 7);
            local options = Fresh();
            check(GetOption(name, member) == default, Label(case) .. ": nothing stored reads as " .. tostring(GetOption(name, member)));

            local answer, asked = Writes(function() return SetOption(name, value, member); end);
            check(RawAt(options, path) == raw, Label(case) .. ": stored " .. tostring(RawAt(options, path)));
            check(GetOption(name, member) == value, Label(case) .. ": reads as " .. tostring(GetOption(name, member)));
            check(answer == after, Label(case) .. ": a write answers " .. tostring(answer));
            check(#asked == 1 and asked[1] == (after == "rebuild" and REBUILD or NOTHING),
                Label(case) .. ": " .. #asked .. " writes, the first asking for " .. tostring(asked[1]));

            answer, asked = Writes(function() return SetOption(name, value, member); end);
            check(answer == nil and #asked == 0, Label(case) .. ": the value it had already was written again");

            Writes(function() return SetOption(name, default, member); end);
            check(RawAt(options, path) == nil, Label(case) .. ": the default is stored as " .. tostring(RawAt(options, path)));
        end
    end);

    test("a value or a name an option does not have raises and writes nothing", function()
        local options = Fresh();
        local before = CopyTable(options);
        local refused = {
            { "selfCast", "no" }, { "selfCast", nil }, { "hoverCastMode", "nameplate" }, { "unitframeUseMouseDown", true },
            { "stateDriverPeriod", -0.01 }, { "stateDriverPeriod", 0.3 }, { "stateDriverPeriod", 0 / 0 },
            { "stateDriverPeriod", "0.1" }, { "excludePlayer", true, "damager" }, { "excludePlayer", true },
            { "blizzardFrames", false, "nameplate" }, { "addonFrames", false, 7 }, { "selfCast", false, "tank" },
            { "noSuchOption", true },
        };
        local _, asked = Writes(function()
            for _, case in ipairs(refused) do
                check(not pcall(SetOption, case[1], case[2], case[3]),
                    case[1] .. " took " .. tostring(case[2]) .. " for " .. tostring(case[3]));
            end
        end);
        check(#asked == 0, #asked .. " of them ended as a write");
        check(Same(options, before), "the stored table moved");
        check(not pcall(GetOption, "noSuchOption"), "an option there is not was read");
    end);

    -- **A value from a later version, or a broken one, costs nothing until the reader picks**: reading may
    -- not repair the profile, or going back to that version finds it lost.
    test("a stored value the option does not take reads as the default and stays until it is written", function()
        local cases = {
            { "selfCast", nil, true, false, { "selfCast" }, "no" },
            { "hoverCastMode", nil, "unitframe", "mouseover", { "hoverCastMode" }, "nameplate" },
            { "unitframeUseMouseDown", nil, "game", "up", { "unitframeUseMouseDown" }, "down" },
            { "stateDriverPeriod", nil, Constants.STATE_DRIVER_UPDATETIME_DEFAULT, 0, { "stateDriverPeriod" }, 5 },
            { "excludePlayer", "tank", false, true, { "excludePlayer", "tank" }, "always" },
            { "excludePlayer", "tank", false, true, { "excludePlayer" }, true },
            { "blizzardFrames", "raid", true, false, { "frameBlacklist", "blizzard", "raid" }, 0 },
            { "blizzardFrames", "raid", true, false, { "frameBlacklist" }, 5 },
        };
        for _, case in ipairs(cases) do
            local name, member, default, other, path, raw = unpack(case, 1, 6);
            local label = table.concat(path, ".") .. " = " .. tostring(raw);
            local stored = {};
            local holder = stored;
            for i = 1, #path - 1 do
                holder[path[i]] = {};
                holder = holder[path[i]];
            end
            holder[path[#path]] = raw;

            local options = Fresh(stored);
            check(GetOption(name, member) == default, label .. " reads as " .. tostring(GetOption(name, member)));
            if (name == "blizzardFrames") then
                check(DebindPrivate.OptionAtLogin(name, member) == default, label .. " reads otherwise off the login snapshot");
            end
            check(not DebindPrivate.IsReloadRequired(), label .. " asks for a reload");
            check(RawAt(options, path) == raw, label .. " was put away by reading it");

            Writes(function() return SetOption(name, other, member); end);
            check(GetOption(name, member) == other, label .. " outlived a write");
        end

        local options = Fresh({ selfCast = "no" });
        Writes(function() return SetOption("selfCast", true); end);
        check(options.selfCast == nil, "writing the default left the wrong value stored");
    end);

    -- The slider's value is a sum of steps, and one stored with a digit off is a step the screen cannot show.
    test("a value between two steps is stored as the nearer one", function()
        local options = Fresh();
        Writes(function() return SetOption("stateDriverPeriod", 0.0499999); end);
        check(options.stateDriverPeriod == 0.05, "stored " .. tostring(options.stateDriverPeriod));
        Writes(function() return SetOption("stateDriverPeriod", 0.199); end);
        check(options.stateDriverPeriod == nil, "a step short of the default by less than half was stored");
        -- 0.2 as a slider holds it.
        Writes(function() return SetOption("stateDriverPeriod", 0.05); end);
        Writes(function() return SetOption("stateDriverPeriod", 0.20000000298023); end);
        check(options.stateDriverPeriod == nil, "the slider's top end is not the default");
    end);

    test("an option written in a fight is stored at once and reaches the header after it", function()
        Fresh();
        local header = DebindPrivate.EnableUnitWatch("maintank");
        DebindPrivate.ApplyOptions();
        check(header:GetAttribute("showPlayer") == true, "not the value this starts from");

        shim.world.inCombat = true;
        SetOption("excludePlayer", true, "maintank");
        check(DebindPrivate.Options.excludePlayer.maintank == true, "the fight held the write");
        frames.drainTimers();
        check(header:GetAttribute("showPlayer") == true, "the header was written during a fight");

        shim.world.inCombat = false;
        DebindPrivate.UpdateBindings(REBUILD, true);
        check(header:GetAttribute("showPlayer") == false, "the fight ended and the answer never crossed");
        SetOption("excludePlayer", false, "maintank");
        frames.drainTimers();
    end);

    test("a reload is asked for while an option read at login stands off what it was", function()
        Fresh({ frameBlacklist = { blizzard = { player = false } } });
        local function Set(...)
            local args = { ... };
            Writes(function() return SetOption(unpack(args, 1, 3)); end);
        end
        local required = DebindPrivate.IsReloadRequired;
        check(not required(), "asked for at login");
        Set("selfCast", false);
        check(not required(), "asked for by an option that needs none");

        for _, case in ipairs({ { "blizzardFrames", false, "raid" }, { "blizzardFrames", true, "player" },
                { "addonFrames", false, "Grid2" }, { "otherAddonFrames", false } }) do
            local label = case[1] .. "." .. tostring(case[3]);
            Set(case[1], case[2], case[3]);
            check(required(), label .. " asks for none");
            check(DebindPrivate.OptionAtLogin(case[1], case[3]) == not case[2], label .. " moved the login's answer");
            Set(case[1], not case[2], case[3]);
            check(not required(), label .. " put back still asks for one");
        end

        Writes(DebindPrivate.ResetOptions);
        check(required(), "a reset that takes a stored box off asks for none");
        Fresh();
        Writes(DebindPrivate.ResetOptions);
        check(not required(), "a reset of a profile at the defaults asks for one");

        -- Profiles from before `false` was the only thing stored hold the default spelled out.
        Fresh({ frameBlacklist = { blizzard = { raid = true } } });
        Writes(DebindPrivate.ResetOptions);
        check(not required(), "a default stored as itself, taken off, asks for one");
    end);

    --- Everything in `STORED` off its default at once, as a profile stores it.
    local function EverythingStored()
        local options = {};
        for _, case in ipairs(STORED) do
            local holder, path = options, case[5];
            for i = 1, #path - 1 do
                holder[path[i]] = holder[path[i]] or {};
                holder = holder[path[i]];
            end
            holder[path[#path]] = case[6];
        end
        return options;
    end

    test("a reset puts every option there is back", function()
        local options = Fresh(EverythingStored());
        Writes(DebindPrivate.ResetOptions);
        for _, case in ipairs(STORED) do
            check(GetOption(case[1], case[2]) == case[3], Label(case) .. " outlived the reset");
            check(RawAt(options, case[5]) == nil, Label(case) .. " left something stored");
        end
    end);

    test("a copy for a backup holds every option and nothing no option takes", function()
        local options = EverythingStored();
        local copy = DebindPrivate.CopyKnownOptions(options);
        check(Same(copy, options), "an option was left behind");
        check(copy.frameBlacklist.addons ~= options.frameBlacklist.addons, "the copy shares a table with the profile");

        options.leftover = true;
        options.hoverCastMode = "nameplate";
        options.stateDriverPeriod = 5;
        options.excludePlayer.healer = "always";
        options.frameBlacklist.more = {};
        copy = DebindPrivate.CopyKnownOptions(options);
        check(copy.leftover == nil and copy.frameBlacklist.more == nil, "a field no option stores went along");
        check(copy.hoverCastMode == nil and copy.stateDriverPeriod == nil and copy.excludePlayer.healer == nil,
            "a value no option takes went along");
        check(copy.excludePlayer.tank == true, "a name beside a wrong one was dropped");
    end);

    test("what a screen is told of an option is a copy", function()
        local told = DebindPrivate.DescribeOption("hoverCastMode");
        check(told.default == "unitframe" and #told.values == 2, "not what the option takes");
        told.values[1] = "nameplate";
        check(DebindPrivate.DescribeOption("hoverCastMode").values[1] == "unitframe", "the row itself was handed out");
        check(DebindPrivate.DescribeOption("addonFrames").members == nil, "names nobody lists were listed");
        check(#DebindPrivate.DescribeOption("excludePlayer").members == 4, "the names of an option are missing");
    end);

    test("the packs offered are the installed ones, in the order of their folders", function()
        local installed = { VuhDo = "A VuhDo", Grid2 = "Z Grid2", ElvUI = "" };
        local real = C_AddOns.GetAddOnInfo;
        C_AddOns.GetAddOnInfo = function(name)
            if (name == "Cell") then
                error("no addon of that name");
            end
            if (installed[name]) then
                return name, installed[name];
            end
            return nil;
        end;
        local ok, packs = pcall(DebindPrivate.InstalledKnownPacks);
        C_AddOns.GetAddOnInfo = real;
        check(ok, tostring(packs));
        local got = {};
        for _, pack in ipairs(packs) do
            got[#got + 1] = pack.addon .. "=" .. pack.title;
        end
        got = table.concat(got, " ");
        check(got == "ElvUI=ElvUI Grid2=Z Grid2 VuhDo=A VuhDo", got);
    end);

    return T;
end
