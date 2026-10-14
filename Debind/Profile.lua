local _, DebindPrivate = ...;
local NUM_SPECS          = C_SpecializationInfo.GetNumSpecializationsForClassID(select(3, UnitClass("player")));

local Constants          = DebindPrivate.Constants;
local L                  = DebindPrivate.L;
local ERROR_COLOR        = _G.ERROR_COLOR;
local luatype            = type;
local strlower           = strlower;
local dump               = DebindPrivate.dump;
local LayerArray         = {};

--- Every field a stored action may hold, to the Lua type it is stored as (`|`-separated where more
--- than one is real). `SanitizeAction` drops a name missing here and a value of another type, so
--- **a field left out of this table is deleted from every profile**: a new field goes in here first.
--- The export sends what is here (`ACTION_FIELDS`).
local KEYS_TO_SAVE       = {
    type = "string",
    -- Which of the two depends on `type` (`Constants.VALUE_SHAPES`).
    value = "number|string",
    -- A binding string.
    key = "string",
    name = "string",
    -- A file id, or a path for the ones that still carry one.
    icon = "number|string",
    unit = "string",
    -- **조건은 전부 이 안에 있다.** 어느 이름이 조건인지는 `Constants.IsConditionField`가
    -- 답하고, 그 표의 머리주석이 밖에 남은 것들이 왜 조건이 아닌지를 하나씩 적어둔다.
    -- `hover`/`reactions`도 한때 여기 있었다. 지금은 `conditions.units["unitframe"]`다.
    conditions = "table",
    priority = "number",
    seq = "number",
    -- **Which arrival put this action here**, and what quarantines it: while it is set the action is
    -- in the profile but reaches no key (`BuildKeyMap`), and removing it is the reader saying yes.
    -- A number, handed out one per arrival by `NextArrivalID`, and it is half of what a key group is:
    -- two sets can sit on the same key while only one of them is the reader's
    -- (`building-export-import.md` 12절).
    --
    -- **Nothing else about the arrival is stored.** The key it came in on is `key`, the same field
    -- the reader's own actions use, and its place in the set is `seq`. There used to be a synthetic
    -- key here doing the group's work; what that cost is in the same 12절.
    arrivalID = "number",
    -- **The reader has turned this action off.** It keeps everything it was set with, reaches no
    -- key, and hands its key back to the game, which is what tells it apart from an action whose
    -- presses are all off (`deciding-what-a-press-runs.md` §7). Deleting is the other way to
    -- stop an action, and it takes the conditions, the importance and the place in the key with it.
    disabled = "boolean",
    -- **With nothing to cast, the next action on the key takes the press** instead of the key being
    -- held for nothing. Only the spec-resolved types offer it (`adding-spec-resolved-actions.md`
    -- §4), because only they can be left with nothing to cast by the class or the specialization.
    skipWhenUnusable = "boolean",
    -- A resurrection's two switches (`adding-spec-resolved-actions.md` §6). `noTargetMassRez` is
    -- on unless stored false, `battleRezOutOfCombat` off unless stored true.
    noTargetMassRez = "boolean",
    battleRezOutOfCombat = "boolean",
    -- **Which presses this action stands on**, as one table of four values
    -- (`which-action-a-key-runs.md` §8). The three checkboxes it replaced were
    -- `ignoreHoverUnit`, `ignoreSelfCastKey` and `ignoreFocusCastKey`.
    casting = "table",
    -- **The rank a spell is held at rather than the highest one known**, on a client whose spells
    -- come in ranks (`Client.SPELLS_HAVE_RANKS`): that rank's id, or the cast text a Clique binding
    -- held (`Healing Touch(Rank 1)`). Apart from `value`, which says which spell and is never moved
    -- by pinning or unpinning (`keeping-a-pinned-rank-apart-from-the-spell.md`).
    pinnedSpell = "number|string",
    -- **What a spell stored by name resolved to when it arrived**, beside a `value` that stays the
    -- name. A name stands for several ids, so the id is one guess and the name is what was meant;
    -- this is asked only where the name resolves to nothing, which is a client in another locale
    -- (`importing-clique-profiles.md` §4). Only a `SPELL` holding a name keeps it
    -- (`DropFieldsTheTypeCannotHold`).
    resolvedSpellID = "number",
    -- **What an `INVALID` action held before**, `{ type, value }` with only the scalars of the two
    -- kept, so its row can say what it was. Its own field rather than left in `type` and `value`, so
    -- nothing that reads `value` without asking the type first reads a broken value as one to run.
    formerly = "table",
};
DebindPrivate.KEYS_TO_SAVE = KEYS_TO_SAVE;

--- Which of an action's stored fields decide whether two actions are **the same thing**.
---
--- **Derived from `KEYS_TO_SAVE` rather than copied**, so a field added above is compared without
--- anybody remembering to come here. A second hand-written list is a list that drifts, and the
--- direction it would drift in is the dangerous one: a field left out makes two different actions
--- answer "same".
---
--- **Three are left out.**
---
---   * `seq` is a place inside a key group, not a property of the action. Comparing it would make
---     the one case worth finding impossible to find: `RenumberKeyGroup` numbers a layer's key group
---     1..n, so two actions on one key **always** differ in it. And it would answer three different
---     ways depending on where it was asked -- keyless actions all carry nil and so compare fine,
---     while two layers number from 1 each and match only by coincidence.
---   * `arrivalID` is which arrival brought it. Comparing it means the same payload brought twice is
---     never the same thing, which is the whole of what the duplicate check exists to catch.
---   * `resolvedSpellID` is what the name resolved to in the specialization that added it. The same
---     named spell added from two specializations would otherwise be two different actions.
---
--- **The layer is not in here either, and cannot be.** An import holds a payload's layer against the
--- profile layer it would land in, so the caller pairs the addresses up and the answer wanted is
--- about the rest. A signature carrying the address would never match across that pair.
local IDENTITY_FIELDS    = {};
do
    local NOT_IDENTITY = { seq = true, arrivalID = true, resolvedSpellID = true };
    for name in pairs(KEYS_TO_SAVE) do
        if (not NOT_IDENTITY[name]) then
            IDENTITY_FIELDS[#IDENTITY_FIELDS + 1] = name;
        end
    end
    sort(IDENTITY_FIELDS);
end

local tconcat            = table.concat;

--- One value as text that only an equal value can produce.
---
--- **Strings carry their length** because one of them is a macro body, which can hold every
--- character this uses as punctuation. `n1` and `s1:1` keep the number `1` apart from the string
--- `"1"`, which a plain `tostring` would not.
---
--- **An empty table is a value here, not an absence.** It used to come back nil so that an action
--- written with `conditions = {}` and one written without conditions at all came out the same, on
--- the grounds that both say "no conditions". That reading belongs to the field, not to this
--- function: the moment one field gives `{}` a meaning of its own, folding it here says the wrong
--- thing about that field and nothing announces it. `conditions.specs` is that field. A table with
--- no class in it is a key that fires nowhere, while no `specs` at all is a key that fires
--- everywhere, and the fold made `CollectDuplicateActions` offer one up as a repeat of the other.
---
--- **A field that really does mean `{}` the same as nil is written as nil by whoever writes it**,
--- which is where that knowledge already lives: `FillBinding` clears `conditions.units` down to nil
--- and `PruneConditions` drops an emptied `conditions`, both because several places gate on the
--- table existing. Identity stays faithful to the shape and the writers keep the shapes canonical.
---
--- **Keys are sorted, and by type first.** `pairs` order is not the order anything was written in
--- and is not stable across two tables holding the same thing.
local function Canonical(value)
    local kind = luatype(value);
    if (value == nil) then
        return nil;
    elseif (kind == "string") then
        return "s" .. #value .. ":" .. value;
    elseif (kind == "number") then
        return "n" .. tostring(value);
    elseif (kind == "boolean") then
        if (value) then return "bt"; end
        return "bf";
    elseif (kind ~= "table") then
        return kind .. ":" .. tostring(value);
    end

    local names = {};
    for name in pairs(value) do
        names[#names + 1] = name;
    end
    sort(names, function(lhs, rhs)
        local lhsType, rhsType = luatype(lhs), luatype(rhs);
        if (lhsType ~= rhsType) then
            return lhsType < rhsType;
        end
        return lhs < rhs;
    end);

    -- **Every key is written.** `pairs` never hands out a nil value and nothing else here comes
    -- back nil, so there is nothing to skip: a key holding an empty table writes that table.
    local parts = {};
    for i = 1, #names do
        parts[#parts + 1] = Canonical(names[i]) .. "=" .. Canonical(value[names[i]]);
    end
    return "{" .. tconcat(parts, ",") .. "}";
end

DebindPrivate.CanonicalValue = Canonical;

--- What this action **is**, as one string. Two actions are the same thing exactly when these match.
---
--- The fields are `IDENTITY_FIELDS`, which says which and why. A field the action does not have is
--- left out rather than written as nil, so "no key" and "some key" come out different and "no key"
--- and "no key" come out the same.
function DebindPrivate.ActionSignature(action)
    local parts = {};
    for i = 1, #IDENTITY_FIELDS do
        local name = IDENTITY_FIELDS[i];
        local piece = Canonical(action[name]);
        if (piece ~= nil) then
            parts[#parts + 1] = name .. "=" .. piece;
        end
    end
    return tconcat(parts, ";");
end

local ActionSignature = DebindPrivate.ActionSignature;

--- Are these two the same action. **The two entry points below stand on the same signature**, so
--- there is no pair of them that can disagree about what "same" is.
function DebindPrivate.ActionsAreEqual(lhs, rhs)
    if (lhs == rhs) then
        return true;
    end
    if (lhs == nil or rhs == nil) then
        return false;
    end
    return ActionSignature(lhs) == ActionSignature(rhs);
end

--- Which of `candidates` are already in `existing`. Answers with a table: candidate action -> the
--- one in `existing` it matches.
---
--- **One pass over each list**, not every pair against every pair. The signature is worked out once
--- per action.
---
--- **Both sides have to be one address**, since the address is not in the signature: a payload's
--- layer and the profile layer it would land in. Handing in two lists gathered across layers answers
--- a question nobody asked.
function DebindPrivate.MatchActionsAgainst(candidates, existing)
    local found = {};
    if (candidates == nil or existing == nil) then
        return found;
    end

    local bySignature = {};
    for i = 1, #existing do
        local action = existing[i];
        local signature = ActionSignature(action);
        if (bySignature[signature] == nil) then
            bySignature[signature] = action;
        end
    end

    for i = 1, #candidates do
        local action = candidates[i];
        local match = bySignature[ActionSignature(action)];
        if (match ~= nil and match ~= action) then
            found[action] = match;
        end
    end
    return found;
end

--- Which of these repeat something earlier in the same list. Answers with a table: the later action
--- -> the first one like it.
---
--- **The first one is what stays**, and the caller needs that to be the rule rather than an
--- accident. Two arrivals of the same payload leave whole groups sitting on top of each other, but
--- an arrival that carried one extra action leaves a group that is only partly a repeat -- and
--- taking away whichever copy came to hand can leave the older group short a member while the newer
--- one stands whole. `arrivalID` counts up, so first in the list is the one that was here first.
function DebindPrivate.FindRepeatedActions(actions)
    local found = {};
    if (actions == nil) then
        return found;
    end

    local firstSeen = {};
    for i = 1, #actions do
        local action = actions[i];
        local signature = ActionSignature(action);
        local first = firstSeen[signature];
        if (first == nil) then
            firstSeen[signature] = action;
        else
            found[action] = first;
        end
    end
    return found;
end

--- Every action in the profile that repeats another one, and can go.
---
--- **A layer at a time, and that is the whole rule** (2026-08-23, 소유자). Two layers holding the
--- same action is not a mistake, it is the **design**: a narrower layer covering a wider one is what
--- the five of them are for, and folding those two together would flatten a stack the reader built
--- on purpose. It also falls out of the signature having no address in it (`IDENTITY_FIELDS`) - the
--- caller says what to hold against what, and here the caller says "this layer against itself".
---
--- **What stays is the smallest `seq` in its group, and the group is `(key, arrivalID)`.** That is
--- the one that fires first on the key, so it is the one the reader can see; keeping a later one
--- would move what the key does. Two actions with the same signature share a key by construction,
--- so inside one group their `seq` are 1..n and always differ. Across two groups the number decides
--- nothing - each is renumbered from 1 on its own (`RenumberKeyGroup`) - which is why the group is
--- ranked ahead of it below.
---
--- **The reader's own set outranks every arrival, and arrivals rank oldest first.** While a badge is
--- on it an action reaches no key at all (`BuildKeyMap`), so letting one stand as the copy that
--- stays would take away a binding that works and leave one that does nothing in its place. Between
--- two arrivals `arrivalID` counts up, so the lower number is the one that was here first.
---
--- **Keyless duplicates are in, and there `seq` decides nothing.** No key, no number
--- (`PlaceInKeyGroup`), so every one of them holds nil and the array is the only order left. It is
--- taken not because insertion order means anything - it is edit history - but because it is the one
--- answer that does not move between two runs over the same profile.
---
--- Nothing is written here. The caller deletes, asks first, and rebuilds (`DebindUI.lua`).
function DebindPrivate.CollectDuplicateActions()
    local duplicates = {};

    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        -- **Sorted before it is asked**, because `FindRepeatedActions` keeps whatever comes first
        -- and what "first" means is this file's to decide rather than that function's. `sort` is not
        -- stable, so the array position rides along as the tiebreak - without it the keyless case
        -- answers differently on each pass and the reader is offered a different action to lose.
        local ordered = {};
        for index, action in layer:Enumerate() do
            ordered[#ordered + 1] = {
                action = action, seq = action.seq, arrivalID = action.arrivalID, index = index,
            };
        end
        sort(ordered, function(lhs, rhs)
            if (lhs.arrivalID ~= rhs.arrivalID) then
                if (lhs.arrivalID == nil) then
                    return true;
                elseif (rhs.arrivalID == nil) then
                    return false;
                end
                return lhs.arrivalID < rhs.arrivalID;
            end
            if ((lhs.seq or 0) ~= (rhs.seq or 0)) then
                return (lhs.seq or 0) < (rhs.seq or 0);
            end
            return lhs.index < rhs.index;
        end);

        local actions = {};
        for i = 1, #ordered do
            actions[i] = ordered[i].action;
        end

        for action in pairs(DebindPrivate.FindRepeatedActions(actions)) do
            duplicates[#duplicates + 1] = action;
        end
    end

    return duplicates;
end

local LAYER_INFOS        = {
    [1] = { key = "GENERAL" },
    [2] = { key = Constants.PLAYER_CLASS, spec = 0 },
    [3] = { key = Constants.PLAYER_CLASS, spec = 1 },
    [4] = { key = Constants.PLAYER_CLASS, spec = 2 },
    [5] = { key = Constants.PLAYER_CLASS, spec = 3 },
    [6] = { key = Constants.PLAYER_CLASS, spec = 4 },
    [7] = { isCharacterSpecific = true, spec = 0 },
    [8] = { isCharacterSpecific = true, spec = 1 },
    [9] = { isCharacterSpecific = true, spec = 2 },
    [10] = { isCharacterSpecific = true, spec = 3 },
    [11] = { isCharacterSpecific = true, spec = 4 },
};

--- 위 두 블록이 각각 spec 0..4를 덮으므로 저장이 자리를 갖는 특성 번호의 최댓값.
---
--- `NUM_SPECS`와 다르다 - 그쪽은 **이 직업**이 몇 개냐이고 이쪽은 **저장 구조**가 몇 번까지
--- 담느냐다. 임포트가 남의 직업 자리에 그대로 쓰므로(`StoredActionsAt`), 거기서 물어야 하는
--- 것은 내 직업 특성 수가 아니라 이 숫자다.
local MAX_SPEC           = 4;

--- How far a walk over stored spec tables goes, one past `MAX_SPEC`. 5 is the initial
--- specialization's index, and a two-specialization class holds 1, 2 and 5 with a hole between, so
--- a walk that stops at 4 or goes by `#` skips whatever sits there.
local MAX_STORED_SPEC    = 5;

--- The owner key the account's own layers sit under in `layers`, beside one per character GUID.
local ACCOUNT_OWNER      = "account";
DebindPrivate.ACCOUNT_OWNER = ACCOUNT_OWNER;

--- `db.layers[owner]`, made on the way down.
local function OwnerLayers(db, owner)
    db.layers = db.layers or {};
    local classes = db.layers[owner];
    if (not classes) then
        classes = {};
        db.layers[owner] = classes;
    end
    return classes;
end

--- One owner's spec table for `class`, made on the way down. `class` is a class file name, or
--- `GENERAL` under the account.
local function SpecTableIn(classes, class)
    local specTbl = classes[class];
    if (not specTbl) then
        specTbl = {};
        classes[class] = specTbl;
    end
    return specTbl;
end


--- 액션 최상단에서 조건 이름을 읽으면 **그 자리에서 터진다.** DEBUG 전용.
---
--- 조건이 `action.conditions`로 내려간 뒤, 옛 자리를 읽는 코드는 에러가 아니라 `nil`을
--- 받는다. `nil`은 "조건 없음"과 생김새가 같아서 **바인딩이 넓어지고**, 넓어진 바인딩은
--- 남의 키를 가져간다. 화면에도 로그에도 아무것도 안 나온다.
---
--- **이름으로 훑어서는 다 못 찾는다.** `action.combat`은 grep에 걸리지만 `action[field]`나
--- `action[key]`처럼 변수로 도는 자리는 안 걸리고, 조건이 열여덟 개라 그렇게 도는 코드가
--- 오히려 흔하다. 실제로 그렇게 놓친 자리가 셋 나왔다(메뉴 묶음 강조, 툴팁의 불리언 조건,
--- 그리고 인게임 키트). 읽는 순간 터뜨리는 쪽이 전수 검사가 된다.
---
--- **`__index`는 없는 키에만 걸린다**, 즉 잡고 싶은 경우에만 걸린다. 조건이 제자리에
--- 있으면 `conditions` 안에서 읽히므로 이 함수는 안 불린다.
---
--- 저장에는 안 따라간다. 메타테이블은 SavedVariables로 직렬화되지 않는다.
local ArmAction;
if (Constants.DEBUG) then
    local trap = {
        __index = function(_, k)
            if (Constants.IsConditionField(k)) then
                error("action." .. tostring(k) .. "를 최상단에서 읽었다." ..
                    " 조건은 action.conditions 안이다", 2);
            end
            return nil;
        end,
    };
    ArmAction = function(action)
        if (luatype(action) == "table" and getmetatable(action) == nil) then
            setmetatable(action, trap);
        end
        return action;
    end
else
    ArmAction = function(action) return action; end
end

local ProfileLayerProto = {};

function ProfileLayerProto:Insert(action, insertIndex)
    ArmAction(action);
    if (insertIndex == nil) then
        insertIndex = #self.actions + 1;
    else
        if (luatype(insertIndex) == "table") then
            local before = insertIndex;
            insertIndex = nil;
            for i = 1, #self.actions do
                if (self.actions[i] == before) then
                    insertIndex = i;
                    break;
                end
            end
        elseif (insertIndex < 1) then
            insertIndex = 1;
        elseif (insertIndex > #self.actions + 1) then
            insertIndex = #self.actions + 1;
        end
    end

    tinsert(self.actions, insertIndex, action);
end

function ProfileLayerProto:Remove(action)
    local removed = false;
    for i = 1, #self.actions do
        if (self.actions[i] == action) then
            tremove(self.actions, i);
            removed = true;
            break;
        end
    end
    return removed;
end

function ProfileLayerProto:GetAction(index)
    return self.actions[index];
end

function ProfileLayerProto:GetNumActions()
    return #self.actions;
end

function ProfileLayerProto:Enumerate(indexBegin, indexEnd)
    return CreateTableEnumerator(self.actions, indexBegin, indexEnd);
end

--- The number an action holds for the length of one placement, and no longer.
---
--- What it does is make "which of these just arrived" a property of the number itself. A stored
--- number never exceeds the size of its group as long as renumbering runs, so this one always wins
--- and an arrival stands behind whatever its band already held. A set arriving together adds its
--- own ranking to it.
---
--- **Not a storage convention -- a local inside one operation.** The function that writes it
--- renumbers immediately after, so it reaches neither SavedVariables, nor the screen, nor anything
--- the comparator keeps. That is also why its size is not argued about: the only thing asked of it
--- is that it beat the numbers in one group.
local ARRIVAL_SEQ = 1000000;

--- Renumbers the actions on `key` in this layer 1..n, **in the order they are drawn**.
---
--- **One (layer, key, arrivalID) is one group**, because that is exactly the reach of the number --
--- the comparator has already split on every step above it -- so sharing numbers with another key,
--- or with another layer, decides nothing.
---
--- **`arrivalID` is in there because two sets can sit on one key.** The reader's own set is on
--- `(key, nil)` and an arrival that came in on the same key is on `(key, 7)`; they are two groups
--- and neither is drawn under the other's heading. Numbering them together would rank a quarantined
--- action in among the reader's, which decides nothing about firing (a badged action is not in the
--- key map) and everything about the numbers their own group is left holding.
---
--- **This is the invariant.** `seq` does not follow an action across a band, but if the number is
--- always "where this stands in its group right now" then the bands divide the range in order, and
--- a number carried in from another band can only land outside the destination's range. That is
--- what fixes the landing at the **end facing where it came from**, and what leaves an edit that
--- crosses no band moving nothing. The whole argument is in
--- `renumbering-a-key-group.md`.
---
--- The record is `MakeOrderRecord`'s, with no scope on it. `layerRank` and `specRank` are constant
--- inside one layer and so can decide nothing, and the order without them is the full list filtered
--- down to this layer.
---
--- **Array position is the last tiebreak.** `sort` is not stable, so two equal numbers in a
--- hand-edited file come out differently on each pass -- and that answer is what gets stored, so one
--- wobble sticks.
function ProfileLayerProto:RenumberKeyGroup(key, arrivalID)
    if (key == nil) then
        return;
    end

    local records;
    for i = 1, #self.actions do
        local action = self.actions[i];
        if (action.key == key and action.arrivalID == arrivalID) then
            records = records or {};
            local record = DebindPrivate.MakeOrderRecord(action, nil, nil);
            record.action = action;
            record.index = i;
            records[#records + 1] = record;
        end
    end

    if (records == nil) then
        return;
    end

    sort(records, function(lhs, rhs)
        if (DebindPrivate.CompareActionOrder(lhs, rhs)) then
            return true;
        elseif (DebindPrivate.CompareActionOrder(rhs, lhs)) then
            return false;
        end
        return lhs.index < rhs.index;
    end);

    for i = 1, #records do
        records[i].action.seq = i;
    end
end

--- An action has **arrived** in this layer: whatever number it came with is dropped and it is
--- numbered after the rest of its key group, so it stands at the back of the band it lands in.
--- Called for one that was just made, copied, or moved in.
---
--- **Placing and renumbering are one function.** There is then nowhere for the arrival number to
--- leak out of, and nobody has to remember a rule that says "and then renumber".
---
--- The number it came with goes first. From another layer it is that group's value and means
--- nothing here; from a copy in the same layer it is the original's, and the two would tie.
---
--- No key, no number. The number means "which of this key's actions goes first", so with no key
--- there is nothing for it to be a place in; it gets one when a key is given
--- (`PlaceActionInKeyGroup`).
function ProfileLayerProto:PlaceInKeyGroup(action)
    action.seq = nil;
    if (action.key ~= nil) then
        action.seq = ARRIVAL_SEQ;
        self:RenumberKeyGroup(action.key, action.arrivalID);
    end
end

--- `ForEachStoredAction`'s walk a list at a time, with the list's address
--- `fn(list, owner, class, spec)`. `charOwner` is the key `charLayers` goes by while it is not
--- attached.
---
--- **A character or a class that is no table is passed over**, which only a hand makes: one alt's
--- would otherwise raise out of every walk of the whole account, the Storage tab's live row and
--- "From This Account" included. The migration reads a table that is not one the same way
--- (`Migration.lua`'s header). A list that is no table is still handed to `fn`, whose own guard it is.
local function ForEachStoredList(db, fn, charLayers, charOwner)
    local function walkOwner(owner, classes)
        if (luatype(classes) ~= "table") then
            return;
        end
        for class, specTbl in pairs(classes) do
            if (luatype(specTbl) == "table") then
                for spec = 0, MAX_STORED_SPEC do
                    if (specTbl[spec] ~= nil) then
                        fn(specTbl[spec], owner, class, spec);
                    end
                end
            end
        end
    end

    local attached = false;
    for owner, classes in pairs(db.layers or {}) do
        attached = attached or classes == charLayers;
        walkOwner(owner, classes);
    end
    if (charLayers and not attached) then
        walkOwner(charOwner, charLayers);
    end
end

--- Every action stored anywhere in this account file, handed to `fn`.
---
--- **Wider than `LayerArray`, and it has to be.** That array is the eleven layers this character
--- on this specialization reads. A switch is account-wide, so anything that counts or rewrites
--- references to one has to reach the druid's layers while the priest is logged in. Otherwise a
--- rename fixes what is on screen and quietly breaks what is not.
---
--- **`charLayers` is this character's `layers[guid]` and it is handed in, because it may not be in
--- `db.layers` yet.** It is attached once there is something in it (`AttachCharacterTables`), so everything a
--- character puts in its own layers this session lives in a table the account walk cannot see.
--- That is not an edge: it is the layer the reader is looking at while they rename.
---
--- Takes the account table rather than reading `DebindPrivate.db`, because the migration walks
--- this on a profile that is not attached yet.
local function ForEachStoredAction(db, fn, charLayers)
    ForEachStoredList(db, function(list)
        for i = 1, #list do
            fn(list[i]);
        end
    end, charLayers);
end

--- Every pending action waiting in a `pendingActions[guid]` share, handed to `fn(action, guid)`.
---
--- **This character's are mostly not here during a session**: `MergePendingActions` put them back in
--- its layers, where `ForEachStoredAction` meets them. What is here is every other character's, and
--- this one's cells for a layer this client does not load. A switch is account-wide and a pending
--- action names it like any other (`importing-switches-apart-from-actions.md` 2-2), so a rename has
--- to reach a share whose character is not logged in.
local function ForEachPendingAction(db, fn)
    local function walkSpecs(specTbl, guid)
        for spec = 0, MAX_STORED_SPEC do
            local list = specTbl[spec];
            for i = 1, #(list or {}) do
                fn(list[i], guid);
            end
        end
    end
    for guid, share in pairs(db.pendingActions or {}) do
        for _, specTbl in pairs(share[ACCOUNT_OWNER] or {}) do
            walkSpecs(specTbl, guid);
        end
        if (share.character) then
            walkSpecs(share.character, guid);
        end
    end
end
DebindPrivate.ForEachStoredAction = ForEachStoredAction;

--- Every stored action list in this account, `ForEachStoredList` over the attached profile.
function DebindPrivate.ForEachAccountLayer(fn)
    ForEachStoredList(DebindPrivate.db.global, fn, DebindPrivate.db.charLayers, DebindPrivate.playerGUID);
end

local function LoadLayer(layerID)
    local layerInfo = assert(LAYER_INFOS[layerID]);
    if (layerInfo.spec and layerInfo.spec > NUM_SPECS) then
        return nil;
    end

    local tbl;
    if (layerInfo.isCharacterSpecific) then
        tbl = SpecTableIn(DebindPrivate.db.charLayers, Constants.PLAYER_CLASS);
    else
        tbl = SpecTableIn(OwnerLayers(DebindPrivate.db.global, ACCOUNT_OWNER), layerInfo.key);
    end

    local spec = layerInfo.spec or 0;
    if (not tbl[spec]) then
        tbl[spec] = {};
    end
    tbl = tbl[spec];

    local layer = setmetatable({ layerID = layerID, spec = layerInfo.spec, isCharacterSpecific = layerInfo.isCharacterSpecific, actions = tbl, }, { __index = ProfileLayerProto });
    return layer;
end

--- The spec table one of this character's layers keeps its pending actions in, inside its
--- `pendingActions[guid]` share, and the spec to index it with. Made on the way down.
---
--- **Addressed like `layers`, not by layer ID.** Nothing on disk is keyed by `LAYER_INFOS`' numbering,
--- which is this client's view of the profile; a share keyed by it would turn a renumbering into a
--- migration (`keeping-pending-actions-per-character.md` §2).
local function PendingSpecTable(share, layerID)
    local layerInfo = LAYER_INFOS[layerID];
    if (layerInfo.isCharacterSpecific) then
        return SpecTableIn(share, "character"), layerInfo.spec;
    end
    return SpecTableIn(SpecTableIn(share, ACCOUNT_OWNER), layerInfo.key), layerInfo.spec or 0;
end

--- Puts this character's pending actions back into its layers for the session.
---
--- **After `LoadProfile` and before the load-time `CleanUpDB`**, so the merged actions get the same
--- clean-up as everything else in the layers. The split is the other half and runs only at logout
--- (`StowPendingActions`).
---
--- A cell whose layer this client does not load (a spec past `NUM_SPECS`) stays in the share.
local function MergePendingActions()
    local all = DebindPrivate.db.global.pendingActions;
    local share = all and all[DebindPrivate.playerGUID];
    if (not share) then
        return;
    end
    for layerID, layer in pairs(LayerArray) do
        local specTbl, spec = PendingSpecTable(share, layerID);
        local pending = specTbl[spec];
        if (pending) then
            for i = 1, #pending do
                tinsert(layer.actions, pending[i]);
            end
            specTbl[spec] = nil;
        end
    end
end

function DebindPrivate.LoadProfile()
    wipe(LayerArray);
    for layerID = 1, #LAYER_INFOS do
        LayerArray[layerID] = LoadLayer(layerID);
    end

    dump("LayerArray", LayerArray);
    DebindPrivate.callbacks:Fire("OnProfileLoaded");
end

--- Does this character's `states[guid]` hold anything?
---
--- **Every field a state can hold has to be listed here**, and the one that is missing is silent:
--- `AttachCharacterTables` detaches the whole state, at logout too, so a character whose only
--- content this does not recognise loses it at logout rather than at the write, with nothing said
--- either time
--- (`redesigning-custom-states.md` ⚑4). `switches` is the remembered switch values.
local function HasStateContent(state)
    if (state.CustomTargets and next(state.CustomTargets) ~= nil) then
        return true;
    end
    if (state.switches and next(state.switches) ~= nil) then
        return true;
    end
    return false;
end

--- Does this character's `layers[guid]` hold an action anywhere?
local function HasLayerContent(charLayers)
    for _, specTbl in pairs(charLayers) do
        for spec = 0, MAX_STORED_SPEC do
            local layerTbl = specTbl[spec];
            if (layerTbl and #layerTbl > 0) then
                return true;
            end
        end
    end
    return false;
end

--- What a switch is before anybody sets anything on it.
---
--- **Read as well as copied**, and that is the point of it being one table. A switch nobody has
--- made yet is still drawn in the menu, with a row ticked -- manual, off, remembers -- and those
--- ticks have to be the ones the user gets if they press the row next to them. Two copies of this
--- would let the drawing and the making drift apart, which reads as a click that changed something
--- nobody touched.
local SWITCH_DEFAULTS = { mode = Constants.SWITCH_MODES.MANUAL };
DebindPrivate.SWITCH_DEFAULTS = SWITCH_DEFAULTS;

--- The definition behind a switch name, or nil when nothing defines that name.
---
--- **The only door to a definition.** Every caller used to reach into the stored table itself, and
--- half of them had to know that a definition is filed by index while a condition names it by
--- string. Going through here is what lets that stop being true in one place: §4-6 of
--- `redesigning-custom-states.md` puts the answer behind a layer cascade, and this function
--- is the whole of what changes.
---
--- **nil is an ordinary answer, not a mistake.** Names are free -- the parser takes any
--- `[a-zA-Z0-9_]+`, a shared string can carry one this install has never seen, and definitions are
--- only made for switches somebody set up. Every caller has to have an answer for a name nothing
--- defines, and everywhere the answer is the same: **it is false, and it stays false.** A macro
--- body's `[$typo]` bakes to `known:0`, a condition compares against a value nothing ever writes,
--- and the action carries `BINDING_ISSUE_UNDEFINED_SWITCH` so the user is told which name it was.
---
--- What it must not do is error. It did until now, on `nil <= 5` for any name it did not know
--- (⚑7), which was unreachable only because every caller passed a gate first.
function DebindPrivate.ResolveSwitchDefinition(name)
    return DebindPrivate.Switches[name];
end

--- The name one layer's override place goes by, or nil where a layer has none. It names the place
--- in calls and on screen and is never stored: the rows sit at that place's address in `switches`
--- (`OverrideCell`).
---
--- ⚠ **`LAYER_INFOS` 7..11 mean "whoever is logged in".** A name built from the layer's own number
--- would have the next character to log in read this one's setting, and write over it. The name has
--- to say *which* character (`redesigning-custom-states.md` §4-7-3).
---
--- **Layer 1 has no key, and that is not a gap.** `GENERAL` is the root answer; it is the
--- definition itself and cannot be missing, which is what the whole cascade stands on (§4-6).
function DebindPrivate.GetSwitchLayerKey(layerID)
    local layerInfo = LAYER_INFOS[layerID];
    if (not layerInfo or layerInfo.key == "GENERAL") then
        return nil;
    end
    if (layerInfo.isCharacterSpecific) then
        local guid = DebindPrivate.playerGUID;
        if (not guid) then
            return nil;
        end
        return guid .. ":" .. layerInfo.spec;
    end
    return layerInfo.key .. ":" .. layerInfo.spec;
end

--- The class key a character's override rows sit under **before that character has been seen**.
--- The step that gave overrides their own place could not always tell a character's class: an alt
--- whose only content was an override never had an entry in `characters`. Its rows wait here, where
--- nothing applies them, until it logs in (`HealSwitchCells`).
local UNKNOWN_CLASS = "*";

--- One cell of override rows, `switches[owner][class][spec]`, a table of `name -> row`. Nil when it
--- does not exist and `create` is not set.
local function CellAt(owner, class, spec, create)
    local switches = DebindPrivate.db.global.switches;
    if (create) then
        local specs = SpecTableIn(SpecTableIn(switches, owner), class);
        specs[spec] = specs[spec] or {};
        return specs[spec];
    end
    local classes = switches[owner];
    local specs = classes and classes[class];
    return specs and specs[spec];
end

--- The cell of one of this character's layers, read off `LAYER_INFOS`. Nil for `GENERAL`, whose
--- answer is the definition itself.
local function OverrideCellOfLayer(layerID, create)
    local layerInfo = LAYER_INFOS[layerID];
    if (not layerInfo or layerInfo.key == "GENERAL") then
        return nil;
    end
    local owner = layerInfo.isCharacterSpecific and DebindPrivate.playerGUID or ACCOUNT_OWNER;
    if (not owner) then
        return nil;
    end
    return CellAt(owner, Constants.PLAYER_CLASS, layerInfo.spec, create);
end

--- The cell a `GetSwitchLayerKey` name points at. Those name this character or a class, and the
--- callers that hold one are the Switches tab's edits, not the per-rebuild lookup.
local function OverrideCell(layerKey, create)
    local owner, spec = strmatch(layerKey, "^(.+):(%d+)$");
    spec = tonumber(spec);
    if (not owner or not spec) then
        return nil;
    end
    -- A GUID is the one of the two that carries dashes (`Player-205-0A1B2C3D`), and a class file
    -- name never does.
    if (strfind(owner, "-", 1, true)) then
        return CellAt(owner, Constants.PLAYER_CLASS, spec, create);
    end
    return CellAt(ACCOUNT_OWNER, owner, spec, create);
end

--- Every override cell there is, every owner and class and spec, handed to `fn(cell, owner, class,
--- spec)`. The root (`account.GENERAL[0]`) is not among them.
local function ForEachOverrideCell(fn)
    for owner, classes in pairs(DebindPrivate.db.global.switches or {}) do
        for class, specs in pairs(classes) do
            if (not (owner == ACCOUNT_OWNER and class == "GENERAL")) then
                for spec, cell in pairs(specs) do
                    fn(cell, owner, class, spec);
                end
            end
        end
    end
end

--- Every override row there is, handed to `fn(row, name, owner, class, spec)`. **Rows still
--- waiting under `UNKNOWN_CLASS` are left out**: a cell's class is what places it, and theirs is
--- not known yet. In a payload `"*"` names no class at all, so the import would refuse the cell.
function DebindPrivate.ForEachSwitchOverride(fn)
    ForEachOverrideCell(function(cell, owner, class, spec)
        if (class ~= UNKNOWN_CLASS) then
            for name, row in pairs(cell) do
                fn(row, name, owner, class, spec);
            end
        end
    end);
end

--- Every character's `states[guid]`, this character's included. **This one may not be in `states`
--- yet** (lazy creation, `AttachCharacterTables`), so it is handed over on its own when it is not.
local function ForEachState(fn)
    local mine = DebindPrivate.db.charState;
    for _, state in pairs(DebindPrivate.db.global.states or {}) do
        if (state ~= mine) then
            fn(state);
        end
    end
    fn(mine);
end

--- Drops every empty table under `switches` that is not the root, so a cell whose last row went
--- leaves nothing behind in the account file.
local function PruneSwitchCells()
    local switches = DebindPrivate.db.global.switches or {};
    for owner, classes in pairs(switches) do
        for class, specs in pairs(classes) do
            if (not (owner == ACCOUNT_OWNER and class == "GENERAL")) then
                for spec, cell in pairs(specs) do
                    if (next(cell) == nil) then
                        specs[spec] = nil;
                    end
                end
                if (next(specs) == nil) then
                    classes[class] = nil;
                end
            end
        end
        if (owner ~= ACCOUNT_OWNER and next(classes) == nil) then
            switches[owner] = nil;
        end
    end
end

--- Moves this character's waiting rows (`UNKNOWN_CLASS`) under its own class, now that its class
--- is known. A row already under the class is newer and stays; the waiting cell goes either way.
local function HealSwitchCells(guid)
    local classes = DebindPrivate.db.global.switches[guid];
    local waiting = classes and classes[UNKNOWN_CLASS];
    if (not waiting) then
        return;
    end
    local mine = classes[Constants.PLAYER_CLASS] or {};
    classes[Constants.PLAYER_CLASS] = mine;
    for spec, cell in pairs(waiting) do
        local target = mine[spec] or {};
        mine[spec] = target;
        for name, row in pairs(cell) do
            if (target[name] == nil) then
                target[name] = row;
            end
        end
    end
    classes[UNKNOWN_CLASS] = nil;
    PruneSwitchCells();
end

--- Every layer this character can open, in the order the window's own tabs stand in: general, the
--- class and its specializations, the character and its specializations. The side tabs, the move,
--- copy and add menus and the Switches tab all read it, so they cannot disagree about which exist.
---
--- **A class of one specialization has no specialization layers.** Its one specialization is the
--- class itself (every camelot class), so those two layers would say what the class and character
--- layers already say, under a second tab with the same name.
---
--- The table is shared and must not be written to.
local OPENABLE_LAYERS, OPENABLE_SET;

--- How many specialization layers a class has: its specializations, or none when it has only one.
--- The one place that rule is written, for this character's layers and for where an arriving
--- string's layers go (`ImportAddress`).
function DebindPrivate.SpecLayerCount(classID)
    local count = classID and C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 0;
    return count > 1 and count or 0;
end

function DebindPrivate.GetOpenableLayerIDs()
    if (not OPENABLE_LAYERS) then
        OPENABLE_LAYERS, OPENABLE_SET = {}, {};
        local specLayers = DebindPrivate.SpecLayerCount(Constants.CLASS_IDS[Constants.PLAYER_CLASS]);
        local function Add(spec, isCharacterSpecific)
            local layerID = DebindPrivate.GetLayerID(spec, isCharacterSpecific);
            OPENABLE_LAYERS[#OPENABLE_LAYERS + 1] = layerID;
            OPENABLE_SET[layerID] = true;
        end
        Add(nil, false);
        Add(0, false);
        for spec = 1, specLayers do
            Add(spec, false);
        end
        Add(0, true);
        for spec = 1, specLayers do
            Add(spec, true);
        end
    end
    return OPENABLE_LAYERS;
end

function DebindPrivate.IsLayerOpenable(layerID)
    DebindPrivate.GetOpenableLayerIDs();
    return OPENABLE_SET[layerID] == true;
end

--- `GetOpenableLayerIDs` without its first entry. **`GENERAL` is not among them**: that is the
--- root, and the root is the definition.
---
--- **Read in, not resolved in.** Narrowest first is the order an override is *looked up* through
--- (`ActiveOverrideLayers` below), and nothing here is looked up: the reader picks a situation off
--- a list. Every other list of layers in the window starts at shared and puts general above the
--- specializations, since that is how the tabs stand and move, copy and the export window all
--- walk them. This one ran the other way and read as a mistake next to them.
---
--- **Every specialization, not the one being played.** This is what the Switches tab draws its rows
--- and its override menu from, and setting a switch up for a specialization you are not currently
--- in is the ordinary case - the same reason the window's own side tabs reach all of them.
---
--- The table is shared and must not be written to.
local OVERRIDABLE_LAYERS;
function DebindPrivate.GetOverridableLayerIDs()
    if (not OVERRIDABLE_LAYERS) then
        OVERRIDABLE_LAYERS = {};
        local openable = DebindPrivate.GetOpenableLayerIDs();
        for i = 2, #openable do
            OVERRIDABLE_LAYERS[#OVERRIDABLE_LAYERS + 1] = openable[i];
        end
    end
    return OVERRIDABLE_LAYERS;
end

--- The layers an override is looked up through, narrowest first. `GENERAL` is not among them: the
--- root definition is that row.
---
--- **The order is `EnumerateProfileLayers`'s**, deliberately the same walk minus its last entry.
--- §4-6 chose a cascade for switches by pointing at the order bindings already resolve in, and two
--- orders that have to agree are better kept as one.
local _overrideLayers = {};
--- **It asks the client rather than taking a specialization.** It stood with one as an argument
--- that nothing ever passed, so the branch reading it had never run once - and the one caller is a
--- lookup for *here*, which has no other specialization to be handed.
local function ActiveOverrideLayers()
    wipe(_overrideLayers);
    local spec = C_SpecializationInfo.GetSpecialization() or 0;
    -- The same guard `EnumerateProfileLayers` uses: a character that has not picked a
    -- specialization is handed an out-of-range index rather than nil, and those two layers do not
    -- exist for it.
    local hasSpec = spec > 0 and spec <= NUM_SPECS;
    if (hasSpec) then
        _overrideLayers[#_overrideLayers + 1] = DebindPrivate.GetLayerID(spec, true);
    end
    _overrideLayers[#_overrideLayers + 1] = DebindPrivate.GetLayerID(0, true);
    if (hasSpec) then
        _overrideLayers[#_overrideLayers + 1] = DebindPrivate.GetLayerID(spec, false);
    end
    _overrideLayers[#_overrideLayers + 1] = DebindPrivate.GetLayerID(0, false);
    return _overrideLayers;
end

--- How this switch behaves **here**: on this character, in this specialization. Four values, and
--- the last one says where the answer came from - the winning layer's key, or nil where the root
--- gave it.
---
--- **Not a table.** A merged one would be written through: half of what reaches a definition sets a
--- field on it, and a copy would take those writes and drop them with nothing said. Editing a
--- switch is editing one row, and which row is something the caller has to say out loud
--- (`SetSwitchAnswer`).
---
--- **A row is one answer and not a patch**, so the first one found answers all three fields. §4-6
--- gives a layer four things it can say and `nil` is one of them - "come back the way this
--- character left it" is `resetValue == nil` - so a field-by-field merge could not express it: a
--- missing field would mean both "this layer says nothing" and "reset to nothing".
---
--- **Whether a change is announced is read off `mode` here** and nowhere else
--- (`SwitchesChangedCallback`), which is why a layer overriding the mode moves the
--- announcement with it.
function DebindPrivate.ResolveSwitchAnswer(name)
    local definition = DebindPrivate.Switches[name];
    if (not definition) then
        return nil;
    end

    local layerIDs = ActiveOverrideLayers();
    for i = 1, #layerIDs do
        local cell = OverrideCellOfLayer(layerIDs[i]);
        local row = cell and cell[name];
        if (row) then
            return row.mode or SWITCH_DEFAULTS.mode, row.resetValue, row.expr,
                DebindPrivate.GetSwitchLayerKey(layerIDs[i]);
        end
    end

    return definition.mode or SWITCH_DEFAULTS.mode, definition.resetValue, definition.expr, nil;
end

--- Is this name to be left out of whatever reads it, here, on this character and specialization?
---
--- **A name nothing defines is not ignored.** It is false, and it has to stay false: dropping an
--- undefined name would widen every binding that carries it, which is the accident
--- `EmitMacroTextArg` bakes `known:0` to avoid.
function DebindPrivate.IsSwitchIgnored(name)
    return DebindPrivate.ResolveSwitchAnswer(name) == Constants.SWITCH_MODES.IGNORE;
end

--- The answer one layer gives, or nil where that layer has no row. `layerKey` nil is the root,
--- which always answers.
---
--- **A row that is there always answers**, which is why this doubles as "does this layer have a
--- row at all" - what the Switches tab's layer list is built from
--- (`reworking-the-switches-tab.md`). The row that was there and said nothing went with the answer
--- that made it: turning one off and taking it away are the same gesture now
--- (`RemoveSwitchOverride`).
function DebindPrivate.GetSwitchAnswerAt(name, layerKey)
    local definition = DebindPrivate.Switches[name];
    if (not definition) then
        return nil;
    end

    local row = definition;
    if (layerKey ~= nil) then
        local cell = OverrideCell(layerKey);
        row = cell and cell[name];
        if (not row) then
            return nil;
        end
    end
    return row.mode or SWITCH_DEFAULTS.mode, row.resetValue, row.expr;
end

--- Writes one of the four answers at one layer. `layerKey` nil writes the root.
---
--- **Both fields, every time**, because the four are one axis: arriving from the expression answer
--- and setting only `resetValue` leaves a row that computes itself *and* claims to come up on.
---
--- **`expr` is left alone**, which is the other half of the same rule. It is not one of the four,
--- it is the words behind one of them, and a reader who tries the other three and comes back has
--- not asked to lose what they typed.
function DebindPrivate.SetSwitchAnswer(name, layerKey, mode, resetValue)
    local definition = DebindPrivate.Switches[name];
    if (not definition) then
        return false;
    end

    local row = definition;
    if (layerKey ~= nil) then
        local cell = OverrideCell(layerKey, true);
        if (not cell) then
            return false;
        end
        row = cell[name];
        if (not row) then
            row = {};
            cell[name] = row;
        end
    end

    row.mode = mode;
    row.resetValue = resetValue;
    return true;
end

--- The expression behind one row's expression answer, written on its own for the reason above:
--- picking the answer and saying what it computes are two gestures, and the box that asks the
--- second one can be reopened without going back through the first.
function DebindPrivate.SetSwitchExpression(name, layerKey, expr)
    local definition = DebindPrivate.Switches[name];
    if (not definition) then
        return false;
    end

    local row = definition;
    if (layerKey ~= nil) then
        local cell = OverrideCell(layerKey);
        row = cell and cell[name];
        if (not row) then
            return false;
        end
    end

    row.expr = expr;
    return true;
end

--- Takes one layer's row away, expression and starting value with it. **The root has nothing to
--- take away**: it is the row §4-6 requires to always be there, and without it the references
--- pointing at this switch have nowhere to land.
---
--- **Nothing is kept behind.** A row used to be able to stay and stop answering, so that an answer
--- turned off could be turned back on with what had been typed into it still there. That answer is
--- gone (2026-09-20, 소유자): with a button that takes the row away standing beside the layer list,
--- keeping both would be two controls doing one job, and the one that kept the words would leave a
--- row on screen that decides nothing.
function DebindPrivate.RemoveSwitchOverride(name, layerKey)
    if (layerKey == nil or not DebindPrivate.Switches[name]) then
        return false;
    end
    local cell = OverrideCell(layerKey);
    if (not cell or not cell[name]) then
        return false;
    end

    cell[name] = nil;
    PruneSwitchCells();
    return true;
end

--- How many layers override this switch, **counting the ones this character cannot see**.
---
--- That is the whole reason it is a number and not a list. The definition is account-wide while the
--- Switches tab draws the layers one character reaches, so deleting from a priest takes a druid's
--- overrides with it, and the delete question is the only place that asymmetry is ever on screen
--- (§6-B).
function DebindPrivate.CountSwitchOverrides(name)
    local count = 0;
    ForEachOverrideCell(function(cell)
        if (cell[name]) then
            count = count + 1;
        end
    end);
    return count;
end

--- Every switch back to what its answer says it comes up as, wherever that answer has moved since
--- the last time this ran.
---
--- **`resetValue` is not a login-time value** (§4-8). An override saying "always on in this
--- specialization" is a lie the moment changing into that specialization leaves the switch off. The
--- answer in effect moves when the specialization moves, when the character does, and when the
--- reader edits a row - one event as far as this is concerned, *the answer is not the one that was
--- last applied*.
---
--- **Not on every rebuild.** A rebuild runs whenever a binding is edited, so applying every time
--- would put a forced switch back on seconds after the reader pressed it off. What is compared is
--- the answer itself, so nothing moves while it stands still.
---
--- **The expression is not part of the comparison.** Three fields decide a reset - where the answer
--- came from, whether it is computed, and what it resets to - and rewording an expression changes
--- none of them. The expression loop recomputes the value on the next pass anyway.
local _appliedAnswers = {};

--- What each switch is at this moment, by name. **Not stored**: it is worked out again at every
--- load from the answer in effect and what the character remembers, so a copy on disk would be a
--- runtime reading sitting in a table of settings.
local _switchValues = {};

--- A switch's value right now. A switch nothing has set yet is off.
function DebindPrivate.GetSwitchValue(name)
    return _switchValues[name] or false;
end

--- What this character remembers of a switch, or nil. The state a character carries lives in
--- `states[guid]`, and only this file knows where (`reshaping-stored-layers.md` §1).
function DebindPrivate.GetRememberedSwitch(name)
    return DebindPrivate.db.charState.switches[name];
end

--- Sets or, with nil, forgets what this character remembers of a switch. **Not a press**: the
--- value in effect does not move (`SetSwitchValue` is the door that moves both).
function DebindPrivate.SetRememberedSwitch(name, value)
    DebindPrivate.db.charState.switches[name] = value;
end

--- The unit this character saved for a custom target alias (`custom1`, `custom2`), or nil.
function DebindPrivate.GetSavedCustomTarget(alias)
    local saved = DebindPrivate.db.charState.CustomTargets;
    return saved and saved[alias];
end

function DebindPrivate.SaveCustomTarget(alias, value)
    local state = DebindPrivate.db.charState;
    state.CustomTargets = state.CustomTargets or {};
    state.CustomTargets[alias] = value;
end

--- This character's `characters[guid]` entry, read only. The table itself, so a caller copies what
--- it keeps.
function DebindPrivate.GetPlayerIdentity()
    return DebindPrivate.db.char;
end

--- Any character's `characters[guid]` entry, read only, or nil. This character's is answered even
--- before it is attached (`AttachCharacterTables`).
function DebindPrivate.GetCharacterIdentity(guid)
    if (guid == DebindPrivate.playerGUID) then
        return DebindPrivate.db.char;
    end
    local characters = DebindPrivate.db.global.characters;
    return characters and characters[guid];
end

function DebindPrivate.ApplySwitchResets()
    local savedValues = DebindPrivate.db.charState.switches;

    for name in pairs(DebindPrivate.Switches) do
        local mode, resetValue, _, layerKey = DebindPrivate.ResolveSwitchAnswer(name);
        -- One string rather than three values kept side by side: what is being asked is "the same
        -- answer from the same row", and three compared one at a time is three chances to forget
        -- one.
        local applied = tostring(layerKey) .. "|" .. mode .. "|" .. tostring(resetValue);
        if (_appliedAnswers[name] ~= applied) then
            _appliedAnswers[name] = applied;
            local was = _switchValues[name];
            if (mode == Constants.SWITCH_MODES.MANUAL) then
                -- **`resetValue == nil` is an answer, not a missing value** - come back to what
                -- this character was left on. That link is invisible in either field's name.
                if (resetValue ~= nil) then
                    _switchValues[name] = resetValue;
                else
                    _switchValues[name] = savedValues[name] and true or false;
                end
            else
                _switchValues[name] = _switchValues[name] or false;
            end
            -- **The counter is how the Switches tab finds out** (`SwitchesUI.lua`). It cannot be
            -- left to `SetSwitchValue`: the field is written here rather than through it, because
            -- a reset must not become the value this character remembers (§4-9), and the
            -- restricted side's report of the same value turns back at that function's echo
            -- guard. Nor is the tab's own specialization event enough - the rebuild this runs in
            -- waits a frame after that event (`UpdateBindings.lua`'s `LATE`), and by then the tab
            -- has already redrawn.
            if (_switchValues[name] ~= was) then
                DebindPrivate.switchValueSerial = DebindPrivate.switchValueSerial + 1;
            end
        end
    end

    -- Names whose definition has gone. Left in, a switch made again under the same name would come
    -- up holding an answer nobody gave it.
    for name in pairs(_appliedAnswers) do
        if (not DebindPrivate.Switches[name]) then
            _appliedAnswers[name] = nil;
            _switchValues[name] = nil;
        end
    end
end

--- Forgets what was last applied and the values in effect, so the next `ApplySwitchResets` applies
--- every switch again.
---
--- One caller: `BindDerivedTables`, which runs at load and again after the pre-rename import swaps
--- the tables out (`Legacy.lua`). Both are a new world, and a memo or a value carried across it
--- would answer for switches that are no longer the same switches.
local function ForgetAppliedAnswers()
    wipe(_appliedAnswers);
    wipe(_switchValues);
end

--- Carries what was last applied over to a new name.
---
--- **The memo is keyed by name, so a rename that leaves it behind is a press.** The new name has
--- nothing recorded, the first rebuild after the rename therefore applies its answer from scratch,
--- and a switch whose answer is "comes up off" goes off in front of a reader who only asked to
--- rename it. `RenameSwitch` is careful not to touch the value itself for exactly this reason; the
--- rebuild that follows it is where the value would actually move.
local function MoveAppliedAnswer(oldName, newName)
    _appliedAnswers[newName] = _appliedAnswers[oldName];
    _appliedAnswers[oldName] = nil;
    _switchValues[newName] = _switchValues[oldName];
    _switchValues[oldName] = nil;
end

--- Makes a switch under this name. Answers `true` **and the name it was filed under**, or `false`
--- and a locale key saying why it refused. The refusal half is the contract `RenameSwitch` has, and
--- for the same reason: both are a reader typing a name into a box, and the sentence they get back
--- has to be about the name they typed.
---
--- **The name comes back because it is not always the one that went in.** The case is folded here,
--- and the callers that make a switch in order to point something at it - the condition menu and an
--- on/off/toggle action's target menu (`DropDownMenus.lua`) - would otherwise hang that reference on
--- the typed spelling. Nothing defines `$Burst`, so the action is marked and drops out of `KeyMap`
--- the moment it is made (`GetUndefinedSwitch`), while the list shows the switch sitting there
--- under `$burst`.
---
--- **Creating is a user's doing, and this is the only place it happens.** Nothing is planted at
--- load (`BindDerivedTables`), so a row on disk means somebody made it. The alternative, making
--- one wherever a reference to the name turns up, is what §9-3 of
--- `redesigning-custom-states.md` rules out: a switch the user deleted would come back on
--- the next login and the marked references to it would go quiet, which is the deletion being undone
--- by the thing that was supposed to report it.
---
--- **There is no count.** `GetOrCreateSwitchDefinition` stood here and refused every name outside
--- the built-in five, which was the whole of what kept a profile to five switches; stage 3c took
--- it out along with the menu that handed those five names out (§6-C). What is left is the name
--- rule, which is not a limit but a shape: a name `ParseMacroText` cannot read is one the reader
--- could never type where the Switches tab tells them to (`IsValidSwitchName`).
--- **The name goes to lower case here, and `RenameSwitch` is the only other door.** A switch name
--- is read inside `[...]` beside the client's own macro options, and those do not care about case
--- -- `[Combat]` fires. Somebody who made `$ZZZ` and later types `[$zzz]` is typing the same name
--- as far as they are concerned, so two switches that differ only in case are two the reader cannot
--- tell apart in the list and cannot aim at reliably in a macro.
---
--- **Only the doors fold, not `ParseMacroText`.** No stored name is anything but lower case: free
--- names and this fold shipped together in 3.3, and before that the five slots were `$state1`..5.
--- What a body typed as `[$ZZZ]` cannot do is quietly find `$zzz`: an unfolded name nothing defines
--- is marked (`GetUndefinedSwitch`).
function DebindPrivate.CreateSwitch(name)
    if (not Constants.IsValidSwitchName(name)) then
        return false, "SWITCH_NAME_ERROR_INVALID";
    end
    name = strlower(name);
    if (DebindPrivate.Switches[name]) then
        return false, "SWITCH_NAME_ERROR_TAKEN";
    end

    DebindPrivate.Switches[name] = CopyTable(SWITCH_DEFAULTS);
    DebindPrivate.OnSwitchesChanged();
    return true, name;
end

--- Every switch that exists, by name, in the order a list draws them.
---
--- Sorted rather than walked with `pairs`, which would order the Switches tab and the picker's
--- special category differently on every client and differently again after a reload.
function DebindPrivate.GetSwitchNames(out)
    out = out or {};
    for name in pairs(DebindPrivate.Switches) do
        out[#out + 1] = name;
    end
    sort(out);
    return out;
end

--- Every switch name this action holds, in the four places one can be named.
---
--- A condition key, an on/off/toggle target, and a macro body twice over: the conditions in it, and
--- the `/click DebindSwitch …` line [Convert to macro text] writes an on/off/toggle action out as.
--- Both halves of the body are asked through the same doors `GetUndefinedSwitch` uses, so what is
--- reported here is exactly what is marked there.
---
--- **One grammar, two readers.** `ActionNamesSwitch` asks about one name and `CollectSwitchUsage`
--- wants them all; written twice, the day comes when a fifth place is added to one of them.
local function ForEachSwitchInAction(action, fn)
    local conditions = action.conditions;
    if (conditions) then
        for key in pairs(conditions) do
            if (strsub(key, 1, 1) == "$") then
                fn(key);
            end
        end
    end
    if (Constants.SETSWITCH_MODES[action.type] and luatype(action.value) == "string") then
        fn(action.value);
    end
    if (action.type == Constants.MACROTEXT and luatype(action.value) == "string") then
        local _, args = DebindPrivate.ParseMacroText(action.value);
        for i = 1, (args and #args or 0) do
            local arg = args[i];
            if (arg.type == Constants.MACROTEXT_ARG_SWITCH) then
                fn(arg.name);
            end
        end
        -- **Answering nothing is what keeps this walking.** `ForEachClickedSwitch` hands back the
        -- first answer it gets, so a collector that returned a value would stop at line one.
        DebindPrivate.ForEachClickedSwitch(action.value, function(clicked)
            fn(clicked);
        end);
    end
end

--- Does this action name that switch? **Exported for Overview's search box**, which takes a
--- switch's name as a term and has to ask the same question this file answers everywhere else.
local function ActionNamesSwitch(action, name)
    local found = false;
    ForEachSwitchInAction(action, function(named)
        if (named == name) then
            found = true;
        end
    end);
    return found;
end
DebindPrivate.ActionNamesSwitch = ActionNamesSwitch;

--- The switches `actions` name that this profile has no definition for, once each, sorted. What
--- adding an entry says afterwards (`importing-switches-apart-from-actions.md` 2-6): a name in here
--- is one whose actions do nothing until a switch by that name exists.
function DebindPrivate.UndefinedSwitchNames(actions)
    local seen, names = {}, {};
    for _, action in ipairs(actions) do
        ForEachSwitchInAction(action, function(name)
            if (not seen[name] and not DebindPrivate.ResolveSwitchDefinition(name)) then
                seen[name] = true;
                names[#names + 1] = name;
            end
        end);
    end
    table.sort(names);
    return names;
end

--- How many actions name this switch, at three distances: **the whole account, this character, and
--- what is live right now.** Widest first, and each one contains the next.
---
--- **One number could not answer the question the reader is asking.** A definition belongs to the
--- account while the screen in front of them belongs to a character, so "used by 5" leaves them
--- unable to tell a switch three of their characters depend on from one nothing has used since
--- they made it. Deleting is where that matters most and the delete question carries the widest of
--- the three, but the row's tooltip is where a reader goes to find out what a switch is *for*.
---
--- The three walks:
---
---   * the account is every action stored anywhere (`ForEachStoredAction`)
---   * this character is its eleven layers, inactive specializations included -- what it could
---     reach by switching specialization, not what it reaches now
---   * live is the layers this specialization actually reads, which is the set `BuildKeyMap` binds
---     from. A number that drops when you change specialization is the honest one for "does this
---     switch do anything for me at the moment"
---
--- **Actions, not references**: an action naming the same switch in its condition and again in its
--- macro body is one row that goes wrong, and what is being reported is how much of the profile
--- this reaches.
---
--- **So another switch's `expr` is not counted, and the delete question can read `0` while one
--- names it.** Widening this to cover it would make the three numbers stop meaning rows, which is
--- what the reader is being asked about. The switch computed from the deleted name is marked on its
--- own row instead (`GetUndefinedSwitchInExpr`), which is the same trade every other reference
--- gets: deleting leaves it where it is and the mark is what finds it.
---
--- **Pending actions are the last two numbers, and only those** (owner, 2026-10-03). One names this
--- profile's switches like any other (`importing-switches-apart-from-actions.md` 2-2), so deleting a
--- switch it waits on leaves it naming a switch nothing defines; but it reaches no key yet, and
--- counted into the first three it would answer "what do my keys use" wrongly. `pendingHere` is
--- this character's, merged into its layers for the session; `pendingElsewhere` is what waits in a
--- share (`ForEachPendingAction`), which is the other characters' -- a General layer's pending
--- action is one character's too.
function DebindPrivate.CountSwitchReferences(name)
    local account, character, live, pendingHere, pendingElsewhere = 0, 0, 0, 0, 0;

    ForEachStoredAction(DebindPrivate.db.global, function(action)
        if (ActionNamesSwitch(action, name)) then
            if (action.arrivalID) then
                pendingHere = pendingHere + 1;
            else
                account = account + 1;
            end
        end
    end, DebindPrivate.db.charLayers);
    ForEachPendingAction(DebindPrivate.db.global, function(action)
        if (ActionNamesSwitch(action, name)) then
            pendingElsewhere = pendingElsewhere + 1;
        end
    end);

    -- **The layer walks, not a second pass over the same tables.** The eleven layers are the
    -- addon's own answer to "what does this character read", and going through them is what keeps
    -- these two numbers agreeing with the list the reader is looking at.
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            if (not action.arrivalID and ActionNamesSwitch(action, name)) then
                character = character + 1;
            end
        end
    end

    for _, layer in DebindPrivate.EnumerateProfileLayers() do
        for _, action in layer:Enumerate() do
            if (not action.arrivalID and ActionNamesSwitch(action, name)) then
                live = live + 1;
            end
        end
    end

    return account, character, live, pendingHere, pendingElsewhere;
end

--- The layer the account-wide row is drawn as, which is `LAYER_INFOS`' first.
local GENERAL_LAYER_ID = 1;

--- Where a layer sits in `LAYER_INFOS`, **without `GetLayerID`'s assertion**. That one refuses a
--- specialization index this class does not have, and stored data holds them: an import writes into
--- another class's spec slots (`StoredActionsAt`), and this walk reads every slot there is.
local function LayerIDAt(spec, isCharacterSpecific)
    if (spec < 0 or spec > MAX_SPEC) then
        return nil;
    end
    return (isCharacterSpecific and 7 or 2) + spec;
end

--- Every place this profile names a switch, **gathered in one walk for every name at once**.
---
--- The Switches tab asks about all of them: which names nothing anywhere holds is what its list is
--- split by, and the rest is what somebody has to go and fix before deleting one. Asked one name at
--- a time that is a walk per switch, which measured 293ms on an account of twenty characters and
--- forty switches; asked once it is 6ms (`reworking-the-switches-tab.md`).
---
--- **Two questions, and they are not a partition.** `here` is what the reader can open and fix
--- from this client, so it is places to go to; the three scope tallies are where the name is
--- written across the account, so they are counts. The same reference is in both, and adding the
--- two numbers means nothing.
---
--- **Reaching it and holding it came apart on purpose** (2026-09-21, 소유자). They used to be one
--- axis: anything this character could open went to `here` and the tallies held only what it could
--- not. A switch named once on the account-wide layer then read as "This character 1", which says
--- to anyone glancing at it that nothing else uses the switch.
---
--- Each name that is named anywhere gets an entry:
---
---   * `here`    actions on a layer this character can open. `{ action, layerID }`
---   * `exprs`   switches whose expression names it, on a layer this character can open.
---               `{ name, layerID }`
---   * `general` / `classes` / `characters`  where the name is written, and these three are
---               exclusive: one reference is counted in exactly one of them. The last two are
---               keyed by class file name and by GUID. Each is `{ actions, exprs }`, counted
---               apart because the tab shows them as two groups
---   * `pending` this character's pending actions, `{ action, layerID }`, and `pendingElsewhere`
---               the count of everyone else's. Kept out of every field above, for the reason
---               `CountSwitchReferences` gives; a name only pending actions hold still gets an
---               entry, so the tab does not file a switch they wait on as unused
---
--- **A switch naming itself is not a place.** That expression goes when the switch does, so it is
--- nothing to fix first.
function DebindPrivate.CollectSwitchUsage()
    local usage = {};

    local function entryFor(name)
        local entry = usage[name];
        if (not entry) then
            entry = {
                here = {},
                exprs = {},
                general = { actions = 0, exprs = 0 },
                classes = {},
                characters = {},
                pending = {},
                pendingElsewhere = 0,
            };
            usage[name] = entry;
        end
        return entry;
    end

    --- The one tally a reference lands in. `kind` is "general", "classes" or "characters", and
    --- the last two are keyed.
    local function bucketFor(entry, kind, key)
        if (kind == "general") then
            return entry.general;
        end
        local buckets = entry[kind];
        local bucket = buckets[key];
        if (not bucket) then
            bucket = { actions = 0, exprs = 0 };
            buckets[key] = bucket;
        end
        return bucket;
    end

    local named = {};
    local function addAction(action, layerID, kind, key)
        -- **One action is one place however many times it names the switch.** A condition and a
        -- macro body in the same action are one row to go and fix, and `ForEachSwitchInAction`
        -- reports the name once per place it is written.
        wipe(named);
        ForEachSwitchInAction(action, function(name)
            if (named[name]) then
                return;
            end
            named[name] = true;

            local entry = entryFor(name);
            if (layerID) then
                entry.here[#entry.here + 1] = { action = action, layerID = layerID };
            end
            local bucket = bucketFor(entry, kind, key);
            bucket.actions = bucket.actions + 1;
        end);
    end

    --- Each name a pending action calls, once per action. `fn(entry)`.
    local function forEachPendingName(action, fn)
        wipe(named);
        ForEachSwitchInAction(action, function(name)
            if (not named[name]) then
                named[name] = true;
                fn(entryFor(name));
            end
        end);
    end

    local function walkLayer(layerTbl, layerID, kind, key)
        for i = 1, #(layerTbl or {}) do
            local action = layerTbl[i];
            if (not action.arrivalID) then
                addAction(action, layerID, kind, key);
            elseif (layerID) then
                forEachPendingName(action, function(entry)
                    entry.pending[#entry.pending + 1] = { action = action, layerID = layerID };
                end);
            end
        end
    end

    local db = DebindPrivate.db.global;
    local charLayers = DebindPrivate.db.charLayers;
    local playerGUID = DebindPrivate.playerGUID;

    -- The walks below go to `MAX_STORED_SPEC` for the tallies. A spec past `MAX_SPEC` has no layer
    -- this character can open, so `LayerIDAt` answers nil for it and it is counted, not listed.
    local function walkCharacter(guid, classes)
        local mine = guid == playerGUID;
        for _, specTbl in pairs(classes) do
            for spec = 0, MAX_STORED_SPEC do
                walkLayer(specTbl[spec], mine and LayerIDAt(spec, true) or nil, "characters", guid);
            end
        end
    end

    -- **This character's layers may not be in the account table yet**, since they are attached
    -- only once they hold something (`AttachCharacterTables`). Left out, the layers on screen right now would
    -- be the ones missing from the list.
    local attached = false;
    for owner, classes in pairs(db.layers or {}) do
        if (owner == ACCOUNT_OWNER) then
            for classKey, specTbl in pairs(classes) do
                if (classKey == "GENERAL") then
                    walkLayer(specTbl[0], GENERAL_LAYER_ID, "general");
                else
                    -- **The layer ID is the only thing `mine` decides.** Which tally the rows land
                    -- in is the class either way: this character's own class layers are the
                    -- class's rows.
                    local mine = classKey == Constants.PLAYER_CLASS;
                    for spec = 0, MAX_STORED_SPEC do
                        walkLayer(specTbl[spec], mine and LayerIDAt(spec, false) or nil,
                            "classes", classKey);
                    end
                end
            end
        else
            attached = attached or classes == charLayers;
            walkCharacter(owner, classes);
        end
    end
    if (charLayers and not attached) then
        walkCharacter(playerGUID, charLayers);
    end

    ForEachPendingAction(db, function(action)
        forEachPendingName(action, function(entry)
            entry.pendingElsewhere = entry.pendingElsewhere + 1;
        end);
    end);

    local function addExpr(owner, expr, layerID, kind, key)
        if (luatype(expr) ~= "string") then
            return;
        end
        local _, args = DebindPrivate.ParseMacroText(expr);
        -- **One expression is one place, the same rule the actions go by.** A name that appears in
        -- two clauses of it (`[$burst,combat][$burst,stealth]`) is one arg apiece out of the
        -- parser, and one row to go and edit.
        wipe(named);
        for i = 1, (args and #args or 0) do
            local arg = args[i];
            if (arg.type == Constants.MACROTEXT_ARG_SWITCH and arg.name ~= owner
                    and not named[arg.name]) then
                named[arg.name] = true;

                local entry = entryFor(arg.name);
                if (layerID) then
                    entry.exprs[#entry.exprs + 1] = { name = owner, layerID = layerID };
                end
                local bucket = bucketFor(entry, kind, key);
                bucket.exprs = bucket.exprs + 1;
            end
        end
    end

    for owner, definition in pairs(DebindPrivate.Switches) do
        -- The root's expression is the definition's own, and the row it is edited on is the one
        -- every layer falls back to, which is `GENERAL` on screen.
        addExpr(owner, definition.expr, GENERAL_LAYER_ID, "general");
    end
    -- **The scopes are told apart by what holds the row, not by who can reach it.** This
    -- character reaches its class's rows too, and they are still the class's.
    ForEachOverrideCell(function(cell, cellOwner, class, spec)
        local kind, key, layerID;
        if (cellOwner == ACCOUNT_OWNER) then
            kind, key = "classes", class;
            layerID = class == Constants.PLAYER_CLASS and LayerIDAt(spec, false) or nil;
        else
            kind, key = "characters", cellOwner;
            layerID = (cellOwner == playerGUID and class == Constants.PLAYER_CLASS)
                and LayerIDAt(spec, true) or nil;
        end
        for owner, row in pairs(cell) do
            addExpr(owner, row.expr, layerID, kind, key);
        end
    end);

    return usage;
end

--- The three places in one action a switch name is rewritten: a condition key, an on/off/toggle
--- target, and a macro body (both its conditions and its `/click DebindSwitch` lines). A merge
--- (`MergeSwitch`) passes `merging`: where one place already names `newName`, the old term goes and
--- the one already there decides. Returns whether anything was written.
local function RenameSwitchInAction(action, oldName, newName, merging)
    local wrote = false;
    local conditions = action.conditions;
    if (conditions and conditions[oldName] ~= nil) then
        if (not (merging and conditions[newName] ~= nil)) then
            conditions[newName] = conditions[oldName];
        end
        conditions[oldName] = nil;
        wrote = true;
    end
    if (Constants.SETSWITCH_MODES[action.type] and action.value == oldName) then
        action.value = newName;
        wrote = true;
    end
    if (action.type == Constants.MACROTEXT and luatype(action.value) == "string") then
        local renamed = DebindPrivate.RenameSwitchInMacroText(action.value, oldName, newName, merging);
        wrote = wrote or renamed ~= action.value;
        action.value = renamed;
    end
    return wrote;
end

--- `RenameSwitchInAction` over every action that can name a switch: every stored layer, and every
--- character's pending actions, waiting or merged into this session's layers.
---
--- **What it rewrote in a loaded layer is sanitized** (`SanitizeWrittenActions`, which removes
--- through `FindLayerID` and so reaches loaded layers only). Elsewhere nothing runs after it, and
--- nothing has to: a rename moves a condition key, a value and names inside macro text, merges
--- included, so an action already sanitized (`SanitizeUnloadedLayers`, or that character's login)
--- stays sanitized, and one not yet sanitized waits for whichever of those comes first.
--- Loaded is asked of `EnumerateAllProfileLayers`, as in `PlaceArrivedActions`.
local function RenameSwitchEverywhere(db, oldName, newName, merging)
    local loaded = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            loaded[action] = true;
        end
    end

    local written = {};
    local function rename(action)
        if (RenameSwitchInAction(action, oldName, newName, merging) and loaded[action]) then
            written[#written + 1] = action;
        end
    end
    ForEachStoredAction(db, rename, DebindPrivate.db.charLayers);
    ForEachPendingAction(db, rename);
    DebindPrivate.SanitizeWrittenActions(written);
end

--- Renames a switch, **and rewrites every reference to it**. Answers `true`, or `false` and a
--- locale key saying why it refused.
---
--- **The rename is the five rewrites.** The definition moving is the easy part; a name is written
--- down in five other kinds of place, and one missed leaves a condition that never matches or a
--- macro clause that quietly stopped being a clause (`redesigning-custom-states.md` §3):
---
---   * a condition key, `action.conditions["$burst"]`
---   * an on/off/toggle action's target, `action.value`
---   * a macro body's `[$burst]` and `no$burst`
---   * a macro body's `/click DebindSwitch $burst-on`, which is that same target after
---     [Convert to macro text] opened the action out (`RenameSwitchInMacroText`). We write that
---     line ourselves, so the name being inside a string here is our doing rather than the user's
---   * **another switch's expression**, which is the one that gets forgotten. An expression is a
---     macro body too, and one switch computed from another is a shape this addon supports. There
---     is one per row that answers with an expression now, not one per switch
---
--- And a sixth that is not a reference but is keyed by the name all the same: the value each
--- character remembers. Left behind, a switch that remembers would come up off after a rename with
--- nothing anywhere saying the value had been dropped.
---
--- **Every character and every class, not the layers on screen** (`ForEachStoredAction`), **and
--- every pending action** (`ForEachPendingAction`). A pending action names this profile's switches
--- (`importing-switches-apart-from-actions.md` 2-2); left on the old name, it would be marked the
--- moment the switch it was waiting on moved, on a character that may not be logged in to see it.
---
--- The live table is re-keyed rather than rebuilt, because `BindDerivedTables` recomputes every
--- value from `resetValue`, and rebuilding here would reset a switch the user has on right now as a
--- side effect of renaming it.
function DebindPrivate.RenameSwitch(oldName, newName)
    local definition = DebindPrivate.Switches[oldName];
    if (not definition) then
        return false, "SWITCH_RENAME_ERROR_GONE";
    end
    -- **Shape first, then case, then whether it moved.** Asked in the other order, changing only
    -- the case of a name reads as a move to a free name and the six rewrites below all run for
    -- nothing. `CreateSwitch` says why the case is folded at all.
    if (not Constants.IsValidSwitchName(newName)) then
        return false, "SWITCH_NAME_ERROR_INVALID";
    end
    newName = strlower(newName);
    if (newName == oldName) then
        return true;
    end
    if (DebindPrivate.Switches[newName]) then
        return false, "SWITCH_NAME_ERROR_TAKEN";
    end

    RenameSwitchEverywhere(DebindPrivate.db.global, oldName, newName);

    -- **Every row, not only the root's.** A layer override carries an expression of its own, and
    -- one left behind is the quietest failure this function has: the switch computed from the old
    -- name bakes to `known:0` **on that one tab**, so it works everywhere the reader is likely to
    -- look and is false in the one place they set it up for.
    local function RenameInRow(row)
        if (luatype(row.expr) == "string") then
            row.expr = DebindPrivate.RenameSwitchInMacroText(row.expr, oldName, newName);
        end
    end
    for _, other in pairs(DebindPrivate.Switches) do
        RenameInRow(other);
    end
    -- **Every cell, the waiting ones included** (`UNKNOWN_CLASS`). The rows are filed by the
    -- switch's name, so a cell left out keeps a row under the old name, and the character it
    -- belongs to brings it back as a switch nothing defines once its class is known.
    ForEachOverrideCell(function(cell)
        for _, row in pairs(cell) do
            RenameInRow(row);
        end
        if (cell[oldName] ~= nil) then
            cell[newName] = cell[oldName];
            cell[oldName] = nil;
        end
    end);

    ForEachState(function(state)
        local remembered = state.switches;
        if (remembered and remembered[oldName] ~= nil) then
            remembered[newName] = remembered[oldName];
            remembered[oldName] = nil;
        end
    end);

    DebindPrivate.Switches[newName] = definition;
    DebindPrivate.Switches[oldName] = nil;
    MoveAppliedAnswer(oldName, newName);

    DebindPrivate.OnSwitchesChanged();
    return true;
end

--- Merges `loser` into `winner` and deletes `loser` (`resolving-switches-on-accept.md` 6-6, 6-7).
---
--- **Everything that called `loser` calls `winner`**, in the places `RenameSwitch` rewrites. Where
--- one place already names both -- one condition table, one bracket of a macro body -- the loser's
--- term goes and the winner's decides.
---
--- **The winner's rows stand as they are.** A layer only the loser had a row on is not filled from
--- it: whoever kept `winner` wants what it does now kept, and filling would change it on that layer
--- (owner). The loser's rows and remembered values go with it (`DeleteSwitch`).
---
--- Pending actions are rewritten too, every character's, for the reason `RenameSwitch` gives.
function DebindPrivate.MergeSwitch(loser, winner)
    if (loser == winner or not DebindPrivate.Switches[loser] or not DebindPrivate.Switches[winner]) then
        return false;
    end

    RenameSwitchEverywhere(DebindPrivate.db.global, loser, winner, true);

    -- **Not the winner's own rows.** One whose expression names the loser would come out naming
    -- itself; left as it is, it names a switch that is gone and is marked, as after a delete.
    local function MergeInRow(name, row)
        if (name ~= winner and luatype(row.expr) == "string") then
            row.expr = DebindPrivate.RenameSwitchInMacroText(row.expr, loser, winner, true);
        end
    end
    for name, other in pairs(DebindPrivate.Switches) do
        MergeInRow(name, other);
    end
    ForEachOverrideCell(function(cell)
        for name, row in pairs(cell) do
            MergeInRow(name, row);
        end
    end);

    return DebindPrivate.DeleteSwitch(loser);
end

--- Deletes a switch. **References to it are left where they are.**
---
--- That is the decision and not an omission: a reference to a switch nothing defines is marked, and
--- the mark is how the user finds the places they have to go and fix. Four of the five kinds are in
--- an action and are marked by `GetUndefinedSwitch`; the fifth is another switch's `expr`, which is
--- in no action at all and is marked on the Switches tab instead
--- (`GetUndefinedSwitchInExpr`, `SwitchesUI.lua`).
--- Rewriting them here would delete parts of actions the user never asked to lose, and doing it
--- silently would be worse than the mark (§9-3 of `redesigning-custom-states.md` turns the
--- same argument the other way round: a reference must not resurrect a definition either).
---
--- **The remembered values and every override row go**, because they are this switch's and
--- nothing else's. Leaving them would hand them to the next switch that happens to take the name,
--- the waiting cells (`UNKNOWN_CLASS`) included.
function DebindPrivate.DeleteSwitch(name)
    if (not DebindPrivate.Switches[name]) then
        return false;
    end

    DebindPrivate.Switches[name] = nil;
    ForEachOverrideCell(function(cell)
        cell[name] = nil;
    end);
    PruneSwitchCells();
    ForEachState(function(state)
        if (state.switches) then
            state.switches[name] = nil;
        end
    end);

    DebindPrivate.OnSwitchesChanged();
    return true;
end

--- The two tables under `frameBlacklist`, planted so nothing reading one has to ask whether it is
--- there. **Its own function because `InitDB` needs the shape before `BindDerivedTables` runs**:
--- the login snapshot is taken in front of the Clique attach and reads these.
---
--- **One cell for the blacklist, with a table under it per kind of name.** The Blizzard side is
--- keyed by frame type and the addon side by folder name, and nothing stops an addon folder from
--- being called `raid`: flattened into one table those two collide and a row goes wrong with
--- nothing said. `other` sits beside them rather than inside `addons` for the same reason - a name
--- reserved in there is a name an addon may have.
local function EnsureOptionsShape(options)
    local blacklist = options.frameBlacklist or {};
    blacklist.blizzard = blacklist.blizzard or {};
    blacklist.addons = blacklist.addons or {};
    options.frameBlacklist = blacklist;
end

--- The options whose answer this build reads once at login and never re-reads, so a change to one
--- means nothing until the client is reloaded. **Naming one here is the whole of declaring that.**
--- `InitDB` takes the snapshot off this list and `IsReloadRequired` compares against the same list,
--- so an option joining them needs no code of its own.
---
--- **`tools/check-reload-options.js` reads it too**, and goes red if a name here also turns up in a branch of
--- `ApplyOptions`. Both at once is a box that says it needs a reload and half applies without one,
--- which is what `blizzframes` was doing: ticking one needed the reload and unticking took effect
--- on the spot, under one tooltip that promised the same thing for both.
local RELOAD_REQUIRED_OPTIONS = {
    "frameBlacklist",
};

--- What those options held at login, and **what every gate that reads one reads.** The stored table
--- moves the moment a box is ticked and a frame already wired stays wired, so a gate on the live
--- value would leave half the screen on one answer and half on the other.
---
--- Empty until `InitDB` fills it, which is what the doors firing during the load see
--- (`ClickCastTable.lua` attaches at file scope) - and the reader could not have ticked a box in
--- that window anyway.
DebindPrivate.optionsAtLogin = {};

--- **Also taken again after the pre-rename import** (`Legacy.lua`), which swaps `options` out at
--- PLAYER_LOGIN. Without that the session runs on the snapshot of an empty table and every gate
--- reading it answers "ours" for frames the reader had taken out.
function DebindPrivate.TakeOptionsSnapshot(options)
    local snapshot = {};
    for _, name in ipairs(RELOAD_REQUIRED_OPTIONS) do
        local value = options[name];
        if (type(value) == "table") then
            value = CopyTable(value);
        end
        snapshot[name] = value;
    end
    DebindPrivate.optionsAtLogin = snapshot;
end

local function SameValue(a, b)
    if (a == b) then
        return true;
    end
    if (type(a) ~= "table" or type(b) ~= "table") then
        return false;
    end
    for key, value in pairs(a) do
        if (not SameValue(value, b[key])) then
            return false;
        end
    end
    for key in pairs(b) do
        if (a[key] == nil) then
            return false;
        end
    end
    return true;
end

--- Whether something read once at login has moved since. **Compared rather than flagged**, so
--- setting a box back the way it was answers no, and so does a Defaults press on a profile that was
--- already at the defaults.
function DebindPrivate.IsReloadRequired()
    local options = DebindPrivate.Options;
    for _, name in ipairs(RELOAD_REQUIRED_OPTIONS) do
        if (not SameValue(DebindPrivate.optionsAtLogin[name], options and options[name])) then
            return true;
        end
    end
    return false;
end
--- Fills in defaults for `options` / `switches` and **hands those tables to `DebindPrivate`**.
---
--- It is a separate function because what gets handed over is a **reference**. The pre-rename
--- import (`Legacy.lua`) replaces these tables wholesale during PLAYER_LOGIN, so without running
--- this again afterwards `DebindPrivate.Options` and `.Switches` would keep pointing at the
--- empty tables from before the import. For `switches` it is not only the reference: `value`
--- has to be recomputed from the answer in effect and `savedValue`, so copying the contents across
--- would not be enough - that calculation has to run again.
---
--- **`DebindPrivate.Switches` is `db.switches.account.GENERAL[0]`,** the root rows. Both are keyed
--- by name, so there is nothing left to join: a condition, a macro body and an on/off/toggle target
--- all name a switch by string, and the stored table answers under the same key
--- (`ResolveSwitchDefinition`). It used to be a second table built here, because storage filed a
--- definition by index and the index was a second identity a switch could not be renamed while it
--- had.
---
--- **The remembered value comes off this character, not off the definition.** The definition is
--- account-wide and a name raises an expectation of scope that a number never did, so "remember"
--- used to mean "remember what the character who logged out last left" (§5 of
--- `redesigning-custom-states.md`). Keyed by name because that is what everything asking
--- for a switch says, and because the five numbers stopped being the whole list.
---
--- **Nothing is created.** A row is a switch somebody made; five empty ones were being planted on
--- every load, which put a row under a name the user never touched and would have filled §6-B's
--- list with blanks for people who have never used the feature
--- (`redesigning-custom-states.md` §9-3). A definition is made by a reader naming one
--- (`CreateSwitch`), and `MigrateSwitches` cleared out the untouched ones once.
function DebindPrivate.BindDerivedTables()
    local db = DebindPrivate.db.global;

    db.options = db.options or {};
    EnsureOptionsShape(db.options);
    DebindPrivate.Options = db.options;

    db.switches = db.switches or {};
    local general = SpecTableIn(SpecTableIn(db.switches, ACCOUNT_OWNER), "GENERAL");
    general[0] = general[0] or {};
    DebindPrivate.Switches = general[0];

    -- **Forgotten here, applied by the next rebuild** (`CollectBindingContext`). Which answer a
    -- switch gives depends on the specialization (section 4-6 of `redesigning-custom-states.md`),
    -- and at the load it is not final yet (`what-the-game-has-ready-at-login.md`). Every path here
    -- is followed by one: the login's, or none at all for a profile `StandDown` handed out, which
    -- holds no switch.
    ForgetAppliedAnswers();
end

--- A person changed a switch, **and what the character remembers of it moves with it** -- where
--- there is a person behind the value at all, which the body below is where that is decided.
---
--- Those two are one write and were two. A value written without the memory beside it survives
--- until the next load and then quietly goes back. The restricted side's report comes through here
--- (`SwitchesChangedCallback`); the Switches tab's toggle is the second caller, and it is what
--- turned a rule into a function. Written out twice, the tab's toggle would have looked like it
--- worked and lost the switch on the next reload.
---
--- **The memory is never cleared** (§4-9). It used to be wiped whenever the switch had a reset
--- value, on the grounds that a forced switch has nothing to remember. With overrides that reading
--- turns into "leaving the specialization that forced it throws away what it was before", and the
--- value the reader gets back is whatever the force happened to be. So `savedValue` follows the
--- last real value and the answer in effect decides only whether to apply its own
--- (`ApplySwitchResets`) - one branch fewer, and no observable difference where nothing overrides.
---
--- **A value the switch already holds is a reset coming back, not news.** Applying a reset
--- writes the value here and hands it to the restricted side, which reports it straight back
--- (`OnSwitchChanged`); taking that report as a memory is exactly the throwing-away above, from the
--- other direction. Everything a person does arrives as a change, so equality is what tells the two
--- apart.
---
--- **What the caller still owns is the rebuild.** Nothing in this file asks for one; the value only
--- reaches a key through `UpdateBindings`, and both callers have their own moment for it.
--- **Bumped only where a value really moved**, which the early return above already decides.
--- The Switches tab watches this instead of an event: a switch flipping stopped being one on
--- 2026-08-22 (`Public.lua`), and a counter is what is left to notice it by. Reading it is one
--- comparison, so the tab can ask every frame and redraw only when the answer moves.
---
--- **Two functions raise it and this is only one of them.** A reset writes the field without
--- coming through here (`ApplySwitchResets`), and it moves values the tab has to redraw, so it
--- raises the counter itself. What decides is the same question in both: did the value move.
DebindPrivate.switchValueSerial = 0;

function DebindPrivate.SetSwitchValue(name, value)
    if (not DebindPrivate.Switches[name] or _switchValues[name] == value) then
        return;
    end

    _switchValues[name] = value;
    -- **What is remembered is what somebody set by hand.** A computed switch's value is worked out
    -- from its expression at the press, and written here it becomes the value "as you left it"
    -- hands back on a specialization that never computed anything, and the value a login restores.
    -- One specialization's expression would be quietly rewriting another's memory.
    if (DebindPrivate.ResolveSwitchAnswer(name) == Constants.SWITCH_MODES.MANUAL) then
        DebindPrivate.db.charState.switches[name] = value;
    end
    DebindPrivate.switchValueSerial = DebindPrivate.switchValueSerial + 1;
end

--- The set of switches changed: one was made, renamed or deleted.
---
--- **Only the set.** A switch's value flipping stopped being an event on 2026-08-22 and the
--- Switches tab polls for it now (`SwitchesUI.lua`); this is for the list itself changing, which is
--- rare enough to stay pushed. Two things read that list: the picker's catalog, which
--- offers one on/off/toggle action per switch, and the Switches tab.
---
--- The bus is `Debind.lua`'s and the headless runner does not load that file (`tests/run.lua`), so
--- it is asked for rather than assumed. Everything that calls this is reachable from a spec.
function DebindPrivate.OnSwitchesChanged()
    -- **The catalog is not rebuilt here any more.** It listed three rows per switch, so making or
    -- deleting one moved what the picker offered; 3c collapsed that to one row that names no
    -- switch (`BuildSpecialActions`), and the index now holds nothing this set can change.
    if (DebindPrivate.callbacks) then
        DebindPrivate.callbacks:Fire("OnSwitchesChanged");
    end
end

--- What only the window reads, kept in `DebindUIVars`: window positions, the sort, the picker's
--- filters and the tips somebody closed. It is its own global so that the window can one day leave
--- for an addon of its own and take it along (`reshaping-stored-layers.md` §1).
---
--- **Not raised by the ladder.** When its shape changes, `UI_VARS_VERSION` goes up and everything
--- but `tipsSeen` and `userSpells` is dropped: what is lost is a position and a filter, while a
--- closed tip coming back or a spell the reader typed in going missing is a loss they would notice.
--- **A newer version is dropped the same way**, since this build cannot read that shape and a
--- downgrade costs the same position and filter.
local function PrepareUIVars(vars)
    if (type(vars) ~= "table") then
        vars = {};
    end
    if (vars.version ~= Constants.UI_VARS_VERSION) then
        local tipsSeen = type(vars.tipsSeen) == "table" and vars.tipsSeen or nil;
        local userSpells = type(vars.userSpells) == "table" and vars.userSpells or nil;
        wipe(vars);
        vars.tipsSeen = tipsSeen;
        vars.userSpells = userSpells;
        vars.version = Constants.UI_VARS_VERSION;
    end
    return vars;
end

--- The stored profile cannot be read by this build. **Stand down without touching one thing in
--- it.** Two ways to get here: it was written by a newer build (`profileIsNewer`), or raising it
--- failed (`migrationFailed`).
---
--- There is nothing to handle. `dbver` having gone up means the format changed, and the only code
--- that knows what changed and how is the newer code; what an older build can do is not interpret
--- but step aside. A ladder that failed is a bug in this build, and the fix is the next one, which
--- has to find the profile as it was. Leave it alone and the file survives: WoW writes the global
--- back out at logout exactly as it came in, so as long as nobody edits that table it goes out
--- untouched.
---
--- **The empty profile handed out here is a detached table, not `_G.DebindVars`.** That is the
--- whole mechanism. The rest of the addon goes on reading `DebindPrivate.db` and `LayerArray` as
--- always, but what those end at is the table built here rather than the one that gets saved, so
--- a write nobody expected still cannot reach disk.
---
--- `guarding-against-a-downgrade.md`.
local function StandDown()
    DebindPrivate.playerGUID = UnitGUID("player");
    DebindPrivate.db = {
        global = { layers = {}, characters = {}, states = {}, migrated = {} },
        char = {},
        charState = { switches = {} },
        charLayers = {},
    };
    DebindPrivate.UIVars = {};
    DebindPrivate.BindDerivedTables();
    DebindPrivate.LoadProfile();
end

--- Whether the reader chose to keep this profile as it is after this same build failed to raise it
--- (`HoldFailedMigration`). Then the ladder is not run again: it would fail the same way, and the
--- dialog the failure raises was already answered.
---
--- **Keyed on the version and the stored `dbver`**, so a different build (the fix, or the last one
--- that worked) tries again with nothing for the reader to undo. A development build never holds:
--- its version label does not move between edits, and a fix would stay held.
local function IsMigrationHeld(dbver)
    local hold = _G.DebindMigrationVars;
    return not Constants.DEBUG and type(hold) == "table"
        and hold.version == DebindPrivate.GetVersionLabel() and hold.dbver == dbver;
end

--- The failure dialog's [Keep]. What it records lives outside `DebindVars`, which stays exactly
--- as it was (`StandDown`).
function DebindPrivate.HoldFailedMigration()
    _G.DebindMigrationVars = { version = DebindPrivate.GetVersionLabel(), dbver = _G.DebindVars.dbver };
    DebindPrivate.migrationHeld = true;
end

--- Wipes everything this account saved and reloads. The answer to a profile this build cannot
--- read, whether it is newer (`HandleNewerProfileReset`) or failed to raise (the failure dialog).
---
--- **`legacyNeeded = false` is not decoration, it is the difference between a reset and a fresh
--- install.** An empty table is exactly what a first-ever login starts from, so without this the
--- next login finds `legacyNeeded` unset, reads the pre-rename `DebounceVars` still on disk and
--- imports the whole thing (`Legacy.lua`). Somebody who has just been told this cannot be undone
--- would come back to a screen full of bindings and no way to tell where they came from.
---
--- Same value and same meaning as answering "I don't need them" in the window's overlay
--- (`DeclineLegacyMigration`), and account wide for the same reason: the shared layers are.
---
--- Replacing `_G.DebindVars` at runtime is safe *here*, where it is not safe in general: nothing is
--- holding that table. `DebindPrivate.db` and `LayerArray` are looking at the detached table
--- `StandDown` built, and `PLAYER_LOGOUT` was never even registered (`Events.lua`).
function DebindPrivate.WipeStoredProfile()
    _G.DebindVars = { legacyNeeded = false };
    _G.DebindMigrationVars = nil;
    ReloadUI();
end

function DebindPrivate.InitDB()
    local db = _G.DebindVars;
    local profileIsNew = (db == nil);
    if (not db) then
        db = {};
        _G.DebindVars = db;
    end

    -- **"already current" and "came from the future" are different answers.** `MigrateDB` ties them
    -- to one `return`, which is right for it, since either way there is no migration to run. That
    -- is not the same as being safe to walk past. Everything below here edits the stored table: the
    -- `CleanUpDB` at the tail strips every action field missing from this build's `KEYS_TO_SAVE`
    -- and detaches a character entry whose content it does not recognise, and `db.dbver` stays high
    -- afterwards so nothing will ever migrate it back.
    DebindPrivate.profileIsNewer = (db.dbver ~= nil and db.dbver > Constants.DB_VERSION);
    DebindPrivate.migrationFailed = false;
    DebindPrivate.migrationHeld = false;
    if (DebindPrivate.profileIsNewer) then
        StandDown();
        return;
    end

    -- **An old profile is raised on a copy**, and the stored one is swapped for it only once the
    -- whole ladder has run (`TryMigrateDB`). `DebindUIVars` goes along because a step writes there.
    local uiVars = _G.DebindUIVars;
    local raising = (db.dbver ~= nil and db.dbver < Constants.DB_VERSION);
    if (raising and IsMigrationHeld(db.dbver)) then
        DebindPrivate.migrationFailed = true;
        DebindPrivate.migrationHeld = true;
        StandDown();
        return;
    end
    if (raising) then
        db = CopyTable(db);
        uiVars = type(uiVars) == "table" and CopyTable(uiVars) or nil;
    end

    db.dbver = db.dbver or Constants.DB_VERSION;

    --- The changelog number this account has read. `Constants.CHANGELOG_VERSION` above it opens
    --- the page at login (`showing-the-changelog-on-login.md`).
    ---
    --- **A profile made right now starts at the current number; one that was already on disk
    --- starts at zero.** Whoever just installed the addon has met none of what that page lists,
    --- and everyone whose profile predates this field lived through all of it.
    if (db.changelogSeen == nil) then
        if (profileIsNew) then
            db.changelogSeen = Constants.CHANGELOG_VERSION;
        else
            db.changelogSeen = 0;
        end
    end

    db.layers = db.layers or {};
    db.characters = db.characters or {};
    -- Which characters have already had the pre-rename SavedVariables pulled across. `Legacy.lua`.
    db.migrated = db.migrated or {};

    local guid = UnitGUID("player");
    uiVars = PrepareUIVars(uiVars);
    if (raising) then
        if (not DebindPrivate.TryMigrateDB(db, uiVars)) then
            DebindPrivate.migrationFailed = true;
            StandDown();
            return;
        end
        _G.DebindVars = db;
        _G.DebindMigrationVars = nil;
    end
    _G.DebindUIVars = uiVars;
    DebindPrivate.UIVars = uiVars;

    -- **Lazy creation.** Where there is no entry, state or layers we hand out a **detached** table
    -- rather than putting one in `characters`, `states` or `layers`. Attaching them is
    -- `AttachCharacterTables`'s job, at the end of this function and at logout: state and layers
    -- once there is something in them, the entry always. So until that attach, `characters[guid]`
    -- being nil is what says this GUID is new here.
    --
    -- **After the migration**, which is what moves the state out of the entry and the layers into
    -- `layers`.
    db.states = db.states or {};
    local charState = db.states[guid] or {};
    charState.switches = charState.switches or {};

    DebindPrivate.playerGUID = guid;
    DebindPrivate.db = {
        global = db,
        char = db.characters[guid] or {},
        charState = charState,
        charLayers = db.layers[guid] or {},
    };

    -- Ahead of `BindDerivedTables`, whose resets have to read the healed rows.
    db.switches = db.switches or {};
    HealSwitchCells(guid);

    --- **Before the Clique header is attached below**, because attaching sweeps what Clique's
    --- header already holds into `RegisterFrame`, and that gate reads the snapshot: with it still
    --- empty every pack answered "ours" and a box the reader had ticked was wired for the session
    --- (code review, 2026-09-08).
    ---
    --- **Shaped here rather than waiting for `BindDerivedTables`**, which runs below for the same
    --- reason: the snapshot is read as a shape and not asked whether it has one.
    db.options = db.options or {};
    EnsureOptionsShape(db.options);
    DebindPrivate.TakeOptionsSnapshot(db.options);

    if (DebindPrivate.CliqueDetected) then
        --- **The header door, which is Clique's while Clique is there.** Ours hands out a name from
        --- `clickcast_register` and cannot be reached at all when another addon holds
        --- `ClickCastHeader`; Clique publishes the same registrations on its own header and this
        --- reads them from there (`ClickCastTable.lua`).
        ---
        --- **The table door in the same breath.** The header attach below sweeps what Clique
        --- already holds, and the table attach reaches the proxy Clique put under the name.
        DebindPrivate.AttachClickCastFrames();
        DebindPrivate.AttachCliqueHeader();
    end

    DebindPrivate.BindDerivedTables();
    DebindPrivate.LoadProfile();
    MergePendingActions();
    DebindPrivate.CleanUpDB()
end

--- Whether a known pack's frames are ours to take. Read off the login snapshot, and answered true
--- before `InitDB` has taken one. Only `false` is ever stored; a pack absent from the table is ours.
function DebindPrivate.TakesPackFrames(addon)
    local blacklist = DebindPrivate.optionsAtLogin.frameBlacklist;
    return blacklist == nil or blacklist.addons[addon] ~= false;
end

--- Whether the frames of an addon we know no name for are ours to take. **One cell beside the two
--- tables and not a row inside `addons`**, because a name reserved there is a name some addon's
--- folder may have.
function DebindPrivate.TakesOtherAddonFrames()
    local blacklist = DebindPrivate.optionsAtLogin.frameBlacklist;
    return blacklist == nil or blacklist.other ~= false;
end

--- Says out loud that the addon stood down. Once at login (`Events.lua`), and again every time
--- somebody tries to open the window (`Public.lua`).
---
--- **Chat, not a dialog.** A line at login can scroll past, but the first thing anyone does when an
--- addon looks broken is type its slash command, and that command still answers with no events
--- registered at all. The way back opens again whenever they ask, so no one line is the last
--- chance. There is nothing here to answer either: no choice, no deadline, and the thing to do is
--- outside the game.
---
--- **One line.** It was three, one per thing the design listed as needing to be said, which
--- mistook a list of what to say for a count of how many times to say it. Three entries in the
--- frame carrying loot and quest text is three prefixes and three timestamps for one piece of
--- news, and the sentence order inside one entry does the same work for free.
function DebindPrivate.ReportNewerProfile()
    DebindPrivate.DisplayMessage(L["NEWER_PROFILE_MESSAGE"], ERROR_COLOR:GetRGBA());
end

--- `/deb reset`, in two steps. Returns whether this call handled the command.
---
--- **It is typed, not pressed, so there is no such thing as a slip.** One mistaken click presses a
--- popup button; this has to be meant twice. The token to type is printed directly above the line
--- it is typed on, so there is nothing to count and nothing to remember, and it does not depend on
--- the login message still being on screen.
---
--- **No token with a repeated letter in it** (`reallllllly` and its kind). The default client
--- cannot copy text out of the chat frame, so the user reads it off the screen and types it again,
--- and miscounting the letters makes nothing happen at all, which reads as one more thing broken.
--- What a door has to count is the mistaken attempt, not the deliberate one.
---
--- **The token is not translated.** Typing Hangul into a Korean client would be strange, and every
--- command this addon has is already English (`/debind`, `/deb`, `/debounce`).
---
--- **This is the one path allowed to change the stored table while stood down.** What it deletes is
--- the newer profile, and it is parked nowhere, so saying it cannot be undone is simply true. Not
--- parking it is what the user chose by typing this.
function DebindPrivate.HandleNewerProfileReset(chunks)
    if (not DebindPrivate.profileIsNewer or chunks[1] ~= "reset") then
        return false;
    end

    if (chunks[2] == "confirm") then
        DebindPrivate.WipeStoredProfile();
        return true;
    end

    DebindPrivate.DisplayMessage(L["NEWER_PROFILE_RESET_PROMPT"], ERROR_COLOR:GetRGBA());
    return true;
end

function DebindPrivate.GetProfileLayer(layerID)
    return LayerArray[layerID];
end

--- Attaches or detaches this character's state and layers, and attaches its entry. `InitDB` does
--- not create any of them up front, so this is where anything actually enters `characters`,
--- `states` or `layers`. State and layers are decided again on every logout, which is how they
--- disappear for someone who just deleted their last character-specific binding.
local function AttachCharacterTables()
    local db = DebindPrivate.db.global;
    local guid = DebindPrivate.playerGUID;
    if (db and guid) then
        local hasLayers = HasLayerContent(DebindPrivate.db.charLayers);
        db.layers[guid] = hasLayers and DebindPrivate.db.charLayers or nil;
        PruneSwitchCells();
        local hasState = HasStateContent(DebindPrivate.db.charState);
        db.states[guid] = hasState and DebindPrivate.db.charState or nil;
        -- **The entry stays whether or not anything under this GUID does.** An entry is how a
        -- later login tells a GUID it has seen from one it has not, and a character moved to
        -- another realm, as hardcore does with every death, arrives under a new GUID.
        db.characters[guid] = DebindPrivate.db.char;
    end
end

--- **No empty `conditions` is kept.** The table being there is the gate in more than one place
--- (`IsConditionalBinding`), so an empty one makes an action with no condition read as conditional.
local function PruneConditions(action)
    if (luatype(action.conditions) == "table" and next(action.conditions) == nil) then
        action.conditions = nil;
    end
end
DebindPrivate.PruneConditions = PruneConditions;

--- **No empty `casting` is kept.** It is a gate nowhere, but it would sit in SavedVariables and in
--- every exported string for good.
local function PruneCasting(action)
    if (luatype(action.casting) == "table" and next(action.casting) == nil) then
        action.casting = nil;
    end
end
DebindPrivate.PruneCasting = PruneCasting;

--- Drops what only some types read from an action of any other type. Left, such a field rides every
--- export, so it goes when the type changes rather than at the next logout.
---
--- **Each field is kept wherever its type holds it**, so a type that holds the field keeps the
--- reader's answer across a change: a dispel replaced by a resurrection keeps `skipWhenUnusable`.
--- `resolvedSpellID` asks the value as well, since only a name is resolved. **One value is moved
--- rather than dropped**: a `known` of `true` on a spec-resolved type becomes `skipWhenUnusable`.
local function DropFieldsTheTypeCannotHold(action)
    local specResolved = Constants.SPEC_RESOLVED_TYPES[action.type];
    local conditions = action.conditions;
    if (luatype(conditions) == "table") then
        -- **Known Spell is offered on a spell alone** (`ActionMenuNodes.lua`), so on any type but a
        -- spell and the spec-resolved ones a `known` could not have been set and cannot be cleared
        -- on screen (`making-known-a-spell-name.md`). The binding drops it (`FillBinding`), and the
        -- tooltip would still draw it.
        --
        -- **On a spec-resolved type `true` moves to `skipWhenUnusable`**, which took its row there
        -- and reads the same (`FillBinding`). Left, that row would say Off over an action that hands
        -- the key on.
        if (conditions.known ~= nil and action.type ~= Constants.SPELL and not specResolved) then
            conditions.known = nil;
        elseif (conditions.known == true and specResolved) then
            conditions.known = nil;
            action.skipWhenUnusable = true;
        end
        PruneConditions(action);
    end
    if (not specResolved) then
        action.skipWhenUnusable = nil;
    end
    if (action.type ~= Constants.RESURRECT) then
        action.noTargetMassRez = nil;
        action.battleRezOutOfCombat = nil;
    end
    if (action.type ~= Constants.SPELL) then
        action.pinnedSpell = nil;
    end
    if (action.type ~= Constants.SPELL or luatype(action.value) ~= "string"
            or luatype(action.resolvedSpellID) ~= "number") then
        action.resolvedSpellID = nil;
    end
    -- Gone once [Replace] gives the row a type that runs.
    if (action.type ~= Constants.INVALID) then
        action.formerly = nil;
    end
end
DebindPrivate.DropFieldsTheTypeCannotHold = DropFieldsTheTypeCannotHold;

--- Every loaded layer through `SanitizeLayerActions`, the pending actions merged into them included
--- (`MergePendingActions`): those are drawn too. **The rest of the account's cells wait for
--- `SanitizeUnloadedLayers`**, so a login that never opens the Storage tab pays nothing for them.
--- The live row is drawn, and so built, as soon as that tab is.
function DebindPrivate.SanitizeLoadedLayers()
    for _, layer in pairs(LayerArray) do
        DebindPrivate.SanitizeLayerActions(layer.actions);

        for _, action in layer:Enumerate() do
            -- An action loaded from disk never went through `Insert`, so it is armed here. This is
            -- after the migration, so it does not trip while conditions still sit at the top.
            ArmAction(action);
        end
    end
end

--- Every stored list no loaded layer holds through `SanitizeLayerActions`, **in place**: other
--- characters' cells, other classes' account cells, and this character's cells for a spec this
--- client does not load. The Storage tab's live row draws them (`BuildLiveView`), and nothing may
--- be drawn that a load has not made safe to read.
---
--- **In place rather than on a copy** (owner, 2026-10-13, `showing-live-bindings-in-storage.md`
--- 0절). A login that loads the cell does exactly this, and `SanitizeAction` reads nothing of the
--- client, so whoever runs it gets the same answer. Two of the three kinds no login ever loads: the
--- account cells of a class nobody plays, and this character's cells past `NUM_SPECS`. Those are
--- cleaned here and nowhere else. What it costs: a build whose sanitize is wrong reaches every
--- character the first time the Storage tab is opened, not only the ones logged in on it.
---
--- **A cell that is no table is passed over**, as `BuildAccountPayload` passes over it: only a hand
--- makes one, and raising here would leave the whole account unviewable over one alt's cell.
---
--- Loaded is asked of `EnumerateAllProfileLayers`, as in `PlaceArrivedActions`.
function DebindPrivate.SanitizeUnloadedLayers()
    local loaded = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        loaded[layer.actions] = true;
    end
    DebindPrivate.ForEachAccountLayer(function(list)
        if (luatype(list) == "table" and not loaded[list]) then
            DebindPrivate.SanitizeLayerActions(list);
        end
    end);
end

function DebindPrivate.CleanUpDB()
    DebindPrivate.SanitizeLoadedLayers();
    AttachCharacterTables();
end

--- What a writer has just written, through `SanitizeAction`; one it says to remove leaves its layer.
--- **The net under the writers, not their shape**: each keeps the stored shape itself, so on what
--- they write this changes nothing (`sanitizing-actions-with-one-function.md` §2-2).
---
--- **Renumbering stays with the writer.** Only the writer knows the group an action just left.
function DebindPrivate.SanitizeWrittenActions(actions)
    for i = 1, #actions do
        local action = actions[i];
        if (not DebindPrivate.SanitizeAction(action)) then
            local _, layer = DebindPrivate.FindLayerID(action);
            if (layer) then
                layer:Remove(action);
            end
        end
    end
end

--- **The one way a writer in the window finishes**: what it wrote is sanitized and the bindings
--- are built again, once for the whole set.
function DebindPrivate.ActionsChanged(actions)
    DebindPrivate.SanitizeWrittenActions(actions);
    DebindPrivate.UpdateBindings(Constants.REBUILD.ACTIONS);
end

--- Drops empty lists and the tables left holding nothing from one `pendingActions[guid]` share.
local function PruneShare(share)
    local function pruneSpecs(specTbl)
        for spec, list in pairs(specTbl) do
            if (#list == 0) then
                specTbl[spec] = nil;
            end
        end
        return next(specTbl) == nil;
    end

    local classes = share[ACCOUNT_OWNER];
    if (classes) then
        for class, specTbl in pairs(classes) do
            if (pruneSpecs(specTbl)) then
                classes[class] = nil;
            end
        end
        if (next(classes) == nil) then
            share[ACCOUNT_OWNER] = nil;
        end
    end
    if (share.character and pruneSpecs(share.character)) then
        share.character = nil;
    end
end

--- Takes this character's pending actions out of its layers and into `pendingActions[guid]`. The
--- logout half of `MergePendingActions`.
---
--- **After `SanitizeLoadedLayers`**, so what goes into the share is sanitized like the layers. And
--- **never from inside `CleanUpDB`**, which the load runs too: there it would take the actions just
--- merged back out of the layers for the whole session.
---
--- The layers end up without the badged actions, which is the shape saved to disk; nothing runs
--- after logout to read them.
function DebindPrivate.StowPendingActions()
    local db = DebindPrivate.db.global;
    local guid = DebindPrivate.playerGUID;
    if (not (db and guid)) then
        return;
    end

    db.pendingActions = db.pendingActions or {};
    local share = db.pendingActions[guid] or {};
    for layerID, layer in pairs(LayerArray) do
        local actions, kept = layer.actions, 0;
        local count = #actions;
        local pending;
        for i = 1, count do
            local action = actions[i];
            if (action.arrivalID) then
                pending = pending or {};
                pending[#pending + 1] = action;
            else
                kept = kept + 1;
                actions[kept] = action;
            end
        end
        for i = kept + 1, count do
            actions[i] = nil;
        end
        if (pending) then
            local specTbl, spec = PendingSpecTable(share, layerID);
            local list = specTbl[spec] or {};
            specTbl[spec] = list;
            for i = 1, #pending do
                list[#list + 1] = pending[i];
            end
        end
    end

    PruneShare(share);
    db.pendingActions[guid] = next(share) and share or nil;
    if (next(db.pendingActions) == nil) then
        db.pendingActions = nil;
    end
end

--- What a logout does to the profile before the client writes it: sanitize, stow, attach.
---
--- **Each step runs whatever the one before it did**, and a raise is reported and passed over.
--- Unstowed, this character's pending actions are saved inside the shared layers, where every
--- character meets them. Unattached, whatever this character made this session is never written,
--- since a character's tables enter the file only here (lazy creation).
---
--- **The attach is last**, because a character layer that held only pending actions is empty once
--- they are stowed.
function DebindPrivate.SettleForLogout()
    for _, step in ipairs({ "SanitizeLoadedLayers", "StowPendingActions" }) do
        local ok, err = pcall(DebindPrivate[step]);
        if (not ok) then
            geterrorhandler()(err);
        end
    end
    AttachCharacterTables();
end

function DebindPrivate.GetLayerID(spec, isCharacterSpecific)
    if (isCharacterSpecific) then
        if (not spec or spec == 0) then
            return 7
        else
            assert(spec > 0 and spec <= NUM_SPECS);
            return 7 + spec;
        end
    else
        if (not spec) then
            return 1;
        elseif (spec == 0) then
            return 2;
        else
            assert(spec > 0 and spec <= NUM_SPECS);
            return 2 + spec;
        end
    end
end

--- The world of which specialization to walk can be chosen. Given `spec`, it hands back **the layers
--- active in that specialization** - the firing order is pure calculation, so it answers whether
--- or not the character is in that specialization now. Left out, it is the current one.
---
--- The side that builds the real bindings (`BuildKeyMap` in `Debind.lua`) **must leave it out**.
--- Another specialization there puts bindings on the keys that the character is not using.
--- **Having no specialization is normal, and its answer is not nil.** `GetSpecialization()` hands a
--- character that has not picked one **an out of range index** (5 for a four-specialization
--- class). `spec <= NUM_SPECS` below filters it out - the two specialization layers drop and the
--- rest come out as they are, which is the right world.
---
--- `or 0` is insurance only: the API documents this as never nil, and no login has shown one
--- (`what-the-game-has-ready-at-login.md`). This is also reached on **the path that reads the
--- XML** (`DebindResultPanelMixin:OnLoad`), where a nil would raise before the window ever opened.
function DebindPrivate.EnumerateProfileLayers(spec)
    if (spec == nil) then
        spec = C_SpecializationInfo.GetSpecialization() or 0;
    end
    local indexArray = {};

    if (spec > 0 and spec <= NUM_SPECS) then
        tinsert(indexArray, DebindPrivate.GetLayerID(spec, true));
    end

    tinsert(indexArray, DebindPrivate.GetLayerID(0, true));

    if (spec > 0 and spec <= NUM_SPECS) then
        tinsert(indexArray, DebindPrivate.GetLayerID(spec, false));
    end

    tinsert(indexArray, DebindPrivate.GetLayerID(0, false));
    tinsert(indexArray, DebindPrivate.GetLayerID(nil, false));

    --- **없는 레이어는 건너뛴다.** `LoadProfile`이 열한 개를 한꺼번에 만들므로 평소에는
    --- 하나도 안 빠지지만, 그 전에 물어보는 길이 있다 - UI 프레임의 `OnLoad`는 XML을
    --- 읽을 때 도는데 그건 `InitDB`보다 앞이다. 그때 `GetProfileLayer`는 그냥 테이블
    --- 조회라 nil을 주고, 부르는 쪽은 전부 `layer:Enumerate()`부터 한다.
    ---
    --- 세는 자리를 여기 하나로 둔다. 부르는 쪽마다 nil을 걸러내게 하면 새로 부르는 곳이
    --- 생길 때마다 같은 줄을 다시 써야 하고, 빠뜨려도 그 화면을 열기 전까지 조용하다.
    local function Enumerator(tbl, index)
        while (index < #tbl) do
            index = index + 1;
            local layer = DebindPrivate.GetProfileLayer(tbl[index]);
            if (layer) then
                return index, layer;
            end
        end
    end

    return Enumerator, indexArray, 0;
end

--- A layer's scope rank, the `layerRank` the comparator is handed (below, and `Ordering.lua`).
function DebindPrivate.GetLayerScopeRank(layerID)
    local layerInfo = LAYER_INFOS[layerID];
    local layerSpec = layerInfo.spec or 0;
    if (layerInfo.isCharacterSpecific) then
        return layerSpec > 0 and 1 or 2;
    elseif (layerInfo.key == "GENERAL") then
        return 5;
    end
    return layerSpec > 0 and 3 or 4;
end

--- 열한 레이어 **전부**를, 스코프 순위와 특성 번호를 달아서.
---
--- `EnumerateProfileLayers`는 "지금 이 특성에서 도는 것"을 답한다. 오버뷰는 오프스펙 액션까지
--- 그리므로 그 물음으로는 모자란다 - 이쪽은 저장에 있는 것을 전부 낸다.
---
--- `(순회 번호, layer, scopeRank, specRank)`를 돌려준다.
---   scopeRank - 캐릭터/특성 1, 캐릭터/공용 2, 직업/특성 3, 직업/공용 4, 일반 5.
---               **특성 번호는 안 본다.** 오프스펙 액션은 자기 스코프에서 활성 액션과 같은
---               밴드에 들어가고, 그 안의 자리는 specRank가 정한다(`Ordering.lua`).
---   specRank  - 활성 특성과 특성 없는 레이어가 0, 나머지는 그 레이어의 특성 번호.
---
--- **비교자에게 건네는 layerRank가 이 scopeRank다.** `EnumerateProfileLayers`의 순회 번호와
--- 값은 다르지만 활성 레이어끼리의 차례는 같으므로, 실제로 발동하는 것들의 순서는 안 바뀐다.
function DebindPrivate.EnumerateAllProfileLayers(spec)
    if (spec == nil) then
        spec = C_SpecializationInfo.GetSpecialization() or 0;
    end

    local function Enumerator(_, index)
        while (index < #LAYER_INFOS) do
            index = index + 1;
            local layer = DebindPrivate.GetProfileLayer(index);
            if (layer) then
                local layerSpec = LAYER_INFOS[index].spec or 0;
                return index, layer, DebindPrivate.GetLayerScopeRank(index),
                    layerSpec ~= spec and layerSpec or 0;
            end
        end
    end

    return Enumerator, nil, 0;
end

-- Defined below, between the two collectors that share it. Forward-declared so both can be read
-- top to bottom without the record's shape sitting in front of either of them.
local MakeRow;

--- The actions on the given key, gathered straight from the live layers and sorted into the order
--- they fire in.
---
--- Why the layers are walked again rather than the key map read: the key map leaves out the
--- actions with an issue whose outcome is OMIT (`Debind.lua`'s `BuildKeyMap`), and in the order UI
--- **those are exactly** what has to be shown.
---
--- Given `spec`, the order **as it would be in that specialization**. It can answer while another
--- specialization's tab is on screen because the five things that decide the order (importance,
--- hover, conditions, layer, place) are all stored values and do not move with what is being done.
---
--- Each record returned is a new table the caller owns. Nothing is written to the action table, nor
--- to the one `GetBindingInfoForAction` hands out (its fields are `BuildKeyMap`'s).
---
--- **One group needs `arrivalID` to match as well.** An arrival carries the sender's real key, so it
--- sits on the same key as the reader's own, but the two have two headings and orders of their own.
--- Gathered by key alone, the quarantined ones would stand in the reader's firing order, and what
--- numbers that order would save them. Not passed, it is nil: the reader's own.
function DebindPrivate.CollectActionsForKey(key, spec, arrivalID)
    local rows = {};
    if (key == nil) then
        return rows;
    end

    -- 다른 특성의 세계를 물어본 것이면 **살아 있는 상태는 붙이지 않는다.** 순서는 순수
    -- 계산이라 참이지만, 도달 불가는 지금 이 특성으로 만들어진 키 맵에서 나온 값이라 그
    -- 세계에서는 참이 아니다. 조용히 틀린 표시를 다느니 없는 편이 낫다.
    --
    -- 빼는 것은 **도달 불가뿐이다.** 한때 `notCategory = "key"`로 갈래째 껐는데, 그 갈래에는
    -- 특성과 무관한 키 유효성 검사도 같이 있어서 (`IsKeyInvalidForAction`) 다른 특성 탭에서
    -- 보면 진짜 잘못된 키에도 ⚠가 안 떴다. 같은 데이터가 보는 특성에 따라 달라 보이면 안 된다.
    local currentSpec = C_SpecializationInfo.GetSpecialization();
    local simulated = spec ~= nil and spec ~= currentSpec;
    local worldSpec = spec or currentSpec;

    for _, layer, scopeRank, specRank in DebindPrivate.EnumerateAllProfileLayers(spec) do
        for index, action in layer:Enumerate() do
            if (action.key == key and action.arrivalID == arrivalID) then
                rows[#rows + 1] = MakeRow(action, layer, scopeRank, index, simulated, specRank, worldSpec);
            end
        end
    end

    sort(rows, DebindPrivate.CompareActionOrder);
    return rows;
end

--- The rows of every action with no key at all.
---
--- **One set, not several.** It used to take an arrival group as well: a string sent without keys
--- put its sets in here, and each of them had to stay whole because the grouping was the only
--- surviving record of what the sender had built. An arrival keeps the key it was sent on now, so
--- it is a key group and is collected as one (`CollectActionsForKey`). What reaches this pile is
--- what has no key at all: the standing heap nobody has bound, plus the odd arrival the sender had
--- unbound too.
---
--- **A keyless action reaches nothing, so none of this is about firing order.** The comparator is
--- still what sorts them, since it is the only ordering this file has; the caller that draws the
--- pile sorts it by name over the top, because what the reader scans a pile of unbound actions for
--- is which action it is (`BuildKeyboardElements`).
function DebindPrivate.CollectKeylessActionRows(spec)
    local rows = {};
    local currentSpec = C_SpecializationInfo.GetSpecialization();
    local simulated = spec ~= nil and spec ~= currentSpec;
    local worldSpec = spec or currentSpec;

    for _, layer, scopeRank, specRank in DebindPrivate.EnumerateAllProfileLayers(spec) do
        for index, action in layer:Enumerate() do
            if (action.key == nil) then
                rows[#rows + 1] = MakeRow(action, layer, scopeRank, index, simulated, specRank, worldSpec);
            end
        end
    end

    sort(rows, DebindPrivate.CompareActionOrder);
    return rows;
end

--- The record the two collectors above hand out. Its ordering half is `ActionBindings.lua`'s
--- `MakeOrderRecord`, shared with `BuildKeyMap` and `RenumberKeyGroup`; what is written here is
--- the half only a drawn row needs.
---
--- **`offWorld` is answered here because this is the only place that knows both halves.** A row is
--- outside the live world if the caller asked for another specialization's order at all, or if
--- this action belongs to a specialization other than the one that was asked about. Everything
--- that reads the live key map has to treat those two the same, since "unreachable" would be
--- answered out of a key map the action was never in.
---
--- **The two halves are not the same value**, which is why neither can stand in for the other. Ask
--- for specialization 3's order while playing 1, and a layer belonging to 3 comes back with
--- `specRank == 0` -- it matches what was asked about -- while the whole view is still outside the
--- live world. `simulated` is the caller's half, `specRank` is the row's, and only the two
--- together answer the question the tooltip asks.
function MakeRow(action, layer, layerRank, index, simulated, specRank, worldSpec)
    local offWorld = simulated or (specRank ~= nil and specRank ~= 0) or nil;

    -- The fields that decide the order are filled by `MakeOrderRecord` (`ActionBindings.lua`).
    -- What goes on top below is what the drawing side and the edit menu read.
    local row = DebindPrivate.MakeOrderRecord(action, layerRank, specRank);

    row.action = action;
    row.layerID = layer.layerID;
    -- 레이어 배열에서의 자리. 순서에는 안 쓰인다(비교자는 seq를 본다). 편집 메뉴가 이 값으로
    -- 프로필을 만진다 - 같은 레이어로 복사할 때 끼워 넣을 자리가 이 번호다(DebindUI.lua의
    -- MoveAction). 그리는 쪽이 손으로 세면 같은 뜻의 번호가 두 군데서 따로 만들어진다.
    row.index = index;
    -- **Carried on the record rather than read off the action later.** Ordering works on these
    -- rows and deliberately never reaches back through `.action`, and `ComputeOrderSwap` has to
    -- know which rows are out of the running: a badged action is not in the key map, so it is not
    -- in the order either, and swapping numbers with it would move a row on screen without
    -- changing what the key does.
    row.arrivalID = action.arrivalID;
    -- **The two are separate axes and neither hides the other.** This one is what is wrong with
    -- the action itself; the one below is why it is not firing right now, which is a fact about
    -- its neighbours on the key rather than about it.
    row.issue = DebindPrivate.GetBindingIssue(action);
    row.unreachable = (not offWorld) and DebindPrivate.IsUnreachableAction(action) or nil;
    -- Carried so that whoever draws this row asks on the same terms the one above was answered on.
    -- The row's tooltip passes it straight through (`ActionTooltip.lua`), which is what keeps the
    -- row and its tooltip from disagreeing.
    row.offWorld = offWorld;
    -- **The action's own condition leaving this specialization out**, answered the way the rebuild
    -- answers it when it keeps the action off the key (`Specs.lua`'s `SpecConditionHolds`).
    --
    -- **It is deliberately not folded into `specRank`.** That field is a step of the comparator
    -- (`Ordering.lua`), and this action sits in a layer that is live: the place it takes among its
    -- neighbours is the place it really takes when that specialization comes round.
    --
    -- **An empty set is not another specialization's row.** No index satisfies it, so the row that
    -- carries one is not waiting for a specialization to come round, it is wrong -- and it already
    -- has a word for that (`BINDING_ISSUE_SPECS_NONE_SELECTED`). Marked here, the flag would take
    -- the slot that word prints in and the filter would hide the row with the other
    -- specializations, which is the silence the check was added to break.
    --
    -- **That is `SpecConditionHolds`'s answer now, not a guard of this caller's.** Written here it
    -- was one of three callers asking the same question, and the other two got it wrong.
    local binding = DebindPrivate.GetBindingInfoForAction(action);
    row.specExcluded = (binding.conditions.specs ~= nil
        and not DebindPrivate.SpecConditionHolds(binding, worldSpec)) or nil;

    -- **The other way a row does not fire in this world: `known` with no spell to ask about.**
    -- Same answer the rebuild gives when it leaves the action out of the key map
    -- (`Known.lua`'s `KnownConditionCanHold`). It gets a word of its own in the reason column: some
    -- classes have no such spell in any specialization, and "Never runs" would not say which thing
    -- is missing.
    --
    -- **Not asked outside the live world.** The spell comes from the specialization being played
    -- (`SpecSpells.lua`), so on a row drawn for another one the answer would be this character's,
    -- not that row's.
    --
    -- **The second way, and it is a different question.** Above is "there is no spell to ask
    -- about"; here the spell exists and is not known (`Spells.KnownMissing`). A reader sees one
    -- thing either way -- that spell is not there -- so both take the same word.
    --
    -- **An original that took one of several entries is missing only while every entry is**
    -- (`SpecSpells.lua`). The original asks about one spell, and the key still casts any other
    -- entry that is known: a camelot druid who has one of Cure Poison and Abolish Poison casts it.
    local knownAsked = DebindPrivate.KnownSpellAsked(binding);
    local missing = knownAsked ~= nil and DebindPrivate.Spells.KnownMissing(knownAsked);
    if (missing and binding.entry ~= nil) then
        local _, entries = DebindPrivate.SpecSpells.SpellForType(binding.type);
        for i = 1, #entries do
            if (not DebindPrivate.Spells.KnownMissing(DebindPrivate.KnownSpellOfEntry(entries[i]))) then
                missing = false;
                break;
            end
        end
    end
    row.noSpell = (not offWorld)
        and (not DebindPrivate.KnownConditionCanHold(binding) or missing)
        or nil;

    -- **The fourth way: the reader turned the action off.** Not an issue, because they asked for it
    -- (`reorganizing-binding-issues.md` §3-3). Every press being off is an issue
    -- instead, since turning the action off is how that one is closed.
    row.notRunning = DebindPrivate.GetNotRunningReason(action);

    return row;
end

--- 액션이 사는 레이어를 찾는다. (layerID, layer)를 돌려주고, 없으면 nil.
---
--- 순서 번호를 주려면 **그 액션이 실제로 사는 레이어**를 알아야 한다. 화면에서 보고 있는
--- 탭으로 대신하면 안 된다 - 지금은 선택이 언제나 현재 탭의 한 줄이지만, 그건 목록을 다시
--- 그릴 때마다 확인해서 유지되는 성질이지 이 함수가 기댈 불변식이 아니다.
function DebindPrivate.FindLayerID(action)
    if (action == nil) then
        return nil;
    end

    for layerID, layer in pairs(LayerArray) do
        for _, candidate in layer:Enumerate() do
            if (candidate == action) then
                return layerID, layer;
            end
        end
    end
end

--- One action changed: renumber the key group in the layer that action lives in.
---
--- **It does not check whether the band changed.** Working that out would mean seeing the action
--- before and after, and not having to is the point of the design -- with the band unchanged the
--- renumber moves nothing (`RenumberKeyGroup`).
---
--- **It hands out no number.** Whether this is an arrival cannot be told from here; the call site
--- that gives the key is what knows, and that one goes to `PlaceActionInKeyGroup`.
function DebindPrivate.RenumberKeyGroupForAction(action)
    if (action == nil or action.key == nil) then
        return;
    end

    local _, layer = DebindPrivate.FindLayerID(action);
    if (layer) then
        layer:RenumberKeyGroup(action.key, action.arrivalID);
    end
end

--- One action has **been given a key**: it goes through `PlaceInKeyGroup` in the layer it lives in.
--- The wrapper is for call sites that do not have the layer in hand (`SetActionKey`).
---
--- **A key coming back is an arrival like any other.** There is no number left to resume from
--- (`ClearActionKey`), and there is nothing to tell "this was here before" from "this is new".
function DebindPrivate.PlaceActionInKeyGroup(action)
    if (action == nil or action.key == nil) then
        return;
    end

    local _, layer = DebindPrivate.FindLayerID(action);
    if (layer) then
        layer:PlaceInKeyGroup(action);
    end
end

--- One stored action list, the one the `(scope, class, spec)` address points at, made if missing.
---
--- **It does not go through `LayerArray`.** That is the view of the character logged in and has
--- eleven places; a druid's session has no mage layer in it at all. An import writes into another
--- class's coordinates as they are (`ImportAddress`), so this reaches the stored tables directly.
---
--- **An address of a loaded layer hands back that layer's own table**, because `LoadLayer` binds
--- the stored table to `layer.actions`. Putting an action here is putting it in that layer.
local function StoredActionsAt(scope, class, spec)
    local db = DebindPrivate.db and DebindPrivate.db.global;
    if (not db) then
        return nil;
    end

    local specTbl;
    if (scope == "general") then
        specTbl = SpecTableIn(OwnerLayers(db, ACCOUNT_OWNER), "GENERAL");
        spec = 0;
    elseif (scope == "class") then
        if (luatype(class) ~= "string") then
            return nil;
        end
        specTbl = SpecTableIn(OwnerLayers(db, ACCOUNT_OWNER), class);
    elseif (scope == "character") then
        -- **This character's layers come from `db.charLayers`, not `db.layers[guid]`.** That one may
        -- not be attached yet (lazy creation in `InitDB`), and writing through `db.layers` would
        -- land somewhere other than the table `AttachCharacterTables` attaches.
        specTbl = SpecTableIn(DebindPrivate.db.charLayers, Constants.PLAYER_CLASS);
    else
        return nil;
    end

    spec = spec or 0;
    if (luatype(spec) ~= "number" or spec < 0 or spec > MAX_SPEC) then
        return nil;
    end

    local tbl = specTbl[spec];
    if (not tbl) then
        tbl = {};
        specTbl[spec] = tbl;
    end
    return tbl;
end

--- Puts an arrival's actions where they belong.
---
--- **The profile is written from here and not from the sharing addon.** That one owns the wire
--- format and decides what each action becomes; where an action goes and what happens to the list
--- after is this file's, the same as every other way an action is placed.
---
--- Each entry is `{ scope, class, spec, action }` - the address the profile stores by, not a layer
--- ID. A layer ID is this character's view and one arrival routinely lands outside it, so there is no
--- ID to hand for "another class's spec 2" at all (`DebindStorage/Import.lua`).
---
--- **Every action arriving here is expected to carry `arrivalID`**, which keeps it out of the
--- binding build (`BuildKeyMap`) and is half of which group it lands in. Nothing is asserted about
--- that: this stays a placement function, and a caller that placed something live would be answered
--- by the bindings, not by a guard.
function DebindPrivate.PlaceArrivedActions(placements)
    -- Where a stored list is worn as a `ProfileLayerProto`. Those methods look at nothing but
    -- `self.actions`, so one of these is reused for every address -- an unloaded layer has no layer
    -- object to put on, and writing the placement rule out a second time here would let it drift
    -- from `RenumberKeyGroup`.
    local scratch = setmetatable({}, { __index = ProfileLayerProto });

    -- The groups this touches: stored list -> `key/arrivalID` -> the pair. **One arrival lands across
    -- several layers and several keys, so this is not "that group" but every group reached** -- miss
    -- one and it alone is left holding arrival numbers, which stays quiet until the next edit.
    --
    -- **The pair and not the key**, because the key the arrival came in on is routinely one the
    -- reader already uses; renumbering by key alone would reach into their group and rank a
    -- quarantined action among theirs.
    local touched = {};

    -- **What lands in a loaded layer is sanitized there** (`SanitizeWrittenActions`), once the
    -- numbers are settled. One in a cell no layer loads gets no net here; every arrival was built
    -- through `SanitizeAction` already (`BuildAction` in `Import.lua`). The loaded ones are asked
    -- of `EnumerateAllProfileLayers`, the seam the in-game kit stands its layers behind
    -- (`CollectArrivedActions` says why).
    local loaded, written = {}, {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        loaded[layer.actions] = true;
    end

    for _, placement in ipairs(placements) do
        local actions = StoredActionsAt(placement.scope, placement.class, placement.spec);
        if (actions) then
            local action = placement.action;
            scratch.actions = actions;
            scratch:Insert(action);
            if (loaded[actions]) then
                written[#written + 1] = action;
            end

            -- **A spell name is resolved once, here, and only kept beside the name**
            -- (`importing-clique-profiles.md` §4). This is the one moment the reader's own index is
            -- standing, and the rebuild only reads. A name this specialization cannot resolve keeps
            -- whatever id it arrived with.
            if (action.type == Constants.SPELL and luatype(action.value) == "string") then
                action.resolvedSpellID = DebindPrivate.ResolveBaseSpell(action.value)
                    or action.resolvedSpellID;
            end

            -- **Arrival number plus the number it came with.** Every one of these is new to its
            -- group, so renumbering alone cannot say which of them goes first. The arrival number
            -- dominates, so they land behind whatever the receiving group already held, and the low
            -- digits are the sender's own ranking (`seq` on the wire) -- which is what makes the
            -- order the sender designed survive the trip.
            --
            -- **The sender's number is only ever added to, never stored.** It is a place inside
            -- their layer and means nothing in this one; the renumber below is what turns the sum
            -- into a place here, and it runs before anything sees these.
            --
            -- No key, no number -- the rule `PlaceInKeyGroup` sets.
            action.seq = action.key ~= nil and (ARRIVAL_SEQ + (action.seq or 0)) or nil;
            if (action.key ~= nil) then
                local groups = touched[actions];
                if (groups == nil) then
                    groups = {};
                    touched[actions] = groups;
                end
                groups[action.key .. "/" .. tostring(action.arrivalID)] =
                    { key = action.key, arrivalID = action.arrivalID };
            end
        end
    end

    -- After all of them are in, not one at a time: renumbering per placement walks the same group
    -- once per action, and it would take the arrival numbers away mid-arrival -- leaving the ones
    -- still to come with nothing to be ranked against.
    for actions, groups in pairs(touched) do
        scratch.actions = actions;
        for _, group in pairs(groups) do
            scratch:RenumberKeyGroup(group.key, group.arrivalID);
        end
    end

    DebindPrivate.SanitizeWrittenActions(written);
end

--- Every action in the profile still wearing an import badge.
---
--- **Every loaded layer, not the live ones.** `EnumerateProfileLayers` answers "what is in play for
--- this spec", and an arrival routinely lands outside that: an action is placed by the scope it was
--- sent with, so off-spec layers get their share. Counting the live ones would put a number on
--- screen smaller than what "accept all" has to clear, and leave the rest quarantined in a layer
--- with nothing on screen saying so.
---
--- **But it stops at this character on purpose.** A layer this session cannot see is one the reader
--- cannot judge - another class's spells are ones this character cannot learn -
--- so "accept all" must not reach it. It waits until they log that class, which is what quarantine
--- makes safe. `EnumerateAllProfileLayers` draws exactly that line (`CollectActionsWhere` says why),
--- and **the reach is why it is used rather than walking `LayerArray`** - the two answer the same
--- set, and only the enumeration is a seam the in-game kit can stand a test layer behind
--- (`Kit/Harness.lua`, `SetIsolated`). Walked directly, this function answered "nothing is waiting"
--- for every test that put a badge in front of it.
---
--- There is no order worth relying on. Neither caller needs one - the strip counts the list and
--- accepting clears a field on each.
function DebindPrivate.CollectArrivedActions()
    local actions = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            if (action.arrivalID) then
                actions[#actions + 1] = action;
            end
        end
    end
    return actions;
end

--- **The one door a badge comes off through.** Accepting, giving a key, and the key window's
--- [Unbind key] all end here, so whatever accepting comes to mean later has one place to go.
function DebindPrivate.TakeBadgesOff(actions)
    for i = 1, #actions do
        actions[i].arrivalID = nil;
    end
end

--- Puts one key on a whole set of actions at once, in the order the set already has.
---
--- **This is the only way the ordering inside the set survives.** Giving the actions a key one at a
--- time issues `seq` in the order they happen to be touched, which is the profile array's -- so the
--- ranking the set arrived with (`building-export-import.md`) is gone, silently, and the
--- reader has no way to tell.
---
--- Every action goes to the **back** of the key group it lands in, in that order. It is what
--- `PlaceInKeyGroup` does for anything arriving somewhere, and it is what merging onto an occupied
--- key should mean: the set that just moved in stands behind the one that was already there, **as
--- far as `seq` decides.** The steps above it still apply, so an arrival with conditions stands
--- ahead of an action already there without them (`keygroup_spec`).
--- Numbers stay per (layer, key), which is the only scope they mean anything in
--- (`RenumberKeyGroup`), so a set spread over layers is ordered inside each of them and the
--- comparator's layer step keeps the layers apart.
---
--- **The badge comes off with it.** Deciding the key is the reader saying yes -- there is nothing
--- further to approve about a set they just placed on their own keyboard.
---
--- **No rebuild here.** `Profile.lua` places actions and does not decide when bindings go up
--- (`PlaceArrivedActions` above is the same); the caller rebuilds once when it is done, which is
--- the point of doing the set in one call at all.
function DebindPrivate.SetKeyForActions(actions, key)
    if (key == nil or actions == nil or #actions == 0) then
        return false;
    end

    -- `sort` is not stable, so the collected order rides along as the tiebreak. Without it two
    -- actions that have nothing to rank them by (a set that arrived carrying no `seq` at all)
    -- would come out in a different order on each call.
    local ordered = {};
    for i = 1, #actions do
        ordered[i] = { action = actions[i], rank = actions[i].seq or 0, index = i };
    end
    sort(ordered, function(lhs, rhs)
        if (lhs.rank ~= rhs.rank) then
            return lhs.rank < rhs.rank;
        end
        return lhs.index < rhs.index;
    end);

    -- The groups this touches: layer -> `key/arrivalID` -> the pair. A set spans layers readily, and
    -- each of them hands out its own numbers; and the group being left is a group of its own.
    --
    -- **The pair, because the badge comes off here.** A set that arrived on `CTRL-1` is leaving
    -- `(CTRL-1, 7)` and joining `(CTRL-1, nil)`, and by key alone those two are one group and the
    -- departure would never be renumbered.
    local touched = {};
    local function Touch(layer, groupKey, groupArrivalID)
        local groups = touched[layer];
        if (groups == nil) then
            groups = {};
            touched[layer] = groups;
        end
        groups[groupKey .. "/" .. tostring(groupArrivalID)] = { key = groupKey, arrivalID = groupArrivalID };
    end

    for i, entry in ipairs(ordered) do
        local action = entry.action;
        local _, layer = DebindPrivate.FindLayerID(action);
        if (layer) then
            -- The group being left, when there was one and it is not the one being joined. It closes
            -- up behind the departure the same way it does for a delete -- nothing walks out holding
            -- a number, so there is nothing to collide with and no reason for this to be the one
            -- change that skips it.
            if (action.key ~= nil and (action.key ~= key or action.arrivalID ~= nil)) then
                Touch(layer, action.key, action.arrivalID);
            end
            Touch(layer, key, nil);
        end

        action.key = key;
        DebindPrivate.TakeBadgesOff({ action });
        if (layer) then
            -- **Arrival number plus this set's own ranking.** Renumbering alone cannot say which of
            -- these goes first -- they are all new to the group. The arrival number dominates
            -- whatever the group already holds, so the set lands behind it, and the low digits keep
            -- the order established above. Both are gone by the time this function returns, which
            -- is why it is only written where a renumber is going to reach it.
            action.seq = ARRIVAL_SEQ + i;
        end
    end

    -- After the whole set, not per action: the arrival numbers have to still be on every member
    -- while any of them is being ranked.
    for layer, groups in pairs(touched) do
        for _, group in pairs(groups) do
            layer:RenumberKeyGroup(group.key, group.arrivalID);
        end
    end

    return true;
end

--- Is anything here still waiting to be accepted.
---
--- **Two callers, and they ask it for opposite reasons**: one to decide whether to stand a section of
--- a menu up, the other to decide whether the menu opens at all. Both are asking about the same list
--- of actions, so the walk is here rather than in either of them.
function DebindPrivate.AnyArrivedAction(actions)
    for i = 1, #(actions or {}) do
        local action = actions[i];
        if (action and action.arrivalID) then
            return true;
        end
    end
    return false;
end

--- Are these actions all one key group? The key if so, plus a flag - **`nil` twice over means two
--- different things**, and the flag is what tells "they share no key" from "they share having none".
---
--- What it really asks is whether a list is a **set** or a **selection**. A key group answers yes by
--- construction; rows somebody ticked answer whatever they are. Everything that takes 1..n actions
--- and has to behave differently for the two reads it, so it is here rather than in either caller -
--- two copies of this drift, and the day they do, one window is drawing what another one is not
--- doing.
---
--- **`arrivalID` has to agree as well.** The reader's own set on `CTRL-1` and an arrival that came in
--- on `CTRL-1` are two groups (`RenumberKeyGroup`), and a list holding some of each is a selection
--- however much the keys line up. Anything wanting the arrival itself reads `actions[1].arrivalID`
--- once this has said they are one group.
function DebindPrivate.SharedKeyOf(actions)
    if (actions == nil or #actions == 0) then
        return nil, false;
    end

    local key = actions[1].key;
    local arrivalID = actions[1].arrivalID;
    for i = 2, #actions do
        if (actions[i].key ~= key or actions[i].arrivalID ~= arrivalID) then
            return nil, false;
        end
    end
    return key, true;
end

--- Moves one key group onto `key`, settling whatever already holds it on the way.
---
--- **Two answers to an occupied key, and `unbindOccupants` is which one.** They stay where they are
--- -- both sets on one key with conditions telling them apart, which is this addon's ordinary state
--- rather than a compromise -- or they lose their key and this set takes it.
---
--- A third answer, the two sets **swapping** keys, was dropped (`building-export-import.md`):
--- a set arriving with no key of its own has nowhere to send the occupants, so on the path this was
--- built for it is the same operation as unbinding them.
---
--- The occupants are settled first because it reads in the order it happens -- the tenant leaves,
--- then the set moves in. **Nothing depends on it**: neither answer leaves the two sets sharing a
--- key while they are being numbered, and `seq` is only ever compared inside one key. `occupants`
--- having the moving set subtracted out of it already is the caller's, and it is what keeps that
--- true.
---
--- No rebuild, for the reason `SetKeyForActions` gives.
function DebindPrivate.MoveKeyGroupToKey(actions, key, occupants, unbindOccupants)
    if (unbindOccupants and occupants) then
        DebindPrivate.ClearKeyForActions(occupants);
    end
    return DebindPrivate.SetKeyForActions(actions, key);
end

--- Takes the key off one action, and the number with it.
---
--- **A keyless action has no `seq`, and this is where that becomes true.** The number says where the
--- action stands among the ones sharing its key; with no key there is nothing for it to be a place
--- in, so what is left is a number out of some group it is no longer part of.
---
--- It used to stay, so that unbinding and binding the same key again put the action back where the
--- reader had ordered it. **Nothing can tell that apart from an action joining the group for the
--- first time** -- the leftover number is the only evidence and it says "somewhere, once", not
--- "here". Read as a place it lands the action in the middle of whatever group the key next belongs
--- to, which is the exact defect renumbering exists to remove.
---
--- **And the detection is not what is missing.** Storing which key the number came from would
--- answer it, and it would still be wrong: days later the reader does not know this action was ever
--- on that key, so a position they cannot account for is the same unexplained landing whether or not
--- the code could justify it. Coming back is arriving (`PlaceInKeyGroup`).
---
--- The group it leaves is renumbered. Dropping a member cannot break the ordering on its own, but
--- there is no longer anything walking out with a number that would collide with the closed-up ones,
--- so the rule stays what it says it is: after any change, renumber that key group.
function DebindPrivate.ClearActionKey(action)
    if (action == nil or action.key == nil) then
        return false;
    end

    local key, arrivalID = action.key, action.arrivalID;
    action.key = nil;
    action.seq = nil;

    local _, layer = DebindPrivate.FindLayerID(action);
    if (layer) then
        layer:RenumberKeyGroup(key, arrivalID);
    end
    return true;
end

--- Takes the key off a set. Both the [Unbind] paths and the losing half of an overwrite.
---
--- **The set comes apart, and there is no way for it not to.** A group is the actions on one key
--- (`RenumberKeyGroup`), so with the key gone there is no group -- four loose actions, and nothing
--- anywhere recording that they were once one thing. There used to be a number stood in the key's
--- place to hold them together; what that cost is in `building-export-import.md` 12절.
---
--- **So the asking is the caller's, and it is not optional.** The reader cannot walk this back from
--- what is on screen, because what they would need is the membership and that is what just went.
--- `DebindUI.UnbindActions` is where the question is put.
---
--- **Nothing is deleted.** A keyless action is out of the binding build and drawn greyed in the pile
--- at the bottom of the overview, so each of them individually can be given a key again.
---
--- **A badge stays.** Losing a key is not the reader saying anything about where the action came
--- from, and an arriving action that had a key is still an arriving action without one.
function DebindPrivate.ClearKeyForActions(actions)
    if (actions == nil) then
        return false;
    end
    local changed = false;
    for i = 1, #actions do
        if (DebindPrivate.ClearActionKey(actions[i])) then
            changed = true;
        end
    end
    return changed;
end

--- Writes one catalog entry onto an action. A new action and **one already stored** both come
--- through here (`ActionCatalog.lua`'s entry contract, `changing-what-an-action-does.md`).
---
--- **The name and the icon are overwritten as given.** Only the types that have to store them bring
--- them in `props`; left alone, the old type's name would stay on the new one.
---
--- **What the old entry leaves behind goes here and not at the next logout.** The action can be
--- exported before then, and the string carries whatever it holds. `known` and `unit` are dropped
--- from the binding already (`GetBindingInfoForAction`), so left in storage they would be drawn on
--- the row while the key goes out without them.
---
---   `conditions.known`  always. One rule without asking the type, and a spell replaced by a spell
---                       keeps no condition asking about another spell than the one it casts
---   the type's fields   whatever the new type cannot hold (`DropFieldsTheTypeCannotHold`)
---   `unit`              when the new action cannot take one. What is asked is `ActionTakesUnit`,
---                       as the target menu and `FillBinding` ask it: the type alone does not tell a
---                       pet command from a stance button. Asked after `props` are copied, since
---                       an entry can bring its target there (the picker's targeted rows)
---
--- On a new action there is nothing to drop and all of it does nothing.
function DebindPrivate.SetActionEntry(action, actionType, value, name, icon, props)
    action.type = actionType;
    -- A spell goes in on its first rank, whichever rank it was picked or dropped as.
    action.value = actionType == Constants.SPELL and DebindPrivate.CanonicalSpellID(value) or value;
    action.name = name;
    action.icon = icon;
    -- **The pin was the old spell's.** Carried across, it would hold the new one at another spell's
    -- rank.
    action.pinnedSpell = nil;
    -- Kept, it would stand in for the new value wherever that resolves to nothing.
    action.resolvedSpellID = nil;

    if (props) then
        for k, v in pairs(props) do
            action[k] = v;
        end
    end

    if (action.conditions) then
        action.conditions.known = nil;
    end
    DropFieldsTheTypeCannotHold(action);

    if (not DebindPrivate.ActionTakesUnit(action)) then
        action.unit = nil;
    end
end

--- The walk a key-group operation stands on, and its reach.
---
--- **Both sides of the operation have to come from the same place.** The set being moved and
--- whatever already holds the destination key are gathered by one walk with one reach, because a
--- reach that covers one and not the other is what makes a swap happen by halves and an overwrite
--- claim a key it left behind somewhere.
---
--- **The eleven layers this character has, which is more than what is in play.** Off-spec layers
--- are in, and they have to be: those actions are drawn in the overview now
--- (`showing-off-spec-actions.md`), so a reader looking at a key sees them, and a set that
--- crosses specs is one set.
---
--- **Another class's layers are out.** An arrival lands there readily (`ImportAddress`), so a group
--- really can have members this walk never sees -- and leaving them is the answer, not the gap:
---
---   * a key is a keyboard's, and that is a different keyboard. "This key is this set's now" is a
---     claim about the eleven layers in play here; carrying it into a class the reader has not
---     logged would rewrite bindings they never looked at, over a conflict they were never shown.
---     That is the harm the badge exists to prevent (`CollectArrivedActions` stops here for the
---     same reason, and says so).
---   * the members left behind lose nothing. They keep the badge, the group and the order, so the
---     set is still a set the day that class is logged, and it is given a key against the
---     occupancy of *that* keyboard -- which is the only place the question can be answered.
local function CollectActionsWhere(match)
    local actions = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            if (match(action)) then
                actions[#actions + 1] = action;
            end
        end
    end
    return actions;
end

--- One key group: everything on `key` that came in on the same arrival. The overview's left column
--- draws exactly this set under one heading.
---
--- **Both halves, because one key carries more than one group.** The reader's own set is
--- `(key, nil)` and an arrival that came in on that key is `(key, 7)`. Asking by key alone hands
--- back both, and every caller here does something to the whole answer: puts one key on it, takes
--- the key off it, counts it as what occupies the key. A quarantined action occupies nothing
--- (`BuildKeyMap` skips it), so sweeping it in as an occupant is a count the reader cannot account
--- for and an unbind they did not ask for.
---
--- nil collects nothing. Read literally it would match the profile's whole standing pile of unbound
--- actions, and hand that to something whose job is to put one key on all of them.
function DebindPrivate.CollectKeyGroupActions(key, arrivalID)
    if (key == nil) then
        return {};
    end
    return CollectActionsWhere(function(action)
        return action.key == key and action.arrivalID == arrivalID;
    end);
end

--- The next arrival number to hand out, unique across the whole profile.
---
--- **An arrival number is which arrival put an action here**, and with `key` it is what a key group
--- is: two sets sit on one key readily, and only one of them is the reader's own. It is also the
--- badge -- while it is set the action is in the profile and reaches no key (`BuildKeyMap`), and
--- taking it off is the reader saying yes.
---
--- **Unique here, not in the string it came from.** A payload carries no such number at all; this is
--- the receiving side's own count of how many times it has placed one.
---
--- **Kept in the store and only ever counted up.** Nothing prints it, so nothing cares how large it
--- gets, and a counter that never comes down needs no path anywhere to remember to lower it.
---
--- **No seeding walk.** There used to be one, because the number lived in `key` and an existing
--- profile had numbers in it and no counter. The migration to `arrivalID` writes the counter itself
--- (`dbver` ladder), so every profile that has any of these has a counter above them, and one that
--- does not starts at 1.
function DebindPrivate.NextArrivalID()
    local db = DebindPrivate.db.global;
    local id = db.nextArrivalID or 1;
    db.nextArrivalID = id + 1;
    return id;
end
