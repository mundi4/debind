# 스니펫 창: 무엇이 어떻게 설치되고, 무엇을 보여 줄 만한가

> 상태: 설계를 정했고 구현은 아직 없다. 정한 것은 6절이다. 등록은 설치 자리에서 `RecordSnippet`으로 손으로 기록하고, 표는
> `!!DebindBench`의 기록 칸에 둔다. 주석이 든 날 본문은 정리한다(7절). 이 일에 앞서 굽기가 문자열을 가리게 하는 일은 끝났다
> (`baking-only-the-code-in-a-snippet.md`). 열린 것은 8절이다. 줄 번호는 `d291b10` 기준이다.
>
> 쓴 세션: `debind-18` (`[1d0a88]`). 2026-10-12~13에 소유자와 논의했다. 같은 시기 `debind-8b`가 리빌드 결과를 보는 일을
> `seeing-what-the-addon-built-in-development.md`로 따로 맡았고, 기록을 켜는 깃발(6-4)과 DEBUG로 갈리는 조각(3절)에서 그 문서와 만난다.
> 표를 DebindDev가 아니라 `!!DebindBench`에 두도록 0절, 6-2, 6-4, 8절을 고친 것은 `debind-8b`
> (세션 ID `06c810c6-7166-45fe-8523-7772054e44c7`)다. 소유자가 시켰다(2026-10-13).

## 0. 만들려는 것

개발 도구 애드온 `!!DebindBench`(`building-the-dev-tool-base.md`)에 창을 하나 둔다. 위에는 스니펫 목록이 든 드롭다운이 있고, 아래에는 고른 스니펫의 본문이 나온다.

목록을 어디서 채울지가 문제다. 본문이 남는 자리가 설치 방식마다 다르고, 어디에도 남지 않는 본문도 있다.

## 1. 설치 방식은 넷이다

| 방식 | 본문 수 | 다시 읽는 길 |
|---|---|---|
| 이름 붙은 속성 (`RunAttribute`/`RunFor`로 부름) | 1 | `GetAttribute`로 읽는다. 다만 속성 이름을 나열하는 API가 없어서 이름을 알아야 한다 |
| 스크립트 속성 (`_onattributechanged`, `_onclick`) | 1 | 위와 같다 |
| `SecureHandlerWrapScript` | pre, post | 남지 않는다. 되읽는 길은 `SecureHandlerUnwrapScript`뿐인데, 그건 감싼 것을 벗기고 전투 중에는 막힌다 |
| `SecureHandlerExecute` | 1 | 남지 않는다. 한 번 돌고 끝난다 |

다시 구울 수 있게 원본을 쥐고 있는 것은 `InstallSnippet`(`Snippets.lua`)뿐이다. 그 표 `rebakeable`은 file-local이고 이름이 없다.
이것을 거치는 곳은 넷이다: `UnitFrameClickPre`, `DefaultClickFrame`의 `OnClick` 래퍼, DEBUG에서만 서는 `EvalClickTimeKey`와
`EvalClickCastFrame`.

## 2. 본문 목록

"구움"은 `BakeSnippet`을 거치는지다. 거치면 줄 머리 주석이 빈 줄이 되고, 코드 자리의 `CONSTANTS.*`, `PROBE.*`가 치환된다. "?"는
확인하지 않은 것이다.

### 2-1. 로드 때 서는 속성

| 본문 | 위치 | 구움 |
|---|---|---|
| `SetSwitch`, `SetPetBattle`, `ToggleSwitch`, `SetUnit` | `SecureBindings.lua:556-711` | 아니다 |
| `SetRoleUnits` | `SecureBindings.lua:756` | 그렇다 |
| `ClearRoleUnits`, `UpdateGivenBackKeys`, `UpdateAllUnits`, `InitFrame`, `DeinitFrame` | `SecureBindings.lua:794-1028` | 아니다 |
| `setup_onenter`, `setup_onleave_wrap`, `setup_onleave_post` | `SecureBindings.lua:1158-1196` | 그렇다 |
| `setup_onleave` | `SecureBindings.lua:1160` | 아니다 |
| `clickcast_onenter`, `clickcast_onleave`, `GetUnitFrameUnit`, `clickcast_register` | `SecureBindings.lua:1209-1258` | 아니다 |
| `EvalClickTimeKey`, `EvalClickCastFrame` (DEBUG만) | `SecureBindings.lua:1984`, `:2035` | 그렇다 (`InstallSnippet`) |
| `UnitWatch`의 `OnGroupRosterChanged`, `_onattributechanged` | `UnitWatch.lua:443`, `:811` | 아니다 |
| `SwitchesUpdaterFrame`의 `_onattributechanged`, `_onclick` | `Switches.lua:20`, `:55` | 아니다 |
| Flyout opener의 `_onclick` (`OPENER_ONCLICK`) | `Flyout.lua:435` | ? (로드 때 `format`으로 만든다) |

### 2-2. 리빌드마다 다시 서는 속성

`JudgeLoop`이 만들어 굽고 `AssertSnippetCompiles`로 확인한다. `UpdateBindings.lua:498-513`에서 설치된다.

- `judge-<wake>`: wake마다 하나씩이다. 이번 리빌드에 없는 wake의 속성은 `nil`로 비운다.
- `JudgePass`
- `JudgeBeatBody`, `JudgeWatchCheck`: DEBUG에서만 선다.
- `BindingDriver`의 `_onattributechanged` (`plan.attrChangedSnippet`): beat 갈래만 구워지고(`JudgeLoop.lua:1844`), `UpdateAttrChangedHandler`
  (`UpdateBindings.lua:990`)가 그 뒤에 `state-giveback` 갈래를 날 문자열로 이어 붙인다. 컴파일 확인은 전체에 한다
  (`UpdateBindings.lua:1007`).

### 2-3. wrap

| 대상 | 위치 | 본문 |
|---|---|---|
| `DefaultClickFrame` `OnClick` | `SecureBindings.lua:1714` | pre, post. `InstallSnippet`으로 굽는다. pre는 `RESOLVE_UNIT_SNIPPET`, `BAKE_WINNER_MACROTEXT_SNIPPET`, `ACTION_SLOT_SNIPPET`, `CLICKCAST_ARRIVAL_SNIPPET` 등을 이어 붙인 것이다 |
| 유닛 프레임 `OnEnter`/`OnLeave`/`OnClick` | `FrameRegistry.lua:718` (`Reassemble`) | 본문은 2-1의 `setup_onenter`, `setup_onleave_wrap`+`setup_onleave_post`와 `UnitFrameClickPre`다. 프레임마다 감지만 본문은 셋이다 |
| `UnitWatch` 헤더 자식 `OnAttributeChanged` | `UnitWatch.lua:363` | `CheckUnits:format(alias, …)`. 별칭마다 본문이 다르다 |
| `UnitWatch` 자식 `OnAttributeChanged` | `UnitWatch.lua:481` | 날 문자열 |
| custom 버튼 1·2 `OnClick` | `UnitWatch.lua:947` | 날 문자열. 두 버튼에 같은 본문이다 |
| `StateDriverPeriod` manager `OnAttributeChanged` | `StateDriverPeriod.lua:89` | `HOLD_ZERO_SNIPPET`, pre만 있다 |
| Flyout 버튼 `OnClick` | `Flyout.lua:315` | 한 줄짜리 pre와 post. 버튼마다 같은 본문이다 |

`ReassembleBody`(`FrameRegistry.lua:671`)가 남의 래퍼를 벗겼다가 다시 감는 것과 `over_leave_pre`/`over_leave_post`에 담는 것은 남의
본문이다. 우리 목록에 들어갈 것이 아니다.

### 2-4. Execute (`Debind/`에 34곳, 모두 굽지 않는다)

- **A. 로드 때 한 번 도는 초기화 (6곳).** 제한 환경의 전역 표를 선언하고 frame ref를 받는다. `Debind.lua:18`, `SecureBindings.lua:48`
  (큰 선언 블록, 주석이 그대로 들어간다), `SecureBindings.lua:296`, `Switches.lua:16`, `UnitWatch.lua:45`, `UnitWatch.lua:59`.
- **B. 리빌드가 만드는 글 (5곳).** `bindingsMapSnippet`, `macroTextsSnippet`(`UpdateBindings.lua:492-493`), `switchesSnippet`(`:516`),
  `ClearPreviousBindings`(`:136`), `ContextKeys`(`BindingContexts.lua:140`). `ClearPreviousBindings`는 본문이 고정인데 리빌드마다 돌고
  주석이 들어 있다. `ContextKeys`는 컨텍스트가 바뀔 때도 다시 만든다.
- **C. 짧은 상태값 밀어넣기 (10곳).** `ZeroedByUs`, `GiveBack.*`, `ClickCastOnMouseDown`/`EmpowerTapControls`, `UnitRoles`를 세우고
  내리는 것, `PetBattleButtons[n]`, `unitNames`를 비우거나 차분을 넣는 것, `unitMap[unit] = nil`.
- **D. 이미 선 속성을 부르기만 하는 것 (10곳).** `self:RunAttribute("UpdateGivenBackKeys")`, `"JudgePass"`, `"UpdateAllUnits"`,
  `"SetPetBattle"`, `"OnGroupRosterChanged"`, `"ClearRoleUnits"`, `"SetUnit", alias, nil`, 그리고
  `RunFor(button, GetAttribute("InitFrame"/"DeinitFrame"))`.
- **E. frame ref를 받아 표에 올리는 고정 본문 (3곳).** 프레임마다 돈다. `Debind.lua:121`(delegate 프레임), `UnitWatch.lua:345`(헤더,
  `format`으로 별칭과 범위가 들어간다), `FrameRegistry.lua:686`(`STORE_OVERS_SNIPPET`).

## 3. DEBUG로 갈리는 곳

소유자 지적(2026-10-12): **클라이언트에서 테스트로 돌리는 것은 늘 DEBUG 빌드다.** 그래서 창이 보여 주는 본문은 항상 DEBUG판이다.

갈리는 곳은 다음과 같다. 전부 찾은 것은 아니다.

- **beat의 구조가 다르다** (`JudgeLoop.lua:1833-1838`). DEBUG에서는 beat 본문을 `JudgeBeatBody` 속성에 따로 두고 `RunAttribute`로
  부른다. 앞뒤에 `CallMethod("DebindBeatStart"/"DebindBeatEnd")`가 붙는다. 출시판은 그 자리에 본문을 바로 넣는다.
- **`JudgeWatchCheck`, `EvalClickTimeKey`, `EvalClickCastFrame`은 DEBUG에서만 선다.**
- **`DefaultClickFrame`의 `OnClick` pre에 `CallMethod`가 둘 더 들어간다.** `PRINT_BAKED_MACROTEXT_SNIPPET`(`printMacroText`)과
  `CLICKCAST_ARRIVAL_SNIPPET`(`OnClickCastArrival`)이다. 두 조각은 파일이 로드될 때 `DEBUG and [[…]] or ""`로 정해진다.
- **`UpdateBindingsMap` 생성 글에 줄이 더 붙는다.** 키마다 `-- <key>` 주석이 들어가고, tail 기록에는 `t.tail`, `t.command`가
  붙는다(`UpdateBindings.lua:851`, `KeyRecords.lua:577`).

`PROBE.*`는 이것과 다른 축이다. 킷이 `SnippetProbes.expand`를 세우고 `RebakeSnippets`로 다시 구울 때만 바뀌고, 끄면 원래대로 돌아간다.
스니펫 골든(`tools/check-snippets.js`)이 probe를 끈 결과를 잠근다. 위의 DEBUG 조각을 PROBE로 옮겨 개발 환경도 기본은 출시 바이트로 돌게 하자는 안은
`seeing-what-the-addon-built-in-development.md`가 다룬다.

## 4. 런타임에 바뀌는가

본문 이름마다 그 이름에 쓰는 곳을 모두 찾았다. 리터럴 이름은 `SetAttribute("<이름>"`, 변수 이름은 `SetAttribute(<변수>`로 찾았다.
변수 이름으로 쓰는 곳은 `wake.attribute` 하나뿐이고, 나머지는 본문이 아니라 값이다(매크로 텍스트, 별칭, 스위치).

| 본문 | 언제 다시 쓰이나 | 본문이 달라지나 |
|---|---|---|
| 2-1의 속성 중 `EvalClick*`를 뺀 전부 | 로드 때 한 번뿐이다. 다른 곳에서 쓰지 않는다 | 아니다. 구운 것들(`SetRoleUnits`, `setup_*`)은 `InstallSnippet` 밖이라 다시 구워지지 않는다. 이 본문들에는 `PROBE.*`가 없고 `CONSTANTS.*`만 있으므로 probe를 켜도 달라질 것이 없다 |
| `EvalClickTimeKey`, `EvalClickCastFrame`, `DefaultClickFrame` 래퍼, `UnitFrameClickPre` | `RebakeSnippets` 때. 부르는 곳은 킷(`TestHarness.lua:1025`, `:1040`)뿐이다 | probe 표에 따라 달라진다. 실제 플레이에서는 로드 뒤로 고정이다 |
| 2-2 전부 | 리빌드마다 | 달라진다. `judge-<wake>`는 생기거나 없어지기도 한다 |
| 유닛 프레임 래퍼 | `Reassemble` 때. 프레임 등록(`FrameRegistry.lua:1038-1039`, `:1117`), 남의 wrap을 들었을 때(`:788`), 다시 구울 때(`RewrapUnitFrames`) | 아니다. `OurBodies`가 그때그때 읽는 속성이 위의 고정 본문이라서다. `OnClick`만 `UnitFrameClickPre`를 따라 다시 구울 때 달라진다 |
| `UnitWatch` 헤더 자식 래퍼 (`CheckUnits`) | 헤더를 처음 만들 때, 그리고 슬롯이 늘 때. 리빌드가 `EnableUnitWatch(alias, slots)` → `SetUnitWatchSlots`로 부른다(`UnitWatch.lua:380-392`). 전에 감았던 자식을 벗기고 새 마지막 자식에 감는다 | **달라진다.** 별칭과 마지막 자식 번호 `to`가 `format`으로 들어간다. 슬롯은 늘기만 한다 |
| Execute E `UnitWatch.lua:345` | 위와 같은 때다(`WireHeader`) | 달라진다. `alias, from, to` |
| `UnitWatch` 로스터 감시 자식 래퍼, custom 버튼 래퍼, `StateDriverPeriod` 래퍼 | 로드 때 또는 처음 필요할 때 한 번뿐이다 | 아니다 |
| Flyout 버튼 래퍼 | 슬롯 버튼을 만들 때마다(`CreateSlotButton`) | 아니다. 모든 버튼에 같은 본문이다 |
| Execute A | 로드 때 한 번뿐이다 | 아니다 |
| Execute E `Debind.lua:121`, `FrameRegistry.lua:686` | delegate 프레임을 만들 때, `Reassemble`가 `OnLeave`를 다룰 때 | 아니다 |
| Execute B | 리빌드마다. `ContextKeys`는 컨텍스트가 바뀔 때도 | `ClearPreviousBindings`는 아니다. 나머지는 달라진다 |
| Execute C, D | 그때그때 | C는 값이 달라진다. D는 거의 고정된 한 줄이다 |

정리하면 실제 플레이에서 본문이 달라지는 것은 셋이다. 리빌드가 만드는 것(2-2, Execute B), `UnitWatch` 헤더의 `CheckUnits`와 그
짝 Execute, 그리고 Execute C의 값이다. 나머지는 로드 뒤로 고정이고, 그중 `InstallSnippet`의 넷만 킷이 probe를 켜고 끌 때 바뀐다.

## 5. 창에 보여 줄 가치

가르는 기준은 둘이다. 본문에 코드가 들어 있는가, 그리고 **도는 바이트를 소스에서 그대로 읽을 수 있는가.**

| 무리 | 가치 | 까닭 |
|---|---|---|
| 리빌드가 만드는 것 (2-2, Execute B) | **높다** | 소스에 없다. 설정과 스펙, 리빌드 결과로 정해진다. 지금은 DEBUG `dump`로 일부만 나가고(`UpdateBindingsMap`, `MacroTextEntries`, `SwitchExpressions snippet`, `_onattributechanged`), 그것도 DevTool이 있어야 보인다 |
| 조각을 이어 붙여 구운 정적 본문 (`DefaultClickFrame` pre/post, `EvalClick*`, `setup_onleave_wrap`) | **높다** | 소스에는 조각만 있다. 이어 붙여 구운 전체는 어디서도 볼 수 없다. `DefaultClickFrame`의 래퍼 본문은 `GetAttribute`로도 다시 읽히지 않는다 |
| 굽는 단일 정적 본문 (`SetRoleUnits`, `setup_onenter` 등) | 중간 | 소스와 거의 같다. 다른 것은 주석이 빠지고 `CONSTANTS`가 값으로 바뀐 것뿐이다 |
| 날 문자열 정적 본문 (2-1의 "아니다", 대부분의 wrap, Execute A·E) | 낮다 | 소스에 있는 그대로 돈다. `format`이 들어간 것(`CheckUnits`, `UnitWatch.lua:345`)은 별칭마다 하나씩 보여 줄 수 있지만 얻는 것이 적다 |
| Execute C | 없다 | 본문이 아니라 값이다. 마지막 값을 보고 싶다면 그건 상태를 보는 창이 할 일이다 |
| Execute D | 없다 | 호출 한 줄이다. 부르는 대상의 본문은 이미 속성으로 목록에 있다 |

같은 본문을 여러 프레임에 감는 것(유닛 프레임, Flyout 버튼, custom 버튼)은 프레임마다가 아니라 본문마다 한 항목이다.

창에 올릴 것은 15개 안팎이다. 가치가 중간인 것까지 넣으면 18개쯤이고, `judge-<wake>`는 설정에 따라 여러 개가 된다.

- 리빌드가 만드는 것(9): `JudgePass`, `judge-<wake>`, `_onattributechanged`, `bindingsMapSnippet`, `macroTextsSnippet`,
  `switchesSnippet`, `ContextKeys`, 그리고 DEBUG에서만 서는 `JudgeBeatBody`, `JudgeWatchCheck`
- 조각을 이어 붙여 구운 정적 본문(6): `DefaultClickFrame` 래퍼 pre와 post, `UnitFrameClickPre`, `setup_onleave_wrap`,
  `EvalClickTimeKey`, `EvalClickCastFrame`
- 가치가 중간인 것(3): `SetRoleUnits`, `setup_onenter`, `setup_onleave_post`

## 6. 등록: 설치하는 자리에서 손으로 기록한다

### 6-1. 버린 안과 정한 안

1. **설치 형태를 하나로 모으는 관문 (버림).** `InstallSnippet`을 테이블 인자로 넓혀서, 속성·wrap·Execute 설치를 모두 그 안에서 하자는
   안이었다. 2026-10-12에 소유자가 홀드했다. wrap을 감싸면 위험이 따라온다. `SecureHandlerWrapScript`의 전역 훅 둘,
   `movingOwnScripts`, 다시 감기 전에 벗기는 처리가 모두 걸린다.
2. **`BakeSnippet`을 관문으로 쓰는 안 (소유자, 버림).** 본문을 모두 굽기를 거치게 하고, 굽는 자리에서 기록하자는 안이었다.
   `BakeSnippet(str, name)`처럼 이름을 두 번째 인자로 받고, 이름이 있는 것만 보관해서 드롭다운에 올린다. 설치 코드는 건드리지
   않아도 된다는 점이 장점이었다. 걸리는 점은 둘이었다. 첫째, 구운 뒤에 다른 조각을 이어 붙이는 자리가 있다(2-2의
   `_onattributechanged`). 거기서 기록되는 것은 설치되는 본문이 아니라 그 앞 조각이다. 둘째, 리빌드가 없앤 `judge-<wake>` 항목이
   목록에 남는다.
3. **손으로 기록 (정함, 2026-10-13).** 올릴 본문이 15개 남짓이라 관문을 따로 둘 까닭이 약하다(소유자). 2번보다 나은 점이 둘 더 있다.
   - **2번으로 가면 Execute B까지 굽게 된다.** `bindingsMapSnippet`, `macroTextsSnippet`, `switchesSnippet`, `ContextKeys`는 굽지
     않는다. 이것들은 크고 리빌드마다 새로 만들어지니, 기록하려고 굽는 것은 리빌드마다 그만큼을 훑는 비용이다. 이 안을 정할 때는 굽기의
     치환이 문자열 안팎을 가리지 않아서, `macroTextsSnippet`에 `%q`로 들어간 사용자 매크로 텍스트가 리빌드를 깰 수도 있었다. 그 위험은
     `baking-only-the-code-in-a-snippet.md`가 없앴다.
   - **2번의 걸림돌 둘이 저절로 풀린다.** 설치하는 자리에서 이어 붙인 최종 문자열을 기록하므로 이어 붙이기가 문제가 되지 않는다. 없어진
     `judge-<wake>`는 속성을 비우는 바로 그 자리에서 지운다(6-5).

   약점은 기록을 빼먹으면 드롭다운에 안 나온다는 것 하나다. 동작에는 영향이 없으니 개발용 창에서는 받아들인다.

### 6-2. 기록은 Debind가 부르고, 표는 `!!DebindBench`에 둔다

DebindDev에 이름 목록을 두고 `GetAttribute`로 읽는 것만으로는 안 된다. 본문이 모두 속성인 것은 아니다. Execute B와
`DefaultClickFrame` 래퍼는 설치한 뒤 어디에도 남지 않는다. `judge-<wake>`는 이름이 리빌드마다 바뀐다. 그래서 기록은 Debind의
설치 자리에서 한다.

**`RecordSnippet`을 부르는 것은 Debind이고, `이름 → 본문` 표는 `!!DebindBench`의 기록 칸에 둔다.** 처음에는 표를 DebindDev에
두기로 했다(소유자, 2026-10-13). DebindDev를 개편해서 디버깅 기능을 그 애드온에 몰아 둘 계획이었다. 같은 날 그 개편이 새 애드온
`!!DebindBench`가 되었다. DebindDev는 그대로 두었다가 나중에 지우고 이것으로 대체한다(`building-the-dev-tool-base.md` 1절). 그래서
표도 처음부터 그쪽에 둔다. DebindDev에 두면 지울 때 다시 옮겨야 한다.

- **다리는 이미 있다.** `!!DebindBench`는 모든 애드온보다 먼저 로드되고 전역 `DebindBench`를 세운다. Debind는 `Debind.xml` 맨 앞의
  `DebindBench.lua`에서 그것을 찾아 `DebindPrivate.Bench`에 둔다. 그래서 Debind가 로드 중에 설치하는 본문도 빠지지 않는다. 표는
  `Bench.Records("snippets")`처럼 기능마다의 기록 칸 하나다(`building-the-dev-tool-base.md` 2-2).
- **Debind는 자기 것을 아무것도 전역으로 드러내지 않는다**(소유자). 전역을 세우는 것은 `!!DebindBench`뿐이다. Debind의 private 표는
  전역이 아니라 `AttachDebind`로 bench에 건네진다. `RecordSnippet`도 `DebindPrivate` 안에 둔다.
- **Debind 쪽 `RecordSnippet`은 bench가 없어도 견딘다.** 출시판에는 bench가 없고(`DebindBench.lua`의 본문은 `--@debug@` 안이라
  패키저가 지운다), 작업 트리에서도 bench를 끄고 돌릴 수 있다. 그럴 때 `DebindPrivate.Bench`는 nil이고, 본문을 그대로 돌려준다.

### 6-3. 기록하는 것은 설치 API에 넘기는 최종 문자열이다

목적은 최종 본문을 보여 주는 것이다. 주석을 빼는 것이 목적이 아니다(소유자). 그래서 창에서 `StripSnippetComments`를 따로 돌리지
않는다. 굽지 않는 본문은 넘기는 그대로, 주석이 든 채로 보여야 맞다. 주석은 7절에서 본문 쪽을 정리해 없앤다.

### 6-4. 이름과 꼴

`DebindPrivate.RecordSnippet(name, body)`. `BakeSnippet`, `InstallSnippet`, `RebakeSnippets`와 같은 동사 + `Snippet` 꼴이다.
"넘긴 본문을 적어 둔다"는 뜻만 담고, 설치나 표시는 하지 않는다.

**깃발이 켜져 있을 때만 적고, 꺼져 있으면 본문을 그대로 돌려준다.** 깃발은 처음에 `Constants.DEBUG`로 정했다(소유자, 2026-10-13).
나중에 바뀔 수 있고, 바꾸는 것은 함수 안의 확인 한 줄이라고 했다. 표가 `!!DebindBench`로 가면서 그 한 줄은 **`DebindPrivate.Bench`가
있는가**가 된다. 적을 표가 bench에 있으니 bench 없이는 적을 곳이 없다. bench는 작업 트리에서만 붙으므로 `Constants.DEBUG`를 따로 볼
까닭도 없다. bench는 Debind의 첫 파일보다 먼저 서므로, Debind가 로드되는 중에 설치되는 본문도 빠지지 않는다. 기록을 bench의 설정으로
켜고 끄고 싶어지면, 그 설정을 읽는 것도 같은 자리다.

굽기와 기록과 설치를 한 줄에 겹친다(소유자):

```lua
SecureHandlerExecute(BindingDriver, DebindPrivate.RecordSnippet("DriverInit", BakeSnippet([[
	...
]])));
```

- **받은 본문 하나만 돌려준다.** `BakeSnippet` 주석에 적힌 사고와 같은 이유다. `SecureHandlerWrapScript(f, script, header, pre, post)`에
  이 꼴을 쓸 때 값이 하나 더 새어 나가면, 그 값이 다음 인자 자리로 들어간다.
- **스캐너가 이 꼴을 잡는지 확인한다.** 한 겹 감싼 꼴(`SetAttribute("SetRoleUnits", BakeSnippet([==[...]==]))`)은 지금도 잡는다.
  두 겹에 이름 문자열 인자까지 붙은 꼴은 확인하지 않았다. `tools/check-snippets.js`가 세는 본문 개수가 줄지 않는지로 확인한다.

### 6-5. `nil` 본문은 지우기다

`RecordSnippet(name, nil)`은 그 항목을 지운다(소유자, 2026-10-13). 창은 지금 설치돼 있는 본문을 보여 준다. 그래서 속성이 비워진
본문은 목록에서도 빠진다. `(deleted)` 같은 이름으로 남기는 안은 버렸다. 다른 리빌드 본문은 이전 판을 남기지 않는데, 없어진 것만
남기면 그 본문만 몇 번째 리빌드의 것인지 모르는 채로 남는다. 리빌드 사이의 차이를 보고 싶어지면, 모든 항목의 이전 판을 함께 보여
주는 기능으로 따로 만든다.

기록은 설치 코드를 그대로 따라간다.

- `UpdateBindings.lua:498-501`은 이전 리빌드가 세운 wake 속성을 `_judgeWakeAttributesSet`으로 모두 찾아 `nil`로 비운다. 여기서
  `RecordSnippet(attribute, nil)`을 부른다. 이어서 502-506이 이번 리빌드의 wake를 다시 세우는데, 여기서 다시 기록한다.
- `UpdateBindings.lua:509-510`은 `plan.judgeWatchCheck`나 `plan.judgeBeatBody`가 `nil`인 리빌드에서는 그 자체가 지우기다. 같은 규칙이
  그대로 적용된다.

## 7. 주석이 든 채로 설치되는 날 본문

자잘한 본문까지 구울 필요는 없다(소유자). 다만 주석이 든 본문은 정리한다. 굽기를 거치게 하면 주석이 있던 줄이 빈 줄이 된다.
golden에서는 그 줄들만 움직이니, 다른 것이 바뀌지 않았다는 것을 diff로 확인할 수 있다. 굽기가 이제 문자열 안을 건드리지 않으므로
(`baking-only-the-code-in-a-snippet.md`), 이 본문들의 문자열 데이터는 굽기를 거쳐도 그대로다.

| 본문 | 위치 | 주석 줄 / 전체 줄 | 언제 도나 |
|---|---|---|---|
| 초기화 블록 (Execute) | `SecureBindings.lua:48` | 133 / 234 | 로드 때 한 번 |
| `SetUnit` | `SecureBindings.lua:711` | 10 / 30 | 유닛이 바뀔 때마다. 마우스 진입·이탈 본문도 이것을 부른다 |
| `UpdateGivenBackKeys` | `SecureBindings.lua:830` | 23 / 77 | 리빌드 때, 컨텍스트가 바뀔 때 |
| `InitFrame` | `SecureBindings.lua:1018` | 3 / 8 | 프레임을 등록할 때 |
| `UnitWatch`의 `_onattributechanged` | `UnitWatch.lua:811` | 12 / 78 | `UnitWatch` 속성이 바뀔 때 |
| `ClearPreviousBindings` (Execute) | `UpdateBindings.lua:136` | 19 / 64 | 리빌드마다 |
| `bindingsMapSnippet` (생성 글) | `UpdateBindings.lua:851` | 키마다 `-- <key>` 한 줄 | 리빌드마다, DEBUG에서만 |

찾은 방법: 체크들이 쓰는 `forEachSnippet`(`tools/lib/snippets.js`)으로 본문을 모두 돌면서 `--`로 시작하는 줄을 셌다. 이 스캐너는
`SetAttribute`, wrap, Execute, `InstallSnippet`에 직접 넘긴 본문만 본다. 생성기가 `appendLine`/`add`로 조립하는 글은 주석 문자열을
내보내는 곳을 grep으로 따로 찾았고, 나온 것은 `UpdateBindings.lua:851` 하나다. `setup_onenter`와 `InstallSnippet`의 본문들도
주석이 많지만 설치할 때 구워져서 빠진다.

**`ClearPreviousBindings`는 움직이지 않는 본문이다.** 긴 문자열 리터럴 하나뿐이고, `format`도, 이어 붙이는 조각도, DEBUG로 갈리는
부분도 없다. 리빌드마다 바이트까지 같은 본문이 Execute로 넘어간다. 그래서 로드 때 한 번 구워 지역 변수에 두고, 리빌드에서는 그것을
Execute로 넘긴다. 속성에 넣고 `RunAttribute`로 부르는 길도 있었다. 그쪽은 새 속성 이름이 하나 생기고 호출이 한 단계 더 끼는데,
`GetAttribute`로 다시 읽힌다는 이점은 6-2에 따라 쓸 일이 없다. 어느 쪽이든 관리가 쉽고 효율적인 쪽으로 하라는 것이 소유자 말이었다.

스캐너는 인자로 넘긴 지역 변수를 `local X_SNIPPET = [[...]]` 꼴일 때만 풀어낸다. 그래서 날 본문은 `_SNIPPET` 이름의 지역 변수에
두고, `BakeSnippet`은 그 변수를 넘기는 자리에서 부른다(`setup_onenter`와 같은 꼴).

## 8. 열린 것

세션도 읽을 수 있게 할지는 닫혔다. `seeing-what-the-addon-built-in-development.md` 5절이 정했다. 데이터는 하나이고,
벤치의 SavedVariables에 두어 세션은 `/reload` 뒤 파일로 읽고, 화면은 같은 표를 그린다. 기록 칸은 `Records(name)`으로 얻고
기능마다의 전역(`DebindBench_<기능>`)에 있으므로(`building-the-dev-tool-base.md` 1절), 스니펫 표도 그대로 그 길을 탄다. 그 전역
이름은 벤치 TOC의 `## SavedVariables:`에 더한다.

- **창의 모양.** 드롭다운과 본문 칸이라는 것 말고는 정하지 않았다. 리빌드 결과 창과 한 창으로 합치자는 안은 소유자가 이르다고 했다
  (2026-10-13).
