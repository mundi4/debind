-- `GetBindingIssue`, branch by branch. No WoW client needed.
--
-- Why it is dangerous: most issues leave their action out of `KeyMap` altogether
-- (`Constants.BINDING_ISSUE_OUTCOMES`).
-- **A false positive here is not a drawing bug, it is a key that does nothing**, and a missed
-- contradiction is a binding that quietly never fires.
--
-- `"@"` lands on the unit each binding aims at, so it meets a condition that unit carries of its
-- own on one axis. The combinations are here.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local GetBindingIssue = DebindPrivate.GetBindingIssue;
    local NEVER = Constants.BINDING_ISSUE_CONDITIONS_NEVER;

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

    --- Looks at the issues of an action that carries both `"@"` and an explicit unit condition.
    --- Stands the spec literal up in **the shape production gives it**: conditions live in
    --- `conditions` (`Profile.lua`'s `KEYS_TO_SAVE`, `GetBindingInfoForAction`).
    ---
    --- The literals are written flat. With `conditions = { ... }` typed by hand at every site, one
    --- line left out drops its condition in silence, and **an action that lost a condition is
    --- wider**: the very kind of mistake the spec is there to catch, made inside the spec.
    ---
    --- **What counts as a condition is not decided here.** `Constants.IsConditionField` is called
    --- as it stands, so a new axis leaves this function alone and it cannot part from production.
    local function nest(action)
        local conditions = action.conditions;
        for k, v in pairs(action) do
            if (Constants.IsConditionField(k)) then
                conditions = conditions or {};
                conditions[k] = v;
                action[k] = nil;
            end
        end
        action.conditions = conditions;
        return action;
    end
    --- A stored row by the name these cases give it: `true` there, `false` none, `"help"`/`"harm"`
    --- there and friendly/hostile.
    local function Row(value)
        if (value == true) then
            return { exists = true };
        elseif (value == false) then
            return { exists = false };
        elseif (value == "help") then
            return { exists = true, reaction = Constants.REACTION_HELP };
        elseif (value == "harm") then
            return { exists = true, reaction = Constants.REACTION_HARM };
        end
        return value;
    end
    local function issueFor(atValue, unitValue)
        local action = {
            type = Constants.SPELL,
            value = 100,
            unit = "target",
            units = { ["@"] = Row(atValue), target = Row(unitValue) },
        };
        return GetBindingIssue(nest(action), "units");
    end

    ---------------------------------------------------------------------------
    -- 진짜 모순 - 이슈가 나야 한다
    ---------------------------------------------------------------------------

    test("존재 x 부재는 모순", function()
        check(issueFor(true, false) == NEVER, "이슈가 안 남");
    end);

    test("부재 x 존재는 모순", function()
        check(issueFor(false, true) == NEVER, "이슈가 안 남");
    end);

    test("부재 x 우호는 모순", function()
        check(issueFor(false, "help") == NEVER, "이슈가 안 남");
    end);

    test("우호 x 부재는 모순", function()
        check(issueFor("help", false) == NEVER, "이슈가 안 남");
    end);

    -- 유닛 하나는 한 값이다. 런타임의 `unitStateExpression`도, 블리자드의
    -- `SecureTemplates.lua`(`helpbutton`/`harmbutton` 치환)도 if/elseif로 푼다.
    -- 한때 "결투 상대는 둘 다"라고 보고 이 조합을 예외로 뺐다가 되돌렸다 --
    -- 결투 상대는 적대로만 잡힌다(유닛 프레임도 적대색이고 힐도 안 들어간다).
    test("우호 x 적대는 모순", function()
        check(issueFor("help", "harm") == NEVER, "이슈가 안 남");
        check(issueFor("harm", "help") == NEVER, "이슈가 안 남");
    end);

    ---------------------------------------------------------------------------
    -- 모순이 아닌 것 - 이슈가 나면 안 된다
    ---------------------------------------------------------------------------

    test("같은 값은 모순이 아님", function()
        check(issueFor("help", "help") == nil, "오탐");
        check(issueFor(false, false) == nil, "오탐");
    end);

    test("존재 x 우호는 포섭 관계라 모순이 아님", function()
        check(issueFor(true, "help") == nil, "오탐");
        check(issueFor("help", true) == nil, "오탐");
    end);

    -- 개별 유닛 조건이 없으면 nil이 "다른 값"으로 읽혀서 `"@"`만 걸어둔 액션
    -- ("대상이 존재할 때만")이 곧바로 모순으로 잡혔던 자리.
    test("\"@\"만 걸린 액션은 모순이 아님", function()
        local action = nest({
            type = Constants.SPELL, value = 100, unit = "target",
            units = { ["@"] = Row(true) },
        });
        check(GetBindingIssue(action, "units") == nil, "오탐 - 비교 상대가 없다");
    end);

    ---------------------------------------------------------------------------
    -- The pointed frame's condition x a unit condition
    --
    -- Aimed at the pointed frame's unit, its own row and `"@"` speak of the same unit. While the
    -- frame condition sat in fields of its own (`hover`/`reactions`) the two were never compared;
    -- folded onto one axis they are.
    ---------------------------------------------------------------------------

    local function hoverAction(reactions, atValue)
        return nest({
            type = Constants.SPELL, value = 100, unit = "unitframe",
            units = { unitframe = { exists = true, reaction = reactions }, ["@"] = Row(atValue) },
        });
    end

    test("hover 반응 x @ 조건이 어긋나면 모순", function()
        check(GetBindingIssue(hoverAction(Constants.REACTION_HELP, "harm")) == NEVER,
            "우호만 걸린 hover에 @=적대인데 이슈가 안 남");
        check(GetBindingIssue(hoverAction(Constants.REACTION_HARM, "help")) == NEVER,
            "적대만 걸린 hover에 @=우호인데 이슈가 안 남");
    end);

    test("hover 반응 x @ 조건이 맞으면 모순이 아님", function()
        check(GetBindingIssue(hoverAction(Constants.REACTION_HELP, "help")) == nil, "오탐");
        check(GetBindingIssue(hoverAction(Constants.REACTION_HELP, true)) == nil,
            "오탐 - 존재는 우호를 포섭한다");
        check(GetBindingIssue(hoverAction(Constants.REACTION_HELP + Constants.REACTION_HARM, "harm")) == nil,
            "오탐 - 적대도 허용된 마스크다");
    end);

    -- hover가 걸린 액션은 마우스오버 중일 때만 발동한다. 그 유닛이 "없을 때"를 같이
    -- 요구하면 남는 상태가 없다.
    test("hover x @=부재는 모순", function()
        check(GetBindingIssue(hoverAction(nil, false)) == NEVER, "이슈가 안 남");
    end);

    ---------------------------------------------------------------------------
    -- A contradiction marks **every group that can fix it**
    --
    -- Several menus take part in one unit's mask going to zero. An action aimed at `hover` with
    -- the hover condition set to [when not pointing] leaves the unit it aims at nowhere to be, and
    -- that can be undone in the hover menu or by picking another unit in the target menu.
    --
    -- Mark only one, and whoever opened the other sees a screen with nothing wrong. Worse, that
    -- group **shows blue (active)**: "a condition is set" and "a condition is broken" read opposite
    -- ways on the same screen.
    ---------------------------------------------------------------------------

    --- 대상이 hover인데 hover 조건이 "안 올렸을 때"다. 겹치는 상태가 없다.
    local function hoverTargetConflict()
        return nest({
            type = Constants.SPELL, value = 100, key = "F1", unit = "unitframe",
            units = { ["@"] = {}, unitframe = { exists = false } },
        });
    end

    test("hover x 대상 모순은 액션 전체에서 잡힌다", function()
        check(GetBindingIssue(hoverTargetConflict()) == NEVER, "이슈가 안 남");
    end);

    test("hover x 대상 모순은 Units 묶음을 칠한다", function()
        check(GetBindingIssue(hoverTargetConflict(), "units") == NEVER,
            "Units 메뉴에 표시가 안 붙는다 - 거기서 고칠 수 있는 문제다");
    end);

    test("hover x 대상 모순은 대상 묶음도 칠한다", function()
        check(GetBindingIssue(hoverTargetConflict(), "unit") == NEVER,
            "대상 메뉴에 표시가 안 붙는다 - 하늘색으로 떠서 정상으로 읽힌다");
    end);

    test("hover x 대상 모순은 그 대상의 서브메뉴도 칠한다", function()
        check(GetBindingIssue(hoverTargetConflict(), "units", nil, "@") == NEVER,
            "\"@\" 서브메뉴에 표시가 안 붙는다");
    end);

    --- `"@"`와 같은 유닛의 명시 조건이 어긋난다. 대상 메뉴와 Units 메뉴 둘 다 고칠 수 있다.
    local function targetUnitConflict()
        return nest({
            type = Constants.SPELL, value = 100, key = "F1", unit = "focus",
            units = {
                ["@"] = { reaction = Constants.REACTION_HELP },
                focus = { reaction = Constants.REACTION_HARM },
            },
        });
    end

    -- **A group that had no hand in it is not marked.** No reaction picked on the unit frame unit
    -- is fixed in that unit's condition menu. Mark the target menu, where nothing was picked, and
    -- where to look gets harder to see, not easier.
    test("hover의 빈 반응만으로 대상 묶음에 표시가 안 붙는다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1", unit = "unitframe",
            units = { unitframe = { reaction = 0 } } });
        check(GetBindingIssue(action, "unit") == nil, "안 거든 묶음을 칠했다");
        check(GetBindingIssue(action, "units") ~= nil, "Units 묶음은 잡아야 한다");
    end);

    -- No group box ticked. **The unit mask is intact**: groups are their own column, not a factor
    -- of the unit states, so without its own code this is a key that never fires with nothing shown.
    local UNITGROUPS_NONE = Constants.BINDING_ISSUE_UNITGROUPS_NONE_SELECTED;

    test("소속을 하나도 안 고르면 그 유닛 묶음이 잡는다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1",
            units = { focus = { group = 0 } } });
        check(GetBindingIssue(action, "units", nil, "focus") == UNITGROUPS_NONE,
            "빈 소속 묶음을 안 잡는다: " .. tostring(GetBindingIssue(action, "units", nil, "focus")));
        check(GetBindingIssue(action) == UNITGROUPS_NONE,
            "액션 전체로 물어도 잡아야 한다");
    end);

    -- Asked about one unit, only that unit answers. Otherwise one unit's empty group marks every
    -- submenu, and which one to fix disappears from the screen.
    test("한 유닛의 빈 소속이 남의 서브메뉴를 안 칠한다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1",
            units = { focus = { group = 0 }, target = {} } });
        check(GetBindingIssue(action, "units", nil, "target") == nil,
            "남의 유닛 서브메뉴에 표시가 붙었다");
    end);

    -- 개체창 유닛의 빈 소속도 `Units` 묶음의 문제다. 그 유닛은 이제 이 메뉴가 줄로 갖고 있다.
    test("hover의 빈 소속은 Units 묶음이 잡는다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1",
            units = { unitframe = { group = 0 } } });
        check(GetBindingIssue(action, "units") == UNITGROUPS_NONE,
            "Units 묶음이 안 잡는다");
        check(GetBindingIssue(action, "units", nil, "focus") == nil,
            "남의 유닛 서브메뉴에 표시가 붙었다");
    end);

    -- The same rule as the empty reaction above, on the group column.
    test("hover의 빈 소속만으로 대상 묶음에 표시가 안 붙는다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1", unit = "unitframe",
            units = { unitframe = { group = 0 } } });
        check(GetBindingIssue(action, "unit") == nil,
            "안 거든 묶음을 칠했다: " .. tostring(GetBindingIssue(action, "unit")));
        check(GetBindingIssue(action, "units") == UNITGROUPS_NONE, "Units 묶음은 잡아야 한다");
    end);

    -- **Asked about `"@"`, only the Resolved Unit row answers.** Another unit's empty row is fixed in
    -- that unit's submenu, and answering here too would mark one the reader has nothing set in.
    test("대상이 없으면 \"@\" 서브메뉴가 남의 모순을 안 보여준다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1",
            units = {
                focus = { reaction = 0 },
            } });
        check(GetBindingIssue(action, "units", nil, "@") == nil,
            "\"@\"가 가리킬 유닛이 없는데 남의 유닛 모순이 떴다");
    end);

    -- The same rule on the group column.
    test("대상이 없으면 \"@\" 서브메뉴가 남의 빈 소속을 안 보여준다", function()
        local action = nest({ type = Constants.SPELL, value = 100, key = "F1",
            units = {
                focus = { group = 0 },
            } });
        check(GetBindingIssue(action, "units", nil, "@") == nil,
            "\"@\"가 가리킬 유닛이 없는데 남의 빈 소속이 떴다");
    end);

    test("\"@\" x 유닛 조건 모순은 양쪽 묶음을 다 칠한다", function()
        check(GetBindingIssue(targetUnitConflict(), "unit") == NEVER,
            "대상 메뉴에 표시가 안 붙는다");
        check(GetBindingIssue(targetUnitConflict(), "units") == NEVER,
            "Units 묶음에 표시가 안 붙는다");
        check(GetBindingIssue(targetUnitConflict(), "units", nil, "focus") == NEVER,
            "그 유닛의 서브메뉴에 표시가 안 붙는다");
    end);

    ---------------------------------------------------------------------------
    -- Whether an action runs over a unit frame (`ActionUnitFrameIsOn`)
    --
    -- **Misread either way, a mouse button breaks.** Read as on, the key is let go and the action's
    -- clicks off a frame stop; read as off, an action that belongs to the frame holds the key and
    -- makes cast key twins no press reaches.
    --
    -- **The bare left and right click run over a frame whatever the action says**
    -- (`deciding-what-a-press-runs.md` §5), so the rest of the answers are asked of `BUTTON3`.
    ---------------------------------------------------------------------------

    local function unitFrameIsOn(fields, key)
        local action = { type = Constants.SPELL, value = 100, key = key or "BUTTON3" };
        for k, v in pairs(fields or {}) do
            action[k] = v;
        end
        return DebindPrivate.ActionUnitFrameIsOn(nest(action));
    end

    test("the bare left and right click run over a frame with no condition", function()
        check(unitFrameIsOn(nil, "BUTTON1") == true, "BUTTON1 read as running off a frame");
        check(unitFrameIsOn({ units = { unitframe = { exists = false } } }, "BUTTON2") == true,
            "BUTTON2 read as running off a frame");
        check(unitFrameIsOn() == false, "BUTTON3 with no condition read as running over a frame");
    end);

    test("a stored unit frame condition runs the action over a frame", function()
        check(unitFrameIsOn({ units = { unitframe = {} } }) == true, "[there] was not read");
        check(unitFrameIsOn({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }) == true,
            "a reaction was not read as the condition being on");
    end);

    -- [when there is none] is not the condition being on. A mouse button fires where the cursor
    -- already is, so that condition never takes a frame click.
    test("[when there is none] does not run the action over a frame", function()
        check(unitFrameIsOn({ units = { unitframe = { exists = false } } }) == false, "false was read as on");
    end);

    -- A turned-off condition stays in storage as a table. Read as on because it is a table, the
    -- answer flips.
    test("a turned-off unit frame condition does not run the action over a frame", function()
        check(unitFrameIsOn({ units = { unitframe = { exists = false } } }) == false,
            "\"when there is none\" was read as on");
        check(unitFrameIsOn({ units = { unitframe = { disabled = true,
            reaction = Constants.REACTION_HELP } } }) == false,
            "a remembered value was read as on");
    end);

    -- **A saved command with hover on a mouse button stays on its key.** It binds as a block like
    -- every other saved command (`dropping-the-game-fallback.md` §3); an issue here would
    -- take it out of `KeyMap`, leave no block, and let the action under it fire instead.
    test("호버를 켠 명령 액션도 마우스 버튼 키에서 안 빠진다", function()
        check(DebindPrivate.IsKeyInvalidForAction(nest({
            type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "BUTTON3",
            units = { unitframe = {} },
        }), "BUTTON3") == nil, "호버를 켠 명령 액션에 이슈가 났다");
    end);

    -- **A mouse button with META held cannot be told apart on a frame.** The restricted environment
    -- has no `IsMetaKeyDown` (`RestrictedEnvironment.lua`), so the snippet that picks the list at the
    -- click reads Alt, Ctrl and Shift only, and `GetModifierIndex` folds the `META-` prefix to 0 --
    -- the unmodified click's slot. The keys are walked in alphabetical order, so the one overwritten
    -- is the working `BUTTON2`.
    --
    -- **The code is named twice on purpose.** Compared against the constant alone, the assertion
    -- passes while both sides are `nil`, which is every state before the branch exists.
    test("a mouse button with META held is refused on a unit frame", function()
        check(Constants.BINDING_ISSUE_NOT_SUPPORTED_META_CLICK == "NOT_SUPPORTED_META_CLICK",
            "이슈 코드가 없다");
        check(DebindPrivate.IsKeyInvalidForAction(nest({
            type = Constants.SPELL, value = 100, key = "META-BUTTON2",
            units = { unitframe = {} },
        }), "META-BUTTON2") == Constants.BINDING_ISSUE_NOT_SUPPORTED_META_CLICK,
            "META를 쥔 개체창 클릭에 이슈가 안 났다");
    end);

    -- Off a frame the same key holds itself (`PrepareKeyBindings`' `holdsKey`) and the game's own
    -- binding system answers the press, which takes `META-` prefixes. Nothing to refuse.
    test("a mouse button with META held is left alone off a unit frame", function()
        check(DebindPrivate.IsKeyInvalidForAction(nest({
            type = Constants.SPELL, value = 100, key = "META-BUTTON4",
        }), "META-BUTTON4") == nil, "개체창을 안 타는 META 클릭에 이슈가 났다");
    end);

    ---------------------------------------------------------------------------
    -- 매크로 본문의 정의되지 않은 `[$상태]`
    --
    -- 파서는 `[a-zA-Z0-9_]+`면 무엇이든 상태 인자로 통과시킨다. 정의를 못 찾으면 코드젠이
    -- 그 자리를 `""`로 구웠고, `[$typo]`가 `[]`가 되어 **항상 참**이 됐다 - 오타 하나가
    -- 바인딩을 덜 나가게 하는 게 아니라 **더** 나가게 만든다. 키바인딩 애드온에서 가장
    -- 나쁜 실패 방향이라 마커로 앞을 막고 코드젠에서 뒤를 막는다.
    --
    -- 이 마커가 오탐이면 멀쩡한 매크로 바인딩이 `KeyMap`에서 통째로 빠진다. 그래서 아래
    -- "이슈가 나면 안 되는" 절반이 나는 쪽만큼 중요하다.
    ---------------------------------------------------------------------------

    local UNDEFINED = Constants.BINDING_ISSUE_UNDEFINED_SWITCH;

    local function macroAction(body)
        return { type = Constants.MACROTEXT, value = body, key = "F1" };
    end

    --- **정의는 이 스펙이 세운다.** 예전엔 이름이 `$state1`~`$state5`이기만 하면 정의된 것으로
    --- 쳤고, 그 다섯은 로드마다 심겼으니 아무 데도 안 세워도 답이 나왔다. 이제 판정은
    --- "정의가 있느냐"이고 정의는 누가 만들어야 있다 - 세우지 않으면 이 절의 절반이 앞서 돈
    --- 다른 스펙이 프로필에 남긴 것을 읽게 된다.
    DebindPrivate.Switches = {
        ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL, value = false },
        ["$state5"] = { mode = Constants.SWITCH_MODES.MANUAL, value = false },
        -- 다섯 밖의 이름도 정의될 수 있다는 것이 이 단계에서 바뀐 것이다. 아래 "정의되지 않은"
        -- 절반이 **이름의 생김새가 아니라 정의의 유무**를 보는지가 이 한 줄에 걸린다.
        ["$burst"] = { mode = Constants.SWITCH_MODES.MANUAL, value = false },
    };

    test("정의된 상태 이름은 이슈가 아니다", function()
        check(GetBindingIssue(macroAction("/cast [$state1] Foo")) == nil, "오탐 - 키가 죽는다");
        check(GetBindingIssue(macroAction("/cast [no$state5] Foo")) == nil, "오탐 - 키가 죽는다");
        check(GetBindingIssue(macroAction("/cast [@focus,harm] Foo")) == nil,
            "오탐 - 상태를 안 쓰는 매크로다");
    end);

    -- 판정이 이름의 생김새였을 때는 `$state`로 시작하지 않는 이름이 무조건 미정의였다.
    test("다섯 밖의 이름도 정의돼 있으면 이슈가 아니다", function()
        check(GetBindingIssue(macroAction("/cast [$burst] Foo")) == nil,
            "정의해둔 이름을 미정의로 읽었다 - 키가 죽는다");
        check(GetBindingIssue(macroAction("/cast [no$burst] Foo")) == nil,
            "부정형에서 정의해둔 이름을 미정의로 읽었다");
    end);

    -- 그 반대편. 다섯 안의 이름이어도 정의가 없으면 미정의다 - 다섯을 미리 안 만들면서
    -- 실제로 생기는 경우고, 코드젠도 그 이름을 `known:0`으로 굽는다.
    test("다섯 안의 이름도 정의가 없으면 이슈가 난다", function()
        check(GetBindingIssue(macroAction("/cast [$state3] Foo")) == UNDEFINED,
            "정의가 없는데 이름 생김새로 통과시켰다 - 매크로가 조건을 잃은 채 나간다");
    end);

    test("정의되지 않은 이름은 이슈가 난다", function()
        check(GetBindingIssue(macroAction("/cast [$typo] Foo")) == UNDEFINED, "이슈가 안 남");
    end);

    -- 부정형은 지금도 `known:0`으로 구워져 거짓으로 떨어진다 - 위험하지는 않다. 그래도
    -- 오타인 것은 똑같고, 한쪽만 말해주면 사용자는 고친 뒤에도 왜 안 되는지 모른다.
    test("부정형 오타도 이슈가 난다", function()
        check(GetBindingIssue(macroAction("/cast [no$typo] Foo")) == UNDEFINED, "이슈가 안 남");
    end);

    -- `States[]`도 정의 표도 정확히 일치한다. 대소문자가 다르면 런타임에 그냥 미정의고,
    -- 눈으로는 맞아 보이는 것이 이 검사가 있어야 하는 이유다.
    test("대소문자가 다르면 미정의다", function()
        check(GetBindingIssue(macroAction("/cast [$State1] Foo")) == UNDEFINED, "이슈가 안 남");
    end);

    --- The names the issue list gives for `UNDEFINED`, joined in the order it gives them.
    local function UndefinedNames(action)
        local names = {};
        for _, issue in ipairs(DebindPrivate.ListBindingIssues(action, "switches")) do
            if (issue.code == UNDEFINED) then
                names[#names + 1] = tostring(issue.arg);
            end
        end
        return table.concat(names, " ");
    end

    -- The tooltip prints the name, so the issue has to carry the one that is wrong, not a defined one
    -- beside it.
    test("the issue names the switch nothing defines", function()
        local names = UndefinedNames(macroAction("/cast [$state1,no$typo] Foo"));
        check(names == "$typo", "named: " .. names);
        names = UndefinedNames(macroAction("/cast [$state1] Foo"));
        check(names == "", "a defined name was named: " .. names);
    end);

    -- 본문을 파싱하는 타입만 본다. 다른 타입의 `value`는 매크로 본문이 아니라서 같은
    -- 글자가 들어 있어도 조건이 아니다.
    test("매크로 본문이 아닌 타입은 안 본다", function()
        local action = { type = Constants.ITEM, value = "/cast [$typo] Foo", key = "F1" };
        check(GetBindingIssue(action) == nil, "오탐 - 본문으로 읽었다");
    end);

    -- 조건 메뉴가 없는 갈래라 짚어 묻는 호출자는 없지만, 갈래 이름은 있어야 다른 갈래를
    -- 짚어 묻는 자리(단축키 칸, 서브메뉴)가 이 이슈를 자기 것으로 착각하지 않는다.
    test("다른 갈래를 물으면 안 나온다", function()
        check(GetBindingIssue(macroAction("/cast [$typo] Foo"), "key") == nil, "단축키 칸에 표시가 붙는다");
        check(GetBindingIssue(macroAction("/cast [$typo] Foo"), "unit") == nil, "대상 메뉴에 표시가 붙는다");
        check(GetBindingIssue(macroAction("/cast [$typo] Foo"), nil, "switches") == nil,
            "갈래를 껐는데도 나온다");
    end);

    ---------------------------------------------------------------------------
    -- A condition on a switch nothing defines
    --
    -- **The third place a switch is named, and the last one to be marked.** It could not dangle
    -- while the five always had definitions planted for them, and the `dbver` 6 step keeps every
    -- definition a condition still names -- so nothing in a migrated profile reaches this. What
    -- reaches it is the two things that arrived with §6-B: a switch **deleted** from the list, and
    -- an imported string naming one this profile never had.
    --
    -- **The mark changes nothing about what fires.** Codegen bakes the condition whether or not
    -- anything defines the name, and the restricted side compares `States[name] ~= v` against a
    -- `nil` -- so the binding already never matched, on `true` or on `false` alike. What the mark
    -- adds is the reason, on the row and in the tooltip, instead of a binding that looks ordinary
    -- and quietly does nothing.
    ---------------------------------------------------------------------------

    local function conditionAction(conditions)
        return { type = Constants.SPELL, value = 1, key = "F1", conditions = conditions };
    end

    test("정의 없는 스위치를 조건으로 건 액션은 이슈가 난다", function()
        check(GetBindingIssue(conditionAction({ ["$typo"] = true })) == UNDEFINED,
            "켜짐 조건이 멀쩡한 줄로 그려진다 - 눌러도 아무 일이 없는데 이유가 화면에 없다");
        -- 꺼짐 조건도 같이 죽는다. `States[이름]`이 nil이라 `nil ~= false`가 참이 되어
        -- 안 맞는 쪽으로 떨어진다 - 여기만 빠뜨리면 절반이 조용한 채로 남는다.
        check(GetBindingIssue(conditionAction({ ["$typo"] = false })) == UNDEFINED,
            "꺼짐 조건은 안 잡는다");
    end);

    test("정의된 스위치를 조건으로 건 액션은 이슈가 아니다", function()
        check(GetBindingIssue(conditionAction({ ["$state1"] = true })) == nil,
            "오탐 - 멀쩡한 조건부 바인딩이 통째로 죽는다");
        check(GetBindingIssue(conditionAction({ ["$burst"] = false })) == nil,
            "다섯 밖의 이름을 정의해둔 채로 미정의로 읽었다");
    end);

    -- 액션의 `value`를 안 보는 타입에도 조건은 걸린다. 본문이나 대상만 보던 시절의 가드가
    -- 남아 있으면 주문 액션의 조건은 통째로 안 읽힌다.
    test("본문도 대상도 없는 타입의 조건까지 본다", function()
        check(GetBindingIssue({ type = Constants.SPELL, value = 585, key = "F1",
            conditions = { ["$typo"] = true } }) == UNDEFINED, "값이 문자열이 아니면 안 본다");
    end);

    -- **Why there is a door that asks the conditions alone.** The switch box of the condition menu
    -- is marked by this answer (`ActionMenuTree.lua`'s `Groups.Switches`), and the door that asks all three
    -- would **mark the condition box over one typo in the body** - a mark pointing at the wrong
    -- place while the conditions are fine.
    test("조건만 보는 문은 본문과 대상을 안 본다", function()
        local body = macroAction("/cast [$typo] Foo");
        check(UndefinedNames(body) == "$typo", "the body's typo is not an issue, so this measures nothing");
        check(DebindPrivate.GetUndefinedSwitchCondition(body) == nil,
            "본문 오타로 조건 칸에 표시가 붙는다");

        local target = { type = Constants.SETSWITCH_ON, value = "$typo", key = "F1" };
        check(DebindPrivate.GetUndefinedSwitchCondition(target) == nil,
            "대상 오타로 조건 칸에 표시가 붙는다");

        check(DebindPrivate.GetUndefinedSwitchCondition(conditionAction({ ["$typo"] = true }))
            == "$typo", "조건은 잡아야 한다");
    end);

    -- 이름을 문장에 찍어 넣는 자리가 있으므로(메뉴), 여러 개일 때 **매번 같은 이름**이 나와야
    -- 한다. `pairs` 순서를 그대로 쓰면 열 때마다 다른 이름이 나온다.
    test("정의 없는 조건이 여럿이면 늘 같은 이름을 낸다", function()
        local action = conditionAction({ ["$zzz"] = true, ["$aaa"] = true, ["$mmm"] = false });
        for _ = 1, 5 do
            check(DebindPrivate.GetUndefinedSwitchCondition(action) == "$aaa",
                "열 때마다 다른 이름이 나온다");
        end
    end);

    ---------------------------------------------------------------------------
    -- An on/off/toggle action naming a switch nothing defines
    --
    -- **A switch is named in two places and only one of them is a macro body.** The other is
    -- `action.value` on the three setting types, where no parser runs, no condition row draws it,
    -- and until now nothing looked: the row drew clean and the press set a name that exists
    -- nowhere. The switch never came on, and nothing on screen said why.
    --
    -- **The mark is the whole warning.** An imported string plants no definitions on purpose
    -- (`building-export-import.md`), so a shared action pointing at a switch the reader
    -- has never made arrives with nothing else to announce it.
    --
    -- Marked means dropped from `KeyMap`, which is what the missing-macro branch below already
    -- does and for the same reason: a key that did nothing on press loses nothing by not binding.
    ---------------------------------------------------------------------------

    local function setSwitchAction(actionType, name)
        return { type = actionType, value = name, key = "F1" };
    end

    test("정의 없는 이름을 가리키는 스위치 액션은 이슈가 난다", function()
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_ON, "$typo")) == UNDEFINED,
            "켜기가 아무 데도 없는 이름을 가리킨 채 멀쩡한 줄로 그려진다");
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_OFF, "$typo")) == UNDEFINED,
            "끄기가 아무 데도 없는 이름을 가리킨 채 멀쩡한 줄로 그려진다");
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_TOGGLE, "$typo")) == UNDEFINED,
            "전환이 아무 데도 없는 이름을 가리킨 채 멀쩡한 줄로 그려진다");
    end);

    -- The other half, and it is the expensive one to get wrong: a false positive here takes a
    -- working switch action out of `KeyMap`.
    test("정의된 이름을 가리키는 스위치 액션은 이슈가 아니다", function()
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_ON, "$state1")) == nil,
            "오탐 - 키가 죽는다");
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_TOGGLE, "$burst")) == nil,
            "다섯 밖의 이름을 정의해둔 채로 미정의로 읽었다");
    end);

    -- 같은 갈래다. 갈래를 끈 호출에서도 같이 꺼져야 둘이 한 갈래로 산다.
    test("스위치 액션도 states 갈래다", function()
        check(GetBindingIssue(setSwitchAction(Constants.SETSWITCH_ON, "$typo"), nil, "switches") == nil,
            "갈래를 껐는데도 나온다");
    end);

    -- 정규화 자체(`"@"`가 언제 지워지는가, 대상이 언제 채워지는가)는 `normalize_spec.lua`가
    -- 본다. 여기는 그 결과에 이슈가 붙는지만 본다.

    ---------------------------------------------------------------------------
    -- The names an expression calls
    --
    -- **The fifth place a name is written, and the only one not inside an action.** The four above
    -- are answered by asking an action, but an expression lives in a definition - there is no
    -- action to hand over, so `GetBindingIssue` cannot see it at all. Hence a door of its own, and
    -- the Switches tab is the one place that reads it.
    --
    -- What happens without it: the deleted name is baked as `known:0` (`EmitMacroTextArg`), the
    -- switch is false for good, and the expression still looks right on screen. Leaving references
    -- behind on a delete is the design (`DeleteSwitch`), and without a mark that design does not
    -- hold.
    ---------------------------------------------------------------------------

    local GetUndefinedSwitchInExpr = DebindPrivate.GetUndefinedSwitchInExpr;

    test("계산식이 부르는 정의 없는 이름을 돌려준다", function()
        check(GetUndefinedSwitchInExpr("[$typo]", "$derived") == "$typo", "안 잡는다");
        check(GetUndefinedSwitchInExpr("[$state1,$typo]", "$derived") == "$typo",
            "멀쩡한 이름 뒤에 오면 못 잡는다");
    end);

    -- The false-positive side. Wrong here, a sound expression switch sits marked and the reader goes
    -- to fix something with nothing to fix.
    test("정의된 이름만 부르는 계산식은 깨끗하다", function()
        check(GetUndefinedSwitchInExpr("[$state1]", "$derived") == nil, "오탐");
        check(GetUndefinedSwitchInExpr("[combat,nostealth]", "$derived") == nil,
            "스위치를 안 부르는 계산식인데 뭔가 돌려준다");
        -- **`@hover`이지 `@focus`가 아니다.** 파서가 인자로 적어두는 것은 값을 갈아끼워야 하는
        -- 별칭뿐이고, 맨 유닛 토큰은 글자 그대로 남아 인자 목록에 아예 안 들어온다 - 그것으로는
        -- 인자 종류를 안 보는 판까지 통과한다.
        check(GetUndefinedSwitchInExpr("[@unitframe,harm]", "$derived") == nil, "유닛을 스위치로 읽었다");
    end);

    -- **A reference to itself is not undefined.** Codegen bakes that place empty
    -- (`EmitMacroTextArg`) rather than as a dead name. Not told apart here, `$a` holding `[$a]` is
    -- marked for good, and the reader is told to make a name that cannot be made.
    test("자기 자신을 부르는 것은 미정의가 아니다", function()
        check(GetUndefinedSwitchInExpr("[$a]", "$a") == nil, "자기 참조를 죽은 이름으로 읽었다");
        check(GetUndefinedSwitchInExpr("[$a,$typo]", "$a") == "$typo",
            "자기 참조를 건너뛰면서 뒤의 오타까지 놓쳤다");
    end);

    -- 부정형도 같이 본다. 매크로 본문 쪽과 같은 이유다 - 지금도 거짓으로 떨어져 위험하지는
    -- 않지만 오타인 것은 똑같고, 한쪽만 말해주면 고쳐도 왜 안 되는지 알 수 없다.
    test("부정형 오타도 잡는다", function()
        check(GetUndefinedSwitchInExpr("[no$typo]", "$derived") == "$typo", "안 잡는다");
    end);

    -- 답이 `[식]`이 아닌 행은 계산식을 안 읽는데 글자는 들고 있다(`SetSwitchAnswer`가 일부러
    -- 안 지운다). 그 nil이 여기까지 오므로 문이 스스로 답해야 한다.
    test("계산식이 없으면 nil이다", function()
        check(GetUndefinedSwitchInExpr(nil, "$derived") == nil, "nil에 터진다");
        check(GetUndefinedSwitchInExpr("", "$derived") == nil, "빈 문자열에 뭔가 돌려준다");
    end);

    ---------------------------------------------------------------------------
    -- A `MACRO` naming a macro that is not here
    --
    -- The one issue branch about what an action **points at**. Before it existed such an action
    -- bound normally and did nothing on press -- no error, no mark -- which is the failure the
    -- sharing format's "send broken things too, the reader sees them marked" rule leans on
    -- (`building-export-import.md`).
    --
    -- Both halves matter as much as they do above: a false positive here does not grey a row, it
    -- takes a working macro binding out of `KeyMap` entirely.
    ---------------------------------------------------------------------------

    local MISSING_MACRO = Constants.BINDING_ISSUE_MISSING_MACRO;

    -- `export_spec` installs its own `GetMacroInfo` on the same global, so this spec stands up the
    -- store it wants rather than borrowing whatever ran last.
    local MACROS = {};
    _G.GetMacroInfo = function(nameOrIndex)
        local macro = MACROS[nameOrIndex];
        if (not macro) then
            return nil;
        end
        return macro.name, macro.icon, macro.body;
    end

    MACROS = {
        ["Kick+Pet"] = { name = "Kick+Pet", icon = 1, body = "/cast Kick" },
        [3] = { name = "By index", icon = 1, body = "/cast Kick" },
    };

    local function macroValueAction(value)
        return { type = Constants.MACRO, value = value, key = "F1" };
    end

    test("있는 매크로는 이슈가 아니다", function()
        check(GetBindingIssue(macroValueAction("Kick+Pet")) == nil, "오탐 - 멀쩡한 키가 죽는다");
    end);

    test("없는 매크로는 이슈가 난다", function()
        check(GetBindingIssue(macroValueAction("Kick+Pet2")) == MISSING_MACRO, "이슈가 안 남");
    end);

    -- The store is keyed by exactly what the game answers to. A name that only differs in case is
    -- a different macro to `GetMacroInfo`, and the row shows the two spelled the same way.
    test("대소문자가 다르면 없는 매크로다", function()
        check(GetBindingIssue(macroValueAction("kick+pet")) == MISSING_MACRO, "이슈가 안 남");
    end);

    -- **A macro reference is a name, at every moment.** `GetMacroInfo` answering to a slot number
    -- as well is the trap: a number is a position in a name-ordered list, so it still resolves the
    -- day after a macro sorting ahead of it is created or deleted, and what it resolves to is a
    -- different macro. Nothing is marked, because nothing broke. This is not about one install
    -- reading another's string; it is one account on its own.
    --
    -- Nor is there a way back to a name. Asking what slot 3 holds answers for the store as it is
    -- right now, which guesses at what was meant.
    --
    -- So this branch is the last gate. A number is not asked about, it is reported. Reporting drops
    -- the action out of `KeyMap` (`BuildKeyMap`), which is what leaves a number no path to a
    -- binding.
    test("슬롯 번호는 물어보지도 않고 이슈다", function()
        check(GetBindingIssue(macroValueAction(3)) == MISSING_MACRO,
            "풀리는 번호라고 통과시키면 그 자리 매크로가 조용히 눌린다");
        check(GetBindingIssue(macroValueAction(4)) == MISSING_MACRO, "없는 번호가 안 걸림");
    end);

    -- The rest of the same gate. Letting a valueless `MACRO` through leaves a key that does nothing
    -- when pressed sitting in the list wearing an ordinary face.
    test("이름이 아니면 무엇이든 이슈다", function()
        check(GetBindingIssue(macroValueAction(nil)) == MISSING_MACRO, "값 없는 매크로가 안 걸림");
        check(GetBindingIssue(macroValueAction({})) == MISSING_MACRO, "테이블이 안 걸림");
    end);

    -- The tooltip takes this through `%s`, so the case with no name to print must not put the word
    -- "nil" in front of the user.
    test("적을 이름이 없으면 빈 문자열이지 nil이라는 글자가 아니다", function()
        check(DebindPrivate.GetMissingMacroName(macroValueAction(nil)) == "",
            "값 " .. tostring(DebindPrivate.GetMissingMacroName(macroValueAction(nil))));
        check(DebindPrivate.GetMissingMacroName(macroValueAction(3)) == "3", "번호는 그대로 보인다");
    end);

    -- Every other type stores something that resolves the same way on every install, so nothing
    -- else may be reported here. `MACROTEXT` matters most: its body travels whole, and a body that
    -- happens to hold a macro's name is not a reference to it.
    test("다른 타입은 안 본다", function()
        check(GetBindingIssue({ type = Constants.MACROTEXT, value = "/cast Kick+Pet2", key = "F1" })
            ~= MISSING_MACRO, "오탐 - 본문을 이름으로 읽었다");
        check(GetBindingIssue({ type = Constants.COMMAND, value = "Kick+Pet2", key = "F1" })
            ~= MISSING_MACRO, "오탐 - 명령 이름을 매크로로 읽었다");
    end);

    test("틀린 이름을 그대로 돌려준다", function()
        check(DebindPrivate.GetMissingMacroName(macroValueAction("Kick+Pet2")) == "Kick+Pet2",
            "이름을 못 돌려주면 툴팁이 무엇을 고칠지 말할 수 없다");
        check(DebindPrivate.GetMissingMacroName(macroValueAction("Kick+Pet")) == nil, "오탐");
    end);

    --- **Asking about a category that does not exist is caught under DEBUG.**
    ---
    --- A name nothing answers slips past every `if` and comes out nil, which looks the same as "no
    --- problem", so while the list rows asked four dead categories that way nothing said so. A
    --- shipped build does not stop: what a wrong question loses is one mark, and that is no reason
    --- to kill a key.
    test("없는 갈래로 물으면 DEBUG에서 걸린다", function()
        if (not Constants.DEBUG) then
            return;
        end
        local action = nest({ type = Constants.SPELL, value = 100, key = "F", combat = true });
        check(pcall(GetBindingIssue, action, "combat") == false,
            "`combat`은 갈래가 없는데 조용히 nil이 나온다");
        check(pcall(GetBindingIssue, action, "groups") == true, "있는 갈래가 걸렸다");
    end);

    test("다른 갈래를 물으면 안 나온다", function()
        check(GetBindingIssue(macroValueAction("Kick+Pet2"), "key") == nil, "단축키 칸에 표시가 붙는다");
        check(GetBindingIssue(macroValueAction("Kick+Pet2"), "unit") == nil, "대상 메뉴에 표시가 붙는다");
        check(GetBindingIssue(macroValueAction("Kick+Pet2"), nil, "macro") == nil,
            "갈래를 껐는데도 나온다");
    end);

    ---------------------------------------------------------------------------
    -- The two types that hand the rest of a key to the game
    ---------------------------------------------------------------------------

    -- **A tail is not a fault** (`handing-the-rest-of-a-key-to-the-game.md` 2-8). Every one saved
    -- while they bound as a plain block was turned into a BLOCK by the migration, so a row of
    -- either type is one the reader put there to hand the key on.
    test("an unused or command action is not reported", function()
        local unused = { type = Constants.GIVEBACK, key = "F1" };
        check(GetBindingIssue(unused) == nil, "unused: " .. tostring(GetBindingIssue(unused)));
        local command = { type = Constants.COMMAND, value = "TOGGLEWORLDMAP", key = "F1" };
        check(GetBindingIssue(command) == nil, "command: " .. tostring(GetBindingIssue(command)));
    end);

    test("the action button action that replaced a command is not reported", function()
        local action = { type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON3", key = "F1" };
        check(GetBindingIssue(action) == nil, "reported: " .. tostring(GetBindingIssue(action)));
    end);

    ---------------------------------------------------------------------------
    -- An axis with every value turned off
    ---------------------------------------------------------------------------

    -- **A mask of zero is not "no restriction", it is "nothing".** The two read alike in the
    -- window -- a group of checkboxes with none ticked looks much like one nobody has opened --
    -- and they are opposite answers: the first fires everywhere and the second can never fire at
    -- all. The reader has to be told, and telling them is the whole of what this branch does.
    --
    -- Each of the three carries its own code, so the window can mark the group it belongs to.
    test("an axis with nothing selected is reported, per axis", function()
        local CASES = {
            { field = "groups", code = Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED },
            { field = "forms", code = Constants.BINDING_ISSUE_FORMS_NONE_SELECTED },
            { field = "bonusbars", code = Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED },
        };

        for i = 1, #CASES do
            local case = CASES[i];
            local action = { type = Constants.SPELL, value = 585, key = "T",
                conditions = { [case.field] = 0 } };
            check(GetBindingIssue(action) == case.code,
                case.field .. ": " .. tostring(GetBindingIssue(action)));
        end
    end);

    -- The other direction, which is the half that makes the test mean anything: an axis with
    -- **some** of its values selected is an ordinary condition and must not be reported.
    test("an axis with something selected is not reported", function()
        local action = { type = Constants.SPELL, value = 585, key = "T", conditions = {
            groups = Constants.GROUP_PARTY, forms = 3, bonusbars = 5,
        } };
        check(GetBindingIssue(action) == nil, "issue: " .. tostring(GetBindingIssue(action)));
    end);

    ---------------------------------------------------------------------------
    -- A role unit that only fires while solo
    ---------------------------------------------------------------------------

    --- **The four role units do not exist while the reader is alone.** Their headers all carry
    --- `showSolo = false` (`UnitWatch.lua`'s `UNITWATCH_HEADER_PROPS`), so a binding that requires
    --- one of them to be there and is also restricted to being alone can never fire. It presses and
    --- does nothing, with the two halves sitting in different menus.
    ---
    --- **Party and raid are not split, and that took measuring.** Main tank and main assist are
    --- assigned in a raid, but the assignment survives converting the group down -- in a party
    --- `GetPartyAssignment("MAINTANK", "party1")` still answers true. Calling them raid-only would
    --- have put `CONDITIONS_NEVER` on a binding that fires, and an action carrying that code is left
    --- out of `KeyMap` entirely (`Debind.lua`): the key would have died rather than gone yellow.
    local ROLE_UNITS = { "tank", "healer", "maintank", "mainassist" };

    local function soloAction(unit, value)
        return { type = Constants.SPELL, value = 585, key = "T", conditions = {
            groups = Constants.GROUP_NONE,
            units = { [unit] = value == nil and {} or value },
        } };
    end

    test("solo only, plus a role unit that has to be there, is reported", function()
        for i = 1, #ROLE_UNITS do
            local unit = ROLE_UNITS[i];
            local issue = GetBindingIssue(soloAction(unit));
            check(issue == NEVER,
                unit .. " while solo was not reported: " .. tostring(issue));
        end
    end);

    --- **Both menus that can undo it are marked.** The reader can drop the group restriction or drop
    --- the unit condition, and whichever one they opened has to show them something -- the same
    --- rule the `skyriding`/`bonusbars` pair keeps.
    test("both the groups menu and the units menu are told", function()
        local action = soloAction("tank");
        check(GetBindingIssue(action, "groups") == NEVER, "the groups menu was not told");
        check(GetBindingIssue(action, "units") == NEVER, "the units menu was not told");
    end);

    --- **Asked about one unit, only that unit answers.** Each `units` submenu asks for its own colour
    --- with `GetBindingIssue(action, "units", nil, unit)`; answered for any unit, one unit's problem
    --- marks every submenu and which one to fix disappears from the screen.
    test("asking about one unit answers about that unit only", function()
        local action = soloAction("healer");
        action.conditions.units.target = {};

        check(GetBindingIssue(action, "units", nil, "healer") == NEVER,
            "the offending unit was not told");
        check(GetBindingIssue(action, "units", nil, "target") == nil,
            "an innocent unit was told too: "
                .. tostring(GetBindingIssue(action, "units", nil, "target")));
        check(GetBindingIssue(action, "units") == NEVER,
            "the group as a whole was not told");
    end);

    --- The three ways out, and none of them may be reported.
    test("what must not be reported", function()
        -- Party or raid allowed: the unit can be there.
        local inParty = soloAction("tank");
        inParty.conditions.groups = Constants.GROUP_NONE + Constants.GROUP_PARTY;
        check(GetBindingIssue(inParty) == nil,
            "a party was allowed and it was still reported: " .. tostring(GetBindingIssue(inParty)));

        -- No group condition at all is no restriction.
        local anywhere = soloAction("tank");
        anywhere.conditions.groups = nil;
        check(GetBindingIssue(anywhere) == nil,
            "no group condition was read as solo: " .. tostring(GetBindingIssue(anywhere)));

        -- **The condition allows the unit to be absent.** [When there is no tank] while solo is
        -- exactly true, and this is the case the whole check has to step around.
        local absent = soloAction("tank", { exists = false });
        check(GetBindingIssue(absent) == nil,
            "a condition that wants the unit gone was reported: " .. tostring(GetBindingIssue(absent)));

        -- An ordinary unit is not a role unit. `target` is there whether or not anyone is grouped.
        local ordinary = soloAction("target");
        check(GetBindingIssue(ordinary) == nil,
            "an ordinary unit was read as a role unit: " .. tostring(GetBindingIssue(ordinary)));
    end);

    ---------------------------------------------------------------------------
    -- skyriding against the bar offsets it reads
    ---------------------------------------------------------------------------

    --- **The pair `skyriding` costs, and the only reason it is worth a check.** It and `bonusbars`
    --- both come off `GetBonusBarOffset()`, so a reader can set one in the Misc menu and the other
    --- in the Action Bars menu and end with a pair no runtime state satisfies. Neither half looks
    --- wrong where it was set, which is what makes it this check's job rather than the reader's.
    ---
    --- A false negative here is a binding that presses and does nothing for good. A false positive
    --- is worse: an action carrying that code is left out of `KeyMap` entirely (`Debind.lua`), so
    --- the key dies rather than going yellow.
    local SKY = 2 ^ Constants.BONUSBAR_SKYRIDING;

    local function barAction(skyriding, bonusbars)
        return { type = Constants.SPELL, value = 585, key = "T", conditions = {
            skyriding = skyriding,
            bonusbars = bonusbars,
        } };
    end

    test("skyriding set against an offset that excludes it is reported", function()
        local issue = GetBindingIssue(barAction(true, 1));
        check(issue == NEVER, "skyriding with offset 0 only was not reported: " .. tostring(issue));
    end);

    test("not skyriding, set against the skyriding offset alone, is reported", function()
        local issue = GetBindingIssue(barAction(false, SKY));
        check(issue == NEVER, "not-skyriding with offset 5 only was not reported: " .. tostring(issue));
    end);

    --- Both menus that can undo it are marked, the same rule the `groups`/`units` pair keeps.
    test("both the skyriding menu and the bonusbars menu are told", function()
        local action = barAction(true, 1);
        check(GetBindingIssue(action, "skyriding") == NEVER, "the skyriding menu was not told");
        check(GetBindingIssue(action, "bonusbars") == NEVER, "the bonusbars menu was not told");
    end);

    test("what must not be reported for the skyriding pair", function()
        -- The offset the condition names is in the mask. Nothing disagrees.
        local agreeing = barAction(true, SKY);
        check(GetBindingIssue(agreeing) == nil,
            "an agreeing pair was reported: " .. tostring(GetBindingIssue(agreeing)));

        -- **Not skyriding, with the skyriding offset among others.** The binding still has the
        -- other offsets to fire on, so this is not a contradiction -- asking "is bit 5 present"
        -- rather than "is bit 5 all there is" would kill it.
        local alsoOthers = barAction(false, SKY + 1);
        check(GetBindingIssue(alsoOthers) == nil,
            "not-skyriding beside another offset was reported: " .. tostring(GetBindingIssue(alsoOthers)));

        -- Either side missing is no pair at all.
        check(GetBindingIssue(barAction(true, nil)) == nil, "skyriding alone was reported");
        check(GetBindingIssue(barAction(nil, 1)) == nil, "an offset alone was reported");

        -- **A zero mask belongs to `BONUSBARS_NONE_SELECTED`**, which runs further up and says a
        -- different sentence. It must not come back as this one.
        local empty = barAction(true, 0);
        check(GetBindingIssue(empty) == Constants.BINDING_ISSUE_BONUSBARS_NONE_SELECTED,
            "an empty offset mask came back as the pair: " .. tostring(GetBindingIssue(empty)));
    end);


    --- `ListBindingIssues`. **What folding to one cannot do**: that one stops asking the moment the
    --- strongest outcome there is has been found, so an action carrying two faults reports one of them.
    --- A tooltip handed that one sentence cannot say the rest.
    local ListBindingIssues = DebindPrivate.ListBindingIssues;

    --- The list keyed by code, each holding the label that came with it.
    local function labelsByCode(issues)
        local codes = {};
        for i = 1, #issues do
            codes[issues[i].code] = issues[i].label or true;
        end
        return codes;
    end

    --- Two faults on axes that know nothing of each other.
    local function twoFaults()
        return { type = Constants.SPELL, value = 585, key = "T", conditions = {
            groups = 0,
            forms = 0,
        } };
    end

    test("both branches report, not just the first", function()
        local action = twoFaults();
        local one = GetBindingIssue(action);
        check(one == Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED,
            "the folded call did not report the first branch: " .. tostring(one));

        local codes = labelsByCode(ListBindingIssues(action));
        check(codes[Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED] ~= nil, "the group fault is missing");
        check(codes[Constants.BINDING_ISSUE_FORMS_NONE_SELECTED] ~= nil, "the form fault is missing");
    end);

    --- Without the label the tooltip cannot say which menu to open.
    test("each problem carries the group that can fix it", function()
        local codes = labelsByCode(ListBindingIssues(twoFaults()));
        check(codes[Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED] == "CONDITION_GROUP",
            "wrong label on the group fault: "
                .. tostring(codes[Constants.BINDING_ISSUE_GROUPS_NONE_SELECTED]));
        check(codes[Constants.BINDING_ISSUE_FORMS_NONE_SELECTED] == "CONDITION_SHAPESHIFT",
            "wrong label on the form fault: "
                .. tostring(codes[Constants.BINDING_ISSUE_FORMS_NONE_SELECTED]));
    end);

    test("an action with nothing wrong comes back empty", function()
        local clean = { type = Constants.SPELL, value = 585, key = "T" };
        local issues = ListBindingIssues(clean);
        check(#issues == 0, "a clean action reported: " .. tostring(issues[1] and issues[1].code));
    end);

    ---------------------------------------------------------------------------
    -- 묻는 주문 이름이 조건문을 깨뜨리는 경우
    ---------------------------------------------------------------------------

    --- 이름은 `[known:<이름>]`에 그대로 들어간다. 쉼표는 조건 하나를 둘로 쪼개고 `]`는 그룹을
    --- 끝내는데, 둘 다 아무 오류도 안 내고 **다른 물음**이 되어 버린다
    --- (`making-known-a-spell-name.md`). 이슈로 세워서 그 키를 안 걸게 한다.
    local function knownIssue(value)
        return GetBindingIssue(nest({
            type = Constants.SPELL, value = 100, key = "T", conditions = { known = value },
        }), "known");
    end

    test("쉼표가 든 주문 이름은 이슈", function()
        check(knownIssue("Foo, Bar") == Constants.BINDING_ISSUE_KNOWN_NAME_UNPARSABLE,
            "이슈가 " .. tostring(knownIssue("Foo, Bar")));
    end);

    test("대괄호가 든 주문 이름은 이슈", function()
        check(knownIssue("Foo]") == Constants.BINDING_ISSUE_KNOWN_NAME_UNPARSABLE,
            "이슈가 " .. tostring(knownIssue("Foo]")));
    end);

    test("a name known on a spec-resolved type is not asked, and the binding drops it", function()
        local action = nest({ type = Constants.DISPEL, key = "T", conditions = { known = "Foo, Bar" } });
        check(GetBindingIssue(action, "known") == nil, "a name stored where none is kept was asked");
        local binding = DebindPrivate.GetBindingInfoForAction(action);
        check(binding.conditions.known == nil, "the binding kept the name: " .. tostring(binding.conditions.known));
    end);

    test("성한 이름과 id와 true는 이슈가 아니다", function()
        check(knownIssue("Regrowth") == nil, "이름에 이슈: " .. tostring(knownIssue("Regrowth")));
        check(knownIssue(8936) == nil, "id에 이슈: " .. tostring(knownIssue(8936)));
        check(knownIssue(true) == nil, "true에 이슈: " .. tostring(knownIssue(true)));
    end);

    --- One code told under two names. Folding them to one line loses the other menu.
    test("one code under two groups stands twice", function()
        local action = { type = Constants.SPELL, value = 585, key = "T", conditions = {
            skyriding = true,
            bonusbars = 2,
        } };
        local labels = {};
        local issues = ListBindingIssues(action);
        for i = 1, #issues do
            if (issues[i].code == NEVER) then
                labels[issues[i].label] = true;
            end
        end
        check(labels["CONDITION_SKYRIDING"], "the skyriding label is missing");
        check(labels["CONDITION_BONUSBAR"], "the stance bar label is missing");
    end);

    ---------------------------------------------------------------------------
    -- `bartakeover`
    ---------------------------------------------------------------------------

    local function takeoverIssue(mask)
        return GetBindingIssue({ type = Constants.SPELL, value = 585, key = "T",
            conditions = { bartakeover = mask } });
    end

    test("an empty bar takeover is reported as nothing selected", function()
        local issue = takeoverIssue(0);
        check(issue == Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED,
            "an empty mask came back as " .. tostring(issue));
        local codes = labelsByCode(ListBindingIssues({ type = Constants.SPELL, value = 585, key = "T",
            conditions = { bartakeover = 0 } }));
        check(codes[Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED] == "CONDITION_BARTAKEOVER",
            "wrong label: " .. tostring(codes[Constants.BINDING_ISSUE_BARTAKEOVER_NONE_SELECTED]));
    end);

    --- **Every box set on its own or with others has a state it holds in.** A replaced bar outside a
    --- pet battle is the case that used to be reported as never holding.
    test("no non-empty bar takeover is reported", function()
        for mask = 1, Constants.BARTAKEOVER_ALL do
            check(takeoverIssue(mask) == nil,
                "mask " .. mask .. " was reported: " .. tostring(takeoverIssue(mask)));
        end
    end);

    ---------------------------------------------------------------------------
    -- `rewriting-evaluate-issues.md` §4: what each menu is told, row by row
    --
    -- **`"@"` is asked of every binding, each on the unit that binding aims at** (`which-action-a-key-
    -- runs.md` S2, S3). An action is in trouble only where none of its bindings can stand, and a menu
    -- is marked only for a zero it had a hand in.
    ---------------------------------------------------------------------------

    local REACTIONS_NONE = Constants.BINDING_ISSUE_REACTIONS_NONE_SELECTED;
    local ROLES_NONE = Constants.BINDING_ISSUE_ROLES_NONE_SELECTED;
    local ROLES_ON_GROUP = Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES;
    local NOTHING_RUNS = Constants.BINDING_ISSUE_NOTHING_RUNS;
    -- One state, one check, two codes: the sentence differs by what the reader is looking at.
    local KEY_RULED_OUT = Constants.BINDING_ISSUE_KEY_RULED_OUT;
    local NEVER_ON_KEY = Constants.BINDING_ISSUE_CONDITION_NEVER_ON_KEY;

    --- Per row: the whole action, `units`, each unit row asked on its own, `unit` (the root Target),
    --- and `groups` and `casting` where the table fills them in. `false` stands for nil so a column
    --- that is asked can be told from one that is not.
    local ANSWERS = {
        [1] = { all = REACTIONS_NONE, units = REACTIONS_NONE, rows = { ["@"] = REACTIONS_NONE, target = false },
            unit = false },
        [2] = { all = false, units = false, rows = { ["@"] = false, target = false }, unit = false },
        [3] = { all = false, units = false, rows = { ["@"] = false, target = false }, unit = false },
        [4] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER, focus = NEVER }, unit = NEVER },
        [5] = { all = REACTIONS_NONE, units = REACTIONS_NONE, rows = { target = REACTIONS_NONE, ["@"] = false },
            unit = false },
        [6] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER, unitframe = NEVER }, unit = NEVER },
        [7] = { all = REACTIONS_NONE, units = REACTIONS_NONE, rows = { unitframe = REACTIONS_NONE }, unit = false },
        [8] = { all = NEVER, units = NEVER, rows = { tank = NEVER, target = false }, unit = false,
            groups = NEVER },
        [9] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER }, unit = NEVER, groups = NEVER },
        [10] = { all = false, units = false, rows = { unitframe = false }, unit = false, casting = false },
        [11] = { all = false, units = false, rows = { ["@"] = false, unitframe = false }, unit = false },
        [12] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER, unitframe = NEVER }, unit = false,
            casting = false },
        [13] = { all = false, units = false, rows = { ["@"] = false, player = false }, unit = false },
        [14] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER, target = NEVER, player = NEVER,
            focus = NEVER, unitframe = NEVER }, unit = false },
        [15] = { all = false, units = false, rows = { ["@"] = false }, unit = false },
        [16] = { all = false, units = false, rows = { ["@"] = false }, unit = false },
        -- Nothing on the plain presses is an issue on Cast Options, closable by turning the action off.
        [17] = { all = NOTHING_RUNS, units = false, rows = { ["@"] = false }, unit = false,
            casting = NOTHING_RUNS },
        -- **The reaction wins the action's own slot**: both leave the action out and a tie goes to
        -- the check asked first, which is the action's own. Cast Options still carries its own.
        [18] = { all = REACTIONS_NONE, units = REACTIONS_NONE, rows = { ["@"] = REACTIONS_NONE }, unit = false,
            casting = NOTHING_RUNS },
        [19] = { all = false, units = false, rows = { unitframe = false }, unit = false, casting = false },
        -- The bare click always lands on a unit, so [when there is none] on it is the key and one
        -- condition that cannot both stand. Painted on the key and on that row.
        [20] = { all = KEY_RULED_OUT, units = NEVER_ON_KEY,
            rows = { unitframe = NEVER_ON_KEY }, unit = false, casting = false },
        [21] = { all = false, units = false, rows = { ["@"] = false, target = false }, unit = false,
            casting = false },
        [22] = { all = UNITGROUPS_NONE, units = UNITGROUPS_NONE,
            rows = { focus = UNITGROUPS_NONE, target = false }, unit = false },
        [23] = { all = ROLES_ON_GROUP, units = ROLES_ON_GROUP, rows = { unitframe = ROLES_ON_GROUP }, unit = false },
        [24] = { all = NEVER, units = NEVER, rows = { unitframe = NEVER, ["@"] = false, target = false },
            unit = false, groups = NEVER },
        -- A value no build writes: the action is left out, and no menu is painted for it.
        [25] = { all = Constants.BINDING_ISSUE_INVALID_ACTION, units = false, rows = { target = false },
            unit = false },
        [26] = { all = false, units = false, rows = { target = false }, unit = false },
        [27] = { all = NEVER, units = NEVER, rows = { ["@"] = NEVER, target = NEVER, player = NEVER,
            focus = NEVER, unitframe = false }, unit = false },
    };

    local function name(code)
        return code == false and "nil" or tostring(code);
    end

    for _, row in ipairs(require("answer_rows")(Constants)) do
        local answer = ANSWERS[row.n];
        test("§4 #" .. row.n .. ": " .. row.label, function()
            local wasOptions = DebindPrivate.Options;
            DebindPrivate.Options = row.options;
            local ok, err = pcall(function()
                local action = row.action();
                local wrong = {};
                local function expect(column, want, got)
                    if ((got or false) ~= want) then
                        wrong[#wrong + 1] = column .. " " .. name(got or false) .. " (want " .. name(want) .. ")";
                    end
                end
                expect("action", answer.all, GetBindingIssue(action));
                expect("Units", answer.units, GetBindingIssue(action, "units"));
                local units = {};
                for unit in pairs(answer.rows) do
                    units[#units + 1] = unit;
                end
                table.sort(units);
                for _, unit in ipairs(units) do
                    expect("row " .. unit, answer.rows[unit], GetBindingIssue(action, "units", nil, unit));
                end
                expect("Target", answer.unit, GetBindingIssue(action, "unit"));
                if (answer.groups ~= nil) then
                    expect("groups", answer.groups, GetBindingIssue(action, "groups"));
                end
                if (answer.casting ~= nil) then
                    expect("casting", answer.casting, GetBindingIssue(action, "casting"));
                end
                check(#wrong == 0, table.concat(wrong, ", "));
            end);
            DebindPrivate.Options = wasOptions;
            if (not ok) then error(err, 0); end
        end);
    end

    -- #18 carries two, and they are different things to fix: an empty reaction, and Cast Options
    -- that leave the plain presses nothing. The reaction takes the action's own slot while both
    -- stand in the list.
    test("§4 #18: the empty reaction is reported ahead of the presses", function()
        local action = require("answer_rows")(Constants)[18].action();
        local issues = ListBindingIssues(action);
        local codes = {};
        for _, issue in ipairs(issues) do
            codes[issue.code] = true;
        end
        check(#issues == 2 and codes[REACTIONS_NONE] and codes[NOTHING_RUNS],
            "reported: " .. tostring(issues[1] and issues[1].code) .. " and " .. (#issues - 1) .. " more");
        check(GetBindingIssue(action) == REACTIONS_NONE,
            "the action's own slot is " .. tostring(GetBindingIssue(action)));
    end);

    ---------------------------------------------------------------------------
    -- An action with no binding left (`reorganizing-binding-issues.md` §3-3)
    --
    -- **Turning the action off is the one reason; everything else is an issue.** Cast Options that
    -- leave the plain presses nothing are one code, and a value against a condition on the unit
    -- Hover Cast points at is a contradiction painted on both sides of it.
    ---------------------------------------------------------------------------

    local ALL_OFF = { normalCast = false, hoverCast = "skip" };

    local function copyOf(value)
        if (type(value) ~= "table") then
            return value;
        end
        local out = {};
        for k, v in pairs(value) do
            out[k] = copyOf(v);
        end
        return out;
    end

    --- **Nothing on the plain presses is an issue on Cast Options** (2026-10-04, owner): the held
    --- twins go with them, so the action never runs.
    test("Hover Cast skip with Normal Cast off is an issue on Cast Options", function()
        local action = { type = Constants.SPELL, value = 585, key = "F1", casting = copyOf(ALL_OFF) };
        check(DebindPrivate.GetIssueOutcome(action) == Constants.ISSUE_OUTCOME_OMIT,
            "the action is not left out: " .. tostring(DebindPrivate.GetIssueOutcome(action)));
        check(GetBindingIssue(action) == Constants.BINDING_ISSUE_NOTHING_RUNS,
            "reported: " .. tostring(GetBindingIssue(action)));
        check(GetBindingIssue(action, "casting") == Constants.BINDING_ISSUE_NOTHING_RUNS,
            "Cast Options was not told");
    end);

    --- **Turning the action off is the way to close that issue**, and it is not an issue itself.
    --- The window says why it does not run, and nothing asks the reader to change anything.
    test("an action the reader turned off carries no issue", function()
        local action = { type = Constants.SPELL, value = 585, key = "F1", disabled = true,
            casting = copyOf(ALL_OFF) };
        check(GetBindingIssue(action) == nil, "reported: " .. tostring(GetBindingIssue(action)));
        check(#ListBindingIssues(action) == 0, "the list is not empty");
    end);

    --- **Hover Cast's value does not reach the bare click**, which answers the pointed press
    --- whatever is stored (`HoverCastChoiceOf`), so the action still runs and has nothing to report.
    test("Hover Cast skip with Normal Cast off on the bare click changes nothing", function()
        local action = { type = Constants.SPELL, value = 585, key = "BUTTON1", casting = copyOf(ALL_OFF) };
        check(GetBindingIssue(action) == nil, "reported: " .. tostring(GetBindingIssue(action)));
    end);

    --- The bare click only runs when a unit frame is clicked, and there is always a unit there, so
    --- [when there is none] on it leaves the key nothing. **Undone by changing the key or the
    --- condition**, so both are told. Not `CONDITIONS_NEVER`: one condition is all there is, and
    --- nothing is wrong with it (§6 #48).
    test("the bare click with the pointed unit [none] is told at the key and at the unit", function()
        local action = { type = Constants.SPELL, value = 585, key = "BUTTON1",
            conditions = { units = { unitframe = { exists = false } } } };
        check(GetBindingIssue(action) == KEY_RULED_OUT,
            "reported: " .. tostring(GetBindingIssue(action)));
        local labels = {};
        for _, issue in ipairs(ListBindingIssues(action)) do
            labels[issue.label] = issue.code;
        end
        check(labels.KEY == KEY_RULED_OUT and labels.CONDITION_UNITS == NEVER_ON_KEY,
            "the two sides came out " .. tostring(labels.KEY) .. " / " .. tostring(labels.CONDITION_UNITS));
        check(GetBindingIssue(action, "key") == KEY_RULED_OUT, "the key box is not told");
        check(GetBindingIssue(action, "units", nil, "unitframe") == NEVER_ON_KEY,
            "the unit row is not told");
        check(GetBindingIssue(action, "units", nil, "target") == nil, "another row was told");
        check(GetBindingIssue(action, "casting") == nil, "Cast Options was told");
    end);

    --- **`mouseover` is the same unit on that click** (§6 #49). Pointing at a frame is what sets it,
    --- off the very attribute this addon reads for the frame's unit, so [when there is none] on it
    --- stops the click as surely as the row above. The mode has no say: this key points at frames
    --- whatever it says (`HoverCastMode`).
    test("the bare click with mouseover [none] is told the same way", function()
        for _, mode in ipairs({ "unitframe", "mouseover" }) do
            local action = { type = Constants.SPELL, value = 585, key = "BUTTON1",
                casting = { hoverCastMode = mode },
                conditions = { units = { mouseover = { exists = false } } } };
            check(GetBindingIssue(action) == KEY_RULED_OUT,
                mode .. ": " .. tostring(GetBindingIssue(action)));
            check(GetBindingIssue(action, "units", nil, "mouseover") == NEVER_ON_KEY,
                mode .. ": the unit row is not told");
            check(GetBindingIssue(action, "key") == KEY_RULED_OUT, mode .. ": the key is not told");
        end
    end);

    --- The same condition is no problem on another key. Without this the two above also pass on
    --- "that condition is always an issue".
    test("the same condition on a keyboard key is no issue", function()
        for _, unit in ipairs({ "unitframe", "mouseover" }) do
            local action = { type = Constants.SPELL, value = 585, key = "F1",
                conditions = { units = { [unit] = { exists = false } } } };
            check(GetBindingIssue(action) == nil, unit .. ": " .. tostring(GetBindingIssue(action)));
        end
    end);

    --- The same contradiction off the bare click: Normal, Self and Focus turned off, and the one
    --- press left is ruled out by the condition. **Cast Options is the other side here**, not the key.
    test("three presses off and the pointed unit [none] is a contradiction on Cast Options and the unit", function()
        for _, mode in ipairs({ "unitframe", "mouseover" }) do
            local action = { type = Constants.SPELL, value = 585, key = "F1",
                casting = { normalCast = false, hoverCastMode = mode, hoverCast = "cast",
                    selfCastKey = "skip", focusCastKey = "skip" },
                conditions = { units = { [mode] = { exists = false } } } };
            check(GetBindingIssue(action) == NEVER, mode .. ": " .. tostring(GetBindingIssue(action)));
            check(GetBindingIssue(action, "casting") == NEVER, mode .. ": Cast Options is not told");
            check(GetBindingIssue(action, "units", nil, mode) == NEVER, mode .. ": the unit row is not told");
            check(GetBindingIssue(action, "key") == nil, mode .. ": the key box was told");
        end
    end);

    ---------------------------------------------------------------------------
    -- One code per empty axis of a unit row (`reorganizing-binding-issues.md` §3-4)
    ---------------------------------------------------------------------------

    local ROLES_ON_GROUP_FRAMES = Constants.BINDING_ISSUE_ROLES_NONE_ON_GROUP_FRAMES;
    local GROUP, PLAYER = Constants.FRAMETYPE_GROUP, Constants.FRAMETYPE_PLAYER;

    local function unitFrameIssue(row, category)
        return GetBindingIssue({ type = Constants.SPELL, value = 585, key = "F1",
            conditions = { units = { unitframe = row } } }, category);
    end

    test("no reaction and no role each have their own code, and frame types keep theirs", function()
        check(unitFrameIssue({ reaction = 0 }) == REACTIONS_NONE,
            "reaction: " .. tostring(unitFrameIssue({ reaction = 0 })));
        check(unitFrameIssue({ role = 0, frameTypes = GROUP }) == ROLES_NONE,
            "role: " .. tostring(unitFrameIssue({ role = 0, frameTypes = GROUP })));
        check(unitFrameIssue({ frameTypes = 0 }) == Constants.BINDING_ISSUE_HOVER_NONE_SELECTED,
            "frame types: " .. tostring(unitFrameIssue({ frameTypes = 0 })));
    end);

    ---------------------------------------------------------------------------
    -- No role picked, by the frame types beside it (`reorganizing-binding-issues.md` §3-6)
    --
    -- **A role is only measured on a party or raid frame** (`SecureBindings.lua`'s click path and
    -- `setup_onenter`). Without those frames the empty role holds nothing back; beside other frame
    -- types it holds the action back over party and raid frames alone; with those frames only, it
    -- holds it back everywhere.
    ---------------------------------------------------------------------------

    test("no role without party or raid frames is not an issue", function()
        check(unitFrameIssue({ role = 0, frameTypes = PLAYER }) == nil,
            "reported: " .. tostring(unitFrameIssue({ role = 0, frameTypes = PLAYER })));
    end);

    test("no role beside other frame types is told it does not run on party or raid frames", function()
        check(unitFrameIssue({ role = 0 }) == ROLES_ON_GROUP_FRAMES,
            "every frame type: " .. tostring(unitFrameIssue({ role = 0 })));
        check(unitFrameIssue({ role = 0, frameTypes = PLAYER + GROUP }) == ROLES_ON_GROUP_FRAMES,
            "player and party: " .. tostring(unitFrameIssue({ role = 0, frameTypes = PLAYER + GROUP })));
        check(unitFrameIssue({ role = 0 }, "units") == ROLES_ON_GROUP_FRAMES, "the Units group is not told");
    end);

    --- **An empty role that still runs elsewhere does not stand in for a contradiction.** The
    --- reactions on the frame's row and on `"@"` do not meet, so no binding stands; the role issue
    --- beside it must not be all that is said, or the action stays on a key it does nothing on. It
    --- did: the role's axis was counted as a row empty on its own, and the binding check skips those
    --- because the action check already spoke for them.
    test("a contradiction beside no role picked is still reported and leaves the key", function()
        local action = { type = Constants.SPELL, value = 585, key = "F1", unit = "unitframe",
            conditions = { units = {
                unitframe = { reaction = Constants.REACTION_HELP, role = 0 },
                ["@"] = { reaction = Constants.REACTION_HARM },
            } } };
        check(GetBindingIssue(action) == NEVER, "reported: " .. tostring(GetBindingIssue(action)));
        check(DebindPrivate.GetIssueOutcome(action) == Constants.ISSUE_OUTCOME_OMIT,
            "outcome: " .. tostring(DebindPrivate.GetIssueOutcome(action)));
        local codes = {};
        for _, issue in ipairs(ListBindingIssues(action)) do
            codes[issue.code] = true;
        end
        check(codes[ROLES_ON_GROUP_FRAMES], "the role issue is missing");
    end);

    test("no role with party or raid frames only is an issue", function()
        check(unitFrameIssue({ role = 0, frameTypes = GROUP }) == ROLES_NONE,
            "reported: " .. tostring(unitFrameIssue({ role = 0, frameTypes = GROUP })));
    end);

    --- **The frame types come from every row that lands on the pointed frame's unit.** A `"@"` aimed
    --- at the unit frame carries the role and the frame's own row carries the types.
    test("no role on the resolved unit reads the unit frame row's frame types", function()
        local action = { type = Constants.SPELL, value = 585, key = "F1", unit = "unitframe",
            conditions = { units = { ["@"] = { role = 0 }, unitframe = { frameTypes = GROUP } } } };
        check(GetBindingIssue(action) == ROLES_NONE, "reported: " .. tostring(GetBindingIssue(action)));
    end);

    ---------------------------------------------------------------------------
    -- Where an undefined switch is fixed (`reorganizing-binding-issues.md` §3-4)
    ---------------------------------------------------------------------------

    --- The label each path carries. **It names where the name is written**, so a typo in a macro body
    --- does not send the reader to the switch conditions.
    local function labelOf(action, code)
        for _, issue in ipairs(ListBindingIssues(action)) do
            if (issue.code == code) then
                return issue.label;
            end
        end
    end

    test("an undefined switch is labelled where it is written", function()
        local cases = {
            { "condition", { type = Constants.SPELL, value = 1, key = "F1", conditions = { ["$typo"] = true } },
                "CONDITION_SWITCHES" },
            { "switch action", { type = Constants.SETSWITCH_ON, value = "$typo", key = "F1" }, "TYPE_SETSWITCH" },
            { "macro body", { type = Constants.MACROTEXT, value = "/cast [$typo] Foo", key = "F1" },
                "TYPE_MACROTEXT" },
            { "converted click", { type = Constants.MACROTEXT,
                value = "/click DebindSwitch $typo-on", key = "F1" }, "TYPE_MACROTEXT" },
        };
        for _, case in ipairs(cases) do
            local label = labelOf(case[2], UNDEFINED);
            check(label == case[3], case[1] .. ": " .. tostring(label));
        end
    end);

    test("both a condition and a body naming undefined switches are reported", function()
        local action = { type = Constants.MACROTEXT, value = "/cast [$other] Foo", key = "F1",
            conditions = { ["$typo"] = true } };
        local labels = {};
        for _, issue in ipairs(ListBindingIssues(action)) do
            labels[issue.label] = issue.arg;
        end
        check(labels.CONDITION_SWITCHES == "$typo", "the condition: " .. tostring(labels.CONDITION_SWITCHES));
        check(labels.TYPE_MACROTEXT == "$other", "the body: " .. tostring(labels.TYPE_MACROTEXT));
    end);

    test("a switch action with no switch picked is labelled on the switch action", function()
        check(labelOf({ type = Constants.SETSWITCH_ON, key = "F1" }, Constants.BINDING_ISSUE_SWITCH_NONE_SELECTED)
            == "TYPE_SETSWITCH", "wrong label");
    end);

    -- **A command this client does not have is marked, and the action is skipped** (owner,
    -- 2026-10-07). Both halves: one it has is not marked, so the check cannot pass on a rule that
    -- marks every command.
    test("a pet command or action button command this client lacks is marked", function()
        check(GetBindingIssue({ type = Constants.PETACTION, value = "PETNOSUCHCOMMAND", key = "F1" })
            == Constants.BINDING_ISSUE_UNKNOWN_PET_COMMAND, "an unknown pet command was not marked");
        check(GetBindingIssue({ type = Constants.ACTIONBUTTON, value = "NOSUCHBUTTON1", key = "F1" })
            == Constants.BINDING_ISSUE_UNKNOWN_ACTION_BUTTON, "an unknown action button command was not marked");
        check(GetBindingIssue({ type = Constants.ACTIONBUTTON, value = "ACTIONBUTTON1", key = "F1" }) == nil,
            "a known action button command was marked");
        check(Constants.BINDING_ISSUE_OUTCOMES[Constants.BINDING_ISSUE_UNKNOWN_PET_COMMAND] == Constants.ISSUE_OUTCOME_OMIT
                and Constants.BINDING_ISSUE_OUTCOMES[Constants.BINDING_ISSUE_UNKNOWN_ACTION_BUTTON] == Constants.ISSUE_OUTCOME_OMIT,
            "the two do not skip their action");
    end);

    -- A flyout the client has no flyout for at all is marked; one it names is not, learned or not
    -- (that one goes out opening nothing, `describe_spec.lua`).
    test("a flyout this client has no flyout for is marked", function()
        local world = require("wow_shim").world;
        world.flyouts[66] = { name = "Call Pet", slots = {} };
        check(GetBindingIssue({ type = Constants.FLYOUT, value = 90001, key = "F1" })
            == Constants.BINDING_ISSUE_UNKNOWN_FLYOUT, "an unknown flyout was not marked");
        check(GetBindingIssue({ type = Constants.FLYOUT, value = 66, key = "F1" }) == nil,
            "a flyout the client names was marked");
        world.flyouts[66] = nil;
    end);

    -- **A value no build of this addon writes is the action's own error**, and the action is left out
    -- rather than judged on a guess (2026-10-08, owner). Read as [when there is none], a unit
    -- condition nobody can read covers a real [when there is none] action below it and the solver
    -- deletes that one. One code for all of them, painted on no menu: what is wrong is not ours to
    -- explain.
    local INVALID = "INVALID_ACTION";
    test("a value no build writes makes the action invalid, and it is left out", function()
        check(Constants.BINDING_ISSUE_INVALID_ACTION == INVALID, "no such code");
        for _, value in ipairs({ "mostly", 7 }) do
            local action = { type = Constants.SPELL, value = 585, key = "T",
                conditions = { units = { target = value } } };
            check(GetBindingIssue(action) == INVALID,
                tostring(value) .. ": " .. tostring(GetBindingIssue(action)));
            check(DebindPrivate.GetIssueOutcome(action) == Constants.ISSUE_OUTCOME_OMIT,
                tostring(value) .. ": the action is not left out");
            check(GetBindingIssue(action, "units") == nil,
                tostring(value) .. ": a unit menu was painted: " .. tostring(GetBindingIssue(action, "units")));
        end
        local aimed = { type = Constants.SPELL, value = 585, key = "T", unit = 42 };
        check(GetBindingIssue(aimed) == INVALID, "a target that is not a name: " .. tostring(GetBindingIssue(aimed)));
    end);

    -- **An invalid action says that and nothing else, to every caller.** Every other check reads the
    -- value, so asked by its own menu it painted that menu: on the bare click, a unit frame row
    -- holding junk read as [when there is none] and the key and the row were marked for it.
    test("an invalid action paints no menu and lists nothing else", function()
        local action = { type = Constants.SPELL, value = 585, key = "BUTTON1",
            conditions = { units = { unitframe = "junk" } } };
        check(GetBindingIssue(action, "key") == nil, "key: " .. tostring(GetBindingIssue(action, "key")));
        check(GetBindingIssue(action, "units") == nil, "units: " .. tostring(GetBindingIssue(action, "units")));
        local issues = DebindPrivate.ListBindingIssues(action);
        check(#issues == 1 and issues[1].code == INVALID,
            "listed " .. #issues .. ": " .. tostring(issues[1] and issues[1].code) .. ", "
                .. tostring(issues[2] and issues[2].code));
    end);

    --- Every row version 8 writes is valid. Without this half the test above cannot tell its check
    --- from one that marks every unit condition.
    test("every value a build writes is a valid one", function()
        for _, value in ipairs({ { exists = true }, { exists = false },
                { exists = true, reaction = Constants.REACTION_HELP }, { disabled = true } }) do
            local action = { type = Constants.SPELL, value = 585, key = "T",
                conditions = { units = { target = value } } };
            check(GetBindingIssue(action) ~= INVALID, tostring(value) .. " was marked invalid");
        end
        check(GetBindingIssue({ type = Constants.SPELL, value = 585, key = "T", unit = "focus" }) ~= INVALID,
            "a target by name was marked invalid");
    end);

    -- **An old scalar row is no version 8 value.** The ladder spreads one into a table and every door
    -- drops one, so only `/run` puts one in front of the rebuild. Read as anything it would run the
    -- action under a condition nobody set, so it is invalid like any other value that is not a table.
    test("an old scalar row is marked invalid", function()
        for _, value in ipairs({ true, false, "help", "harm" }) do
            local action = { type = Constants.SPELL, value = 585, key = "T",
                conditions = { units = { target = value } } };
            check(GetBindingIssue(action) == INVALID, tostring(value) .. " was not marked invalid");
        end
    end);

    ---------------------------------------------------------------------------
    -- An empty Resolved Unit row beside `fallbackToSelf`
    -- (`falling-back-when-the-resolved-unit-fails.md` 3-5)
    --
    -- **Kept and still reported where a fallback stands**, since the fallback does not ask the row.
    -- Everywhere else the row is what it was: every binding asks it and the action is left out.
    ---------------------------------------------------------------------------

    local REACTIONS_USUAL = Constants.BINDING_ISSUE_REACTIONS_NONE_FALLS_BACK;
    local UNITGROUPS_USUAL = Constants.BINDING_ISSUE_UNITGROUPS_NONE_FALLS_BACK;
    local UNITGROUPS_NONE_SELECTED = Constants.BINDING_ISSUE_UNITGROUPS_NONE_SELECTED;

    --- An action with the box ticked and `row` as its Resolved Unit row. `fields` overrides any field,
    --- and `casting` is merged into the box.
    local function UsualAction(row, fields, casting)
        local action = { type = Constants.SPELL, value = 585, key = "F1",
            casting = { fallbackToSelf = true },
            conditions = { units = { ["@"] = row } } };
        for k, v in pairs(casting or {}) do
            action.casting[k] = v;
        end
        for k, v in pairs(fields or {}) do
            action[k] = v;
        end
        return action;
    end

    local function Outcome(action)
        return DebindPrivate.GetIssueOutcome(action);
    end

    test("an empty reaction on Resolved Unit is kept and reported where the option reaches", function()
        local action = UsualAction({ reaction = 0 });
        check(REACTIONS_USUAL ~= nil, "no such code");
        check(GetBindingIssue(action) == REACTIONS_USUAL, "reported: " .. tostring(GetBindingIssue(action)));
        check(GetBindingIssue(action, "units", nil, "@") == REACTIONS_USUAL,
            "the Resolved Unit row says " .. tostring(GetBindingIssue(action, "units", nil, "@")));
        check(GetBindingIssue(action, "unit") == nil,
            "the Target menu says " .. tostring(GetBindingIssue(action, "unit")));
        check(Outcome(action) == Constants.ISSUE_OUTCOME_KEEP, "outcome: " .. tostring(Outcome(action)));
    end);

    test("an empty group block on Resolved Unit is kept and reported where the option reaches", function()
        local action = UsualAction({ group = 0 });
        check(UNITGROUPS_USUAL ~= nil, "no such code");
        check(GetBindingIssue(action) == UNITGROUPS_USUAL, "reported: " .. tostring(GetBindingIssue(action)));
        check(Outcome(action) == Constants.ISSUE_OUTCOME_KEEP, "outcome: " .. tostring(Outcome(action)));
    end);

    --- **With Normal Cast off the fallback is the pointed press's**, behind the hover twin, and the
    --- pointed unit is not named (`deciding-what-a-press-runs.md` §1): the bare left click as well.
    test("the fallback of a pointed press keeps the action too", function()
        local cases = {
            { label = "usual target, Normal Cast off", action = UsualAction({ reaction = 0 }, nil,
                { normalCast = false }) },
            { label = "pointed unit, Normal Cast off", action = UsualAction({ reaction = 0 }, nil,
                { normalCast = false, hoverCast = "cast" }) },
            { label = "the bare left click", action = UsualAction({ reaction = 0 }, { key = "BUTTON1" }) },
        };
        for _, case in ipairs(cases) do
            check(GetBindingIssue(case.action) == REACTIONS_USUAL,
                case.label .. ": reported " .. tostring(GetBindingIssue(case.action)));
            check(Outcome(case.action) == Constants.ISSUE_OUTCOME_KEEP,
                case.label .. ": outcome " .. tostring(Outcome(case.action)));
        end
    end);

    --- **A picked unit is named, `none` included**, so no fallback stands and every binding asks the
    --- row, as with the box unticked.
    test("where no fallback stands the row is left out as before", function()
        local cases = {
            { label = "a picked unit", action = UsualAction({ reaction = 0 }, { unit = "focus" }) },
            { label = "none", action = UsualAction({ reaction = 0 }, { unit = "none" }) },
            { label = "a group block, picked unit",
                action = UsualAction({ group = 0 }, { unit = "target" }), code = UNITGROUPS_NONE_SELECTED },
        };
        for _, case in ipairs(cases) do
            local want = case.code or REACTIONS_NONE;
            check(GetBindingIssue(case.action) == want,
                case.label .. ": reported " .. tostring(GetBindingIssue(case.action)));
            check(Outcome(case.action) == Constants.ISSUE_OUTCOME_OMIT,
                case.label .. ": outcome " .. tostring(Outcome(case.action)));
        end
    end);

    --- The binding with no unit cannot stand for a reason of its own: solo only, and a role unit that
    --- has to be there, which no binding meets.
    test("a binding with no unit that cannot stand for another reason keeps nothing", function()
        local action = UsualAction({ reaction = 0 }, { conditions = {
            groups = Constants.GROUP_NONE,
            units = { ["@"] = { reaction = 0 }, tank = { exists = true } } } });
        check(GetBindingIssue(action, "units", nil, "@") == REACTIONS_NONE,
            "the Resolved Unit row says " .. tostring(GetBindingIssue(action, "units", nil, "@")));
        check(Outcome(action) == Constants.ISSUE_OUTCOME_OMIT, "outcome: " .. tostring(Outcome(action)));
    end);

    test("the option beside a Resolved Unit row that is not empty raises nothing", function()
        local action = UsualAction({ reaction = Constants.REACTION_HELP });
        check(GetBindingIssue(action) == nil, "reported: " .. tostring(GetBindingIssue(action)));
    end);

    return T;
end
