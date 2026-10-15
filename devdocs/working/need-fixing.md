# 고칠 것

> 상태: 열린 항목은 20, 22, 26, 27, 28, 29, 30, 31, 32, 33, 34~79다. 다음 결함이 올 자리라 비어도 `working/`에 둔다.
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
> (세션 ID `aecb00ec-86ac-42bd-a8f0-a5e8e03f5d9c`). 30·31은 `debind-0c`(각 항목의 "찾은 곳"). 32는 `debind-54`
> (세션 ID `0c9f1838-cc2c-4275-9a92-5d0be0aaf8dc`). 33은 `debind-6e` (세션 ID `f3689bad-5c73-4c36-8b20-43fe8b0920d8`). 34~60은 `debind-0b`
> (세션 ID `4bce1656-9eaa-4686-ad39-3bd48bbc4820`). 61~79는 `debind-bb` (세션 ID `0474cbe8-911b-4d07-b575-53cf597835ae`).
> 30~33은 리빌드 이유 작업 트리(`worktree-update-bindings-reasons`)에서 찾았고, 그 작업이 멈춘 뒤 `main`에 해당하는 형태로 옮겼다.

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

## 30. 키 그룹을 짓는 규칙이 두 벌 적혀 있다

찾은 곳: 리빌드 이유 커밋 2에서 왼쪽 열이 빌드 결과를 무엇까지 읽는지 끝까지 따라간 자리(2026-10-14, `debind-0c [f09e9e]`,
`debind-0c [548058]`이 의견을 냈다).

**지금:** 키 그룹을 세우는 곳이 셋이다. 왼쪽 열(`BuildKeyboardElements`가 그룹을 정렬하고 `CollectActionsForKey`·`MakeRow`가
행을 짓는다), 오른쪽 목록의 키 정렬(`CompareByKey`), 저장소 탭의 키 보기(`BuildPreviewKeyGroups`, `MakeOrderRecord`와
`CompareByKey`). 그룹의 순서 규칙(도착분은 내 것 뒤, 키 순서는 `CompareKeys`, 도착 번호 순, 키 없는 것은 맨 뒤 이름순)이
`BuildKeyboardElements`의 정렬과 `CompareByKey`에 따로 적혀 있다. 한쪽만 고치면 왼쪽 열과 저장소가 같은 키를 다른 차례로 세운다.

**고치는 길(소유자):** 그룹을 짓는 함수 하나가 세계를 인자로 받는다. 지금 이 캐릭터의 살아 있는 세계와 그 밖(다른 전문화, 다른
캐릭터의 칸, 받은 문자열)을 가른다. 그 밖의 세계에서는 "지금 이 세계에서 도는가"를 묻는 판정(`unreachable`, `noSpell`)을 묻지
않는다. 인자가 가르는 것은 그것뿐이다. `MakeRow`가 이미 `offWorld`로 그 둘을 건너뛴다.

## 31. 창 밖의 화면이 창에 자기 상태를 직접 밀어 넣는다

찾은 곳: 리빌드 이유 커밋 2에서 신호를 발행·구독으로 정리하며, 창 밖의 파일이 창의 패널을 부르는 자리를 모두 훑은 자리(2026-10-14,
`debind-0c [548058]`이 훑고 `debind-0c [f09e9e]`가 확인했다).

**지금:** 둘이 "무엇을 하라"는 명령이 아니라 "내가 이렇게 됐다"는 통지인데, 받는 쪽을 직접 부른다.

- `SpellPicker.lua`의 `UpdateReplaceState`가 `DebindFrame.OverviewPanel.PortraitRow.AddPortrait:SetSelectedState(...)`로 창의 [+]
  버튼에 자기가 떠 있는지와 바꾸기 모드인지를 넣는다.
- `SettingsTab.lua`의 패널 `OnShow`/`OnHide`가 창의 `Bg`와 `TopTileStreaks`를 숨기고 보인다.

**고치는 길:** 선택 창은 자기 상태가 바뀐 것을 발행하고 [+] 버튼이 구독한다. 창의 장식은 어느 탭이 서 있는지 아는 창이 탭을 고를 때
스스로 정한다. 신호를 모아 둘 코어 레지스트리는 `giving-every-rebuild-a-reason.md` 3절의 설계다.

## 32. 스위치 이름을 바꾸면 오른쪽 칸이 고른 레이어를 잃는다

찾은 곳: 리빌드 이유 커밋 2a의 네 번째 리뷰(2026-10-15, `debind-54`, `debind-0c [548058]`이 의견을 냈다). 2a가 만든 것이 아니라는
것을 `debind-79`가 `main`의 코드로 확인했다.

**지금:** 스위치 탭에서 레이어를 고른 채 이름을 바꾸면, 오른쪽 칸이 고른 레이어를 잃는다. `RenameSwitch`가 그 자리에서
`OnSwitchesChanged`를 쏘고, 패널이 목록을 다시 짓는다(`RefreshRows`). `ResolveSelection`이 옛 이름이 없어진 것을 보고 다음 이름으로
옮기며(`SetSelection`) `layerID`를 그 스위치의 이긴 레이어로 바꾼다. 그 뒤 `OnRenameClick`의 콜백은 `selectedName`만 새 이름으로
되돌려, `layerID`는 다른 스위치의 이긴 레이어에 남는다.

`RenameSwitch`를 부르는 곳은 `ShowRenameSwitchBox` 하나다. `MergeSwitch`를 부르는 곳은 삭제 확인 창의 병합 메뉴 하나이고, 지는
쪽이 지워지면 같은 `ResolveSelection`이 정렬상 다음 이름으로 옮긴다.

**고치는 길:** 목록을 다시 짓기 전에 `selectedName`이 새 이름으로 옮겨져 있어야 한다. 그러면 `ResolveSelection`이 새 이름을 찾고
`layerID`를 건드리지 않는다. 병합 뒤에 이긴 쪽으로 갈지는 이 항목을 고칠 때 소유자가 정한다.

## 33. 단축키 지정 모드가 [완료] 말고도 커밋으로 끝나고, 모드 중에도 다른 문이 배치를 쓴다

찾은 곳: 리빌드 이유 커밋 2a의 네 번째 리뷰를 고치다가, 모드 중에 배치(`key`, `seq`, `arrivalID`)를 쓰는 길을 모두 훑은
자리(2026-10-15, `debind-6e`. `debind-0c [548058]`과 `debind-54`가 확인했다).

**지금:**

- 커밋으로 끝나는 길이 넷이다. 오버레이의 [완료], 초상화 줄의 토글 다시 누르기(`ToggleBindMode`), X 버튼이나 창 토글
  명령(`Public.lua`)으로 창 닫기(`CloseWindow` -> `OnHide` -> `SetBindingMode(false)`), 스펠 피커 검색창에 포커스 주기
  (`CancelKeyCapture`). 마지막은 이름과 달리 커밋이다. `HandleEscape`에서 같은 실수를 이미 한 번 고쳤다.
- 되돌리며 끝나는 길은 오버레이의 [취소]와 ESC(`HandleEscape` -> `CancelBindMode`) 둘이다.
- 오버뷰를 떠나도(`SelectPanel`, 패널 탭과 설정 버튼) 모드가 끝나지 않는다. 그 사이 저장소 탭의 [추가 후 수락]이 키를
  쓴다(`ApproveArrivals` -> `SetKeyForActions`).
- 모드 중에도 열려 있는 문이 둘이고, 확인하지 않은 것이 하나다.
  - 들어가기 전부터 떠 있던 확인 창. `SetBindingMode(true)`는 `CloseActionWindows`만 부르므로 삭제, 중복 제거, 거절 확인 창과
    `DEBIND_UNBIND_SCATTERS`, `DEBIND_KEY_GROUP_CONFLICT`, `DEBIND_APPROVE_ALL_OCCUPIED`에 모드 중에 답할 수 있다.
  - 추가 모드의 스펠 피커. 들어갈 때 닫히지 않고(`CloseActionWindows`는 바꾸기 모드만 닫는다) [+]로 모드 중에도 열린다.
  - **확인하지 않음: 키 머리글의 우클릭 메뉴.** 코드에는 막는 검사가 없다. `DebindKeyHeaderMixin:OnClick`은 모드 중에 선택만
    건너뛰고 메뉴를 연다. 그런데 머리글은 왼쪽 열(`DebindResultPanel`)에 서고, 모드 동안 `BindOverlay`가 그 열을 마우스째 덮는다
    (`DebindUI.xml`, 레벨은 ScrollBox보다 10 위, `DebindResultPanelMixin:OnLoad`). 그래서 클릭이 실제로 머리글에 닿는지는 게임에서
    확인하지 않았다. 처음 이 항목을 쓸 때는 머리글이 오른쪽 목록에 있는 줄로 잘못 알고 열린 문으로 적었다(`debind-0b`가 바로잡았다).

**고치는 길(소유자):** 블리자드의 빠른 단축키 지정과 같은 규칙이다. 그쪽은 [확인]만 저장하고, ESC는 `LoadBindings`로
되돌린다(`QuickKeybind.lua`).

- [완료]만 커밋한다. 그 밖에 모드가 끝나는 길은 전부 되돌린다. 오버뷰를 떠나는 것과 창을 닫는 것도 그렇다.
- 모드 중에 토글을 다시 누르면 아무것도 하지 않는다.
- 스펠 피커는 모드에 들어갈 때 닫고, 모드 중에는 열리지 않는다. `CancelKeyCapture`를 부르는 곳이 피커 하나라 그 함수도 없어진다.
- 되돌리는 것은 배치뿐이라 지운 액션은 돌아오지 않는다. 그래서 액션을 지우는 문(떠 있던 삭제·중복 제거·거절 확인 창, 그리고
  닿는다면 머리글 메뉴의 거절)은 모드 중에 닫혀 있어야 "되돌리면 들어올 때 그대로"가 성립한다.

**고칠 때 놓치기 쉬운 것:**

- 모드를 끝내는 호출은 `SetBindingMode(false)`가 넷(창의 `OnHide`, [완료]의 XML `OnClick`, `ToggleBindMode`, `CancelKeyCapture`)이고
  `CancelBindMode`가 둘([취소]의 XML `OnClick`, `HandleEscape`)이다. 하나라도 남으면 그 길이 커밋으로 남는다.
- 오버뷰를 떠나는 문은 패널 탭(`DebindPanelTabMixin:OnClick`)과 톱니바퀴(`DebindOptionsButtonMixin:ToggleSettings`) 둘이다.
  다른 `SelectPanel` 호출은 전부 오버뷰로 들어오는 쪽이다.
- **다른 애드온의 `CloseSpecialWindows`가 창을 쓸어 내리는 것은 떠나는 것이 아니다.** `OnHide`가 `closeAt`으로 가려 창을 다시 세우고
  모드를 그대로 둔다. kit의 `Escape.lua`가 이것을 지킨다. 창이 숨는 것을 모두 되돌림으로 바꾸면 스펠북을 여는 것만으로 모드가 풀린다.
- 모드 중에 배치를 쓰지 않는 것으로 확인한 길이다. 다시 훑지 않아도 된다. 드롭과 스펠 피커·아이콘 선택기의 추가는 키 없는 액션을
  만든다(카탈로그의 `props`는 이름, 아이콘, 유닛뿐이다). 왼쪽 열(키 묶음과 순서 줄, `DebindResultPanel`)은 `BindOverlay`가 덮고, [Pending]은 모드 중에 꺼지며
  (`IsCapturingKey`), 행의 클릭과 키는 모드가 먹는다. 스위치 탭(이름 바꾸기, 병합, 삭제)과 설정 탭은 배치를 쓰지 않는다.
- 지금의 규칙을 적은 곳은 같이 고쳐야 한다. `SetBindingMode`의 "여기로 오는 것은 전부 커밋이다", 창 `OnHide`의 "Bind mode
  ended and took `bindEdits` with it", `DebindUI.xml`의 [완료]·[취소] 주석, 핸들러가 없어지는 스펠 피커 `OnEditFocusGained`의 주석이다.
- 되돌리기는 모드 중에 편집한 액션만 되돌린다(`bindEdits`). 키를 빼면(ESC) 떠나는 그룹이, 키를 주면 들어가는 그룹이 다시
  매겨지므로, 이웃의 번호까지 들어올 때 그대로 돌려놓아야 한다. 모드에 들어갈 때 모든 레이어의 배치를 찍어 두고 되돌리는 설계가 리빌드 이유 작업 트리
  (`worktree-update-bindings-reasons`)의 `SnapshotKeyPlacements`에 있다.
- 토글은 툴팁이 모드 중에 `BIND_MODE_STOP`("Done")을 보인다(`UpdateBindModeButton`). 누르면 아무것도 안 하게 되면 이 글이 거짓이 된다.
  `BIND_MODE_DESC`는 "Selecting and the right-click menu pause while it is on"이라 약속한다. 머리글 메뉴에 클릭이 닿는다면 그것을 어긴다.
- kit의 `Menus.lua`("the portrait toggle turns the mode on and off")는 토글로 모드를 끄는 것을 잰다. 케이스 여럿이 정리
  (`AddTeardown`)에 `SetBindingMode(false)`를 쓰는데, 이 호출의 뜻이 바뀌면 정리가 커밋이 되는지 되돌림이 되는지 다시 봐야 한다.

## 34~60을 찾은 곳

UI 개편 0단계의 조사(`listing-what-the-ui-does-now.md`, 저장소에 커밋하지 않고 `.zzz/ui-v2/`에 둔다)에서 UI 파일 전부를 줄마다 읽다가 찾았다(2026-10-15, `debind-0b`). 항목마다
읽은 리더가 적은 코드 경로를 이 세션이나 검증 에이전트가 다시 따라가 확인했다. 화면에서 본 것은 하나도 없다. 화면에 어떻게
보이는지가 게임에 달린 항목은 그렇다고 적었다. 고치는 길은 적지 않았다. 그 조사는 판정(2-2) 전이라 무엇을 바꿀지 정하지 않는다.

## 34. 레이어 탭을 한 번 누르면 같은 소리가 두 번 요청된다

**지금:** `DebindTabMixin:OnClick`(`DebindUI.lua:1752`)이 다른 탭이면 `PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN)`(`:1760`)을 부르고
`DebindFrame:SetTab(id)`(`:1765`)로 간다. `SetTab`의 첫 줄(`:4111-4112`)이 같은 `PlaySound`다. `SetTab`의 다른 호출자
`GoToAction`(`:3713`)은 첫 호출 없이 온다. 두 소리가 겹쳐 들리는지는 게임에서 보지 않았다.

## 35. 키 없는 덩어리의 머리글을 우클릭하면 메뉴 없이 선택만 바뀌고 액션 위의 창이 닫힌다

**지금:** 그 덩어리에 도착분이 없을 때다. `DebindKeyHeaderMixin:OnClick("RightButton")`(`DebindUI.lua:1452`) → 지정 모드가 아니면
`SelectGroupForMenu`(`:5380-5382`)가 `Selection.PickGroup`(덩어리 전체)과 `CommitSelection`(`:3518-3527`)을 부른다. 커밋은
`CloseActionWindows`(`:3501-3511`)로 키 지정 창을 숨기고 매크로 창을 닫고(그 `OnHide`가 본문을 저장, `:6698-6712`) 바꾸기 모드
피커를 숨긴다. 그다음 `OpenKeyGroupMenu`가 `HeaderMenuActions`(`:1505-1507`: `key == nil`이고 도착분이 없으면 nil)를 보고 메뉴 없이
돌아간다. 툴팁은 같은 판정으로 우클릭 줄을 빼므로(`:1557-1559`) 메뉴가 없다는 것은 말하지만, 누르면 선택이 바뀌는 것은 말하지 않는다.

## 36. 여러 액션을 옮기거나 복사하면 액션마다 동기 리빌드와 목록 다시 짓기가 돈다

**지금:** 메뉴의 Move/Copy(`Menus/DropDownMenus.lua:197`) → `MoveActions`(`DebindUI.lua:887`)가 액션마다 `MoveAction`(`:893`)을 부르고,
그때마다 `ActionsChanged({ action })`(`:865` → `Profile.lua:2636-2638` `UpdateBindings(REBUILD.ACTIONS)`, `ACTIONS`는 `SYNC`에 들어
있어 그 자리에서 짓는다, `UpdateBindings.lua:743`, `:878-880`)와 `DebindLayerPanel:Refresh(true)`(`DebindUI.lua:868`)가 돈다. 같은
파일의 묶음 삭제는 한 번으로 모은다(`:587-589`). 걸리는 시간은 재지 않았다.

## 37. 지정 모드 중에 주문 선택 창으로 지금 탭에 넣으면 선택이 생긴다

**지금:** 33이 모드 중에 열린 문으로 적은 추가 모드 피커에서 이어지는 일이다. `SetBindingMode(true)`는 선택을 비우지만 추가 모드
피커는 닫지 않는다(`DebindUI.lua:3508`). 피커 행 좌클릭(`SpellPicker.lua:189`) → `AddNewAction`이 목적지가 지금 레이어면
`self.LayerPanel:SetSelectedAction(action)`(`DebindUI.lua:3775`)을 모드 검사 없이 부른다. 새 매크로 길도 같다(`:4516` → `AddNewAction`,
그 뒤 `DebindMacroFrame:Open`의 `SetSelectedAction` `:6667`). `GoToAction`은 모드 중에 선택을 건너뛰고(`:3723`), 그 주석(`:3719-3720`)은
"여기서 막는 이유는 이 함수가 **유일한 통로**이기 때문이다"라고 적는다. 놓기에는 맞고(`OnReceiveDrag`는 늘 `GoToAction`으로 끝난다,
`:4276`), `AddNewAction`의 같은 탭 갈래에는 맞지 않는다.

## 38. 이름·아이콘 선택기에 저장 안 된 변경이 있을 때 주문 선택 창으로 넣기

**지금:** 피커는 잠금 목록에 없다(`UpdateButtons` `DebindUI.lua:3985-3989`). 다른 탭으로 넣으면 `AddNewAction`이 액션을 넣고
`ActionsChanged`/`Refresh`까지 한 뒤(`:3749-3761`) `GoToAction`(`:3772`)을 부른다. 그 첫 줄 `TryCloseAnyDialog()`(`:3697`)가
아이콘 선택기 `Close()`(`:4552-4558`, Edit 모드이고 이름이나 아이콘이 다름)에서 "Confirm current change first."와 false를 받아
돌아간다. 액션은 들어갔고 창은 그 탭으로 옮겨 가지 않으며, `ScrollActionIntoView`, `Update`, `ShowTailNoticeFor`는 돈다. 같은 상태에서
지금 탭에 넣으면 `SetSelectedAction`(`:3775`) → `CommitSelection` → `CloseActionWindows` → 매크로 창 `OnHide`(`:6704-6705`)의
`DebindIconSelectorFrame:Close(true)`가 입력한 이름과 아이콘을 말없이 버린다.

## 39. 키 지정 창으로 도착분을 받으면 선택이 그려지지 않는 행에 남는다

**지금:** 필터를 [Not Accepted Yet] 하나만 켠 때다. 키 지정 창에서 키를 주거나 [Unbind key]를 누르면 `GiveKeyGroupTheKey`
(`DebindUI.lua:5882`) → `ApplyKeyGroupMove` → `MoveKeyGroupToKey` → `SetKeyForActions`(배지를 뗌, `Profile.lua:3346`), 또는
`ReleaseAndRebuild(actions, true)`(`DebindUI.lua:6021-6026`, `TakeBadgesOff`)를 지나 `RebuildAfterKeyGroupChange`(`:5812-5853`)로
끝난다. 여기에는 `PruneSelectionToBinFilter`가 없다. 배지가 떨어진 행은 `keyed`/`unkeyed`로 판정되는데 둘 다 꺼져 있어 양쪽
목록에서 빠지지만, 프로필에는 남아 있으므로 `Refresh`가 선택을 놓지 않는다(`:3464-3473`). 같은 일을 `SetActionKey`(`:5755-5760`)와
`ApproveArrivedActions`(`:977-986`)는 가지치기로 막는다.

## 40. `$스위치` 검색이 키 없는 액션을 못 찾는다

**지금:** 키 그룹은 `KeyGroupPasses`(`DebindUI.lua:5092-5098`)가 `ActionNamesSwitch`로 스위치 이름을 묻는다. 키 없는 덩어리의
거르기(`:5206-5216`)는 필터와 `NameMatchesSearch(이름)`만 본다. 거기서 빠진 행은 `visible`에 들지 않아 오른쪽 목록에도 그려지지
않는다(`:3427`). 스위치 탭의 참조 수(`CountSwitchReferences`, `Profile.lua:1533-1546`)는 키 없는 액션도 센다. 주석 `:5082`는
"A switch's name finds everything that waits on it"이라 적는다.

## 41. [Replace] 확인창이 지워지는 설정의 일부만 말한다

**지금:** `ReplaceLostSettings`(`DebindUI.lua:6167-6195`)는 `TARGET_UNIT`(대상을 못 가지는 타입)과 `CONDITION_KNOWN`만 든다. 실제 쓰기
`SetActionEntry`(`Profile.lua:3519-3547`)는 `pinnedSpell`(Spell Rank)을 늘 지우고(`:3527`), `DropFieldsTheTypeCannotHold`(`:2527-2565`)로
`skipWhenUnusable`(Spell to Cast)을 `SPEC_RESOLVED_TYPES` 밖의 타입에서, `noTargetMassRez`/`battleRezOutOfCombat`(Resurrect Options)을
부활이 아닌 타입에서 지운다(`tests/replace_spec.lua:138-153`이 뒤의 둘을 단언한다). 메뉴의 `REPLACE_ACTION_DESC`(`Locales/enUS.lua:2115`)는
"Anything set on it that the new one cannot use is removed, and you see what goes before anything changes."라고 약속한다.

## 42. 전환으로 연 매크로 창을 [Edit this Custom Macro]로 다시 열면 [Cancel]이 [Revert]가 된다

**지금:** 전환(`Menus/ActionMenuItems.lua:88-98`)은 `DebindMacroFrame:Open(action, cancelFunc)`로 연다. 창이 떠 있는 채 같은 행을
우클릭하면 선택이 그대로라 아무것도 닫히지 않고(`DebindUI.lua:3534-3541`, `TryCloseAnyDialog`는 매크로 창을 건드리지 않음 `:329-334`),
메뉴에 [Edit this Custom Macro](`ActionMenuItems.lua:107-120`)가 선다. 누르면 `Open(action)`이 cancelFunc 없이 돌아
`macroCancelFunc = nil`(`:6674`) → `UpdateRevertButton`(`:6770-6780`)이 `MACROFRAME_REVERT`를 단다. 원래 액션을 쥔 클로저는 더 이상
아무도 들지 않아, 전환 전으로 돌아갈 길이 사라진다.

## 43. 초상화 템플릿의 마스크가 없는 `$parent.Icon`에 걸린다

**지금:** `DebindUI.xml:645-653`의 `MaskTexture`가 TOPLEFT/BOTTOMRIGHT를 `relativeKey="$parent.Icon"`에 건다. 템플릿에는 `Portrait`,
`Frame`, `UnselectedFrame`(두 번, `:658`과 `:666`, 뒤가 앞의 키를 덮음), `Highlight`만 있고 `Icon`이 없다. 이 템플릿을 쓰는 일곱 곳도,
`DebindPortraitMixin`(`DebindUI.lua:1895-1910`)도 `Icon`을 만들지 않는다. `tools/check-xml.js:308-311`은 못 찾는 키를 건너뛴다
("Not here means not judged"). 앵커 없는 마스크가 화면에 무엇을 그리는지는 게임에서 보지 않았다.

## 44. 행의 문제 툴팁 차례표에 `CASTING`, `CONDITION_KNOWN`, `CONDITION_COMBAT`이 없다

**지금:** `AddIssueMarkToTooltip`이 문제를 `ISSUE_ORDER`(`ActionTooltip.lua:1067-1076`)로 정렬하고, 없는 label은 맨 뒤로 보낸다. 실제로
쓰이는 label 가운데 `CASTING`(`Issues.lua:844`, `:847`), `CONDITION_KNOWN`(`:535`), `CONDITION_COMBAT`(`:935`)이 그 표에 없다. 메뉴가 그리는
차례는 Cast Options가 조건보다 위이고, 조건 안에서 KNOWN은 TALENT 다음, COMBAT은 SPELL_TO_CAST 다음이다(`Menus/DropDownMenus.lua:140`,
`:152-155`). 표 위의 주석(`ActionTooltip.lua:1055-1066`)은 차례가 메뉴를 따른다고 적고, 메뉴에 더하고 표에 안 더한 묶음은 엉뚱한 자리에
선다고도 적는다.

## 45. 액션 툴팁의 Units 블록에서 "@" 다음 유닛 줄들의 차례가 정해져 있지 않다

**지금:** `AddActionToTooltip`(`ActionTooltip.lua:657`)이 "@" 줄 다음의 유닛들을 `pairs(conditions.units)`로 돈다. 정렬이 없다. 같은 함수의
스위치 줄은 이름으로 정렬하고(`:935-946`) 그 이유를 주석으로 단다. 메뉴의 Units는 정해진 차례로 그린다.

## 46. 주문 선택 창이 `BAG_UPDATE_DELAYED`를 닫힐 때 풀지 않는다

**지금:** `OnShow`가 `BAG_UPDATE_DELAYED`를 등록하고(`SpellPicker.lua:618`), `OnHide`(`:644-651`)는 나머지 여덟 이벤트만 푼다. 한 번 연 뒤로는
창이 닫혀 있어도 가방이 바뀔 때마다 `ScheduleRebuild`가 돌고, 그 첫 줄 `ActionCatalog.Invalidate(source)`(`:692`)가 `IsShown` 검사(`:693`)보다
먼저 돈다. 화면은 바뀌지 않는다. 같은 파일의 주석 `:575`("이벤트는 **보이는 동안만** 듣는다")와 `:695-697`이 이것과 어긋난다.

## 47. 키 지정 창이 도착분 행의 키를 흰색으로 그린다

**지금:** 행마다의 키 칸(`KeyCapture.lua:145-157`)은 `HasRealKey(action)`(`:86-88`, `type(action.key) == "string"`)이면 흰색이다. 주석은
"A row that came in names the key it came in on ... Grey all the same"이라 적고 `type(action.arrivalID) == "string"` 갈래를 둔다. 그런데
`arrivalID`는 숫자로만 저장되고(`Profile.lua:41`), 다른 타입이 오면 `Sanitize.lua:220-221`이 액션을 버린다. 그 갈래에는 닿지 않고, 도착분은
들어온 키를 문자열로 들고 있으므로 흰색 갈래로 간다.

## 48. 저장소 탭에서 이름 대화상자 위에 붙여넣기·추가 대화상자가 열리면 ESC가 뒤의 것부터 닫는다

**지금:** 이름·설명 대화상자 `Open`(`StorageUI.lua:2468-2470`)은 추가·붙여넣기 대화상자를 닫는다. 붙여넣기 대화상자 `Open`(`:2398`)은 추가
대화상자만 닫고, 추가 대화상자 `Open`(`:2692`)은 아무것도 닫지 않는다. 그래서 이름 대화상자를 연 채 [붙여넣기]나 [Add to my bindings]를
누르면 둘이 같이 선다. ESC 사다리(`DebindUI.lua:3157-`)는 추가(`:3161`), 이름(`:3168`), …, 붙여넣기(`:3249`) 차례라, 붙여넣기 대화상자가
나중에 열렸어도 이름 대화상자가 먼저 닫힌다. 사다리의 주석(`:3166-3167`)은 "Opening it closes the add and paste dialogs, so it never
stands with either"라고 적는다. 둘이 겹칠 때 어느 것이 위에 그려지는지는 보지 않았다.

## 49. 저장소 탭에서 다른 항목을 고르면 이름 대화상자의 저장 안 된 글이 사라진다

**지금:** 이름·설명 대화상자는 항목 행의 우클릭 메뉴로 아무 항목에나 열린다(`StorageUI.lua:426`). 연다고 고른 항목이 바뀌지는 않는다.
`SelectEntry`(`:1545-1548`)는 고른 항목이 바뀌면 그 대화상자를 무조건 닫는다(`CloseDialog`). 대화상자가 어느 항목의 것인지는 보지 않는다.
대화상자가 든 항목만 닫는 `CloseFor(entry)`(`:2481`)는 있지만 이 자리는 쓰지 않는다. 주석(`:1543-1544`)은 고른 항목에 딸린 것이 함께
떠난다고 적는다.

## 50. Clique 프로필로 스냅샷을 만들지 못하면 공유 코드 이야기를 한다

**지금:** `OnCliqueProfileClicked`(`StorageUI.lua:2101-2109`)가 `StorePayload`의 실패 이유를 `REASON_TEXT`로 바꿔 채팅에 낸다.
`IMPOSSIBLE_PAYLOAD`는 `IMPORT_FAILED_DAMAGED`(`:83`)이고 그 글은 "That share code could not be read. It was most likely copied only part of
the way - copy the whole thing and paste it again."(`Locales/enUS.lua:2536`)이다. 이 길에는 공유 코드가 없다.

## 51. 추가 대화상자에 고를 것이 없을 때 이유를 말하지 않는다

**지금:** 체크한 액션이 전부 다른 클래스의 칸에 있으면 `AddChoices`(`DebindStorage/Import.lua:857-884`)가 일반·클래스·캐릭터 어느 것도 세우지
않는다. `DebindAddFrameMixin:Open`(`StorageUI.lua:2705-2712`)은 체크박스도 캐릭터 드롭다운도 숨긴 채 연다. 두 버튼이 꺼지는 것은 이 조사의
리더가 `Refresh`를 따라가 적은 것이고 이 세션은 `AddChoices`와 `Open`까지만 다시 봤다.

## 52. 쓰이지 않는 스위치의 이름을 바꾸면 왼쪽 목록의 강조가 이웃 행에 남는다

**지금:** 32와 원인이 같고 보이는 것이 다르다. `RenameSwitch`(`Profile.lua:1861-1920`)가 그 자리에서 `OnSwitchesChanged`를 쏘고(`:1919`),
패널이 `RefreshRows`(`SwitchesUI.lua:1719-1721`) → `ResolveSelection`(`:1037-1055`)으로 옛 이름 다음 이름에 `SetSelection`한다. 행의
`SelectedHighlight`는 그때의 `selectedName`으로 그려진다(`:308`). 그 뒤 콜백이 `selectedName = 새 이름`(`:1492`)과 `UpdateBindings(SWITCHES)`를
하지만 `UpdateRows`는 없다. 이어지는 `OnBindingsUpdated`(`:1731-1739`)는 `UsedSignature`(쓰이는 이름만, `:250-257`)가 같으면 `RefreshDetail`만
부른다. 쓰이지 않는 스위치면 서명이 그대로라, 다음 `UpdateRows`까지 강조가 이웃 행에 있다. 새 이름이 마침 옛 이름 다음 이름이면 보이지 않는다.

## 53. 스위치 조건식을 치는 중에 리빌드가 오면 반쯤 친 식이 저장되고 포커스가 빠진다

**지금:** 어떤 리빌드든 `OnBindingsUpdated`(`SwitchesUI.lua:1731-1739`) → `RefreshDetail`(`:1108-1137`)이 설정 탭에서 새 목록으로
`scrollBox:SetDataProvider(CreateDataProvider(list), sameTab)`(`:1136`)을 부른다. 블리자드 `ScrollBoxListView.lua`(wow-reference)에서
`SetDataProvider`는 `DataProviderReassigned`를 알리고(`:320`), `ValidateDataRange`가 재사용하지 않고(`:701-702`) 모든 프레임을 놓는다
(`:737-740`, `Release`가 리셋터를 부름 `:450-454`). 리셋터(`SwitchesUI.lua:829-834`)는 `settingsFrame`이 아직 서 있을 때
`frame.ExprBox:ClearFocus()`를 부르고, `OnEditFocusLost`(`SwitchesUI.xml:291-293`) → `OnExprCommitted`(`:1502-1523`)가 상자의 글이 저장된
식과 다르면 `SetSwitchExpression`으로 쓰고 `UpdateBindings(SWITCHES)`를 청한다. 새 블록은 포커스가 없어 저장된 값으로 채워진다
(`:1327-1329`). 리셋터 주석(`:823-828`)은 스크롤을 이유로 든다. 블리자드 코드의 동작은 소스를 읽은 것이고 게임에서 보지 않았다.

## 54. 스위치를 지우거나 합친 뒤 고른 것이 화면에서 올라온 행이 아니라 이름순 다음 이름으로 간다

**지금:** 목록은 쓰이는 덩이, 쓰이지 않는 덩이 차례로, 덩이마다 이름순이다(`SwitchesUI.lua:1009-1016`, `HALVES` `:41`). `ResolveSelection`
(`:1037-1055`)은 덩이 없는 정렬 목록 `GetSwitchNames()`에서 지운 이름보다 큰 첫 이름을 고른다. 예: `$a`(쓰임), `$b`(안 쓰임), `$c`(쓰임)는
`$a`, `$c`, `$b`로 보이고, `$a`를 지우면 `$b`가 골라진다. 주석 `:1034-1035`("The next name takes its place, which is where the reader was
looking")과 `:1046-1047`이 이것과 어긋난다.

## 55. 맨 왼쪽·오른쪽 클릭 액션의 메뉴에서 잠긴 Hover Cast 행 밑에 하위 항목이 달린다

**지금:** Hover Cast 행(`Menus/ActionMenuItems.lua:590-`)은 모든 액션이 맨 왼쪽·오른쪽 클릭이면 `blocked`로 잠기지만, 그 밑의 라디오 여섯,
구분선 둘, 도움말 버튼(`:676`)은 조건 없이 단다. Self/Focus Cast Key 행은 `if (row.enabled())`(`:560`)로 막는다. 블리자드 메뉴 코드는
자식이 있는 행에 하위 화살표를 그리고 꺼진 행은 열지 않는다고 이 조사의 리더가 블리자드 소스(`Blizzard_Menu`)에서 읽었다. 그래서 잠긴
행에 열리지 않는 화살표가 설 것이다. 게임에서 보지 않았다.

## 56. 키 없는 액션의 메뉴에서 Run sooner/Run later가 "이미 처음/끝"이라며 잠긴다

**지금:** `CreateMoveItem`(`Menus/ActionMenuItems.lua:946-951`)이 `ComputeOrderSwapForAction(action, direction)`을 묻는다. 키가 없으면
`rows = {}`(`Ordering.lua:225`)라 `targetIndex`가 nil이고, `ComputeOrderSwap`(`:186-187`)이 `ALREADY_FIRST`/`ALREADY_LAST`를 돌려준다. 메뉴는
`ORDER_BLOCKED_ALREADY_FIRST`/`_LAST`("This action already runs first on this key." 등)를 툴팁에 단다. 이 두 항목은 순서 행에서 연
메뉴(`inOrderList`)에만 서고, 왼쪽 열의 키 없는 덩어리 행이 그 메뉴를 연다.

## 57. kit의 EllesmereUI 케이스 둘이 인자 개수가 맞지 않아 터진다

**지금:** `!!DebindBench/Kit/Cases/Packs.lua:259`와 `:295`가 `CheckNamedFrames(label, entries)`를 부르는데, `:93`의 정의는
`CheckNamedFrames(entries)` 하나만 받는다. `entries` 자리에 들어간 문자열을 `entries[i][1]`로 읽다가 nil을 색인해 오류가 난다. 두 케이스는
EllesmereUI가 깔린 판에서만 돈다(`applies`).

## 58. `lua5.1 tests/run.lua --only convert`가 빨갛다

**지금:** 보통 패스는 2351 통과 0 실패다. `--only convert`는 `shim / nothing defined BINDING_NAME_TOGGLEWORLDMAP`로 실패한다
(`tests/run.lua:520`). `convert_spec`이 그 전역을 읽는데, 그 값을 넣는 곳은 `tests/catalog_spec.lua:186`의 케이스 안뿐이고
`tests/wow_shim.lua`에는 없다. 보통 패스에서는 다른 스펙이 먼저 넣어 두어 통과한다. 이 세션이 두 명령을 직접 돌려 확인했다.

## 59. 주석이 코드와 어긋나는 곳

**지금:** 아래는 주석(또는 테스트 설명)이 적은 것을 코드가 하지 않는 자리다. 줄마다 주석의 말과 코드의 사실을 짝지었다.

- `DebindUI.lua:2271-2273`, `DebindUI.xml:1449-1452`, `DebindUI.lua:4007-4008`: 중복 제거를 하는 "options menu's item"이 있다고 적는다. 그
  항목을 짓는 코드가 없고(`RemoveDuplicateActions`의 호출은 정리 버튼 `:2275`와 kit뿐), 그래서 `REMOVE_DUPLICATES_NONE` 채팅 갈래
  (`:763-765`)는 게임에서 닿지 않는다.
- `DebindUI.lua:196-201` "**왼쪽 열은 안 거른다.**", `:2066` "검색은 없앴다": `KeyGroupPasses`(`:5061-5099`)가 왼쪽 열을 검색으로 거른다.
- `DebindUI.lua:4234-4236` "**오버뷰 탭에서는 받지 않는다.**", `:3313-3316`: 지금은 없는 오버뷰 레이어 탭을 말한다(레이어 탭은 둘, XML
  `:1076`, `:1087`).
- `DebindUI.lua:3487-3491`: `CloseActionWindows` 위에 선 머리 주석이 `SetSelectedAction`(`:3533-3548`)을 설명한다.
- `DebindUI.lua:3407`, `:3409`, `:3416` "걸러진 행은 **그냥 안 보인다.**": 검색에 안 걸린 행도 살아남은 그룹 안이면 투명도 0.5로 그려진다
  (`:3434`, `:1149`).
- `DebindUI.lua:4249-4250` "편집하던 액션이 목록에서 빠지면 Refresh가 선택을 풀면서 저장하고", `:2974-2976` "the rebuild closes the macro
  editor whenever the action being edited is not a drawn row": `Refresh`는 액션이 프로필에서 사라질 때만 선택을 놓고(`:3464-3473`) 창을
  닫지 않는다(`:3475-3478`).
- `DebindUI.lua:4646`, `DebindUI.xml:500-501` 순서를 가르는 축 넷 "(중요도·호버·조건·레이어)": `GetDecidingOrderAxis`(`Ordering.lua:122-139`)는
  `IMPORTANCE`, `CONDITIONAL`, `LAYER`, `SPEC`을 돌려주고 호버 축이 없다.
- `DebindUI.lua:5597`, `:5603-5606`, `:5425`, `DebindUI.xml:1396-1398` 키보드가 토글 버튼으로 들어온다: 버튼은 `OnLoad`에서 키보드를 끄고
  (`DebindUI.xml:1431-1433`) `OnKeyDown`이 없다. 키는 행의 `OnKeyDown`(`DebindUI.lua:1217-1220`)이 받는다. kit이 토글의 키보드가 꺼져 있음을
  단언한다(`Menus.lua:98-105`).
- `DebindUI.lua:6759-6768` (`UpdateRevertButton`): 오른쪽 아래 버튼이 평소 [Cancel], 전환에서 [Revert]이고 툴팁은 [Revert]에만 있다고 적는다.
  코드(`:6770-6790`)는 전환에서 [Cancel](툴팁 있음), 평소 [Revert]이고 자리는 BOTTOMLEFT(`DebindUI.xml:1838`)다.
- `DebindUI.xml:1653-1657` "[Okay] closes the window", `:1650-1651` "버리는 길은 [취소]다": 버튼은 `CLOSE`(`:1862`)이고, 전환 밖에서 그
  버튼은 [Revert]다.
- `DebindUI.lua:5082-5083` "which is how the switches tab sends the reader to the actions it counts": `_searchText`를 쓰는 곳은 오버뷰
  검색칸뿐이고, 스위치 탭은 사용처 행으로 `GoToAction`을 부른다(`SwitchesUI.lua:550-552`).
- `DebindUI.lua:4842`, `:4853`, `:4864-4865`, `DebindUI.xml:499-503` 이유 칸이 "why this place"를 답한다: `GetOrderReasonText`(`:4861-4893`)에
  순서 사유를 내는 갈래가 없다.
- `DebindUI.xml:1919-1921` "**No Raise() anywhere either.**": `DebindMacroFrameMixin:StackOnMainFrame`(`DebindUI.lua:6603-6609`)이 `Raise()`를
  부르고, 이 팝업에도 부른다.
- `DebindUI.xml:37-38` "Three of them exist", `StorageUI.xml:501` "the other two dialogs": `DebindDialogTemplate`을 쓰는 창은 다섯이다
  (`KeyCapture.xml:28`, `StorageUI.xml:515`, `:641`, `:712`, `:799`).
- `Help/HelpPlate.xml:107-112` Lua가 캔버스에 클릭 처리기를 단다: `HelpPlate.lua`는 타일에만 스크립트를 단다(`:156`, `:160`).
- `DebindUI.lua:3021` `HELP_PLATE_TOP_INSET`: 그 상수는 `Help/HelpPlate.lua:50`의 `TOP_INSET`이다.
- `docs/ingamehelp/enUS/custom-macro.md:3` `DebindMacroFrameMixin:OnHelpClick`: 그런 함수가 없다. 연결은 `editor.HelpButton:SetHelpTopic`
  (`DebindUI.lua:6586`)이다.
- `DebindMessageFrame.lua:12-13` 설정 탭이 메인 창 없이 연다: 설정 패널은 `DebindFrame`의 자식이다(`SettingsTab.lua:7`).
- `Help/HelpText.lua:3` `DebindMessageFrameMixin:SetMessage`: 없다. 배치는 `ShowTopic`(`DebindMessageFrame.lua:176`)이다.
- `Public.lua:236` "the `DebouncePublic` alias below": 별칭은 위(`:214`)에 있다.
- `Public.lua:356-357` `debounce_hover`: 별칭 목록(`:230`)에 `hover`가 없다.
- `SwitchesUI.lua:632-633` 새 스위치 상자를 여는 곳으로 `DropDownMenus.lua`를 든다: 호출자는 `Menus/ActionMenuItems.lua:240`,
  `Menus/ActionMenuNodes.lua:1063`, `SwitchesUI.lua:784`다.
- `Debind.lua:321-325` `IsInactiveAction`이 행을 회색으로 만든다: 행은 `IsActionLive`(`LayerDisplay.lua:196`, 그 주석 `:191-195`가
  "Not `IsInactiveAction`"이라 적음)로 그린다. `IsInactiveAction`을 부르는 곳은 `Issues.lua:280` 하나다.
- `Events.lua:91-94` 물러선 세션은 "listening to nothing at all": `UnitWatch.lua:942`가 `PLAYER_LOGIN`을, `Flyout.lua:495-501`, `:646`이 파일
  범위에서 이벤트를 등록해 그대로 돈다.
- `Menus/ActionMenuModel.lua:457-459` 클래스 나무 특성 행이 모든 전문화에 쓴다, `tests/talents_spec.lua:757-758`: 메뉴의 `specIDs`는
  `TalentSpecIDs`(`ActionMenuNodes.lua:592-594`)가 주는 지금 전문화 하나다.
- `ActionDisplay.lua:535-536`, `tests/display_spec.lua:780` `SetActionIcon`의 호출자 일곱(다섯 파일): 여섯 군데 네 파일이고
  (`DebindUI.lua:1057`, `:1906`, `:4926`, `KeyCapture.lua:132`, `SpellPicker.lua:58`, `StorageUI.lua:596`), `:1906`은 초상화 그림이다.
- `ActionDisplay.lua:530-531` 행동 단추 액션이 `A:` 아틀라스를 돌려준다: `ACTIONBUTTON`은 `6383527`(`:443-446`)이고 `A:`는 `GIVEBACK`(`:486`),
  `BLOCK`(`:490`)이다. `tests/display_spec.lua:781-782`가 그것을 `actionbutton_spec`이 묻는다고 적지만 그 스펙은 이름만 본다(`:317-322`).
- `tests/catalog_spec.lua:73`이 가리키는 `SpellPicker.lua:195-197`은 사용자 행 믹스인이다. 씨앗을 넣는 곳은 `:328-332`.
- `Spells.lua:112`이 가리키는 `ActionCatalog.lua:469`는 `props` 줄이다. 기본 ID를 넣는 곳은 `:304`, `:388`, `:474`.
- `tests/specid_spec.lua:441-442` `ActionMenuModel.lua`가 헤드리스 목록에 없다: `tests/run.lua:149`에 있다.
- `tests/run.lua:100-102` `Registry:Build`에 헤드리스로 못 닿는다: `menukit_spec`이 여러 곳(`:345` 등)에서 부른다.
- `tests/convert_spec.lua:4-5`, `tests/role_spec.lua:268`이 `DropDownMenus.lua`를 가리킨다: 각각 `ActionMenuItems.lua:93-98`,
  `ActionMenuModel.lua:1046-1048`이다.
- `tests/client_spec.lua:209`: 레이어 7의 이름에 클래스가 없는 것은 셈의 로케일 때문이 아니라 캐릭터 이름이기 때문이다(`LayerDisplay.lua:24-25`,
  `:146-147`).
- `tests/catalog_spec.lua:3-4`, `:12-14` 주문서 열거와 패시브는 헤드리스로 못 본다: `:344-393`의 케이스가 셈의 주문서로 패시브를 빼는지 단언한다.
- `!!DebindBench/Kit/Cases/KeyGroups.lua:19`, `:32`, `DebindUI.lua:6102`, `:6114`이 2번 버튼을 "[Overwrite]"라 부른다: 화면의 글은
  `KEY_GROUP_CONFLICT_UNBIND` "Unbind them"(`Locales/enUS.lua:636`)이다. 케이스는 번호로 누르므로 맞는 버튼을 누른다.

## 60. 스펙과 메뉴 코드의 작은 결함

**지금:**

- 헤드리스에서 라벨 뒤 개수는 비교되지 않는다. 셈의 `L`은 키를 그대로 돌려주고(`tests/wow_shim.lua:1439`) 로케일을 읽지 않아,
  `format("MENU_MIXED_COUNT", n)`이 n과 상관없이 같은 글이다. `actionmenutree_spec.lua:192-207`의 `CheckCounts`와 `menukit_spec.lua:682`가 같은
  `format`으로 기대값을 지으므로 틀린 n도 통과한다. 수는 `actionmenu_spec.lua:390-420`에서 반환값으로만 비교된다.
- `actionmenutree_spec.lua`의 뒤쪽 케이스들은 앞 케이스가 지은 `TAB_LIST` 캐시(`ActionMenuModel.lua:103-125`, `:105`에서만 쓰고 지우지 않음)
  위에서 통과한다. `:697`이 `DebindLayerPanel`을 nil로 되돌려도 캐시가 남는다. 캐시를 비우고 돌려 보지는 않았다.
- `actionmenutree_spec.lua:335-342`의 `Enabled`와 `:370-377`의 `IsEnabled`가 같은 몸과 같은 주석이다.
- `actionmenu_spec.lua:438`이 실제 레지스트리에 `SPEC_STEALTH_CHILD`를 정의하고 지우지 않는다. 스펙마다 애드온을 다시 읽으므로 그 스펙 안에서만
  남고, 영향은 찾지 못했다.
- `convert_spec.lua:379-383`의 역할 접기 검사가 `if (Can(action))` 안에서만 돈다. 지금은 `Can`이 참이라 돈다(검증 에이전트가 사본에 출력을 넣어
  확인). `Can`이 거짓이 되면 아무것도 실패하지 않고 건너뛴다.
- `display_spec.lua`와 `client_spec.lua`의 몇 케이스가 세계 상태를 통과한 길에서만 되돌리거나(`display_spec.lua:104/114`, `:867/881`,
  `client_spec.lua:141/155`, 실패하면 `specIndex`가 다음 케이스로 샌다), 되돌리지 않는다(`display_spec.lua:819-841`의 1000/1001). 뒤의 케이스가
  그것을 읽는 곳은 찾지 못했다.
- `Menus/ActionMenuModel.lua:76-89`의 `range`가 칸마다 콜백을 두 번 부른다(`func(i)`를 검사에 한 번, 넣을 때 한 번). Shapeshift(`ActionMenuNodes.lua:903`,
  `range(0, 10)`은 11칸)와 Stance Bar(`:961`)의 이름 조회가 두 번씩 돈다. 결과는 같다.

61~79는 `fitting-the-ui-features-to-the-new-model.md`(역시 `.zzz/ui-v2/`)를 쓰며 찾았다(2026-10-15, `debind-bb`). 리더 에이전트가 후보로 냈고 이 세션이
코드 경로를 다시 따라 확인했다. 화면에서 본 것은 없다.

## 61. 보관함의 삭제 확인창 둘이 창을 닫거나 탭을 옮겨도 선다

**지금:** 창 `OnHide`는 `HideDeleteConfirmationPopup`(`DebindUI.lua:3067` → `:721-723`)을 부르고, 그것은 `referenceKey`가
`"DebindDeleteConfirmation"`인 것만 내린다. `SelectPanel`(`:4052-4102`)과 `CloseActionWindows`(`:3492-3511`)는 확인창을 건드리지 않는다.
보관함의 `"DebindDeleteEntry"`(`StorageUI.lua:381-394`)와 `"DebindDeleteEntryActions"`(`:682-690`)는 그래서 남는다. 미리보기 행 우클릭 →
"Delete 3 selected" → 확인창이 선 채 창을 닫고 [Yes]를 누르면 `DeleteActions`(`:2017-2040`)가 숨은 패널의 `selectedEntry`에서 액션을 빼고
숨은 패널에 그린다. 다른 항목을 고를 때만 `SelectEntry`가 뒤의 것을 내린다(`:1548`).

## 62. 공유 코드 복사창이 항목을 놓거나 읽을 수 없는 항목을 고를 때는 남는다

**지금:** `SelectEntry`(`StorageUI.lua:1542-1566`)는 체크를 비우고(`:1551`) 레이어가 있는 항목일 때만 `SelectAll`을 부른다(`:1560-1562`).
복사창을 닫는 `DropStaleDialogs`(`:2001-2006`)는 `SelectAll`(`:2044`)을 거칠 때만 돈다. 그 함수의 주석(`:1993`)은 "A share code already on
screen describes a set that no longer exists, so it goes"라 적는다. 항목 A의 공유 코드를 만든 뒤 A 행을 다시 눌러 놓으면(또는 읽을 수 없는
항목을 고르면) 체크는 비었는데 A의 공유 코드 창이 그대로 선다. 읽을 수 있는 다른 항목을 고르면 닫힌다.

## 63. 이름·아이콘 팝업에 저장 안 된 변경이 있을 때 목록에 놓으면 그 변경이 말없이 버려진다

**지금:** 탭 클릭은 같은 상태에서 `TryCloseAnyDialog`(`DebindUI.lua:329-334`)가 거절한다. 놓기는 거절되지 않는다. 목록 행과 빈 자리의 놓기
(`:1324`, `:2194`)는 `UpdateButtons`(`:3989-4004`)의 잠금 밖이고, `OnReceiveDrag`(`:4237`)가 `DebindMacroFrame:Close()`(`:4254`)를 부른다. 매크로
창의 `OnHide`가 자기 액션의 선택기를 `Close(true)`로 닫는다(`:6703-6705`). 그 뒤 `GoToAction`의 `TryCloseAnyDialog`는 팝업이 이미 닫혀
통과한다. 매크로 창에서 이름·아이콘 팝업을 열고 이름을 고친 채 주문서에서 주문을 집어 목록에 놓으면 액션이 들어가고 고친 이름은 사라진다.
38은 주문 선택 창의 두 문만 다룬다.

## 64. 이름·아이콘 선택기가 떠 있는 채 다른 문으로 다시 열면 모드만 바뀌고 화면은 그대로다

**지금:** `OpenForNewMacro`(`DebindUI.lua:4391-4397`)와 `OpenForAction`(`:4401-4407`)은 필드를 바꾸고 `Show()`만 부른다. 이미 보이는 프레임에는
`OnShow`(`:4409-4449`)가 다시 돌지 않으므로 칸을 채우는 `Update`(`:4468-4488`)도 돌지 않는다. 두 문 모두 선택기가 떠 있어도 눌린다: 주문
선택 창의 [New Custom Macro]는 `replaceTargets`로만 꺼지고(`SpellPicker.lua:935`), 매크로 창의 [Change Name/Icon](`DebindUI.xml:1753-1763`)은
막는 줄이 없다.

- 매크로 창의 [Change Name/Icon]으로 Edit 모드 선택기를 띄운 채 [New Custom Macro]를 누르면 `mode`가 New, `editAction`이 nil이 되고 칸에는
  고치던 이름과 아이콘이 남는다. 저장 안 된 변경 검사(`HasUnsavedChanges` `:4536-4550`)는 New 모드라 건너뛴다. [확인]은 그 이름·아이콘으로 새
  매크로를 만들고(`:4516-4517`), 고치던 매크로의 변경은 버려진다.
- 거꾸로 New 모드 선택기를 띄운 채 [Change Name/Icon]을 누르면 `mode`가 Edit, `editAction`이 그 매크로가 되고 칸은 빈 이름과 물음표 아이콘
  그대로다. [확인]이 그 매크로의 `name`을 ""로, `icon`을 물음표로 쓴다(`:4518-4521`). [취소]는 "Confirm current change first."로 거절된다
  (`:4552-4560`).

선택기와 주문 선택 창이 둘 다 MEDIUM이라(`DebindUI.xml:1927`) 사람이 이 차례로 누를 수 있는지는 그리는 차례에 달렸다(CF-3, CF-26).

## 65. 메인 창을 닫아도 키 지정 창과 그 뒤의 팝업 둘이 남는다

**지금:** `DebindFrameMixin:OnHide`(`DebindUI.lua:3050-3127`)는 주문 선택 창, 대화상자 셋, 선택기, 매크로 창, 삭제 확인을 닫지만
`DebindKeyCaptureFrame`은 닫지 않는다(`DebindResultPanelMixin:Close`는 `true`만 돌려준다 `:4620-4622`). 키 지정 창은 모달이 아니라 메인 창의
X(`CloseWindow` `:3045-3048`)를 누를 수 있다. 그 뒤 키를 누르면 `GiveKeyGroupTheKey`(`:5882-5906`) → `ApplyKeyGroupMove`(`:5857-5861`) →
`RebuildAfterKeyGroupChange`(`:5812-5852`)가 숨은 창의 목록을 다시 짓고 선택을 옮긴다. `DEBIND_KEY_GROUP_CONFLICT`(`:6104`)와
`DEBIND_UNBIND_SCATTERS`(`:6362`)도 `OnHide`가 닫지 않아, 창이 닫힌 뒤에 답해도 프로필에 쓴다. 키 지정 창은 `CloseActionWindows`가 "액션 위에
서 있는 창"으로 세는 창이다(`:3492-3511`).

## 66. 이름 바꾸기 상자가 떠 있는 동안 고른 다른 스위치를 확인이 옛 이름의 결과로 덮는다

**지금:** `OnRenameClick`(`SwitchesUI.lua:1484-1495`)은 열 때의 `name`을 클로저로 들고, 확인 콜백이 지금 선택을 보지 않고
`self.selectedName = renamed`를 쓴다. `layerID`는 건드리지 않는다. `$a`를 골라 [Rename] → 상자가 선 채 `$b`를 누르면 `SetSelection`이
`layerID`를 `$b`의 이긴 레이어로 둔다(`:1080`) → `c`를 치고 확인하면 오른쪽 칸이 `$c`를 `$b`의 레이어로 보인다. 32와 같은 콜백이지만 다른
길이다. 상자가 떠 있는 동안 목록이 클릭을 받는지는 게임에서 재지 않았다.

## 67. 레이어 설정 지우기 확인의 [Yes]가 열 때의 이름과 지금의 레이어를 섞는다

**지금:** `RemoveOverrideAt`(`SwitchesUI.lua:1262-1288`)의 콜백은 클로저의 `name`·`layerID`로 지우고, `self.layerID == layerID`(지금 값)이면
`PickLayer(WinningLayerID(name))`(클로저의 이름)을 부른다(`:1276-1277`). `$a`에서 레이어 L의 X → 확인창이 선 채 이긴 레이어가 마침 L인 `$b`를
누름 → [Yes] → `$b`를 보는 칸이 `$a`의 이긴 레이어를 읽는다. 확인창이 떠 있는 동안 목록이 클릭을 받는지는 재지 않았다.

## 68. 스위치 토글 버튼의 꺼짐과 그 툴팁이 전투 여부를 다른 데서 읽는다

**지금:** 버튼은 `PLAYER_REGEN_DISABLED`의 답으로 꺼지고(`SwitchesUI.lua:1699` → `:326-329`), 툴팁은 `InCombatLockdown()`을 다시 묻는다
(`OnToggleEnter` `:383-392`, `:386`). 그 이벤트가 올 때 잠금은 아직이라(CF-43) 그 사이에 커서를 올리면 꺼진 버튼에 "Click to turn it on or
off."가 뜬다. 커서가 이미 올라 있는 채 전투가 시작되면 툴팁은 다시 지어지지 않는다(`OnToggleEnter`에서만 짓는다).

## 69. `/deb reset` 안내가 "모두 지운다"고 말하지만 `DebindUIVars`가 남는다

**지금:** `NEWER_PROFILE_RESET_PROMPT`(`Locales/enUS.lua:1844`)는 "This wipes everything Debind saved, on every character of this account"라
적는다. `WipeStoredProfile`(`Profile.lua:2283-2287`)은 `_G.DebindVars`와 `_G.DebindMigrationVars`만 바꾼다. 같은 TOC의 저장 변수 `DebindUIVars`
(`Debind.toc:10`: 닫은 안내 `tipsSeen`, 직접 넣은 주문 `userSpells`, 창 자리)와 `DebindStorageVars`는 그대로다. 물러선 세션에서
`/deb reset confirm` → 리로드 뒤 닫았던 안내는 계속 닫혀 있고 주문 선택 창의 직접 넣은 주문이 남는다. 의도인지는 코드에도
`guarding-against-a-downgrade.md`에도 적혀 있지 않다.

## 70. 흩어짐 확인창이 선 동안 그 액션을 지우고 [Unbind and separate]를 누르면 선택이 지워진 표에 남는다

**지금:** [Unbind key](`Menus/ActionMenuItems.lua:300-305`) → `UnbindActions`(`DebindUI.lua:6044-6057`)가 `DEBIND_UNBIND_SCATTERS`를 띄우고
`data.actions`에 그 표를 둔다. 이 창은 목록 `Refresh`가 내리지 않는다(`HideConfirmations`는 `GENERIC_CONFIRMATION`만 본다 `:639-650`). 그사이 같은
행을 우클릭해 [Delete] → 확인 → `DeleteActions`(`:590-632`)가 레이어에서 뺀다. 그다음 흩어짐 창의 확인 → `ReleaseAndRebuild`(`:6021-6026`) →
`ClearActionKey`가 지워진 표의 `key`를 nil로 쓰고(`Profile.lua:3456-3470`, 레이어를 못 찾아 다시 매기기는 건너뜀) →
`RebuildAfterKeyGroupChange(actions, nil)`(`DebindUI.lua:5812-5852`)이 `Refresh(true)`를 먼저 돈 뒤 `target = actions[1]`(지워진 표)로
`SetSelectedAction`과 `ScrollActionIntoView`를 부른다. `Refresh`의 놓기(`:3464-3473`)가 이미 지났으므로 다음 `Refresh`까지 선택이 어느 레이어에도
없는 표를 쥔다.

## 71. 주문 액션을 소환수 공격으로 바꾸면 `@none`이 남아 `/petattack [@none]`이 나간다

**지금:** "펫 명령은 `none`을 못 받는다"는 (유닛, 타입) 쌍의 규칙이 UI 표 `UNIT_INFO.none.petaction = false`(`ActionDisplay.lua:284`, CF-2)에만
있다. 코어는 타입 단위로만 묻는다(`ActionTakesUnit` `ActionBindings.lua:16-29`, `PET_ATTACK`이면 참 `MacroText.lua:117-128`). 길:

1. 주문 액션의 Target 메뉴에서 `@none`을 고른다(`none`에는 `spell = false`가 없다).
2. [Replace]로 소환수 공격으로 바꾼다. `SetActionEntry`가 `ActionTakesUnit`이 참이라 `unit = "none"`을 남긴다(`Profile.lua:3544-3546`). 확인창도
   잃는 것으로 적지 않는다(`DebindUI.lua:6174-6181`).
3. 빌드에서 `castsAtNone = true`(`ActionBindings.lua:408`), `CastUnitOf`가 `"none"`(`:48-53`), `KeyRecords.lua:149`가 그것을 넘긴다.
4. `ButtonAttributes.lua:164`의 `GetPetActionMacroText("PET_ATTACK", "none")`이 `"/petattack [@none]"`(`MacroText.lua:147-148`)을 짓는다.

그 뒤 그 행의 Target 메뉴에는 `none` 라디오가 없어(`Menus/ActionMenuItems.lua:348-351`) 지금 값이 어느 라디오에도 표시되지 않는다. 가져온
문자열도 같은 값을 통과시킨다(`Sanitize.lua:260-262`가 `ActionTakesUnit`만 묻는다). 실제로 키가 아무 일도 안 하는지는 게임에서 재지 않았다.

## 72. 메뉴의 [New Switch...]가 한 번의 답에 동기 리빌드를 두 번 돈다

**지금:** `ShowNewSwitchBox`의 콜백(`SwitchesUI.lua:642-658`)이 `onCreated`를 부르고, 그것이 `OnActionsChanged` → `ActionsChanged` →
`UpdateBindings(ACTIONS)`를 돈 뒤(`Menus/ActionMenuItems.lua:240-242` → `:138-144`, `Menus/ActionMenuNodes.lua:1063-1069`), 콜백이 다시
`UpdateBindings(SWITCHES)`를 부른다. 둘 다 `SYNC`다(`UpdateBindings.lua:743`, `:878-880`). `OnBindingsUpdated`가 두 번 와서 `LayerPanel:Refresh(true)`와
`Update`도 두 번 돈다(`DebindUI.lua:3317-3320`). 걸리는 시간은 재지 않았다.

## 73. 쓰기 뒤 오른쪽 목록이 전투 밖에서 두 번 다시 지어진다

**지금:** `DeleteActions`(`DebindUI.lua:625-626`), `MoveAction`(`:865-868`), `ApplyOrderSwap`(`:4768-4769`), `RebuildAfterKeyGroupChange`
(`:5824-5825`), `ApproveArrivedActions`(`:988-989`)가 동기 `UpdateBindings`(직접 또는 `ActionsChanged`)를 부른 바로 뒤 `DebindLayerPanel:Refresh(true)`를
또 부른다. 전투 밖에서는 그 리빌드가 이미 `OnBindingsUpdated` → `Refresh(true)` + `Update`를 돌렸다(`UpdateBindings.lua:685`, `DebindUI.lua:3317-3320`).
전투 중에는 리빌드가 거절되어(`UpdateBindings.lua:860-862`) 손으로 부른 `Refresh`가 유일하다. 무엇을 위한 호출인지가 코드에 적혀 있지 않다.
36은 Move의 "액션마다"를 적었고 이 "한 번에 두 번"은 적지 않았다.

## 74. 초상화 줄 버튼의 툴팁이 떠 있는 동안 상태가 바뀌어도 다시 그려지지 않는다

**지금:** `DebindPortraitMixin:OnEnter`(`DebindUI.lua:1945-1963`)만 툴팁을 그린다. `ToggleBindMode` → `UpdateBindModeButton`(`:5536-5545`)은 필드만
바꾸고, 그 뒤의 `UpdateButtons`(`:3989-4021`)도 초상화의 `OnEnter`를 다시 부르지 않는다. 행은 `GameTooltip:GetOwner() == self`면 다시 그린다
(`:1164-1166`). 지정 모드 토글 위에 커서를 둔 채 누르면 모드가 켜져도 툴팁은 "Bind Mode"와 `BIND_MODE_DESC`를 그대로 보인다. kit
`Menus.lua:75`는 필드(`TooltipTitle`)만 본다.

## 75. 도움말 창이 메인 창의 초상화 두 개에 켜짐을 직접 넣는다

**지금:** `SetHelpButtonsLit`(`DebindMessageFrame.lua:80-87`)이 `DebindFrame.OverviewPanel.PortraitRow.HelpPortrait`와
`DebindFrame.SwitchesPanel.PortraitRow.HelpPortrait`의 `SetSelectedState`를 부르고, 도움말 창의 `OnShow`(`:89-91`)와 `OnHide`(`:111`)가 이를
쓴다. 31과 같은 꼴(창 밖의 화면이 창에 자기 상태를 밀어 넣음)인데 31은 `SpellPicker.lua`와 `SettingsTab.lua` 둘만 든다.

## 76. 보관함 패널이 숨을 때 남의 `GameTooltip`까지 숨기고 최소 폭을 0으로 되돌린다

**지금:** `DebindStoragePanelMixin:OnHide`가 주인을 묻지 않고 `HideActionTooltip(GameTooltip)`(`SetMinimumWidth(0, false)` + `Hide`)과
`GameTooltip:Hide()`를 부른다(`StorageUI.lua:2340-2341`). 이 스크립트는 쓸어 내림에도 돈다(`:2330-2333`의 말, CF-19와 같은 장치). 보관함 탭이
선 채 커서가 블리자드 액션 버튼 위에 있어 그 툴팁이 떠 있을 때 주문서 키를 누르면, 창이 쓸렸다 돌아오는 사이 그 툴팁이 사라지고 다른
애드온이 세운 최소 폭도 0이 된다. 다른 두 호출자처럼 `GameTooltip:IsOwned(row)`를 묻지 않는다. 게임에서 재지 않았다.

## 77. 물음표 아이콘의 매크로텍스트 행을 그리면 빌드 요청이 생길 수 있다

**지금:** `GetMacrotextIcon`이 캐시에 없는 본문마다 임시 매크로를 만들고 지운다(`ActionDisplay.lua:140-160`, `CreateMacro` `:153`). 클라이언트가 그때
`UPDATE_MACROS`를 내면 `Events.UPDATE_MACROS`가 `UpdateBindings(REBUILD.MACROS)`를 큐에 넣고(`Events.lua:330-332`), 그 빌드의 `OnBindingsUpdated`가
메인 창을 다시 그린다(`DebindUI.lua:3317-3320`). 캐시는 창이 닫힐 때마다 비워져(`:3126`) 창을 열 때마다 같은 길을 탄다. 검색 글자도 이름
풀이를 거쳐 같은 자리에 닿는다(`:479`, `:384-386`). 클라이언트가 애드온의 `CreateMacro`/`DeleteMacro`에 `UPDATE_MACROS`를 내는지는 이 저장소에서
재지 않았다(`filling-empty-action-slots-from-binds.md:75`가 그렇다고만 적는다).

## 78. 주석이 코드와 어긋나는 곳(2)

**지금:** 59에 없는 자리다. 주석의 말과 코드의 사실을 짝지었다.

- `DebindUI.lua:5575-5576` "나가는 길은 토글과 ESC 둘뿐", `:4619` "모드에서 나가는 길은 오버레이의 두 버튼과 ESC뿐이다", `:3906-3907`
  "(그건 오버레이의 두 버튼과 ESC다)": 실제로는 [완료], [취소], 토글, 창 닫기(`:3079`), 주문 선택 창 검색 포커스(`SpellPicker.lua:447`), ESC
  (`DebindUI.lua:3189-3191`)다(33).
- `DebindUI.lua:3178-3183` "보통은 여기까지 안 온다 - 듣는 중에는 버튼이 … 키를 먼저 받고 전파를 끊는다": 토글은 키보드를 끈 채이고
  (`DebindUI.xml:1431-1433`) 행 밖의 ESC는 언제나 이 칸으로 온다(`DebindUI.lua:5627-5629`).
- `DebindUI.lua:3259-3261` "(?) 도움말 판" 주석이 설정 탭 칸(`:3265-3268`) 바로 위에 있다. 판은 사다리가 아니라 `OnKeyDown`(`:3305-3308`)이 걷고,
  그 자리의 주석(`:3300-3302`)이 "사다리의 한 칸이 아니라 여기"라 적는다.
- `DebindUI.lua:196`이 없는 함수 `ClearSearch`를 든다. `_searchText`를 쓰는 곳은 `OnTextChanged`(`:2330`) 하나다.
- `DebindUI.lua:3662-3670`(`ScrollActionIntoView`) "목록이 키로 묶여 있으면", "바로 위 헤더까지 데려온다", "AlignEnd": 코드는
  `ScrollToNearest(index)` 한 줄이고(`:3684`) 이 목록에는 머리글이 없다.
- `DebindUI.lua:2186-2187` "목록을 단축키로 묶어 그릴지. 기본은 켬이다": 그런 설정을 읽는 코드가 없다.
- `DebindUI.lua:2015-2019`, `:2068-2071`, `:2107-2108`이 "오버뷰 탭"의 사이드탭·빈 목록·개수를 말한다. 레이어 탭은 둘뿐이다(XML `:1076`, `:1087`).
- `DebindUI.lua:1645-1646` "DebindFrameMixin:Update가 목록의 모든 프레임에 이걸 부른다": `Update`가 `ForEachFrame`을 부르는 목록은 오른쪽 목록
  하나다(`:3849-3851`).
- `StorageUI.lua:1436-1439`, `:2088-2089`, `:2255-2257`, `DebindUI.lua:2618-2621`, `DebindStorage/Import.lua:658-659`가 "overview's key group menu"/
  "key group shortcut"이 항목을 만들고 버스를 쏜다고 적는다. `NotifyStoreChanged`를 부르는 곳은 `StorageUI.lua` 다섯 곳뿐이고 `CreateEntry`를
  부르는 곳은 `StorageUI.lua:2091`과 kit뿐이다.
- `Menus/MenuKit.lua:446-447` "a menu is rebuilt on every click that returns `MenuResponse.Refresh`": 블리자드 소스에서 `Refresh`는 이미 있는 행의
  초기화자를 다시 돌릴 뿐이다(`wow-ui-source/mainline/Interface/AddOns/Blizzard_Menu/Menu.lua:2247-2254`). 게임에서 재지 않았다.
- `SwitchesUI.lua:1654-1656` "It writes the same attribute a macro body writes … this list finds out about its own press the way it finds out about
  anybody else's": `OnToggleClick`은 `SetSwitchValue`를 직접 불러(`:374`) 그 자리에서 serial을 올리고 행을 다시 그린다(`:380`). 돌아오는 보고는 같은
  값 가드에서 멈춘다고 같은 파일 `:359-367`이 적는다.

## 79. 아무도 부르거나 읽지 않는 이름

**지금:** `DebindUI.GetSelectedTab`/`GetSelectedSideTab`(`DebindUI.lua:6966-6972`)을 부르는 곳이 없다(`Debind/`, `!!DebindBench/` grep에서 정의
줄뿐). `UNIT_INFO`의 `unitexists = false`(`ActionDisplay.lua:206`, `:265`, `:285`)를 읽는 곳이 없다(`Debind/` grep에서 이 세 줄뿐).
