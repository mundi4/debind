# ui-v2에 남은 일

> 상태: **모음만 했다.** `.zzz/ui-v2/`의 문서(prompts 제외, legacy 포함)가 "남았다, 정할 것, 보류, 재지 않았다"고 적은 것을 한데 모았다. 순서와
> 묶음은 정하지 않았다. 항목이 끝나면 여기서 지운다.
> 쓴 세션: `ui-v2-85`(`80ec50`, 세션 ID `fe59cde2-049f-434e-8d9c-f4a153cca987`), 2026-10-26. 기준은 `worktree-ui-v2`의 `fcab2f4`.
> 문서 스무 개를 다섯 묶음으로 나눠 읽게 했고, 항목마다 grep이나 파일 하나로 끝낼 수 있으면 지금 코드에서 확인했다. **[확인]**은 그렇게
> 확인한 것이고, **[미확인]**은 확인하지 않은 것이다. 문서는 남았다고 적었으나 이미 끝난 것은 6절에 따로 모았다.
> 저장소 탭 계획(`bringing-the-storage-tab-over.md`)의 조각은 모두 끝났고, 그 계획이 남긴 것은 1~5절에 함께 넣었다.
> 2026-10-27 `ui-v2-17`(`918bbf`, 세션 ID `1637f1b4-180a-43cc-badf-b9948b4928f8`)이 `28d0be2b`에서 다시 맞춰, 끝난 항목을 지우고 낡은 문장을
> 고쳤다. 오버뷰 행 조각 3(키 목록 머리말과 행의 판정)은 같은 날 `d6c28b40`부터 `f80061b9`까지로 섰다(`prompts/42`, `ui-v2-fe`).

## 1. 아직 없는 기능

v2의 창은 DEBUG 빌드에서만 열린다(`Debind/Public.lua`의 `ToggleUI`). 그러므로 아래는 모두 배포 빌드에도 없는 것이다.

### 1-1. 설정 탭
- **설정 탭과 톱니 버튼, [Back]** (Z1~Z16, W9). Self/Focus Cast 키, Hover Cast 모드, Keys Given Back 셋, 역할 유닛에서 자신 빼기, Click Timing,
  Unit Frame Support, Switch 메시지, State Driver Interval 슬라이더, [Defaults], [Reload UI], 도움말로 가는 초록 줄. [확인] `Window.PANELS`에 없고
  관련 로케일 키가 DebindUI에서 쓰이지 않는다. 출처: `listing-what-the-ui-does-now.md` 3-Z, `fitting-the-ui-features-to-the-new-model.md` Z1~Z16.
  - 코어 쪽: 문에 옵션 setter가 없다. v1은 `Options`를 직접 썼고 필드 목록을 두 군데(`SettingsTab.lua`, `DebindStorage/Export.lua`의 `OPTION_FIELDS`)에
    두었다. `SetOption`(`giving-the-ui-copies-of-actions.md` 3-7)도 없다 [확인]. `IsReloadRequired`, `InstalledKnownPacks`는 `0099fa0`에서 코어에서
    빠졌고 Z11, Z15가 그것을 쓴다 [확인].
  - Z13(슬라이더): 끄는 중에 쓰지 않는 것, `Init`이 내는 `OnValueChanged`를 사용자 입력과 가르는 것. C-21, C-22는 재지 않았다.
  - 물음: 설정 탭이 열린 동안 가져오기(`payload.options`)가 옵션을 바꿀 수 있는가(`listing` 12절 물음 12).
  - **스킵.** 코어 입구를 새로 정해야 한다. 옵션을 쓰는 문(`SetOption`), 필드 목록을 둘 한 곳, `0099fa0`이 걷은 `IsReloadRequired`와
    `InstalledKnownPacks`를 되돌릴지가 거기 든다. 다른 조각이 그 위에 서므로 되돌리기 어렵다. 위의 물음 12도 열려 있다.
- **톱니를 가리키는 도움말 팁**(P6, `SETTINGS_TIP`). [확인] 쓰는 곳이 없다. `tipsSeen`은 `UIVars.lua`가 들고만 있다. 설정 탭 뒤.
  - **스킵.** 가리킬 톱니가 설정 탭과 함께 생긴다. 우리 도움말 팁 부품도 아직 없다(need-fixing 100이 적은 그 부품).

### 1-2. 로그인 때 뜨는 창
- **변경 기록 한 번 보이기**(H9). [확인] `ShowChangelogIfUnread`가 없고 `changelogSeen`·`CHANGELOG_VERSION`을 읽는 곳이 없다. `Model/Help.lua`
  주석만 그것을 말한다. "봤다"는 수를 창이 섰다고 확인한 뒤에 올려야 하는데 그걸 알릴 클라이언트 신호는 모른다(`fitting` H9, `fitting-digest.md` 5-2).
  - **스킵.** 창이 섰다는 것을 알릴 신호를 게임에서 먼저 재야 한다. 로그인 때 무엇을 어떤 차례로 띄울지(아래 N1·N2와 같은 로그인)도 함께 정할 일이다.
- **옛 설정 옮기기 대화상자**(N1, 세 답). [확인] `0099fa0`에서 빠졌고 대신할 것이 없다. `DeclineLegacyMigration` 등(`Legacy.lua`)에 UI 호출자가 없다.
  물음: "MISSING" 말고 다른 실패에서는 무엇을 하나, 변경 기록과 같은 로그인에 뜰 수 있나(`listing` 12절 Q1, Q4).
  - **스킵.** 결정할 것: Q1과 Q4. 옛 설정을 옮기는 일은 사용자 데이터를 덮을 수 있는 길이다.
- **옮기기 실패 [Keep]/[Reset]**(N2). [확인] `ToggleUI`와 `PLAYER_LOGIN`이 말없이 돌아선다. `HoldFailedMigration`, `WipeStoredProfile`에 UI
  호출자가 없다. 물음(Q8): 물러서는 길이 `PLAYER_ENTERING_WORLD`를 등록하기 전에 돌아서므로 그 이벤트에 띄우는 계획이 N2에는 안 될 수 있다.
  - **스킵.** 결정할 것: Q8, 그리고 배포 빌드가 무엇을 말할지. 실패한 마이그레이션 뒤 배포 빌드가 아무것도 말하지 않는 것은 `migration_spec`과
    `public_spec`의 DEFERRED 케이스 넷이 일부러 빨갛게 들고 있다. [Reset]은 저장된 프로필을 지운다.
- **꼬리 알림**(N3, `TAIL_NOTICE`): WoW Binding이나 Give Key Back 액션을 넣거나 바꾼 뒤의 "다시 보지 않기" 알림. [확인] 쓰는 곳이 없다.
  - **스킵.** "다시 보지 않기"를 어디에 저장할지(저장 데이터)와 무엇으로 띄울지(우리 도움말 팁 부품이 아직 없다)를 정해야 한다.

### 1-3. 오버뷰
- **받은 것 일괄 처리**: "N Pending Actions…" 버튼과 [Accept all]·[Reject all], [Accept all]이 묻는 키 겹침 질문(내 것/들어온 것/합치기/취소)
  (P7~P9). [확인] 관련 키가 쓰이지 않는다. 행·묶음 메뉴의 수락·거절은 있다. 저장소 탭의 [Add and accept](Y28, Y30)는 이것과 한 번에 다시 꺼낸다
  (`bringing-the-storage-tab-over.md` 3-7, 5절).
  - **스킵.** 결정할 것: [Accept all]이 키 겹침에서 고르는 답 넷의 뜻과 그 쓰기. 저장소 계획이 [Add and accept]와 한 번에 하기로 묶었다. 받은 것을
    한꺼번에 프로필에 쓰는 일이라 되돌리기 어렵다.
- **키 목록 행의 ↑/↓ 버튼(L6), 받은 행의 [Accept] 버튼(L7), "이 액션으로 가기" 툴팁 줄(L5)**. [확인] 순서 바꾸기와 받기는 메뉴에만 있고, 행의
  안내 줄은 고르기와 메뉴를 말한다. 일부러 뺀 것인지는 [미확인].
  - **스킵.** 결정할 것: 둘째와 셋째를 행에 둘지. 안내 줄은 아래 P13(그 액션으로 가기)이 서야 말할 것이 생긴다.
- **층 탭과 옆 탭의 개수**(O4). 소유자가 "검색과 필터 뒤로" 미뤘고 그 둘은 섰다. [확인] `LayerTabs.lua`에 개수가 없다.
  - **스킵.** 결정할 것: 검색과 필터가 걸린 동안 개수가 레이어의 전부를 세는지, 좁혀진 것을 세는지. 이 항목을 검색과 필터 뒤로 미룬 이유가 그 물음이다.
- **"N개 선택(이 층에 M개)" 줄**(O13, `BULK_SELECTED_COUNT`). [확인] 없다.
  - **스킵.** 결정할 것: 줄이 설 자리, 그리고 N이 집합을 세는지 목록에 든 것(`Overview.Picked`, R4)을 세는지.
- **이어진 강조**(O14): 키 목록 행에 올리면 층 목록의 같은 액션이 밝아진다. [확인] 없다.
  - **스킵.** 결정할 것: 커서가 올라간 행이 스토어를 지나는 상태가 될지, 프레임끼리의 일로 남을지. 지금 스토어에는 커서 상태가 하나도 없다.
- **끌어 놓기**(O12): 커서의 주문·매크로·아이템·탈것·플라이아웃을 목록·행·탭에 놓기, 쥐고 있는 동안 목록의 빛, 오른쪽 클릭으로 비우기. 소유자가
  "끌어 놓기 뒤로" 미뤘다. [확인] 매크로 창 말고 `OnReceiveDrag`가 없다. 빈 층 문구 `NO_ACTIONS_IN_THIS_LAYER`는 여전히 "여기로 끌어"라고 말한다.
  재지 않았다: `CURSOR_CHANGED`가 모든 변화에 오는가, 꺼진 탭이 `OnReceiveDrag`를 받는가.
  - **스킵.** 소유자가 미뤘다. 위의 두 클라이언트 동작을 게임에서 먼저 재야 한다.
- **왼쪽 열에서 그냥 누르면 그 액션으로 가기**(P13): v1은 층 탭을 바꾸고 고르고 보였다. [확인] `Overview.Press`는 접기·토글·범위만 한다.
  스위치 탭의 `GoToAction`만 그렇게 한다(`making-the-model-sound.md` 3-1).
  - **스킵.** 결정할 것: 키 목록의 그냥 누름이 v2의 탐색기식 누름(`Overview.Press`, 소유자가 정한 규칙) 위에서 층 탭까지 옮길지. 옮긴다면 CTRL·SHIFT
    누름이나 머리말 누름에서는 어떻게 할지. 아래 "다시 누름"의 보이기도 이것과 함께 정해야 한다.
- **혼자 골라진 행을 다시 누를 때의 보이기 요청**(`designing-the-action-menu-and-tooltip.md` 5절 9). [확인] 요청하지 않는다. 그 절의 다른 계기
  둘(키 바꾸기 뒤, 순서 바꾸기 뒤)은 `PickActions`로 키 목록에 보이기를 요청한다.
  - **스킵.** v1에서는 레이어 목록의 그 누름이 왼쪽 열(키 목록)을 그 행으로 스크롤했다(`SetSelectedAction`의
    `_revealAction`). v2에서 그 누름이 어느 목록에 보이기를 요청할지가 v1에서 그대로 오지 않는다. 키 목록 쪽의 누름은 v1에서 "그 액션으로 가기"
    (P13, 위 항목)였고 v2에는 아직 없으니, 두 목록의 누름이 무엇을 하는지는 P13과 함께 정해야 한다. 또 `itemlist_spec`의 "a plain click on the
    one row already picked commits nothing"은 그 누름이 상태를 아무것도 쓰지 않는다고 재는데, 보이기 요청은 `overview` 노드에 쓴다. 그 spec을
    선택 집합만 재는 것으로 좁힐지도 그때 함께 정할 일이다.
- **포커스 요청**(P3의 반, 창 열기 세대를 든 것). [확인] 모델에 필드가 없다(`making-the-model-sound.md`).
  - **스킵.** 포커스를 요청하는 곳이 아직 없다. 필드의 모양(세대를 어떻게 들지)은 처음 쓰는 기능과 함께 정할 일이다.
- **매크로텍스트 행의 아이콘을 본문에서 구하기**(T5, `defects-in-debindui.md` 80 앞쪽). [확인] 코어는 저장된 아이콘을 돌려주고 "그리는 쪽"이 구하라고
  하는데 아무도 하지 않아 물음표다. 먼저 잴 것: 애드온의 `CreateMacro`/`DeleteMacro`가 `UPDATE_MACROS`를 내는가(듣다가 돌 수 있다).
  - **스킵.** 적힌 대로 게임에서 먼저 재야 한다.

### 1-4. 도움말로 가는 길
- **(?) 도움말 판**(P5, X21, H11): 오버뷰와 스위치. [확인] `Window.xml`에 `HelpPlateButton`이 있고 `overview.helpPlateWanted`가 있으나 읽는 Lua가
  없다. 0.3초 날아가기와 판의 잰 사각형을 다뤄야 한다(`fitting`).
  - **스킵.** 판의 사각형은 게임 화면에서 재야 하고, 날아가기는 눈으로 보고 정할 것이다.
- **(i) 도움말 고리 넷**: 액션 메뉴 맨 아래 도움말 줄(M3, M31), 카탈로그 묶음 머리의 (i)(Q5), 매크로 창의 (i)(E1), 설정의 초록 줄(Z5). 지금은
  도움말 창의 목록과 쪽 안 고리로만 닿는다. [확인] `Frames/Menus`에 도움말 줄이 없고 `Catalog/Sources.lua`는 `helpPage`를 "아직 그리는 곳이 없다"고
  적는다. 매크로 창의 (i)는 "어디로 갈지 정하지 않아" 숨겨 두었다(`EditMacro.xml`) — 소유자 결정. 설정 줄은 1-1 뒤.
  - **스킵.** 결정할 것: 고리마다 어느 도움말 쪽으로 갈지. 매크로 창 것은 소유자가 정하지 않아 숨겨 두었고, 메뉴의 도움말 단추는 화면에서 판단할 목록의
    7번이다.

### 1-5. 저장소 탭에서 미룬 것(`bringing-the-storage-tab-over.md` 5절)
- 현재 계정 행의 키별 보기(보류, 2절 4): 계정 전체를 키로 묶는 순서에 뜻이 생기고 비용이 받아들여질 때.
- [Add and accept]와 키 겹침 질문: 1-3의 일괄 처리와 한 번에.
- BindPad 가져오기(`importing-bindpad-profiles.md`는 설계안뿐), 복원(`reshaping-stored-layers.md` 6-3, 보류), `0-ON-HOLD.md`의 셋, 중복 정리
  (`0-IDEAS.md`), 이 탭의 도움말 페이지.
- **스킵(1-5 전체).** 모두 소유자가 보류했거나 다른 일과 묶은 것이다. 열 계기는 각 문서가 적어 두었다.

### 1-6. 그 밖
- **애드온 칸 툴팁의 안내 줄**(W1의 남은 반): `0099fa0`이 걷었다. [확인] 남은 문자열 `COMPARTMENT_TOOLTIP_LEFT_CLICK`("Click to open Debind.
  The bindings overview is the left column.")을 쓰는 곳이 없다. `/deb overview`는 `57b584df`로 섰다.
  - **스킵.** 그 문장은 오버뷰가 창의 왼쪽 열이던 v1을 설명한다. v2의 창은 패널 탭으로 나뉘고 지난번에 연 패널로 열린다. 그대로 되살리면 틀린 말이 되고,
    고쳐 쓰는 것은 사용자에게 보이는 문구(번역 둘 포함)를 정하는 일이다. 결정할 것: 툴팁 줄을 다시 둘지, 둔다면 무엇을 말할지.
- **카탈로그의 자리와 필터 저장**(선택 19): "저장 변수 이름이 없어서"라던 이유는 사라졌다(`DebindUIVars2`, `GetUIVars`). [확인] `Catalog.lua`가
  `GetUIVars`를 부르지 않는다.
  - **스킵.** 저장 데이터(`DebindUIVars2`)에 무엇을 어떤 모양으로 둘지를 정해야 한다. 카탈로그가 처음 어떻게 열리는지는 화면에서 판단할 목록의 19번이다.
- **배열용 오브젝트 풀**(`designing-the-debindui-addon.md` 2절, "나중에"). [확인] 없다.
  - **스킵.** 잰 비용이 없다(5절의 "비용"). 무엇을 풀에 넣을지는 게임에서 잰 뒤에 정할 일이다.
- **macOS Command를 CTRL로**(prompts/10 노트). [확인] `ListBinder.lua`는 `IsControlKeyDown`만 읽는다.
  - **스킵.** `wow-reference`의 블리자드 코드에는 `IsMetaKeyDown`을 읽는 곳이 하나도 없다. 블리자드 목록도 여러 개 고르기에 CTRL만 읽는다.
    Mac 클라이언트에서 Command가 무엇으로 오는지(META인지)는 게임에서 재야 하고, 그 뒤에 따를지를 정한다.
- **메뉴가 열린 행 칠하기**: v1은 `SetClosedCallback`으로 했다. 게임에서 블리자드 메뉴가 행에 무엇을 남기는지 보고 다시 정한다(`designing-the-
  action-menu-and-tooltip.md` 6절 4). [확인] 메뉴 열림 상태가 없다.
  - **스킵.** 적힌 대로 게임에서 먼저 본다.

## 2. 배포 전에 할 일
- **디버그 채팅 탭 지우기**(README, "배포 전에 지운다", 소유자). [확인] `DebindUI/DebindUI.lua`가 아직 "Debind" 채팅 창을 열고 `.luacheckrc`에 그
  블록이 있다.
  - **스킵.** 소유자가 정한 때가 배포 전이다. 지금 지우면 그 탭을 쓰는 디버깅이 없어진다.
- **DebindUI 포장**: `.pkgmeta`의 `ignore`에서 `move-folders`로, `tools/check-pkgmeta.js`, `tools/lib/addons.js`, `tests/run.lua`의 싣기 목록,
  `ToggleUI`의 DEBUG 문(`designing-the-debindui-addon.md` 6절, README). [확인] 아직 `ignore`이고 `ToggleUI`가 DEBUG가 아니면 돌아선다.
  순서: 포장은 V2가 끝나면 한다. 브랜치는 그 전에 스쿼시해 `main`으로 옮기고 다듬기는 `main`에서 한다(소유자, 2026-10-27, 설계 1절).
  - **스킵.** 적힌 순서가 "V2가 끝나면"이다. 포장하면 배포 빌드에 창이 실린다.
- **생김새와 코어 입구 다듬기**(README: "V1을 대체할 때 다듬는다"). [미확인]
  - **스킵.** 소유자가 정한 때가 V1을 대체할 때다. 무엇을 다듬을지도 아직 적힌 것이 없다.
- **알고 남겨 둔 결함**(README "알고 남겨 둔 것", V2가 V1을 대체할 때):
  - 죽음·제어 상실·로딩 화면에 창이 다시 선다. [확인] `DebindUIWindowMixin:OnHide`가 ESC와 우리 닫기 말고는 다시 `Show()`한다.
  - `ToggleUI`: 파일 하나가 오류를 내도 `LoadAddOn`이 성공을 답하고, 들을 곳 없는 신호가 나가며 아무도 모른다. [확인] 그대로다.
    `LoadWithGlobal`(`Public.lua`)의 `xpcall`은 `LoadAddOn` 자체가 raise한 것만 받는다. README가 함께 적은 "DEBUG에서 테이블이 늘 `_G`에"는 더는
    해당하지 않는다: `_G`에 `DebindUIDoor`를 두는 곳은 그 함수 하나이고 싣는 동안만 둔다(`public_spec`의 `SeenByLoad`/`WithPreviousGlobals`).
  - **두 결함은 스킵.** 소유자가 V1을 대체할 때까지 두기로 했다(README "알고 남겨 둔 것"). 다시 서는 창은 "동작을 그대로 두라"는 말까지 적혀 있다.
- **main(v1) 쪽 두 가지를 need-fixing에 적기**: `Debind/DebindUI.lua:3059`의 `Menu.GetManager():HandleESC()`가 효과가 없는 것, v1 창도 죽음·제어
  상실·로딩에 다시 서는가. [확인] 어느 need-fixing에도 없다. (v1은 이 브랜치에 없다.)
  - **스킵.** v1의 결함이라 `main`의 `need-fixing.md`에 들어가야 한다. 이 워크트리에서 `main`에 쓰는 것은 다른 세션의 브랜치를 건드리는 일이다.
    결정할 것: `main`의 어느 세션이 적을지. 이 브랜치의 `need-fixing.md`에 적으면 v1을 걷은 브랜치에 v1 코드를 가리키는 항목이 하나 더 는다.

## 3. 소유자가 정할 것, 화면에서 볼 것
- **스킵(3절 전체).** 절의 이름대로 모두 소유자가 정하거나 화면에서 볼 것이다. 결정할 것은 항목마다 적혀 있다. 하나만 보탠다. 저장소 탭의 화면 목록은
  `prompts/41`의 세션이 소유자와 보는 중이라고 적혀 있어, 이 세션이 손대면 그 일과 겹친다.
- **저장소 탭의 화면에서 판단할 목록**(`bringing-the-storage-tab-over.md` 6절): `prompts/41`의 세션이 소유자와 보는 중이다.
- **저장소 탭의 용어**: `.zzz/storage-tab-action-wording.md`(탭이 내용물을 "actions"로 부르는 곳 조사, 조사 전)와
  `showing-live-bindings-in-storage.md` 6절의 남은 물음 둘("Add to my bindings"가 서는가, "Account"를 클라이언트의 "Warband"로 옮길까).
- **액션 메뉴의 화면에서 판단할 것**(`choices-to-judge-on-screen-in-the-action-menu.md` 1~19). 지금 코드로 [확인]한 것: 1(Target·Focus·Toggle
  Menu에 Off 줄 없음, 유닛 없는 것이 정말 아무것도 안 하는지도 잴 것), 2(Off가 없는데 툴팁이 "Off를 고르라"), 4(일부만 유닛을 받으면 Target이
  잠김, 10과 함께), 7(도움말 단추 없음), 13(New Switch 칸 31자), 15(복사 뒤 보이기가 가까운 가장자리까지만, 머리말 안 보임), 16("& Accept" 라벨과 폭),
  18(매크로 창 처음 배치, 소유자가 다시 그리기를 미룸), 19(카탈로그 처음 동작). 3, 5, 6, 8, 9, 10, 11, 12, 14, 17은 [미확인]. 17(매크로 창은
  [Save]로만 쓰고 나머지는 버린다)은 need-fixing 100(저장 안 된 변경 표시)에 매여 있고, v1의 [Revert]와 닫을 때 저장 대신 [Cancel]과 [Save]를 둔
  것도 거기서 판단한다.
- **잠긴 Run sooner/Run later의 이유 색**: v2 메뉴는 잠긴 줄의 이유를 모두 빨강으로 쓴다(`Frames/Menus/ActionMenu.lua`의 `blocked`). v1의 화살표는
  다툴 것이 없는 이유(`ALREADY_FIRST`, `ALREADY_LAST`, `SPEC`)를 회색으로, 나머지를 빨강으로 썼다(`IsRuleBlocked`). `ORDER_BLOCKED_SPEC` 위 주석이
  그 규칙을 적고 있었고, v2에 맞지 않아 2026-10-27에 그 문장을 뺐다. [확인]
- **오버뷰 행 조각 3의 화면에서 판단할 것**(`d6c28b40`~`f80061b9`, `ui-v2-fe`가 고른 처음 값):
  - 키 머리말의 경고 마크: 오른쪽 끝에서 8px, 행의 마크와 같은 15px. 머리말 글자는 마크에 자리를 내주지 않아, 아주 긴 키 이름이면 마크 밑으로 지난다.
  - 키 목록 행의 이유 낱말: 오른쪽 끝에서 6px, `GameFontHighlightSmall`, 사유는 회색(`INACTIVE_COLOR`), 문제는 주황. 폭은 글자만큼, 많아야 170이고,
    이름은 그 왼쪽 6px에서 끝난다. 그래서 낱말이 없는 행도 이름이 오른쪽 끝에서 12px 앞에서 끝난다(v1의 순서 행과 같은 앵커다).
  - 키 목록 행의 새 점: 18px, 아이콘 위 가운데(레이어 행의 것은 25px).
  - 키 없는 덩어리의 꺼 둔 행에 "Never runs"가 붙는다. 이웃이 덮는 액션은 이름을 그대로 두고 낱말만 붙는다.
- **메뉴 설계의 임시 결정 둘**(`designing-the-action-menu-and-tooltip.md` 3-2): 묶음 줄의 `(N)`을 잎에서만 셀지, 조건 묶음 순서를 v1의 실제 순서로
  둘지. [확인] 위 선택 목록에 옮겨지지 않았다.
- **창 열고 닫기의 화면에서 판단할 것**(`opening-and-closing-our-windows-and-static-popups.md` 9절): 키 지정 창이 모달인가, 이름·아이콘 보기에 저장
  안 된 변경이 있을 때 잠글지(W13), 카탈로그가 연 매크로 창이 선택 변경에 닫히는가, 매크로 창의 `SetParent`, 이름·아이콘 보기의 ESC, ESC 순서,
  키 지정·매크로 창이 열릴 때 카탈로그가 남는가, 카탈로그를 닫으면 그것이 연 매크로 창도 닫히는가. ESC 순서는 지금 코드가 있다. 나머지 [미확인].
- **스위치 탭의 화면에서 판단할 것**(`bringing-the-switches-tab-over.md` 6절): 지운 뒤 선택이 갈 곳, 패널을 바꿀 때 열린 창, 설정 칸을 고정 프레임으로,
  두 칸 사이 표시, 행 높이 28, 합치기 메뉴의 자리. [미확인]
- **need-fixing 102**(스위치 탭에서 건너갈 때 검색·필터가 그 액션을 가림): 두 길(좁히기를 비운다 / 건너가기를 거절한다)과 규칙을 `GoToAction`과
  `PickActions` 중 어디에 둘지. [확인] 그대로다.
- **조건 하나에 이름 둘**: 전문화 조건이 툴팁에서 "Specializations"(`CONDITION_SPECS`), 메뉴에서 "Classes/Specializations"(`CONDITION_SPEC`).
  [확인] (`listing` 12절)
- **변경 기록의 옛 단추 이름**: `changelog.md`가 "New Payload"라 부르는데 지금 라벨은 "New Snapshot". 기록으로 둘지 고칠지(`listing` Y11).
- **설계 2절을 "검토 중"에서 정한 것으로**(README "정하지 않은 것", `designing-the-debindui-addon.md` 2절 제목). 그 사이 많은 부분이 지어지거나
  고쳐졌다. 2026-10-20, 10-23의 고침을 `fitting` 조사와 다시 맞대 보지 않았다 [미확인].
- **화면 명세**(`specifying-the-ui-before-rebuilding-it.md` 2-3, 2-5): 판정마다의 답과 뺀 기능과의 충돌, 소유자가 확인한 화면 명세가 standing
  문서가 되는 것. 판정 표(`judging-the-ui-features.md`)는 칸이 모두 비어 있고, 소유자는 오버뷰 기능을 일단 모두 두고 지으며 정하기로 했다
  (README, 설계 1절). 이 길을 계속 갈지가 결정거리다.
- **모델 규칙 T8, T9**(`making-the-model-sound.md`, "정할 것 3"): 값 테이블을 통째로 바꾸고 제자리에서 고치지 않는 것을 무엇이 지키나, 명령 처리
  밖의 상태 쓰기를 DEBUG에서 잡나. [확인] `Model/State.lua`는 T8을 머리 주석으로만 말한다. "정한 것"에 3번 항목이 없다.
- **핸들러에서 시작하는 신호 사슬**(`running-the-store-once-a-frame.md` 2-1): 핸들러의 코어 호출이 낸 신호가 다시 코어를 부르는 사슬을 막을지. 그
  계기("핸들러가 처음 코어를 부를 때")는 이미 왔다. [확인] 막는 것도 결정 기록도 없다. 같은 핸들러 안에서 프로필을 쓰고 파생을 당기면 옛 값을 받는다는
  제약도 남아 있다.

## 4. 결함
- **`defects-in-debindui.md`**:
  - 80: 매크로텍스트 행이 늘 물음표(1-3), 키 없는 묶음이 이름순이 아님(`inputs.nameAndIcon`을 키 목록의 입력으로, 창 열 때 갱신하는 길을 정해야).
    [확인] 둘 다 그대로.
    - **스킵.** 아이콘은 1-3의 그 항목과 같다(게임에서 먼저 잰다). 이름순은 결함 문서가 적은 대로 길을 정해야 한다. 이름·아이콘을 키 목록의 입력으로 들일지,
      창을 열 때 무엇이 갱신할지는 스토어의 입력 규칙에 닿는다.
  - 84: 키 목록 짓기가 키 수 × 액션 수(소유자가 미룸). [확인] 그대로이고 `everyActionSource`가 `KeyGroups(nil)`를 한 번 더 짓는다.
    - **스킵.** 소유자가 미뤘다.
  - 102: 카탈로그 보기가 `overview` 노드 전체를 구독해 선택이 바뀔 때마다 다시 그린다. 먼저 잴 것. [확인] `Root.lua`의 `nodes = { "catalog", "overview" }`.
    - **스킵.** 결함 문서가 적은 대로, 좁히려면 저장소가 루트 노드보다 작은 구독을 받게 하거나 레이어만 든 파생 노드를 두어야 한다. 둘 다 스토어 규칙을
      바꾸는 일이고, 문서는 비용을 먼저 재고 정하자고 했다.
- **`devdocs/working/need-fixing.md`**: 열린 항목과 각 항목이 무엇을 기다리는지는 그 파일이 든다(머리말의 열린 목록, 항목마다의 스킵 줄). v1 코드에
  적힌 항목들은 2026-10-27에 `ui-v2-b5`와 `ui-v2-f4`가 v2에서 따라가 닫거나 까닭을 적었다. 여기에는 옮겨 적지 않는다.
- **`holding-the-once-a-frame-store-findings.md`의 보류와 지켜볼 것**: 계기가 오면 고친다. [확인] 대부분 그대로다.
  - 보류: DEBUG에서 `Dispatch`마다 `debugstack`, 세션 첫 `/deb`이 한 프레임 늦게 그려짐, 창이 닫혀도 틱이 돎, 킷의 클라이언트 재는 케이스가 주석
    처리됨(클라이언트 판이 바뀔 때만 도는 장치를 짓고 옮긴다), `Overview.Picked`가 `pairs`로 당김.
  - 지켜볼 것: 핸들러가 실패하면 스토어가 멈춤, 게임 메뉴 길로 닫힐 때 모델은 열림인데 창은 숨음(ESC 길은 고쳐짐), `closeAt == GetTime()` 비교,
    이름·아이콘 이벤트를 내용으로 거르지 않음, 물음표 매크로 아이콘이 조건에 따라 바뀔 수 있음, 이름으로 저장된 아이템은 캐시를 따라가지 않음,
    불러오기에 실패한 행을 다시 묻지 않음, 다른 창의 쓸어 내기가 두 목록을 다 다시 그림, 한 flush의 N번 쓰기가 `ForgetGone`을 N번, 층 목록을 그리면
    키 목록도 지음, 파생이 당길 때마다 입력 테이블을 묶음, 빈 집합의 `Clear`가 다 훑음, DEBUG가 그릴 때마다 목록을 세 번 더 지음, `Overview.Picked`가
    기억되지 않음, `window` 노드가 움직이면 목록을 다시 그림.
  - **스킵.** 모두 "계기가 오면 고친다"고 정해 둔 것이다. 이 세션에서 계기가 온 항목은 없었다.
- **DEBUG에서 그리기 → 사실 → 그리기 고리를 잡는 장치가 없다**(`running-the-store-once-a-frame.md` 2-9). [확인]
  - **스킵.** 스토어에 새 장치를 세우는 설계 일이다. 무엇을 고리로 칠지(몇 번, 어떤 사실)부터 정해야 한다. S2를 재는 장치도 같은 자리에 선다(아래).
- **spec이 없는 규칙들**(`making-the-model-sound.md`): S2(파생은 명령을 내지 않는다), 지은 값은 평범한 값. 같은 목록의 R4와 E6은
  `f82219b2`가 `itemlist_spec`에 세웠고, D2는 그 전부터 `itemlist_spec`에 있다.
  - **스킵.** 파생 함수에는 스토어가 건네지지 않고 `Model/`은 전역을 읽지 못하므로(`tools/check-model.js`), 파생이
    명령을 내는 길은 코어의 쓰기 함수를 불러 신호가 돌아오는 것 하나다. 그것을 잡으려면 파생이 도는 동안 들어오는 `Dispatch`를 잡는 장치가 있어야 하는데,
    그것은 아래 "DEBUG에서 그리기 → 사실 → 그리기 고리를 잡는 장치"와 같은 설계 일이다. 평범한 값도 `Derive.New`의 DEBUG 비교(`Difference`)가
    값으로 비교한다는 것 말고는 재는 자리가 없고, 재려면 무엇을 평범하지 않은 값으로 칠지부터 정해야 한다.

## 5. 게임에서 잴 것
헤드리스로는 닿지 않는다. 대부분 [미확인]이다.
- **스킵(5절 전체).** 모두 게임 클라이언트에서 재야 한다. 이 세션은 게임을 돌릴 수 없다.
- **ESC와 쓸어 내기**: 클라이언트의 다른 ESC 처리(`ToggleGameMenu`, `StaticPopup_EscapePressed`)와의 순서, 포커스가 있는 입력칸이 첫 ESC를 먹는가
  (매크로 창 코드가 그것에 기댄다), 메뉴가 열린 채 ESC, 쓸어 내기와 다시 보이기 사이에 한 프레임이 그려지는가, 쓸어 낼 때 `OnHide`의 `pairs` 순서.
  설계 4절의 1(블리자드 위젯이 든 상태, 누가 ESC를 먼저 받나)과 6(부모·자식의 OnShow 순서, 로그인 이벤트 시점).
- **키 지정 모드의 키가 올린 행에 닿기**(B3): 전투가 `SetPropagateKeyboardInput`을 거절하는가, 전투 중 `EnableKeyboard`·`EnableGamePadButton`,
  풀로 돌아가는 행의 `OnLeave`, 휠이 가는 곳, 키 지정 창에서 같은 프레임의 둘째 키가 새는가. 실제 키를 행에 보내는 킷 케이스는 없다.
- **한글 IME**: 조합 중 `OnTextChanged`, 조합 중 `SetText`/`ClearFocus`/포커스 이동. 저장소의 아무것도 잰 적 없다. `SetText`가
  `OnTextChanged`를 내는지는 CF-47과 코드 주석 둘이 엇갈린다. 저장소 탭 붙여넣기 칸과 스위치 설정 칸이 닿는다.
- **비용**: 게임에서 잰 시간이 하나도 없다(헤드리스 값만 있다). 오버뷰 짓기, 메뉴, 카탈로그, 공유 코드 만들기, 저장소 미리보기, 스위치 가져오기 짓기,
  입력이 얼마나 자주 바뀌나. 처음 창을 열 때 모든 액션의 사본을 만드는 비용(`giving-the-ui-copies-of-actions.md` 7절)도. 저장소 키 보기는 킷 케이스가
  하나 있다(100ms).
- **블리자드 위젯**: 주인 프레임이 숨을 때 메뉴, `Refresh` 답이 행을 다시 짓지 않는가(소스만 읽음), 겹친 팝업 둘 중 위, 남은 툴팁,
  Settings 템플릿의 콜백 순서, `StaticPopupSpecial` 창의 ESC, 행 프레임이 풀로 돌아갈 때 메뉴가 닫히나, 메뉴 콜백 안의 쓰기가 오염을 남기나.
- **전투 중 DebindUI 싣기**(`fitting` Q10)와 **전투 중 `LoadAddOn`으로 저장소 싣기**. [확인] `ToggleUI`에 전투 검사가 없다.
- **모델 사본의 안쪽 테이블**: `UpdateActions`가 원본에 새 `conditions`·`casting`을 넣을 때 옛 테이블을 쥔 곳이 있나(`giving-the-ui-copies-of-actions.md`
  7절).
- **매크로 창**: `SetParent` 뒤의 strata와 frame level(`opening-and-closing` 11절).
- **아이템·주문 불러오기**: camelot에서 아이템 불러오기를 재지 않았다, 요청하지 않은 불러오기를 시작하는 호출을 가리지 못했다(`measuring-item-and-
  spell-loads.md`).
- **저장소 탭**(`bringing-the-storage-tab-over.md` 8절): 다른 직업의 주문 id로 `NameAndIconForAction`을 부른 적이 없다, 실제 프로필 규모,
  `C_SpellBook`·`GetMacroInfo`가 shim보다 느린가.
- **조사 문서의 "4-6, 재지 않음"을 다시 가리기**(`fitting-digest.md` Q5): 지금 돌아가는 코드가 그것에 기대는가로. 소유자 결정과 조사.

## 6. 문서 정리: 남았다고 적혔으나 끝난 것
문서들이 낡았다. 2026-10-27 `ui-v2-17`이 README, 설계 문서, `defects-in-debindui.md`(82, 86을 지우고 85를 남은 둘로 줄임),
`holding-the-once-a-frame-store-findings.md`, `opening-and-closing-...`, `bringing-the-switches-tab-over.md`, `specifying-the-ui-...`의 머리말을
지금 코드에 대 보고 고쳤다. 같은 날 `ui-v2-58`(`fae314`)이 `fitting`·`fitting-digest.md`와 legacy 문서의 남은 것을 지금 코드에 대 보고, 열려 있다고
적힌 자리 바로 뒤에 날짜와 커밋을 붙여 정해졌다고 적었다(조사가 찾은 것은 고치지 않았다). `fitting-digest.md` 9절의 어긋남 둘은 `fitting`의
본문을 고쳐 맞췄다. 남은 것은 하나다.
- 찾지 못한 문서: `implementing-the-once-a-frame-store.md` 8단계가 `defects-found-while-settling-the-model.md`의 2, 3, 5가 열렸다고 적는데 그 파일은
  `.zzz`, `devdocs`, `debind-notes` 어디에도 없다.
