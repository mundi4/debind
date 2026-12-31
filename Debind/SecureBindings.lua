--[[
FIXME 유닛 popup메뉴에 들어갔다가 나오면 hover값이 nil로 변경되지 않음
]]

local _, DebindPrivate = ...;
local BindingDriver      = DebindPrivate.BindingDriver;
local Constants          = DebindPrivate.Constants;
local BakeSnippet        = DebindPrivate.BakeSnippet;

function BindingDriver:print(...)
	DebindPrivate.log(...);
end

function BindingDriver:dump(name, ...)
	if (DebindPrivate.DEBUG) then
		DebindPrivate.dump(name, { ... });
	end
end

--- The macro body the secure snippet finished, called where the click bakes a body.
---
--- An attribute cannot be listed once it is written, so **this log is the only way to see what went
--- onto a button.** Its static half is `StampBinding`'s log (`ButtonAttributes.lua`): read together,
--- the two tell "the body is wrong" from "the body never went up".
function BindingDriver:printMacroText(attr, text)
	DebindPrivate.log(format("[secure] %s = %s", tostring(attr), tostring(text)));
end

--- **The unit-condition test is written out at every site rather than shared.**
---
--- A snippet cannot declare a callable of its own. `BuildRestrictedClosure`
--- (`Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua:58`) rejects the body on a plain
--- substring match -- its own comment calls that "overzealous but it keeps it simple" -- and the
--- whole snippet dies with it. When the one below dies, `ccframes` and `States` are never
--- created, and the first write to either of them fails somewhere else entirely. The error
--- you see then has nothing to do with the line that caused it.
---
--- The same check bans braces, and both look at the **raw text**. Which is the other half of why
--- snippet bodies carry no comments at all: an explanation inside one is shipped to that parser.
--- `tools/check-snippets.js` enforces both.
---
--- Each site measures the unit's axes itself and compares them one at a time, never as a mask
--- intersection: there is no `bit` in there, and the arithmetic idiom that replaces it costs the
--- same two lookups **plus** three operations. A unit that does not exist is asked nothing else,
--- since the other axes have no value at all for one.
SecureHandlerSetFrameRef(BindingDriver, "clickFrame", DebindPrivate.DefaultClickFrame);
SecureHandlerSetFrameRef(BindingDriver, "castFrame", DebindPrivate.CastFrame);
SecureHandlerExecute(BindingDriver, [[

	debind_driver = self
	ccframes = newtable()

	-- 남의 래퍼에서 걷어와 우리가 대신 돌리는 본문들. `프레임 -> 스크립트 이름 -> 목록`이고
	-- 목록의 1번이 맨 바깥이었던 것이다. 각 항목은 `handle`(그쪽 헤더), `pre`, `post`,
	-- 그리고 이번 실행에서 pre가 낸 `message`를 든다.
	--
	-- **비어 있는 프레임은 행 자체가 없다.** enter/leave/click 세 핫패스가 전부 여기를
	-- 먼저 보므로, 걷어온 것이 없는 프레임에서 조회가 하나로 끝나야 한다. 그래서 목록이
	-- 비면 스크립트 칸을 지우고, 칸이 다 비면 프레임 행을 지운다.
	Overs = newtable()

	DefaultClickFrame = self:GetFrameRef("clickFrame")
	DefaultClickFrameName = DefaultClickFrame:GetName()
	CastFrame = self:GetFrameRef("castFrame")

	-- 자동 자가시전을 끄고 도는 쌍둥이 버튼. `진짜 버튼 이름 -> 쌍둥이 이름`이고 리빌드가
	-- 통째로 다시 쓴다(`UpdateBindingsMap`). 클릭 경로에서 조회 하나로 끝나야 해서 표다 -
	-- 이름을 결합하면 매 클릭 문자열이 생긴다.
	WrappedButtons = newtable()
	WrappedRelease = newtable()

	-- `button name -> where its slot is` for every action button action, rewritten whole by the
	-- rebuild (`UpdateBindingsMap`). `ACTION_SLOT_SNIPPET` reads it.
	ActionSlots = newtable()
	-- `flyoutID -> the button name that clicks that flyout's opener`, for a slot holding one.
	FlyoutOpeners = newtable()
	-- `n -> the button name that clicks the n-th pet battle button`, filled as each is stamped
	-- (`StampPetBattleButtons`) and never by a rebuild.
	PetBattleButtons = newtable()
	
	SwitchExpressions = newtable()

	-- A computed switch's composed entry by name, and every computed switch in the order a press
	-- works them out (`BuildSwitchesSnippet`). `ClickSwitches` holds what one press worked out and
	-- `ClickSwitchesReady` says whether it has yet.
	SwitchEntries = newtable()
	ComputedSwitches = newtable()
	ClickSwitches = newtable()
	ClickSwitchesReady = false

	-- Every key that holds a key record: button name ("@" + key) -> that key's record list. The
	-- OnClick wrapper finds which key it is by the button name the press arrived under.
	--
	-- **A key's self and focus chords land here too, under names of their own**, beside the same
	-- list: `ALT-X` is bound to a button that means "X, focus tier" (`UpdateBindingsMap`).
	-- `ClickTimeTiers` says which tier such a name stands for; the bare key's name is not in it.
	ClickTimeKeys = newtable()
	ClickTimeTiers = newtable()
	-- `self` and `focus` for each cast key a press reads, `false` for none. The rebuild writes it
	-- whole (`UpdateBindingsMap`).
	CastKeysOn = false

	-- **Keys given back to the game while something else needs them**
	-- (`giving-keys-back.md`).
	--
	-- `BoundKeys` is `key -> that key's record list`, the other direction of `ClickTimeKeys`, and
	-- the rebuild writes it beside the `SetBindingClick` that put the key on. A record list carries
	-- `clickButton` (what to hand `SetBindingClick` to put it back) and `givenBack` (whether it is
	-- off right now). One slot on a table that is already there rather than a second map.
	--
	-- A chord the key made for its self or focus tier gets a small table of its own instead, since
	-- it shares the list but not the button, and carries `base`, the key it was made from: the
	-- chord goes over whenever its key does. It also carries `priority`, which every write of the
	-- chord uses; a bare key's list has none and goes on at true.
	--
	-- `GiveBack` is the reader's rows, also rewritten whole by the rebuild.
	BoundKeys = newtable()
	GiveBack = newtable()
	GivenBackNow = newtable()

	-- **What a tail key is bound to, kept current by the loop** (`JudgeKeys`), all rewritten whole
	-- by the rebuild (`UpdateBindingsMap`). `JudgeByKey` is each key's own row, which carries what
	-- that key is bound to and its bundle.
	--
	-- `JudgeWakes` is, by the name of the wake, the attribute holding the body that wake runs with
	-- `RunAttribute`, for each wake of ours some column answers to. **Run, not written**: whoever
	-- wakes the loop is already on this side holding the driver, and writing an attribute to get a
	-- body run would enter `_onattributechanged` on top (`trimming-the-tail-key-beat.md` 5-2).
	JudgeByKey = newtable()
	JudgeWakes = newtable()
	-- **Everything else the loop's bodies read is one table**, so a body pays one global read and
	-- reads the rest as fields (`cutting-the-beat-under-a-zero-period.md` R2). Its array part is
	-- every column an item reads, the n-th as the cell measured last at `2n - 1` and the bundles
	-- reading it at `2n`.
	--
	-- **`JudgeStaged` is the one the rebuild fills, `Judge` the one the beat and the wakes read**,
	-- `false` until the rebuild's own pass has measured every column: a body before that has nothing
	-- to compare against. The pass hands the one to the other, so a beat while the rebuild is
	-- writing the table never reads half of it. A rebuild starts a new table (`ClearPreviousBindings`
	-- in `UpdateBindings.lua`) and carries over what nothing in the rebuild measures.
	--
	-- `bundles` is every distinct item, once however many keys it stands for, in the order a pass
	-- judges them: a bare key's ahead of the chords made from it.
	--
	-- `switches` is what the loop worked the computed switches it reads out to. Its own, since
	-- `ClickSwitches` is what one press worked out, for the rest of that press. `switchTexts` is the
	-- text the loop last composed for one, kept until a name it reads moves
	-- (`trimming-the-tail-key-beat.md` 8-6).
	--
	-- **The parse that classifies an alias or frame unit for the loop** (`ClassifyPieces` in
	-- `JudgeLoop.lua`) has the unit's token put into its text when the token changes, not on
	-- every beat (8-6). `classify` is that text by unit. `frameUnit`, `frameType` and `frameRole` are
	-- the pointed frame as the beat last read it.
	--
	-- **The watch** (`WatchFragments` in `JudgeLoop.lua`): one text that answers only once a
	-- column it carries has left its cell, so a beat where it does not answer measures none of
	-- them. `byCell[p]` is the p-th carried column's fragment by cell, `frags[p]` the one standing
	-- for its cell now, and `text` the fragments joined, `false` where there is nothing to parse.
	--
	-- `petBattle` is pushed from outside by `SetPetBattle`: nothing else measures it.
	JudgeStaged = newtable()
	JudgeStaged.bundles = newtable()
	JudgeStaged.switches = newtable()
	JudgeStaged.switchTexts = newtable()
	JudgeStaged.classify = newtable()
	JudgeStaged.byCell = newtable()
	JudgeStaged.frags = newtable()
	JudgeStaged.text = false
	JudgeStaged.generation = 0
	JudgeStaged.petBattle = false
	JudgeStaged.frameUnit = false
	JudgeStaged.frameType = false
	JudgeStaged.frameRole = false
	Judge = false

	-- Whether the hover bodies leave the judging to the beat (`SETUP_ONENTER_SNIPPET`). `false`
	-- until a rebuild the watcher runs for (`ApplyBindingPlan`).
	BeatJudgesHover = false

	-- The keys the game has claimed for a binding context, written by `BakeContextKeys` on every
	-- transition rather than by a rebuild -- a rebuild cannot cross a lockdown and the house editor
	-- changes context per mode.
	ContextKeys = newtable()

	-- **Built once, because it follows nothing.** Composing "ACTIONBUTTON" .. i inside the body
	-- would allocate a string per button on every transition.
	ActionButtonCommands = newtable()
	ActionButtonCommands[1] = "ACTIONBUTTON1"
	ActionButtonCommands[2] = "ACTIONBUTTON2"
	ActionButtonCommands[3] = "ACTIONBUTTON3"
	ActionButtonCommands[4] = "ACTIONBUTTON4"
	ActionButtonCommands[5] = "ACTIONBUTTON5"
	ActionButtonCommands[6] = "ACTIONBUTTON6"
	ActionButtonCommands[7] = "ACTIONBUTTON7"
	ActionButtonCommands[8] = "ACTIONBUTTON8"
	ActionButtonCommands[9] = "ACTIONBUTTON9"
	ActionButtonCommands[10] = "ACTIONBUTTON10"
	ActionButtonCommands[11] = "ACTIONBUTTON11"
	ActionButtonCommands[12] = "ACTIONBUTTON12"

	-- 클릭캐스팅으로 도착한 클릭. `[버튼번호][수식어] -> 그 키의 레코드 배열`.
	--
	-- **이쪽은 이름을 못 받는다.** 유닛 프레임은 `type="click"`으로 우리에게 넘기는데
	-- `SECURE_ACTIONS.click`은 `delegate:Click(button)`이라 원래 마우스 버튼 이름만 온다
	-- (`/click`과 달리 버튼 이름을 못 싣는다 - 그게 매크로 안의 매크로를 부르던 옛 경로를
	-- 버린 이유다). 그래서 도착한 마우스 버튼과 지금 눌린 수식어로 키를 되찾는다.
	--
	-- 두 단계 표인 이유는 **클릭 순간에 문자열을 안 만들기 위해서다.** 키 문자열로 색인하면
	-- 매 클릭 결합이 생긴다.
	ClickCastKeys = newtable()

	-- 도착한 마우스 버튼 이름 -> 번호. 클릭 경로에서 쓰는 조회라 미리 만들어 둔다.
	MouseButtonNumbers = newtable()
	MouseButtonNumbers["LeftButton"] = 1
	MouseButtonNumbers["RightButton"] = 2
	MouseButtonNumbers["MiddleButton"] = 3
	MouseButtonNumbers["Button4"] = 4
	MouseButtonNumbers["Button5"] = 5

	-- 클릭 시전이 어느 엣지에 발동하는가. `ApplyOptions`가 매번 다시 쓴다. 여기 기본값은
	-- 그 전에 클릭이 도착해도 답이 있게 하려는 것이고, 블리자드 개체창의 기본값과 같다.
	ClickCastOnMouseDown = false
	EmpowerTapControls = false

	-- 실행 엣지가 down일 때 down의 선택을 up이 재사용하기 위한 자리. 버튼 이름 -> 이긴 레코드,
	-- 그리고 그때 확정한 대상. down이 항상 먼저 오므로 덮어쓰기로 자가 치유된다.
	HeldButtons = newtable()
	HeldUnits = newtable()

	-- A unit's group cell, memoised for one press so records asking the same unit do not repeat
	-- the two C calls. Made here and wiped at the press: a `newtable()` on the click path is a GC
	-- spike, which hurts more than its average cost.
	ClickUnitGroup = newtable()

	-- The macro bodies held back until a click. `button name -> what it takes to compose one`.
	--
	-- **Every body that moves with a state is here**, a switch's expression included
	-- (`SwitchEntries`): nothing recomposes one between presses, so a raid-frame sweep walks no
	-- list of bodies at all.
	--
	-- Indexed by button name because at the moment of a click that is the only thing in hand --
	-- what the wrapper's winner carries is `clickbutton`, and that name is what `*macrotext-`
	-- ends in.
	DeferredMacroTexts = newtable()

	UnitAliasMap = newtable()

	-- 그룹 유닛 토큰 -> 역할 헤더의 별칭(`"tank"` / `"healer"` / `"damager"`), 곧 역할 이름
	-- 그대로다. 행이 없는 그룹원은 `"norole"`이고, 그것도 축 위의 값이다(`Constants.lua`).
	--
	-- **반응 축과 같은 모양이다**: 런타임은 값 하나를 들고 조건은 이름으로 켠 집합이라,
	-- 비교가 `cond.role[role]` 한 번이다.
	--
	-- **표가 없으면 `false`이고, 그것이 "답할 수 없다"는 뜻이다.** 이름은 늘 서 있고 값만 오간다. `"norole"`은 세 헤더가
	-- 다 보고도 아무도 데려가지 않았다는 답이라, 셋 중 하나라도 안 서 있으면 낼 수 없다. 탱커
	-- 헤더만 켜진 채로 답을 내면 딜러가 전부 `"norole"`이 되고, [탱커]와 [역할 없음]을 고른
	-- 사용자에게 딜러까지 걸린다. 그래서 표를 세우고 내리는 자리는 **셋을 켜기로 정하는 리빌드 하나**다.
	--
	-- 리빌드가 `ClearPreviousBindings`에서 안 건드린다. 로스터가 채우는 표라서, 켜져 있는 동안
	-- 리빌드가 지우면 헤더가 다음에 재배치될 때까지 전원이 미상으로 보인다.
	UnitRoles = false

	-- 각 역할 헤더가 마지막으로 `UnitRoles`에 써넣은 토큰들. 헤더가 다시 배치될 때 자기 몫만
	-- 지우고 다시 채우려고 든다. 평평한 표를 훑어 값으로 골라내는 것보다 정확하고, 읽는 쪽은
	-- 조회 하나로 남는다.
	RoleOwners = false

	States = newtable()

	-- 유닛 조건을 클릭 시점에 풀 때 필요한 분류. 화이트리스트 밖이라 스니펫이 스스로
	-- 알 수 없으므로 아래에서 실어 보낸다.
	--
	-- **값이 곧 `needsExists`이고, 멤버십 검사는 `~= nil`이다.** 별칭이 아니면 nil, 별칭이면
	-- false/true 중 하나 - 즉 `if (UnitAliasNeedsExists[u])`로 물으면 custom1/custom2 밖의
	-- 별칭이 통째로 빠지고 조용히 맨 유닛 토큰으로 떨어진다. 반드시 `~= nil`로 물을 것.
	UnitAliasNeedsExists = newtable()

]]);

do
	-- custom1/custom2만 두 겹이다. tank/healer/maintank/mainassist/hover는 UnitWatch가
	-- UnitAliasMap에 넣어준 것 자체가 존재 증거라는 규약이고, 옛 경로(UpdateBindings.lua의
	-- 유닛 상태 표현식)가 이미 그렇게 갈라져 있다. 여기서 통일하면 조건이 조용히 빡빡해진다.
	local needsExists = { custom1 = true, custom2 = true };
	-- The loop's measuring half bakes the same answer in (`BuildJudgeSnippet`).
	DebindPrivate.ALIAS_NEEDS_EXISTS = needsExists;
	local lines = {};
	for alias in pairs(Constants.SPECIAL_UNITS) do
		lines[#lines + 1] = format("UnitAliasNeedsExists[%q]=%s", alias,
			needsExists[alias] and "true" or "false");
	end
	SecureHandlerExecute(BindingDriver, table.concat(lines, "\n"));
end


--- Composes one macro body. The caller declares `entry`, `s`, `unitframeAlias`, `clickSwitches` and
--- `pressUnit` and hands them in; `clickSwitches` is what a press worked out, nil where no press is
--- running, and `pressUnit` is the unit the winner goes out at, nil where it aims at nothing.
---
--- **`@@` with nothing aimed at goes out as `@target`** (2026-09-18, owner). `[@@]` is a clause
--- the reader wrote a unit into, and a lone `@` there is erased by the client, which hands the
--- clause back to whatever the game aims at by default -- a unit the reader never named
--- (`implementing-focus-and-self-cast.md` §4).
---
--- **Two places bake, and both are the click.** A computed switch's expression
--- (`COMPUTE_SWITCHES_SNIPPET`) and the winner's own body (the `OnClick` wrapper below). So the
--- composition is one copy spliced into both -- two copies and the day comes when `arg.reverse` is
--- fixed on one side only, and that body goes out inverted with nothing to say so.
---
--- **`unitframeAlias` comes from the caller, and that is what keeps this one copy.** When a state
--- moves the hovered unit can only be `UnitAliasMap["unitframe"]`, but **at a click that value must
--- not be used**: the wrapper reads the unit off the frame again to judge the conditions and aims
--- at what it read, so taking only the body from the cache **splits the unit that was judged from
--- the unit the body aims at.** On a spell whose effect forks on friend or foe, that is not "the
--- action does not go out" but "a different one does".
---
--- Only the even slots are overwritten. The odd ones are the literals the parser left, and
--- `#entry.args` is the number of even slots (`ParseMacroText`).
local COMPOSE_MACROTEXT_SNIPPET = [==[
	for i = 1, #entry.args do
		local arg = entry.args[i]
		local value
		if (arg.unit) then
			-- **No ternary stand-in here.** `unitframeAlias` is nil while nothing is hovered, so
			-- `arg.unit == "unitframe" and unitframeAlias or UnitAliasMap[arg.unit]` falls through to the
			-- cache in exactly that case -- which is the thing the comment above exists to stop.
			if (arg.unit == "unitframe") then
				value = unitframeAlias
			else
				value = UnitAliasMap[arg.unit]
			end
			value = value or "raid41"
		elseif (arg.pressUnit) then
			value = pressUnit or "target"
		elseif (arg.switch) then
			value = clickSwitches and clickSwitches[arg.switch]
			if (value == nil) then
				value = States[arg.switch]
			end
			value = value and true or false
			if (arg.reverse) then
				value = not value
			end
			value = value and "" or "known:0"
		elseif (arg.fixed) then
			value = arg.fixed
		end
		entry.fragments[i * 2] = value
	end
	s = table.concat(entry.fragments)
]==];

--- Works every computed switch out for this press, once, into `ClickSwitches`. Spliced where a
--- press first needs a switch: a record that carries one, or a body on the winner's button.
---
--- **In `ComputedSwitches` order**, so a switch that reads another reads what this press just got.
--- The caller has `unitframeUnit` in hand, which is what `@hover` inside a switch aims at.
---
--- **Nothing is reported out of here.** A computed switch has a value at the press that worked it
--- out and at no other moment, so a value carried outside is one nothing can measure again: shown
--- as what the switch is now, it was taken by `SetSwitchValue` for a value somebody had set by hand
--- and written into what this character remembers.
local COMPUTE_SWITCHES_SNIPPET = [==[
	if (not ClickSwitchesReady) then
		ClickSwitchesReady = true
		wipe(ClickSwitches)
		for n = 1, #ComputedSwitches do
			local name = ComputedSwitches[n]
			local s
			local entry = SwitchEntries[name]
			if (entry) then
				local unitframeAlias = unitframeUnit
				local clickSwitches = ClickSwitches
				local pressUnit
]==] .. COMPOSE_MACROTEXT_SNIPPET .. [==[
			else
				s = SwitchExpressions[name]
			end
			local answer = SecureCmdOptionParse(s or "") and true or false
			ClickSwitches[name] = answer
			States[name] = answer
		end
	end
]==];

--- Bakes the winning record's macro body at the click. Spliced in **after the winner is settled
--- and before the button name goes back**, and after `RESOLVE_UNIT_SNIPPET`, whose `unit` is what
--- `@@` in the body becomes.
---
--- **No `RunAttribute` and no `RunFor`.** Splicing is what keeps the 2026-08-11 decision standing.
---
--- **It buys one allocation.** This wrapper's rule is that the click path builds no strings, and
--- here one `table.concat` does. That is this item's trade: rebuilding **every** `@hover` body
--- while the cursor sweeps a raid frame becomes **the one that won** per click. A click runs at
--- hand speed, ten a second at the outside; sweeping frames does not.
---
--- A button that is not in `DeferredMacroTexts` costs nothing here: a static body stands as
--- `StampBinding` wrote it.
--- The same log on the click side. **`debind_driver`, not `self`** -- this wrapper's `self` is
--- the frame it wraps, and `printMacroText` is not on that one.
local PRINT_BAKED_MACROTEXT_SNIPPET = DebindPrivate.DEBUG and [[
		debind_driver:CallMethod("printMacroText", entry.attr, s)
]] or "";

local BAKE_WINNER_MACROTEXT_SNIPPET = [==[
	local entry = DeferredMacroTexts[winner.clickbutton]
	if (entry) then
]==] .. COMPUTE_SWITCHES_SNIPPET .. [==[
		local s
		local unitframeAlias = unitframeUnit
		local clickSwitches = ClickSwitches
		local pressUnit = unit
]==] .. COMPOSE_MACROTEXT_SNIPPET .. PRINT_BAKED_MACROTEXT_SNIPPET .. [==[
		DefaultClickFrame:SetAttribute(entry.attr, s)
	end
]==];

--- The slot an action button action fires, worked out at the press
--- (`dropping-the-game-fallback.md` §4). Declares `slotButton`, the name to answer with
--- where the winner is one. Needs `winner`.
---
--- **A check the Blizzard binding makes on the press is made here too, and it cancels the click.**
--- `EXTRAACTIONBUTTON1` does nothing without `HasExtraActionBar()`, and `BONUSACTIONBUTTONn` nothing
--- without `PetHasActionBar()`, which the restricted environment does not have: a pet it cannot
--- control is not `pet`, so `UnitExists("pet")` answers the same. **The winner is already settled,
--- so nothing under it fires instead**; passing a press on is what the reader's own conditions do,
--- in `EVAL_SNIPPET` (2026-09-14, owner).
---
--- **The page is `ActionBarController_UpdateAll`'s order**, and a bonus bar only counts on page 1.
---
--- **A flyout slot opens our own flyout, at the cursor, as a flyout action does.**
--- `SECURE_ACTIONS.action` opens one with `SpellFlyout:Toggle(self, ...)`, which calls
--- `GetPopupDirection` on the button that fired, and ours has none. Clicking Blizzard's bar button
--- instead works only while that button is on screen: a bar addon that hides Blizzard's bars leaves
--- the popup parented to a hidden button, so nothing shows, and the popup keeps that button as its
--- owner after something hides it, which then makes the addon's own button raise `FlyoutPopup
--- already has a button set` (2026-10-10). A flyout with no opener, not known or every slot empty,
--- does nothing, as `SpellFlyout:Toggle` does; so does one outside the spellbook, which
--- `GetBookFlyoutOpeners` never reaches. Falling back to Blizzard's bar button for that one would
--- bring the same error back wherever the bar is hidden.
---
--- **In a pet battle the main bar's buttons press the battle's**, whatever `giveBackInPetBattle` says
--- (2026-10-10, owner): the binding's own `ActionButtonDown` turns to `PetBattleFrame_ButtonDown`
--- there, and a key that only reaches the game while it is given back would leave an action button
--- on any other key firing the main bar. Past the fifth, and before the buttons are stamped,
--- `PetBattleButtons` has nothing and the press does nothing; the binding's does nothing past the
--- fifth either. **The battle is the value `SetPetBattle` pushed** rather than a parse here, so the
--- restricted environment holds one answer to it.
local ACTION_SLOT_SNIPPET = [==[
	local slotButton
	local actionSlot = ActionSlots[winner.clickbutton]
	if (actionSlot) then
		if (actionSlot.extra and not HasExtraActionBar()) then
			return false
		end
		if (actionSlot.pet) then
			if (not UnitExists("pet")) then
				return false
			end
			slotButton = winner.clickbutton
		elseif (actionSlot.petBattle and JudgeStaged.petBattle) then
			slotButton = PetBattleButtons[actionSlot.petBattle]
			if (not slotButton) then
				return false
			end
		else
			local page = actionSlot.page
			if (not page) then
				if (HasVehicleActionBar()) then
					page = GetVehicleBarIndex()
				elseif (HasOverrideActionBar()) then
					page = GetOverrideBarIndex()
				elseif (HasTempShapeshiftActionBar()) then
					page = GetTempShapeshiftBarIndex()
				elseif (HasBonusActionBar() and GetActionBarPage() == 1) then
					page = GetBonusBarIndex()
				else
					page = GetActionBarPage()
				end
			end
			local slot = actionSlot.index + (page - 1) * 12
			local kind, flyoutID = GetActionInfo(slot)
			if (kind == "flyout") then
				slotButton = FlyoutOpeners[flyoutID]
				if (not slotButton) then
					return false
				end
			else
				DefaultClickFrame:SetAttribute(actionSlot.attr, slot)
				slotButton = winner.clickbutton
			end
		end
	end
]==];

--- The unit the winner is cast at, as `unit`. Spliced into the click wrapper and into the DEBUG
--- eval hooks.
local RESOLVE_UNIT_SNIPPET = [==[
	-- **hover는 조건을 판정한 그 유닛에 그대로 쏜다.** UnitAliasMap["unitframe"]는 enter가 채우는
	-- 캐시라 커서가 멈춘 채 프레임의 유닛이 바뀌면 안 따라온다. 조건은 live로 읽어놓고 대상만
	-- 캐시에서 가져오면 **판정한 유닛과 시전 대상이 갈린다** - 우호로 판정해 놓고 옛 유닛에
	-- 쏘는 것이다. 옛 경로는 둘 다 캐시라 적어도 일관됐으니 그보다 나빠진다.
	--
	-- 우호/적대로 효과가 갈리는 주문(회개 같은)에서는 이게 "액션이 안 나감"이 아니라
	-- **"다른 액션이 나감"**이고 되돌릴 수 없다. 반드시 같은 유닛이어야 한다.
	local unit
	if (winner.unit) then
		unit = winner.unit
	elseif (winner.unitAlias) then
		if (winner.unitAlias == "unitframe") then
			unit = unitframeUnit
		else
			unit = UnitAliasMap[winner.unitAlias]
		end

		-- **An alias that resolves to nothing gets a unit that does not exist.** Left nil the action
		-- has no target and goes at the current one -- `@tank` set up, played alone, casts at
		-- whatever is targeted.
		--
		-- 옛 경로는 delegate가 `unit or "raid41"`을 들고 있어서(`SetUnit`) 게임이
		-- `GetConvertedButtonUnitAndActionType`의 `UnitExists` 검사에서 중단했다.
		-- 아무 일도 일어나지 않는 것이 맞는 동작이고, 같은 자리를 지킨다.
		unit = unit or "raid41"
	end
]==];

--- The button a press actually ends at, as `castButton`. Spliced into the click wrapper and into
--- the DEBUG eval hook, so what a test reads is what fires.
---
--- **Nothing is chosen here.** The action's own values decide at the build whether its button is
--- a wrapped one, so the winner already names the button that fires
--- (`setting-the-clients-cast-automatics-per-action.md` §4).
---
--- **What is left is the press's unit.** A wrapped button is a macro that clicks the cast frame's
--- copy of the action, and that copy reads its target from the cast frame rather than from a
--- delegate. `@hover` and the custom aliases are worked out at the press, so this is the one thing
--- about a wrapped button the build cannot bake.
---
--- **Written on every wrapped press, emptied included.** Left alone where the press has no unit,
--- the frame still holds the one the previous press put there, and an action with no target chosen
--- would go out at it.
---
--- Needs `winner` and `unit` declared by the caller.
local CAST_BUTTON_SNIPPET = [==[
	local castButton = winner.clickbutton
	if (WrappedButtons[castButton]) then
		CastFrame:SetAttribute("unit", unit)
	end
]==];

BindingDriver:SetAttribute("SetSwitch", [[
	local name, value = ...
	if (States[name] ~= value) then
		States[name] = value
		local wake = JudgeWakes[name]
		if (wake) then
			self:RunAttribute(wake)
		end

		self:CallMethod("OnSwitchChanged", name, value)
	end
]]);

--- **A pet battle reaches the loop from its two events, never from the beat**
--- (`trimming-the-tail-key-beat.md` 3-3). A battle starts and ends out of lockdown (measured
--- 2026-09-13, `dropping-the-game-fallback.md` 5-1), so the value pushed last holds through any fight,
--- and the beat has no `[petbattle]` to parse.
BindingDriver:SetAttribute("SetPetBattle", [[
	JudgeStaged.petBattle = ... and true or false
	local wake = JudgeWakes.petbattle
	if (wake) then
		self:RunAttribute(wake)
	end
]]);

do
    local inBattle = false;
    --- What the restricted side holds, nil before the first push.
    local pushed;
    local owed = false;

    --- **Only a value that moved crosses.** A refused one is owed: a battle never ends in a
    --- lockdown, but a login can begin in one (a reconnect into a fight on a client with no unlocked
    --- moment at login, `trimming-the-tail-key-beat.md` 3-3), and its value waits for the fight.
    local function Push()
        if (InCombatLockdown()) then
            owed = true;
            return;
        end
        owed = false;
        if (inBattle ~= pushed) then
            pushed = inBattle;
            SecureHandlerExecute(BindingDriver, inBattle and [[self:RunAttribute("SetPetBattle", true)]]
                or [[self:RunAttribute("SetPetBattle", false)]]);
        end
    end

    --- `n -> frame`, the frame whose button name has crossed as `PetBattleButtons[n]`. The frames
    --- outlive a battle: the ability buttons are made by the first battle of a session and used
    --- again by every one after it (measured 2026-10-10, xptr 70077, `Probe_PetBattleButtons.lua`),
    --- so a later battle sends nothing.
    local stamped = {};
    local stampOwed = false;

    --- The pet battle buttons onto the click frame, for `ACTION_SLOT_SNIPPET` to name, in
    --- `PetBattleFrame_ButtonDown`'s numbering. **Insecurely and as frames** (`ClickButtonFor`): a
    --- handle set from the restricted environment reaches `SECURE_ACTIONS.click` as a handle, which
    --- has no `HasAccessConstraints` (`Probe_ActionBars.lua`'s header), and these buttons have no
    --- names to give.
    ---
    --- **On the frame after `PET_BATTLE_OPENING_START`**, because Blizzard's handler for that event
    --- is what makes the ability buttons (`PetBattleFrame_UpdateActionBarLayout`) and nothing orders
    --- it ahead of ours. Hooking that function, or the buttons' `OnLoad`, reaches them earlier but
    --- leans on how the template is wired. At a battle's start the frame costs nothing: the ability
    --- buttons stayed disabled for over two seconds after the event in every measured battle. After
    --- a reload they were enabled at once, and the event came on the frame the addon loaded in, with
    --- the next frame 1.5 seconds behind it. The fourth and fifth come from the XML and are there
    --- from load.
    ---
    --- **The click is the button's own `OnClick`, which is what `PetBattleFrame_ButtonDown` comes to
    --- as well.** The ability buttons hide both forfeit popups themselves, and a held modified click
    --- links the ability instead of using it on the binding's press too. What `ButtonDown` adds
    --- around the click is the pushed look, and the no-penalty forfeit popup on the switch button.
    local function StampPetBattleButtons()
        if (InCombatLockdown()) then
            stampOwed = true;
            return;
        end
        stampOwed = false;
        local bottom = PetBattleFrame and PetBattleFrame.BottomFrame;
        if (not bottom) then
            return;
        end
        local ability = bottom.abilityButtons or {};
        local body;
        for n = 1, 5 do
            local frame;
            if (n == 4) then
                frame = bottom.SwitchPetButton;
            elseif (n == 5) then
                frame = bottom.CatchButton;
            else
                frame = ability[n];
            end
            if (frame and stamped[n] ~= frame) then
                stamped[n] = frame;
                body = (body or "") .. format("PetBattleButtons[%d]=%q ", n,
                    DebindPrivate.Rebuild.ClickButtonFor(frame));
            end
        end
        if (body) then
            SecureHandlerExecute(BindingDriver, body);
        end
    end
    -- For the kit, which has no battle to open.
    DebindPrivate.StampPetBattleButtons = StampPetBattleButtons;

    --- **The login asks whatever the events do**, the value and the buttons both. A reload in a
    --- battle was measured to send `PET_BATTLE_OPENING_START` again on its first frame (as above),
    --- but neither hangs on that: the switch and catch buttons are there from load, and the ability
    --- buttons follow when the event comes. **Crosses whatever was pushed before**: the kit writes
    --- `SetPetBattle` itself and seeds to put the world back.
    function DebindPrivate.SeedPetBattle()
        inBattle = SecureCmdOptionParse("[petbattle] 1") == "1";
        pushed = nil;
        Push();
        if (inBattle) then
            StampPetBattleButtons();
        end
    end

    --- What a fight refused, made once it ends (`Events.lua`).
    function DebindPrivate.FlushPetBattle()
        if (owed) then
            Push();
        end
        if (stampOwed) then
            StampPetBattleButtons();
        end
    end

    --- **A close is believed only where the parse already says the battle is over** (owner,
    --- 2026-10-05). `PET_BATTLE_CLOSE` comes twice and the client still answers in a battle at the
    --- first, so pushing the event's name there would let the loop go where the press, which parses
    --- `[petbattle]`, has not.
    local frame = CreateFrame("Frame");
    frame:SetScript("OnEvent", function(_, event)
        if (event == "PET_BATTLE_OPENING_START") then
            inBattle = true;
            C_Timer.After(0, StampPetBattleButtons);
        elseif (SecureCmdOptionParse("[petbattle] 1") ~= "1") then
            inBattle = false;
        end
        Push();
    end);
    -- A client without pet battles has neither event.
    pcall(frame.RegisterEvent, frame, "PET_BATTLE_OPENING_START");
    pcall(frame.RegisterEvent, frame, "PET_BATTLE_CLOSE");
end

BindingDriver:SetAttribute("ToggleSwitch", [[
	local name = ...
	return self:RunAttribute("SetSwitch", name, not States[name])
]]);

BindingDriver:SetAttribute("SetUnit", [[
	local alias, unit, force = ...
	local changed = UnitAliasMap[alias] ~= unit
	if (changed or force) then
		UnitAliasMap[alias] = unit

		local delegateFrame = DelegateFrames[alias]
		if (delegateFrame) then
			delegateFrame:SetAttribute("unit", unit or "raid41")
		end

		-- **Hover is not announced outside** (2026-08-22). What sets it apart from the other
		-- aliases is not how often it moves but **what knowing it is good for**. `custom1` was
		-- pointed at somebody a while ago, so asking who that is now makes sense; hover is the
		-- unit on the frame the cursor is on right now, and looking at the cursor is faster.
		--
		-- So this one line was crossing to the insecure side **twice per frame the cursor swept**
		-- (enter and leave) to fire a `UNIT_CHANGED` nobody was listening for.
		-- `DebindPrivate.Units.unitframe` is empty from here on.
		if (not force and alias ~= "unitframe") then
			self:CallMethod("OnSpecialUnitChanged", alias, unit)
		end

		-- The pointed frame wakes the loop from where the frame is in hand (`setup_onenter`): the
		-- frame can change under one unit, and its type and role go with the frame.
		local wake = alias ~= "unitframe" and JudgeWakes[alias]
		if (wake) then
			self:RunAttribute(wake)
		end
	end
]]);

--- 역할 헤더 하나가 방금 배치한 결과를 `UnitRoles`에 옮긴다.
---
--- 부르는 쪽(`UnitWatch.lua`의 `CheckUnits`)은 UnitWatch의 환경에서 돌고 `UnitRoles`는 여기
--- 드라이버 환경에 있다. 토큰을 마흔 개까지 인자로 넘기는 대신 여기서 자식을 직접 읽으면,
--- 걷는 일이 표가 있는 쪽에서 끝난다.
---
--- **헤더는 인자가 아니라 frameref로 온다.** 프레임 핸들을 `RunAttribute`의 인자로 넘기면
--- 저쪽에 nil로 도착한다(2026-08-28 게임에서 확인). 블리자드도 프레임을 다른 환경에 건네는
--- 자리는 `RunFor`의 `self`뿐이고, 핸들을 가변 인자로 흘리는 코드는 클라이언트에 없다.
--- `UnitWatch.lua`가 헤더를 배선할 때 `rolehdr_<별칭>`으로 붙여둔다.
---
--- 유닛이 없는 칸에서 멈춘다. 헤더는 채운 칸을 앞에서부터 쓰고 남은 칸을 비우므로, 첫 빈 칸이
--- 곧 끝이다.
BindingDriver:SetAttribute("SetRoleUnits", BakeSnippet([==[
	local alias, numFrames = ...
	if (not UnitRoles) then
		return
	end
	local header = self:GetFrameRef("rolehdr_"..alias)
	if (not header) then
		return
	end

	local owned = RoleOwners[alias]
	if (not owned) then
		owned = newtable()
		RoleOwners[alias] = owned
	end
	for i = 1, #owned do
		UnitRoles[owned[i]] = nil
		owned[i] = nil
	end

	for i = 1, numFrames do
		local unit = header:GetFrameRef("child"..i):GetAttribute("unit")
		if (not unit) then
			break
		end
		UnitRoles[unit] = alias
		owned[i] = unit
	end

	local wake = JudgeWakes.unitframe
	if (wake) then
		self:RunAttribute(wake)
	end
]==]));

--- **역할 조건을 한 번도 안 쓴 사람도 여기로 온다.** `tank`와 `healer`는 별칭이면서 역할
--- 헤더라, `@tank` 바인딩을 지우는 것만으로 `DisableUnitWatch`가 이것을 부른다. 그때 표는 로드
--- 이후 한 번도 안 선 `false`이므로, `SetRoleUnits`와 같은 가드가 여기도 있어야 한다.
BindingDriver:SetAttribute("ClearRoleUnits", [==[
	local alias = ...
	if (not RoleOwners) then
		return
	end
	local owned = RoleOwners[alias]
	if (owned) then
		for i = 1, #owned do
			UnitRoles[owned[i]] = nil
			owned[i] = nil
		end
	end
]==]);

--- **Hands the action buttons' keys to the game while the bar they sit on is somebody else's**,
--- and takes them back when it is not (`giving-keys-back.md`).
---
--- It runs here rather than in a rebuild because the transitions it answers are mid-fight and a
--- rebuild cannot cross a lockdown (`CanBuildBindings`). Nothing it reads is baked: `GetBindingKey`
--- is in the restricted environment, so a key the reader rebound during the fight is read as it is
--- now.
---
--- **The driver's letter says which bar it is, so nothing here asks again** (`GIVE_BACK_DRIVER`).
--- Asking was a hole: the driver wakes on the macro conditional turning true and the bar is not
--- necessarily up yet at that moment, so `HasVehicleActionBar()` answered false, no page was found
--- and not one key went over until the next transition (measured 2026-09-19 on a Ulduar vehicle and
--- on the bonus bar).
---
--- **How many buttons are live is not the same in every state** (§2 of the document). A skinned bar
--- has six and the rest of the page is dead, a battle has five, and everything else has twelve.
---
--- **`v` and `o` are six on three measured samples** (§2 of `giving-keys-back.md`): two
--- skinned override bars and a skinned Ulduar vehicle. What is not measured is an `[overridebar]`
--- with no skin, which Blizzard's own code has a branch for (`ActionBarController.lua`), and
--- whether `[vehicleui]` is ever unskinned (§8). Either turning up is twelve, and this table is
--- then wrong for it.
BindingDriver:SetAttribute("UpdateGivenBackKeys", [==[
	wipe(GivenBackNow)

	local count = 0
	-- **The rows are still read**, because the driver drops a clause the reader turned off only at
	-- the next rebuild and a row can move between two of them.
	local state = self:GetAttribute("state-giveback")
	if (state == "b") then
		if (GiveBack.petBattle) then
			count = 5
		end
	elseif (GiveBack.replacedBar) then
		if (state == "v" or state == "o") then
			count = 6
		elseif (state == "p" or state == "s") then
			count = 12
		end
	end

	for i = 1, count do
		-- **Every key the command has.** Which of them the keybinding screen showed first is not
		-- kept across a reload (2026-09-18, measured), so there is no first one to prefer.
		for j = 1, select("#", GetBindingKey(ActionButtonCommands[i])) do
			local key = select(j, GetBindingKey(ActionButtonCommands[i]))
			if (key) then
				GivenBackNow[key] = true
			end
		end
	end

	-- **The other source, added up here rather than settled on the insecure side.** A binding
	-- context claims keys while the bar may also want them, and one key's yield has to be held in
	-- one place: taking it off with `SetOverrideBinding` outside would leave the loop below blind to
	-- it, so the bar ending would take the key back inside an open editor.
	for key in pairs(ContextKeys) do
		GivenBackNow[key] = true
	end

	-- **Walked over the keys we hold, not over the twelve.** A reader can rebind a command in the
	-- middle of a fight, and the key that went over is then no longer the key that command answers
	-- to; asking the commands again would leave that key off for good.
	--
	-- One slot per key holds what is in force, so a pass that decides the same thing as the last
	-- one touches no binding at all. That shape is the one the addon opened with
	-- (`bindings.bound`, initial commit).
	--
	-- **A chord goes over with the key that made it.** The bar's command is bound to `1`, not to
	-- `ALT-1`, and before the chord had a binding of its own the client sent `ALT-1` to whatever `1`
	-- was. Left on, it would cast the focus twin over a vehicle bar.
	--
	-- **A tail key comes back as it is judged now**, not as it was when it went over
	-- (`handing-the-rest-of-a-key-to-the-game.md` 2-6). The loop goes on judging it while it is
	-- over and writes nothing, so its bundle's `want` is current.
	for key, bindings in pairs(BoundKeys) do
		local base = bindings.base
		local want = (GivenBackNow[key] or (base and GivenBackNow[base])) and true or nil
		if (want ~= bindings.givenBack) then
			bindings.givenBack = want
			local row = JudgeByKey[key]
			local judged = row and row.bundle.want
			local priority = bindings.priority ~= false
			if (want) then
				self:ClearBinding(key)
				if (row) then
					row.bound = "release"
				end
			elseif (not row or judged == "ours") then
				self:SetBindingClick(priority, key, DefaultClickFrameName, bindings.clickButton)
				if (row) then
					row.bound = "ours"
				end
			elseif (judged ~= "release") then
				self:SetBinding(priority, key, judged)
				row.bound = judged
			end
		end
	end
]==]);

--- **The second half of the loop's body: bind every tail key whose answer moved**
--- (`handing-the-rest-of-a-key-to-the-game.md` 2-5). The first half is the rebuild's, generated
--- with the columns this profile reads written out one after another (`BuildJudgeSnippet`), and it
--- leaves `wake`, `generation`, `moved`, `J` and `columns` (the same table, read for its array part)
--- for this one: each column that moved has stamped the bundles reading it with `generation`. An
--- entry holds, for each column it checks, where that column's cell is in `columns`, and the mask.
---
--- **The pass is what hands `J` to the beat and the wakes** (`Judge = J`), having measured every
--- column first.
---
--- **A bundle is judged once however many keys it stands for** (§3-3). A chord's bundle follows its
--- base key's bundle where its own tier has no winner, so a base's change re-judges it.
---
--- **A key handed to the game is judged and not written** (2-6). `UpdateGivenBackKeys` puts it back
--- on its bundle's `want`.
--
-- **A binding is written whether or not the key is held.** The client sends a release to what is bound when
-- the key comes up, not to what the press went to (measured 2026-10-02), so a change in between loses it. A
-- press the game took never reaches us and the restricted environment cannot read a held key, so that
-- direction cannot be put right; and where the press was ours, waiting for a release that may never come (the
-- reader leaves the game window) would leave the key ours past its time. `TAIL_NOTICE` tells the reader.
local JUDGE_BUNDLES_SNIPPET = [==[
	if (wake == 1) then
		Judge = J
		local bundles = J.bundles
		for n = 1, #bundles do
			bundles[n].stamp = generation
		end
	elseif (not moved) then
		return
	end
	local bundles = J.bundles

	for n = 1, #bundles do
		local bundle = bundles[n]
		local base = bundle.base
		if (bundle.stamp == generation or (base and base.changed == generation)) then
			local outcome, command = bundle.restOutcome, bundle.restCommand
			for e = 1, #bundle do
				local entry = bundle[e]
				local match = true
				for c = 1, #entry, 2 do
					local cell = columns[entry[c]]
					if ((entry[c + 1] % (cell + cell)) < cell) then
						match = false
						break
					end
				end
				if (match) then
					outcome, command = entry.outcome, entry.command
					break
				end
			end
			-- The base key's answer can move within a beat, so a chord's is read here, after either.
			if (outcome == "base") then
				if (base.want == "ours") then
					outcome = "ours"
				else
					outcome = "release"
				end
			end
			local want = command or outcome
			if (bundle.want ~= want) then
				bundle.want = want
				bundle.changed = generation
				local rows = bundle.keys
				for k = 1, #rows do
					local row = rows[k]
					local slot = row.slot
					if (row.bound ~= want and not slot.givenBack) then
						row.bound = want
						if (want == "ours") then
							self:SetBindingClick(slot.priority ~= false, row.key, DefaultClickFrameName, slot.clickButton)
						elseif (want == "release") then
							self:ClearBinding(row.key)
						else
							self:SetBinding(slot.priority ~= false, row.key, want)
						end
					end
				end
			end
		end
	end
]==];

--- What `BuildJudgeSnippet` puts together from where the press's own copies live: the judging half
--- above, and a computed switch composed the way the press composes one.
DebindPrivate.JUDGE_BUNDLES_SNIPPET = JUDGE_BUNDLES_SNIPPET;
DebindPrivate.COMPOSE_MACROTEXT_SNIPPET = COMPOSE_MACROTEXT_SNIPPET;

BindingDriver:SetAttribute("UpdateAllUnits", [[
	self:RunAttribute("SetUnit", "tank", UnitAliasMap["tank"], true)
	self:RunAttribute("SetUnit", "healer", UnitAliasMap["healer"], true)
	self:RunAttribute("SetUnit", "maintank", UnitAliasMap["maintank"], true)
	self:RunAttribute("SetUnit", "mainassist", UnitAliasMap["mainassist"], true)
	self:RunAttribute("SetUnit", "custom1", UnitAliasMap["custom1"], true)
	self:RunAttribute("SetUnit", "custom2", UnitAliasMap["custom2"], true)
	self:RunAttribute("SetUnit", "unitframe", UnitAliasMap["unitframe"], true)
]]);

--- 클릭캐스팅 클릭이 우리 프레임까지 왔는지 보고한다. **빌드 시점에 가른다** - 릴리스에서는
--- 문자열이 비어서 스니펫에 이 줄이 아예 없다.
---
--- 이 갈래의 실패는 전부 조용하다. 라우팅이 안 걸리면 클릭이 아예 안 오고, 색인이 어긋나면
--- 와서 아무것도 못 찾는다. 둘 다 오류도 로그도 없어서 **로그가 안 나오는 것 자체가 답이
--- 되도록** 도착 즉시 찍는다.
---
--- 맨이름 마우스 버튼으로 이 프레임에 도착하는 길은 클릭캐스팅 라우팅뿐이다. 키 바인딩은
--- `"@" + 키` 이름으로 오고 옛 위임은 `deb1xx`로 오므로 여기 안 걸린다.
local CLICKCAST_ARRIVAL_SNIPPET = DebindPrivate.DEBUG and [==[

			debind_driver:CallMethod("OnClickCastArrival", button, mod,
				bindings and #bindings or 0)
]==] or "";

BindingDriver:SetAttribute("InitFrame", [==[
	local button = self
	ccframes[button] = ccframes[button] or newtable()
	ccframes[button].frame = button
	ccframes[button].frameType = 0
	ccframes[button].ownEdge = nil
	ccframes[button].clickNotes = ccframes[button].clickNotes or newtable()
	-- `*clickbutton-debind1`은 여기 없다. 값이 프레임이라 보안 스니펫이 쓰면 핸들이 그대로
	-- 저장되고 비보안 쪽이 진짜 프레임을 못 얻는다. 등록 때 비보안 쪽에서 한 번 쓴다
	-- (`FrameRegistry.lua`의 `ApplyDebindRouting`).
]==]);

BindingDriver:SetAttribute("DeinitFrame", [==[
	local button = self
	local info = ccframes[button]
	if (info) then
		if (info == States.unitframe) then
			States.unitframe = nil
			debind_driver:RunAttribute("SetUnit", "unitframe", nil)
			local wake = JudgeWakes.unitframe
			if (wake) then
				debind_driver:RunAttribute(wake)
			end
		end
		info.frame = nil
	end
	ccframes[button] = nil
]==]);

-- **A frame with no row stands down, and empties the slot on its way out.** The wrapper is never
-- taken off (`FrameRegistry.lua`), so this body still runs on a frame the addon stopped watching.
-- Leaving quietly would be wrong: the cursor being inside that frame is proof it is not inside
-- whatever was recorded last, and `setup_onleave` is the cleanup for an `OnLeave` that never
-- arrived. Keeping the wrapper is what makes a deregistered frame one more witness to it.
--
-- **The call is a statement and the `return` carries nothing**, rather than `return <call>`.
-- A wrapped `OnEnter` reads the first value its pre-body answers with and skips the frame's own
-- handler on `false` (`SecureHandlers.lua`, `Wrapped_OnEnter`). Forwarding whatever
-- `setup_onleave` happens to answer with would put that contract in the other body's hands.
--
-- A frame whose unit does not exist counts as **not hovering**, and the frame is still recorded
-- so a later press can pick it back up when the unit returns. Recording it is what makes recovery
-- possible: neither enter nor leave fires while the cursor sits still, so dropping the frame
-- here would strand the hover slot until the user moved the mouse.
--
-- `reaction == nil` is the marker. Every reader gates on it rather than on the frame being
-- present, which is what the click path was already doing on its own.
--- **`setup_onenter` goes on a frame as it is**, because nothing has to run around it: what
--- `Reassemble` takes off a frame it puts straight back, so the chain runs the other addon's enter
--- bodies itself.
---
--- **`setup_onleave` is the one that needs a second attribute.** `setup_onleave_wrap` is what goes
--- on a frame: a registered frame's own leave (`SETUP_OWN_ONLEAVE_SNIPPET`, which is this text
--- under the `BeatJudgesHover` branch) with the one leave body the client will not reach spliced
--- after it (`FrameRegistry.lua`). The plain one is what runs with no leave of the frame's behind
--- it: `clickcast_onleave` for an addon that copies it, `setup_onenter` when the frame has no row,
--- the boss watch. **The two are not interchangeable**: only the wrap may leave the judging to the
--- beat, because only a frame's own leave is heard by the watcher.
---
--- **Spliced and not called.** The wrapped body is the hover hot path, and a `RunAttribute` between
--- it and the epilogue would be paid on every frame boundary the cursor crosses. The judging text
--- is written once and spliced into both.
---
--- **Neither fragment may end in a `return` that leaves the body.** What follows it is what answers
--- Blizzard, so an early exit here would skip it. That is why each case below is a branch of one
--- `if/elseif/else` rather than a return.
---
--- **While the watcher runs, a frame's own enter and leave only write the slot**
--- (`BeatJudgesHover`). The frame's own `OnEnter` and `OnLeave` tell the watcher
--- (`FrameRegistry.lua`, `ReassembleBody`), its next tick pulls the manager's pass in
--- (`BeatPull.lua`), and the beat reads the slot whether or not a frame is in it, so it judges the
--- move; the press reads the frame itself (`evalFrame`). Judging here as well would judge every
--- frame boundary twice.
---
--- **`setup_onleave` itself always judges.** It is what runs with no leave of the frame's behind
--- it (a frame with no row entered, the boss watch, a cover coming off, a header's child that
--- copied `clickcast_onleave`), and nothing tells the watcher of those: left to the beat, the key
--- would stay where it was until the manager's own pass, a period later.
---
--- `UnitAliasMap.unitframe` and the row's `unit`, `reaction` and `role` go stale meanwhile, and stay
--- so after the watcher stops. Nothing that decides reads the alias. The row's fields only decide
--- whether the compare below wakes the loop, and a frame a stale one lets pass was judged by the
--- rebuild that stopped the watcher and is read by every beat while it holds the slot.
---
--- **A flag read in the body, not a body the rebuild swaps.** A wrapper keeps the text it was handed
--- when it went on (`SecureHandlers.lua`, `CreateWrapClosure`), so a body written to the attribute
--- later never reaches a frame wrapped before it. `BeatJudgesHover` is written by the rebuild that
--- starts or stops the watcher (`ApplyBindingPlan`).
local SETUP_ONENTER_SNIPPET = [==[
	local unitframe = ccframes[self]
	if (not unitframe) then
		debind_driver:RunAttribute("setup_onleave")
	elseif (BeatJudgesHover) then
		States.unitframe = unitframe
	else
		local unit = self:GetEffectiveAttribute("unit")
		local reaction
		local role
		if (unit and UnitExists(unit)) then
			if (PlayerCanAssist(unit)) then
				reaction = CONSTANTS.REACTION_HELP
			elseif (PlayerCanAttack(unit)) then
				reaction = CONSTANTS.REACTION_HARM
			else
				reaction = CONSTANTS.REACTION_OTHER
			end
			-- **A nil `role` is "cannot answer"**, the same shape as a nil `reaction` saying
			-- "not hovering". The judging side passes over a nil either way, so the two cases
			-- need not be told apart.
			--
			-- No `UnitRoles` means the three role headers are not all up, so not even `"norole"`
			-- can be given. And a frame that is not a party/raid frame does not look its token
			-- up: the map is keyed by group unit tokens, so the player frame's `player` is in it
			-- in a party and not in a raid.
			if (UnitRoles and unitframe.frameType == CONSTANTS.FRAMETYPE_GROUP) then
				role = UnitRoles[unit] or "norole"
			end
		else
			unit = nil
		end

		local unitChanged = unitframe.unit ~= unit or unitframe.reaction ~= reaction
				or unitframe.role ~= role
		if (States.unitframe ~= unitframe or unitChanged) then
			unitframe.unit = unit
			unitframe.reaction = reaction
			unitframe.role = role
			States.unitframe = unitframe
			debind_driver:RunAttribute("SetUnit", "unitframe", unit)
			local wake = JudgeWakes.unitframe
			if (wake) then
				debind_driver:RunAttribute(wake)
			end
		end
	end
]==];

local SETUP_ONLEAVE_SNIPPET = [==[
	if (States.unitframe) then
		States.unitframe = nil
		debind_driver:RunAttribute("SetUnit", "unitframe", nil)
		local wake = JudgeWakes.unitframe
		if (wake) then
			debind_driver:RunAttribute(wake)
		end
	end
]==];

--- A registered frame's own leave: the one caller the watcher hears of.
local SETUP_OWN_ONLEAVE_SNIPPET = [==[
	if (BeatJudgesHover) then
		States.unitframe = nil
	else
]==] .. SETUP_ONLEAVE_SNIPPET .. [==[
	end
]==];

BindingDriver:SetAttribute("setup_onenter", BakeSnippet(SETUP_ONENTER_SNIPPET));

BindingDriver:SetAttribute("setup_onleave", SETUP_ONLEAVE_SNIPPET);

--- The one leave body the client will not reach, run here in its own header's environment
--- (`FrameRegistry.lua`, `Reassemble`).
---
--- **Only `OnLeave` has one of these.** Everything `Reassemble` takes off a frame goes straight
--- back on, so the enter and click chains go on running themselves; `Wrapped_OnLeave` clears
--- `_wrapentered` before it descends, so the body that was outermost stops being reached the
--- moment we are.
---
--- **The empty case costs one lookup**, which is what the `Overs` shape is arranged for: a frame
--- nobody else wrapped has no row at all, so `Overs[self]` is nil and the block is skipped.
---
--- **What it answers with is what we answer with.** Those two values are the ones
--- `Wrapped_OnLeave` would have read off that body had it still been outermost: `false` stops the
--- descent, and a message is the only thing that gets a post body called at all. Handing them out
--- rather than storing them is also what puts its post in reach, since Blizzard calls ours only
--- where our pre answered with something.
local OVERS_LEAVE_RUN_SNIPPET = [==[
	local over = Overs[self]
	if (over and over.pre) then
		return over.handle:RunFor(self, over.pre)
	end
]==];

--- The other half, after the frame's own handler has run. `message` is what that body answered
--- with a moment ago, handed back to us by the client.
local OVERS_LEAVE_POST_SNIPPET = [==[
	local over = Overs[self]
	if (over and over.post) then
		over.handle:RunFor(self, over.post, message)
	end
]==];

BindingDriver:SetAttribute("setup_onleave_wrap",
	BakeSnippet(SETUP_OWN_ONLEAVE_SNIPPET .. OVERS_LEAVE_RUN_SNIPPET));
BindingDriver:SetAttribute("setup_onleave_post", BakeSnippet(OVERS_LEAVE_POST_SNIPPET));

--- **Part of the `ClickCastHeader` shape and read by nobody here.** These are the bodies the
--- header protocol expects a click-casting header to carry, so that an addon which copies them
--- onto its own children gets hover casting the way it would from Clique. Nothing of ours copies
--- them any more: our own frames get the hover wrappers instead (`FrameRegistry.Reassemble`), and
--- the header door hands out a name rather than setting a child up (`clickcast_register` below).
---
--- **So they resolve the header themselves.** They used to read a `debind_driver` that the header
--- door planted in the child's own environment, which meant they only worked on a child we had
--- set up -- and once that planting went, a body copied by anyone else would have died on a nil.
--- This is the shape Clique's own two carry (`Clique/core/core.lua`), and it asks the frame's
--- parent for the header the way the protocol already requires.
BindingDriver:SetAttribute("clickcast_onenter", [==[
	local header = self:GetParent():GetFrameRef("clickcast_header")
	header:RunFor(self, header:GetAttribute("setup_onenter"))
]==]);

BindingDriver:SetAttribute("clickcast_onleave", [==[
	local header = self:GetParent():GetFrameRef("clickcast_header")
	header:RunFor(self, header:GetAttribute("setup_onleave"))
]==]);

--- **One body, whatever Clique is doing.** Every unit frame is ours, Clique's included, so a hover
--- over any of them fills `States.unitframe` the ordinary way and there is no frame left for a
--- second shape to answer for
--- (`taking-every-unit-frame-with-one-blacklist.md` §1-1).
BindingDriver:SetAttribute("GetUnitFrameUnit", [==[
	local unitframe = States.unitframe
	if (unitframe and unitframe.frame) then
		local unit = unitframe.frame:GetEffectiveAttribute("unit")
		if (unit and UnitExists(unit)) then
			return unit
		end
	end
]==]);

--- **The header door hands out a name and registers nothing.** It used to set the frame up
--- from in here and write our row from `CallMethod`, which was always half the job: what wires
--- a frame for us is `SecureHandlerWrapScript` on its `OnClick` and the routing attributes
--- beside it (`FrameRegistry.ApplyDebindRouting`), and both of those are insecure calls that a
--- fight blocks. A child registered here mid-fight had its restricted half done and its clicks
--- sitting in `RegisterClickQueue` until the fight ended.
---
--- What signalling buys is **one gate instead of two**. The pack switch, the refusals a frame
--- is written off for, the combat queue and the kind are asked once, in `RegisterFrame`, for
--- every door. The pack switch is the one that never got a second copy written: a pack the
--- reader had turned off went on registering through its group headers, and what the box did
--- depended on which layout that reader had picked.
---
--- **What it costs.** This body runs in the restricted environment, so it ran during a fight
--- and the `clickcast_onenter` it used to hang on the child filled the hover slot there. Now a
--- child first created mid-fight waits for the queue like every other frame. It is only ever
--- first creation -- a header runs `initialConfigFunction` once per child, and makes new ones
--- only when the group outgrows the largest size it has laid out this session.
---
--- **The name is all that can cross.** `CallMethod` scrubs its arguments down to strings,
--- numbers and booleans (`RestrictedFrames.lua`), so a header whose own name is nil hands its
--- children names that are nil too (`SecureGroupHeaders.lua` builds them as
--- `name and (name.."UnitButton"..i)`) and they cannot come through here. Clique is in the
--- same position and answers it the same way. `CollectHeaderChildren` reaches those frames by
--- object and needs no name.
BindingDriver:SetAttribute("clickcast_register", [==[
	local button = self:GetAttribute("clickcast_button")
	self:CallMethod("OnClickCastRegister", button:GetName())
]==]);

--- **Part of the `ClickCastHeader` shape and does nothing.** A header taking a child back is a
--- deregistration arriving from outside, and one of those means nothing here
--- (`taking-every-unit-frame-with-one-blacklist.md` §1-5). The attribute stays
--- because a header calls it by name and a missing body raises where it is called from.
BindingDriver:SetAttribute("clickcast_unregister", "");

--- **A tick later, because the header is still building the child.** This is called from the
--- header's `initialConfigFunction`, inside the restricted environment, and registering runs
--- `InitFrame` straight back in through `SecureHandlerExecute`. Nothing here is urgent enough
--- to re-enter on a frame its own header has not finished configuring.
---
--- **Told group, never read.** A header hands its children whichever unit they are filling
--- right now, so the token on one says which slot it is and not what the frame is.
function BindingDriver:OnClickCastRegister(buttonName)
	if (not buttonName) then
		return;
	end
	C_Timer.After(0, function()
		local button = _G[buttonName];
		if (not button) then
			return;
		end
		-- **The mark goes on before the offer and `RegisterFrame` does the rest of it**,
		-- `hccframes` included. Writing that list here instead read the row at a moment when
		-- a fight had put the registration in the queue and there was none, so a child first
		-- created mid-fight went missing from the list Clique exposes.
		DebindPrivate.MarkHeaderOwned(button);
		DebindPrivate.RegisterFrame(button, "group");
	end);
end

--- 클릭캐스팅 클릭이 우리 프레임에 도착했다. DEBUG 빌드에서만 불린다.
---
--- **안 나오는 것도 답이다.** 유닛 프레임 클릭에 이게 안 찍히면 라우팅이 안 걸린 것이다
--- (`<접두사>type<N>`/`<접두사>clickbutton<N>`을 못 썼거나, 프레임이 자기 것으로 덮었거나).
--- 찍히는데 `n=0`이면 도착은 했고 그 버튼·수식어에 등록된 키가 없다는 뜻이다.
function BindingDriver:OnClickCastArrival(button, mod, n)
	DebindPrivate.log(format("|cff88ccff[Debind/clickcast]|r %s mod=%s -> %s",
		tostring(button), tostring(mod),
		(tonumber(n) or 0) > 0 and (tostring(n) .. "개") or "|cffff4444등록 없음|r"));
end

function BindingDriver:OnSpecialUnitChanged(alias, value)
	local unit = value or nil;
	local prev = DebindPrivate.Units[alias];
	DebindPrivate.Units[alias] = unit;

	if (prev ~= unit) then
		DebindPrivate.callbacks:Fire("UNIT_CHANGED", alias, unit);
	end
end

function BindingDriver:OnSwitchChanged(name, value)
	DebindPrivate.OnSwitchChanged(name, value);
end

--- The pointed frame, read the way the press reads it. The caller declares `unitframe` (the frame's
--- row or nil) and `unitframeUnit`; this declares `unitframeFrameType` and `unitframeRole`. **The
--- loop splices the same text** (`BuildJudgeSnippet`), since a judgment item's columns are cells of
--- what the press reads.
local READ_UNITFRAME_SNIPPET = [==[
	local unitframeFrameType
	local unitframeRole
	if (unitframe) then
		unitframeUnit = unitframe.frame:GetEffectiveAttribute("unit")
		if (unitframeUnit and UnitExists(unitframeUnit)) then
			unitframeFrameType = unitframe.frameType
			-- 역할도 클릭당 한 번. **nil이 "답할 수 없다"다.** 표가 없으면 세 헤더가 다 서
			-- 있지 않다는 뜻이고, 파티/공대 개체창이 아니면 토큰이 맵의 키와 다르다.
			if (UnitRoles and unitframeFrameType == CONSTANTS.FRAMETYPE_GROUP) then
				unitframeRole = UnitRoles[unitframeUnit] or "norole"
			end
		else
			unitframe = nil
			unitframeUnit = nil
		end
	end
]==];
DebindPrivate.READ_UNITFRAME_SNIPPET = READ_UNITFRAME_SNIPPET;

--- The condition evaluation, kept as its own string so more than one wrapper can carry it.
---
--- It is spliced in textually rather than called, which is what lets the locals it declares
--- (`unitframe`, `unitframeUnit`, `winner`) stay visible to whatever follows -- a `RunAttribute`
--- could not hand those back without turning each one into a shared global.
---
--- The caller owes it `bindings` (the records to walk) and `evalFrame` (which unit frame hover
--- means for this click, or nil), and must have declared `winner` and `unitframeUnit` itself -- they
--- are what it answers with, and a caller that only reaches this on one branch still has to read
--- them on the other.
---
--- The name has to end in `_SNIPPET`: that is what `tools/lib/snippets.js` resolves back into
--- the body it belongs to, and a body it cannot resolve leaves every static check silently.
local EVAL_SNIPPET = [==[
	-- hover는 루프 밖에서 클릭당 한 번만 푼다. 레코드마다 다시 물으면 같은 C 호출이 반복된다.
	-- 그 프레임의 unit과 반응은 지금 다시 읽는다 - 커서가 멈춘 채 유닛이 바뀌어도 여기서 맞는다.
	--
	-- **어느 프레임이냐는 호출부가 정한다**(`evalFrame`). 키로 들어오면 enter/leave가 남긴
	-- 캐시를 볼 수밖에 없지만, 유닛 프레임 클릭으로 들어오면 그 프레임이 곧 자기 자신이라
	-- 캐시를 볼 이유가 없다.
	ClickSwitchesReady = false
	local unitframe = evalFrame
]==] .. READ_UNITFRAME_SNIPPET .. [==[

	-- **Measured at the press, never read from a value measured earlier**: such a value is stale by
	-- construction, and the press is when the truth can be measured.
	--
	-- The group memo below (`ClickUnitGroup`) is wiped once per press, the first time a record asks
	-- about a unit, and holds for the rest of that press.
	local memoReady = false
	local formBit

	-- 어느 갈래로 들어왔느냐가 곧 어느 레코드를 보느냐다. 한 키가 양쪽 레코드를 다 가질 수
	-- 있고 조건도 서로 다르므로, 도착한 경로의 것만 본다.
	local subset = clickCast and "isClickCast" or "holdsKey"

	-- **The tier is picked before any record is read, and only that tier is walked**
	-- (`implementing-focus-and-self-cast.md` §3-4). Every action has a self and a focus twin, so
	-- walking the whole key would pass over two records per action on every press with nothing
	-- held. A tier with no winner ends the press there.
	--
	-- **Picked the way an action button picks its target, on whichever edge runs this**
	-- (`picking-the-cast-tier-like-an-action-button.md` §2): Self Cast Key only where the key has a
	-- self twin (`checkSelfCast`), then Focus Cast Key. A chord is bound only for a tier with a
	-- twin, and the client hides the modifiers in the name of the binding a press arrived on, so:
	--
	-- - A self chord is self, and reads nothing.
	-- - A focus chord is focus unless a Self Cast Key shows: held after the press, it shows on the
	--   release, and an action button casts on you there (measured, §9 F14).
	-- - The bare key reads both. One that shows with no tier to take it ends the press: the plain
	--   tier never takes a press with a cast key held (§1-3).
	--
	-- Nothing is kept between the edges: the release shows what was held at either one (F7, F8).
	-- A focus chord with `CastKeysOn` false cannot arrive: chords are bound only while a cast key
	-- is on, the same rebuild that writes it a table.
	-- A frame click takes no tier: what a modifier does on a frame is the frame's own, and nothing
	-- here can read it (`deciding-what-a-press-runs.md` §5).
	local castModifier
	if (clickCast) then
		castModifier = CONSTANTS.CASTMOD_NONE
	elseif (castTier == CONSTANTS.CASTMOD_SELF) then
		castModifier = castTier
	else
		castModifier = CONSTANTS.CASTMOD_NONE
		local castKeysOn = CastKeysOn
		if (castKeysOn) then
			local selfHeld = castKeysOn.self and PROBE.IsModifiedClick("SELFCAST")
			if (selfHeld and bindings.checkSelfCast) then
				castModifier = CONSTANTS.CASTMOD_SELF
			elseif (castTier == CONSTANTS.CASTMOD_FOCUS) then
				castModifier = castTier
			else
				local focusHeld = castKeysOn.focus and PROBE.IsModifiedClick("FOCUSCAST")
				if (focusHeld and bindings.checkFocusCast) then
					castModifier = CONSTANTS.CASTMOD_FOCUS
				elseif (selfHeld or focusHeld) then
					castModifier = false
				end
			end
		end
	end
	PROBE.MockState(castModifier)

	local first, last
	if (castModifier == CONSTANTS.CASTMOD_SELF) then
		first, last = 1, bindings.focusFrom - 1
	elseif (castModifier == CONSTANTS.CASTMOD_FOCUS) then
		first, last = bindings.focusFrom, bindings.noneFrom - 1
	elseif (castModifier) then
		first, last = bindings.noneFrom, #bindings
	else
		first, last = 1, 0
	end

	for i = first, last do
		local t = bindings[i]
		if (t[subset]) then
			local match = true

			-- 호버 유닛의 존재와 반응은 아래 t.units["unitframe"]가 답한다. 그쪽도 여기서 잰
			-- unitframeUnit을 쓰므로 값이 갈릴 자리가 없다. 남은 것은 프레임의 종류뿐이다.
			if (match and t.frameTypes) then
				if (not unitframe) then
					match = false
				elseif ((t.frameTypes % (unitframeFrameType + unitframeFrameType)) < unitframeFrameType) then
					match = false
				end
			end

			-- **Switches first.** A manual one is a table read and the computed ones are worked out
			-- once for the whole press, so a record turned away here pays for none of the calls
			-- below.
			if (match and t.switches) then
]==] .. COMPUTE_SWITCHES_SNIPPET .. [==[
				for switch, v in pairs(t.switches) do
					local value = ClickSwitches[switch]
					if (value == nil) then
						value = States[switch]
					end
					if (value ~= v) then
						match = false
						break
					end
				end
			end

			-- **Every parsed state axis the record asks is one conditional** (`StateExpression` in
			-- `ConditionText.lua`). A parse is the price of one C call (7-1 of
			-- `trimming-the-tail-key-beat.md`), and the beat parses the same words, so the two read
			-- one answer rather than two that were measured to agree.
			if (match and t.expr and not PROBE.SecureCmdOptionParse(t.expr)) then
				match = false
			end

			-- **The form is a call and a bit test, as the loop measures it** (`MEASURED_BY` in
			-- `Constants.lua`): `form` in a conditional cost a druid 1.07 a token (7-1). Called
			-- once a press, by the first record that asks. It answers 0 with no form, never nil
			-- (owner, 2026-10-06), so nothing stands before the compare.
			if (match and t.forms) then
				if (not formBit) then
					local form = GetShapeshiftForm()
					PROBE.MockState(form)
					if (form > CONSTANTS.MAX_FORM) then
						form = 0
					end
					formBit = 2 ^ form
				end
				if ((t.forms % (formBit + formBit)) < formBit) then
					match = false
				end
			end

			-- **`known`도 잰다.** 예전 주석은 *"답이 바뀌는 계기가 SPELLS_CHANGED 하나뿐이라
			-- 누를 때마다 파싱할 이유가 없다"*였는데, 이벤트로 무효화하는 길이 **없다** -
			-- 핸들러로 들어오는 값이 넷뿐이라 어느 틱이 SPELLS_CHANGED 때문인지 못 고른다.
			-- 그래서 그 캐시는 캐시가 아니라 클릭이 없어도 도는 재파싱이었다.
			--
			-- 메모를 안 둔다. 한 키의 `known` 레코드 수만큼이고 첫 일치에서 끊기므로, 프로필
			-- 전체의 서로 다른 주문 수를 5Hz로 파싱하던 것과 자릿수가 다르다.
			--
			-- `t.known`은 대괄호까지 포함해 구워둔다. 여기서 결합하면 클릭마다 문자열이
			-- 하나씩 나고, 이 판은 할당을 안 하는 판이다.
			-- **An id is asked of the spell book too, and either answer is enough.**
			-- `[known:<id>]` answers false for a spell the book holds under an override -- the
			-- warlock's dispel is in the book as one id while the imp is out and as another while
			-- it is swallowed, and the conditional never sees either (`SpecSpells.lua`).
			--
			-- `knownID` is on the record only where the condition names an id, so a `known` asking
			-- by name pays for nothing. The book is asked only where the conditional already said
			-- no.
			if (match and t.known ~= nil and not PROBE.SecureCmdOptionParse(t.known)) then
				if (t.knownID == nil or not PROBE.FindSpellBookSlotBySpellID(t.knownID)) then
					match = false
				end
			end

			if (match and t.units) then
				if (not memoReady) then
					memoReady = true
					wipe(ClickUnitGroup)
				end

				-- **Measured again at the press, never read from the loop's columns**, which can be a
				-- beat old.
				for u, cond in pairs(t.units) do
					local ok = true
					local unit
					if (u == "unitframe") then
						-- The frame as read above, not `UnitAliasMap["unitframe"]`: that is the
						-- enter/leave cache, and the target is set from this one too.
						unit = unitframeUnit
						-- **Role is asked of the pointed frame only**, the one unit it has an answer
						-- for. A nil `unitframeRole` is "cannot be answered", and the axis stands
						-- aside.
						if (unitframeRole and cond.role and not cond.role[unitframeRole]) then
							ok = false
						end
					elseif (UnitAliasNeedsExists[u] ~= nil) then
						unit = UnitAliasMap[u]
					else
						unit = u
					end

					-- **Existence, reaction and life are one parse** (`UnitExpression` in
					-- `ConditionText.lua`), baked whole for a fixed unit. An alias's or the pointed
					-- frame's token is only known now, so theirs is composed here. A unit with nothing
					-- to parse is one whose presence is its existence, and an absent one is decided
					-- without a parse: `[@raid41,nodead]` holds.
					if (ok) then
						if (not unit) then
							ok = not cond.exists
						else
							local expr = cond.expr
							if (cond.tail2) then
								expr = "[@" .. unit .. cond.tail .. unit .. cond.tail2
							elseif (cond.tail) then
								expr = "[@" .. unit .. cond.tail
							end
							if (expr) then
								ok = PROBE.ParseUnit(expr)
							else
								ok = cond.exists
							end
						end
					end

					-- Baked as four cells (`KeyRecords.lua`), and a cell needs both answers: the
					-- two predicates overlap, so one alone cannot tell "in a raid and in my subgroup"
					-- from its neighbours. Left on the API: `[@u,party]` parts from it on the player
					-- (`implementing-the-trimmed-tail-key-beat.md`).
					if (ok and cond.group) then
						local group = ClickUnitGroup[unit]
						if (group == nil) then
							local raid = UnitPlayerOrPetInRaid(unit)
							local party = UnitPlayerOrPetInParty(unit)
							group = (raid and (party and "both" or "raid"))
									or (party and "party")
									or "neither"
							PROBE.MockUnitGroup(unit)
							ClickUnitGroup[unit] = group
						end
						if (not cond.group[group]) then
							ok = false
						end
					end

					if (not ok) then
						match = false
						break
					end
				end
			end

			if (match) then
				winner = t
				PROBE.Winner(i)
				break
			end
		end
	end
]==];

--- **`OnClick` and not `PreClick`, here and on `DefaultClickFrame`.** A wrapper holds only the script it
--- was put on (`SaveWrapHandler` in `SecureHandlers.lua`), so a button renamed under `PreClick` never
--- reaches the handler that runs the action. The body runs, the log shows it, and nothing goes out.
---
--- What it answers with stands in for the button's name, and the game looks up `*type-<name>` and the
--- rest by it. The action attributes are the ones `SetBindingAttributes` baked per button name.
---
--- What a registered unit frame runs on its own OnClick, so a click-cast decision is made while
--- the frame is still underneath us.
---
--- **Returning nil here is the whole point.** It leaves the button name alone, so the click
--- carries on into Blizzard's click bindings and then the frame's own handler. That fallback is
--- only reachable from this side: once the click has been sent on to our button the frame is
--- behind us and there is nothing left to fall back to. So the conditions are judged here, and
--- our button is only named when one of them actually matched.
---
--- **A winner with nothing to click spends the click** (`debindnull`), a block or a command
--- (2026-10-05, owner): neither does anything on a frame, and let through, the click would run what
--- the frame has on it instead. A giveback is the one that lets it through (`letsClickThrough`),
--- since the frame's own handling is the game's side of that click.
---
--- The name it answers with is `debind1`, which pairs with the fixed `*type-debind1` /
--- `*clickbutton-debind1` put on the frame at registration. It is a suffix nobody else uses, so
--- unlike the old routing this leaves the frame's own `type1`/`type2` untouched.
---
--- **On a frame whose handler is `SecureActionButton_OnClick`, a click cast is lost where the reader's
--- edge is not the handler's.** That handler acts on one edge, picked by the frame's `useOnKeyDown` and,
--- without one, the game's `ActionButtonUseKeyDown`, and drops our `debind1` on the other. Left so on
--- purpose: every unit frame addon whose templates were read ends in `SecureUnitButtonTemplate`, whose
--- handler acts on every edge. `ClickCastUnitTemplate` used alone would be such a frame.
---   - **The way to take if one turns up** is to act on the edge the handler picks, on the frames marked
---     as having it. It lengthens this body for every click, and the cast is then not on the edge the
---     reader chose.
---   - Turning `useOnKeyDown` to our edge around the click would keep the reader's choice, and write to
---     another addon's frame twice per cast, in combat too, running its `OnAttributeChanged` each time.
---   - Writing `useOnKeyDown` once, at registration, would move the frame's own action to our edge.
---
--- Nothing is stored anywhere the frame can see; the winner is handed to the wrapper on our own
--- button through the restricted environment both share.
--- **`nil` and not `false` wherever this declines.** The first value is what `Wrapped_Click` reads,
--- `false` there stops the descent, and the frame's own handler is not ours to cancel. Any other
--- value renames the button for everything below, so answering with `button` unchanged would put a
--- name on every click that used to carry none.
DebindPrivate.InstallSnippet(function(pre)
	DebindPrivate.UnitFrameClickPre = pre;
	-- 처음 구울 때는 아직 아무것도 안 감쌌고 `FrameRegistry`도 안 올라왔다. 재베이크에서만
	-- 할 일이 있다.
	if (DebindPrivate.RewrapUnitFrames) then
		DebindPrivate.RewrapUnitFrames();
	end
end, [==[
	local info = ccframes[self]
	if (not info) then
		return
	end

	-- **A press leaves a note of what came of it, and its release goes by the note**: 1 for a press
	-- the frame kept, 2 for one we took. Judged again, a release whose conditions moved since the
	-- press would run the other side of the same click.
	--
	-- **No note means the press never came, so the release is judged as the edge we act on.** Blizzard
	-- registers a compact frame for the release again when it changes the unit on it in combat
	-- (`CompactUnitFrame_SetUnit`), where we cannot ask for the press back. Swallowing the release for
	-- not being our edge left a reader who casts on the press with no click at all there.
	--
	-- **Acting on the release needs no note**, since the release always comes. The one exception is a
	-- frame whose own action runs on the press: only the note says whether it already ran.
	local onMouseDown = ClickCastOnMouseDown
	local ownEdge = info.ownEdge
	local clickNotes = (onMouseDown or ownEdge == "down") and info.clickNotes
	if (clickNotes) then
		if (down) then
			clickNotes[button] = 1
		else
			local note = clickNotes[button]
			clickNotes[button] = nil
			if (note == 1) then
				if (ownEdge == "down") then
					return "debindnull"
				end
				return
			end
			if (note and onMouseDown) then
				return "debindnull"
			end
		end
	end

	local bindings
	local n = MouseButtonNumbers[button]
	if (n) then
		local mod = 0
		if (IsAltKeyDown()) then
			mod = mod + CONSTANTS.MOD_ALT
		end
		if (IsControlKeyDown()) then
			mod = mod + CONSTANTS.MOD_CTRL
		end
		if (IsShiftKeyDown()) then
			mod = mod + CONSTANTS.MOD_SHIFT
		end

		local byMod = ClickCastKeys[n]
		bindings = byMod and byMod[mod]
	end

	-- **A click left to the frame runs once, on the edge the frame itself asked for.** We are the ones
	-- who had both edges delivered (`ReassertClickInput`) and `SecureUnitButton_OnClick` acts on every
	-- one it is handed, so the press of a frame that asked for the release is spent. `ownEdge` is nil
	-- where the frame gates itself or nobody knows what it asked for (`SettleOwnEdge`).
	if (not bindings) then
		if (down and ownEdge == "up") then
			return "debindnull"
		end
		return
	end

	local clickCast = true
	local castTier
	local winner, unitframeUnit
	local evalFrame = info
]==] .. EVAL_SNIPPET .. [==[

	if (not winner or winner.letsClickThrough) then
		if (down and ownEdge == "up") then
			return "debindnull"
		end
		return
	end
	if (down and clickNotes) then
		clickNotes[button] = 2
	end
	if (not winner.clickbutton) then
		return "debindnull"
	end

	-- **A press we match and do not act on is swallowed.** Left alone it would run the frame's own
	-- action on the press and ours on the release, two for one click. `debindnull` is a suffix nobody
	-- wrote an attribute for, so the click is taken and nothing runs, the frame's own `type1`
	-- included. `ClickCastOnMouseDown` carries the edge the reader chose, and the game's where they
	-- left it alone (`ApplyOptions`).
	--
	-- A release needs no such test: one that reaches here while we act on the press is one whose press
	-- never came.
	if (down and not onMouseDown) then
		return "debindnull"
	end

	HandoffBindings = bindings
	HandoffWinner = winner
	HandoffUnitFrameUnit = unitframeUnit
	return "debind1"
]==]);

--- **이 판에서는 할당을 하지 않는다.** `newtable()`도 문자열 결합도 없다 - 클릭 경로의
--- GC 스파이크는 평균 비용보다 훨씬 아프게 나타난다. 메모는 미리 만들어 둔 테이블을 쓴다.
DebindPrivate.InstallSnippet(function(pre, post)
	-- Re-wrapping stacks another wrapper on top rather than replacing, so the previous one is
	-- unwrapped first. Left in place both would run and both would return a button name, and the
	-- one that answered would be the stale one.
	if (DebindPrivate.clickWrapped) then
		SecureHandlerUnwrapScript(DebindPrivate.DefaultClickFrame, "OnClick");
	end
	SecureHandlerWrapScript(DebindPrivate.DefaultClickFrame, "OnClick", BindingDriver, pre, post);
	DebindPrivate.clickWrapped = true;
end, [==[
	local bindings = ClickTimeKeys[button]

	-- **클릭캐스팅으로 온 클릭.** 유닛 프레임이 `type="click"`으로 넘긴 것이라 버튼 이름이
	-- 아니라 원래 마우스 버튼("LeftButton" 등)으로 도착한다. 어느 키인지는 도착한 버튼과
	-- 지금 눌린 수식어로 되찾는다.
	--
	-- 자릿값은 `UpdateBindings.lua`의 `GetModifierIndex`와 같아야 한다. 여기만 바꾸면
	-- 수식어가 걸린 클릭캐스팅만 조용히 다른 목록을 찾는다.
	--
	-- 이 갈래로 들어온 클릭은 아래 판정에서 **`isClickCast` 레코드**를 본다. 같은 키의 키보드
	-- 쪽(`holdsKey`)과 조건이 다를 수 있으므로 섞으면 안 된다.
	-- **유닛 프레임 래퍼가 보낸 클릭.** 그쪽은 조건까지 다 보고 왔으므로 여기서는 고르지 않는다
	-- (§4-2 - 안 맞으면 그쪽이 `nil`을 반환해 프레임의 원래 동작으로 떨어지고, 여기까지 오지도
	-- 않는다). `clickCast`와 따로 두는 이유는 아직 옛 경로가 살아 있어서다 - 그쪽은 마우스 버튼
	-- 이름으로 도착해 아래에서 스스로 고른다.
	local clickCast, handoff
	if (button == "debind1") then
		bindings = HandoffBindings
		clickCast = true
		handoff = true
	elseif (not bindings) then
		local n = MouseButtonNumbers[button]
		if (n) then
			local mod = 0
			if (IsAltKeyDown()) then
				mod = mod + CONSTANTS.MOD_ALT
			end
			if (IsControlKeyDown()) then
				mod = mod + CONSTANTS.MOD_CTRL
			end
			if (IsShiftKeyDown()) then
				mod = mod + CONSTANTS.MOD_SHIFT
			end
			local byMod = ClickCastKeys[n]
			bindings = byMod and byMod[mod]
			clickCast = bindings and true or false
]==] .. CLICKCAST_ARRIVAL_SNIPPET .. [==[
		end
	end
	local castTier = ClickTimeTiers[button]

	-- **A bare attribute stays on the frame.** Not written means the previous click's value, not
	-- none, so every click settles all of them -- the ones that came the old way (deb1xx, a
	-- delegated /click) included. A `unit` left behind sends the next action with no target of its
	-- own at the last one's, with no error and nothing logged.
	--
	-- `pressAndHoldAction`은 아래에서 이긴 액션의 값으로 다시 쓴다. 여기서 지우는 것은
	-- 앞 클릭의 잔류를 막기 위해서다. `useOnKeyDown`은 키 갈래에서는 건드리지 않는다(nil) -
	-- 사용자 CVar가 정하게 둔다. 클릭캐스팅 갈래는 바로 아래에서 다시 쓴다.
	self:SetAttribute("unit", nil)
	self:SetAttribute("pressAndHoldAction", nil)
	self:SetAttribute("useOnKeyDown", nil)
	self:SetAttribute("type", nil)
	self:SetAttribute("macrotext", nil)

	-- **클릭캐스팅은 언제나 `down=false`로 도착한다.** `SECURE_ACTIONS.click`이
	-- `delegate:Click(button)`이라 엣지를 못 싣는다(`/click`은 세 번째 인자로 실었다).
	--
	-- 그런데 게이트는 `clickAction = (down and useOnKeyDown) or (not down and not useOnKeyDown)`
	-- 이고 `useOnKeyDown`이 nil이면 `ActionButtonUseKeyDown` CVar로 떨어진다
	-- (SecureTemplates.lua:795-814). **그 CVar가 켜져 있으면 둘 다 거짓이 되어 아무것도
	-- 안 나간다.** 오류도 로그도 없다.
	--
	-- 그래서 이 갈래에서만 거짓으로 못박는다. 도착 엣지가 고정이므로 CVar에 물어볼 것이 없다.
	-- 진짜 클릭이 어느 엣지에 오느냐와는 별개다 - 그건 OnClick 래퍼가 보고, 래퍼는 뗄 때
	-- 발동한다. 여기까지 온 시점에는 이미 그 결정이 끝나 있다.
	if (clickCast) then
		self:SetAttribute("useOnKeyDown", false)
	end

	if (not bindings) then
		-- 우리 키가 아니다. 버튼 이름을 바꾸지 않고 그대로 흘려보낸다.
		return
	end

	-- **놓는 엣지.** down에서 press-and-hold를 시작했으면 여기서 다시 고르지 않는다 -
	-- 시전한 것과 다른 것을 놓으면 시전한 쪽이 눌린 채로 남는다. 대상도 그때 확정한 값을
	-- 그대로 쓴다. 조건을 다시 보는 자리가 아니라 **같은 것을 놓는** 자리다.
	--
	-- `pressAndHoldAction`을 여기서도 켜야 게이트의 `releasePressAndHoldAction`이 참이 되어
	-- `typerelease`가 나간다(SecureTemplates.lua:815). 안 켜면 `ActionButtonUseKeyHeldSpell`
	-- CVar에 운을 맡기게 된다.
	if (not down) then
		local held = HeldButtons[button]
		if (held) then
			local heldUnit = HeldUnits[button]
			HeldButtons[button] = nil
			HeldUnits[button] = nil

			-- **놓을 것이 남아 있을 때만 놓는다.** `typerelease`는 "놓기"라는 동작이 아니라
			-- 그냥 그 주문을 다시 시전하는 것이다(`SECURE_ACTIONS.spell` -> `CastSpellByID`).
			-- 시전 중이면 그게 놓기가 되지만, 이미 끝난 뒤라면 **새 시전**이 된다.
			--
			-- 실제로 밟았다: 누른 채로 시전이 끝나고 재사용 대기시간까지 지난 뒤에 떼면
			-- 주문이 한 번 더 나갔다.
			if (not PlayerIsChanneling()) then
				return false
			end

			self:SetAttribute("unit", heldUnit)
			self:SetAttribute("pressAndHoldAction", true)
			-- 감싼 액션이면 올림 본문을 든 짝으로 간다. 한 버튼이 본문을 하나만 들어서,
			-- `/click`에 실을 엣지가 다르면 버튼도 달라야 한다.
			return WrappedRelease[held.clickbutton] or held.clickbutton
		end
	end

	local winner, unitframeUnit

	if (handoff) then
		-- 유닛 프레임 래퍼가 이미 골랐다. 여기서 다시 도는 것은 같은 답을 두 번 내는 것이고,
		-- hover는 그쪽이 자기 자신을 보고 읽은 값이라 여기서 캐시로 다시 읽으면 오히려 나빠진다.
		winner = HandoffWinner
		unitframeUnit = HandoffUnitFrameUnit
		HandoffBindings = nil
		HandoffWinner = nil
		HandoffUnitFrameUnit = nil
	else
	-- 키로 들어온 클릭이라 hover는 캐시에서 온다.
	local evalFrame = States.unitframe
]==] .. EVAL_SNIPPET .. [==[
	end

	-- **Nothing to fire cancels the click.** The winner is the BLOCK that closes the tier, or
	-- nothing matched at all (`dropping-the-game-fallback.md` §3). Leaving the name would
	-- come to the same, since there is no `*type-@<key>`, but only by accident.
	--
	-- **A press still forgets what an earlier one held**, as every press does further down: a
	-- release that never came leaves its spell there, and this press's release would let it go.
	if (not winner or not winner.clickbutton) then
		if (down) then
			HeldButtons[button] = nil
			HeldUnits[button] = nil
		end
		return false
	end
]==] .. RESOLVE_UNIT_SNIPPET .. BAKE_WINNER_MACROTEXT_SNIPPET .. ACTION_SLOT_SNIPPET .. [==[

	-- 대상을 맨이름으로 넣는다. 새 경로는 delegate 프레임을 쓰지 않는다.
	self:SetAttribute("unit", unit)

	-- **B-11.** 게이트는 이 값을 맨이름으로만 읽는다(SecureTemplates.lua:812). 버튼별로
	-- 구운 `*pressAndHoldAction-<버튼>`은 거기 안 닿아서 유지·시전 주문이 눌러도 시작을 안
	-- 하고 뗄 때 평범하게 시전됐다. 클릭 순간에 맨이름으로 쓰면 닿는다.
	--
	-- 이게 켜지면 게이트가 `useOnKeyDown`을 CVar와 무관하게 강제로 참으로 만든다(813) -
	-- **누를 때 시작하고 뗄 때 놓는다.** 액션바가 하는 것과 같아진다.
	--
	-- **down에서만 켠다.** up에서 다시 골라 나온 승자가 press-hold라고 여기서 켜면,
	-- 게이트가 `clickAction`을 거짓으로 만들고 `releasePressAndHoldAction`으로 넘어가
	-- **누른 적 없는 주문의 `typerelease`가 나간다.** 놓기는 위의 캐리 자리에서만 켠다.
	-- **유지·시전인지는 여기서 묻는다.** 버튼에 구운 것은 주문 **이름**이고, 클라이언트는 그
	-- 이름을 시전 순간에 푼다 - 덮인 주문이 있으면 그쪽이 답한다. 리빌드 때 구운 답은 원래
	-- 주문의 것이라 그 자리를 못 따라가고, 어긋나면 차오르고 안 놓인다.
	--
	-- **두 번 누르기에서는 켜지 않는다.** 그 설정에서는 쥐는 구간이 없고 두 번째 누름이 방출이라,
	-- 뗌 엣지로 놓을 것이 없다.
	--
	-- **키 갈래에서만 묻는다.** 클릭캐스팅은 `delegate:Click(button)`으로 오는데 그 호출이
	-- 엣지를 안 실어서 언제나 `down=false`로 도착한다. 거기서 켜면 게이트가 `useOnKeyDown`을
	-- 강제로 참으로 만들고(SecureTemplates.lua:813) `clickAction = (down and useOnKeyDown)`이
	-- 거짓이 되어, **누른 적 없는 주문의 `typerelease`만 나간다.** 안 켜는 쪽이 평범한 시전으로
	-- 떨어져서 낫다. 그래서 클릭캐스팅으로 건 유지·시전 주문은 눌러서 시작하고 떼서 놓는 동작이
	-- 안 된다. 고치려면 엣지를 실어 올 길이 필요한데 `SECURE_ACTIONS.click`에는 없다.
	local pressAndHold = false
	if (winner.holdsKey and winner.spell and not EmpowerTapControls) then
		pressAndHold = IsPressHoldReleaseSpell(winner.spell) and true or false
	end

	-- **B-11.** 게이트는 이 값을 맨이름으로만 읽는다(SecureTemplates.lua:812). 버튼별로
	-- 구운 `*pressAndHoldAction-<버튼>`은 거기 안 닿아서 유지·시전 주문이 눌러도 시작을 안
	-- 하고 뗄 때 평범하게 시전됐다. 클릭 순간에 맨이름으로 쓰면 닿는다.
	--
	-- 이게 켜지면 게이트가 `useOnKeyDown`을 CVar와 무관하게 강제로 참으로 만든다(813) -
	-- **누를 때 시작하고 뗄 때 놓는다.** 액션바가 하는 것과 같아진다.
	--
	-- **down에서만 켠다.** up에서 다시 골라 나온 승자가 press-hold라고 여기서 켜면,
	-- 게이트가 `clickAction`을 거짓으로 만들고 `releasePressAndHoldAction`으로 넘어가
	-- **누른 적 없는 주문의 `typerelease`가 나간다.** 놓기는 위의 캐리 자리에서만 켠다.
	--
	-- **`*typerelease-`도 같은 조건으로 같이 쓴다.** 게이트가 놓기 갈래에서 읽는 값이
	-- 그것이고(SecureTemplates.lua:727), 하나만 켜면 갈래로 들어가서 아무 일도 안 하거나
	-- 갈래로 아예 안 들어간다. 둘은 한 판단이다.
	--
	-- **감싼 버튼은 올림에 자기 짝이 따로 선다.** 그쪽은 `*typerelease-`가 빌드 때 이미
	-- `macro`로 박혀 있고 본문도 엣지 토큰까지 구워져 있으니, 여기서 쓸 것이 없다.
	if (down) then
		self:SetAttribute("pressAndHoldAction", pressAndHold or nil)

		local inner = WrappedButtons[winner.clickbutton]
		if (inner) then
			-- **감싼 길에서 게이트를 지나는 것은 안쪽 클릭이다.** 그러니 그쪽이 읽는 자리는
			-- 캐스트 프레임이다. `pressAndHoldAction`은 감싼 누름마다 켠다 - 안 켜면 그 프레임의
			-- `useOnKeyDown=false`와 겹쳐 `clickAction`이 거짓이 되고, 우리가 `true`를 실어
			-- 보낸 내림이 **아무 일도 안 한다.**
			--
			-- `*typerelease-`는 이 누름이 유지·시전일 때만 켠다. 없으면 올림이 놓기 갈래에
			-- 들어가도 낼 것이 없어 조용히 끝나고, 그게 평범한 주문에 맞는 동작이다.
			CastFrame:SetAttribute("pressAndHoldAction", true)
			if (pressAndHold) then
				CastFrame:SetAttribute("*typerelease-" .. inner, "spell")
			else
				CastFrame:SetAttribute("*typerelease-" .. inner, nil)
			end
		elseif (pressAndHold) then
			self:SetAttribute("*typerelease-" .. winner.clickbutton, "spell")
		else
			self:SetAttribute("*typerelease-" .. winner.clickbutton, nil)
		end
	end

	-- 위 "놓는 엣지"가 재사용할 자리. **down에서 반드시 확정한다. 조건부로 기록만 하면
	-- 안 된다.** up 엣지가 온다는 보장이 없어서다 - 창 포커스를 잃거나, 누른 채로 리빌드가
	-- 돌거나, 바인딩이 바뀌면 안 온다. 그러면 앞의 기록이 남고, 다음에 press-hold가 아닌
	-- 액션을 눌렀다 뗄 때 그 낡은 것이 재사용된다. 맨이름 속성과 같은 규칙이다.
	if (down) then
		if (pressAndHold) then
			HeldButtons[button] = winner
			HeldUnits[button] = unit
		else
			HeldButtons[button] = nil
			HeldUnits[button] = nil
		end
	end

]==] .. CAST_BUTTON_SNIPPET .. [==[
	return slotButton or castButton
]==], [==[
	-- 클릭이 끝난 뒤. **맨이름 `pressAndHoldAction`을 반드시 지운다.**
	--
	-- delegate 프레임들은 이 프레임의 자식이고 `useparent*`가 켜져 있다. `unit`은
	-- `useparent-unit=false`로 막아뒀지만 이건 안 막혀 있어서, 켜둔 채로 두면 **delegate로
	-- 걸린 옛 경로 키들이 그 값을 물려받는다.** 그 키들은 이 래퍼를 안 거치므로 스스로 지울
	-- 방법이 없고, 결과는 CVar와 무관하게 down에서 발동하고 `typerelease`까지 한 번 더 나가는
	-- 것이다 - 위의 `PlayerIsChanneling` 가드도 없이.
	--
	-- preBody에서 지울 수는 없다. 게이트가 그 뒤에 읽는다.
	--
	-- **`useOnKeyDown`도 같다.** 클릭캐스팅 갈래가 이걸 false로 못박는데(도착 엣지가 고정이라
	-- CVar에 물어볼 것이 없다), 남겨두면 같은 경로로 delegate에 새어나간다 - `ActionButtonUseKeyDown`
	-- 을 켜둔 사용자의 대상 있는 옛 경로 키가 클릭캐스팅 한 번 뒤부터 up에서 발동하게 된다.
	self:SetAttribute("pressAndHoldAction", nil)
	self:SetAttribute("useOnKeyDown", nil)
]==]);

--- A way to reach the click-time decision without a click. **DEBUG only** - in a shipped build
--- the attribute is never set, so there is no second caller of `EVAL_SNIPPET` to keep in step.
---
--- **Hardware input is the only thing that can drive the real wrapper.** `Click()` on a protected
--- button does not fire `OnClick` from insecure code (`SecureHandlers.lua`'s `Wrapped_Click` never
--- runs), and the restricted environment is no way round it -- frame handles carry
--- `SetBindingClick` but nothing that presses one. That left the suite with a choice between
--- stopping to ask a person to press a key on every run and reaching the decision another way.
--- **A test addon exists to spend less of someone's time, so it reaches it another way.**
---
--- What this covers is what actually changes: the same `EVAL_SNIPPET` text the wrappers splice,
--- with the wrapper's prologue replaced by an argument. What it cannot see is that a real press
--- arrives and arrives under this button name -- and `GetBindingAction` answers both of those
--- without anyone clicking anything.
if (DebindPrivate.DEBUG) then
	DebindPrivate.InstallSnippet(function(body)
		BindingDriver:SetAttribute("EvalClickTimeKey", body);
	end, [==[
		local button = ...
		local bindings = ClickTimeKeys[button]
		if (not bindings) then
			return
		end

		-- 키로 들어온 클릭과 같은 자리에 선다: 클릭캐스팅이 아니므로 `holdsKey` 레코드를 보고,
		-- hover는 enter/leave가 남긴 캐시에서 온다.
		local clickCast = false
		local castTier = ClickTimeTiers[button]
		local winner, unitframeUnit
		local evalFrame = States.unitframe
]==] .. EVAL_SNIPPET .. [==[
		if (not winner) then
			return
		end
		-- A BLOCK or a tail wins with nothing to click, and which one it was is still an answer.
		if (not winner.clickbutton) then
			for i = 1, #bindings do
				if (bindings[i] == winner) then
					return nil, i
				end
			end
			return
		end
]==] .. RESOLVE_UNIT_SNIPPET .. BAKE_WINNER_MACROTEXT_SNIPPET .. ACTION_SLOT_SNIPPET
		.. CAST_BUTTON_SNIPPET .. [==[
		PROBE.Unit(unit)
		-- The winner's place as well, because the button no longer names it: the self and focus
		-- twins click the same button as their original.
		-- **대상도 같이 낸다.** 평범한 버튼으로 나가는 누름의 대상은 진짜 클릭 경로에서 맨이름
		-- `unit`으로 프레임에 얹히는데, 이 훅은 읽기만 하므로 그 자리가 없다. 여기서 안 내면
		-- 테스트가 겨눈 대상을 볼 방법이 감싼 버튼 쪽밖에 안 남는다.
		for i = 1, #bindings do
			if (bindings[i] == winner) then
				return slotButton or castButton, i, unit
			end
		end
		return slotButton or castButton, nil, unit
	]==]);

	--- The same door for the click-cast side. Run it **for the unit frame** (`RunFor`), which is
	--- what the real wrapper does -- `evalFrame` being the frame itself is the whole reason that
	--- path does not read the hover cache.
	---
	--- Answering `nil` is the fall-through: the wrapper leaves the button name alone and the click
	--- carries on into the frame's own handler. A test can read that answer, but only a real click
	--- can show the carrying-on, so that half stays uncovered.
	DebindPrivate.InstallSnippet(function(body)
		BindingDriver:SetAttribute("EvalClickCastFrame", body);
	end, [==[
		local n, mod = ...
		local info = ccframes[self]
		if (not info) then
			return
		end

		local byMod = ClickCastKeys[n]
		local bindings = byMod and byMod[mod]
		if (not bindings) then
			return
		end

		local clickCast = true
		local castTier
		local winner, unitframeUnit
		local evalFrame = info
]==] .. EVAL_SNIPPET .. [==[
		if (not winner or not winner.clickbutton) then
			return
		end
]==] .. RESOLVE_UNIT_SNIPPET .. BAKE_WINNER_MACROTEXT_SNIPPET .. [==[
		-- The winner's place as well, for the reason `EvalClickTimeKey` gives it: an original and the
		-- fallback behind it click one button at two units.
		for i = 1, #bindings do
			if (bindings[i] == winner) then
				return winner.clickbutton, i
			end
		end
		return winner.clickbutton
	]==]);
end

