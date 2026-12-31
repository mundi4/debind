-- Renaming and deleting a switch. No WoW client needed.
--
-- **A rename is not a rename, it is five rewrites.** The definition moving is the part that is
-- obvious and the part that is safe; a switch's name is written down in four other kinds of place,
-- and every one of them fails **silently** when it is missed:
--
--   * a condition key. The condition stops matching anything, and the action goes on being drawn
--     with a condition on it
--   * an on/off/toggle target. The key sets a name nothing defines
--   * a macro body. The clause bakes to `known:0` and that binding stops firing
--   * another switch's expression. The switch computed from it is false from then on
--
-- Plus the value each character remembers, which is keyed by name too. No mark appears for the
-- first, the last, or the values.
--
-- **The layers here are wider than the ones on screen on purpose.** A definition is account-wide,
-- so the walk has to reach another class and another character; a rename that only fixed the
-- current character would look right on the screen that ordered it.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local MODES = Constants.SWITCH_MODES;
    -- For `drainTimers`: the mirror the restricted side's report goes through is a `C_Timer.After(0)`
    -- callback, and the harness queues those rather than running them where they were asked for.
    local frames = require("wow_frames");

    DebindPrivate.log = function() end;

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

    local ALT = "Player-1234-0000BEEF";
    -- The shim's own character, and the one `InitWith` puts back. Overrides are filed under an
    -- absolute key, so a test that leaves somebody else logged in hands the next one a profile it
    -- reads under a different name (`GetSwitchLayerKey`).
    local ME = "Player-1-TESTGUID";

    --- A profile already at the current version, so nothing migrates and what is read back is what
    --- the rename wrote. Every reference kind is in here exactly once, and each one sits in a
    --- different layer so a walk that reaches only some of them cannot pass.
    local function Profile()
        return {
            dbver = Constants.DB_VERSION,
            layers = {
                account = {
                    GENERAL = {
                        [0] = {
                            { type = Constants.SPELL, value = 1, key = "F1", seq = 1,
                                conditions = { ["$state1"] = true } },
                            -- The `$state1` after the group is chat text. It is here because a
                            -- rename that reaches it has stopped being a rename of a reference and
                            -- started being a search and replace over what the user typed.
                            { type = Constants.MACROTEXT, key = "F2", seq = 1,
                                value = "/cast [$state1,no$state2] Foo\n/say $state1 is on" },
                            { type = Constants.SETSWITCH_TOGGLE, value = "$state1", key = "F3",
                                seq = 1 },
                        },
                    },
                    -- **This character's class, and the shim's character is a druid on spec 1.**
                    -- Two layers, and the second one is the one that makes the three counts
                    -- differ: an action in specialization 2 is stored, is this character's, and
                    -- is not live.
                    DRUID = {
                        [0] = {
                            { type = Constants.SPELL, value = 2, key = "F4", seq = 1,
                                conditions = { ["$state1"] = false } },
                        },
                        [2] = {
                            { type = Constants.SPELL, value = 4, key = "F7", seq = 1,
                                conditions = { ["$state1"] = true } },
                        },
                    },
                },
                [ALT] = {
                    PRIEST = {
                        [0] = {
                            { type = Constants.SETSWITCH_ON, value = "$state1", key = "F5",
                                seq = 1 },
                        },
                    },
                },
            },
            characters = {
                [ALT] = { class = "PRIEST" },
            },
            states = {
                [ALT] = {
                    switches = { ["$state1"] = true },
                },
            },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {
                ["$state1"] = { mode = MODES.MANUAL },
                -- One switch computed from another. This is the reference the design calls the
                -- easy one to forget, and the only one that is not inside an action at all.
                ["$state2"] = { mode = MODES.EXPR, expr = "[$state1] [combat]" },
            } } } },
        };
    end

    --- The stored definitions, the root rows.
    local function Defs(db)
        return db.switches.account.GENERAL[0];
    end

    --- Which specialization the world is in. The shim answers 1; a test that changes it is
    --- standing where the game's specialization change stands, and `InitWith` puts it back.
    local function SetSpec(spec)
        _G.C_SpecializationInfo.GetSpecialization = function() return spec; end
    end

    --- Loads a profile, **as somebody**. Both the character and the specialization are set here
    --- rather than left to each test, so a test that logs in as an alt or changes specialization
    --- cannot leak that into the next one: which override wins depends on both.
    local function InitWith(db, guid)
        _G.DebounceVars = nil;
        _G.DebounceVarsPerChar = nil;
        _G.UnitGUID = function() return guid or ME; end
        SetSpec(1);
        _G.DebindVars = db;
        DebindPrivate.InitDB();
        return _G.DebindVars;
    end

    --- The keys the two overridable scopes are filed under, for whoever is logged in now. Asked
    --- through the addon rather than spelled out, because what a test must not do is write down a
    --- second answer to "what is this layer called" and then agree with itself.
    local function CharKey(spec)
        return DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(spec, true));
    end

    local function ClassKey(spec)
        return DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(spec, false));
    end

    local function General(db)
        return db.layers.account.GENERAL[0];
    end

    ---------------------------------------------------------------------------
    -- A stored table of a shape no build writes
    ---------------------------------------------------------------------------

    -- One damaged value of another character's raised out of the load, and the addon never started for the
    -- account. Each goes in on its own, and what stands beside it has to come through.
    test("a load takes out what is no table or stands under no key we write, and leaves the rest", function()
        local DAMAGE = {
            ["switches"] = function(db) db.switches = 5; end,
            ["an owner"] = function(db) db.switches[ALT] = 5; end,
            ["an owner's key"] = function(db) db.switches[7] = { PRIEST = {} }; end,
            ["a class"] = function(db) db.switches[ALT] = { PRIEST = 5 }; end,
            ["a class's key"] = function(db) db.switches[ALT] = { [7] = { [0] = {} } }; end,
            ["this character's class"] = function(db) db.switches[ME] = { DRUID = "x" }; end,
            ["this character's waiting class"] = function(db) db.switches[ME] = { ["*"] = 5 }; end,
            ["a cell"] = function(db) db.switches[ALT] = { PRIEST = { [0] = 5 } }; end,
            ["a cell's key"] = function(db) db.switches[ALT] = { PRIEST = { one = {} } }; end,
            ["the root's class"] = function(db) db.switches.account.GENERAL = 5; end,
            ["the root"] = function(db) db.switches.account.GENERAL[0] = 5; end,
            ["a row"] = function(db) db.switches[ALT] = { PRIEST = { [0] = { ["$state1"] = 5 } } }; end,
            ["a row's name"] = function(db) db.switches[ALT] = { PRIEST = { [0] = { [3] = {} } } }; end,
            ["a root row"] = function(db) Defs(db)["$broken"] = true; end,
            ["a root row's name"] = function(db) Defs(db).broken = { mode = MODES.MANUAL }; end,
            ["an expression"] = function(db) Defs(db)["$state1"] = { mode = MODES.EXPR, expr = {} }; end,
            ["an answer"] = function(db) Defs(db)["$state1"] = { mode = true }; end,
            ["an override's answer"] = function(db) db.switches[ME] = { DRUID = { [0] = { ["$state1"] = { mode = {} } } } }; end,
            ["a starting value"] = function(db) Defs(db)["$state1"] = { mode = MODES.MANUAL, resetValue = {} }; end,
            ["states"] = function(db) db.states = 5; end,
            ["a state"] = function(db) db.states["Player-1-0BAD"] = 5; end,
            ["this character's state"] = function(db) db.states[ME] = 5; end,
            ["a state's switches"] = function(db) db.states["Player-1-0BAD"] = { switches = 5 }; end,
            ["this character's switches"] = function(db) db.states[ME] = { switches = 5, CustomTargets = 5 }; end,
            ["pendingActions"] = function(db) db.pendingActions = 5; end,
            ["a share"] = function(db) db.pendingActions = { [ALT] = 5 }; end,
            ["a share's account"] = function(db) db.pendingActions = { [ALT] = { account = 5 } }; end,
            ["a share's class"] = function(db) db.pendingActions = { [ALT] = { account = { PRIEST = 5 } } }; end,
            ["a share's list"] = function(db) db.pendingActions = { [ALT] = { character = { [0] = 5 } } }; end,
            ["a pending action"] = function(db) db.pendingActions = { [ALT] = { character = { [0] = ctx.HandMade({ 5 }) } } }; end,
            ["another character's action"] = function(db) db.layers[ALT].PRIEST[1] = ctx.HandMade({ 5 }); end,
        };
        local wrong = {};
        for what, damage in pairs(DAMAGE) do
            local db = Profile();
            damage(db);
            -- What the rename goes over has to be there whatever the damage took.
            local ok, err = pcall(function()
                db = InitWith(db);
                if (not Defs(db)["$state1"]) then
                    DebindPrivate.CreateSwitch("$state1");
                end
                check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
                check(type(DebindPrivate.GetSwitchValue("$state1")) == "boolean", "the switch is neither on nor off");
                DebindPrivate.CollectSwitchUsage();
                check(DebindPrivate.RenameSwitch("$state1", "$burst"), "the rename was refused");
                DebindPrivate.DeleteSwitch("$state2");
                DebindPrivate.CleanUpDB();
                check(db.layers[ALT].PRIEST[0][1].value == "$burst", "the alt's action was not reached");
                check(General(db)[1].conditions["$burst"] == true, "the condition was not reached");
                check(what == "states" or db.states[ALT].switches["$burst"] == true, "the alt's value was not reached");
            end);
            if (not ok) then
                wrong[#wrong + 1] = what .. ": " .. tostring(err);
            end
        end
        check(#wrong == 0, table.concat(wrong, "\n     "));
    end);

    ---------------------------------------------------------------------------
    -- Renaming
    ---------------------------------------------------------------------------

    test("이름을 바꾸면 정의가 새 이름으로만 열린다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.RenameSwitch("$state1", "$burst"), "개명이 거절됐다");
        check(Defs(db)["$burst"] ~= nil, "정의가 새 이름 아래 없다");
        check(Defs(db)["$state1"] == nil, "옛 이름이 남았다 - 스위치가 둘로 보인다");
        check(DebindPrivate.ResolveSwitchDefinition("$burst") ~= nil,
            "살아 있는 표가 새 이름을 모른다");
    end);

    -- A caller that moves a pick to the new name takes it from this answer: the case is folded here, and
    -- a name in the typed spelling is one nothing defines.
    test("a rename that took answers true and the name it filed the switch under", function()
        InitWith(Profile());
        local ok, name = DebindPrivate.RenameSwitch("$state1", "$Burst");
        check(ok == true and name == "$burst", "answered " .. tostring(ok) .. ", " .. tostring(name));
        check(DebindPrivate.ResolveSwitchDefinition(name) ~= nil, "the name answered is not one the switch stands under");
        -- Only the case changing is no move, and the answer still names what the switch is called.
        local again, same = DebindPrivate.RenameSwitch("$burst", "$BURST");
        check(again == true and same == "$burst", "a rename to the same name answered " .. tostring(again) .. ", " .. tostring(same));
    end);

    test("a rename that was refused answers false and the reason, and no name", function()
        InitWith(Profile());
        DebindPrivate.CreateSwitch("$taken");
        local cases = {
            { "$state1", "$taken", "SWITCH_NAME_ERROR_TAKEN" },
            { "$state1", "$no spaces", "SWITCH_NAME_ERROR_INVALID" },
            { "$nothere", "$free", "SWITCH_RENAME_ERROR_GONE" },
        };
        for _, case in ipairs(cases) do
            local ok, why, extra = DebindPrivate.RenameSwitch(case[1], case[2]);
            check(ok == false and why == case[3] and extra == nil, case[3] .. ": answered " .. tostring(ok) .. ", " .. tostring(why));
        end
    end);

    test("조건 키가 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.RenameSwitch("$state1", "$burst");
        local action = General(db)[1];
        check(action.conditions["$burst"] == true,
            "조건이 안 따라왔다 - 그 조건은 이제 아무것도 안 맞춘다");
        check(action.conditions["$state1"] == nil, "옛 조건이 남았다");
    end);

    -- 화면에 없는 레이어. 여기가 안 따라오면 사제 화면에서 바꾼 이름이 드루이드 조건을
    -- 조용히 끊는다.
    test("다른 직업·다른 캐릭터의 레이어까지 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.RenameSwitch("$state1", "$burst");
        local druid = db.layers.account.DRUID[0][1];
        check(druid.conditions["$burst"] == false,
            "다른 직업 레이어의 조건이 안 따라왔다");
        check(druid.conditions["$state1"] == nil, "옛 조건이 남았다");
        -- 지금 안 도는 전문화의 레이어. 여기가 빠지면 전문화를 바꾼 날에야 끊긴 것이 보인다.
        check(db.layers.account.DRUID[2][1].conditions["$burst"] == true,
            "지금 안 도는 전문화 레이어의 조건이 안 따라왔다");
        local alt = db.layers[ALT].PRIEST[0][1];
        check(alt.value == "$burst", "다른 캐릭터의 켜기 액션이 안 따라왔다");
    end);

    -- **This character's layers may not be attached to the account table yet.** They are attached
    -- once they hold something (lazy creation, `CleanUpDB`), so an action just made on a character
    -- layer is nowhere in `db.layers` and only in `db.charLayers`. A walk that skips it leaves out
    -- **the very action on screen** from the rename.
    test("아직 계정 표에 안 붙은 이 캐릭터의 레이어까지 따라온다", function()
        local db = InitWith(Profile());
        local charLayers = DebindPrivate.db.charLayers;
        for _, classes in pairs(db.layers) do
            check(classes ~= charLayers, "전제가 깨졌다 - 레이어가 이미 계정 표에 붙어 있다");
        end
        charLayers[Constants.PLAYER_CLASS][0] = {
            { type = Constants.SPELL, value = 3, key = "F6", seq = 1,
                conditions = { ["$state1"] = true } },
        };

        DebindPrivate.RenameSwitch("$state1", "$burst");

        local action = charLayers[Constants.PLAYER_CLASS][0][1];
        check(action.conditions["$burst"] == true,
            "안 붙은 항목의 조건이 안 따라왔다 - 지금 보고 있는 액션이 조용히 끊긴다");
        check(action.conditions["$state1"] == nil, "옛 조건이 남았다");
    end);

    test("켜기·끄기·전환의 대상이 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(General(db)[3].value == "$burst",
            "전환 액션이 옛 이름을 가리킨다 - 눌러도 아무 일이 없다");
    end);

    test("매크로 본문의 조건절만 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.RenameSwitch("$state1", "$burst");
        local body = General(db)[2].value;
        check(body:find("[$burst,no$state2]", 1, true),
            "본문 조건이 안 따라왔다: " .. body);
        check(not body:find("[$state1", 1, true), "본문에 옛 이름이 남았다: " .. body);
        check(body:find("/say $state1 is on", 1, true),
            "조건절 밖의 글자까지 바꿨다 - 사용자가 친 문장이다: " .. body);
    end);

    --- A body holds a switch name in one more place than a conditional, and **it is one we write**:
    --- [Convert to macro text] opens an on/off/toggle action out into `/click DebindSwitch
    --- $name-mode` (`MacroTextEntryOf`), so this shape is already in users' profiles.
    local function ClickBody(body)
        local db = Profile();
        table.insert(db.layers.account.GENERAL[0],
            { type = Constants.MACROTEXT, key = "F8", seq = 1, value = body });
        return InitWith(db);
    end

    test("[매크로로 바꾸기]가 낸 본문의 대상이 따라온다", function()
        local db = ClickBody("/cast Foo\n/click DebindSwitch $state1-toggle");
        DebindPrivate.RenameSwitch("$state1", "$burst");
        local body = General(db)[4].value;
        check(body == "/cast Foo\n/click DebindSwitch $burst-toggle",
            "본문이 옛 이름을 누른다 - 눌러도 아무 일이 없다: " .. body);
    end);

    --- **The body clicks the frame by name, and the two names are written in two files**
    --- (`SWITCH_CLICK_TARGET` in `MacroText.lua`, the frame in `Switches.lua`). One moved without the
    --- other is a body clicking nothing, silently. The name itself is asked too: it is what a user
    --- types into a macro (owner, `reshaping-stored-layers.md` §4 1-2).
    test("a converted switch action clicks the switch frame by its name", function()
        InitWith(Profile());
        local entry = DebindPrivate.MacroTextEntryOf({ type = Constants.SETSWITCH_ON, value = "$state1", key = "F9", seq = 1 });
        check(entry, "the conversion refused");
        local frameName = DebindPrivate.SwitchesUpdaterFrame:GetName();
        check(frameName == "DebindSwitch", "the frame is named " .. tostring(frameName));
        check(entry.type == Constants.MACROTEXT and entry.value == "/click DebindSwitch $state1-on",
            "the body is " .. tostring(entry.value));
    end);

    -- A number is shorthand for a name (`_onclick` in `Switches.lua`). `/click DebindSwitch 1`
    -- presses `$state1`, and a rename that does not follow it presses a name that is gone.
    test("본문의 번호 줄임말도 따라온다", function()
        local db = ClickBody("/click DebindSwitch 1-on");
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(General(db)[4].value == "/click DebindSwitch $burst-on",
            "번호가 안 따라왔다: " .. General(db)[4].value);
    end);

    -- 반대쪽. 같은 줄에 있어도 다른 스위치를 누르는 것은 안 건드린다.
    test("남의 이름을 누르는 줄은 안 건드린다", function()
        local db = ClickBody("/click DebindSwitch $state2-off");
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(General(db)[4].value == "/click DebindSwitch $state2-off",
            "남의 이름까지 바꿨다: " .. General(db)[4].value);
    end);

    test("다른 스위치의 계산식이 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(Defs(db)["$state2"].expr == "[$burst] [combat]",
            "계산식이 " .. tostring(Defs(db)["$state2"].expr) .. "로 남았다");
    end);

    -- 참조는 아니지만 이름으로 앉아 있는 다섯 번째 자리. 안 옮기면 "기억하기" 스위치가
    -- 개명 다음 로그인에 저 혼자 꺼진 채로 올라온다.
    test("캐릭터가 기억하는 값이 따라온다", function()
        local db = InitWith(Profile());
        DebindPrivate.db.charState.switches["$state1"] = true;
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(db.states[ALT].switches["$burst"] == true,
            "다른 캐릭터의 기억한 값이 안 따라왔다");
        check(db.states[ALT].switches["$state1"] == nil, "옛 이름이 남았다");
        check(DebindPrivate.db.charState.switches["$burst"] == true,
            "이 캐릭터의 기억한 값이 안 따라왔다");
    end);

    -- 켜둔 스위치의 이름을 바꾸는 것은 그 스위치를 끄는 일이 아니다. 표를 다시 지으면
    -- `resetValue`에서 값을 다시 계산해서, 지금 켜져 있는 것이 개명 부작용으로 꺼진다.
    test("켜져 있는 값은 개명에 안 흔들린다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state1", true);
        DebindPrivate.RenameSwitch("$state1", "$burst");
        check(DebindPrivate.GetSwitchValue("$burst") == true,
            "개명이 켜져 있던 스위치를 껐다");
    end);

    -- 위 케이스의 나머지 절반. 개명은 값을 안 건드리지만 **그 뒤에 오는 리빌드**가 건드릴 수
    -- 있다: 마지막으로 무엇을 걸었는지는 이름으로 기억되므로(`ApplySwitchResets`), 새 이름에
    -- 기억이 없으면 첫 리빌드가 그 답을 처음부터 다시 건다. 개명은 스위치를 누르는 방법이
    -- 아니다.
    test("개명 뒤의 리빌드도 켜져 있던 값을 안 끈다", function()
        InitWith(Profile());
        DebindPrivate.Switches["$state1"].resetValue = false;
        DebindPrivate.ApplySwitchResets();
        DebindPrivate.SetSwitchValue("$state1", true);

        DebindPrivate.RenameSwitch("$state1", "$burst");
        DebindPrivate.ApplySwitchResets();

        check(DebindPrivate.GetSwitchValue("$burst") == true,
            "개명 다음 리빌드가 켜져 있던 스위치를 껐다");
    end);

    ---------------------------------------------------------------------------
    -- 값을 바꾸는 자리
    --
    -- **값과 기억은 한 번의 쓰기다.** "두던 대로"인 스위치가 기억하는 것은 캐릭터 쪽에
    -- 앉아 있어서, 정의에만 쓰면 이번 세션은 멀쩡하고 다음 로드에 조용히 되돌아간다.
    ---------------------------------------------------------------------------

    test("두던 대로인 스위치는 캐릭터가 값을 기억한다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state1", true);
        check(DebindPrivate.GetSwitchValue("$state1") == true, "값이 안 켜졌다");
        check(DebindPrivate.db.charState.switches["$state1"] == true,
            "기억을 안 남겼다 - 다음 로드에 도로 꺼진다");
    end);

    -- **A different door.** The one above is the insecure side changing the value; this one is the
    -- restricted environment reporting a value that changed (`OnSwitchChanged`). A key pressed to
    -- turn a switch arrives this way, so if this wrote to the definition, "remember" would again
    -- mean **remembering what the character who logged out last left**.
    --
    -- **The mirror arrives after `C_Timer.After(0)`** (`SwitchesChangedCallback`). The harness
    -- holds timers until `drainTimers` runs them, so that one line stands in for the game's next
    -- frame.
    test("제한 환경의 되보고도 값을 캐릭터에 쓴다", function()
        InitWith(Profile());
        local options = DebindPrivate.Switches["$state1"];
        check(DebindPrivate.GetSwitchValue("$state1") ~= true, "전제가 깨졌다 - 시작부터 켜져 있다");

        DebindPrivate.OnSwitchChanged("$state1", true);
        check(frames.drainTimers() > 0, "미러가 아예 예약되지 않았다");

        check(DebindPrivate.db.charState.switches["$state1"] == true,
            "이 캐릭터에 안 쓰였다");
        -- 정의는 계정 전체가 나눠 쓴다. 여기에 값이 남으면 다음 캐릭터가 그걸 물려받는다.
        check(options.savedValue == nil, "정의에도 값이 남았다");
        check(DebindPrivate.GetSwitchValue("$state1") == true, "창이 읽는 값이 안 따라왔다");
    end);

    -- **기억은 사람이 손으로 둔 값이다.** 계산식이 낸 값이 여기 앉으면, 그 값이 "두던 대로"인
    -- 다른 전문화가 돌려받는 값이 되고 로그인 때 복원되는 값이 된다. 한 전문화의 식이 다른
    -- 전문화의 기억을 말없이 고쳐 쓰는 것이다.
    test("계산식 스위치의 값은 캐릭터 기억에 안 앉는다", function()
        InitWith(Profile());
        check(DebindPrivate.db.charState.switches["$state2"] == nil, "전제가 깨졌다 - 기억이 이미 있다");

        DebindPrivate.OnSwitchChanged("$state2", true);
        check(frames.drainTimers() > 0, "미러가 아예 예약되지 않았다");

        check(DebindPrivate.db.charState.switches["$state2"] == nil,
            "계산식이 낸 값이 기억에 앉았다");
        -- 창이 읽는 값은 따라와야 한다. 둘이 한 번의 쓰기라서 같이 막히면 이 검사가 잡는다.
        check(DebindPrivate.GetSwitchValue("$state2") == true, "정의의 값이 안 따라왔다");
    end);

    ---------------------------------------------------------------------------
    -- 바뀔 때 적는 줄
    --
    -- **되보고는 사람이 넘긴 것과 우리가 밀어 넣은 것 둘 다 싣고 온다.** 리빌드는 저장된 값을
    -- 제한 환경으로 밀어 넣고(`BuildSwitchesSnippet`), 그쪽은 그 값을 그대로 되보고한다. 로그인
    -- 한 번에 스위치 수만큼 줄이 뜨는 것이 그 보고를 사람으로 읽었을 때의 모습이다.
    ---------------------------------------------------------------------------

    --- 이 블록이 적은 줄을 모은다.
    local function CaptureMessages(fn)
        local said = {};
        local real = DebindPrivate.DisplayMessage;
        DebindPrivate.DisplayMessage = function(text) said[#said + 1] = text; end
        local ok, err = pcall(fn);
        DebindPrivate.DisplayMessage = real;
        if (not ok) then
            error(err, 0);
        end
        return said;
    end

    test("우리가 밀어 넣은 값이 되돌아온 것은 안 적는다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state1", true);

        local said = CaptureMessages(function()
            DebindPrivate.OnSwitchChanged("$state1", true);
            frames.drainTimers();
        end);

        check(#said == 0, "리셋의 메아리를 사람이 넘긴 것으로 읽고 " .. #said .. "줄 적었다");
    end);

    test("사람이 넘긴 수동 스위치는 적는다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state1", false);

        local said = CaptureMessages(function()
            DebindPrivate.OnSwitchChanged("$state1", true);
            frames.drainTimers();
        end);

        -- 줄 수만 본다. 헤드리스의 `L`은 키를 그대로 돌려주므로 서식이 채워지지 않아, 적힌
        -- 내용을 물으면 문자열 표가 로드되는지를 묻는 것이 된다.
        check(#said == 1, "한 줄이 아니라 " .. #said .. "줄 적었다");
    end);

    test("계산식 스위치는 값이 움직여도 안 적는다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state2", false);

        local said = CaptureMessages(function()
            DebindPrivate.OnSwitchChanged("$state2", true);
            frames.drainTimers();
        end);

        check(#said == 0, "계산식 스위치가 " .. #said .. "줄 적었다");
    end);

    ---------------------------------------------------------------------------
    -- 거절하는 자리
    --
    -- **거절은 아무것도 안 바꾸고 거절해야 한다.** 절반만 옮긴 개명은 이름 하나가 두 군데를
    -- 가리키는 상태라, 사용자가 볼 수 있는 어떤 화면도 그 상태를 설명하지 못한다.
    ---------------------------------------------------------------------------

    test("매크로에 못 쓰는 이름은 거절한다", function()
        local db = InitWith(Profile());
        for _, bad in ipairs({ "burst", "$", "$bur st", "$버스트", "$burst!", "" }) do
            local ok, reason = DebindPrivate.RenameSwitch("$state1", bad);
            check(not ok, "매크로에 칠 수 없는 이름 " .. bad .. "을 받았다");
            check(reason == "SWITCH_NAME_ERROR_INVALID", "이유가 " .. tostring(reason));
        end
        check(Defs(db)["$state1"] ~= nil, "거절해놓고 정의를 옮겼다");
        check(General(db)[1].conditions["$state1"] == true, "거절해놓고 조건을 옮겼다");
    end);

    test("이미 있는 이름은 거절한다", function()
        local db = InitWith(Profile());
        local ok, reason = DebindPrivate.RenameSwitch("$state1", "$state2");
        check(not ok, "두 스위치가 한 이름을 갖게 뒀다");
        check(reason == "SWITCH_NAME_ERROR_TAKEN", "이유가 " .. tostring(reason));
        check(Defs(db)["$state2"].mode == MODES.EXPR, "남의 정의를 덮어썼다");
        check(General(db)[3].value == "$state1", "거절해놓고 액션을 옮겼다");
    end);

    test("없는 스위치는 거절한다", function()
        InitWith(Profile());
        local ok, reason = DebindPrivate.RenameSwitch("$nosuch", "$burst");
        check(not ok, "없는 것을 개명했다");
        check(reason == "SWITCH_RENAME_ERROR_GONE", "이유가 " .. tostring(reason));
    end);

    ---------------------------------------------------------------------------
    -- Deleting
    --
    -- **References are left where they are.** An action pointing at a name with no definition is
    -- marked (`BINDING_ISSUE_UNDEFINED_SWITCH`), and the marked ones are the list of places the user goes to fix.
    -- Deleting the references here too would leave nothing on screen of what the user lost.
    ---------------------------------------------------------------------------

    test("지워도 참조는 그 자리에 남는다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.DeleteSwitch("$state1"), "지우기가 거절됐다");
        check(Defs(db)["$state1"] == nil, "정의가 안 지워졌다");
        check(General(db)[1].conditions["$state1"] == true, "조건까지 지웠다");
        check(General(db)[3].value == "$state1", "액션의 대상까지 지웠다");
    end);

    test("지운 스위치를 가리키는 액션은 표시가 붙는다", function()
        InitWith(Profile());
        DebindPrivate.DeleteSwitch("$state1");
        check(DebindPrivate.GetBindingIssue({ type = Constants.SETSWITCH_TOGGLE, value = "$state1",
                key = "F3" }) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH,
            "지운 이름을 가리키는 액션이 멀쩡한 줄로 남는다");
    end);

    -- **The fifth reference has to say the same.** Another switch's expression is not an action, so
    -- `GetBindingIssue` cannot see it and the count of actions cannot count it
    -- (`CountSwitchReferences` walks actions only). After a delete `$state2` bakes as `known:0` and is
    -- false for good while the expression looks right on screen. This one door is what marks that
    -- place; without a mark, "references stay and what is left is marked" does not hold.
    test("지운 스위치를 계산식으로 부르는 스위치도 표시가 붙는다", function()
        InitWith(Profile());
        local answerExpr = select(3, DebindPrivate.ResolveSwitchAnswer("$state2"));
        check(DebindPrivate.GetUndefinedSwitchInExpr(answerExpr, "$state2") == nil,
            "전제가 깨졌다 - 지우기 전부터 표시가 붙어 있다");

        DebindPrivate.DeleteSwitch("$state1");
        answerExpr = select(3, DebindPrivate.ResolveSwitchAnswer("$state2"));
        check(DebindPrivate.GetUndefinedSwitchInExpr(answerExpr, "$state2") == "$state1",
            "지운 이름을 계산식으로 부르는 스위치가 멀쩡한 줄로 남는다");
    end);

    -- The same action written out with [Convert to macro text] has to say the same. Otherwise one
    -- conversion turns a marked row into a clean one, and the place that says the key does nothing
    -- is gone.
    test("지운 스위치를 누르는 본문도 표시가 붙는다", function()
        ClickBody("/click DebindSwitch $state1-toggle");
        DebindPrivate.DeleteSwitch("$state1");
        check(DebindPrivate.GetBindingIssue(General(DebindPrivate.db.global)[4])
                == Constants.BINDING_ISSUE_UNDEFINED_SWITCH,
            "지운 이름을 누르는 본문이 멀쩡한 줄로 남는다");
    end);

    -- 값은 이 스위치의 것이라 같이 간다. 남겨두면 같은 이름을 다음에 쓰는 스위치가 남의 값을
    -- 물려받는다.
    test("지우면 기억한 값도 간다", function()
        local db = InitWith(Profile());
        DebindPrivate.db.charState.switches["$state1"] = true;
        DebindPrivate.DeleteSwitch("$state1");
        check(db.states[ALT].switches["$state1"] == nil, "다른 캐릭터의 값이 남았다");
        check(DebindPrivate.db.charState.switches["$state1"] == nil, "이 캐릭터의 값이 남았다");
    end);

    ---------------------------------------------------------------------------
    -- 몇 개가 걸려 있나
    --
    -- 지울 때 묻는 문장이 드는 숫자다. 정의는 계정 것인데 목록은 지금 캐릭터가 닿는 레이어만
    -- 보여주므로, **그 한 줄이 그 비대칭을 덮는 유일한 자리다**.
    ---------------------------------------------------------------------------

    test("걸린 액션 수는 세 종류를 다 센다", function()
        InitWith(Profile());
        -- 조건 하나(GENERAL) + 본문 하나 + 전환 하나 + 드루이드 공용 조건 하나 + 드루이드
        -- 2특성 조건 하나 + 다른 캐릭터의 켜기 하나.
        local account = DebindPrivate.CountSwitchReferences("$state1");
        check(account == 6, "센 것이 " .. account .. "개다");
        check(DebindPrivate.CountSwitchReferences("$state2") == 1,
            "본문의 부정형(`no$state2`)을 안 셌다");
        check(DebindPrivate.CountSwitchReferences("$nosuch") == 0, "없는 이름이 세어졌다");
    end);

    -- 지우기 문장이 드는 숫자다. 누르는 본문을 안 세면 "0개가 이 이름을 쓴다"고 물어놓고
    -- 지운 다음 키 하나가 죽는다.
    test("누르는 본문도 걸린 것으로 센다", function()
        ClickBody("/click DebindSwitch $state1-toggle");
        local account = DebindPrivate.CountSwitchReferences("$state1");
        check(account == 7, "센 것이 " .. account .. "개다");
    end);

    -- **세 거리가 서로 다른 답이라는 것이 이 함수의 존재 이유다.** 하나로 합치면 세 캐릭터가
    -- 기대는 스위치와 만들어놓고 안 쓰는 스위치가 같은 숫자로 보인다.
    --
    -- 이 프로필에서 셋은 이렇게 갈린다: 다른 캐릭터의 켜기 액션은 **계정에만** 있고,
    -- 드루이드 2특성 조건은 **이 캐릭터 것이지만 지금 안 도는** 레이어에 있다.
    test("세 거리가 각각 다른 것을 센다", function()
        InitWith(Profile());
        local account, character, live = DebindPrivate.CountSwitchReferences("$state1");
        check(account == 6, "계정 전체가 " .. account .. "개다");
        check(character == 5,
            "현재 캐릭터가 " .. character .. "개다 - 다른 캐릭터 것까지 셌거나 덜 셌다");
        check(live == 4,
            "현재 활성이 " .. live .. "개다 - 지금 안 도는 2특성 레이어까지 셌다");
    end);

    ---------------------------------------------------------------------------
    -- 한 번에 거두기
    --
    -- 스위치 탭이 목록을 지을 때 한 번 훑어서 모든 이름의 답을 얻는다
    -- (`reworking-the-switches-tab.md`). **자리를 세는 것이 아니라 자리를 든다.** 지우기 전에
    -- 손볼 목록이라 줄 하나가 갈 자리 하나여야 한다.
    ---------------------------------------------------------------------------

    --- 이름별 자리 수. `here`와 `exprs`는 배열, 나머지 둘은 키가 있는 표다.
    local function Sizes(entry)
        local classes, characters = 0, 0;
        for _ in pairs(entry and entry.classes or {}) do classes = classes + 1; end
        for _ in pairs(entry and entry.characters or {}) do characters = characters + 1; end
        return #(entry and entry.here or {}), #(entry and entry.exprs or {}), classes, characters;
    end

    test("한 번 훑어서 모든 이름의 자리를 든다", function()
        InitWith(Profile());
        local usage = DebindPrivate.CollectSwitchUsage();

        -- 이 캐릭터(드루이드, 1특성)가 여는 층: 전역 셋, 드루이드 공용 하나, 드루이드 2특성 하나.
        local here, exprs, classes, characters = Sizes(usage["$state1"]);
        check(here == 5, "여기 자리가 " .. here .. "개다");
        -- 캐릭터 줄은 다른 캐릭터의 켜기 액션 하나뿐이다. 이 캐릭터는 자기 층에 아무것도 안 적었다.
        -- 직업 줄은 드루이드 하나다. 여기서 열 수 있는 층이라고 해서 집계에서 빠지지 않는다.
        check(characters == 1, "캐릭터 줄이 " .. characters .. "개다");
        check(classes == 1, "직업 줄이 " .. classes .. "개다");
        -- `$state2`의 계산식이 `$state1`을 부른다. 뿌리 행이라 전역으로 선다.
        check(exprs == 1, "식 자리가 " .. exprs .. "개다");
        check(usage["$state1"].exprs[1].name == "$state2",
            "부르는 스위치가 " .. tostring(usage["$state1"].exprs[1].name) .. "다");
    end);

    -- 본문의 부정형만 부르는 쪽. 이름이 한 번도 안 불리는 스위치와 갈라져야 한다.
    test("아무도 안 부르는 이름은 아예 안 선다", function()
        InitWith(Profile());
        check(DebindPrivate.CreateSwitch("$nobody"), "만들기가 거절됐다");
        local usage = DebindPrivate.CollectSwitchUsage();
        check(usage["$nobody"] == nil, "안 불리는 이름에 자리가 생겼다");
        check(usage["$state2"] ~= nil, "본문이 부르는 이름이 빠졌다");
    end);

    -- 자기 식이 자기를 부르는 것은 갈 자리가 아니다. 스위치와 함께 사라진다.
    test("자기 자신을 부르는 식은 자리로 안 센다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchExpression("$state2", nil, "[$state2] [combat]");
        local usage = DebindPrivate.CollectSwitchUsage();
        local _, exprs = Sizes(usage["$state2"]);
        check(exprs == 0, "자기 참조가 " .. exprs .. "개로 세어졌다");
    end);

    -- 남의 직업 레이어에 든 식. 여기서는 그 행을 열 수 없으니 직업 이름으로 선다.
    test("남의 직업 오버라이드의 식은 직업으로 선다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state2", "PRIEST:2", MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$state2", "PRIEST:2", "[$state1]");

        local usage = DebindPrivate.CollectSwitchUsage();
        check(usage["$state1"].classes["PRIEST"].exprs == 1, "사제 자리가 안 섰다");
        local _, exprs = Sizes(usage["$state1"]);
        check(exprs == 1, "열 수 없는 행이 여기 자리로 세어졌다");
    end);

    -- **집계와 `here`는 같은 참조를 둘 다 든다.** 배타로 두면 전역에만 적힌 스위치가 "이 캐릭터
    -- 3"으로만 보이고, 슬쩍 보는 사람에게 이 캐릭터 것이라고 말한다 (2026-09-21, 소유자).
    test("전역에 적힌 것은 전역으로 세어지고 여기 자리로도 선다", function()
        InitWith(Profile());
        local entry = DebindPrivate.CollectSwitchUsage()["$state1"];
        check(entry.general.actions == 3, "전역 액션이 " .. entry.general.actions .. "개다");
        check(entry.classes["DRUID"].actions == 2,
            "내 직업 액션이 " .. entry.classes["DRUID"].actions .. "개다");
        check(#entry.here == 5, "같은 참조가 여기 자리에서 빠졌다");
    end);

    -- 액션과 계산식은 화면에서 다른 묶음이라, 한 숫자로 합치면 그 줄을 눌러 봐야 어느 쪽인지
    -- 알 수 없다.
    test("액션과 계산식을 따로 센다", function()
        InitWith(Profile());
        local entry = DebindPrivate.CollectSwitchUsage()["$state1"];
        check(entry.general.exprs == 1, "전역 계산식이 " .. entry.general.exprs .. "개다");
        check(entry.general.actions == 3, "계산식이 액션 수에 섞였다");
    end);

    -- 계산식도 같다. 절이 둘이면 파서가 인자를 둘 내는데, 고치러 갈 계산식은 하나다.
    test("한 계산식이 두 절에서 불러도 한 번만 센다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchExpression("$state2", nil, "[$state1,combat][$state1,stealth]");

        local entry = DebindPrivate.CollectSwitchUsage()["$state1"];
        check(entry.general.exprs == 1, "전역 계산식이 " .. entry.general.exprs .. "개다");
        check(#entry.exprs == 1, "계산식 줄이 " .. #entry.exprs .. "개 선다");
    end);

    -- 한 액션이 조건과 본문 양쪽에서 같은 이름을 부르는 것은 고치러 갈 자리 하나다. 둘로 세면
    -- 목록에 같은 줄이 두 번 서고 집계도 부풀려진다.
    test("한 액션이 두 자리에서 불러도 한 번만 센다", function()
        local db = Profile();
        local general = db.layers.account.GENERAL[0];
        general[#general + 1] = {
            type = Constants.MACROTEXT, key = "F8", seq = 1,
            conditions = { ["$state1"] = true },
            value = "/cast [$state1] Foo",
        };
        InitWith(db);

        local entry = DebindPrivate.CollectSwitchUsage()["$state1"];
        check(entry.general.actions == 4, "전역 액션이 " .. entry.general.actions .. "개다");
        check(#entry.here == 6, "여기 자리가 " .. #entry.here .. "개다");
    end);

    ---------------------------------------------------------------------------
    -- 만들기
    --
    -- 3c 전까지는 **붙박이 다섯 이름 위에서만** 만들어졌고, 그것이 개수를 다섯으로 붙들어
    -- 두는 유일한 자리였다. 그 문이 없어졌으니 여기서 답해야 하는 것은 둘이다. 아무 이름이나
    -- 되는가, 그리고 **이름 규칙은 여전히 서는가**. 둘째가 빠지면 매크로 본문에 적을 수 없는
    -- 이름이 프로필에 앉는다(`ParseMacroText`가 그 토큰을 버리고 조건이 글자 그대로 나간다).
    ---------------------------------------------------------------------------

    test("붙박이 다섯 밖의 이름으로도 만들어진다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.CreateSwitch("$newname"), "다섯 밖의 이름이 거절됐다");
        check(Defs(db)["$newname"] ~= nil, "정의가 안 앉았다");
        check(Defs(db)["$newname"].mode == MODES.MANUAL,
            "기본값이 안 들어갔다: " .. tostring(Defs(db)["$newname"].mode));
    end);

    -- 씨앗에 둘이 있고 여덟을 더 만든다. 상한이 다시 서면 여섯째에서 걸린다.
    test("다섯을 넘겨 만들어도 전부 남는다", function()
        local db = InitWith(Profile());
        for i = 1, 8 do
            check(DebindPrivate.CreateSwitch("$extra" .. i), i .. "번째에서 거절됐다");
        end
        local names = DebindPrivate.GetSwitchNames();
        check(#names == 10, "정의가 " .. #names .. "개다");
        for i = 1, 8 do
            check(Defs(db)["$extra" .. i] ~= nil, "$extra" .. i .. "이 안 남았다");
        end
    end);

    test("이름 규칙에 안 맞으면 거절한다", function()
        InitWith(Profile());
        local ok, reason = DebindPrivate.CreateSwitch("burst");
        check(not ok, "$ 없는 이름이 통과했다");
        check(reason == "SWITCH_NAME_ERROR_INVALID", "이유가 " .. tostring(reason));
        check(not DebindPrivate.CreateSwitch("$has space"), "빈칸이 든 이름이 통과했다");
        check(not DebindPrivate.CreateSwitch("$"), "$ 하나가 통과했다");
    end);

    test("이미 있는 이름은 거절한다", function()
        InitWith(Profile());
        local ok, reason = DebindPrivate.CreateSwitch("$state1");
        check(not ok, "이미 있는 이름이 통과했다");
        check(reason == "SWITCH_NAME_ERROR_TAKEN", "이유가 " .. tostring(reason));
    end);

    ---------------------------------------------------------------------------
    -- 아직 스위치를 안 고른 켜기/끄기/전환
    --
    -- 선택 창이 값 없이 하나 넣는다(§6-C). **그 액션은 KeyMap에서 빠져야 한다.** 안 빠지면
    -- `SetAttribute`가 nil 이름을 받아 속성을 지우고, 키는 조용히 아무 일도 안 한다.
    ---------------------------------------------------------------------------

    test("스위치를 안 고른 켜기/끄기/전환은 표시가 붙는다", function()
        InitWith(Profile());
        local NONE = Constants.BINDING_ISSUE_SWITCH_NONE_SELECTED;
        for _, actionType in ipairs({ Constants.SETSWITCH_ON, Constants.SETSWITCH_OFF,
                Constants.SETSWITCH_TOGGLE }) do
            local issue = DebindPrivate.GetBindingIssue({ type = actionType, key = "F1" });
            check(issue == NONE, actionType .. "이 " .. tostring(issue) .. "다");
        end
        -- Gone once one is picked. Without this the case above cannot be told from "this type is
        -- always marked".
        check(DebindPrivate.GetBindingIssue({ type = Constants.SETSWITCH_TOGGLE,
            value = "$state1", key = "F1" }) == nil, "고른 뒤에도 표시가 붙어 있다");
    end);

    -- 이름이 없는 것과 이름이 틀린 것은 다른 이야기를 한다. 한 코드로 접으면 사용자가 읽는
    -- 문장이 "안 골랐다"인데 실제로는 "고른 것이 없어졌다"가 된다.
    test("안 고른 것과 없는 것을 가르는 코드가 다르다", function()
        InitWith(Profile());
        check(DebindPrivate.GetBindingIssue({ type = Constants.SETSWITCH_ON, value = "$typo",
                key = "F1" }) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH,
            "없는 이름이 안 고른 것으로 보고된다");
    end);

    -- 본문을 지을 수 없는 액션에 [매크로로 바꾸기]를 세우면 눌러도 아무 일이 없다.
    test("스위치를 안 고르면 매크로로 못 바꾼다", function()
        InitWith(Profile());
        check(not DebindPrivate.CanConvertToMacroText({ type = Constants.SETSWITCH_TOGGLE }),
            "이름이 없는데도 바꾸기를 내준다");
        check(DebindPrivate.CanConvertToMacroText({ type = Constants.SETSWITCH_TOGGLE,
            value = "$state1" }), "이름이 있는데 바꾸기가 안 선다");
    end);

    ---------------------------------------------------------------------------
    -- 레이어 오버라이드
    --
    -- 정체성은 전역이고 동작은 레이어에서 덮인다(§4-6). 한 레이어가 하는 말은 넷 중 하나이고,
    -- **좁은 쪽부터 읽어 처음 나오는 답이 이긴다.** 뿌리 값은 정의 자신이라 언제나 있다.
    ---------------------------------------------------------------------------

    -- ⚠ **레이어 키는 절대값이어야 한다**(§4-7-3). 오버라이드는 계정 것인 정의에 붙는데
    -- `LAYER_INFOS`의 7~11은 "지금 로그인한 캐릭터"라, 번호로 적으면 다음 캐릭터가 남의
    -- 설정을 읽는다. 아래 두 케이스가 그 거울이다.
    test("레이어 키가 어느 캐릭터·어느 직업인지를 들고 있다", function()
        InitWith(Profile());
        check(CharKey(1) == ME .. ":1", "캐릭터 키가 " .. tostring(CharKey(1)) .. "다");
        check(CharKey(0) == ME .. ":0", "캐릭터 공용 키가 " .. tostring(CharKey(0)) .. "다");
        check(ClassKey(2) == "DRUID:2", "직업 키가 " .. tostring(ClassKey(2)) .. "다");
        check(ClassKey(0) == "DRUID:0", "직업 공용 키가 " .. tostring(ClassKey(0)) .. "다");
        -- 전역은 뿌리 값이라 오버라이드 자리가 없다. 있으면 지울 수 있는 뿌리가 된다.
        check(DebindPrivate.GetSwitchLayerKey(DebindPrivate.GetLayerID(nil, false)) == nil,
            "전역이 오버라이드 키를 갖는다");
    end);

    test("캐릭터 레이어의 오버라이드는 다른 캐릭터로 안 샌다", function()
        local db = InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);

        local mode, resetValue, _, layerKey = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(resetValue == true and mode == MODES.MANUAL, "만든 캐릭터에서 안 이긴다");
        check(layerKey == ME .. ":1", "이긴 레이어가 " .. tostring(layerKey) .. "다");

        -- 다른 캐릭터로 들어온다. 같은 계정 표, 같은 정의, 같은 레이어 번호.
        InitWith(db, ALT);
        local altMode, altReset, _, altKey = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(altKey == nil, "다른 캐릭터가 남의 오버라이드를 읽었다: " .. tostring(altKey));
        check(altReset == nil and altMode == MODES.MANUAL, "다른 캐릭터가 남의 답을 받았다");
    end);

    -- 직업 레이어는 반대다. 같은 직업이면 캐릭터가 달라도 같은 답이고, 그게 그 층의 뜻이다.
    test("직업 레이어의 오버라이드는 같은 직업의 다른 캐릭터도 읽는다", function()
        local db = InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(0), MODES.MANUAL, false);

        InitWith(db, ALT);
        local _, resetValue, _, layerKey = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(layerKey == "DRUID:0", "이긴 레이어가 " .. tostring(layerKey) .. "다");
        check(resetValue == false, "답이 안 따라왔다");
    end);

    test("좁은 레이어가 넓은 레이어를 이긴다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(0), MODES.MANUAL, false);
        local _, _, _, key = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(key == ClassKey(0), "직업 공용이 뿌리를 못 이겼다: " .. tostring(key));

        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(1), MODES.MANUAL, true);
        _, _, _, key = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(key == ClassKey(1), "직업 전문화가 직업 공용을 못 이겼다: " .. tostring(key));

        DebindPrivate.SetSwitchAnswer("$state1", CharKey(0), MODES.MANUAL, false);
        _, _, _, key = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(key == CharKey(0), "캐릭터 공용이 직업을 못 이겼다: " .. tostring(key));

        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.EXPR);
        local mode; mode, _, _, key = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(key == CharKey(1), "캐릭터 전문화가 못 이겼다: " .. tostring(key));
        check(mode == MODES.EXPR, "이긴 행의 모드가 안 나왔다");
    end);

    -- 한 행이 하는 말은 **넷 중 하나**다(§4-6). 필드마다 따로 물려받으면 "마지막 상태"를
    -- 말할 수가 없다 - `resetValue`가 없는 것과 "없음이 답인 것"이 같은 모양이라서다.
    test("이긴 행이 셋을 다 답한다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", nil, MODES.MANUAL, true);
        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(1), MODES.MANUAL, nil);

        local mode, resetValue = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(mode == MODES.MANUAL, "모드가 " .. tostring(mode) .. "다");
        check(resetValue == nil,
            "이긴 행이 '마지막 상태'인데 뿌리의 시작값이 새어 나왔다: " .. tostring(resetValue));
    end);

    ---------------------------------------------------------------------------
    -- 전문화 전환에 다시 적용 (§4-8)
    --
    -- `resetValue`는 로그인 때만 거는 값이 아니다. "이 전문화에서는 항상 켜짐"인데 그 전문화로
    -- 들어왔을 때 꺼져 있으면 설정이 거짓말이 된다. 게임에서 이것을 부르는 자리는
    -- `UpdateBindings`이고, 전문화 전환이 재컴파일을 부른다.
    ---------------------------------------------------------------------------

    test("전문화를 바꾸면 그 전문화의 오버라이드가 걸린다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(2), MODES.MANUAL, true);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == false, "1특성에서 벌써 켜졌다");

        SetSpec(2);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == true,
            "2특성으로 들어왔는데 '항상 켜짐'이 안 걸렸다");
    end);

    -- 다른 절반. 안 바뀌었으면 안 걸어야 한다 - 리빌드는 바인딩을 고칠 때마다 도는데,
    -- 그때마다 다시 걸면 사용자가 방금 끈 스위치가 도로 켜진다.
    test("답이 그대로면 다시 안 건다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", nil, MODES.MANUAL, true);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == true, "시작값이 안 걸렸다");

        DebindPrivate.SetSwitchValue("$state1", false);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == false,
            "리빌드가 사용자가 끈 스위치를 도로 켰다");
    end);

    -- **A value that moved moves the counter.** A screen showing switch values reads them through
    -- `switchValueSerial`, there being no event for a value changing, so a reset that left it alone
    -- is a reset nothing shows.
    --
    -- **The restricted side's report cannot make up for it.** It hands back the value just pushed,
    -- and `SetSwitchValue`'s echo guard turns back on the same value first (§4-9).
    test("리셋이 값을 옮기면 카운터도 움직인다", function()
        InitWith(Profile());
        local before = DebindPrivate.switchValueSerial;
        DebindPrivate.SetSwitchAnswer("$state1", nil, MODES.MANUAL, true);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == true, "시작값이 안 걸렸다");
        check(DebindPrivate.switchValueSerial ~= before,
            "값이 켜졌는데 카운터가 그대로다 - 탭이 옛 값을 계속 그린다");
    end);

    -- 나머지 절반. 안 움직인 값에 카운터를 올리면 탭이 매 리빌드마다 통째로 다시 그린다.
    test("아무것도 안 옮긴 리셋은 카운터를 안 건드린다", function()
        InitWith(Profile());
        DebindPrivate.ApplySwitchResets();
        local before = DebindPrivate.switchValueSerial;
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.switchValueSerial == before,
            "값이 그대로인데 카운터가 움직였다");
    end);

    ---------------------------------------------------------------------------
    -- savedValue는 안 지운다 (§4-9)
    --
    -- 옛 규칙은 "강제된 것은 기억 안 함"이었다. 오버라이드가 들어오면 그 규칙이 **"강제된
    -- 전문화를 떠나면 기억이 날아간다"** 가 된다. 지우지 않으면 분기가 하나 줄고, 전역만
    -- 쓰는 프로필에서는 관측 차이가 0이다.
    ---------------------------------------------------------------------------

    test("시작값이 정해져 있어도 기억은 남는다", function()
        InitWith(Profile());
        DebindPrivate.Switches["$state1"].resetValue = false;
        DebindPrivate.SetSwitchValue("$state1", true);
        check(DebindPrivate.GetSwitchValue("$state1") == true, "값이 안 켜졌다");
        check(DebindPrivate.db.charState.switches["$state1"] == true,
            "기억을 안 남겼다 - 강제된 레이어를 떠나면 돌아갈 값이 없다");
    end);

    test("강제된 전문화를 벗어나면 원래 값이 돌아온다", function()
        InitWith(Profile());
        -- 뿌리는 "마지막 상태", 2특성만 "항상 꺼짐". 1특성에서 켜둔다.
        DebindPrivate.SetSwitchAnswer("$state1", ClassKey(2), MODES.MANUAL, false);
        DebindPrivate.SetSwitchValue("$state1", true);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == true, "1특성에서 안 켜져 있다");

        SetSpec(2);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == false, "2특성에서 안 꺼졌다");
        check(DebindPrivate.db.charState.switches["$state1"] == true,
            "강제된 값이 기억을 덮었다 - 돌아갈 곳이 없어졌다");

        SetSpec(1);
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == true,
            "돌아왔는데 켜져 있지 않다");
    end);

    -- 리셋은 비보안 쪽에서 값을 쓰고 제한 환경으로 밀어넣는데, 그쪽이 그것을 그대로 되보고한다
    -- (`OnSwitchChanged`). 그 되보고를 기억으로 받으면 로그인 한 번에 기억이 날아간다.
    test("되돌아온 리셋은 기억이 되지 않는다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state1", true);
        check(DebindPrivate.db.charState.switches["$state1"] == true, "전제가 깨졌다");

        DebindPrivate.Switches["$state1"].resetValue = false;
        DebindPrivate.ApplySwitchResets();
        check(DebindPrivate.GetSwitchValue("$state1") == false, "시작값이 안 걸렸다");

        -- 제한 환경이 방금 밀어넣은 값을 그대로 돌려준다.
        DebindPrivate.SetSwitchValue("$state1", false);
        check(DebindPrivate.db.charState.switches["$state1"] == true,
            "리셋의 메아리가 기억을 덮었다");
    end);

    ---------------------------------------------------------------------------
    -- 오버라이드를 편집하는 자리
    ---------------------------------------------------------------------------

    test("전역 행은 제거할 수 없다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", nil, MODES.MANUAL, true);
        check(not DebindPrivate.RemoveSwitchOverride("$state1", nil), "뿌리 값을 지웠다");
        local _, resetValue = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(resetValue == true, "뿌리 값이 흔들렸다");
    end);

    test("제거하면 넓은 쪽 답으로 돌아간다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", nil, MODES.MANUAL, true);
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, false);
        check(DebindPrivate.RemoveSwitchOverride("$state1", CharKey(1)), "제거가 거절됐다");

        local _, resetValue, _, layerKey = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(layerKey == nil and resetValue == true, "뿌리로 안 돌아갔다");
        check(DebindPrivate.GetSwitchAnswerAt("$state1", CharKey(1)) == nil,
            "지운 행이 아직 답을 한다");
    end);

    -- **적어 둔 것을 남기지 않는다.** 답만 끄고 식과 시작 값을 들고 있는 상태가 있었고,
    -- 2026-09-20에 소유자가 걷어냈다. 지우는 자리가 버튼 하나로 남으면 그 상태에 들어갈 문이
    -- 없고, 아무것도 안 정하는 행이 저장에만 남는다.
    test("제거하면 적어 둔 것도 같이 간다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$state1", CharKey(1), "[combat]");
        check(DebindPrivate.RemoveSwitchOverride("$state1", CharKey(1)), "제거가 거절됐다");

        check(_G.DebindVars.switches[ME] == nil, "빈 칸이 남았다");
        check(DebindPrivate.GetSwitchAnswerAt("$state1", CharKey(1)) == nil,
            "지운 행이 아직 답을 한다");
    end);

    -- 없는 행을 지우라는 말은 거절이다. 화면의 버튼은 걸린 층에만 서지만, 답이 거절이어야
    -- 부르는 쪽이 지워진 것과 원래 없던 것을 가릴 수 있다.
    test("없는 행은 제거가 거절된다", function()
        InitWith(Profile());
        check(not DebindPrivate.RemoveSwitchOverride("$state1", CharKey(1)),
            "없는 행을 지웠다고 한다");
    end);

    -- 삭제 확인창이 드는 숫자다. 행이 있으면 답을 하므로, 행을 세는 것이 오버라이드를 세는 것이다.
    test("제거하면 오버라이드 수가 준다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);
        check(DebindPrivate.CountSwitchOverrides("$state1") == 1, "세기 전제가 깨졌다");
        DebindPrivate.RemoveSwitchOverride("$state1", CharKey(1));
        check(DebindPrivate.CountSwitchOverrides("$state1") == 0,
            "지운 행이 " .. DebindPrivate.CountSwitchOverrides("$state1") .. "개로 세어졌다");
    end);

    -- 답을 고르는 것과 식을 적는 것은 두 동작이다. 넷을 훑어보고 돌아온 사용자가 적어둔
    -- 글자를 잃으면 안 된다.
    test("답을 바꿔도 그 행의 식은 남는다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$state1", CharKey(1), "[combat]");
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.EXPR);

        local mode, _, expr = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(mode == MODES.EXPR, "모드가 " .. tostring(mode) .. "다");
        check(expr == "[combat]", "식이 " .. tostring(expr) .. "로 남았다");
    end);

    -- **The rows are filed by the switch's name**, in cells of their own, so a rename has to re-key
    -- every cell. One left behind holds a row under a name nothing defines.
    test("개명이 오버라이드를 데려간다", function()
        local db = InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);
        check(DebindPrivate.RenameSwitch("$state1", "$burst"), "개명이 거절됐다");

        local _, resetValue, _, layerKey = DebindPrivate.ResolveSwitchAnswer("$burst");
        check(layerKey == CharKey(1) and resetValue == true, "오버라이드가 안 따라왔다");
        local cell = db.switches[ME][Constants.PLAYER_CLASS][1];
        check(cell["$burst"] ~= nil, "저장에 안 앉았다");
        check(cell["$state1"] == nil, "옛 이름의 행이 남았다");
    end);

    -- **오버라이드에도 계산식이 산다.** 뿌리의 식만 훑으면 탭에서만 계산하는 스위치가
    -- 개명 뒤에 옛 이름을 부르게 되고, 그 이름은 `known:0`으로 구워져서 **그 탭에서만**
    -- 조용히 거짓이 된다. 스위치 목록도 액션 줄도 아무 말을 안 한다.
    test("개명이 오버라이드의 계산식까지 따라온다", function()
        local db = InitWith(Profile());
        local key = ClassKey(1);
        DebindPrivate.SetSwitchAnswer("$state2", key, MODES.EXPR);
        DebindPrivate.SetSwitchExpression("$state2", key, "[$state1] [stealth]");

        DebindPrivate.RenameSwitch("$state1", "$burst");

        local row = db.switches.account[Constants.PLAYER_CLASS][1]["$state2"];
        check(row.expr == "[$burst] [stealth]", "오버라이드의 식이 " .. tostring(row.expr) .. "로 남았다");
    end);

    -- 지울 때 묻는 문장이 드는 두 번째 숫자. 정의는 계정 것인데 목록은 이 캐릭터가 닿는
    -- 레이어만 보여주므로, 안 보이는 오버라이드가 같이 사라지는 것을 말해줄 자리가 여기뿐이다.
    test("오버라이드 개수는 화면에 안 보이는 것까지 센다", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);
        -- 사제의 레이어. 이 캐릭터는 어느 화면에서도 이 행을 볼 수 없다.
        DebindPrivate.SetSwitchAnswer("$state1", "PRIEST:2", MODES.MANUAL, false);
        check(DebindPrivate.CountSwitchOverrides("$state1") == 2,
            "센 것이 " .. DebindPrivate.CountSwitchOverrides("$state1") .. "개다");
        check(DebindPrivate.CountSwitchOverrides("$state2") == 0, "없는데 세어졌다");
        check(DebindPrivate.CountSwitchOverrides("$nosuch") == 0, "없는 이름이 세어졌다");
    end);

    --- **A new world carries no value over.** `BindDerivedTables` runs again when the pre-rename
    --- import swaps the tables out, and a computed switch has no answer to reset to, so a value
    --- left from before would stand until its next press.
    test("reloading the tables drops the values in effect", function()
        InitWith(Profile());
        DebindPrivate.SetSwitchValue("$state2", true);
        DebindPrivate.BindDerivedTables();
        check(DebindPrivate.GetSwitchValue("$state2") == false,
            "a computed switch kept the value it had before the tables were swapped");
    end);

    --- **Loading reads none of what the login has not settled yet.** On a first login the
    --- specialization answers 1 until `PLAYER_LOGIN`, and the talents and known spells answer
    --- nothing (`what-the-game-has-ready-at-login.md`). A switch answer resolved against that is
    --- a wrong world, so which answer a switch gives is left to the first rebuild.
    test("loading the profile asks nothing the login has not settled", function()
        local asked = {};
        local restore = {};
        --- The net every spec runs under (`canonical.lua`) walks the layers on the load too, and
        --- what it asks is not the addon's.
        local function Note(what)
            if (not debug.traceback():find("tests/canonical.lua", 1, true)) then
                asked[#asked + 1] = what;
            end
        end
        local function Watch(tbl, tblName)
            for name, fn in pairs(tbl) do
                if (type(fn) == "function") then
                    restore[#restore + 1] = { tbl, name, fn };
                    tbl[name] = function(...)
                        Note(tblName .. "." .. name);
                        return fn(...);
                    end
                end
            end
        end
        Watch(_G.C_SpecializationInfo, "C_SpecializationInfo");
        Watch(_G.C_ClassTalents, "C_ClassTalents");
        Watch(_G.C_Traits, "C_Traits");
        Watch(_G.C_SpellBook, "C_SpellBook");
        local realParse = _G.SecureCmdOptionParse;
        _G.SecureCmdOptionParse = function(...)
            Note("SecureCmdOptionParse");
            return realParse(...);
        end

        local ok, err = pcall(function()
            _G.DebounceVars = nil;
            _G.DebounceVarsPerChar = nil;
            _G.UnitGUID = function() return ME; end
            _G.DebindVars = Profile();
            DebindPrivate.InitDB();
        end);
        for i = #restore, 1, -1 do
            restore[i][1][restore[i][2]] = restore[i][3];
        end
        _G.SecureCmdOptionParse = realParse;
        if (not ok) then
            error(err, 0);
        end
        check(#asked == 0, "the load asked " .. table.concat(asked, ", "));
    end);

    ---------------------------------------------------------------------------
    -- Rows waiting for their character's class (`"*"`, `reshaping-stored-layers.md` §1)
    --
    -- The step that gave overrides their own place files a character's rows under its class, and
    -- an alt whose only content was an override has no entry to read one from. Its rows wait under
    -- `"*"`, where nothing applies them, until it logs in.
    ---------------------------------------------------------------------------

    --- A profile at the current version with rows of `ME` waiting, one of them under a name the
    --- class cell already holds.
    local function WaitingProfile()
        local db = Profile();
        db.switches[ME] = {
            ["*"] = {
                [1] = {
                    ["$state1"] = { mode = MODES.MANUAL, resetValue = true },
                    ["$state2"] = { mode = MODES.MANUAL, resetValue = false },
                },
            },
            [Constants.PLAYER_CLASS] = {
                [1] = { ["$state2"] = { mode = MODES.EXPR, expr = "[combat]" } },
            },
        };
        return db;
    end

    test("a waiting row moves under the class when its character logs in", function()
        local db = InitWith(WaitingProfile());
        local mine = db.switches[ME];
        check(mine["*"] == nil, "the waiting cell is still there");
        check(mine[Constants.PLAYER_CLASS][1]["$state1"].resetValue == true,
            "the waiting row did not move under the class");
        local _, resetValue, _, key = DebindPrivate.ResolveSwitchAnswer("$state1");
        check(key == CharKey(1) and resetValue == true, "the healed row does not answer");
    end);

    test("a row already under the class wins over a waiting one", function()
        local db = InitWith(WaitingProfile());
        check(db.switches[ME][Constants.PLAYER_CLASS][1]["$state2"].mode == MODES.EXPR,
            "the waiting row overwrote the one under the class");
    end);

    test("another character's waiting rows are left waiting", function()
        local db = WaitingProfile();
        db.switches[ALT] = db.switches[ME];
        db.switches[ME] = nil;
        db = InitWith(db);
        check(db.switches[ALT]["*"] ~= nil, "someone else's rows were moved");
    end);

    test("a rename reaches a waiting row", function()
        local db = WaitingProfile();
        db.switches[ALT] = db.switches[ME];
        db.switches[ME] = nil;
        db = InitWith(db);
        DebindPrivate.RenameSwitch("$state1", "$burst");
        local cell = db.switches[ALT]["*"][1];
        check(cell["$burst"] ~= nil and cell["$state1"] == nil,
            "the waiting row kept the old name");
    end);

    test("a delete reaches a waiting row and leaves no empty table", function()
        local db = WaitingProfile();
        db.switches[ALT] = { ["*"] = { [2] = { ["$state1"] = { mode = MODES.MANUAL } } } };
        db = InitWith(db);
        DebindPrivate.DeleteSwitch("$state1");
        check(db.switches[ALT] == nil, "the waiting row or its empty tables stayed");
    end);

    --- **The entry names the rows.** Whoever reads `switches[guid]` from another character has only
    --- `characters[guid]` to tell whose they are, and the class in it is what a later reshape files
    --- them under.
    test("a character whose only content is an override keeps its entry", function()
        local db = InitWith(Profile());
        DebindPrivate.SetSwitchAnswer("$state1", CharKey(1), MODES.MANUAL, true);
        DebindPrivate.CleanUpDB();
        check(db.characters[ME] == DebindPrivate.db.char,
            "the override stayed without the entry that names it");
    end);

    ---------------------------------------------------------------------------
    -- 대소문자
    ---------------------------------------------------------------------------

    test("만들 때 이름이 소문자로 내려간다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.CreateSwitch("$ZZZ"), "만들기가 거절됐다");
        check(Defs(db)["$zzz"] ~= nil, "소문자 이름으로 안 앉았다");
        check(Defs(db)["$ZZZ"] == nil, "친 대로 앉았다 - 대소문자만 다른 둘이 생긴다");
    end);

    -- **The lower-cased name goes back to whoever asked for it.** Two of the three places a switch
    -- is made write that name onto an action the moment it exists: a condition key, and an
    -- on/off/toggle target. Given the spelling the reader typed, an action
    -- ends up naming a switch nothing defines, so it is marked and drops out of `KeyMap`
    -- (`BINDING_ISSUE_UNDEFINED_SWITCH`) while the list shows the switch made and well.
    test("만든 이름을 부른 쪽에 알려준다", function()
        InitWith(Profile());
        local ok, made = DebindPrivate.CreateSwitch("$ZZZ");
        check(ok, "만들기가 거절됐다");
        check(made == "$zzz", "알려준 이름이 " .. tostring(made) .. "다");
    end);

    test("대소문자만 다른 이름은 이미 있는 것으로 본다", function()
        InitWith(Profile());
        check(DebindPrivate.CreateSwitch("$zzz"), "만들기가 거절됐다");
        local ok, err = DebindPrivate.CreateSwitch("$ZZZ");
        check(not ok, "`$zzz`가 있는데 `$ZZZ`가 또 만들어졌다");
        check(err == "SWITCH_NAME_ERROR_TAKEN", "다른 이유로 거절됐다: " .. tostring(err));
    end);

    test("이름을 바꿀 때도 소문자로 내려간다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.RenameSwitch("$state1", "$Burst"), "개명이 거절됐다");
        check(Defs(db)["$burst"] ~= nil, "소문자 이름으로 안 앉았다");
        check(Defs(db)["$Burst"] == nil, "친 대로 앉았다");
    end);

    test("대소문자만 바꾸는 개명은 아무 일도 아니다", function()
        local db = InitWith(Profile());
        check(DebindPrivate.RenameSwitch("$state1", "$STATE1"),
            "자기 자신으로 바꾸는 것이 '이미 있음'으로 거절됐다");
        check(Defs(db)["$state1"] ~= nil, "정의가 사라졌다");
    end);

    ---------------------------------------------------------------------------
    -- Turning a switch by hand (ToggleSwitchByHand)
    ---------------------------------------------------------------------------

    --- What the three steps did, in the order they happened: the value the core holds, the attribute
    --- the attribute frame was given and the line printed, each at the moment it was written.
    local function WatchToggle(name)
        local seen, said = {}, {};
        local frame = DebindPrivate.SwitchesUpdaterFrame;
        local setAttribute, display = frame.SetAttribute, DebindPrivate.DisplayMessage;
        frame.SetAttribute = function(self, key, value)
            if (key == name) then
                seen[#seen + 1] = { "attribute", value, DebindPrivate.GetSwitchValue(name) };
            end
            return setAttribute(self, key, value);
        end;
        DebindPrivate.DisplayMessage = function(text)
            seen[#seen + 1] = { "said", text };
            said[#said + 1] = text;
        end;
        return seen, said, function()
            frame.SetAttribute, DebindPrivate.DisplayMessage = setAttribute, display;
        end;
    end

    test("ToggleSwitchByHand writes the value, hands it to the attribute frame as that value, and says so, in that order", function()
        InitWith(Profile());
        local seen, said, restore = WatchToggle("$state1");
        local ok, err = pcall(function()
            DebindPrivate.ToggleSwitchByHand("$state1");
            check(DebindPrivate.GetSwitchValue("$state1") == true, "the value did not turn on");
            check(DebindPrivate.db.charState.switches["$state1"] == true, "the character does not remember it");
            check(seen[1] and seen[1][1] == "attribute" and seen[1][2] == true,
                "the attribute frame was not given the value: " .. tostring(seen[1] and seen[1][2]));
            check(seen[1][3] == true, "the attribute was set before the value was written");
            check(seen[2] and seen[2][1] == "said" and #said == 1, "the line was not printed once");
            check(said[1]:find("$state1", 1, true) and said[1]:find(DebindPrivate.L["SWITCH_CHANGED_MESSAGE_ON"], 1, true),
                "the line reads " .. tostring(said[1]));
            DebindPrivate.ToggleSwitchByHand("$state1");
            check(DebindPrivate.GetSwitchValue("$state1") == false, "the second press in the same frame did not turn it off");
            check(seen[3][1] == "attribute" and seen[3][2] == false, "the second press gave the attribute frame " .. tostring(seen[3][2]));
            check(said[2]:find(DebindPrivate.L["SWITCH_CHANGED_MESSAGE_OFF"], 1, true), "the second line reads " .. tostring(said[2]));
        end);
        restore();
        if (not ok) then
            error(err, 0);
        end
    end);

    -- The client refuses SetAttribute on the protected frame in a fight; the shim cannot, so the case
    -- is that nothing is written at all, the value included.
    test("ToggleSwitchByHand does nothing in a fight, and the value is not written without the attribute", function()
        InitWith(Profile());
        local seen, said, restore = WatchToggle("$state1");
        local world = require("wow_shim").world;
        world.inCombat = true;
        local ok, err = pcall(DebindPrivate.ToggleSwitchByHand, "$state1");
        world.inCombat = false;
        restore();
        check(ok, tostring(err));
        check(DebindPrivate.GetSwitchValue("$state1") == false, "the value moved in a fight");
        check(DebindPrivate.db.charState.switches["$state1"] ~= true, "the character remembers a value the restricted side never got");
        check(#seen == 0 and #said == 0, "something was set or said in a fight");
    end);

    test("ToggleSwitchByHand of a name nothing defines does nothing at all", function()
        InitWith(Profile());
        local seen, _, restore = WatchToggle("$nothere");
        DebindPrivate.ToggleSwitchByHand("$nothere");
        restore();
        check(#seen == 0, "something was written or said for a switch that is not there");
        check(DebindPrivate.Switches["$nothere"] == nil, "a switch was made out of the name");
    end);

    ---------------------------------------------------------------------------
    -- The length of a name
    ---------------------------------------------------------------------------

    local MAX_NAME = 31;

    --- A name of `letters` letters after the `$`.
    local function NameOf(letters, letter)
        return "$" .. string.rep(letter or "n", letters);
    end

    test("a new name holds 31 letters after the $ and no more, made or renamed onto", function()
        local db = InitWith(Profile());
        check(Constants.MAX_SWITCH_NAME_LETTERS == MAX_NAME, "the limit is " .. tostring(Constants.MAX_SWITCH_NAME_LETTERS));
        local ok, why, limit = DebindPrivate.CreateSwitch(NameOf(MAX_NAME + 1));
        check(ok == false and why == "SWITCH_NAME_ERROR_TOO_LONG" and limit == MAX_NAME, "one letter too many was made: " .. tostring(why));
        check(DebindPrivate.CreateSwitch(NameOf(MAX_NAME)), "a name as long as the limit was refused");
        ok, why, limit = DebindPrivate.RenameSwitch("$state1", NameOf(MAX_NAME + 1, "m"));
        check(ok == false and why == "SWITCH_NAME_ERROR_TOO_LONG" and limit == MAX_NAME, "a rename onto one letter too many: " .. tostring(why));
        ok, why, limit = DebindPrivate.CreateSwitch(NameOf(MAX_NAME) .. " ");
        check(ok == false and why == "SWITCH_NAME_ERROR_INVALID" and limit == nil, "a letter no name takes was called too long: " .. tostring(why));
        check(Defs(db)["$state1"] ~= nil and General(db)[1].conditions["$state1"] == true, "the refused rename wrote");
        check(DebindPrivate.RenameSwitch("$state1", NameOf(MAX_NAME, "m")), "a rename onto the limit was refused");
    end);

    --- `Profile` with `$state1` under a name longer than new ones may be, as one made before the limit is.
    local function LongNameProfile(long)
        local db = Profile();
        local function Swap(tbl)
            for key, value in pairs(tbl) do
                if (type(value) == "table") then
                    Swap(value);
                elseif (type(value) == "string") then
                    tbl[key] = value:gsub("%$state1", long);
                end
            end
            if (tbl["$state1"] ~= nil) then
                tbl[long], tbl["$state1"] = tbl["$state1"], nil;
            end
        end
        Swap(db);
        return db;
    end

    test("a longer name a profile holds already stands through a load and a login's cleaning, and its actions are not marked", function()
        local long = NameOf(MAX_NAME + 20);
        local db = InitWith(LongNameProfile(long));
        DebindPrivate.CleanUpDB();
        local general = General(db);
        check(Defs(db)[long] ~= nil, "the definition went");
        check(general[1].conditions[long] == true, "the condition went");
        check(general[2].value:find("[" .. long .. ",no$state2]", 1, true), "the body reads " .. general[2].value);
        check(general[3].type == Constants.SETSWITCH_TOGGLE and general[3].value == long, "the target went");
        for i = 1, 3 do
            check(DebindPrivate.GetBindingIssue(general[i]) == nil,
                "action " .. i .. " is marked " .. tostring(DebindPrivate.GetBindingIssue(general[i])));
        end
        check(DebindPrivate.CountSwitchReferences(long) == 6, "counted " .. DebindPrivate.CountSwitchReferences(long));
        DebindPrivate.SetSwitchAnswer(long, CharKey(1), MODES.MANUAL, true);
        check(select(2, DebindPrivate.ResolveSwitchAnswer(long)) == true, "a layer's row under it does not answer");
    end);

    test("a longer stored name is renamed to a shorter one, merged, deleted, and is its own name still", function()
        local long = NameOf(MAX_NAME + 20);
        InitWith(LongNameProfile(long));
        local ok, name = DebindPrivate.RenameSwitch(long, long:upper());
        check(ok == true and name == long, "renamed to the name it has it answered " .. tostring(ok) .. ", " .. tostring(name));
        local db = InitWith(LongNameProfile(long));
        check(DebindPrivate.RenameSwitch(long, "$burst"), "the rename was refused");
        check(General(db)[1].conditions["$burst"] == true and Defs(db)["$state2"].expr == "[$burst] [combat]",
            "the rename did not reach what called it");
        db = InitWith(LongNameProfile(long));
        DebindPrivate.CreateSwitch("$other");
        check(DebindPrivate.MergeSwitch(long, "$other"), "the merge was refused");
        check(General(db)[1].conditions["$other"] == true and Defs(db)[long] == nil, "the merge did not reach its action");
        db = InitWith(LongNameProfile(long));
        DebindPrivate.CreateSwitch("$other");
        check(DebindPrivate.MergeSwitch("$other", long), "a merge into it was refused");
        check(DebindPrivate.DeleteSwitch(long) and Defs(db)[long] == nil, "the delete was refused");
    end);

    ---------------------------------------------------------------------------
    -- An expression a rename or a merge lengthens
    ---------------------------------------------------------------------------

    --- A table's whole content as one string, to compare a profile before and after a refusal.
    local function Dump(value)
        if (type(value) ~= "table") then
            return tostring(value);
        end
        local keys = {};
        for key in pairs(value) do
            keys[#keys + 1] = key;
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b); end);
        local out = {};
        for _, key in ipairs(keys) do
            out[#out + 1] = tostring(key) .. "=" .. Dump(value[key]);
        end
        return "{" .. table.concat(out, ",") .. "}";
    end

    --- An expression that calls `name` once and holds `letters` letters.
    local function ExprOf(name, letters)
        local expr = "[" .. name .. "]";
        return expr .. string.rep("x", letters - #expr);
    end

    -- Where a row can sit: each is a place the write goes over.
    local ROWS = {
        { "the root", function(db, row) Defs(db)["$state2"] = row; end },
        { "a class's cell", function(db, row) db.switches.account.PRIEST = { [2] = { ["$state2"] = row } }; end },
        { "another character's waiting cell", function(db, row) db.switches[ALT] = { ["*"] = { [1] = { ["$state2"] = row } } }; end },
        -- The expression of a row that is not worked out now is kept.
        { "a row on another answer", function(db, row) row.mode = MODES.MANUAL; Defs(db)["$state2"] = row; end },
    };

    -- Refused, a switch many expressions call could not be renamed or merged at all, and cut, the end of what the
    -- reader wrote would be gone.
    for _, case in ipairs({
        { "rename", function(target) return DebindPrivate.RenameSwitch("$state1", target); end },
        { "merge", function(target) return DebindPrivate.MergeSwitch("$state1", target); end },
    }) do
        local what, Do = case[1], case[2];
        test("a " .. what .. " rewrites an expression whole, however long it comes out", function()
            local target = NameOf(13);
            for _, row in ipairs(ROWS) do
                for _, letters in ipairs({ Constants.MAX_SWITCH_EXPR_LETTERS, Constants.MAX_SWITCH_EXPR_LETTERS * 3 }) do
                    local db = Profile();
                    local stored = { mode = MODES.EXPR, expr = ExprOf("$state1", letters) };
                    row[2](db, stored);
                    InitWith(db);
                    if (what == "merge") then
                        check(DebindPrivate.CreateSwitch(target), "the setup: the winner was not made");
                    end
                    local ok, why = Do(target);
                    check(ok, row[1] .. ": refused: " .. tostring(why));
                    check(stored.expr == "[" .. target .. "]" .. string.rep("x", letters - #"[$state1]"),
                        row[1] .. ": the expression is " .. stored.expr);
                end
            end
        end);
    end

    ---------------------------------------------------------------------------
    -- A rename onto a name the switch's own expression calls
    ---------------------------------------------------------------------------

    -- Taken, `$a` computed from `[$b]` becomes `$b` computed from `[$b]`, which reads as on for good with nothing
    -- marked.
    test("a rename onto a name the switch's own expression calls is refused, in any row and under any answer, and writes nothing", function()
        local OWN = {
            { "the root", function(db, row) Defs(db)["$state1"] = row; end },
            { "a class's cell", function(db, row) db.switches.account.PRIEST = { [2] = { ["$state1"] = row } }; end },
            { "another character's waiting cell", function(db, row) db.switches[ALT] = { ["*"] = { [1] = { ["$state1"] = row } } }; end },
        };
        for _, place in ipairs(OWN) do
            for _, mode in ipairs({ MODES.EXPR, MODES.MANUAL, MODES.IGNORE }) do
                for _, expr in ipairs({ "[$b]", "[no$b]", "[combat][ $state1, $b ] 1" }) do
                    local db = Profile();
                    place[2](db, { mode = mode, expr = expr });
                    db = InitWith(db);
                    local before = Dump(db);
                    local ok, why, name, called = DebindPrivate.RenameSwitch("$state1", "$B");
                    local where = place[1] .. ", " .. mode .. ", " .. expr;
                    check(ok == false and why == "SWITCH_RENAME_ERROR_CALLS_NAME", where .. ": answered " .. tostring(ok) .. ", " .. tostring(why));
                    check(name == "$state1" and called == "$b", where .. ": named " .. tostring(name) .. ", " .. tostring(called));
                    check(Dump(db) == before, where .. ": the refusal wrote");
                end
            end
        end
    end);

    test("a rename is not refused over an expression that calls the switch itself, another name, or is another switch's", function()
        local db = Profile();
        Defs(db)["$state1"] = { mode = MODES.EXPR, expr = "[$state1][$bb] $b" };
        Defs(db)["$state2"].expr = "[$b]";
        db = InitWith(db);
        local ok, why = DebindPrivate.RenameSwitch("$state1", "$b");
        check(ok, "refused: " .. tostring(why));
        check(Defs(db)["$b"].expr == "[$b][$bb] $b", "the expression is " .. Defs(db)["$b"].expr);
    end);

    -- The window asks the reader something before it writes, and it asks the core here whether to.
    test("what the core says it would refuse is what it refuses", function()
        local function Load()
            local db = Profile();
            Defs(db)["$a"] = { mode = MODES.EXPR, expr = "[$calls]" };
            Defs(db)["$b"] = { mode = MODES.MANUAL, expr = "[$a]" };
            return InitWith(db);
        end
        local names = { "$a", "$A", "$b", "$state1", "$state2", "$calls", "$free", "$not one", "$", NameOf(MAX_NAME + 1), "$nothere" };
        for _, name in ipairs(names) do
            for _, other in ipairs(names) do
                local db = Load();
                local before = Dump(db);
                local said = { DebindPrivate.GetRenameRefusal(name, other) };
                check(Dump(db) == before, "asking wrote");
                local did = { DebindPrivate.RenameSwitch(name, other) };
                check(did[1] == (said[1] == nil), name .. " to " .. other .. ": said " .. tostring(said[1]) .. ", did " .. tostring(did[2]));
                check(did[1] or (did[2] == said[1] and did[3] == said[2] and did[4] == said[3]), name .. " to " .. other .. ": another reason");

                Load();
                local why = DebindPrivate.GetMergeRefusal(name, other);
                did = { DebindPrivate.MergeSwitch(name, other) };
                check(did[1] == (why == nil) and (did[1] or did[2] == why),
                    name .. " into " .. other .. ": said " .. tostring(why) .. ", did " .. tostring(did[2]));
            end
        end
    end);

    ---------------------------------------------------------------------------
    -- What a merge refuses, leaves and folds
    ---------------------------------------------------------------------------

    test("a merge into a switch whose own expression calls the loser is refused and writes nothing", function()
        for i = 1, 3 do
            local row = ROWS[i];
            local db = Profile();
            row[2](db, { mode = MODES.EXPR, expr = "[combat][no$state1]" });
            if (row[1] ~= "the root") then
                Defs(db)["$state2"].expr = "[combat]";
            end
            db = InitWith(db);
            local before = Dump(db);
            local ok, why, extra = DebindPrivate.MergeSwitch("$state1", "$state2");
            check(ok == false and why == "SWITCH_MERGE_USES_THIS" and extra == nil,
                row[1] .. ": answered " .. tostring(ok) .. ", " .. tostring(why));
            check(Dump(db) == before, row[1] .. ": the refusal wrote");
        end
    end);

    -- The text decides nothing where it stands. Rewritten, it would call its own switch and read as on the day the
    -- reader goes back to that answer; left, it names a switch that is gone, and is marked then.
    test("a merge into a switch that only keeps an expression calling the loser goes through and leaves that text", function()
        for _, mode in ipairs({ MODES.MANUAL, MODES.IGNORE }) do
            local db = Profile();
            Defs(db)["$state2"] = { mode = mode, expr = "[combat][no$state1]" };
            db.switches.account.PRIEST = { [2] = { ["$state2"] = { mode = mode, expr = "[$state1]" } } };
            db = InitWith(db);
            local ok, why = DebindPrivate.MergeSwitch("$state1", "$state2");
            check(ok, "refused: " .. tostring(why));
            check(Defs(db)["$state2"].expr == "[combat][no$state1]" and db.switches.account.PRIEST[2]["$state2"].expr == "[$state1]",
                "the kept text became " .. Defs(db)["$state2"].expr);
            check(DebindPrivate.GetUndefinedSwitchInExpr(Defs(db)["$state2"].expr, "$state2") == "$state1", "it would not be marked");
        end
    end);

    test("a merge of a switch that is gone, into one that is gone or into itself answers false and why", function()
        InitWith(Profile());
        for _, pair in ipairs({ { "$nothere", "$state1" }, { "$state1", "$nothere" }, { "$state1", "$state1" } }) do
            local ok, why = DebindPrivate.MergeSwitch(pair[1], pair[2]);
            check(ok == false and why == "SWITCH_RENAME_ERROR_GONE", pair[1] .. " into " .. pair[2] .. ": " .. tostring(why));
        end
    end);

    test("the switches whose expression calls one are answered from every row, and the one asked about is not among them", function()
        local db = Profile();
        Defs(db)["$state1"].expr = "[$state1]";
        Defs(db)["$b"] = { mode = MODES.MANUAL };
        Defs(db)["$c"] = { mode = MODES.MANUAL };
        Defs(db)["$d"] = { mode = MODES.EXPR, expr = "[$state11] $state1" };
        Defs(db)["$kept"] = { mode = MODES.MANUAL, expr = "[$state1]" };
        db.switches.account.PRIEST = { [2] = { ["$b"] = { mode = MODES.EXPR, expr = "[combat][no$state1]" } } };
        db.switches[ALT] = { ["*"] = { [1] = { ["$c"] = { mode = MODES.EXPR, expr = "[$state1]" } } } };
        InitWith(db);
        local names = {};
        for name in pairs(DebindPrivate.SwitchesCallingInExpression("$state1")) do
            names[#names + 1] = name;
        end
        table.sort(names);
        check(table.concat(names, ",") == "$b,$c,$state2", "answered " .. table.concat(names, ","));
        check(next(DebindPrivate.SwitchesCallingInExpression("$b")) == nil, "a switch no expression calls was called");
    end);

    --- `Profile` with two switches `$a` and `$b` and `actions` as the General layer.
    local function PairProfile(actions)
        local db = Profile();
        for i, action in ipairs(actions) do
            action.key, action.seq = "F" .. i, 1;
        end
        db.layers.account.GENERAL[0] = actions;
        Defs(db)["$a"] = { mode = MODES.MANUAL };
        Defs(db)["$b"] = { mode = MODES.MANUAL };
        return InitWith(db);
    end

    local function Body(text)
        return { type = Constants.MACROTEXT, value = text };
    end

    local function Asking(conditions)
        return { type = Constants.SPELL, value = 1, conditions = conditions };
    end

    test("where one place asks opposite things of the two, a merge leaves the loser's term and the action is marked", function()
        for _, value in ipairs({ true, false }) do
            local db = PairProfile({ Asking({ ["$a"] = value, ["$b"] = not value }) });
            check(DebindPrivate.GetBindingIssue(General(db)[1]) ~= Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "the premise: it is marked already");
            check(DebindPrivate.MergeSwitch("$a", "$b"), "the merge was refused");
            local action = General(db)[1];
            check(action.conditions["$a"] == value and action.conditions["$b"] == not value,
                "the conditions are " .. Dump(action.conditions));
            check(DebindPrivate.GetBindingIssue(action) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "the action is not marked");
        end
        for _, text in ipairs({ "/cast [$a,no$b] Foo", "/cast [ no$b , combat, $a ] Foo", "/cast [no$a,$b] Foo" }) do
            local db = PairProfile({ Body(text) });
            DebindPrivate.MergeSwitch("$a", "$b");
            local action = General(db)[1];
            check(action.value == text, text .. " became " .. action.value);
            check(DebindPrivate.GetBindingIssue(action) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH, text .. " is not marked");
        end
    end);

    test("where one place asks the same of both, a merge leaves one term and no mark", function()
        for _, value in ipairs({ true, false }) do
            local db = PairProfile({ Asking({ ["$a"] = value, ["$b"] = value }) });
            DebindPrivate.MergeSwitch("$a", "$b");
            local action = General(db)[1];
            check(action.conditions["$a"] == nil and action.conditions["$b"] == value, "the conditions are " .. Dump(action.conditions));
            check(DebindPrivate.GetBindingIssue(action) ~= Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "the action is marked");
        end
        for text, want in pairs({
            ["/cast [$a,$b] Foo"] = "/cast [$b] Foo",
            ["/cast [no$a,combat,no$b] Foo"] = "/cast [combat,no$b] Foo",
            -- Two brackets are two places, and either may hold.
            ["/cast [$a][no$b] Foo"] = "/cast [$b][no$b] Foo",
            -- One bracket keeps the opposite term, and the rest of the body follows the winner all the same.
            ["/cast [$a,no$b] Foo; [$a] Bar\n/click DebindSwitch $a-on"] = "/cast [$a,no$b] Foo; [$b] Bar\n/click DebindSwitch $b-on",
        }) do
            local db = PairProfile({ Body(text) });
            DebindPrivate.MergeSwitch("$a", "$b");
            check(General(db)[1].value == want, text .. " became " .. General(db)[1].value);
        end
    end);

    test("another switch's expression that asks opposite things keeps the loser's term and is marked", function()
        local db = PairProfile({});
        Defs(db)["$state2"].expr = "[$a,no$b][combat]";
        DebindPrivate.MergeSwitch("$a", "$b");
        local expr = Defs(db)["$state2"].expr;
        check(expr == "[$a,no$b][combat]", "the expression is " .. expr);
        check(DebindPrivate.GetUndefinedSwitchInExpr(expr, "$state2") == "$a", "the expression is not marked");
    end);

    -- An action can name a switch nothing defines. Given that name, a switch lands beside the term that waited
    -- for it, and a term written over the other makes the action fire where the reader said it must not.
    test("a rename onto a name an action uses beside the old one keeps opposite terms, marked, and folds equal ones", function()
        local db = Profile();
        db.layers.account.GENERAL[0] = {
            { type = Constants.SPELL, value = 1, key = "F1", seq = 1, conditions = { ["$state1"] = true, ["$burst"] = false } },
            { type = Constants.SPELL, value = 2, key = "F2", seq = 1, conditions = { ["$state1"] = true, ["$burst"] = true } },
            { type = Constants.MACROTEXT, key = "F3", seq = 1, value = "/cast [$state1,no$burst] Foo" },
        };
        db = InitWith(db);
        check(DebindPrivate.RenameSwitch("$state1", "$burst"), "the rename was refused");
        local general = General(db);
        check(general[1].conditions["$state1"] == true and general[1].conditions["$burst"] == false,
            "the opposite conditions are " .. Dump(general[1].conditions));
        check(general[2].conditions["$state1"] == nil and general[2].conditions["$burst"] == true,
            "the equal conditions are " .. Dump(general[2].conditions));
        check(general[3].value == "/cast [$state1,no$burst] Foo", "the body is " .. general[3].value);
        for _, i in ipairs({ 1, 3 }) do
            check(DebindPrivate.GetBindingIssue(general[i]) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH, "action " .. i .. " is not marked");
        end
    end);

    ---------------------------------------------------------------------------
    -- The counts asked before a merge, a make and a rename
    ---------------------------------------------------------------------------

    test("the actions a merge would leave with an opposite term are counted before it, and are the ones it leaves", function()
        local function Actions()
            return {
                Asking({ ["$a"] = true, ["$b"] = false }),
                Asking({ ["$a"] = true, ["$b"] = true }),
                Asking({ ["$a"] = true }),
                Body("/cast [$a,no$b] Foo"),
                Body("/cast [$a][no$b] Foo"),
                -- One action, though it is left so in two places.
                Body("/cast [$a,no$b] Foo; [no$a,$b] Bar"),
                -- Chat text the parser does not read as a condition: no mark, no count.
                Body("/cast [$b] $a"),
                { type = Constants.SETSWITCH_ON, value = "$a" },
            };
        end
        local db = PairProfile(Actions());
        local before = Dump(db);
        local count = DebindPrivate.CountMergeOpposites("$a", "$b");
        check(count == 3, "counted " .. count);
        check(DebindPrivate.CountMergeOpposites("$b", "$a") == 3, "the other way round it counted " .. DebindPrivate.CountMergeOpposites("$b", "$a"));
        check(Dump(db) == before, "counting wrote");
        DebindPrivate.MergeSwitch("$a", "$b");
        local marked = 0;
        for _, action in ipairs(General(db)) do
            if (DebindPrivate.GetBindingIssue(action) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH) then
                marked = marked + 1;
            end
        end
        check(marked == count, "the merge left " .. marked .. " marked");
    end);

    -- An expression a row keeps under another answer decides nothing and is not marked, so it is not named.
    test("the switches whose expression a merge would leave marked are named with the actions, off every row, and only where the expression is the answer", function()
        local db = PairProfile({ Asking({ ["$a"] = true }) });
        local defs = Defs(db);
        defs["$z"] = { mode = MODES.EXPR, expr = "[$a,no$b][combat]" };
        defs["$late"] = { mode = MODES.MANUAL };
        db.switches.account.MAGE = { [2] = { ["$late"] = { mode = MODES.EXPR, expr = "[no$a,$b]" } } };
        defs["$dormant"] = { mode = MODES.MANUAL, expr = "[$a,no$b]" };
        defs["$agrees"] = { mode = MODES.EXPR, expr = "[$a,$b]" };
        defs["$apart"] = { mode = MODES.EXPR, expr = "[$a][no$b]" };
        -- The one that goes is deleted with its rows.
        defs["$a"] = { mode = MODES.EXPR, expr = "[$a,no$b]" };
        db = InitWith(db);
        local before = Dump(db);
        local count, names = DebindPrivate.CountMergeOpposites("$a", "$b");
        check(count == 0 and table.concat(names, ",") == "$late,$z", "counted " .. count .. ", named " .. table.concat(names, ","));
        check(Dump(db) == before, "counting wrote");
        check(DebindPrivate.MergeSwitch("$a", "$b"), "the merge was refused");
        check(Defs(db)["$z"].expr == "[$a,no$b][combat]" and db.switches.account.MAGE[2]["$late"].expr == "[no$a,$b]",
            "the merge did not leave the ones it named");
        check(Defs(db)["$agrees"].expr == "[$b]" and Defs(db)["$apart"].expr == "[$b][no$b]", "the merge left another");
    end);

    test("what a rename would leave marked is counted by the name as it would be filed, and nothing for a name it would refuse", function()
        local db = PairProfile({ Asking({ ["$a"] = true, ["$new"] = false }), Asking({ ["$a"] = true, ["$new"] = true }),
            Body("/cast [no$a,$new] Foo"), Asking({ ["$a"] = true, ["$b"] = false }) });
        Defs(db)["$c"] = { mode = MODES.EXPR, expr = "[$a,no$new]" };
        db = InitWith(db);
        local before = Dump(db);
        local count, names = DebindPrivate.CountRenameOpposites("$a", "$NEW");
        check(count == 2 and table.concat(names, ",") == "$c", "counted " .. count .. ", named " .. table.concat(names, ","));
        for _, typed in ipairs({ "$b", "$a", "$A", "$not one", "$unused" }) do
            count, names = DebindPrivate.CountRenameOpposites("$a", typed);
            check(count == 0 and #names == 0, typed .. ": counted " .. count .. ", named " .. #names);
        end
        check(Dump(db) == before, "counting wrote");
        check(DebindPrivate.RenameSwitch("$a", "$new"), "the rename was refused");
        local marked = 0;
        for _, action in ipairs(General(db)) do
            if (DebindPrivate.GetBindingIssue(action) == Constants.BINDING_ISSUE_UNDEFINED_SWITCH) then
                marked = marked + 1;
            end
        end
        check(marked == 2 and DebindPrivate.GetUndefinedSwitchInExpr(Defs(db)["$c"].expr, "$c") == "$a",
            "the rename left " .. marked .. " marked, and the expression " .. Defs(db)["$c"].expr);
    end);

    test("the actions already using a name no switch has are counted, by the name as it would be filed", function()
        local db = PairProfile({ Asking({ ["$new"] = true }), Body("/click DebindSwitch $new-on"), Asking({ ["$a"] = true }) });
        db.layers[ALT].PRIEST[0][1].value = "$new";
        check(DebindPrivate.CountActionsAwaitingSwitch("$new") == 3, "counted " .. DebindPrivate.CountActionsAwaitingSwitch("$new"));
        check(DebindPrivate.CountActionsAwaitingSwitch("$NEW") == 3, "the case typed was not folded");
        check(DebindPrivate.CountActionsAwaitingSwitch("$unused") == 0, "a name nothing uses was counted");
        check(DebindPrivate.CountActionsAwaitingSwitch("$a") == 0, "a name a switch has was counted");
        check(DebindPrivate.CountActionsAwaitingSwitch("$not one") == 0, "a name no switch can have was counted");
    end);

    ---------------------------------------------------------------------------
    -- Rows written by address (`TakesSwitchRowAt`, `ImportSwitches`)
    ---------------------------------------------------------------------------

    -- A character this account has no entry for, so that nothing says its class.
    local FRIEND = "Player-1234-0000CAFE";

    test("an address takes a row only where a login on this client reads it", function()
        InitWith(Profile());
        local NAN = 0 / 0;
        local takes = {
            { "account", "GENERAL", 0 }, { "account", "DRUID", 0 }, { "account", "DRUID", 4 }, { "account", "MAGE", 3 },
            { FRIEND, "DRUID", 0 }, { FRIEND, "MAGE", 3 },
        };
        local refuses = {
            { "account", "GENERAL", 1 }, { "account", "GENERAL", nil }, { FRIEND, "GENERAL", 0 },
            { "account", "*", 0 }, { FRIEND, "*", 0 }, { "account", "NOSUCHCLASS", 0 }, { "account", 5, 0 }, { "account", nil, 0 },
            { "account", "DRUID", 5 }, { "account", "MAGE", 4 }, { "account", "DRUID", -1 }, { "account", "DRUID", 1.5 },
            { "account", "DRUID", NAN }, { "account", "DRUID", math.huge }, { "account", "DRUID", "1" }, { "account", "DRUID", nil },
            { nil, "DRUID", 0 }, { 5, "DRUID", 0 }, { "", "DRUID", 0 }, { "Account", "DRUID", 0 }, { "DRUID", "DRUID", 0 },
            { "Player-1234", "DRUID", 0 }, { "Player-1234-", "DRUID", 0 }, { "Player--0000BEEF", "DRUID", 0 },
            { "Creature-0-1234-0000BEEF", "DRUID", 0 }, { "x" .. FRIEND, "DRUID", 0 }, { FRIEND .. "|t", "DRUID", 0 },
            { "Player-1234-0000BEEG", "DRUID", 0 },
        };
        local function Say(address)
            return tostring(address[1]) .. ", " .. tostring(address[2]) .. ", " .. tostring(address[3]);
        end
        for _, address in ipairs(takes) do
            check(DebindPrivate.TakesSwitchRowAt(address[1], address[2], address[3]) == true, "refused " .. Say(address));
        end
        for _, address in ipairs(refuses) do
            check(DebindPrivate.TakesSwitchRowAt(address[1], address[2], address[3]) == false, "took " .. Say(address));
        end
    end);

    test("a character whose class is known takes a row under that class alone, and one with no class known under any", function()
        local me, unnamed = "Player-1-0000C0DE", "Player-1234-0000F00D";
        local db = Profile();
        db.characters[ALT].class = "MAGE";
        db.characters[unnamed] = { name = "Unnamed" };
        db = InitWith(db, me);
        check(db.characters[me].class == nil, "the premise: my entry says my class already");
        for _, case in ipairs({
            { ALT, "MAGE", true }, { ALT, "DRUID", false },
            { me, "DRUID", true }, { me, "MAGE", false },
            { unnamed, "MAGE", true }, { unnamed, "DRUID", true },
            { FRIEND, "MAGE", true }, { FRIEND, "DRUID", true },
            { "account", "MAGE", true }, { "account", "DRUID", true },
        }) do
            local took = DebindPrivate.TakesSwitchRowAt(case[1], case[2], 0);
            check(took == case[3], case[1] .. ", " .. case[2] .. ": " .. tostring(took));
        end
    end);

    -- Every camelot class: its one specialization is the class, and nothing loads a cell past 0.
    test("a class of one specialization takes a row at 0 and at no other", function()
        InitWith(Profile());
        local info = _G.C_SpecializationInfo;
        local real = info.GetNumSpecializationsForClassID;
        info.GetNumSpecializationsForClassID = function() return 1; end;
        local zero, one = DebindPrivate.TakesSwitchRowAt("account", "MAGE", 0), DebindPrivate.TakesSwitchRowAt(FRIEND, "MAGE", 1);
        info.GetNumSpecializationsForClassID = real;
        check(zero == true and one == false, "at 0 " .. tostring(zero) .. ", at 1 " .. tostring(one));
    end);

    --- `$new` with a root and one row at `owner, class, spec`.
    local function ImportAt(owner, class, spec)
        DebindPrivate.ImportSwitches({
            { name = "$new", owner = "account", class = "GENERAL", spec = 0, row = { mode = MODES.MANUAL, resetValue = true } },
            { name = "$new", owner = owner, class = class, spec = spec, row = { mode = MODES.IGNORE } },
        });
    end

    test("a row written for another character answers when that character logs in, and not before", function()
        local db = InitWith(Profile());
        ImportAt(FRIEND, Constants.PLAYER_CLASS, 0);
        local mode, resetValue, _, key = DebindPrivate.ResolveSwitchAnswer("$new");
        check(mode == MODES.MANUAL and resetValue == true and key == nil, "another character's row answers here: " .. tostring(key));
        check(DebindPrivate.CountSwitchOverrides("$new") == 1, "the delete question does not count it");
        DebindPrivate.CleanUpDB();

        InitWith(db, FRIEND);
        mode, _, _, key = DebindPrivate.ResolveSwitchAnswer("$new");
        check(mode == MODES.IGNORE and key == CharKey(0), "the row does not answer for its character: " .. tostring(mode));
    end);

    -- `HealSwitchCells` keeps what the class cell holds, and brings the waiting rows of other switches in beside it.
    test("a row written for a character whose own rows wait for its class outlives that login beside them", function()
        local db = Profile();
        db.switches[FRIEND] = { ["*"] = { [1] = { ["$state1"] = { mode = MODES.MANUAL, resetValue = true } } } };
        db = InitWith(db);
        ImportAt(FRIEND, Constants.PLAYER_CLASS, 1);
        check(db.switches[FRIEND]["*"][1]["$new"] == nil and db.switches[FRIEND]["*"][1]["$state1"] ~= nil, "the waiting cell was touched");

        db = InitWith(db, FRIEND);
        local cell = db.switches[FRIEND][Constants.PLAYER_CLASS][1];
        check(cell["$new"].mode == MODES.IGNORE and cell["$state1"].resetValue == true, "a row went at the login");
        check(DebindPrivate.ResolveSwitchAnswer("$new") == MODES.IGNORE, "the row written does not answer");
    end);

    test("a delete and a rename reach a row written for another class", function()
        local db = InitWith(Profile());
        ImportAt("account", "MAGE", 3);
        check(DebindPrivate.RenameSwitch("$new", "$newer"), "the rename was refused");
        check(db.switches.account.MAGE[3]["$newer"] ~= nil and db.switches.account.MAGE[3]["$new"] == nil, "the row kept its name");
        DebindPrivate.DeleteSwitch("$newer");
        check(db.switches.account.MAGE == nil, "the row outlived the switch");
    end);

    return T;
end
