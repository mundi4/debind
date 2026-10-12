# 고칠 것

> 상태: 열린 항목은 20~25다. 다음 결함이 올 자리라 비어도 `working/`에 둔다.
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
> (세션 ID `06c810c6-7166-45fe-8523-7772054e44c7`).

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

## 21. 리로드를 건너는 킷 실행이 테스터의 `hoverCastMode`를 기본값으로 저장한다

찾은 곳: 개발 중 볼 것 조사(`seeing-what-the-addon-built-in-development.md`, 2026-10-13, `debind-8b`).

**지금:** `SetIsolated(true)`가 `DebindPrivate.Options.hoverCastMode = nil`을 쓴다(`TestHarness.lua:460`). `DebindPrivate.Options`는
`db.options` 그 자체다(`Profile.lua:2097`). 즉 저장되는 표에 쓴다. 되돌리는 것은 `SetIsolated(false)`(`TestHarness.lua:523`)인데,
리로드를 건너는 실행은 그것을 일부러 건너뛴다(`TestRunner.lua:255-256`. 레이어 바꿔치기는 메모리에만 있어 세션과 같이 죽는다는
이유다). 그래서 `"mouseover"`로 쓰던 테스터는 그 실행 뒤에 nil, 곧 기본값이 저장된다. 리로드 뒤 세션의 `SetIsolated`는 그 nil을
"원래 값"으로 잡으므로, 실행이 끝나도 돌아오지 않는다.

바로 아래 주석(`TestHarness.lua:461-466`)이 "`Options`는 저장되는 표라서 쓰지 않고 바꿔치기한다"고 적고 있다. 그 주석은
`GiveBackWhenNoActionRuns`에 대한 것이고, `hoverCastMode`는 그 규칙을 어긴다.

**고치는 길:** `hoverCastMode`도 `GiveBackWhenNoActionRuns`처럼 읽는 쪽을 바꿔치기한다. 읽는 곳은 `ActionBindings.lua:543`이다.

## 22. restricted 쪽에 읽는 곳이 없는 표가 셋 있다

찾은 곳: 21과 같다.

- `MacroMap`(`SecureBindings.lua:62`): 선언만 있다. 쓰는 곳도 읽는 곳도 없다.
- `OldStates`(`SecureBindings.lua:272`): `ClearPreviousBindings`가 리빌드마다 `States`를 통째로 복사해 넣는다
  (`UpdateBindings.lua:137-140`). 읽는 곳이 없다.
- `DelegateFrameNames`(`Debind.lua:20`): delegate 프레임을 만들 때마다 쓴다(`Debind.lua:128`). 읽는 곳이 없다.

`Debind/`, `DebindDev/`, `tests/` 전체에서 찾았다. emit 골든 둘에는 쓰는 줄이 그대로 찍혀 있으므로, 지우면 골든도 같이 움직인다.

**고치는 길:** 셋 다 지운다. `OldStates`는 리빌드마다 드는 복사 비용도 같이 사라진다.

## 23. 예약된 리빌드가 있는데 직접 리빌드하면 예약분이 한 번 더 돈다

찾은 곳: 21과 같다.

**지금:** `QueueUpdateBindings`는 `updateBindingsQueued`를 세우고 다음 프레임에 `UpdateBindings`를 부른다(`Debind.lua:450-455`).
`UpdateBindings`를 직접 부르는 곳(`Profile.lua:2595`의 `ActionsChanged`, `SwitchesUI.lua`, `Events.lua:289`, `:345` 등)은 그 플래그를
지우지 않는다(`UpdateBindings.lua:706-725`). 그래서 같은 프레임에 예약과 직접 호출이 겹치면, 직접 호출이 이미 지은 것을 다음
프레임에 한 번 더 짓는다. 결과는 같고 리빌드 한 번의 비용이 더 든다.

**고치는 길:** `UpdateBindings`가 끝까지 지었을 때 예약을 무르게 한다. 예약을 무르는 길이 지금은 없다. `C_Timer.After`는 취소가
안 되므로, 콜백이 플래그를 보고 그냥 돌아가게 하는 꼴이 된다.

## 24. 문서와 주석이 코드와 어긋난다

찾은 곳: 21과 같다.

- `DevSeed.lua:26`, `162`, `265`, `269`, `303`, `523`, `698`이 `/deb seed`라고 적는다. 실제 명령은 `/debseed`다(`DevSeed.lua:772`).
  `/deb`에는 seed 갈래가 없다. `:698`은 "이 호출이 명령을 처리했는지 돌려준다"고 적지만 아무것도 돌려주지 않는다.
- `TestHarness.lua:1238`이 `MOCK_STATE_LINE`을 가리키는데, 그런 이름은 어디에도 없다.
- `testing-a-change.md`:
  - 254행은 `ReadKeyMembership`이 `stateDriven`도 돌려준다고 적는다. 실제로는 `clickTime`과 `clickCast`뿐이다
    (`TestHarness.lua:1171-1172`).
  - 170-171행의 버튼 이름 `[실행]`, `[리로드 포함]`이 실제 버튼("Run", "With reload")과 다르다. "Reload, then run"과 "Copy
    failures" 버튼, `/debtest copy`와 `/debtest ui`는 적혀 있지 않다(`TestRunner.lua:783-857`, `1003-1027`).
  - 킷 헬퍼 표(243-256행)에 `ReadRoleMap`, `SetMockModifiedClick`, `UseOffSpecLayer`, `HoldUnmatchedKeys`, `PeriodKit`,
    `LastEvalUnit`이 없다.

**고치는 길:** 코드에 맞춰 고친다.

## 25. 킷을 돌릴 때마다 메인 창의 톱니바퀴 아이콘이 1픽셀씩 밀린다

찾은 곳: 소유자(2026-10-13). 원인은 `debind-8b`가 코드에서 찾았다.

**지금:** 킷 케이스 "Settings: the gear opens the settings tab"(`DebindDev/Tests/Settings.lua`)이 손으로 누르는 것을 흉내 내려고
버튼의 `OnMouseUp` 스크립트만 부른다. 버튼은 블리자드 `UIPanelIconDropdownButtonTemplate`이다. 그 mixin은 `OnMouseDown`에서
`Icon:AdjustPointsOffset(1, -1)`(눌린 모양), `OnMouseUp`에서 `Icon:AdjustPointsOffset(-1, 1)`(되돌림)을 한다
(`SharedUIPanelTemplates.lua:2334-2344`). 내려가는 것 없이 되돌리기만 하니, 킷을 돌릴 때마다 아이콘이 왼쪽 위로 1픽셀씩 밀리고
`/reload` 전까지 쌓인다.

**고치는 길:** 그 케이스를 지운다. UI가 뜨는지만 보는 케이스라 `building-the-dev-tool-base.md` 6단계의 기준으로도 지울 것이다.
