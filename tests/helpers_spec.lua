-- The rules every screen of the new window reads off an action or a layer to decide how to draw it
-- (`DebindUI/Model/Helpers.lua`): what the reader set, which layers the character is not playing, and
-- whether an action takes part in what its key does.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local shim = require("wow_shim");
    local Constants = DebindPrivate.Constants;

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

    test("a search is trimmed and lower-cased, and nothing is nothing", function()
        check(DebindUI.NormalizeSearch("  FrOst  ") == "frost" and DebindUI.NormalizeSearch(nil) == ""
            and DebindUI.NormalizeSearch("   ") == "", "normalize");
    end);

    -- The shim's character is a druid of four specializations. The account tab's layers are the general
    -- one (side tab 1), the class's (2) and one for each specialization (3 to 6).
    test("a layer is off-spec when it is another specialization's, and no other layer is", function()
        local ME = "Player-1-DEBINDUI";
        _G.UnitGUID = function() return ME; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        shim.world.specIndex = 2;
        local ok, err = pcall(function()
            local Layer = DebindUI.Overview.LayerAt;
            check(DebindUI.IsSpecOffSpec(nil) == false, "a layer with no specialization");
            check(DebindUI.IsSpecOffSpec(0) == false, "the class's layer");
            check(DebindUI.IsSpecOffSpec(2) == false, "the specialization being played");
            check(DebindUI.IsSpecOffSpec(1) == true, "another specialization");
            check(DebindUI.IsLayerOffSpec(Layer(1, 1)) == false, "the general layer");
            check(DebindUI.IsLayerOffSpec(Layer(1, 2)) == false, "the class layer");
            check(DebindUI.IsLayerOffSpec(Layer(1, 3)) == true, "the first specialization's layer, the second being played");
            check(DebindUI.IsLayerOffSpec(Layer(1, 4)) == false, "the second specialization's layer, being played");
        end);
        shim.world.specIndex = nil;
        check(ok, err);
    end);

    local function Holds(conditions)
        return DebindUI.HasStoredCondition({ type = Constants.SPELL, value = 585, conditions = conditions });
    end

    test("an action holds a stored condition when the reader set one, and not when storage only remembers", function()
        check(DebindUI.HasStoredCondition({ type = Constants.SPELL, value = 585 }) == false, "no conditions table");
        check(Holds({}) == false, "an empty conditions table");
        check(Holds({ units = {} }) == false, "an empty units table");
        check(Holds({ units = { target = { disabled = true, reaction = Constants.REACTION_HARM } } }) == false,
            "a unit row switched off keeps its axes remembered, which is no condition");
        check(Holds({ units = { target = { exists = true, reaction = Constants.REACTION_HARM } } }) == true,
            "a unit row for when there is one");
        check(Holds({ units = { target = { exists = false } } }) == true, "a unit row for when there is none");
        check(Holds({ units = { target = { disabled = true, reaction = Constants.REACTION_HARM },
            focus = { exists = true } } }) == true, "a switched-off row beside one that holds");
        check(Holds({ groups = 0 }) == true, "a mask with nothing picked");
        check(Holds({ specs = {} }) == true, "no specialization picked");
        check(Holds({ ["$burst"] = true }) == true, "a Switch");
        check(Holds({ combat = true }) == true, "a condition that is not a unit row");
    end);

    test("an action is inactive when it has no key, is an arrival, or is in a layer not being played", function()
        local keyed = { type = Constants.SPELL, value = 585, key = "F1" };
        check(DebindUI.IsActionInactive(keyed, false) == false, "a keyed action of a layer in play");
        check(DebindUI.IsActionInactive({ type = Constants.SPELL, value = 585 }, false) == true, "no key");
        check(DebindUI.IsActionInactive({ type = Constants.SPELL, value = 585, key = "F1", arrivalID = 1 }, false) == true,
            "an arrival");
        check(DebindUI.IsActionInactive(keyed, true) == true, "another specialization's layer");
    end);

    return T;
end
