-- Renumbering a key group's ordering numbers. `renumbering-a-key-group.md` is the spec.
--
-- **What this measures is where an action stands after it crosses a band.** The steps above `seq`
-- in `CompareActionOrder` (importance, conditions, layer, specialization) are what that document
-- calls a band. Raising an action's Importance sends it into another band, and while the number it
-- carries is a history unrelated to that band it landed **at the front, in the middle or at the
-- back** -- one gesture with three outcomes, and nothing on screen saying which.
--
-- **Importance is the band this file crosses.** Every action `TwoBands` plants already carries a
-- condition, so one more crosses **no** band, which is what `Settle` below uses it for.
--
-- Renumbering is what puts the premise under it. Once the number is "where this stands in its group
-- right now", the bands divide the range in order, so a number carried in can only be outside the
-- destination's range and the landing is fixed at the **end facing where it came from**.

return function(DebindPrivate)
    local Copies = require("copies")(DebindPrivate);
    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "assertion failed", 2);
        end
    end

    local Constants = DebindPrivate.Constants;
    local CLASS = Constants.PLAYER_CLASS;
    local GUID = "Player-1-TESTGUID";

    -- The same premise keygroup_spec runs on: a druid (four specs), specialization 1 active.
    check(CLASS == "DRUID", "druid assumed, got " .. tostring(CLASS));

    --- **Hover Cast는 기본값 그대로 꺼져 있다.** 이 파일이 재는 것은 번호와 순서이고, 켜져 있으면
    --- 액션마다 쌍둥이가 하나씩 더 서서 키에서 읽는 목록이 두 배가 된다.
    local function ResetProfile(layout)
        layout = layout or {};
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = { GENERAL = { [0] = layout.general or {} }, [CLASS] = layout.class or {} },
                [GUID] = { [CLASS] = layout.char or {} },
            },
            characters = { [GUID] = {} },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    --- An action one band above the default. Importance is the one axis left that a reader moves an
    --- action across on purpose, so it is what the band cases below are built from. Smaller is
    --- earlier, and `DEFAULT_IMPORTANCE` is 3.
    local function High(value, key, seq)
        return { type = Constants.SPELL, value = value, key = key, seq = seq, priority = 2 };
    end

    local function Plain(value, key, seq)
        return { type = Constants.SPELL, value = value, key = key, seq = seq };
    end

    --- The firing order on one line, so a failure shows the order rather than describing it.
    local function Order(key)
        local out = {};
        for i, row in ipairs(DebindPrivate.CollectActionsForKey(key)) do
            out[i] = tostring(row.action.value);
        end
        return table.concat(out, " ");
    end

    --- The group's numbers in order. Anything but `1 2 3 ...` means the renumber did not run, or ran
    --- over something other than the drawn order.
    local function Seqs(key)
        local out = {};
        for i, row in ipairs(DebindPrivate.CollectActionsForKey(key)) do
            out[i] = tostring(row.action.seq);
        end
        return table.concat(out, " ");
    end

    --- The order `BuildKeyMap` ended up with, as a string of values.
    ---
    --- **The other end of the same walk.** Everything above reads `CollectActionsForKey`, which is
    --- the list the **window draws**; this reads what the build handed the secure side. They are two
    --- walks over one profile, and nothing but a case like this makes them agree -- a reader shown
    --- one order while the key fires in another has no way to find out.
    ---
    --- Records the solver dropped are not in it, which is the point of asking here.
    local function KeyMapOrder(key)
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        -- Without the self and focus twins, which ride with their action and add nothing to its place.
        local bindings = require("castmod").without(Constants, DebindPrivate.KeyMap[key]);
        if (not bindings) then return "<none>"; end
        local out = {};
        for i = 1, #bindings do out[i] = tostring(bindings[i].value); end
        return table.concat(out, " ");
    end

    local function Find(key, value, arrivalID)
        for _, row in ipairs(DebindPrivate.CollectActionsForKey(key, nil, arrivalID)) do
            if (row.action.value == value) then
                return row.action;
            end
        end
    end

    --- Turning one condition on or off, on the action's copy. **Writing the value in the copy and
    --- passing it to `UpdateActions` is the whole of it.** A condition sits inside
    --- `action.conditions`, and the last one going leaves no table behind (`PruneConditions`,
    --- `CleanUpDB`): an empty one would class an action with no condition as conditional, and the
    --- bands would not split.
    local function Edit(action, field, value)
        Copies.Update({ action }, function(copies)
            local copy = copies[1];
            if (Constants.IsConditionField(field)) then
                if (value == nil) then
                    if (copy.conditions) then
                        copy.conditions[field] = nil;
                        if (next(copy.conditions) == nil) then
                            copy.conditions = nil;
                        end
                    end
                else
                    copy.conditions = copy.conditions or {};
                    copy.conditions[field] = value;
                end
            else
                copy[field] = value;
            end
        end);
    end

    --- One key holding two bands, with the numbers **deliberately planted out of step**.
    ---
    --- The important band holds 10, 20 and 30 while the ordinary one holds 2, 25 and 99. Raise the
    --- Importance of one of the ordinary three and its number falls in front of the 10-30 range,
    --- inside it, or behind it -- values picked so all three outcomes are reachable. Had the numbers
    --- lined up with the drawn order, this file would measure nothing.
    ---
    --- **The stored array's order is out of step with the drawn order too.** Renumbering in array
    --- order would turn that mismatch into the firing order, and what has to be numbered is what is
    --- drawn.
    ---
    --- **Each one carries `combat`.** Without it the first condition an edit puts on crosses the
    --- conditions band, and the cases below that mean to cross none would cross one.
    local function TwoBands()
        local function Conditional(action)
            action.conditions = { combat = true };
            return action;
        end
        ResetProfile({
            general = {
                Conditional(Plain(23, "F", 99)),
                Conditional(High(11, "F", 10)),
                Conditional(Plain(22, "F", 25)),
                Conditional(High(13, "F", 30)),
                Conditional(Plain(21, "F", 2)),
                Conditional(High(12, "F", 20)),
            },
        });
        check(Order("F") == "11 12 13 21 22 23", "planted order: " .. Order("F"));
    end

    --- Sends **one edit through** ahead of the numbers that are out of step.
    ---
    --- The invariant stands by induction: if the numbers lined up with the drawn order before an
    --- edit, they line up after it. Numbers out of step from an older profile are outside that
    --- induction, and the first edit reaching the group is what brings them inside it. Every toggle
    --- below is the edit **after** that one.
    ---
    --- This priming edit crosses no band itself (one more condition on an action that already has
    --- one), so nothing moves and only the numbers are tidied -- which the first test below stands
    --- up on its own.
    local function Settle()
        Edit(Find("F", 12), "stealth", true);
    end

    ---------------------------------------------------------------------------
    -- An edit inside one band moves nothing
    ---------------------------------------------------------------------------

    -- Refining conditions is most of what editing is, and losing the place every time is not on.
    -- `isConditional` is derived, so one more condition on an action that already has one leaves the
    -- band where it was.
    test("an edit that crosses no band moves nothing", function()
        TwoBands();

        Edit(Find("F", 12), "stealth", true);

        check(Order("F") == "11 12 13 21 22 23", "order moved: " .. Order("F"));
    end);

    -- What the renumber numbers is **the drawn order**. Numbering in array order would pass the test
    -- above -- nothing moves on the first pass either way -- and split the order from the next edit
    -- onwards.
    test("renumbering hands out 1..n in the drawn order", function()
        TwoBands();

        Edit(Find("F", 12), "stealth", true);

        check(Seqs("F") == "1 2 3 4 5 6", "numbers: " .. Seqs("F"));
    end);

    ---------------------------------------------------------------------------
    -- Crossing a band lands at the end facing where it came from
    ---------------------------------------------------------------------------

    --- Whether the action whose Importance was raised stands at the **back** of the important band.
    --- That band is the earlier one, so a number arriving from behind it is larger than everything
    --- in its range, which is the back.
    local function ExpectBackOfImportantBand(value, expected)
        TwoBands();
        Settle();

        Edit(Find("F", value), "priority", 2);

        check(Order("F") == expected, "order: " .. Order("F"));
    end

    -- **All three land in the same place.** Without renumbering these three were exactly the front,
    -- the middle and the back: 21 holds 2 and so came before the whole important band (10-30), 22
    -- holds 25 and landed between 20 and 30, 23 holds 99 and landed behind. One gesture with three
    -- outcomes, and nothing on screen said which.
    test("raising Importance lands at the back of that band -- the one that went first", function()
        ExpectBackOfImportantBand(21, "11 12 13 21 22 23");
    end);

    test("raising Importance lands at the back of that band -- the one that went middle", function()
        ExpectBackOfImportantBand(22, "11 12 13 22 21 23");
    end);

    test("raising Importance lands at the back of that band -- the one that went last", function()
        ExpectBackOfImportantBand(23, "11 12 13 23 21 22");
    end);

    -- The other direction. The ordinary band is the later one, so a number arriving from in front is
    -- smaller than everything in its range and lands at the **front**. Leaving is "the near front"
    -- and returning is "the near back", so lowering and raising again does not put the action back
    -- where it was -- an unavoidable cost of renumbering at all, which the document argues out
    -- under "복구 불가는 구조적이다".
    test("lowering Importance lands at the front of the ordinary band", function()
        TwoBands();
        Settle();

        Edit(Find("F", 11), "priority", nil);

        check(Order("F") == "12 13 11 21 22 23", "order: " .. Order("F"));
    end);

    ---------------------------------------------------------------------------
    -- Leaving a group and coming back
    ---------------------------------------------------------------------------

    -- **The number goes with the key.** It means "which of this key's actions goes first", so with
    -- no key there is no place for it to be, and leaving it there leaves not a place but **a number
    -- from somewhere**. The remaining group closes to 1..n -- nothing walks out holding a number, so
    -- there is nothing to collide with.
    test("taking the key away drops the number and closes the group", function()
        ResetProfile({
            general = { Plain(11, "F", 1), Plain(12, "F", 2), Plain(13, "F", 3) },
        });

        local leaving = Find("F", 12);
        Copies.ClearKey({ leaving });

        check(leaving.seq == nil, "number kept: " .. tostring(leaving.seq));
        check(Seqs("F") == "1 2", "remaining group: " .. Seqs("F"));
    end);

    -- **Giving the key back is an arrival.** Letting it resume its place would leave the window
    -- answering two round trips differently -- toggling a condition off and on does not come back
    -- (structurally, as long as renumbering runs) while unbinding and rebinding would. And a reader
    -- rebinding days later does not know the action was ever on this key.
    test("rebinding the same key lands at the back", function()
        ResetProfile({
            general = { Plain(11, "F", 1), Plain(12, "F", 2), Plain(13, "F", 3) },
        });

        local action = Find("F", 12);
        Copies.ClearKey({ action });
        Copies.SetKey({ action }, "F");

        check(Order("F") == "11 13 12", "order: " .. Order("F"));
        check(Seqs("F") == "1 2 3", "numbers: " .. Seqs("F"));
    end);

    -- **Binding a different key gives the same answer.** The number carried used to point into the
    -- middle of the destination group, so walking into a group of eight holding a 5 landed fifth --
    -- the symptom this document exists to remove, surviving on this one path.
    test("binding a different key lands at the back of that band", function()
        ResetProfile({
            general = {
                Plain(11, "F", 1), Plain(12, "F", 2), Plain(13, "F", 3),
                Plain(21, "G", 1), Plain(22, "G", 2), Plain(23, "G", 3), Plain(24, "G", 4),
            },
        });

        local wanderer = Find("F", 13);
        Copies.ClearKey({ wanderer });
        Copies.SetKey({ wanderer }, "G");

        check(Order("G") == "21 22 23 24 13", "order: " .. Order("G"));
    end);

    -- An action being given a key for the first time goes through the same place. A newly bound key
    -- always starting behind what was already there is why `seq` exists (`SetKey`).
    test("a first key lands at the back of that band", function()
        ResetProfile({
            general = { High(11, "F", 1), High(12, "F", 2), Plain(21, "F", 3) },
        });

        local fresh = { type = Constants.SPELL, value = 14, priority = 2 };
        DebindPrivate.GetProfileLayer(1):Insert(fresh);
        Copies.SetKey({ fresh }, "F");

        -- The back of the important band, which is in front of the ordinary 21.
        check(Order("F") == "11 12 14 21", "order: " .. Order("F"));
    end);

    -- **Taking the badge off moves an action between groups** on the same key: out of its arrival's
    -- `(F, 4)` and into the reader's own `(F, nil)`. It brings the number it had in the arrival's
    -- group, which says nothing about the reader's, so left as it was it ties with the reader's own.
    -- It lands at the back, in the order the arrival had, and both groups close up.
    test("taking the badge off lands at the back of the reader's own group", function()
        local function Arrived(value, seq)
            local action = Plain(value, "F", seq);
            action.arrivalID = 4;
            return action;
        end
        ResetProfile({
            general = { Plain(11, "F", 1), Plain(12, "F", 2), Arrived(41, 1), Arrived(42, 2), Arrived(43, 3) },
        });

        Copies.TakeBadgesOff({ Find("F", 42, 4), Find("F", 41, 4) });

        check(Order("F") == "11 12 41 42", "order: " .. Order("F"));
        check(Seqs("F") == "1 2 3 4", "the reader's group: " .. Seqs("F"));
        check(Find("F", 43, 4).seq == 1, "the arrival's group: " .. tostring(Find("F", 43, 4).seq));
    end);

    ---------------------------------------------------------------------------
    -- The arrows, deleting, and moving between layers
    ---------------------------------------------------------------------------

    --- A swap of two order numbers, the write `OrderSwapNeighbor` answers for.
    local function Swap(a, b)
        check(Copies.Swap(a, b), "the swap was refused");
    end

    ---------------------------------------------------------------------------
    -- And the same numbers reach the solver
    ---------------------------------------------------------------------------

    -- **The order is the only difference between these two.** Both are conditional, at the same
    -- importance, in one layer, so they share a band and nothing but `seq` can split them. With the
    -- narrow one in front both survive; with the broad one in front the narrow one sits entirely
    -- inside it and the solver drops it. So what this measures is not that the numbers changed but
    -- that they **reached the solver** -- the drawn order alone cannot tell those apart.
    test("the arrows' order reaches the solver", function()
        ResetProfile({
            general = {
                { type = Constants.SPELL, value = 116, key = "F", seq = 1,
                    conditions = { combat = true, stealth = true } },
                { type = Constants.SPELL, value = 585, key = "F", seq = 2,
                    conditions = { combat = true } },
            },
        });
        check(KeyMapOrder("F") == "116 585", "planted: " .. KeyMapOrder("F"));

        Swap(Find("F", 585), Find("F", 116));
        check(KeyMapOrder("F") == "585",
            "the broad one in front and the narrow one survived: " .. KeyMapOrder("F"));

        -- Swapping back and watching it come alive again. Without this the case also passes on a
        -- key that only ever held one record.
        Swap(Find("F", 116), Find("F", 585));
        check(KeyMapOrder("F") == "116 585", "it did not come back: " .. KeyMapOrder("F"));
    end);

    -- **Crossing a band, read off the build.** The drawn order says where the action landed; this
    -- says the build agrees.
    --
    -- **Four conditions on four different axes.** `TwoBands` above splits by importance and leaves
    -- three records saying the same thing in each band, which is fine for a drawn order and useless
    -- here: the solver keeps the first of each and what would be measured is a deletion rather than
    -- a position.
    --
    -- **The numbers are planted out of step on purpose.** Lined up with the drawn order this
    -- measures nothing; `4` carries a 15, which would put it in the **middle** of the upper band if
    -- the number came across with it instead of being renumbered to the near end.
    test("a band crossing lands at the near end in the built order too", function()
        ResetProfile({
            general = {
                { type = Constants.SPELL, value = 1, key = "F", priority = 1, seq = 10,
                    conditions = { combat = true } },
                { type = Constants.SPELL, value = 2, key = "F", priority = 1, seq = 20,
                    conditions = { stealth = true } },
                { type = Constants.SPELL, value = 3, key = "F", seq = 2,
                    conditions = { mounted = true } },
                { type = Constants.SPELL, value = 4, key = "F", seq = 15,
                    conditions = { bartakeover = Constants.BARTAKEOVER_PETBATTLE } },
            },
        });
        check(KeyMapOrder("F") == "1 2 3 4", "planted: " .. KeyMapOrder("F"));

        -- **One edit through first**, for the reason `Settle` gives: the numbers are out of step
        -- until an edit reaches the group, and every case here is about the edit *after* that one.
        -- This one crosses no band -- a second condition on an action that already has one -- so it
        -- moves nothing and only closes the group up to 1..4.
        Edit(Find("F", 3), "stealth", false);
        check(KeyMapOrder("F") == "1 2 3 4", "the priming edit moved something: " .. KeyMapOrder("F"));

        Edit(Find("F", 4), "priority", 1);
        check(KeyMapOrder("F") == "1 2 4 3",
            "the crossing did not land at the near end of its new band: " .. KeyMapOrder("F"));
    end);

    test("the arrows move exactly one step and a round trip comes back", function()
        ResetProfile({
            general = { Plain(11, "F", 1), Plain(12, "F", 2), Plain(13, "F", 3) },
        });

        Swap(Find("F", 12), Find("F", 11));
        check(Order("F") == "12 11 13", "one step up: " .. Order("F"));

        Swap(Find("F", 12), Find("F", 11));
        check(Order("F") == "11 12 13", "and back down: " .. Order("F"));
        check(Seqs("F") == "1 2 3", "numbers: " .. Seqs("F"));
    end);

    -- A deleted action has no number to walk out with, which is why deleting closes the group up.
    test("deleting closes the group to 1..n", function()
        ResetProfile({
            general = { Plain(11, "F", 1), Plain(12, "F", 2), Plain(13, "F", 3) },
        });

        local layer = DebindPrivate.GetProfileLayer(1);
        layer:Remove(Find("F", 12));
        layer:RenumberKeyGroup("F");

        check(Order("F") == "11 13", "order: " .. Order("F"));
        check(Seqs("F") == "1 2", "numbers: " .. Seqs("F"));
    end);

    -- The path moving and copying between layers goes through. The number carried belongs to the
    -- other group, so it is dropped and the action stands at the back of its band in the group it
    -- landed in.
    test("arriving in another layer lands at the back of that band", function()
        ResetProfile({
            general = { High(11, "F", 1) },
            class = { [0] = { High(51, "F", 1), High(52, "F", 2), Plain(61, "F", 3) } },
        });

        -- Move 11 out of the general layer into class/shared. It arrives holding that layer's 1.
        local moving = Find("F", 11);
        DebindPrivate.GetProfileLayer(1):Remove(moving);
        local destLayer = DebindPrivate.GetProfileLayer(2);
        destLayer:Insert(moving);
        destLayer:PlaceInKeyGroup(moving);

        -- Keeping the 1 it came with would have put it in front of 51.
        check(Order("F") == "51 52 11 61", "order: " .. Order("F"));
        check(Seqs("F") == "1 2 3 4", "numbers: " .. Seqs("F"));
    end);

    -- **Arriving with no key means arriving with no number.** A number is a place among the actions
    -- sharing a key, so one held while there is no key is a place in some group this action is not
    -- in. Everything that reads `seq` now reads it unguarded (`MakeRow`, `SetKey`), and
    -- this line is what makes that safe.
    test("arriving with no key drops the number carried", function()
        ResetProfile({ general = {} });

        -- A keyless action that came from another layer holding a 5.
        local arriving = { type = Constants.SPELL, value = 71, seq = 5 };
        local layer = DebindPrivate.GetProfileLayer(1);
        layer:Insert(arriving);
        layer:PlaceInKeyGroup(arriving);

        check(arriving.seq == nil, "number kept: " .. tostring(arriving.seq));
    end);

    ---------------------------------------------------------------------------
    -- How far a renumber reaches
    ---------------------------------------------------------------------------

    -- The number is read inside one (layer, key) and nowhere wider, so the renumber stops there too.
    -- Walking the layer's other keys would drag the places a reader set on those keys along with an
    -- edit that had nothing to do with them.
    test("another key in the same layer is left alone", function()
        ResetProfile({
            general = {
                High(11, "F", 10),
                Plain(21, "F", 2),
                Plain(31, "G", 1),
                Plain(32, "G", 2),
            },
        });
        -- Planted after loading, which numbers every group 1..n: a group already at 1..n would read
        -- the same whether the renumber reached it or not.
        local planted = { Find("G", 31), Find("G", 32) };
        planted[1].seq, planted[2].seq = 7, 9;

        Edit(Find("F", 21), "priority", 2);

        check(Seqs("G") == "7 9", "G's numbers changed: " .. Seqs("G"));
    end);

    -- **The answer must not hang on `sort`'s internals.** With several ties `table.sort` scatters the
    -- equals wholesale -- invisible on the three-element groups above, visible at around eight. The
    -- renumber's answer is stored immediately, so one scatter sticks and the next pass scatters
    -- differently.
    --
    -- Only a hand-edited file gets this far. **The numbers are planted after loading** -- `InitDB`
    -- ends in `CleanUpDB`, which numbers every group 1..n first (`SanitizeLayerActions`).
    test("several ties are ordered by array position", function()
        ResetProfile({
            general = {
                Plain(1, "F", 1), Plain(2, "F", 2), Plain(3, "F", 3), Plain(4, "F", 4),
                Plain(5, "F", 5), Plain(6, "F", 6), Plain(7, "F", 7), Plain(8, "F", 8),
            },
        });

        local layer = DebindPrivate.GetProfileLayer(1);
        for i = 1, 8 do
            layer:GetAction(i).seq = (i % 2 == 1) and 2 or 1;
        end

        layer:RenumberKeyGroup("F");

        -- The ones holding 1 first in array order, then the ones holding 2 in array order.
        check(Order("F") == "2 4 6 8 1 3 5 7", "order: " .. Order("F"));
    end);

    -- Every layer counts from 1 again. `seq` means something inside one layer only (the comparator
    -- splits on layerRank first), so numbers repeating across layers never meet.
    --
    -- **A band is wider than a layer.** The `importance` step sits above the `layer` step, so the
    -- important band crosses layers (51 and 11 come together, then 61 and 21). Filtering that order
    -- down to one layer still leaves the relative order it had in the whole list, which is why a
    -- renumber running inside one layer still numbers by the drawn order.
    test("a key spanning layers counts from 1 in each", function()
        ResetProfile({
            general = { High(11, "F", 40), Plain(21, "F", 50) },
            class = { [0] = { High(51, "F", 60), Plain(61, "F", 70) } },
        });

        Edit(Find("F", 11), "stealth", true);
        Edit(Find("F", 51), "stealth", true);

        -- The important band (51, 11) comes first, and inside it class/shared outranks general.
        check(Order("F") == "51 11 61 21", "order: " .. Order("F"));
        check(Seqs("F") == "1 1 2 2", "numbers: " .. Seqs("F"));
    end);

    return T;
end
