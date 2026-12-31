-- Tests for the macro text parser (`MacroText.lua`'s `ParseMacroText`). No game client needed.
--
-- What the parser does: it finds the addon's own tokens in a macro body (special units such as
-- @tank, switches such as $state1) and turns them into **slots the restricted side fills in at
-- run time**. A token it misses goes to the game as literal text, and the game, not knowing the
-- unit, fails quietly, without a single error line.
--
-- Three layers:
--   1. Named regression tests, each recording what its bug was
--   2. Contract tests: the shape of the answer `SecureBindings.lua` depends on
--   3. Brute-force comparison: condition groups are combined, the right answer is built by hand,
--      and the two are compared. The "only the Nth group fails" kind is caught here.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local ParseMacroText = DebindPrivate.ParseMacroText;
    local ClearMacroTextCache = DebindPrivate.ClearMacroTextCache;
    local SPECIAL_UNITS = Constants.SPECIAL_UNITS;
    local ARG_UNIT = Constants.MACROTEXT_ARG_UNIT;
    local ARG_STATE = Constants.MACROTEXT_ARG_SWITCH;

    local T = { passed = 0, failures = {} };

    local function fail(name, msg)
        T.failures[#T.failures + 1] = name .. ": " .. msg;
    end

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            fail(name, tostring(err));
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "assertion failed", 2);
        end
    end

    ---------------------------------------------------------------------------
    -- 도우미
    ---------------------------------------------------------------------------

    --- 파싱 결과에서 인자 이름만 순서대로.
    local function argNames(macrotext)
        local _, args = ParseMacroText(macrotext);
        if (not args) then
            return {};
        end
        local names = {};
        for i = 1, #args do
            names[i] = args[i].name;
        end
        return names;
    end

    local function join(t)
        return "{" .. table.concat(t, ", ") .. "}";
    end

    local function expectArgs(macrotext, expected)
        local got = argNames(macrotext);
        check(#got == #expected and table.concat(got, "\1") == table.concat(expected, "\1"),
            format("%q\n     기대 %s\n     실제 %s", macrotext, join(expected), join(got)));
    end

    --- 대괄호/세미콜론/쉼표 주변 공백만 지운 형태. 파서는 이 공백을 정규화하므로
    --- 그것만 무시하고 나머지가 온전히 보존됐는지 본다.
    --- 줄바꿈은 일부러 안 건드린다 -- 줄 경계가 뭉개지면 아무것도 못 잡는다.
    local function canon(s)
        return (s:gsub("[ \t]*([%[%]%;,])[ \t]*", "%1"));
    end

    --- 조건 그룹에 공백을 잔뜩 끼워 넣는다. `[@tank,exists]` -> `[ @tank , exists ]`
    local function padded(s)
        return (s:gsub("%[", "[ "):gsub("%]", " ]"):gsub(",", " , "));
    end

    --- The macro body as the parser read it. The even slots still hold the source token, so
    --- concatenating the fragments gives the text back with the parser's whitespace
    --- normalization applied and nothing else changed. The parser used to hand this out as a
    --- fourth return value; it stopped, because the caller can build it in one line and only
    --- this file ever wanted it.
    local function normalizedOf(macrotext)
        local fragments, args = ParseMacroText(macrotext);
        if (not args) then
            return nil; -- Nothing for the parser to pick up, so there is no normalized text
        end
        return table.concat(fragments), args;
    end

    local function expectRoundTrip(macrotext)
        local normalized = normalizedOf(macrotext);
        if (not normalized) then
            return; -- Not a body this parser has anything to say about
        end
        check(canon(normalized) == canon(macrotext),
            format("정규화가 내용을 바꿈\n     원문 %q\n     결과 %q", macrotext, normalized));
    end

    --- Mirrors the substitution `UpdateMacroTexts` does in `SecureBindings.lua`, so this file
    --- can see the string the restricted environment actually hands the game.
    ---
    --- One branch is correct here. A body carrying only units and one carrying a switch take
    --- the same path.
    local function resolve(macrotext, units, states, pressUnit)
        units, states = units or {}, states or {};
        local fragments, args = ParseMacroText(macrotext);
        if (not args) then
            return fragments; -- No token of ours in it, so the parser hands back the source
        end

        local frags = {};
        for i = 1, #fragments do
            frags[i] = fragments[i];
        end
        for i = 1, #args do
            local arg = args[i];
            local value;
            if (arg.type == ARG_UNIT) then
                value = units[arg.name] or "raid41";
            elseif (arg.type == Constants.MACROTEXT_ARG_PRESS_UNIT) then
                value = pressUnit or "target";
            else
                local on = states[arg.name] and true or false;
                if (arg.reverse) then
                    on = not on;
                end
                value = on and "" or "known:0";
            end
            frags[i * 2] = value;
        end
        return table.concat(frags);
    end

    local LEAKABLE = { "@tank", "@healer", "@maintank", "@mainassist", "@custom1", "@custom2", "@unitframe", "$state" };

    --- 치환 후에도 애드온 전용 토큰이 남아 있으면 그건 와우로 새어나간 것.
    local function expectNoLeak(macrotext, units, states)
        local out = resolve(macrotext, units, states);
        for i = 1, #LEAKABLE do
            check(not out:find(LEAKABLE[i], 1, true),
                format("%q 가 치환 후에도 남음\n     원문 %q\n     결과 %q", LEAKABLE[i], macrotext, out));
        end
    end

    ---------------------------------------------------------------------------
    -- 1. 이름 붙은 회귀 테스트
    ---------------------------------------------------------------------------

    -- §1-1: `([^%;]*)` 가 `]` 다음부터 `;` 까지를 통째로 삼켜서 두 번째 이후
    --       대괄호 그룹이 파서에 도달하지 못했다. README가 광고하던 형태.
    test("두 번째 그룹의 특수 유닛도 파싱된다", function()
        expectArgs("/cast [@custom2,exists][@healer,exists][] Innervate", { "custom2", "healer" });
        expectNoLeak("/cast [@custom2,exists][@healer,exists][] Innervate");
    end);

    test("첫 그룹에 특수 토큰이 없어도 나머지를 포기하지 않는다", function()
        -- 이전엔 `_fragments`가 1개뿐이라 파싱 자체를 포기하고 원문을 돌려줬다
        expectArgs("/cast [mod:shift][@healer,exists] Innervate", { "healer" });
        expectNoLeak("/cast [mod:shift][@healer,exists] Innervate");
    end);

    test("그룹이 셋 이상이어도 전부 파싱된다", function()
        expectArgs("/cast [@tank][@healer][@custom1] Foo", { "tank", "healer", "custom1" });
        expectNoLeak("/cast [@tank][@healer][@custom1] Foo");
    end);

    test("그룹 사이 공백도 조건 이어짐으로 본다", function()
        -- 와우는 `[a] [b] Foo`를 "a 또는 b"로 읽는다
        expectArgs("/cast [@tank] [@healer] Foo", { "tank", "healer" });
    end);

    test("커스텀 상태가 두 번째 그룹에 있어도 파싱된다", function()
        expectArgs("/cast [nocombat][$state1] Foo", { "$state1" });
        expectNoLeak("/cast [nocombat][$state1] Foo", nil, { ["$state1"] = true });
    end);

    test("세미콜론과 다중 그룹이 섞여도 전부 파싱된다", function()
        expectArgs("/cast [@tank][@healer] A; [@custom1][@custom2] B",
            { "tank", "healer", "custom1", "custom2" });
        expectNoLeak("/cast [@tank][@healer] A; [@custom1][@custom2] B");
    end);

    test("여러 줄에서도 줄마다 다중 그룹이 파싱된다", function()
        expectArgs("/cast [@tank][@healer] A\n/use [@custom1][@custom2] B",
            { "tank", "healer", "custom1", "custom2" });
    end);

    test("특수 토큰이 마지막 그룹에만 있어도 파싱된다", function()
        expectArgs("/cast [combat][mod:alt][@unitframe] Foo", { "unitframe" });
    end);

    ---------------------------------------------------------------------------
    -- 2. 와우 문법 준수 -- "그냥 욕심내서 다 먹기"로 고치면 여기서 깨진다
    ---------------------------------------------------------------------------

    -- 와우의 SecureCmdOptionParse는 절 맨 앞의 `[...]` 들만 조건으로 읽고,
    -- 조건이 아닌 글자가 한 번 나오면 그 뒤는 전부 액션 텍스트다.
    test("본문 뒤의 대괄호는 조건이 아니라 글자다", function()
        expectArgs("/cast [@tank] Foo [@healer] Bar", { "tank" });
        expectRoundTrip("/cast [@tank] Foo [@healer] Bar");
    end);

    test("본문 뒤 대괄호를 건너뛰어도 다음 절은 계속 파싱한다", function()
        expectArgs("/cast [@tank] Foo [@healer] Bar; [@custom1] Baz", { "tank", "custom1" });
    end);

    test("본문 안의 리터럴 토큰은 그대로 보존된다", function()
        local out = resolve("/cast [@tank] @healer 라는 이름의 주문", { tank = "party1" });
        check(out:find("@healer", 1, true), "액션 텍스트가 손상됨: " .. out);
        check(not out:find("@tank", 1, true), "조건의 @tank가 치환되지 않음: " .. out);
    end);

    ---------------------------------------------------------------------------
    -- 3. 공백
    ---------------------------------------------------------------------------

    -- 와우는 조건절 안팎의 공백에 관대하다. 사람이 손으로 친 매크로는 여기가
    -- 제각각이라, 공백 하나 때문에 토큰을 놓치면 곧바로 "가끔 안 되는" 애드온이 된다.

    test("대괄호 안쪽 공백", function()
        expectArgs("/cast [ @tank ] Foo", { "tank" });
        expectArgs("/cast [\t@tank\t] Foo", { "tank" });
        expectRoundTrip("/cast [ @tank ] Foo");
    end);

    test("쉼표 주변 공백", function()
        expectArgs("/cast [@tank , exists] Foo", { "tank" });
        expectArgs("/cast [ @tank , exists , nocombat ] Foo", { "tank" });
        expectArgs("/cast [ $state1 , @tank ] Foo", { "$state1", "tank" });
        expectRoundTrip("/cast [ @tank , exists , nocombat ] Foo");
    end);

    test("안쪽 공백 + 다중 그룹", function()
        expectArgs("/cast [ @tank ][ @healer ] Foo", { "tank", "healer" });
        expectArgs("/cast [ @tank ] [ @healer ] Foo", { "tank", "healer" });
        expectArgs("/cast [ $state1 ][ @tank ] Foo", { "$state1", "tank" });
        expectNoLeak("/cast [ @tank ][ @healer ] Foo");
    end);

    test("공백만 있는 그룹", function()
        expectArgs("/cast [ ][ @healer ] Foo", { "healer" });
        expectRoundTrip("/cast [ ][ @healer ] Foo");
    end);

    test("세미콜론 주변 공백", function()
        expectArgs("/cast [ @tank ] Foo ; [ @healer ] Bar", { "tank", "healer" });
        expectRoundTrip("/cast [ @tank ] Foo ; [ @healer ] Bar");
    end);

    test("안쪽 공백 + 부정/접미사", function()
        expectArgs("/cast [ no$state1 ] Foo", { "$state1" });
        expectArgs("/cast [ @tanktarget ] Foo", { "tank" });
        local _, args = ParseMacroText("/cast [ no$state1 ] Foo");
        check(args[1].reverse == true, "안쪽 공백 때문에 reverse를 놓침");
        check(args[1].sourceString == "no$state1",
            "sourceString에 공백이 남음: " .. tostring(args[1].sourceString));
    end);

    -- §3-1: 슬래시 명령 매칭이 `^(/[%S]+%s+)()`였다. `%S`가 `[`까지 먹어버리는데
    --       뒤에 공백을 **하나 이상** 요구해서, 붙여 쓰면 줄 전체를 포기했다.
    test("명령 뒤에 공백이 없어도 파싱한다", function()
        expectArgs("/cast[@tank] Foo", { "tank" });
        expectArgs("/cast[@tank][@healer]Foo", { "tank", "healer" });
        expectNoLeak("/cast[@tank] Foo");
    end);

    -- §3-2: 같은 패턴이 `^/`로 시작할 것을 요구해서, 줄 앞 공백에도 포기했다.
    test("줄 앞 공백이 있어도 파싱한다", function()
        expectArgs("  /cast [@tank] Foo", { "tank" });
        expectArgs("/cast [@tank] A\n  /use [@healer] B", { "tank", "healer" });
    end);

    test("명령 뒤 공백은 여러 개여도 보존된다", function()
        local normalized = normalizedOf("/cast  [@tank]  Foo");
        check(normalized == "/cast  [@tank]Foo", "정규화 결과가 " .. tostring(normalized));
    end);

    test("슬래시 명령이 없는 줄", function()
        expectArgs("[@tank] Foo", { "tank" });
        expectArgs("  [@tank][@healer] Foo", { "tank", "healer" });
    end);

    test("조건이 없는 명령은 건드리지 않는다", function()
        local a, args = ParseMacroText("/cast Regrowth");
        check(args == nil, "조건이 없는데 args를 돌려줌");
        check(a == "/cast Regrowth", "원문이 바뀜: " .. tostring(a));

        -- 인자가 아예 없는 명령(뒤에 공백도 없음)에서 죽지 않아야 한다
        local b, args2 = ParseMacroText("/dismount");
        check(args2 == nil and b == "/dismount", "원문이 바뀜: " .. tostring(b));
    end);

    ---------------------------------------------------------------------------
    -- 4. 기존 동작 회귀 방지
    ---------------------------------------------------------------------------

    test("단일 그룹", function()
        expectArgs("/cast [@tank] Heal", { "tank" });
        expectArgs("/cast [@custom1,exists] Heal", { "custom1" });
    end);

    test("세미콜론으로 나뉜 절", function()
        expectArgs("/cast [@custom2,exists] Innervate; [@healer,exists] Innervate",
            { "custom2", "healer" });
        expectArgs("/cast [$state1] Heal; Smite", { "$state1" });
    end);

    test("특수 토큰이 없으면 파싱 대상이 아니다", function()
        local a, args = ParseMacroText("/cast [mod:shift] Foo; Bar");
        check(args == nil, "특수 토큰이 없는데 args를 돌려줌");
        check(a == "/cast [mod:shift] Foo; Bar", "원문이 그대로 돌아오지 않음: " .. tostring(a));

        local b, args2 = ParseMacroText("/cast Regrowth");
        check(args2 == nil, "대괄호도 없는데 args를 돌려줌");
        check(b == "/cast Regrowth", "원문이 그대로 돌아오지 않음: " .. tostring(b));
    end);

    test("유닛 접미사", function()
        expectArgs("/cast [@tanktarget] Foo", { "tank" });
        expectArgs("/cast [@custom2pettarget] Foo", { "custom2" });
        local out = resolve("/cast [@tanktarget] Foo", { tank = "raid7" });
        check(out:find("@raid7target", 1, true), "접미사가 붙어 나오지 않음: " .. out);
    end);

    --- **`@@` is the unit the press aims at** (`implementing-focus-and-self-cast.md` §4). The `@`
    --- stays text and only the name after it is a slot, the same shape `@tank` has: the press
    --- writes `target` there where it aims at nothing.
    test("@@는 누름이 겨누는 유닛 자리다", function()
        local body = "/cast [@@,help] Foo; [help,@@] Bar";
        local fragments, args = ParseMacroText(body);
        check(args and #args == 2, "@@를 인자로 못 잡음");
        for i = 1, 2 do
            check(args[i].type ~= nil and args[i].type == Constants.MACROTEXT_ARG_PRESS_UNIT,
                i .. "번 인자의 타입이 " .. tostring(args[i].type));
            check(fragments[i * 2 - 1]:sub(-1) == "@", i .. "번 인자 앞에 `@`가 글자로 안 남음");
        end
        expectRoundTrip(body);

        -- **A suffix rides the press unit the way it rides `@tank`** (§4). It was refused while a
        -- press aiming at nothing wrote an empty string and left the suffix hanging off a lone `@`.
        local suffixedFragments, suffixedArgs = ParseMacroText("/cast [@@target] Foo");
        check(suffixedArgs and #suffixedArgs == 1, "@@target을 인자로 못 잡음");
        check(suffixedArgs and suffixedArgs[1].type == Constants.MACROTEXT_ARG_PRESS_UNIT,
            "@@target 인자의 타입이 " .. tostring(suffixedArgs and suffixedArgs[1].type));
        check(suffixedFragments and suffixedFragments[3]:sub(1, 6) == "target",
            "접미사가 인자 뒤에 글자로 안 남음: " .. tostring(suffixedFragments and suffixedFragments[3]));
        expectRoundTrip("/cast [@@target] Foo");

        check(resolve("/cast [@@pettarget] Foo", nil, nil, "party1"):find("@party1pettarget", 1, true),
            "접미사가 겨누는 유닛 뒤에 안 붙음: " .. resolve("/cast [@@pettarget] Foo", nil, nil, "party1"));
    end);

    test("알 수 없는 @유닛은 건드리지 않는다", function()
        local a, args = ParseMacroText("/cast [@notaunit] Foo");
        check(args == nil, "모르는 유닛을 인자로 잡음");
        check(a == "/cast [@notaunit] Foo", "원문이 바뀜: " .. tostring(a));
        -- 진짜 와우 유닛도 마찬가지로 그냥 통과해야 한다
        local b, args2 = ParseMacroText("/cast [@focus] Foo");
        check(args2 == nil, "와우 기본 유닛 @focus를 건드림");
        check(b == "/cast [@focus] Foo", "원문이 바뀜: " .. tostring(b));
    end);

    test("커스텀 상태 부정(no$state)", function()
        local _, args = ParseMacroText("/cast [no$state1] Foo");
        check(args and #args == 1, "인자를 못 찾음");
        check(args[1].name == "$state1", "이름이 " .. tostring(args[1].name));
        check(args[1].reverse == true, "reverse가 안 붙음");
        check(args[1].sourceString == "no$state1", "sourceString이 " .. tostring(args[1].sourceString));

        -- reverse는 값의 의미를 뒤집는다: 상태가 켜져 있으면 조건은 거짓
        check(resolve("/cast [no$state1] Foo", nil, { ["$state1"] = true }):find("known:0", 1, true),
            "상태가 켜졌는데 no$state1이 참으로 나옴");
        check(not resolve("/cast [no$state1] Foo", nil, { ["$state1"] = false }):find("known:0", 1, true),
            "상태가 꺼졌는데 no$state1이 거짓으로 나옴");
    end);

    ---------------------------------------------------------------------------
    -- What a rebuild bakes into a switch argument (`EmitMacroTextArg`)
    ---------------------------------------------------------------------------

    local Rebuild = DebindPrivate.Rebuild;
    local SWITCH_MODES = Constants.SWITCH_MODES;
    local BAKE_GUID = "Player-1-MACROTEXT";

    --- Stood up once, on first use: the cases above ask the parser alone and need no profile.
    local profileUp = false;
    local function standUpProfile()
        if (profileUp) then
            return;
        end
        profileUp = true;
        _G.UnitGUID = function() return BAKE_GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } },
            characters = { [BAKE_GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {
                ["$state1"] = { mode = SWITCH_MODES.MANUAL },
                ["$ignored"] = { mode = SWITCH_MODES.IGNORE },
                ["$self"] = { mode = SWITCH_MODES.EXPR, expr = "[$self,combat]" },
            } } } },
        };
        DebindPrivate.InitDB();
    end

    --- The text the restricted side hands the game for `macrotext` read by `owner` (a button name,
    --- or a switch name for that switch's own expression), off what `BuildMacroTextEntries` emits.
    --- Each argument the rebuild left to run time stays as `<name>`. Also the emitted entry.
    local function bakedText(owner, macrotext)
        standUpProfile();
        Rebuild.ResetContext();
        Rebuild.addMacrotextBinding(owner, macrotext);
        local env = { DeferredMacroTexts = {}, SwitchEntries = {}, newtable = function() return {}; end };
        local chunk = assert(loadstring(Rebuild.BuildMacroTextEntries()));
        setfenv(chunk, env)();
        local entry = env.DeferredMacroTexts[owner] or env.SwitchEntries[owner];
        check(entry, format("%q read by %s: nothing emitted", macrotext, owner));

        local out = {};
        for i = 1, #entry.fragments do
            out[i] = entry.fragments[i];
        end
        for i = 1, #entry.args do
            local arg = entry.args[i];
            out[i * 2] = arg.fixed or arg.unit or ("<" .. tostring(arg.switch) .. ">");
        end
        return table.concat(out), entry;
    end

    -- **`""` here would turn `[$typo]` into `[]`, which is always true** ("빈 조건 그룹" below), so a
    -- typo would fire the binding on every press.
    test("an undefined switch is baked false", function()
        local out = bakedText("btn", "/cast [$typo] Foo");
        check(out:find("[known:0]", 1, true), "not baked false: " .. out);
        local rev = bakedText("btn", "/cast [no$typo] Foo");
        check(rev:find("[known:0]", 1, true), "the negated form not baked false: " .. rev);
    end);

    test("a defined switch is left to run time", function()
        local out, entry = bakedText("btn", "/cast [no$state1] Foo");
        check(out:find("[<$state1>]", 1, true), "baked to a literal: " .. out);
        check(entry.args[1].reverse == true, "the negation was dropped");
    end);

    test("an ignored switch is erased with its comma left behind", function()
        local out = bakedText("btn", "/cast [$ignored,combat] Foo");
        check(out:find("[,combat]", 1, true), "not erased: " .. out);
        local rev = bakedText("btn", "/cast [no$ignored] Foo");
        check(rev:find("[]", 1, true), "the negated form not erased: " .. rev);
    end);

    -- **A decided rule, not a reading of what the code bakes** (owner, 2026-10-08, when marking a self
    -- reference as an issue was shelved): a switch reads itself as on. So `[no$self]` is false,
    -- since `$self = [no$self]` has no value that holds and false keeps a binding from firing. The
    -- same name read from a button is the switch's value, so only the owner's own text reads it as on.
    test("a switch reading itself in its own expression reads it as on", function()
        local out = bakedText("$self", "[$self,combat]");
        check(out == "[,combat]", "its own expression came out " .. out);
        local rev = bakedText("$self", "[no$self,combat]");
        check(rev == "[known:0,combat]", "the negated form came out " .. rev);
        local fromButton = bakedText("btn", "/cast [$self] Foo");
        check(fromButton:find("[<$self>]", 1, true), "read from a button it came out " .. fromButton);
    end);

    local function expectRename(text, expected)
        local got = DebindPrivate.RenameSwitchInMacroText(text, "$a", "$b");
        check(got == expected, format("%q\n     expected %q\n     got      %q", text, expected, got));
    end

    -- A rename used to rewrite any `[...]` it found, so what the player says in chat changed with it.
    test("a rename leaves a bracket that is no condition as it was typed", function()
        for _, text in ipairs({
            "/say done [$a] ok",
            "/cast [mod] Foo [$a]",
            "/cast Foo [$a]; Bar",
            "#showtooltip [$a] Foo",
            "say [$a]",
        }) do
            expectRename(text, text);
        end
    end);

    test("a rename reaches every condition position and keeps the spacing around it", function()
        expectRename("/cast [$a] Foo", "/cast [$b] Foo");
        expectRename("/cast[no$a]Foo", "/cast[no$b]Foo");
        expectRename("  /cast  [ mod , $a ]  [no$a]  Foo ;  [$a] Bar ; Baz",
            "  /cast  [ mod , $b ]  [no$b]  Foo ;  [$b] Bar ; Baz");
        expectRename("[$a] 1; 0", "[$b] 1; 0");
        expectRename("/say [$a] is [$a]\n/cast [$a] Foo\n", "/say [$b] is [$a]\n/cast [$b] Foo\n");
        expectRename("/cast [$ab,@$a] Foo; [$a", "/cast [$ab,@$a] Foo; [$a");
    end);

    test("a rename reads a group's tokens as the parser does, a stray bracket included", function()
        expectArgs("/cast [[$a] Foo", { "$a" });
        expectRename("/cast [[$a] Foo", "/cast [[$b] Foo");
        expectRename("/cast [mod[no$a,$c] Foo", "/cast [mod[no$b,$c] Foo");
    end);

    test("a group that already asks the new name keeps one term, and both where they are opposite", function()
        expectRename("/cast [$a,$b,mod] Foo", "/cast [$b,mod] Foo");
        expectRename("/cast [mod, $b, $a] Foo", "/cast [mod, $b] Foo");
        expectRename("/cast [$a,no$b] Foo", "/cast [$a,no$b] Foo");
    end);

    -- What a press reads and what a rename writes are one rule: a name moves exactly where it is read.
    test("a rename moves every name the parser reads and no other", function()
        local heads = { "", "/cast ", "/cast", "#showtooltip ", "/say x ", " " };
        local groups = { "[$a]", "[ no$a ]", "[mod,$a]", "[[$a]", "[$a][$a]", "[$a] [mod]" };
        local tails = { "", " Foo", " Foo [$a]", " Foo;[$a] Bar", ";\n/use [$a] 13" };
        for _, head in ipairs(heads) do
            for _, group in ipairs(groups) do
                for _, tail in ipairs(tails) do
                    local text = head .. group .. tail;
                    local renamed = DebindPrivate.RenameSwitchInMacroText(text, "$a", "$b");
                    local before = table.concat(argNames(text), " ");
                    check(table.concat(argNames(renamed), " ") == (before:gsub("%$a", "$b")),
                        format("%q came out as %q", text, renamed));
                    check(select(2, renamed:gsub("%$b", "")) == #argNames(text),
                        format("%q was rewritten past its conditions: %q", text, renamed));
                end
            end
        end
    end);

    test("unitsOnly면 커스텀 상태를 무시한다", function()
        local _, args = ParseMacroText("/cast [@tank,$state1] Foo", true);
        check(args and #args == 1, "인자 수가 " .. tostring(args and #args));
        check(args[1].name == "tank", "이름이 " .. tostring(args[1].name));
    end);

    test("한 그룹 안에 인자가 여럿", function()
        expectArgs("/cast [@tank,exists,nocombat] Foo", { "tank" });
        expectRoundTrip("/cast [@tank,exists,nocombat] Foo");
        expectArgs("/cast [$state1,@tank] Foo", { "$state1", "tank" });
        expectRoundTrip("/cast [$state1,@tank] Foo");
    end);

    test("빈 조건 그룹", function()
        expectArgs("/cast [@tank][] Foo", { "tank" });
        expectRoundTrip("/cast [@tank][] Foo");
    end);

    test("닫히지 않은 대괄호는 그대로 흘려보낸다", function()
        local normalized, args = normalizedOf("/cast [@tank][@healer Foo");
        check(args and #args == 1, "첫 그룹은 파싱됐어야 함");
        check(args[1].name == "tank", "이름이 " .. tostring(args[1].name));
        check(normalized:find("[@healer Foo", 1, true), "망가진 꼬리가 보존되지 않음");
    end);

    ---------------------------------------------------------------------------
    -- 5. SecureBindings.lua가 의존하는 반환값 계약
    ---------------------------------------------------------------------------

    --- **There is one shape.** A body carrying only units and a body carrying a switch come
    --- back as the same thing.
    ---
    --- The two used to differ. Units only produced a `%N$s` format string where `N` was the
    --- number in `SPECIAL_UNITS`, and that number was written down in three places (the table,
    --- the site that baked it, seven hand-written arguments on the restricted side), so
    --- **adding or removing one special unit silently misaligned the rest**. With the branch
    --- gone there is no number left to keep aligned.
    local function checkFragmentShape(macrotext, argCount)
        local frags, args = ParseMacroText(macrotext);
        check(type(frags) == "table", macrotext .. ": fragments가 테이블이 아님");
        check(#args == argCount, macrotext .. ": 인자 수가 " .. #args);
        -- Odd slots are text, even slots are argument slots (`SecureBindings` overwrites
        -- `fragments[i * 2]`).
        check(#frags == #args * 2 + 1, macrotext .. ": fragments 길이가 " .. #frags);
        for i = 1, #args do
            check(frags[i * 2] == (args[i].sourceString or args[i].name),
                format("%s: fragments[%d]가 %q, 인자는 %q",
                    macrotext, i * 2, frags[i * 2], args[i].name));
        end
        return frags, args;
    end

    test("계약: 특수 유닛만 있어도 fragments다", function()
        local _, args = checkFragmentShape("/cast [@tank][@healer] Foo", 2);
        check(args[1].type == ARG_UNIT and args[2].type == ARG_UNIT, "타입이 UNIT이 아님");
    end);

    test("계약: 스위치가 끼어도 같은 모양이다", function()
        local _, args = checkFragmentShape("/cast [$state1][@tank] Foo", 2);
        check(args[1].type == ARG_STATE, "첫 인자가 스위치가 아님");
        check(args[2].type == ARG_UNIT, "둘째 인자가 UNIT이 아님");
    end);

    test("계약: 특수 유닛 일곱이 전부 같은 모양으로 나온다", function()
        -- This used to check, per unit, that the `N` in `%N$s` matched that unit's number. With
        -- no number left to keep, what remains is **whether all seven are picked up as
        -- arguments**. One that leaks through as literal text hands `@tank` to the game as is.
        for name in pairs(SPECIAL_UNITS) do
            local _, args = checkFragmentShape("/cast [@" .. name .. "] Foo", 1);
            check(args[1].name == name, name .. "이 인자로 안 잡힘");
            check(args[1].type == ARG_UNIT, name .. "의 타입이 UNIT이 아님");
        end
    end);

    test("계약: 캐시가 같은 결과를 준다", function()
        -- A hit hands back **the same table**; after a clear, **a different table holding the
        -- same thing**. This used to be one `==` between two first return values, and that one
        -- comparison answered both questions at once because they were strings. They are tables
        -- now, so `==` answers identity only and the two questions have to be asked separately.
        local text = "/cast [@tank][@healer] Foo";
        local frags1, args1 = ParseMacroText(text);
        local frags2, args2 = ParseMacroText(text);
        check(frags1 == frags2 and args1 == args2, "캐시가 다른 표를 돌려줌");

        ClearMacroTextCache();
        local frags3, args3 = ParseMacroText(text);
        check(frags3 ~= frags1, "캐시를 비웠는데 같은 표가 나옴");
        check(table.concat(frags3) == table.concat(frags1), "비운 뒤 정규화 결과가 달라짐");
        check(#args3 == #args1, "비운 뒤 인자 수가 달라짐");
        for i = 1, #frags1 do
            check(frags3[i] == frags1[i],
                format("비운 뒤 fragments[%d]가 %q에서 %q로", i, frags1[i], frags3[i]));
        end
        for i = 1, #args1 do
            check(args3[i].name == args1[i].name and args3[i].type == args1[i].type,
                format("비운 뒤 인자 %d가 달라짐", i));
        end
    end);

    ---------------------------------------------------------------------------
    -- 6. 무차별 대조 -- 조건 그룹을 조합해서 정답을 직접 만든다
    ---------------------------------------------------------------------------

    -- 각 항목: { 그룹 문자열, 그 그룹이 내놓아야 할 인자 이름들 }
    local GROUPS = {
        { "[@tank]",             { "tank" } },
        { "[@healer,exists]",    { "healer" } },
        { "[mod:shift]",         {} },
        { "[]",                  {} },
        { "[$state1]",           { "$state1" } },
        { "[@custom1,nocombat]", { "custom1" } },
        { "[@custom2target]",    { "custom2" } },
        { "[nocombat,@unitframe]",   { "unitframe" } },
    };

    --- 그룹 인덱스 목록으로 절 하나와 기대 인자 목록을 만든다.
    local function buildClause(indices)
        local parts, expected = {}, {};
        for i = 1, #indices do
            local g = GROUPS[indices[i]];
            parts[#parts + 1] = g[1];
            for j = 1, #g[2] do
                expected[#expected + 1] = g[2][j];
            end
        end
        return table.concat(parts), expected;
    end

    --- 길이 n인 모든 그룹 조합을 훑는다.
    local function eachCombo(n, fn)
        local idx = {};
        local function rec(depth)
            if (depth > n) then
                fn(idx);
                return;
            end
            for i = 1, #GROUPS do
                idx[depth] = i;
                rec(depth + 1);
            end
            idx[depth] = nil;
        end
        rec(1);
    end

    --- 같은 조합을 세 가지 표기로 돌린다. 공백 차이가 결과를 바꾸면 안 된다.
    local SPELLINGS = {
        { "보통", function(clause) return "/cast " .. clause .. " Foo"; end },
        { "공백 낀 조건", function(clause) return "/cast " .. padded(clause) .. " Foo"; end },
        { "명령에 붙임", function(clause) return "/cast" .. clause .. " Foo"; end },
    };

    local function checkMacrotext(macrotext, expected)
        local got = argNames(macrotext);
        check(table.concat(got, "\1") == table.concat(expected, "\1"),
            format("%q\n     기대 %s\n     실제 %s", macrotext, join(expected), join(got)));

        expectRoundTrip(macrotext);

        if (#expected == 0) then
            local a, args = ParseMacroText(macrotext);
            check(args == nil, macrotext .. ": 인자가 없는데 args를 돌려줌");
            check(a == macrotext, macrotext .. ": 원문이 바뀜 -> " .. tostring(a));
        else
            expectNoLeak(macrotext, nil, { ["$state1"] = true });
            expectNoLeak(macrotext, nil, { ["$state1"] = false });
        end
    end

    test("무차별: 그룹 1~3개 조합 × 표기 3종", function()
        local count = 0;
        for n = 1, 3 do
            eachCombo(n, function(indices)
                local clause, expected = buildClause(indices);
                count = count + 1;
                for s = 1, #SPELLINGS do
                    checkMacrotext(SPELLINGS[s][2](clause), expected);
                end
            end);
        end
        check(count == 8 + 64 + 512, "조합 수가 " .. count);
    end);

    test("무차별: 세미콜론으로 이어붙인 두 절", function()
        -- 조합 폭발을 막으려고 2개짜리 조합끼리만 곱한다
        eachCombo(2, function(a)
            local clauseA, expectedA = buildClause(a);
            eachCombo(1, function(b)
                local clauseB, expectedB = buildClause(b);
                local macrotext = "/cast " .. clauseA .. " Foo; " .. clauseB .. " Bar";

                local expected = {};
                for i = 1, #expectedA do expected[#expected + 1] = expectedA[i]; end
                for i = 1, #expectedB do expected[#expected + 1] = expectedB[i]; end

                local got = argNames(macrotext);
                check(table.concat(got, "\1") == table.concat(expected, "\1"),
                    format("%q\n     기대 %s\n     실제 %s", macrotext, join(expected), join(got)));

                expectRoundTrip(macrotext);
            end);
        end);
    end);

    test("무차별: 줄바꿈으로 이어붙인 두 줄", function()
        eachCombo(2, function(a)
            local clauseA, expectedA = buildClause(a);
            eachCombo(1, function(b)
                local clauseB, expectedB = buildClause(b);
                local macrotext = "/cast " .. clauseA .. " Foo\n/use " .. clauseB .. " Bar";

                local expected = {};
                for i = 1, #expectedA do expected[#expected + 1] = expectedA[i]; end
                for i = 1, #expectedB do expected[#expected + 1] = expectedB[i]; end

                local got = argNames(macrotext);
                check(table.concat(got, "\1") == table.concat(expected, "\1"),
                    format("%q\n     기대 %s\n     실제 %s", macrotext, join(expected), join(got)));

                expectRoundTrip(macrotext);
            end);
        end);
    end);

    -- The spellbook's pet command ids (`GetPetActionCommandByActionID`): what DebindUI's spell list files a
    -- pet command under. An id not measured is not guessed at.
    test("a pet command's spellbook id names its slash command key, and an unknown id and nil name none", function()
        local get = DebindPrivate.GetPetActionCommandByActionID;
        check(get(117440514) == "PET_ATTACK", "attack: " .. tostring(get(117440514)));
        check(get(100663299) == "PET_ASSIST", "assist: " .. tostring(get(100663299)));
        check(get(1) == nil and get(nil) == nil, "an id nobody measured got a command");
    end);

    -- The game's own bug (`/petdefensive` does nothing): a row that lists and presses to no effect.
    test("the defensive stance is not offered", function()
        check(DebindPrivate.GetPetActionCommandByActionID(100663300) == nil, "PET_DEFENSIVE is offered");
    end);

    return T;
end
