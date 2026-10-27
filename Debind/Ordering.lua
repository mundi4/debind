local _, DebindPrivate = ...;
local Constants          = DebindPrivate.Constants;

local DEFAULT_IMPORTANCE   = Constants.DEFAULT_IMPORTANCE;

-- 순서 규칙만 모아둔 파일. **WoW API를 부르지 말 것** - 헤드리스 테스트
-- (tests/ordering_spec.lua)가 이 파일을 그대로 로드한다.
-- 액션을 수집하는 쪽은 레이어를 훑어야 하므로 Profile.lua에 있다
-- (DebindPrivate.CollectActionsForKey).


--- Which of two actions on one key fires first.
---
--- **The record comes from `ActionBindings.lua`'s `MakeOrderRecord` and nowhere else.** No caller
--- spells the fields out.
---
--- Record fields: priority, isConditional, layerRank, specRank, seq
---   priority     - `Constants.DEFAULT_IMPORTANCE` when nil
---   isConditional - `DebindPrivate.IsConditionalBinding(binding)`, or a Switch among the action's
---                   stored conditions (`MakeOrderRecord`)
---   layerRank     - the scope's rank (smaller is narrower): character/spec -> character/shared ->
---                   class/spec -> class/shared -> general. **The specialization number is not read
---                   here** - an off-spec action goes in the same band as an active one
---   specRank      - 0 for the active specialization (and for layers that have none), the
---                   specialization number 1..4 for off-spec
---   seq           - `action.seq`. The stored ordering number, which means something only inside
---                   one layer
---
--- (layerRank, seq) is the old `binding.ordinal` -- one running number handed out while walking the
--- active layers -- spread over two. The comparison is lexicographic, so the result is the same as
--- comparing ordinals was.
---
--- **specRank comes before seq.** `seq` can only be trusted inside one layer, so comparing it
--- before the field is narrowed to one would set two different number spaces against each other.
--- `layerRank` narrows only as far as the scope, and this step is what finishes the job.
---
--- Changing this order leaves the stored data alone and **silently changes the firing order for
--- every existing user**, and the shared layers make an order-preserving migration impossible to
--- write. Do not touch it. specRank slipping in does not break that rule - everything that actually
--- fires is in an active layer, so that step is always a tie for them.
---
--- **The unit-frame step has gone.** It ranked a binding carrying a condition on the pointed
--- frame's unit ahead of one that did not; that unit is an ordinary unit now, and nothing stands in
--- for the step (`deciding-what-a-press-runs.md` §4). The `dbver` step that took the condition apart
--- renumbers every key group with the old comparator, which keeps the order inside one layer for
--- every action v3.5.2 ran; what it does not keep is in `orderupgrade_spec`'s main test.
---
--- **Across layers, and against conditional actions, the old order is not kept** (2026-10-04,
--- owner). Each hover twin stands beside its own original, so this order alone answers a pointed
--- press too, and a moved unit-frame action is ranked like any other here
--- (`taking-off-out-of-hover-cast.md` §2-9).
---
--- **Having conditions stands above the layer** (`putting-conditions-back-in-the-order.md`). A
--- broader layer's action with conditions is usually one meant for every character in some
--- situation, laid over a narrower layer's everyday action on the same key. Without this step the
--- narrower action covers it, and the way out is a condition on the narrower action saying the
--- opposite of the broader one's, which often cannot be written (a resurrection's branches are not
--- one binding's worth), leaving Importance as the only way. The other way round, a narrower layer
--- that wants the key to itself takes its class out of the broader action with a
--- `specs` condition.
function DebindPrivate.CompareActionOrder(lhs, rhs)
    local lhsImportance = lhs.priority or DEFAULT_IMPORTANCE;
    local rhsImportance = rhs.priority or DEFAULT_IMPORTANCE;
    if (lhsImportance ~= rhsImportance) then
        return lhsImportance < rhsImportance;
    end

    if (lhs.isConditional and not rhs.isConditional) then
        return true;
    elseif (not lhs.isConditional and rhs.isConditional) then
        return false;
    end

    if (lhs.layerRank ~= rhs.layerRank) then
        return lhs.layerRank < rhs.layerRank;
    end

    -- 오프스펙 액션은 자기 스코프의 활성 액션 **바로 뒤**에 선다. 0이 활성이라 언제나 앞이고,
    -- 오프끼리는 특성 번호 차례다.
    local lhsSpec = lhs.specRank or 0;
    local rhsSpec = rhs.specRank or 0;
    if (lhsSpec ~= rhsSpec) then
        return lhsSpec < rhsSpec;
    end

    -- Last is the **stored ordering number**. Once this read the action's slot in the layer array,
    -- and when the list moved to sorting by key that slot became a value nothing showed and nothing
    -- could touch. A meaningless value deciding the order meant that binding a new key put some
    -- actions above what was already there and some below -- the same gesture splitting on where
    -- the action happened to sit in the array. The number now says **where it stands inside its key
    -- group right now**, and it is rewritten 1..n whenever that group changes (Profile.lua's
    -- RenumberKeyGroup).
    --
    -- **Every action being compared here has a key**, so it has a number: no key, no number
    -- (`ClearKey`), and this comparator is only ever asked about actions sharing one. An
    -- arrival keeps the key it was sent on, so it is a key group like any other
    -- (`building-export-import.md` 12절) -- there used to be a second field read in this
    -- slot for sets that had no key of their own, and it is gone with that case.
    --
    -- Absent reads as 0. Should one ever get past `SanitizeLayerActions`, that beats comparing nil
    -- inside a sort.
    return (lhs.seq or 0) < (rhs.seq or 0);
end


--- The priority as it is stored: none for the default, the one spelling the duplicate check compares
--- (`IDENTITY_FIELDS`). The menu writes through this, and `SanitizeAction` folds everything else.
function DebindPrivate.ImportanceToStored(priority)
    if (priority == nil or priority == DEFAULT_IMPORTANCE) then
        return nil;
    end
    return priority;
end

--- The step that **settled** the order of two actions, or nil when it came down to seq. It must
--- agree with CompareActionOrder to the letter.
---
--- Why the order UI asks: every step above seq is a property with a meaning of its own, changed
--- where that meaning lives (the Importance menu, the condition editor, moving layers). seq is what is left when none of them settled it, and it is the only thing the arrows
--- touch. Settled anywhere else, the arrows keep their hands off and only say **which property is
--- deciding**.
function DebindPrivate.GetDecidingOrderAxis(lhs, rhs)
    if ((lhs.priority or DEFAULT_IMPORTANCE) ~= (rhs.priority or DEFAULT_IMPORTANCE)) then
        return "IMPORTANCE";
    end

    if ((lhs.isConditional and true or false) ~= (rhs.isConditional and true or false)) then
        return "CONDITIONAL";
    end

    if (lhs.layerRank ~= rhs.layerRank) then
        return "LAYER";
    end

    if ((lhs.specRank or 0) ~= (rhs.specRank or 0)) then
        return "SPEC";
    end

    return nil;
end

--- Is this row on a layer that belongs to a specialization other than the one being drawn? **A
--- question about what the row says and whether a filter keeps it, and not about whether it can be
--- moved.**
---
--- **Only the layer answers.** A row on a live layer whose own condition leaves this specialization
--- out (`SpecConditionHolds`), or whose `known` has nothing to ask about (`KnownConditionCanHold`),
--- is not one of these:
--- it is on its key as an action whose condition never holds, so the key does what such a key does
--- (`Debind.lua`'s `KeysOnLiveLayers`, `giveBackWhenNoActionRuns`), where another specialization's
--- layer is simply not in play. Filed together, the reader took the first for something that comes
--- back by itself (2026-09-15, owner).
---
--- **Never ask this about a swap.** The comparator decides a row out by its layer on `specRank`
--- before `seq` is reached, while the two above tie on `specRank` and are settled by `seq` against
--- the rows either side.
-- UNCALLED-SINCE-V1: its callers were the v1 window's row drawing and filter, which went with it.
function DebindPrivate.IsRowOffSpec(row)
    return (row.specRank or 0) ~= 0;
end

--- **The neighbour row to swap order numbers with** the `targetIndex`th of `rows` (sorted in firing
--- order). `direction` is -1 (up) or 1 (down).
---
--- Only when `seq` alone decides between them. Then `layerRank` and `specRank` are equal as well, so
--- the two share a layer, and swapping the numbers moves exactly one place without touching a band,
--- a condition or a scope.
---
--- **The layer need not be the specialization being played.** Two rows in another one's layer share
--- a `seq` space too, and the swap moves them one place when that specialization comes round;
--- `RenumberKeyGroup` closes that group to 1..n like any other.
---
--- **Nothing else moves.** `seq` is compared only between rows of one key, so however many actions
--- of other keys sit between the two numbers, their order is untouched.
---
--- **The neighbour is the next row in `rows`, with nothing skipped.** Skipping the rows out of the
--- running once answered "already last" for a row with another under it; a neighbour it cannot swap
--- with gets its reason instead.
---
--- nil and the reason where it cannot:
---   "ALREADY_FIRST" | "ALREADY_LAST" - at an end, with nowhere to go
---   "IMPORTED" - the target is an arrival not yet accepted
---   "IMPORTANCE" | "CONDITIONAL" | "LAYER" | "SPEC" - decided at that step, before `seq`
---
--- An index out of range answers a reason too, rather than raising.
function DebindPrivate.OrderSwapNeighbor(rows, targetIndex, direction)
    if (targetIndex == nil or targetIndex < 1 or targetIndex > #rows) then
        return nil, direction < 0 and "ALREADY_FIRST" or "ALREADY_LAST";
    end

    -- **A badged row is not on the key at all** (`BuildKeyMap` leaves it out), so a number swapped
    -- with it moves a row on screen and settles nothing. Whatever draws may keep the reader from
    -- asking, and this is the one place the swap itself is refused.
    local target = rows[targetIndex];
    if (target.arrivalID) then
        return nil, "IMPORTED";
    end

    local neighborIndex = targetIndex + direction;
    if (neighborIndex < 1) then
        return nil, "ALREADY_FIRST";
    elseif (neighborIndex > #rows) then
        return nil, "ALREADY_LAST";
    end

    local axis = DebindPrivate.GetDecidingOrderAxis(rows[targetIndex], rows[neighborIndex]);
    if (axis) then
        return nil, axis;
    end

    return rows[neighborIndex];
end

do
    local SORT_KEYS = {
        LALT = 1, RALT = 2, LCTRL = 3, RCTRL = 4, LSHIFT = 5, RSHIFT = 6, LMETA = 7, RMETA = 8,
        ALT = 9, CTRL = 10, SHIFT = 11, META = 12,

        MOUSEWHEELUP = 52, MOUSEWHEELDOWN = 53,

        UP = 61, DOWN = 62, LEFT = 63, RIGHT = 64, PAGEUP = 65, PAGEDOWN = 66, BACKSPACE = 67,
        TAB = 68, SPACE = 69, ENTER = 70, ESCAPE = 71, INSERT = 72, DELETE = 73, HOME = 74,
        END = 75, PRINTSCREEN = 76, PAUSE = 77, CAPSLOCK = 78, SCROLLLOCK = 79,

        NUMPAD1 = 91, NUMPAD2 = 92, NUMPAD3 = 93, NUMPAD4 = 94, NUMPAD5 = 95, NUMPAD6 = 96,
        NUMPAD7 = 97, NUMPAD8 = 98, NUMPAD9 = 99, NUMPAD0 = 100, NUMPADDECIMAL = 101,
        NUMLOCK = 102, NUMPADDIVIDE = 103, NUMPADMULTIPLY = 104, NUMPADMINUS = 105,
        NUMPADPLUS = 106,

        F1 = 121, F2 = 122, F3 = 123, F4 = 124, F5 = 125, F6 = 126, F7 = 127, F8 = 128,
        F9 = 129, F10 = 130, F11 = 131, F12 = 132,
    };
    -- The client names mouse buttons up to 31 (KEY_BUTTON31). Compared as text, BUTTON10 would stand
    -- before BUTTON6, and both among the letters.
    for n = 1, 31 do
        SORT_KEYS["BUTTON" .. n] = 20 + n;
    end

    local parsedKeys = {};

    -- "-" is a key as well as the separator, and a binding ending in it ("SHIFT--") is that key. Split
    -- by hand: strsplit is a client global, and this file loads without one.
    local function ParseKey(key)
        local parsed = parsedKeys[key];
        if (parsed) then
            return parsed;
        end
        local rest, lastKey;
        if (string.sub(key, -1) == "-") then
            rest, lastKey = string.sub(key, 1, -2), "-";
        else
            local last = string.find(key, "-[^-]*$");
            if (last) then
                rest, lastKey = string.sub(key, 1, last - 1), string.sub(key, last + 1);
            else
                rest, lastKey = "", key;
            end
        end
        local mods = {};
        for mod in string.gmatch(rest, "[^-]+") do
            mods[#mods + 1] = mod;
        end
        parsed = { key = key, lastKey = lastKey, mods = mods };
        parsedKeys[key] = parsed;
        return parsed;
    end

    -- A name SORT_KEYS does not know sorts after every known one and among its kind by text. Without
    -- that, a hand-edited key compares nil with a number and raises inside table.sort, which stops a
    -- list half built.
    local function CompareNames(lhs, rhs)
        local l, r = SORT_KEYS[lhs], SORT_KEYS[rhs];
        if (l and r) then
            return l < r;
        elseif (l or r) then
            return l ~= nil;
        end
        return lhs < rhs;
    end

    --- Which of two binding strings ("SHIFT-F1") is listed first: the real key, then fewer
    --- modifiers, then the modifiers from the front. Two strings that differ never tie, so a list sorts
    --- the same way every time.
    function DebindPrivate.CompareKeys(lhs, rhs)
        lhs, rhs = ParseKey(lhs), ParseKey(rhs);
        if (lhs.lastKey ~= rhs.lastKey) then
            return CompareNames(lhs.lastKey, rhs.lastKey);
        end
        if (#lhs.mods ~= #rhs.mods) then
            return #lhs.mods < #rhs.mods;
        end
        for i = 1, #lhs.mods do
            local lm, rm = lhs.mods[i], rhs.mods[i];
            if (lm ~= rm) then
                return CompareNames(lm, rm);
            end
        end
        return lhs.key < rhs.key;
    end
end
