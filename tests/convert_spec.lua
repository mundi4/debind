-- **What [Convert to macro text] hands out and what it turns away** (`MacroText.lua`'s
-- `CanConvertToMacroText` / `MacroTextEntryOf`).
--
-- The conversion **replaces the action in place**, and the original type is kept nowhere. So
-- **a converted key doing something other than it did before is caught by nobody**: the screen
-- shows one macro line the reader wrote, and that line does exactly what its body says.
--
-- What is here is that one rule. **An action carrying something a macro body cannot take is not
-- offered the conversion.** It is not offered it with that thing quietly dropped.
--
-- A few cases belong to other specs: whether a spell body is the same string as the cast name is
-- `castname_spec`'s, and whether an action with no switch picked is turned away is
-- `switch_spec`'s.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");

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

    local Can = DebindPrivate.CanConvertToMacroText;
    local Copies = require("copies")(DebindPrivate);
    local Convert = Copies.ConvertToMacroText;
    local Entry = DebindPrivate.MacroTextEntryOf;

    --- A profile holding `actions` in the account layer, and the stored ones. The writes need an action
    --- that is in a layer; the entry does not.
    local function Store(actions)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = {},
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    local function Copy(value)
        if (type(value) ~= "table") then
            return value;
        end
        local copy = {};
        for k, v in pairs(value) do
            copy[k] = Copy(v);
        end
        return copy;
    end

    local function Same(a, b)
        if (type(a) ~= "table" or type(b) ~= "table") then
            return a == b;
        end
        for k, v in pairs(a) do
            if (not Same(v, b[k])) then
                return false;
            end
        end
        for k in pairs(b) do
            if (a[k] == nil) then
                return false;
            end
        end
        return true;
    end

    local function installWorld()
        shim.world.spells[774] = { name = "Rejuvenation", iconID = 136081 };
        shim.world.macros["Heal"] = { name = "Heal", icon = 4, body = "/cast Rejuvenation" };
    end

    --- 쌍둥이를 세우는 계정 스위치를 읽으려면 프로필이 서 있어야 한다. 이 파일은 액션을 직접
    --- 만들어 넘기므로 레이어는 비어 있어도 된다.
    _G.DebindVars = {
        dbver = Constants.DB_VERSION,
        layers = { account = { GENERAL = { [0] = {} } } },
        characters = {},
        migrated = {},
        switches = {},
    };
    DebindPrivate.InitDB();

    ---------------------------------------------------------------------------
    -- 못 옮기는 것은 안 내준다
    ---------------------------------------------------------------------------

    --- 표식 액션은 **놓고 거두기**다. 보안 버튼은 `*action-`을 안 적어서 블리자드 기본값인
    --- `toggle`로 가고(`SecureTemplates.lua`의 `SECURE_ACTIONS.worldmarker`), 그것이 툴팁이
    --- 약속하는 동작이기도 하다(`TYPE_WORLDMARKER_DESC`).
    ---
    --- **매크로에는 그 절반이 없다.** `/wm N`의 핸들러는 `PlaceRaidMarker`만 부르고
    --- (`SlashCommands.lua`), 거두는 것은 `/cwm`이라 명령이 따로다. 둘을 갈라주는 조건절도
    --- 없고, `PlaceRaidMarker`와 `ClearRaidMarker`는 `HasRestrictions`라 `/run`으로도 못
    --- 부른다.
    ---
    --- **그래도 내준다** (2026-09-23, 소유자). 잃는 절반은 창이 열면서 보여주는 본문에 그대로
    --- 적혀 있고, 놓기만 하는 키에 조건을 얹으려면 지금은 새 매크로를 짜면서 키와 레이어와
    --- 조건을 다시 세우는 수밖에 없다.
    test("월드 표식은 /wm <번호>가 된다", function()
        installWorld();
        local action = { type = Constants.WORLDMARKER, value = 5 };
        check(Can(action), "월드 표식에 변환이 안 선다");
        local entry = Entry(action);
        check(entry, "변환이 거절됐다");
        check(entry.type == Constants.MACROTEXT, "타입이 안 바뀌었다: " .. tostring(entry.type));
        check(entry.value == "/wm 5", "본문이 " .. tostring(entry.value) .. "다");
        check(entry.props.name == WORLD_MARKER5, "이름이 " .. tostring(entry.props.name) .. "다");
        check(entry.props.icon == Constants.QUESTION_MARK_ICON, "아이콘이 " .. tostring(entry.props.icon) .. "다");
    end);

    --- **A tail does not convert** (`handing-the-rest-of-a-key-to-the-game.md` 2-7, S5). What it
    --- does is hand the key to the game or run a binding command, and a macro body can do neither.
    --- An empty body would turn a row that does something into one that does nothing.
    test("S5 a command or unused action does not convert", function()
        installWorld();
        for _, action in ipairs({
            { type = Constants.COMMAND, value = "TOGGLEGAMEMENU" },
            { type = Constants.GIVEBACK },
        }) do
            local kind = action.type;
            check(not Can(action), kind .. ": the conversion is offered");
            check(Entry(action) == nil, kind .. ": the conversion made an entry");
            check(not Convert(action), kind .. ": the conversion went through");
            check(action.type == kind, kind .. ": the type became " .. tostring(action.type));
        end
    end);

    --- 이름은 문자열인데 그 이름의 매크로가 없는 경우. `MacroTextEntryOf`는 본문을 못 지어서
    --- 아무 일도 안 하고 끝나므로, 메뉴에 서면 **눌러도 아무 일이 없는 항목**이 된다.
    test("지워진 매크로는 매크로로 못 바꾼다", function()
        installWorld();
        check(Can({ type = Constants.MACRO, value = "Heal" }),
            "있는 매크로인데 변환이 안 선다");
        check(not Can({ type = Constants.MACRO, value = "Gone" }),
            "없는 매크로에 변환이 선다");
    end);

    ---------------------------------------------------------------------------
    -- 착용 칸
    ---------------------------------------------------------------------------

    --- A type `/use <slot number>` already is, and the attribute it goes out on is already the same:
    --- a bare number on `*item-`, which `SecureCmdItemParse` reads as an inventory slot rather than a
    --- bag pair (`ButtonAttributes.lua`).
    ---
    --- **The name is the one the row showed before the conversion.** A macro text action draws its
    --- stored name, so without one the row would stay nameless for good.
    ---
    --- **The icon is the question mark, which is not a missing icon** (`QUESTION_MARK_ICON`): it says
    --- to work the icon out of the body each time it is drawn, and `/use 13` answers with whatever is
    --- worn in that slot at the time. Stored at the moment of conversion,
    --- it would show that day's trinket for good, which is what binding a slot rather than an item
    --- was for avoiding.
    test("착용 칸은 /use <칸>이 된다", function()
        installWorld();
        local action = { type = Constants.USESLOT, value = 13 };
        local _, _, rowName = DebindPrivate.NameAndIconForAction(action);
        check(Can(action), "착용 칸에 변환이 안 선다");
        local entry = Entry(action);
        check(entry, "변환이 거절됐다");
        check(entry.type == Constants.MACROTEXT, "타입이 안 바뀌었다: " .. tostring(entry.type));
        check(entry.value == "/use 13", "본문이 " .. tostring(entry.value) .. "다");
        check(entry.props.name == rowName, "이름이 " .. tostring(entry.props.name) .. "다");
        check(entry.props.icon == Constants.QUESTION_MARK_ICON, "아이콘이 " .. tostring(entry.props.icon) .. "다");
    end);

    --- **What the row called it is what the macro is called**, for every type. A spell with a
    --- subtext is where the two parted: the conversion named it by its cast name, the subtext
    --- attached, while the row named it by the spell alone.
    ---
    --- **The icon is the question mark for every type** (owner, 2026-09-29). What the row drew was
    --- worked out at each draw; stored, it would be the moment of conversion's for good.
    test("변환된 매크로의 이름은 변환 전 행의 이름이다", function()
        installWorld();
        shim.world.spells[5176] = { name = "Wrath", subtext = "Solar", iconID = 535045 };
        local action = { type = Constants.SPELL, value = 5176 };
        local _, _, rowName = DebindPrivate.NameAndIconForAction(action);
        local entry = Entry(action);
        check(entry, "변환이 거절됐다");
        check(entry.props.name == rowName,
            "이름이 " .. tostring(entry.props.name) .. "다. 행은 " .. tostring(rowName) .. "이었다");
        check(entry.props.icon == Constants.QUESTION_MARK_ICON, "아이콘이 " .. tostring(entry.props.icon) .. "다");
    end);

    --- 대상은 본문에 굽는다. 착용 칸은 대상을 갖는 타입이고(`TYPES_WITH_UNIT`), 매크로텍스트는
    --- 안 갖는 타입이라 필드로는 못 따라간다.
    test("착용 칸의 대상은 본문에 들어간다", function()
        installWorld();
        local action = { type = Constants.USESLOT, value = 13, unit = "focus" };
        local entry = Entry(action);
        check(entry, "변환이 거절됐다");
        check(entry.value == "/use [@focus] 13", "본문이 " .. tostring(entry.value) .. "다");
        check(entry.props.unit == nil, "대상이 항목에 실렸다: 매크로텍스트는 대상을 안 갖는다");
        local stored = Store({ { type = Constants.USESLOT, value = 13, unit = "focus", key = "F1", seq = 1 } });
        check(Convert(stored[1]), "변환이 거절됐다");
        check(stored[1].unit == nil, "대상 필드가 남았다");
    end);

    ---------------------------------------------------------------------------
    -- 겨누는 대상
    ---------------------------------------------------------------------------

    --- 개체창의 유닛을 **대상으로 고른** 액션. 그 이름은 매크로 본문에서도 살아 있는 토큰이라
    --- (`ParseMacroText`가 누를 때 진짜 유닛으로 바꾼다) 그대로 실린다. 안 실으면 겨누기가 통째로
    --- 사라져서 현재 대상에게 나간다 - `SECURE_ACTIONS.macro`는 버튼의 unit을 안 본다.
    test("개체창 유닛을 고른 액션은 본문에 그 유닛이 실린다", function()
        installWorld();
        local entry = Entry({ type = Constants.SPELL, value = 774, unit = "unitframe" });
        check(entry, "변환이 거절됐다");
        check(entry.value == "/cast [@unitframe] Rejuvenation",
            "본문이 " .. tostring(entry.value) .. "다");
    end);

    --- **쌍둥이는 변환을 막지 않는다** (2026-09-16, 소유자). 쌍둥이는 액션이 유닛을 받든 못 받든
    --- 서고 유닛을 받아 간다. 주문도 유닛을 쓰는 것이 있고 안 쓰는 것이 있는데 넘기는 쪽은 언제나
    --- 넘기고, 매크로 본문이 그 유닛을 읽느냐도 똑같이 그 액션의 몫이다. 읽게 하고 싶으면 사용자가
    --- 본문에 적는다.
    test("Hover Cast가 켜져 있어도 변환이 선다", function()
        installWorld();
        check(DebindPrivate.CanConvertToMacroText({ type = Constants.SPELL, value = 774 }),
            "쌍둥이를 들었다고 변환이 안 선다");
        check(DebindPrivate.CanConvertToMacroText({ type = Constants.SPELL, value = 774,
                casting = { hoverCast = "usual" },
                conditions = { units = { unitframe = {} } } }),
            "Cast as usual인 액션에서 변환이 안 선다");
    end);

    --- **대상을 안 고른 액션은 본문에도 대상을 안 적는다** (2026-09-23, 소유자). 한때 여기에
    --- `@@`를 적었다. 쌍둥이가 넘기는 `player`, `focus`, 가리킨 유닛을 본문이 읽게 하려는
    --- 것이었는데, 누름이 유닛을 안 넘기면 `@@`가 `"target"`으로 떨어진다
    --- (`SecureBindings.lua`의 `COMPOSE_MACROTEXT_SNIPPET`). 클라이언트 기본 타게팅을 따르던
    --- 키가 변환 한 번으로 현재 대상 고정이 되는 것이라, 조합키 시전과 Hover Cast를 잃는 쪽이
    --- 작은 변화다.
    test("대상을 안 고른 액션은 본문에 대상을 안 적는다", function()
        installWorld();
        for _, case in ipairs({
            { { type = Constants.SPELL, value = 774 }, "/cast Rejuvenation" },
            { { type = Constants.USESLOT, value = 13 }, "/use 13" },
            { { type = Constants.PETACTION, value = "PET_ATTACK" }, "/petattack" },
            { { type = Constants.PETACTION, value = "PET_FOLLOW" }, "/petfollow" },
        }) do
            local action = case[1];
            local label = tostring(action.value) .. ": ";
            local entry = Entry(action);
            check(entry, label .. "변환이 거절됐다");
            check(entry.value == case[2], label .. "본문이 " .. tostring(entry.value) .. "다");
        end
    end);

    --- [호버 안 했을 때]는 겨누는 조건이 아니다. 본문이 가리킨 유닛을 따로 적지 않는다.
    test("호버 안 했을 때는 겨누지 않는다", function()
        installWorld();
        local action = { type = Constants.SPELL, value = 774,
            conditions = { units = { unitframe = { exists = false } } } };
        local entry = Entry(action);
        check(entry, "변환이 거절됐다");
        check(entry.value == "/cast Rejuvenation", "본문이 " .. tostring(entry.value) .. "다");
    end);

    --- **개체창 조건은 대상을 안 정하므로 본문에도 안 실린다** (§5).
    test("개체창 조건은 본문에 안 실린다", function()
        installWorld();
        local entry = Entry({ type = Constants.SPELL, value = 774,
            conditions = { units = { ["@"] = { reaction = Constants.REACTION_HARM },
                unitframe = {} } } });
        check(entry, "변환이 거절됐다");
        check(entry.value == "/cast Rejuvenation", "본문이 " .. tostring(entry.value) .. "다");
    end);

    ---------------------------------------------------------------------------
    -- 조건은 따라오거나, 못 따라오면 변환이 안 선다
    ---------------------------------------------------------------------------

    --- `known` asks about **this action's own spell**, so it means something on `SPELL` only. Made
    --- macro text, the action has no id left to ask about, and `GetBindingInfoForAction` drops the
    --- condition off the binding. It stays in storage doing nothing, so **the screen shows a
    --- condition and the key always fires.**
    test("배웠을 때만 조건이 걸린 액션은 못 바꾼다", function()
        installWorld();
        check(not Can({ type = Constants.SPELL, value = 774, conditions = { known = true } }),
            "살릴 수 없는 조건을 들고도 변환이 선다");
        check(Can({ type = Constants.SPELL, value = 774 }),
            "조건이 없는데 변환이 안 선다");
    end);

    --- **이름을 들었어도 못 바꾼다** (2026-09-12, 소유자). 물음 자체는 본문이 되어도 서지만,
    --- 주문이 아닌 액션에 `known`을 세울 자리가 UI에 없어서 저장 쪽이 그 값을 안 들고 간다
    --- (`Profile.lua`의 청소, `making-known-a-spell-name.md`). 변환을 세워 주면 조건이
    --- 조용히 사라지는 것이 된다.
    test("이름을 든 배웠을 때만 조건도 변환을 막는다", function()
        installWorld();
        check(not Can({ type = Constants.SPELL, value = 774, conditions = { known = "Regrowth" } }),
            "살릴 수 없는 조건을 들고도 변환이 선다");
    end);

    --- **A conversion never touches a condition** (2026-10-23, owner). `"@"` is the unit the press passes
    --- on, whether the body uses it (`[@@]`) or names another unit is the body's business, and moving or
    --- dropping a condition changes the action's band and scrambles the order of its key group. Every
    --- shape the old rule moved or folded is here: the unit the body names, a row already under that
    --- unit, a switched-off `"@"`, `none`, and the pointed-frame rows.
    test("a conversion leaves every condition as it was", function()
        installWorld();
        local HELP, HARM = Constants.REACTION_HELP, Constants.REACTION_HARM;
        local cases = {
            { unit = "focus", units = { ["@"] = { reaction = HARM } } },
            { unit = "focus", units = { ["@"] = { reaction = HARM }, focus = { dead = false } } },
            { unit = "focus", units = { ["@"] = { disabled = true, reaction = HELP }, focus = { reaction = HARM } } },
            { unit = "none", units = { ["@"] = { reaction = HARM } } },
            { unit = "none", units = { ["@"] = { reaction = HARM }, unitframe = {} } },
            { units = { ["@"] = { reaction = HARM } } },
            { unit = "unitframe", units = { ["@"] = { frameTypes = Constants.FRAMETYPE_PLAYER + Constants.FRAMETYPE_GROUP },
                unitframe = { frameTypes = Constants.FRAMETYPE_GROUP + Constants.FRAMETYPE_BOSS } } },
        };
        for i = 1, #cases do
            local conditions = { units = cases[i].units, combat = true };
            local stored = Store({ { type = Constants.SPELL, value = 774, unit = cases[i].unit, key = "F1", seq = 1,
                conditions = Copy(conditions) } });
            local action = stored[1];
            -- What the profile holds, which the load has put in its stored shape.
            local held = Copy(action.conditions);
            check(held.combat == true and held.units, i .. ": the profile did not keep the conditions");
            check(Can(action), i .. ": the conversion is not offered");
            check(Convert(action), i .. ": the conversion was refused");
            check(action.type == Constants.MACROTEXT, i .. ": the type is " .. tostring(action.type));
            check(Same(action.conditions, held), i .. ": the conditions moved");
        end
    end);

    --- The body is basic: a mount the journal names no spell for is summoned by id, and the line that
    --- carries `autoUnshift` into a button's body (`GetMountMacroText`) is not written into one the
    --- reader will own. The action keeps the setting as a field.
    test("a converted mount body carries no cancelform line, whatever autoUnshift says", function()
        installWorld();
        local action = { type = Constants.MOUNT, value = 0, casting = { autoUnshift = true } };
        local entry = Entry(action);
        check(entry, "the conversion was refused");
        check(entry.value:find("C_MountJournal.SummonByID(0)", 1, true), "the body is " .. tostring(entry.value));
        check(entry.value:find(SLASH_CANCELFORM1, 1, true) == nil, "the body carries a cancelform line");
        check(DebindPrivate.GetMountMacroText(0, true):find(SLASH_CANCELFORM1, 1, true) ~= nil,
            "the shim has no druid to carry the line, so this case measures nothing");
    end);

    --- The entry is read off the action and the action is left as it is: the write is the caller's.
    test("the entry leaves the action it was made of untouched", function()
        installWorld();
        local action = { type = Constants.SPELL, value = 774, unit = "focus", pinnedSpell = 774,
            conditions = { units = { ["@"] = { reaction = Constants.REACTION_HARM } } } };
        local before = Copy(action);
        check(Entry(action), "the conversion was refused");
        check(Same(action, before), "the action changed");
    end);

    --- The write puts the key group in order again once: a gap in the numbers under the
    --- converted action is closed by it.
    test("converting numbers the key group again", function()
        installWorld();
        local stored = Store({
            { type = Constants.SPELL, value = 774, key = "F1", seq = 1 },
            { type = Constants.SPELL, value = 774, key = "F1", seq = 2 },
            { type = Constants.SPELL, value = 774, key = "F1", seq = 3 },
        });
        stored[2].seq = 40;
        check(Convert(stored[1]), "the conversion was refused");
        local seqs = {};
        for i = 1, 3 do
            seqs[i] = stored[i].seq;
        end
        table.sort(seqs);
        check(seqs[1] == 1 and seqs[2] == 2 and seqs[3] == 3, "the numbers are " .. table.concat(seqs, ","));
    end);

    -- **What only a spell reads goes with the spell.** The body already carries the held rank and
    -- the name as it resolved; left on the custom macro, the two are fields nothing reads that
    -- still go out in an export.
    test("a converted spell keeps no held rank", function()
        installWorld();
        local stored = Store({ { type = Constants.SPELL, value = 774, pinnedSpell = 774, key = "F1", seq = 1 } });
        check(Convert(stored[1]), "the pinned spell was refused");
        check(stored[1].pinnedSpell == nil, "pinnedSpell: " .. tostring(stored[1].pinnedSpell));
    end);

    test("a converted spell name keeps no resolved id", function()
        installWorld();
        local stored = Store({ { type = Constants.SPELL, value = "Rejuvenation", resolvedSpellID = 774, key = "F1", seq = 1 } });
        check(Convert(stored[1]), "the named spell was refused");
        check(stored[1].resolvedSpellID == nil, "resolvedSpellID: " .. tostring(stored[1].resolvedSpellID));
    end);

    return T;
end
