-- `ActionTakesUnit(action, unit)`: whether an action can aim at a unit at all, and given a unit,
-- whether it can aim at that one. The menu and the catalog read the answer for each unit they would
-- offer, so it is asked here directly and not only through the sanitize that drops what it refuses.
--
-- **The expected side is written out whole**, never derived from the table the function reads: a
-- case that asked the same table would agree with whatever the table says.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local T = { passed = 0, failures = {} };

    local function case(name, action, unit, want)
        local got = DebindPrivate.ActionTakesUnit(action, unit);
        if (got == want) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = ("%s: got %s, expected %s"):format(name, tostring(got), tostring(want));
        end
    end

    local PET_ATTACK = { type = Constants.PETACTION, value = "PET_ATTACK" };
    local PET_OTHER = { type = Constants.PETACTION, value = "PET_ACTION_ATTACK_UNKNOWN" };
    local STANCE = { type = Constants.ACTIONBUTTON, value = "SHAPESHIFTBUTTON3" };
    local PET_BAR = { type = Constants.ACTIONBUTTON, value = "BONUSACTIONBUTTON3" };
    local SPELL = { type = Constants.SPELL, value = 585 };
    local MOUNT = { type = Constants.MOUNT, value = 6 };

    -- Without a unit, the answer is the one the type and value alone give.
    case("a spell takes a unit at all", SPELL, nil, true);
    case("a mount takes none at all", MOUNT, nil, false);
    case("a pet attack takes a unit at all", PET_ATTACK, nil, true);
    case("another pet command takes none at all", PET_OTHER, nil, false);
    case("a stance button takes none at all", STANCE, nil, false);
    case("a pet bar button takes a unit at all", PET_BAR, nil, true);
    case("a target action takes a unit at all", { type = Constants.TARGET }, nil, true);

    -- With a unit, a type that takes none answers false whichever unit it is asked about.
    case("a mount takes no listed unit", MOUNT, "player", false);
    case("a stance button takes no listed unit", STANCE, "focus", false);
    case("a stance button takes no none", STANCE, "none", false);
    case("another pet command takes no listed unit", PET_OTHER, "target", false);

    -- A unit no list names.
    case("a spell takes no unit that is not listed", SPELL, "banana", false);
    case("a spell takes no empty unit", SPELL, "", false);
    case("a spell takes no aimed-unit name", SPELL, "@", false);
    case("a spell takes no number", SPELL, 5, false);

    -- Every unit the list names, on a type that refuses none of them.
    for _, unit in ipairs(DebindPrivate.SORTED_UNIT_LIST) do
        case("a spell takes " .. unit, SPELL, unit, true);
    end

    -- The refusals, and the neighbours that are not refused.
    case("a target action refuses target", { type = Constants.TARGET }, "target", false);
    case("a target action takes focus", { type = Constants.TARGET }, "focus", true);
    case("a target action refuses none", { type = Constants.TARGET }, "none", false);
    case("a focus action refuses focus", { type = Constants.FOCUS }, "focus", false);
    case("a focus action takes target", { type = Constants.FOCUS }, "target", true);
    case("a focus action refuses none", { type = Constants.FOCUS }, "none", false);
    case("a menu action refuses mouseover", { type = Constants.TOGGLEMENU }, "mouseover", false);
    case("a menu action takes unitframe", { type = Constants.TOGGLEMENU }, "unitframe", true);
    case("a menu action refuses none", { type = Constants.TOGGLEMENU }, "none", false);
    case("a pet attack refuses none", PET_ATTACK, "none", false);
    case("a pet attack takes target", PET_ATTACK, "target", true);
    case("a pet bar button takes none", PET_BAR, "none", true);

    return T;
end
