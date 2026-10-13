-- **A unit condition on the pet.** No client needed.
--
-- Answered here: whether `units.pet` goes through a rebuild into the emission, whether the life
-- axis goes out as it is, and whether the pet asks for no header it cannot make.
--
-- **When the state loop measures the pet is not looked at here.** What decides that is not this
-- condition but whether the key is always ours (`ClassifyKey`), and measuring that judgement from
-- this spec would pin a rule that has nothing to do with the pet under the pet's name.
--
-- **This spec exists for a claim: the menu opening the pet up is a change that does not touch the
-- pipeline.** That claim is measured here. What the menu shows is not tested; it shows on use.

return function(DebindPrivate)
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

    local GUID = "Player-1-TESTGUID";

    local function Profile(actions)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
    end

    local function PlanFor(actions)
        Profile(actions);
        return DebindPrivate.BuildBindingPlan(DebindPrivate.CollectBindingContext());
    end

    local seq = 0;
    local function spell(t)
        seq = seq + 1;
        t.type = Constants.SPELL;
        t.value = t.value or 585;
        t.seq = seq;
        return t;
    end

    --- 죽은 소환수에 거는 소생 주문. 이 조건 하나가 이 스펙이 재는 전부다.
    local function revivePet()
        return spell({
            key = "CTRL-SHIFT-F9",
            conditions = { units = { pet = { exists = true, dead = true } } },
        });
    end

    test("a pet condition reaches the emitted snippet", function()
        local snippet = PlanFor({ revivePet() }).bindingsMapSnippet;

        check(snippet:find('t.units["pet"]', 1, true), "the pet condition was dropped");
        check(snippet:find('u.expr="[@pet,exists,dead]"', 1, true), "the life axis was dropped");
    end);

    --- 소환수는 헤더가 없으므로 `plan.units`에 줄이 안 생긴다. 생기면 만들 수 없는 헤더를
    --- 만들라는 뜻이 된다.
    test("no unit watch row is asked for", function()
        local plan = PlanFor({ revivePet() });
        for i = 1, #plan.units do
            check(plan.units[i].alias ~= "pet", "a watch row was asked for the pet");
        end
    end);

    return T;
end
