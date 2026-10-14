# 고칠 것

> 상태: 열린 항목은 20, 22, 26, 27, 28, 29이다. 다음 결함이 올 자리라 비어도 `working/`에 둔다.
> 23(예약된 리빌드가 있는데 직접 리빌드하면 예약분이 한 번 더 돎)은 2026-10-14에 작업 문서
> `giving-every-rebuild-a-reason.md`로 옮겼다(`debind-0c`).
> 21(리로드를 건너는 킷 실행이 테스터의 `hoverCastMode`를 저장함), 24(킷을 두고 문서와 주석이 코드와 어긋남), 25(킷이 돌 때마다
> 톱니바퀴 아이콘이 밀림)는 2026-10-13에 DebindDev를 `!!DebindBench/Kit/`로 대체하면서 뺐다(`debind-ce`,
> `building-the-dev-tool-base.md` 6단계). 21은 킷이 `Options`에 쓰지 않고 `AccountHoverCastMode`를 바꿔치기한다. 24의 항목들은
> 새로 쓴 하네스와 `testing-a-change.md`에서 맞췄다. 25는 그 케이스를 지웠다.
> 18(손으로 넣은 값에 사다리 단계가 터짐)은 2026-10-10에 고쳐서 뺐다(`debind-ad`). 프로필과 받은 문자열이 타는 모든
> 단계가 이제 그런 값에서 터지지 않는다. 규칙은 `Migration.lua` 머리주석에 있고, 사례는 `migration_spec`이 든다.
> 19(불러올 때 계정 표 맨 위 값의 타입을 안 물음)는 같은 날 다루지 않기로 하고 `0-IDEAS.md`로 옮겼다(소유자).
> 17(바인딩 쪽이 옛 저장 모양을 읽음)은 2026-10-10에
> `cleaning-up-old-shapes-in-the-unreleased-step.md`로 옮겼다(`debind-af`). 1(유닛 조건 fold가 갈림)과 2(키트가 방출의 레코드 배치를 따로 베껴 세다 갈림)는
> 2026-10-08에 고쳐서 여기서 뺐다. 둘 다 같은 규칙을 두 곳 이상에 따로 적어 둔 것이 원인이었다. 4(키트의 Tail 시험
> 넷이 beat와 리빌드를 못 가름)도 같은 날 넷 다 `WaitOnBeat`로 바꿔서 뺐다. 6(`macrotext_spec`이 `EmitMacroTextArg`를
> 베껴 잼)도 같은 날 `BuildMacroTextEntries`가 내는 글을 직접 재게 바꾸고 `bakeFixed`를 지워서 뺐다. 이것도 같은 규칙을
> 두 곳에 적어 둔 것이었다. 5(조건끼리 모든 상태를 덮는 키도 beat에 오름)도 같은 날 고쳐서 뺐다. 그대로 두는 길은
> 소유자가 받지 않았다. `IsAlwaysOurs`가 앞선 "우리 것" 항목들을 합쳐서, 판정 아이템 자신의 열로 묻는다. 7(수동
> 스위치의 `[$x]`·`[no$x]` 키도 beat에 오름)도 같은 날 고쳐서 뺐다. 정의된 스위치는 수동이든 계산식이든 읽는 곳에서
> 늘 켜짐 아니면 꺼짐이라, 그 열은 이제 두 칸이다. "설정 안 됨" 칸은 정의 없는 이름에만 남는다.
> 8(마스크 조건의 범위 밖 비트를 누름과 loop가 다르게 읽음)과 11(빈 `conditions.units`를 접지 않음)은 2026-10-09에 뺐다.
> `SanitizeAction`(`sanitizing-actions-with-one-function.md`)이 불러올 때와 가져올 때 범위 밖 비트를 잘라 내고 빈 `units`를
> 접는다. 메뉴는 둘 다 만들지 않는다.
> 10(메뉴의 "끄기" 칸이 `disabled = false`를 씀)도 2026-10-09에 고쳐서 뺐다. 메뉴의 `ActionValues.Set`이 `disabled`의
> `false`를 nil로 접고, 확인 장치(`tests/canonical.lua`)도 이제 그 값을 잡는다(`sanitizing-actions-with-one-function.md`
> 7절 4번, `debind-6c`).
> 13·14·15는 2026-10-09에 다루지 않기로 하고 `0-IDEAS.md`로 옮겼다(소유자). 왜 지금 안 하는지와 무엇이 바뀌면 다시
> 보는지는 거기 있다.
> 12(확인 장치가 불러온 레이어만 봄)도 같은 날 고쳐서 뺐다(`debind-6c`). `tests/canonical.lua`가 불러온 레이어에 더해
> `DebindVars.layers`의 모든 칸, 아직 안 붙은 이 캐릭터의 칸, 모든 캐릭터의 `pendingActions`를 훑고, 찾은 것마다 자리를
> 같이 적는다. 표가 있어야 할 자리의 다른 값, 이름 밑이나 구멍 너머의 원소도 알린다. 장치가 그 자리들에 닿는지는
> `canonical_spec`이 묻는다.
> 9(사다리 단계가 지금 판의 표를 읽음)도 같은 날 고쳐서 뺐다(`debind-6c`). 사다리의 단계마다 자기 판의 표, 타입 이름,
> 비트를 직접 든다(`_AT_N`). 비교하는 값도 쓰는 값도 그렇다. 페이로드의 같은 단계(`RenameManifestSwitchFields`)와 옛 설정
> 가져오기의 `/click` 고치기(`RepairLegacyClickTargets`)도 같다. 규칙은 `MigrateLayer` 머리주석에 있다. 이미 어긋나 있던 것이
> 둘이었다. 1 -> 2 단계는 지금 표가 `unitframe`이라 부르는 개체창 유닛을 1판 이름 `hover`로 묻지 못해 옮기지 않았다.
> 6 -> 7 단계가 읽던 표에는 그 뒤에 더해진 `dispel2`가 들어 있었다. 6판 데이터에는 없는 타입이라 결과는 같았다. 단계가
> 부르는 지금 코드의 함수는 크기가 다른 일이라 16번으로 따로 뒀다.
> 16(사다리 단계가 지금 코드의 함수를 부름)도 같은 날 고쳐서 뺐다(`debind-6c`). 원칙은 소유자가 냈다. 옛 판에서 유효했던
> 값은 사다리를 타는 동안 그대로 가고, 그 값을 못 쓰게 된 판으로 넘어가는 단계에서만 지워지거나 바뀐다. 단계가 부르던
> 함수는 그 판의 것을 `Migration.lua`에 든다(`UnitConditionAt5`·`At7`, `UnitFrameConditionAt5`, `RenameUnitInMacroTextAt7`).
> 매크로 본문의 유닛 이름 바꾸기는 사다리만 쓰던 것이라 `MacroText.lua`에서 옮겨 왔고, 그쪽에는 남지 않았다. 앞의 둘은
> 바인딩을 짓는 쪽에 지금 판이 따로 남는다. 그것은 `cleaning-up-old-shapes-in-the-unreleased-step.md`가 다룬다.
>
> 쓴 세션: `debind-45` (세션 ID `69a358ab-115a-49d9-9681-65106e3c7003`). 9는 `debind-3e`
> (세션 ID `9c6ce919-05ff-4e0d-aa1f-839f97dff70f`). 10~12는 `debind-32`
> (세션 ID `01cfef58-000e-45b7-b719-95b834c3e734`). 13~15는 `debind-4b`가 `debind-6c`의 보고에서 옮겼다
> (세션 ID `606704f4-0b90-4e5a-93e4-cdefc063f074`). 16·17은 `debind-6c`(세션 ID `21c5d56d-a7ef-49e7-b1df-24fc109c27b2`). 17은 `debind-af`
> (세션 ID `d9fbd825-1a2a-44c4-98fa-a5173c039ed5`)가 고쳐 썼고, 18도 썼다. 18을 고치고 19를 쓴 것은
> `debind-ad`(세션 ID `4dd4a7d4-8e9a-47fe-908a-4d6527a8df8f`). 20은 `debind-04`
> (세션 ID `c195d036-99e0-4d57-8c7f-d9e7b8854a90`). 21~24는 `debind-8b`
> (세션 ID `06c810c6-7166-45fe-8523-7772054e44c7`). 23은 `debind-0c`
> (세션 ID `e002ef3e-7d82-4ad9-9c5f-058cf101fabc`)가 고쳐 썼다. 26은 `debind-22`
> (세션 ID `7c60baa5-ae9a-43d2-b936-9fbbec3b4a93`). 27은 `debind-57`
> (세션 ID `aecb00ec-86ac-42bd-a8f0-a5e8e03f5d9c`).

다른 일을 하다 찾은 결함이다. 그 일의 범위가 아니라 여기 따로 둔다.

## 20. 기본값(끔)으로 내보내는 레코드를 고정하는 골든이 없다

찾은 곳: `045ab49`의 리뷰(2026-10-11, `debind-04`). 그 커밋이 `giveBackWhenNoActionRuns`의 기본값을 끔으로 바꿨다
(`turning-the-give-back-default-off.md`).

**지금:** emit 골든 둘(`emit-golden.txt`, `emit-shipped-golden.txt`)은 `emit_fixture.lua`를 옵션 켬으로 지은 결과다.
그래서 옵션을 안 건드린 사용자가 내보내는 레코드는 어느 골든도 고정하지 않는다. 끔에서만 타는 길이 둘 있다.
`WithBlocks(bindingArray, false)`가 붙이는 BLOCK 끝, 그리고 `KeysOnLiveLayers`로 쥐는 키다(둘 다 `UpdateBindings.lua`의
키 루프). 이 길의 바이트가 바뀌어도 빨개지는 것은 `loopoff_spec.lua`의 사례들뿐이다. 그 파일이 픽스처 전체에 묻는
것은 "꼬리 없이 키 레코드를 든 키는 모두 우리 것"이라는 한 가지다.

**바꾸기 전에도** 끔 쪽 골든은 없었다. 새로 생긴 구멍이 아니라, 기본값이 그쪽으로 옮겨 가 무게가 달라진 것이다.

**고치는 길:** 같은 픽스처를 끔으로 한 번 더 지어 골든을 둘 더 둔다(작업 트리용과 `--shipped`용). 켬 골든은 판정
루프를 고정하므로 그대로 둔다.

## 22. restricted 쪽에 읽는 곳이 없는 표가 셋 있다

찾은 곳: 21과 같다.

- `MacroMap`(`SecureBindings.lua:62`): 선언만 있다. 쓰는 곳도 읽는 곳도 없다.
- `OldStates`(`SecureBindings.lua:272`): `ClearPreviousBindings`가 리빌드마다 `States`를 통째로 복사해 넣는다
  (`UpdateBindings.lua:137-140`). 읽는 곳이 없다.
- `DelegateFrameNames`(`Debind.lua:20`): delegate 프레임을 만들 때마다 쓴다(`Debind.lua:128`). 읽는 곳이 없다.

`Debind/`, `DebindDev/`, `tests/` 전체에서 찾았다. emit 골든 둘에는 쓰는 줄이 그대로 찍혀 있으므로, 지우면 골든도 같이 움직인다.

**고치는 길:** 셋 다 지운다. `OldStates`는 리빌드마다 드는 복사 비용도 같이 사라진다.

## 26. 카멜롯 주문 도구가 기록이 적은 계정을 읽을 수 있다

찾은 곳: 카멜롯 프로브를 `!!DebindBench`로 옮긴 변경의 리뷰(2026-10-13, `debind-22`).

**지금:** fetch·build 도구(`tools/lib/camelot-probe-record.js`의 `findRecord`)는 경로를 안 주면 카멜롯 계정들의
`!!DebindBench.lua` 중 프로브 전역이 든 것 가운데 가장 최근에 바뀐 것을 읽는다. 프로브는 카멜롯에 로그인할 때마다 그 전역을
만들므로, 그 조건은 기록을 `forget`한 계정만 거른다. 그래서 마지막에 기록이 적은 계정으로 놀았으면 그 계정이 읽히고, fetch는
트레이너와 책에서만 오는 주문이 빠진 목록을 경고 없이 쓰고 버전을 올린다. 옮기기 전(`DebindCamelotProbe.lua`)에도 같았다.

**고치는 길:** 기록을 가진 파일이 둘 이상이면 멈추고 경로를 받는다. 프로브가 로그인 때 스스로 돌지 않게 바뀌면 기록은 켠
계정에만 생기므로, 그 결정과 같이 본다.

## 27. `tests/run.lua --shipped`가 보통 패스보다 2초 넘게 느리다

찾은 곳: 검사를 이름으로 고르게 한 변경의 첫 측정(2026-10-13, `debind-57`, `choosing-which-checks-run.md`의 0단계).

**지금:** 같은 스펙 목록을 도는데 `lua5.1 tests/run.lua`는 3.9초 안팎, `--shipped`는 6.1초 안팎이었다(각각 세 번 재서
3899·3896·3947ms와 6176·6148·6100ms). `--shipped`는 `--@debug@` 블록이 빠져 읽는 줄이 오히려 적다. `specs` 이름이 두 패스를
동시에 돌리므로 그 이름의 시간은 느린 쪽이 정한다.

**짐작:** `--@debug@` 블록을 잘라 내는 일이 애드온을 읽을 때마다 돌고, 스펙마다 애드온을 새로 읽는다. 확인하지 않았다.

**고치는 길:** 먼저 어디서 시간이 드는지 잰다. 짐작이 맞으면 파일마다 잘라 낸 결과를 한 번만 만들어 두고 다시 쓴다.

## 28. 전문화가 nil일 때를 대비한 보험이 절반만 걷혔다

찾은 곳: 리빌드 이유 커밋 1(`57c646d`)을 새 CLAUDE.md의 "쉬운 길" 기준으로 다시 본 자리(2026-10-14, `debind-04`).

**지금:** 그 커밋이 `CanBuildBindings`의 `"spec"` 거절과 `Events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED`의 0.05초 재시도를
걷었다. `GetSpecialization()`은 API 문서에서 nil을 주지 않고(`Nilable = false`), 첫 로그인과 전투 중 재접속을 잰 프로브도
nil을 본 적이 없다(`what-the-game-has-ready-at-login.md`). 빌드는 이제 이 전제 위에 서 있다. 그런데 같은 보험이 다른 자리에
남아 있어서, 한쪽은 nil이 없다고 전제하고 다른 쪽은 nil에 대비한다.

- `or 0`: `Profile.lua`의 `ActiveOverrideLayers`, `EnumerateProfileLayers`, `EnumerateAllProfileLayers`, `Spells.lua`의
  `EnsureWalked`, `Conditions/Talents.lua`의 메뉴 이름.
- nil 갈래: `Conditions/Specs.lua`의 `SpecConditionHolds`(nil이면 false), `SpecSpells.lua`의 `CurrentEntry`(`index and`).
- `EnumerateProfileLayers`의 머리주석이 `or 0`을 남긴 이유로 XML을 읽는 길(`DebindResultPanelMixin:OnLoad`)을 든다. 그 길도
  첫 로그인에서 nil이 아니라 1을 받는다(29).

**고치는 길:** 보험을 모두 걷거나, 남길 자리마다 nil이 오는 경우를 따로 세운다. 어느 쪽이든 한 가지 전제로 맞춘다.

## 29. 결과 열이 `PLAYER_LOGIN` 전에 전문화를 읽는다

찾은 곳: 28과 같다.

**지금:** `DebindUI.xml`이 읽힐 때 결과 열(`DebindResultPanel`)의 `OnLoad`가 `Refresh` → `RefreshKeyboard` →
`BuildKeyboardElements` → `EnumerateAllProfileLayers()`를 부르고, 이 함수가 `GetSpecialization()`을 읽는다. 첫 로그인에서 그
값은 `PLAYER_LOGIN` 전까지 1이다(`what-the-game-has-ready-at-login.md`). 프로필도 아직 올라오기 전이라 지금은 순서에만 쓰이고
화면에 남지 않는다. 다만 소유자가 정한 "`PLAYER_LOGIN` 전에는 게임 상태를 읽지 않는다"(`giving-every-rebuild-a-reason.md`
2-5)에 어긋나는 자리로 남아 있다. 같은 규칙으로 커밋 1이 `BindDerivedTables`의 `ApplySwitchResets`를 뺐고, 그 자리를 지키는
스펙(`switch_spec`의 "loading the profile asks nothing the login has not settled")은 `InitDB`만 본다.

**고치는 길:** 결과 열이 로드 때 그리지 않고 로그인 뒤 첫 갱신을 기다린다. 다른 UI 파일의 `OnLoad`도 같은 눈으로 훑는다.
