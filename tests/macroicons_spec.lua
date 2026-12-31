-- The icon a custom macro with the question mark is drawn with (`DebindUI/Frames/MacroIcons.lua`), worked
-- out of its body. The conditions are answered by the interpreter's reader (`restricted.lua`), which raises on
-- a condition the client does not know, so a `$` switch that reached it fails the case.

return function(DebindPrivate, _, ctx)
    local shim = require("wow_shim");
    local restricted = require("restricted");
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Constants = DebindPrivate.Constants;
    local MacroIcons = DebindUI.MacroIcons;
    local QUESTION_MARK = Constants.QUESTION_MARK_ICON;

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

    local HEAL, SMITE, STONE, BOTH_SPELL, BOTH_ITEM, WORN = 11, 12, 13, 14, 15, 16;
    local world = shim.world;
    world.spells[9001] = { name = "Test Heal", iconID = HEAL };
    world.spells[9002] = { name = "Test Smite", iconID = SMITE };
    world.spells[9003] = { name = "Test Both", iconID = BOTH_SPELL };
    -- In the book, with a talent's spell standing over it.
    local OVERRIDE = 17;
    world.spells[9004] = { name = "Test Base", iconID = 18, subtext = "Rank 1", levelLearned = 1 };
    world.spells[9005] = { name = "Test Talent", iconID = OVERRIDE };
    world.spellbook[9004] = true;
    world.overrideSpells[9004] = 9005;
    world.items[9101] = { name = "Test Stone", icon = STONE };
    world.items[9102] = { name = "Test Both", icon = BOTH_ITEM };
    world.equipped[13] = { texture = WORN };

    local interp = restricted.new(DebindPrivate, world);
    interp:resetState();
    world.conditionals = function(expr) return interp:parse(expr); end

    local function Macro(body, icon)
        return { type = Constants.MACROTEXT, value = body, name = "Test", icon = icon or QUESTION_MARK };
    end

    local function IconOf(body)
        local _, icon = MacroIcons.NameAndIcon(Macro(body));
        return icon;
    end

    for _, case in ipairs({
        { "the first line", "/cast Test Heal\n/cast Test Smite", HEAL },
        { "another spelling of the command", "/SPELL Test Heal", HEAL },
        { "a line that casts nothing is passed over", "/say Test Smite\n/cast Test Heal", HEAL },
        { "no space before the conditions, and a ! before the name", "/cast[nocombat] !Test Heal", HEAL },
        { "the clause whose condition holds", "/cast [combat] Test Heal; Test Smite", SMITE },
        { "a line whose conditions fail is passed over", "/cast [combat] Test Heal\n/cast Test Smite", SMITE },
        { "#showtooltip with a name", "#showtooltip Test Smite\n/cast Test Heal", SMITE },
        { "#show with a condition", "#show [combat] Test Heal; Test Smite\n/cast Test Heal", SMITE },
        { "a bare #showtooltip", "#showtooltip\n/cast Test Heal", HEAL },
        { "an item by name", "/use Test Stone", STONE },
        { "an item by id", "/use item:9101", STONE },
        { "an equipment slot", "/use 13", WORN },
        { "/cast takes the spell of a shared name", "/cast Test Both", BOTH_SPELL },
        { "/use takes the item of a shared name", "/use Test Both", BOTH_ITEM },
        { "a spell a talent replaces", "/cast Test Base", OVERRIDE },
        { "a spell a talent replaces, written with its subtext", "/cast Test Base(Rank 1)", OVERRIDE },
        { "a sequence with a reset", "/castsequence reset=5/target Test Heal, Test Smite", HEAL },
        { "a sequence with a reset and a condition", "/castsequence [nocombat] reset=5 Test Smite, Test Heal", SMITE },
        { "a random list", "/castrandom Test Smite, Test Heal", SMITE },
        { "no condition holds", "/cast [@mouseover,help] Test Heal", HEAL },
        { "no condition holds on any line", "/cast [combat][@unitframe,help] Test Smite; [combat] Test Heal\n/use [combat] Test Stone", SMITE },
        { "no condition holds and the first clause is empty", "/cast [combat]; [combat] Test Heal", HEAL },
        { "no condition holds on a sequence", "/castsequence [combat] reset=5 Test Heal, Test Smite", HEAL },
        { "no name at all", "#showtooltip\n/cast [combat]\n/castsequence reset=5\n/say Test Heal", QUESTION_MARK },
        { "an empty body", "", QUESTION_MARK },
        { "a name the client does not know", "/cast Test Nothing", QUESTION_MARK },
        { "a switch condition is set aside", "/cast [$burst] Test Heal; Test Smite", HEAL },
        { "a switch condition beside another", "#show [combat,no$burst] Test Heal; [$burst,nocombat] Test Smite", SMITE },
    }) do
        test(case[1], function()
            local got = IconOf(case[2]);
            check(got == case[3], tostring(got) .. ", not " .. tostring(case[3]));
        end);
    end

    test("an icon the reader picked is drawn as it is", function()
        local name, icon = MacroIcons.NameAndIcon(Macro("/cast Test Heal", 77));
        check(icon == 77, tostring(icon));
        check(name == (DebindPrivate.NameAndIconForAction(Macro("/cast Test Heal", 77))), name);
    end);

    -- The body's choice stands until the window closes; what the chosen name looks like does not.
    test("the choice is kept until it is forgotten, and its icon is asked again each time", function()
        local body = "/cast [combat] Test Heal; Test Smite";
        MacroIcons.Forget();
        check(IconOf(body) == SMITE, "out of combat");
        interp.state.combat = true;
        world.spells[9002].iconID = 21;
        local kept = IconOf(body);
        MacroIcons.Forget();
        local after = IconOf(body);
        interp.state.combat = false;
        world.spells[9002].iconID = SMITE;
        check(kept == 21, "kept as " .. tostring(kept));
        check(after == HEAL, "after it was forgotten " .. tostring(after));
    end);

    test("a row of the layer list, the key list and the key assign window shows the body's icon", function()
        local ME = "Player-1-MACROICONS";
        _G.UnitGUID = function() return ME; end
        local stored = Macro("/cast Test Heal");
        stored.key, stored.seq = "F1", 1;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = { stored } } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local copy = DebindPrivate.CopyOfAction(DebindPrivate.GetProfileLayer(1).actions[1]);
        local store = DebindUI.NewStore();
        local function Send(command)
            store:Dispatch(command);
            store:Flush();
        end
        Send({ type = "ToggleWindow" });
        Send({ type = "PickActions", actions = { copy } });
        Send({ type = "OpenKeyAssign" });
        for _, list in ipairs({ "LayerList", "KeyList" }) do
            local view = DebindUI.Views[list].View(store.model);
            local row = view.Row(view.built.itemData[copy]);
            check(row.icon == HEAL, list .. " " .. tostring(row.icon));
        end
        local target = DebindUI.Views.KeyAssign.View(store.model).rows[1];
        check(target.icon == HEAL, "key assign " .. tostring(target.icon));
        check(stored.icon == QUESTION_MARK, "the stored icon is " .. tostring(stored.icon));
    end);

    return T;
end
