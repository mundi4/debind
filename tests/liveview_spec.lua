-- The Storage tab's live row: the account's actions as stored, not a snapshot of them
-- (`showing-live-bindings-in-storage.md`). `BuildLiveView`, `BuildAccountPayload`'s selection and
-- `CommitPayload` in `DebindStorage`.
--
-- **The view holds the profile's own action tables**, so every door out of it has to leave them
-- alone. The entry path (`GetEntryPayload`) rewrites a payload in place, which on a stored entry is
-- the point and on the profile would accept a pending action nobody accepted and move a spell's id.

return function(DebindPrivate, DebindStorage, ctx)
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
    --- Another character of this class, whose cells "Add to my bindings" can take.
    local MATE = "Player-1-MATEGUID";
    --- A character of another class.
    local ALT = "Player-1-ALTGUID";
    local PENDING = 7;
    --- A rank's id and its first rank's: what `CanonicalSpellID` answers on a client with ranks.
    local RANK, FIRST_RANK = 9999, 1000;

    --- Every value under `value` as one string, keys sorted. An array element that is in `skip` is
    --- left out, which is how an action an add appended to a list is told apart from what was there.
    local function Dump(value, skip)
        if (type(value) ~= "table") then
            return type(value) .. ":" .. tostring(value);
        end
        local keys = {};
        for k, v in pairs(value) do
            if (not (skip and skip[v])) then
                keys[#keys + 1] = k;
            end
        end
        table.sort(keys, function(lhs, rhs) return Dump(lhs) < Dump(rhs); end);
        local parts = {};
        for _, k in ipairs(keys) do
            parts[#parts + 1] = Dump(k) .. "=" .. Dump(value[k], skip);
        end
        return "{" .. table.concat(parts, ",") .. "}";
    end

    --- This character with a pending action beside an accepted one, a general action stored under a
    --- rank's id, a druid alt, a priest alt and a priest account cell.
    local function ResetProfile()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = {
                    GENERAL = { [0] = N({ { type = Constants.SPELL, value = RANK, key = "G" } }) },
                    PRIEST = { [2] = N({ { type = Constants.SPELL, value = 2, key = "P" } }) },
                },
                [GUID] = { [CLASS] = { [0] = N({
                    { type = Constants.SPELL, value = 1, key = "F" },
                    { type = Constants.SPELL, value = 5, key = "F", arrivalID = PENDING },
                }) } },
                [MATE] = { [CLASS] = { [1] = N({
                    { type = Constants.SPELL, value = RANK, key = "M" },
                    { type = Constants.SETSWITCH_TOGGLE, value = "$state1", key = "N" },
                }) } },
                [ALT] = { PRIEST = { [1] = N({ { type = Constants.SPELL, value = 3, key = "A" } }) } },
            },
            characters = {
                [GUID] = { name = "Tester", realm = "TestRealm", class = CLASS },
                [MATE] = { name = "Mate", realm = "TestRealm", class = CLASS },
                [ALT] = { name = "Alt", realm = "TestRealm", class = "PRIEST" },
            },
            switches = { account = { GENERAL = { [0] = {
                ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL },
            } } } },
            nextArrivalID = PENDING + 1,
            migrated = {},
        };
        DebindPrivate.InitDB();
        return DebindPrivate.db.global;
    end

    --- Every action in a payload's cells.
    local function AllActions(payload)
        local out = {};
        DebindStorage.ForEachPayloadLayer(payload, function(list)
            for _, action in ipairs(list) do
                out[#out + 1] = action;
            end
        end);
        return out;
    end

    local function Contains(list, wanted)
        for _, action in ipairs(list) do
            if (action == wanted) then
                return true;
            end
        end
        return false;
    end

    test("the view holds the profile's own tables, every cell of the account's", function()
        local db = ResetProfile();
        local view = DebindStorage.BuildLiveView();
        local actions = AllActions(view);
        for _, stored in ipairs({
            db.layers.account.GENERAL[0][1], db.layers.account.PRIEST[2][1], db.layers[GUID][CLASS][0][1],
            db.layers[MATE][CLASS][1][1], db.layers[MATE][CLASS][1][2], db.layers[ALT].PRIEST[1][1],
        }) do
            check(Contains(actions, stored), "missing: " .. Dump(stored));
        end
        check(#actions == 6, "holds " .. #actions);
        check(view.characters[MATE].name == "Mate" and view.characters[ALT].name == "Alt",
            "who the cells are is missing");
    end);

    -- "From This Account" leaves them out, and the view has to hold what that snapshot holds.
    test("the view leaves out an action waiting to be accepted", function()
        local db = ResetProfile();
        local pending = db.layers[GUID][CLASS][0][2];
        check(pending.arrivalID == PENDING, "the fixture's pending action");
        check(not Contains(AllActions(DebindStorage.BuildLiveView()), pending), "the pending action is in the view");
    end);

    -- **The view is built, added from and exported from, and the profile has to be byte for byte
    -- what it was**, bar the actions the add put in. The entry path fails this on the pending action's
    -- `arrivalID` and on the spell id (`GetEntryPayload`).
    test("building, adding from and exporting from the view leave the profile as it was", function()
        local db = ResetProfile();
        local camelotSpells = DebindPrivate.CamelotSpells;
        DebindPrivate.CamelotSpells = { [RANK] = FIRST_RANK };
        local ok, err = pcall(function()
            local pending, general = db.layers[GUID][CLASS][0][2], db.layers.account.GENERAL[0][1];
            local before = Dump(db.layers) .. Dump(db.pendingActions);
            local lengths = {};
            for _, list in ipairs({ db.layers.account.GENERAL[0], db.layers[GUID][CLASS][0],
                                    db.layers[MATE][CLASS][1] }) do
                lengths[list] = #list;
            end

            local view = DebindStorage.BuildLiveView();
            local mateSpell = db.layers[MATE][CLASS][1][1];
            local selection = { [mateSpell] = true, [general] = true };
            local placed, _, actions = DebindStorage.CommitPayload(view, {
                selection = selection, parts = { general = true, class = false, character = MATE },
            });
            check(placed == 2, "placed " .. tostring(placed));
            DebindStorage.BuildAccountPayload(selection);

            local added = {};
            for _, action in ipairs(actions) do
                check(action ~= mateSpell and action ~= general, "the stored table itself was placed");
                -- An add creates spell actions, and every place that does goes through
                -- `CanonicalSpellID` (`keeping-a-pinned-rank-apart-from-the-spell.md` §5).
                check(action.value == FIRST_RANK, "a copy kept the rank's id: " .. tostring(action.value));
                added[action] = true;
            end
            check(pending.arrivalID == PENDING, "the pending action was accepted: " .. tostring(pending.arrivalID));
            check(general.value == RANK and mateSpell.value == RANK,
                "a spell id moved: " .. tostring(general.value) .. ", " .. tostring(mateSpell.value));
            for list, length in pairs(lengths) do
                local now = 0;
                for _, action in ipairs(list) do
                    now = now + (added[action] and 0 or 1);
                end
                check(now == length, "a list went from " .. length .. " to " .. now);
            end
            check(Dump(db.layers, added) .. Dump(db.pendingActions) == before, "the profile changed");
        end);
        DebindPrivate.CamelotSpells = camelotSpells;
        check(ok, err);
    end);

    -- **The row has to show what "From This Account" would store now**: the same cells, the same
    -- switches, the same characters. And it starts with everything ticked, so handing that out has
    -- to be that snapshot too.
    --
    -- A switch no action uses is in both, and a ticked export leaves it to be picked.
    test("the view, and everything in it ticked and picked, are what From This Account stores", function()
        local db = ResetProfile();
        db.switches[MATE] = { [CLASS] = { [1] = { ["$state1"] = { mode = Constants.SWITCH_MODES.MANUAL,
                                                                   resetValue = true } } } };
        db.switches.account.GENERAL[0]["$unused"] = { mode = Constants.SWITCH_MODES.MANUAL, resetValue = true };
        db.switches.account.PRIEST = { [2] = { ["$unused"] = { mode = Constants.SWITCH_MODES.IGNORE } } };
        check(db.layers[GUID][CLASS][0][2].arrivalID == PENDING, "the fixture's pending action");
        local snapshot = DebindStorage.CreateAccountEntry().payload;
        local view = DebindStorage.BuildLiveView();
        for _, field in ipairs({ "layers", "switches", "characters" }) do
            check(Dump(view[field]) == Dump(snapshot[field]), "the view's " .. field .. " differ");
        end
        check(view.switches.account.GENERAL[0]["$unused"] and view.switches.account.PRIEST[2]["$unused"],
            "a switch no action uses is missing");
        local ticks = {};
        for _, action in ipairs(AllActions(view)) do
            ticks[action] = true;
        end
        check(Dump(DebindStorage.BuildAccountPayload(ticks, { "$unused" })) == Dump(snapshot), "the ticked export differs");
        check(DebindStorage.BuildAccountPayload(ticks).switches.account.GENERAL[0]["$unused"] == nil,
            "a switch nobody picked went out");
    end);

    -- Only a hand makes a cell that is no table, and one alt's must not leave the row unviewable. The
    -- same at each level above a cell: a class under a character, and a character.
    test("a cell that is no table leaves the view and the export standing", function()
        for _, plant in ipairs({
            function(db) db.layers[ALT].PRIEST[1] = "junk"; db.layers[ALT].PRIEST[2] = 5; end,
            function(db) db.layers[ALT].PRIEST = 5; end,
            function(db) db.layers[ALT] = "junk"; end,
        }) do
            local db = ResetProfile();
            plant(db);
            local ok, view = pcall(DebindStorage.BuildLiveView);
            check(ok, "the view raised: " .. tostring(view));
            check(#AllActions(view) == 5, "holds " .. #AllActions(view));
            local built, payload = pcall(DebindStorage.BuildAccountPayload);
            check(built, "the export raised: " .. tostring(payload));
        end
    end);

    -- The in-place sanitize is once a session, so a run of it that raised must not count as that once.
    test("a sanitize that raised is run again by the next view", function()
        ResetProfile();
        local real, calls = DebindPrivate.SanitizeUnloadedLayers, 0;
        DebindPrivate.SanitizeUnloadedLayers = function()
            calls = calls + 1;
            if (calls == 1) then
                error("raised");
            end
            return real();
        end;
        pcall(DebindStorage.BuildLiveView);
        pcall(DebindStorage.BuildLiveView);
        pcall(DebindStorage.BuildLiveView);
        DebindPrivate.SanitizeUnloadedLayers = real;
        check(calls == 2, "ran " .. calls .. " times");
    end);

    test("the account's payload with a selection carries only what is ticked", function()
        local db = ResetProfile();
        local toggle = db.layers[MATE][CLASS][1][2];
        local payload = DebindStorage.BuildAccountPayload({ [toggle] = true });
        local actions = AllActions(payload);
        check(#actions == 1 and actions[1].value == "$state1", "carries " .. #actions);
        check(actions[1] ~= toggle, "the stored table went out");
        check(payload.layers[MATE][CLASS][1], "not in the alt's cell");
        check(payload.switches.account.GENERAL[0]["$state1"], "the switch it names is missing");
        check(payload.characters[MATE] and payload.characters[GUID] == nil and payload.characters[ALT] == nil,
            "names characters it holds nothing of");
    end);

    -- **Another character's cells are sanitized in place the first time the view is built**
    -- (`showing-live-bindings-in-storage.md` 0절): the view draws them, and that is what that
    -- character's own login would do to them.
    test("the first view sanitizes the cells no loaded layer holds, in place", function()
        local db = ResetProfile();
        local list = db.layers[ALT].PRIEST[1];
        local broken = { type = Constants.WORLDMARKER, key = "W", conditions = "x" };
        list[#list + 1] = broken;
        local view = DebindStorage.BuildLiveView();
        check(list[2] == broken and broken.type == Constants.INVALID and broken.conditions == nil,
            "the stored action: " .. Dump(broken));
        check(Contains(AllActions(view), broken), "the view does not hold the stored table");
    end);

    -- **A tick follows its action table and nothing else** (`showing-live-bindings-in-storage.md`
    -- 2-4): a rebuilt view drops the ticks of what left it, keeps the rest, and ticks nothing new.
    -- Kept, a tick on a deleted action would go out with the next add or string.
    test("a rebuilt view keeps the ticks of what stayed and drops the rest", function()
        local db = ResetProfile();
        local list = db.layers[MATE][CLASS][1];
        local stays, goes = list[1], list[2];
        local selected = { [stays] = true, [goes] = true };
        DebindStorage.BuildLiveView();

        table.remove(list, 2);
        local arrived = { type = Constants.SPELL, value = 7, key = "Z", seq = 1 };
        list[#list + 1] = arrived;
        local dropped = DebindStorage.PruneSelection(selected, DebindStorage.BuildLiveView());

        check(dropped == 1, "said it dropped " .. tostring(dropped));
        check(selected[stays] == true, "the tick of what stayed was dropped");
        check(selected[goes] == nil, "the tick of what left survived");
        check(selected[arrived] == nil, "something new came in ticked");
    end);

    return T;
end
