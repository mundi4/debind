-- What DebindUI keeps in its own saved variable (`DebindUI/UIVars.lua`): the closed tips and the spells added
-- by id carried out of the core's `DebindUIVars`, and the one rule for a table of another shape. The core's
-- side (it creates nothing, and a migration step hands tips on only to a table that is there) is
-- `migration_spec`.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);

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

    local function Keys(tbl)
        local out = {};
        for key in pairs(tbl) do
            out[#out + 1] = tostring(key);
        end
        table.sort(out);
        return table.concat(out, ",");
    end

    test("a table that is not there is a fresh one at the current version, and the core's is not made", function()
        local vars = DebindUI.PrepareUIVars(nil, nil);
        check(Keys(vars) == "version" and vars.version == Constants.UI_VARS_VERSION, "fresh: " .. Keys(vars));
    end);

    test("a table that is not a table is a fresh one", function()
        local vars = DebindUI.PrepareUIVars("junk", 5);
        check(Keys(vars) == "version", "fresh: " .. Keys(vars));
    end);

    test("only the closed tips and the added spells come out of the core's table", function()
        local old = {
            version = Constants.UI_VARS_VERSION,
            main = { pos = { x = 1, y = 2 } },
            sort = "key",
            tipsSeen = { settingsGear = true },
            userSpells = { [8690] = true },
        };
        local vars = DebindUI.PrepareUIVars(nil, old);
        check(Keys(vars) == "tipsSeen,userSpells,version", "came across: " .. Keys(vars));
        check(vars.tipsSeen.settingsGear == true and vars.userSpells[8690] == true, "a value was dropped");
    end);

    test("a table of the current version is kept whole", function()
        local saved = { version = Constants.UI_VARS_VERSION, main = { pos = { x = 1, y = 2 } }, tipsSeen = { a = true } };
        local vars = DebindUI.PrepareUIVars(saved, nil);
        check(vars == saved and vars.main.pos.x == 1 and vars.tipsSeen.a == true, "the saved table was changed");
    end);

    test("a table of another version is emptied but for the closed tips and the added spells", function()
        local saved = {
            version = Constants.UI_VARS_VERSION - 1,
            main = { pos = { x = 1, y = 2 } },
            tipsSeen = { settingsGear = true },
            userSpells = { [8690] = true },
        };
        local vars = DebindUI.PrepareUIVars(saved, nil);
        check(vars == saved, "another table was handed back");
        check(vars.version == Constants.UI_VARS_VERSION, "the version was not stamped");
        check(vars.main == nil, "a value of the old shape stayed");
        check(vars.tipsSeen.settingsGear == true and vars.userSpells[8690] == true, "the tips or the spells were dropped");
    end);

    test("a newer version is emptied the same way", function()
        local saved = { version = Constants.UI_VARS_VERSION + 1, main = {}, userSpells = { [1] = true } };
        local vars = DebindUI.PrepareUIVars(saved, nil);
        check(Keys(vars) == "userSpells,version" and vars.version == Constants.UI_VARS_VERSION, "kept: " .. Keys(vars));
    end);

    test("what the core's table holds is added to the one already saved and takes nothing from it", function()
        local saved = { version = Constants.UI_VARS_VERSION, tipsSeen = { a = true }, userSpells = { [1] = true } };
        local old = { tipsSeen = { a = true, b = true }, userSpells = { [2] = true } };
        local vars = DebindUI.PrepareUIVars(saved, old);
        check(Keys(vars.tipsSeen) == "a,b" and Keys(vars.userSpells) == "1,2", "merged: " .. Keys(vars.tipsSeen) .. " / " .. Keys(vars.userSpells));
        check(Keys(old.tipsSeen) == "a,b" and Keys(old.userSpells) == "2", "the core's table was written");
    end);

    test("taking the variables moves the two out of DebindUIVars, clears it, and does not make it when it is not there", function()
        _G.DebindUIVars2 = nil;
        _G.DebindUIVars = { version = 1, main = {}, tipsSeen = { a = true }, userSpells = { [9] = true } };
        local vars = DebindUI.TakeUIVars();
        check(_G.DebindUIVars2 == vars and vars.tipsSeen.a == true and vars.userSpells[9] == true and vars.main == nil,
            "DebindUIVars2 is not the table handed back, or holds the wrong things");
        check(_G.DebindUIVars == nil, "DebindUIVars was left");

        local again = DebindUI.TakeUIVars();
        check(again == vars and _G.DebindUIVars == nil, "a second take changed something or made DebindUIVars");
        _G.DebindUIVars2 = nil;
    end);

    -- The client hands over an addon's saved variables just before its ADDON_LOADED, after its files have run
    -- and its frames have loaded. A table made before that is thrown away, and so is everything written to it.
    test("the saved variables are refused until DebindUI's ADDON_LOADED, and the event takes them once, for DebindUI only", function()
        local held, heldSaved = DebindUI.uiVars, _G.DebindUIVars2;
        local ok, err = pcall(function()
            DebindUI.uiVars = nil;
            check(not pcall(DebindUI.GetUIVars) and not pcall(DebindUI.UserSpells) and not pcall(DebindUI.AddUserSpell, 585),
                "the saved variables were read before they arrived");
            _G.DebindUIVars2 = { version = Constants.UI_VARS_VERSION, tipsSeen = { a = true } };
            DebindUI.OnAddonLoaded("SomeOtherAddon");
            check(not pcall(DebindUI.GetUIVars), "another addon's ADDON_LOADED took them");
            DebindUI.OnAddonLoaded("DebindUI");
            check(DebindUI.GetUIVars() == _G.DebindUIVars2 and DebindUI.GetUIVars().tipsSeen.a == true, "the saved table was not taken");
        end);
        DebindUI.uiVars, _G.DebindUIVars2 = held, heldSaved;
        check(ok, tostring(err));
    end);

    test("the spells added by id are read as a table that may be empty, added once and taken away", function()
        local vars = DebindUI.GetUIVars();
        local before = vars.userSpells;
        vars.userSpells = nil;
        local ok, err = pcall(function()
            check(next(DebindUI.UserSpells()) == nil, "a character with none has some");
            check(vars.userSpells == nil, "reading made the table");
            DebindUI.AddUserSpell(8690);
            DebindUI.AddUserSpell(8690);
            DebindUI.AddUserSpell(585);
            check(Keys(DebindUI.UserSpells()) == "585,8690" and vars.userSpells[8690] == true, "added: " .. Keys(DebindUI.UserSpells()));
            DebindUI.RemoveUserSpell(8690);
            DebindUI.RemoveUserSpell(1);
            check(Keys(DebindUI.UserSpells()) == "585", "removed: " .. Keys(DebindUI.UserSpells()));
            check(not pcall(DebindUI.AddUserSpell, "585") and not pcall(DebindUI.AddUserSpell, nil)
                and not pcall(DebindUI.RemoveUserSpell, {}), "an id that is no number was taken");
        end);
        vars.userSpells = before;
        check(ok, tostring(err));
    end);

    return T;
end
