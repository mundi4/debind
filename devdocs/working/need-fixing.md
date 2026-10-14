# 고칠 것

> 상태: 열린 항목은 20, 22, 23, 26, 27이다. 다음 결함이 올 자리라 비어도 `working/`에 둔다.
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

## 23. 예약된 리빌드가 있는데 직접 리빌드하면 예약분이 한 번 더 돈다

찾은 곳: 21과 같다.

**지금:** `QueueUpdateBindings`는 `updateBindingsQueued`를 세우고 다음 프레임에 `UpdateBindings`를 부른다(`Debind.lua:450-455`).
`UpdateBindings`를 직접 부르는 곳(`Profile.lua`의 `ActionsChanged`, `DebindUI.lua`, `SwitchesUI.lua`, `StorageUI.lua`,
`Events.lua:289`, `:345`)은 그 플래그를 지우지 않는다(`UpdateBindings.lua:706-739`). 그래서 같은 프레임에 예약과 직접 호출이
겹치면, 직접 호출이 이미 지은 것을 다음 프레임에 한 번 더 짓는다. 결과는 같고 리빌드 한 번의 비용이 더 든다.

**직접 빌드가 예약을 무르게 하는 길은 버렸다(2026-10-14, 소유자).** 예약은 한 프레임의 변경을 모으려고도 걸지만, 이벤트보다
늦게 들어오는 값을 기다리려고도 걸 수 있다. 그런 예약을 같은 프레임의 직접 빌드가 무르면, 직접 빌드는 옛 값으로 짓고 새 값을
읽을 빌드는 사라진다. 후보는 `TRAIT_CONFIG_UPDATED`(`SpellPicker.lua`의 `OnEvent` 주석: 특성 변경은 주문서를 비동기로 갱신한다),
`PLAYER_LEVEL_UP`(`IsFixed`가 `UnitLevel("player")`을 읽는다), `LEARNED_SPELL_IN_SKILL_LINE`이다. 전문화를 바꾸면
`ACTIVE_PLAYER_SPECIALIZATION_CHANGED`의 직접 빌드와 `TRAIT_CONFIG_UPDATED`의 예약이 겹칠 수 있다. 다음 프레임에 지어서 옛 값을
읽은 일은 관찰된 적이 없으니(소유자) 이벤트 시점에 값이 이미 들어와 있을 수 있지만, 잰 것은 아니다.

**고치는 길(2026-10-14, 소유자와 정함, 구현 전):** 부르는 쪽이 리빌드의 이유를 넘기고, 동기로 지을지 예약할지와 직접 빌드가
예약을 지울 수 있는지는 그 이유가 정한다.

- **진입점은 `UpdateBindings(reason, forceSync)` 하나다.** `QueueUpdateBindings`는 없어진다. 실제로 짓는 본문(지금의
  `UpdateBindings` 몸통)은 안쪽에 두고 밖으로 내보내지 않는다. 타이머, 동기 이유, 아래의 당김이 모두 그 본문을 부른다.
- **`reason` 표의 한 줄이 셋을 답한다.** `delay`(`nil`은 동기, `0`은 다음 프레임), `settledBySync`(그 사이에 동기 빌드가 끝까지
  돌면 이 요청이 채워졌는가), 그리고 이름 자체다. 벤치가 리빌드마다 이유를 기록하면 다른 애드온이 리빌드를 얼마나 일으키는지가
  보인다. `delay`를 부르는 쪽이 넘기지 않는 것은, 같은 이유에 다른 값을 넣는 곳이 생기지 않게 하려는 것이다.
- **`reason`은 빠뜨릴 수 없다.** 빠뜨리면 DEBUG에서 오류를 낸다. 동기로 대신 지으면 빠뜨린 곳이 조용히 동기가 되고, 이유 없는
  리빌드가 벤치 기록에 남는다.
- **`forceSync`는 표를 보지 않고 지금 짓는다.** 킷과 스펙처럼 동기 완료를 전제로 부르는 곳이 쓴다(`UpdateBindings("test", true)`).
  지은 뒤에는 다른 동기 빌드와 같이 `settledBySync`인 이유만 지운다. 지금 지으라는 뜻이지 남의 예약을 지우라는 뜻이 아니다.
  전투 중의 거절(`CanBuildBindings`)은 `forceSync`로도 넘지 못한다. 그때는 `false`를 돌려주고 `combat` 이유로 남긴다
  (`updateBindingsSuspended`가 그 이유 하나로 들어간다).
- **반환값은 "지금 지었다"일 때만 `true`다.** 예약된 호출은 `nil`이다. 반환값을 읽는 곳(스펙의 `UpdateBindings() == true`,
  벤치 `Rebuilds.lua`, `emit_spec`)은 `forceSync`로 부른다.
- **요청은 이유의 집합으로 쌓이고, 빌드는 직전에 집합을 통째로 떼어 간다.** 빌드가 끝나면 떼어 간 것 가운데
  `settledBySync`가 아닌 이유만 되돌린다. 빌드가 도는 동안이나 끝난 뒤에 들어온 요청은 새 집합에 쌓이므로 지워지지 않는다.
  같은 프레임인지는 묻지 않는다. 빌드보다 먼저 왔는지 뒤에 왔는지가 판단의 전부이고, 떼어 가는 순간이 그것을 가른다. 전투로
  거절되면 떼어 간 것을 모두 되돌리고 `combat`을 더한다. 타이머 콜백과 전투 시작의 당김은 같은 빌드를 부르고, 집합이 비어
  있으면 그냥 돌아간다. `IsUpdateBindingsQueued`는 "집합이 비어 있지 않다"가 되어, 킷과 스펙이 읽는 뜻이 그대로다.
- **이유마다 다른 마감은 넣지 않는다.** 지금 표에 `delay`가 0보다 큰 이유가 없다. 그런 이유가 생기면, 늦은 이유 때문에 이른
  이유(UI 편집)까지 늦어지지 않게 마감마다 따로 짓는 것으로 넣는다.

**지금 부르는 곳의 이유:**

| 이유 | `delay` | `settledBySync` | 근거 |
|---|---|---|---|
| 로그인, 전문화 변경(`Events.lua:345`) | 동기 | - | 같은 틱에 지어야 한다(`Events.lua`의 주석) |
| 전투 뒤 재시도(`Events.lua:289`) | 동기 | - | 바로 뒤의 `FlushContextKeys`가 빌드 뒤에 돌아야 한다 |
| 액션 편집(`ActionsChanged`, `DebindUI.lua`의 행 지우기 둘), 스위치 편집(`SwitchesUI.lua` 9곳, `StorageUI.lua`의 스위치 가져오기), 설정(`SettingsTab.lua`), `Flyout.lua`, 벤치 | 0 | 예 | 값을 먼저 쓰고 부른다 |
| override 훅, `SetModifiedClick` 훅, `UPDATE_MACROS`, `CVAR_UPDATE` | 0 | 예 | 바깥의 연속 호출은 동기로 이어져서, 우리 동기 빌드가 그 사이에 끼어들 수 없다 |
| `UPDATE_BINDINGS` | 0 | 아니요 | 로그인 때 여러 번 오고 그 사이에 값이 움직인다(`handing-the-rest-of-a-key-to-the-game.md`). 그 사이에 로그인의 동기 빌드가 돈다 |
| `TRAIT_CONFIG_UPDATED`, `PLAYER_PVP_TALENT_UPDATE`, `PLAYER_LEVEL_UP`, `LEARNED_SPELL_IN_SKILL_LINE` | 0 | 아니요 | 위의 늦게 오는 값. 다음 프레임이면 충분하다는 것은 관찰이지 측정이 아니다 |

액션 편집과 스위치 편집이 지금의 직접 호출에서 예약으로 바뀐다. 창이 읽는 빌드 결과(`IsUnreachableAction`, `IsKeyHandled`,
`GetSwitchValue`)는 한 프레임 동안 옛 값을 보이다가, 다음 프레임에 각 패널의 `OnBindingsUpdated`와 스위치 탭의
`switchValueSerial` 루프가 다시 그린다. 행의 순서와 묶음은 프로필에서 읽으므로 그 한 프레임에도 맞다.

**전투 시작:** 우리 `PLAYER_REGEN_DISABLED` 핸들러에서 예약이 있으면 한 번 짓는다. 그 핸들러 안에서는 아직 잠기지 않는다
(`reading-back-what-you-just-set.md`). 지금은 예약한 프레임과 다음 프레임 사이에 전투가 시작되면 예약분이 전투 뒤로 밀리는데,
이것이 막힌다. `settledBySync`가 아닌 이유는 남겨서 전투 뒤에 다시 짓게 하고, 나머지는 지워서 타이머가 전투 중에 돌아 거절되는
일을 막는다.

- **당김은 우리 핸들러에서 한 번뿐이다.** 그 뒤에 걸린 예약은 잠기기 전에 돌 길이 없다. 같은 프레임의 다음 이벤트부터 잠기고
  (`trimming-the-tail-key-beat.md`의 `Probe_CombatPush` 측정), 타이머는 다음 프레임에 돈다. 다른 애드온이 자기
  `PLAYER_REGEN_DISABLED` 핸들러에서 override를 바꾸고 그 핸들러가 우리 것보다 뒤에 돌면, 그 변경은 지금처럼 전투 뒤에 지어진다.
  핸들러 순서는 우리가 정하지 못한다.
- **다른 애드온이 일으키는 리빌드는 모두 예약이다(소유자).** 그쪽이 몇 번 부를지는 그쪽이 정하므로, 훅에서 지으면 그 횟수만큼
  전체 리빌드가 돈다. 바깥 애드온이 닿는 `Public.lua`, `FrameRegistry.lua`, `DebindCliqueFake/`에는 리빌드를 부르는 곳이 없다.
- **"첫 호출은 지금 짓고 두 번째부터 예약"도 받지 않았다.** 우리를 부르는 길에서 첫 호출은 상태가 가장 덜 끝난 순간이다. override
  훅의 `ClearOverrideBindings`는 다른 애드온이 조합키를 쥐고 있을 때만 예약을 걸고, 그 애드온은 곧바로 `SetOverrideBinding`으로
  다시 건다. 첫 호출에서 지으면 빈 키로 보고 우리 조합키를 건다. 전투 시작에 그러면 다음 예약이 거절되므로 그 상태로 전투를 난다.
  `UPDATE_BINDINGS`는 로그인 때 NONE에서 최종값으로 움직이는 중에, `UPDATE_MACROS`는 이름을 반쯤 친 중에 첫 호출이 온다.

**조사한 것:**

- 예약을 건 뒤에 상태를 바꾸는 곳은 없다. 예약하는 28곳의 바로 뒤를 다 봤다.
- 바깥 코드의 연속 호출(`ClearOverrideBindings` 다음 `SetOverrideBinding` 여럿, `SetModifiedClick` 여럿)은 첫 호출의 예약에
  나머지를 맡긴다. 이 훅들은 예약으로 남고, 전투 시작의 당김은 동기로 이어지는 호출 사이에 끼어들 수 없다.
- 빌드가 스스로 예약을 다시 거는 길은 없다. 빌드가 부르는 `ClearOverrideBindings`는 드라이버 것이라 훅이 거르고, 누를 때
  도는 `SetCVar`(`Rebuild/ButtonAttributes.lua`)는 `CAST_AUTOMATIC_ROWS`만 쓴다.
- 예약으로 바뀌는 UI 길을 지나간 뒤 빌드 결과를 같은 프레임에 읽는 헤드리스 스펙과 킷 케이스는 없다. 결과를 읽는 곳은 모두 그 직전에 직접
  빌드한다(`Rebuild`, `Bind`, 킷의 `ApplyBindings`). 예약 플래그를 읽는 킷(`Runner.lua`, `Harness.lua`)과
  `benchperiod_spec.lua`도 예약의 뜻이 그대로이므로 영향이 없다.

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
