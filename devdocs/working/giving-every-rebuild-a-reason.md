# 리빌드마다 이유를 넘기기

> 상태: 커밋 1의 대부분이 브랜치 `worktree-update-bindings-reasons`(작업 트리
> `.claude/worktrees/update-bindings-reasons`, 기준 `main` `045cea4`)에 커밋 전으로 있다. 새 세션이 같은 작업 트리에서 4절의
> 로그인 프로브부터 하고 이어서 커밋 1의 남은 것을 한다. 이 문서를 쓴 세션은 그 세션의 질문을 받고 diff를 감사한다. 커밋 2(프로필
> 관문)를 누가 할지는 정하지 않았다.
>
> 쓴 세션: `debind-0c` (세션 ID `e002ef3e-7d82-4ad9-9c5f-058cf101fabc`). need-fixing.md 23에서 올라왔다.

## 1. 무엇이 문제였나

리빌드를 부르는 길이 둘이었다. `QueueUpdateBindings`는 플래그를 세우고 다음 프레임에 짓고, 나머지는 `UpdateBindings()`를 바로
불렀다. 바로 부르는 쪽은 그 플래그를 지우지 않아서, 같은 프레임에 예약과 직접 호출이 겹치면 직접 호출이 이미 지은 것을 다음
프레임에 한 번 더 지었다(need-fixing.md 23).

need-fixing에 적힌 고치는 길은 "직접 빌드가 끝까지 지었으면 예약을 무른다"였다. **이 길은 버렸다(소유자).** 예약은 한 프레임의
변경을 모으려고도 걸지만, 이벤트보다 늦게 들어오는 값을 기다리려고도 걸 수 있다. 그런 예약을 같은 프레임의 직접 빌드가 무르면
직접 빌드는 옛 값으로 짓고, 새 값을 읽을 빌드는 사라진다.

## 2. 정한 것

### 2-1. 진입점 하나와 이유

- **`UpdateBindings(reason, forceSync)` 하나로 부른다.** `QueueUpdateBindings`는 없앤다. 실제로 짓는 본문은 안쪽 함수
  (`BuildBindings`)로 두고 밖에 내보내지 않는다. 타이머, 동기 호출, 전투 시작의 당김이 모두 그 본문을 부른다.
- **이유는 무엇이 바뀌었는지를 말한다.** 이유를 빠뜨리거나 표에 없는 이유를 넘기면 DEBUG에서 오류를 낸다. 배포판에서는
  예약으로 받는다.
- **이유는 `kinds`와 `scope` 둘로 넘긴다: `UpdateBindings(kinds, scope)`(소유자, 아직 구현 안 함).** 지금 브랜치는 문자열 이유
  하나를 받는다.
  - `kinds`는 비트 플래그이고, **무엇이** 바뀌었는지를 말한다. 동기, 늦은 값, 프로필 쓰기 같은 성질이 마스크 하나씩이 되고, 여러
    이유를 OR로 모아 숫자 하나로 넘길 수 있다. 벤치 기록에는 비트에서 이름으로 가는 표를 같이 둔다.
  - `scope`는 선택 표이고, **어디가** 바뀌었는지를 말한다(`{ keys = {...}, switches = {...} }` 같은 모양). 없으면 전체다.
  - 예약된 요청을 쌓을 때 `kinds`는 OR로, `scope`는 합집합으로 모은다. `scope` 없이 온 요청이 하나라도 있으면 `full`을 세운다.
    그렇지 않으면 합집합만 남아 전체 요청이 사라진다. 빌드가 떼어 갈 때도, 늦은 이유를 되돌릴 때도 `kinds`·`scope`·`full`을 한
    묶음으로 다룬다.
  - **이 작업은 `scope`를 실어 나르기까지만 한다.** 빌드는 `scope`를 읽지 않고 계속 전체를 짓는다. 지금 부르는 곳은 `scope`를
    넘기지 않으니 늘 `full`이다. `scope`를 채우는 것은 3절의 관문이고, 읽는 것은 2-8의 재사용이다. 빌드가 떼어 간 묶음은 벤치에
    보고한다. 리빌드마다 무엇이 왜 다시 지어졌는지가 남고, 스펙은 그 보고로 쌓이는 규칙을 확인한다.
- **동기로 지을 이유는 마스크 하나로 모은다(소유자).** 넘어온 이유 중 하나라도 그 마스크에 들면 바로 짓는다. `forceSync`는
  마스크와 상관없이 바로 짓고, 킷·벤치·스펙이 쓴다.

**`kinds`와 `scope`의 초안 (`debind-0c`가 제안하고 소유자가 받았다. 구현하며 요구가 달라지면 고친다)**

`bit`는 게임에도 있고 스펙의 shim에도 있으며(`wow_shim.lua`), 코드가 이미 쓴다. 지금 이유 가운데 `test`, `bench`,
`afterCombat`은 무엇이 바뀌었는지가 아니라 누가 불렀는지를 말하므로 빼고, 빌드가 읽는 입력을 기준으로 묶었다.

| kind | 지금 이유 | 범위를 짚을 수 있나(2-8) | 늦은 값 |
|---|---|---|---|
| `ACTIONS` | `actionsEdited` | 키 | |
| `SWITCHES` | `switchesEdited` | 스위치 | |
| `OPTIONS` | `options` | 전체 | |
| `FLYOUTS` | `flyout` | 플라이아웃 ID | |
| `MACROS` | `macros` | 매크로 이름 | |
| `CAST_CHORDS` | `modifiedClick`, `overrideBinding` | 전체(조합키는 방출에서 모든 키를 본다) | |
| `CVAR` | `cvar` | 전체 | |
| `TALENTS` | `specialization`, `talents`, `pvpTalents` | 전체 | 예 |
| `SPELLS` | `levelUp`, `learnedSpell` | 전체 | 예 |
| `GAME_BINDINGS` | `bindings` | 전체 | 예 |
| `OWED` | `afterCombat` | 전체 | |

- 묶은 근거: `modifiedClick`과 `overrideBinding`은 둘 다 어느 시전 조합키가 비어 있는지를 바꾼다. 전문화와 특성은 성질이 거의
  같다(소유자). 둘 다 특성 조건과 아는 주문을 바꾸고, 전문화를 바꿀 때도 주문서가 비동기로 갱신되니 늦은 값으로 본다. `levelUp`과
  `learnedSpell`은 아는 주문을 바꾼다. `OWED`는 전투 중에 거절된 빌드를 갚는 것이라 무엇이 바뀌었는지 모르니 전체다.
- **동기는 kind가 아니라 로그인이라는 부른 자리의 사정이다.** 로그인은 `forceSync`로 짓는다. 그래서 전문화 변경 이벤트는 다른
  늦은 값처럼 예약된다. 로그인이 동기여야 하는지는 4절의 프로브로 따로 가린다.
- 킷·벤치·스펙은 모든 비트를 켠 `ALL`을 `forceSync`와 함께 넘긴다. 인자는 `UpdateBindings(kinds, scope, forceSync)`.
- 동기 마스크: `OWED | ACTIONS | SWITCHES`. `OWED`는 프로브 전까지 지금처럼 두고, `ACTIONS`와 `SWITCHES`는 커밋 2에서 뺀다.
- 늦은 값 마스크: `TALENTS | SPELLS | GAME_BINDINGS`.
- 프로필 쓰기 마스크는 관문이 정할 일이라 커밋 2로 넘긴다. 후보는 `ACTIONS | SWITCHES | OPTIONS`.
- `scope`의 칸은 넷이고 모두 집합이라 쌓을 때 합집합이 단순하다. 칸을 더해도 부르는 곳은 바뀌지 않는다.
  - `keys`: 키 이름(`{ ["CTRL-F1"] = true }`). 액션 편집이 채운다.
  - `switches`: 스위치 이름(`{ ["$burst"] = true }`). 스위치 정의 편집이 채운다.
  - `flyouts`: 플라이아웃 ID. 플라이아웃 액션은 `action.value`가 그 ID이고, `Flyout.lua`는 ID마다 다시 지으며
    (`RebuildFlyout(entry, flyoutID)`) 쓸 수 있는지가 바뀌었는지를 돌려주니 어느 ID인지 안다.
  - `macros`: **있던 것이 없어졌거나 없던 것이 생긴** 매크로 이름. 빌드가 매크로에서 보는 것은 그 이름의 매크로가 있는지 없는지
    하나뿐이다(`GetMissingMacroName`). 공용인지 캐릭터용인지, 내용이 뭔지는 빌드에 들어가지 않는다(소유자). 그런데
    `UPDATE_MACROS`는 어느 매크로가 바뀌었는지 알려 주지 않는다. 그래서 우리 `MACRO` 액션이 부르는 이름들과 각각이 있는지를
    빌드할 때마다 적어 두고, 이벤트가 오면 그 이름들의 존재만 다시 본다. 바뀐 것이 없으면 요청하지 않는다. 매크로 편집기에서
    글자마다 오는 이벤트가 대부분 여기서 끝난다.

### 2-2. 예약과 그 사이의 빌드

- **요청은 이유의 집합으로 쌓인다.** 빌드는 짓기 직전에 집합을 통째로 떼어 간다. 빌드가 도는 동안이나 끝난 뒤에 들어온 요청은
  새 집합에 쌓이고 지워지지 않는다. 판단은 빌드보다 먼저 왔는지 뒤에 왔는지이고, 같은 프레임인지는 묻지 않는다. 그래서 빌드한
  시각을 기억하지 않는다. 시각으로 건너뛰면 빌드 뒤에 바뀐 것을 놓친다.
- **늦은 값을 기다리는 이유는 사이의 빌드가 채우지 못한다.** `bindings`(로그인 때 여러 번 오고 그 사이에 시전 조합키 값이
  NONE에서 움직인다), `talents`(특성을 바꾸면 주문서가 비동기로 갱신된다, `SpellPicker.lua`의 `OnEvent`), `pvpTalents`,
  `levelUp`, `learnedSpell`. 직접 빌드나 전투 시작 빌드가 사이에 돌아도 남아서, 다음 프레임의 예약 빌드만 채운다. 그 예약 빌드는
  늦은 이유도 채운다. 남기면 매 프레임 다시 걸린다. 다음 프레임이면 충분하다는 것은 관찰이지 측정이 아니다(소유자: 옛 값을 읽은
  일이 관찰된 적 없음).
- **거절된 빌드는 떼어 간 이유를 버린다.** 전투로 거절되면 `updateBindingsSuspended`가 전투 뒤의 빌드를 빚지고, 전문화를 아직
  모르면 `Events.lua`가 다시 묻는다. 남기면 타이머가 전투 내내 돈다.
- **반환값:** 바로 지었으면 `true`, 거절되면 `false`, 예약했으면 `nil`.

### 2-3. 첫 호출만 바로 짓지 않는다

"버스트의 첫 호출은 바로 짓고 나머지는 예약"은 받지 않았다. 우리를 부르는 길에서 첫 호출은 상태가 가장 덜 끝난 순간이다.

- override를 다시 거는 애드온은 `ClearOverrideBindings`부터 부르고 곧바로 `SetOverrideBinding`으로 다시 건다. 지우는 호출에서
  지으면 빈 키로 보고 우리 시전 조합키를 건다.
- `UPDATE_BINDINGS`는 로그인 때 값이 NONE에서 최종값으로 움직이는 중에 온다
  (`handing-the-rest-of-a-key-to-the-game.md`).
- `UPDATE_MACROS`는 매크로 편집기에서 이름을 반쯤 친 중에 온다.

### 2-4. 전투 시작

- **우리 `PLAYER_REGEN_DISABLED` 핸들러에서 예약이 있으면 한 번 짓는다.** 그 핸들러 안에서는 아직 잠기지 않았고, 같은 프레임의
  다음 이벤트부터 잠긴다(`trimming-the-tail-key-beat.md`의 `Probe_CombatPush` 측정, `reading-back-what-you-just-set.md`). 타이머는
  다음 프레임에 도니 잠긴 뒤다.
- **다른 애드온이 일으키는 리빌드는 모두 예약이다(소유자).** 그쪽이 몇 번 부를지는 그쪽이 정하므로, 훅에서 지으면 그 횟수만큼
  전체 리빌드가 돈다.
- **우리 핸들러 뒤에 다른 애드온이 일으킨 변경은 전투 뒤로 간다. 한 번 더 짓지 않는다(소유자).** 그쪽 핸들러가 끝나는 순간을
  알려 주는 자리가 없어서, 더 지으려면 그쪽의 첫 호출에서 지어야 한다. 2-3의 이유로 그건 지금보다 나빠질 수 있다. 다시 볼 조건은
  둘이다. 잠금이 정확히 언제 시작되는지 재서 그쪽 핸들러 뒤, 잠기기 전에 돌 자리가 나올 때. 또는 2-8의 재사용으로 빌드 한 번이
  충분히 싸져서, 그 창 안에서는 그쪽의 호출마다 지어도 될 때.
- **전투 시작 빌드 뒤에 남은 늦은 이유는 타이머를 걸지 않는다(소유자, 아직 구현 안 함).** 걸면 잠긴 프레임에 돌아 거절되고,
  `OnBindingsSuspended`가 와서 사용자가 아무것도 안 바꿨는데 "전투가 끝나면 적용된다" 알림이 전투 내내 뜬다. 대신
  `updateBindingsSuspended`만 세워 전투 뒤에 짓게 하고 알림은 내지 않는다.

### 2-5. 부르는 쪽은 비동기를 예상한다

- **로그인 말고는 모두 비동기를 예상한다(소유자).** 전투 중에도 창을 쓰게 했으니 전투 중에 설정이 바뀐다. 그때는 동기로 불러도
  빌드가 거절되고 `OnBindingsUpdated`는 전투가 끝날 때까지 오지 않는다. 그러니 원래부터 호출 다음 줄에서 빌드가 끝났다고 가정하면
  안 됐다. 빌드 뒤에 할 일은 빌드 신호에 건다.
- **로그인도 동기가 필요한지는 따진다(소유자).** 지금 근거는 "전투 중 접속은 첫 `OnUpdate` 전에 잠금까지 다 온다"는 측정 하나다
  (`Events.lua`의 `PLAYER_LOGIN` 주석). `PLAYER_LOGIN` 때 빌드가 읽는 값(전문화, 특성, 주문서, 단축키, 매크로)이 아직 안 들어와
  있으면 동기로 지어도 빈 값으로 짓는다. 4절의 프로브로 가른다.
- **전문화 변경 이벤트는 동기일 필요가 없다.** `Events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED`를 로그인이 같이 써서 덩달아 동기일
  뿐이다. 전문화는 전투 중에 못 바꾼다. 초안에서는 로그인만 `forceSync`를 넘긴다. 함수를 어떻게 가를지는 프로브 뒤에 정한다.
- **`FlushContextKeys`는 빌드와 상관없다.** 전투 중이라 보안 쪽으로 못 넘긴 양보 키 목록을 전투 뒤에 넘긴다. 리빌드가 돌면
  `BakeContextKeys`가 같은 목록을 넘기며 `pendingPush`를 지우니 할 일이 없고, 리빌드가 안 돌 때만 넘긴다. 순서가 바뀌어도 결과가
  같다.

### 2-6. UI는 빌드 결과와 프로필을 나눠 듣는다

Debind 전체에서 빌드가 채우고 빌드 밖에서 읽히는 값을 찾은 결과다.

**빌드 결과에 기대는 것 (빌드 신호를 계속 듣는다)**
- 발동 순서 줄의 "실행되지 않음" 표시와 행 툴팁: `IsUnreachableAction`(`MakeRow`의 `row.unreachable`, `ActionTooltip.lua`).
- 키보드 열 머리줄의 회색과 그 툴팁: `IsKeyHandled`(`DebindUI.lua`).
- 스위치 행의 켜짐·꺼짐: `GetSwitchValue`. 빌드 안의 `ApplySwitchResets`와 누름이 채우고, 탭은 `switchValueSerial`을 매 프레임 본다.
- "전투가 끝나면 적용된다" 알림: `OnBindingsSuspended`.

**프로필에 기대는데 신호가 없어 빌드 신호를 빌려 쓰는 것 (3절의 관문 신호로 옮긴다)**
- 액션 목록 다시 짓기: `OnBindingsUpdated` → `LayerPanel:Refresh(true)`.
- 키보드 열 다시 짓기: `OnBindingsUpdated` → `Update()` → `DebindResultPanel:Refresh`.
- 스위치 탭의 사용처와 목록: `OnBindingsUpdated` → `CollectSwitchUsage`.
- 저장소 탭의 실시간 행: `OnBindingsUpdated`·`OnBindingsSuspended` → `RefreshLive`. 빌드가 거절되면 `OnBindingsUpdated`가 안
  오니 `OnBindingsSuspended`를 덧대 들은 자리다.

액션 목록과 키보드 열은 둘이 섞여 있다. 목록은 프로필 신호로 다시 짓고, 빌드 신호로는 행의 표시만 다시 그려야 한다.

**지금 깨져 있는 것:** 목록 다시 그리기를 `OnBindingsUpdated`에만 맡긴 자리(매크로 본문 저장 `DebindUI.lua`의 `ActionsChanged`
뒤, 메뉴의 `MenuResponse.Refresh`)는 전투 중에 프로필이 바뀌어도 창의 목록이 전투가 끝날 때까지 옛 상태로 남는다. 이번 변경 전부터
그랬다.

### 2-7. 편집을 예약으로 돌려도 틀어지는 것이 없다

`UpdateBindings`를 부르는 곳마다 호출 뒤에 도는 것을 따라간 결과다.

| 부르는 곳 | 호출 뒤 | 빌드 결과를 읽나 |
|---|---|---|
| 로그인(`Events.PLAYER_LOGIN`) | 메시지, 이전 대화상자, `AttachClickCastFrames` | 안 읽는다. 동기의 이유는 게임 쪽(2-5) |
| 전문화 변경 이벤트 | 없음 | 안 읽는다 |
| 전투 뒤 재시도 | `FlushContextKeys` | 안 읽는다 |
| `ActionsChanged`(DebindUI.lua 11곳, `Menus/`) | `Refresh(true)`, `Update()`, `ScrollActionIntoView`, `DebindResultPanel:Refresh`, `MenuResponse.Refresh`, `DebindMacroFrame:Open` | 앞의 둘이 표시를 그릴 때만 읽는다. 다음 프레임에 `OnBindingsUpdated`가 둘 다 다시 부르고, 둘 다 스크롤 자리를 지킨다 |
| DebindUI.lua 행 지우기 둘 | `Refresh(true)` | 위와 같다 |
| 오른쪽 클릭 메뉴(`CloseDialogsAndRefetchElementData`) | 행 다시 찾기, `ShowEditDropdown` | 안 읽는다. 동기 빌드 없이 목록을 고치는 길은 매크로 본문 저장 하나이고, 그건 `action.value`만 바꾼다. 메뉴는 `action`과 `layer`만 든다 |
| SwitchesUI.lua `SetMode`, `SetStartValue`, `CreateOverrideAt`, `OnExprCommitted` | `RefreshSettings`, `UpdateRows` | `UpdateRows`가 스위치 값을 읽어 한 프레임 옛 값을 그린다. 빌드가 `switchValueSerial`을 올리면 다음 프레임에 다시 그린다 |
| SwitchesUI.lua 나머지 다섯 | 없거나 `PickLayer`·`RefreshSettings` | 안 읽는다 |
| StorageUI.lua 스위치 가져오기 | 메시지, `NotifyProfileChanged`, `RebuildSwitchItems`, `RefreshPreview` | 안 읽는다 |
| SettingsTab.lua 10곳, Flyout, 훅, 이벤트들, 벤치 명령 | 없음 | 안 읽는다 |
| 벤치 `Rebuilds.lua` | 측정 기록 | 읽는다. `forceSync` |

목록에서 무엇을 보일지 거르는 필터(`ActionPassesFilters`, `KeyGroupPasses`)와 메뉴(`Menus/`)는 빌드 결과를 읽지 않는다. 킷 케이스
가운데 UI 길을 지난 뒤 빌드 결과를 읽는 곳(KeyGroups, Panels, Switches)은 그 전에 `ApplyBindings`를 부르거나, 빌드가 아니라 토글이
쓴 값을 읽는다.

동기를 전제로 쓴 주석이 셋 있다. 편집을 예약으로 돌리는 커밋에서 고친다.
- `DebindUI.lua`의 `CloseDialogsAndRefetchElementData` 머리주석: "닫는 길이 프로필을 건드리면 `UpdateBindings`,
  `OnBindingsUpdated`, `Refresh(true)`로 이어져 목록이 통째로 새로 지어진다."
- `DebindUI.lua` 오른쪽 클릭의 "매크로 본문 저장이 딸려 오면 목록이 통째로 다시 지어진다 - 먼저 집으면 그 테이블이 낡는다."
- `SwitchesUI.lua`의 `SetMode` 머리주석: "The rebuild is what applies it."

### 2-8. 앞의 빌드 결과 재사용 (이 작업의 범위 밖)

`scope`의 모양을 이 작업에서 정하는 까닭이다. 구현은 하지 않는다(소유자).

**노리는 것은 전투 시작이다(소유자).** 빌드가 충분히 싸지면, 다른 애드온이 우리 리빌드를 일으키고 그게 `PLAYER_REGEN_DISABLED`
안일 때도 공격적으로 지을 수 있다(2-4). 그때는 첫 호출만이 아니라 **그쪽의 호출마다** 짓는다. 그러면 2-3의 덜 끝난 상태 문제도
사라진다. 지우는 호출에서 지은 빈 키를 다시 거는 호출의 빌드가 덮어쓰고, 잠기기 전 마지막 빌드가 그쪽의 최종 상태를 담는다.

**판단 기준은 솔버가 아니라 빌드 한 번 전체의 비용이다.** override 훅이 알려 주는 것은 시전 조합키 쪽의 변화인데, 조합키는 솔버가
아니라 방출 단계에서 모든 키를 보고 정한다. 솔버만 키별로 재사용해서는 이 경우가 거의 싸지지 않는다. 방출과 보안 쪽 적용까지
범위만큼만 하게 되어야 이 목적에 닿는다.

- **솔버는 키마다 따로 돈다.** `CheckUnreachableBindings`는 키 하나의 바인딩 목록만 받고, 열 배치(`buildLayout`)도 그 목록에서만
  만든다. 그래서 키 A의 판정은 키 A에 선 바인딩이 같으면 같다.
- **범위를 짚을 수 있는 이유:** 액션 편집은 그 액션의 지금 키와 옛 키(`BuildKeyMap`은 바인딩을 `action.key`에만 넣는다). 스위치
  정의는 그 스위치를 부르는 액션들의 키(무시된 스위치는 그 스위치를 부르는 액션의 바인딩에서만 빠진다, `FillBinding`. 어느 액션이
  부르는지는 `ActionNamesSwitch`가 답한다). 계산식의 내용과 재설정 값은 보안 쪽 스위치 부분에만 닿고 솔버에는 닿지 않는다.
  매크로는 존재가 바뀐 이름을 부르는 `MACRO` 액션의 키, 플라이아웃은 그 ID를 쓰는 액션의 키다.
- **전체를 다시 푸는 이유:** 전문화, 특성, 아는 주문처럼 어느 액션이 영향을 받는지 미리 알 수 없는 것들.
  `SpecConditionHolds`, `TalentConditionHolds`, `KnownConditionCanHold`가 바인딩을 빼거나 넣는다.
- **솔버 뒤는 여전히 전체다.** 보안 쪽은 리빌드마다 통째로 비우고 모든 키의 레코드를 다시 쓴다. 시전 조합키, 상태 드라이버,
  판정 루프, 추적할 스위치는 전체의 합집합이다.
- 할 값어치는 재 보고 정한다. 벤치가 리빌드 단계별 시간을 남기니(`Bench.Report("rebuild", ...)`), 큰 프로필에서 모으기
  단계(`BuildKeyMap`과 솔버)의 몫을 본다. 솔버에는 호출 하나가 프레임을 멈추지 않게 하는 작업 예산이 있다. 키 하나가 비쌀 수
  있다는 뜻이다.

## 3. 프로필 관문 (debind-5a와 나눈 초안)

debind-5a(세션 ID `d8ea0bdb-ac41-41ab-b9f4-c97e5c222902`)가 저장소 탭에서 "프로필이 바뀌었다"를 알리는 신호가 없다는 것을 찾고
소유자와 논의한 초안이다. 정해진 것은 아니다.

- `DoUpdateProfile(fn)`로 쓰기를 감싼다. `fn`은 쓴 것의 `kinds`와 `scope`를 돌려주고, 안 썼으면 nil.
- 바깥 호출이 묶음을 만들고, 안쪽 호출(`MergeSwitch` → `DeleteSwitch` 등)은 거기에 보탠다. 바깥 호출이 끝날 때 모인 `kinds`와
  `scope`로 `UpdateBindings`를 한 번 부르고, 빌드가 거절돼도 "프로필이 바뀌었다" 신호를 낸다.
- 쓰기 기본 함수(레이어 `Insert`/`Remove`, 키 바꾸기, 배지 떼기, `SetSwitchAnswer` 등)가 "바뀜"을 표시한다. DEBUG에서는 이유 없는
  표시와 범위 밖의 쓰기를 오류로 낸다.
- `kinds`에 "프로필 쓰기" 마스크가 필요하다. 관문이 `fn`이 돌려준 것을 그 마스크로 확인한다.
- **`scope`는 `fn`의 선언과 쓰기 기본 함수의 기록을 같이 쓴다(소유자).** `fn`에게만 맡기면 빠뜨리기 쉬운 것이 옛 키다. 키를 바꾸는
  쓰기는 옛 키와 새 키를 다 넘겨야 하고, 옛 키를 빠뜨리면 사라진 액션이 그 키의 판정에 남는다. 쓰기 기본 함수는 쓰는 순간을 보니
  둘 다 안다. 그래서 기본 함수가 실제로 건드린 키를 모으고, DEBUG에서는 `fn`이 돌려준 `scope`가 그걸 다 덮는지 확인해 아니면
  오류를 낸다. 배포판은 둘의 합집합을 쓴다.

이 브랜치와 겹치는 곳: 편집 자리 40곳(이유를 넘기게 고친 자리를 관문이 다시 감싼다), 이유 플래그 표, 2-6의 UI 나누기, 2-7의 주석 셋.

## 4. 남은 일

### 로그인 프로브 (새 세션이 맨 먼저 한다)

2-5의 질문을 가른다. 로그인에도 동기 빌드가 필요한가, 그리고 그때 빌드가 읽는 값이 다 들어와 있는가.

- **프로브는 커밋하지 않는다(소유자).** 버리는 애드온이니 `.zzz/` 아래에 둔다. `.zzz/`는 git이 무시하고 패키저도 점으로 시작하는
  폴더를 건너뛴다(CLAUDE.md). 게임에 올리는 길은 `dev-setup.md`에 있다. 측정이 끝나면 지운다.
- **결과는 이 문서에 남긴다.** 측정한 날, 클라이언트와 빌드, 상황, 이벤트별로 본 값. 프로브를 지운 뒤에도 남는 것은 이것뿐이다.
- **재는 상황:** 평소 로그인, `/reload`, 전투 중 `/reload`, 그리고 할 수 있다면 전투 중인 우두머리 전투에 다시 접속하기.
- **재는 때:** 프로브 파일이 읽힐 때, `ADDON_LOADED`(Debind), `PLAYER_LOGIN`, `PLAYER_ENTERING_WORLD`, `SPELLS_CHANGED`,
  `ACTIVE_PLAYER_SPECIALIZATION_CHANGED`, `TRAIT_CONFIG_UPDATED`, `UPDATE_BINDINGS`, `UPDATE_MACROS`, `PLAYER_REGEN_DISABLED`, 첫
  `OnUpdate`. 이벤트마다 도착 순서와 `debugprofilestop()`을 같이 남긴다.
- **매번 남기는 값:** `InCombatLockdown()`, 전문화(`C_SpecializationInfo.GetSpecialization()`), 활성 특성 설정
  (`C_ClassTalents.GetActiveConfigID()`), 그 캐릭터가 특성으로 얻는 주문 하나와 기본 주문 하나의 `[known:<id>]`, 시전 조합키
  (`GetModifiedClick("SELFCAST")`, `GetModifiedClick("FOCUSCAST")`), 단축키 하나의 `GetBindingKey`, 매크로 수(`GetNumMacros()`)와
  이름 하나의 `GetMacroIndexByName`.
- **판정:** 빌드가 읽는 값이 `PLAYER_LOGIN`에서 이미 최종값이고 잠금보다 먼저라면 로그인 동기는 지금처럼 둔다. 최종값이 잠금보다
  늦게 온다면 로그인 동기는 빈 값으로 짓는 것이니 의미가 없고, 동기 마스크와 `forceSync`에서 로그인을 뺀다.

### 커밋 1 (#23)

이미 브랜치에 있는 것: 진입점과 이유 표(문자열), 집합을 떼어 가는 빌드, 늦은 이유, 전투 시작 빌드, 부르는 곳 전부, 새 스펙
`rebuildqueue_spec`, 문서 넷(`reading-back-what-you-just-set.md`, `testing-a-change.md`, 작업 문서 둘)의 옛 이름, 일기.

남은 것:
1. 문자열 이유를 `UpdateBindings(kinds, scope)`로 바꾼다. `kinds` 비트 플래그와 동기 마스크·늦은 값 마스크, `kinds`·`scope`·`full`
   쌓기, 떼어 간 묶음의 벤치 보고(2-1).
2. 편집 kind(`ACTIONS`, `SWITCHES`)는 동기 마스크에 둔다. 그러면 UI 동작과 2-7의 주석 셋이 그대로 맞다. `OWED`도 지금처럼
   동기다. 로그인은 프로브 결과대로 `forceSync`를 넘기거나 뺀다.
3. 리뷰 지적을 고친다.
   - `Beat.lua`의 `RebuildCount`가 `UpdateBindings` 입구를 훅해서, 타이머 빌드를 못 센다. `OnBindingsUpdated`를 센다.
   - `Beat.lua`의 `pcall(DebindPrivate.UpdateBindings)`에 이유가 없다.
   - 거절된 빌드가 `false`가 아니라 `nil`을 돌려준다. `BuildBindings`가 거절에서 `false`를 돌려주게 하고 스펙에 넣는다.
   - `tests/canonical.lua`가 `UpdateBindings` 입구를 감싸서 타이머 빌드를 못 본다. 반쯤 고쳐 둔 상태다: 입구 감싸기를 빼고
     `OnBindingsUpdated`에서 검사하게 했고 머리주석을 맞췄다. 돌려 보지 않았다.
   - `reading-back-what-you-just-set.md`의 "`DebindPrivate.UpdateBindings()` finishes everything" 문단.
   - 전투 시작 빌드 뒤에 남은 늦은 이유(2-4).
   - `UpdateBindings("test", true)`처럼 같은 말을 두 번 하는 곳. `test`가 동기 이유이면서 `forceSync`도 준다. 초안대로 `test`를
     없애고 `ALL`과 `forceSync`로 부르면 사라진다. `ArmTimer()`를 두 번 부르는 것은 하나로 합친다.
4. `UpdateBindings`에 "동기 마스크만 바로 짓고, 전투 중에는 거절되니 부르는 쪽은 빌드가 끝났다고 가정하지 않는다"를 적는다.
   `OnBindingsUpdated`를 내보내는 자리에 "빌드 결과에 기대는 것만 듣는다"를 적는다.

### 커밋 2 (프로필 관문)

1. 관문 함수, 프로필 쓰기 마스크, "프로필이 바뀌었다" 신호(3절).
2. 2-6의 프로필에 기대는 화면을 그 신호로 옮긴다. 액션 목록과 키보드 열은 목록과 표시를 가른다.
3. 편집 이유를 동기 마스크에서 뺀다. 2-7의 주석 셋을 프로필 신호를 기준으로 고쳐 쓴다.
4. 관문 함수에 "프로필에 기대는 UI는 빌드 신호가 아니라 이 신호를 듣는다"를 적는다.

## 5. 정할 것

- 커밋 2를 어느 세션이 할지. debind-5a는 스위치 가져오기 UI를 만드는 세션이고, 이 브랜치가 들어갈 때까지 기다린다.
- 매크로의 존재만 보고 요청을 거르는 처리(2-1의 `macros`)를 커밋 1에 넣을지, 재사용과 함께 나중에 할지. `scope`를 읽지 않아도
  할 수 있다.
