local _, DebindPrivate = ...;

--- How many specialization layers a class has: its specializations, or none when it has only one.
--- The one place that rule is written: what loads and walks this character's layers, where an
--- arriving string's layers go (`ImportAddress`), and which side tabs DebindUI stands.
---
--- **A class of one specialization has no specialization layers.** Its one specialization is the
--- class itself (every camelot class), so those two layers would say what the class and character
--- layers already say.
local function SpecLayerCount(classID)
    local count = classID and C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 0;
    return count > 1 and count or 0;
end
DebindPrivate.SpecLayerCount = SpecLayerCount;

--- On a client of one specialization per class, the specialization 1 cells are left unloaded with
--- nothing to bring them back, and none holds anything: the camelot interface first shipped in 4.1,
--- which already opened no such layer (27d7403), imports put what is sent to one into
--- specialization 0 (`ImportAddress`), and 4.2's switch import left such a row out.
local NUM_SPEC_LAYERS    = SpecLayerCount(select(3, UnitClass("player")));

--- Whether this character has layers for specialization index `spec`. `GetSpecialization()` hands a
--- character that has not picked one an index past them (`INITIAL_SPEC_INDEX`).
local function HasSpecLayers(spec)
    return spec > 0 and spec <= NUM_SPEC_LAYERS;
end

local Constants          = DebindPrivate.Constants;
local L                  = DebindPrivate.L;
local ERROR_COLOR        = _G.ERROR_COLOR;
local luatype            = type;
local strlower           = strlower;
local bor                = bit.bor;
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
    -- by pinning or unpinning (`keeping-a-pinned-rank-apart-from-the-spell.md`). Kept on a client
    -- without ranks and read there by nothing (`PinnedSpellOf`).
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
        local value = action[name];
        -- Two actions apart by a pin nobody reads run the same thing (`PinnedSpellOf`).
        if (name == "pinnedSpell") then
            value = DebindPrivate.PinnedSpellOf(action);
        end
        local piece = Canonical(value);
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
--- Nothing is written here. The caller deletes, asks first, and rebuilds.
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

--- The highest specialization index the stored shape has a slot for: the two blocks above each
--- cover 0..4.
---
--- Not `NUM_SPEC_LAYERS`, which is how many **this character** has. An import writes into another
--- class's slots as they are (`StoredActionsAt`), so what it asks there is this number.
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

--- The copies the UI is handed in place of stored actions, and the way back from a copy to the
--- table it stands for.
---
--- **`CopyOf` is weak on both sides and `OriginalOf` only on its key.** A copy someone holds has to
--- keep answering for its original after the original left every layer, since `UpdateActions` skips
--- that case and cannot tell it from a table it never handed out once the entry is gone. With the two
--- strongly pointing at each other the pair would outlive both (5.1 has no ephemerons), so the
--- direction nobody needs to hold is the weak one.
local CopyOf     = setmetatable({}, { __mode = "kv" });
local OriginalOf = setmetatable({}, { __mode = "k" });

--- A field value for a copy or for a stored action: a table is copied, so the two never share one.
local function CopyValue(value)
    if (luatype(value) == "table") then
        return CopyTable(value);
    end
    return value;
end

--- The original a copy stands for. A table `CopyOfAction` did not hand out raises, `level` up from
--- here, so the trace names the caller of the function that was called.
local function OriginalOfCopy(copy, name, level)
    local original = OriginalOf[copy];
    if (original == nil) then
        error(name .. ": a table CopyOfAction did not hand out", level);
    end
    return original;
end

--- A copy's content made equal to its original's. **The table stays and its fields are replaced**:
--- selections, anchors and menus hold the copy by table.
---
--- `layerID` is the one field that is not the original's: the layer the original lives in now, nil
--- once it is in none.
local function FillCopy(copy, original, layerID)
    for field in pairs(copy) do
        copy[field] = nil;
    end
    for field, value in pairs(original) do
        copy[field] = CopyValue(value);
    end
    copy.layerID = layerID;
end

--- The originals written since the last tail, and what is known of where each one is: the layerID it
--- was inserted into, `GONE` for one taken out of its layer, `KEPT` for one whose content or number
--- changed in the layer it was in. Weak on its key, so an action nobody holds is not kept for it.
---
--- **Noted at the three places every write to a stored action in a loaded layer passes**, and not in
--- each operation, so an operation that is added cannot forget it: `ProfileLayerProto:Insert` and
--- `:Remove` (membership, so the layer), `:RenumberKeyGroup` (every `seq`, the neighbours of what
--- was written included), and `ActionsWritten` (every other field of the actions it is handed).
--- What passes none of them: the kit's wipe of a layer (it asks for every copy, see `SyncCopies`) and
--- login, migration and logout, which run when no copy exists.
local Pending = setmetatable({}, { __mode = "k" });
local GONE, KEPT = false, true;

--- `KEPT` does not replace what `Insert` or `Remove` noted, which says more.
local function NoteKept(action)
    if (Pending[action] == nil) then
        Pending[action] = KEPT;
    end
end

--- Makes the copies of what was written since the last tail equal to their originals, and forgets
--- what it was told. **The one place copies are told, and the tail of every write calls it**
--- (`ProfileWritten`). Whatever the UI changed in such a copy and did not hand over is overwritten;
--- another copy is left as it is, its inner tables the same tables.
---
--- **`all` makes it every live copy, the layer of each worked out by a walk of the layers.** A writer
--- that cannot say what it touched asks for it: the kit's writes (`Kit.Write`) and its swap of the
--- profile.
function DebindPrivate.SyncCopies(all)
    if (all) then
        local layerOf = {};
        for layerID, layer in DebindPrivate.EnumerateAllProfileLayers() do
            for _, action in layer:Enumerate() do
                layerOf[action] = layerID;
            end
        end
        for original, copy in pairs(CopyOf) do
            FillCopy(copy, original, layerOf[original]);
        end
    else
        for original, state in pairs(Pending) do
            local copy = CopyOf[original];
            if (copy ~= nil) then
                local layerID = state;
                if (state == KEPT) then
                    layerID = copy.layerID;
                elseif (state == GONE) then
                    layerID = nil;
                end
                FillCopy(copy, original, layerID);
            end
        end
    end
    wipe(Pending);
end

--- The one copy of an action stored in layer `layerID`, made if there is none. **The caller names the
--- layer**: a writer that has just put the action there knows it, and asking again is a walk of
--- every layer for each copy.
local function CopyOfStored(action, layerID)
    local copy = CopyOf[action];
    if (copy == nil) then
        copy = {};
        FillCopy(copy, action, layerID);
        CopyOf[action] = copy;
        OriginalOf[copy] = action;
    end
    return copy;
end

--- The one copy of a stored action. **The same table every time** for as long as anyone holds it.
function DebindPrivate.CopyOfAction(action)
    local copy = CopyOf[action];
    if (copy == nil) then
        local layerID = DebindPrivate.FindLayerID(action);
        assert(layerID ~= nil, "CopyOfAction: the action is in no layer");
        copy = CopyOfStored(action, layerID);
    end
    return copy;
end

--- `CopyOfAction` for a caller that already knows the layer, which is what saves the walk of every layer
--- for each copy. **A wrong layerID is the copy's for good**, since the copy is the one there is for that
--- action; only a development build pays the walk to catch it.
function DebindPrivate.CopyOfActionAt(action, layerID)
    if (Constants.DEBUG) then
        assert(DebindPrivate.FindLayerID(action) == layerID, "CopyOfActionAt: the action is not in that layer");
    end
    return CopyOfStored(action, layerID);
end

--- The original of a copy `CopyOfAction` handed out, nil for any other table. For the door the UI is
--- given (`UI.lua`), which turns every copy it receives into the original before the core sees it
--- and raises, at its own level, for a table that has none.
function DebindPrivate.OriginalOfAction(copy)
    return OriginalOf[copy];
end

--- The copies of a layer's actions in the order the layer stores them, a plain array. **The layer is
--- the one this walks**, so each copy is made with the layer it is walked in and nothing asks for it
--- again (`CopyOfStored`).
function DebindPrivate.CopiesOfLayer(layerID)
    local copies = {};
    for _, action in LayerArray[layerID]:Enumerate() do
        copies[#copies + 1] = CopyOfStored(action, layerID);
    end
    return copies;
end

--- The (key, arrivalID) groups the stored actions stand in, each `{ key, arrivalID }` and once, in
--- the order the layer walk meets them, and how many actions have no key. **The tables are new ones
--- the caller owns**, as the rows of `CollectActionsForKey` are. **No copy is made**: the key list
--- builds its groups from this and asks `CollectActionsForKey` for what each holds, and a copy of
--- every action in every layer on every build was the cost of asking for them all. The keyless are a
--- count, so that asking only whether a group stands copies nothing: a copy nothing holds is made
--- again each time (`CopyOfStored`). `CopiesOfKeyless` has the copies.
function DebindPrivate.CollectKeyGroups()
    local groups, seen, keyless = {}, {}, 0;
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            local key = action.key;
            if (key == nil) then
                keyless = keyless + 1;
            else
                local arrivalID = action.arrivalID;
                local byArrival = seen[key];
                if (byArrival == nil) then
                    byArrival = {};
                    seen[key] = byArrival;
                end
                -- false for the reader's own: a table has no nil key.
                local slot = arrivalID or false;
                if (not byArrival[slot]) then
                    byArrival[slot] = true;
                    groups[#groups + 1] = { key = key, arrivalID = arrivalID };
                end
            end
        end
    end
    return groups, keyless;
end

--- The copies of the actions with no key, in the order the layer walk meets them.
function DebindPrivate.CopiesOfKeyless()
    local copies = {};
    for layerID, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            if (action.key == nil) then
                copies[#copies + 1] = CopyOfStored(action, layerID);
            end
        end
    end
    return copies;
end

--- The copies of what `CollectDuplicateActions` finds, for the UI door: the originals stay inside the
--- core, and `DeleteActions` takes copies only.
function DebindPrivate.CopiesOfDuplicateActions()
    local copies = {};
    for _, action in ipairs(DebindPrivate.CollectDuplicateActions()) do
        copies[#copies + 1] = DebindPrivate.CopyOfAction(action);
    end
    return copies;
end

--- `CollectActionsForKey`, each row's `action` the copy of the stored one. The rows are new tables
--- of the caller's (`CollectActionsForKey`), so the field is replaced in place; `layerID` is the
--- layer that walk found the action in.
function DebindPrivate.CollectCopiesForKey(key, spec, arrivalID)
    local rows = DebindPrivate.CollectActionsForKey(key, spec, arrivalID);
    for i = 1, #rows do
        local row = rows[i];
        row.action = CopyOfStored(row.action, row.layerID);
    end
    return rows;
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
    -- No `layerID` is a list no layer loads (`PlaceArrived`), whose originals have no copy to tell.
    if (self.layerID ~= nil) then
        Pending[action] = self.layerID;
    end
end

function ProfileLayerProto:Remove(action)
    local removed = false;
    for i = 1, #self.actions do
        if (self.actions[i] == action) then
            tremove(self.actions, i);
            removed = true;
            Pending[action] = GONE;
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
        local action = records[i].action;
        action.seq = i;
        NoteKept(action);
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
--- (`SetKey`).
function ProfileLayerProto:PlaceInKeyGroup(action)
    action.seq = nil;
    if (action.key ~= nil) then
        action.seq = ARRIVAL_SEQ;
        self:RenumberKeyGroup(action.key, action.arrivalID);
    end
end

--- The key groups a set of edits reaches, each renumbered once when the set is done: renumbering
--- per action walks one group once per action, and it would take the arrival numbers away while
--- actions still to come need them to be ranked against.
---
--- **A group is the (key, arrivalID) pair in one layer**, as `RenumberKeyGroup` takes it: an arrival
--- on a key the reader already uses is a group of its own. `layer` is the one whose `actions` hold the
--- group.
local function NewKeyGroups()
    local byLayer = {};
    local groups = {};
    function groups.Add(layer, key, arrivalID)
        if (key == nil) then
            return;
        end
        local inLayer = byLayer[layer];
        if (inLayer == nil) then
            inLayer = {};
            byLayer[layer] = inLayer;
        end
        inLayer[key .. "/" .. tostring(arrivalID)] = { key = key, arrivalID = arrivalID };
    end
    function groups.Renumber()
        for layer, inLayer in pairs(byLayer) do
            for _, group in pairs(inLayer) do
                layer:RenumberKeyGroup(group.key, group.arrivalID);
            end
        end
    end
    return groups;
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
---
--- **A list or an action that is no table is passed over.** Only a hand makes one, and no login has
--- sanitized another character's list (`SanitizeUnloadedLayers`), so one would raise out of a rename or a
--- delete of every switch.
local function ForEachStoredAction(db, fn, charLayers)
    ForEachStoredList(db, function(list)
        for i = 1, luatype(list) == "table" and #list or 0 do
            if (luatype(list[i]) == "table") then
                fn(list[i]);
            end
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
---
--- **An action that is no table is passed over**, as in `ForEachStoredAction`. Every table above it is
--- one by now (`RepairStoredShapes`).
local function ForEachPendingAction(db, fn)
    local function walkSpecs(specTbl, guid)
        for spec = 0, MAX_STORED_SPEC do
            local list = specTbl[spec];
            for i = 1, #(list or {}) do
                if (luatype(list[i]) == "table") then
                    fn(list[i], guid);
                end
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
    if (layerInfo.spec and layerInfo.spec > NUM_SPEC_LAYERS) then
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
--- A cell whose layer this client does not load (a spec past `NUM_SPEC_LAYERS`) stays in the share.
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

--- A character's GUID as the client writes one (`Player-205-0A1B2C3D`), and nothing before or after it.
--- An owner out of a share code is somebody else's text, and a character with no entry in `characters`
--- is drawn by its key: markup let in around a GUID would be drawn as markup.
local CHARACTER_GUID = "^Player%-%d+%-%x+$";

--- The class file of the character `guid`, or nil where this account does not know it: no entry, as for
--- somebody else's character, or an entry with no class in it. **This character's is the client's**: its
--- entry is filled in only at PLAYER_LOGIN (`RefreshIdentity` in `Events.lua`).
local function KnownClassOf(guid)
    if (guid == DebindPrivate.playerGUID) then
        return Constants.PLAYER_CLASS;
    end
    local identity = DebindPrivate.GetCharacterIdentity(guid);
    return identity and identity.class;
end

--- Whether a row may be written at `switches[owner][class][spec]`, an address that may be somebody
--- else's. **The one place that is judged**, and it takes only what a login on this client reads: the
--- root, a class's cell at a layer that class has here, and the same under a character.
---
--- **A character is one class for good**, so where its class is known a row under another is refused. One
--- this account does not know is taken at the class the row came with: it may be a friend's, and nothing
--- here says otherwise.
---
--- **A class this client lacks is turned away here though the Storage tab shows its rows**
--- (`IsSwitchCellAddress` in `DebindStorage/Import.lua`), and so is a specialization with no layer: no
--- screen reaches such a row, and only deleting the switch would clear it. `UNKNOWN_CLASS` is no class
--- a character can be, so nothing is ever added to the rows that wait.
---
--- **Not `OverrideCell`'s to answer**: a layer key names no class for a character, and every GUID is
--- filed under this character's.
function DebindPrivate.TakesSwitchRowAt(owner, class, spec)
    if (owner == ACCOUNT_OWNER) then
        if (class == "GENERAL") then
            return spec == 0;
        end
    elseif (luatype(owner) ~= "string" or not strmatch(owner, CHARACTER_GUID)) then
        return false;
    else
        local known = KnownClassOf(owner);
        if (known ~= nil and known ~= class) then
            return false;
        end
    end
    local classID = DebindPrivate.PlayableClassID(class);
    -- A fraction would be a key no layer reads, and NaN one that raises at the write.
    return classID ~= nil and luatype(spec) == "number" and spec == floor(spec)
        and spec >= 0 and spec <= SpecLayerCount(classID);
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

--- Drops from `tbl` whatever is no table, and whatever stands under a key `isKey` refuses.
local function KeepTables(tbl, isKey)
    for key, value in pairs(tbl) do
        if (luatype(value) ~= "table" or not isKey(key)) then
            tbl[key] = nil;
        end
    end
end

local function IsString(key)
    return luatype(key) == "string";
end

local function IsNumber(key)
    return luatype(key) == "number";
end

--- The kind of value each field of a switch row holds. Every one of them may be missing, and a row without it
--- is one the readers know: the default answer, the value the character left, no expression yet.
local SWITCH_ROW_KINDS = { mode = "string", resetValue = "boolean", expr = "string" };

--- Takes out of `db.switches`, `db.states` and `db.pendingActions` what is not of the shape every walk
--- of them reads: a table that is none, a key of the wrong kind, and a switch row's field of the wrong kind.
--- **No build has written one**, so only a hand makes it, and one raises out of the load itself
--- (`PruneSwitchCells`), out of every rebuild (`ApplySwitchResets`, `BuildSwitchesSnippet`), and out of every
--- rename, delete and look at the account after it.
---
--- **Repaired here, once, rather than asked by each walk**: the one walk that forgets to ask stops the
--- whole addon for that account.
---
--- **Only the shape is judged.** An address no layer of this client has, a class still waited for
--- (`UNKNOWN_CLASS`), a name or an expression longer than its box takes: every build reads those, and
--- another client may have written them. They stay.
function DebindPrivate.RepairStoredShapes(db)
    for _, field in ipairs({ "switches", "states", "pendingActions" }) do
        if (luatype(db[field]) ~= "table") then
            db[field] = nil;
        end
    end

    KeepTables(db.switches or {}, IsString);
    for _, classes in pairs(db.switches or {}) do
        KeepTables(classes, IsString);
        for _, specs in pairs(classes) do
            KeepTables(specs, IsNumber);
            for _, cell in pairs(specs) do
                KeepTables(cell, Constants.IsSwitchName);
                for _, row in pairs(cell) do
                    for field, kind in pairs(SWITCH_ROW_KINDS) do
                        if (luatype(row[field]) ~= kind) then
                            row[field] = nil;
                        end
                    end
                end
            end
        end
    end

    KeepTables(db.states or {}, IsString);
    for _, state in pairs(db.states or {}) do
        for _, field in ipairs({ "switches", "CustomTargets" }) do
            if (luatype(state[field]) ~= "table") then
                state[field] = nil;
            end
        end
    end

    KeepTables(db.pendingActions or {}, IsString);
    for _, share in pairs(db.pendingActions or {}) do
        for _, field in ipairs({ ACCOUNT_OWNER, "character" }) do
            if (luatype(share[field]) ~= "table") then
                share[field] = nil;
            end
        end
        KeepTables(share[ACCOUNT_OWNER] or {}, IsString);
        for _, specTbl in pairs(share[ACCOUNT_OWNER] or {}) do
            KeepTables(specTbl, IsNumber);
        end
        KeepTables(share.character or {}, IsNumber);
    end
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

--- This character's `SpecLayerCount`, and which of those layers' specializations it is in: nil for
--- none, as in the initial specialization or in a class that has no such layers. For DebindUI, whose
--- model reads the client only through Debind.
function DebindPrivate.CharacterSpecLayers()
    local spec = C_SpecializationInfo.GetSpecialization() or 0;
    return NUM_SPEC_LAYERS, HasSpecLayers(spec) and spec or nil;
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
    local hasSpec = HasSpecLayers(spec);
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

--- Whether two switch rows, `{ mode, resetValue, expr }` each, are the same answer.
---
--- **A field is compared only under the answer that reads it**: the starting value under the manual
--- one, the expression under the expression one. A row keeps the expression it held under the answer it
--- left (`WriteSwitchAnswer`), and that decides nothing.
function DebindPrivate.SameSwitchAnswer(lhs, rhs)
    local mode = lhs.mode or SWITCH_DEFAULTS.mode;
    if (mode ~= (rhs.mode or SWITCH_DEFAULTS.mode)) then
        return false;
    elseif (mode == Constants.SWITCH_MODES.MANUAL) then
        return lhs.resetValue == rhs.resetValue;
    end
    return mode ~= Constants.SWITCH_MODES.EXPR or lhs.expr == rhs.expr;
end

--- Whether the row of `name` at `switches[owner][class][spec]` says what `row` says. By address and not
--- by layer key, so that another class's row and another character's can be asked about.
function DebindPrivate.HoldsSwitchRow(name, owner, class, spec, row)
    if (not DebindPrivate.Switches[name]) then
        return false;
    end
    local cell = CellAt(owner, class, spec);
    local mine = cell and cell[name];
    return mine ~= nil and DebindPrivate.SameSwitchAnswer(mine, row);
end

--- Writes one of the four answers at one layer. `layerKey` nil writes the root.
---
--- **Both fields, every time**, because the four are one axis: arriving from the expression answer
--- and setting only `resetValue` leaves a row that computes itself *and* claims to come up on.
---
--- **`expr` is left alone**, which is the other half of the same rule. It is not one of the four,
--- it is the words behind one of them, and a reader who tries the other three and comes back has
--- not asked to lose what they typed.
local function WriteSwitchAnswer(name, layerKey, mode, resetValue)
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

function DebindPrivate.SetSwitchAnswer(name, layerKey, mode, resetValue)
    local written = WriteSwitchAnswer(name, layerKey, mode, resetValue);
    if (written) then
        DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
    end
    return written;
end

--- The expression behind one row's expression answer, written on its own for the reason above:
--- picking the answer and saying what it computes are two gestures, and the box that asks the
--- second one can be reopened without going back through the first.
local function WriteSwitchExpression(name, layerKey, expr)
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

function DebindPrivate.SetSwitchExpression(name, layerKey, expr)
    local written = WriteSwitchExpression(name, layerKey, expr);
    if (written) then
        DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
    end
    return written;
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
    DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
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
            -- **The counter is how a screen showing switch values finds out.** It cannot be left
            -- to `SetSwitchValue`: the field is written here rather than through it, because a
            -- reset must not become the value this character remembers (section 4-9), and the restricted
            -- side's report of the same value turns back at that function's echo guard. Nor is the
            -- specialization event enough - the rebuild this runs in waits a frame after that event
            -- (`UpdateBindings.lua`'s `LATE`), and a screen redrawn on the event is a frame early.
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

--- Why no switch can be given the name typed: a locale key and what that text is formatted with, or nil
--- where one can. `CreateSwitch` and `RenameSwitch` refuse by it.
---
--- **A name that is only too long is told so.** The boxes stop at the limit, except the one that opened on
--- a longer name a profile holds already (`IsValidSwitchName`), and there the letters used are all allowed.
local function NewNameRefusal(name)
    if (not Constants.IsValidSwitchName(name)) then
        if (Constants.HasSwitchNameLetters(name)) then
            return "SWITCH_NAME_ERROR_TOO_LONG", Constants.MAX_SWITCH_NAME_LETTERS;
        end
        return "SWITCH_NAME_ERROR_INVALID";
    end
    if (DebindPrivate.Switches[strlower(name)]) then
        return "SWITCH_NAME_ERROR_TAKEN";
    end
end

--- Makes a switch under this name. Answers `true` **and the name it was filed under**, or `false`,
--- a locale key saying why it refused and what that text is formatted with. The refusal half is the
--- contract `RenameSwitch` has, and for the same reason: both are a reader typing a name into a box, and
--- the sentence they get back has to be about the name they typed.
---
--- **The name comes back because it is not always the one that went in.** The case is folded here,
--- and a caller that makes a switch in order to point something at it - a condition, an on/off/toggle
--- action's target - would otherwise hang that reference on the typed spelling. Nothing defines `$Burst`, so the action is marked and drops out of `KeyMap`
--- the moment it is made (`BINDING_ISSUE_UNDEFINED_SWITCH`), while the list shows the switch sitting there
--- under `$burst`.
---
--- **Creating is a user's doing**, here by a name typed and in `ImportSwitches` by a press on a
--- snapshot's switch, and nowhere else. Nothing is planted at
--- load (`BindDerivedTables`), so a row on disk means somebody made it. The alternative, making
--- one wherever a reference to the name turns up, is what section 9-3 of
--- `redesigning-custom-states.md` rules out: a switch the user deleted would come back on
--- the next login and the marked references to it would go quiet, which is the deletion being undone
--- by the thing that was supposed to report it.
---
--- **There is no count.** `GetOrCreateSwitchDefinition` stood here and refused every name outside
--- the built-in five, which was the whole of what kept a profile to five switches; stage 3c took
--- it out along with the menu that handed those five names out (section 6-C). What is left is the name
--- rule, which is not a limit but a shape: a name `ParseMacroText` cannot read is one the reader
--- could never type where the Switches tab tells them to (`IsValidSwitchName`).
--- **The name goes to lower case here, and `RenameSwitch` is the only other door that folds one**
--- (`ImportSwitches` takes no other: its rows are filed under the name as it came). A switch name
--- is read inside `[...]` beside the client's own macro options, and those do not care about case
--- -- `[Combat]` fires. Somebody who made `$ZZZ` and later types `[$zzz]` is typing the same name
--- as far as they are concerned, so two switches that differ only in case are two the reader cannot
--- tell apart in the list and cannot aim at reliably in a macro.
---
--- **Only the doors fold, not `ParseMacroText`.** No stored name is anything but lower case: free
--- names and this fold shipped together in 3.3, and before that the five slots were `$state1`..5.
--- What a body typed as `[$ZZZ]` cannot do is quietly find `$zzz`: an unfolded name nothing defines
--- is marked (`BINDING_ISSUE_UNDEFINED_SWITCH`).
function DebindPrivate.CreateSwitch(name)
    local why, limit = NewNameRefusal(name);
    if (why) then
        return false, why, limit;
    end
    name = strlower(name);

    DebindPrivate.Switches[name] = CopyTable(SWITCH_DEFAULTS);
    DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
    return true, name;
end

--- **The expression is written only with the expression answer**, the rule `SetSwitchAnswer` keeps:
--- a reader whose row computes itself and who takes another answer has not asked to lose what they
--- typed there.
---
--- **Neither write can refuse here**, so what they answer is not read: the switch stands (`ImportSwitchRow`
--- found it), a key `GetSwitchLayerKey` names is a class or a GUID, a colon and the specialization,
--- which `OverrideCell` always reads and makes the cell of, and the expression goes on the row the answer
--- has just written.
local function WriteSwitchRow(name, layerKey, row)
    WriteSwitchAnswer(name, layerKey, row.mode, row.resetValue);
    if (row.mode == Constants.SWITCH_MODES.EXPR) then
        WriteSwitchExpression(name, layerKey, row.expr);
    end
end

--- Writes `row`, a switch row of a snapshot, on this character's layer `layerID`, and answers `true` and
--- what the layer held before it: the mode, the starting value and the expression, all nil where it had
--- no row. Nothing undoes the write, so that answer is what the reader can set it back by. `false` where
--- nothing was written, with the reason where the reader can do something about it. One row at a time,
--- wherever the reader points it (`importing-switches-row-by-row.md` 2-1).
---
--- **A layer with no key is no place to write, and nil is the root's key**: a character layer
--- answers nil while there is no `playerGUID`, and taken as is, the row would land on the account-wide
--- definition.
---
--- **A switch I lack is not made here.** Made from one row it would have a name, and a switch with a
--- name can no longer be brought whole (`ImportSwitches`): the sender's other rows would be left with no
--- way in but one at a time.
function DebindPrivate.ImportSwitchRow(name, layerID, row)
    local layerKey;
    if (layerID ~= 1) then
        layerKey = DebindPrivate.GetSwitchLayerKey(layerID);
        if (layerKey == nil) then
            return false;
        end
    end
    if (DebindPrivate.Switches[name] == nil) then
        return false, "SWITCH_MISSING";
    end
    local mode, resetValue, expr = DebindPrivate.GetSwitchAnswerAt(name, layerKey);
    WriteSwitchRow(name, layerKey, row);
    DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
    return true, mode, resetValue, expr;
end

--- Makes every switch `rows` names, out of those rows alone, each at the address it carries: a list of
--- `{ name, owner, class, spec, row }`, holding a root row for every name. Which switches come, and what
--- stands in for a root the source lacks, is the caller's to have decided (`PlanSwitch` in
--- `DebindStorage/Preview.lua`).
---
--- **All of them or none.** Whatever can refuse or raise comes ahead of the first row: the rows are
--- judged, then copied, then every cell is made, and what is left is assignments. A row that is refused
--- here is the caller's defect and raises.
---
--- **A row goes in whole, the expression under any answer too**, which is where this parts from
--- `WriteSwitchRow`: there is no row of mine under it whose words would be lost.
function DebindPrivate.ImportSwitches(rows)
    local rooted = {};
    for _, entry in ipairs(rows) do
        local name = entry.name;
        if (not Constants.IsValidSwitchName(name) or name ~= strlower(name) or DebindPrivate.Switches[name] ~= nil) then
            error("ImportSwitches: " .. tostring(name) .. " is no name a switch can be made under", 2);
        end
        if (not DebindPrivate.TakesSwitchRowAt(entry.owner, entry.class, entry.spec)) then
            error("ImportSwitches: a row of " .. name .. " at an address that takes none", 2);
        end
        if (entry.owner == ACCOUNT_OWNER and entry.class == "GENERAL") then
            rooted[name] = true;
        end
    end
    local writes = {};
    for i, entry in ipairs(rows) do
        if (not rooted[entry.name]) then
            error("ImportSwitches: " .. entry.name .. " comes with no root", 2);
        end
        local row = entry.row;
        writes[i] = { name = entry.name,
            row = { mode = row.mode or SWITCH_DEFAULTS.mode, resetValue = row.resetValue, expr = row.expr } };
    end
    for i, entry in ipairs(rows) do
        writes[i].cell = CellAt(entry.owner, entry.class, entry.spec, true);
    end
    for _, write in ipairs(writes) do
        write.cell[write.name] = write.row;
    end
    DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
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

--- Every switch a press of this action works: an on/off/toggle action's target, or what a macro
--- body's `/click DebindSwitch` lines name. `action` may be a binding, which has the same `type` and
--- `value`: the rebuild registers by this what a press works (`BuildKeyRecord`).
local function ForEachSwitchWorkedByAction(action, fn)
    if (luatype(action.value) ~= "string") then
        return;
    end
    if (Constants.SETSWITCH_MODES[action.type]) then
        fn(action.value);
    elseif (action.type == Constants.MACROTEXT) then
        -- **Answering nothing is what keeps this walking.** `ForEachClickedSwitch` hands back the
        -- first answer it gets, so a collector that returned a value would stop at line one.
        DebindPrivate.ForEachClickedSwitch(action.value, function(clicked)
            fn(clicked);
        end);
    end
end
DebindPrivate.ForEachSwitchWorkedByAction = ForEachSwitchWorkedByAction;

--- Every switch the conditions in `text`, a macro body or a switch's expression, name. `fn` may be
--- handed one name more than once.
local function ForEachSwitchReadIn(text, fn)
    local _, args = DebindPrivate.ParseMacroText(text);
    for i = 1, (args and #args or 0) do
        local arg = args[i];
        if (arg.type == Constants.MACROTEXT_ARG_SWITCH) then
            fn(arg.name);
        end
    end
end
DebindPrivate.ForEachSwitchReadIn = ForEachSwitchReadIn;

--- Every switch name this action holds, in the four places one can be named.
---
--- A condition key, an on/off/toggle target, and a macro body twice over: the conditions in it, and
--- the `/click DebindSwitch ...` line [Convert to macro text] writes an on/off/toggle action out as.
--- Both halves of the body are asked through the same doors the issue check uses, so what is
--- reported here is exactly what is marked there.
---
--- **One grammar, every reader**, the storage addon included: `BuildSwitchCells` in `Export.lua`
--- decides by it which switches travel with an action. A second walk that misses one of the places
--- raises nothing here, and the action arrives in somebody else's profile without its switch.
--- `fn` may be handed one name more than once.
local function ForEachSwitchInAction(action, fn)
    local conditions = action.conditions;
    if (conditions) then
        for key in pairs(conditions) do
            if (strsub(key, 1, 1) == "$") then
                fn(key);
            end
        end
    end
    ForEachSwitchWorkedByAction(action, fn);
    if (action.type == Constants.MACROTEXT and luatype(action.value) == "string") then
        ForEachSwitchReadIn(action.value, fn);
    end
end
DebindPrivate.ForEachSwitchInAction = ForEachSwitchInAction;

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

--- How many actions, pending ones and every character's included, already use the name typed for a
--- switch to be made or renamed: naming it is what brings them back
--- (`BINDING_ISSUE_UNDEFINED_SWITCH`). The name is folded as `CreateSwitch` folds it. 0 where that
--- write would refuse the name, which is a refusal to tell and nothing to ask about.
function DebindPrivate.CountActionsAwaitingSwitch(typed)
    if (not Constants.IsValidSwitchName(typed)) then
        return 0;
    end
    local name = strlower(typed);
    if (DebindPrivate.Switches[name]) then
        return 0;
    end
    local account, _, _, pendingHere, pendingElsewhere = DebindPrivate.CountSwitchReferences(name);
    return account + pendingHere + pendingElsewhere;
end

--- The layer the account-wide row is drawn as, which is `LAYER_INFOS`' first.
local GENERAL_LAYER_ID = 1;

--- Where a layer sits in `LAYER_INFOS`, **without `GetLayerID`'s assertion**. That one refuses a
--- specialization index this class does not have, and stored data holds them: an add places only this
--- class's account cells and this character's, within the class's count (since v4.2), but v3.3 to v4.1.x
--- placed into another class's account cells, and an account cell past the count could be placed
--- before `ImportAddress` held it to the count. This walk reads every slot there is.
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

    -- What is no table is passed over, as in `ForEachStoredAction`.
    local function walkLayer(layerTbl, layerID, kind, key)
        for i = 1, luatype(layerTbl) == "table" and #layerTbl or 0 do
            local action = layerTbl[i];
            if (luatype(action) ~= "table") then
                -- Nothing to count.
            elseif (not action.arrivalID) then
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

    -- The walk goes to `MAX_STORED_SPEC` for the tallies. A spec past `MAX_SPEC` has no layer this
    -- character can open, so `LayerIDAt` answers nil for it and it is counted, not listed.
    --
    -- **The layer ID is the only thing being this character's decides.** Which tally the rows land in is the
    -- owner's or the class's either way: this character's own class layers are the class's rows.
    ForEachStoredList(db, function(list, owner, class, spec)
        if (owner ~= ACCOUNT_OWNER) then
            walkLayer(list, owner == playerGUID and LayerIDAt(spec, true) or nil, "characters", owner);
        elseif (class == "GENERAL") then
            walkLayer(list, GENERAL_LAYER_ID, "general");
        else
            walkLayer(list, class == Constants.PLAYER_CLASS and LayerIDAt(spec, false) or nil,
                "classes", class);
        end
    end, charLayers, playerGUID);

    ForEachPendingAction(db, function(action)
        forEachPendingName(action, function(entry)
            entry.pendingElsewhere = entry.pendingElsewhere + 1;
        end);
    end);

    local function addExpr(owner, expr, layerID, kind, key)
        if (luatype(expr) ~= "string") then
            return;
        end
        -- **One expression is one place, the same rule the actions go by.** A name that appears in
        -- two clauses of it (`[$burst,combat][$burst,stealth]`) is one arg apiece out of the
        -- parser, and one row to go and edit.
        wipe(named);
        ForEachSwitchReadIn(expr, function(name)
            if (name == owner or named[name]) then
                return;
            end
            named[name] = true;

            local entry = entryFor(name);
            if (layerID) then
                entry.exprs[#entry.exprs + 1] = { name = owner, layerID = layerID };
            end
            local bucket = bucketFor(entry, kind, key);
            bucket.exprs = bucket.exprs + 1;
        end);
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

--- `RenameSwitchInMacroText`, and whether what comes out still reads `oldName`: a bracket that asks
--- the opposite of `newName` keeps both (`renameInGroup`, `MacroText.lua`). Read with the grammar that
--- marks the text, not taken from the rewrite.
local function RenameSwitchInText(text, oldName, newName)
    local renamed, leavesTerm = DebindPrivate.RenameSwitchInMacroText(text, oldName, newName), false;
    if (strfind(renamed, oldName, 1, true)) then
        ForEachSwitchReadIn(renamed, function(name)
            leavesTerm = leavesTerm or name == oldName;
        end);
    end
    return renamed, leavesTerm;
end

--- The three places in one action a switch name is rewritten: a condition key, an on/off/toggle
--- target, and a macro body (both its conditions and its `/click DebindSwitch` lines). **Worked out
--- here and written by `RenameSwitchInAction`**, so that what a rename or a merge is asked about
--- beforehand (`CountOpposites`) is what it then does.
---
--- Answers whether the condition key moves, the value the action comes out with, and whether a term is
--- left on `oldName`: a place that already asks the opposite of `newName` keeps both, for the reason
--- `renameInGroup` (`MacroText.lua`) gives. One that asks the same of both comes out with one term.
local function PlanSwitchRename(action, oldName, newName)
    local conditions = action.conditions or {};
    local held, already = conditions[oldName], conditions[newName];
    local movesKey = held ~= nil and (already == nil or already == held);
    local leavesTerm = held ~= nil and not movesKey;

    local value = action.value;
    if (Constants.SETSWITCH_MODES[action.type] and value == oldName) then
        value = newName;
    elseif (action.type == Constants.MACROTEXT and luatype(value) == "string") then
        local leavesInText;
        value, leavesInText = RenameSwitchInText(value, oldName, newName);
        leavesTerm = leavesTerm or leavesInText;
    end
    return movesKey, value, leavesTerm;
end

--- Returns whether anything was written.
local function RenameSwitchInAction(action, oldName, newName)
    local movesKey, value = PlanSwitchRename(action, oldName, newName);
    local wrote = movesKey or value ~= action.value;
    if (movesKey) then
        action.conditions[newName] = action.conditions[oldName];
        action.conditions[oldName] = nil;
    end
    action.value = value;
    return wrote;
end

--- The answers of two parts of one operation, as the one it gives `ProfileWritten`. Either may be
--- nil (it wrote nothing) or `NOTHING_TO_REBUILD`.
local function JoinKinds(kinds, more)
    if (more == nil) then
        return kinds;
    elseif (kinds == nil) then
        return more;
    elseif (more == Constants.NOTHING_TO_REBUILD) then
        return kinds;
    elseif (kinds == Constants.NOTHING_TO_REBUILD) then
        return more;
    end
    return bor(kinds, more);
end

--- Every action that can name a switch: every stored layer, and every character's pending actions,
--- waiting or merged into this session's layers.
local function ForEachActionOfAccount(fn)
    ForEachStoredAction(DebindPrivate.db.global, fn, DebindPrivate.db.charLayers);
    ForEachPendingAction(DebindPrivate.db.global, fn);
end

--- `RenameSwitchInAction` over every action that can name a switch.
---
--- Answers `ActionsWritten` for what it rewrote in a loaded layer: that is a write of actions of its
--- own (the sanitize removes through `FindLayerID` and so reaches loaded layers only), and the only
--- part of it a rebuild reads. Nothing runs after the rest, and nothing has to: a rename moves a
--- condition key, a value and names inside macro text, merges included, so an action already
--- sanitized (`SanitizeUnloadedLayers`, or that character's login) stays sanitized, and one not yet
--- sanitized waits for whichever of those comes first.
local function RenameSwitchEverywhere(oldName, newName)
    local loaded = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            loaded[action] = true;
        end
    end

    local written = {};
    ForEachActionOfAccount(function(action)
        if (RenameSwitchInAction(action, oldName, newName) and loaded[action]) then
            written[#written + 1] = action;
        end
    end);
    return DebindPrivate.ActionsWritten(written);
end

--- Every row a switch answers by, handed to `fn(name, row)`: the root's, and those of every override
--- cell, the waiting ones (`UNKNOWN_CLASS`) included.
local function ForEachSwitchRow(fn)
    for name, definition in pairs(DebindPrivate.Switches) do
        fn(name, definition);
    end
    ForEachOverrideCell(function(cell)
        for name, row in pairs(cell) do
            fn(name, row);
        end
    end);
end

--- What naming `oldName` `newName` makes of every row's expression, with nothing written yet: a list of
--- `{ row, expr }`, and the set of switches whose expression keeps `oldName` because it asks opposite
--- things of the two. **The write goes by this list** (`WriteExpressionRenames`), so the rows judged and
--- the rows written are one walk's.
---
--- **Only an expression that is the row's answer is in that set**: a row keeps the one it held under an
--- answer it left, which decides nothing and is not marked.
---
--- `leaving` is a switch about to be deleted with its rows, which are neither judged nor written.
---
--- **`newName`'s own rows are not written.** A merge comes here with some only where they stand on another
--- answer (`GetMergeRefusal`). Rewritten, such an expression would call its own switch, which reads as on
--- (`EmitMacroTextArg`) the day the reader goes back to that answer, with nothing marked. Left on `oldName`,
--- it is marked then.
---
--- **How long an expression comes out is not asked.** Nothing that reads one stops at a length, and the box
--- it is edited in opens wide enough for it (`SwitchExpressionLetterLimit`).
local function PlanExpressionRenames(oldName, newName, leaving)
    local plan, opposed = {}, {};
    ForEachSwitchRow(function(name, row)
        if (name == leaving or name == newName or row.expr == nil) then
            return;
        end
        local expr, leavesTerm = RenameSwitchInText(row.expr, oldName, newName);
        if (leavesTerm and row.mode == Constants.SWITCH_MODES.EXPR) then
            opposed[name] = true;
        end
        if (expr ~= row.expr) then
            plan[#plan + 1] = { row = row, expr = expr };
        end
    end);
    return plan, opposed;
end

local function WriteExpressionRenames(plan)
    for _, write in ipairs(plan) do
        write.row.expr = write.expr;
    end
end

--- Whether an expression of the switch `name`, in any row and under any answer, calls `called`.
local function CallsInAnyRow(name, called)
    local found = false;
    ForEachSwitchRow(function(owner, row)
        if (owner == name and row.expr ~= nil) then
            ForEachSwitchReadIn(row.expr, function(named)
                found = found or named == called;
            end);
        end
    end);
    return found;
end

--- Why `RenameSwitch` would refuse to name the switch `name` what was typed: a locale key and what that
--- text is formatted with, or nil where it would take it. **The write refuses by this and by nothing else**,
--- so a caller that asks the reader something first can ask here before it does.
---
--- **A name the switch's own expression already calls is refused, under any answer.** The switch would come
--- to call itself, which reads as on (`EmitMacroTextArg`), and nothing could mark it: the text is the one the
--- reader wrote, and the name in it has only now become this switch's. An expression that calls the switch
--- by the name it has goes on doing so and is not refused.
function DebindPrivate.GetRenameRefusal(name, typed)
    if (not DebindPrivate.Switches[name]) then
        return "SWITCH_RENAME_ERROR_GONE";
    end
    -- **Case first, then whether it moved, then shape.** Changing only the case of a name is no move
    -- to a free name (`CreateSwitch` says why the case is folded at all), and the name a switch has
    -- already is not a new one: a stored name may be past the limit new ones are held to.
    local newName = luatype(typed) == "string" and strlower(typed) or typed;
    if (newName == name) then
        return nil;
    end
    local why, limit = NewNameRefusal(newName);
    if (why) then
        return why, limit;
    end
    if (CallsInAnyRow(name, newName)) then
        return "SWITCH_RENAME_ERROR_CALLS_NAME", name, newName;
    end
end

--- Renames a switch, **and rewrites every reference to it**. Answers `true` and the name the switch
--- is filed under now (the case is folded, as `CreateSwitch` does), or `false` and what
--- `GetRenameRefusal` answers, with nothing written.
---
--- **The rename is the five rewrites.** The definition moving is the easy part; a name is written
--- down in five other kinds of place, and one missed leaves a condition that never matches or a
--- macro clause that quietly stopped being a clause (`redesigning-custom-states.md` section 3):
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
--- **One term stays on the old name**: one whose place already asks the opposite of the new name,
--- which an action or an expression can do while nothing defines that name (`PlanSwitchRename`).
--- `CountRenameOpposites` answers how many beforehand.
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
    local why, arg1, arg2 = DebindPrivate.GetRenameRefusal(oldName, newName);
    if (why) then
        return false, why, arg1, arg2;
    end
    newName = strlower(newName);
    if (newName == oldName) then
        return true, newName;
    end

    -- **Every row, not only the root's.** A layer override carries an expression of its own,
    -- and one left behind is the quietest failure this function has: the switch computed from
    -- the old name bakes to `known:0` **on that one tab**, so it works everywhere the reader is
    -- likely to look and is false in the one place they set it up for.
    local expressions = PlanExpressionRenames(oldName, newName);
    local actionsKind = RenameSwitchEverywhere(oldName, newName);
    WriteExpressionRenames(expressions);

    -- **Every cell, the waiting ones included** (`UNKNOWN_CLASS`). The rows are filed by the
    -- switch's name, so a cell left out keeps a row under the old name, and the character it
    -- belongs to brings it back as a switch nothing defines once its class is known.
    ForEachOverrideCell(function(cell)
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

    DebindPrivate.Switches[newName] = DebindPrivate.Switches[oldName];
    DebindPrivate.Switches[oldName] = nil;
    MoveAppliedAnswer(oldName, newName);
    DebindPrivate.ProfileWritten(JoinKinds(Constants.REBUILD.SWITCHES, actionsKind));
    return true, newName;
end

--- `DeleteSwitch` without announcing it, which `MergeSwitch` is made of.
local function RemoveSwitch(name)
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
    return true;
end

--- Why `MergeSwitch` would refuse the two, or nil where it would take them. **The write refuses by this and
--- by nothing else**, as `RenameSwitch` does by `GetRenameRefusal`:
---
---   * `SWITCH_RENAME_ERROR_GONE`: one of the two is not there. The same name given twice has no
---     other switch to go into and is answered the same
---   * `SWITCH_MERGE_USES_THIS`: the expression the winner is worked out from calls the loser
---     (`SwitchesCallingInExpression`)
function DebindPrivate.GetMergeRefusal(loser, winner)
    if (loser == winner or not DebindPrivate.Switches[loser] or not DebindPrivate.Switches[winner]) then
        return "SWITCH_RENAME_ERROR_GONE";
    end
    if (DebindPrivate.SwitchesCallingInExpression(loser)[winner]) then
        return "SWITCH_MERGE_USES_THIS";
    end
end

--- Merges `loser` into `winner` and deletes `loser` (`resolving-switches-on-accept.md` 6-6, 6-7).
---
--- **Everything that called `loser` calls `winner`**, in the places `RenameSwitch` rewrites. Where
--- one place already names both -- one condition table, one bracket of a macro body -- and asks the
--- same of them, one term is left. Where it asks opposite things, the loser's term stays and the action
--- stands marked (`PlanSwitchRename`): with the term gone it would fire where the reader said it must
--- not (`CountMergeOpposites` answers how many beforehand).
---
--- Answers `true`, or `false` and what `GetMergeRefusal` answers, with nothing written.
---
--- **The winner's rows stand as they are.** A layer only the loser had a row on is not filled from
--- it: whoever kept `winner` wants what it does now kept, and filling would change it on that layer
--- (owner). The loser's rows and remembered values go with it (`DeleteSwitch`). That holds for an
--- expression one of them keeps under another answer: one that calls the loser goes on naming it
--- (`PlanExpressionRenames`).
---
--- Pending actions are rewritten too, every character's, for the reason `RenameSwitch` gives.
function DebindPrivate.MergeSwitch(loser, winner)
    local why = DebindPrivate.GetMergeRefusal(loser, winner);
    if (why) then
        return false, why;
    end
    local expressions = PlanExpressionRenames(loser, winner, loser);

    local actionsKind = RenameSwitchEverywhere(loser, winner);
    WriteExpressionRenames(expressions);
    RemoveSwitch(loser);
    DebindPrivate.ProfileWritten(JoinKinds(Constants.REBUILD.SWITCHES, actionsKind));
    return true;
end

--- The other switches worked out from an expression that calls `name`, in any row, as a set of names:
--- those `name` cannot be merged into (`GetMergeRefusal`), since the switch would come to call itself. **An
--- expression a row keeps under another answer is not asked**: it decides nothing, and a target refused over
--- it would be refused over a text the reader cannot see.
function DebindPrivate.SwitchesCallingInExpression(name)
    local calling = {};
    ForEachSwitchRow(function(owner, row)
        if (owner ~= name and row.mode == Constants.SWITCH_MODES.EXPR and row.expr ~= nil) then
            ForEachSwitchReadIn(row.expr, function(named)
                if (named == name) then
                    calling[owner] = true;
                end
            end);
        end
    end);
    return calling;
end

--- What naming `oldName` `newName` would leave marked because one place in it asks opposite things of the
--- two: how many actions, pending ones and every character's included, and the names of the switches whose
--- expression does, sorted. `leaving` is `PlanExpressionRenames`'.
local function CountOpposites(oldName, newName, leaving)
    local count = 0;
    ForEachActionOfAccount(function(action)
        local _, _, leavesTerm = PlanSwitchRename(action, oldName, newName);
        if (leavesTerm) then
            count = count + 1;
        end
    end);
    local _, opposed = PlanExpressionRenames(oldName, newName, leaving);
    local names = {};
    for name in pairs(opposed) do
        names[#names + 1] = name;
    end
    table.sort(names);
    return count, names;
end

--- `CountOpposites` of merging `loser` into `winner`.
function DebindPrivate.CountMergeOpposites(loser, winner)
    return CountOpposites(loser, winner, loser);
end

--- `CountOpposites` of renaming the switch `oldName` to the name typed, which is folded as `RenameSwitch`
--- folds it. None where that write would refuse the name or has nothing to move.
function DebindPrivate.CountRenameOpposites(oldName, typed)
    if (DebindPrivate.GetRenameRefusal(oldName, typed) or strlower(typed) == oldName) then
        return 0, {};
    end
    return CountOpposites(oldName, strlower(typed));
end

--- Deletes a switch. **References to it are left where they are.**
---
--- That is the decision and not an omission: a reference to a switch nothing defines is marked, and
--- the mark is how the user finds the places they have to go and fix. Four of the five kinds are in
--- an action and are marked with `BINDING_ISSUE_UNDEFINED_SWITCH`; the fifth is another switch's `expr`, which is
--- in no action at all and is marked on the switch instead (`GetUndefinedSwitchInExpr`).
--- Rewriting them here would delete parts of actions the user never asked to lose, and doing it
--- silently would be worse than the mark (section 9-3 of `redesigning-custom-states.md` turns the
--- same argument the other way round: a reference must not resurrect a definition either).
---
--- **The remembered values and every override row go**, because they are this switch's and
--- nothing else's. Leaving them would hand them to the next switch that happens to take the name,
--- the waiting cells (`UNKNOWN_CLASS`) included.
function DebindPrivate.DeleteSwitch(name)
    if (not RemoveSwitch(name)) then
        return false;
    end
    DebindPrivate.ProfileWritten(Constants.REBUILD.SWITCHES);
    return true;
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
--- used to mean "remember what the character who logged out last left" (section 5 of
--- `redesigning-custom-states.md`). Keyed by name because that is what everything asking
--- for a switch says, and because the five numbers stopped being the whole list.
---
--- **Nothing is created.** A row is a switch somebody made; five empty ones were being planted on
--- every load, which put a row under a name the user never touched and would have filled section 6-B's
--- list with blanks for people who have never used the feature
--- (`redesigning-custom-states.md` section 9-3). A definition is made by a reader naming one
--- (`CreateSwitch`) or bringing one in out of a snapshot (`ImportSwitches`), and `MigrateSwitches`
--- cleared out the untouched ones once.
function DebindPrivate.BindDerivedTables()
    local db = DebindPrivate.db.global;

    db.options = db.options or {};
    DebindPrivate.EnsureOptionsShape(db.options);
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

--- The empty profile `StandDown` hands out, attached to nothing that is saved; `BindDerivedTables`
--- gives it its options and switches. One function because the in-game kit runs a run on one too
--- (`Kit/Harness.lua`, `SetIsolated`), so the two cannot part.
function DebindPrivate.NewDetachedProfile()
    return {
        global = { layers = {}, characters = {}, states = {}, migrated = {} },
        char = {},
        charState = { switches = {} },
        charLayers = {},
    };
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
    DebindPrivate.db = DebindPrivate.NewDetachedProfile();
    DebindPrivate.BindDerivedTables();
    DebindPrivate.LoadProfile();
end

--- Whether the reader chose to keep this profile as it is after this same build failed to raise it
--- (`HoldFailedMigration`). Then the ladder is not run again: it would fail the same way, and the
--- reader has already said to keep it.
---
--- **Keyed on the version and the stored `dbver`**, so a different build (the fix, or the last one
--- that worked) tries again with nothing for the reader to undo. A development build never holds:
--- its version label does not move between edits, and a fix would stay held.
local function IsMigrationHeld(dbver)
    local hold = _G.DebindMigrationVars;
    return not Constants.DEBUG and type(hold) == "table"
        and hold.version == DebindPrivate.GetVersionLabel() and hold.dbver == dbver;
end

--- Keeps a profile this build failed to raise as it is. What it records lives outside `DebindVars`,
--- which stays exactly as it was (`StandDown`).
function DebindPrivate.HoldFailedMigration()
    _G.DebindMigrationVars = { version = DebindPrivate.GetVersionLabel(), dbver = _G.DebindVars.dbver };
end

--- Wipes everything this account saved and reloads. The answer to a profile this build cannot
--- read, whether it is newer (`HandleNewerProfileReset`) or failed to raise (`migrationFailed`).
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
    if (DebindPrivate.profileIsNewer) then
        StandDown();
        return;
    end

    -- **An old profile is raised on a copy**, and the stored one is swapped for it only once the
    -- whole ladder has run (`TryMigrateDB`). `DebindUIVars` goes along because a step writes there. It is
    -- never made here: what the window keeps is DebindUI's own saved variable, and this one is only the
    -- table an older build left for DebindUI to read once (`DebindUI/UIVars.lua`).
    local uiVars = _G.DebindUIVars;
    local raising = (db.dbver ~= nil and db.dbver < Constants.DB_VERSION);
    if (raising and IsMigrationHeld(db.dbver)) then
        DebindPrivate.migrationFailed = true;
        StandDown();
        return;
    end
    if (raising) then
        db = CopyTable(db);
        uiVars = type(uiVars) == "table" and CopyTable(uiVars) or nil;
    end

    db.dbver = db.dbver or Constants.DB_VERSION;

    --- The changelog number this account has read. A `Constants.CHANGELOG_VERSION` above it is a
    --- page this account has not been shown (`showing-the-changelog-on-login.md`). The login asks for
    --- the page while the number is behind (`ShowChangelogIfUnread`), and the help window raises it
    --- once the page is on screen (`MarkChangelogSeen`).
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
    if (raising) then
        if (not DebindPrivate.TryMigrateDB(db, uiVars)) then
            DebindPrivate.migrationFailed = true;
            StandDown();
            return;
        end
        _G.DebindVars = db;
        _G.DebindUIVars = uiVars;
        _G.DebindMigrationVars = nil;
    end

    -- After the ladder, which is what makes these shapes, and ahead of everything below, which reads them.
    -- Not reached by a profile this build stands down over: that one is left as it was found.
    DebindPrivate.RepairStoredShapes(db);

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
    db.options = db.options or {};
    DebindPrivate.EnsureOptionsShape(db.options);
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
    return DebindPrivate.OptionAtLogin("addonFrames", addon);
end

--- Whether the frames of an addon we know no name for are ours to take. **One cell beside the two
--- tables and not a row inside `addons`**, because a name reserved there is a name some addon's
--- folder may have.
function DebindPrivate.TakesOtherAddonFrames()
    return DebindPrivate.OptionAtLogin("otherAddonFrames");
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

    DebindPrivate.DisplayMessage(format(L["NEWER_PROFILE_RESET_PROMPT"], L["STORAGE_TITLE"]), ERROR_COLOR:GetRGBA());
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

--- Takes the setting `field` off `container` (an action, or its `conditions`) and, when `lost` is given,
--- names it there, by the field's own name. **Every setting a write takes goes through here**, so that what
--- the write takes and what `ReplaceLosses` tells the reader are the same lines; a setting cleared any
--- other way is one the reader is not told of, which `replace_spec` goes red on. A field the reader never
--- set (`resolvedSpellID`, `formerly`, the entry's own `name` and `icon`) is cleared plainly and not named.
--- Nothing is named for a field that held nothing.
local function DropSetting(container, field, lost)
    if (container[field] == nil) then
        return;
    end
    container[field] = nil;
    if (lost) then
        lost[#lost + 1] = field;
    end
end

--- `DropSetting` for the pinned rank, which goes either way and is named only where it is read
--- (`PinnedSpellOf`): elsewhere no menu shows it, so the question would name a setting the reader
--- cannot find.
local function DropPin(action, lost)
    DropSetting(action, "pinnedSpell", DebindPrivate.PinnedSpellOf(action) ~= nil and lost or nil);
end

--- Drops what only some types read from an action of any other type. Left, such a field rides every
--- export, so it goes when the type changes rather than at the next logout. `lost` is `DropSetting`'s:
--- the load passes none.
---
--- **Each field is kept wherever its type holds it**, so a type that holds the field keeps the
--- reader's answer across a change: a dispel replaced by a resurrection keeps `skipWhenUnusable`.
--- `resolvedSpellID` asks the value as well, since only a name is resolved. **One value is moved
--- rather than dropped**: a `known` of `true` on a spec-resolved type becomes `skipWhenUnusable`, and
--- is not named as lost, since the reader's answer is still there.
local function DropFieldsTheTypeCannotHold(action, lost)
    local specResolved = Constants.SPEC_RESOLVED_TYPES[action.type];
    local conditions = action.conditions;
    if (luatype(conditions) == "table") then
        -- **Known Spell is a spell's condition alone**, so on any other type a `known` is one nobody can
        -- have meant (`making-known-a-spell-name.md`). The binding drops it (`FillBinding`), and the
        -- action would still carry it.
        --
        -- **A spec-resolved type is asked about the spell its specialization resolves to**, so a name
        -- pinned there removes the reason to use the type (§5 of that document) and no menu offers one
        -- to pin. Only `true` was ever meant on them, and it moves to `skipWhenUnusable`, which took its
        -- row there and reads the same (`FillBinding`). Left, that row would say Off over an action that
        -- hands the key on.
        if (conditions.known ~= nil and action.type ~= Constants.SPELL) then
            if (specResolved and conditions.known == true) then
                action.skipWhenUnusable = true;
                conditions.known = nil;
            else
                DropSetting(conditions, "known", lost);
            end
        end
        PruneConditions(action);
    end
    if (not specResolved) then
        DropSetting(action, "skipWhenUnusable", lost);
    end
    if (action.type ~= Constants.RESURRECT) then
        DropSetting(action, "noTargetMassRez", lost);
        DropSetting(action, "battleRezOutOfCombat", lost);
    end
    if (action.type ~= Constants.SPELL) then
        DropPin(action, lost);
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
---
--- **It renumbers `seq` and rewrites fields of the stored actions without ending in `ProfileWritten`,
--- so the copies handed out by `CopyOfAction` are not told.** That holds because no `UpdateActions`
--- can follow it: it runs at login, before DebindUI loads, and at logout, after the last one. Copies
--- may still be held at logout. Called anywhere else it leaves a held copy with the old `seq`, and
--- the next `UpdateActions` over it raises on a `seq` the UI never changed.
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
--- account cells of a class nobody plays, and this character's cells past `NUM_SPEC_LAYERS`. Those are
--- cleaned here and nowhere else. What it costs: a build whose sanitize is wrong reaches every
--- character the first time the Storage tab is opened, not only the ones logged in on it.
---
--- **A cell that is no table is passed over**, as `BuildAccountPayload` passes over it: only a hand
--- makes one, and raising here would leave the whole account unviewable over one alt's cell.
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
--- they write this changes nothing (`sanitizing-actions-with-one-function.md` section 2-2).
---
--- **Renumbering stays with the writer, and nothing taken out here leaves a gap to close.**
--- `SanitizeAction` turns a table down only for an `arrivalID` that is no number, and a group is
--- `(key, arrivalID)` by equality (`RenumberKeyGroup`). So whatever else is in the group of one taken
--- out holds the same broken value, and the same check takes it out wherever it came in: at load
--- (`SanitizeLoadedLayers`), or here after the write that put it there. A gap can open only in the
--- group the action sat in before a writer gave it that value, and only the writer knows which group
--- that was.
---
--- Answers the set of actions it took out of their layers, or nil when it took none.
function DebindPrivate.SanitizeWrittenActions(actions)
    local removed;
    for i = 1, #actions do
        local action = actions[i];
        if (not DebindPrivate.SanitizeAction(action)) then
            local _, layer = DebindPrivate.FindLayerID(action);
            if (layer and layer:Remove(action)) then
                removed = removed or {};
                removed[action] = true;
            end
        end
    end
    return removed;
end

--- **The way a write of actions finishes**: what it wrote is sanitized, and the answer is the kind it
--- hands `ProfileWritten`: `DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(written))`.
---
--- **It answers for the actions still in place, by where they are now.** Only an action in a loaded
--- layer is one a rebuild reads. One in no loaded layer may sit in another character's or another
--- class's cell, which the Storage tab's live row draws, so the write is still announced; it asks
--- for no rebuild (`NOTHING_TO_REBUILD`). That is also the answer for a table in no layer at all,
--- which costs an announcement and loses nothing. The loaded layers are asked of
--- `EnumerateAllProfileLayers`, as `PlaceArrived` asks them, once for the whole set.
---
--- **An empty set is nil: the write wrote nothing, and `ProfileWritten` announces nothing for it.**
--- This is the one place that is decided, so no caller guards the empty set for the sake of the tail.
---
--- **An action the write took out of its layer is the write's to answer for.** It is in no layer by
--- the time this asks, so this cannot tell that it was live: `DeleteActions` answers
--- `Constants.REBUILD.ACTIONS` itself for what it deleted. One the sanitize takes out in here was
--- live when `loaded` was worked out, which is before the sanitize, so it still asks for the rebuild.
---
--- **It walks the layers itself, once per call, and takes no index from its caller.** Several writers
--- end in it, and some of them write an action that is in no loaded layer, which it has to find out
--- for itself to answer `NOTHING_TO_REBUILD`.
function DebindPrivate.ActionsWritten(actions)
    if (#actions == 0) then
        return nil;
    end
    local layerOf = {};
    for layerID, layer in DebindPrivate.EnumerateAllProfileLayers() do
        for _, action in layer:Enumerate() do
            layerOf[action] = layerID;
        end
    end
    local loaded = false;
    for i = 1, #actions do
        if (layerOf[actions[i]] ~= nil) then
            loaded = true;
            break;
        end
    end
    for i = 1, #actions do
        NoteKept(actions[i]);
    end
    DebindPrivate.SanitizeWrittenActions(actions);
    if (not loaded) then
        return Constants.NOTHING_TO_REBUILD;
    end
    return Constants.REBUILD.ACTIONS;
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
            assert(HasSpecLayers(spec));
            return 7 + spec;
        end
    else
        if (not spec) then
            return 1;
        elseif (spec == 0) then
            return 2;
        else
            assert(HasSpecLayers(spec));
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
--- class). `HasSpecLayers` below filters it out - the two specialization layers drop and the
--- rest come out as they are, which is the right world.
---
--- `or 0` is insurance only: the API documents this as never nil, and no login has shown one
--- (`what-the-game-has-ready-at-login.md`).
function DebindPrivate.EnumerateProfileLayers(spec)
    if (spec == nil) then
        spec = C_SpecializationInfo.GetSpecialization() or 0;
    end
    local indexArray = {};

    if (HasSpecLayers(spec)) then
        tinsert(indexArray, DebindPrivate.GetLayerID(spec, true));
    end

    tinsert(indexArray, DebindPrivate.GetLayerID(0, true));

    if (HasSpecLayers(spec)) then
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

-- Defined below, so the collector reads top to bottom without the record's shape in front of it.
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

    for _, layer, scopeRank, specRank in DebindPrivate.EnumerateAllProfileLayers(spec) do
        for index, action in layer:Enumerate() do
            if (action.key == key and action.arrivalID == arrivalID) then
                rows[#rows + 1] = MakeRow(action, layer, scopeRank, index, specRank);
            end
        end
    end

    sort(rows, DebindPrivate.CompareActionOrder);
    return rows;
end

--- The record `CollectActionsForKey` hands out. Its ordering half is `ActionBindings.lua`'s
--- `MakeOrderRecord`, shared with `BuildKeyMap` and `RenumberKeyGroup`.
function MakeRow(action, layer, layerRank, index, specRank)
    local row = DebindPrivate.MakeOrderRecord(action, layerRank, specRank);

    row.action = action;
    row.layerID = layer.layerID;
    -- **The place in the layer's array, which the order does not use** (the comparator reads
    -- `seq`). A writer that puts a copy beside the action needs it, and counted again by each
    -- one the same number would be made in two places.
    row.index = index;
    -- **Carried on the record rather than read off the action later.** Ordering works on these
    -- rows and deliberately never reaches back through `.action`, and `OrderSwapNeighbor` has to
    -- know which rows are out of the running: a badged action is not in the key map, so it is not
    -- in the order either, and swapping numbers with it would change nothing the key does.
    row.arrivalID = action.arrivalID;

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

--- One stored action list, the one the `(scope, class, spec)` address points at, made if missing.
---
--- **It does not go through `LayerArray`.** That is the view of the character logged in and has
--- eleven places; a druid's session has no mage layer in it at all, and this reaches the stored
--- tables by their coordinates as they are. An add places only this class's account cells and this
--- character's since v4.2, but v3.3 to v4.1.x placed into another class's account cells through here
--- (`ImportAddress`).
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
--- ID. A layer ID is this character's view, and the cells v3.3 to v4.1.x placed into were outside it,
--- so there is no ID to hand for "another class's spec 2" at all (`DebindStorage/Import.lua`). An add
--- places only this class's account cells and this character's since v4.2.
---
--- **Every action arriving here is expected to carry `arrivalID`**, which keeps it out of the
--- binding build (`BuildKeyMap`) and is half of which group it lands in. Nothing is asserted about
--- that: this stays a placement function, and a caller that placed something live would be answered
--- by the bindings, not by a guard.
local function PlaceArrived(placements)
    -- The layer object of every loaded layer, by its stored list. A list one of them holds is placed
    -- into through that layer, which knows its `layerID`, so the copy of a table placed there is told
    -- where it is (`Insert`).
    local loadedLayer = {};
    for _, layer in DebindPrivate.EnumerateAllProfileLayers() do
        loadedLayer[layer.actions] = layer;
    end

    -- Where a list no layer loads is worn as a `ProfileLayerProto`, one per list. Those methods look
    -- at nothing but `self.actions` -- an unloaded cell has no layer object to put on, and writing the
    -- placement rule out a second time here would let it drift from `RenumberKeyGroup`. It has no
    -- `layerID`, which is what tells `Insert` there is no layer to note.
    local worn = {};
    local function Wear(actions)
        if (loadedLayer[actions] ~= nil) then
            return loadedLayer[actions];
        end
        local scratch = worn[actions];
        if (scratch == nil) then
            scratch = setmetatable({ actions = actions }, { __index = ProfileLayerProto });
            worn[actions] = scratch;
        end
        return scratch;
    end

    -- **One arrival lands across several layers and several keys, so this is not "that group" but
    -- every group reached** -- miss one and it alone is left holding arrival numbers, which stays
    -- quiet until the next edit.
    local touched = NewKeyGroups();

    -- **What lands in a loaded layer is sanitized there** (`SanitizeWrittenActions`), once the
    -- numbers are settled. One in a cell no layer loads gets no net here; every arrival was built
    -- through `SanitizeAction` already (`BuildAction` in `Import.lua`).
    local written = {};

    for _, placement in ipairs(placements) do
        local actions = StoredActionsAt(placement.scope, placement.class, placement.spec);
        if (actions) then
            local action = placement.action;
            local scratch = Wear(actions);
            scratch:Insert(action);
            if (loadedLayer[actions] ~= nil) then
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
            touched.Add(scratch, action.key, action.arrivalID);
        end
    end
    touched.Renumber();

    DebindPrivate.SanitizeWrittenActions(written);
end

--- `PlaceArrived` as one write, **and one a rebuild reads nothing of**: what arrives is badged, and
--- `BuildKeyMap` skips a badged action, the one the sanitizer takes back out of a loaded layer
--- included. What shows the profile still hears of it.
function DebindPrivate.PlaceArrivedActions(placements)
    PlaceArrived(placements);
    DebindPrivate.ProfileWritten(Constants.NOTHING_TO_REBUILD);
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
--- makes safe. `EnumerateAllProfileLayers` draws exactly that line (`CollectActionsWhere` says why).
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

--- **The one place a badge comes off.** Accepting and giving a key both end here, so whatever
--- accepting comes to mean later has one place to go. Answers the actions that wore one.
---
--- **It places nothing**: which group each action joins, and where in it, is the caller's, since
--- giving a key moves it to another one (`SetKey`).
local function RemoveBadges(actions)
    local taken = {};
    for i = 1, #actions do
        if (actions[i].arrivalID ~= nil) then
            actions[i].arrivalID = nil;
            taken[#taken + 1] = actions[i];
        end
    end
    return taken;
end

--- Accepts actions where they stand. **Each leaves its arrival's group for the reader's own on the
--- same key** (`RenumberKeyGroup` says why those are two), and lands at the back of its band there in
--- the order the arrival had: the number it brings is a place in the arrival's group and none in the
--- reader's. Both groups are numbered again. Answers the actions that wore a badge.
---
--- Each entry of `placed` is `{ action, layer }`: the action and the layer it lives in.
local function TakeBadgesOff(placed)
    local groups = NewKeyGroups();
    local actions = {};
    for i = 1, #placed do
        local action, layer = placed[i].action, placed[i].layer;
        actions[i] = action;
        if (action.arrivalID ~= nil and action.key ~= nil) then
            groups.Add(layer, action.key, action.arrivalID);
            groups.Add(layer, action.key, nil);
            action.seq = ARRIVAL_SEQ + (action.seq or 0);
        end
    end
    local taken = RemoveBadges(actions);
    groups.Renumber();
    return taken;
end

--- Puts a whole set of actions onto the key groups they land in at once, in the order the set
--- already has. **Setting a key, moving between layers and copying are this one placement**, and
--- they differ only in which key each action lands on and which layer it leaves.
---
--- **This is the only way the ordering inside the set survives.** Placing the actions one at a time
--- issues `seq` in the order they happen to be touched -- the profile array's, or the order the UI
--- passed them in -- so the ranking the set arrived with (`building-export-import.md`) is gone,
--- silently, and the reader has no way to tell. A key group picked in reverse comes out reversed.
---
--- Every action goes to the **back** of the key group it lands in, in the order its `seq` gives
--- (ties by position in `placed`). It is what `PlaceInKeyGroup` does for anything arriving
--- somewhere, and it is what merging onto an occupied key should mean: the set that just moved in
--- stands behind the one that was already there, **as far as `seq` decides.** The steps above it
--- still apply, so an arrival with conditions stands ahead of an action already there without them
--- (`keygroup_spec`). Numbers stay per (layer, key), which is the only scope they mean anything in
--- (`RenumberKeyGroup`), so a set spread over layers is ordered inside each of them and the
--- comparator's layer step keeps the layers apart.
---
--- **The badge comes off with it.** Deciding the key is the reader saying yes -- there is nothing
--- further to approve about a set they just placed on their own keyboard. A caller that must not
--- take a badge off refuses a badged action before it gets here.
---
--- **The group an action leaves and the group it joins are both numbered again, once each.** An
--- action with no key lands with no number (`PlaceInKeyGroup`'s rule).
---
--- Each entry of `placed` is `{ action, layer, key, from }`: the action, the layer it lands in, the
--- key it lands on (nil for none), and the layer it leaves, when that is not `layer`. The action is
--- already in `layer`'s list; a copy is a new table with no `from`.
local function PlaceSet(placed)
    -- `sort` is not stable, so the collected order rides along as the tiebreak. Without it two
    -- actions that have nothing to rank them by (a set that arrived carrying no `seq` at all)
    -- would come out in a different order on each call.
    local ordered = {};
    local actions = {};
    for i = 1, #placed do
        local entry = placed[i];
        actions[i] = entry.action;
        ordered[i] = { entry = entry, rank = entry.action.seq or 0, index = i };
    end
    sort(ordered, function(lhs, rhs)
        if (lhs.rank ~= rhs.rank) then
            return lhs.rank < rhs.rank;
        end
        return lhs.index < rhs.index;
    end);

    -- The groups this touches. A set spans layers readily, and each of them hands out its own
    -- numbers; and the group being left is a group of its own. **The arrival is part of the group
    -- because the badge comes off here**: a set that arrived on `CTRL-1` leaves `(CTRL-1, 7)` and
    -- joins `(CTRL-1, nil)`, and by key alone the departure would never be renumbered. A group that
    -- is also the one joined is added twice and numbered once.
    local touched = NewKeyGroups();

    for i, ranked in ipairs(ordered) do
        local entry = ranked.entry;
        local action = entry.action;
        -- The group being left closes up behind the departure the same way it does for a delete --
        -- nothing walks out holding a number, so there is nothing to collide with and no reason for
        -- this to be the one change that skips it.
        if (action.key ~= nil) then
            touched.Add(entry.from or entry.layer, action.key, action.arrivalID);
        end
        touched.Add(entry.layer, entry.key, nil);

        action.key = entry.key;
        -- **Arrival number plus this set's own ranking.** Renumbering alone cannot say which of
        -- these goes first -- they are all new to the group. The arrival number dominates
        -- whatever the group already holds, so the set lands behind it, and the low digits keep
        -- the order established above. Both are gone by the time this function returns.
        action.seq = entry.key ~= nil and ARRIVAL_SEQ + i or nil;
    end

    -- Ahead of the numbering, which ranks the group the set joins, `(key, nil)`.
    RemoveBadges(actions);

    touched.Renumber();
end

--- Puts one key on a whole set of actions at once (`PlaceSet`).
---
--- Each entry of `placed` is `{ action, layer }`: the action and the layer it lives in.
local function SetKey(placed, key)
    local entries = {};
    for i = 1, #placed do
        entries[i] = { action = placed[i].action, layer = placed[i].layer, key = key };
    end
    PlaceSet(entries);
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
local function ClearKey(action, layer)
    if (action.key == nil) then
        return false;
    end

    local key, arrivalID = action.key, action.arrivalID;
    action.key = nil;
    action.seq = nil;
    layer:RenumberKeyGroup(key, arrivalID);
    return true;
end

--- `ClearKey` over a set. Answers the actions that lost a key.
---
--- **The set comes apart, and there is no way for it not to.** A group is the actions on one key
--- (`RenumberKeyGroup`), so with the key gone there is no group -- loose actions, and nothing
--- anywhere recording that they were once one thing. There used to be a number stood in the key's
--- place to hold them together.
---
--- **Nothing is deleted.** A keyless action is out of the binding build and stays in its layer, so
--- each of them individually can be given a key again.
---
--- **A badge stays.** Losing a key is not the reader saying anything about where the action came
--- from, and an arriving action that had a key is still an arriving action without one.
---
--- Each entry of `placed` is `{ action, layer }`: the action and the layer it lives in.
local function ClearKeys(placed)
    local cleared = {};
    for i = 1, #placed do
        local action = placed[i].action;
        if (ClearKey(action, placed[i].layer)) then
            cleared[#cleared + 1] = action;
        end
    end
    return cleared;
end

--- Takes actions out of the layers they live in. `layerOf` and `layers` are the index `IndexLayers`
--- built for the call, taken before the first removal.
---
--- **The key groups are renumbered after all the removals.** An action that is gone cannot be asked
--- for its layer, so each (layer, key group) is collected on the way through. One call can empty
--- several keys across several layers.
---
--- Answers the actions it took out. **`ActionsWritten` cannot answer for them**: they are in no
--- layer by the time it asks, so it could not tell they were live.
local function DeleteFromLayers(actions, layers, layerOf)
    local removed = {};
    local groups = NewKeyGroups();
    for i = 1, #actions do
        local action = actions[i];
        local layer = layers[layerOf[action]];
        if (layer:Remove(action)) then
            removed[#removed + 1] = action;
            groups.Add(layer, action.key, action.arrivalID);
        end
    end
    groups.Renumber();
    return removed;
end

--- The field of a copy that is not the original's, so a difference in it is no edit.
local NOT_STORED = { layerID = true };

--- The fields `UpdateActions` handles itself, in the steps that move a group or a badge, rather than
--- as an edit in place.
local PLACEMENT_FIELDS = { key = true, arrivalID = true };

--- Which fields of a copy differ from its original. A field the copy lost counts as changed.
local function ChangedFields(copy, original)
    local changed = {};
    for field, value in pairs(copy) do
        if (not NOT_STORED[field] and Canonical(value) ~= Canonical(original[field])) then
            changed[field] = true;
        end
    end
    for field in pairs(original) do
        if (copy[field] == nil) then
            changed[field] = true;
        end
    end
    return changed;
end

--- What a copy may not ask for, raised before anything is written so a refusal leaves the whole
--- call unwritten. Called straight from `UpdateActions`, which is what the level points at.
---
---   * `seq` is a place the core hands out; `UpdateActions` numbers the groups itself.
---   * `arrivalID` only ever comes off here. A badge is put on by `PlaceArrivedActions`.
---   * `type` and `value` are `ReplaceActions`': taken here they would skip the cleaning
---     `WriteEntry` does of what the old entry leaves behind.
---   * `layerID` is read only: an action changes layer through `MoveActions`.
local function CheckEdit(edit)
    local changed, copy = edit.changed, edit.copy;
    if (changed.seq) then
        error("UpdateActions: seq is the core's to number", 3);
    elseif (changed.arrivalID and copy.arrivalID ~= nil) then
        error("UpdateActions: a badge cannot be put on", 3);
    elseif (changed.type or changed.value) then
        error("UpdateActions: type and value change through ReplaceActions", 3);
    elseif (copy.layerID ~= edit.from) then
        error("UpdateActions: layerID is read only, an action changes layer through MoveActions", 3);
    end
end

--- A table handed in has to be in the stored shape already: its contents, put through
--- `SanitizeAction`, come out as they went in. What the sanitize would change is the UI's defect,
--- and writing the changed form would write something nobody asked for -- a condition the UI never
--- touched can be dropped by the same rule that rejects the one it did. The sanitize itself is the
--- rule; no second list says which of its changes matter. `name` is the function that was called.
--- Called straight from `UpdateActions` and `CreateAction`, which is what the level points at.
---
--- **`seq` is left out of the comparison**: it is not a UI input. The core writes it, `CheckEdit`
--- refuses a copy whose `seq` changed, and the UI changes the order through `SwapOrder`. `ignored`
--- names the fields the table carries that are not stored (`NOT_STORED`, for a copy); a new action
--- has none, so a `layerID` on it is what the sanitize removes and what this raises on.
local function CheckStoredShape(contents, name, ignored)
    ignored = ignored or {};
    local scratch = {};
    for field, value in pairs(contents) do
        if (not ignored[field]) then
            scratch[field] = CopyValue(value);
        end
    end
    if (not DebindPrivate.SanitizeAction(scratch)) then
        error(name .. ": not in the stored shape, the sanitize removes it", 3);
    end
    for field, value in pairs(contents) do
        if (not ignored[field] and field ~= "seq" and Canonical(value) ~= Canonical(scratch[field])) then
            error(name .. ": not in the stored shape (" .. tostring(field) .. ")", 3);
        end
    end
    for field in pairs(scratch) do
        if (field ~= "seq" and contents[field] == nil) then
            error(name .. ": not in the stored shape (" .. tostring(field) .. ")", 3);
        end
    end
end

--- Where every action of the loaded layers lives, for one call: `layers[layerID]` and
--- `layerOf[action]`.
local function IndexLayers()
    local layers, layerOf = {}, {};
    for layerID, layer in DebindPrivate.EnumerateAllProfileLayers() do
        layers[layerID] = layer;
        for _, action in layer:Enumerate() do
            layerOf[action] = layerID;
        end
    end
    return layers, layerOf;
end

--- The originals of `copies`, once each, leaving out those in no layer: a menu stays open while the
--- action under it can be deleted. `name` is the function that was called, for the error, and
--- `level` the one the trace points at (the caller of that function: 4 when it called this directly).
local function LiveOriginals(copies, layerOf, name, level)
    local originals, seen = {}, {};
    for i = 1, #copies do
        local original = OriginalOfCopy(copies[i], name, level or 4);
        if (layerOf[original] ~= nil and not seen[original]) then
            seen[original] = true;
            originals[#originals + 1] = original;
        end
    end
    return originals;
end

--- Writes what the UI changed in the copies it was handed (`CopyOfAction`) into the stored actions,
--- as one write. **The copy is compared with its original field by field**, and what the difference
--- means is decided here: the UI never names an operation.
---
---   copy.key changed        it takes that key, at the back of the group there, and the badge comes
---                           off: deciding the key is the reader saying yes. A key set on several
---                           actions in one call keeps the order they have among themselves
---                           (`SetKey`)
---   copy.key = nil          it loses its key and its number; a badge stays (`ClearKeys`)
---   copy.arrivalID = nil    the badge comes off and it joins the reader's own group on its key
---                           (`TakeBadgesOff`)
---   any other field         written in place; the group of the action is numbered again
---
--- Deleting and moving an action are not field changes: `DeleteActions` and `MoveActions` do them,
--- and `layerID` is read only here.
---
--- **An edit in place numbers the whole group again, whichever field it changed.** The order is
--- decided by `priority` and also by what the binding built from the action says (a condition or
--- not, a switch), so a list of the fields that matter would be a second copy of what the order
--- reads, and the day it reads a new one nothing would say so. With the band unchanged the renumber
--- moves nothing (`RenumberKeyGroup`).
---
--- **The edits come before the placements**, so an action that changes a field and its key together
--- is placed in the band it ends up in.
---
--- **Nothing is written when a copy asks for something it may not** (`CheckEdit`) or is not in the
--- stored shape (`CheckStoredShape`): that raises. A copy whose original has left every layer is
--- skipped, because a menu stays open while the action under it can be deleted. A table
--- `CopyOfAction` did not hand out raises.
---
--- **What a call changed in the copies is the end of it** (`SyncCopies`, from `ProfileWritten`): they
--- are made equal to their originals, and an edit the UI made and did not pass here is overwritten.
function DebindPrivate.UpdateActions(copies)
    local layers, layerOf = IndexLayers();

    local edits, seen = {}, {};
    for i = 1, #copies do
        local copy = copies[i];
        local original = OriginalOfCopy(copy, "UpdateActions", 3);
        if (not seen[copy] and layerOf[original] ~= nil) then
            seen[copy] = true;
            local edit = {
                copy = copy,
                original = original,
                from = layerOf[original],
                changed = ChangedFields(copy, original),
            };
            CheckEdit(edit);
            if (next(edit.changed) ~= nil) then
                CheckStoredShape(edit.copy, "UpdateActions", NOT_STORED);
                edits[#edits + 1] = edit;
            end
        end
    end

    for _, edit in ipairs(edits) do
        for field in pairs(edit.changed) do
            if (not PLACEMENT_FIELDS[field]) then
                local value = edit.copy[field];
                edit.original[field] = CopyValue(value);
                edit.edited = true;
            end
        end
    end

    -- **Every key is let go before any is taken**: a set moving onto a key its occupants leave in
    -- the same call finds it free.
    local lost, taking, takingOrder = {}, {}, {};
    for _, edit in ipairs(edits) do
        if (edit.changed.key) then
            local placed = { action = edit.original, layer = layers[edit.from] };
            local key = edit.copy.key;
            if (key == nil) then
                lost[#lost + 1] = placed;
            else
                if (taking[key] == nil) then
                    taking[key] = {};
                    takingOrder[#takingOrder + 1] = key;
                end
                tinsert(taking[key], placed);
            end
        end
    end
    ClearKeys(lost);
    for _, key in ipairs(takingOrder) do
        SetKey(taking[key], key);
    end

    local badged = {};
    for _, edit in ipairs(edits) do
        if (edit.changed.arrivalID and edit.original.arrivalID ~= nil) then
            badged[#badged + 1] = { action = edit.original, layer = layers[edit.from] };
        end
    end
    TakeBadgesOff(badged);

    local groups = NewKeyGroups();
    local written = {};
    for _, edit in ipairs(edits) do
        written[#written + 1] = edit.original;
        if (edit.edited) then
            groups.Add(layers[edit.from], edit.original.key, edit.original.arrivalID);
        end
    end
    groups.Renumber();

    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(written));
end

--- Deletes the actions the copies stand for, as one write: each leaves its layer and the key group
--- it left is numbered again.
---
--- **It answers `Constants.REBUILD.ACTIONS` itself**: the actions it took out are in no layer by
--- the time `ActionsWritten` would ask, so it could not tell they were live.
function DebindPrivate.DeleteActions(copies)
    local layers, layerOf = IndexLayers();
    local removed = DeleteFromLayers(LiveOriginals(copies, layerOf, "DeleteActions"), layers, layerOf);
    DebindPrivate.ProfileWritten(#removed > 0 and Constants.REBUILD.ACTIONS or nil);
end

--- What `MoveActions` and `CopyActions` take in common: the layer index of the call, the destination
--- layer, and the live originals of `copies`. **A layer that does not exist and a badged action raise
--- before anything is written.** The menu locks both while a badged action is selected, so one
--- arriving here is the menu's defect. `name` and `verb` build the error; the level points at the
--- caller of the function that was called.
local function LiveUnbadged(copies, layerID, name, verb)
    local layers, layerOf = IndexLayers();
    local dest = layers[layerID];
    if (dest == nil) then
        error(name .. ": no such layer " .. tostring(layerID), 3);
    end
    local originals = LiveOriginals(copies, layerOf, name, 5);
    for _, original in ipairs(originals) do
        if (original.arrivalID ~= nil) then
            error(name .. ": a badged action cannot " .. verb, 3);
        end
    end
    return layers, layerOf, dest, originals;
end

--- Moves the actions the copies stand for to a layer, as one write: each goes to the back of its key
--- group there, as the same table, **in the order their `seq` gives and not the order the copies were
--- passed in** (`PlaceSet`).
---
--- **An action already in that layer stays.** The menu locks a destination only when the whole
--- selection is in it, so a selection spanning layers can name one of them.
---
--- **Nothing is undone when the placement raises.** It raises only on a profile that is broken
--- already (a `seq` that is no number), which the sanitize on load keeps out, and an error is a
--- defect to avoid and not a case to recover from.
---
--- **A badged action raises**, and so does a layer that does not exist, before anything is moved:
--- the menu locks moving while a badged action is selected, so one arriving here is the menu's
--- defect.
function DebindPrivate.MoveActions(copies, layerID)
    local layers, layerOf, dest, originals = LiveUnbadged(copies, layerID, "MoveActions", "move");
    local moving, entries = {}, {};
    for _, original in ipairs(originals) do
        if (layerOf[original] ~= layerID) then
            local from = layers[layerOf[original]];
            from:Remove(original);
            dest:Insert(original);
            moving[#moving + 1] = original;
            entries[#entries + 1] = { action = original, layer = dest, key = original.key, from = from };
        end
    end
    PlaceSet(entries);
    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(moving));
end

--- The copies of actions just stored in layer `layerID`, in the order of `made`. **The sanitize in
--- `ActionsWritten` cannot have taken one out**: it removes only a broken `arrivalID`, and the two
--- writers that call this refuse one before they make anything.
local function CopiesOfMade(made, layerID)
    local copies = {};
    for i = 1, #made do
        copies[i] = CopyOfStored(made[i], layerID);
    end
    return copies;
end

--- Copies the actions the copies stand for into a layer (the one they are in is allowed), as one
--- write: each new action goes to the back of its key group there and is numbered afresh, since it
--- is born holding the original's number and the two would tie. **They stand in the order the
--- originals' `seq` gives, not the order the copies were passed in** (`PlaceSet`).
---
--- **A badged action raises**, and so does a layer that does not exist, before anything is made: the
--- menu locks copying while a badged action is selected, so one arriving here is the menu's defect.
---
--- Answers the copies of the actions made, so the UI can select them: one per original that is still
--- in a layer, in the order each original first appears in `copies`. Nothing pairs the answer with
--- the input; an original that has left every layer, or is named twice, adds nothing.
function DebindPrivate.CopyActions(copies, layerID)
    local _, _, dest, originals = LiveUnbadged(copies, layerID, "CopyActions", "be copied");
    local made, entries = {}, {};
    for _, original in ipairs(originals) do
        local action = CopyTable(original);
        dest:Insert(action);
        made[#made + 1] = action;
        entries[#entries + 1] = { action = action, layer = dest, key = action.key };
    end
    PlaceSet(entries);
    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(made));
    return CopiesOfMade(made, layerID);
end

--- Swaps two actions' places in the order of one key group, and closes the group to 1..n again.
--- The swap makes the order what was asked for; the renumber only tidies the numbers.
---
--- **The arrow buttons and the menu go through this one function.** Saving is three things together
--- (the `seq` swap, the renumber, `ActionsWritten`), and writing them along two paths means one of
--- them loses one someday, invisibly until the next login.
---
--- Takes the copies of the two actions (`CopyOfAction`); `seq` is the core's, so the UI asks for the
--- swap and never writes the number into a copy (`UpdateActions` refuses that). A copy whose action
--- has left every layer answers false, as a pair outside one group does, and so does one action
--- named twice, a missing one, or two actions with no key (no key is no group). **A table
--- `CopyOfAction` did not hand out raises before any of that is asked**, whatever the other argument
--- is.
function DebindPrivate.SwapOrder(actionCopy, neighborCopy)
    local action = actionCopy and OriginalOfCopy(actionCopy, "SwapOrder", 3);
    local neighbor = neighborCopy and OriginalOfCopy(neighborCopy, "SwapOrder", 3);
    if (not action or not neighbor or action == neighbor) then
        return false;
    end
    -- Numbers mean something only inside one (layer, key, arrivalID) group, and only the first
    -- action's group is numbered again afterwards.
    local layerID, layer = DebindPrivate.FindLayerID(action);
    if (layerID == nil or action.key == nil or layerID ~= DebindPrivate.FindLayerID(neighbor)
        or action.key ~= neighbor.key or action.arrivalID ~= neighbor.arrivalID) then
        return false;
    end
    action.seq, neighbor.seq = neighbor.seq, action.seq;
    layer:RenumberKeyGroup(action.key, action.arrivalID);
    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action, neighbor }));
    return true;
end

--- What an entry may bring besides its type and value (`props`): the unit, or the name and icon of a
--- type that has to store them. **A closed set**, since an entry replaces what an action does and
--- nothing else about it: the key and the place are the call's own, the numbers are the core's, and the
--- conditions, the importance and the casting options are the reader's and stay. Spells, mounts and
--- macros bring none of the three: they are resolved when drawn, and a stored one goes stale.
local ENTRY_PROP_NAMES = { "name", "icon", "unit" };
local ENTRY_PROPS = {};
for _, name in ipairs(ENTRY_PROP_NAMES) do
    ENTRY_PROPS[name] = true;
end

--- **The entry is closed too**: `type`, `value` and `props`, nothing else. The catalog's own name and
--- icon (and its `subName`, `spellID`, `tooltipText`) are what a list and its tooltip draw and are not
--- stored, so one dropped without a word would leave a pet command stored with no name and no error.
--- The picker builds the entry it writes from the catalog's by hand.
local ENTRY_KEYS = { type = true, value = true, props = true };

--- The whole contract of an entry, checked before anything is written so that a refusal leaves
--- everything as it was. `name` is the writer that was called, and the error points at its caller.
local function CheckEntry(entry, name)
    if (luatype(entry) ~= "table") then
        error(name .. ": the entry is no table", 3);
    end
    for field in pairs(entry) do
        if (not ENTRY_KEYS[field]) then
            error(name .. ": the entry cannot carry " .. tostring(field)
                .. " (a type that stores a name, an icon or a unit puts them in props)", 3);
        end
    end
    local props = entry.props;
    if (props == nil) then
        return;
    end
    if (luatype(props) ~= "table") then
        error(name .. ": props is no table", 3);
    end
    for field in pairs(props) do
        if (not ENTRY_PROPS[field]) then
            error(name .. ": props cannot carry " .. tostring(field) .. ", only " .. tconcat(ENTRY_PROP_NAMES, ", "), 3);
        end
    end
end

--- Writes one catalog entry onto an action. A new action and **one already stored** both come
--- through here (`changing-what-an-action-does.md`).
---
--- **The name and the icon are overwritten with what `props` brings**, nil for a type that brings
--- none; left alone, the old type's name would stay on the new one. The entry has been through
--- `CheckEntry` by the time it gets here.
---
--- **What the old entry leaves behind goes here and not at the next logout.** The action can be
--- exported before then, and the string carries whatever it holds. `known` and `unit` are dropped
--- from the binding already (`GetBindingInfoForAction`), so left in storage they would be drawn on
--- the row while the key goes out without them.
---
---   `conditions.known`  always. One rule without asking the type, and a spell replaced by a spell
---                       keeps no condition asking about another spell than the one it casts
---   the type's fields   whatever the new type cannot hold (`DropFieldsTheTypeCannotHold`)
---   `unit`              when the new action cannot take it. What is asked is `ActionTakesUnit` with
---                       the unit, as sanitize asks it: the type alone does not tell a pet command
---                       from a stance button, nor one that refuses `none` from one that takes it.
---                       Asked after `props` are copied, since the picker's targeted rows send their
---                       unit in `props`, and `CreateAction` raises on what sanitize would still change
---
--- On a new action there is nothing to drop and all of it does nothing.
---
--- `lost` is `DropSetting`'s: each setting the reader made that the write takes is named there, which is
--- how `ReplaceLosses` answers on a scratch copy. The stored writes pass none.
local function WriteEntry(action, actionType, value, props, lost)
    action.type = actionType;
    -- A spell goes in on its first rank, whichever rank it was picked or dropped as.
    action.value = actionType == Constants.SPELL and DebindPrivate.CanonicalSpellID(value) or value;
    action.name = nil;
    action.icon = nil;
    -- **The pin was the old spell's.** Carried across, it would hold the new one at another spell's
    -- rank.
    DropPin(action, lost);
    -- Kept, it would stand in for the new value wherever that resolves to nothing.
    action.resolvedSpellID = nil;

    if (props) then
        for k, v in pairs(props) do
            action[k] = CopyValue(v);
        end
    end

    if (action.conditions) then
        DropSetting(action.conditions, "known", lost);
    end
    DropFieldsTheTypeCannotHold(action, lost);

    if (not DebindPrivate.ActionTakesUnit(action, action.unit)) then
        DropSetting(action, "unit", lost);
    end
end

--- Puts other entries onto stored actions, as one write: each item is `{ copy, entry }`, the copy of
--- the action and the entry (`type`, `value`, `props`, the picker's contract) that replaces what it
--- does. **One entry per copy**, since what the entry carries can differ between actions that are
--- replaced together (the verb of a switch action keeps the switch each one names). The key, the place
--- in the key group and the conditions stay, by construction: `props` is a closed set (`ENTRY_PROPS`),
--- and what the old entry leaves behind goes (`WriteEntry`). A name or an icon on the entry itself is
--- what a list draws and is not stored.
---
--- **Nothing is written when anything is refused.** Every item is checked first, on a copy of its
--- action put through `WriteEntry` and then `CheckStoredShape`, the rule `UpdateActions` holds a copy
--- to; only then is `WriteEntry` run on the stored actions. `WriteEntry` answers the same for the same
--- action and entry, so what is written is what was checked, and there is no second list of its
--- changes to keep in step. A list that is no table, an item that is not `{ copy, entry }`, an entry
--- outside the contract (`CheckEntry`), one action named twice (the last entry would win without
--- anyone saying so) and a table `CopyOfAction` did not hand out raise before that.
---
--- **The check covers an action deleted since its copy was made as well**, whose original is still a
--- table: whether a call raises must not depend on a race with deletion, or a defect in an entry would
--- show only when the action under the menu happened to be deleted a moment before. Only the writes are
--- left to the actions still in a layer (`LiveOriginals`, as everywhere: a menu stays open while the
--- action under it can be deleted). Each key group an action is in is numbered again once, after the
--- whole write, since a type that leaves a condition behind moves the action between the bands the
--- order is made of.
function DebindPrivate.ReplaceActions(items)
    if (luatype(items) ~= "table") then
        error("ReplaceActions: the list is no table", 2);
    end
    local copies, asked, entryOf = {}, {}, {};
    for i = 1, #items do
        local item = items[i];
        if (luatype(item) ~= "table" or luatype(item.copy) ~= "table" or luatype(item.entry) ~= "table") then
            error("ReplaceActions: item " .. i .. " is not { copy, entry }", 2);
        end
        CheckEntry(item.entry, "ReplaceActions");
        local original = OriginalOfCopy(item.copy, "ReplaceActions", 3);
        if (entryOf[original]) then
            error("ReplaceActions: an action appears twice", 2);
        end
        entryOf[original] = item.entry;
        copies[#copies + 1] = item.copy;
        asked[#asked + 1] = original;
    end

    for _, original in ipairs(asked) do
        local entry = entryOf[original];
        local scratch = CopyValue(original);
        WriteEntry(scratch, entry.type, entry.value, entry.props);
        CheckStoredShape(scratch, "ReplaceActions");
    end

    local layers, layerOf = IndexLayers();
    local originals = LiveOriginals(copies, layerOf, "ReplaceActions");
    local groups = NewKeyGroups();
    for _, original in ipairs(originals) do
        local entry = entryOf[original];
        WriteEntry(original, entry.type, entry.value, entry.props);
        groups.Add(layers[layerOf[original]], original.key, original.arrivalID);
    end
    groups.Renumber();

    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(originals));
end

--- The settings of the stored action `original` (the door turns a copy into it, as for every function there
--- that takes an action) that `ReplaceActions` would clear if it put `entry` on it, as codes: each is the
--- name of the field the write took (`DropSetting`). `WriteEntry` is run on a scratch copy, as
--- `ReplaceActions` checks with it, and what it names is the answer, so there is no list here to keep in
--- step with the write. DebindUI's confirm sentence names them in its own words. Nothing is written.
---
--- **Only settings are named, never the entry.** What the action does (its type and value, and the name
--- and icon that go with them: a custom macro's text, name and icon) is what a replace changes, so saying
--- that it goes tells the reader nothing, and naming one part of it reads as the rest staying (owner,
--- 2026-10-27).
---
--- **`known` is always lost.** `WriteEntry` clears it before `DropFieldsTheTypeCannotHold` runs, so the
--- move of a `known` of `true` to `skipWhenUnusable` that function makes for a spec-resolved type never
--- happens on this path, and a spell replaced by a spell loses its `known` as well.
function DebindPrivate.ReplaceLosses(original, entry)
    CheckEntry(entry, "ReplaceLosses");
    local lost = {};
    WriteEntry(CopyValue(original), entry.type, entry.value, entry.props, lost);
    return lost;
end

--- Makes a new action in a layer, as one write: `entry` (the picker's, `type`, `value`, `props`) is
--- written onto an empty table by `WriteEntry`, and the action goes to the back of the key group of
--- `key` in the layer, or stays with no key where `key` is nil. **The key is the call's own argument
--- and not part of the entry**: where an action stands is not what it does. This is the only way in for
--- an action the profile has not stored; `UpdateActions` raises on a table it did not hand out.
---
--- **Nothing is fixed on the way in, and a bad `entry` raises before anything is stored**, like a
--- layer that does not exist. The finished action has to be in the stored shape (`CheckStoredShape`,
--- the rule `UpdateActions` holds a copy to), which catches a missing or unknown `type`, a value of
--- the wrong shape and a `key` that is no string. An entry or its `props` carrying anything outside
--- `ENTRY_KEYS` and `ENTRY_PROPS` raises in `CheckEntry`: the core numbers, a badge is put on only by
--- `PlaceArrivedActions`, and the conditions are the reader's to set once the action exists.
---
--- Answers the new action's copy, so the UI can select it. **It is made after the action is stored**,
--- since a copy is only handed for an action in a layer, and the sanitize in `ActionsWritten` cannot
--- take the action out again: `CheckStoredShape` has already shown it comes out of the sanitize as
--- it went in.
function DebindPrivate.CreateAction(entry, layerID, key)
    CheckEntry(entry, "CreateAction");
    local layer = DebindPrivate.GetProfileLayer(layerID);
    if (layer == nil) then
        error("CreateAction: no such layer " .. tostring(layerID), 2);
    end
    local action = {};
    WriteEntry(action, entry.type, entry.value, entry.props);
    action.key = key;
    CheckStoredShape(action, "CreateAction");
    layer:Insert(action);
    layer:PlaceInKeyGroup(action);
    DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten({ action }));
    return CopyOfStored(action, layerID);
end

--- An action made of `entry` the way `CreateAction` makes one, and stored nowhere: a row of DebindUI's
--- catalog is an entry and not yet an action, and what it shows and offers is what the action it
--- would become answers. **Both rules stay the core's own** (`NameAndIconForAction`, `ActionTakesUnit`),
--- asked of the table the write would have made, so a second copy of either cannot part from them.
local function ScratchActionOf(entry, name)
    CheckEntry(entry, name);
    local action = {};
    WriteEntry(action, entry.type, entry.value, entry.props);
    return action;
end

--- What `NameAndIconForAction` answers for an action made of `entry`: the name, the icon and the name
--- without its type.
function DebindPrivate.NameAndIconForEntry(entry)
    return DebindPrivate.NameAndIconForAction(ScratchActionOf(entry, "NameAndIconForEntry"));
end

--- What `ActionTakesUnit` answers for an action made of `entry`, given `unit` or with none.
function DebindPrivate.EntryTakesUnit(entry, unit)
    return DebindPrivate.ActionTakesUnit(ScratchActionOf(entry, "EntryTakesUnit"), unit);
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
--- **Another class's layers are out.** An add places nothing there since v4.2, but v3.3 to v4.1.x
--- did, and the badged actions they left may still be in saved data, so a group can have members this
--- walk never sees -- and leaving them is the answer, not the gap:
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
