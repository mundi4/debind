# 개발 중에 애드온이 만든 것을 보는 길

> 상태: 조사와 결정은 끝났다(5절 "알아낸 것", "정한 것"). 바탕을 만드는 계획은 `building-the-dev-tool-base.md`에 있다. 구현은
> 없다. 줄 번호는 `191d745` 기준이다.
>
> 쓴 세션: `debind-8b` (`[a2fb1d]`, 세션 ID `06c810c6-7166-45fe-8523-7772054e44c7`). 2026-10-13에 소유자와 논의했다.

## 0. 문제

소유자(2026-10-13): **최종적으로 리빌드 때 만들어진 결과를 내가 볼 수단이 없다.** 리빌드 한 번에 솔버, 키맵, beat에 들어가는
것들까지 엄청나게 많은 것이 계산되는데, 그것을 어디서 확인하느냐는 것이다. restricted 환경 때문에 디버깅이 힘든 것도 있지만,
그것만이 아니라 **디버깅 도구 자체가 거의 없다.**

처음 물은 것은 "SavedVariables보다 먼저 `Constants.DEBUG`를 읽는 곳"이었다. 개발 환경에서는 늘 DEBUG가 켜진 채로만
테스트할 수 있다는 점 때문이었다. 이야기가 넓어져서 그 질문은 2번 요구의 일부가 됐다(4절).

## 1. 요구

1. **리빌드가 최종적으로 세운 결과를 볼 수 있어야 한다.**
2. **스니펫에 들어가는 계측은 DebindDev의 설정이 켜고 끄고, 본문을 구울 때 그 설정이 반영되어야 한다.** 예를 들면 타이밍 측정이다.
   설정은 당연히 DebindDev에 있다(소유자). 지금도 어느 정도는 되어 있다(4-2).
3. 소유자가 말한 것 말고도, 코드를 읽고 개발 중에 볼 가치가 있다고 본 것을 조사한다. 3절이 그 결과다.
4. **값을 보는 것만이 아니다.** 소유자: *"단순히 이런 값만 보는것 외에 추가해야할 것들이 많잖아"*. 예로 든 것은 측정 토글,
   리빌드를 강제로 돌려서 걸리는 시간을 재는 것, 마지막 리빌드 시간을 보관하고 보여 주는 것, state driver 주기를 조정하고
   지금 값을 보여 주는 것이다.
   - 주기는 사용자 설정에 슬라이더가 이미 있지만(`SettingsTab.lua:442-450`), 그것은 저장되는 `Options().stateDriverPeriod`에
     쓰고 리빌드를 예약한다. 킷은 그 대신 `StateDriverPeriod.Chosen`을 바꿔치기한다(`TestHarness.lua`의 `SetIsolated`). 실제로
     걸린 값은 `StateDriverPeriod.Wanted`와 `Apply`가 정하고, 0을 우리가 세웠는지는 `ZeroedByUs`가 안다
     (`StateDriverPeriod.lua:52-73`, `227`).
   - 리빌드 시간을 재는 곳은 없다. DEBUG의 `dump("UpdateBindings")`가 리빌드마다 시각이 붙은 DevTool 항목을 남기는 것이
     전부다(`UpdateBindings.lua:695-703`).

   **이미 재 본 적이 있는 것.** 아래 프로브들은 대부분 한 번 쓰고 버릴 것을 전제로 만든 것이라 엉성하다(소유자). 그래서 도구의
   바탕으로 삼지 않는다. 쓸모는 무엇을 어디서 재 봤는지와 그 결과를 알려 주는 데까지다. 킷의 `PeriodKit`과 `EnableProbes`는
   손보며 쓰는 코드지만, 테스트 안에서만 쓰도록 짜여 있다.

   | 예 | 있는 것 | 한계 |
   |---|---|---|
   | 측정 토글 | beat 시간 훅 `DebindBeatStart`/`End` → `OnBeatTimed`(`Debind.lua:463-473`, `JudgeLoop.lua:1835-1844`). 킷의 `EnableProbes`(`TestHarness.lua:994-1039`) | 훅은 DEBUG로 늘 켜져 있고 끌 수 없다. `EnableProbes`는 테스트 안에서만 켠다 |
   | 리빌드 시간 | 없다 | DEBUG `dump("UpdateBindings")`의 DevTool 항목에 시각만 붙는다 |
   | 주기 조정 | 킷의 `PeriodKit`(`TestHarness.lua:443-529`)이 저장값을 건드리지 않고 `StateDriverPeriod.Chosen`을 바꿔치기한다. `Probe_PeriodEquivalence`(`/debfps`)는 `maxFPS`를 단계별로 바꿔 가며 `updatetime` 스로틀을 재현한다 | `PeriodKit`은 테스트 안에서만 쓴다. 프로브는 일회성이고 결과는 `DebindDevDB`에 쓰여 `/reload` 뒤에 읽힌다 |
   | 지금 값 표시 | `Probe_UpdateOrder`의 `/debud`가 매니저 pass와 그중 우리 beat의 몫을 화면 왼쪽 위에 0.5초마다 띄운다(`Probe_UpdateOrder.lua:380-428`). `Probe_StateDriverPass`(`/debsdp`, `/debbeat`)는 pass 한 번의 비용과 우리 몫을 잰다 | 둘 다 TOC에서 주석 처리돼 있다. `Probe_StateDriverPass`는 `1440484`가 내렸다 |
   | beat 시간 | `Probe_StateDriverPass`(`/debsdp`, `/debbeat`), `OnBeatTimed`로 듣는다 | DEBUG beat는 배포판에 없는 `RunAttribute` 한 번을 더 들고, 매니저가 우리 드라이버에 하는 일은 빠진다(`Probe_StateDriverPass.lua:16-19`). TOC에서 주석 처리돼 있다 |
   | beat를 이룰 조각의 비용 | `Probe_BeatCost`(`/debbc`) | 재는 동안 게임이 10초쯤 멈춘다(소유자). 케이스마다 `COUNT` 1000번을 `ROUNDS` 15라운드, 모두 한 번에 돈다(`Probe_BeatCost.lua:5-9`, `39`) |
   | 그 밖의 측정 | `Probe_UnitCell`(`/debuc`), `Probe_GateWords`의 `time`·`bench`, `SolverStats`(`Solver.lua:376-377`) | 프로브는 일회성이다. `SolverStats`는 키마다 리셋돼 마지막 키만 남는다 |

   **측정은 여러 프레임에 나눠 돈다.** 소유자: *"이걸 사실 여러프레임에 걸쳐서 나눠서 측정을 하면 프리즈 없이 잴 수 있단 말이야"*.
   측정 도구는 게임을 멈추지 않는다. 라운드나 케이스를 프레임마다 조금씩 돌리고 결과를 모은다. 프로브의 멈춤은 한 번 쓰고
   버릴 것이라 감내했을 뿐이고, 계속 쓰는 도구라면 용납하지 않는다(소유자).

   소유자의 예 말고 내가 꼽은 것은 아래와 같다. 우선순위는 없다. 필요가 생길 때 바탕 위에 붙인다(5절).
   - **시간축 기록**: 리빌드 계기와 횟수, 누름과 이긴 레코드, beat의 변화, give-back 전환, 유닛 변경, 프레임 등록과 거부.
   - **"왜"의 설명**: 키나 액션 하나에서 결론까지의 사슬(3-1).
   - **비교**: 리빌드 앞뒤, 코드 변경 앞뒤, 개발판과 배포판 바이트.
   - **조작**: 리빌드 강제 실행, 계측 켜고 끄기, 다시 굽기, 상태 강제, 누름 흉내. 킷 안에는 일부 있지만 테스트 밖에서 쓰는 도구가
     아니다.
   - **자가 점검**: 말없는 실패를 드러낸다. 리빌드 뒤 `GetBindingAction`이 의도와 맞는가, 본문이 끝까지 돌았는가.
     `PROBE.WatchCheck`가 이 꼴인데 테스트 안에서만 돈다.
   - **성능**: 리빌드 단계별 시간, 키별 `SolverStats`(지금은 마지막 키만 남는다), beat 비용.
   - **내보내기**: 세션이 읽게 SavedVariables에 일정한 구조로 남기기, 사람에게는 복사 상자.
   - **사용자 쪽 진단**: 배포판 사용자의 상태를 받아 올 길. 범위가 다르므로 이 일에 넣을지부터 정한다.

5. **다른 애드온이 무엇을 하는지 볼 수 있어야 한다.** 소유자: *"개발 환경에서 다른 애드온들이 어떻게 돌아가는지를 알야아할때가
   있어. 어떤 이벤트를 등록하는지 등등. 가장 먼저 로드되면 훅 한번으로 쉽게 감지가 가능해"*. 지금은 남의 코드를 손으로 뒤진다.
   `StateDriverPeriod.lua` 머리주석의 "66개 애드온을 찾아봤다"가 그 예다.
   - **가장 먼저 로드되는 이름은 `!`로 시작하는 것이다.** 2026-10-13에 `_retail_`에서 쟀다. 의존성 없는 임시 애드온
     `!LoadFirstProbe`, `AALoadFirstProbe`, `_LoadFirstProbe`를 두고 각자 로드될 때 이미 로드된 애드온을 셌다. 순서는 `!`(0개),
     `AA`(1개), `_`(6개, `Debind`와 `DebindDev`보다 뒤)였다. ASCII 순서대로이고, `_`는 대문자보다 뒤다. 새 애드온의 이름은
     `!!`로 시작한다(소유자). `!` 하나로 시작하는 남의 애드온보다도 앞서게 하려는 것이다.
   - 블리자드 기본 UI 코드는 어떤 애드온보다 먼저 돌기 때문에, 거기서 하는 등록은 이 방법으로 잡히지 않는다.

**원칙: 있는 코드를 이어 붙여 만들지 않는다.** 소유자: *"난 엉성한걸 갖다붙여서 만들어진 누더기 도구때문에 고생하고 싶지 않거든.
기존 코드에서 아이디어를 차용할 순 있겠지만 갖다 쓰는건 조심해야해"*. 프로브와 킷의 코드는 무엇을 어떻게 쟀는지를 참고하는
데 쓴다. 코드를 그대로 가져오는 것은 그 코드가 이 도구의 쓰임에 맞게 짜였는지를 따로 따진 뒤에만 한다.

## 2. 지금 볼 수 있는 길

| 길 | 조건 | 한계 |
|---|---|---|
| `DebindPrivate.dump(name, t)` | DEBUG이고, `Constants.lua`가 돌 때 DevTool이나 ViragDevTool이 이미 로드돼 있어야 한다(`Constants.lua:1105-1119`). 아니면 빈 함수다 | **참조를 넘긴다.** 다음 리빌드가 비우는 표라서 옛 항목도 지금 내용을 보여 준다. 스니펫 글 dump만 `CopyTable`로 넘겨 리빌드마다 남는다 |
| `DebindPrivate.log(...)` | DEBUG. 500줄 링(`logLines`)이 DevTool 항목 하나로 보인다(`Constants.lua:1127-1154`) | 채팅에 나오지 않는다. `logLines`는 DebindDev에서 읽는 곳이 없다 |
| `_G.DebindPrivate` | DEBUG(`Debind.lua:457-458`) | `DebindPrivate` 필드만 닿는다. 리빌드 파일들의 `local _x` 표는 닿지 않는다 |
| 킷의 restricted 리더 | 전투 밖. `SecureHandlerExecute` + `CallMethod`(`TestHarness.lua:1167-1273`) | `ReadKeyMembership`, `ReadRoleMap`, `ReadSecureState`, `ReadSecureUnit` 넷과 `Judge.text`(`Tests/Beat.lua:1036`)뿐이다. 사람이 보는 창은 없다 |
| 헤드리스 emit 골든 | `tests/emit_spec.lua` | 픽스처 프로필 하나만 본다. 사용자의 프로필은 보지 않는다 |

**만들어 놓고 아무도 안 읽는 것**: `logLines`, `SpellFacts`(`ButtonAttributes.lua:131-137`), `printMacroText`
(`SecureBindings.lua:25-27`, `406-408`), `BindingDriver:print`/`:dump`(`SecureBindings.lua:10-18`. 이것을 부르는 본문이 없다).
`OnBeatTimed`는 듣는 프로브 둘(`Probe_StateDriverPass`, `Probe_UpdateOrder`)이 모두 TOC에서 주석 처리돼 있다.

**프로브가 대신 메우고 있는 것**: `Probe_BeatCost.lua`와 `Probe_UnitCell.lua`는 Debind가 만드는 스니펫 글을 볼 길이 없어서
손으로 다시 짠다(`Probe_BeatCost.lua:15-16`, `189-190`; `Probe_UnitCell.lua:68`, `87`, `104-105`). `Probe_TalentCondition.lua:33-35`와
`Probe_SpecSweep.lua:65-68`은 DebindDev가 Debind보다 먼저 로드돼 `Constants`를 읽지 못해서 값을 박아 둔다. 대부분의 프로브는
결과를 `DebindDevDB`에 쓰고 `/reload` 뒤에 디스크에서 읽힌다.

## 3. 볼 가치가 있는 것

디버깅할 때 던지는 질문으로 묶었다. 각 줄은 지금 어디에 남는지, 아니면 남지 않는지를 적는다.

### 3-1. "이 액션이 이 키에서 왜 안 나가나"

리빌드는 여러 단계에서 바인딩을 뺀다. **어느 단계가 왜 뺐는지는 거의 남지 않는다.**

| 단계 | 빼는 곳 | 남는 것 |
|---|---|---|
| `BuildKeyMap` 앞단 | 키 없음, `ESCAPE`, `arrivalID`, `disabled`(`Debind.lua:342`) | 없다. `ActiveActions`에 없을 뿐이다 |
| 스펙·known·특성 필터 | `Debind.lua:397-399` | 없다. UI 행이 스펙과 known은 다시 계산하지만(`Profile.lua:2955-2988`) **특성으로 빠진 것은 행에도 없다** |
| 이슈 판정 OMIT | `Debind.lua:409` | 없다. `GetIssueOutcome`으로 다시 계산할 수는 있다 |
| `UnrollIntoTiers` | `dead`, `omitted`, `normalCast == false`(`Debind.lua:280-281`) | 플래그는 바인딩에 남지만, 뺐다는 사실은 남지 않는다 |
| 솔버 | 덮인 바인딩 제거(`Solver.lua:728-730`) | `UnreachableBindingCache`의 참값뿐이다. **무엇에 덮였는지**와 박스 모양은 남지 않는다 |
| 솔버 | 탐색 포기(`Solver.lua:721-724`) | `SolverStats.gaveUp`이 남지만, 키마다 리셋돼(`Solver.lua:667-671`) 마지막 키의 값만 남는다 |
| 솔버 | 호출 예산이 바닥나 검사 자체를 건너뜀(`Solver.lua:703`) | 없다 |
| 버튼 속성 | `unknown-pet-action`, `switch-not-chosen`, `unknown-action-button`, `unhandled-type`(`ButtonAttributes.lua:275`, `434`, `470`, `490`) | 이유는 `ButtonAttributes.lua:642-646`에서 버려진다. DEBUG `log` 한 줄이 전부다 |
| `PrepareKeyBindings` | 클릭 프레임이나 버튼이 없음(`KeyRecords.lua:177-184`) | DEBUG `log`의 "DROP"뿐이다 |
| `UpdateBindingsMap` | 레코드가 없는 키(`UpdateBindings.lua:840`), 클릭캐스트도 키 쥠도 아닌 바인딩(`:846`) | 없다 |
| cast chord | 다른 곳에 떨어지는 chord(`CastChords.lua:145-149`) | `_chordsYielded` 하나뿐이다. **어느 chord인지는 말하지 않는다** |

**"A가 왜 B보다 먼저인가"**는 답을 내는 함수가 이미 있다. `GetDecidingOrderAxis`(`Ordering.lua:122-140`)다. 하지만 리빌드는
이것을 부르지 않고, 근거가 되는 `Placements`(`Debind.lua:217`)는 지역 변수다.

### 3-2. 리빌드 결과 중 글로만 남거나 사라지는 것

- **스니펫 글 안에만 있는 것**: 레코드마다의 조건 텍스트(`StateExpression`, `UnitExpression`; `KeyRecords.lua:475-498`),
  cast chord 바인딩(`CastChords.lua:225-247`), 키마다의 `SetBindingClick`(`UpdateBindings.lua:930-931`), bundle 묶음, wake,
  감시 조각(`JudgeLoop.lua:559-566`, `630-631`), 스위치 순서(`UpdateBindings.lua:206-228`).
- **Execute로 넘기고 아무 데도 남지 않는 글**: `UpdateBindings.lua:452`, `536`, `586`, `594`; `BindingContexts.lua:140`.
- **모듈 지역 변수라 닿지 않는 것**: `_plan`(감시 유닛, 역할 맵, 이벤트, 주기; `UpdateBindings.lua:56`), JudgeLoop의
  `_judgmentColumns`, `_judgmentColumnOrder`, `_watchPlace`, `_columnGroups`(`JudgeLoop.lua:115-139`), `_chordEntries`,
  `_driverEventsOurs`, `Lists`, `YieldedKeys`(하나씩 묻는 `IsKeyYielded`만 있고 나열하는 길이 없다).
- **필드라 닿기는 하지만 아무도 내보내지 않는 것**: `JudgmentItems`(`JudgeLoop.lua:52`). 열, 게이트, 엔트리가 다 들어 있다.
- 킷의 `DebindTestWatchMiss`는 열 **번호**만 알린다(`TestHarness.lua:1013-1014`). 이름으로 바꾸려면 `_judgmentColumnOrder`가
  필요한데 닿지 않는다.

**함정 둘**:
- `KeyMap`이 쥔 바인딩 객체는 UI가 행을 그릴 때마다 제자리에서 다시 채운다(`ActionBindings.lua:469-478`, `914-915`;
  `KeyRecords.lua:280-281`). 그래서 UI를 만진 뒤의 `KeyMap` dump는 **리빌드가 굽지 않은 값**을 보여 줄 수 있다.
- `isClickCast`, `holdsKey`, `clickbutton`, `castSpell`(`KeyRecords.lua:121-124`, `148-150`)은 `PrepareKeyBindings`를 거칠 때만
  쓰인다. 솔버가 뺀 바인딩에는 지난 리빌드의 값이 남는다.

리빌드 결과를 보여 주는 도구는 이 둘을 피해야 한다. 리빌드가 끝난 그 자리에서 떠 두어야 한다는 뜻이다.

### 3-3. restricted 쪽의 지금 상태

리빌드가 채우고 누름과 beat가 읽는 표들이다. 전투 밖에서 Execute와 `CallMethod`로만 읽힌다. `CallMethod`로는 문자열, 숫자,
불리언만 넘어가고, 중간의 nil은 뒤 인자를 민다. restricted 환경에는 `tostring`도 없다(`TestHarness.lua:1203-1204`). 그래서 표는
본문 안에서 펴서 넘겨야 한다.

- 누름 쪽: `ClickTimeKeys`, `ClickTimeTiers`, `ClickCastKeys`, `CastKeysOn`, `HeldButtons`/`HeldUnits`, `DeferredMacroTexts`,
  `WrappedButtons`, `ActionSlots`, `SwitchEntries`/`SwitchExpressions`/`ComputedSwitches`(`SecureBindings.lua:71-246`).
- 꼬리 키와 give-back 쪽: `BoundKeys`, `GivenBackNow`, `ContextKeys`, `JudgeByKey`(지금 각 키가 무엇에 묶였나), `JudgeWakes`,
  `Judge`(셀, `generation`, `bundles[n].want`; `JudgeLoop.lua:926-967`, `1175-1180`).
- 유닛 쪽: `UnitAliasMap`. 호버(`unitframe`)는 밖으로 전혀 나가지 않는다(`SecureBindings.lua:729`; `TestHarness.lua:1421-1422`).
  `UnitRoles`/`RoleOwners`, UnitWatch 환경의 `unitMap`, `unitNames`.
- `States`의 계산 스위치는 일부러 내보내지 않는다(`SecureBindings.lua:363-367`).

### 3-4. restricted 쪽에서 일어난 일

| 일 | 자리 | 지금 보이나 |
|---|---|---|
| 누름이 도착해 어느 레코드가 이겼나 | 래퍼 `SecureBindings.lua:1723-1950`. 이김은 `1596-1598` | 안 보인다. `PROBE.Winner`/`PROBE.Unit`은 프로브를 켰을 때만 `CallMethod`가 된다. `EvalClickTimeKey`는 실제 누름 없이 판정만 흉내 낸다 |
| 말없이 취소된 누름 | `ACTION_SLOT`가 false(`457-470`), 이긴 것이 BLOCK(`1853-1859`), 채널링이 아닌데 뗌(`1819-1821`) | 안 보인다 |
| beat에서 무엇이 움직였나 | `statehidden` 갈래(`JudgeLoop.lua:1834-1845`). 바인딩을 바꾸는 쓰기는 `SecureBindings.lua:964-982` | DEBUG에서 걸린 시간만 보인다. 무엇이 움직였는지는 안 보인다. 결과는 `GetBindingAction`으로만 보인다 |
| wake 실행 | `SecureBindings.lua:562`, `577`, `738`, `787`, `1037`, `1139`, `1153` | 안 보인다 |
| give-back 전환 | `UpdateGivenBackKeys`(`830-907`) | 안 보인다 |
| 스위치 변경 | `SetSwitch`(`556-567`) | 수동 스위치만 `OnSwitchChanged`로 보인다 |
| 유닛 변경 | `SetUnit`(`711-741`) | `OnSpecialUnitChanged`로 보인다. 호버와 강제 쓰기는 빠진다 |

누름은 손 속도로 묶여 있어 비싸지 않다(`SecureBindings.lua:397-400`). beat와 호버 진입·이탈은 hot path다
(`restricted-environment.md`). 이 자리에 보고를 넣는다면 배포판에는 바이트가 남지 않아야 한다. 그 장치가 이미 있다. 4-2를 본다.

### 3-5. 비보안 쪽

- **리빌드가 왜, 몇 번 일어났나.** `QueueUpdateBindings()`(`Debind.lua:450-455`)와 `UpdateBindings()`(`UpdateBindings.lua:706`)는
  인자를 받지 않는다. 그래서 계기가 남지 않는다. 직접 부르는 곳과 예약하는 곳이 합쳐서 40곳이 넘는다(`Events.lua`,
  `SettingsTab.lua`, `SwitchesUI.lua`, `DebindUI.lua`, `Profile.lua:2595`, `Flyout.lua:490`). 횟수도 시각도 남지 않는다.
  - 스펙 때문에 거부된 리빌드는 흔적이 없다(`UpdateBindings.lua:708-716`).
  - 스펙이 nil이면 0.05초마다 다시 묻는데, 상한도 로그도 없다(`Events.lua:338-342`).
- **프레임 등록 거부.** `ccframes[f] = false`로만 남고 이유는 없다(`FrameRegistry.lua:989-1006`). 블랙리스트로 빠진 것은 그것도
  없다(`:952-959`). 등록 sweep의 `pcall`은 오류를 삼킨다(`FrameRegistry.lua:1309`, `1386`, `1398`, `1450`; `ClickCastTable.lua:73`,
  `159`, `367`).
- **주문 id 대체.** `ResolveBase`가 동명 주문의 id를 가져다 쓰는 것(`Spells.lua:514-537`)과 `ResolveName`이 첫 id를 고르는 것
  (`:546-558`)이 기록되지 않는다.
- **오래되는 캐시.** `Spells`의 걷기는 스펙이 바뀔 때만 다시 한다(`Spells.lua:294-308`). 그래서 세션 중에 배운 주문은 그 전까지
  없다. 특성 인덱스는 특성을 바꾼 뒤 리빌드 전까지 옛값이다(`Conditions/Talents.lua:334-341`, `377-389`).
- **전투 중에 밀린 값.** 펫 배틀 `owed`(`SecureBindings.lua:585-594`), 컨텍스트 `pendingPush`(`BindingContexts.lua:117-118`)는
  밖에서 보이지 않는다.
- **마이그레이션.** 단계별 보고가 없다. 실패는 `geterrorhandler`로만 간다(`Migration.lua:1992-1998`).

## 4. 계측을 DebindDev 설정으로

### 4-1. 지금은 `Constants.DEBUG` 하나가 성격이 다른 여섯 가지를 묶는다

| 묶인 것 | 예 | 배포판과 달라지는 것 |
|---|---|---|
| 진단 기록 | `log`, `dump`, SetAttribute 훅, `SpellFacts`, `EmittedRecords` | 비용 |
| 프레임 이름 | `DebindBindingDriver`(`Debind.lua:17`), Flyout(`Flyout.lua:100`, `254`, `415`) | 전역 이름 공간 |
| 테스트 진입점 | `_G.DebindPrivate`, `EvalClickTimeKey`, `EvalClickCastFrame`, beat 시간 훅 | 킷이 닿는가 |
| 스니펫 본문 | `PRINT_BAKED_MACROTEXT_SNIPPET`(`SecureBindings.lua:406`), `CLICKCAST_ARRIVAL_SNIPPET`(`:1012`), beat 구조(`JudgeLoop.lua:1835-1844`), `-- <key>`·`t.tail`·`t.command` 줄 | **restricted 쪽 코드 자체** |
| 단언과 함정 | `ArmAction` 함정(`Profile.lua:400`), `AssertSnippetCompiles`, 이슈 범주 검사(`Issues.lua:741`), `seq` 겹침(`Sanitize.lua:404`) | 오류를 내는가 |
| 동작 분기 | 마이그레이션 실패 시 팝업 대신 error(`Events.lua:104`, `Public.lua:87`), hold 무시(`Profile.lua:2242`), 메시지 앞 시각(`Misc.lua:113`) | **사용자가 보는 동작** |

마지막 두 줄이 문제의 핵심이다. 개발 환경에서 본 것이 배포판에서도 그대로라는 보장이 없는 부분이 여기다. 스니펫 창
(`showing-snippets-in-the-dev-tool.md` 3절)도 같은 이유로, 창이 보여 주는 본문이 늘 DEBUG판이라고 적었다.

### 4-2. 이미 있는 장치: `PROBE.*`

- `BakeSnippet`(`Snippets.lua:274-276`)은 `SnippetProbes.expand`가 있으면 그 표로, 없으면 `SNIPPET_PROBES_LIVE`로 `PROBE.<name>(...)`을
  바꾼다. `false`로 매핑된 프로브는 배포판에 바이트를 남기지 않는다(`Snippets.lua:143-151`).
  `check:snippet-golden`이 그 결과를 잠근다.
- `JudgeLoop.lua:1782`의 `PROBE.WatchCheck`가 이미 이 꼴이다. 개발용 검사인데 배포판에서는 사라진다.
- **지금은 설정이 아니다.** `SnippetProbes.expand`는 킷이 테스트 동안만 mock 표로 세웠다가 거둔다(`TestHarness.lua:994-1039`).

그래서 2번 요구는 이 장치를 넓히는 길이 될 수 있다. DEBUG로 끼우던 스니펫 조각을 PROBE 지점으로 바꾸고, 어느 PROBE를 켤지를
DebindDev 설정이 정하는 것이다. 그러면 개발 환경도 기본은 배포 바이트로 돌고, 켤 때만 계측이 들어간다. 정할 것은 5절에 둔다.

**굽기는 코드 부분만 바꾼다.** 전에는 `PROBE.`와 `CONSTANTS.` 치환이 문자열 안팎을 가리지 않았고, 프로브 인자는 첫 `)`에서
끝났다. 그래서 `%q`로 judge 본문에 들어가는 계산 스위치의 사용자 식(`JudgeLoop.lua:1254`)이 바뀌거나 리빌드를 실패시킬 수 있었다
(`debind-18`이 찾음). `d45a866`이 고쳤다(`baking-only-the-code-in-a-snippet.md`). 이제 치환은 문자열과 주석을 가린 코드에서만
일어나고, 프로브 인자는 짝이 맞는 괄호까지다. **`PROBE`와 `CONSTANTS`는 그 토큰 전용**이라 코드에서 다른 뜻으로 쓰면 굽기가
실패한다. DEBUG 조각을 PROBE 지점으로 옮길 때 이 규칙 안에서 한다.

### 4-3. 다시 구워지는 본문과 로드 때 굳는 본문

다시 구울 수 있는 것은 `InstallSnippet` 본문(`rebakeable`, `Snippets.lua:222-260`) 넷과 리빌드마다 새로 만드는 본문뿐이다.
`SetRoleUnits`, `setup_onenter`, `setup_onleave_wrap`/`_post`는 로드 때 한 번 구워져 굳는다(`SecureBindings.lua:756`, `1158`,
`1194-1196`). 나머지 로드 때 서는 본문은 굽지 않는다.

**그래서 설정이 Debind의 파일들보다 먼저 정해져 있어야 한다.** 로드 순서가 그렇게 되어 있다.

- SavedVariables는 그 애드온의 파일이 모두 돈 뒤에 로드된다. `Debind`의 `DebindVars`는 `Constants.lua`보다 늦다.
- `DebindDev`는 `Debind.toc`의 `OptionalDeps`에 있어서 먼저 로드된다. **그래서 `Debind`의 파일이 돌 때 저장된 `DebindDevDB`는
  이미 있다.** 2026-10-13에 `_retail_`에서 쟀다. `Constants.lua` 맨 위에서 `DebindDevDB`를 읽고, Debind의 `ADDON_LOADED`에서
  표식을 써 두었다. `/reload` 뒤에 `Constants.lua`는 앞 세션이 쓴 표식을 읽었다. 같은 자리에서 `DebindVars`는 nil이었다.

설정을 `DebindDevDB`에서 읽는다면, 지금 로드 중에 DEBUG를 읽는 곳은 모두 그 값을 따라가야 한다. 로드 중에 직접 읽는 곳은
`Constants.lua:1105`, `1134`; `Debind.lua:3`, `17`, `100`, `457`; `Flyout.lua:100`; `Profile.lua:400`; `SecureBindings.lua:406`, `1012`,
`1983`이다. `local DEBUG`로 값을 잡아 두는 곳은 `Debind.lua:8`, `Flyout.lua:3`, `Rebuild/Rebuild.lua:4`,
`Rebuild/ButtonAttributes.lua:5`, `Rebuild/KeyRecords.lua:5`, `UpdateBindings.lua:5`다. 이 값들은 설정을 바꾸면 `/reload`가 있어야
바뀐다.

## 5. 정할 것

**이 도구는 한 번에 완성되지 않는다.** 소유자: *"실제 사례를 찾아서 모든 기능을 한번에 넣을것 같지만 없고 이 디버그 툴은 한번에
완성되는 코드는 아니잖아"*. 기능은 필요가 생길 때마다 붙는다. 그래서 설계할 것은 기능 목록이 아니라 **기능이 붙는 바탕**이다.
나중에 붙는 기능이 바탕을 비틀거나 옆에 따로 덧대지 않고 들어갈 수 있어야 한다(소유자: *"나중에 지속적으로 필요한 걸
추가하는게 유연해야되지"*). 그렇지 않으면 원칙(1절 아래)이 막으려는 누더기가 다시 생긴다.

1~4번 요구와 3절에서 보이는, 기능마다 되풀이될 부분은 다음과 같다. 바탕의 후보다.

- **설정과 토글.** DebindDev에 있다(1절 2번). 로드 때 굳는 본문에 닿으려면 Debind보다 먼저 정해져 있어야 한다(4-3).
- **Debind 안의 기록 지점.** 꺼져 있을 때는 비용이 없어야 한다. 스니펫이면 PROBE(4-2), 비보안 쪽이면 검사 한 줄
  (`RecordSnippet`의 꼴).
- **여러 프레임에 나눠 도는 작업.** 측정은 게임을 멈추지 않는다(1절 4번).
- **보여 주는 자리**와 **밖으로 꺼내는 길.**
- **명령.** 리빌드 강제 실행, 다시 굽기 같은 것.

첫 기능은 소유자의 예(리빌드 시간을 재고 보관해 보여 주기, 측정 토글, state driver 주기 조정과 지금 값 표시)가 맞다. 작고,
위의 부분을 거의 다 거친다. 그다음에 붙일 기능은 실제로 막혔던 사례를 참고해 고른다. 사례로 범위를 미리 정하지는 않는다.

### 알아낸 것

- **DebindDev의 설정은 Debind의 첫 파일보다 먼저 있다**(4-3, 2026-10-13 `_retail_`에서 잼). 그래서 로드 때 굳는 본문도 그
  설정을 따를 수 있다.
- **게임 밖으로 꺼내는 길은 SavedVariables뿐이다**(아래 1, 같은 날 잼).

### 정한 것 (2026-10-13, 소유자가 권고를 받음)

아래 "정할 것"의 넷을 이렇게 정했다.

1. **누가 읽는가: 둘 다. 데이터는 하나다.** 기록은 구조를 갖춘 표로 `DebindDevDB`에 두고, 세션은 `/reload` 뒤에 그 파일을
   읽는다. 게임 안의 화면은 같은 표를 그리기만 한다. 화면만 쓰는 데이터를 따로 두지 않는다. 그래야 기능 하나가 "기록 하나와
   그리는 법 하나"로 끝난다. 화면이 필요한 것은 주기나 마지막 리빌드 시간처럼 게임 안에서 바로 봐야 하는 값이 있어서다.
2. **무엇을 담는가: 첫 기능에 필요한 것만.** 마지막 리빌드의 전체 시간과 단계별 시간, 최근 몇 번의 이력. 리빌드 계기는 부르는
   곳 40여 곳(3-5)을 고쳐야 해서 첫 단계에 넣지 않는다. 솔버가 무엇에 덮였는지도 뒤로 미룬다.
3. **restricted 쪽은 첫 범위에서 뺀다.** 다만 "전투 밖에서만 도는 읽기"라는 종류가 나중에 바탕에 들어올 자리는 둔다.
4. **개발판과 배포판을 지금 맞추지 않는다.** 새 계측은 DEBUG가 아니라 DebindDev 설정으로만 켠다는 규칙만 세운다. 이미 DEBUG에
   묶인 것(4-1)을 옮기는 일은 따로 한다. 같이 하면 한 번에 다 하려는 실수가 된다.

### 정할 것 (위에서 정함, 근거로 남긴다)

1. **누가 읽는가.** 소유자가 게임 안에서 읽는 것과, 세션이 디스크에서 읽는 것은 다른 일이다. 이 저장소의 디버깅은 대부분
   세션과 같이 한다. 그런데 세션은 게임 화면을 보지 못하고, SavedVariables 파일은 읽을 수 있다. 프로브들이 이미 그 길을 쓴다
   (2절). 게임 안의 창만 만들면 세션은 여전히 아무것도 못 본다. 읽는 쪽이 정해져야 담는 모양(사람이 훑는 화면인지, 세션이
   읽고 비교할 수 있는 구조인지)이 정해진다.

   **밖으로 꺼내는 길은 SavedVariables뿐이다.** SavedVariables는 `/reload`나 로그아웃 때만 디스크에 쓰인다. 채팅 로그는 통로가
   못 된다. 2026-10-13에 `_retail_`에서 `/chatlog`를 켜고 재 보니, `WoWChatLog.txt`에 남은 것은 시스템 메시지("You are no longer
   Away.")와 진짜 대화(`/s`) 둘뿐이었다. `print`와 `DEFAULT_CHAT_FRAME:AddMessage`로 찍은 줄은 남지 않았다. 남는 것은 서버에서
   채팅 이벤트로 들어온 것뿐이다. 그렇다고 채팅으로 내보내면 서버를 거치므로 쓰로틀이 있고, 남에게도 보인다.
2. **무엇을 담는가.** 3절의 항목마다 정해야 할 것이 있다.
   - 리빌드 한 번의 결과인가, 여러 번에 걸친 이력인가. 앞뒤 리빌드의 차이가 필요한가.
   - 지금 있는 값을 뜨기만 하면 되는가, 지금은 아예 계산되지 않는 것인가. 솔버가 무엇에 덮였는지(3-1)는 뒤쪽이라 솔버를 고쳐야
     한다.
   - 비용은 정할 거리가 아니다. 기록은 DebindDev가 있을 때만 하므로 배포판에서는 0이고, 개발 중에 리빌드가 조금 길어지는 것은
     문제가 되지 않는다. 지킬 것은 하나다. **기록에 드는 시간이 리빌드 시간 측정에 섞이면 안 된다.** 헤드리스로 단계별 비용을
     재는 것도 하지 않는다. WoW API를 가짜로 바꿔 돌리므로 API를 많이 부르는 단계가 실제보다 싸게 나와서, 상대 비중도 믿을 수
     없다.
3. **restricted 쪽은 길이 다르다.** 3-3과 3-4는 리빌드 결과가 아니다. 전투 밖의 Execute로 읽거나, hot path에서는 PROBE로만 꺼낼
   수 있다. 리빌드 결과와 한 묶음으로 설계할 수 없다.
4. **개발 환경에서 테스트하는 빌드가 배포되는 빌드와 똑같아야 하는가.** 그렇다면 스니펫 본문과 동작 분기(4-1의 마지막 두 줄)를
   하나로 합치고, 개발 전용인 것은 PROBE나 DebindDev 쪽으로 옮긴다. 아니라면 플래그를 4-1의 성격별로 나누고 "배포 모양"
   스위치 하나가 그것들을 모두 끄게 한다. 이 답에 따라 **킷이 계측을 끈 모드에서도 도는가**도 정해진다. 지금은 `_G.DebindPrivate`와
   `EvalClick*`가 DEBUG에 묶여 있어서, DEBUG를 끄면 킷이 닿지 않는다.

### 스니펫 창과의 관계

스니펫 창은 `debind-18`(`[1d0a88]`)이 따로 맡고 있다(`showing-snippets-in-the-dev-tool.md`). 2026-10-13에 소유자가 정한 것은
다음과 같다.

- 설치하는 자리마다 `DebindPrivate.RecordSnippet(name, body)`로 손으로 기록한다. 받은 본문 하나만 돌려준다. 기록하는 것은
  설치 API에 넘기는 최종 문자열이다. `RecordSnippet(name, nil)`은 항목을 지운다.
- **기록은 깃발이 켜졌을 때만 한다.** 지금 깃발은 `Constants.DEBUG`이고, 바꾸려면 함수 안의 검사 한 줄만 바꾸면 된다(소유자).
- **저장은 DebindDev에 있다.** DebindDev가 `name -> body` 표를 전역으로 내놓고, Debind는 그 전역을 찾아 거기에 적는다. 전역이
  없으면(배포판, 또는 DebindDev 없는 DEBUG) 본문을 그대로 돌려준다.

여기서 이 문서와 만나는 것:

- **그 검사 한 줄이 2번 요구의 설정이 들어갈 자리다.** 4-3에서 잰 대로 `DebindDevDB`는 Debind보다 먼저 있으니, 같은 설정을
  읽게 하거나 DebindDev 전역이 있는지만 볼 수 있다. `debind-18`도 같이 정하는 데 이견이 없다.
- 리빌드 결과 기록이 같은 꼴(부르는 자리는 Debind, 저장은 DebindDev)을 따를지는 위의 "정할 것" 1~2가 정해진 뒤의 일이다.
