local _, addon = ...;
addon.L = setmetatable({}, { __index = function(_, key) return key end });
local L = addon.L;

-- 색은 **클라이언트 색 이름**으로 쓴다(`|cnRED_FONT_COLOR:`). 날 hex는 애드온 고유색인
-- _MESSAGE_PREFIX 하나뿐이다 - 그것만 우리 것이고 나머지는 게임의 것이라, 게임이 색을
-- 바꾸면 같이 바뀌어야 맞다. 한때 같은 뜻에 hex와 색 이름이 섞여서, 빨강 하나가
-- 문자열마다 다른 빨강이었다.
L["_MESSAGE_PREFIX"] = "|cff3b9de3[Debind]|r "
L["ADDON_NAME"] = "Debind"
-- 여럿을 고른 채로 연 우클릭 메뉴의 제목. 이름을 나열하지 않는 이유는 DELETE_CONFIRM_MESSAGE_MULTIPLE
-- 쪽 주석에 있다. 아래 카운트와 낱말을 맞춘다 - 한 화면에서 같은 것을 두 가지로 부르지 않는다.
L["BULK_MENU_TITLE"] = "%d selected"
-- 목록 위 스트립. 고른 것이 둘 이상일 때만 뜬다 - 하나일 때는 행 강조가 이미 말했다.
L["BULK_SELECTED_COUNT"] = "%1$d selected (%2$d in this layer)"
-- The toggle in the portrait row. With it on, pointing at a row and pressing a key is the whole
-- act.
--
-- **It names the mode, not the act** ("Set Keys" before). What the toggle turns on outlives the
-- press, and a verb on a control that stays lit reads as a one-shot.
--
-- The client owns this concept for the action bars - `QUICK_KEYBIND_MODE`, "Quick Keybind Mode" -
-- and we deliberately do not take that string: ours is a different mode in a different window, and
-- borrowing the name would promise the game's. "Bind Mode" is still the client's own compound
-- (`QUICK_KEYBIND_MODE_BUTTON` reads "Quick Bind Mode"), so no word here is invented.
--
-- The second one is the overlay's button that sets what the mode holds. The toggle has no verb for the
-- mode being on: pressed then it does nothing, so its tooltip says the same two things in both states.
L["BIND_MODE"] = "Bind Mode"
L["BIND_MODE_STOP"] = "Done"
-- A key the mode holds for the action, said under the row's Key label. It names the button that sets it
-- (the first argument is `BIND_MODE_STOP`, so a rename follows) and what the action has until then (the
-- second, a key or `OVERVIEW_NO_KEY`).
L["LINE_TOOLTIP_BIND_PENDING"] = "Set when you press %1$s. Until then: %2$s."
-- **This used to be the client global `ESCAPE_TO_UNBIND`, and that was the wrong sentence in this
-- position.** The client hangs it off the very button being hovered (`QuickKeybindTooltip`), where
-- "this action" points at something. Ours is nailed to a standing overlay in the left column, so
-- "this" has nothing to point at. Worse, the reader most likely to be reading it is pointing at
-- nothing, which is the one state where Escape does not unbind anything at all.
--
-- So it names the condition instead of pointing, and it carries **both** of Escape's meanings. The
-- second one cannot be taken back, and [Cancel] is the only other place that says it exists.
--
-- **Two lines, because it is one key with two meanings and the reader has to pick theirs.** Run
-- together, the second half reads as a footnote to the first; broken at `|n` the two stand as a
-- pair, opening on the thing that tells them apart. `README.md` carries the same two facts as a
-- two-item list.
--
-- The cost, taken knowingly: the client global came out in the reader's own language for free, and
-- every locale now has to translate this. Korean and Russian read this English line until they do.
L["BIND_MODE_UNBIND_HINT"] = "If you are pointing at an action, Escape clears its key.|nIf you are pointing at nothing, Escape puts back every key you changed and turns the mode off."
L["BIND_MODE_CANCEL"] = "Cancel"
L["BIND_MODE_OVERLAY"] = "Point at an action on the right and press the key you want."
L["BIND_MODE_DESC"] = "Turns on a mode where whatever you press becomes the key for the action under your cursor. Selecting and the right-click menu pause while it is on."
-- **Each `_NONE_SELECTED` line names its own axis.** Two of them can stand in one tooltip, under
-- their conditions, and "No option is selected" twice does not say which is which.
L["BINDING_ERROR_BONUSBARS_NONE_SELECTED"] = "No action bar is selected."
L["BINDING_ERROR_BARTAKEOVER_NONE_SELECTED"] = "No action bar state is selected."
L["BINDING_ERROR_CONDITIONS_NEVER"] = "The conditions are impossible to meet."
-- **One state, two sentences, because the reader is looking at two different things.** Neither side
-- is wrong on its own: the reader wrote one ordinary condition, and what it cannot meet is the key.
-- "The conditions are impossible" would send them looking for a second condition that is not there.
--
-- **Beside the key, the condition is not "this".** The reader is looking at the key, so the sentence
-- says what the key can do and that something on the action rules it out.
L["BINDING_ERROR_KEY_RULED_OUT"] = "This key runs only when you click a unit frame, and a condition on this action rules that click out."
-- **Beside the condition, it is named as the reader set it.** `%s` is the mode they picked on that
-- unit row, so a rename carries into the sentence; the row they are looking at says which unit.
L["BINDING_ERROR_CONDITION_NEVER_ON_KEY"] = "%s never holds on this key: a left or right click with no modifier runs only when you click a unit frame."
L["BINDING_ERROR_FORMS_NONE_SELECTED"] = "No shapeshift form is selected."
L["BINDING_ERROR_GROUPS_NONE_SELECTED"] = "No group type is selected."
L["BINDING_ERROR_HOVER_NONE_SELECTED"] = "No kind is selected."
L["BINDING_ERROR_REACTIONS_NONE_SELECTED"] = "No reaction is selected."
L["BINDING_ERROR_ROLES_NONE_SELECTED"] = "No role is selected."
-- The same empty role beside frame types other than party and raid frames. A role is only measured
-- on those, so the action still runs over the rest, and this says which frames it loses.
L["BINDING_ERROR_ROLES_NONE_ON_GROUP_FRAMES"] = "No role is selected, so it does not run on party or raid frames."
L["BINDING_ERROR_UNITGROUPS_NONE_SELECTED"] = "No group option is selected."
-- The same two empty axes on Resolved Unit, with its box ticked. The codes differ from the two above
-- only in what the key does with the action (kept, since the box can run), **not in what the reader
-- is told**: a sentence that changes with the state of another box is one most readers never get
-- (2026-10-12, owner; `writing-user-facing-text.md`). The fix is the same either way.
L["BINDING_ERROR_REACTIONS_NONE_FALLS_BACK"] = "No reaction is selected."
L["BINDING_ERROR_UNITGROUPS_NONE_FALLS_BACK"] = "No group option is selected."
-- **The held keys are named because they are what the reader may still expect to work** (2026-10-04,
-- owner): they send an action that runs to another unit, and with no press of its own left there is
-- nothing to send. **It names the way out that is not changing a value back**, since the reader may
-- have meant to stop this action. What turning off keeps is not said: the checkbox already promises
-- the way back (2026-10-11, owner, as on `ACTION_DISABLED`). The two keys are the client's labels
-- (`ISSUE_FIXED_NAMES`).
L["BINDING_ERROR_NOTHING_RUNS"] = "This action runs neither on a plain press nor while you point at a unit, so it never runs, not even with the %1$s or the %2$s held. Turn it off if you don't want to use it."
-- The reader cannot fix the spell's name, so the sentence says what to do instead: pick another
-- row, or drop the condition. Neither half of the reason (macro conditionals, commas) is
-- something the window has ever spoken about.
L["BINDING_ERROR_KNOWN_NAME_UNPARSABLE"] = "This spell's name cannot be used in this condition. Pick another spell, or turn the condition off."
L["BINDING_ERROR_SPECS_NONE_SELECTED"] = "No specialization is selected."
-- The fourth of the *_NONE_SELECTED family, and the only one that is not about a condition: the
-- action itself has not been told which switch it works. Kept apart from the line below on
-- purpose. "You have not picked one" and "the one you picked is gone" send the reader to two
-- different places, and the second names a switch while this one has none to name.
L["BINDING_ERROR_SWITCH_NONE_SELECTED"] = "No Switch is picked. Until one is, this action does not run at all."
-- **META, because that is the word the reader has already seen on this key.** It is what the client
-- writes wherever the key is named (`META_KEY_TEXT`), including in the key this very line is about.
-- The Mac keyboard says Command, and naming it that would put a second word on one key.
--
-- **Unit frames, because that is where it fails and the only place it fails.** The same key on an
-- action that does not run over a frame works, so a line saying the key cannot be used would be
-- wrong twice over.
L["BINDING_ERROR_NOT_SUPPORTED_META_CLICK"] = "A mouse button with META held cannot be used on unit frames."
-- %s is the name the action carries: written into a macro body, or picked as what an on/off/toggle
-- action sets. **The issues that take an argument are this one and the ones below** -- an issue
-- about a condition shows up in the box it belongs to, and that box already says which condition.
-- These name something that has no box, so without the name there is nothing on screen saying
-- what to fix.
L["BINDING_ERROR_UNDEFINED_SWITCH"] = "There is no Switch named |cnHIGHLIGHT_FONT_COLOR:%s|r."
-- The tooltip's next line under the one above. %s is the Storage tab's name (`STORAGE_TITLE`). **"If"**: an action
-- that was accepted carries nothing that says it came with a snapshot.
L["BINDING_ERROR_UNDEFINED_SWITCH_HINT"] = "If the action came with a snapshot, add the Switch from that snapshot in %s."
-- The action menu's item for such an action: %1$s is the Switch, %2$s the Storage tab's name. The chat line is said
-- where no snapshot holds that Switch.
L["SWITCH_FIND_IN_STORAGE"] = "Find %1$s in %2$s"
L["SWITCH_NOT_IN_STORAGE"] = "No snapshot holds %s."
-- Takes the name for the reason above: a macro name also lives inside the action rather than in a
-- condition control.
L["BINDING_ERROR_MISSING_MACRO"] = "There is no macro named |cnHIGHLIGHT_FONT_COLOR:%s|r on this account or character."
-- The same shape for the two commands this client may not have, from a profile or string made
-- elsewhere. `%s` is the stored command name, which is all there is to show for one that is unknown.
L["BINDING_ERROR_UNKNOWN_PET_COMMAND"] = "This game has no pet command |cnHIGHLIGHT_FONT_COLOR:%s|r."
L["BINDING_ERROR_UNKNOWN_ACTION_BUTTON"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r does not press an action button."
L["BINDING_ERROR_UNKNOWN_FLYOUT"] = "This game has no flyout |cnHIGHLIGHT_FONT_COLOR:%s|r."
-- **What to do about it is the sentence**, since no condition fixes it: what the action does could
-- not be read, so a load turned it into a Broken Action (`SanitizeAction`). `%s` is the [Replace]
-- item's label, handed in so a rename there follows (`ISSUE_FIXED_NAMES`).
L["BINDING_ERROR_INVALID_ACTION"] = "What this action was saved with is broken, so it never runs. Use |cnHIGHLIGHT_FONT_COLOR:%s|r to give it something to do, or delete it."
-- Not an issue: being covered is why an action is not firing, the other axis (`Constants.lua` above
-- the issue outcomes), so this states what happened and stops there. The key itself still fires,
-- and leaving an outranked action in place is a choice the reader is allowed to make.
--
-- Two things it must not say. The coverage can come from several earlier actions at once
-- (`CheckUnreachableBindings` hands the whole set to `isCovered`), so sending the reader off to
-- look at one action points at something that may not exist. And this action may carry no
-- conditions at all, so any wording resting on the situations it was set up for is false for the
-- plainest case there is, two condition-less actions on one key.
--
-- "No matter what" is what the sentence turns on. Every action but the first is preceded by others,
-- which is what this line said before, and it was true of the healthy rows just as much.
L["BINDING_ERROR_UNREACHABLE"] = "This action never runs. No matter what, another action on this key gets there first."
L["BINDING_TITLE"] = "%2$s (%1$s)"
-- **The client's own names for these frames**, the ones its Edit Mode labels them with, so every
-- language gets them for free. Assigned here only, and the same for `FRAMETYPE_*` below.
L["BLIZZARD_UNIT_FRAMES_ARENA"] = HUD_EDIT_MODE_ARENA_FRAMES_LABEL
L["BLIZZARD_UNIT_FRAMES_BOSS"] = HUD_EDIT_MODE_BOSS_FRAMES_LABEL
L["BLIZZARD_UNIT_FRAMES_PARTY"] = HUD_EDIT_MODE_PARTY_FRAMES_LABEL
L["BLIZZARD_UNIT_FRAMES_PET"] = HUD_EDIT_MODE_PET_FRAME_LABEL
L["BLIZZARD_UNIT_FRAMES_PLAYER"] = HUD_EDIT_MODE_PLAYER_FRAME_LABEL
L["BLIZZARD_UNIT_FRAMES_RAID"] = HUD_EDIT_MODE_RAID_FRAMES_LABEL
L["BLIZZARD_UNIT_FRAMES_TARGET"] = HUD_EDIT_MODE_TARGET_AND_FOCUS
-- **It names a subject and not an action.** What is under it is every unit frame decision the
-- addon has, and not only the taking away.
L["UNIT_FRAME_SUPPORT"] = "Unit Frame Support"
-- **Not the client's `HELP_LABEL`.** That one is the game menu's entry into customer support, so the
-- same word would point somewhere else.
L["HELP_TOPICS"] = "Help"
-- The question mark on the portrait row, on the Overview tab and on the Switches tab both. **It
-- does not name the page either one opens**, because the window moves between pages on its own:
-- naming the landing page is a detail the reader passes through and a second place to keep it
-- current.
L["HELP_PORTRAIT_DESC"] = "Opens the help."
--- The second line of the (i) tooltip, under the topic's own title.
---
--- **Not the client's `CLICK_FOR_MORE_INFO`** ("Click for more information"). That line stands under
--- something the reader has already been shown, and here there is nothing above it but the title -
--- a question, with the answer still behind the click. "More" would be counting from nothing.
L["HELP_TIP_OPEN"] = "Click to read this help topic"
-- The two groups under `UNIT_FRAME_SUPPORT`.
--
-- **Not `Blizzard's`.** A possessive wants a noun behind it, and `Blizzard's Frames` reads as the
-- frames belonging to a company rather than as the ones the game ships.
L["FRAME_BLACKLIST_BLIZZARD"] = "Blizzard Frames"
L["FRAME_BLACKLIST_ADDONS"] = "Addon Frames"
-- **A name, because the rows above it are names.** It stands under `Grid2` and `VuhDo`, so it takes
-- the same shape they do; `Addons Not Listed Above` reads as a description in that column and
-- breaks the run.
L["LEAVE_OTHER_ADDON_FRAMES"] = "Any Other Addon"
L["CANNOT_OPEN_WITH_GAME_MENU"] = "Close the game menu first."
L["UI_ADDON_DISABLED"] = "Debind UI is turned off. Turn it on in the AddOns list to open the window."
L["COMPARTMENT_TOOLTIP_LEFT_CLICK"] = "Click to open Debind. The bindings overview is the left column."
-- The client's own two words for the flight styles: `MOUNT_JOURNAL_FILTER_FLYING` and
-- `MOUNT_JOURNAL_FILTER_DRAGONRIDING` (which reads "Skyriding" today). Both say what the **area**
-- allows, not what the reader is doing, so the values below say "Where" rather than "While".
L["CONDITION_ADVFLYABLE_NO"] = "Where skyriding is not allowed"
L["CONDITION_ADVFLYABLE_YES"] = "Where skyriding is allowed"
L["CONDITION_ADVFLYABLE"] = "Skyriding Allowed"
L["CONDITION_ACTIONBARS"] = "Action Bars"
-- **Our word: the client has none for these three together.** "Action Bar 1" was weighed and
-- dropped: a page and the stance bar change that bar too, and they are other conditions.
L["CONDITION_BARTAKEOVER"] = "Bar Takeover"
L["CONDITION_BARTAKEOVER_DESC"] = "What has taken over your main action bar, if anything."
-- **The client's own word**, and not "Normal" or "Default": a reader in a form stops at the first,
-- and the second reads as a default value. Assigned here only.
L["CONDITION_BARTAKEOVER_NONE"] = NONE
-- **Also the Keys Given Back value** (the settings screen), so the reader meets one name with one
-- meaning: neither one takes a pet battle in.
L["CONDITION_BARTAKEOVER_REPLACED"] = "Replaced Action Bar"
-- %s is `CONDITION_BONUSBAR`, the menu beside this one.
L["CONDITION_BARTAKEOVER_REPLACED_DESC"] = "While a vehicle, a possession or a quest replaces your whole action bar. What %s covers -- forms, stealth, skyriding -- is not included."
-- **The client's own name for the thing**, as `GIVE_BACK_PET_BATTLES` is. Assigned here only.
L["CONDITION_BARTAKEOVER_PETBATTLE"] = SHOW_PET_BATTLES_ON_MAP_TEXT
L["CONDITION_BONUSBAR"] = "Stance Bar"
L["CONDITION_COMBAT_NO"] = "While not in combat"
L["CONDITION_COMBAT_YES"] = "While in combat"
L["CONDITION_COMBAT"] = "Combat"
L["CONDITION_SWITCHES"] = "Switches"
L["CONDITION_SWITCH_NO"] = "When the Switch is off"
L["CONDITION_SWITCH_YES"] = "When the Switch is on"
L["CONDITION_EXTRABAR_NO"] = "When the Extra Action Button is not present"
L["CONDITION_EXTRABAR_YES"] = "When the Extra Action Button is present"
L["CONDITION_EXTRABAR"] = "Extra Action Button"
L["CONDITION_FLYABLE_NO"] = "Where flying is not allowed"
L["CONDITION_FLYABLE_YES"] = "Where flying is allowed"
L["CONDITION_FLYABLE"] = "Flying Allowed"
-- **The pair of `CONDITION_FLYABLE`, and the words have to keep them apart.** That one is about
-- the place and this one is about the reader, so it says "While" where the other says "Where".
L["CONDITION_FLYING_NO"] = "While not airborne"
L["CONDITION_FLYING_YES"] = "While airborne"
L["CONDITION_FLYING"] = "Airborne"
L["CONDITION_FORM_N"] = "Form %d"
L["CONDITION_FRAMETYPES"] = "Kind"
-- **두 반쪽을 다 말해야 한다.** 이 줄은 개체창 유닛 아래에도, Resolved Unit 아래에도 선다.
-- 앞 문장이 "어느 개체창이냐"를, 뒤 문장이 "이 개체가 그 개체창의 개체냐"를 답한다. 뒤를
-- 빼면 대상을 따로 고른 액션에서 상자를 켠 사람이 아무 일도 안 일어나는 것을 보게 된다.
L["CONDITION_FRAMETYPES_DESC"] = "Only the frame you are pointing at has a kind. When this unit is not the one on that frame, this does not hold the action back."
L["CONDITION_GROUP"] = "Group";
-- The negative is "Not Indoors" and deliberately not "Outdoors". The condition reads `IsIndoors()`
-- alone, so its false half is everything that is not indoors, which is a wider thing than the
-- client's Outdoors. Calling it Outdoors would be a claim the measurement does not make.
L["CONDITION_INDOORS_NO"] = "While not indoors"
L["CONDITION_INDOORS_YES"] = "While indoors"
L["CONDITION_INDOORS"] = "Indoors"
-- **The rows under it are spell names**, so the row names what is picked rather than describing a
-- state. The client has no noun for this (`Already Known`, `This spell is already known` are all
-- sentences), so the two words are ours.
L["CONDITION_KNOWN"] = "Known Spell"
L["CONDITION_KNOWN_YES"] = "While you know the spell"
-- The row names the spell it asks about, and the rows are a list to pick one from. A talent that
-- replaces a spell is its own row, which is the whole point of naming them.
L["CONDITION_KNOWN_VALUE"] = "While you know %s"
-- **Named for what is checked, like the rows around it** (2026-09-23, owner, after a UX review).
-- "Usable" was the first candidate and is what the action bar greys out for: out of mana, wrong
-- form. This asks something else, whether this press has any spell at all, for whatever reason:
-- not learned, none in this specialization, neither of a warlock's two there, or no resurrection
-- that fits the target.
L["CONDITION_SPELL_TO_CAST"] = "Spell to Cast"
L["CONDITION_SPELL_TO_CAST_YES"] = "While there is a spell to cast"
L["CONDITION_SPELL_TO_CAST_YES_DESC"] = "With no spell this action can cast on this press, the next action on the key takes it. Off, the key is kept and the press does nothing."
-- The rank menu, on a client whose spells come in ranks. **Not the client's `RANK`**: that one is
-- a guild rank, and its ruRU value ("Звание") is a title. The client's word for a spell's rank is
-- in `SHOW_ALL_SPELL_RANKS` ("모든 주문 등급 표시"), and the rows under this are the client's own
-- subtexts ("Rank 1").
L["SPELL_RANK"] = "Spell Rank"
L["SPELL_RANK_HIGHEST"] = "Highest Rank"
-- **The client's own word for the thing** (`TALENTS`), and the branches under it are named by the
-- client too: the class, the specialization, each hero tree and `PVP_TALENTS`. The reader has one
-- name for each of those already and a second one would put two names on one thing.
L["CONDITION_TALENT"] = "Talents"
-- The rows under each branch are talent names, so these two say what picking one does. A talent
-- the character has bought is *taken*, which is the word the client's own failure messages use.
L["CONDITION_TALENT_TAKEN"] = "While it is taken"
L["CONDITION_TALENT_NOT_TAKEN"] = "While it is not taken"
-- The same two, where the tooltip names the talents instead of standing under one.
-- The branch holding what other specializations carry. **It opens on what is stored, not on their
-- trees**: the menu offers the specialization being played, so these rows can be read and cleared
-- but nothing new can be put on them.
-- The client's own words for the thing (`HERO_TALENTS_LOCKED_1`), in the case a menu row is
-- written in rather than the banner's caps.
L["CONDITION_TALENT_HERO"] = "Hero Talents: %s"
-- **The heading over the one thing this menu can do about them.** It lists the specialization
-- being played, so talents set on another one have no rows here; the button under this is how they
-- come off without switching specialization.
--
-- **Classes are named too, and not for completeness.** A shared string carries the sender's own
-- specialization ids, so an imported action arrives holding a class this character will never
-- play, and switching specialization can never reach it.
L["CONDITION_TALENT_OTHER_SPECS"] = "Set on other classes and specializations"
L["CONDITION_TALENT_CLEAR_OTHERS"] = "Remove all"
-- **What the button does not touch is the half worth saying.** It reads as though it clears the
-- talent condition, and the rows above it are the ones the reader has been clicking.
L["CONDITION_TALENT_CLEAR_OTHERS_DESC"] = "Removes the talents set on every other class and specialization. What you set on the specialization you are playing stays."
-- The same block with nothing in it. **A line and not an empty space**: the reader came here to
-- find out whether anything is set elsewhere, and silence does not answer that.
L["CONDITION_TALENT_NO_OTHERS"] = "None"
-- **Three things a reader cannot see on the rows.** The condition is kept per specialization and
-- this menu writes the one being played, so the rows say nothing about the others; what that costs
-- them in another specialization is the second sentence; and both hero trees are offered, while
-- the game runs one of them at a time.
--
-- **The second sentence is the one nothing else says** (2026-09-22, owner). `Talents.Holds`
-- answers true where the condition has no entry for the specialization being played, so the action
-- runs there carrying nothing, and the axis beside it in the same menu goes the other way:
-- `SpecConditionHolds` answers false for a class it was not written for and the action does not
-- run. Two conditions that look alike in one menu and part on that is not something a reader
-- arrives at, and the one that passes is the one that surprises them. It was drafted as a help
-- page paragraph and belongs here instead, where they are standing when they pick a talent.
L["CONDITION_TALENT_DESC"] = "Only what you set here, on the specialization you are playing, is shown. In another specialization the action runs as though it carried no talent condition. Both hero talent trees are offered, and a talent in the one you have not chosen counts as not taken."
L["CONDITION_TALENT_VALUE_TAKEN"] = "While %s is taken"
L["CONDITION_TALENT_VALUE_NOT_TAKEN"] = "While %s is not taken"
-- The submenu that holds the four conditions too small to hold a row of the main list each. It
-- names no rule of its own, so it stays the plain word rather than trying to describe what is
-- inside it.
L["CONDITION_MISC"] = "Miscellaneous"
-- Not the client's `MOUNTS`. That word names the collection, and a menu titled with it reads as
-- a choice of which mount to summon; what this asks is whether the reader is on one.
L["CONDITION_MOUNTED_NO"] = "While not mounted"
L["CONDITION_MOUNTED_YES"] = "While mounted"
L["CONDITION_MOUNTED"] = "Mounted"
L["CONDITION_REACTIONS"] = "Reactions"
-- 게임의 낱말 그대로다: ROLE / TANK / HEALER / DAMAGER, 그리고 알 수 없을 때가 UNKNOWN.
-- 우리가 붙인 이름이 하나도 없어야 하는 자리다.
L["CONDITION_ROLE"] = "Role"
L["CONDITION_ROLE_DESC"] = "Only party and raid frames can tell you a role. Over any other frame, and when this unit is not the one on the frame you are pointing at, this does not hold the action back."
L["ROLE_TANK"] = "Tank"
L["ROLE_HEALER"] = "Healer"
L["ROLE_DAMAGER"] = "Damage"
-- **The client's own `NO_ROLE`**, and the fourth role rather than a failure to read one. It was
-- "Unknown", which says something about us: the addon always has the answer once the three headers
-- are up, so there is no unit it looked at and could not tell. What it names is a unit nobody has
-- assigned a role to. A frame that cannot be asked at all is a separate thing and never reaches
-- this value (`CONDITION_ROLE_DESC`).
L["ROLE_NONE"] = "No Role"
L["CONDITION_SHAPESHIFT"] = "Shapeshift"
L["CONDITION_SHAPESHIFT_DESC"] = "The name beside each number is what that number means for this character's class. On another class the same number is a different form, and a number with no name is one this class does not have."
-- The client's own word for the flight style (`ACCESSIBILITY_ADV_FLY_LABEL`,
-- `MOUNT_JOURNAL_FILTER_DRAGONRIDING`). Dragonriding is what it used to be called and is not what
-- a player reads today.
L["CONDITION_SKYRIDING_NO"] = "While not skyriding"
L["CONDITION_SKYRIDING_YES"] = "While skyriding"
L["CONDITION_SKYRIDING"] = "Skyriding"
-- **The number is the label and the name is a hint on it.** An action can be moved to a tab
-- several classes share, so every class is on the list and not only the one being played. Both
-- halves are the client's own words (`CLASS`, `SPECIALIZATION`).
--
-- **Plural like the rows around it** (`Talents`, `Units`): the row opens a list to tick, and a
-- singular here sat straight above `Talents` (2026-09-25, owner).
--
-- One specialization of each class has no name, so `NO_SPECIALIZATION` fills that row instead. It
-- is the specialization a character has before choosing one.
L["CONDITION_SPEC"] = "Classes/Specializations"
-- The tooltip lists several at once, where the menu row names the one thing it opens. The client
-- heads its own list the same way (`CLUB_FINDER_SPECIALIZATIONS`).
L["CONDITION_SPECS"] = "Specializations"
-- `%s` is the account layer's label (`SHARED_BINDINGS`), passed by the `CONDITION_SPEC` node.
L["CONDITION_SPEC_DESC"] = "Pick the specializations this runs in. Every class is listed because an action in the %s layer runs on characters of another one."
L["CONDITION_STEALTH_NO"] = "While not stealthed"
L["CONDITION_STEALTH_YES"] = "While stealthed"
L["CONDITION_STEALTH"] = "Stealth"
L["CONDITION_UNIT_DOES_NOT_EXIST"] = "When the unit doesn't exist"
L["CONDITION_UNIT_EXISTS"] = "When the unit exists"
L["CONDITION_LIFE"] = "Alive or Dead"
L["CONDITION_UNIT_GROUP"] = "Group"
L["CONDITION_UNITS"] = "Units"
L["CONFIRM_CURRENT_CHANGE_FIRST"] = "Confirm current change first."
L["CONVERT_TO_MACRO_TEXT"] = "Convert to a Custom Macro"
L["COPY_TO"] = "Copy to..."
-- 이동·복사 목록에서 지금 그 액션이 사는 탭. %s는 다른 줄과 **똑같은** 탭 이름이고, 뒤에
-- 붙는 표시만 그 줄을 가른다 - 이름을 갈아치우면 목록에서 그 탭의 자리를 잃는다.
L["CURRENT_TAB_SUFFIX"] = "%s |cnLIGHTGRAY_FONT_COLOR:(current)|r"
-- **`@@` is invited by our own help page and fails in silence here**, which is what buys it a line:
-- the box takes the game's conditional as written and checks no syntax, so a conditional that
-- cannot resolve simply reads false and the switch sits off. The reason comes with it because the
-- bare refusal reads as a typo.
--
-- **The example shows two groups on purpose.** The field goes to `SecureCmdOptionParse`, so the
-- whole grammar works, and a one-group example reads as the limit.
L["SWITCH_EDIT_VALUE_DESC"] = "The Switch is on while this is true, off while it is not. Checked each time you press a key that uses it.|n|nExample: |cnHIGHLIGHT_FONT_COLOR:[combat,nostealth]|r or |cnHIGHLIGHT_FONT_COLOR:[@tank,exists][combat]|r|n|n|cnHIGHLIGHT_FONT_COLOR:@@|r (two at signs) does not work here. The Switch is worked out before the press has a unit, so there is nothing for it to point at."
L["SWITCH_MODE_MACRO_CONDITIONAL_DESC"] = "On while a macro conditional you write is true, off while it is not (Example: |cnHIGHLIGHT_FONT_COLOR:[@healer,exists]|r)."
L["SWITCH_MODE_MACRO_CONDITIONAL"] = "Set automatically"
L["SWITCH_OFF"] = "Off"
L["SWITCH_ON"] = "On"
-- What a switch is, said once. The Switches tab's own tooltip prints it (`Window.PANELS`) and so
-- does the condition menu's switch group, which is handed this key explicitly
-- (`ActionMenuTree.lua`'s `Groups.Switches`), so no locale translates the same paragraph twice.
L["SWITCHES_DESC"] = "On/off Switches you can use as a condition on an action, or as a macro conditional in a Custom Macro (for example |cnHIGHLIGHT_FONT_COLOR:[$fishing]|r). You turn one on and off yourself, or set it to follow a macro conditional you write. Turning it with a key works even in combat."
L["SWITCHES"] = "Switches"
L["CUSTOM_TARGET_FAILED"] = "|cnHIGHLIGHT_FONT_COLOR:%1$s|r - |cnRED_FONT_COLOR:Failed to set from '%2$s'|r"
-- A press on a party or raid member whose name the game has not loaded yet. Nothing is set and the
-- custom target keeps what it held: a name is what it follows them by, and there is none to keep.
L["CUSTOM_TARGET_NAME_NOT_LOADED"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r - |cnRED_FONT_COLOR:Not set|r - their name has not loaded yet. Try again in a moment."
L["CUSTOM_TARGET_INVALIDATED"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r - |cnRED_FONT_COLOR:Cleared|r - it was held by group slot, not by name, and the group changed. Set it again."
L["CUSTOM_TARGET_SET_VOLATILE"] = "|cnHIGHLIGHT_FONT_COLOR:%1$s|r - Set to %2$s - held by group slot rather than by name, because the group changed during this fight. Set it again after combat and it will follow them."
-- The three lines a Set Custom Target press can fail with. `UnitWatch.lua` says which is which.
--
-- **None of them names a unit token.** A press carries `unitframe`, a value the addon writes for
-- itself, or falls back to the game's `mouseover`: the reader pointed at something and typed
-- neither. `CUSTOM_TARGET_FAILED` above does name it, because it is also reached from
-- `/deb custom1 <unit>`, where the value is the one the reader typed (2026-10-11, owner).
--
-- **Two of them are one cause split by combat**, because the limit is not the same one. In combat
-- the answer is bounded by which frames Debind is wired to; out of combat any frame resolves, and
-- what is left is a unit with no token to point at it again.
L["CUSTOM_TARGET_FRAME_NOT_OURS_IN_COMBAT"] = "|cnHIGHLIGHT_FONT_COLOR:Another addon|r|cnRED_FONT_COLOR: drives this unit frame, so a custom target cannot be set on it in combat|r"
L["CUSTOM_TARGET_UNSUPPORTED_UNIT_IN_COMBAT"] = "|cnRED_FONT_COLOR:In combat a custom target can only be set over the Player, Pet, Party/Raid, Boss and Arena unit frames|r"
L["CUSTOM_TARGET_UNSUPPORTED_UNIT"] = "|cnRED_FONT_COLOR:A custom target can only hold yourself, your pet, someone in your party or raid, an encounter boss, or an arena opponent|r"
L["DEFAULT"] = "Default"
L["DELETE_CONFIRM_MESSAGE"] = "Are you sure you want to delete |cnHIGHLIGHT_FONT_COLOR:%s|r?"
-- 여럿을 한꺼번에 지울 때. **이름 대신 개수로 묻는다** - 열몇 개를 나열하면 팝업이 화면을
-- 덮고, 몇 개만 적으면 나머지를 숨긴 채로 묻는 꼴이 된다.
L["DELETE_CONFIRM_MESSAGE_MULTIPLE"] = "Are you sure you want to delete |cnHIGHLIGHT_FONT_COLOR:%s|r?"
L["DELETE"] = "Delete"
-- 클라이언트가 이미 모든 언어로 갖고 있는 말이다. 여기서 한 번 받아두면 로케일 파일이
-- 없는 언어도 제 나라 말로 나온다.
--
-- 단축키 버튼과 행 툴팁이 **같이** 쓴다. 한때 행 툴팁만 따로 L["NOT_BOUND"]를 들고
-- 있었는데, 그러면 로케일이 손으로 옮긴 말과 클라이언트의 말이 같은 창 안에서 갈릴 수
-- 있었다 - 같은 뜻은 한 군데서만 나와야 한다.
L["OVERVIEW_NO_KEY"] = NOT_BOUND
-- What a menu title says after the one thing it names: how many more are in it. The key group menu
-- names the first action, and the action menu over several layers names the broadest one.
-- **Not a total** - the one being named is not counted again, so a key with two actions reads
-- "Charge +1".
--
-- A sign and a number and nothing else, because it sits beside a name, and anything wordier takes
-- characters from that name.
L["OVERVIEW_KEY_HEADER_MORE"] = "+%d"
-- 이 열은 접히지 않으므로 빈 자리가 늘 보인다. "비었다"가 아니라 **무엇을 하면 채워지는지**를
-- 말한다 - 오른쪽 목록의 빈 문장들과 같은 규칙이다.
L["OVERVIEW_EMPTY"] = "No key is bound yet. Give an action a key on the right and it turns up here."
-- The row every condition group opens with, and the one at the top of Units that covers all of
-- them. **It describes application, not storage** (review, 2026-09-22): most groups clear the
-- value when it is picked, the per-unit ones keep what was picked and stop applying it, and a word
-- like "Not set" or "Unused" would be false for the second kind.
--
-- **Not "Any".** That claims something about the game rather than about the setting, so it has to
-- read true against whatever the list under it holds -- and over the spell list of Known Spell it
-- reads as "any spell".
--
-- `All` stays on the Units one because that row has no values beside it to be read against, only
-- the unit submenus under it, each carrying an `Off` of its own.
L["DISABLE"] = "Off"
L["DISABLE_ALL"] = "All off"
L["EDIT_MACRO"] = "Edit this Custom Macro"
L["ERROR_MESSAGE_CANNOT_SET_CUSTOM_TARGET_IN_COMBAT"] = "Cannot set a custom target by command while in combat."
L["EXCLUDE_PLAYER_DESC"] = "An action aimed at one of the targets below goes to whoever in your group holds it, and a ticked one never resolves to you. These targets stand only while exactly one member holds them, so excluding yourself is how a tank aims at the other tank."
-- Taken from the client as `BLIZZARD_UNIT_FRAMES_*` are, except the two it has no name for.
L["FRAMETYPE_ARENA"] = HUD_EDIT_MODE_ARENA_FRAMES_LABEL
L["FRAMETYPE_BOSS"] = HUD_EDIT_MODE_BOSS_FRAMES_LABEL
L["FRAMETYPE_GROUP"] = "Party/Raid Frames"
L["FRAMETYPE_PET"] = HUD_EDIT_MODE_PET_FRAME_LABEL
L["FRAMETYPE_PLAYER"] = HUD_EDIT_MODE_PLAYER_FRAME_LABEL
L["FRAMETYPE_TARGET"] = HUD_EDIT_MODE_TARGET_AND_FOCUS
L["FRAMETYPE_UNKNOWN"] = "Others"
L["GENERAL"] = "General"
L["GROUP_NONE"] = "When not in a group";
L["GROUP_PARTY"] = "When in a party";
L["GROUP_RAID"] = "When in a raid";
-- The last line on a spec tab that is not the one being played. The line above it states the
-- layer's precedence in the present tense, which is not true while the layer is out of play; this
-- says when it starts being true.
--
-- **No verb for entering the specialization.** "Switch to it" and the like read equally well as
-- "click this tab" -- which is what the reader's cursor is on and what they are about to do -- and
-- that reading is false, since clicking does not make the layer apply. A state ("when you're in
-- this specialization") cannot be read the second way.
L["INACTIVE_SPEC_DESC"] = "Keys you put here start working when you're in this specialization."
L["INACTIVE_SPEC_LABEL"] = "%s (Inactive)"
-- **Named for what it does to the action, beside Delete, which is the other way to stop one.** What
-- turning off keeps is left out: a checkbox already promises the way back, and the tooltip's one job
-- is the key, which several actions can share.
L["ACTION_DISABLED"] = "Turn this action off"
L["ACTION_DISABLED_DESC"] = "The action stops running. The key goes to the next action on it, and when every action on it is off, back to whatever WoW has bound to it."
L["KEY"] = "Key"
--- The dialog that asks for one key, for one action or one set of them (`Frames/KeyAssign.lua`).
---
--- **The title is the instruction**, which is what the other three dialogs in this window do -
--- "Bring in - %s", "Paste a Debind string", `EXPORT_COPY_TITLE`. Each of them names the act the
--- reader came to perform. `KEY_BINDING` stood here first and was the odd one out: the client's word
--- for the settings *category*, a noun where the neighbours are all verbs, saying nothing about what
--- pressing something now would do.
---
--- **And it does not name the target**, because the dialog shows it - the actions about to get the
--- key are listed under this line with their icons, the way every other list in the addon draws an
--- action. Saying "for Wrath +2" in a sentence was the version that had to stand in for showing
--- them.
L["KEY_CAPTURE_TITLE"] = "Assign a key"
--- **The middle clause is the one that earns its place.** That mouse buttons and the wheel are keys
--- here is where this addon parts company with the game's own keybinding panel, which will not take
--- them - so a reader who knows that panel does not try, and nothing else on screen says otherwise.
---
--- The last clause is the rule that cannot be guessed at all: those are read where they land, and
--- landing anywhere else does whatever it always does. The keyboard has no such condition and the
--- line does not raise one - saying it works anywhere only made the reader wonder why it was worth
--- mentioning.
L["KEY_CAPTURE_DESC"] = "Press any key to assign it - mouse buttons and the wheel included, but those only count over this window."
--- The key the set is on today, said once over the whole list. **A label, not a sentence**, because
--- what follows it is the value - which is also what [Unbind key] is talking about, so the button
--- being lit or dead has something on screen to point at.
L["KEY_CAPTURE_CURRENT_KEY"] = "Current key:"
--- What the line above says when the actions being asked about are **not all on the same key**. It
--- is the state a hand-made selection can be in and a key group never is, so it arrived with this
--- window being opened on more than a key group.
---
--- **Not the first one's key.** The rows are listed right underneath, so naming one of several keys
--- is the window contradicting itself in the space of two lines.
---
--- Deliberately not a count. "3 keys" invites the reader to work out which three, and the answer to
--- that is the list below - what this line has to say is only that there is no single answer.
L["KEY_CAPTURE_CURRENT_KEY_MIXED"] = "More than one"
--- The caption over the list. **It reads for one action and for twelve** - a set on one key is the
--- ordinary case here, so "this action" would be wrong more often than not.
L["KEY_CAPTURE_TARGETS"] = "Applies to these actions:"
--- Only when the set is longer than the dialog will draw. **The cap is what this is for**: a key
--- group has no ceiling the addon can name, and a dialog that grows with it walks off the screen.
--- Everything counted here is still getting the key - the line says what is not being drawn, not
--- what is being left out.
L["KEY_CAPTURE_MORE"] = "...and %d more"
--- A row's right-click item. **Same three words as the heading's** (`KEY_HEADER_SET_KEY`), because
--- the act is the same one and the same dialog opens; what differs is how much of the column it
--- reaches, and that is said by where the reader clicked and by the tooltip below. Two keys and not
--- one, so the two tooltips can never be made to share a sentence they only half fit.
L["ACTION_SET_KEY"] = "Assign a key"
-- The same item on a row that arrived and has not been accepted. **Giving one a key accepts it**
-- (`DebindFrameMixin:SetActionKey`), which the reader had no way of knowing before pressing.
--
-- **Both halves are the neighbouring items' own labels, passed in** (`%1$s` is `ACTION_SET_KEY` on a
-- row and `KEY_HEADER_SET_KEY` on a heading, `%2$s` is `APPROVE_IMPORT`). They are the act's name
-- at every scope it is offered at (2026-08-23, owner), so this must not read as a different
-- operation, and a rename of either item follows here.
--
-- **`&`, and it is doing a different job from the client's** (2026-08-23, owner). The client keeps
-- the ampersand for pairs of nouns ("Dungeons & Raids") and spells the word out on a button that
-- does two things ("Save and Exit"). In a menu the two halves have to be told apart at a glance
-- from the item above, which is the first half on its own - the ampersand is the mark that reads as
-- a join before the words are read at all.
L["ACTION_SET_KEY_ACCEPT"] = "%1$s & %2$s"
--- **The one thing this has to say is what happens to the rest.** A key's actions are told apart by
--- conditions, on purpose - so a row walking off to its own key produces no issue and nothing on
--- screen that looks wrong. The reader finds out later, when two keys each do half of
--- what one key used to do.
---
--- **It is not written as a mistake**, because it is not one: giving one condition its own shortcut
--- is a thing people mean to do. It is written as what happens, and the reader decides.
---
--- **It does not describe the dialog.** The opening line used to say "the key you press", which is
--- wrong twice over - the answer can be a mouse button or the wheel, and it can be [Unbind key],
--- which presses nothing and still takes this action out of the set. How the key is given is the
--- dialog's own line to say (`KEY_CAPTURE_DESC`); this one says who it is given to.
---
--- **One string for two lists, and the conditional is what makes that possible.** It is read from
--- the overview's rows, where the set is drawn under one heading, and from the bin's, where the list
--- is one layer in name order and nothing says a key can carry several actions at all. "If this
--- action is part of a set on one key" carries its own premise, so it introduces the fact for the
--- reader who cannot see it and merely points at it for the reader who can.
---
--- Three earlier wordings assumed the overview and read as a non-sequitur in the bin: "the ones it
--- is listed with" (names the wrong rows there), "only this one moves" (nothing moves there), and
--- opening on "this action alone", which answers a question that list gives nobody a reason to ask.
---
--- It is also right that the clause is conditional rather than flat. Most actions are alone on their
--- key, and announcing what happens to "the others" every time describes a situation the reader is
--- usually not in.
---
--- "Group" is not available for any of it: in this window that word is the party/raid kind
--- (`CONDITION_GROUP`).
L["ACTION_SET_KEY_DESC"] = "Sets the key for this action.|n|nIf this action is part of a set sharing one key, only this action changes - the rest keep the key they are on. Both keys still work; they just stop working as one."
-- The same item on a row that arrived, where the line above is **false**: "both keys still work" is
-- what happens between two sets of the reader's own, and the set this one is leaving is pending - so
-- its key does nothing at all.
--
-- **And the warning does not come back in another form** (2026-08-23, 소유자). It is there above
-- because a set of the reader's own comes apart with nothing to show for it until both halves fire.
-- What is left behind here is drawn in the arrival's blue and is still sitting on screen, so the
-- reader is told by the list rather than by a sentence.
L["ACTION_SET_KEY_ACCEPT_DESC"] = "Sets the key for this action and takes it: it starts working on that key."
--- Asked when the key that was pressed is already carrying something.
---
--- **The count is what this dialog is for.** The walk behind it reaches every layer this character
--- has, so some of what is being counted can be off screen right now - another specialization's, or
--- hidden by the "only what came in" switch. Saying the number before the choice is how that is paid
--- for, the same way "Accept all %d" pays for reaching past the screen.
---
--- **It used to say "counting every specialization of this character", which drew the line in the
--- wrong place.** Those eleven layers are not all this character's: two of them belong to the class
--- and one to the account (`EnumerateAllProfileLayers`), so an action counted here can be one that is
--- on that key for every character the reader has. Naming specializations made the sentence sound
--- like the reach stopped at this character, and the answer beside it takes the key away from
--- whatever is counted - which is where that mattered. It now says what the number is: everything
--- that key does here. Who else that touches is `KEY_GROUP_CONFLICT_SHARED`'s line, and only when
--- there is somebody.
---
--- Numbered placeholders because two of them are strings; the rule is in
--- `writing-user-facing-text.md`.
L["KEY_GROUP_CONFLICT"] = "|cnHIGHLIGHT_FONT_COLOR:%2$s|r already has |cnHIGHLIGHT_FONT_COLOR:%3$s|r on it - everything that key does on this character, whichever specialization |4it belongs:they belong; to.|n|nWhat should happen to |4it:them; when |cnHIGHLIGHT_FONT_COLOR:%1$s|r moves there?"
--- Added under the question when any of the ones being counted lives in a shared scope.
---
--- **Only then, because most of the time it is not true**, and a dialog that warns about other
--- characters every time teaches the reader to stop reading it. The test is the layer's own
--- `isCharacterSpecific`.
---
--- **It does not name the button.** Spelling out what [Overwrite] says leaves this sentence pointing
--- at something that is not there the day that word changes, and a line here has already died that
--- way. "Taking the key from them" is the same act named by what it does.
L["KEY_GROUP_CONFLICT_SHARED"] = "Some of them are your other characters' as well - they are on that key there too, and taking the key from them takes it everywhere."
--- **Not a compromise, and not a warning.** Several actions on one key, told apart by conditions, is
--- what this addon is for - so the answer that puts the two sets on one key needs no caveat.
---
--- **It said "Keep both", and before that "Merge", and it is back to `Merge` because the objection
--- that killed it stopped being true.** That objection was that nothing is combined -- the two sets
--- simply both sat on the key with their conditions telling them apart, because what arrived was
--- parked on a key of its own. It is not parked anywhere now: accepting moves it onto `(key, nil)`,
--- the reader's own group, and `RenumberKeyGroup` ranks the two as **one** group, 1..n
--- (`building-export-import.md` 12절). Combining is exactly what happens.
---
--- The other half of that objection was that the client does not use the word. That test answers
--- "is there a word here to reuse", and it was being read as "would a reader know this one" -- which
--- it does not answer at all. Somebody who plays this game has merged a save, a profile and an addon
--- config, and `Merge` costs them nothing to read (2026-08-23, owner).
---
--- **And it says what `Keep both` could not.** "Both" names the outcome and leaves the mechanism to
--- the tooltip; the mechanism is the part the reader has to picture, because from here on the two
--- move as one and the order between them is a thing they own.
L["KEY_GROUP_CONFLICT_KEEP"] = "Merge"
--- On the button, because **the two answers to this question are the two most expensive things in
--- the window** and a word each is not enough for either. One of them takes bindings off keys.
---
--- What this one adds is the part nobody expects: **the order becomes a decision**. A key runs down
--- its list and fires the first action whose conditions match, so two sets landing on one key means
--- the ranking now decides between them - and nobody chose that ranking, it fell out of the two sets
--- having been written at different times.
---
--- That both sides are kept is the label's line and is not repeated here, the same trim "the key you
--- press" got. **Where the order is changed is not named either**: spelling out a tab or a menu is a
--- sentence pointing at something that can be renamed out from under it.
L["KEY_GROUP_CONFLICT_KEEP_DESC"] = "Pressing the key then runs down the list until something matches, so which one goes off depends on the order they land in - and that order is yours to change."
--- **The client's own verb for this, and the reader met it a moment ago** - the game calls taking a
--- key off "unbind" (`UNBIND`), it is what the button on the key capture dialog says, and it names
--- exactly what happens to these: they lose the key and nothing else.
---
--- It said "Overwrite" for a while, which is not a client word either (the one place the game names
--- that idea, `TUTORIAL_PERKS_PROGRAM_OVERWRITE_FROZEN_ITEM`, reads "Replace") and which overstates
--- what happens - it sounds like a delete, and nothing is deleted.
---
--- **This pair was rejected once and is back on purpose.** The objection was that the two buttons
--- answer different questions - this one says what happens to the occupants, its partner describes
--- what the key ends up holding - and that is still true. It was accepted because the pair that
--- replaced it had the same fault ("Merge" is an end state too) while spending two words the client
--- does not use, and because the wording that would have fixed the axis reads as [Cancel] beside a
--- button that unbinds. The mismatch is the cheaper fault; `building-export-import.md` has the line.
L["KEY_GROUP_CONFLICT_UNBIND"] = "Unbind them"
--- Two things the label cannot say: **how far it reaches** and **what it does not do.**
---
--- The reach, because the count above is every layer this character has and some of those rows are
--- not on screen - another specialization's, or filtered out. The reader is answering about things
--- they cannot see, which is the same debt the prompt's number is paying.
---
--- And **what it cannot put back.** Nothing is deleted, and each of them can be given a key again --
--- but they stop being one set, and which ones belonged together is not written down anywhere. The
--- half-sentence this used to be read as "you can undo this", which is false for the part that
--- matters. Saying it here rather than in the label keeps the button one act long.
L["KEY_GROUP_CONFLICT_UNBIND_DESC"] = "All of them, not just the ones you can see - the count above is every layer this character has. Nothing is deleted: each one ends up with no key at the bottom of the list, where you can give it one again. They stop being one set, though, and nothing records which ones went together."
--- The heading's tooltip, the second of its two gesture lines. **It exists because the gesture it
--- names is the one thing on this bar that nothing points at**, and since the row menu stopped
--- offering the set's own items there is no other way in to them.
---
--- **Folding is not mentioned, and that is the rule rather than an omission.** Not knowing it costs
--- the reader nothing: the column opens expanded, so a fold they never discover leaves every action
--- and every operation reachable. Not knowing the right-click costs them the whole menu. The bar's
--- end cap is Blizzard's own collapse art besides, so the visible half teaches itself.
---
--- "under this heading" rather than "on this key", because the heading over the actions with no key
--- stands over no key - and because that is the phrase the item's own tooltip uses
--- (`KEY_HEADER_SET_KEY_DESC`). One set, one way of naming it per screen.
L["KEY_HEADER_TOOLTIP_INSTRUCTION"] = "Right-click for what can be done to everything under this heading."
--- The heading's other gesture line. **"select" and "under this heading" are both already on this
--- screen**: the first is how the row's tooltip names the same click
--- (`LINE_TOOLTIP_INSTRUCTION_MESSAGE1`), the second is how the line above names the same set. One
--- act and one set, one wording each per screen.
L["KEY_HEADER_TOOLTIP_SELECT"] = "Left-click to select everything under this heading."
--- What the greyed key name in the column means, said once for the whole group. **The outcome and
--- not the cause**: a group is grey because every action in it is turned off, because they all
--- belong to a specialization you are not in, or, with `giveBackWhenNoActionRuns` on, because none
--- of them can ever run, and the causes can be mixed in one group. Each row says its own
--- (`LINE_TOOLTIP_NOT_RUNNING_DISABLED`, `LINE_TOOLTIP_SPEC_INACTIVE`, an issue's mark). All of them
--- do the same thing to the key, which is what this sentence is about.
---
--- **A group whose actions can never run is not grey with that option off.** The key is held then
--- and does not go anywhere; that nothing comes out of it is the mark's to say.
---
--- **"whatever WoW has bound to it" is the phrase the switch that causes this already uses**
--- (`ACTION_DISABLED_DESC`). One thing, one wording per screen.
L["KEY_HEADER_TOOLTIP_KEY_LEFT_TO_GAME"] = "Nothing here is running, so this key is left to whatever WoW has bound to it."
--- The same slot for an arrival group. **"reaches no key until you accept it" is
--- `LINE_TOOLTIP_IMPORTED`'s own wording**, for the same reason.
---
--- It is said instead of the line above and never beside it: an arrival sitting on a key the reader
--- already uses reaches no key while that key is very much still theirs, and a sentence about where
--- the key goes would be answering about somebody else's group.
L["KEY_HEADER_TOOLTIP_NOT_ACCEPTED"] = "Nothing here has been accepted yet, so it reaches no key."
--- The heading's item. **The words are `ACTION_SET_KEY`'s** - the act is the same and the same
--- dialog opens - and how much of the column it reaches is left to the tooltip.
---
--- **The scope is not in the label, and the reason is width.** "Everything under this" was tried
--- here and the menu came out wider than the bar it hangs off: a context menu takes the width of its
--- longest line, and this menu has two lines and no third to hide behind. What pays for the short
--- label is **the position and the title above it** - the reader right-clicked the set's own bar,
--- and the title names that set by what is in it.
---
--- **The act is named the way the window it opens names itself** (`KEY_CAPTURE_TITLE`). The press
--- lands in that dialog, so a reader who takes the item and a reader who reads the title are being
--- told the same thing. Separate keys on purpose - if that dialog is ever renamed, whether this
--- follows is a decision, not a rename that happens to it.
L["KEY_HEADER_SET_KEY"] = "Assign a key"
--- The heading's import items.
---
--- **A heading stands over rows nobody picked**, and what is waiting under it can be five scattered
--- through twelve that are already the reader's - so the item has to say what it is about to gather.
--- Where the reader chose the target by hand the count is theirs already and the plain label reads
--- better, which is why the row and bulk menus keep `APPROVE_IMPORT` / `REJECT_IMPORT`.
---
--- **It names the state and does not point.** "Accept these 5" was written first and contradicts
--- itself over a heading with twelve rows under it: "these" claims the rows, the number is a
--- fraction of them, and the label cannot say which fraction. "Still waiting" is the subset itself,
--- and it is the phrase this screen already uses for it (`APPROVE_ALL_IMPORT_DESC`).
---
--- **Not the strip's "Accept all %d".** That one reaches the whole profile, and "all" is exactly the
--- word that would make this promise more than it does: these take what is drawn under this one
--- heading and nothing else.
---
--- **A singular of its own**, because "the 1 still waiting" is not English and falling back to the
--- bare `APPROVE_IMPORT` would put the pointing problem back - over twelve rows, a label with no
--- count in it reads as all of them.
L["KEY_HEADER_APPROVE"] = "Accept the %d still waiting"
L["KEY_HEADER_APPROVE_ONE"] = "Accept the one still waiting"
L["KEY_HEADER_REJECT"] = "Reject the %d still waiting"
L["KEY_HEADER_REJECT_ONE"] = "Reject the one still waiting"
--- The other end of the axis, over the same set. **The words are `UNBIND`'s**, for the reason the
--- item above shares its words with the row's: the act is the same, only the reach differs, and the
--- reach is the tooltip's to carry.
---
--- **The scope is not "this group".** `Group` is this window's word for a party or a raid
--- (`CONDITION_GROUP`, `UNITGROUP_NONE`), and a set sharing one key is not a thing the profile keeps
--- either (`building-export-import.md` 12절). "under this heading" is what the item above
--- says and is what this screen has to name it by.
---
--- **The set coming apart is not said here.** `UNBIND_SCATTERS_CONFIRM` stands in front of the press
--- with the number it actually found, and a tooltip written once cannot name that number.
L["KEY_HEADER_UNBIND"] = "Unbind key"
L["KEY_HEADER_UNBIND_DESC"] = "Takes the key off every action under this heading, in one go. That includes any in specializations you are not in."
--- **This is where the label's missing half went, so the first line has to carry it**: one key, the
--- whole set, at once.
---
--- **The tail is the part the reader cannot check** (2026-08-23, 소유자). It read "folded or not, and
--- however many of them there are", which answers a hazard nobody has: a folded heading is still
--- that heading, and the count is not a danger. What is actually out of sight is that the set is
--- collected from every layer this character has, so a specialization they are not in changes too.
---
--- No warning about the set coming apart, which is the row tooltip's job. From here there is no one
--- row on offer - the heading cannot pick one out - so the sentence would be describing something
--- this menu cannot do.
---
--- **That it accepts what is waiting is the arrival's line, not this one.** Deciding a key is that
--- decision and the badge comes off with it (`UpdateActions`), but **this item is on every
--- heading** - saying it here teaches a vocabulary to everyone who has never taken a string from
--- anybody. The heading that arrived has a string of its own, and a label that says it out loud.
---
--- It said "the key you press" too, and that is wrong here for the reasons it was wrong there: the
--- answer can be a mouse button or the wheel, and [Unbind key] presses nothing and still settles
--- the whole set. How the key arrives is `KEY_CAPTURE_DESC`'s line.
L["KEY_HEADER_SET_KEY_DESC"] = "Sets one key for every action under this heading, in one go - including any in specializations you are not in."
-- The same item over a heading that arrived. **Nothing is left behind here**, which is the one way
-- it differs from the row's: the press takes the whole set, so there is no half still pending to
-- warn about. The reach is still what the label cannot say.
L["KEY_HEADER_SET_KEY_ACCEPT_DESC"] = "Sets one key for every action under this heading and takes them all, in one go - including any in specializations you are not in."
L["LIFE_ALIVE"] = "Alive"
L["LIFE_DEAD"] = "Dead"
L["UNITGROUP_NONE"] = "Not in my group"
L["UNITGROUP_PARTY"] = "In my party"
L["UNITGROUP_RAID"] = "In my raid"
L["LINE_TOOLTIP_CONDITION_LABEL"] = "%s:"
-- Under the issue mark's title (`ORDER_FLAG_ISSUE`). **What every issue costs the action**: one is
-- left out of the key and the next action takes the press, another keeps it with a part not
-- running, and both come to the action being skipped (owner, 2026-10-07). **Not "press"**: a click
-- on a unit frame does not read as one.
L["MARK_TOOLTIP_ISSUE_DESC"] = "Because of this, the action is sometimes or always skipped."
-- The conditional mark's tooltip. **It says a condition exists and never which one** -- the row's
-- own tooltip draws every condition with its value, and repeating one of them here would put the
-- same setting on screen twice with nothing saying which is the whole list.
-- **One line in every state.** On an action with the Resolved Unit box ticked the line is not the
-- whole truth (a press the box covers runs on you when that row fails), and a second line used to
-- say so there; it was taken out because a line that appears only in one state is one most readers
-- never get (2026-10-12, owner; `writing-user-facing-text.md`). The box's own tooltip says it.
L["MARK_TOOLTIP_CONDITIONAL"] = "Runs only while the conditions set on it hold."
-- The same for the mark on a key's heading. **It says that actions under it have a problem and never
-- which**: the heading cannot say which action each problem belongs to, and the row's own mark does.
-- "Some actions", since it can be more than one (owner, 2026-10-07).
L["MARK_TOOLTIP_GROUP_ISSUE_DESC"] = "Some actions under this heading are sometimes or always skipped."
L["MARK_TOOLTIP_GROUP_ISSUE_INSTRUCTION"] = "Look over those actions to see what is wrong."
-- Sits directly under the key line, because the key is what it qualifies: that line says which key
-- it has, this one says that key does nothing yet.
--
-- **It is the only thing in the tooltip that says so.** The title used to carry the badge as a
-- colour and no longer does, so if this sentence goes the tooltip stops mentioning it at all.
--
-- No source and no date, though the action carries the key it arrived on. Reading either of those means
-- reading `DebindStorage`'s saved variables, and that addon is load-on-demand - a tooltip that says
-- where a string came from only after some other window has been opened is worse than one that
-- never claims to.
L["LINE_TOOLTIP_IMPORTED"] = "Came in from a snapshot. It reaches no key until you accept it."
-- 한때 "and set its key"가 붙어 있었다. 그 시절에는 행을 고르면 왼쪽 열이 그 액션의 상세
-- 패널이 되고 거기서 키를 걸었다. 지금 왼쪽 열은 키보드 사영이라 보여주기만 하고, 키는
-- 목록 위의 [키 지정] 모드에서 건다 - 좌클릭은 고르는 것이 전부다.
--
-- 그 모드를 여기서 가리키지 않는 이유는, 가리키려면 버튼 글자(BIND_MODE)를 이 문장에
-- 복사해 넣어야 하고 그러면 버튼 이름을 바꾸는 날 이 줄이 없는 버튼을 가리키게 되기
-- 때문이다. 방금 죽은 문장이 정확히 그렇게 죽었다.
--
-- 수식어는 **한 줄로 붙여 둔다.** 따로 세우면 안내 줄이 셋이 되는데, 저것은 이 줄이 말한
-- 좌클릭의 뒷말이지 다른 조작이 아니다. 좌클릭 줄이 짧아져서 자리도 났다.
--
-- **이 줄이 다중 선택을 알리는 유일한 자리다.** 한때 같은 말을 하는 도움말 풍선
-- (TIP_MULTI_SELECT)이 통 아래에 떴는데, 이 줄이 그 말을 하게 된 뒤로는 묻지도 않은 사람을
-- 한 번 붙잡는 값이 남지 않아 풍선 쪽을 지웠다. 그러니 이 문장에서 수식어를 덜어내면
-- CTRL/SHIFT-클릭을 알리는 곳이 UI에 하나도 없어진다.
L["LINE_TOOLTIP_INSTRUCTION_MESSAGE1"] = "Left-click to select this action. Hold CTRL or SHIFT while clicking to select more than one."
-- In bind mode, pointing at the row shows this alone in place of the two lines above
-- (`DebindLayerRowMixin:OnEnter`). **It has to say something other than BIND_MODE_OVERLAY**, which
-- tells the reader to point at an action; whoever reads this line is already pointing, and one
-- question is left.
L["LINE_TOOLTIP_INSTRUCTION_BIND"] = "Press any key, mouse button or the wheel to give it to this action."
L["LINE_TOOLTIP_INSTRUCTION_MESSAGE2"] = "Right-click for more options."
-- Under the numbers, the way the unreachable line sits under the key: the action is set up right
-- and this says only that the world is not the one it asked for.
L["LINE_TOOLTIP_SPEC_INACTIVE"] = "You are on a different specialization, so it does not run."
-- **The two lines the talent condition needs beyond naming talents.** A talent set on another
-- class or specialization does nothing here and has no row in the menu, so without these the
-- action reads as carrying less than it does.
--
-- **Each is a sentence about the action**, not a value: written as a value under the talent lines,
-- it read as that talent being taken over there (2026-09-19, owner).
L["LINE_TOOLTIP_TALENT_ALSO_OTHERS"] = "Other classes and specializations have talents of their own set."
L["LINE_TOOLTIP_TALENT_ONLY_OTHERS"] = "Talents are set on other classes and specializations only, so none of them apply here."
-- The same, for an action stored on another character or specialization (the Storage tab, and an
-- Overview row of another specialization's layer), where "here" would be the one being played
-- rather than the one the action is for.
L["LINE_TOOLTIP_TALENT_ONLY_ELSEWHERE"] = "Talents are set on other classes and specializations only."
-- Under the Cast Options lines, the way the line above sits under the specialization numbers. **Not
-- an issue**: the reader asked for this, so it says why the action does not run and nothing asks
-- them to change it.
L["LINE_TOOLTIP_NOT_RUNNING_DISABLED"] = "This action is turned off."
-- What fits named, and the rest left unnamed. **"and others" rather than "and 3 more"**: what the
-- line names is specializations of this character's class and whole classes otherwise, so a number
-- after it would be counting two different things at once. The client says it the same way where
-- it has its own label baked in (`BOSS_INFO_STRING_MANY`, "Boss: %s and others").
L["LINE_TOOLTIP_SPEC_OVERFLOW"] = "%s and others"
L["LOGIN_MESSAGE"] = "Run the /deb slash command to open the UI."
-- Under a side tab's title, where its layer is. The account's layers as the tabs that lead there:
-- **" > " is the client's own mark for a path** (`HUD_EDIT_MODE_DAMAGE_METER_DISABLED_TOOLTIP`,
-- "Options > Gameplay Enhancements > Damage Meter"). "/" is taken, by the layer names themselves
-- ("Druid / Balance") and by the client's fractions.
L["LAYER_PATH"] = "%1$s > %2$s"
L["LAYER_PATH_CHARACTER"] = "This character"
L["LAYER_PATH_CHARACTER_SPEC"] = "This character, in %s"
-- %d is the client's `MACRO_NAME_CHAR_LIMIT`, handed in by the macro window (`Frames/EditMacro.lua`).
L["MACRO_POPUP_TEXT"] = "Enter macro name (max %d characters):"
-- The macro editor's [Cancel]. Only [Save] writes, and every way out of the window but it drops what
-- was typed, so [Cancel] is leaving and nothing more.
-- **The client's own**, assigned here only: in the client, cancelling is leaving too.
L["MACROFRAME_CANCEL"] = CANCEL
-- The tooltip on that button. The label alone would be read as "undo my typing" and does not say that
-- the typing is gone; the second sentence is there for that. The same words hold for an edit and for a
-- conversion.
L["MACROFRAME_CANCEL_DESC"] = "Closes this without saving. Anything typed here is lost."
-- The balloon on [Save], up for as long as pressing it would write something. It says what is at stake,
-- since nothing is asked on the way out (owner). "Changes" and not "text": it is up for a name, an icon,
-- a new macro and a conversion nobody has typed in as well. %s is that button's own label, the client's
-- SAVE (`Frames/EditMacro.lua`).
L["MACROFRAME_UNSAVED"] = "Your changes are lost unless you press %s."
L["MOVE_TO"] = "Move to..."
-- Tooltip on the greyed-out row for the layer the action is already in. One action and several get
-- the same sentence, so it names no subject.
L["MOVE_TO_CURRENT_LAYER_BLOCKED"] = "Already on this layer."
-- Says what fills the list, the [+] in the portrait row first since it is the main way in. **The
-- button is pointed at by its icon**: it carries no label, and its name only shows as a tooltip
-- title, so the texture is the one thing on screen the reader can match.
L["NO_ACTIONS_IN_THIS_LAYER"] = "Click |TInterface\\PaperDollInfoFrame\\Character-Plus:0|t above to add an action, or drag a spell, a macro, an item or a mount here."
-- Kept apart from the line above, which tells the reader how to add an action: a list that is
-- empty only because the search matched nothing needs a different next step.
L["NO_SEARCH_RESULTS"] = "Nothing here matches your search."
L["NO_SHAPESHIFT"] = "No Shapeshift"
L["NO_SPECIALIZATION"] = "None chosen"
--- The main window's title bar, and **only while the fight is on**. Being on screen is what says
--- "in combat", so the sentence does not say it again.
L["CHANGES_APPLY_AFTER_COMBAT"] = "Changes take effect when combat ends."
-- What the overview's reason column says instead of an ordering sentence when the row has something
-- wrong with it, and the issue mark's title. **Two words for the whole set of problems** (owner,
-- 2026-10-07).
--
-- There was a short line per `BINDING_ISSUE_*` code here once ("No group selected", "Unknown state
-- name") and they were dropped, which is worth knowing because the reasoning ran the other way at
-- the time. This column is scanned, not read: its own subject is which row beat the one below it,
-- and a problem pitched several levels finer made one slot talk at two resolutions. **The detail was
-- not lost, it was gathered** -- `BINDING_ERROR_*` says it in full, under the very condition it is
-- about, on the surface the reader opens on purpose.
L["ORDER_FLAG_ISSUE"] = "Needs checking"
L["ORDER_FLAG_UNREACHABLE"] = "Never runs"
-- **The row stands where it would stand if that specialization were the active one**, so this line
-- is the only thing on screen telling it apart from what is running right now. Which one it is comes
-- from the row tooltip, which names the layer; this slot is a few words wide and what has to fit in
-- it is that the row is not in play.
--
-- **The client's word, not ours.** A specialization is made current with `TALENT_SPEC_ACTIVATE`
-- ("Activate"), so the state is active / inactive - and `FACTION_INACTIVE` is where the other half
-- of the pair is already spelled. "Other specialization" was ours and said the wrong thing besides:
-- it reads as "some specialization elsewhere" when what matters is that this one is switched off.
L["ORDER_FLAG_OFFSPEC"] = "Inactive specialization"
-- **No specialization is named, on purpose.** Some classes have no such spell in any of their
-- specializations (a warrior and the dispel), and naming one would promise a
-- specialization that does not exist.
--
-- The tooltip is where the reader learns which spell is missing: `LINE_TOOLTIP_SPEC_SPELL_NONE`
-- already stands at the top of it.
L["ORDER_FLAG_NO_SPELL"] = "No spell"
-- %s는 그 액션이 사는 레이어의 라벨(ORDER_LAYER_LABEL)이다.
L["ORDER_LAYER_LABEL"] = "%1$s / %2$s"
-- 우클릭 줄은 오른쪽 목록의 것을 그대로 쓴다(LINE_TOOLTIP_INSTRUCTION_MESSAGE2). 두 목록 다
-- 그 액션의 메뉴가 열리므로 여기만 다른 말을 쓸 이유가 없다.
L["ORDER_LINE_TOOLTIP_INSTRUCTION_GOTO"] = "Left-click to go to this action. Hold CTRL or SHIFT while clicking to select more than one."
L["OTHER_OPTIONS"] = "Other Options"
L["PET"] = "Pet"
-- The Importance row's tooltip, two lines (`Groups.Importance`). Importance is this addon's own
-- idea, so the first line says what it is: **that it comes before every other rule, and that it is
-- the last thing to reach for** (2026-10-10, owner, `ordering.md`). The full order is that help
-- page's, linked from the bottom of the submenu.
--
-- "Change it only when" rather than "change it last", which reads as an order of steps.
L["IMPORTANCE_DESC"] = "Sets which action on a key is tried first, over every other ordering rule. Change it only when layers and conditions cannot give you the order you want."
-- **Always shown, on every layer** (2026-10-11, owner): a line that appears in one state reaches
-- only the readers who arrive in it. The opening clause carries the condition, so it stays true on a
-- character's own layer.
--
-- **It says why only Importance gets a warning.** Every other setting on a shared layer comes out
-- the same whichever character looks at it. An order is relative, and on another character what it
-- is relative to is that character's own actions, which this window does not load.
L["IMPORTANCE_SHARED_WARNING"] = "In a layer other characters share, this also changes the action's place among each character's own actions on that key. This window cannot show those."
L["OVERVIEW"] = "Overview"
-- 이름표에 매달린 툴팁. 열 이름이 한 낱말이라 이 열의 규칙을 말할 자리가 여기밖에 없다.
--
-- **"the keyboard you are playing with"라고 쓰지 말 것.** 설계 메모의 말버릇이지 플레이어의
-- 말이 아니다 - 저쪽에게 keyboard는 책상 위의 물건이라, 이 창이 그걸 보여준다는 소리가 된다.
--
-- **"여기 있는 것은 지금 누르면 실제로 일어날 일"이 두 번 무너졌다.** 처음은 격리였다 - 꺼진
-- 채로 들어온 것이 목록에 있고 키도 있는데 눌러도 아무 일이 없다. 두 번째가 오프스펙이다.
-- 그래서 그 약속은 이제 문장에 없고, 대신 **자리가 무엇을 뜻하는지**를 말한다: 다른 전문화의
-- 행동은 그 전문화였다면 섰을 자리에 서고, 지금 안 돈다는 것은 옆 칸이 말한다. 약속을 지킬 수
-- 없게 됐을 때 문장을 안 고치면 읽는 사람은 그것을 고장으로 읽는다.
L["OVERVIEW_DESC"] = "Everything in this character's bindings, grouped by the key it is on. Within a key, they are listed in the order Debind tries them.|n|nActions on an inactive specialization are listed too, in the place they would take if that specialization were active. The line beside them says so, and they reach no key until you activate it. Opening another tab on the right does not change what is listed here.|n|nActions with no key are gathered at the end, in name order. Anything still waiting to be accepted is listed as well, and reaches no key until you accept it."
-- The two balloons on Overview's help plate, one per column.
--
-- **Not `OVERVIEW_DESC` split in two.** That one hangs off the tab and answers "what is this tab",
-- so it has to cover the whole of it: off spec actions, what came in from a string, where the
-- keyless ones went. These two answer a different question, asked with the plate already up and
-- both columns lit: which of the two am I looking at, and what do I do to it. A reader who is
-- looking at the plate can see the lists; what they cannot see is that one side is the sum and the
-- other is where you put things.
--
-- **The left one may not promise that this is what pressing the key does**, for the two reasons the
-- `OVERVIEW_DESC` comment above records: an action that came in switched off, and one on another
-- specialization. Both are listed, both hold a key, and neither fires. It said so for a while.
--
-- Each one says the other side's name, because the pair is one sentence about cause and effect: you
-- drop on the right and it appears on the left. That is the reason the window is two columns at all
-- (`Window.xml`, `LayerPanel` and `ResultPanel`), and the plate is the only place it is ever said.
L["OVERVIEW_HELP_RESULT"] = "Every key this character has, and everything on it. Actions from all the layers arrive here together, grouped by the key they are on, in the order Debind tries them.|n|nNothing is put in from this side. It is what the layers on the right add up to."
L["OVERVIEW_HELP_LAYER"] = "One layer at a time, and what is in it. The tabs underneath and the ones down the side of the window pick which layer.|n|nDrag a spell, a macro, an item or a mount in here to add it, and it shows up on the left."
-- The left column's title, across from the layer name on the right. It shares a row with the search
-- box and the filter, and a translation longer than what is left of that row is cut short.
--
-- **"Bindings" because the addon already calls this column that** (`COMPARTMENT_TOOLTIP_LEFT_CLICK`),
-- and keyless actions at its end are no objection (`STORAGE_ADD`). Turned down: "All Layers", which
-- beside the filter's "Active Layers" reads as that filter's setting and promises a list of layers;
-- "Combined", an adjective with nothing to attach to that reads as the search box's label.
L["OVERVIEW_RESULT_TITLE"] = "All Bindings"
-- The button that stands in the arrows' place on a row that came in. **Its being there is the row's
-- way of saying it has not been accepted**, which is why no label says that as well.
--
-- **Not the client's `ACCEPT`**, even though the word matches and taking a client global is usually
-- the right move. That one is for invitations and quests; the rule here is different, and borrowing
-- it would put the client's word (수락 in koKR) beside the one this feature uses on the same screen,
-- in `APPROVE_IMPORT` and `APPROVE_ALL_IMPORT`. One thing, one name per screen.
L["ORDER_ACCEPT"] = "Accept"
-- **The one thing the label cannot say** (2026-08-23, 소유자): the press is the moment the key goes
-- live. It also said "take this one as yours", which is the label again in other words, and that the
-- rest of the arrival stays pending - a thing nobody reads the item as doing, since the menu was
-- opened over one row and its title names that row.
L["ORDER_ACCEPT_DESC"] = "This one starts working on the key it came in on."
-- **The same press on something that arrived with no key** (2026-08-23, 소유자). The line above is
-- false there and false in the way that costs most: it names an outcome the reader then goes looking
-- for. Nothing about the screen changes on this press except that the row stops being pending, so
-- the sentence has to be the part that is still missing.
--
-- The item under it does both halves in one press (`ACTION_SET_KEY_ACCEPT`), which is what a reader
-- who wanted this working wants instead.
L["ORDER_ACCEPT_NO_KEY_DESC"] = "This one came in with no key. Accepting takes it, but it does nothing until you give it one."
-- The order buttons. **The words are 3.0's**: the rule they move an action along has not changed.
L["ORDER_MOVE_UP"] = "Run sooner"
L["ORDER_MOVE_UP_DESC"] = "Move this action one place earlier on this key."
L["ORDER_MOVE_DOWN"] = "Run later"
L["ORDER_MOVE_DOWN_DESC"] = "Move this action one place later on this key."
-- `ORDER_BLOCKED_*` are named after the reason codes `OrderSwapNeighbor` returns, and read by them.
L["ORDER_BLOCKED_ALREADY_FIRST"] = "This action already runs first on this key."
L["ORDER_BLOCKED_ALREADY_LAST"] = "This action already runs last on this key."
-- The ones below are **shaped differently from the two ALREADY_* above.** Those are a reason in
-- themselves and carry their own subject ("This action already runs first"). These are **a relation
-- between two actions**, and once said only the relation ("They have different importance.") --
-- but the tooltip hangs off one dead button and never named the second action, so nothing on
-- screen said who "they" were.
--
-- So each holds three things in one sentence: **that the move is blocked** (the title and
-- description say what would happen, and it does not), **which two actions**, and **what is
-- deciding their order.** The last is what the position is worth: as `UpdateMoveButtons`' comment
-- says, it is one of the few places that teach the rule.
--
-- **No direction.** The up and down buttons share these strings, and naming one would mean a string
-- per direction and that many more lines in every locale. The arrow pressed says which way.
--
-- **The second half is the rule, not the comparison.** They all once ended "...is compared before
-- the order on this key", but a ladder of comparisons is not an idea the reader has, so that
-- sentence answered nothing and only said what we compare first. The whole ladder is the ordering
-- help page's (`ordering.md`), linked from the Importance submenu.
--
-- **None of them says "always".** Everything under Importance has another step above it, which
-- would make "always" false. Each states its own step's rule and stops.
L["ORDER_BLOCKED_CONDITIONAL"] = "This action cannot move past the one next to it -- only one of the two has conditions, and an action with conditions is tried before one without."
-- **layer이고 scope가 아니다.** README가 "Layers, not profiles"로 가르치고 CurseForge 설명도
-- layered bindings라 읽는 사람이 이미 만난 말이다. scope는 덮는다는 뜻을 안 나르고, tab은
-- 누르는 컨트롤 이름이라 Import 탭·Storage 탭과 자리를 다툰다.
--
-- narrower는 README의 "The narrowest layer holding that key wins"에서 온 낱말이다.
L["ORDER_BLOCKED_LAYER"] = "This action cannot move past the one next to it -- they are in different layers, and the narrower layer is tried first."
-- Importance는 메뉴 이름이라 대문자다(L["IMPORTANCE"]). 뒤는 "the higher one"으로 받는다 -
-- **더 중요하다고는 안 한다.** 그건 사용자가 고른 값이지 우리가 매길 것이 아니다.
L["ORDER_BLOCKED_IMPORTANCE"] = "This action cannot move past the one next to it -- they have different Importance, and the higher one is tried first."
-- **Not the shape the rest of this family uses**, and it should not be: the others say why this
-- action cannot pass the one beside it, and this one is not in the running at all. What arrived
-- reaches no key until it is accepted, so there is no order for it to have a place in.
-- The second sentence is the one `LINE_TOOLTIP_IMPORTED` already says, because it is the same fact
-- and a reader who has met it once should not have to learn it twice.
L["ORDER_BLOCKED_IMPORTED"] = "This action is not in the key's order yet. It came in from a snapshot, and it reaches no key until you accept it."
-- **Not held, just nothing to contend for.** The four above cannot pass because one step
-- splits them, and changing that step lets them; these two are never on one list together, so
-- an order between them settles nothing.
--
-- **"Active", not "run".** Only one action on a key runs at a time anyway, so "never run together"
-- would read as something special about this pair, and as every other pair running together. It is
-- also the word of `ORDER_FLAG_OFFSPEC` ("Inactive specialization"), which names the same state.
L["ORDER_BLOCKED_SPEC"] = "This action and the one next to it are never active at the same time, so their order settles nothing."
L["IMPORTANCE"] = "Importance"
L["IMPORTANCE1"] = "Very High"
L["IMPORTANCE2"] = "High"
-- 순서 목록의 모든 행이 이 낱말을 쓰므로 짧아야 한다. 다섯 중 가운데라 메뉴에서도
-- 기본값이라는 게 자리로 읽힌다 - "(Default)"를 뒤에 달던 것을 뗐다.
L["IMPORTANCE3"] = "Normal"
L["IMPORTANCE4"] = "Low"
L["IMPORTANCE5"] = "Very Low"
L["REACTION_HARM"] = "Enemy"
L["REACTION_HELP"] = "Friendly"
L["REACTION_OTHER"] = "Others"
-- 순서 목록의 행 툴팁에서 쓰는 이름표. 값은 ORDER_LAYER_LABEL이다.
L["SCOPE"] = "Layer"
L["SHARED_BINDINGS"] = "Account"
L["CONDITIONS"] = "Conditions"
L["SPECIAL_UNIT_SET_MESSAGE"] = "|cnHIGHLIGHT_FONT_COLOR:%1$s|r - Set to %2$s"
L["SPECIAL_UNIT_UNSET_MESSAGE_TOO_MANY"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r - |cnDISABLED_FONT_COLOR:Cleared (More than one unit detected)|r"
L["SPECIAL_UNIT_UNSET_MESSAGE"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r - |cnDISABLED_FONT_COLOR:Cleared|r"
-- **Names what you are excluded from, because nothing else in the section can** (2026-09-12,
-- owner). The rows are four bare target names, and nothing on screen says `Tank` there is
-- something an action is aimed at.
L["SPECIAL_UNITS"] = "Exclude Self from Role Targets"
-- The last row of SPELL_PICKER_GROUP_USER, and the popup it opens. A spell id is what a wowhead
-- address carries, which is where a reader looking for a spell outside their book gets one.
-- The popup's line above the box is blank until a number is typed: a found spell shows its name
-- there (no rank - a row adds the highest one known), anything else this line.
L["SPELL_PICKER_ADD_SPELL_BY_ID"] = "Add a spell by ID"
L["SPELL_PICKER_ADD_SPELL_PROMPT"] = "Enter a spell ID."
L["SPELL_PICKER_ADD_SPELL_NOT_FOUND"] = "No spell has this ID."
-- Title over the right-click menu's list. The list itself is tab names, so this line is what
-- says which question they answer. Shaped like the move and copy menus' "Move to... / Copy to..."
-- on purpose: three menus showing the same list should not each name it differently.
L["SPELL_PICKER_ADD_TO"] = "Add to..."
-- The Collections tab, empty with no search. **What fills it**, as an empty list should say, and
-- both things that can narrow it, said in every state: `%1$s` is the filter's own label
-- (`SPELL_PICKER_ONLY_FAVORITES`), `%2$s` the client's `TOY_BOX`, whose filters the toy list
-- follows (`C_ToyBox.GetNumFilteredToys`). The Mount Journal's filters do not reach the mounts here.
L["SPELL_PICKER_EMPTY_COLLECTIBLE"] = "Your mounts and toys are listed here. While |cnHIGHLIGHT_FONT_COLOR:%1$s|r is ticked, only the ones marked as favorites are. Filters set in the %2$s apply here too."
-- **The client's own names for the macro window's two tabs**, so every language gets them for free.
-- Assigned here only. The second carries a `%s` for the character's name, as the client's tab does.
L["SPELL_PICKER_GROUP_ACCOUNT_MACROS"] = GENERAL_MACROS
L["SPELL_PICKER_GROUP_CHARACTER_MACROS"] = CHARACTER_SPECIFIC_MACROS
-- The two groups of the Items tab. The first names what the key follows -- the slot, not the item
-- in it today -- because that is the whole difference between the two groups.
--
-- The second is the client's own word for the bags taken together (`INVENTORY_TOOLTIP`, which
-- Korean answers with the same string as `BACKPACK_TOOLTIP`). It was "Carried", coined here for
-- the contrast with wearing something, which is the coinage this file exists to prevent.
L["SPELL_PICKER_GROUP_INVENTORY"] = "Inventory"
L["SPELL_PICKER_GROUP_EQUIPPED"] = "Use Equipped Item"
-- **종류를 이름에 넣는다.** 탈것과 장난감이 한 탭에 살아서, 둘 다 "Favorites"를 달면 같은
-- 머리글이 한 목록에 두 번 서고 두 번째가 첫 번째의 이어짐으로 읽힌다.
L["SPELL_PICKER_GROUP_FAVORITE_MOUNTS"] = "Favorite Mounts"
L["SPELL_PICKER_GROUP_FAVORITE_TOYS"] = "Favorite Toys"
L["SPELL_PICKER_GROUP_MOUNTS"] = "Mounts"
L["SPELL_PICKER_GROUP_OTHERS"] = "Everything Else"
L["SPELL_PICKER_GROUP_TOYS"] = "Toys"
-- The spells the reader typed in by id. A spell here may be listed in another group as well, so
-- the name says who put it here rather than what kind of spell it is.
L["SPELL_PICKER_GROUP_USER"] = "Spells You Added"
-- The tooltip of the button on each of that group's rows. It takes the spell off the list, not off
-- any action already made from it.
L["SPELL_PICKER_REMOVE_USER_SPELL"] = "Remove from this list"
-- The row tooltip's two instruction lines (this one and `SPELL_PICKER_RIGHT_CLICK_TO_ADD`). **The
-- clicks are named as the left list's row tooltip names them** (`LINE_TOOLTIP_INSTRUCTION_MESSAGE1`
-- and `2`): two lists in one addon naming one gesture two ways read as two gestures.
--
-- **"Left-click", hyphenated, as a verb.** The client spells the click every way there is, so it
-- settles nothing, and the hyphen is the English verb form (2026-10-11, owner).
--
-- `%s` is the open layer's name (`LayerNames.LayerLabel`) rather than "the current one": two windows stand
-- side by side and only the other one has the tabs, so "current" would send the reader looking for
-- which window it means.
L["SPELL_PICKER_LEFT_CLICK_TO_ADD"] = "Left-click to add it to |cnHIGHLIGHT_FONT_COLOR:%s|r."
-- The [+] button's tooltip. `%s` is the picker's own tab label (`SPELL_PICKER_TAB_COMMAND`), so
-- the list names what the window names.
L["SPELL_PICKER_MENU_DESC"] = "Browse what you already have: spells, macros, items, mounts, toys and %s. The window stays open, and each click adds to whichever layer you have open."
L["SPELL_PICKER_NEW_MACROTEXT"] = "New Custom Macro"
L["SPELL_PICKER_NO_MATCH"] = "Nothing matches your search."
L["SPELL_PICKER_ONLY_FAVORITES"] = "Favorites only"
-- SPELL_PICKER_LEFT_CLICK_TO_ADD의 짝. 오른쪽 클릭이 있다는 것을 말하는 자리가 화면에
-- 여기뿐이다 - 행은 있으나 없으나 같은 모양이다.
L["SPELL_PICKER_RIGHT_CLICK_TO_ADD"] = "Right-click to add it to another layer."
-- 바꾸기 중의 안내 줄. 한 줄뿐이라 SPELL_PICKER_RIGHT_CLICK_TO_ADD의 짝이 없다 - 넣을 탭을
-- 고를 일이 없어서 오른쪽 클릭도 할 일이 없다.
L["SPELL_PICKER_LEFT_CLICK_TO_REPLACE"] = "Left-click to replace with it."
-- SPELL_PICKER_TITLE과 같은 창의 제목이다. 이 창이 지금 무엇을 하는 중인지를 말하는 자리가
-- 제목 말고는 없어서, 두 모드가 같은 제목을 달면 클릭이 무엇을 할지 알 수 없다.
L["SPELL_PICKER_REPLACE_TITLE"] = "Replace an action"
-- Same thing the overview's `ORDER_FLAG_OFFSPEC` names, so it has to be the same word: two names
-- for one thing in one window is how a reader ends up thinking there are two things.
L["SPELL_PICKER_SHOW_OFFSPEC"] = "Inactive specializations"
-- The client calls the window that holds mounts, toys, pets and heirlooms Collections
-- (`COLLECTIONS_MICRO_BUTTON_SPEC_TUTORIAL` names those four). Only two of them can carry a
-- key, so the tab takes the word rather than the client's full "Warband Collections".
L["SPELL_PICKER_TAB_COLLECTIBLE"] = "Collections"
-- **The plural of what each row adds** (`TYPE_COMMAND`), as Spells, Macros and Items are. The
-- client's `SETTINGS_KEYBINDINGS_LABEL` names the same list, but would put a second name on these
-- rows in one window.
L["SPELL_PICKER_TAB_COMMAND"] = "WoW Bindings"
L["SPELL_PICKER_TAB_ITEM"] = "Items"
L["SPELL_PICKER_TAB_MACRO"] = "Macros"
L["SPELL_PICKER_TAB_SPECIAL"] = "Special"
L["SPELL_PICKER_TAB_SPELL"] = "Spells"
-- The window's title and the title of the [+] button's tooltip (`Window.lua`'s `AddPortrait`) that
-- opens it: a button and the window it opens under two names cannot be told to be the same thing.
L["SPELL_PICKER_TITLE"] = "Add an action"
L["SWITCH_CHANGED_MESSAGE_OFF"] = "|cnRED_FONT_COLOR:OFF|r"
L["SWITCH_CHANGED_MESSAGE_ON"] = "|cnGREEN_FONT_COLOR:ON|r"
L["SWITCH_CHANGED_MESSAGE"] = "|cnLIGHTBLUE_FONT_COLOR:%1$s|r is now %2$s."
-- **Blizzard's own name for the machinery, kept.** "Condition Update Interval" was tried and reads
-- as the interval every condition the reader wrote is worked out on, which is not what this is
-- (2026-09-12, owner): an action's conditions are worked out at the press. What waits on this
-- timer is a key that is given back or runs a WoW Binding (`TYPE_COMMAND`, passed in) under
-- conditions, which is rebound ahead of the press.
--
-- **No warning about the cost** (owner, 2026-10-11: "너무 겁주지말고", then "cpu 빼고").
L["STATE_DRIVER_UPDATE_THROTTLE"] = "State Driver Interval"
L["STATE_DRIVER_UPDATE_THROTTLE_DESC"] = "Update interval of Blizzard's state driver, in seconds. Keys that are given back or run a %s under conditions are rebound on this update, so some state changes are detected with up to this much delay. Lower values shorten the delay; |cnHIGHLIGHT_FONT_COLOR:0|r updates every frame. |cnHIGHLIGHT_FONT_COLOR:0.2|r is Blizzard's default."
-- The Switches tab. Everything below is read on that tab and nowhere else.
--
-- The three values under `SWITCH_START_VALUE`. **The caption supplies the verb**, so the labels are
-- its complements and not sentences of their own: "Starts as" over "Starts on" reads twice.
--
-- **Both moments are in every tooltip**: one that named a single moment beside neighbours that name two
-- read as the value a specialization change skips. **The second moment is not every such change**: where
-- both specializations read one setting, nothing is put back (`ApplySwitchResets`), and a Switch set up
-- only account-wide keeps its value. *As you left it* is true of any change, so it needs no such limit.
L["SWITCH_ANSWER_ON"] = "On"
L["SWITCH_ANSWER_ON_DESC"] = "Turns on when you log in, and when you change to a specialization that a different setting covers. You can still turn it off by hand in between."
L["SWITCH_ANSWER_OFF"] = "Off"
L["SWITCH_ANSWER_OFF_DESC"] = "Turns off when you log in, and when you change to a specialization that a different setting covers. You can still turn it on by hand in between."
L["SWITCH_ANSWER_REMEMBER"] = "As you left it"
L["SWITCH_ANSWER_REMEMBER_DESC"] = "Comes back the way you left it when you log in and when you change specialization. Every character remembers this separately."
-- **The second sentence is the whole reason the tooltip exists.** A reader who ticks this and
-- then watches a switch the addon works out move in silence has no way to tell the option from a
-- fault, so which switches it covers is said here rather than left to be discovered.
L["SWITCH_MESSAGES"] = "Switch change messages"
L["SWITCH_MESSAGES_DESC"] = "Prints a line when a Switch changes. Only Switches you turn on and off yourself print one, never the ones the addon works out from a macro conditional."
-- The balloon on the gear, the first time this window is opened. The gear already says settings
-- are behind it; what the reader cannot see is that these are worth reading before they set up
-- their keys, and that is all this says. **No section is named** (2026-10-11, owner): what the
-- balloon owes the reader is why to look, not a list of what is there.
L["SETTINGS_TIP"] = "Settings that change how your keys behave. Worth a look before you set them up."
-- The section on when a key Debind holds goes to whatever else is bound to it.
--
-- **"Give back" was kept against every rename tried** (2026-10-10, owner). Players never had this
-- concept, but it belongs to the feature: any word for the event makes them picture Debind standing
-- in the key's path. It has to fit a press where no action ran and a Give Key Back the user placed,
-- and placed mid-list it must read as "nothing under it runs". Pass Through, Fall Through and Yield
-- read as going on to the next action; Fallback fits only the first case; anything with "binding"
-- meets the WoW Binding type and "normal" meets Normal Cast; Release is key-up; Bypass Debind puts
-- the addon's name on every label and reads as a switch for the whole addon.
L["GIVE_BACK_KEYS"] = "Keys Given Back"
-- **The values say what the press comes to, not the names of the two actions that do the same for
-- one key** (Give Key Back, Nothing). With those names the row read as a list of actions (owner,
-- 2026-10-07). **Sentence case**, because each value is a clause and not a name (2026-10-11, owner).
L["GIVE_BACK_NO_ACTION_RUNS"] = "When no action runs"
-- **The unit frame sentence is the one case a reader cannot infer**: a click is a press too, yet a
-- click on a frame where no action runs goes to the frame whatever this is set to.
L["GIVE_BACK_NO_ACTION_RUNS_DESC"] = "What a key bound in Debind does on a press where none of its actions runs. A click on a unit frame where no action runs always goes to the frame."
L["GIVE_BACK_NO_ACTION_RUNS_GIVE_BACK"] = "Key is given back"
L["GIVE_BACK_NO_ACTION_RUNS_GIVE_BACK_DESC"] = "The key does what it would without Debind: what WoW's own key bindings or another addon have on it, or nothing if there is none."
L["GIVE_BACK_NO_ACTION_RUNS_NOTHING"] = "Press does nothing"
L["GIVE_BACK_NO_ACTION_RUNS_NOTHING_DESC"] = "The press does nothing, whatever else is bound to the key."
-- **One dropdown whose values say when the keys go back**, over two situations that do not depend on
-- each other (owner, 2026-10-07). **The order is a / b / a and b**, as the client's Self Cast row has
-- Auto / Key Press / Auto and Key Press, with Never after them; the default is not put first.
--
-- **The tooltips name no kind of bar** (override, vehicle), which a reader does not know. Forms,
-- stealth and skyriding are said to be out because "or the like" read as covering them.
--
-- **There is no "only the first key" value, and there cannot be one** (2026-09-18, measured). The
-- client does not keep the two slots of a command in the order the keybinding screen showed: bind
-- a key in the first slot, reload, bind another in the second, reload, and the first slot is now
-- the second key. "The first key" would name a different key from one login to the next, which is
-- not something a setting can promise.
L["GIVE_BACK_ACTION_BUTTON_KEYS"] = "Action Button keys"
L["GIVE_BACK_ACTION_BUTTON_KEYS_DESC"] = "When the keys bound to WoW's action buttons are given back."
-- The first value is `CONDITION_BARTAKEOVER_REPLACED`, the box the condition menu gives a replaced
-- bar, so the reader meets one name for it (owner, 2026-10-08). **The examples are spelled out**
-- where the condition's own sentence points at the menu beside it: there is no such menu here.
L["GIVE_BACK_REPLACED_BAR_DESC"] = "While a vehicle, a possession or a quest replaces your whole action bar: the keys bound to the action buttons that bar shows. Forms, stealth and skyriding are not included."
-- **The client's own name for the thing**, so every language gets it for free. Assigned here only.
L["GIVE_BACK_PET_BATTLES"] = SHOW_PET_BATTLES_ON_MAP_TEXT
L["GIVE_BACK_PET_BATTLES_DESC"] = "During a pet battle: the keys bound to Action Buttons 1 to 5."
-- `CONDITION_BARTAKEOVER_REPLACED` and `GIVE_BACK_PET_BATTLES`, joined, so each half reads as its
-- own value does.
-- **The client's own joiner**, so every language gets it. Assigned here only.
L["GIVE_BACK_BOTH"] = COVENANT_RENOWN_TOAST_REWARD_COMBINER
-- **One sentence and not the two above again**: the dropdown's tooltip lists every value, so both of
-- theirs already stand over this one.
L["GIVE_BACK_BOTH_DESC"] = "In both of those situations, each with its own keys."
-- **Not the client's `NEVER`**, which koKR renders as "do not show".
L["GIVE_BACK_ACTION_BUTTON_KEYS_NEVER"] = "Never"
L["GIVE_BACK_ACTION_BUTTON_KEYS_NEVER_DESC"] = "Debind keeps these keys, and the actions on them run as usual."
L["GIVE_BACK_HOUSE_EDITOR_KEYS"] = "House Editor keys"
L["GIVE_BACK_HOUSE_EDITOR_KEYS_DESC"] = "While the House Editor is open, the keys it uses are given back."
-- What one switch is set to, on the right of the Switches tab.
--
-- ⚠ **Not "tab".** These answer *when does this apply*, the Switches tab has no side tabs to point
-- at, and an override does not live in the tab it names -- copying a tab copies actions and leaves
-- the override behind (§4-7-1). Naming the tab would promise the opposite.
--
-- **The axis has no name here, only its values**: a class, a specialization, a character. That is
-- the `reaction` move in `writing-user-facing-text.md`, and it is what keeps the sentence
-- out of the window's furniture. So the caption over the dropdown asks which situation is being
-- set rather than teaching a word for the set of them.
L["SWITCH_LAYER_PICKER"] = "Set it for"
L["SWITCH_OVERRIDE_DESC"] = "Set this Switch up differently for one class, one specialization or one character. A character's setting is used over a specialization's, a specialization's over a class's, and the account-wide one only where none of them is set."
-- The delete on a row of that list. **"What you set" and not "the switch"**: the button under the
-- column deletes the switch itself, and a reader who reads this as that one loses every character's
-- settings from a row that named one class.
L["SWITCH_OVERRIDE_REMOVE"] = "Remove what you set here"
L["SWITCH_OVERRIDE_REMOVE_DESC"] = "Removes only this setting. The Switch itself is not deleted."
L["SWITCH_OVERRIDE_REMOVE_CONFIRM"] = "Remove what you set for |cnNORMAL_FONT_COLOR:%1$s|r on |cnNORMAL_FONT_COLOR:%2$s|r?"
-- Built like `HUD_EDIT_MODE_NEW_LAYOUT`, which takes the atlas as its one argument.
--
-- **It reads on into the entry the submenu is opened on**: "Set it for another > Druid / Feral".
-- A noun here would announce a thing the window never names and leave the reader to supply the
-- verb. "another" is what tells it apart from the rows above, which are already the places it is
-- set for.
L["SWITCH_OVERRIDE_NEW"] = "%s |cnPURE_GREEN_COLOR:Set it for another|r"
-- **The client's own, assigned here only**, so every language gets it without a second translation
-- that can then disagree with the game inside one window.
L["SWITCH_NAME_LABEL"] = NAME
-- **The three read as "here it is X".** `SWITCH_ANSWER_IGNORE` is a participle for that reason and
-- not an instruction: the first two say how the value is decided and this one says the value is not
-- read at all, so an imperative beside them puts two kinds of thing in one list.
L["SWITCH_ANSWER_MANUAL"] = "Set manually"
L["SWITCH_ANSWER_MANUAL_DESC"] = "You turn it on and off with a key."
L["SWITCH_ANSWER_IGNORE"] = "Ignored"
L["SWITCH_ANSWER_IGNORE_DESC"] = "Actions that use this Switch work whether it is on or off."
-- The heading over the three starting values. **It names neither moment.** "When you log in" is
-- wrong on its own, since the same three apply again on a specialization change.
L["SWITCH_START_VALUE"] = "Starts as"
-- Covers all three answers below it, including the one that is not a way of setting the switch.
L["SWITCH_MODE_LABEL"] = "How it works here"
L["SWITCH_EXPR_LABEL"] = "Macro conditional"
-- The two tabs over the right column.
L["SWITCH_TAB_SETTINGS"] = "Settings"
L["SWITCH_TAB_USAGE"] = "Where Used"
-- The three groups under it. The first is what you can open and fix from this character, the
-- second is where the name is written across the account, and they count the same reference twice
-- on purpose: **"Across" is what says the second one is not the rest of the first.** It also
-- covers the account-wide row, which "Other classes and characters" did not.
L["SWITCH_USAGE_HERE"] = "This Character"
L["SWITCH_USAGE_ACCOUNT"] = "Across the Account"
L["SWITCH_USAGE_EXPRS"] = "Other Switches"
-- This character's actions not accepted yet. The word is the one the strip's count uses
-- (`IMPORT_PENDING`): they name this Switch already and go on naming it if it goes, but do nothing
-- yet.
L["SWITCH_USAGE_PENDING"] = "Pending"
-- The two halves of a row's number in the group above, in its tooltip.
L["SWITCH_USAGE_ACTIONS"] = "Actions"
-- The last line of that tooltip. Whether you can get at what the row counts is the one thing the
-- rows stopped saying when the account-wide layer and your own class joined them.
L["SWITCH_USAGE_OPENABLE"] = "You can open these from this character."
L["SWITCH_USAGE_LOG_IN"] = "Log in there to change these."
L["SWITCH_USAGE_GOTO"] = "Click to go to this action."
L["SWITCH_USAGE_EMPTY"] = "Nothing uses this Switch."
L["SWITCHES_DETAIL_EMPTY"] = "Pick a Switch."
L["SWITCH_TURN_ON"] = "Turn on"
L["SWITCH_TURN_OFF"] = "Turn off"
-- Where the button would be on a switch that is set automatically, and the position is what it has
-- to answer: why there is nothing here to press, and nothing beside the name saying on or off.
--
-- **It says what the switch does, not when the addon works it out.** One of these is right at the
-- moment it is used, which is the whole of what "automatically" promises a reader; when that gets
-- worked out is ours to arrange and changes nothing they can see.
L["SWITCH_AUTOMATIC"] = "Updated automatically"
-- The same position on a switch that is ignored here, and for the same reason: there is nothing to
-- press. A toggle that worked on a switch nothing reads is worse than one that is missing.
L["SWITCH_IGNORED"] = "Ignored here"
L["SWITCH_TOGGLE_INSTRUCTION"] = "Click to turn it on or off."
L["SWITCH_TOGGLE_IN_COMBAT"] = "Not from here during combat. A key set up to work the Switch does it any time."
L["SWITCH_RENAME"] = "Rename"
-- **The rule is spelled out because the box refuses on it.** A reader who types a space and is told
-- no learns the rule one refusal at a time; a reader who is told first types a name that takes.
--
-- **"Lowercase", though capitals are taken** (2026-10-11, owner). They are folded to lowercase on
-- the way in (`CreateSwitch`, `RenameSwitch`), and a reader who typed `Burst` and later finds
-- `$burst` feels something was changed behind their back. Said this way, nobody types a capital.
-- The same goes for `SWITCH_CREATE_PROMPT` and `SWITCH_NAME_ERROR_INVALID`.
L["SWITCH_RENAME_PROMPT"] = "What should this Switch be called?\nLowercase English letters, numbers and |cnHIGHLIGHT_FONT_COLOR:_|r. The |cnHIGHLIGHT_FONT_COLOR:$|r in front is added for you."
L["SWITCH_RENAME_ERROR_GONE"] = "That Switch is not here any more."
-- Making one. **Three places open this box**: the button under the Switches list, the condition
-- menu, and an on/off/toggle action's own menu. All three exist because a reader finds out they
-- want a switch while they are setting up the thing that needs it, not while looking at a list of
-- switches.
-- **Title case, as `SPELL_PICKER_NEW_MACROTEXT` is.** What follows "New" is the name of the kind of
-- thing the press makes, and the two rows say one thing between them wherever a reader meets both.
L["SWITCH_CREATE"] = "New Switch..."
L["SWITCH_CREATE_BUTTON"] = "New Switch"
-- **The tooltip carries the button's whole meaning now**, the [+] having no label of its own, so the
-- title above is what the button would have said and this is what the press does. It says the box
-- comes up because a name is the one thing making a switch needs and nothing on screen asks for it
-- yet. A reader expecting a row to appear presses once and gets a dialog instead.
L["SWITCH_CREATE_BUTTON_INSTRUCTION"] = "Click and it asks what to call it."
L["SWITCH_CREATE_DESC"] = "Makes a Switch and puts it on this action straight away."
L["SWITCH_CREATE_PROMPT"] = "What should the new Switch be called?\nLowercase English letters, numbers and |cnHIGHLIGHT_FONT_COLOR:_|r. The |cnHIGHLIGHT_FONT_COLOR:$|r in front is added for you."
-- **The refusals a typed name gets for itself, whichever box it was typed into.** Renaming and creating both
-- hand them back (`RenameSwitch`, `CreateSwitch`), so they are not called SWITCH_RENAME_ERROR_*.
L["SWITCH_NAME_ERROR_INVALID"] = "A Switch name can hold only lowercase English letters, numbers and |cnHIGHLIGHT_FONT_COLOR:_|r."
L["SWITCH_NAME_ERROR_TAKEN"] = "There is already a Switch by that name."
-- Only the rename box takes such a name, where it opened on one as long. %d is the most letters.
L["SWITCH_NAME_ERROR_TOO_LONG"] = "A Switch name can have at most %d characters after the $."
-- The [Set Switch] menu on an on/off/toggle action: which switch the key works, and what it does
-- to it. **The verbs are worded as what the key does, not as what the switch is.** "On" beside a
-- list of switches reads as the switch's own value, which is the one thing this menu cannot set.
L["SWITCH_ACTION_TITLE"] = "Pressing the key"
L["SWITCH_ACTION_ON"] = "Turns it on"
L["SWITCH_ACTION_OFF"] = "Turns it off"
L["SWITCH_ACTION_TOGGLE"] = "Toggles it"
L["SWITCH_DELETE_CONFIRM"] = "Delete |cnNORMAL_FONT_COLOR:%s|r from the whole account?"
-- Appended only when the count is not zero. The count covers the whole account, not what this
-- character can see, so deleting from a priest can break a druid's actions.
L["SWITCH_DELETE_CONFIRM_ACTIONS"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r |4uses:use; it and will stop working."
-- Actions waiting to be accepted name the Switch too, and are left naming one nothing defines.
-- Apart from the line above because they do nothing yet, so "will stop working" is not true of
-- them. The second is the only place other characters' pending actions are counted: nothing on
-- this character opens them.
L["SWITCH_DELETE_CONFIRM_PENDING"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r waiting to be accepted |4uses:use; it too."
L["SWITCH_DELETE_CONFIRM_PENDING_ELSEWHERE"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r waiting on your other characters |4uses:use; it too."
-- Appended only when there are some, so a switch that is the same everywhere is not shown a line
-- about them.
--
-- **"Its" is what ties the sentence to the switch.** Without it the phrase stands on its own and
-- names class, specialization and character, which are the words the window uses for key layers
-- too -- read in a delete dialog that becomes "my class and spec settings are going".
--
-- The other characters are the reason the line is here at all: the tab draws what one character
-- reaches, so that is the one consequence the reader cannot see from where they are standing.
L["SWITCH_DELETE_CONFIRM_OVERRIDES"] = "Its settings for a class, specialization or character will go too, including on your other characters."
-- What the delete dialog's two answers do to the actions that use the Switch, since that is the
-- whole difference between them (`resolving-switches-on-accept.md` 6-7).
--
-- **Verbs, not the buttons' labels** (2026-10-11, owner). "Merge into..." standing as a subject,
-- dots and all, reads badly; the buttons are right under the sentence and the verbs match them.
L["SWITCH_DELETE_CHOICES"] = "Deleting leaves the actions that use it as they are, marked so you can find them. Merging makes them use another Switch instead."
L["SWITCH_DELETE_MERGE"] = "Merge into..."
L["SWITCH_MERGE_MENU_TITLE"] = "Merge %s into"
-- Asked once a target is picked: a merge cannot be undone. %1$s is the Switch that goes, %2$s the one that stays.
L["SWITCH_MERGE_CONFIRM"] = "Merge %1$s into %2$s?|nEverything that uses %1$s will use %2$s. %2$s keeps its settings. The settings of %1$s, and what each character left it on, are deleted."
-- A paragraph added to that question, and to the one a rename asks. Those actions, and the Switches whose macro
-- conditional asks so, keep the old name, so they stand marked where the reader finds them. The count is
-- `COUNT_ACTIONS`, the names are joined with commas. **No `|4` after a name**: it picks by the number before it, and a
-- name can hold a digit.
L["SWITCH_OPPOSITES_ACTIONS"] = "%s |4asks:ask; for one of the two on and the other off. That cannot be true once they are one Switch, so |4it is:they are; left as |4it is:they are; and marked."
L["SWITCH_OPPOSITES_SWITCH"] = "The Switch %s asks for one of the two on and the other off. That cannot be true once they are one Switch, so it is left as it is and marked."
L["SWITCH_OPPOSITES_SWITCHES"] = "The Switches %s ask for one of the two on and the other off. That cannot be true once they are one Switch, so they are left as they are and marked."
L["SWITCH_OPPOSITES_ACTIONS_AND_SWITCH"] = "%1$s and the Switch %2$s ask for one of the two on and the other off. That cannot be true once they are one Switch, so they are left as they are and marked."
L["SWITCH_OPPOSITES_ACTIONS_AND_SWITCHES"] = "%1$s and the Switches %2$s ask for one of the two on and the other off. That cannot be true once they are one Switch, so they are left as they are and marked."
L["SWITCH_MERGE_ACCEPT"] = "Merge"
-- Why a target in the merge list is grey. %s is the Switch that would go.
L["SWITCH_MERGE_USES_THIS"] = "Its macro conditional uses %s."
-- Chat, where a rename would make a Switch's own macro conditional refer to the Switch itself. %1$s is the Switch,
-- %2$s the name typed.
L["SWITCH_RENAME_ERROR_CALLS_NAME"] = "The macro conditional of %1$s already uses the name %2$s, so after the rename it would refer to itself. Take %2$s out of it first, or pick another name."
-- Asked before a Switch is made under a name that actions already use. %1$s is `COUNT_ACTIONS`, %2$s the name. The
-- first is for a name a snapshot holds: %3$s is how a new Switch starts and %4$s the Storage tab's name. The second is
-- for every other: nobody need have sent those actions, and there is nothing in Storage to point at.
L["SWITCH_CREATE_USED_CONFIRM"] = "%1$s already |4uses:use; the name %2$s. A Switch made here starts as %3$s, without the settings of whoever sent those actions. To get those, add it from the snapshot in %4$s instead.|n|nMake it anyway?"
L["SWITCH_CREATE_USED_CONFIRM_NO_SNAPSHOT"] = "%1$s already |4uses:use; the name %2$s and will follow the Switch you make. Make it anyway?"
-- Asked before a Switch is renamed onto such a name, a paragraph each, with one of `SWITCH_OPPOSITES_ACTIONS` and its
-- kin between them where it applies.
L["SWITCH_RENAME_USED"] = "%1$s already |4uses:use; the name %2$s and will follow this Switch once it has that name."
L["SWITCH_RENAME_USED_ASK"] = "Rename it?"
-- The same question where no action uses the name and only the paragraph after it has something to say. %1$s is the
-- name now, %2$s the new one.
L["SWITCH_RENAME_CONFIRM"] = "Rename %1$s to %2$s?"
L["SWITCHES_EMPTY"] = "No Switches yet.|n|nSwitches you make are listed here."
-- The two balloons on the Switches tab's help plate, one per column.
--
-- **Not `SWITCHES_DESC` split in two.** That one hangs off the tab and off the condition menu,
-- and it answers "what is a Switch at all" for a reader who has never made one. These two are read
-- with the plate up and both columns lit, so the question is which of the two am I looking at and
-- what do I do to it.
--
-- **The left one names both places a Switch is used, in that order.** Hanging one on an action as a
-- condition is the common case and needs no typing at all (the action menu's `Groups.Switches`); a
-- Custom Macro body is the other, and it is the one that needs the `$`. An
-- earlier wording gave the macro alone, which read as the only thing a Switch is for.
--
-- **Neither names a tab or a button by its label.** The right column's two tabs are pointed at by
-- position and by what each holds, so renaming either one cannot leave a sentence pointing at
-- something that is not on screen.
L["SWITCHES_HELP_LIST"] = "Every Switch on this account, and whether each one is on or off right now. You can hang a Switch on any action as a condition, or write it into a Custom Macro as |cnHIGHLIGHT_FONT_COLOR:[$fishing]|r.|n|nClick one and the right side shows what it is set to. The button in the corner above makes a new Switch."
L["SWITCHES_HELP_DETAIL"] = "What the Switch picked on the left is set to: how it is decided, and what it comes up as when you log in, and when you change to a specialization that a different setting covers. You can set that one way for the whole account and another way for one class, one specialization or one character.|n|nThe two tabs above pick between those settings and a list of everything that uses this Switch."
-- Under a blank line in every layer tab's tooltip, bottom and side.
L["TAB_LAYERS_TOGETHER"] = "Keys from every layer that covers this character work together."
L["TAB_DESC_SHARED"] = "Every character on the account."
L["TAB_DESC_CHARACTER"] = "This character only."
-- The instruction line on the `Target` row, put together by `ActionMenuTree.lua`'s `TargetSentence`.
--
-- **The second sentence is the surprising half.** A picked target is taken out of every
-- redirection, the two keys included: a key still held from the key pressed just before reads as
-- held, and would send the action somewhere the reader never chose (2026-09-15, owner).
--
-- **Every name is passed in, as the screen labels it.** The two keys and Mouseover Cast are the
-- client's own labels; Hover Cast and Auto Self Cast are the rows of the same action's Cast Options,
-- so the sentence can be matched against them (2026-10-11, owner).
--
-- **`UNIT_DISABLE` is named because it is the way back**, and its own label does not say that
-- picking it lets the others apply again.
L["TARGET_UNIT_DESC"] ="The action is used on the unit picked here without targeting it, even over a unit frame.|n|nWhile a target is picked here, nothing moves it: not the %1$s or the %2$s, not %3$s, not %4$s or %5$s. With %6$s picked, they all apply again."
-- Carried by every entry in the `Target` menu except `UNIT_DISABLE`, appended to whatever that entry
-- says for itself (`Groups.Target`). The parent row says it too (`TARGET_UNIT_DESC`); this
-- one exists because a reader can land on a single entry without passing the parent.
--
-- **Every redirection is named**, with the same six names `TARGET_UNIT_DESC` takes, in the same
-- order. Auto Self Cast is named although no key is held for it: it fires with no key at all, so
-- leaving it out would read as "that one still applies".
L["TARGET_UNIT_FIXED"] = "While this is picked, the action goes here: neither the %1$s nor the %2$s moves it, and %3$s, %4$s and %5$s are left out. With %6$s picked, they all apply again."
L["TARGET_UNIT"] = "Target"
-- The group an issue about the presses an action answers points at, the row that opens the menu
-- holding them, and the settings section holding the account-wide values those rows fall back on.
L["CASTING"] = "Cast Options"
-- **The row names the presses, not the values under it.** Four submenus each answering "and on this
-- press?" is what the reader is about to read, and a row that tried to say what each of them does
-- would be the menu written out on one line.
L["CASTING_DESC"] = "Which presses this action stands on, and where it goes on each of them."
-- The three rows inside a cast key's menu. **Each says what happens while the key is held**, which
-- is the question the reader opened the row with (`deciding-what-a-press-runs.md` §7).
--
-- **The two keys are named by the client's own labels** (`AUTO_SELF_CAST_KEY_TEXT`,
-- `FOCUS_CAST_KEY_TEXT`, the dropdowns in its settings), passed in as `%s` by `CastKeyRow`,
-- so the sentences here name the key the same way the row above them does. The same holds for the
-- two `_USUAL_DESC` lines below and for the settings screen's `SELF_CAST_KEY_DESC` group.
L["CASTING_SELF_CAST_KEY_DESC"] = "What this action does while the %s is held."
L["CASTING_FOCUS_CAST_KEY_DESC"] = "What this action does while the %s is held."
L["CASTING_SELF_CAST"] = "Cast on yourself"
L["CASTING_SELF_CAST_DESC"] = "Holding the %s sends this action to you."
L["CASTING_FOCUS_CAST"] = "Cast on your focus"
L["CASTING_FOCUS_CAST_DESC"] = "Holding the %s sends this action to your focus."
-- Follows the Self Cast Key, Focus Cast Key and Hover Cast rows' own sentence on the same line
-- (`WithUnitUnusedNote`). **Said always, not only on a Set Custom Target**, for the reason
-- `CAST_KEY_TARGET_PICKED` gives. The type is named because it is the case the reader cannot work
-- out: a macro or a mount is plainly not aimed. The type name is passed in.
--
-- **"Under your cursor", not "point at"** (2026-10-10). On these rows "point at" is whatever the
-- Hover Cast mode counts, and Set Custom Target ignores the mode: out of combat it also takes a
-- nameplate or a unit in the world, in combat only a handed-over unit frame.
L["CAST_KEY_UNIT_UNUSED"] = "Some actions do not use the unit they are sent to, such as %s, which takes its unit from under your cursor."
-- **One label for the middle value of all three rows**, because it is one answer: the action takes
-- its turn on that press and the press does not move it. The sentence under it is written per row,
-- since what is being turned down differs.
--
-- **"as usual" names the target, not the behaviour** (2026-09-22, owner). Written as "Cast as
-- usual" it read as "this action behaves normally", which is what the Hover Cast row's Off then did,
-- so two values on that row looked like the same thing. Pinned to the noun it can only be read as the
-- unit. On the Hover Cast row it is the default now (2026-10-04, owner).
L["CASTING_AS_USUAL"] = "Cast on the usual target"
L["CASTING_SELF_USUAL_DESC"] = "Holding the %s does not send this action to you. It goes where it would with no key held, and keeps its place among the actions on the key."
L["CASTING_FOCUS_USUAL_DESC"] = "Holding the %s does not send this action to your focus. It goes where it would with no key held, and keeps its place among the actions on the key."
L["CASTING_HOVER_USUAL_DESC"] = "Pointing at a unit does not send this action to it. It goes where it would with nothing pointed at, and keeps its place among the actions on the key."
-- **One label on all three rows, because it is one outcome** (2026-10-04, owner): the action sits
-- that press out and the next action on the key takes it.
L["CASTING_SKIP"] = "Skip this action"
L["CASTING_SKIP_DESC"] = "The action sits this press out, and the next action on the key takes it."
L["CASTING_HOVER_CAST_DESC"] = "What this action does while you point at a unit with no key held, and which units count as pointed at."
-- **The key decides, so the row says so and stops.** Nothing stored here reaches a bare click, and a
-- reader who came to change it is owed the reason rather than a row that does nothing.
--
-- **Not "always the unit you click"**: a unit picked under Target wins on this click too (`TwinUnitFor`), and
-- "aimed at" leaves room for the box inside Resolved Unit, which can send the press to the reader.
L["CASTING_HOVER_BARE_CLICK"] = "A left or right click with no modifier only runs on a unit frame, so there is nothing to choose here. The action is aimed at the unit you click. If this action has a target of its own, it goes there instead."
-- **It says where the answer comes from and then says what the answer is.** The mode lives in one
-- place for the whole account, and a row that only pointed at it would send the reader off to read
-- one word.
L["CASTING_HOVER_ACCOUNT"] = "Use the mode in Debind's settings"
L["CASTING_HOVER_ACCOUNT_DESC"] = "Whatever Hover Cast is set to in Debind's settings, which is %s right now."
L["CASTING_POINTED_CAST"] = "Cast on the unit you point at"
L["CASTING_POINTED_CAST_DESC"] = "Pointing at a unit sends this action to it."
-- **The fourth press has no key and no unit to name it by**, so it is named by the key alone.
-- Ticked is what every action did before any of these values existed.
--
-- **Unticked, what is left is the pointed press** (`deciding-what-a-press-runs.md` §7): at the usual
-- target or the pointed unit the action still runs while you point at a unit, and it sits out only
-- the press with nothing pointed at. "Don't run while pointing" with this unticked leaves nothing,
-- and that is said by the issue on the row, not here.
L["CASTING_NORMAL"] = "Normal Cast"
L["CASTING_NORMAL_DESC"] = "The action runs on a press with no key held. Unticked, it runs on that press only while you point at a unit, and a press with nothing pointed at goes to the next action on the key."
L["CAST_KEY_OFF_ACCOUNT_WIDE"] = "This key is turned off for every Debind key, in Debind's settings. What is set here is kept and does nothing until it is turned back on."
-- The four things the game does around a cast on its own. **Two of them the client names itself**
-- (`AUTO_SELF_CAST_TEXT`, `AUTO_DISMOUNT_FLYING_TEXT`) and those two are used; the other two have
-- no name in the client because its settings panel does not offer them, so they are written here
-- in the shape of the two it does name.
L["AUTO_CANCEL_FORM"] = "Auto Cancel Form"
L["AUTO_DISMOUNT_TEXT"] = "Auto Dismount"
-- **One sentence for all four rows, and it does not explain the feature** (2026-10-11, owner): every
-- player already knows what dismounting before a cast is, and the title is the row's name. **It does
-- not point at the game's settings panel**: two of the four are not in it.
--
-- **It says outright that the game's setting is changed, and for how long** (2026-10-12, owner).
-- Players are wary of addons that touch their settings, and the CVar written and put back around
-- the press (`ButtonAttributes.lua`'s `AutomaticsLines`) is the only way the feature works. "Within
-- the same press" and not "after the action runs": the old value is back while a cast with a cast
-- time is still going. "Switches to that value" and not "changes": picking what the game already
-- has changes nothing.
--
-- **Debind is the subject on purpose**, past "Read the subject too" in
-- `writing-user-facing-text.md`: the passive hides who switches the setting, which is the one thing
-- this reader is asking. `%1$s` and `%2$s` are `AUTOMATIC_ON` and `AUTOMATIC_OFF`.
L["AUTOMATIC_ROW_DESC"] = "Sets whether the game does this when this action runs. With %1$s or %2$s picked, Debind switches the game's setting to that value for each press and switches it back within the same press."
-- Under the sentence above, set apart by a blank line: the value it can be checked against. `%s` is
-- `AUTOMATIC_ON` or `AUTOMATIC_OFF`, read as the tooltip is drawn.
L["AUTOMATIC_GAME_VALUE"] = "The game's setting right now: %s"
-- **Their own keys, though `DISABLE` says `Off` in this window too.** That one is a condition that
-- constrains nothing. These are not: the label above them names a setting of the game's, so they
-- are that setting's two states and nothing else. Kept apart so a translator can use different
-- words where one will not carry both.
L["AUTOMATIC_ON"] = "On"
L["AUTOMATIC_OFF"] = "Off"
-- **The third answer, and the one every action starts on.** Named after the row it follows rather
-- than called a default, the way Hover Cast's account row is (`CASTING_HOVER_ACCOUNT`).
L["AUTOMATIC_GAME_SETTING"] = "Use the game's setting"
-- **It names the value the game has right now** (2026-10-11, owner), as `CASTING_HOVER_ACCOUNT_DESC`
-- does, and the row it sits under says it too (`AUTOMATIC_GAME_VALUE`): two of the four are in no
-- settings panel. `%s` is `AUTOMATIC_ON` or `AUTOMATIC_OFF`, read as the tooltip is drawn. **Not "for every other action"**:
-- another Debind action can set the same feature for itself. **Nothing here about Debind leaving the
-- setting alone** (2026-10-12, owner): read on its own, that makes the other two choices sound
-- riskier than they are.
L["AUTOMATIC_GAME_SETTING_DESC"] = "Whatever the game is set to, which is %s right now."
-- **One sentence for both rows, because it is one fact** (`WithPickedNote`): a picked target is
-- never moved by any of these presses, so on the key's own row and on Cast as usual alike the label
-- is not literal there. Neither row is locked for it: locking one would leave the other reading as
-- the value that still does what its label says.
--
-- **Written as the rule, so it can stand in every state** (2026-09-22, owner). Appended only while
-- a target was picked, it reached nobody who read these rows first and picked the target later; a
-- tooltip is opened once. The same reason it is phrased "if" rather than "this action has".
L["CAST_KEY_TARGET_PICKED"] = "If this action has a target of its own, it goes there on this press instead."
-- **Named apart from `TARGET_UNIT`.** That one is the target the reader picks; this row is what the
-- pick turns into at the press, once a held key or Hover Cast has had its say, and that is you or
-- your focus as often as a target. The two sit in one menu tree, where "Target" twice would read as
-- one thing (`implementing-focus-and-self-cast.md` §3-6).
L["RESOLVED_TARGET"] = "Resolved Unit"
-- **Formatted, not written out.** The second and third are the client's labels
-- (`AUTO_SELF_CAST_KEY_TEXT`, `FOCUS_CAST_KEY_TEXT`, the two modifier dropdowns in its settings),
-- the seventh is the Auto Self Cast row of Cast Options (`CastAutomaticLabel`), and the rest this
-- addon's own (`TARGET_UNIT`, `CASTING_AS_USUAL`, `POINTED_UNIT_CAST`, `CASTING_POINTED_CAST`,
-- `CASTING_NORMAL`), so a rename on either side carries into the sentence (`ResolvedUnitTooltip`).
--
-- **The pointed unit is reached by one Hover Cast value only** (2026-10-04, owner), so that value is
-- named rather than Hover Cast being "on": it has no off any more.
--
-- **A held key comes before the pointed unit**, and the order of the sentence says so: the pointed
-- unit is only reached with no key held.
--
-- **Cast as usual is named because it lands on the current target too.** A held key or a pointed
-- unit set to it sends the action where it would go with nothing held or pointed at, and the
-- conditions follow it there (`deciding-what-a-press-runs.md` §3). Without it the sentence
-- promises you or your focus on a press that goes neither way.
--
-- **"Sits the press out", not "does not go out".** A condition that fails hands the press to the
-- next action on the key; the old wording read as the press ending there. The words are
-- `CASTING_SKIP_DESC`'s, since it is the same outcome.
--
-- **Auto Self Cast is named** because it is what a reader expects to rescue a friendly spell on the
-- current target (2026-09-13, owner), and when the conditions fail the action does not reach the game.
--
-- **The pointed unit is the exception to the first sentence and stands right after it**: the same action is
-- asked again on the current target, by its Normal Cast record, before the key moves on.
--
-- **The sentence on the last box is there because the paragraph before it is false on an action with the box
-- ticked** (`falling-back-when-the-resolved-unit-fails.md` §7). The box is pointed at by place and
-- not by its label: the label opens on "Otherwise," and reads broken inside another sentence. It
-- names where the box does nothing, a picked unit and a held key's (`deciding-what-a-press-runs.md`
-- §1), and not the units it stands behind: "where that unit is the one you point at" was read as
-- leaving out the try on the current target (review, 2026-12-31).
L["RESOLVED_TARGET_DESC"] = "The unit this action is used on once the key is pressed: the one picked under %1$s. With none picked, it is you while the %2$s is held, your focus while the %3$s is held, the unit you point at while this action's %5$s is set to %6$s and you point at one, and your current target on any other press or on one set to %4$s.|n|nWhen the conditions set here do not hold for that unit, this action sits the press out and the next action on the key takes it. If that unit is the one you point at, the action is tried on your current target first, unless %8$s is unticked. The last box in this menu sends the press to you instead of sitting it out, but not where the unit was picked under %1$s or by a held key. %7$s does nothing for an action that sits the press out."
-- The box inside Resolved Unit (`fallbackToSelf`). **"Cast on yourself" is the window's own value**
-- (`CASTING_SELF_CAST`'s words), and it promises what that one does: the press goes out at you, and
-- whether the spell can be used on you is the game's (`falling-back-when-the-resolved-unit-fails.md`
-- §7). Put through a reader test with the tooltip below, summarised in that section.
L["RESOLVED_TARGET_FALLBACK"] = "Otherwise, cast on yourself"
-- **Two sentences, the same in every state** (3-6). The first is the box; the second names the two
-- places that already picked the unit, which the box leaves alone. **The second cannot go**
-- (2026-10-12, reviewed): with the first alone, every reader took the box to reach a held cast key
-- and an action with a unit picked under Target as well, and a healer with Target on Focus would
-- have met a dead press mid-raid with no sentence anywhere saying it was the design.
--
-- **"Goes to you", not "casts on you"**: the press goes out at you, and whether the spell can be cast
-- on you is the game's. `CASTING_SELF_CAST_DESC`'s verb.
--
-- **"Sends the press to you or your focus" and not "while the key is held"**: a cast key row set
-- to the usual target sends the press nowhere, and that press falls back
-- (`deciding-what-a-press-runs.md` §6 #76). The words are `CASTING_SELF_CAST_DESC`'s and
-- `CASTING_FOCUS_CAST_DESC`'s, so the sentence points the reader at those rows.
--
-- **What it leaves out, on purpose**: that a press with no target falls back (a missing unit fails
-- these conditions like any other), that the conditions are not asked of you (nobody asked), and
-- that the press sits out where the box does not reach (what the menu does without the box, and
-- `CASTING_SKIP_DESC` says it). A longer draft carrying all three was read right only by readers
-- who finished it (`falling-back-when-the-resolved-unit-fails.md` §7).
L["RESOLVED_TARGET_FALLBACK_DESC"] = "When the unit this action would be used on does not meet these conditions, the press goes to you instead. Not with a unit picked under %3$s, nor while the %1$s or %2$s sends the press to you or your focus."
L["TYPE_BLOCK"] = "Nothing"
L["TYPE_BLOCK_DESC"] = "The press does nothing. No action under it on the same key runs, and neither does anything else bound to the key.|n|nPut conditions on it to stop the actions under it in those cases only."
-- **Named for where the command is picked from**, WoW's Key Bindings list (owner, 2026-10-06).
L["TYPE_COMMAND"] = "WoW Binding"
-- The two types after which a key no longer runs Debind's actions. Built on `TYPE_BLOCK_DESC`, since
-- it is the same place in the key and the reader meets the three side by side in the picker. What the
-- key does instead comes first; that nothing under it runs is the second thing they need to know.
L["TYPE_COMMAND_DESC"] = "The key runs this command, the way it would if you bound it in WoW's own key bindings. No action under it on the same key runs either.|n|nPut conditions on it to run the command in those cases only."
-- The window that opens when one of the two is added (`handing-the-rest-of-a-key-to-the-game.md`
-- 2-9). The `%s` are `AUTO_SELF_CAST_KEY_TEXT` and `FOCUS_CAST_KEY_TEXT`. **Movement comes first in
-- the second paragraph** (owner): a key that keeps running is worse than a ping wheel left open, and
-- it is the likelier one with Give Key Back.
L["TAIL_NOTICE"] = "From where this action stands on the key, the key works outside Debind: it runs the command you picked, or whatever else is bound to it. It is reached when none of the actions above it run, and the actions below it are then not used for that press. A press with the %1$s or the %2$s held is the exception.|n|nSome bindings do one thing when the key goes down and another when it comes up. A movement key moves while held and stops when let go; a ping key opens its wheel and closes it. If the situation changes while such a key is held, the release does not reach that binding, so you can keep moving or the wheel can stay open."
-- **No receiver is named.** Debind only clears its own binding; what runs is whatever else is bound
-- to the key, which may be WoW's Key Bindings, another addon's binding, or nothing.
L["TYPE_GIVEBACK_DESC"] ="The key works as if Debind had nothing on it: whatever else is bound to it runs, and nothing if nothing is. No action under it on the same key runs either.|n|nPut conditions on it to give the key back in those cases only."
L["TYPE_FLYOUT"] = "Flyout"
-- **The client's own name for the act**, from the unit's right-click menu. Assigned here only.
L["TYPE_FOCUS"] = SET_FOCUS
-- **Numbers the two slots the client calls by one name.** `TRINKET0SLOT` and `TRINKET1SLOT` are
-- both "Trinket" and the two finger slots are both "Finger"; the character sheet tells them apart
-- by where they sit, and a list has nothing to tell them apart with.
L["USESLOT_NUMBERED"] = "%s %d"
L["TYPE_USESLOT"] = "Equipment Slot"
-- Says what the key follows, because that is what a reader is choosing between here: this row and
-- the item itself sitting in the Carried group below it.
L["TYPE_USESLOT_DESC"] = "Uses whatever you are wearing in this slot."
L["TYPE_ITEM"] = "Item"
-- An action whose saved type or value nothing can run. The row's name is what it was, beside this.
L["TYPE_INVALID"] = "Broken Action"
L["TYPE_MACRO"] = "Macro"
L["TYPE_MACROTEXT_DESC"] = "Creates a macro that lives in this addon and leaves WoW's macro slots free. It can aim at special units and read your Switches, which a macro in WoW's own list cannot.|n|nExample: |cnHIGHLIGHT_FONT_COLOR:/cast [@tank,exists] Rejuvenation|r"
L["TYPE_MACROTEXT"] = "Custom Macro"
L["TYPE_MOUNT"] = "Mount"
L["TYPE_PETACTION"] = "Pet Command"
-- **Unit frames only, on purpose.** Out of combat it also takes a nameplate or a unit in the world
-- (`UnitWatch.lua`, the mouseover fallback), but saying so here is more than the reader needs
-- (owner, 2026-10-10). The frame rule is the one that holds in combat, where it matters.
L["TYPE_SETCUSTOM_DESC"] = "Pins the unit whose frame you are hovering over as this custom target. A custom target holds a unit the way focus does: aim at it with |cnHIGHLIGHT_FONT_COLOR:@custom1|r or |cnHIGHLIGHT_FONT_COLOR:@custom2|r in a Custom Macro, or hand it to any action as its target.|n|nWorks over Player, Pet, Party/Raid, Boss and Arena unit frames."
L["TYPE_SETCUSTOM"] = "Set Custom Target"
L["TYPE_SETCUSTOM1"] = "Set Custom Target 1"
L["TYPE_SETCUSTOM2"] = "Set Custom Target 2"
L["TYPE_SETSWITCH_DESC"] = "Turns a Switch on or off. A Switch is an on/off value of your own that other actions take as a condition, so one key does one thing while it is on and another while it is off.|n|nRight-click it once it is in to pick which Switch it works, and whether the key turns that Switch on, turns it off, or toggles it.|n|nThe key works |cnHIGHLIGHT_FONT_COLOR:in combat|r too."
-- The same action's row in its own right-click menu. **Not `TYPE_SETSWITCH_DESC`**, which is written
-- for the picker: it explains what a Switch is and tells the reader to right-click, and whoever reads
-- this has done both. **"Toggles"**, as the radio under this row says (`SWITCH_ACTION_TOGGLE`).
L["TYPE_SETSWITCH_ROW_DESC"] = "Which Switch this action works, and whether the key turns it on, turns it off, or toggles it."
L["TYPE_SETSWITCH_ANY"] = "a Switch"
L["TYPE_SETSWITCH_OFF"] = "Turn Off %s"
L["TYPE_SETSWITCH_ON"] = "Turn On %s"
L["TYPE_SETSWITCH_TOGGLE"] = "Toggle %s"
L["TYPE_SETSWITCH"] = "Switch"
L["TYPE_SPELL"] = "Spell"
L["TYPE_TARGET"] = "Set Target"
-- **The client's own name for the act**, from its Click Casting window. Assigned here only.
L["TYPE_TOGGLEMENU"] = CLICK_BINDING_OPEN_MENU
-- The second half of both descriptions below: with nothing to cast, the key is still spent.
--
-- **It asks what you have, not which specialization you are in.** A specialization that has the
-- spell on paper is the same case while it is still unlearned, and a sentence naming the
-- specialization would miss it.
--
-- **`%s` is `CONDITION_SPELL_TO_CAST`**, passed by the caller, so a rename of that row reaches this
-- sentence.
L["TYPE_SPEC_RESOLVED_NONE_DESC"] = "The key is still taken when you have none, and the press does nothing. To hand that press to the next action on the key instead, set the |cnHIGHLIGHT_FONT_COLOR:%s|r condition."
L["TYPE_DISPEL"] = "Dispel"
L["TYPE_DISPEL_DESC"] = "Casts your specialization's friendly dispel, whichever it is right now."
-- **Dispel's own name and description, on purpose** (2026-09-29, owner): on this client both types
-- cast one spell, so they read as one thing.
--
-- **Read off the key at load**, so a locale that translates `TYPE_DISPEL` or `TYPE_DISPEL_DESC`
-- needs these two lines of its own as well, or the second one stays in English.
L["TYPE_DISPEL2"] = L["TYPE_DISPEL"]
L["TYPE_DISPEL2_DESC"] = L["TYPE_DISPEL_DESC"]
L["TYPE_RESURRECT"] = "Resurrect"
L["TYPE_RESURRECT_DESC"] = "Casts the resurrection that fits the press: your battle resurrection in combat, your mass resurrection on a dead group member or with no target, and your single one on any other dead friend."
-- The switches in a Resurrect action's own submenu beside Cast Options (2026-09-23, owner).
-- **Worded as what is allowed**, so ticked always means one more thing the key can do.
-- The submenu's name is the type's name the list draws, so it reads as that action's own.
L["RESURRECT_OPTIONS"] = "Resurrect Options"
L["REZ_NO_TARGET_MASS"] = "Allow mass resurrection with no target"
-- **Every description is read on every class** (2026-09-23, owner): the switches stand on any
-- character, so each one says where it applies rather than assuming the reader's class.
L["REZ_NO_TARGET_MASS_DESC"] = "Out of combat with no target, a press casts your mass resurrection, on a specialization that has one."
L["REZ_BATTLE_OUT_OF_COMBAT"] = "Allow battle resurrection out of combat"
L["REZ_BATTLE_OUT_OF_COMBAT_DESC"] = "Out of combat, a press on a dead friend casts your battle resurrection when you have no other resurrection for them, on a class that has one."
L["TYPE_RAIDBUFF"] = "Raid Buff"
L["TYPE_RAIDBUFF_DESC"] = "Casts your class's raid-wide buff, such as Power Word: Fortitude or Arcane Intellect."
-- The addon's own name, since the client has none for it: the game has no notion of a unit frame an
-- addon happens to know about. A header that spelled the feature out instead of naming it was the
-- worse of the two (2026-09-12, owner), so the row below repeats the name rather than dropping it.
-- **Everything true of both reaches is here, and what each reach covers is on its own entry**
-- (2026-09-12, owner). The row between them carries nothing: it was a third tooltip saying a third
-- piece of one explanation.
--
-- **The friendly-or-harmful sentence is the whole reason this feature stops where it does.**
-- Nothing in the client answers that question in a way a key could act on, so the unit goes out as
-- it is and a wrong one is silent: the spell lands on the current target, or on you, or nowhere.
-- The two boxes are labelled with the client's own `AUTO_SELF_CAST_KEY_TEXT` and
-- `FOCUS_CAST_KEY_TEXT`. **Unticked says where the action goes, not that the game takes over**: the
-- game's own handling stays off for a Debind key either way (`Debind.lua`).
L["SELF_CAST_KEY_DESC"] = "Holding the %s sends an action with no target of its own to you. An action with a target picked keeps going there.|n|nUnticked, Debind ignores that key, and the action goes where it would with no key held."
L["FOCUS_CAST_KEY_DESC"] = "Holding the %s sends an action with no target of its own to your focus. An action with a target picked keeps going there.|n|nUnticked, Debind ignores that key, and the action goes where it would with no key held."
-- Under the two above on the settings screen, with the key the game has now. **None gets no sentence of
-- its own** (2026-09-14, owner): the value and the line under it already say where to set one.
-- "Current" in the client's own `CURRENT_PET` shape.
L["CURRENT_SELF_CAST_KEY"] = "Current %1$s: %2$s"
L["CURRENT_FOCUS_CAST_KEY"] = "Current %1$s: %2$s"
L["CAST_KEY_CHANGE_IN_GAME_OPTIONS"] = "You can change it in the game's Options, under Combat."
L["POINTED_UNIT_CAST"] = "Hover Cast"
-- **What this row sets, and nothing else.** The feature itself is a page now
-- (`docs/ingamehelp/enUS/hover-cast.md`), reached by the link under the row: the explanation is
-- longer than a tooltip holds, and a reader who already knows what Hover Cast is comes here to pick
-- a mode.
L["POINTED_UNIT_CAST_DESC"] = "Which units count as pointed at.|n|nWhat an action does while you point at one is set on each action, in its right-click menu, and an action can use a mode of its own there as well."
-- **Entry names are Title Case**, which is what the client's own lists use
-- (`SELF_CAST_AUTO_AND_KEY_PRESS`, `SETTING_EMPOWERED_SPELL_INPUT_HOLD_OPTION`).
--
-- `UNITFRAME_LABEL` is the client's word for the frames. **No "only" on it**: a dropdown says that
-- already, and the word would have to come off again the day a third entry lands between the two.
L["POINTED_UNIT_CAST_FRAMES"] = "Unit Frames"
L["POINTED_UNIT_CAST_FRAMES_DESC"] = "The unit of the unit frame under your cursor. Away from a unit frame nothing is pointed at."
-- **The client's own word, because it is the client's own reach.** `ENABLE_MOUSEOVER_CAST` is
-- what the game calls the thing in its settings, and a Debind key is the one place it cannot do it
-- (`HELP_TARGETING_BODY`). A second name for one behaviour would leave the reader with two.
L["POINTED_UNIT_CAST_MOUSEOVER"] = "Mouseover"
L["POINTED_UNIT_CAST_MOUSEOVER_DESC"] = "The unit under your cursor, whether in the world, on its nameplate, or on a unit frame."
-- The label over the spells a Dispel, Raid Buff or Resurrect can cast on this character. **A noun
-- phrase, like the other labels**: listed under "Casts", several spells read as all of them going
-- out, where a press casts one.
L["LINE_TOOLTIP_SPEC_SPELL"] = "Spells for this character"
L["LINE_TOOLTIP_SPEC_SPELL_NONE"] = "None. This specialization has no such spell"
-- The same label over an action stored on another character or specialization, where each line
-- names the specialization its spells are for.
L["LINE_TOOLTIP_SPELLS_BY_SPEC"] = "Spells by specialization"
-- **Not "Pass Through"**: in the middle of a key's list it reads as a row that hands the press to
-- the next action, which is `CASTING_SKIP` and the opposite of this (owner, 2026-10-06). The same act
-- is already `GIVE_BACK_KEYS`.
L["TYPE_GIVEBACK"] = "Give Key Back"
L["TYPE_WORLDMARKER"] = "World Marker"
L["TYPE_ACTIONBUTTON"] = "Action Button"
L["UNABLE_TO_REGISTER_UNIT_FRAME_IN_COMBAT"] = "Some unit frames could not be registered in combat, so Debind's keys do not work on them until combat ends."
L["UNBIND"] = "Unbind key"
--- Asked before a key comes off two or more actions that share one.
---
--- **The whole point of the sentence is the last clause.** Taking a key off deletes nothing and the
--- reader can give each action a key again, so the obvious reading of "unbind" is that it can be
--- undone. What it actually costs is the grouping, and no field anywhere remembers it -- so if they
--- do not remember which ones went together, there is no way back to it.
---
--- **The count is what the box is for.** A single action is never asked about: there is no set there
--- to lose. What the reader is being told is the size of what comes apart.
---
--- "Separate actions" and not "lose their key", because losing the key is the part they asked for.
L["UNBIND_SCATTERS_CONFIRM"] = "|cnHIGHLIGHT_FONT_COLOR:%s|r share a key here. Taking it off leaves them as separate actions with no key, and nothing records that they went together - if you do not remember, you cannot put them back."
--- **The verb, not [Okay].** The reader is agreeing to the thing the sentence just described rather
--- than acknowledging that they read it, and the client's own destructive prompts name the act.
L["UNBIND_SCATTERS_CONFIRM_YES"] = "Unbind and separate"
L["UNIT_CUSTOM1"] = "Custom Target 1"
L["UNIT_CUSTOM2"] = "Custom Target 2"
-- **"Off", as the condition menus call the value that constrains nothing** (`DISABLE`): the same
-- job under two names reads as two different things. A key of its own so a translator can still
-- pick a different word for each position.
L["UNIT_DISABLE"] = "Off"
L["UNIT_FOCUS"] = "Focus"
L["UNIT_HEALER"] = "Healer"
L["UNIT_HOVER_DESC"] = "The unit on the frame you are hovering over"
L["UNIT_HOVER"] = "Unit Frame"
L["UNIT_MAINASSIST"] = "Main Assist"
L["UNIT_MAINTANK"] = "Main Tank"
L["UNIT_MOUSEOVER"] = "Mouseover"
-- **Only what is true of this entry alone.** Auto Self Cast used to be named here; every entry in
-- the menu now carries `TARGET_UNIT_FIXED`, which says it for all four, and saying it twice on one
-- tooltip reads as two different facts.
L["UNIT_NONE_DESC"] = "Turns the cursor into the targeting cursor even when you already have a target, and you pick where it lands."
L["UNIT_NONE"] = "Always Ask"
L["UNIT_PET"] = "Pet"
L["UNIT_PLAYER"] = "Player"
-- Read on whichever of the four role targets it hangs off, so "this role" names it and no label is
-- typed in again. **It says what happens otherwise**: with nobody or more than one in the role the
-- alias is cleared (`SPECIAL_UNIT_UNSET_MESSAGE_TOO_MANY` for the second), and a press aimed at it
-- goes to a unit that does not exist, not to the current target (`RESOLVE_UNIT_SNIPPET`).
--
-- "role" for Main Tank and Main Assist too, though the client calls those "marked": the settings
-- heading over all four is "Exclude Self from Role Targets", and one name is kept for them.
L["UNIT_ROLE_DESC"] = "Used on the one member of your party or raid who holds this role. With none, or more than one, there is no such unit, and the press does nothing."
L["UNIT_TANK"] = "Tank"
L["UNIT_TARGET"] = "Target"
-- **`nil` is one of the three and not a missing answer.** The game only asks this question of
-- keybinds (`ACTION_BUTTON_USE_KEY_DOWN`), so the entry names the game rather than the key
-- setting, and the settings screen shows in brackets which of the other two that setting comes to.
-- **A noun, like every other row label in the settings list** (2026-09-13, owner). The row sits under
-- the unit frame section, so "click" needs no subject.
L["UNITFRAME_CLICK_EDGE"] = "Click Timing"
L["UNITFRAME_CLICK_EDGE_DESC"] = "When a click on a unit frame casts: as the mouse button goes down, or as it comes back up."
L["UNITFRAME_CLICK_EDGE_DOWN"] = "Pressed"
-- Title Case like every other entry in a dropdown the client draws
-- (`SELF_CAST_AUTO_AND_KEY_PRESS`, `INTERACT_ICONS_DEFAULT`), which the one-word entries around it
-- could not show on their own.
L["UNITFRAME_CLICK_EDGE_GAME"] = "Game Setting"
L["UNITFRAME_CLICK_EDGE_UP"] = "Released"
L["UNNAMED_ACTION"] = "(Unnamed)"
-- Printed once a session, when another addon keeps taking a unit frame back the moment Debind
-- takes it. Debind gives that frame up; the addon that wanted it keeps working there.
--
-- **What the reader can act on is the second half.** They cannot see who is doing it and there is
-- nothing to switch, so the useful sentence is which of their keys will not work and where. "Some
-- of your unit frames" rather than a name, because the frame that lost is not one they can point
-- at either.
--
-- **One chat line**, like everything else this addon says there.
L["WARNING_MESSAGE_UNIT_FRAME_CONTESTED"] = "Another addon keeps claiming some of your unit frames, so Debind's keys do not work on them."
-- **The addon has stood down from settings written by a newer version of itself**, and will not
-- read or write one byte of them (`Profile.lua`). It goes out at login, and again every time
-- somebody tries to open the window, and it keeps going out on every login until the reader does
-- something about it, because the state it describes does not go away on its own.
--
-- **One chat line, like every other thing this addon says here.** It was three, one per thing to
-- say, and three lines land as three prefixes and three timestamps in the same frame as loot and
-- quest text. Wrapping costs nothing; a second entry costs the reader a second look.
--
-- **The symptom opens it, not the cause.** What the reader is looking at is a character whose keys
-- have all stopped, and what they are looking for is why that happened. The reassurance came first
-- until this was read on a screen, and there it had nothing to attach to yet.
--
-- **"Put the newer version back", not "update".** Rolling an addon back is something people do on
-- purpose, and telling somebody to undo what they just deliberately did reads as not having
-- understood them. This sentence is true either way.
--
-- **No version number in it.** The one this build could name is its own, and the number the reader
-- needs is the one they came from, which nothing here knows.
L["NEWER_PROFILE_MESSAGE"] = "None of your keys work: what Debind saved is from a newer version and this one cannot read it. Nothing was changed, so put that version back and it all returns. Or type |cnHIGHLIGHT_FONT_COLOR:/deb reset|r to wipe it and start over."
-- The first of the two steps. It says what goes and that it is final, and **ends on the token**, so
-- the thing to be typed is the last thing read and sits directly above the typing. Nothing to count
-- and nothing to remember (`Profile.lua`).
--
-- **"on every character of this account" is not decoration.** One file holds the whole account, so
-- somebody typing this on an alt they barely play is about to delete their main's keys too.
--
-- The token itself is never translated: every command this addon has is English already.
--
-- **Not "everything Debind saved"** (`WipeStoredProfile`): the snapshots are kept in a saved variable of
-- their own and stay. %s is the Storage tab's title (STORAGE_TITLE).
L["NEWER_PROFILE_RESET_PROMPT"] = "This wipes all your actions, keys, Switches and Debind settings, on every character of this account, and cannot be undone. Your snapshots in %s stay. To go ahead, type: |cnHIGHLIGHT_FONT_COLOR:/deb reset confirm|r"
-- **This version could not bring the saved settings over to its own shape** (`TryMigrateDB`), and
-- stood down without touching them. A dialog and not a chat line, unlike the newer-version case
-- above: the client hides Lua errors by default, so without this the addon is simply dead with no
-- word, and the reader has a choice to make that a typed command would hide.
--
-- **The settings are not called broken.** What failed is usually this version's code, and the data
-- is fine; a different version reads it. That is also why keeping is the first answer and why it
-- names the two ways forward.
--
-- **The buttons are not named in the text** (`writing-user-facing-text.md`); the sentences say what
-- keeping and resetting do.
L["MIGRATION_FAILED"] = "None of your keys work: Debind could not bring the settings it saved over to this version.|n|nKeeping them leaves them exactly as they are. If this looks like a bug in Debind, put back the last version that worked, or try a newer one. Until then Debind does nothing and does not ask again at login; opening it brings this back.|n|nResetting wipes them on every character of this account."
L["MIGRATION_FAILED_KEEP"] = "Keep"
L["MIGRATION_FAILED_RESET"] = "Reset"
--- The second step, because the first is one click on a dialog that comes up at login. Says what
--- goes, what stays and that it is final, for the reasons `NEWER_PROFILE_RESET_PROMPT` gives; %s is
--- STORAGE_TITLE here too.
L["MIGRATION_FAILED_RESET_CONFIRM"] = "This wipes all your actions, keys, Switches and Debind settings, on every character of this account, and cannot be undone. Your snapshots in %s stay."
-- What /deb and the addon compartment entry answer in a build that has no window to open.
L["NO_WINDOW_MESSAGE"] = "This build of Debind has no window to open. Your keys work as they are."
-- 창을 덮는 판. **"왜 이 화면을 보고 있나"를 먼저 답한다** - 사용자는 자기가 무언가를
-- 껐다는 사실과 이 화면을 연결하지 못한다. 그다음이 "그게 뭔데"이고, 마지막이 부탁이다.
-- 순서를 뒤집으면(부탁부터) 이유는 안 읽히고 [필요 없음]만 눌린다.
L["MIGRATION_DIALOG_HEADER"] = "Debind"
L["MIGRATION_DIALOG_TITLE"] = "Your settings are still here - Debind just cannot reach them."
L["MIGRATION_DIALOG_BODY"] = "In case you missed it: this addon was called |cnHIGHLIGHT_FONT_COLOR:Debounce|r until version 3.0. Same addon, same settings. Version 3.1 renames the folder as well, and that is where WoW keeps your settings file - so the companion addon |cnHIGHLIGHT_FONT_COLOR:Debind Migration|r is now the only thing that can read the old one. Right now it is switched off.|n|n|cnGREEN_FONT_COLOR:Turning it on is the right answer in every case.|r It is barely an addon - no code, nothing that runs, nothing to slow down. Debind opens it once per character to read the old file, and once every character has been through it is never loaded again. All it costs you is one line in your addon list.|n|nUntil you answer, Debind will not open. Closing this window asks again next time you log in."
L["MIGRATION_DIALOG_ENABLE"] = "Turn it on and reload"
-- 거절 둘의 **범위를 글자가 진다.** 되돌릴 버튼이 없으므로 어디까지 걸리는지 읽고 누르게 한다.
-- 캐릭터 단위가 따로 있는 이유는 애드온 활성 상태가 캐릭터별이기 때문이다(XML의 근거).
L["MIGRATION_DIALOG_DECLINE_CHARACTER"] = "Start fresh on this character"
L["MIGRATION_DIALOG_DECLINE_ACCOUNT"] = "Start fresh on every character"
-- 폴더가 아예 없는 경우. **켜기 버튼이 할 수 있는 게 없어서 숨긴다** - `EnableAddOn`은 없는
-- 애드온에 아무 일도 안 하고, 리로드하면 같은 창으로 돌아온다. 그러면 남는 선택지가 되돌릴 수
-- 없는 둘뿐이므로, 다시 받는 길을 먼저 알려주고 창을 닫아도 된다고 말해준다.
L["MIGRATION_DIALOG_TITLE_MISSING"] = "The addon that holds your old settings is not installed."
L["MIGRATION_DIALOG_BODY_MISSING"] = "|cnHIGHLIGHT_FONT_COLOR:Debind Migration|r ships with Debind and holds the settings saved by 3.0 and earlier. It is not in your AddOns folder, so it was either removed or the install did not finish.|n|nDownloading Debind again puts it back, and your old settings are still on disk in the meantime - nothing has been lost.|n|nYou can close this window and reinstall. It will ask again next time you log in.|n|nOnly answer below if you would rather start over without those settings."
-- **The companion loaded and read the old file, and this version failed to bring it over**
-- (`TryMigrateDB`). The enable button is hidden for the reason the missing case hides it: it would
-- reload into the same failure. Nothing of the old settings was added, the next login tries again,
-- and what can change the outcome is another version, so that is what the body says.
L["MIGRATION_DIALOG_TITLE_FAILED"] = "Your old settings could not be brought over."
L["MIGRATION_DIALOG_BODY_FAILED"] = "This version of Debind read the settings saved by 3.0 and earlier, but could not bring them over. None of them were added, and the old file is left as it was.|n|nIf this looks like a bug in Debind, put back the last version that worked, or try a newer one. Every login tries again. You can close this window in the meantime.|n|nOnly answer below if you would rather start over without those settings."
-- The account's share has already come across and only this character's own is missing. **The
-- shared bindings are working right now**, and the reader reads this while watching them, so a
-- sentence lumping it into "your settings cannot be read" would contradict what is in front of them
-- and turn the question into whether to trust the dialog at all.
L["MIGRATION_DIALOG_TITLE_CHARACTER_ONLY"] ="This character's own bindings have not come across yet."
L["MIGRATION_DIALOG_BODY_CHARACTER_ONLY"] = "Your account bindings are already here - they moved when you logged in on another character, which is why most of your keys work.|n|nWhat is still missing is anything you set up for |cnHIGHLIGHT_FONT_COLOR:this character alone|r: its own layers and its custom targets. Those live in a separate file, and the companion addon |cnHIGHLIGHT_FONT_COLOR:Debind Migration|r is the only thing that can read it. Right now it is switched off.|n|n|cnGREEN_FONT_COLOR:Turning it on is still the right answer.|r If it turns out you never made character-specific bindings here, nothing happens and you are done. If you did, you get them back. Either way it stops asking.|n|nUntil you answer, Debind will not open. Closing this window asks again next time you log in."
-- **The three tooltips carry what a button label cannot**: that the answer cannot be undone, that
-- the old file stays, and that characters not logged in yet are reached too. One that only
-- restated its label would be worse than none. **All three have one**: with one missing, a reader
-- who hovers it takes the dialog for one without tooltips and stops looking at the others.
L["MIGRATION_DIALOG_ENABLE_TOOLTIP"] ="Enables |cnHIGHLIGHT_FONT_COLOR:Debind Migration|r for every character and reloads your interface.|n|nThis character's settings are back as soon as the reload finishes. Your other characters keep theirs until you next log in on them - each one brings its own across on its own first login, whenever that is. Nothing else to do."
L["MIGRATION_DIALOG_DECLINE_CHARACTER_TOOLTIP"] = "This character starts with no bindings, and is never asked again.|n|nOther characters are unaffected - they will still be offered their settings.|n|n|cnRED_FONT_COLOR:This cannot be undone from inside the addon.|r Your old file is left untouched on disk either way."
L["MIGRATION_DIALOG_DECLINE_ACCOUNT_TOOLTIP"] = "Debind stops offering old settings to |cnHIGHLIGHT_FONT_COLOR:every character on this account|r, including ones you have not logged in on and ones you make later.|n|n|cnRED_FONT_COLOR:This cannot be undone from inside the addon.|r Your old file is left untouched on disk either way."
L["WARNING_MESSAGE_LEGACY_ADDON_STILL_INSTALLED"] = "An older full copy of this addon is still installed and sets keybinds too, so it and Debind act on the same keys. Reinstalling or updating Debind replaces that folder with the small |cnHIGHLIGHT_FONT_COLOR:Debind Migration|r companion. Do not just delete the folder - characters you have not logged in on since updating still have their settings in it."

-- Taking the badge off imported actions. **The verb is about the reader, not the action** -
-- nothing is being changed or repaired, they are saying they will have it.
--
-- **It is the moment a key starts working.** What arrives keeps the key it was sent on and the badge
-- is the only thing holding it back, so this press puts it live. It used to be the opposite - what
-- arrived sat on a number the build skipped - and the sentence that said so went with the number
-- (`building-export-import.md` 12절).
--
-- **"As mine" came off** (2026-08-23, 소유자). It marked the answer while there was nothing else in
-- the menu it could be confused with; the item beside it now is the same verb with a key picked
-- first, and the two read as a pair only if the plain one is plain. `ORDER_ACCEPT` on the row is
-- the same word for the same press, which is what one thing having one name means.
L["APPROVE_IMPORT"] = "Accept"
-- The row above the two columns, which is the only thing on that row while anything is waiting.
--
-- **It names the state, and the two answers to it are in the menu it opens.** Two buttons stood
-- here - [Accept all %d] and [Reject all %d] - and a label per answer meant the row could not be
-- one control. Naming the state instead is what folds them: a reader who has not decided yet is
-- told what there is to decide about, and both verbs are one press away.
--
-- **"Pending" is the client's word for exactly this** - something that arrived and is waiting on
-- the reader to say yes or no (`COMMUNITIES_MEMBER_LIST_PENDING_INVITE_HEADER` = "Pending Invites
-- (%d)", `CLUB_FINDER_PENDING_REQUESTS`). It is a third name for the state on this screen, after
-- the filter tick's "Not Accepted Yet" and the menu items' "still waiting", and it earns that by
-- being the only one of the three that has to stand **alone**: the other two sit inside a sentence
-- or a verb that supplies what is being waited on, and a button on an empty row has neither.
--
-- **"Action" is the reader's word for the thing being counted.** `|4` is the client's own plural
-- form, resolved when the string is drawn rather than by `format`.
--
-- **It breaks off** (2026-08-23, 소유자). The press opens a menu rather than doing anything, and a
-- label that names a state on a button that acts is the one shape a reader cannot tell apart from a
-- label that names a state on a button that asks. The tab's own [Add to My Setup...] breaks off for
-- the same reason.
L["IMPORT_PENDING"] = "%d Pending |4Action:Actions;..."
-- **Two facts, and the reader needs both before opening the menu.** What the state means - none of
-- this is doing anything - and how far the count reaches, which is the one thing they cannot see
-- from here (the same reason `APPROVE_ALL_IMPORT_DESC` has to say "wherever it went").
--
-- **It does not repeat the number**; the title is the button's own text and already carries it.
L["IMPORT_PENDING_DESC"] = "These came in from a snapshot and do nothing until you accept them - no key of yours behaves any differently while they wait. The count is everything still waiting anywhere in your bindings, including specializations you are not in."
-- **Both mouse buttons, so neither is named.** Saying "left-click" would make the right one look
-- like something else; saying both would spend a line on a distinction that does not exist here.
L["IMPORT_PENDING_INSTRUCTION"] = "Click for what can be done to all of it."
-- Accepting everything at once, which is the ordinary way out.
--
-- **The number is not here, and there is still no confirmation box.** It used to be - this was a
-- button on the row above the columns and read "Accept all %d", with that number standing in for
-- the box, since the one useful thing such a box could have said is how much is about to start
-- working. What carries it now is the button this menu opens off, which reads `IMPORT_PENDING` and
-- is on screen the whole time the menu is: the count is one widget away rather than gone, and it is
-- the same count because both come from `CollectArrivedActions`.
--
-- **"all" is the whole of the scope, and it means the profile.** The heading menu's items name the
-- subset they gather instead (`KEY_HEADER_APPROVE`) precisely because "all" would overpromise
-- there; here it does not.
L["APPROVE_ALL_IMPORT"] = "Accept all"
-- **It has to say "wherever it went"**, because the count includes actions on specializations you
-- are not in, and those are on no list the reader can see from here.
--
-- **And it has to say that these go live.** They arrive on the keys the sender had them on and the
-- badge is the only thing holding them back, so taking the badge off is the moment they start
-- working. It used to say the opposite, truthfully: what arrived sat on a number the build skipped,
-- so accepting could not reach a key. That number is gone
-- (`building-export-import.md` 12절) and the sentence went with it.
L["APPROVE_ALL_IMPORT_DESC"] = "Accepts everything that is still waiting, wherever it went, including other specializations. They start working on the keys they came in on. If any of those is a key you already use, you will be asked what to do about it first."
-- Asked once for the whole batch, when accepting would take keys the reader is using.
--
-- **Two doors reach it and the sentence has to be true from both** (2026-08-23, 소유자). [Accept
-- all] takes every badge in the profile, so it opened "%d actions are waiting" - which the storage
-- tab's [Add and Accept] makes false twice over: nothing was waiting, since that press is what put
-- them there, and the count is what that press placed rather than the backlog. What both have in
-- common is the moment: some keys are about to change hands.
--
-- **Two numbers, and they count different things.** The first is how many actions start working,
-- which is what the reader pressed for. The second is how many of their own are standing on the
-- contested keys, which is what the answer decides the fate of.
--
-- **Both count actions** (2026-08-23, 소유자). The second one counted key groups, on the grounds
-- that a group is the unit at risk - taking a key off four actions leaves four loose ones and no
-- record that they went together (`KEY_GROUP_CONFLICT_UNBIND_DESC`). A group is not a thing the
-- reader has ever been shown a count of, though, and two numbers in one sentence counting two
-- different units is a sentence nobody can read at speed.
--
-- **And a hedge went with it.** It read "some of them came in on keys you already use", which is a
-- vague quantity standing in front of an exact one. There was nothing for the vagueness to cover
-- once both numbers count the same thing.
--
-- **The question asks who gets the key, not what happens to one side.** It read "What should happen
-- to yours?" while the answers were two, and stayed there when a third was added - at which point
-- [Merge] was not an answer to the question above it. Every one of the three names a winner, so the
-- question has to be the one they all answer.
L["APPROVE_ALL_OCCUPIED"] = "|cnHIGHLIGHT_FONT_COLOR:%1$s|r |4is about to take the key it:are about to take the keys they; came in on, and |cnHIGHLIGHT_FONT_COLOR:%2$s|r of yours |4is:are; already there.|n|nWho gets those keys?"
-- **The answer that changes nothing of what is already there**, and first because that is where
-- Enter lands.
--
-- **`Existing` and not `Mine`.** The pair with `Incoming` is exact - the two words name the two
-- sides and neither claims anything about them. `Mine` claims one thing that is not always true:
-- what came in can be the reader's own backup (`Create` makes a payload out of this profile), and
-- then both sides are theirs and the label says otherwise. That is the same fault `Theirs` was
-- turned down for on the other button.
L["APPROVE_ALL_KEEP_EXISTING"] = "Keep existing"
-- What the label cannot say: **the incoming ones still arrive.** This answer is about the key, not
-- about whether to take them - the reader already pressed accept - so what steps aside is the key
-- and they land unbound. That is the state everything used to arrive in before an arrival kept the
-- key it was sent on (`building-export-import.md` 12절).
--
-- **And that it is only the contested keys.** Anything that came in on a key nobody was using takes
-- that key whichever of the three is pressed.
L["APPROVE_ALL_KEEP_EXISTING_DESC"] = "Only on the keys you are already using. What came in on those ends up with no key at the bottom of the list, where you can give it one. Anything that came in on a free key takes that key either way."
-- The other exclusive answer. **`Take` rather than `Overwrite`** - nothing is deleted and your
-- actions only lose the key, so a word that says "destroyed" would have to be walked back by its own
-- tooltip. It also puts both labels on one axis: each of the three names what ends up on the key,
-- and the reader reads the set instead of each label.
L["APPROVE_ALL_TAKE_INCOMING"] = "Take incoming"
-- The other answer, and the design note always had the two side by side. **The same set as
-- [Accept all], opposite verb** - two items standing together must not quietly mean different
-- amounts.
--
-- **The pair is accept/reject, and it must not be crossed with keep/discard.** Both are pairs the
-- reader already owns, so borrowing one word from each leaves them looking for the missing halves.
--
-- **Not keep/discard, because "keep" would say the thing is already running** - it asks whether to
-- let something continue, and the one fact quarantine exists to establish is that none of this is
-- doing anything yet. The button would contradict the badge. ("Reject" not naming the removal is
-- the smaller cost, and the prompt below spends one clause on it.)
L["REJECT_ALL_IMPORT"] = "Reject all"
-- **The second sentence is what makes rejecting pressable**: it is the reversible half. It cannot
-- promise the snapshot is still there, since the reader may have deleted it from Storage, so it
-- says only that rejecting leaves Storage alone (2026-10-11, owner). `%s` is `STORAGE_TITLE`.
L["REJECT_ALL_IMPORT_DESC"] = "Removes everything that is still waiting, wherever it went. The %s tab is left as it is: if the snapshots are still there, you can add them again."
-- The third scope [Assign a key] is offered at, after a row (`ACTION_SET_KEY_DESC`) and a heading
-- (`KEY_HEADER_SET_KEY_DESC`). **The label is the same three words in all three**, since the act is
-- one act and the same window opens; the scope is what the three tooltips are for.
--
-- **The second half is the row's warning, and it is needed more here than there.** A selection can
-- hold part of a key group, so the rows left behind are ones the reader chose not to pick rather
-- than ones they never saw - and a key coming apart shows nothing at all until both halves fire.
L["BULK_SET_KEY_DESC"] = "Sets one key for everything you picked, in one go.|n|nAnything you did not pick stays on the key it is on, even where it shares that key with something you picked. Both keys still work; they just stop working as one."
-- The same item when an arrival is among the picks: giving a key takes it, and the line above does not say
-- so. Said once, ahead of the warning, which holds for the rest all the same.
L["BULK_SET_KEY_ACCEPT_DESC"] = "Sets one key for everything you picked, in one go, and takes the ones still waiting: they start working on that key.|n|nAnything you did not pick stays on the key it is on, even where it shares that key with something you picked. Both keys still work; they just stop working as one."
-- **Why [Move to] and [Copy to] are dead on the multi-selection menu.** Neither names the act, since
-- one string stands on both - and a sentence naming it would have to be two, saying the same thing
-- about the same rows.
--
-- **Two of them, because the way out differs.** With some of the picked rows still waiting, the
-- selection is what to change; with all of them waiting there is nothing to take out of it, so what
-- is left to do is accept, and that item is two rows further down the same menu.
--
-- Neither says why moving is refused. The reason is that what arrived is ordered the way its sender
-- ordered it, which is a sentence about machinery the reader has no reason to hold - and the answer
-- to "why not" is the same in both cases anyway: it has not been accepted yet.
L["BULK_BLOCKED_ALL_IMPORTED"] = "None of what you picked has been accepted yet. That has to come first."
L["BULK_BLOCKED_SOME_IMPORTED"] = "Some of what you picked has not been accepted yet. Take those rows out of the selection."
-- A single row's [Move to] and [Copy to] on something not accepted yet. `BULK_BLOCKED_ALL_IMPORTED`
-- speaks of "what you picked", and a row somebody right-clicked is not a pick.
L["MOVE_BLOCKED_IMPORTED"] = "This has not been accepted yet. That has to come first."
-- **Why an item is dead on the menu over several rows**: it belongs to one action at a time
-- (importance, the known condition, the two macro items). The way out is the selection, so that is
-- what the sentence says; why each of those cannot go on many is not the reader's question here.
L["MENU_BLOCKED_ONLY_ONE"] = "This can only be changed on one action at a time. Pick just one."
-- Dead because some of the picked rows cannot carry this at all, as a macro takes no target. The way
-- out is the one `BULK_BLOCKED_SOME_IMPORTED` gives, and in the same words.
L["MENU_BLOCKED_SOME_CANNOT"] = "Some of what you picked cannot have this. Take those rows out of the selection."
-- After a row's label on the menu over several rows, **only where the picked rows disagree**: how
-- many of them hold this. The title above already says how many were picked, so the number reads
-- against it without a word.
L["MENU_MIXED_COUNT"] = "(%d)"
-- The single one, from a row's right-click menu.
L["REJECT_IMPORT"] = "Reject"
-- **The second sentence is the whole reason this has a tooltip**, and it is the one [Reject all]
-- ends on, for the same reason. Only the first half differs, because this one is aimed at a single
-- row.
--
-- Its opposite number is `ORDER_ACCEPT_DESC`, which the menu borrows from the row's accept button.
-- There was nothing to borrow for this half - no row carries a reject button.
L["REJECT_IMPORT_DESC"] = "Removes this one. The %s tab is left as it is: if the snapshot is still there, you can add it again."
-- **The second sentence is what makes this pressable.** Without it this reads as the destructive
-- half of the pair, when it is usually the reversible one - accepting is what cannot be undone.
-- **Still a confirmation** (2026-10-11, owner): if the snapshot is gone the reject is final, and at
-- the press the reader cannot tell.
--
-- `|4` follows the count of actions, so the snapshot is "what they came from" rather than a count
-- of its own. `%2$s` is `STORAGE_TITLE`.
L["REJECT_IMPORT_CONFIRM"] = "Reject |cnHIGHLIGHT_FONT_COLOR:%1$s|r that came in and |4has:have; not been accepted?|n|n|4It is:They are; removed. The %2$s tab is left as it is: if what |4it:they; came from is still there, you can add |4it:them; again."
--- The one-shot in the options menu. **A sweep of what the reader already has**, not of what is
--- arriving - two payloads made by the same person share their account layer, and bringing both in
--- leaves that layer holding the same action twice.
---
--- "Duplicate" and not "identical": the client uses neither on a button, and between the two only
--- one says the second copy is redundant rather than merely alike.
L["REMOVE_DUPLICATES"] = "Remove duplicate actions"
--- Three things the label has no room for, and each of them changes what the reader expects.
---
--- **Which two count as the same one**: everything about the action including the key, so two on
--- different keys are two bindings and stay.
--- **How far it looks**: inside one layer only. The same action on the general layer and on a
--- specialization layer is the stack this addon is for, not a mistake.
--- **What it keeps**: the one that runs first, so nothing about what a key does moves.
L["REMOVE_DUPLICATES_DESC"] = "Looks for actions that are exactly the same - same key and all - sitting in the same layer, and removes the extra copies. The one that runs first stays. The same action on two different layers is left alone: that is how a specialization overrides the general list."
-- **말줄임표는 창이 뜬다는 뜻이 아니라 더 물어본다는 뜻이다.** 이 줄은 무엇으로 바꿀지를
-- 골라야 끝나므로 옆의 MOVE_TO / COPY_TO와 같은 꼴이다. EDIT_MACRO와 CONVERT_TO_MACRO_TEXT는
-- 창이 뜨지만 더 묻는 것이 없어서 안 단다.
L["REPLACE_ACTION"] = "Replace..."
-- **It opens on what the row does, and then on what survives it** (2026-09-22, owner). The second
-- half is what separates this from deleting the row and adding another, and it is the whole reason
-- the row is here; it matters more now that the row stands beside [Delete].
--
-- **No list of what can be picked.** Spell, item, macro, mount, toy: the picker holds them and
-- naming them here is a second list to keep current.
--
-- **What is dropped is not named.** `WriteEntry` decides that, and a list written out here goes quietly
-- wrong the day it grows; no check can see it. The confirmation names them, as `ReplaceLosses` answers
-- them.
--
-- **Written as a rule rather than as "if anything does not fit".** A tooltip is read once, so a
-- clause that is false for half the readers who open it is a clause that misleads half of them.
L["REPLACE_ACTION_DESC"] = "You pick something else for this action to do. The key, the conditions, the Importance and its place in the key's order stay.|n|nAnything set on it that the new one cannot use is removed, and you see what goes before anything changes."
--- 무엇을 고른 **뒤에** 서는 확인 창이라, 머리줄이 바꿀 것의 이름을 댈 수 있다. 고르기 전에는
--- 못 하던 것이고, 이 창이 언제나 설 수 있는 이유이기도 하다.
L["REPLACE_CONFIRM_ONE"] = "Replace this action with |cnHIGHLIGHT_FONT_COLOR:%s|r?"
L["REPLACE_CONFIRM_MANY"] = "Replace |cnHIGHLIGHT_FONT_COLOR:%1$s|r with |cnHIGHLIGHT_FONT_COLOR:%2$s|r?"
--- 목록에 들어가는 이름은 메뉴가 쓰는 것 그대로다(`TARGET_UNIT`, `CONDITION_KNOWN`). 읽는
--- 사람이 거기서 정해둔 것이라, 낱말이 다르면 무엇을 잃는지 찾아야 한다.
---
--- **"conditions"라고 못 적는다.** 대상은 조건이 아니다. 둘을 덮는 낱말이라야 한다.
L["REPLACE_CONFIRM_LOSES"] = "The following settings are removed:"
--- Said under the description while the portrait is dark for want of a repeat. **A line on the tooltip
--- rather than a box**: nothing is pressable then, and a dialog saying "no" is a dialog to dismiss.
L["REMOVE_DUPLICATES_NONE"] = "No duplicate actions to remove."
--- **The count is the whole question.** Naming them would be the same name repeated, which is what
--- a duplicate is.
---
--- **And it says nothing is lost**, which is what makes one press over rows the reader has not
--- looked at offerable at all: every one of these has a twin staying behind.
L["REMOVE_DUPLICATES_CONFIRM"] = "Remove |cnHIGHLIGHT_FONT_COLOR:%s|r that |4is a duplicate:are duplicates;?|n|nEach one is an exact copy of another in the same layer, and the copy that runs first is staying. Nothing your keys do will change."
-- **The filter dropdown, one tick per value.** Two axes, and each is written out value by value
-- rather than as one switch that hides a side, so that every tick means the same thing: show this
-- too. A switch called "off-spec" would mean the opposite of its neighbours - ticking it would add
-- rows where ticking the others removes them.
--
-- The client's own shape, from the collection windows: [Collected] / [Not Collected] side by side,
-- all ticked to begin with, and untick everything on one axis and the list is honestly empty.
--
-- **Title Case, because that is what the client's filter items use** - [Collected] / [Not Collected]
-- / [Usable Items] in the collection windows, and `NOT_BOUND` below is one of those strings.
--
-- **Layers, not specializations.** The layers do not match specializations one to one: General,
-- the class and the character apply in every one, and each specialization has two of its own. A
-- row on a live layer whose own condition leaves this specialization out stays on the active side
-- (2026-09-15, owner). "Specialization" here filed it with the other specializations' layers, and
-- the reader took it for something that comes back by itself.
--
-- Both plural: several layers are active at once.
L["FILTER_ACTIVE_LAYER"] = "Active Layers"
L["FILTER_INACTIVE_LAYER"] = "Inactive Layers"
-- The key axis. **Three values, and none of them overlaps another**: an action either presses on a
-- key, or is waiting to be accepted, or is neither.
--
-- **The word carries "key" with it.** The client's `NOT_BOUND` was tried here and taken back out:
-- there it stands beside a `Key:` label that supplies the subject, and alone in a list "Bound"
-- reads as soulbound first. `OVERVIEW_EMPTY` already says it the way that closes - "No key is
-- bound yet".
--
-- **Not "assigned", though the addon says that too.** [Assigned Target] has that word in this same
-- window, and one word naming two things on one screen is how a reader ends up thinking there is
-- a connection.
--
-- "No Key Bound" is narrower than it sounds: what is waiting to be accepted has no key either, and
-- the line below carries that. The three standing together is what makes it read - a reader picking
-- among three does not take one of them for the whole.
L["FILTER_KEYED"] = "Key Bound"
L["FILTER_UNKEYED"] = "No Key Bound"
-- **"Accepted" is the word the rest of the import uses** (`APPROVE_IMPORT`, `LINE_TOOLTIP_IMPORTED`),
-- so this is not a new idea for the reader - it is the same state named where it can be filtered on.
L["FILTER_PENDING"] = "Not Accepted Yet"
L["SORT"] = "Sort"
L["SORT_BY_KEY"] = "Key & Order"
-- Empty right-hand list because a filter took everything out. **Different from the search one**:
-- that reader knows what they typed, and this one has to open the dropdown to see which value is
-- unticked. **"Unticked", not "switched off"**: a Switch is a thing of its own in this window.
L["NO_ACTIONS_MATCH_FILTERS"] = "Nothing in this layer matches the filters. The dropdown above the left column shows which ones are unticked."
-- Empty left-hand column for the same reason. Different from the one above: that list is one
-- layer, this one is the whole keyboard.
L["OVERVIEW_EMPTY_FILTERED"] = "Nothing matches the filters. The dropdown above this column shows which ones are unticked."
-- Everything picked turned out to have nowhere to go - the same two causes as
-- `IMPORT_COMMITTED_SKIPPED`, with nothing left over to report a count against.
L["IMPORT_NOTHING_PLACED"] = "Nothing came in - none of what you picked has anywhere to go here."
-- The line after [Add and Accept]. **Both halves are said** because a snapshot can hold either
-- kind: what the sender had on a key is on that key now, and what they had not bound yet cannot be,
-- so it lands the same way everything else does.
L["IMPORT_COMMITTED_KEYED"] = "Brought in %s on the |4key it:keys they; came with. Anything that arrived without one is unbound until you give it a key."
-- The line after [Add as Pending]. **Said out loud because the screen barely moves.** What just
-- arrived does nothing yet, so a press that did a lot looks like a press that did nothing.
--
-- **It does not say where to accept them** (2026-10-11, owner). The press is on the Storage tab and
-- the pending button is on Overview, so "at the top of the window" pointed at something the reader
-- was not looking at; and accepting is offered in more places than one (`STORAGE_ADD_QUARANTINED_DESC`).
L["IMPORT_COMMITTED"] = "Brought in %s. |4It is:They are; pending until you accept |4it:them;."
-- **Three things reach this and none is left out by the dialog**, so it names all three: another
-- class's layers, which adding does not take (`reshaping-stored-layers.md` 6-2), a specialization
-- this character's class does not have, and a layer a newer Debind invented.
L["IMPORT_COMMITTED_SKIPPED"] = "%s of them |4was:were; left out - another class's, a specialization this character does not have, or a layer this version does not have."
-- Switches never come in with the actions, so a name the reader has no Switch for lands as actions
-- that do nothing. The names, because that is what the reader goes and makes or brings in; a count
-- would send them looking. %1$s is the names joined with commas, %2$s the tab that brings them in
-- (`STORAGE_TAB_SWITCHES`), passed rather than retyped so a rename of the tab carries this along.
--
-- Only the names the snapshot holds. The ones it does not are the two after it, for one name and for several, and
-- the two after those are the same for an add from the reader's own bindings, where there is no snapshot to name.
L["IMPORT_COMMITTED_MISSING_SWITCHES"] = "Some of them use Switches you do not have: %1$s. They do nothing until you add those from the %2$s tab of this snapshot."
L["IMPORT_COMMITTED_ABSENT_SWITCH"] = "Not in this snapshot either: %s. Actions that use it do nothing until you make a Switch by that name."
L["IMPORT_COMMITTED_ABSENT_SWITCHES"] = "Not in this snapshot either: %s. Actions that use them do nothing until you make Switches by those names."
L["IMPORT_COMMITTED_UNDEFINED_SWITCH"] = "Actions that use %s do nothing until you make a Switch by that name."
L["IMPORT_COMMITTED_UNDEFINED_SWITCHES"] = "Actions that use %s do nothing until you make Switches by those names."
-- The line after them, for the names the reader already had. %s is the names joined with commas.
L["IMPORT_COMMITTED_OWN_SWITCHES"] = "Some of them use Switches you already have: %s. They follow yours, whatever the sender's were set to."
-- The right-click menu on an action in the preview: these two deletes and `STORAGE_VIEW_MACRO_TEXT`.
--
-- "This action" rather than the action's name: the row is under the cursor and the menu is over
-- it, so naming it again would be the menu reading the screen back.
L["STORAGE_DELETE_ACTION"] = "Delete this action"
L["STORAGE_DELETE_ENTRY"] = "Delete this snapshot"
-- The other item. %d is what is ticked, which starts as everything in the entry - so the number is
-- usually large and is usually not a number the reader chose.
L["STORAGE_DELETE_SELECTED"] = "Delete %d selected"
-- Which is why two or more ask. One does not: a menu is already enough hands not to reach by
-- accident, and the second look is for the count rather than for the act.
--
-- **Not "make it again"**: a pasted snapshot is somebody else's and cannot be made again here.
L["STORAGE_DELETE_SELECTED_CONFIRM"] = "Take |cnHIGHLIGHT_FONT_COLOR:%s|r out of this snapshot? This cannot be undone."
-- Why a menu item above is disabled, under its label. %s is the live row's name (`STORAGE_LIVE_TITLE`).
L["STORAGE_MENU_NOT_ON_LIVE"] = "Cannot delete from %s."
-- %s is the type's name (`TYPE_MACROTEXT`).
L["STORAGE_MENU_NOT_MACRO"] = "This action is not a %s."
L["STORAGE_NOTHING_SELECTED"] = "Nothing is selected."
-- The door that makes a row out of what this character has right now, beside the one that makes a
-- row out of a code somebody sent.
--
-- **The thing is named, and the reader is told the word rather than kept away from it** (2026-08-23,
-- 소유자, `0-DECISION-LOG.md`); the tooltip below is where they are told. **On screen the word is
-- "snapshot"** (2026-10-11, owner), while the code keeps `payload`. The verb that takes one into the
-- bindings stays "Add": "Restore" or "Load" would read as putting the bindings back the way they were.
--
-- **`Save` was here for one commit and did not hold.** It reads as the button that keeps a settings
-- screen, which is a thing this window has none of.
--
-- **No object and no range on it.** What this takes is everything the character has, including the
-- specializations they are not playing, so any range it named would be too narrow - and what it
-- makes is the row that appears right above it.
L["STORAGE_CREATE"] = "New Snapshot"
-- What the word means, on the button that makes one. **A tooltip is read by someone who stopped to
-- ask**, so it has the room to teach a word the list itself only uses.
--
-- **The two lines have two subjects and that is why they are two lines** (2026-08-23, 소유자). This
-- one is about the thing: what a payload is, and what having one is good for. The instruction line
-- under it is about the press. Written as one paragraph they came out as three sentences the reader
-- has to sort by subject as they go.
--
-- It says the two directions rather than the contents: a payload is worth having because it goes
-- somewhere, and both places it goes are one press away on this screen.
--
-- **"Copy of actions", not "set"**: a set in this window is the actions sharing one key.
L["STORAGE_CREATE_TOOLTIP"] = "A snapshot is a saved copy of actions, kept outside your bindings. Add one to your bindings later, or send it to somebody as a share code."
-- The press, in the line the client keeps for what a click does. It opens the menu below.
L["STORAGE_CREATE_INSTRUCTION"] = "Click to choose where it comes from."
-- The sources behind the [+] (`importing-clique-profiles.md` §1).
L["STORAGE_CREATE_FROM_CHARACTER"] = "From This Character"
L["STORAGE_CREATE_FROM_ACCOUNT"] = "From This Account"
-- The live row above the snapshots (`showing-live-bindings-in-storage.md`). **The snapshot menu's
-- own words** (owner, 2026-10-14, 6절 has the names turned down): a snapshot is taken from This
-- Account, and this row is This Account itself.
L["STORAGE_LIVE_TITLE"] = "This Account"
-- Its tooltip. The row changes with what it shows, so it is no backup to go back to after trying
-- things out, and the reader who would reach for it as one is told how to make one.
--
-- "Data", because the row holds Switches and account-wide settings as well as actions. "The whole
-- account's", not "account data": "Account" is the first tab's layer. Not "Debind's data": the
-- snapshots below are Debind's too. %s is the [+] menu's item (`STORAGE_CREATE_FROM_ACCOUNT`).
L["STORAGE_LIVE_DESC"] = "This row always shows the whole account's data as it is now, so it cannot be used as a backup. To make a backup, save it as a snapshot. Click |TInterface\\PaperDollInfoFrame\\Character-Plus:0|t at the top and choose %s."
L["STORAGE_SNAPSHOTS_HEADER"] = "Saved Snapshots"
L["STORAGE_LIVE_MARK_TOOLTIP"] = "The whole account's current data. Cannot be deleted."
-- A preview row's menu item, opening a Custom Macro's text in the copy dialog. "View", not "Copy":
-- the copying is the reader's, in that dialog.
L["STORAGE_VIEW_MACRO_TEXT"] = "View macro text"
-- The copy dialog's title for it. What is shown first, since the reader came to view it; the keys
-- stay, because the client copies with a button and an addon is not allowed to (`CopyToClipboard`).
L["STORAGE_MACRO_TEXT_TITLE"] = "Macro text (Ctrl-C to copy)"
-- Under the box. It stays editable, as the share code's box does (`DebindCopyFrameMixin:OnLoad`), and
-- an edit there reaches no macro.
L["STORAGE_MACRO_TEXT_NOT_SAVED"] = "Changes here are not saved."
-- Says "Share Code" because `STORAGE_COPY` does, and the two are the same code going opposite ways.
-- **No ellipsis**, though it opens a box rather than making the row: in a menu one reads as a
-- submenu behind the item (소유자, 2026-09-24).
L["STORAGE_CREATE_FROM_CODE"] = "From Share Code"
-- The one item with a submenu behind it, and the ellipsis says so (소유자, 2026-09-24).
L["STORAGE_CREATE_FROM_CLIQUE"] = "From Clique..."
-- Why that item is grey. It reads Clique's own saved variables, which exist only while it is loaded.
L["STORAGE_CREATE_FROM_CLIQUE_UNAVAILABLE"] = "Clique is not loaded."
-- Why it is grey while Clique is loaded and holds no profile to make one from. Grey and saying so rather than an
-- empty submenu, for the reason the item stands at all without Clique: an item that comes and goes is one the reader
-- never learns is there, and an empty submenu opens nothing and says nothing.
L["STORAGE_CREATE_FROM_CLIQUE_NO_PROFILES"] = "Clique has no profiles."
-- What a row nobody named is called, drawn and never stored as a name.
L["STORAGE_ENTRY_UNNAMED"] = "Unnamed Snapshot"
-- A profile's tooltip. Both lines stand whatever the profile holds: the characters that use it, and
-- how many actions it becomes -- Clique's two starting bindings are not counted, since nothing of
-- ours stands in for them. **A profile nobody uses gets a line of its own** rather than a word
-- dropped into `%s`, which read "Used by: no character".
L["STORAGE_CLIQUE_PROFILE_USERS"] = "Used by: %s"
L["STORAGE_CLIQUE_PROFILE_NO_USERS"] = "No character uses it."
-- Why a profile is grey when it becomes no action: one holding nothing, or only Clique's two starting bindings,
-- which the count of actions leaves out (above). A press would make an empty snapshot (the owner had it grey,
-- 2026-10-26).
L["STORAGE_CLIQUE_PROFILE_NO_ACTIONS"] = "None of this profile's bindings can be turned into actions."
-- In chat when a profile picked from that menu is not kept. The store turns a converted payload away only when
-- it would raise before anything could clean it (`PayloadIsImpossible`), which only a fault in the conversion
-- reaches. **It does not name the cause**: what that check looks for can grow, and a sentence naming today's one
-- thing would go false with nothing to tell. It is not the paste box's refusal either, which speaks of a share
-- code copied part of the way; there is no share code here.
L["STORAGE_CLIQUE_PROFILE_IMPOSSIBLE"] = "That Clique profile could not be read, so no snapshot was made."
-- **Both texts end on moving**, because pending actions cannot be moved or copied: the way to split
-- them up comes after accepting.
L["STORAGE_ADD_TEXT"] = "These actions go into the same layers they came from. Once accepted, they can be moved to other layers."
L["STORAGE_ADD_CLIQUE_TEXT"] = "This snapshot was made from a Clique profile, so all of its actions go into one layer. Once accepted, they can be moved to other layers."
-- In place of `STORAGE_ADD_TEXT` and the boxes when every action picked sits where an add puts nothing: no
-- answer changes that, so the window says it and offers nothing to choose. **The reasons are the three
-- `IMPORT_COMMITTED_SKIPPED` names, in its words**, so the window and the line after an add read as one voice.
L["STORAGE_ADD_NO_PLACE"] = "None of what you picked can be added here - it is another class's, a specialization this character does not have, or a layer this version does not have."
-- The layers are named with the window's own layer labels, so they have no keys here.
L["STORAGE_ADD_LAYER"] = "Which layer should these actions go into?"
-- Over the dropdown of the payload's characters of this class. One of them goes into this
-- character's layers (`reshaping-stored-layers.md` 6-2).
L["STORAGE_ADD_CHARACTER"] = "Which character's layers should this character get?"
-- A character of an older string, which carried no names. %s is its number in that string.
L["STORAGE_ADD_CHARACTER_UNNAMED"] = "Character %s"
-- Stands only when a ticked action is left restricted once one that ticks every specialization of
-- this class counts as none (`importing-clique-profiles.md` §3).
L["STORAGE_ADD_SPECS_TEXT"] = "Some of these actions had specialization conditions in Clique."
L["STORAGE_ADD_SPECS"] = "What should happen to their specialization conditions?"
-- In `STORAGE_ADD_SPECS_TEXT`'s place, in red, when General is picked; the question and its
-- dropdown go, since there is nothing left to choose (소유자, 2026-09-24).
L["STORAGE_ADD_SPECS_GENERAL"] = "Some of these actions had specialization conditions in Clique. This layer is not tied to a class, so they are removed. To keep them, pick another layer."
L["STORAGE_ADD_SPECS_LAYERS"] = "Add to each specialization's layer"
L["STORAGE_ADD_SPECS_LAYERS_DESC"] = "An action with more than one specialization is added to each of their layers, one copy per layer."
-- Clique numbers a specialization without a class, so a profile two classes shared bound one
-- binding to different specializations in each. Keeping them means this class's. **`%s` is the
-- class by name**: "this class" left the reader to work out which class that is, at the one moment
-- the answer decides what the numbers turn into.
L["STORAGE_ADD_SPECS_CONVERT"] = "Keep as %s specializations"
L["STORAGE_ADD_SPECS_DROP"] = "Remove"
-- **"With Their Keys" came off** (2026-08-23, 소유자). It named the whole of what the answer decided
-- while an arrival was parked on a number of ours; since the badge became the only thing holding
-- one back, an arrival carries the sender's key from the moment it lands and accepting is what lets
-- that key fire. The clause said what `Accept` already says.
L["STORAGE_ADD_ACCEPTED"] = "Add and accept"
-- **The second sentence is the same one the other door to that prompt uses**
-- (`APPROVE_ALL_IMPORT_DESC`). One question asked from two places is announced the same way, or the
-- reader meets a prompt one of them never mentioned.
--
-- **No warning that accepting cannot be undone.** True of accepting wherever it is pressed rather
-- than of this item, and a warning on the ordinary choice is what turns a decision into a hazard.
L["STORAGE_ADD_ACCEPTED_DESC"] = "They start working straight away, on the keys they came in on. If any of those is a key you use, you are asked what to do about it first."
-- **What the label leaves out is that nothing of the reader's moves**, which is the reason to pick
-- this item at all: "pending" says they are waiting and says nothing about what happens to the keys
-- already in use.
--
-- It named the row in Overview where a pending arrival is accepted. That is one of three places
-- accepting is offered - the row's own button and its menu are the others - so the sentence was
-- wrong about the only part it added, and the count is on screen the moment the reader gets there.
L["STORAGE_ADD_QUARANTINED_DESC"] = "They go into your bindings doing nothing, and none of your keys change until you accept them."
-- The dialog's one button.
--
-- **No switch on this tab** (2026-08-23, owner). It read "Switched Off Until I Accept Them", which
-- drags a word this addon has a whole tab of into a screen that has nothing to do with one - and
-- promises a thing that flips both ways, where accepting an arrival is a door that only opens one
-- way (accepting takes the badge off, and nothing puts it back).
--
-- `Pending` is what the overview's button and filter already call this state (`IMPORT_PENDING`).
L["STORAGE_ADD_QUARANTINED"] = "Add as pending"
-- `HOUSING_BLUEPRINT_COLLECTION_COPY`, on the button doing exactly this job: a saved thing turned
-- into text to hand to somebody.
--
-- **"Share code", never "string".** Measured 2026-08-17: every place the game shows one of these to
-- a player it calls it a **code** - `LOADOUT_ERROR_BAD_STRING` reads "Invalid loadout code",
-- `COOLDOWN_VIEWER_SETTINGS_ERROR_ENTER_IMPORT_STRING_AND_NAME` reads "a valid import code",
-- `HOUSING_BLUEPRINT_IMPORT_SHARECODE_LABEL` reads "Enter Import Code:" - and keeps "string" to its
-- own key names, which is the same line this file draws. koKR says 코드 throughout.
--
-- **The word splits in two** (2026-10-11, owner): the text handed over is a share code, and where
-- arrived actions came from is the snapshot in Storage. An arrival can come from a snapshot made on
-- this account or from Clique, which no share code was ever part of.
L["STORAGE_COPY"] = "Create share code"
-- Why that button is grey on a row made from Clique. What it holds is a conversion nobody has
-- looked at yet, so it goes into somebody's bindings before it goes to anybody else (owner,
-- 2026-10-03). %s is `STORAGE_ADD`, the button the sentence points at. **Names Clique** because
-- Clique is the one addon a payload's `fromAddon` can name (`KNOWN_ADDONS` in `Export.lua`).
L["STORAGE_COPY_FOREIGN"] = "A snapshot made from Clique cannot be shared. Use %s, then make a new snapshot from your bindings and share that one."
-- The window that stands before the share code, only where the source holds Switches the ticked actions do not use.
L["STORAGE_COPY_SWITCHES_TITLE"] = "Switches to include"
L["STORAGE_COPY_SWITCHES_TEXT"] = "The Switches the selected actions use are always included. The ones below are not used by them."
-- **The destination, because `Add` on its own points at the list.** This said the client's `ADD`,
-- and in the client that word sits on buttons that put a row in a list: add a friend, add to the
-- ignore list. Two buttons under the list on the left already do that here, so a reader looking at
-- a list and a button beside it read the third one as another of those.
--
-- **Not "keys" and not "this character".** Neither is true. Nothing new turns up under a key while
-- an arrival is still pending, and where an action lands is what its own address says, which can be
-- a place every character shares.
--
-- **Not "My Actions"** (2026-08-23, 소유자). The other end of the same press is a payload, which is
-- a set of actions (`STORAGE_CREATE_TOOLTIP`); naming both ends "actions" makes the sentence say a
-- thing goes into itself. What it goes into is the lot of what the reader has.
--
-- **"My Bindings", after a spell as "My Setup"** (2026-08-23, 소유자). Bindings was turned down on
-- the grounds that some actions have no key, and that reading is wrong: the client's own Key
-- Bindings screen lists a command that is not bound, so **unbound is a state inside bindings rather
-- than outside them**. A word is cut for being wrong about the thing, not for being awkward in a
-- corner of it (`writing-user-facing-text.md`) - and following the corner left `Setup`,
-- which is a word of ours that says less. This one is the client's, it is what this window edits,
-- and the item's own tooltip was already saying it.
--
-- **The press asks rather than acts** (2026-08-23, 소유자): the dialog it opens is where the two
-- ways the actions can land are picked, and it takes this as its title. **No ellipsis**, which
-- reads as a menu behind the button (소유자, 2026-09-24).
L["STORAGE_ADD"] = "Add to my bindings"
-- **The date has to say which date it is.** The row shows it bare, where it is one of two lines
-- and the reader is scanning rather than reading; the tooltip is where somebody stops to ask, and
-- an unlabelled number there answers "made", "pasted" and "today" equally well.
--
-- Two different moments: when the setting was made, which the string carries, and when it reached
-- this list. A row made here has only the first. %s is a date and a time.
L["STORAGE_ENTRY_MADE"] = "Created %s"
L["STORAGE_ENTRY_RECEIVED"] = "Received %s"
-- Where the row came from, the tooltip's first line under the title. **Not which character made
-- it**: what is in it says that already (owner, 2026-09-28).
L["STORAGE_ENTRY_SOURCE_MADE"] = "Made on this account"
L["STORAGE_ENTRY_SOURCE_PASTED"] = "Pasted from a share code"
L["STORAGE_ENTRY_SOURCE_CLIQUE"] = "Imported from Clique"
-- Whose layers are in it. %s is a list of class names, or of character names.
L["STORAGE_ENTRY_CLASSES"] = "Classes: %s"
L["STORAGE_ENTRY_CHARACTERS"] = "Characters: %s"
-- An older string, which carried no character names: the characters above are numbered instead.
L["STORAGE_ENTRY_ANONYMOUS"] = "Character names left out"
-- **One count each, joined by the caller** (소유자, 2026-09-29): a line that needs three of them
-- lists three rather than having a string of its own, so a count is worded once. %d is how many.
L["COUNT_CLASSES"] = "%d |4class:classes;"
L["COUNT_CHARACTERS"] = "%d |4character:characters;"
L["COUNT_KEYS"] = "%d |4key:keys;"
L["COUNT_ACTIONS"] = "%d |4action:actions;"
L["COUNT_SWITCH_SETTINGS"] = "%d |4setting:settings;"
-- The row menu's one item, and the title of the dialog it opens. The name box above reuses
-- `IMPORT_PASTE_NAME`: it is the same field the paste dialog fills.
L["STORAGE_ENTRY_EDIT"] = "Edit name and description"
L["STORAGE_ENTRY_EDIT_DESCRIPTION"] = "Description (optional)"
-- Why the item above is grey on `STORAGE_LIVE_TITLE`'s row, which has no name or description of its own. Worded
-- as `STORAGE_VIEW_KEY_NOT_ON_LIVE` opens, the other item grey while that row is picked.
L["STORAGE_ENTRY_EDIT_NOT_ON_LIVE"] = "Only for a snapshot."
-- The tab. **A place, not the thing kept in it** - the client has no empty word for one of these
-- (Blueprint, Layout and Loadout are each already something else) and naming a place needs none.
--
-- The client's own word for a tab holding what you own and have not put anywhere yet is
-- `HOUSE_EDITOR_CATALOG_STORAGE_TAB`, the housing catalog's. **Three locales come off that one
-- string**, which is what settled it against counting the word on its own - "보관함" is 65 lines
-- in koKR and almost none of them are this in enUS.
--
-- It is also the AddOns list name of the addon that keeps the payloads, and that was known and
-- taken: the two never stand on one screen (12절 of `building-export-import.md`).
L["STORAGE_TITLE"] = "Storage"
-- The header over actions this version has no layer for: a specialization number past the end of
-- the class they came from, which only a hand-edited string carries. **They are drawn rather than
-- dropped**, so what the preview counts is what the string holds - and adding them puts them
-- nowhere, which is the number said separately after a press.
L["STORAGE_PREVIEW_ELSEWHERE"] = "Nowhere to put these"
-- The name of a class nobody can play here and nobody has a name for, never the key a string or the
-- saved data filed it under: over its layers on the Storage tab, where adding them puts them nowhere
-- like the header above, on a switch row, and wherever else the window names a class.
L["STORAGE_PREVIEW_UNKNOWN_CLASS"] = "Unknown class"
-- Retail's classes camelot lacks, named where that client has no name at all. These are retail's own
-- (its `C_CreatureInfo.GetClassInfo` className). Written out rather than taken from a client string:
-- of the four only Demon Hunter is one on disk (`SPLASH_LEGION_BOX_FEATURE1_TITLE`), and camelot, the
-- one client that shows these, is not known to have that splash screen's strings.
L["CLASS_NAME_DEATHKNIGHT"] = "Death Knight"
L["CLASS_NAME_MONK"] = "Monk"
L["CLASS_NAME_DEMONHUNTER"] = "Demon Hunter"
L["CLASS_NAME_EVOKER"] = "Evoker"
-- The preview's [View] menu, beside `SORT_BY_KEY` ("Key & Order"), which is the other item and is
-- Overview's word for the same grouping.
L["STORAGE_VIEW_LAYER"] = "Layer"
-- Why the [View] menu's `SORT_BY_KEY` is grey while %s (`STORAGE_LIVE_TITLE`) is picked. The first sentence
-- says what, the rest why. **Not "the actions never compete for a key"**: that hands the actions a will of their
-- own (`writing-user-facing-text.md`). What happens is that one character's never fires in place of another's.
L["STORAGE_VIEW_KEY_NOT_ON_LIVE"] = "Only for a snapshot. %s holds every character's bindings, and one character's actions never fire in place of another's, so there is no single order to show."
L["STORAGE_EXPAND_ALL"] = "Expand all"
L["STORAGE_COLLAPSE_ALL"] = "Collapse all"
-- The right column's resting state: nothing picked. **It said "pick something"** because the thing
-- in the list had no name to call it by, which is what a screen that will not name its object is
-- reduced to. It has one now (`STORAGE_CREATE`), so the sentence says which thing to pick.
L["STORAGE_NOTHING_PICKED"] = "Pick a snapshot on the left to see what is in it."
-- The right column's two tabs (`importing-switches-apart-from-actions.md` 2-7). Switches never come
-- in with the actions, so bringing them in is a tab of its own rather than a step of the add.
L["STORAGE_TAB_ACTIONS"] = "Actions"
L["STORAGE_TAB_SWITCHES"] = "Switches"
L["STORAGE_SWITCHES_EMPTY"] = "No Switches here."
-- The dark tab's reason. Another addon's settings are converted into actions alone.
L["STORAGE_SWITCHES_FOREIGN"] = "Settings from another addon carry no Switches."
-- A switch row's one verb (`importing-switches-row-by-row.md` 2-1): it opens this character's layers, and the one
-- picked takes the row.
L["STORAGE_SWITCH_ADD"] = "Add..."
-- After a layer's name in that list, which is grey: the layer already holds this row. **On the line and not in a
-- tooltip** (owner, `importing-switches-row-by-row.md` 2-2): the reader is looking down the list for a place.
L["STORAGE_SWITCH_SAME"] = "(same as now)"
-- A Switch header's tooltip, for a Switch the reader lacks. %s is `STORAGE_SWITCH_ADD_WHOLE`, the header's button.
L["STORAGE_SWITCH_NEW"] = "You have no Switch by this name. %s brings it in with every setting in this snapshot, each for the class, specialization or character it was set for."
-- One line in chat after a row filled a layer that held nothing. %1$s is the Switch, %2$s the layer's name.
L["STORAGE_SWITCH_SET"] = "Set %1$s on %2$s."
-- The button on the header of a Switch the reader lacks, and why [Add...] on its rows is off until it is pressed.
L["STORAGE_SWITCH_ADD_WHOLE"] = "Add this Switch"
L["STORAGE_SWITCH_ADD_NEEDS_SWITCH"] = "Add the Switch first. After that, one setting can be added to a layer you pick."
-- The question that button asks, built of these lines; each of the later ones is there only when it has something to
-- say. %1$s is the Switch and %2$s `COUNT_SWITCH_SETTINGS`; a list of names is joined with commas.
L["STORAGE_SWITCH_WHOLE_CONFIRM"] = "Add %1$s to your Switches?|n%2$s from this snapshot |4comes:come; in, each for the class, specialization or character it was set for."
L["STORAGE_SWITCH_WHOLE_WITH"] = "Its macro conditional uses these, so they come in too: %s"
L["STORAGE_SWITCH_WHOLE_MINE"] = "You already have these, so yours are used as they are: %s"
L["STORAGE_SWITCH_WHOLE_ABSENT"] = "Not in this snapshot and not among yours: %s. A condition that uses one of them counts as off until it exists."
-- %s is `COUNT_SWITCH_SETTINGS`. **"Cannot be used here" and not why**: a class this client lacks is one reason of
-- several, a known character's row under another class among them.
L["STORAGE_SWITCH_WHOLE_SKIPPED"] = "%s |4is:are; left out: |4it is:they are; for a class, specialization or character that cannot be used here."
-- %1$s is the General layer's name, %2$s the Switch, %3$s how a new Switch starts.
L["STORAGE_SWITCH_WHOLE_NO_ROOT"] = "This snapshot has no %1$s setting for %2$s, so it is made with the default: %3$s."
-- Chat, after it. %1$s is the names that came, %2$s `COUNT_SWITCH_SETTINGS`.
L["STORAGE_SWITCH_WHOLE_DONE"] = "Added %1$s, with %2$s."
-- After a layer's name in the [Add...] list: what pressing it does to that layer. %s is what the layer holds now.
L["STORAGE_SWITCH_REPLACES"] = "(replaces: %s)"
L["STORAGE_SWITCH_FILLS"] = "(not set yet)"
-- Chat, after a row replaced what a layer held. %3$s is what it held: nothing undoes the write, so this is what the
-- reader sets it back by.
L["STORAGE_SWITCH_SET_OVER"] = "Set %1$s on %2$s. It was %3$s."
-- In the tooltip of a row with the check: the reader's own profile holds it alike, for the same class,
-- specialization or character.
L["STORAGE_SWITCH_ROW_HELD"] = "Same as yours"
-- The last item of that list, worded beside `STORAGE_VIEW_MACRO_TEXT` and for the same reason, and its window's title.
L["STORAGE_VIEW_SWITCH_EXPR"] = "View macro conditional"
L["STORAGE_SWITCH_EXPR_TITLE"] = "Macro conditional (Ctrl-C to copy)"
-- Why it is grey, under its label: the row's setting is not one worked out from a macro conditional.
L["STORAGE_MENU_NOT_EXPR"] = "This row has no macro conditional."
L["STORAGE_MENU_DESC"] = "Where snapshots are kept: ones you make from this character or this account, ones you paste in, and ones made from your Clique profiles.|n|nWhen you add one, its actions wait as pending until you accept them."

-- Storage's list of snapshots, empty. **It is a place things pile up in, not a wizard**, so the
-- empty state says what fills it rather than what to do next - there is no next step until
-- something is in there.
--
-- **No instruction.** The way in is the [+] in the tab's corner, and a sentence pointing at it would
-- have to spell out a picture. What is left is the half a visible button cannot say: that anything
-- landing here stays. It names both ways a row lands, making and pasting, because the [+] offers
-- both.
L["IMPORT_DRAWER_EMPTY"] = "Snapshots you make or paste in are kept here until you delete them, so you can come back and add one later."
-- **Says "share code" because the menu item opening it does** (`STORAGE_CREATE_FROM_CODE`), and it
-- names no addon since it takes Clique's as well as ours. The placeholder is where that is said.
L["IMPORT_PASTE_TITLE"] = "Paste a share code"
-- The two halves of the game's own import dialog, which this one is shaped after: a caption over
-- the box, and the instruction **inside** it. The caption names what the box holds; the
-- instruction says what to do and then gets out of the way the moment anything is typed. Blizzard
-- runs them as "Import Text" over "Paste loadout code here" - the caption deliberately does not
-- repeat the instruction, and the instruction deliberately does not repeat the title.
L["IMPORT_PASTE_INPUT_LABEL"] = "Text to import"
L["IMPORT_PASTE_INSTRUCTIONS"] = "Paste a Debind or Clique share code here"
-- **A name, not a sender.** It asked "Who it came from", which presumes something the game cannot
-- do: no string is sent anywhere. One is copied off a page, out of a chat window, out of your own
-- notes - and the reader pasting their own backup had nothing to put there, which is the case a
-- name is worth most in. The client asks beside its own paste box and asks for a name
-- (HUD_CLASS_TALENTS_IMPORT_DIALOG_NAME_LABEL, "New Loadout Name").
--
-- No noun in front of it: the dialog title says what is being named.
L["IMPORT_PASTE_NAME"] = "Name (optional)"
-- **The client's own, taken whole.** Its loadout import dialog is this dialog - a box to paste
-- into, an optional name beside it, one button to finish - and that button is this global. So the
-- word is the game's in every locale and stays the game's if it ever changes it; enUS assigns it
-- and no other locale file carries the key.
L["IMPORT_PASTE_ACCEPT"] = HUD_CLASS_TALENTS_IMPORT_LOADOUT_ACCEPT_BUTTON
-- Two things about an entry, side by side. The row's second line puts the date in front of the
-- counts and the delete prompt puts the sender in front of the date, so what fills the two is the
-- caller's. **Two of the same conversion, so they are numbered** - a locale that wants them the
-- other way round can swap them, and unnumbered the swap would silently print them in the wrong
-- order.
L["IMPORT_ENTRY_LINE"] = "%1$s  %2$s"
-- **The first line is the title**: this popup has no title bar, so it is what the reader reads
-- first and it has to name what goes.
--
-- **It names no place to remove it from**: that is the list the popup stands on top of.
L["IMPORT_DELETE_CONFIRM"] = "Remove |cnHIGHLIGHT_FONT_COLOR:%s|r?|n|nThis is the only copy. Anything you already added to your bindings stays where it is."
-- Added to that question where this snapshot is a place those Switches could still be added from. %s is the names.
L["IMPORT_DELETE_CONFIRM_SWITCHES"] = "Some of your actions use Switches you do not have, and this snapshot holds them: %s."
-- **Four, where the decoder reports eight.** Each of its reasons is a different step, but a reader
-- has three things they might do about one - look again at what they pasted, update, ask for it
-- again - and a sentence per step would spread those three over eight that all end the same way.
-- The mapping is `REASON_KEY` in `Model/StorageDetail.lua`.
--
-- **The paste box takes Clique's codes too** (`DecodeCliqueString`), so `NOT_OURS` names both and
-- `DAMAGED` and `LIBS_MISSING` name neither: a broken `CL02:` reaches them with the same codes.
L["IMPORT_FAILED_NOT_OURS"] = "That is not a Debind or Clique share code."
L["IMPORT_FAILED_TOO_NEW"] = "That share code was made by a newer version of Debind. Update and try again."
-- The same refusal pointing the other way, and it must not borrow the sentence above: updating is
-- what the reader already did. There is nothing for them to do here, so this says so rather than
-- asking - and it says where the code can still be used, because it can.
L["IMPORT_FAILED_TOO_OLD"] = "That share code was made by a version of Debind too old for this one to read.|n|nNothing you can do here changes that. The code still works in the version it came from."
-- "Ask for it again" is gone: a Clique code is as often the reader's own, copied out of Clique.
L["IMPORT_FAILED_DAMAGED"] = "That share code could not be read. It was most likely copied only part of the way - copy the whole thing and paste it again."
-- In place of the rows of a stored snapshot that cannot be read. The row stands in the list like any other, and
-- removing it is the one thing left to do with it.
L["STORAGE_ENTRY_UNREADABLE"] = "This snapshot could not be read. You can still delete it."
L["IMPORT_FAILED_LIBS_MISSING"] = "Debind Storage could not load the libraries it reads share codes with. Downloading Debind again puts them back."
-- The tooltip of the Storage tab while `DebindStorage` is not switched on, the tab being dark. **What is
-- missing is what this tab reads, not the tab**: the tab is Debind's own, and `Debind Storage`
-- keeps the entries it shows. That addon is named because the AddOns list is where the reader can
-- act. One message for an addon that is switched off and one that is not installed: the client's
-- answer is the same for both, and the second sentence covers both.
L["PANEL_ADDON_MISSING"] = "This tab needs |cnHIGHLIGHT_FONT_COLOR:Debind Storage|r, which is not switched on. Switch it on in the AddOns list. If it is not in that list at all, install Debind again - Debind Storage comes with it."
-- **One box does both jobs**, so the label says what is true and not what a click would do. It
-- read "Select all" while checked, at the moment a click would put everything down.
--
-- **Both numbers, because one on its own reads as the total.** "Select all (8)" says there are
-- eight here, which is the opposite of what it meant on an entry of 24 with 8 picked.
L["EXPORT_SELECTED_COUNT"] = "%1$d of %2$d selected"
-- A snapshot never gains actions after it is made, so this says what is so rather than "yet".
L["EXPORT_EMPTY"] = "This snapshot has no actions."
L["EXPORT_LAYER_HEADER"] = "%1$s (%2$d/%3$d)"
L["EXPORT_FAILED_LIBS_MISSING"] = "The libraries that build the share code are missing, which means the install did not finish. Downloading Debind again brings them back."
L["EXPORT_COPY_TITLE"] = "Copy this share code (Ctrl-C)"
