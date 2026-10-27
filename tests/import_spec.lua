-- Turning a received payload back into actions. `DebindStorage/Import.lua`.
--
-- **This is the half of the round trip that can be wrong without anyone noticing.** The export side
-- is checked against the format; here the output is an action that goes straight into someone's
-- profile, and a field read back wrongly produces an action that looks fine in a list and does
-- something else when pressed.
--
-- Two of those are the whole reason the format is shaped the way it is:
--
--   * a `SETSWITCH` value is a switch **name**, on the wire and in the profile alike (§9-1 of
--     `redesigning-custom-states.md`). What still has to be rebuilt is v1's `setstate`
--     subtable, and that happens at the door rather than here.
--   * a `MACRO` carries a **name**, and only a name. A slot index would resolve on any install and
--     point at some other macro; the body no longer travels at all, so nothing can arrive carrying
--     a stranger's macro text (`building-export-import.md`, 2026-08-18).
--
-- Everything built here also has to arrive quarantined. An action that landed without `imported`
-- is bound the moment it lands, which is the one thing this whole path promises not to do.

return function(DebindPrivate, DebindStorage, ctx)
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
            error(msg or "assertion failed", 2);
        end
    end

    local Constants = DebindPrivate.Constants;
    local CLASS = Constants.PLAYER_CLASS;
    local GUID = "Player-1-TESTGUID";

    ---------------------------------------------------------------------------
    -- The macro store, stubbed. Same shape as the real API: `GetMacroInfo` answers to a name or to
    -- a slot index, which is what lets a bare number be shown resolving to the wrong macro.
    ---------------------------------------------------------------------------

    local MACROS = {};

    _G.GetMacroInfo = function(nameOrIndex)
        local macro = MACROS[nameOrIndex];
        if (not macro) then
            return nil;
        end
        return macro.name, macro.icon, macro.body;
    end

    local function ResetProfile()
        MACROS = {};
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = {} } },
                [GUID] = { [CLASS] = {} },
            },
            characters = { [GUID] = {} },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    --- A payload holding one general layer. **The path is the address** -- there is no descriptor
    --- to write, so a test that is not about addressing says nothing about it at all.
    local function General(actions)
        return {
            v = DebindStorage.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
        };
    end

    --- The same in the shape 3.2 wrote, for the cases about that shape.
    local function V1General(actions)
        return { v = 1, class = CLASS, shared = { GENERAL = actions } };
    end

    --- A payload of one account class cell, `layers.account[class][spec]`.
    local function ClassCell(class, spec, actions)
        return {
            v = DebindStorage.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { [class] = { [spec] = actions } } },
        };
    end

    --- Plans a payload holding exactly one action and hands it back.
    local function PlanOne(payload)
        local placements = DebindStorage.PlanArrival(payload);
        check(#placements == 1, "액션 수 " .. #placements);
        return placements[1].action, placements[1];
    end

    --- **An action nothing can run does not turn the string away** (`sanitizing-actions-with-one-
    --- function.md` §6-6 item 2, which replaced the 2026-08-18 rule of refusing the whole string). It
    --- lands as `INVALID`, saying in `formerly` what it was, keeping its key and place.
    local function ArrivesInvalid(payload, formerType, formerValue)
        check(not DebindStorage.PayloadIsImpossible(payload), "문자열이 거절됐다");
        ResetProfile();
        local action = PlanOne(payload);
        check(action.type == Constants.INVALID, "타입 " .. tostring(action.type));
        local formerly = action.formerly or {};
        check(formerly.type == formerType and formerly.value == formerValue,
            ("formerly: %s %s"):format(tostring(formerly.type), tostring(formerly.value)));
        check(action.key == "F", "키를 잃었다: " .. tostring(action.key));
        return action;
    end

    ResetProfile();

    ---------------------------------------------------------------------------
    -- Quarantine and keys
    ---------------------------------------------------------------------------

    test("들어오는 것은 전부 배지를 달고 온다", function()
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "F", seq = 2 },
        }));

        check(#placements == 2, "액션 수");
        for _, placement in ipairs(placements) do
            check(placement.action.arrivalID ~= nil,
                "배지가 없다 - 이 액션은 들어가는 순간 키에 걸린다");
        end
    end);

    -- **The key it was sent on is the key it lands on.** What keeps it off the reader's keyboard is
    -- the badge, and what keeps it out of the reader's own set on that key is that a group is
    -- `(key, arrivalID)` -- so the two sit on one key under two headings and neither is merged into
    -- the other (`building-export-import.md` 12절).
    test("실키를 달고 오면 그 키에 앉고 배지가 붙는다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 774, key = "SHIFT-G", seq = 1 } }));
        check(action.key == "SHIFT-G", "보낸 키가 안 남았다: " .. tostring(action.key));
        check(type(action.arrivalID) == "number",
            "배지가 arrival 번호가 아니다: " .. tostring(action.arrivalID));
    end);

    -- **No way in skips the badge** (2026-08-23, 소유자). There was one: the accept-on-arrival verb
    -- asked the plan to leave it off, and the actions went live on the sender's keys with nothing
    -- asked -- where the reader already used one of those keys, a merge they never chose. That verb
    -- lands badged like everything else now and runs the approval afterwards, which is the path that
    -- asks. The old option name is fed in here on purpose: an option nothing reads has to be inert
    -- rather than quietly still working.
    test("배지를 빼달라는 옵션은 없다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 774, key = "SHIFT-G", seq = 1 },
        }), { keepKeys = true });
        check(#placements == 1, "하나가 아니다");
        check(placements[1].action.key == "SHIFT-G",
            "실키가 안 남았다: " .. tostring(placements[1].action.key));
        check(type(placements[1].action.arrivalID) == "number",
            "배지가 안 붙었다: " .. tostring(placements[1].action.arrivalID));
    end);

    -- **A number in `key` is not a key any more.** It used to mean "a group whose key the sender had
    -- not decided", and the whitelist no longer lets one through (`ACTION_FIELDS`) - so it is
    -- dropped like any field of the wrong type and what lands is a keyless action, which the
    -- profile has always allowed and draws greyed.
    test("숫자 키는 아예 안 들어온다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 774, key = 7, seq = 1 } }));
        check(action.key == nil, "숫자가 키로 앉았다: " .. tostring(action.key));
        -- 키가 없으면 번호도 없다.
        check(action.seq == nil, "키 없는 액션이 번호를 들었다: " .. tostring(action.seq));
    end);

    -- The grouping is what the badge has to keep whole: one call is one arrival, so every action of
    -- it carries the same number and a set spanning four layers stays one set.
    test("한 번의 arrival은 번호 하나다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 1, key = "G", seq = 1 },
            { type = Constants.SPELL, value = 2, key = "G", seq = 2 },
            { type = Constants.SPELL, value = 3, key = "H", seq = 1 },
        }));

        local first = placements[1].action.arrivalID;
        check(type(first) == "number", "번호가 아니다: " .. tostring(first));
        for _, placement in ipairs(placements) do
            check(placement.action.arrivalID == first,
                "한 arrival 안에서 번호가 갈렸다: " .. tostring(placement.action.arrivalID));
        end
    end);

    test("키 없이 온 것은 키 없이 들어가고 배지는 붙는다", function()
        ResetProfile();
        local action = PlanOne(General({ { type = Constants.SPELL, value = 774 } }));
        check(action.key == nil, "없던 키가 생겼다");
        check(type(action.arrivalID) == "number",
            "배지가 arrival 번호가 아니다: " .. tostring(action.arrivalID));
    end);

    ---------------------------------------------------------------------------
    -- Arrival numbers
    ---------------------------------------------------------------------------

    -- **두 arrival이 같은 번호를 받으면 서로 남남인 두 벌이 한 머리글 아래로 합쳐진다.** 그리고
    -- 그건 화면에 나오기 전까지 조용하다. 카운터는 스토어에 저장되고 올라가기만 한다.
    test("다음 arrival은 다른 번호를 받는다", function()
        ResetProfile();

        local first = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1 } }));
        DebindPrivate.PlaceArrivedActions(first);

        local second = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 2, key = "F", seq = 1 } }));

        check(first[1].action.arrivalID ~= second[1].action.arrivalID,
            "두 arrival이 같은 번호를 받았다: " .. tostring(second[1].action.arrivalID));
    end);

    -- **What a placement writes into a loaded layer is sanitized there** (`sanitizing-actions-with-one-
    -- function.md` §2-2, "every time an action changes"). It writes the resolved name and the number.
    test("what a placement writes into this character's layers is sanitized", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1 } }));
        local action = ctx.HandMade(placements[1].action);
        action.junk = 1;
        DebindPrivate.PlaceArrivedActions(placements);
        check(DebindPrivate.FindLayerID(action), "the action did not land");
        check(action.junk == nil, "a field nothing saves survived the placement");
    end);

    -- **같은 페이로드를 두 번 가져와도 그룹이 안 섞인다.** 키가 같으니 키만으로는 한 덩어리로
    -- 보이는데, 번호가 그 둘을 갈라 세운다.
    test("같은 키로 두 번 들어와도 그룹이 갈린다", function()
        ResetProfile();

        local first = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1 } }));
        DebindPrivate.PlaceArrivedActions(first);
        local second = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 2, key = "F", seq = 1 } }));
        DebindPrivate.PlaceArrivedActions(second);

        local one = DebindPrivate.CollectKeyGroupActions("F", first[1].action.arrivalID);
        local two = DebindPrivate.CollectKeyGroupActions("F", second[1].action.arrivalID);
        check(#one == 1 and one[1].value == 1, "첫 arrival이 " .. #one .. "개");
        check(#two == 1 and two[1].value == 2, "둘째 arrival이 " .. #two .. "개");
        check(#DebindPrivate.CollectKeyGroupActions("F") == 0, "내 것으로 세어졌다");
    end);

    -- **안 보이는 레이어에 앉은 것도 같은 카운터를 쓴다.** `LayerArray`는 이 캐릭터의 뷰라 다른
    -- 직업의 레이어가 통째로 빠지는데, 번호는 그 뷰가 아니라 스토어의 카운터에서 나온다.
    test("다른 직업 레이어에 놓아도 번호는 이어진다", function()
        ResetProfile();

        local mage = { { scope = "class", class = "MAGE", spec = 2, action = {
            type = Constants.SPELL, value = 1, key = "F", arrivalID = DebindPrivate.NextArrivalID() } } };
        DebindPrivate.PlaceArrivedActions(mage);

        -- The premise: it really did land somewhere the layer view does not reach.
        local seen = 0;
        for layerID = 1, 11 do
            local layer = DebindPrivate.GetProfileLayer(layerID);
            if (layer) then
                seen = seen + layer:GetNumActions();
            end
        end
        check(seen == 0, "전제가 틀렸다 - 이 캐릭터의 레이어에서 " .. seen .. "개가 보인다");

        local next2 = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 2, key = "F", seq = 1 } }));
        check(next2[1].action.arrivalID ~= mage[1].action.arrivalID,
            "안 보이는 arrival의 번호를 재사용했다: " .. tostring(next2[1].action.arrivalID));
    end);


    ---------------------------------------------------------------------------
    -- The order inside a group
    ---------------------------------------------------------------------------

    -- **Which of a key's actions goes first is design, not decoration.** It travels as `seq` under
    -- its own name: the number means nothing in the layer that receives it, and what makes that
    -- harmless is that `PlaceArrivedActions` overwrites every one of them on the way in.
    test("실려온 seq가 액션에 남는다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 11, key = "F", seq = 1 },
            { type = Constants.SPELL, value = 22, key = "F", seq = 2 },
            { type = Constants.SPELL, value = 33, key = "F", seq = 3 },
        }));

        check(#placements == 3, "액션 수 " .. #placements);
        for i, placement in ipairs(placements) do
            check(placement.action.seq == i,
                i .. "번째 액션의 seq가 " .. tostring(placement.action.seq));
        end
    end);

    -- **No key, no number** is an invariant of the profile (`ClearKey`), and a hand-made
    -- string is exactly the input that would walk one past it.
    test("키 없이 온 액션의 seq는 버린다", function()
        ResetProfile();
        local action = PlanOne(General({ { type = Constants.SPELL, value = 1, seq = 4 } }));
        check(action.seq == nil, "키 없는 액션이 번호를 들고 들어왔다: " .. tostring(action.seq));
    end);

    -- **Both ends read one whitelist now** (`ACTION_FIELDS`). It used to be a blacklist here, so a
    -- wire field nobody had named rode straight into the profile - which is what forced the ranking
    -- to travel under a name other than `seq` in the first place.
    test("명단에 없는 선의 필드는 액션에 안 남는다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = 1,
              somethingANewerSchemaAdded = true } }));
        check(action.somethingANewerSchemaAdded == nil,
            "모르는 선 필드가 프로필까지 들어왔다");
        check(action.value == 774 and action.key == "F", "명단에 있는 것은 들어와야 한다");
    end);

    --- **Any switch name arrives, defined here or not.**
    ---
    --- A string carrying a name outside `$state1`-`$state5` used to be refused whole (`c6f0b17`).
    --- The reason was not the name but **the solver**: no column was made for that name, so the
    --- condition was invisible, the box became the whole condition space, and the action covered
    --- every binding below it on the key. Once a column is made per name (`Solver.lua`) that reason
    --- is gone, and the refusal alone would be wrong the other way.
    ---
    --- What is left is this format's own rule: **send broken things too, and the receiving side
    --- sees them marked and deletes them.** A name with no definition stands where a spell never
    --- learnt does - ordinary, and not resolved on this machine - and a binding carrying that
    --- condition does not go out.
    test("이 판에 정의가 없는 스위치 조건도 문자열을 거절하지 않는다", function()
        local payload = General({ { type = Constants.SPELL, value = 1, key = "F", seq = 1,
            conditions = { ["$burst"] = true } } });
        check(DebindStorage.PayloadIsImpossible(payload) == false,
            "만들 수 있는 문자열을 거절했다");
    end);

    test("아는 커스텀 상태 조건은 거절 사유가 아니다", function()
        local payload = General({ { type = Constants.SPELL, value = 1, key = "F", seq = 1,
            conditions = { ["$state3"] = true } } });
        check(DebindStorage.PayloadIsImpossible(payload) == false, "멀쩡한 문자열을 거절했다");
    end);

    -- 거절하지 않는 것과 **조건을 들고 도착하는 것**은 다른 답이다. 조건만 조용히 떨어지면
    -- 액션이 넓어져서 도착하고, 그게 위 주석이 말하는 "아래 바인딩을 덮는" 바로 그 모양이다.
    test("정의 없는 스위치 조건이 프로필까지 들어온다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1,
                conditions = { ["$burst"] = false } } }));
        check(action.conditions ~= nil and action.conditions["$burst"] == false,
            "임의 이름 조건이 도중에 사라졌다");
    end);

    test("$상태 조건은 명단에 없어도 통과한다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 1, key = "F", seq = 1,
                conditions = { ["$state3"] = true } } }));
        check(action.conditions["$state3"] == true, "$상태 조건이 걸러졌다");
    end);

    ---------------------------------------------------------------------------
    -- Hand-made strings
    --
    -- **A pasted string is untrusted input and none of this may error.** The schema check turns
    -- away anything from a version we do not know, so what is left is a string somebody built by
    -- hand - which is exactly what that rule exists for. An error here goes off inside
    -- `CommitPayload`, after part of an entry has already been placed.
    ---------------------------------------------------------------------------

    test("액션 자리에 액션이 아닌 것이 있어도 안 터진다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            5,
            { type = Constants.SPELL, value = 1, key = "F", seq = 1 },
            "쓰레기",
        }));
        check(#placements == 1, "액션 수 " .. #placements);
        check(placements[1].action.value == 1, "엉뚱한 것이 들어왔다");
    end);

    test("setstate가 테이블이 아니어도 안 터진다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = "setstate", key = "F", seq = 1, setstate = 5 } }));
        -- Nothing can run a `setstate` the raising step could not read, so it lands as an action
        -- that says what it was (`SanitizeAction`).
        check(action.type == Constants.INVALID and action.formerly and action.formerly.type == "setstate",
            "타입: " .. tostring(action.type));
        check(action.setstate == nil, "포맷 필드가 액션에 남았다");
    end);

    -- **명단은 이름을 거르지 타입을 안 거른다.** 아래 넷은 전부 계산에 쓰인다 - `seq`는 도착
    -- 번호에 더해지고(`PlaceArrivedActions`), `priority`는 `table.sort` 안에서 비교되고,
    -- `units`는 `pairs`로 훑고, `forms`는 `band`를 지난다. 어느 쪽이든 터지는 자리가
    -- 커밋 도중이라, 앞의 액션은 이미 들어간 채로 멈춘다.
    test("타입이 어긋난 선 필드는 안 들어온다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = {},
              priority = {}, units = "쓰레기", forms = "쓰레기" } }));
        check(action.seq == nil, "seq " .. tostring(action.seq));
        check(action.priority == nil, "priority " .. tostring(action.priority));
        check(action.units == nil, "units " .. tostring(action.units));
        check(action.forms == nil, "forms " .. tostring(action.forms));
        check(action.value == 774 and action.key == "F", "멀쩡한 필드까지 걸렀다");
    end);

    -- **A pasted string's broken values land the way a load leaves the same values.** `BuildAction`
    -- hands its copy to `SanitizeAction` and filters nothing first. A filter of its own dropped these
    -- three: the condition went, and the action fired where the same profile loaded from disk was
    -- kept off the key; the broken type left nothing in `formerly` to say what it was.
    test("붙여넣은 깨진 값은 불러올 때와 같은 모양으로 들어온다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = 1,
              conditions = { specs = "쓰레기", groups = "쓰레기" } } }));
        local conditions = action.conditions or {};
        check(type(conditions.specs) == "table" and next(conditions.specs) == nil,
            "specs " .. tostring(conditions.specs));
        check(conditions.groups == 0, "groups " .. tostring(conditions.groups));

        local typed = PlanOne(General({ { type = 5, value = 1, key = "F", seq = 1 } }));
        check(typed.type == Constants.INVALID and typed.formerly and typed.formerly.type == 5,
            "formerly.type " .. tostring(typed.formerly and typed.formerly.type));
    end);

    -- **타입 선언이 틀리면 실패가 조용하다.** 멀쩡한 필드가 임포트에서 걸러지고, 받는 쪽은
    -- 조건 하나가 빠진 액션을 얻는다 - 즉 **더 자주 발동한다.** 위의 두 테스트는 "틀린 값이 안
    -- 들어온다"만 보므로 그 반대 방향을 못 본다.
    --
    -- **값은 명단에서 뽑지 않는다.** 처음엔 선언된 타입으로 표본을 만들었는데, 그러면 선언을
    -- 바꿔도 표본이 같이 바뀌어서 무엇을 먹여도 통과했다. 아래 값은 전부 **애드온이 실제로 그
    -- 필드에 쓰는 것**이고 출처가 옆에 적혀 있다. 그래서 선언 하나를 틀리게 하면 빨개진다.
    --
    -- 명단에 있는데 여기 없으면 그것도 실패다. 필드가 늘면 이 표도 같이 늘어야 한다.
    --- 조건 표 **안쪽**의 실제 값. 바깥 명단과 안쪽 명단이 따로 있으므로 표본도 둘이다.
    local REAL_CONDITIONS = {
        -- `known`은 **무엇을 묻는가**라서 혼자 다르다. 주문 이름이 보통이고, 전문화가 주문을
        -- 정하는 타입 셋에서만 `true`가 "이 액션의 주문"을 뜻한다
        -- (`making-known-a-spell-name.md`). 그 갈래는 아래 테스트가 따로 본다.
        known = "Regrowth",
        -- A yes/no condition is stored as true, false, or nil for not asked.
        combat = true,
        stealth = true,
        extrabar = true,
        mounted = true,
        indoors = true,
        flyable = true,
        advflyable = true,
        flying = true,
        skyriding = true,
        -- Bit masks, compared `== 0` in `Issues.lua`.
        forms = 6,
        groups = 3,
        bartakeover = Constants.BARTAKEOVER_REPLACED + Constants.BARTAKEOVER_PETBATTLE,
        -- **The skyriding offset bit is set as well.** `skyriding` and `bonusbars` read the same
        -- `GetBonusBarOffset()`, so a mask without bit 5 beside `skyriding = true` is a
        -- contradiction `GetBindingIssue` catches (`Issues.lua`). What this sample asks is whether
        -- the types pass, not whether the contradiction is caught; `issue_spec` looks at that.
        bonusbars = 2 + 2 ^ Constants.BONUSBAR_SKYRIDING,
        units = { target = {} },
        -- A mask of specialization indices per class id; 11 is the druid.
        specs = { [11] = Constants.SpecIndexFlag(1) + Constants.SpecIndexFlag(2) },
        -- 전문화 id로 갈린 표이고 그 안이 주문 id 배열 둘이다
        -- (`adding-a-talent-condition.md` §2).
        talents = { [102] = { taken = { 429523 }, notTaken = { 428544 } } },
        ["$state1"] = true,
        ["$state2"] = true,
        ["$state3"] = true,
        ["$state4"] = true,
        ["$state5"] = true,
    };

    local REAL_VALUES = {
        -- 보낸 쪽이 꺼 둔 액션은 꺼진 채로 도착한다. `setActionValue`의 체크박스 갈래이기도
        -- 하다 - 조건이 아니라 액션 최상단이다.
        disabled = true,
        -- Skip when there is nothing to cast, and a resurrection's two switches. Only a resurrection
        -- reads all three, so they ride on one (`REZ_ONLY`); on the spell they would be folded away.
        skipWhenUnusable = true,
        noTargetMassRez = false,
        battleRezOutOfCombat = true,
        -- A spell held at its own rank, on a client whose spells have ranks.
        pinnedSpell = 782,
        -- The id a spell stored by name resolved to. Kept beside a name alone, which `value` is.
        resolvedSpellID = 774,
        -- Another addon's values, waiting for the payload to be added.
        untranslated = { spec1 = true },
        -- What an action nothing can run held. Only an `INVALID` one keeps it (`INVALID_ONLY`).
        formerly = { type = Constants.MACRO, value = 4 },
        -- 어느 누름에서 이 액션이 서는가. 안쪽 이름은 `DebindStorage.CASTING_TYPES`가 든다.
        casting = {
            hoverCastMode = "mouseover", hoverCast = "cast", normalCast = false,
            fallbackToSelf = true,
            selfCastKey = "skip", focusCastKey = "skip",
            autoSelfCast = true, autoUnshift = false,
            autoDismount = true, autoDismountFlying = false,
        },
        -- `Constants.SPELL`은 문자열이다("spell").
        type = Constants.SPELL,
        value = "Rejuvenation",
        key = "F",
        seq = 1,
        priority = 2,
        name = "이름",
        icon = 132219,
        unit = "target",
        conditions = REAL_CONDITIONS,
    };

    local REZ_ONLY = { skipWhenUnusable = true, noTargetMassRez = true, battleRezOutOfCombat = true };
    local INVALID_ONLY = { formerly = true };

    test("애드온이 실제로 쓰는 값이 명단의 타입을 통과한다", function()
        ResetProfile();

        local sent = {};
        local rez = { type = Constants.RESURRECT, key = "G", seq = 1 };
        local invalid = { type = Constants.INVALID, key = "H", seq = 1 };
        for field in pairs(DebindStorage.ACTION_FIELDS) do
            check(REAL_VALUES[field] ~= nil,
                field .. "이 명단에 늘었는데 이 표에는 없다");
            if (REZ_ONLY[field]) then
                rez[field] = REAL_VALUES[field];
            elseif (INVALID_ONLY[field]) then
                invalid[field] = REAL_VALUES[field];
            else
                sent[field] = REAL_VALUES[field];
            end
        end

        for field in pairs(DebindStorage.CONDITION_TYPES) do
            check(REAL_CONDITIONS[field] ~= nil,
                field .. "이 조건 명단에 늘었는데 이 표에는 없다");
        end

        for field in pairs(DebindStorage.CASTING_TYPES) do
            check(REAL_VALUES.casting[field] ~= nil,
                field .. "이 누름 명단에 늘었는데 이 표에는 없다");
        end

        local placements = DebindStorage.PlanArrival(General({ sent, rez, invalid }));
        check(#placements == 3, "액션 수 " .. #placements);
        local action, rezArrived = placements[1].action, placements[2].action;
        local invalidArrived = placements[3].action;
        for field in pairs(REZ_ONLY) do
            check(rezArrived[field] == REAL_VALUES[field],
                field .. "이 " .. tostring(REAL_VALUES[field]) .. " 대신 " .. tostring(rezArrived[field]));
        end
        check(invalidArrived.formerly and invalidArrived.formerly.type == REAL_VALUES.formerly.type
            and invalidArrived.formerly.value == REAL_VALUES.formerly.value,
            "formerly가 안 왔다");
        for field, want in pairs(REAL_CONDITIONS) do
            local got = action.conditions and action.conditions[field];
            if (type(want) == "table") then
                check(type(got) == "table", field .. "이 테이블로 안 왔다: " .. tostring(got));
            else
                check(got == want, field .. "이 " .. tostring(want) .. " 대신 " .. tostring(got));
            end
        end

        -- **`untranslated` is read and dropped on the way in** (`PlanArrival`), so there is nothing
        -- to see here. That it passes the whitelist is what `clique_spec.lua` holds: a Clique
        -- payload's numbers become a condition only if it got through.
        for field, want in pairs(REAL_VALUES) do
            local got = action[field];
            if (REZ_ONLY[field] or INVALID_ONLY[field]) then
                -- Asked of the resurrection and the invalid action above.
                check(got == nil, field .. "이 주문에 남았다");
            elseif (field == "untranslated") then
                check(got == nil, "untranslated이 프로필까지 왔다");
            elseif (type(want) == "table") then
                check(type(got) == "table", field .. "이 테이블로 안 왔다: " .. tostring(got));
            else
                check(got == want, field .. "이 " .. tostring(want) .. " 대신 " .. tostring(got));
            end
        end

        -- **위 반복은 `casting`이 테이블로 왔는지까지만 본다.** 명단에서 빠진 안쪽 이름은
        -- 표가 도착하는 것을 안 막고 그 값만 지워지므로, 안쪽은 이름마다 따로 묻는다.
        for field, want in pairs(REAL_VALUES.casting) do
            local got = action.casting and action.casting[field];
            check(got == want,
                "casting." .. field .. "이 " .. tostring(want) .. " 대신 " .. tostring(got));
        end
    end);

    -- `known`이 실어 오는 세 모양 전부. 이름이 보통이고, 클라이언트가 이름을 못 준 줄은 id를
    -- 그대로 들고 오며, 전문화가 주문을 정하는 타입에서는 `true`가 "이 액션의 주문"이다.
    -- **하나라도 명단에서 빠지면 공유된 액션에서 그 조건만 조용히 사라진다.**
    test("known은 이름과 id와 true 셋 다 실려 온다", function()
        for _, want in ipairs({ "Regrowth", 8936, true }) do
            ResetProfile();
            local action = PlanOne(General({ {
                type = Constants.SPELL, value = 8936, key = "F", seq = 1,
                conditions = { known = want },
            } }));
            local got = action.conditions and action.conditions.known;
            check(got == want, tostring(want) .. " 대신 " .. tostring(got));
        end
    end);

    -- **A value the addon reads the same as its stored spelling is not wrong data**, so it is taken
    -- and folded into that spelling (`sanitizing-actions-with-one-function.md` §6-1).
    test("what reads the same is folded on the way in", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = 1,
                priority = Constants.DEFAULT_IMPORTANCE,
                casting = { normalCast = true },
                skipWhenUnusable = true, noTargetMassRez = false, battleRezOutOfCombat = true,
                resolvedSpellID = 774,
                conditions = { talents = { [102] = { taken = { 700 }, notTaken = {} }, [103] = {} } } },
            { type = Constants.MACROTEXT, value = "/cast Regrowth", key = "F", seq = 2,
                pinnedSpell = 782, conditions = { known = "Regrowth" } },
            { type = Constants.DISPEL, key = "F", seq = 3, conditions = { known = true } },
            { type = Constants.RAIDBUFF, key = "F", seq = 4, skipWhenUnusable = false },
        }));
        check(#placements == 4, "placements: " .. #placements);
        local spell, macro, dispel = placements[1].action, placements[2].action, placements[3].action;
        check(placements[4].action.skipWhenUnusable == nil, "skipWhenUnusable = false stayed");

        check(spell.priority == nil, "priority: " .. tostring(spell.priority));
        check(spell.casting == nil, "casting: " .. tostring(spell.casting));
        check(spell.skipWhenUnusable == nil, "skipWhenUnusable on a spell");
        check(spell.noTargetMassRez == nil and spell.battleRezOutOfCombat == nil,
            "a resurrection switch on a spell");
        check(spell.resolvedSpellID == nil, "resolvedSpellID beside an id");
        local talents = spell.conditions and spell.conditions.talents;
        check(talents and talents[102] and talents[102].notTaken == nil, "the empty list stayed");
        check(talents[102].taken[1] == 700, "the list with something in it went");
        check(talents[103] == nil, "the empty entry stayed");

        check(macro.pinnedSpell == nil, "pinnedSpell on a custom macro");
        check(macro.conditions == nil, "known on a custom macro");

        check(dispel.conditions == nil, "known = true stayed on the dispel");
        check(dispel.skipWhenUnusable == true, "known = true did not become Spell to Cast");
    end);

    -- **A `false` is not a shape the addon writes**, and on a spec-resolved type it split the rebuild's
    -- two readers of `known`. It is dropped, which is what "no condition" already means.
    test("a false known is dropped on the way in", function()
        ResetProfile();
        local action = PlanOne(General({ {
            type = Constants.DISPEL, key = "F", seq = 1,
            conditions = { known = false, combat = true },
        } }));
        check(action.conditions and action.conditions.known == nil,
            "known arrived: " .. tostring(action.conditions and action.conditions.known));
        check(action.conditions.combat == true, "the other condition went with it");
    end);

    -- The value-less types. A type missing from `VALUE_SHAPES` turns the whole string away, so each
    -- has to come through with no value (`SpecSpells.lua`). `DISPEL2` is here because a string
    -- made on camelot, where it has spells of its own, reaches retail as well.
    --
    -- **Asked of `PayloadIsImpossible`, which is where the string is turned away**: `ImportEntry`
    -- asks it before storing. `PlanArrival` never does, so on its own it passed with a type missing
    -- from the table.
    test("전문화가 주문을 정하는 타입은 값 없이 들어온다", function()
        for _, actionType in ipairs({ Constants.DISPEL, Constants.DISPEL2, Constants.RAIDBUFF,
                Constants.RESURRECT }) do
            ResetProfile();
            local payload = General({ { type = actionType, key = "F", seq = 1 } });
            check(DebindStorage.PayloadIsImpossible(payload) == false,
                actionType .. " turned the string away");
            local action = PlanOne(payload);
            check(action.type == actionType, actionType .. "이 " .. tostring(action.type) .. "로 왔다");
            check(action.value == nil, actionType .. "에 값이 붙었다: " .. tostring(action.value));
        end
    end);

    -- If the batch loop raised midway, the actions before it are already `Insert`ed and the renumber
    -- after it never runs: the survivors hold the internal arrival band (`ARRIVAL_SEQ`) for the rest
    -- of the session, until `CleanUpDB` numbers the group again (`SanitizeLayerActions`).
    test("망가진 seq가 있어도 배치가 반쯤 끝나지 않는다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 10, key = "F", seq = 1 },
            { type = Constants.SPELL, value = 20, key = "F", seq = {} },
            { type = Constants.SPELL, value = 30, key = "F", seq = 3 },
        }));
        local key = placements[1].action.key;
        local arrivalID = placements[1].action.arrivalID;
        DebindPrivate.PlaceArrivedActions(placements);

        local placed = 0;
        for _, row in ipairs(DebindPrivate.CollectActionsForKey(key, nil, arrivalID)) do
            placed = placed + 1;
            check(type(row.action.seq) == "number" and row.action.seq < 1000,
                "도착 밴드가 저장에 남았다: " .. tostring(row.action.seq));
        end
        check(placed == 3, "액션 수 " .. placed);
    end);

    ---------------------------------------------------------------------------
    -- Where each action lands
    ---------------------------------------------------------------------------

    -- **한 키는 레이어를 넘어도 한 묶음이다.** The key is on the action and the layer is the path it
    -- sits under, so one set routinely has two addresses. Splitting it would undo the one thing a
    -- keyless string still says: the reader would be handed two headings for what was one key and
    -- would give them two keys - and then both fire.
    test("한 키가 레이어 여럿에 걸쳐도 묶음 하나로 들어온다", function()
        ResetProfile();

        local payload = General({ { type = Constants.SPELL, value = 1, key = "F", seq = 1 } });
        payload.layers.account[CLASS] = { [0] = {
            { type = Constants.SPELL, value = 2, key = "F", seq = 1 } } };
        local placements = DebindStorage.PlanArrival(payload);

        check(#placements == 2, "액션 수 " .. #placements);
        local scopes, oneKey = {}, nil;
        for _, placement in ipairs(placements) do
            -- One key on the wire has to stay one key here, whatever it got renamed to. Two
            -- numbers would head the same set twice and give the reader two decisions to make
            -- about one thing.
            oneKey = oneKey or placement.action.key;
            check(placement.action.key == oneKey, "키가 갈렸다");
            scopes[placement.scope] = placement;
        end
        check(scopes.general, "일반 자리에 안 갔다");
        check(scopes.class and scopes.class.class == CLASS and scopes.class.spec == 0,
            "직업 공용 자리에 안 갔다");
    end);

    -- **A layer is a coordinate, not something to translate.** `entry_spec` measures the addressing
    -- in detail; here it just has to be what the placement actually uses.
    test("목적지는 보낸 쪽 좌표 그대로다", function()
        ResetProfile();
        local _, general = PlanOne(General({ { type = Constants.SPELL, value = 1 } }));
        check(general.scope == "general", "일반이 아니다: " .. tostring(general.scope));

        local _, class = PlanOne(ClassCell(CLASS, 2, { { type = Constants.SPELL, value = 1 } }));
        check(class.scope == "class" and class.class == CLASS and class.spec == 2,
            "직업 좌표가 바뀌었다: " .. tostring(class.class) .. "/" .. tostring(class.spec));
    end);

    -- **Adding takes this class only** (`reshaping-stored-layers.md` 6-2). Another class's account
    -- cell has a place, but this character cannot see it, so what lands there would sit pending
    -- where nobody here can approve or reject it. Ticked, so it is counted.
    test("다른 직업의 계정 칸은 안 들어오고 세어진다", function()
        ResetProfile();
        local payload = General({ { type = Constants.SPELL, value = 3 } });
        payload.layers.account.MAGE = { [2] = { { type = Constants.SPELL, value = 1 },
                                                { type = Constants.SPELL, value = 2 } } };
        local placements, skipped = DebindStorage.PlanArrival(payload);
        check(#placements == 1, "남의 직업 계정 칸이 들어왔다: " .. #placements);
        check(skipped == 2, "안 센다: " .. skipped);
    end);

    test("다른 직업의 계정 칸은 체크된 것만 센다", function()
        ResetProfile();
        local ticked = { type = Constants.SPELL, value = 1 };
        local payload = ClassCell("MAGE", 2, { ticked, { type = Constants.SPELL, value = 2 } });
        local placements, skipped = DebindStorage.PlanArrival(payload,
            { selection = { [ticked] = true } });
        check(#placements == 0, "남의 직업 계정 칸이 들어왔다: " .. #placements);
        check(skipped == 1, "센 수 " .. skipped);
    end);

    -- The dialog's two boxes. Left out on purpose is an answer, not something with nowhere to go.
    test("일반과 이 직업은 고른 것만 들어간다", function()
        ResetProfile();
        local payload = General({ { type = Constants.SPELL, value = 1 } });
        payload.layers.account[CLASS] = { [0] = { { type = Constants.SPELL, value = 2 } } };

        local placements, skipped = DebindStorage.PlanArrival(payload,
            { parts = { general = false, class = true } });
        check(#placements == 1 and placements[1].scope == "class", "일반을 뺐는데 들어왔다");
        check(skipped == 0, "뺀 것을 세었다: " .. skipped);

        placements = DebindStorage.PlanArrival(payload, { parts = { general = true, class = false } });
        check(#placements == 1 and placements[1].scope == "general", "직업을 뺐는데 들어왔다");
    end);

    --- A payload with two characters of this class, `A` and `B`, one action each.
    local function TwoCharacters(a, b)
        local payload = General({});
        payload.layers.account.GENERAL = nil;
        payload.layers[a] = { [CLASS] = { [0] = { { type = Constants.SPELL, value = 1 } } } };
        payload.layers[b] = { [CLASS] = { [0] = { { type = Constants.SPELL, value = 2 } } } };
        return payload;
    end

    -- **One character only** (6-2). Two would stack on the same layers and their overrides would
    -- meet in one cell.
    test("캐릭터는 고른 하나만 들어간다", function()
        ResetProfile();
        local payload = TwoCharacters("Player-9-A", "Player-9-B");
        local placements, skipped = DebindStorage.PlanArrival(payload,
            { parts = { general = true, class = true, character = "Player-9-B" } });
        check(#placements == 1 and placements[1].action.value == 2, "고른 캐릭터가 아닌 것이 들어왔다");
        check(placements[1].scope == "character", "캐릭터 자리가 아니다");
        check(skipped == 0, "안 고른 캐릭터를 세었다: " .. skipped);
    end);

    test("고를 근거가 없으면 캐릭터는 안 들어간다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(TwoCharacters("Player-9-A", "Player-9-B"));
        check(#placements == 0, "둘 중 하나를 멋대로 골랐다: " .. #placements);
    end);

    test("guid가 같은 캐릭터가 처음 고른 것이다", function()
        ResetProfile();
        local choices = DebindStorage.AddChoices(TwoCharacters("Player-9-A", GUID));
        check(choices.character == GUID, "처음 값 " .. tostring(choices.character));
        check(#choices.characters == 2, "후보 수 " .. #choices.characters);
    end);

    test("후보는 체크된 이 직업 캐릭터뿐이다", function()
        ResetProfile();
        local payload = TwoCharacters("Player-9-A", "Player-9-B");
        payload.layers["Player-9-C"] = { MAGE = { [0] = { { type = Constants.SPELL, value = 3 } } } };
        local onlyA = { [payload.layers["Player-9-A"][CLASS][0][1]] = true };
        local choices = DebindStorage.AddChoices(payload, onlyA);
        check(#choices.characters == 1 and choices.characters[1] == "Player-9-A",
            "후보 " .. #choices.characters);
        check(choices.character == "Player-9-A", "하나뿐인 후보가 처음 값이 아니다");
        check(not choices.general and not choices.class, "없는 칸을 있다고 했다");
    end);

    -- A class name no client has. Counted rather than dropped in silence: the window says how many
    -- did not land.
    test("갈 데 없는 주소는 세어서 빠진다", function()
        ResetProfile();
        local payload = General({ { type = Constants.SPELL, value = 2 } });
        payload.layers.account.NOSUCHCLASS = { [0] = { { type = Constants.SPELL, value = 1 } } };
        local placements, skipped = DebindStorage.PlanArrival(payload);
        check(#placements == 1, "빠뜨릴 것을 안 빠뜨렸다");
        check(skipped == 1, "안 센다 - 조용히 사라진다");
    end);

    -- 직업 이름이 아니라 **특성 번호**가 자리를 없애는 쪽. 4특성 캐릭터의 캐릭터 레이어를
    -- 3특성 직업이 받으면 그 액션들은 갈 데가 없고, 그것은 읽는 사람이 뺀 것이 아니라 이 판이
    -- 놓을 데가 없는 것이라 세어야 한다.
    test("이 캐릭터에 없는 특성 번호도 세어서 뺀다", function()
        ResetProfile();
        local payload = General({ { type = Constants.SPELL, value = 3 } });
        payload.layers["1"] = { [CLASS] = { [5] = { { type = Constants.SPELL, value = 1 },
                                                     { type = Constants.SPELL, value = 2 } } } };
        local placements, skipped = DebindStorage.PlanArrival(payload);

        check(#placements == 1, "액션 수 " .. #placements);
        check(skipped == 2, "못 놓은 둘을 안 세었다: " .. skipped);
    end);

    --- Runs `fn` with this class one specialization layer short of what the client says, so that the
    --- number past the last one (`past`) still is a number `ImportAddress` would take for a class that has it.
    --- The shim's class has as many as `MAX_SPEC`, where the range check would refuse the number before the
    --- bound on the count had a say.
    local function WithAShorterClass(fn)
        local real = DebindPrivate.SpecLayerCount;
        local classID = Constants.CLASS_IDS[CLASS];
        local past = real(classID);
        DebindPrivate.SpecLayerCount = function(id)
            local count = real(id);
            return id == classID and count - 1 or count;
        end;
        local ok, err = pcall(fn, past);
        DebindPrivate.SpecLayerCount = real;
        check(ok, err);
    end

    -- **An account cell of this class past the class's specializations has nowhere to go**, as a character cell
    -- does: `LoadLayer` loads no layer past `NUM_SPEC_LAYERS`, so what landed there would sit pending where no tab,
    -- no accept and no login reaches it (`ImportAddress`, the account branch). It is counted, and it is counted
    -- whatever the reader chose, because choosing cannot give it a place.
    test("an account cell of this class past its last specialization is counted and not placed", function()
        WithAShorterClass(function(past)
            ResetProfile();
            local ticked = { type = Constants.SPELL, value = 1 };
            local payload = General({ { type = Constants.SPELL, value = 3 } });
            payload.layers.account[CLASS] = { [past] = { ticked } };
            for _, options in ipairs({ {}, { parts = { general = true, class = true } },
                { parts = { general = true, class = false } } }) do
                local placements, skipped = DebindStorage.PlanArrival(payload, options);
                check(#placements == 1 and placements[1].scope == "general", "placed " .. #placements);
                check(skipped == 1, "counted " .. skipped);
            end
        end);
    end);

    -- **The choices are what the plan will act on.** A box for a cell the plan then places nothing from is a
    -- choice that does nothing, and with nothing else ticked the window has nothing to choose at all.
    test("the add choices leave out a cell the plan has no place for", function()
        WithAShorterClass(function(past)
            ResetProfile();
            local payload = General({});
            payload.layers.account.GENERAL = nil;
            payload.layers.account[CLASS] = { [past] = { { type = Constants.SPELL, value = 1 } } };
            payload.layers["Player-9-A"] = { [CLASS] = { [past] = { { type = Constants.SPELL, value = 2 } } } };
            local choices = DebindStorage.AddChoices(payload);
            check(not choices.general and not choices.class, "a box for a cell with no place");
            check(#choices.characters == 0 and choices.character == nil, "a character for a cell with no place");

            local placements, skipped = DebindStorage.PlanArrival(payload);
            check(#placements == 0 and skipped == 2, "placed " .. #placements .. ", counted " .. skipped);
        end);
    end);

    -- **The receiving character is one**, and a character cell of its class is what it takes. The
    -- key says nothing about where it goes: a guid of some other install and a v2 string's number
    -- both land on this character.
    test("이 직업의 캐릭터 칸은 이 캐릭터로 간다", function()
        for _, owner in ipairs({ "Player-99-ELSEWHERE", "1" }) do
            ResetProfile();
            local payload = General({});
            payload.layers.account.GENERAL = nil;
            payload.layers[owner] = { [CLASS] = { [2] = { { type = Constants.SPELL, value = 1 } } } };
            local _, placement = PlanOne(payload);
            check(placement.scope == "character" and placement.spec == 2,
                owner .. ": " .. tostring(placement.scope) .. "/" .. tostring(placement.spec));
        end
    end);

    -- **A mage's character layer is not a druid's** (`reshaping-stored-layers.md` 2절). Put in by
    -- number it would land in the druid's spec 2, which is Feral and not Fire. It stays out and is
    -- counted, and the window says how many did not land.
    test("다른 직업의 캐릭터 칸은 안 들어오고 세어진다", function()
        ResetProfile();
        local payload = General({ { type = Constants.SPELL, value = 3 } });
        payload.layers["1"] = { MAGE = { [2] = { { type = Constants.SPELL, value = 1 } } } };
        local placements, skipped = DebindStorage.PlanArrival(payload);

        check(#placements == 1, "남의 직업 캐릭터 칸이 들어왔다: " .. #placements);
        check(skipped == 1, "안 센다: " .. skipped);
    end);

    -- **틱은 이제 액션에 붙는다.** 미리보기가 액션을 그리고 거기서 고르므로, 놓이는 것도 액션
    -- 단위로 갈린다 (`building-export-import.md` 12절). 줄 필터와 같은 규칙이 그대로
    -- 선다: 안 고른 것은 빠지되 세지 않는다.
    test("안 고른 액션은 빠지되 세지 않는다", function()
        ResetProfile();
        local mine = { type = Constants.SPELL, value = 1, key = "F" };
        local theirs = { type = Constants.SPELL, value = 2, key = "G" };

        local placements, skipped = DebindStorage.PlanArrival(General({ mine, theirs }),
            { selection = { [mine] = true } });

        check(#placements == 1, "고른 것만 놓여야 한다: " .. #placements);
        check(placements[1].action.value == 1, "엉뚱한 액션이 놓였다");
        check(skipped == 0, "안 고른 것을 못 놓은 것으로 세었다: " .. skipped);
    end);

    -- **What has nowhere to go is counted only where it was ticked.** The preview draws those cells
    -- and their rows tick like any other (`Preview.lua`'s `PlaceOf`), so an unticked one is an answer the
    -- reader gave, and the add's message leaves those out (`CommitSelected`: "Actions the reader
    -- unticked are not in here").
    test("갈 데 없는 칸도 체크된 것만 센다", function()
        ResetProfile();
        local ticked = { type = Constants.SPELL, value = 1 };
        local payload = General({ { type = Constants.SPELL, value = 3 } });
        payload.layers["1"] = { MAGE = { [2] = { ticked, { type = Constants.SPELL, value = 2 } } } };
        payload.layers.account.NOSUCHCLASS = { [0] = { { type = Constants.SPELL, value = 4 } } };
        payload.layers["2"] = { [CLASS] = { [5] = { { type = Constants.SPELL, value = 5 } } } };
        local _, skipped = DebindStorage.PlanArrival(payload, { selection = { [ticked] = true } });
        check(skipped == 1, "센 수 " .. skipped);
    end);

    ---------------------------------------------------------------------------
    -- SETSTATE: v1's subtable, and the shape it lands in
    --
    -- **The rebuild left this file.** The profile stores a type and a name now (§9-1 of
    -- `redesigning-custom-states.md`), so a current payload lands as it arrived and
    -- `BuildAction` has nothing to do with it. What v1 spelled as a `setstate` subtable is a
    -- version step like any other, and it stands one door earlier - `BringPayloadForward`.
    ---------------------------------------------------------------------------

    --- A payload run through the door both entrances go through.
    local function Forwarded(payload)
        local raised, reason = DebindStorage.BringPayloadForward(payload);
        check(raised, "관문이 거절했다: " .. tostring(reason));
        return raised;
    end

    --- The wire shape 3.2 wrote. `Constants.SETSTATE` is gone, so the old type is a literal here
    --- for the same reason the migration step holds one.
    local function V1Setstate(mode, state)
        return V1General({
            { type = "setstate", key = "F", seq = 1,
              setstate = { mode = mode, state = state } } });
    end

    test("v1의 서브테이블이 타입과 이름으로 도착한다", function()
        for _, case in ipairs({
            { mode = "on", type = Constants.SETSWITCH_ON },
            { mode = "off", type = Constants.SETSWITCH_OFF },
            { mode = "toggle", type = Constants.SETSWITCH_TOGGLE },
        }) do
            ResetProfile();
            local action = PlanOne(Forwarded(V1Setstate(case.mode, "$state3")));
            check(action.type == case.type, case.mode .. " -> " .. tostring(action.type));
            check(action.value == "$state3", "이름 " .. tostring(action.value));
            check(action.setstate == nil, "포맷 필드가 액션에 남았다");
        end
    end);

    -- **이 문서 전체가 겨눈 자리다.** 같은 액션이 v1 서브테이블로 와도 지금 모양으로 와도 같은
    -- 것으로 도착해야 한다. 갈리면 액션 모양이 둘이라는 뜻이고, 그러면 마이그레이션도 두 벌이
    -- 된다 (`unifying-action-migration.md`).
    test("v1 페이로드와 새 페이로드가 같은 액션으로 도착한다", function()
        ResetProfile();
        local fromV1 = PlanOne(Forwarded(V1Setstate("toggle", "$state3")));

        local current = General({
            { type = Constants.SETSWITCH_TOGGLE, value = "$state3", key = "F", seq = 1 } });

        ResetProfile();
        local fromCurrent = PlanOne(Forwarded(current));

        for _, field in ipairs({ "type", "value", "key", "seq", "imported" }) do
            check(fromV1[field] == fromCurrent[field],
                field .. ": " .. tostring(fromV1[field]) .. " vs " .. tostring(fromCurrent[field]));
        end
    end);

    -- 3.5 이하가 내보낸 문자열에는 `equipslot`이 그대로 실려 온다. 페이로드는 프로필과 같은
    -- 사다리를 타므로(`Export.lua`의 `BringPayloadDataForward`) 도착하는 것은 새 이름이어야 한다.
    --- A v2 general layer at `dbver`, the shape 3.3 to 4.0 wrote.
    local function V2General(actions, dbver)
        return { v = 2, dbver = dbver, class = CLASS, shared = { GENERAL = actions } };
    end

    test("dbver 6 페이로드의 equipslot은 useslot으로 들어온다", function()
        ResetProfile();
        local old = V2General({ { type = "equipslot", value = 13, key = "F", seq = 1 } }, 6);
        local action = PlanOne(Forwarded(old));
        check(action.type == Constants.USESLOT, "타입이 " .. tostring(action.type));
        check(action.value == 13, "값이 " .. tostring(action.value));
    end);

    --- **The raised payload is what the stored entry keeps** (`Import.lua`'s `Vars` raises entries
    --- in place), so the ladder has to hand it over in the stored shape: no `CleanUpDB` ever
    --- reaches it.
    test("a dbver 6 payload whose only condition the ladder moved keeps no empty conditions", function()
        local old = V2General({ { type = Constants.SPELL, value = 585, key = "F", seq = 1,
            conditions = { units = { hover = {} } } } }, 6);
        local raised = Forwarded(old).layers.account.GENERAL[0][1];
        check(raised.conditions == nil, "an empty conditions table was kept");
    end);

    test("dbver 6 페이로드의 행동 칸 명령은 행동 단축키 액션으로 들어온다", function()
        ResetProfile();
        local old = V2General({ { type = Constants.COMMAND, value = "ACTIONBUTTON3", key = "F", seq = 1 } }, 6);
        local action = PlanOne(Forwarded(old));
        check(action.type == Constants.ACTIONBUTTON, "타입이 " .. tostring(action.type));
        check(action.value == "ACTIONBUTTON3", "값이 " .. tostring(action.value));
    end);

    -- Our catalog only offers the commands in `ACTION_BUTTON_COMMANDS`, so any other name was typed.
    -- **It arrives as it is and its row is marked**, the way a macro name nothing answers to is: the
    -- value is a string of the right type, and what it names is not `SanitizeAction`'s question.
    test("모르는 명령 이름의 행동 단축키 액션도 들어오고 표시된다", function()
        check(not DebindStorage.PayloadIsImpossible(General({
            { type = Constants.ACTIONBUTTON, value = "MULTIACTIONBAR1BUTTON5", key = "F", seq = 1 } })),
            "아는 이름이 걸렸다");
        local unknown = General({ { type = Constants.ACTIONBUTTON, value = "TOGGLEWORLDMAP", key = "F", seq = 1 } });
        check(not DebindStorage.PayloadIsImpossible(unknown), "모르는 이름이 문자열을 거절시켰다");
        ResetProfile();
        local action = PlanOne(unknown);
        check(action.type == Constants.ACTIONBUTTON and action.value == "TOGGLEWORLDMAP",
            "모양이 바뀌었다: " .. tostring(action.type) .. " " .. tostring(action.value));
        check(DebindPrivate.GetBindingIssue(action) == Constants.BINDING_ISSUE_UNKNOWN_ACTION_BUTTON,
            "표시: " .. tostring(DebindPrivate.GetBindingIssue(action)));
    end);

    test("dbver 없는 v1 페이로드의 equipslot도 useslot으로 들어온다", function()
        ResetProfile();
        local action = PlanOne(Forwarded(V1General({ { type = "equipslot", value = 13, key = "F", seq = 1 } })));
        check(action.type == Constants.USESLOT, "타입이 " .. tostring(action.type));
    end);

    -- **A mode nobody knows stays the old type.** What the action meant to do cannot be told, and
    -- picking one of the three would turn an on into an off. The `"setstate"` left behind is a type
    -- this build does not know, so it arrives as an action nothing can run.
    --
    -- **The `value` that came with it goes too.** v1 sent `value` empty, so a number sitting there
    -- was put in by hand, and any number resolves to some switch.
    test("모르는 모드는 안 갈리고, 그래서 못 쓰는 액션이 된다", function()
        local payload = Forwarded(V1Setstate("없는모드", "$state3"));
        local action = payload.layers.account.GENERAL[0][1];
        check(action.type == "setstate", "타입 " .. tostring(action.type));
        check(action.setstate == nil, "서브테이블이 남았다");
        ArrivesInvalid(payload, "setstate", nil);
    end);

    -- **A name nothing defines arrives as it is. This is where the answer changed.**
    --
    -- A name missing from `SWITCH_INDICES` used to leave no value to build, and the whole string was
    -- refused. That came from having to turn the name back into an index, not from a judgment, and
    -- with the stored form a name there is nothing to turn back. What happens after it lands is
    -- already answered: a condition naming an undefined switch is a shape `SanitizeAction` keeps,
    -- and a press does nothing. An action naming one of the five built-ins with no definition can
    -- already be made here, since picking one from the catalog plants no definition
    -- (`GetOrCreateSwitchDefinition`).
    test("정의가 없는 이름도 그대로 도착한다", function()
        ResetProfile();
        local action = PlanOne(Forwarded(V1Setstate("toggle", "$nosuchswitch")));
        check(action.type == Constants.SETSWITCH_TOGGLE, "타입 " .. tostring(action.type));
        check(action.value == "$nosuchswitch", "이름 " .. tostring(action.value));
    end);

    ---------------------------------------------------------------------------
    -- MACRO: a name and nothing else
    ---------------------------------------------------------------------------

    -- A name that resolves stands as a live reference. One that does not is what
    -- `BINDING_ISSUE_MISSING_MACRO` names, and naming it is the whole of this side's job.
    test("이름으로 온 MACRO는 그대로 참조로 선다", function()
        ResetProfile();
        MACROS = { ["내매크로"] = { name = "내매크로", icon = 9, body = "/cast 재생", index = 3 } };

        local action = PlanOne(General({
            { type = Constants.MACRO, value = "내매크로", key = "F", seq = 1 } }));
        check(action.type == Constants.MACRO, "타입 " .. tostring(action.type));
        check(action.value == "내매크로", "이름 " .. tostring(action.value));
    end);

    test("없는 이름으로 와도 그대로 둔다", function()
        ResetProfile();
        local action = PlanOne(General({
            { type = Constants.MACRO, value = "없는것", key = "F", seq = 1 } }));
        check(action.type == Constants.MACRO, "타입이 바뀌었다");
        check(action.value == "없는것", "이름이 바뀌었다");
    end);

    -- **Somebody else's macro body does not come in** (2026-08-18,
    -- `building-export-import.md`). Our export no longer sends one, but a paste is input
    -- somebody else handed over and may hold anything. A string carrying the old shape leaves no
    -- body in the profile and does not turn the action into a `MACROTEXT`.
    test("본문 스냅샷을 달고 와도 본문은 안 앉는다", function()
        ResetProfile();
        MACROS = { ["내매크로"] = { name = "내매크로", icon = 9, body = "/cast 다른것", index = 3 } };

        local action = PlanOne(General({
            { type = Constants.MACRO, value = "내매크로", key = "F", seq = 1,
              macro = { name = "내매크로", body = "/cast 재생", icon = 9, scope = "account" } } }));
        check(action.type == Constants.MACRO, "MACROTEXT로 떨어졌다");
        check(action.value == "내매크로", "값 " .. tostring(action.value));
        check(action.macro == nil, "포맷 필드가 액션에 남았다");
    end);

    -- **`type = macro` means `value` is a name, at every moment.** A slot number is not a
    -- reference, it is a position in a name-ordered list, and one macro created or deleted ahead of
    -- it hands that position to a different macro. No sharing needed: it breaks the next day on the
    -- same account and the same character.
    --
    -- **Our export cannot emit that**, so a string holding one was edited after it was made. The
    -- action arrives as one nothing can run and the rest of the string with it.
    test("숫자를 든 MACRO는 못 쓰는 액션으로 들어온다", function()
        ArrivesInvalid(General({ { type = Constants.MACRO, value = 4, key = "F", seq = 1 } }), Constants.MACRO, 4);
    end);

    -- Everything the addon does make goes through untouched. A false positive here refuses a
    -- perfectly good string and the reader is told to ask for another one that will fail the same
    -- way, so this half matters as much as the half above.
    test("멀쩡한 것은 안 걸린다", function()
        check(not DebindStorage.PayloadIsImpossible(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = 1 },
            { type = Constants.MACRO, value = "내매크로", key = "G", seq = 1 },
            { type = Constants.MACROTEXT, value = "/cast 재생", key = "H", seq = 1 },
            { type = Constants.COMMAND, value = "JUMP", key = "J", seq = 1 },
            { type = Constants.PETACTION, value = "PET_ATTACK", key = "K", seq = 1 },
            { type = Constants.WORLDMARKER, value = 3, key = "L", seq = 1 },
            { type = Constants.SETCUSTOM, value = 1, key = "M", seq = 1 },
            { type = Constants.TARGET, key = "N", seq = 1 },
            { type = Constants.GIVEBACK, key = "O", seq = 1 },
            { type = Constants.SETSWITCH_TOGGLE, value = "$state3", key = "P", seq = 1 } })),
            "멀쩡한 것이 걸렸다");
    end);

    -- **Escape arrives keyless**: nothing can take the game menu's key. A string written at this
    -- `dbver` reaches no migration step, so it is the stored entries' door that takes the key off
    -- (`SanitizePayload`). The action itself comes through, and what the preview describes is the
    -- same keyless action.
    test("an action sent on Escape arrives with no key", function()
        _G.DebindStorageVars = nil;
        local entry = DebindStorage.StorePayload(General({
            { type = Constants.SPELL, value = 585, key = "ESCAPE", seq = 3 } }));
        _G.DebindStorageVars = nil;
        check(entry, "the payload was refused");
        local arrived = entry.payload.layers.account.GENERAL[0][1];
        check(arrived.key == nil, "Escape came through: " .. tostring(arrived.key));
        check(arrived.seq == nil, "the keyless action kept a number: " .. tostring(arrived.seq));
        check(arrived.type == Constants.SPELL and arrived.value == 585, "the action itself did not come through");
        check(DebindStorage.DescribePayload(entry.payload).key == nil, "the preview still names Escape");
    end);

    -- The UI reaches for `value` on these three without asking, so one arriving without it is not a
    -- broken reference to show marked, it is a row that raises while being drawn.
    test("값이 있어야 하는 타입이 값 없이 오면 못 쓰는 액션이 된다", function()
        for _, type in ipairs({ Constants.SETCUSTOM, Constants.COMMAND, Constants.WORLDMARKER }) do
            ArrivesInvalid(General({ { type = type, key = "F", seq = 1 } }), type, nil);
        end
    end);

    -- A type from a Debind that does not exist yet. It cannot be drawn or bound, and guessing at it
    -- is how a key ends up doing something nobody chose.
    test("모르는 타입은 못 쓰는 액션이 된다", function()
        ArrivesInvalid(General({ { type = "직업변경", value = 1, key = "F", seq = 1 } }), "직업변경", 1);
    end);

    -- **The old single type is one nothing knows any more**, so it goes the way a type from a Debind
    -- that does not exist goes. It is reachable two ways: a v1 string whose mode the adapter could
    -- not read (above), and a string somebody wrote by hand.
    test("옛 단일 타입 setstate는 못 쓰는 액션이 된다", function()
        ArrivesInvalid(General({ { type = "setstate", value = "$state3", key = "F", seq = 1 } }), "setstate", "$state3");
    end);

    -- The three that replaced it carry a name, and a number there is a reference to nothing: it
    -- reaches `SetAttribute` as the name of the attribute to set (`ButtonAttributes.lua`).
    test("이름 대신 숫자를 든 SETSWITCH는 못 쓰는 액션이 된다", function()
        ArrivesInvalid(General({ { type = Constants.SETSWITCH_TOGGLE, value = 3, key = "F", seq = 1 } }),
            Constants.SETSWITCH_TOGGLE, 3);
    end);

    -- **No value at all is the opposite.** Since 3c the picker adds an on/off/toggle with no target
    -- (§6-C), so a string exported in that state is **a shape this addon can make**. Caught here,
    -- one half-made row would refuse the whole string, and the receiving side's rule is the other
    -- way: broken things are sent too, and the reader sees the marked row and deletes it.
    test("스위치를 안 고른 SETSWITCH는 안 걸린다", function()
        check(not DebindStorage.PayloadIsImpossible(General({
            { type = Constants.SETSWITCH_TOGGLE, key = "F", seq = 1 } })), "걸렸다");
    end);

    -- **NaN survives the round trip** and raises the moment it is used as a table index, which the
    -- count in `ImportEntry` does. Refused with everything else rather than guarded at each place a
    -- key is indexed by.
    test("NaN 키도 걸린다", function()
        local nan = tonumber("nan") or (0 / 0);
        check(nan ~= nan, "이 인터프리터에서 NaN이 안 만들어졌다");
        check(DebindStorage.PayloadIsImpossible(General({
            { type = Constants.SPELL, value = 1, key = nan, seq = 1 } })), "안 걸렸다");
    end);

    ---------------------------------------------------------------------------
    -- Placing them
    ---------------------------------------------------------------------------

    test("놓으면 그 레이어에 서고 순서 번호를 받는다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 774, key = "F", seq = 1 } }));

        DebindPrivate.PlaceArrivedActions(placements);

        local layer = DebindPrivate.GetProfileLayer(1);
        check(layer:GetNumActions() == 1, "레이어에 안 들어감");
        local action = layer:GetAction(1);
        check(action.key == "F", "보낸 키가 안 남았다: " .. tostring(action.key));
        check(type(action.arrivalID) == "number", "배지가 없다: " .. tostring(action.arrivalID));
        -- **The sender's number does not survive landing.** It is a place inside their layer; this
        -- one hands out its own, which is what makes carrying it on the wire harmless.
        check(action.seq == 1, "이 그룹의 번호가 아니다: " .. tostring(action.seq));
    end);

    -- **보낸 쪽 차례가 그대로 선다.** 도착 번호가 실려온 `seq`를 더하므로, 배치 안의 차례는
    -- 저장 배열 순서가 아니라 보낸 사람이 정한 것이 된다. 아래는 그 둘을 일부러 어긋나게
    -- 세운다 - 배열 순서대로 매기는 구현에서는 3 1 2가 나온다.
    test("한 그룹은 실려온 seq 차례로 번호를 받는다", function()
        ResetProfile();
        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 30, key = "F", seq = 3 },
            { type = Constants.SPELL, value = 10, key = "F", seq = 1 },
            { type = Constants.SPELL, value = 20, key = "F", seq = 2 },
        }));
        DebindPrivate.PlaceArrivedActions(placements);

        local layer = DebindPrivate.GetProfileLayer(1);
        for _, action in layer:Enumerate() do
            check(action.seq == action.value / 10,
                "값 " .. action.value .. "의 번호가 " .. tostring(action.seq));
        end
    end);

    -- **The reader own set on that key is left exactly as it was.** The arrival lands on the same
    -- key -- it was sent on F and F is where it goes -- and stays a separate group all the same,
    -- because a group is `(key, arrivalID)`. A merge is the one thing quarantine cannot take back:
    -- once the two are one set, no field anywhere says which member came from where.
    test("이미 쓰고 있는 키는 건드리지 않는다", function()
        ResetProfile();
        DebindPrivate.GetProfileLayer(1):Insert(
            { type = Constants.SPELL, value = 99, key = "F", seq = 1 });

        local placements = DebindStorage.PlanArrival(General({
            { type = Constants.SPELL, value = 10, key = "F", seq = 1 },
            { type = Constants.SPELL, value = 20, key = "F", seq = 2 },
        }));
        DebindPrivate.PlaceArrivedActions(placements);

        local mine = {};
        for _, row in ipairs(DebindPrivate.CollectActionsForKey("F")) do
            mine[#mine + 1] = row.action.value;
        end
        check(#mine == 1 and mine[1] == 99, "내 키에 섞였다: " .. table.concat(mine, " "));

        -- And the arrival is still one set, in the order it was sent.
        local arrived = {};
        for _, row in ipairs(DebindPrivate.CollectActionsForKey(
                "F", nil, placements[1].action.arrivalID)) do
            arrived[#arrived + 1] = row.action.value;
        end
        check(#arrived == 2 and arrived[1] == 10 and arrived[2] == 20,
            "묶음이 안 남았다: " .. table.concat(arrived, " "));
    end);

    -- **A class this account has never played still has a place.** The address is the store's, not
    -- the eleven layers this character happens to see, so it goes in and waits there - invisible in
    -- this session and reaching no key, which is what quarantine already promises.
    test("이 세션에 없는 직업 레이어도 저장에는 들어간다", function()
        ResetProfile();
        DebindPrivate.PlaceArrivedActions({
            { scope = "class", class = "MAGE", spec = 2,
              action = { type = Constants.SPELL, value = 1, key = "F", arrivalID = 3 } },
        });

        local stored = _G.DebindVars.layers.account.MAGE;
        check(stored and stored[2] and #stored[2] == 1,
            "마법사 특성2 자리에 안 들어갔다");
        check(stored[2][1].seq ~= nil, "순서 번호를 안 받았다");
    end);

    test("자리가 없는 주소를 가리키면 아무것도 안 놓는다", function()
        ResetProfile();
        -- A scope nothing answers to. `PlaceArrivedActions` skips rather than erroring: what it is
        -- handed came off the wire.
        DebindPrivate.PlaceArrivedActions({
            { scope = "raid", action = { type = Constants.SPELL } },
        });
        check(DebindPrivate.GetProfileLayer(1):GetNumActions() == 0, "엉뚱한 데 들어갔다");
    end);

    ---------------------------------------------------------------------------
    -- Finding them again
    ---------------------------------------------------------------------------

    -- **What [Accept all] hands to the approver.** The count on that button and the set it
    -- clears both come from here, so the failure this guards is one number being smaller than the
    -- other - and the leftovers would sit badged in a layer that has no screen of its own until
    -- the reader happens to change specialization.
    test("배지 찾기는 지금 특성 밖의 레이어까지 훑는다", function()
        ResetProfile();
        -- Layer 4 is the class layer of spec 2, and the shim's player is spec 1. An entry lands
        -- there routinely: an action is placed by the scope it was sent with, not by the
        -- specialization the reader happens to be in.
        DebindPrivate.PlaceArrivedActions({
            { scope = "general",
              action = { type = Constants.SPELL, value = 774, key = "F", arrivalID = 3 } },
            { scope = "class", class = CLASS, spec = 2,
              action = { type = Constants.SPELL, value = 774, key = "G", arrivalID = 3 } },
        });

        -- The premise: the layer that walk is not allowed to use really does leave one out.
        local live = 0;
        for _, layer in DebindPrivate.EnumerateProfileLayers() do
            for _, action in layer:Enumerate() do
                if (action.arrivalID) then
                    live = live + 1;
                end
            end
        end
        check(live == 1, "전제가 틀렸다 - 활성 레이어 훑기가 " .. live .. "개를 봤다");

        check(#DebindPrivate.CollectArrivedActions() == 2,
            "오프스펙 레이어의 배지를 놓쳤다");
    end);

    test("배지가 없는 액션은 안 따라온다", function()
        ResetProfile();
        DebindPrivate.PlaceArrivedActions({
            { scope = "general",
              action = { type = Constants.SPELL, value = 774, key = "F", arrivalID = 3 } },
        });
        -- The reader's own, placed the ordinary way. Approving must not reach it.
        DebindPrivate.GetProfileLayer(1):Insert({ type = Constants.SPELL, value = 585, key = "H" });

        local badged = DebindPrivate.CollectArrivedActions();
        check(#badged == 1, "배지 없는 것까지 세었다: " .. #badged);
        check(badged[1].value == 774, "엉뚱한 액션이 나왔다");
    end);

    return T;
end
