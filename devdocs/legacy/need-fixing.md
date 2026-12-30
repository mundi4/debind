# 고칠 것

> 상태: **닫았다. 여기에 더 적지 않는다.** 결함은 이제 작업 hub의 이슈이고, 열려 있던 항목은 그때의 코드와 대조해 그리로 옮겼다. 이 파일은 spec과
> 다른 문서가 "need-fixing 48"처럼 번호로 가리키는 것에 답하려고 남겨 둔다. 아래 글은 닫을 때 그대로라, 항목이 "열려 있다"거나 "스킵"이라 적은
> 것은 지금의 상태가 아니다.
>
> 103(문자열로 들어온 payload의 스위치 줄이 sanitize를 거치지 않음)은 2026-10-26에 고쳐서 뺐다(`ui-v2-b4`, 저장소 Switches 탭 조각 1).
> `SanitizePayload`가 스위치도 세정하고(`SanitizePayloadSwitches`, 주소·이름·mode·필드 타입), 조건식은 코어의 판정 하나
> (`Constants.IsValidSwitchExpression`: 문자열, `MAX_SWITCH_EXPR_LETTERS` 글자 이하, 제어 문자 없음, `|`는 둘씩만)로 거른다. 통과하지 못한
> 줄은 통째로 버린다. 설정 칸도 입구라 `CommitSwitchExpr`가 같은 판정으로 거절하고, 칸은 판정과 같이 세도록
> `SetCountInvisibleLetters(false)`와 `SetMaxLetters(MAX_SWITCH_EXPR_LETTERS)`를 쓴다(`||`가 한 글자).
> 입구 뒤의 쓰기(`WriteSwitchExpression`, 가져오기)는 다시 묻지 않는다. 저장소 탭은 조건식을 escape하지 않고 스위치 탭처럼 저장된
> 그대로 그린다. 읽는 자리의 검사(`KeptRow`, `BuildSwitchImport`의 이름 검사)는 걷었다. spec은
> `tests/switchimport_spec.lua`의 "The payload's switches through `SanitizePayload`" 절과 `tests/switchsettings_spec.lua`의 "the box holds as
> many letters as an expression may have, ...", 글자 셈을 재는 `switchimport_spec`의 "a doubled | is one letter, as the box counts it",
> 입구 뒤를 재는 `switchimport_spec`의 "a row the doors did not see is written whole, ..."와
> `storagetab_spec`의 "both expressions are drawn as stored, ..."이고, 고치기 전 코드에서 모두 빨갰다. 이 판정을 거치지 않고 조건식을 고쳐 쓰는 길은 104가 쥔다.
> 그 뒤 저장소 Switches 탭 조각 2(`ui-v2-79`)가 "a row the doors did not see is written whole, ..."를 그것이 재던 쓰기(`ImportSwitches`)와 함께
> 걷었고, 조각 3이 새 쓰기와 함께 다시 둔다. "both expressions are drawn as stored, ..."는 내 줄이
> 탭에서 빠지며 "the snapshot's expression is drawn as stored, and not cut"이 되었다.
> 48, 49, 50, 51, 61, 62(v1 저장소 탭의 결함)는 2026-10-26에 뺐다(`ui-v2-10`, 저장소 탭 조각 9). v1 코드는 `0099fa0`에서 걷혔고, 아래의 v2 규칙마다
> 그것을 빼면 빨개지는 spec을 보았다. 모두 `tests/storagetab_spec.lua`이고 51의 둘째만 `tests/import_spec.lua`다.
> 48(이름 창 위에 붙여넣기·추가 창이 같이 서고 ESC가 앞의 것을 닫음): 세 창은 열 때 다른 둘을 닫는다(`OpenEntryText`, `OpenStoragePaste`,
> `OpenStorageAdd`). 조각 4와 6, spec "(need-fixing 48)"과 "the name window and the add window close each other".
> 49(다른 항목을 고르면 이름 창의 글이 사라짐): 이름 창은 대상 id를 들고 고르기(`Storage.SetSelected`)로는 닫히지 않는다. 조각 2, spec "(need-fixing 49)".
> 50(Clique 프로필로 못 만들면 공유 코드 이야기를 함): 그 길은 `STORAGE_CLIQUE_PROFILE_IMPOSSIBLE`을 말한다. 조각 6, spec "(need-fixing 50)".
> 51(추가 창에 고를 것이 없을 때 이유가 없음): `AddChoices`가 `ImportAddress`가 받는 칸만 답하고, 고를 것이 없으면 추가 창이 [Add as pending]을
> 끄고 `STORAGE_ADD_NO_PLACE`를 말한다. 조각 4, spec "with nothing to choose the window says so and [Add as pending] is off"와
> "the add choices leave out a cell the plan has no place for".
> 61(삭제 확인 둘이 창을 닫거나 탭을 옮겨도 섬): 팝업 종류 `deleteEntry`와 `deleteEntryActions`가 `panel = "storage"`를 든다. 조각 2와 5,
> spec "the delete question goes when the reader leaves the tab, and when the window closes"와 "the delete question goes when its revision does, ...".
> 62(공유 코드 창이 항목을 놓거나 읽을 수 없는 항목을 고를 때 남음): 고르기는 모두 `Storage.SetSelected`를 지나고 거기서
> `StorageDetail.CloseStale`이 공유 코드 창을 닫는다. 조각 5, spec "a share code goes when the pick lands on a snapshot that cannot be read, ...".
> 76(보관함 패널이 숨을 때 남의 `GameTooltip`을 숨기고 최소 폭을 0으로 되돌림)도 같은 날 뺐다(`ui-v2-10`, 조각 9). v2의 저장소 패널이 숨을 때
> 그 패널의 스크립트로 도는 것은 `DebindUI.DrawWhileShown`의 `OnHide` 하나이고 구독만 푼다. 패널 안에 우리 코드의 `OnHide`는 없고, 패널이 쓰는
> 블리자드 템플릿의 `OnHide`는 스크롤바의 `EventFrameMixin:OnHide_Intrinsic`(콜백 하나를 쏜다) 하나라 툴팁을 건드리지 않는다. 클라이언트가
> 커서 아래에서 숨는 프레임에 `OnLeave`를 낸다면 그것도 돈다(재 본 적은 없다, 95). 행과 머리말은 `GameTooltip:IsOwned`를 물은 뒤에만 툴팁을
> 내린다. 패널의 동사 버튼(`Frames/Storage.lua`의 `InitVerbButton`)과 [+] 초상화는 블리자드의 `GameTooltip_Hide`로 주인을 묻지 않고 내리지만, 커서가
> 올라올 때 툴팁의 주인이 되므로 남의 툴팁을 내리려면 커서가 그 위에 있는 동안 다른 주인이 툴팁을 가져가야 한다. 동사 버튼 셋은
> `UIPanelButtonTemplate`의 `OnLeave`(주인을 묻지 않는 `DisabledTooltipButtonMixin:OnLeave`)를 우리 `SetScript`로 갈아 끼운다. 미리보기 탭
> (`PreviewTabs`, `TabSystemTemplate`)은 다르다: 블리자드의 `TabSystemButtonMixin:OnLeave`가 늘 `GameTooltip_Hide`를 부르는데, 켜진 탭은 우리가
> `tooltipText`를 주지 않아 툴팁을 잡지 않으므로 떠날 때 누구의 것이든 떠 있는 툴팁을 내린다. 클라이언트의 모든 탭 체계가 그렇다.
> spec은 `tests/listbinder_spec.lua`의 "the Storage panel going out of sight leaves another owner's tooltip up and as wide as they made it"이고,
> 그 `OnHide`에 v1의 두 줄이나 `GameTooltip_Hide`를 넣으면 빨개진다. 재는 것은 패널 자신의 `OnHide`뿐이다. 헤드리스의 패널은 spec이 손으로
> 세운 대역이라, 클라이언트가 숨길 때 안의 프레임에 내는 `OnHide`와 `OnLeave`를 돌리지 않는다. v1의 그 `OnHide`가 하던 다른 일, 우리 행이 건
> 최소 폭을 창이 숨을 때 되돌리는 것은 v2에 없다. 그 길과 다른 주인의 툴팁에 폭이 남는 길은 95가 쥐고 열려 있다.
> 56(키 없는 액션의 메뉴에서 Run sooner/Run later가 "이미 처음/끝"이라며 잠김)은 원인이 묻는 쪽에 있어서 닫았다. v2 메뉴 트리는 키 없는 액션 하나에는
> 두 항목을 내지 않는다(`ActionMenuTree.Groups.Order`, `tests/actionmenutree_spec.lua`). 묻던 `ComputeOrderSwapForAction`은 코어에서 지웠다.
> 71(주문 액션을 소환수 공격으로 바꾸면 `@none`이 남음), 93(sanitize가 타입이 받지 못하는 유닛을 남김), 94(sanitize가 유닛 목록에 없는
> `action.unit`을 남김)는 같은 원인이라 한 번에 고쳐서 뺐다. `ActionTakesUnit(action, unit)`이 그 유닛을 받는가를 답하고 sanitize가
> `ActionTakesUnit(action, action.unit)` 하나로 거른다(`ui-v2` 조각 6, `tests/sanitize_spec.lua`, `tests/replace_spec.lua`).
> 80, 82, 84, 85, 86(DebindUI의 결함)은 2026-10-20에 `.zzz/ui-v2/defects-in-debindui.md`로 옮겼다(`ui-v2-01`, 소유자가 시켰다). 번호는
> 그대로라, 이 파일이나 다른 문서가 그 번호로 가리키는 것은 거기 있다.
> 102(카탈로그 뷰가 `overview` 전체를 구독함)는 DebindUI의 결함이라 처음부터 `.zzz/ui-v2/defects-in-debindui.md`에 적었다(`ui-v2-ed`, 소유자가 시켰다).
> 77(물음표 아이콘의 매크로텍스트 행을 그리면 빌드 요청이 생길 수 있음)은 2026-10-20에 V1을 걷은 `worktree-ui-v2`에서 뺐다(`ui-v2-00`).
> 77이 적은 길(v1의 `GetMacrotextIcon`과 메인 창의 다시 그리기)은 그 브랜치가 V1을 걷으며 없어졌다. 남은 물음(클라이언트가 애드온의 `CreateMacro`에
> `UPDATE_MACROS`를 내는가)은 80의 둘째가 쥔다.
> 87(킷이 레이어 순회를 바꾼 것을 v2 키 목록에 `ProfileChanged`로 덧대어 알림)은 2026-10-16에 고쳐서 뺐다(`ui-v2-04`). 그때는 킷이 DebindUI의
> `WalkChanged`를 보냈다. 2026-10-21에 킷이 순회 함수 대신 프로필 데이터(`DebindPrivate.db`)를 갈아 끼우게 되면서 `WalkChanged`는 걷혔다.
> 프로필이 실제로 갈리니 킷은 코어 신호 `OnProfileChanged`를 쏘고, DebindUI는 그것을 `ProfileChanged`로 받는다(`Kit/Harness.lua`의
> `SetIsolated`). 87의 둘째(창의 오류가 킷의 뒷정리를 막는다)는 2026-10-20에 닫혔다(`ui-v2-16`). 코어 신호는 듣는 쪽을
> `securecallfunction`으로 부르니 DebindUI의 오류가 `SetIsolated`에 닿지 않는다.
> 80의 첫째(v2의 행이 프로필 밖에서 바뀐 이름과 아이콘을 따라가지 않음)도 같은 날 고쳐서 뺐다(`ui-v2-16`). 코어가
> `NameAndIconForAction` 곁에 액션 종류마다 그 값을 움직이는 게임 이벤트의 표(`NAME_AND_ICON_EVENTS`)를 두고, v2 창이 떠 있는 동안 그
> 이벤트를 `NameAndIconChanged`로 알린다. 블리자드가 로드를 기다린 뒤에야 읽는 값(아이템의 이름과 아이콘, 쥔 랭크의 글자)은 행이 스스로
> 불러오고 도착을 같은 명령으로 알린다(`DebindUI/Frames/Templates.lua`). 80의 둘째와 셋째는 남는다.
> 82의 덧붙임(킷 실행이 테스터의 선택을 지움)도 같은 날 고쳐서 뺐다(`ui-v2-5e`). 선택은 어느 목록에도 들지 않은 것을 지우지 않고, 읽을 때
> 거른다(`DebindUI/Model/Selection.lua`의 `Held`). 지워지는 것은 프로필이나 순회에서 없어진 것뿐이다(`ForgetGone`). 82의 본문
> (`GetProfileLayer`)은 남는다.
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
> 29, 31~43, 52~55, 63~68, 70, 72~75를 v2에서 따라가 적은 것(2026-10-27)은 `ui-v2-b5`(세션 ID `dbb7089c-69f4-4bcb-baf9-e32e9a201a73`).
> 106은 `ui-v2-17`(세션 ID `1637f1b4-180a-43cc-badf-b9948b4928f8`).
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

- **처리함(2026-10-27, `ui-v2-f4`).** 적힌 길대로 했다.
  - `tests/run.lua`의 spec 목록에 `emit`(`giveBack = true`)과 `emit/off`(`giveBack = false`)가 같은 `emit_spec.lua`를 가리킨다. 러너는 이제
    목록의 항목을 spec의 넷째 인자로 넘긴다. `emit_spec`이 그것으로 픽스처를 짓고(`fixture.install(giveBack)`) 골든 파일을 고른다. 끔은 옵션을
    `false`로 쓰지 않고 `options = {}`로 비워 둔다. 옵션을 건드리지 않은 사용자가 읽는 값이 그것이기 때문이다.
  - 새 골든: `tests/emit-off-golden.txt`, `tests/emit-off-shipped-golden.txt`. `npm run goldens`가 넷을 모두 쓰고, `.gitattributes`(`-text`)와
    `tools/check-ascii.js`(골든 예외)에 둘을 더했다.
  - 원래 픽스처는 둘째 길(`KeysOnLiveLayers`로만 쥐는 키)에 닿지 않았다. 두 골든의 키 목록이 같았다. 그래서 픽스처에 액션 하나(NUMPAD5, 다른
    전문화 조건, 그 키에 혼자)를 더했다. 켬 골든은 한 바이트도 움직이지 않았고(`KeyMap`에 들지 않으므로 40개 그대로) 끔 골든에만 그 키가
    블록 셋으로 선다. 두 골든이 묶는 키를 견주면 다른 것은 NUMPAD5 하나다.
  - 빨개지는 것을 본 것: `UpdateBindings.lua`의 `keysOnLiveLayers[key]` 갈래를 뺀 사본, `WithBlocks`의 끔 갈래가 `GIVEBACK_END`를 붙이는
    사본. 둘 다 `emit/off`만 빨갰고 `emit`은 통과했다.
  - 같이 고친 문서: `CLAUDE.md`의 "write the three goldens again"을 "write the goldens again"으로(골든이 다섯이 되었다), `testing-a-change.md`의
    emission golden 문단, testing 스킬의 "Which checks to run" 표 한 칸.
  - 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것:
    - `npm run goldens`의 끝 보고는 `git diff --stat HEAD`만 보아서, 처음 쓴(추적되지 않은) 골든을 "None of the goldens moved"로 보고했다.
      이번에 두 파일이 생길 때 그렇게 나왔는데, 고치지 않고 여기 적어만 두었었다. 이제 `git ls-files --others --exclude-standard`로 새 골든을
      따로 찾아 "New, and not in git yet"로 알린다(`tools/update-goldens.js`). 버려지는 저장소에서 두 명령을 돌려, 앞의 것은 새 파일을 빼고
      뒤의 것은 넣는 것을 보았다.
    - 처음 고른 키는 ALT-F12였다. 그 키는 F12의 포커스 시전 조합(`@F12#4`)이라 켬 골든에서도 쥐어져 있었고, 끔 골든에서는 새 액션이 그 조합
      자리를 차지해 F12의 기록까지 바꿨다(`#4` 조합 줄 72 → 68). 두 골든을 견줄 때 키 머리줄과 `SetBindingClick(true, ...)`만 보고 조합 줄은
      보지 않았다. 골든 어디에도 없는 NUMPAD5로 바꿨고, `#4` 줄은 두 골든 모두 72다. `keysOnLiveLayers[key]` 갈래를 뺀 사본에서 `emit/off`가
      다시 빨개지는 것을 보았다.

## 22. restricted 쪽에 읽는 곳이 없는 표가 셋 있다

찾은 곳: 21과 같다.

- `MacroMap`(`SecureBindings.lua:62`): 선언만 있다. 쓰는 곳도 읽는 곳도 없다.
- `OldStates`(`SecureBindings.lua:272`): `ClearPreviousBindings`가 리빌드마다 `States`를 통째로 복사해 넣는다
  (`UpdateBindings.lua:137-140`). 읽는 곳이 없다.
- `DelegateFrameNames`(`Debind.lua:20`): delegate 프레임을 만들 때마다 쓴다(`Debind.lua:128`). 읽는 곳이 없다.

`Debind/`, `DebindDev/`, `tests/` 전체에서 찾았다. emit 골든 둘에는 쓰는 줄이 그대로 찍혀 있으므로, 지우면 골든도 같이 움직인다.

**고치는 길:** 셋 다 지운다. `OldStates`는 리빌드마다 드는 복사 비용도 같이 사라진다.

- **처리함(2026-10-27, `ui-v2-f4`).** 셋 다 지웠다. 저장소 전체(`.zzz` 밖, `DebindUI/`, `DebindStorage/`, `!!DebindBench/`, `tools/`, `tests/`
  포함)에서 세 이름을 찾았고, 지운 줄과 골든 셋 말고는 나오는 곳이 없었다. 골든 셋(`tools/snippet-golden.txt`, `tests/emit-golden.txt`,
  `tests/emit-shipped-golden.txt`)은 다시 썼고, diff에는 지운 줄만 있다. 본문에서 줄을 빼기만 했으므로 남은 본문의 뜻은 바뀌지 않는다.
  헤드리스는 restricted 쪽을 재지 못하므로 새 spec은 없다.

## 26. 카멜롯 주문 도구가 기록이 적은 계정을 읽을 수 있다

찾은 곳: 카멜롯 프로브를 `!!DebindBench`로 옮긴 변경의 리뷰(2026-10-13, `debind-22`).

**지금:** fetch·build 도구(`tools/lib/camelot-probe-record.js`의 `findRecord`)는 경로를 안 주면 카멜롯 계정들의
`!!DebindBench.lua` 중 프로브 전역이 든 것 가운데 가장 최근에 바뀐 것을 읽는다. 프로브는 카멜롯에 로그인할 때마다 그 전역을
만들므로, 그 조건은 기록을 `forget`한 계정만 거른다. 그래서 마지막에 기록이 적은 계정으로 놀았으면 그 계정이 읽히고, fetch는
트레이너와 책에서만 오는 주문이 빠진 목록을 경고 없이 쓰고 버전을 올린다. 옮기기 전(`DebindCamelotProbe.lua`)에도 같았다.

**고치는 길:** 기록을 가진 파일이 둘 이상이면 멈추고 경로를 받는다. 프로브가 로그인 때 스스로 돌지 않게 바뀌면 기록은 켠
계정에만 생기므로, 그 결정과 같이 본다.

- **스킵(2026-10-27, `ui-v2-f4`).** 적힌 대로 프로브가 로그인 때 스스로 도는지에 대한 결정과 묶여 있고, 그 결정은 아직 없다.
  `Camelot/Probe.lua`는 여전히 `PLAYER_LOGIN`에서 `MeasureClient`를 부르고, `findRecord`도 그대로다(가장 최근 파일).
  - 지금 이 기계에서 잰 것: `_classic_beta_`의 계정 둘(`10179303#1`, `10179303#4`)이 그 전역을 든다. 가장 최근 것이 가장 크기도 하다
    (1,680,914바이트 대 537,356바이트). 그러니 지금은 큰 쪽이 읽힌다.
  - 적힌 고침만 넣으면 이 기계에서는 경로를 주지 않는 한 fetch와 build가 늘 멈춘다. 프로브가 로그인마다 도는 동안에는 계정마다 기록이 생기기
    때문이다. 결정할 것: 프로브를 켠 계정에서만 돌게 할지, 아니면 도구가 여러 계정의 기록을 합쳐 읽을지.

## 27. `tests/run.lua --shipped`가 보통 패스보다 2초 넘게 느리다

찾은 곳: 검사를 이름으로 고르게 한 변경의 첫 측정(2026-10-13, `debind-57`, `choosing-which-checks-run.md`의 0단계).

**지금:** 같은 스펙 목록을 도는데 `lua5.1 tests/run.lua`는 3.9초 안팎, `--shipped`는 6.1초 안팎이었다(각각 세 번 재서
3899·3896·3947ms와 6176·6148·6100ms). `--shipped`는 `--@debug@` 블록이 빠져 읽는 줄이 오히려 적다. `specs` 이름이 두 패스를
동시에 돌리므로 그 이름의 시간은 느린 쪽이 정한다.

**짐작:** `--@debug@` 블록을 잘라 내는 일이 애드온을 읽을 때마다 돌고, 스펙마다 애드온을 새로 읽는다. 확인하지 않았다.

**고치는 길:** 먼저 어디서 시간이 드는지 잰다. 짐작이 맞으면 파일마다 잘라 낸 결과를 한 번만 만들어 두고 다시 쓴다.

- **처리함(2026-10-27, `ui-v2-f4`).** 짐작이 맞았다. 고치기 전 세 번 잰 값은 보통 6184·6525·6632ms, `--shipped` 9370·10056·10195ms였다.
  `tests/wow_shim.lua`의 `loadAddon`이 shipped일 때 `stripDebugBlocks`의 결과를 경로마다 한 번만 만들어 두고(`shippedSource`) spec마다
  `loadstring`만 다시 한다. 고친 뒤 번갈아 잰 값은 보통 6061·6054ms, `--shipped` 4567·4560ms다(첫 쌍은 9032·5033ms로 튀었다).
  `--shipped`가 이제 더 빠른 것은 DEBUG 전용 케이스를 건너뛰기 때문이다. 같은 경로를 다른 글로 싣는 호출자는 없다. `loadAddon`을 부르는 곳은
  모두 `ctx.readFile`을 넘긴다. spec 수는 고치기 전과 같다(보통 3542, `--shipped` 3273).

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

**셋째 줄은 v2가 들어오면 없어진다.** 결과 열과 그것을 든 머리주석은 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`). 보험 자체는 코어에 남는다.

- **스킵(2026-10-27, `ui-v2-f4`).** 어느 전제로 맞출지 근거가 엇갈려, 고르는 것은 소유자다. 지금 보험이 있는 자리를 다시 셌다.
  - `or 0`: `Profile.lua`의 `CharacterSpecLayers`(v2가 부르는, 이 항목 뒤에 생긴 자리), `ActiveOverrideLayers`, `EnumerateProfileLayers`,
    `EnumerateAllProfileLayers`, `Spells.lua`의 `EnsureWalked`, `Conditions/Talents.lua`의 `specName`.
  - nil 갈래: `Conditions/Specs.lua`의 `SpecConditionHolds`, `SpecSpells.lua`의 `CurrentEntry`(`index and`).
  - 보험이 없는 자리: `Conditions/Talents.lua`의 `TalentConditionContradicts`·`TalentConditionHolds`, DebindUI의 `ActionTooltip.lua`와
    `ActionMenuTree.lua`(모두 `SpecIDForIndex(GetSpecialization())`).
  - 걷는 쪽의 근거: 두 클라이언트의 API 문서가 모두 `Nilable = false`다(`mainline`과 `forever`의 `SpecializationInfoDocumentation.lua`).
  - 남기는 쪽의 근거: 블리자드 자신의 코드가 그 반환을 nil로 거르는 곳이 있다(`Blizzard_HeirloomCollection.lua`의 `if specIndex then`,
    `Blizzard_EncounterJournal.lua`·`Blizzard_LootJournalItems.lua`의 `if spec and ...`, `PaperDollFrame.lua`, `UnitPopupSharedButtonMixins.lua`).
    예전 클라이언트의 버릇일 수도 있지만 지금 nil이 오지 않는다는 증거도 아니다.
  - 걷으면 함께 갈 것: `specid_spec`의 "an unsettled specialization keeps a conditioned action off the key and leaves the rest alone"이 nil
    갈래를 잰다. 그 주석은 이미 걷힌 `CanBuildBindings`의 거절을 든다. 보험을 모두 걷으면 nil이 오는 날 지금의 "덜 짓기" 대신 여러 곳에서
    오류가 난다.
  - 결정할 것: nil이 없다는 전제로 보험과 그 spec을 모두 걷을지, nil을 받아들이고 보험이 없는 네 자리와 로그인 때의 다시 짓기를 거기에
    맞출지.

## 29. 결과 열이 `PLAYER_LOGIN` 전에 전문화를 읽는다

찾은 곳: 28과 같다.

**지금:** `DebindUI.xml`이 읽힐 때 결과 열(`DebindResultPanel`)의 `OnLoad`가 `Refresh` → `RefreshKeyboard` →
`BuildKeyboardElements` → `EnumerateAllProfileLayers()`를 부르고, 이 함수가 `GetSpecialization()`을 읽는다. 첫 로그인에서 그
값은 `PLAYER_LOGIN` 전까지 1이다(`what-the-game-has-ready-at-login.md`). 프로필도 아직 올라오기 전이라 지금은 순서에만 쓰이고
화면에 남지 않는다. 다만 소유자가 정한 "`PLAYER_LOGIN` 전에는 게임 상태를 읽지 않는다"(`giving-every-rebuild-a-reason.md`
2-5)에 어긋나는 자리로 남아 있다. 같은 규칙으로 커밋 1이 `BindDerivedTables`의 `ApplySwitchResets`를 뺐고, 그 자리를 지키는
스펙(`switch_spec`의 "loading the profile asks nothing the login has not settled")은 `InitDB`만 본다.

**고치는 길:** 결과 열이 로드 때 그리지 않고 로그인 뒤 첫 갱신을 기다린다. 다른 UI 파일의 `OnLoad`도 같은 눈으로 훑는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v1의 결과 열은 로그인 때 실리는 Debind 안에 있어서, 그 XML의 `OnLoad`가 `PLAYER_LOGIN` 전에 돌았다.
  v2의 창은 따로 된 애드온 DebindUI이고 LoadOnDemand다(`DebindUI.toc`). 싣는 곳은 `Public.lua`의 `RequestWindow` 하나(`LoadUIAddOn`)이고, 그것을
  부르는 것은 `DebindPublic:ToggleUI`(애드온 칸, 다른 애드온)와 슬래시 명령뿐이다. 킷도 슬래시 명령으로 열고, 킷 실행은 Debind의
  `PLAYER_ENTERING_WORLD` 뒤에 시작한다(92 아래). 그러니 DebindUI의 `OnLoad`들(전문화 수와 아이콘을 읽는 `LayerTabs.Init` 포함)은 누가 창을
  청한 뒤에 돈다. 로그인 전에 실리는 것은 다른 애드온이 자기 로드 중에 `ToggleUI`를 부를 때뿐인데, 그것은 이 항목이 적은 우리 자신의 길이 아니다.
  고치는 길이 함께 보라고 한 다른 UI 파일도 보았다. Debind의 XML에는 이제 `OnLoad`가 하나도 없다.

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

**v2(`worktree-ui-v2`)에서 미룬 것(소유자, 2026-10-16, `debind-18`).** v1을 걷으면서 빌더 셋 중 둘(`CompareByKey`,
`BuildPreviewKeyGroups`)이 함께 없어졌다. 남은 하나는 v2 왼쪽 열(키 목록)의 `DebindUI/Model/Overview/State.lua` `Overview.KeyGroups`이고,
저장소 탭의 키 보기는 붙을 때 이것을 부른다. 세계 인자는 아직 받지 않는다. 지금 쓰는 세계는 이 캐릭터의 살아 있는 레이어 순회 하나뿐이고,
인자가 가를 판정(`unreachable`, `noSpell`)은 아직 v2에 없기 때문이다. 인자를 받게 되면 빌더는 `CollectActionsForKey`를 부를 수 없다. 그
함수가 `EnumerateAllProfileLayers`를 스스로 훑기 때문이다. 그러면 넘겨받은 순회를 한 번 돌아 그룹을 묶게 되고, 84의 비용도 함께 풀린다.
다시 볼 때: 저장소 탭의 키 보기를 붙일 때, 또는 판정을 v2 행에 붙일 때 중 먼저 오는 쪽.

- **다시 보았다. 스킵(2026-10-27, `ui-v2-f4`).** 첫째 계기는 왔고, 위에 적은 모양과 다르게 왔다.
  - v2 저장소 탭의 키 보기(받은 항목을 키로 묶는 것)는 `Overview.KeyGroups`를 부르지 않는다. 코어 쪽의 `DebindStorage/Preview.lua`
    `KeyGroups`(`PreviewKeyHeaders`가 부름, 2026-09의 `grouping-the-storage-preview-by-key.md`)를 쓴다. 지금 키 묶음을 짓는 곳은 이 둘이다.
  - 둘이 따로 적은 것: 키 차례는 둘 다 코어의 `CompareKeys` 하나를 부르고, 키 없는 묶음이 맨 뒤인 것만 양쪽에 따로 적혀 있다. 도착분을 내 것
    뒤에 두는 규칙은 오버뷰에만 있다. 받은 항목의 액션에는 `arrivalID`가 없기 때문이다(문자열이 싣지 않는다, `Import.lua`의 `ACTION_FIELDS` 주석). 묶음 안의 차례는 일부러 다르다
    (오버뷰는 발동 차례, 저장소는 주인과 레이어를 따라가는 `walk`).
  - 현재 계정 행의 키 보기는 소유자가 보류했다(`listing-the-work-left-in-ui-v2.md` 1-5).
  - 스킵한 이유: 소유자의 길(세계를 인자로 받는 빌더 하나)로 가려면 DebindUI의 사본과 DebindStorage의 셀이라는 서로 다른 입력을 한 빌더로
    모아야 한다. 저장소 쪽은 받은 문자열이라 "지금 이 세계에서 도는가"를 묻지 않는 세계이고, 그 빌더가 어느 애드온에 설지도 정해야 한다.
    결정할 것: 두 빌더를 지금 하나로 모을지, 아니면 겹치는 것이 `CompareKeys`와 "키 없는 것은 맨 뒤"뿐인 지금 모양을 받아들이고 이 항목을 닫을지.
- **둘째 계기도 왔다(2026-10-27, `ui-v2-fe`).** 판정을 v2 행에 붙였는데, 빌더로 들어가지 않았다. `unreachable`·`noSpell`에 해당하는
  판정(`IsUnreachableAction`, `ActionHasNoSpell`)은 `Overview.KeyRow`가 행을 그릴 때 묻고, 빌드(`Overview.KeyGroups`)는 읽지 않는다. 그래서 빌더에
  이 판정들을 위한 세계 인자는 필요 없다. 남은 것은 위에 적힌 첫째 물음, 곧 두 빌더를 하나로 모을지다.

## 31. 창 밖의 화면이 창에 자기 상태를 직접 밀어 넣는다

찾은 곳: 리빌드 이유 커밋 2에서 신호를 발행·구독으로 정리하며, 창 밖의 파일이 창의 패널을 부르는 자리를 모두 훑은 자리(2026-10-14,
`debind-0c [548058]`이 훑고 `debind-0c [f09e9e]`가 확인했다).

**지금:** 둘이 "무엇을 하라"는 명령이 아니라 "내가 이렇게 됐다"는 통지인데, 받는 쪽을 직접 부른다.

- `SpellPicker.lua`의 `UpdateReplaceState`가 `DebindFrame.OverviewPanel.PortraitRow.AddPortrait:SetSelectedState(...)`로 창의 [+]
  버튼에 자기가 떠 있는지와 바꾸기 모드인지를 넣는다.
- `SettingsTab.lua`의 패널 `OnShow`/`OnHide`가 창의 `Bg`와 `TopTileStreaks`를 숨기고 보인다.

**고치는 길:** 선택 창은 자기 상태가 바뀐 것을 발행하고 [+] 버튼이 구독한다. 창의 장식은 어느 탭이 서 있는지 아는 창이 탭을 고를 때
스스로 정한다. 신호를 모아 둘 코어 레지스트리는 `giving-every-rebuild-a-reason.md` 3절의 설계다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2에서는 상태가 스토어에 있고 프레임은 그것을 그린다. 그래서 고치는 길이 적은 모양이 이미 그렇다.
  [+]의 켜짐은 창 자신의 `Apply`(`DebindUI/Frames/Window.lua`)가 모델의 `catalog.mode`로 그린다. 카탈로그 프레임은 창의 초상화를 만지지 않는다.
  어느 패널이 서는지도 창의 `Apply`가 `window.panel`로 정한다. 설정 탭은 v2에 아직 없다(`listing-the-work-left-in-ui-v2.md` 1-1). 창의 파일
  (`Frames/Window.lua`, `.xml`) 밖에서 `DebindUIWindow`라는 이름이 나오는 곳은 다섯이다. `Main.lua`는 창에 스토어를 묶고(`Bind`), 저장소와 스위치
  패널의 XML(`Frames/Storage.xml`, `Frames/Switches.xml`)은 그 패널을 창의 자식으로 선언한다. 이 셋은 창을 세우는 일이다. `Frames/Catalog.lua`와
  `Frames/EditMacro.lua`는 제 자리를 창 옆에 잡는 앵커다. 어느 것도 창의 프레임에 상태를 넣지 않는다. `GetParent()`로 창에 닿는 곳도 없다. DebindUI의
  그 호출은 모두 제 행이나 입력칸의 부모를 부른다(`Frames/Catalog.lua`, `EditMacro.lua`, `StaticPopups.lua`, `Templates.lua`).
  - 리뷰(`/code-review high 129973f2...HEAD`)를 받고 고친 것: 처음에는 그런 곳이 "둘"이라 적었다. grep 출력에 `Main.lua`가 나왔는데 빼고 셌고,
    XML의 `parent=`는 찾지 않았다. 결론은 같지만 열거가 틀렸었다.
  - spec `listbinder_spec`의 "the [+] sends ToggleCatalog and is drawn pressed while the catalog is up"이 [+]의 켜짐을 재고, `Apply`에서 그
  줄을 뺀 사본에서 빨갰다.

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

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다, spec만 고쳤다(2026-10-27, `ui-v2-b5`).** v2는 목록을 다시 지어 선택을 고치지 않는다. 고른 것은 상태(`switches.selected`, `layer`)이고,
  `Switches.Rename`(`DebindUI/Model/Switches.lua`)이 같은 핸들러 안에서 `selected`만 새 이름으로 옮기고 `layer`는 건드리지 않는다. 다른 데서
  `switches.layer`를 쓰는 곳은 `Pick`, `PickSwitchLayer`, `CreateSwitchOverride`, `RemoveOverride`뿐이고, 프로필이 바뀔 때의 `ProfileChanged`는
  이 노드에서 병합 요청만 거둔다. 병합 뒤에는 합쳐진 쪽으로 가고 그 스위치의 이기는 레이어를 읽는다(`Switches.Merge`, spec "merging the picked switch into another
  picks the one it was merged into, on the layer that decides it").
  - 지키는 spec은 `switchestab_spec`의 "a rename moves the pick to the new name in the same handler and keeps the layer"였는데, 고른 레이어가
    마침 그 스위치의 이기는 레이어라서 "지킨다"와 "이기는 레이어로 되돌린다"를 가르지 못했다. `Rename`에 `layer = WinningLayerID(새 이름)`을 넣은
    사본에서도 초록이었다. 이제 `$a`에 클래스와 캐릭터 레이어의 행을 두고(캐릭터 레이어가 이긴다), 이웃 `$b`에는 행을 두지 않는다(루트가
    이긴다). 그다음 클래스 레이어를 읽은 채 이름을 바꾼다. 클래스 레이어는 노드의 기본값(루트)도, 두 스위치의 이기는 레이어도 아니다. 루트로
    되돌리는 사본(이웃의 이기는 레이어로 옮기는 v1의 모양도 여기서는 루트다)은 "the layer is 1"로, 자기의 이기는 레이어로 되돌리는 사본은 "the
    layer is 7"로 빨갰다.
  - 리뷰(`/code-review high 129973f2...HEAD`)를 받고 고친 것: 처음 고친 spec은 루트를 읽었다. 루트는 `switches.layer`의 선언된 기본값이라,
    레이어를 기본값으로 되돌리는 사본이 통과했다. 변이를 v1의 모양(자기·이웃의 이기는 레이어)으로만 골라 기본값으로 돌아가는 경우를 재지 않았다.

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

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2의 키 지정 모드가 소유자의 규칙(위 "고치는 길")을 따르는지는 따라가지
  않았다. 이 항목에서 v2에 남았을 법한 유일한 주제다("34~60을 찾은 곳" 아래).
- **v2는 소유자의 규칙을 모두 따른다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 모드(`DebindUI/Model/BindMode.lua`)는 누른 키를 상태(`bindMode.staged`)에만
  들고 프로필에는 [Done](`FinishBindMode`)만 한 번에 쓴다. 그래서 되돌릴 것이 처음부터 없고, 이웃의 번호도 움직이지 않는다. 규칙마다:
  - [Done]만 커밋한다: 모드를 끝내는 다른 길은 `BindMode.Cancel`이다. [Cancel], ESC(`Window`의 `Escape`, 다른 창이 없을 때), 창 닫기
    (`Window`의 `Close`: X와 게임 메뉴는 `CloseWindow`로, 창 토글 명령은 `ToggleWindow`로 오고 둘 다 그것을 부른다)가 그렇다. 오버뷰를 떠나는 길은 없다. 모드 중에는 `SelectPanel`이
    막힌다(`BindMode.Allows`).
  - 토글을 다시 누르면 아무것도 하지 않는다(`BindMode.Enter`가 켜져 있으면 돌아선다). 토글의 툴팁은 두 상태에서 같은 글이다.
  - 카탈로그(v1의 스펠 피커)는 들어갈 때 닫히고(`Catalog.Close`), 모드 중에는 `ToggleCatalog`가 막혀 열리지 않는다.
  - 액션을 지우는 문: 들어갈 때 떠 있던 질문을 닫고(`StaticPopup.Close`), 모드 중에는 `AskPopup`과 메뉴 요청이 막힌다. 행의 오른쪽 클릭은
    메뉴를 청하지 않는다.
  - 다른 창이 쓸어 내리는 것은 떠나는 것이 아니다: 창의 `OnHide`가 창을 다시 세우고 명령을 보내지 않으므로 모드도 그대로다.
  - spec은 `bindmode_spec`이다. 모드 중에 허락하는 의도를 이름으로 고정해 두어("every intent but the ones named is dropped while it is on, and a new one
    is dropped until it is named"), 새 문이 생기면 이름을 올리기 전까지 막힌다. 규칙을 하나씩 뺀 사본에서 각각 빨갰다. 창 닫기가 [Done]처럼 쓰는
    사본은 "closing the window ends the mode without writing what it held"로, 켜진 채 토글이 끝내는 사본은 "pressed while it is on the toggle does
    nothing, ..."로, `SelectPanel`을 허락한 사본은 그 케이스와 `switchestab_spec`의 "a tab pressed while the bind mode is on does
    nothing, ..."로, `ToggleCatalog`를 허락한 사본은 그 케이스와 "a press on a row does not pick it, and the [+] does not open the catalog"로
    빨갰다. 쓸어 내리기는 `listbinder_spec`의 "another window's sweep and a hidden UIParent leave the window listening"과 "a sweep
    that puts the window back leaves the question standing"이 잰다.

## 34~60을 찾은 곳

UI 개편 0단계의 조사(`listing-what-the-ui-does-now.md`, 저장소에 커밋하지 않고 `.zzz/ui-v2/`에 둔다)에서 UI 파일 전부를 줄마다 읽다가 찾았다(2026-10-15, `debind-0b`). 항목마다
읽은 리더가 적은 코드 경로를 이 세션이나 검증 에이전트가 다시 따라가 확인했다. 화면에서 본 것은 하나도 없다. 화면에 어떻게
보이는지가 게임에 달린 항목은 그렇다고 적었다. 고치는 길은 적지 않았다. 그 조사는 판정(2-2) 전이라 무엇을 바꿀지 정하지 않는다.

**v1 코드에 적힌 항목을 이 브랜치에서 다룬 방식(2026-10-27, `ui-v2-f4`).** 29, 31~47, 52~55, 63~68, 70, 72~75, 79가 그것이다. 항목마다 그것이
가리키는 v1 이름(`BuildKeyboardElements`, `SetBindingMode`, `TryCloseAnyDialog`, `ResolveSelection`, `DebindPortraitMixin` 등 서른 남짓)을
`Debind/`, `DebindUI/`, `DebindStorage/`, `!!DebindBench/`, `tests/`(얼린 `tests/v3.5.2/` 밖)에서 찾았고, 코드로는 하나도 남지 않았다(주석 넷이
v1 파일 이름을 들 뿐이다). 44~47은 v2의 같은 자리를 따라가 v2에 닿지 않음을 확인해 닫았다. 나머지는 스킵했다. v2에 같은 결함이 있는지를
가리려면 항목마다 v2의 같은 길을 따라가고, 48~51을 닫은 세션처럼 그 규칙을 빼면 빨개지는 spec을 보여야 한다. 마흔 가까운 항목을 대충 훑게 될
일이라 손대지 않았다. `listing-the-work-left-in-ui-v2.md` 4절도 같은 판단으로 넘겼다. 그대로 남았을 법한 주제는 33(v2의 키 지정 모드가 열어 두는
문)이다.

**그 스킵을 항목마다 v2에서 따라갔다(2026-10-27, `ui-v2-b5`).** 29, 31~43, 52~55, 63~68, 70, 72~75가 그것이고, 결과는 각 항목 아래에 있다. 대부분 v2에 없어서
닫았다. 닫은 항목마다 그것을 지키는 spec을 적었고, 그 규칙을 뺀 사본에서 빨개지는지를 보았다. 지키는 spec이 없거나 약했던 32와 64는 spec을
고치거나 더했다. 70은 창 밖의 쓰기에서 남던 해를 코드로 고쳤다. 41은 v2에도 있어 다시 열었고, 소유자의 결정을 받아 고쳐 닫았다. v2에도 남은
것은 35(키 없는 덩어리 머리말의 오른쪽 클릭)와 39(좁히기가 가린 행을 고름)이고 결정을 기다린다.

## 34. 레이어 탭을 한 번 누르면 같은 소리가 두 번 요청된다

**지금:** `DebindTabMixin:OnClick`(`DebindUI.lua:1752`)이 다른 탭이면 `PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN)`(`:1760`)을 부르고
`DebindFrame:SetTab(id)`(`:1765`)로 간다. `SetTab`의 첫 줄(`:4111-4112`)이 같은 `PlaySound`다. `SetTab`의 다른 호출자
`GoToAction`(`:3713`)은 첫 호출 없이 온다. 두 소리가 겹쳐 들리는지는 게임에서 보지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 레이어 탭(`DebindUI/Frames/Overview/LayerTabs.lua`)은 `OnClick`에서 소리를 한 번 내고 명령만 보낸다.
  탭을 그리는 `LayerTabs.Apply`는 `PanelTemplates_SetTab`만 부르는데, 블리자드의 그 함수와 `PanelTemplates_UpdateTabs`, 탭 템플릿
  (`PanelTabButtonTemplate`, `PanelTabButtonMixin`)에는 소리가 없다(`wow-reference` mainline). 옆 탭도 `OnClick`에서 한 번이다. DebindUI에서 소리를
  내는 곳은 이 둘과 카탈로그, 스위치·저장소 패널의 탭 띠(`PlayTabSelectSound`)뿐이고, 모두 누름의 처리기 안이다. 이 동작을 재는 spec은 없고, 새로 두지 않았다.

## 35. 키 없는 덩어리의 머리글을 우클릭하면 메뉴 없이 선택만 바뀌고 액션 위의 창이 닫힌다

**지금:** 그 덩어리에 도착분이 없을 때다. `DebindKeyHeaderMixin:OnClick("RightButton")`(`DebindUI.lua:1452`) → 지정 모드가 아니면
`SelectGroupForMenu`(`:5380-5382`)가 `Selection.PickGroup`(덩어리 전체)과 `CommitSelection`(`:3518-3527`)을 부른다. 커밋은
`CloseActionWindows`(`:3501-3511`)로 키 지정 창을 숨기고 매크로 창을 닫고(그 `OnHide`가 본문을 저장, `:6698-6712`) 바꾸기 모드
피커를 숨긴다. 그다음 `OpenKeyGroupMenu`가 `HeaderMenuActions`(`:1505-1507`: `key == nil`이고 도착분이 없으면 nil)를 보고 메뉴 없이
돌아간다. 툴팁은 같은 판정으로 우클릭 줄을 빼므로(`:1557-1559`) 메뉴가 없다는 것은 말하지만, 누르면 선택이 바뀌는 것은 말하지 않는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에도 있다. 스킵(2026-10-27, `ui-v2-b5`).** 키 목록 머리말의 오른쪽 클릭은 `PressRow` → `Overview.PressForMenu`가 고른 것을 그 묶음으로 바꾸고
  (`Selection.PickGroup`, `ChangeSelection`) 메뉴를 청한다. 고른 것이 바뀌면 그 위의 창이 비켜선다. 키 지정 창과 매크로 창(그 초안과 함께)은 닫히고,
  바꾸기 중인 카탈로그는 넣기로 돌아간다. 그다음 프레임이 `ActionMenu.OpenForRequest` → `ActionMenuTree.Build`를 부른다. 그런데 키 없는 덩어리의 머리말에는 받은 것이 없으면
  서는 묶음이 하나도 없다(`Accept`와 `Reject`는 배지가 있어야 서고, `SetKey`는 키 없는 머리말을 빼고, `Unbind`는 키가 있어야 서고, 나머지는 행
  메뉴뿐이다). 그러면 `Build`가 nil을 돌려주고 메뉴는 열리지 않는다. 그 머리 주석이 "the heap of keyless actions has no menu unless something in it
  is waiting to be accepted"라 정해 둔 대로다. v1의 툴팁 쪽 반은 v2에 해당하지 않는다. 키 목록 머리말에는 아직 툴팁이 없다
  (`listing-the-work-left-in-ui-v2.md` 1-3의 L2·L3).
  - 원인은 누름이 메뉴가 서는지를 모른 채 고른 것을 먼저 바꾸는 것이다. 메뉴가 서는지는 메뉴 트리(Frames)만 안다. 원인 쪽 길은 "이 머리말에 메뉴가
    있는가"를 누름(`PressForMenu`, Model)과 메뉴 트리가 같은 규칙 하나로 읽게 하는 것이다. 그 규칙을 어디에 둘지(Model은 Frames를 부르지 않는다)가
    메뉴 설계와 층 사이의 결정이다. 다른 길로, 키 없는 덩어리의 머리말에도 늘 메뉴를 세울 수 있다. 이것은 메뉴에 무엇을 둘지의 결정이다.
  - 증상 쪽 길은 `PressForMenu`에 "키 없는 머리말이고 받은 것이 없으면 아무것도 하지 않는다"를 따로 적는 것이다. 메뉴 트리의 규칙을 두 곳에 적게
    되어 택하지 않았다.
  - 결정할 것: 메뉴가 서는지를 누름이 어떻게 알게 할지, 아니면 그 머리말에도 메뉴를 둘지. 왼쪽 클릭이 덩어리를 고르는 것과 같은 결과라 그대로
    받아들이는 것도 하나의 답이다.
  - 소유자(2026-10-27): "35는 애매한데 이 그룹에 표시해줄만한 메뉴항목이 있어야 해결이 가능할 것 같다". 그 판단에 쓸 사실(`ui-v2-b5`):
    머리말 메뉴에 설 수 있는 묶음은 `Accept`, `Reject`(받은 것이 있을 때), `SetKey`, `Unbind` 넷뿐이고, 나머지는 행 메뉴에만 선다.
    키 없는 덩어리에는 넷이 다 맞지 않는다. `SetKey`는 "there is no set to give a key: it would invent one the reader never made"로 일부러
    뺐고, `Unbind`는 뗄 키가 없다. v1의 `HeaderMenuActions`도 이 경우 nil이라 이 묶음에는 처음부터 메뉴가 없었다. 그러니 풀려면 키 묶음과
    상관없이 "키 없는 것 전부"에 뜻이 있는 항목이 새로 정해져야 한다. 그때까지 열어 둔다.

## 36. 여러 액션을 옮기거나 복사하면 액션마다 동기 리빌드와 목록 다시 짓기가 돈다

**지금:** 메뉴의 Move/Copy(`Menus/DropDownMenus.lua:197`) → `MoveActions`(`DebindUI.lua:887`)가 액션마다 `MoveAction`(`:893`)을 부르고,
그때마다 `ActionsChanged({ action })`(`:865` → `Profile.lua:2636-2638` `UpdateBindings(REBUILD.ACTIONS)`, `ACTIONS`는 `SYNC`에 들어
있어 그 자리에서 짓는다, `UpdateBindings.lua:743`, `:878-880`)와 `DebindLayerPanel:Refresh(true)`(`DebindUI.lua:868`)가 돈다. 같은
파일의 묶음 삭제는 한 번으로 모은다(`:587-589`). 걸리는 시간은 재지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. 코어에는 여러 액션을 한 번에 옮기는 `DebindPrivate.MoveActions(copies, layerID)`가
  있지만, v2가 그것을 어떻게 부르고 리빌드가 몇 번 도는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2 메뉴의 Move to와 Copy to(`ActionMenuTree.lua`의 `MoveOrCopy`)는 고른 것 전부를 `Core.MoveActions`나
  `Core.CopyActions` 한 번에 넘긴다. 그것이 한 번의 `ProfileWritten`으로 끝나고, 리빌드는 다음 프레임에 한 번 돈다(72 아래). 목록을 손으로 다시
  짓는 호출은 없다. 목록은 스토어가 flush 끝에 한 번 그린다(73 아래). spec `actionmenutree_spec`의 "Move to moves the selection in one write and
  picks nothing, ..."가 액션 둘을 옮기고 `MoveActions`가 한 번 불렸는지 센다.

## 37. 지정 모드 중에 주문 선택 창으로 지금 탭에 넣으면 선택이 생긴다

**지금:** 33이 모드 중에 열린 문으로 적은 추가 모드 피커에서 이어지는 일이다. `SetBindingMode(true)`는 선택을 비우지만 추가 모드
피커는 닫지 않는다(`DebindUI.lua:3508`). 피커 행 좌클릭(`SpellPicker.lua:189`) → `AddNewAction`이 목적지가 지금 레이어면
`self.LayerPanel:SetSelectedAction(action)`(`DebindUI.lua:3775`)을 모드 검사 없이 부른다. 새 매크로 길도 같다(`:4516` → `AddNewAction`,
그 뒤 `DebindMacroFrame:Open`의 `SetSelectedAction` `:6667`). `GoToAction`은 모드 중에 선택을 건너뛰고(`:3723`), 그 주석(`:3719-3720`)은
"여기서 막는 이유는 이 함수가 **유일한 통로**이기 때문이다"라고 적는다. 놓기에는 맞고(`OnReceiveDrag`는 늘 `GoToAction`으로 끝난다,
`:4276`), `AddNewAction`의 같은 탭 갈래에는 맞지 않는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 원인은 모드 중에 열려 있던 피커였고, v2의 카탈로그(피커의 자리)는 모드 중에 설 수 없다. 모드에 들어갈 때
  `BindMode.Enter`가 `Catalog.Close`를 부르고, 모드 중에는 `ToggleCatalog`를 비롯해 허락 목록 밖의 의도가 모두 막힌다(33 아래). 새 매크로도
  카탈로그 안의 길이라 같이 막힌다. 고른 것을 쓰는 의도(`PressRow`, `PickActions`)도 허락 목록 밖이라, 들어갈 때 비운 선택은 모드가 끝날 때까지 빈 채다.
  spec은 `bindmode_spec`의 "it takes down the catalog and a question that was being asked"와 "a press on a row does not pick it, and the [+] does
  not open the catalog"이고, 뒤의 것은 `ToggleCatalog`를 허락한 사본에서 "the catalog opened"로 빨갰다.

## 38. 이름·아이콘 선택기에 저장 안 된 변경이 있을 때 주문 선택 창으로 넣기

**지금:** 피커는 잠금 목록에 없다(`UpdateButtons` `DebindUI.lua:3985-3989`). 다른 탭으로 넣으면 `AddNewAction`이 액션을 넣고
`ActionsChanged`/`Refresh`까지 한 뒤(`:3749-3761`) `GoToAction`(`:3772`)을 부른다. 그 첫 줄 `TryCloseAnyDialog()`(`:3697`)가
아이콘 선택기 `Close()`(`:4552-4558`, Edit 모드이고 이름이나 아이콘이 다름)에서 "Confirm current change first."와 false를 받아
돌아간다. 액션은 들어갔고 창은 그 탭으로 옮겨 가지 않으며, `ScrollActionIntoView`, `Update`, `ShowTailNoticeFor`는 돈다. 같은 상태에서
지금 탭에 넣으면 `SetSelectedAction`(`:3775`) → `CommitSelection` → `CloseActionWindows` → 매크로 창 `OnHide`(`:6704-6705`)의
`DebindIconSelectorFrame:Close(true)`가 입력한 이름과 아이콘을 말없이 버린다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 이 항목의 결함은 두 문이 다르게 군 것이다. 다른 탭으로 넣으면 거절되는데 액션은 들어가고, 같은 탭으로 넣으면
  거절 없이 버려졌다. v2에는 거절이 없다. 카탈로그의 넣기(`AddFromCatalog`)는 어느 레이어로 넣든 그 레이어로 옮겨 가 새 액션을 고르고
  (`Overview.PickActions`), 선택이 바뀌면 그 위의 매크로 창이 초안과 함께 닫힌다(`EditMacro.LeaveSelection`). 이름·아이콘도 그 창의 한 보기라
  같이 간다. "[Save] 말고는 초안을 버린다"는 소유자가 정한 규칙이다(100의 본문, 2026-10-23). 버려지기 전에 저장되지 않았음을 보이는 일은 100이
  쥔다. spec은 `editmacro_spec`의 "a selection change drops the draft and writes nothing, into the old pick or the new"이고, `LeaveSelection`이
  창을 닫지 않는 사본에서 "a selection change: left open"으로 빨갰다. 카탈로그가 연 새 매크로의 창은 선택 위에 서지 않아 넣기에 닫히지 않는다
  (`catalog_spec`의 "the window of a new macro stands over no selection, ...").

## 39. 키 지정 창으로 도착분을 받으면 선택이 그려지지 않는 행에 남는다

**지금:** 필터를 [Not Accepted Yet] 하나만 켠 때다. 키 지정 창에서 키를 주거나 [Unbind key]를 누르면 `GiveKeyGroupTheKey`
(`DebindUI.lua:5882`) → `ApplyKeyGroupMove` → `MoveKeyGroupToKey` → `SetKeyForActions`(배지를 뗌, `Profile.lua:3346`), 또는
`ReleaseAndRebuild(actions, true)`(`DebindUI.lua:6021-6026`, `TakeBadgesOff`)를 지나 `RebuildAfterKeyGroupChange`(`:5812-5853`)로
끝난다. 여기에는 `PruneSelectionToBinFilter`가 없다. 배지가 떨어진 행은 `keyed`/`unkeyed`로 판정되는데 둘 다 꺼져 있어 양쪽
목록에서 빠지지만, 프로필에는 남아 있으므로 `Refresh`가 선택을 놓지 않는다(`:3464-3473`). 같은 일을 `SetActionKey`(`:5755-5760`)와
`ApproveArrivedActions`(`:977-986`)는 가지치기로 막는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에도 같은 모양이 있다. 스킵(2026-10-27, `ui-v2-b5`).** v2의 키 지정 창은 키를 주거나 [Unbind key]로 받은 것의 배지를 떼고(`KeyWrites.GiveKey`,
  `StaticPopup.UnbindAndAccept`), 옮긴 묶음을 `KeyWrites.PickMoved` → `Overview.PickActions(..., "keyList")`로 다시 고른다. 필터가 받은 것만
  보이게 걸려 있으면 그 행은 두 목록에서 빠지지만 선택(`selection.set`)에는 들어간다. `PickActions`의 머리 주석이 적은 대로("the key list holds
  it unless a search or a filter hides it (the binder scrolls nowhere then)") 지금은 그대로 두는 것이 동작이다.
  - 같은 일은 `Overview.PickActions`를 부르는 모든 곳에서 생길 수 있다. 스위치 탭의 `GoToAction`, `PickMoved`, 메뉴가 넘기는 `PickActions` 명령
    (Copy to, Run sooner/later), 카탈로그의 넣기, 새 매크로의 [Save]가 그렇다. 102의 본문이 그 가운데 `GoToAction`을 두고 같은 물음과 두 갈래를
    적었다.
  - v1처럼 이 길에만 가지치기를 붙이면, 좁히기가 가린 행을 고를 때의 규칙을 다섯 곳 가운데 한 곳에 먼저 박게 된다. 그래서 택하지 않았다.
  - 결정할 것: 좁히기가 가린 행을 고를 때 좁히기를 비울지, 그 행을 고르지 않을지. 그리고 그 규칙을 `PickActions`에 둘지 부르는 쪽에 둘지.
  - 102는 머리말에 적힌 다른 결함(`.zzz/ui-v2/defects-in-debindui.md`의 102)과 번호가 겹쳐 머리말의 열린 목록에 없다. 그래서 이 결정은 열린
    항목인 39가 든다. 처음에는 "결정할 것: 102와 같다"로 102에 맡겼는데, 리뷰(`/code-review high 129973f2...HEAD`)가 짚은 대로 그러면 아무도
    열린 것으로 세지 않는 항목에 결정이 걸린다.
  - 소유자(2026-10-27): "39는 그대로 둔다".

## 40. `$스위치` 검색이 키 없는 액션을 못 찾는다

**지금:** 키 그룹은 `KeyGroupPasses`(`DebindUI.lua:5092-5098`)가 `ActionNamesSwitch`로 스위치 이름을 묻는다. 키 없는 덩어리의
거르기(`:5206-5216`)는 필터와 `NameMatchesSearch(이름)`만 본다. 거기서 빠진 행은 `visible`에 들지 않아 오른쪽 목록에도 그려지지
않는다(`:3427`). 스위치 탭의 참조 수(`CountSwitchReferences`, `Profile.lua:1533-1546`)는 키 없는 액션도 센다. 주석 `:5082`는
"A switch's name finds everything that waits on it"이라 적는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 좁히기(`DebindUI/Model/Overview/Narrowing.lua`)는 검색이 찾는지를 `narrowing.Miss` 하나로 답한다.
  키, 이름, 그리고 `$`로 시작하는 검색이면 `Core.ActionNamesSwitch`를 묻는다. 키 묶음(`GroupStands`)과 키 없는 행(`RowStands`)이 둘 다 그것을
  부른다. spec `overviewnarrowing_spec`의 "a search that starts with the sigil finds a switch by its whole name, keyed or not"이 키 없는 액션
  (9002)을 들고, `RowStands`가 이름만 보는 사본에서 빨갰다.

## 41. [Replace] 확인창이 지워지는 설정의 일부만 말한다

**지금:** `ReplaceLostSettings`(`DebindUI.lua:6167-6195`)는 `TARGET_UNIT`(대상을 못 가지는 타입)과 `CONDITION_KNOWN`만 든다. 실제 쓰기
`ReplaceActions`가 쓰는 `WriteEntry`(`Profile.lua`)는 `pinnedSpell`(Spell Rank)을 늘 지우고, `DropFieldsTheTypeCannotHold`로
`skipWhenUnusable`(Spell to Cast)을 `SPEC_RESOLVED_TYPES` 밖의 타입에서, `noTargetMassRez`/`battleRezOutOfCombat`(Resurrect Options)을
부활이 아닌 타입에서 지운다(`tests/replace_spec.lua:138-153`이 뒤의 둘을 단언한다). 메뉴의 `REPLACE_ACTION_DESC`(`Locales/enUS.lua:2115`)는
"Anything set on it that the new one cannot use is removed, and you see what goes before anything changes."라고 약속한다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다(`ReplaceLostSettings`는 `Locales/enUS.lua`의 주석 하나에만 남았다). v2에
  같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에도 있었다. 다시 열었다가 고치고 닫는다(2026-10-27, `ui-v2-b5`).** 처음에 이 항목을 닫았는데, 리뷰(`/code-review high 129973f2...HEAD`)가 짚은 대로 틀렸다.
  - v2의 확인창은 지워질 것을 코어의 `ReplaceLosses`(`Debind/Profile.lua`)에서 받는다. 그것은 실제 쓰기(`WriteEntry`)를 임시 사본에 돌린 뒤,
    손으로 적은 필드 목록(`skipWhenUnusable`, `noTargetMassRez`, `battleRezOutOfCombat`, `pinnedSpell`, `unit`, 그리고 따로 묻는 `known`과
    `body`)만 원본과 견준다. v1이 빠뜨린 넷은 이제 답한다. 창(`DebindUI/Frames/StaticPopups.lua`)은 코드마다 메뉴의 글로 한 줄씩 적고, 매크로
    본문은 `REPLACE_CONFIRM_MACROTEXT`("A Custom Macro's body is not kept.") 한 문장으로 적는다.
  - 다시 열 때 남은 것은 둘이었다. 첫째, 커스텀 매크로를 다른 타입으로 바꾸면 매크로 창에서 정한 이름과 아이콘도 `WriteEntry`가 지우는데
    (`action.name = nil`, `action.icon = nil`), 확인창은 본문만 말했다. 둘째, 그 필드 목록은 `DropFieldsTheTypeCannotHold`가 지우는 것과 따로
    적혀 있고, 둘이 맞는지 재는 것이 없다. 쓰기가 지우는 설정이 하나 늘면 확인창은 그것을 말하지 않고, 아무것도 빨개지지 않는다.
  - **첫째는 소유자가 정해서 닫았다(2026-10-27).** "replace 자체가 다른것으로 바뀌는것인데 우리가 custom macro가 지워진다는 내용을 줄 필요가
    있을까? 이런 내용은 반대로(지금처럼) 다른건 남는구나 라는 오해를 부르니까". 매크로의 본문·이름·아이콘은 설정이 아니라 액션이 하는 일 자체라서
    바꾸기의 뜻에 이미 들어 있고, 하나만 말하면 나머지는 남는다고 읽힌다. 반대로 지워지는 설정 목록은 남긴다: "사용자의 의도와는 다른거니까".
    - 걷은 것(2026-10-27, `ui-v2-b5`): `ReplaceLosses`의 `body` 코드, 창의 그 문장, 로케일 키 `REPLACE_CONFIRM_MACROTEXT`(enUS, koKR). 이유는
      `ReplaceLosses` 머리 주석에 "Only settings are named, never the entry"로 남겼다. enUS에서 그 키 위의 주석은 반대 이유("설정이 아니라 액션의
      몸통이고 ... 무게가 다르다")를 들고 있었고 키와 함께 걷혔다.
    - spec: `replace_spec`의 "losses: a custom macro replaced by another type loses nothing named, its text, name and icon included",
      `staticpopups_spec`의 "Replace over several counts them and lists what any of them would lose, once, and says nothing more of a custom
      macro". 둘 다 고치기 전 코드에서 빨갰다("body", 그리고 목록 뒤의 매크로 문장).
  - **둘째는 남는다.** 지금 쓰기가 지우는 나머지(`resolvedSpellID`, `formerly`, 빈 `conditions`)는 사용자가 정한 설정이 아니라서 지금 빠진 것은
    없지만, 지우는 설정이 하나 늘 때 확인창이 따라오게 하는 것이 없다.
    - 처음에 낸 원인 쪽 길(목록 없이 쓰기 전후의 차이를 통째로 답함)은 거뒀다. 소유자가 "전후 비교가 객체의 깊은 필드까지 제대로 나타낼 수
      있냐"고 물었고, 따라가 보니 차이는 찾아도 사용자에게 보일 목록이 되지 못한다. 차이는 경로(`conditions.units.player.dead`)로 나오는데 글은
      설정 단위로 있고, 설정 하나가 여러 경로로 나오며, 빈 테이블을 걷은 것이나 다른 필드로 옮긴 것, `props`가 덮은 것도 차이로 나온다. 그것을
      읽는 규칙이 또 하나의 목록이 된다.
    - 다음으로 "한 표에 둔다"를 냈는데, 따라가 보니 지우는 규칙이 고르지 않았다(`known`의 옮김, `unit`의 `ActionTakesUnit`, `WriteEntry`가
      늘 지우는 것). 그래서 표를 만들어도 그 밖의 코드가 남고, 둘로 갈린 목록이 모이지 않는다. 소유자에게 두 모양과 spec을 내고 "제안대로" 받았다.
  - **둘째도 고치고 41을 닫는다(2026-10-27, `ui-v2-b5`).**
    - 지우는 코드가 지운 것을 알린다. `Debind/Profile.lua`에 `DropSetting(container, field, lost)`를 두었다. `WriteEntry`와
      `DropFieldsTheTypeCannotHold`는 사용자가 정한 설정(`pinnedSpell`, `known`, `skipWhenUnusable`, 부활 옵션 둘, `unit`)을 모두 이것으로
      지우고, 넘겨받은 `lost`가 있으면 거기 이름을 적는다. 사용자가 정하지 않은 것(`resolvedSpellID`, `formerly`, 항목의 `name`·`icon`)은 그냥
      지운다. `known`의 true를 `skipWhenUnusable`로 옮기는 것은 잃는 것이 아니라 알리지 않는다. `ReplaceLosses`는 사본에 `WriteEntry`를 돌리고
      `lost`를 돌려줄 뿐이라, 손으로 적은 목록이 없어졌다. 불러올 때의 sanitize는 `lost`를 넘기지 않아 지금과 같다.
    - `unit`: 처음에는 `props`를 쓰기 전의 값이 있었을 때만 알리는 특례를 넣었는데 걷었다. `props`에 `unit`을 싣는 카탈로그 행은
      `Core.EntryTakesUnit`이 참일 때만 서므로(`Catalog/Special.lua`), 쓰기가 항목이 실은 `unit`을 지우는 일은 생기지 않는다.
    - 보이는 것이 하나 바뀌었다. 확인창 목록의 차례가 쓰기가 지우는 차례를 따르므로, 둘 다 있으면 "Spell Rank"가 "Known Spell"보다 먼저 선다.
      전에는 손으로 적은 목록의 차례(`known` 먼저)였다.
    - spec(`replace_spec`):
      - "losses: every setting the write takes is named, and nothing it keeps is": 저장되는 설정을 그 타입이 지닐 수 있는 만큼 가진 액션 여섯을
        여섯 타입으로 바꾼다. 실제 쓰기에서 사라진 필드(맨 위와 `conditions`·`casting` 안)는 `ReplaceLosses`가 알렸어야 하고, 알린 것은 실제로
        사라졌어야 한다. 설정이 아닌 필드는 이 spec의 `NOT_SETTINGS`에 적는다. `KEYS_TO_SAVE`에 새로 생기는 필드는 거기 적기 전까지 설정으로 친다.
      - "losses: what is taken for no setting is a field the core stores": `NOT_SETTINGS`의 이름이 실제로 저장되는 필드인지 본다.
      - 빨개지는 것을 본 것: `skipWhenUnusable`을 그냥 nil로 지운 사본("from 3 to spell: skipWhenUnusable went and was not named"),
        `GIVEBACK`으로 바꿀 때 `priority`를 새로 그냥 지운 사본("from 1 to giveback: priority went and was not named", 기존 losses 케이스는
        초록이었다), `DropSetting`이 값이 없어도 이름을 적는 사본("skipWhenUnusable was named and did not go").
  - 이번에 고친 것: `REPLACE_ACTION_DESC` 위의 주석이 없는 함수 `ReplaceLostSettings`를 들고 있어, 처음에는 "The write"와 `ReplaceLosses`로
    고쳤다. 리뷰가 짚은 대로 "The write"는 코드의 이름이 아니었고, 남겨 둔 "the copy that cannot drift"는 둘째 때문에 거짓이었다. 이제
    "`WriteEntry` decides that"과 "The confirmation names them, as `ReplaceLosses` answers them"이다.
  - 왜 처음에 틀렸나: 조사 중에 그 목록을 보고 "두 번째 목록"이라 짚고도, 적을 때는 "규칙은 쓰기 하나다"라고 썼다. 적은 문장을 코드와 다시 맞대
    보지 않았다.

## 42. 전환으로 연 매크로 창을 [Edit this Custom Macro]로 다시 열면 [Cancel]이 [Revert]가 된다

**지금:** 전환(`Menus/ActionMenuItems.lua:88-98`)은 `DebindMacroFrame:Open(action, cancelFunc)`로 연다. 창이 떠 있는 채 같은 행을
우클릭하면 선택이 그대로라 아무것도 닫히지 않고(`DebindUI.lua:3534-3541`, `TryCloseAnyDialog`는 매크로 창을 건드리지 않음 `:329-334`),
메뉴에 [Edit this Custom Macro](`ActionMenuItems.lua:107-120`)가 선다. 누르면 `Open(action)`이 cancelFunc 없이 돌아
`macroCancelFunc = nil`(`:6674`) → `UpdateRevertButton`(`:6770-6780`)이 `MACROFRAME_REVERT`를 단다. 원래 액션을 쥔 클로저는 더 이상
아무도 들지 않아, 전환 전으로 돌아갈 길이 사라진다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v1은 전환을 먼저 쓰고 [Cancel]이 되돌리는 클로저를 들었다. 그 클로저를 잃는 것이 결함이었다. v2의 전환
  (`OpenConvertMacro`)은 아무것도 쓰지 않고 창을 연다. 무엇으로 만들었는지(`editMacro.convert`)만 들고, [Save]만 쓴다. 그래서 되돌릴 것도, 잃을
  클로저도 없다. 다시 여는 길도 없다. [Edit this Custom Macro]는 매크로 위에서만 서는데, 전환 중인 액션은 [Save] 전까지 원래 타입 그대로다.
  `OpenEditMacro`는 창이 떠 있으면 아무것도 하지 않는다. spec은 `editmacro_spec`의 "converting opens the window on the entry and writes nothing,
  and [Cancel] leaves the action whole"와 "the edit row stands over a custom macro, is locked over several, and is absent otherwise"이다.

## 43. 초상화 템플릿의 마스크가 없는 `$parent.Icon`에 걸린다

**지금:** `DebindUI.xml:645-653`의 `MaskTexture`가 TOPLEFT/BOTTOMRIGHT를 `relativeKey="$parent.Icon"`에 건다. 템플릿에는 `Portrait`,
`Frame`, `UnselectedFrame`(두 번, `:658`과 `:666`, 뒤가 앞의 키를 덮음), `Highlight`만 있고 `Icon`이 없다. 이 템플릿을 쓰는 일곱 곳도,
`DebindPortraitMixin`(`DebindUI.lua:1895-1910`)도 `Icon`을 만들지 않는다. `tools/check-xml.js:308-311`은 못 찾는 키를 건너뛴다
("Not here means not judged"). 앵커 없는 마스크가 화면에 무엇을 그리는지는 게임에서 보지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 초상화 템플릿(`DebindUIPortraitTemplate`, `DebindUI/Frames/Templates.xml`)은 마스크를 `relativeKey`
  없이 부모에 걸고 `Portrait`만 가린다. `UnselectedFrame`도 하나뿐이다. DebindUI의 다른 `$parent.Icon` 앵커(카탈로그 행, 키 목록 행, 레이어 행,
  저장소 미리보기 행, 스위치 탭의 사용처 행)도 모두 따라갔다. 모두 같은 템플릿 안에 `Icon`이 있거나 `DebindUISlotRowTemplate`에서 물려받는다.
  `tools/check-xml.js`의 앵커 규칙은 지금도 "뒤에 선언된 키"만 잡고, 이 파일에 없는 키는 판정하지 않는다. 물려받은 템플릿이 줄 수 있어서다.

## 44. 행의 문제 툴팁 차례표에 `CASTING`, `CONDITION_KNOWN`, `CONDITION_COMBAT`이 없다

**지금:** `AddIssueMarkToTooltip`이 문제를 `ISSUE_ORDER`(`ActionTooltip.lua:1067-1076`)로 정렬하고, 없는 label은 맨 뒤로 보낸다. 실제로
쓰이는 label 가운데 `CASTING`(`Issues.lua:844`, `:847`), `CONDITION_KNOWN`(`:535`), `CONDITION_COMBAT`(`:935`)이 그 표에 없다. 메뉴가 그리는
차례는 Cast Options가 조건보다 위이고, 조건 안에서 KNOWN은 TALENT 다음, COMBAT은 SPELL_TO_CAST 다음이다(`Menus/DropDownMenus.lua:140`,
`:152-155`). 표 위의 주석(`ActionTooltip.lua:1055-1066`)은 차례가 메뉴를 따른다고 적고, 메뉴에 더하고 표에 안 더한 묶음은 엉뚱한 자리에
선다고도 적는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다(2026-10-27, `ui-v2-f4`).** v2에는 닿지 않는다. v2 툴팁의 `ISSUE_ORDER`(`DebindUI/Frames/ActionTooltip.lua`)는 따로 적은
  표가 아니라 메뉴 트리의 `ActionMenuTree.GROUP_ORDER`에서 지어지므로, 메뉴의 차례와 어긋날 수 없다. `Issues.lua`가 내는 라벨(검사 표의
  `label`과 `Report`의 둘째 인자 모두, `CASTING`, `CONDITION_KNOWN`, `CONDITION_COMBAT` 포함)은 하나도 빠짐없이 그 목록에 든다. 라벨이 없는 것은
  `BINDING_ISSUE_INVALID_ACTION` 하나이고 맨 뒤로 간다.

## 45. 액션 툴팁의 Units 블록에서 "@" 다음 유닛 줄들의 차례가 정해져 있지 않다

**지금:** `AddActionToTooltip`(`ActionTooltip.lua:657`)이 "@" 줄 다음의 유닛들을 `pairs(conditions.units)`로 돈다. 정렬이 없다. 같은 함수의
스위치 줄은 이름으로 정렬하고(`:935-946`) 그 이유를 주석으로 단다. 메뉴의 Units는 정해진 차례로 그린다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다(2026-10-27, `ui-v2-f4`).** v2에는 닿지 않는다. v2 툴팁의 Units 블록은 "@" 다음 유닛 줄을 `Core.SORTED_UNIT_LIST` 차례로
  그린다(`ActionTooltip.lua`, 그 자리의 주석이 `pairs`를 쓰지 않는 이유를 적는다).

## 46. 주문 선택 창이 `BAG_UPDATE_DELAYED`를 닫힐 때 풀지 않는다

**지금:** `OnShow`가 `BAG_UPDATE_DELAYED`를 등록하고(`SpellPicker.lua:618`), `OnHide`(`:644-651`)는 나머지 여덟 이벤트만 푼다. 한 번 연 뒤로는
창이 닫혀 있어도 가방이 바뀔 때마다 `ScheduleRebuild`가 돌고, 그 첫 줄 `ActionCatalog.Invalidate(source)`(`:692`)가 `IsShown` 검사(`:693`)보다
먼저 돈다. 화면은 바뀌지 않는다. 같은 파일의 주석 `:575`("이벤트는 **보이는 동안만** 듣는다")와 `:695-697`이 이것과 어긋난다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다(2026-10-27, `ui-v2-f4`).** v2에는 닿지 않는다. v2 카탈로그(`DebindUI/Frames/Catalog.lua`)는 `OnShow`에서
  `Sources.EVENT_SOURCES`의 이벤트를 모두 등록하고 `OnHide`에서 같은 테이블로 모두 푼다.

## 47. 키 지정 창이 도착분 행의 키를 흰색으로 그린다

**지금:** 행마다의 키 칸(`KeyCapture.lua:145-157`)은 `HasRealKey(action)`(`:86-88`, `type(action.key) == "string"`)이면 흰색이다. 주석은
"A row that came in names the key it came in on ... Grey all the same"이라 적고 `type(action.arrivalID) == "string"` 갈래를 둔다. 그런데
`arrivalID`는 숫자로만 저장되고(`Profile.lua:41`), 다른 타입이 오면 `Sanitize.lua:220-221`이 액션을 버린다. 그 갈래에는 닿지 않고, 도착분은
들어온 키를 문자열로 들고 있으므로 흰색 갈래로 간다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다(2026-10-27, `ui-v2-f4`).** 이 결함은 주석("받은 행은 회색")과 코드(흰색)가 어긋난 것이었고, v2에는 그 주석이 없다. v2 키
  지정 창(`Model/KeyAssign.lua`의 `View`)은 행마다 `hasKey = copy.key ~= nil`로 칠하므로 받은 행도 키가 있으면 흰색이다. 받은 행의 키를 다르게
  보일지는 결함이 아니라 화면에서 판단할 일이다.

## 52. 쓰이지 않는 스위치의 이름을 바꾸면 왼쪽 목록의 강조가 이웃 행에 남는다

**지금:** 32와 원인이 같고 보이는 것이 다르다. `RenameSwitch`(`Profile.lua:1861-1920`)가 그 자리에서 `OnSwitchesChanged`를 쏘고(`:1919`),
패널이 `RefreshRows`(`SwitchesUI.lua:1719-1721`) → `ResolveSelection`(`:1037-1055`)으로 옛 이름 다음 이름에 `SetSelection`한다. 행의
`SelectedHighlight`는 그때의 `selectedName`으로 그려진다(`:308`). 그 뒤 콜백이 `selectedName = 새 이름`(`:1492`)과 `UpdateBindings(SWITCHES)`를
하지만 `UpdateRows`는 없다. 이어지는 `OnBindingsUpdated`(`:1731-1739`)는 `UsedSignature`(쓰이는 이름만, `:250-257`)가 같으면 `RefreshDetail`만
부른다. 쓰이지 않는 스위치면 서명이 그대로라, 다음 `UpdateRows`까지 강조가 이웃 행에 있다. 새 이름이 마침 옛 이름 다음 이름이면 보이지 않는다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 행은 강조를 따로 들지 않고 그릴 때마다 `Switches.ListView`의 `picked = name == Switches.Picked(model)`로
  받는다. 목록 보기(`Views.SwitchList`)는 `switches` 노드를 구독하므로, `Rename`이 `selected`를 옮긴 커밋이 목록을 다시 그린다. 쓰이는 이름의
  서명 같은 따로 된 판정은 없다. spec `switchestab_spec`의 "after the rename of a switch nothing names, the highlight stands on the row of the
  new name"이 이 항목의 모양(아무도 쓰지 않는 스위치)을 재고, `Rename`에서 `selected`를 옮기는 줄을 뺀 사본에서 빨갰다.

## 53. 스위치 조건식을 치는 중에 리빌드가 오면 반쯤 친 식이 저장되고 포커스가 빠진다

**지금:** 어떤 리빌드든 `OnBindingsUpdated`(`SwitchesUI.lua:1731-1739`) → `RefreshDetail`(`:1108-1137`)이 설정 탭에서 새 목록으로
`scrollBox:SetDataProvider(CreateDataProvider(list), sameTab)`(`:1136`)을 부른다. 블리자드 `ScrollBoxListView.lua`(wow-reference)에서
`SetDataProvider`는 `DataProviderReassigned`를 알리고(`:320`), `ValidateDataRange`가 재사용하지 않고(`:701-702`) 모든 프레임을 놓는다
(`:737-740`, `Release`가 리셋터를 부름 `:450-454`). 리셋터(`SwitchesUI.lua:829-834`)는 `settingsFrame`이 아직 서 있을 때
`frame.ExprBox:ClearFocus()`를 부르고, `OnEditFocusLost`(`SwitchesUI.xml:291-293`) → `OnExprCommitted`(`:1502-1523`)가 상자의 글이 저장된
식과 다르면 `SetSwitchExpression`으로 쓰고 `UpdateBindings(SWITCHES)`를 청한다. 새 블록은 포커스가 없어 저장된 값으로 채워진다
(`:1327-1329`). 리셋터 주석(`:823-828`)은 스크롤을 이유로 든다. 블리자드 코드의 동작은 소스를 읽은 것이고 게임에서 보지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 조건식 칸은 스크롤 상자의 원소가 아니라 설정 프레임(`DebindUISwitchSettingsMixin`)에 고정되어
  있어, 리빌드가 프레임을 놓는 일이 없다. 그 `Apply`는 칸이 그려진 대상(`exprName`, `exprLayer`)이 바뀔 때만 포커스를 빼고, 같은 대상이면
  포커스가 있는 동안 글을 건드리지 않는다. 포커스가 빠지는 커밋은 칸이 그려진 대상으로 간다. 대상이 바뀌는 것은 이 항목이 적은 "어떤 리빌드든"과
  다르다. 다른 스위치를 고르면 친 글은 그 전 대상에 저장된다. 읽던 레이어의 행이 없어지면 저장할 행이 없어 `CommitSwitchExpr`가 쓰지 않는다.
  창에서 읽던 행을 없애거나 옮기는 쓰기는 질문의 답이다.
  - 레이어 메뉴 X의 [Yes](`Switches.RemoveOverride`, `RemoveSwitchOverride`를 부르는 DebindUI 코드는 이것 하나), 그리고 스위치의 삭제와 병합이다.
    이것들은 그 행이나 스위치를 없애라는 답이라, 친 글이 함께 없어지는 것은 그 답의 결과다.
  - 이름 바꾸기는 행을 새 이름으로 옮긴다. 그 뒤의 그리기는 칸의 대상이 바뀐 것으로 보고 커밋을 옛 이름으로 보내는데, 옛 이름의 행은 없으므로 아무것도
    쓰지 않는다. 그러니 친 글이 남는지는 이름 바꾸기 창의 입력칸이 열리며 포커스를 가져가는지에 달렸다. 가져가면 그 전에 옛 이름으로 커밋이 돈다.
    블리자드의 코드(`GENERIC_INPUT_BOX`의 `OnShow`, `GameDialogMixin:SetupEditBox`)는 포커스를 직접 주지 않는다. 그 입력칸이 EditBox의
    `autoFocus`로 포커스를 가져가는지는 재 본 적이 없고, `wow-reference`에서 그 기본값을 찾지 못했다.
  - 리뷰 뒤 다시 보며 고친 것(2026-10-27, `ui-v2-b5`): 처음에는 "창에서 행을 없애는 것은 레이어 메뉴의 X뿐"이라 적었는데, 삭제·병합과 이름 바꾸기를
    빠뜨린 열거였다. spec `switchsettings_spec`의 "a box not
  being typed in shows the stored words, and one being typed in is left alone by a draw"가 치는 중에 스위치를 만들고 조건식을 쓰는 리빌드를 보내고,
  `Apply`가 그릴 때마다 포커스를 빼는 사본에서 "a draw took the focus or the half-typed words"로 빨갰다.

## 54. 스위치를 지우거나 합친 뒤 고른 것이 화면에서 올라온 행이 아니라 이름순 다음 이름으로 간다

**지금:** 목록은 쓰이는 덩이, 쓰이지 않는 덩이 차례로, 덩이마다 이름순이다(`SwitchesUI.lua:1009-1016`, `HALVES` `:41`). `ResolveSelection`
(`:1037-1055`)은 덩이 없는 정렬 목록 `GetSwitchNames()`에서 지운 이름보다 큰 첫 이름을 고른다. 예: `$a`(쓰임), `$b`(안 쓰임), `$c`(쓰임)는
`$a`, `$c`, `$b`로 보이고, `$a`를 지우면 `$b`가 골라진다. 주석 `:1034-1035`("The next name takes its place, which is where the reader was
looking")과 `:1046-1047`이 이것과 어긋난다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 지울 때 갈 곳은 `Switches.StandInFor`가 쓰기 전에 화면의 목록(`switchList`의 elements, 두 덩이를 한
  줄로)에서 다음 행, 마지막이면 앞 행으로 고른다. 이름순 목록은 묻지 않는다. 합치기는 합쳐진 쪽으로 간다(`Switches.Merge`). spec
  `switchestab_spec`의 "deleting the picked switch picks the row that comes up in its place on screen, the two halves as one run"이 이 항목의 예
  (`$a`, `$c`, `$b`)를 그대로 들고, `StandInFor`가 `GetSwitchNames()`의 다음 이름을 고르는 사본에서 "the pick is $b, not $c"로 빨갰다.

## 55. 맨 왼쪽·오른쪽 클릭 액션의 메뉴에서 잠긴 Hover Cast 행 밑에 하위 항목이 달린다

**지금:** Hover Cast 행(`Menus/ActionMenuItems.lua:590-`)은 모든 액션이 맨 왼쪽·오른쪽 클릭이면 `blocked`로 잠기지만, 그 밑의 라디오 여섯,
구분선 둘, 도움말 버튼(`:676`)은 조건 없이 단다. Self/Focus Cast Key 행은 `if (row.enabled())`(`:560`)로 막는다. 블리자드 메뉴 코드는
자식이 있는 행에 하위 화살표를 그리고 꺼진 행은 열지 않는다고 이 조사의 리더가 블리자드 소스(`Blizzard_Menu`)에서 읽었다. 그래서 잠긴
행에 열리지 않는 화살표가 설 것이다. 게임에서 보지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 `HoverCastRow`(`DebindUI/Frames/Menus/ActionMenuTree.lua`)는 모든 액션이 맨 왼쪽·오른쪽 클릭이면
  자식 없는 잠긴 행(`BlockedButton`) 하나만 돌려주고, 라디오와 구분선은 그 뒤에서만 짓는다. 메뉴 전체에 대한 규칙도 있다. spec
  `actionmenutree_spec`의 "every row of every menu is written one way, a locked row is a leaf, and a row that opens has rows"가 모든 메뉴의
  모든 잠긴 행이 자식이 없는지 본다. 이 행만 재는 "Hover Cast is locked when every action is on the bare left or right click, ..."도 있다. 잠긴
  행에 자식을 단 사본에서 둘 다 빨갰다.

## 57. kit의 EllesmereUI 케이스 둘이 인자 개수가 맞지 않아 터진다

**지금:** `!!DebindBench/Kit/Cases/Packs.lua:259`와 `:295`가 `CheckNamedFrames(label, entries)`를 부르는데, `:93`의 정의는
`CheckNamedFrames(entries)` 하나만 받는다. `entries` 자리에 들어간 문자열을 `entries[i][1]`로 읽다가 nil을 색인해 오류가 난다. 두 케이스는
EllesmereUI가 깔린 판에서만 돈다(`applies`).

- **처리함(2026-10-27, `ui-v2-f4`).** 97과 같은 결함이다. 두 호출에서 라벨을 뺐다. `CheckNamedFrames`는 라벨을 쓰지
  않고 실패 글에 프레임 이름을 적으므로 잃는 것은 없다. 킷 케이스는 헤드리스로 돌지 않아 빨개지는 것을 볼 자리가 없다. 같은 함수의
  다른 호출(`:472`)은 원래 맞았다.

## 58. `lua5.1 tests/run.lua --only convert`가 빨갛다

**지금:** 보통 패스는 2351 통과 0 실패다. `--only convert`는 `shim / nothing defined BINDING_NAME_TOGGLEWORLDMAP`로 실패한다
(`tests/run.lua:520`). `convert_spec`이 그 전역을 읽는데, 그 값을 넣는 곳은 `tests/catalog_spec.lua:186`의 케이스 안뿐이고
`tests/wow_shim.lua`에는 없다. 보통 패스에서는 다른 스펙이 먼저 넣어 두어 통과한다. 이 세션이 두 명령을 직접 돌려 확인했다.

**v2가 들어오면 없어진다.** `worktree-ui-v2`에서는 `--only convert`가 통과한다(2026-10-20에 돌려 봄). 그 전역을 읽던 길이 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서는 닫는다(2026-10-27, `ui-v2-f4`).** `lua5.1 tests/run.lua --only convert`와 `--only convert --shipped`를 다시 돌렸고 둘 다
  19 통과 0 실패다. `BINDING_NAME_TOGGLEWORLDMAP`은 `tests/`, `Debind/`, `DebindUI/` 어디에도 남아 있지 않다.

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

**v1 창의 파일(`DebindUI.lua`/`.xml`, `StorageUI`, `SwitchesUI`, `Help/`, `DebindMessageFrame`, `ActionDisplay`, `KeyCapture`, `SpellPicker`, `Menus/`, `ActionCatalog`, `LayerDisplay`)과 그 kit·spec을 가리키는 줄은 v2가 들어오면 없어진다**(`0099fa0`). 코어, `docs/`, 남은 spec의 주석을 가리키는 줄은 남는다.

- **이 브랜치에서 한 줄만 남기고 처리함(2026-10-27, `ui-v2-f4`).** 줄마다 지금 코드에서 다시 찾았다.
  - 고쳤다: `Events.lua`의 물러선 세션 주석. 이 파일의 이벤트만 등록되지 않고, 다른 파일이 실릴 때 등록한 이벤트와 hook은 모두 돈다고 바로
    적었다. 그것들이 닿는 프로필은 `StandDown`이 지은 떨어진 테이블이라 저장된 것에 닿지 않는다는 것도 함께 적었다. `_G.DebindVars`를 쓰는
    곳은 `InitDB`와 `WipeStoredProfile`뿐인 것을 확인했다. `Public.lua`의 둘은 별칭이 "위"에 있다로, 예로 든 키를 목록에 있는
    `debounce_custom1`로 고쳤다.
    - 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것: 처음에는 계속 도는 파일을 이름으로 늘어놓았는데, 목록이 모자랐다
      (`SecureBindings.lua`의 펫 전투 프레임, `StateDriverPeriod.lua`의 hook, `Public.lua`의 Grid2Options 감시가 빠졌다). grep 출력을 잘라 읽은
      탓이다. 그런 목록은 파일이 하나 늘 때마다 낡으므로 이름을 빼고 "모두 돈다"로 적었다.
  - 이미 없다: `Debind.lua`의 `IsInactiveAction`(함수가 없고 `tests/v3.5.2/`의 얼린 사본에만 있다), `Spells.lua`가 가리키던
    `ActionCatalog.lua`, 그리고 spec 쪽 줄 모두(`specid_spec`, `run.lua`의 `Registry:Build`, `convert_spec`·`role_spec`의 `DropDownMenus.lua`,
    `client_spec`의 레이어 7, `catalog_spec`(v2 카탈로그 spec으로 다시 쓰였다), `talents_spec`의 메뉴 줄). v1 창 파일과 `display_spec`, 킷
    `KeyGroups.lua`는 파일째 없다.
  - **남은 한 줄은 스킵:** `docs/ingamehelp/enUS/custom-macro.md:3`의 HTML 주석이 없는 `DebindMacroFrameMixin:OnHelpClick`을 든다. help-pages
    스킬이 그 폴더의 쪽을 건드리기 전에 소유자에게 먼저 말하라고 한다. 게다가 v2 매크로 창의 (i)는 어디로 갈지 정하지 않아 숨겨 두었으므로
    (`listing-the-work-left-in-ui-v2.md` 1-4), 그 주석이 무엇을 가리켜야 할지도 그 결정에 달렸다.
  - 이 항목 밖에서 본 것: `Debind/Locales/enUS.lua`의 주석 여럿이 아직 v1 함수를 가리킨다(예: `SWITCHES_HELP_LIST` 위의
    `CreateSwitchConditionMenu`·`DropDownMenus.lua`, `CreateTargetUnitMenuItem`). 이 항목이 든 줄이 아니라서 손대지 않았다.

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

**`convert_spec`과 `client_spec`의 줄 말고는 v2가 들어오면 없어진다.** 나머지 spec과 메뉴 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다, 고칠 것 없음(2026-10-27, `ui-v2-f4`).**
  - 첫 줄(개수가 비교되지 않음)은 v2의 `actionmenu_spec`에도 같은 꼴의 단언이 있어 따로 보았다(`format(L["MENU_MIXED_COUNT"], n)`). 지금
    spec의 `L`은 `DebindPrivate.L`, 곧 실제로 실린 `Locales/enUS.lua`이고, 그 값은 `"(%d)"`이다. 그래서 n이 다르면 기대 글도 다르다. 이 줄이
    적은 "키를 그대로 돌려주는 `L`"은 이제 없다.
  - `convert_spec`의 역할 접기 검사는 그 파일에 더 없다(`role`이 한 번도 나오지 않는다).
  - `client_spec`의 "a druid resolves its own client's spells"는 실패하면 `shim.world.specIndex = 1`을 되돌리지 못한다. 하지만 셈의
    `GetSpecialization`은 `specIndex`가 nil이면 1을 답하므로(`wow_shim.lua`), 남는 값이 기본값과 같아 뒤의 케이스에 닿는 것이 없다.
  - 나머지 줄(`display_spec`, `menukit_spec`, v1의 `actionmenutree_spec`·`actionmenu_spec` 줄, `Menus/ActionMenuModel.lua`)은 파일이나 그
    코드가 없다. `TAB_LIST`, `SPEC_STEALTH_CHILD`, `CheckCounts`는 저장소 어디에도 없다.

61~79는 `fitting-the-ui-features-to-the-new-model.md`(역시 `.zzz/ui-v2/`)를 쓰며 찾았다(2026-10-15, `debind-bb`). 리더 에이전트가 후보로 냈고 이 세션이
코드 경로를 다시 따라 확인했다. 화면에서 본 것은 없다.

## 63. 이름·아이콘 팝업에 저장 안 된 변경이 있을 때 목록에 놓으면 그 변경이 말없이 버려진다

**지금:** 탭 클릭은 같은 상태에서 `TryCloseAnyDialog`(`DebindUI.lua:329-334`)가 거절한다. 놓기는 거절되지 않는다. 목록 행과 빈 자리의 놓기
(`:1324`, `:2194`)는 `UpdateButtons`(`:3989-4004`)의 잠금 밖이고, `OnReceiveDrag`(`:4237`)가 `DebindMacroFrame:Close()`(`:4254`)를 부른다. 매크로
창의 `OnHide`가 자기 액션의 선택기를 `Close(true)`로 닫는다(`:6703-6705`). 그 뒤 `GoToAction`의 `TryCloseAnyDialog`는 팝업이 이미 닫혀
통과한다. 매크로 창에서 이름·아이콘 팝업을 열고 이름을 고친 채 주문서에서 주문을 집어 목록에 놓으면 액션이 들어가고 고친 이름은 사라진다.
38은 주문 선택 창의 두 문만 다룬다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 결함은 38과 같이 두 문이 다르게 군 것이었다. 탭 클릭은 거절되고 놓기는 말없이 버렸다. v2에는 거절이 없고,
  놓기도 아직 없다. 목록에 `OnReceiveDrag`가 없고, 끌어 놓기는 소유자가 미뤘다(`listing-the-work-left-in-ui-v2.md` 1-3의 O12). 남은 문들은 같은
  규칙 하나를 탄다. 선택이 바뀌면 매크로 창이 초안과 함께 닫힌다(38 아래). 레이어 탭을 바꾸는 것은 선택을 바꾸지 않아 창이 남는다. 저장되지 않았음을
  보이는 일은 100이 쥔다.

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

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다, spec을 더했다(2026-10-27, `ui-v2-b5`).** v2에서 이름·아이콘은 따로 된 선택기가 아니라 매크로 창의 한 보기다(`editMacro.view =
  "nameIcon"`). 그래서 모드와 칸이 따로 놀 자리가 없다. 두 문을 따라갔다.
  - 메인 창이 연 창 위에서 카탈로그의 [New Custom Macro](`OpenNewMacro`): 노드를 통째로 비우고(`Clear`) 새 매크로의 칸으로 연다. 옛 창의 초안은
    버려지고, [Save]는 새 매크로를 만들 뿐 옛 매크로에 쓰지 않는다.
  - 새 매크로의 창 위에서 메인 창의 문: 메뉴의 [Edit this Custom Macro](`OpenEditMacro`)는 창이 떠 있으면 아무것도 하지 않는다. [Change]
    (`ChangeEditMacroNameIcon`)는 같은 창의 초안을 이름·아이콘 보기로 옮길 뿐이다.
  - 첫째 길을 지키는 spec이 없었다. `catalog_spec`의 "opening the key assign window closes the new macro's window, and its button replaces the macro
    window the main window opened"는 `owner`와 `newIn`만 보아, `OpenNewMacro`에서 `Clear`를 뺀 사본에서도 초록이었다. 그래서 이 항목의 모양을
    그대로 재는 "the window [New Custom Macro] replaces starts with nothing it was showing, and the macro it makes has none of it"을 더했다.
    이름과 아이콘을 고치던 중에 갈아 끼우고, 두 가지를 본다. 새 창의 칸이 비었는지, 그리고 저장한 새 매크로에 옛 아이콘이 없는지다. `Clear`를 뺀
    사본에서 앞의 것이 "the new macro's window opened on , 136000, , 135000"으로 빨갰다. 앞의 것을 잠시 끈 채로는 뒤의 것이 "what was made: 2,
    136000"으로 빨갰다.
  - 리뷰(`/code-review high 129973f2...HEAD`)를 받고 고친 것: 처음에는 "옛 매크로가 그대로인가"도 단언했다. 그런데 `Clear`를 빼도 [Save]는 새
    매크로를 만드는 갈래를 타서 옛 매크로에 쓰지 않으므로, 그 단언은 이 항목의 변이로 빨개질 수 없었다. 새 매크로의 갈래를 타지 않는 사본(`newIn`을
    두지 않음)은 "만든 매크로"의 단언이 먼저 잡으므로, 그 단언이 혼자 잡는 것이 없어 뺐다. 단언마다 따로 빨개지는지를 보지 않았었다.

## 65. 메인 창을 닫아도 키 지정 창과 그 뒤의 팝업 둘이 남는다

**지금:** `DebindFrameMixin:OnHide`(`DebindUI.lua:3050-3127`)는 주문 선택 창, 대화상자 셋, 선택기, 매크로 창, 삭제 확인을 닫지만
`DebindKeyCaptureFrame`은 닫지 않는다(`DebindResultPanelMixin:Close`는 `true`만 돌려준다 `:4620-4622`). 키 지정 창은 모달이 아니라 메인 창의
X(`CloseWindow` `:3045-3048`)를 누를 수 있다. 그 뒤 키를 누르면 `GiveKeyGroupTheKey`(`:5882-5906`) → `ApplyKeyGroupMove`(`:5857-5861`) →
`RebuildAfterKeyGroupChange`(`:5812-5852`)가 숨은 창의 목록을 다시 짓고 선택을 옮긴다. `DEBIND_KEY_GROUP_CONFLICT`(`:6104`)와
`DEBIND_UNBIND_SCATTERS`(`:6362`)도 `OnHide`가 닫지 않아, 창이 닫힌 뒤에 답해도 프로필에 쓴다. 키 지정 창은 `CloseActionWindows`가 "액션 위에
서 있는 창"으로 세는 창이다(`:3492-3511`).

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 창을 닫는 모든 길(X와 게임 메뉴의 `CloseWindow`, 창 토글의 `ToggleWindow`, 마지막 ESC)이 `Window`의
  `Close`를 부르고, 그것이 키 지정 창(`KeyAssign.Close`)과 떠 있는 질문(`StaticPopup.Close`)을 함께 거둔다. 키 겹침과 흩어짐 질문도 이 질문
  하나의 자리에 서므로 같이 내려가고, 거둔 뒤에 온 답은 이미 거둔 질문을 가리켜 `AnswerPopup`이 버린다. 닫힌 키 지정 창에 키가 와도 아무것도 쓰지
  않는다(`AssignKey`가 `IsOpen`을 묻는다). spec은 `keyassign_spec`의 "the window opens over the selection and is closed with the main window"와 "a
  key arriving while the window is closed writes nothing, ...", `staticpopups_spec`의 "closing the Debind window withdraws the question and writes
  nothing"과 "an answer to a question that was withdrawn writes nothing"이다. `Close`에서 `KeyAssign.Close`를 뺀 사본은 앞의 것으로,
  `StaticPopup.Close`를 뺀 사본은 뒤의 둘로 빨갰다.

## 66. 이름 바꾸기 상자가 떠 있는 동안 고른 다른 스위치를 확인이 옛 이름의 결과로 덮는다

**지금:** `OnRenameClick`(`SwitchesUI.lua:1484-1495`)은 열 때의 `name`을 클로저로 들고, 확인 콜백이 지금 선택을 보지 않고
`self.selectedName = renamed`를 쓴다. `layerID`는 건드리지 않는다. `$a`를 골라 [Rename] → 상자가 선 채 `$b`를 누르면 `SetSelection`이
`layerID`를 `$b`의 이긴 레이어로 둔다(`:1080`) → `c`를 치고 확인하면 오른쪽 칸이 `$c`를 `$b`의 레이어로 보인다. 32와 같은 콜백이지만 다른
길이다. 상자가 떠 있는 동안 목록이 클릭을 받는지는 게임에서 재지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 질문은 물을 때의 이름을 상태에 들고(`staticPopup.switch.name`), 답(`renameSwitch`의 accept)이 그
  이름으로 `Switches.Rename`을 부른다. `Rename`은 고른 것이 그 이름일 때만 `selected`를 옮기고 `layer`는 어느 때도 건드리지 않는다. 그사이 다른
  스위치를 골랐다면 그 고름과 레이어는 그대로다. spec `switchestab_spec`의 "a rename question answers for the switch it was asked about, and
  leaves the pick that was made after"가 이 항목의 차례(`$a`에 질문 → `$b`를 고름 → 답)를 재고, `Rename`의 `selected == name` 검사를 뺀
  사본에서 "the pick is $c"로 빨갰다.

## 67. 레이어 설정 지우기 확인의 [Yes]가 열 때의 이름과 지금의 레이어를 섞는다

**지금:** `RemoveOverrideAt`(`SwitchesUI.lua:1262-1288`)의 콜백은 클로저의 `name`·`layerID`로 지우고, `self.layerID == layerID`(지금 값)이면
`PickLayer(WinningLayerID(name))`(클로저의 이름)을 부른다(`:1276-1277`). `$a`에서 레이어 L의 X → 확인창이 선 채 이긴 레이어가 마침 L인 `$b`를
누름 → [Yes] → `$b`를 보는 칸이 `$a`의 이긴 레이어를 읽는다. 확인창이 떠 있는 동안 목록이 클릭을 받는지는 재지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 질문은 스위치와 레이어를 둘 다 상태에 들고(`staticPopup.switch.name`, `.layer`), 답이 그 둘로
  `Switches.RemoveOverride`를 부른다. 읽는 레이어를 옮기는 것은 고른 스위치가 질문의 스위치이고 읽는 레이어가 지운 레이어일 때뿐이며, 옮겨 갈 곳도
  질문의 스위치의 이기는 레이어다. spec `switchsettings_spec`의 "the question holds its switch and layer, and its answer takes that row away
  whatever the panel is on by then"이 이 항목의 차례(`$a`의 클래스 레이어에 질문 → `$b`의 클래스 레이어를 읽음 → 답)를 재고, 조건에서
  `selected == name`을 뺀 사본에서 "the pick moved: $b, 7"로 빨갰다.

## 68. 스위치 토글 버튼의 꺼짐과 그 툴팁이 전투 여부를 다른 데서 읽는다

**지금:** 버튼은 `PLAYER_REGEN_DISABLED`의 답으로 꺼지고(`SwitchesUI.lua:1699` → `:326-329`), 툴팁은 `InCombatLockdown()`을 다시 묻는다
(`OnToggleEnter` `:383-392`, `:386`). 그 이벤트가 올 때 잠금은 아직이라(CF-43) 그 사이에 커서를 올리면 꺼진 버튼에 "Click to turn it on or
off."가 뜬다. 커서가 이미 올라 있는 채 전투가 시작되면 툴팁은 다시 지어지지 않는다(`OnToggleEnter`에서만 짓는다).

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2 스위치 탭도 `PLAYER_REGEN_DISABLED`/`ENABLED`를 듣지만
  (`Frames/Switches.lua`), 그 버튼과 툴팁이 같은 판정을 읽는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 둘이 같은 값을 읽는다. 행의 `locked`는 `DebindUI.Allows`가 스토어의 `switches.inCombat`(이벤트의 답,
  `CombatChanged`)로 답하고, `DebindUISwitchRowMixin:Apply`가 그 값 하나로 버튼을 끄고(`SetEnabled`) `self.locked`에 둔다. 툴팁
  (`ShowToggleTooltip`)은 `InCombatLockdown()`을 묻지 않고 `self.locked`를 읽는다. 커서가 버튼 위에 있는 채 잠김이 바뀌면 `Apply`가 툴팁을 다시
  짓는다. spec `listbinder_spec`의 "a locked switch row's button is disabled and says why, and a fight that starts under the cursor changes the
  tooltip at once"가 둘 다 재고, 툴팁이 `InCombatLockdown()`을 묻는 사본에서 "the tooltip under the cursor was not redrawn"으로 빨갰다.

## 69. `/deb reset` 안내가 "모두 지운다"고 말하지만 `DebindUIVars2`가 남는다

**지금:** `NEWER_PROFILE_RESET_PROMPT`(`Locales/enUS.lua:1844`)는 "This wipes everything Debind saved, on every character of this account"라
적는다. `WipeStoredProfile`(`Profile.lua:2283-2287`)은 `_G.DebindVars`와 `_G.DebindMigrationVars`만 바꾼다. DebindUI의 저장 변수 `DebindUIVars2`
(`DebindUI.toc`: 닫은 안내 `tipsSeen`, 직접 넣은 주문 `userSpells`, 창 자리. 2026-10-24에 코어의 `DebindUIVars`에서 옮겨 왔다)와
`DebindStorageVars`는 그대로다. 물러선 세션에서
`/deb reset confirm` → 리로드 뒤 닫았던 안내는 계속 닫혀 있고 주문 선택 창의 직접 넣은 주문이 남는다. 의도인지는 코드에도
`guarding-against-a-downgrade.md`에도 적혀 있지 않다.

- **스킵(2026-10-27, `ui-v2-f4`).** 그대로다. `WipeStoredProfile`은 여전히 `DebindVars`와 `DebindMigrationVars`만 바꾸고, 안내(enUS와 koKR)는
  "Debind가 저장한 것이 전부 지워진다"고 말한다. 남는 저장 변수는 셋이다. `DebindUIVars`(`Debind.toc`, DebindUI가 한 번 읽어 가는 옛 것),
  `DebindUIVars2`(`DebindUI.toc`), `DebindStorageVars`(`DebindStorage.toc`).
  - 고르는 것이 동작이냐 글이냐다. 동작을 맞추면 `DebindStorageVars`, 곧 사용자가 모아 둔 공유 문자열과 백업까지 되돌릴 수 없게 지운다.
    글을 맞추면 사용자에게 보이는 문구와 번역을 고쳐야 한다. 결정할 것: 재설정이 지울 범위(특히 저장소의 문자열을 지울지).

## 70. 흩어짐 확인창이 선 동안 그 액션을 지우고 [Unbind and separate]를 누르면 선택이 지워진 표에 남는다

**지금:** [Unbind key](`Menus/ActionMenuItems.lua:300-305`) → `UnbindActions`(`DebindUI.lua:6044-6057`)가 `DEBIND_UNBIND_SCATTERS`를 띄우고
`data.actions`에 그 표를 둔다. 이 창은 목록 `Refresh`가 내리지 않는다(`HideConfirmations`는 `GENERIC_CONFIRMATION`만 본다 `:639-650`). 그사이 같은
행을 우클릭해 [Delete] → 확인 → `DeleteActions`(`:590-632`)가 레이어에서 뺀다. 그다음 흩어짐 창의 확인 → `ReleaseAndRebuild`(`:6021-6026`) →
`ClearActionKey`가 지워진 표의 `key`를 nil로 쓰고(`Profile.lua:3456-3470`, 레이어를 못 찾아 다시 매기기는 건너뜀) →
`RebuildAfterKeyGroupChange(actions, nil)`(`DebindUI.lua:5812-5852`)이 `Refresh(true)`를 먼저 돈 뒤 `target = actions[1]`(지워진 표)로
`SetSelectedAction`과 `ScrollActionIntoView`를 부른다. `Refresh`의 놓기(`:3464-3473`)가 이미 지났으므로 다음 `Refresh`까지 선택이 어느 레이어에도
없는 표를 쥔다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **창에서는 생기지 않는다. 창 밖의 쓰기에서 남던 둘째 해를 고치고 닫는다(2026-10-27, `ui-v2-b5`).** v2에서는 이 차례가 창에서 생기지 않는다. 질문은 하나만 서고(`staticPopup` 노드 하나), 새 질문을 물으면
  떠 있던 것이 내려간다(`staticpopups_spec`의 "a second question takes the first down, ..."). DebindUI에서 액션을 지우는 곳은 질문의 답 셋
  (`delete`, `reject`, `duplicates`의 `Core.DeleteActions`)뿐이다. 그러니 흩어짐 질문(`unbind`, `unbindAccept`)이 떠 있는 동안 그 액션을 지우려면
  [Delete]의 질문을 물어야 하고, 그것이 흩어짐 질문을 거둔다. 거둔 질문의 답은 `AnswerPopup`이 버린다. 창 밖의 쓰기가 그사이 지웠다면(지금은
  킷이 프로필을 갈아 끼우는 것 정도다) v1의 첫 해(지워진 표에 쓰기)는 없다. `UpdateActions`는 원본이 모든 레이어를 떠난 사본을 건너뛴다
  (`updateactions_spec`의 "a copy whose original is gone is skipped").
  - 둘째 해(선택이 지워진 표를 쥠)는 `unbindAccept`의 답에 남아 있었다. 그 답(`StaticPopup.UnbindAndAccept`)은 쓴 뒤 `KeyWrites.PickMoved`로
    묶음을 다시 고른다. 키가 있는 갈래는 고를 것을 데이터(`CollectCopiesForKey`)에서 읽지만, 키가 없는 이 갈래는 넘겨받은 사본을 그대로 골랐다.
    사본이 모두 지워졌으면 쓰기가 아무것도 쓰지 않아 알리는 것도 없고, 그러면 `ProfileChanged`가 오지 않아 `Selection.ForgetGone`도 돌지 않는다.
    선택과 키 목록의 보이기 요청이 지워진 사본을 쥔 채 남았다. `Overview.PickActions`를 부르는 다른 곳은 방금 만든 액션을 고르거나(카탈로그,
    새 매크로, Copy to), 먼저 데이터에 있는지 묻는다(스위치 탭의 `GoToAction`).
  - 고친 것: `PickMoved`의 키가 없는 갈래도 데이터에 있는 것(`model.exists`)만 고른다. spec `keyassign_spec`의 "[Unbind key] answered after its
    actions were deleted elsewhere picks none of them"은 고치기 전 코드에서 "a gone action is picked"로 빨갰다.
  - 리뷰(`/code-review high 129973f2...HEAD`)가 짚었다. 처음에는 "고른 것은 프로필이 바뀔 때마다 `ForgetGone`이 걸러 낸다"고 적고 닫았는데, 이
    길에서는 거짓이었다. 조사하면서 이 길을 보고도 "창 밖에서만 생긴다"며 넘겼다.

## 72. 메뉴의 [New Switch...]가 한 번의 답에 동기 리빌드를 두 번 돈다

**지금:** `ShowNewSwitchBox`의 콜백(`SwitchesUI.lua:642-658`)이 `onCreated`를 부르고, 그것이 `OnActionsChanged` → `ActionsChanged` →
`UpdateBindings(ACTIONS)`를 돈 뒤(`Menus/ActionMenuItems.lua:240-242` → `:138-144`, `Menus/ActionMenuNodes.lua:1063-1069`), 콜백이 다시
`UpdateBindings(SWITCHES)`를 부른다. 둘 다 `SYNC`다(`UpdateBindings.lua:743`, `:878-880`). `OnBindingsUpdated`가 두 번 와서 `LayerPanel:Refresh(true)`와
`Update`도 두 번 돈다(`DebindUI.lua:3317-3320`). 걸리는 시간은 재지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **이 브랜치에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2 메뉴의 [New Switch...] 답(`newSwitchCondition`, `Model/StaticPopup.lua`)도 쓰기를 둘
  한다(`Core.CreateSwitch`, 이어서 `Core.UpdateActions`). 하지만 원인이던 동기 리빌드가 코어에 없다. 두 쓰기는 각각 `ProfileWritten`으로
  `UpdateBindings`를 청하고, `UpdateBindings`는 `forceSync`가 아니면 다음 프레임으로 미루며 한 프레임의 요청을 한 번에 짓는다. DebindUI에서
  `forceSync`를 넘기는 곳은 없다. 두 쓰기가 낸 `OnProfileChanged` 둘은 스토어에 사실로 쌓였다가 한 flush에서 돌고 그 끝에 한 번 그린다.
  `rebuildqueue_spec`의 "an edit waits for the next frame, and two in one frame build once"가 바로 이 짝(ACTIONS 뒤 SWITCHES)을 잰다.
  `newSwitchEntry`(스위치 켜고 끄기 액션)도 같은 모양이다.

## 73. 쓰기 뒤 오른쪽 목록이 전투 밖에서 두 번 다시 지어진다

**지금:** `DeleteActions`(`DebindUI.lua:625-626`), `MoveAction`(`:865-868`), `ApplyOrderSwap`(`:4768-4769`), `RebuildAfterKeyGroupChange`
(`:5824-5825`), `ApproveArrivedActions`(`:988-989`)가 동기 `UpdateBindings`(직접 또는 `ActionsChanged`)를 부른 바로 뒤 `DebindLayerPanel:Refresh(true)`를
또 부른다. 전투 밖에서는 그 리빌드가 이미 `OnBindingsUpdated` → `Refresh(true)` + `Update`를 돌렸다(`UpdateBindings.lua:685`, `DebindUI.lua:3317-3320`).
전투 중에는 리빌드가 거절되어(`UpdateBindings.lua:860-862`) 손으로 부른 `Refresh`가 유일하다. 무엇을 위한 호출인지가 코드에 적혀 있지 않다.
36은 Move의 "액션마다"를 적었고 이 "한 번에 두 번"은 적지 않았다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2에서 목록은 그리는 쪽이 손으로 짓지 않는다. 쓰기는 코어를 부르고, 코어의 신호가 스토어에 사실
  (`ProfileChanged`)로 쌓인다. 목록은 스토어가 flush 끝에 구독한 프레임마다 한 번 그린다. 짓기는 입력이 바뀐 목록만 다시 한다(`Derive`). 리빌드도
  다음 프레임으로 미뤄져, 쓰기 뒤의 그리기와 리빌드 뒤의 그리기는 서로 다른 프레임의 일이다(리빌드가 끝나면 `BindingsUpdated`가 행만 다시 묻게
  한다). spec `debindui_spec`의 "the signals a handler causes are drawn once, with the handler's command"가 핸들러의 쓰기가 낸 신호까지 한 번에
  그려지는 것을 잰다.

## 74. 초상화 줄 버튼의 툴팁이 떠 있는 동안 상태가 바뀌어도 다시 그려지지 않는다

**지금:** `DebindPortraitMixin:OnEnter`(`DebindUI.lua:1945-1963`)만 툴팁을 그린다. `ToggleBindMode` → `UpdateBindModeButton`(`:5536-5545`)은 필드만
바꾸고, 그 뒤의 `UpdateButtons`(`:3989-4021`)도 초상화의 `OnEnter`를 다시 부르지 않는다. 행은 `GameTooltip:GetOwner() == self`면 다시 그린다
(`:1164-1166`). 지정 모드 토글 위에 커서를 둔 채 누르면 모드가 켜져도 툴팁은 "Bind Mode"와 `BIND_MODE_DESC`를 그대로 보인다. kit
`Menus.lua:75`는 필드(`TooltipTitle`)만 본다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** v2의 지정 모드 토글은 켜기만 하고(끄는 것은 덮개의 [Done]과 [Cancel]), 툴팁은 두 상태에서 같은 글
  (`BIND_MODE`, `BIND_MODE_DESC`)이다(`DebindUI/Frames/Window.lua`의 `OnLoad`). 그러니 누른 뒤 남은 툴팁도 맞는 말이다. 오버뷰 초상화 줄의
  나머지도 따라갔다. [+]와 도움말 초상화의 툴팁은 상태를 읽지 않는다. 상태에 따라 글이 달라지는 것은 정리 초상화 하나다(중복이 없으면
  `REMOVE_DUPLICATES_NONE` 줄). 그 수가 커서를 올려 둔 채 바뀌려면 창 밖의 쓰기가 있어야 한다. 정리 초상화의 질문은 Enter로 답할 수 없어
  (그 질문을 띄우는 블리자드의 `GENERIC_CONFIRMATION`에 `enterClicksFirstButton`이 없다) 답하는 클릭이 커서를 초상화에서 떼어 놓기 때문이다. 키로 전문화를 바꾸는 것 같은 창 밖의 쓰기는 이
  항목이 적은 "누른 버튼의 툴팁"이 아니라서 결함으로 올리지 않았다.

## 75. 도움말 창이 메인 창의 초상화 두 개에 켜짐을 직접 넣는다

**지금:** `SetHelpButtonsLit`(`DebindMessageFrame.lua:80-87`)이 `DebindFrame.OverviewPanel.PortraitRow.HelpPortrait`와
`DebindFrame.SwitchesPanel.PortraitRow.HelpPortrait`의 `SetSelectedState`를 부르고, 도움말 창의 `OnShow`(`:89-91`)와 `OnHide`(`:111`)가 이를
쓴다. 31과 같은 꼴(창 밖의 화면이 창에 자기 상태를 밀어 넣음)인데 31은 `SpellPicker.lua`와 `SettingsTab.lua` 둘만 든다.

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **스킵(2026-10-27, `ui-v2-f4`).** 가리키는 v1 코드는 이 브랜치에 없다. v2에 같은 결함이 있는지는 따라가지 않았다("34~60을 찾은 곳" 아래).
- **v2에는 없다. 닫는다(2026-10-27, `ui-v2-b5`).** 두 도움말 초상화(오버뷰와 스위치 탭)의 켜짐은 창의 `Apply`가 모델의 `help.topic`으로 그린다
  (`DebindUI/Frames/Window.lua`). 도움말 창(`Frames/Help.lua`)은 창의 프레임을 부르지 않는다. spec `listbinder_spec`의 "the help portrait toggles
  the first help page and is drawn pressed while the help window is up"이 오버뷰 쪽을 잰다(31 아래도 보라).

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

**`DebindStorage/Import.lua`의 줄 말고는 v2가 들어오면 없어진다**(`0099fa0`).

- **처리함(2026-10-27, `ui-v2-f4`).** `CreateEntry` 머리 주석의 "선택을 넘기는 호출자는 키 묶음 단축이다"는 거짓이었다. 나머지 줄이 가리키는
  v1 파일은 이 브랜치에 없다.
  - 처음에는 그 문장만 지웠다. 그때 "`CreateEntry`를 부르는 곳은 `Debind/UI.lua`와 `export_spec`뿐"이라 적었는데, grep 출력을 잘라 읽어
    `storagetab_spec`이 선택을 넘기는 것을 놓쳤다.
  - 리뷰(`/code-review high bdb1f02b...HEAD`)가 짚은 대로, 그 문장이 그 인자를 남겨 둘 마지막 근거였다. 게임 코드에서 선택을 넘기는 곳은 없다.
    `BuildExportPayload`를 부르는 곳도 `CreateEntry` 하나다. v2에 "고른 것만 내보내기" 계획이 있는지 `devdocs/working/`과 `.zzz/ui-v2/`에서
    찾았고 없었다. 그래서 인자를 걷었다.
    - `CreateEntry()`와 `BuildExportPayload()`가 이제 인자를 받지 않는다. `Debind/UI.lua`는 `CreateEntry()`를 부른다. 두 머리 주석에서 선택을
      말하던 문단을 걷었다.
    - 선택을 받는 `BuildAccountPayload`의 주석은 "`selection`은 저쪽과 같다"로 `BuildExportPayload`를 가리켰으므로, 뜻을 그 자리에 적었다.
      배지를 단 액션은 체크돼 있어도 나가지 않는다는 문단도 이쪽으로 옮겼다(`ForEachAccountAction`이 체크를 읽기 전에 `IsExportable`을 묻는다).
    - spec: `export_spec`의 "선택한 액션만 나간다"는 걷힌 갈래만 쟀으므로 지웠다. 살아 있는 선택(`BuildAccountPayload`)은 `liveview_spec`이 잰다.
      "골라도 배지 달린 것은 안 나간다"는 `BuildAccountPayload`로 옮겨 "a badged action does not go out of the account even when it is ticked"가
      되었고, `ForEachAccountAction`의 `IsExportable` 검사를 뺀 사본에서 빨갰다. `storagetab_spec`의 "an entry of one class is painted by it, ..."는
      선택 대신 항목을 만든 뒤 `RemoveEntryActions`로 직업 레이어의 둘을 지워, 일반 레이어만 든 항목을 만든다.
    - `showing-live-bindings-in-storage.md` 3절 표의 "`BuildExportPayload`가 이미 그렇게 한다"를 지웠다.
    - 둘째 리뷰가 짚은 것: 옮긴 케이스는 "0개가 나간다"만 보아서, 고른 것을 통째로 내보내지 않는 사본에서도 초록이었다. 배지 없는 액션을 함께
      골라 그것 하나만 나가는지 보게 했다. 고른 것을 내보내지 않는 사본에서 "actions out: 0", 배지 검사를 뺀 사본에서 "actions out: 2"로 빨갰다.

## 79. 아무도 부르거나 읽지 않는 이름

**지금:** `DebindUI.GetSelectedTab`/`GetSelectedSideTab`(`DebindUI.lua:6966-6972`)을 부르는 곳이 없다(`Debind/`, `!!DebindBench/` grep에서 정의
줄뿐). `UNIT_INFO`의 `unitexists = false`(`ActionDisplay.lua:206`, `:265`, `:285`)를 읽는 곳이 없다(`Debind/` grep에서 이 세 줄뿐).

**v2가 들어오면 없어진다.** 이 코드는 `worktree-ui-v2`에서 v1 창과 함께 걷혔다(`0099fa0`).

- **이 브랜치에서 닫는다(2026-10-27, `ui-v2-f4`).** 두 이름(`GetSelectedTab`/`GetSelectedSideTab`, `UNIT_INFO`의 `unitexists`)은 v1 파일과 함께
  없어졌다. 아무도 부르지 않는 이름이 남았다는 결함이라, 이름이 없어진 것으로 끝났다.

## 81. ASCII 검사가 규칙이 묻는 것을 재지 않는다

**지금:** CLAUDE.md의 규칙은 ".md가 아닌 파일에 어떤 변경도 비ASCII 문자를 더하지 않는다"이다. `tools/check-ascii.js`는 이미 깨끗해진 경로
목록(`COVERED`) 안의 파일만 본다. 그래서 그 밖의 새 파일과, 기존 파일에서 고쳐 쓴 줄은 걸리지 않는다. 실제로 걸리지 않고 들어간 것이
있다. `0099fa0`이 새로 만든 `tests/names_spec.lua:47`, 그리고 고쳐 쓰고도 `§`를 남긴 `Debind/Constants.lua:989`와
`Debind/Profile.lua:1267`이다. 지금 비ASCII가 든 줄을 파일마다 기록해 두고, 기록에 없는 비ASCII 줄이 나오면 실패시키는 래칫으로 바꾸면
규칙이 묻는 것을 그대로 잰다. `git diff`의 추가 줄만 보는 길은 기준에 따라 놓친다(예: `main`에서 바로 돌리면 비교할 변경이 없다).
첫 조각의 리뷰에서 나왔고, 여기 올리기로 했다(소유자, 2026-10-16). 위의 세 줄은 아직 그대로다.

- **세 줄은 처리함, 래칫은 스킵(2026-10-27, `ui-v2-f4`).**
  - 세 줄: 지금 자리는 `Debind/Constants.lua:1039`, `Debind/Profile.lua:1536`, `tests/names_spec.lua:47`이다(`git show 0099fa0`에서 `§`를 더한
    줄을 찾아 확인했다). 셋 다 `§`를 `section`으로 바꿨다. 주석의 나머지는 원래 ASCII였다. `names_spec.lua`는 이제 비ASCII가 없다.
  - **래칫은 스킵.** 기록할 것이 지금 `.md`, 번역, 라이브러리, 골든을 빼고도 파일 약 110개에 비ASCII 줄 약 5천이다. 정할 것이 셋 있고 어느 쪽이든
    모든 세션의 작업 흐름에 닿는다.
    - 무엇을 기록하나: 줄의 글 그대로(한 줄을 고쳐도 잡히지만 기록이 5천 줄짜리 한국어 파일이 된다), 아니면 파일마다 줄 수(작은 ASCII 파일이지만
      한국어 줄을 고쳐 쓰고 한국어로 남겨도 수가 같아 잡히지 않는다).
    - 기록을 누가 어떻게 고치나: 골든처럼 다시 쓰는 명령을 두면 아무 줄이나 다시 기록할 수 있어 래칫이 풀린다. 줄이기만 하는 명령이면 한국어 주석을
      다른 파일로 옮기는 것도 막힌다.
    - 동시에 도는 작업 트리들이 한국어 주석을 영어로 고칠 때마다 같은 기록 파일을 고치게 되어 병합 충돌이 잦아진다.

## 83. 킷의 "Signals: a send goes on past a listener that raises"가 BugGrabber가 있으면 재지 못한다

**지금:** 이 케이스(`!!DebindBench/Kit/Cases/Signals.lua`, `33d2904`)는 `seterrorhandler`로 자기 처리기를 끼워 오류 처리기에 닿은 오류를
센다. `!BugGrabber`는 자기 처리기를 세운 뒤 `seterrorhandler`를 빈 함수로 바꾼다(`BugGrabber.lua:573-574`). 그래서 그 애드온이 있는
클라이언트에서는 케이스의 처리기가 들어가지 못하고, 오류는 BugGrabber로 가며, 셈은 0이다. 2026-10-16 retail(12.1.5 (70391))
실행에서 "the error handler was handed 0 of the 16 errors"로 실패했다. 그보다 앞의 검사(보내기가 호출자에게 오류를 넘기지 않고
돌아온다)는 통과했고, BugGrabber는 그 오류를 기록했다. 케이스가 `seterrorhandler`에 기대지 않고 재도록 바꿔야 한다. 여기 올리기로
했다(소유자, 2026-10-16).

- **스킵(2026-10-27, `ui-v2-f4`).** 대신 잴 통로가 BugGrabber 자신뿐이고, 그것을 쓸지는 정해야 한다.
  - `_retail_`의 `!BugGrabber/BugGrabber.lua`를 읽었다. 573~574행은 그대로다(`real_seterrorhandler(grabError)` 뒤 `function seterrorhandler() end`).
    지금 처리기는 `geterrorhandler()`로 얻을 수 있지만, 처리기를 갈아 끼울 길은 없다. 그러니 오류 처리기에 닿은 오류를 셀 곳은 그 처리기가
    남기는 것뿐이고, BugGrabber가 있으면 그것은 BugGrabber의 기록(`addon:GetDB()`, 같은 오류는 `counter`가 오른다)이다.
  - 그런데 BugGrabber는 초당 10개를 넘는 오류를 잡지 않고 멈춘다(`BUGGRABBER_ERRORS_PER_SEC_BEFORE_THROTTLE = 10`, `paused`). 케이스는 한
    번에 16번 보낸다. 레지스트리가 순서를 약속하지 않아 오류를 내는 쪽이 먼저 가는 보내기가 한 번은 있어야 하기 때문이다. 그래서 기록을 세려면
    보내기를 시간에 나눠야 한다.
  - 결정할 것: 킷 케이스가 BugGrabber의 API를 읽어도 되는가. 된다면 보내기를 몇 번, 어떤 간격으로 나눌지. 처리기가 바뀌지 않을 때 건너뛰는 길은
    소유자가 적은 "기대지 않고 재도록"에 맞지 않아 택하지 않았다.

## 90. 쓰기 뒤의 sanitize가 거부한 액션을 빼고 그 묶음을 다시 매기지 않는다

**지금:** `SanitizeWrittenActions`(`Debind/Profile.lua`)는 `SanitizeAction`이 거부한 액션을 `layer:Remove`로 빼기만 한다. 빠진 액션의 키
묶음은 다시 매겨지지 않아 `seq`에 빈칸이 남는다. 다른 모든 빼기(`DeleteFromLayers`, `MoveAction`, `ClearKey`)는 떠난 묶음을 다시
매긴다. 이 함수의 주석은 "번호 매기기는 쓰는 쪽의 것이다"라고 하지만, 쓰는 쪽은 sanitize가 무엇을 뺐는지 모른다. 2026-10-21
`ui-v2-73`의 전수 조사에서 찾았다.

- **결함이 아니라서 닫는다. 주석만 고쳤다(2026-10-27, `ui-v2-f4`).** 빈칸이 생길 길이 없다.
  - `SanitizeAction`이 테이블 액션을 거부하는 것은 `arrivalID`가 숫자가 아닐 때 하나뿐이다(`Fits`는 타입과 NaN만 본다).
  - 묶음은 `(key, arrivalID)`를 `==`로 가른다(`RenumberKeyGroup`). 그래서 뺀 액션의 묶음에 남은 액션은 모두 같은 깨진 값을 들고, 같은
    판정에 함께 빠진다. 불러올 때 들어온 것은 `SanitizeLoadedLayers`가, 쓰기로 들어온 것은 그 쓰기의 `SanitizeWrittenActions`가 뺀다. 빈칸이
    생길 수 있는 곳은 쓰는 쪽이 그 값을 주기 전에 액션이 있던 묶음뿐이고, 그것은 sanitize가 볼 수 없다. 주석이 "쓰는 쪽만 안다"고 한 것이
    그 뜻이었다.
  - 지금 `arrivalID`를 쓰는 곳은 숫자(`Migration.lua`의 1, `Import.lua`의 `NextArrivalID`)나 nil만 쓴다. 쓰는 쪽이 실수하면
    `tests/canonical.lua`가 `SanitizeWrittenActions`를 감싸 넘겨받은 액션의 모양을 spec에서 알린다.
  - 주석이 그 이유를 말하지 않아 이 항목이 생겼으므로, `SanitizeWrittenActions` 머리 주석을 위 이유가 보이게 고쳐 썼다. 동작은 바꾸지 않았다.
  - 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것: 고쳐 쓴 그 주석 블록의 첫 문단에 `§2-2`가 남아 있었다. 고쳐 쓰는 주석은 통째로
    ASCII로 쓴다는 규칙인데 블록 전체를 다시 읽지 않았다. `section 2-2`로 바꿨다. 이번 세션이 더한 줄 전체와, 고쳐 쓴 주석 블록마다 비ASCII를
    다시 찾았고 더 없다.

## 91. 로그인 때 옛 SavedVariables를 가져오면 ADDON_LOADED에 합쳐 둔 대기 액션이 사라질 수 있다

**지금(따라가 보지 않았다):** `InitDB`는 ADDON_LOADED에서 `MergePendingActions`로 이 캐릭터의 대기 액션을 레이어에 넣고 그 공유 칸을
비운다(`Debind/Profile.lua`의 `MergePendingActions`). 그 뒤 PLAYER_LOGIN의 옛 데이터 가져오기(`Debind/Events.lua`, `RunLegacyMigration`)에서
`Legacy.lua`의 `MergeLayers`가 `layers.account[class][spec]`과 `charLayers`의 목록을 통째로 갈아 끼우고, `LoadProfile`을 다시 돈다. 이
길은 `MergePendingActions`를 다시 부르지 않는다. 갈아 끼운 목록에 대기 액션이 들어 있었다면 그것은 레이어에서도 공유 칸에서도 없어진다.
2026-10-21 `ui-v2-73`의 전수 조사(에이전트)가 찾았다. 실제로 그런 순서가 생기는지, 가져오기가 대기 액션이 든 목록을 건드리는지는 아직
확인하지 않았다.

- **따라가 보았다. 스킵(2026-10-27, `ui-v2-f4`).** 이 브랜치의 DEBUG 빌드에서는 생긴다. 배포 빌드에는 창이 없어서 생기지 않는다.
  원인은 대기 액션 쪽이 아니라 창이다.
  - 가져오기는 실제로 목록을 갈아 끼운다. `MergeLayers`는 옛 파일에 있는 칸마다 `into[class][spec] = specTbl[spec]`로 바꾸고, `CopySpecTable`은
    옛 파일의 빈 테이블도 옮긴다. 그 칸에 있던 것은 대기 액션이든 아니든 모두 사라진다. `ImportAccount`는 계정 칸을(계정 몫을 처음 가져오는
    로그인에서 한 번), `ImportCharacter`는 이 캐릭터의 `charLayers`를 바꾼다.
  - 그 칸에 무엇이 있을 수 있나. 받은 것을 놓는 곳은 계정 칸이나 이 캐릭터의 칸뿐이다(`StoredActionsAt`의 `general`·`class`·`character`). 다른
    캐릭터의 `layers[guid]`에는 놓지 않는다. 대기 액션은 로그아웃 때 이 캐릭터의 불러온 레이어(계정 레이어 포함)에서 몫으로 옮겨진 것이다
    (`StowPendingActions`). 그러니 덮이는 것은 모두 질문이 열린 동안 어느 캐릭터가 창으로 만든 것이다. 계정 칸은 계정 몫을 가져오기 전이므로
    모든 캐릭터의 질문이 열려 있던 때이고, 캐릭터 칸은 그 캐릭터 자신의 질문이 열려 있던 때다.
  - `Legacy.lua` 머리 주석의 전제는 "질문이 열린 동안 바인딩은 만들어지지 않는다, 바인딩을 고치는 창은 그동안 닫혀 있다"이다. v2 창의 문
    (`Public.lua`의 `RequestWindow`)은 `IsLegacyPending`을 묻지 않는다. `IsLegacyPending`을 부르는 곳은 `RunLegacyMigration` 하나다. v1이 이 전제를 지키던
    옮기기 대화상자는 `0099fa0`에서 빠졌고, 대신할 것은 `listing-the-work-left-in-ui-v2.md` 1-2의 "옛 설정 옮기기 대화상자"(N1)다.
  - 스킵한 이유: 문에서 막기만 하면 동반 애드온이 없는 DEBUG 클라이언트는 창을 열 길이 없어지고, 무엇을 보여 줄지는 N1의 물음(Q1, Q4)이다.
    결정할 것: N1을 지을 때 질문이 열린 동안 창을 어떻게 막을지.

## 92. 킷이 로그인 때 저절로 돌면 Debind의 옛 데이터 가져오기가 실행 프로필 위에서 돌 수 있다

**지금(따라가 보지 않았다):** 킷의 자동 실행은 PLAYER_LOGIN에 걸려 있고(`!!DebindBench/Kit/Runner.lua`), `!!DebindBench`가 먼저 실리므로
Debind의 PLAYER_LOGIN 처리보다 먼저 돈다. 거기서 `SetIsolated(true)`가 프로필을 실행용으로 갈아 끼우면, 뒤이어 Debind의 옛 데이터 가져오기
(`Debind/Events.lua`)가 실행 프로필을 보고 가져올 것이 있다고 판단할 수 있다(`IsLegacyPending`이 그 프로필의 `legacyNeeded`와 `migrated`를
읽는다). 그 길은 꼬리로 끝나지 않는다. 개발 클라이언트에만 해당한다. 2026-10-21 `ui-v2-73`의 전수 조사(에이전트)가 찾았고 확실하지 않다고
했다.

- **처리함(2026-10-27, `ui-v2-f4`).** 생기는 길이었다.
  - 고치기 전: 킷의 `PLAYER_LOGIN` 처리기(`Runner.lua`의 `loader`)가 `StartRequestedRun` → `RunAll` → `Kit.SetIsolated(true)`를 그 자리에서
    불렀다. 그래서 `DebindPrivate.db`가 실행 프로필(`NewDetachedProfile`, `legacyNeeded` nil, `migrated` 빈 테이블)로 바뀐 채 Debind의
    `PLAYER_LOGIN`이 돌 수 있었다. 그러면 옛 설정 가져오기는 그 프로필을 보고 동반 애드온을 싣고, 옛 파일이 있으면 그것을 실행 프로필에 들인다.
    `ApplyOptions`도 실행 프로필의 옵션을 적용한다. 정작 사용자의 프로필은 그 로그인에서 가져오기를 건너뛴다.
  - 고친 것(처음): 로그인 처리기는 하던 일(Debind 받기, 끊긴 실행 보고)만 하고 `PLAYER_ENTERING_WORLD`를 등록했다. 요청된 실행은 그 첫
    `PLAYER_ENTERING_WORLD`에서 시작했다. 아래 둘째 리뷰가 이것도 순서를 짐작한 것임을 짚었다.
  - 둘째 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것: 킷의 `PLAYER_ENTERING_WORLD` 처리기도 Debind의 것(`AttachClickCastFrames`,
    `CollectOUFFrames`)보다 먼저 돈다. 지금 그 둘은 프로필을 읽지 않지만, 이벤트가 나눠지는 차례로 순서를 짐작한 것은 처음 결함과 같은 꼴이다.
    `PLAYER_LOGIN`만 따지고 Debind의 PEW 처리기를 읽지 않았다.
    - 이제 Debind가 직접 알린다. `Events.PLAYER_ENTERING_WORLD`의 끝에서 bench의 다리로 `Bench.Report("enteredWorld")`를 보낸다(DEBUG 빌드에만
      있는 `Debind/DebindBench.lua`가 `DebindPrivate.Bench`를 단다). Debind에서 이 이벤트를 듣는 것은 이 처리기 하나이고, 모든 `PLAYER_LOGIN`
      처리기 뒤에 오므로 그 끝이 Debind의 로그인 일이 모두 끝난 자리다. 킷은 로그인 처리기에서 `Bench.OnReport("enteredWorld", StartRequestedRun)`로
      받는다. 지역이 바뀔 때마다 오지만 `StartRequestedRun`은 요청이 걸려 있을 때만 시작한다.
    - Debind가 물러선 로그인에서는 그 이벤트를 등록하지 않으므로 알림이 오지 않는다. 그때 킷은 inert로 서서 이유를 말하고, 요청은 Debind가
      물러서지 않는 다음 로그인을 기다린다. 전에는 물러선 Debind 위에서도 실행이 돌 수 있었다.
    - spec: 앞의 케이스를 "a run asked for across a reload starts once Debind's login has run, its PLAYER_ENTERING_WORLD included"로 다시 썼다.
      이벤트마다 bench의 프레임에 먼저, 그다음 모두에게 보낸다. PEW로 시작하던 러너에서 "the run took the profile ahead of Debind's
      PLAYER_ENTERING_WORLD"로 빨갰다. "a Debind that stood down at login leaves the kit off, and a run asked for unstarted"를 더했고, inert
      갈래를 뺀 사본에서 "a run started over a Debind that stood down"으로 빨갰다.
  - spec: `kitisolation_spec`의 "a run asked for across a reload is not started by PLAYER_LOGIN, and is by the PLAYER_ENTERING_WORLD after it".
    bench의 프레임에만 두 이벤트를 차례로 보내고, 프로필이 언제 바뀌는지 잰다. 고치기 전 러너에서 "the run took the profile inside
    PLAYER_LOGIN"으로 빨갰다. 킷의 창이 헤드리스에서 지어지도록 `tests/wow_frames.lua`를 넓혔다. `BasicFrameTemplate`이 다는 `TitleText`, 그리고
    noop 목록에 `SetScrollChild`, `SetColorTexture`, `SetWordWrap`을 더했다. shipped 패스에는 킷이 서지 않으므로(DEBUG가 아니면 inert) 이
    케이스는 작업 트리 패스에서만 돈다.
  - 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것: `TitleText`를 `newFrame`으로 지어, 누구의 코드도 부르지 않은 `CreateFrame`이
    기록되고 이름 없는 프레임의 번호가 하나 밀렸으며 부모도 없었다. `newFrame`이 무엇을 기록하는지 읽지 않고 썼다. 이제 기록하지 않는 부분을
    `shell`로 떼어 `newFrame`이 그것을 부르고, 템플릿의 자식은 `shell`로 부모를 달아 짓는다. FontString과 Texture는 region이라 부모의
    `__children`(곧 `GetChildren`)에 넣지 않는다. 템플릿 창 하나와 이름 없는 프레임 하나를 지으면 기록이 둘, 번호는 `#2`인 것을 재 보았다
    (고치기 전에는 기록 셋, `#3`).
  - 같은 리뷰의 둘째 지적: 넓히며 더한 noop 셋이 모든 타입에 붙었다. 처음에는 파일의 기존 방식(타입을 가리지 않는 목록)을 따랐는데, 그 방식
    자체가 원인이라 소유자에게 두 길을 내고 원인 쪽으로 정해 받았다.
    - 셈의 메서드를 클라이언트의 상속대로 나눴다(`tests/wow_frames.lua`의 `WIDGET_METHODS`). 공통(ScriptRegion) 아래 Frame과 Region이 있고,
      그 아래 Button(→CheckButton), EditBox, ScrollFrame, Texture, FontString이 선다. 블리자드의 intrinsic `DropdownButton`과 `EventFrame`은 Button과
      Frame으로 잇는다. 테이블이 없는 타입은 `newFrame`에서 오류를 낸다. 타입 이름은 클라이언트처럼 대소문자를 가리지 않는다(블리자드의
      `CallbackRegistry.lua`가 `CreateFrame("FRAME")`을 쓴다). `GetObjectType`은 정식 이름을 답한다.
    - 어느 위젯에도 없는 `GetEffectiveAttribute`를 셈에서 걷었다. restricted handle의 메서드이고, 헤드리스에서는 `restricted.lua`의
      `handleMethods`가 맡는다. 걷은 주석의 사실(게임은 `useparent`를 따라 올라가고 헤드리스는 그러지 않는다)은 그 handle 위로 옮겼다.
    - 새 static 검사 `shell-methods`(`tools/check-shell-methods.js`): lua5.1로 셈을 실어 타입마다 닿는 메서드를 읽고, 그 타입의 API 문서
      (`Blizzard_APIDocumentationGenerated`의 `Simple*API`, mainline과 forever 둘 다)에 없으면 실패한다. `wow-reference`가 없으면 SKIP이다.
      `GetEffectiveAttribute`와 `SetColorTexture`를 Frame에 다시 단 사본에서, Frame과 그것을 잇는 다섯 타입에 대해 두 클라이언트 모두 실패했다.
    - 나누기 전에 잰 것: 타입에 없는 셈 메서드를 부르면 알리는 검사를 잠시 넣고 보통 패스 전체를 돌렸는데, 그런 호출은 하나도 없었다. 나눈 뒤
      두 패스 모두 수가 그대로다(3542, 3272). `judgment`와 `solver`는 돌리지 않았다. `judgment_spec`이 셈에서 부르는 것은 Button의 `SetAttribute`뿐이고,
      `solver_spec`은 프레임을 쓰지 않는다.
    - 이 검사가 보는 것은 `wow_frames.lua`의 셈뿐이다. spec이 손으로 세우는 대역(`tests/switchsettings_frame.lua`, `listbinder_spec`의
      `WindowShape` 등)은 여기 들지 않는다.
  - 둘째 리뷰(`/code-review high bdb1f02b...HEAD`, 위의 고침 뒤)를 받고 고친 것. 셈이 클라이언트와 다르게 답하던 자리라 셈 자신을 재는
    `tests/shell_spec.lua`를 새로 두었다(`format`, `toc` 옆).
    - region 판정이 정규화하기 전의 타입 이름을 비교해서, `"FONTSTRING"`처럼 쓰면 region이 부모의 `GetChildren`에 들었다. 대소문자를
      가리지 않게 고친 뒤 그 아래 줄을 다시 읽지 않았다. 이제 타입의 메서드 테이블이 Region 테이블을 잇는지로 판정한다(`widgetIsRegion`).
      spec "a region is never among its parent's children, in any spelling of its type"는 커밋된 셈에서 "children: 3"으로 빨갰다.
    - `HookScript`가 기존 처리기를 이어 붙이지 않고 바꿔 끼웠다(원래부터 그랬고, 이번에 메서드를 옮기며 클라이언트와 대 보지 않았다). 이제
      처리기가 있으면 그 뒤에 같은 인자로 hook을 부르는 사슬을 두고, 없으면 hook이 처리기가 된다. 기존 처리기 위에 hook을 건 뒤 클라이언트의
      `GetScript`가 사슬을 주는지 첫 처리기만 주는지는 재지 않았다. 셈은 사슬을 준다. spec들이 `GetScript(...)(...)`로 스크립트를 쏘기 때문이다.
      hook을 건 뒤 `GetScript`로 꺼내 쓰는 spec 둘(`period_spec`, `frames_spec`의 Clique 머리)은 hook 전에 처리기가 없던 프레임이라 그대로다.
      spec "a hook runs after the handler already there, with the same arguments"는 커밋된 셈에서 "ran: hook 7"로 빨갰다.
    - `CreateTexture`와 `CreateFontString`이 부모 없이 region을 만들어 `GetParent`가 nil을 답했다(원래부터). 이제 그 프레임을 부모로 단다.
      기록은 그대로 둔다. 템플릿의 자식과 달리 코드가 부른 호출이고, emit 골든에도 그런 기록이 13줄 있다(골든 넷은 움직이지 않았다).
      spec "a region a frame creates answers that frame as its parent, and is not among its children"는 커밋된 셈에서 "a region has no parent"로
      빨갰다.
    - `shell-methods` 검사의 끝 줄이 공통 테이블의 메서드를 타입마다 다시 세어 "349"라 했다. 이제 테이블마다 정의된 메서드를 한 번씩 센다
      (76, 셈을 따로 걸어 센 수와 같다). 판정은 그대로 타입마다 한다.

## 95. 액션 툴팁의 최소 폭이 다른 주인의 `GameTooltip`에 남을 수 있다

**지금:** `ActionTooltip.Show`(`DebindUI/Frames/ActionTooltip.lua`)는 `GameTooltip`에 최소 폭 140을 강제로 걸고, `ActionTooltip.Hide`가
되돌린다. 클라이언트의 `GameTooltip_OnHide`(`Blizzard_GameTooltip/Mainline/GameTooltip.lua`)는 최소 폭을 되돌리지 않는다. 행의
`OnLeave`(`DebindUI/Frames/Templates.lua`)는 그 행이 툴팁의 주인일 때만 `Hide`한다. 그래서 커서가 행 위에 있는 동안 다른 주인이
`GameTooltip`을 가져가면 우리 폭이 그 툴팁에 남고, 우리 행이 다음에 툴팁을 띄웠다 내릴 때까지 그 뒤의 모든 툴팁에도 남는다. 주인을 묻지
않던 때는 반대로 남의 툴팁을 숨겼다(슬라이스 4 리뷰의 F9). 지금 쪽이 덜 해롭다.

다른 주인이 가져가지 않아도 남을 수 있는 길이 하나 더 있다. 커서가 우리 행 위에 있는 채 창이 숨으면(ESC, 쓸어 내림) 행도 숨는다.
클라이언트가 숨은 주인의 툴팁을 행의 `OnLeave`보다 먼저 내리거나 숨는 행에 `OnLeave`를 내지 않으면, `IsOwned(self)`가 거짓이라
`ActionTooltip.Hide`가 돌지 않고 폭 140(`MINIMUM_WIDTH`)이 남는다. 클라이언트가 숨는 프레임에 `OnLeave`를 내는지, 주인이 숨을 때 툴팁을
내리는지, 그 차례는 재 본 적이 없다. v1의 보관함 패널은 `OnHide`에서 주인을 묻지 않고 폭을 되돌렸으므로 그 패널에서는 이 길이 막혀
있었다(76). 아래 두 길 중 둘째는 이 길도 막는다. 저장소 탭 조각 9 리뷰 지적 1에서 나왔다(`ui-v2-10`, 2026-10-26).

원인은 `OnLeave`의 검사가 아니라 여럿이 같이 쓰는 프레임에 오래 남는 속성을 거는 것이다. 길은 둘이고 고르는 것은 소유자다.

- DebindUI가 제 툴팁 프레임을 쓴다.
- `GameTooltip`의 주인이 바뀌거나 숨을 때 폭을 되돌린다.

2026-10-22 `ui-v2-2c`가 슬라이스 4를 승인하며 찾았다.

- **스킵(2026-10-27, `ui-v2-f4`).** 적힌 대로 두 길 중 고르는 것은 소유자다. 코드는 그대로다(`ActionTooltip.lua`의 `MINIMUM_WIDTH = 140`,
  `Show`에서 `SetMinimumWidth(MINIMUM_WIDTH, true)`, `Hide`에서 0으로 되돌림).

## 96. sanitize가 `units.player` 행을 메뉴가 만드는 모양으로 다루지 못한다

**지금:** `SanitizeUnitRow`(`Debind/Sanitize.lua`)는 어느 유닛의 행인지 보지 않아 `player` 행도 다른 유닛과 같은 규칙으로 거른다. 메뉴는
`player`에 `{ exists = true, dead = <boolean> }`만 쓰고(`WritePlayerLife`, `DebindUI/Frames/Menus/ActionMenuTree.lua`), `dead`를 비웠을 때
기억할 축이 남지 않으면 행을 지운다. 아래 모양은 메뉴가 만들 수 없는데 sanitize를 그대로 지나 저장에 남는다.

- `reaction`, `group`, `role`, `frameTypes`가 든 행. 타입이 맞아서 `Fits`가 남긴다.
- `exists = false`. `UnitConditionForBinding`이 [없을 때]로 읽는다. 플레이어는 늘 있으니 그 바인딩은 서지 못하고, 메뉴는 그 행을 "정하지
  않음"으로 그린다.
- `dead` 없이 `exists = true`만 든 행. 메뉴라면 지웠을 것이다.
- `disabled = true`에 `dead`가 남은 행.

`tests/sanitize_spec.lua:303`은 메뉴가 만드는 모양 하나만 든다.

원인은 `player`의 `dead`가 `conditions.units`의 행으로 저장되어 `player`가 다른 유닛과 같은 필드 목록(`UNIT_CONDITION_FIELDS`)을 받는다는
것이다. 2026-10-22 소유자와 `units.player`의 저장 모양을 짚다가 찾았다.

**같은 원인의 둘째: `pet` 행의 `reaction`과 `group`.** 메뉴는 펫에게 반응과 그룹 축을 묻지 않는다(답이 하나뿐인 물음이라는 화면의
판단, `ActionMenuTree.lua`의 `AXES_LEFT_OUT`). 그런데 `SanitizeUnitRow`는 이 행도 어느 유닛의 것인지 보지 않아, 가져온 프로필이나 손으로 고친
프로필의 `pet = { exists = true, reaction = <적대> }` 또는 `group = <값>`을 그대로 남긴다. 메뉴에는 그 축의 줄이 없어서 읽는 사람은
필터가 걸린 것을 볼 수 없고 지울 수도 없다. 코어가 펫 행을 따로 다루는 곳은 `Conditions/Units.lua`와 `ActionBindings.lua`에서 찾지 못했다.
그래서 저장된 값이 바인딩을 좁히는 것으로 읽히지만, 게임에서 돌려 본 것은 아니다. v1도 같은 줄을 뺐으므로 같은 구멍이 있었다.

길은 둘이고 고르는 것은 소유자다.

- sanitize가 `pet` 행의 `reaction`과 `group`을 지운다. 읽는 쪽이 필요로 하는 규칙을 코어에 두는 설계 1절 7의 기준과 93의 방식을 따르고,
  `AXES_LEFT_OUT`의 펫 칸이 메뉴에서 코어로 옮겨 간다. 이쪽이 원인 쪽이다.
- 메뉴가 그 축에 값이 저장된 펫 행에는 줄을 보여 준다. 읽는 쪽에 구멍이 남고, 메뉴가 지울 길만 얻는다.

2026-10-22 `ui-v2-c3`가 Units 묶음(슬라이스 7의 2b)의 리뷰에서 찾았다.

- **스킵(2026-10-27, `ui-v2-f4`).** 적힌 대로 고르는 것은 소유자다. 둘째(펫 행)의 원인 쪽 길도 저장 데이터의 규칙을 바꾸는 일이다. 코드는 그대로다
  (`SanitizeUnitRow`가 유닛을 보지 않고, 메뉴의 `AXES_LEFT_OUT = { pet = { reaction = true, group = true } }`).

## 97. 킷의 `Packs.lua`에서 EllesmereUI 케이스 둘이 더는 받지 않는 라벨을 `CheckNamedFrames`에 넘긴다

**지금:** `CheckNamedFrames(entries)`(`!!DebindBench/Kit/Cases/Packs.lua:93`)는 인자를 하나 받는다. 호출 둘이 아직 라벨을 앞에 붙여 넘긴다:
`:259`(`"EUI unit frames", {...}`)와 `:295`(`"EUI standalone group frames", entries`). 그러면 `entries`가 문자열이 되고 `entries[i][1]`에서
raise하므로, EllesmereUI가 있는 보드에서는 두 케이스 모두 오류로 끝나 통과할 수 없다. 인자는 e6a0025에서 바뀌었고 이 두 호출이 따라 고쳐지지
않았다. HealBot의 호출(`:472`)은 이미 맞다. 2026-10-21 어느 킷 케이스를 헤드리스로 옮길 수 있는지 훑다가 찾았다.

- **처리함.** 57과 같은 결함이라 57 아래에 적은 한 번의 변경으로 닫았다.

## 99. 린트가 클라이언트에 없는 대문자 전역을 못 잡는다

**지금:** `.luacheckrc`의 `ignore`에 `"1/[A-Z][A-Z][A-Z0-9_]+"`(세 글자 이상 대문자 이름은 모든 1xx 경고 무시, "WoW 상수 관례")가 있다. 그래서 정의가 없는 대문자 전역을 읽어도 W113이 안 난다. 2026-10-23 DebindUI의 `Frames/EditMacro.lua`가 `MACRO_CHAR_LIMIT`과 `MACRO_NAME_CHAR_LIMIT`(클라이언트에 없고 v1이 파일 지역으로 정의하던 값)를 전역처럼 읽었고, `lint`는 지나갔으며 게임에서 `SetMaxLetters(nil)`로 터졌다(`ui-v2-29`, 소유자가 로그를 가져왔다). `.luacheckrc`의 `MAX_ACCOUNT_MACROS` 주석이 같은 종류의 일을 이미 적어 두었다. 대문자 이름의 오타나 없는 상수는 헤드리스 spec도 못 본다(프레임 파일은 spec이 싣지 않는다). 무엇으로 막을지는 정하지 않았다.

- **처리함(2026-10-27, `ui-v2-f4`).** 무시 규칙을 걷고, 그것이 가리던 이름을 하나씩 적었다. `.luacheckrc`가 이미 대문자 상수를 이름으로 적던
  방식(`MAX_PARTY_MEMBERS`, `SLASH_CAST1`, 색 객체들)을 따랐다.
  - 걷고 돌리니 경고 114개, 이름 61개였다. 이름마다 `wow-reference`에서 찾았다. 48개는 `globalstrings/enUS.lua`의 문자열, 5개는 블리자드 Lua가
    정의하는 상수(`ITEM_QUALITY_COLORS`, `NUM_WORLD_RAID_MARKERS`, `SOUNDKIT`, `WORLD_RAID_MARKER_ORDER`, `WOW_PROJECT_ID`, mainline과 forever 둘
    다)다. 색 넷(`DISABLED_FONT_COLOR`, `INACTIVE_COLOR`, `NORMAL_FONT_COLOR`, `ORANGE_FONT_COLOR`)은 클라이언트의 색 테이블이
    만든다(`Color.lua`의 `C_UIColor.GetColors`). 그 목록은 소스에 없어서, `INACTIVE_COLOR`만은 블리자드 Lua에서도 쓰는 곳을 찾지 못했다.
    `SLASH_DEBIND1~3`은 우리가 쓰는 전역이다.
  - 찾지 못한 하나: `!!DebindBench/Features/DefaultBindings.lua`의 `DEFAULT_BINDINGS`. 두 클라이언트의 Lua 어디에도 없다. 문서에 있는 같은 값
    `Enum.BindingSet.Default`(0, 블리자드도 `Blizzard_Keybindings.lua`에서 `LoadBindings(Enum.BindingSet.Default)`로 부른다)로 바꿨다.
  - 이름은 쓰는 곳을 따라 놓았다. 코어와 DebindUI가 읽는 것은 맨 위 목록(전역 문자열은 새 묶음, 상수와 색은 있던 묶음), `WOW_PROJECT_ID`는
    카멜롯 프로브 칸이다.
  - 잡는 것을 본 것: `MACRO_CHAR_LIMIT`를 읽는 파일 하나를 예전 설정으로 돌리면 통과하고, 지금 설정으로 돌리면 W113으로 실패한다.
  - 알아 둘 것: 앞으로 클라이언트의 전역 문자열을 새로 쓰면 lint가 그 이름을 `.luacheckrc`에 적으라고 실패한다. 적기 전에 그 이름이
    `wow-reference`에 있는지 보는 것이 이 항목이 막으려던 확인이다.
  - 둘째 리뷰(`/code-review high bdb1f02b...HEAD`)를 받고 고친 것: 맨 위 목록이 `read_globals`가 아니라 쓰기도 되는 `globals`였다. 그래서
    `local`을 빠뜨린 `NAME = ...`가 클라이언트의 문자열을 덮어써도 통과했다. 이름을 적으며 그 목록이 무엇을 허락하는지 확인하지 않았다. 원인은
    읽는 이름과 쓰는 이름이 한 목록에 있던 것이라 갈랐다.
    - 맨 위 목록은 `read_globals`다. 우리 이름도 포함해 어디서나 읽기만 된다.
    - 쓰는 곳에만 쓰기를 준다. 목록을 통째로 읽기 전용으로 바꾸고 lint가 알린 쓰기(W121, W122)를 그대로 옮겼다. `Debind/Public.lua`는
      `DebindPublic`, 애드온 칸 함수 셋, `SLASH_DEBIND1~3`, `SlashCmdList.DEBIND`를 쓴다. `DebindUI/Frames`는 mixin 36개(Lua에서 그 밖에서 읽는
      곳이 없어 맨 위에서 이 칸으로 옮겼다)와 `StaticPopupDialogs`의 세 필드를 쓴다. `!!DebindBench/Core`는 `SlashCmdList.DEBBENCH`를 쓴다.
      `!!DebindBench/Kit`은 `DebindUIWindow`와 `PlayerFrame.debindTestLeaveAlone`을 쓴다.
    - 클라이언트 테이블은 전역 자체는 읽기 전용으로 두고, 쓰는 필드만 `fields = { X = { read_only = false } }`로 연다(`other_fields = true`라
      읽기는 그대로 된다). 이렇게 하면 그 필드 쓰기만 통과하고, 다른 필드 쓰기와 전역 자체를 덮어쓰기는 걸린다. 맨 위 정의와 칸별 정의가
      합쳐지는 것도 버려지는 설정으로 재 보았다.
    - 잡는 것을 본 것: `NAME = "x"`, `DebindPublic = {}`, `DebindUIWindowMixin = {}`, `SlashCmdList.DEBIND = nil`,
      `StaticPopupDialogs.DEBIND_KEY_CONFLICT = nil`, `CreateFrame = nil`을 든 파일 하나를, 예전 설정은 경고 없이 통과시켰고 지금 설정은 여섯 줄
      모두 잡는다.

## 100. 매크로 창에 저장되지 않은 변경이 있다는 것이 보이지 않는다

**지금:** DebindUI의 매크로 창은 초안을 들고 [Save]만 쓴다. ESC, [Cancel], 선택 변경, 메인 창 닫기, 키 지정 창 열기는 초안을 말없이
버린다(소유자, 2026-10-23). 본문이나 이름·아이콘을 고친 채 다른 곳을 누르면 친 것이 사라지는데, 그 전에 그것이 아직 저장되지 않았다는
표시가 없다.

**소유자의 안(2026-10-23):** 초안이 창을 연 때의 값과 다른 동안 [Save] 버튼을 가리키는 도움말 팁(화살표 풍선)을 띄우고 "변경 내용은
아직 저장되지 않았습니다"라고 말한다. 고친 것이 없어지면(저장, 버림) 내린다. 상태는 새로 들 것이 없다: 매크로 창의 보기가 "고친 것이
있는가"를 계산해 내준다. 걸리는 것: 블리자드 `HelpTip:Show`는 게임 전체가 같이 쓰는 프레임 풀에서 꺼내므로 부르면 오염이 남는다(v1
`Help/HelpTip.lua` 머리 주석). v2에는 우리 도움말 팁 부품이 아직 없어 새로 지어야 한다. 그림은 블리자드 것을 쓰고 코드는 우리 것이다.
v1의 팁은 닫으면 프로필에 기억하는 안내였지만 이것은 상태 표시라 닫기와 기억이 없다. 문구는 새 로케일 키가 필요해 보인다(클라이언트의
비슷한 문자열은 모두 "닫으면 잃는다"는 경고다).

- **스킵(2026-10-27, `ui-v2-f4`).** 소유자의 안은 우리 도움말 팁 부품을 새로 짓는 것이다. 그 부품 위에 톱니 팁(P6)과 꼬리 알림(N3)도 설 것이라 다른
  일이 그 모양을 따른다. 새 로케일 문구도 정해야 한다(`listing-the-work-left-in-ui-v2.md` 4절에서도 같은 이유로 넘겼다). 화면으로 판단할 일이기도 하다.

## 101. 이름이 아직 오지 않은 아이템과 장난감이 카탈로그에서 빠진 채 다시 채워지지 않는다

**지금:** `DebindUI/Catalog/Items.lua`의 `BuildBagItems`는 `C_Item.GetItemNameByID`가 nil인 가방 아이템을 목록에 넣지 않고(`:37-38`),
`Catalog/Collections.lua`의 `BuildToys`는 `C_ToyBox.GetToyInfo`가 이름을 주지 않는 장난감을 뺀다(`:57-58`). 이름이 나중에 도착해도 그 탭을
다시 지으라는 신호가 없다. `Sources.EVENT_SOURCES`는 `BAG_UPDATE_DELAYED`(item)와 마운트·장난감 이벤트(collectible)만 듣고
`GET_ITEM_INFO_RECEIVED`와 `ITEM_DATA_LOAD_RESULT`는 듣지 않는다. 그래서 그 행은 다른 이유로 탭이 다시 지어질 때까지 없다. 이름 없는 항목을
빼는 것은 v1에서 온 결정이다(`CatalogSources.AddEntry`의 `?` 주석: 이름이 `?`인 행을 눌러 진짜 액션이 만들어지면 안 된다). 가방 속 아이템이
실제로 이름 없이 오는지, 장난감이 로그인 직후에 그런지는 재 본 적이 없다.

**막는 것:** 정보 도착 이벤트를 `EVENT_SOURCES`에 달면 그 이벤트는 아무 아이템에서나 울려, 장난감과 한 탭인 마운트 저널(수천 번의 클라이언트
호출)을 그때마다 다시 짓는다. 빠진 id만 요청하고 도착하면 한 번만 다시 짓는 길이 필요한데, 그만큼 실제로 빠지는지를 먼저 알아야 한다.

2026-10-24 `/code-review high 272a351`의 지적 3이다. 소유자가 이 파일에 넣으라고 했다(`ui-v2-ed`).

- **스킵(2026-10-27, `ui-v2-f4`).** 적힌 대로 실제로 빠지는지를 게임에서 먼저 재야 한다. 코드는 그대로다(`Items.lua`의 `GetItemNameByID`,
  `Collections.lua`의 `GetToyInfo`, `EVENT_SOURCES`에 도착 이벤트 없음).

## 102. 스위치 탭에서 액션으로 건너갈 때 검색이나 필터가 그 액션을 가리고 있으면 아무도 못 보는 선택이 남는다

**지금:** 스위치 탭의 Where Used 행을 누르면 `GoToAction`(`DebindUI/Model/Switches.lua`)이 패널을 오버뷰로 옮기고
(`Window.SelectPanel`), `Overview.SetLayer`로 층을 맞추고, `Overview.PickActions(model, { action }, "layerList")`로 그 액션을 선택에
넣고 보이라고 요청한다. 층 목록은 검색어와 필터로 좁혀진 채 지어지므로(`Narrowing.Of`, `Overview.LayerListView`) 그 액션이 좁혀서 빠진
행이면 목록에 행이 없다. `ListBinder`의 보이기 요청은 목록에 없는 행이면 아무 데도 스크롤하지 않고(`Binder:Apply`의 reveal 처리) 다시
묻지도 않는다. 선택에는 액션이 들어가는데 화면에는 그 행도 강조도 없다. v1의 `GoToAction`도 검색을 건드리지 않았는지는 따라가 본 적이
없다.

**두 갈래(고르지 않았다):** (1) 건너가기가 검색어와 필터를 비운다. 건너간 곳에 행이 반드시 보이지만, 읽던 검색이 사라진다. (2) 좁혀서
빠진 행이면 건너가기가 그 액션을 선택하지 않거나 요청을 거절한다. 읽던 검색은 남지만, 눌렀는데 층만 옮겨 가고 그 액션은 보이지 않는다.
어느 쪽이든 `PickActions`를 부르는 다른 길(메뉴가 만든 사본)도 같은 좁히기를 만나므로, 규칙을 `GoToAction`에 두는지 `PickActions`에
두는지도 같이 정해야 한다.

2026-10-25 스위치 탭 조각 5의 검토에서 나왔다(`ui-v2-9f`가 찾고 `ui-v2-f2`가 넣으라고 했다).

- **스킵(2026-10-27, `ui-v2-f4`).** 적힌 두 갈래 중 고르는 것과 규칙을 둘 자리는 소유자의 것이다(`listing-the-work-left-in-ui-v2.md` 3절도 그렇게
  적는다). 알아 둘 것: 번호가 겹친다. 머리말의 102는 `.zzz/ui-v2/defects-in-debindui.md`로 옮긴 다른 결함(카탈로그 보기가 `overview` 전체를
  구독함)이고, 이 102는 머리말의 열린 항목 목록에 없다. 이 항목도 열린 것으로 다뤄야 하는지, 번호를 새로 받아야 하는지는 이 파일을 쓴 세션이
  정하지 않았다. 열린 항목 목록은 건드리지 않았다.

## 104. 우리 코드가 고쳐 쓴 조건식이 `IsValidSwitchExpression`의 한도를 넘을 수 있다

**지금:** 조건식은 두 입구에서만 `IsValidSwitchExpression`을 거친다. 받은 문자열은 `SanitizePayload`, 설정 칸은 `CommitSwitchExpr`이다
(103을 닫은 변경). 그 뒤의 쓰기는 묻지 않는다(소유자: 입구에서 한 번). 그런데 우리 코드가 프로필의 조건식을 제자리에서 고쳐 쓰는 길
셋은 입구를 지나지 않고 글을 늘린다.
- `RenameSwitch`(`Debind/Profile.lua`의 `RenameInRow`)와 `MergeSwitch`가 모든 줄의 `row.expr`를 `RenameSwitchInMacroText`로 고쳐 쓴다.
  코어는 스위치 이름에 길이 한도를 두지 않고(`IsValidSwitchName`), 이름 바꾸기 칸은 31자다(`DebindUI/Frames/StaticPopups.lua`의
  `RENAME_SWITCH`). 그러니 `[$a]`를 여러 번 부르는 조건식은 `$a`를 31자 이름으로 바꾸면 부를 때마다 30자씩 늘어
  `MAX_SWITCH_EXPR_LETTERS`(100)를 넘을 수 있다.
- dbver 7 단계(`Debind/Migration.lua`의 `RenameUnitInRow`)가 프로필의 `@hover`를 `@unitframe`으로 고쳐 쓴다. 한 번에 4글자씩 늘어난다.
- 같은 단계가 payload에도 있다(`DebindStorage/Export.lua`의 `dbver <= 6` 갈래). 이것은 `BringPayloadForward` 안이라 뒤의 `SanitizePayload`가
  본다.

**그 결과:** 100자를 넘은 조건식이 프로필에 남으면, 설정 칸(`SetMaxLetters(MAX_SWITCH_EXPR_LETTERS)`)이 그 글을 받아 포커스가 빠질 때
저장한다. 입력칸은 `SetText`로 받은 글을 한도에서 자르므로(2026-10-26 킷으로 쟀다. `countInvisibleLetters`가
꺼진 칸은 `||`를 한 글자로, 3바이트 글자를 한 글자로 센다), 칸에 들어갔다 나오기만 해도 잘린 글이 저장된다. 그리고 이 프로필로 만든
문자열(`BuildSwitchCells`는 줄을 그대로 싣는다)을 받는 쪽 세정은 그 줄을 버린다. 103이 막으려던 "우리가 만든 문자열을 우리가 버린다"이다.
옛 문자열의 `@hover`가 늘어나 100자를 넘은 줄도 받을 때 버려진다.

사용자가 SavedVariables를 손으로 고쳐 생긴 조건식은 이 항목이 아니다(소유자: 손으로 고친 프로필은 애드온이 아예 멈추지 않게 하는 것
말고는 책임지지 않는다).

2026-10-26 저장소 Switches 탭 조각 1(`rebuilding-the-storage-switches-tab-row-by-row.md`)을 짓다가 조건식을 고쳐 쓰는 길을 찾다
나왔다(`ui-v2-b4`).

- **스킵(2026-10-27, `ui-v2-f4`).** 첫째 길의 원인은 105와 같아서 결정도 함께다(105 아래). 이름 바꾸기가 조건식을 얼마나 늘릴지는 이름의 길이
  한도가 코어에 생겨야 셀 수 있다. dbver 7 단계의 `@hover` → `@unitframe`(프로필 쪽)은 그 한도와 상관없이 남는다. 이미 지나간 단계라
  한도를 넘는 줄을 어떻게 할지(버릴지, 그대로 둘지)도 같이 정해야 한다.

## 105. 저장소 탭의 [Add to my bindings]가 없는 스위치 이름을 캐릭터 이름의 한도로 잘라 말한다

**지금:** 추가 뒤의 채팅 줄(`DebindUI/Model/StorageAdd.lua`의 `Say`, `IMPORT_COMMITTED_MISSING_SWITCHES`)이 없는 스위치 이름을
`Core.PlainText(name, Storage.IDENTITY_MAX_CHARS)`로 만든다. 그 한도 32는 캐릭터의 이름·realm·키의 것이다(`Model/Storage.lua`).
이름은 `UndefinedSwitchNames`가 `ForEachSwitchInAction`으로 모은다: 조건의 키, 스위치 켜고 끄기 액션의 값, 매크로텍스트 본문의 `[$...]`와
클릭한 스위치. 어느 것에도 길이 한도가 없다. 조건의 키는 `$`로 시작하기만 하면 세정이 남기고(`Constants.IsSwitchName`, `SanitizeConditions`),
본문의 이름은 `ParseMacroText`의 패턴(`IsValidSwitchName`, 길이 없음)이다. 만들기·이름 바꾸기 칸만 `$` 뒤로 31자라
(`Frames/StaticPopups.lua`), 거기서 만든 이름은 32자 안에 든다.
조건의 키가 남이 쓴 글이라 마크업을 담을 수 있으므로 `PlainText` 자체는 필요하다.

**그 결과:** 32자가 넘는 이름은 잘린 채 말해져, 그 이름으로는 Switches 탭에서 찾을 수도 만들 수도 없다.

2026-10-26 저장소 Switches 탭 조각 2의 리뷰가 짚었다(`ui-v2-79`). 잘라 쓰던 코드는 그 전부터 같았다.

- **104와 함께 스킵(2026-10-27, `ui-v2-f4`).** 둘 다 원인이 같다. 코어가 스위치 이름에 길이를 두지 않는다(`Constants.IsValidSwitchName`은 패턴만,
  `IsSwitchName`은 `$`만 본다). 그래서 길이를 아는 곳은 화면 칸 둘(`StaticPopups.lua`의 `maxLetters = 31`)과 이 줄의 `IDENTITY_MAX_CHARS`
  뿐이다. 그 31도 `StaticPopups.lua`의 주석대로 "써 보고 판단할 때까지 서 있는 화면의 선택"이다(화면에서 판단할 목록 13).
  - 이 줄에서 한도만 빼면 증상만 고친다. 받은 문자열의 이름은 얼마나 길든 채팅에 그대로 찍힌다.
  - 원인 쪽은 이름의 길이 한도를 코어에 하나 두고, 입구(`SanitizePayload`, 만들기·이름 바꾸기 칸)가 그것으로 거르는 것이다. 그러면 104의
    `RenameSwitch`가 늘리는 길이도 그 한도로 셀 수 있다. 결정할 것: 한도를 몇으로 할지(화면 판단 13과 함께), 한도를 넘는 이름이 이미 든 프로필과
    받은 문자열의 줄을 어떻게 할지(버릴지, 자를지).

## 106. payload가 테이블이 아닌 저장 항목이 있으면 저장소 탭의 항목 목록을 그리다 오류가 난다

**지금:** 저장소 탭의 왼쪽 목록은 `Debind/UI.lua`의 `GetStoreEntries`가 항목마다 `RecordOfEntry`로 지은 기록을 그린다. 그 함수는
`Store.DescribePayload(payload)`와 `Store.CountEntry(entry)`를 먼저 부르는데, 둘은 payload가 테이블이 아니면 빈 답을 낸다. 그다음 줄들은
묻지 않고 읽는다: `payload.fromAddon`(:234), `payload.characters`, `payload.name`·`description`·`created`, 그리고 `ClassOfPayload(payload)`가
부르는 `Store.ForEachPayloadLayer`의 `payload.layers`(`DebindStorage/Import.lua:111`). payload가 nil, 숫자, 불리언이면 :234에서 raise한다
(문자열이면 문자열의 메타테이블이 nil을 답해 지나간다).

**닿는 길:** `DebindStorageVars`를 손으로 고쳤거나, 항목이 문자열 대신 payload를 싣기 전의 개발 빌드가 남긴 항목이다. 출시된 빌드는 늘 테이블을
싣는다(`DebindStorage/Export.lua`의 `BringPayloadForward` 주석, `tests/entry_spec.lua`의 "페이로드가 없는 배치는 던지지 않고 거절한다" 주석).
`Vars()`의 세션 첫 올리기(`BringEntryForward`)는 올리지 못한 항목을 그대로 두고, `GetEntries`는 그것을 거르지 않는다.

**어긋나는 규칙:** `DebindStorage/Import.lua`의 `Vars` 위 주석은 "올리지 못한 항목은 그대로 두고, 그 줄은 그려지며 열면 까닭을 말한다
(`GetEntryPayload`)"고 적는다. `GetEntryPayload`는 그런 항목을 `BAD_PAYLOAD`로 거절한다. 줄을 그리는 쪽이 그 규칙을 따르지 않는다. 손으로 고친
데이터에 대한 소유자 규칙은 "애드온이 멈추지 않게 하는 것"이다(104 아래).

v1은 줄을 그리는 둘(`CountEntry`와 v1 `StorageUI.lua`의 `EntryClass`)이 이것을 막았다. 2026-10-27 `ui-v2-17`이 v1 이름을 가리키던 주석들을
고치다 찾았다(`Export.lua`, `Import.lua`, `entry_spec.lua`가 "줄을 그리는 둘이 막는다"고 적고 있었다).
