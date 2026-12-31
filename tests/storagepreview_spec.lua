-- What the Storage panel's right column asks of a source's cells (`DebindStorage/Preview.lua`, through
-- the door in `Debind/UI.lua`): the headers by where `ImportAddress` would put each cell, the rows of one
-- header, the copy of one row and the members that can be ticked, and for an entry the same cells grouped by key.
-- The source is the live account or an entry.
--
-- **Asked through the door**, since what the window gets is what the door hands out: records of values, and
-- for an action a copy, a registered one only where a layer of this session holds it.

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
    local UI = DebindPrivate.UIDoor;
    local CLASS = Constants.PLAYER_CLASS;
    local GUID = "Player-1-TESTGUID";
    --- Another character of this class, and one of another class.
    local MATE = "Player-1-MATEGUID";
    local ALT = "Player-1-ALTGUID";
    local PENDING = 7;
    local LIVE = Constants.STORE_LIVE_SOURCE;

    --- A spell named by its text, which `NameAndIconForAction` answers as it is: the rows sort by it.
    local function Spell(name, key, extra)
        local action = { type = Constants.SPELL, value = name, key = key };
        for field, value in pairs(extra or {}) do
            action[field] = value;
        end
        return action;
    end

    --- The account's cells, this character's, a mate's of this class and an alt's of another, with a pending
    --- action in this character's. 10 actions are shown, 11 are stored.
    local function ResetProfile()
        _G.DebindStorageVars = nil;
        local N = ctx.Numbered;
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = {
                account = {
                    GENERAL = { [0] = N({ Spell("Gen", "G") }) },
                    [CLASS] = { [0] = N({ Spell("Cls", "C") }), [2] = N({ Spell("Spec", "D") }) },
                    MAGE = { [2] = N({ Spell("Prs", "P") }) },
                },
                [GUID] = { [CLASS] = { [0] = N({
                    Spell("Bravo", "K1"),
                    Spell("Pending", "K3", { arrivalID = PENDING }),
                    Spell("Alpha", "K2"),
                    Spell("Aardvark", "K1"),
                }) } },
                [MATE] = { [CLASS] = { [1] = N({
                    Spell("Mmm", "M"),
                    { type = Constants.SETSWITCH_TOGGLE, value = "$state1", key = "N" },
                }) } },
                [ALT] = { MAGE = { [1] = N({ Spell("Alt1", "A") }) } },
            },
            characters = {
                [GUID] = { name = "Tester", realm = "TestRealm", class = CLASS },
                [MATE] = { name = "Mate", realm = "TestRealm", class = CLASS },
                -- Named last of the three, with a key that sorts before the mate's.
                [ALT] = { name = "Zulu", realm = "TestRealm", class = "MAGE" },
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

    --- The header of the source that is `kind`/`ownerKind`/`class`/`spec`.
    local function Header(buckets, ownerKind, class, spec, kind)
        for _, bucket in ipairs(buckets) do
            if (bucket.ownerKind == ownerKind and bucket.class == class and bucket.spec == spec
                and bucket.kind == (kind or "layer") and (bucket.ownerName == nil or true)) then
                return bucket;
            end
        end
        error("no header for " .. tostring(ownerKind) .. "/" .. tostring(class) .. "/" .. tostring(spec), 2);
    end

    --- The rows as "name#index", the name being what the core calls the action.
    local function Names(rows, source, revision)
        local out = {};
        for i, row in ipairs(rows) do
            local copy = UI.GetStoreRowCopy(source, revision, row.cell, row.index);
            out[i] = (DebindPrivate.NameAndIconForAction(copy)) .. "#" .. row.index;
        end
        return table.concat(out, ",");
    end

    --- An entry made of the live account now.
    local function SnapshotOfAccount()
        return DebindStorage.CreateAccountEntry();
    end

    -- **A header is named by where [Add to my bindings] would put the cell**, not by the cell's own address:
    -- every camelot class has one specialization and no layer for it, so a retail string's cells of
    -- specializations land in the class layer and are shown there.
    if (require("wow_shim").world.client == "camelot") then
        test("camelot: the cells of a retail class's specializations are one header, the class layer's", function()
            ResetProfile();
            local entry = SnapshotOfAccount();
            entry.payload.layers.account[CLASS][3] = { Spell("Third", "T") };
            local preview = UI.GetStoreBuckets(entry.id);
            local classHeaders = {};
            for _, bucket in ipairs(preview.buckets) do
                if (bucket.ownerKind == "account" and bucket.class == CLASS) then
                    classHeaders[#classHeaders + 1] = bucket.spec .. "=" .. bucket.count;
                end
            end
            check(table.concat(classHeaders, " ") == "0=3", "class headers: " .. table.concat(classHeaders, " "));
            local header = Header(preview.buckets, "account", CLASS, 0);
            local rows = UI.GetStoreBucketRows(entry.id, preview.revision, header.id);
            check(#rows == 3, "rows " .. #rows);
        end);
        return T;
    end

    test("the headers stand by owner and by where the cell is placed, with the actions shown counted", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local text = {};
        for i, bucket in ipairs(preview.buckets) do
            text[i] = bucket.ownerKind .. "/" .. tostring(bucket.scope) .. "/" .. tostring(bucket.class) .. "/"
                .. tostring(bucket.spec) .. "=" .. bucket.count;
        end
        local want = {
            "account/general/nil/0=1",
            "account/class/" .. CLASS .. "/0=1",
            "account/class/" .. CLASS .. "/2=1",
            "account/class/MAGE/2=1",
            "self/character/" .. CLASS .. "/0=3",
            "other/character/" .. CLASS .. "/1=2",
            "other/character/MAGE/1=1",
        };
        check(table.concat(text, " ") == table.concat(want, " "), "headers: " .. table.concat(text, " "));
        check(preview.total == 10, "total " .. tostring(preview.total));
        local alt = Header(preview.buckets, "other", "MAGE", 1);
        check(alt.ownerName == "Zulu" and alt.ownerRealm == "TestRealm" and alt.ownerKey == ALT,
            "the alt: " .. tostring(alt.ownerName) .. ", " .. tostring(alt.ownerKey));
        check(Header(preview.buckets, "account", nil, 0).ownerName == nil, "the account has a name");
    end);

    test("a header holds the actions shown and a pending one is left out, the stored index kept", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local rows = UI.GetStoreBucketRows(LIVE, preview.revision, own.id);
        check(#rows == 3 and own.count == 3, "rows " .. #rows .. ", count " .. own.count);
        -- Aardvark and Bravo share K1 and Aardvark leads it; Alpha is K2 alone. The pending action (2) is no row.
        local values = {};
        for i, row in ipairs(rows) do
            values[i] = UI.GetStoreRowCopy(LIVE, preview.revision, row.cell, row.index).value .. "#" .. row.index;
        end
        check(table.concat(values, ",") == "Aardvark#4,Bravo#1,Alpha#3", "rows: " .. table.concat(values, ","));
    end);

    test("the rows of a header are a key's actions together, by the name of its first, ties broken by the key", function()
        ResetProfile();
        local db = DebindPrivate.db.global;
        local list = db.layers[ALT].MAGE[1];
        -- Two groups whose first action has the same name: CompareKeys orders them, in either order stored.
        list[#list + 1] = Spell("Twin", "F2");
        list[#list + 1] = Spell("Twin", "F1");
        -- Names are compared in lower case: a capital would otherwise sort ahead of every small letter.
        list[#list + 1] = Spell("Zed", "F9");
        list[#list + 1] = Spell("alpha2", "F8");
        local preview = UI.GetStoreBuckets(LIVE);
        local alt = Header(preview.buckets, "other", "MAGE", 1);
        local rows = UI.GetStoreBucketRows(LIVE, preview.revision, alt.id);
        local keys = {};
        for i, row in ipairs(rows) do
            keys[i] = UI.GetStoreRowCopy(LIVE, preview.revision, row.cell, row.index).key;
        end
        check(table.concat(keys, ",") == "F8,A,F1,F2,F9", "keys: " .. table.concat(keys, ","));
    end);

    test("a copy of a loaded cell is the registered one, any other is a field copy no write takes", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local mate = Header(preview.buckets, "other", CLASS, 1);
        local ownRows = UI.GetStoreBucketRows(LIVE, preview.revision, own.id);
        local mateRows = UI.GetStoreBucketRows(LIVE, preview.revision, mate.id);
        check(ownRows[1].loaded == true and mateRows[1].loaded == false, "loaded: " .. tostring(ownRows[1].loaded)
            .. ", " .. tostring(mateRows[1].loaded));

        local copy, registered = UI.GetStoreRowCopy(LIVE, preview.revision, ownRows[1].cell, ownRows[1].index);
        local stored = db.layers[GUID][CLASS][0][ownRows[1].index];
        check(registered == true and copy ~= stored and DebindPrivate.OriginalOfAction(copy) == stored,
            "the loaded copy is not the registered one");
        check(copy == DebindPrivate.CopyOfAction(stored), "not the action's own copy");

        local field, fieldRegistered = UI.GetStoreRowCopy(LIVE, preview.revision, mateRows[1].cell, mateRows[1].index);
        local storedMate = db.layers[MATE][CLASS][1][mateRows[1].index];
        check(fieldRegistered == false and field ~= storedMate and DebindPrivate.OriginalOfAction(field) == nil,
            "the unloaded copy is registered or is the stored table");
        check(field.type == storedMate.type and field.value == storedMate.value and field.key == storedMate.key,
            "the field copy lost a field");
        local ok, err = pcall(UI.DeleteActions, { field });
        check(not ok and tostring(err):find("a table CopyOfAction did not hand out", 1, true),
            "a write handed the field copy: " .. tostring(err));
        check(#db.layers[MATE][CLASS][1] == 2, "the write reached the stored list");
    end);

    test("a copy of an entry's action is a field copy, and the entry's own tables stay in the store", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local general = Header(preview.buckets, "account", nil, 0);
        local rows = UI.GetStoreBucketRows(entry.id, preview.revision, general.id);
        local copy, registered = UI.GetStoreRowCopy(entry.id, preview.revision, rows[1].cell, rows[1].index);
        local stored = entry.payload.layers.account.GENERAL[0][1];
        check(registered == false and copy ~= stored and copy.value == stored.value, "not a field copy");
        check(DebindPrivate.OriginalOfAction(copy) == nil, "registered");
        check(rows[1].loaded == false, "an entry's row is loaded");
    end);

    test("a revision that is not current answers nil, for the profile and for the store", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local rows = UI.GetStoreBucketRows(LIVE, preview.revision, own.id);
        check(rows and UI.GetStoreMembers(LIVE, preview.revision), "nil before anything was written");

        UI.DeleteActions({ rows[1] and UI.GetStoreRowCopy(LIVE, preview.revision, rows[1].cell, rows[1].index) });
        check(UI.GetStoreBucketRows(LIVE, preview.revision, own.id) == nil, "rows of a stale profile");
        check(UI.GetStoreRowCopy(LIVE, preview.revision, rows[1].cell, rows[1].index) == nil, "a copy of a stale profile");
        check(UI.GetStoreMembers(LIVE, preview.revision) == nil, "members of a stale profile");
        local again = UI.GetStoreBuckets(LIVE);
        check(again.revision ~= preview.revision, "the revision did not move");
        check(UI.GetStoreBucketRows(LIVE, again.revision, own.id) ~= nil, "the new revision is refused");

        local entry = SnapshotOfAccount();
        local snap = UI.GetStoreBuckets(entry.id);
        local general = Header(snap.buckets, "account", nil, 0);
        check(UI.GetStoreBucketRows(entry.id, snap.revision, general.id), "the entry's rows");
        DebindStorage.SetEntryText(entry, "renamed", nil);
        check(UI.GetStoreBucketRows(entry.id, snap.revision, general.id) == nil, "rows of a stale store");
    end);

    -- The account's General is stored under the key "GENERAL", which is no class. A header and a row are of the
    -- same class for the same cell, in a snapshot (an unloaded cell) and in the live row (a loaded one).
    test("a header and a row say the account's General is of no class, and a class cell of its class", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        for _, source in ipairs({ LIVE, entry.id }) do
            local preview = UI.GetStoreBuckets(source);
            local general = Header(preview.buckets, "account", nil, 0);
            local rows = UI.GetStoreBucketRows(source, preview.revision, general.id);
            check(#rows == 1 and rows[1].class == nil, tostring(source) .. ": the row of General says class " .. tostring(rows[1].class));
            local own = Header(preview.buckets, "account", CLASS, 0);
            check(UI.GetStoreBucketRows(source, preview.revision, own.id)[1].class == CLASS, tostring(source) .. ": a class cell");
        end
    end);

    -- The write is in the profile whether or not the rebuild after it survives.
    test("a write whose rebuild raises still leaves what was built before it stale", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local row = UI.GetStoreBucketRows(LIVE, preview.revision, own.id)[1];
        local copy = UI.GetStoreRowCopy(LIVE, preview.revision, row.cell, row.index);
        local real = DebindPrivate.UpdateBindings;
        DebindPrivate.UpdateBindings = function() error("the rebuild raised", 0); end;
        local ok = pcall(UI.DeleteActions, { copy });
        DebindPrivate.UpdateBindings = real;
        check(not ok and #db.layers[GUID][CLASS][0] == 3, "the setup: the write did not happen or the rebuild did not raise");
        check(UI.GetStoreBucketRows(LIVE, preview.revision, own.id) == nil, "rows of a profile that was written still answer");
    end);

    test("what was kept for an entry goes when another entry is asked for, readable or not", function()
        ResetProfile();
        local first = SnapshotOfAccount();
        local broken = SnapshotOfAccount();
        broken.payload.v = 99999;
        local preview = UI.GetStoreBuckets(first.id);
        local general = Header(preview.buckets, "account", nil, 0);
        check(UI.GetStoreBucketRows(first.id, preview.revision, general.id), "the setup");
        check(UI.GetStoreBuckets(broken.id) == nil, "the broken entry was read");
        check(UI.GetStoreBucketRows(first.id, preview.revision, general.id) == nil, "the first entry's cells are still kept");
    end);

    test("a header nobody asked for in this revision is a defect that raises", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local ok, err = pcall(UI.GetStoreBucketRows, LIVE, preview.revision, "owner|nobody");
        check(not ok and tostring(err):find("is no header of this source", 1, true), "raised: " .. tostring(err));
    end);

    test("the members are the registered copies of a loaded cell and the row ids of any other", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local members = UI.GetStoreMembers(LIVE, preview.revision);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local mate = Header(preview.buckets, "other", CLASS, 1);
        check(#members[own.id] == 3 and #members[mate.id] == 2, "sizes " .. #members[own.id] .. ", " .. #members[mate.id]);
        for _, key in ipairs(members[own.id]) do
            check(type(key) == "table" and DebindPrivate.OriginalOfAction(key) ~= nil, "a loaded member is no registered copy");
        end
        local rows = UI.GetStoreBucketRows(LIVE, preview.revision, mate.id);
        local ids = {};
        for _, row in ipairs(rows) do
            ids[row.id] = true;
        end
        for _, key in ipairs(members[mate.id]) do
            check(type(key) == "string" and ids[key], "an unloaded member is not a row id: " .. tostring(key));
        end
        local pending = db.layers[GUID][CLASS][0][2];
        for _, key in ipairs(members[own.id]) do
            check(DebindPrivate.OriginalOfAction(key) ~= pending, "the pending action is a member");
        end
        local total = 0;
        for _, keys in pairs(members) do
            total = total + #keys;
        end
        check(total == preview.total, "members " .. total .. ", total " .. preview.total);
    end);

    test("what a header counts is what a string carries and what an add places or turns away", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        -- One character of this class, so that an add takes all of it.
        entry.payload.layers[MATE] = nil;
        local preview = UI.GetStoreBuckets(entry.id);
        local payload = DebindStorage.GetEntryPayload(entry);
        local placements, skipped = DebindStorage.PlanArrival(payload, {
            parts = { general = true, class = true, character = GUID },
        });
        -- What `ExportPayload` encodes; the encoding itself is `export_spec`'s.
        local _, carried = DebindStorage.CountEntry({ payload = DebindStorage.FilterPayload(payload, nil) });
        check(preview.total == 8, "total " .. preview.total);
        check(carried == preview.total, "the string carries " .. carried);
        check(#placements + skipped == preview.total, "an add places " .. #placements .. " and turns away " .. skipped);
        local sum = 0;
        for _, bucket in ipairs(preview.buckets) do
            sum = sum + bucket.count;
        end
        check(sum == preview.total, "the headers add up to " .. sum);
    end);

    -- **One header per class nobody plays here** (owner, `importing-switches-row-by-row.md` 2-4): a retail string read
    -- on camelot says which class each is. The shim's death knight is one nobody plays here, on either client.
    test("a cell with no address is one header for its owner, and each class this client lacks has its own", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local layers = entry.payload.layers;
        layers[MATE][CLASS][9] = { Spell("Nine", "X1") };
        layers[MATE][CLASS][7] = { Spell("Seven", "X2") };
        layers[MATE].DEATHKNIGHT = { [0] = { Spell("Mate's", "X7") }, [2] = { Spell("Mate's Frost", "X8") } };
        layers.account.NOSUCHCLASS = { [0] = { Spell("Lost", "X3") } };
        layers.account.DEATHKNIGHT = { [0] = { Spell("Death", "X9") }, [3] = { Spell("Unholy", "X10") } };
        -- A class key that is no string is a hand-made one, and no class either.
        layers.account[5] = { [0] = { Spell("Numbered", "X6") } };
        layers.account.MAGE[9] = { Spell("Far", "X4") };
        -- A number past the class's specializations (a mage has three): `ImportAddress` has no place for it in
        -- an account cell, as for a character's.
        layers.account.MAGE[4] = { Spell("Fourth", "X5") };
        local preview = UI.GetStoreBuckets(entry.id);
        local nowhere, count = nil, 0;
        local accountKinds, accountUnknown = {}, {};
        for _, bucket in ipairs(preview.buckets) do
            if (bucket.ownerKind == "account") then
                accountKinds[#accountKinds + 1] = bucket.kind;
                if (bucket.kind == "nowhere") then
                    check(bucket.count == 2, "the account's nowhere header holds " .. bucket.count);
                elseif (bucket.kind == "unknown") then
                    accountUnknown[#accountUnknown + 1] = bucket;
                end
            end
            if (bucket.kind == "nowhere" and bucket.ownerKind == "other") then
                nowhere, count = bucket, count + 1;
            end
        end
        check(table.concat(accountKinds, ",") == "layer,layer,layer,layer,unknown,unknown,unknown,nowhere",
            "the account's headers: " .. table.concat(accountKinds, ","));
        check(count == 1 and nowhere.count == 2 and nowhere.ownerKind == "other" and nowhere.ownerKey == MATE,
            "nowhere: " .. count .. " headers, " .. tostring(nowhere and nowhere.count));
        -- By class key, the one that is no string first, as the switch rows of the same cells stand.
        local classes, counts = {}, {};
        for i, bucket in ipairs(accountUnknown) do
            classes[i], counts[i] = tostring(bucket.class), tostring(bucket.count);
            check(bucket.scope == nil, "an unplaced header names a place");
        end
        check(table.concat(classes, ",") == "nil,DEATHKNIGHT,NOSUCHCLASS" and table.concat(counts, ",") == "1,2,1",
            "the account's unknown headers: " .. table.concat(classes, ",") .. " holding " .. table.concat(counts, ","));
        for _, row in ipairs(UI.GetStoreBucketRows(entry.id, preview.revision, accountUnknown[1].id)) do
            check(row.class == nil or type(row.class) == "string", "a row says class " .. tostring(row.class));
        end
        check(nowhere.scope == nil and nowhere.class == nil, "an unplaced header names a place");
        -- Last of their owner: general, this class, the other classes, unknown, nowhere.
        local mateKinds, mateUnknown = {}, nil;
        for _, bucket in ipairs(preview.buckets) do
            if (bucket.ownerKey == MATE) then
                mateKinds[#mateKinds + 1] = bucket.kind;
                if (bucket.kind == "unknown") then
                    mateUnknown = bucket;
                end
            end
        end
        check(table.concat(mateKinds, ",") == "layer,unknown,nowhere", "the mate's headers: " .. table.concat(mateKinds, ","));
        check(mateUnknown.class == "DEATHKNIGHT" and mateUnknown.count == 2, "the mate's death knight cells: "
            .. tostring(mateUnknown.class) .. " holding " .. mateUnknown.count);
        local rows = UI.GetStoreBucketRows(entry.id, preview.revision, nowhere.id);
        check(#rows == 2 and rows[1].class == CLASS, "the rows of the nowhere header: " .. #rows);
    end);

    -- Keys of a string somebody else wrote may hold any character, the separators of the ids among them. These two
    -- cells joined by "|" and tagged by type alone come to one id, and one overwrites the other.
    test("cells whose keys hold the separators of the ids keep ids of their own", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local layers = entry.payload.layers;
        layers["a|s:b"] = { x = { [1] = { Spell("First", "K1") } } };
        layers["a"] = { ["b|s:x"] = { [1] = { Spell("Second", "K2") } } };
        local preview = UI.GetStoreBuckets(entry.id);
        local ids, rowIds, found = {}, {}, 0;
        for _, bucket in ipairs(preview.buckets) do
            check(not ids[bucket.id], "two headers share " .. bucket.id);
            ids[bucket.id] = true;
            if (bucket.ownerKey == "a|s:b" or bucket.ownerKey == "a") then
                found = found + 1;
                for _, row in ipairs(UI.GetStoreBucketRows(entry.id, preview.revision, bucket.id)) do
                    check(not rowIds[row.id], "two rows share " .. row.id);
                    rowIds[row.id] = true;
                end
            end
        end
        check(found == 2 and preview.total == 12, "headers " .. found .. ", total " .. preview.total);
        local members = UI.GetStoreMembers(entry.id, preview.revision);
        local seen = 0;
        for _, keys in pairs(members) do
            for _, key in ipairs(keys) do
                check(rowIds[key] or not (key:find("a|s:b", 1, true) or key:find("b|s:x", 1, true)), "a member that is no row: " .. key);
                seen = seen + 1;
            end
        end
        check(seen == preview.total, "members " .. seen);
    end);

    -- The window asks again for the rows of every open header whenever the reader folds or opens one.
    test("the order of a header's rows is worked out once for a revision", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local own = Header(preview.buckets, "self", CLASS, 0);
        local real, asked = DebindPrivate.NameAndIconForAction, 0;
        DebindPrivate.NameAndIconForAction = function(...)
            asked = asked + 1;
            return real(...);
        end;
        local ok, err = pcall(function()
            UI.GetStoreBucketRows(LIVE, preview.revision, own.id);
            local once = asked;
            UI.GetStoreBucketRows(LIVE, preview.revision, own.id);
            check(once > 0 and asked == once, "names asked " .. once .. " and then " .. asked);
        end);
        DebindPrivate.NameAndIconForAction = real;
        check(ok, err);
    end);

    test("a specialization's name is the client's, and nil for a class or an index the client has none for", function()
        check(UI.SpecNameForClass("MAGE", 2) == "Fire" and UI.SpecNameForClass("DRUID", 1) == "Balance", "the names");
        check(UI.SpecNameForClass("MAGE", 4) == nil and UI.SpecNameForClass("NOSUCHCLASS", 1) == nil
            and UI.SpecNameForClass(nil, 1) == nil and UI.SpecNameForClass(5, 1) == nil, "a name where there is none");
    end);

    test("an entry that cannot be read answers its reason and no headers", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        entry.payload.v = 99999;
        local preview, reason = UI.GetStoreBuckets(entry.id);
        check(preview == nil and reason == "PAYLOAD_TOO_NEW", "answered " .. tostring(preview) .. ", " .. tostring(reason));
        local gone, why = UI.GetStoreBuckets(123456);
        check(gone == nil and why == "GONE", "an entry nobody holds: " .. tostring(why));
    end);

    -- The cells no loaded layer holds change in their fields only, and a switch is renamed in all of them
    -- (`RenameSwitchEverywhere`): the rows are sorted by the names as they are asked for, not as they were.
    test("renaming a switch an unloaded cell uses sorts that cell again", function()
        ResetProfile();
        local db = DebindPrivate.db.global;
        local list = db.layers[MATE][CLASS][1];
        -- "Toggle $state1" sorts ahead of this spell, and "Toggle $zzz" behind it.
        list[1].value = "Toggle $state1m";
        local before = UI.GetStoreBuckets(LIVE);
        local mate = Header(before.buckets, "other", CLASS, 1);
        local rows = UI.GetStoreBucketRows(LIVE, before.revision, mate.id);
        check(rows[1].index == 2 and rows[2].index == 1, "the setup: the switch does not lead, " .. rows[1].index .. ", " .. rows[2].index);

        check(DebindPrivate.RenameSwitch("$state1", "$zzz"), "the rename was refused");
        local after = UI.GetStoreBuckets(LIVE);
        local second = UI.GetStoreBucketRows(LIVE, after.revision, Header(after.buckets, "other", CLASS, 1).id);
        check(second[1].index == 1 and second[2].index == 2, "the order stayed: " .. second[1].index .. ", " .. second[2].index);
    end);

    -- A cell nothing loaded is drawn here for the first time, and nothing may be drawn that a load has not made
    -- safe to read (`SanitizeUnloadedLayers`); the preview is the first reader besides `BuildLiveView`.
    test("the first preview sanitizes the cells no loaded layer holds, in place", function()
        local db = ResetProfile();
        local list = db.layers[ALT].MAGE[1];
        local broken = { type = Constants.WORLDMARKER, key = "W", conditions = "x" };
        list[#list + 1] = broken;
        UI.GetStoreBuckets(LIVE);
        check(broken.type == Constants.INVALID and broken.conditions == nil, "the stored action: " .. tostring(broken.type));
    end);

    test("the live source is the one the model names, and the door hands out no stored table", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local stored = {};
        for _, classes in pairs(DebindPrivate.db.global.layers) do
            for _, specs in pairs(classes) do
                for _, list in pairs(specs) do
                    stored[list] = true;
                    for _, action in ipairs(list) do
                        stored[action] = true;
                    end
                end
            end
        end
        local function Walk(value, seen, where)
            if (type(value) ~= "table") then
                return;
            end
            check(not stored[value], "a stored table is handed out at " .. where);
            if (seen[value]) then
                return;
            end
            seen[value] = true;
            for k, v in pairs(value) do
                Walk(v, seen, where .. "." .. tostring(k));
            end
        end
        Walk(preview, {}, "buckets");
        for _, bucket in ipairs(preview.buckets) do
            Walk(UI.GetStoreBucketRows(LIVE, preview.revision, bucket.id), {}, "rows");
        end
    end);

    ---------------------------------------------------------------------------
    -- What the ticks become: the set the store's verbs take, and the add built on it
    ---------------------------------------------------------------------------

    --- What the window would tick for the action `name` of `source`: its registered copy where a layer holds
    --- it, the row's id otherwise.
    local function TickOf(source, preview, name)
        for _, bucket in ipairs(preview.buckets) do
            for _, row in ipairs(UI.GetStoreBucketRows(source, preview.revision, bucket.id)) do
                local copy, registered = UI.GetStoreRowCopy(source, preview.revision, row.cell, row.index);
                if (copy.value == name) then
                    return registered and copy or row.id;
                end
            end
        end
        error("no action with the value " .. name, 2);
    end

    --- The stored action tables of the profile whose `value` is `value`.
    local function StoredWith(db, value)
        local found;
        for _, classes in pairs(db.layers) do
            for _, specs in pairs(classes) do
                for _, list in pairs(specs) do
                    for _, action in ipairs(list) do
                        if (action.value == value) then
                            found = action;
                        end
                    end
                end
            end
        end
        return found;
    end

    --- The values of the actions an add has just placed (the arrival that was already pending is left out).
    local function ArrivedValues()
        local values = {};
        for _, action in ipairs(DebindPrivate.CollectArrivedActions()) do
            if (action.arrivalID ~= PENDING) then
                values[#values + 1] = action.value;
            end
        end
        table.sort(values);
        return table.concat(values, ",");
    end

    test("the ticks of the live source become the stored tables, a copy through its original and a row id through its cell", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local copy = TickOf(LIVE, preview, "Bravo");
        local rowId = TickOf(LIVE, preview, "Mmm");
        check(type(copy) == "table" and type(rowId) == "string", "the setup: a loaded action ticks as a copy, an unloaded one as an id");
        local selection = DebindStorage.PreviewSelection(LIVE, preview.revision, { copy, rowId });
        local count = 0;
        for _ in pairs(selection) do
            count = count + 1;
        end
        check(count == 2 and selection[StoredWith(db, "Bravo")] and selection[StoredWith(db, "Mmm")],
            "the set holds " .. count .. ", and not the stored tables");
    end);

    test("the ticks of an entry become the payload's own tables", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local selection = DebindStorage.PreviewSelection(entry.id, preview.revision, { TickOf(entry.id, preview, "Mmm") });
        local payload = DebindStorage.GetEntryPayload(entry);
        check(selection[payload.layers[MATE][CLASS][1][1]] and next(selection, next(selection)) == nil,
            "the set is not the payload's table");
    end);

    test("the set of ticks is nil for a revision that has moved, for both kinds of source", function()
        ResetProfile();
        local live = UI.GetStoreBuckets(LIVE);
        local tick = TickOf(LIVE, live, "Bravo");
        UI.DeleteActions({ tick });
        check(DebindStorage.PreviewSelection(LIVE, live.revision, {}) == nil, "a set of a profile that has moved");

        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        check(DebindStorage.PreviewSelection(entry.id, preview.revision, {}) ~= nil, "the setup: current");
        DebindStorage.SetEntryText(entry, "renamed", "");
        check(DebindStorage.PreviewSelection(entry.id, preview.revision, {}) == nil, "a set of a store that has moved");
    end);

    test("a tick that names no action of the source raises", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        check(not pcall(DebindStorage.PreviewSelection, LIVE, preview.revision, { "no|such#1" }), "an unknown id was let through");
        local own = Header(preview.buckets, "self", CLASS, 0);
        local row = UI.GetStoreBucketRows(LIVE, preview.revision, own.id)[1];
        check(not pcall(DebindStorage.PreviewSelection, LIVE, preview.revision, { row.id }),
            "the id of a cell a layer holds, which ticks under a copy, was let through");
        check(not pcall(DebindStorage.PreviewSelection, LIVE, preview.revision, { {} }), "a table that is no copy was let through");
    end);

    test("an add from a snapshot places what is ticked and addressable, and counts only what has nowhere to go", function()
        local db = ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        -- "Spec" is addressable and left unticked; "Prs" is a mage's account cell, which an add leaves out.
        local ticks = { TickOf(entry.id, preview, "Gen"), TickOf(entry.id, preview, "Cls"), TickOf(entry.id, preview, "Prs") };
        local choices = UI.GetStoreAddChoices(entry.id, preview.revision, ticks);
        check(choices.general and choices.class and #choices.characters == 0 and choices.character == nil
            and not choices.clique, "the choices");
        local result = UI.AddFromStore(entry.id, preview.revision, ticks, { general = true, class = true });
        check(result.placed == 2 and result.skipped == 1 and #result.missingSwitches == 0,
            "placed " .. tostring(result.placed) .. ", skipped " .. tostring(result.skipped));
        check(ArrivedValues() == "Cls,Gen", "arrived: " .. ArrivedValues());
        check(StoredWith(db, "Spec").arrivalID == nil, "an unticked action was badged");
    end);

    test("an add from the live source goes through CommitPayload and never through GetEntryPayload", function()
        local db = ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local ticks = { TickOf(LIVE, preview, "Mmm") };
        local choices = UI.GetStoreAddChoices(LIVE, preview.revision, ticks);
        check(not choices.general and not choices.class and #choices.characters == 1 and choices.character == 1,
            "the choices");
        check(choices.characters[1].key == MATE and choices.characters[1].name == "Mate", "the character");
        local real, asked = DebindStorage.GetEntryPayload, 0;
        DebindStorage.GetEntryPayload = function(...)
            asked = asked + 1;
            return real(...);
        end;
        local ok, err = pcall(function()
            local result = UI.AddFromStore(LIVE, preview.revision, ticks, { character = 1 });
            check(result.placed == 1 and result.skipped == 0, "placed " .. tostring(result.placed));
        end);
        DebindStorage.GetEntryPayload = real;
        check(ok, err);
        check(asked == 0, "the live source went through the entry's door " .. asked .. " times");
        check(ArrivedValues() == "Mmm", "arrived: " .. ArrivedValues());
        check(StoredWith(db, "Mmm") ~= nil, "the stored action is gone");
    end);

    test("an add names the switches its actions use that this profile does not define, the ones the source holds a row of apart", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = { type = Constants.SETSWITCH_TOGGLE, value = "$nope", key = "Z" };
        general[#general + 1] = { type = Constants.SETSWITCH_TOGGLE, value = "$held", key = "Y" };
        -- A class's row is a row: the Switches tab heads it, and its button brings it in.
        local account = entry.payload.switches.account or {};
        entry.payload.switches.account = account;
        account.MAGE = { [1] = { ["$held"] = { mode = Constants.SWITCH_MODES.MANUAL } } };
        local preview = UI.GetStoreBuckets(entry.id);
        local ticks = { TickOf(entry.id, preview, "$nope"), TickOf(entry.id, preview, "$held") };
        local result = UI.AddFromStore(entry.id, preview.revision, ticks, { general = true });
        check(result.placed == 2 and table.concat(result.missingSwitches, ",") == "$held",
            "missing " .. table.concat(result.missingSwitches or {}, ","));
        check(table.concat(result.absentSwitches, ",") == "$nope", "absent " .. table.concat(result.absentSwitches, ","));
    end);

    test("an add from the live source has no switch to bring in, so every one its actions lack is absent", function()
        local db = ResetProfile();
        local general = db.layers.account.GENERAL[0];
        general[#general + 1] = { type = Constants.SETSWITCH_TOGGLE, value = "$nope", key = "Z", seq = 1 };
        -- A row the profile holds under a name it does not define, which the live view carries.
        db.switches.account.MAGE = { [1] = { ["$nope"] = { mode = Constants.SWITCH_MODES.MANUAL } } };
        DebindPrivate.InitDB();
        local preview = UI.GetStoreBuckets(LIVE);
        local result = UI.AddFromStore(LIVE, preview.revision, { TickOf(LIVE, preview, "$nope") }, { general = true });
        check(#result.missingSwitches == 0 and table.concat(result.absentSwitches, ",") == "$nope",
            "missing " .. table.concat(result.missingSwitches, ",") .. ", absent " .. table.concat(result.absentSwitches, ","));
    end);

    -- What is placed follows this profile's switch of that name, whatever the source set for it, so the reader is
    -- told which. An action ticked with nowhere to go is not placed and names nothing.
    test("an add names the switches its placed actions use that this profile already has, apart from the missing", function()
        local db = ResetProfile();
        for _, name in ipairs({ "$zulu", "$alpha", "$elsewhere", "$unused" }) do
            db.switches.account.GENERAL[0][name] = { mode = Constants.SWITCH_MODES.MANUAL };
        end
        local entry = SnapshotOfAccount();
        local general = entry.payload.layers.account.GENERAL[0];
        general[#general + 1] = Spell("Both", "Z", { conditions = { ["$zulu"] = true, ["$alpha"] = false, ["$nope"] = true } });
        general[#general + 1] = { type = Constants.SETSWITCH_TOGGLE, value = "$zulu", key = "Y" };
        local mage = entry.payload.layers.account.MAGE[2];
        mage[#mage + 1] = { type = Constants.SETSWITCH_TOGGLE, value = "$elsewhere", key = "X" };
        local preview = UI.GetStoreBuckets(entry.id);
        local ticks = { TickOf(entry.id, preview, "Both"), TickOf(entry.id, preview, "$zulu"), TickOf(entry.id, preview, "$elsewhere") };
        local result = UI.AddFromStore(entry.id, preview.revision, ticks, { general = true });
        check(result.placed == 2 and result.skipped == 1, "placed " .. tostring(result.placed) .. ", skipped " .. tostring(result.skipped));
        check(table.concat(result.definedSwitches, ",") == "$alpha,$zulu", "defined " .. table.concat(result.definedSwitches, ","));
        check(#result.missingSwitches == 0 and table.concat(result.absentSwitches, ",") == "$nope",
            "absent " .. table.concat(result.absentSwitches, ","));
    end);

    test("an add of what has nowhere to go answers the reason and places nothing", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local ticks = { TickOf(entry.id, preview, "Prs") };
        local choices = UI.GetStoreAddChoices(entry.id, preview.revision, ticks);
        check(not choices.general and not choices.class and #choices.characters == 0, "a choice for a cell with no place");
        local result = UI.AddFromStore(entry.id, preview.revision, ticks, { general = true, class = true });
        check(result.reason == "NOTHING_TO_PLACE" and result.placed == nil, "answered " .. tostring(result.reason));
        check(ArrivedValues() == "", "arrived: " .. ArrivedValues());
    end);

    test("an add from a stale revision answers nil and places nothing", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local ticks = { TickOf(LIVE, preview, "Mmm") };
        UI.DeleteActions({ TickOf(LIVE, preview, "Bravo") });
        check(UI.AddFromStore(LIVE, preview.revision, ticks, { character = 1 }) == nil, "an add at a revision that moved");
        check(UI.GetStoreAddChoices(LIVE, preview.revision, ticks) == nil, "choices at a revision that moved");
        check(ArrivedValues() == "", "arrived: " .. ArrivedValues());
    end);

    -- The layer and the specialization answer of a Clique snapshot are the window's, and only the ones the ticks
    -- still carry a restriction for are asked.
    test("a Clique snapshot is asked a layer, and the specializations only when a ticked action still has them", function()
        local db = ResetProfile();
        local entry = SnapshotOfAccount();
        entry.payload.fromAddon = "clique";
        entry.payload.characters, entry.payload.switches = nil, nil;
        entry.payload.layers = { account = { GENERAL = { [0] = {
            Spell("Restricted", "Q", { untranslated = { spec1 = true } }),
            Spell("Free", "R"),
        } } } };
        local preview = UI.GetStoreBuckets(entry.id);
        local restricted, free = TickOf(entry.id, preview, "Restricted"), TickOf(entry.id, preview, "Free");
        check(UI.GetStoreAddChoices(entry.id, preview.revision, { free }).hasSpecs == false, "asked with nothing restricted");
        local choices = UI.GetStoreAddChoices(entry.id, preview.revision, { restricted, free });
        check(choices.clique and choices.hasSpecs, "not asked with a restriction ticked");

        -- An answer the store does not list is the window's defect.
        check(not pcall(UI.AddFromStore, entry.id, preview.revision, { restricted }, { layer = "elsewhere" }), "a layer nobody lists");
        check(not pcall(UI.AddFromStore, entry.id, preview.revision, { restricted }, { layer = "class", specs = "all" }), "specs nobody lists");
        local result = UI.AddFromStore(entry.id, preview.revision, { restricted }, { layer = "class", specs = "layers" });
        check(result.placed == 1, "placed " .. tostring(result.placed));
        local first = db.layers.account[CLASS][1];
        check(first and first[1] and first[1].value == "Restricted" and first[1].arrivalID, "not in the specialization's layer");

        ResetProfile();
        entry = SnapshotOfAccount();
        entry.payload.fromAddon = "clique";
        entry.payload.characters, entry.payload.switches = nil, nil;
        entry.payload.layers = { account = { GENERAL = { [0] = { Spell("Restricted", "Q", { untranslated = { spec1 = true } }) } } } };
        preview = UI.GetStoreBuckets(entry.id);
        result = UI.AddFromStore(entry.id, preview.revision, { TickOf(entry.id, preview, "Restricted") },
            { layer = "general", specs = "layers" });
        check(result.placed == 1 and ArrivedValues() == "Restricted", "General took the specializations as a layer each");
        local inGeneral;
        for _, action in ipairs(DebindPrivate.db.global.layers.account.GENERAL[0]) do
            inGeneral = inGeneral or (action.value == "Restricted" and action.arrivalID ~= nil);
        end
        check(inGeneral, "not in General");
    end);

    --- The values of the actions a payload holds, sorted and joined.
    local function PayloadValues(payload)
        local values = {};
        DebindStorage.ForEachPayloadLayer(payload, function(actions)
            for _, action in ipairs(actions) do
                values[#values + 1] = tostring(action.value);
            end
        end);
        table.sort(values);
        return table.concat(values, ",");
    end

    --- Runs `fn` with `EncodeExportPayload` answering "CODE" and keeping the payload it was handed, which it
    --- answers. The client's encoding is export_spec's; what is measured here is what is handed to it.
    local function Encoded(fn)
        local real, handed = DebindStorage.EncodeExportPayload, nil;
        DebindStorage.EncodeExportPayload = function(payload)
            handed = payload;
            return "CODE";
        end;
        local ok, answer = pcall(fn);
        DebindStorage.EncodeExportPayload = real;
        if (not ok) then
            error(answer, 0);
        end
        return answer, handed;
    end

    test("a share code carries what is ticked and nothing else, for the live source and for an entry", function()
        ResetProfile();
        local live = UI.GetStoreBuckets(LIVE);
        local ticks = { TickOf(LIVE, live, "Bravo"), TickOf(LIVE, live, "Mmm") };
        local answer, handed = Encoded(function()
            return UI.ShareCodeFromStore(LIVE, live.revision, ticks);
        end);
        check(answer.code == "CODE" and answer.reason == nil, "the live source answered " .. tostring(answer.reason));
        check(PayloadValues(handed) == "Bravo,Mmm", "the live source carried " .. PayloadValues(handed));

        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        answer, handed = Encoded(function()
            return UI.ShareCodeFromStore(entry.id, preview.revision, { TickOf(entry.id, preview, "Mmm") });
        end);
        check(answer.code == "CODE", "the entry answered " .. tostring(answer.reason));
        check(PayloadValues(handed) == "Mmm", "the entry carried " .. PayloadValues(handed));
    end);

    test("the newest snapshot that holds a switch is the answer, past those that cannot give it", function()
        ResetProfile();
        local holds = SnapshotOfAccount();
        local newer = SnapshotOfAccount();
        check(DebindStorage.PreviewSwitchSnapshot("$state1") == newer.id, "not the newest of two");
        -- Another addon's data carries no switches, whatever its table holds.
        newer.payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
        check(DebindStorage.PreviewSwitchSnapshot("$state1") == holds.id, "another addon's data was answered");
        check(DebindStorage.PreviewSwitchSnapshot("$gone") == nil, "a switch nothing holds was found");
        holds.payload.switches = nil;
        check(DebindStorage.PreviewSwitchSnapshot("$state1") == nil, "a snapshot with no rows was answered");
    end);

    test("finding a snapshot passes over one whose read raises, and reads none older than the answer", function()
        local shim = require("wow_shim");
        ResetProfile();
        local older = SnapshotOfAccount();
        local healthy = SnapshotOfAccount();
        local damaged = SnapshotOfAccount();
        local real, read = DebindStorage.BringPayloadForward, {};
        DebindStorage.BringPayloadForward = function(payload)
            if (payload == damaged.payload) then
                error("damaged entry");
            end
            read[#read + 1] = payload;
            return real(payload);
        end;
        local before = #shim.world.reportedErrors;
        local ok, found = pcall(DebindStorage.PreviewSwitchSnapshot, "$state1");
        DebindStorage.BringPayloadForward = real;
        local reported = {};
        while (#shim.world.reportedErrors > before) do
            reported[#reported + 1] = table.remove(shim.world.reportedErrors);
        end
        check(ok, "the raise got out: " .. tostring(found));
        check(found == healthy.id, "answered " .. tostring(found) .. ", not " .. healthy.id);
        check(#reported == 1, "reported " .. #reported .. " times");
        check(#read == 1 and read[1] ~= older.payload, "read " .. #read .. " snapshots that read well");
    end);

    -- The raise took the Actions tab and the Switches tab down with it, and came back at every draw.
    test("a snapshot whose read raises answers a reason at every door, and is reported once", function()
        local shim = require("wow_shim");
        for _, broken in ipairs({ "BringPayloadForward", "PayloadIsImpossible", "SanitizePayload" }) do
            ResetProfile();
            local damaged = SnapshotOfAccount();
            local healthy = SnapshotOfAccount();
            local real = DebindStorage[broken];
            DebindStorage[broken] = function(payload, ...)
                if (payload == damaged.payload) then
                    error("damaged entry");
                end
                return real(payload, ...);
            end;
            local before = #shim.world.reportedErrors;
            local ok, err = pcall(function()
                for _ = 1, 2 do
                    for door, answer in pairs({
                        buckets = { UI.GetStoreBuckets(damaged.id) },
                        switches = { UI.GetStoreSwitchSources(damaged.id) },
                        payload = { DebindStorage.GetEntryPayload(damaged) },
                    }) do
                        check(answer[1] == nil and answer[2] == "UNREADABLE", door .. " answered " .. tostring(answer[2]));
                    end
                    check(#DebindStorage.PreviewAwaitedSwitches(damaged.id) == 0, "awaited switches were named");
                    check(UI.GetStoreBuckets(healthy.id) ~= nil, "the snapshot beside it went too");
                end
            end);
            DebindStorage[broken] = real;
            local reported = #shim.world.reportedErrors - before;
            while (#shim.world.reportedErrors > before) do
                table.remove(shim.world.reportedErrors);
            end
            check(ok, broken .. ": " .. tostring(err));
            check(reported == 1, broken .. ": reported " .. reported .. " times");
        end
    end);

    --- The names of the switches a payload holds a row of, sorted and joined.
    local function SwitchesOf(payload)
        local seen, names = {}, {};
        DebindStorage.ForEachPayloadSwitchRow(payload, function(_, name)
            if (not seen[name]) then
                seen[name] = true;
                names[#names + 1] = name;
            end
        end);
        table.sort(names);
        return table.concat(names, ",");
    end

    --- Two switches used by the mate's actions, one directly and `$called` by its expression, and three nothing uses,
    --- `$zspare`'s expression naming `$aspare`; `$rows` has a row on a class besides its definition.
    local function SpareProfile()
        local db = ResetProfile();
        local MODES = Constants.SWITCH_MODES;
        local root = db.switches.account.GENERAL[0];
        root["$state1"] = { mode = MODES.EXPR, expr = "[$called]" };
        root["$called"] = { mode = MODES.MANUAL };
        root["$zspare"] = { mode = MODES.EXPR, expr = "[$aspare]" };
        root["$aspare"] = { mode = MODES.MANUAL };
        root["$rows"] = { mode = MODES.MANUAL };
        db.switches.account.MAGE = { [2] = { ["$rows"] = { mode = MODES.IGNORE } } };
        return db;
    end

    test("the switches a share code would leave out are listed, and the code carries the ones picked besides", function()
        SpareProfile();
        for _, source in ipairs({ LIVE, SnapshotOfAccount().id }) do
            local where = tostring(source) .. ": ";
            local preview = UI.GetStoreBuckets(source);
            local toggle = { TickOf(source, preview, "$state1") };
            local spare = UI.GetStoreUnusedSwitches(source, preview.revision, toggle);
            check(table.concat(spare, ",") == "$aspare,$rows,$zspare", where .. "listed " .. table.concat(spare, ","));
            local all = UI.GetStoreUnusedSwitches(source, preview.revision, { TickOf(source, preview, "Mmm") });
            check(table.concat(all, ",") == "$aspare,$called,$rows,$state1,$zspare", where .. "with none used, listed " .. table.concat(all, ","));

            local function Carried(switches)
                local _, handed = Encoded(function()
                    return UI.ShareCodeFromStore(source, preview.revision, toggle, switches);
                end);
                return SwitchesOf(handed), handed;
            end
            check(Carried(nil) == "$called,$state1", where .. "with nothing picked, carried " .. Carried(nil));
            check(Carried({ "$zspare" }) == "$aspare,$called,$state1,$zspare", where .. "carried " .. Carried({ "$zspare" }));
            local everything, handed = Carried(spare);
            check(everything == "$aspare,$called,$rows,$state1,$zspare", where .. "with the whole list picked, carried " .. everything);
            check(handed.switches.account.MAGE[2]["$rows"], where .. "a picked switch left its row on a class behind");
        end
    end);

    test("no switch is listed where the code carries them all, or where the source holds none", function()
        ResetProfile();
        local preview = UI.GetStoreBuckets(LIVE);
        local names = UI.GetStoreUnusedSwitches(LIVE, preview.revision, { TickOf(LIVE, preview, "$state1") });
        check(#names == 0, "listed " .. table.concat(names, ","));
        local entry = SnapshotOfAccount();
        entry.payload.switches = nil;
        preview = UI.GetStoreBuckets(entry.id);
        names = UI.GetStoreUnusedSwitches(entry.id, preview.revision, { TickOf(entry.id, preview, "Mmm") });
        check(#names == 0, "listed " .. table.concat(names, ",") .. " of a source with none");
    end);

    test("the Switches a source holds that actions here wait for are listed, the defined and the unused left out", function()
        local db = ResetProfile();
        -- Waited for by this character's action, a pending one and another character's.
        db.layers[GUID][CLASS][0][1].conditions = { ["$mine"] = true };
        db.layers[GUID][CLASS][0][2].conditions = { ["$pending"] = false };
        db.layers[ALT].MAGE[1][1].conditions = { ["$theirs"] = true };
        db.layers.account.GENERAL[0][1].conditions = { ["$state1"] = true };
        local entry = SnapshotOfAccount();
        local held = {};
        for _, name in ipairs({ "$theirs", "$mine", "$pending", "$state1", "$nobody" }) do
            held[name] = { mode = Constants.SWITCH_MODES.MANUAL };
        end
        entry.payload.switches = { account = { GENERAL = { [0] = held }, MAGE = { [2] = { ["$mine"] = held["$mine"] } } } };
        local names = UI.GetStoreAwaitedSwitches(entry.id);
        check(table.concat(names, ",") == "$mine,$pending,$theirs", "listed " .. table.concat(names, ","));
        check(#UI.GetStoreAwaitedSwitches(LIVE) == 0, "the live source holds a row only for what is defined");

        entry.payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
        entry.payload.switches = nil;
        check(#UI.GetStoreAwaitedSwitches(entry.id) == 0, "a source with no Switches listed some");
        entry.payload.v = 99999;
        check(#UI.GetStoreAwaitedSwitches(entry.id) == 0, "a snapshot that cannot be read listed some");
    end);

    test("a picked switch the source does not hold raises, and a stale revision is nil for the list and the code", function()
        SpareProfile();
        local entry = SnapshotOfAccount();
        local live, preview = UI.GetStoreBuckets(LIVE), UI.GetStoreBuckets(entry.id);
        local liveTicks, ticks = { TickOf(LIVE, live, "Mmm") }, { TickOf(entry.id, preview, "Mmm") };
        Encoded(function()
            check(not pcall(UI.ShareCodeFromStore, LIVE, live.revision, liveTicks, { "$nowhere" }), "the live source let it through");
            check(not pcall(UI.ShareCodeFromStore, entry.id, preview.revision, ticks, { "$nowhere" }), "the entry let it through");
            check(not pcall(UI.ShareCodeFromStore, LIVE, live.revision, liveTicks, "$rows"), "a name that is no array was let through");
        end);
        UI.DeleteSwitch("$rows");
        check(UI.GetStoreUnusedSwitches(LIVE, live.revision, liveTicks) == nil, "a list at a revision that moved");
        check(UI.ShareCodeFromStore(LIVE, live.revision, liveTicks, { "$rows" }) == nil, "a code at a revision that moved");
    end);

    test("a share code of a Clique snapshot is refused, one of a stale revision is nil, and one with no encoder says so", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        entry.payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
        local preview = UI.GetStoreBuckets(entry.id);
        local answer, handed = Encoded(function()
            return UI.ShareCodeFromStore(entry.id, preview.revision, { TickOf(entry.id, preview, "Mmm") });
        end);
        check(answer.reason == "FOREIGN_PAYLOAD" and answer.code == nil and handed == nil, "a Clique snapshot went out");

        local live = UI.GetStoreBuckets(LIVE);
        local tick = TickOf(LIVE, live, "Mmm");
        local real = DebindStorage.EncodeExportPayload;
        DebindStorage.EncodeExportPayload = function()
            return nil, "LIBS_MISSING";
        end;
        local ok, missing = pcall(UI.ShareCodeFromStore, LIVE, live.revision, { tick });
        DebindStorage.EncodeExportPayload = real;
        check(ok and missing.reason == "LIBS_MISSING", "no encoder answered " .. tostring(ok and missing.reason or missing));

        UI.DeleteActions({ TickOf(LIVE, live, "Bravo") });
        check(UI.ShareCodeFromStore(LIVE, live.revision, { tick }) == nil, "a share code at a revision that moved");
    end);

    --- How many times `fn` runs `GetEntryPayload`, which brings forward and sanitizes every list of the payload.
    local function PayloadPasses(fn)
        local real, passes = DebindStorage.GetEntryPayload, 0;
        DebindStorage.GetEntryPayload = function(...)
            passes = passes + 1;
            return real(...);
        end;
        local ok, err = pcall(fn);
        DebindStorage.GetEntryPayload = real;
        if (not ok) then
            error(err, 0);
        end
        return passes;
    end

    test("a share code of an entry reads its payload once, and a remove does not read it again", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local mmm = TickOf(entry.id, preview, "Mmm");
        local passes = PayloadPasses(function()
            Encoded(function()
                return UI.ShareCodeFromStore(entry.id, preview.revision, { mmm });
            end);
        end);
        check(passes == 1, "the share code read the payload " .. passes .. " times");
        -- Whatever the export turns down reaches the reader; a payload gone at a current revision is no answer.
        local realExport = DebindStorage.ExportPayload;
        DebindStorage.ExportPayload = function()
            return nil, "SOMETHING_NEW";
        end;
        local ok, refused = pcall(UI.ShareCodeFromStore, entry.id, preview.revision, { mmm });
        DebindStorage.ExportPayload = realExport;
        check(ok and refused.reason == "SOMETHING_NEW", "a refusal of the export did not reach the reader: " .. tostring(ok and refused.reason or refused));
        local realRead = DebindStorage.GetEntryPayload;
        DebindStorage.GetEntryPayload = function()
            return nil, "BAD_PAYLOAD";
        end;
        ok = pcall(UI.ShareCodeFromStore, entry.id, preview.revision, { mmm });
        DebindStorage.GetEntryPayload = realRead;
        check(not ok, "a read reason at a current revision was handed on as an answer");
        passes = PayloadPasses(function()
            UI.RemoveFromStore(entry.id, preview.revision, { mmm });
        end);
        check(passes == 0, "the remove read the payload " .. passes .. " times");
    end);

    test("an add from an entry reads its payload once", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local gen = TickOf(entry.id, preview, "Gen");
        local result;
        local passes = PayloadPasses(function()
            result = UI.AddFromStore(entry.id, preview.revision, { gen }, { general = true });
        end);
        check(result.placed == 1, "placed " .. tostring(result.placed));
        check(passes == 1, "the add read the payload " .. passes .. " times");
    end);

    test("a remove takes the named rows out of an entry and answers where the ids after them went", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        -- This character's cell holds Bravo, Alpha and Aardvark in that order; the pending action was not taken.
        local bravo, alpha, aardvark = TickOf(entry.id, preview, "Bravo"), TickOf(entry.id, preview, "Alpha"),
            TickOf(entry.id, preview, "Aardvark");
        local cell = alpha:match("^(.*)#");
        check(alpha == cell .. "#2" and aardvark == cell .. "#3", "the setup: " .. alpha .. ", " .. aardvark);
        local mate = TickOf(entry.id, preview, "Mmm");
        local answer = UI.RemoveFromStore(entry.id, preview.revision, { alpha });
        check(answer.removed == 1, "removed " .. tostring(answer.removed));
        check(answer.renumbered[alpha] == false and answer.renumbered[aardvark] == cell .. "#2"
            and answer.renumbered[bravo] == nil, "renumbered " .. tostring(answer.renumbered[aardvark]));
        check(answer.renumbered[mate] == nil, "a cell the remove did not touch was renumbered");
        local list = DebindStorage.GetEntryPayload(entry).layers[GUID][CLASS][0];
        check(#list == 2 and list[1].value == "Bravo" and list[2].value == "Aardvark", "the entry holds " .. #list);

        local after = UI.GetStoreBuckets(entry.id);
        check(TickOf(entry.id, after, "Aardvark") == answer.renumbered[aardvark], "the new id names another action");
    end);

    test("a remove that empties a cell answers each of its ids gone, and the cell goes", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local mmm, toggle = TickOf(entry.id, preview, "Mmm"), TickOf(entry.id, preview, "$state1");
        local answer = UI.RemoveFromStore(entry.id, preview.revision, { mmm, toggle });
        check(answer.removed == 2 and answer.renumbered[mmm] == false and answer.renumbered[toggle] == false,
            "removed " .. tostring(answer.removed));
        check(DebindStorage.GetEntryPayload(entry).layers[MATE] == nil, "the emptied cell stayed");
    end);

    -- The map is worked out before the remove; a remove that would take other than what was asked would hand back a
    -- map that moves the window's ticks onto other actions. The entry is changed by hand here, with no write to
    -- move the revision, which is the only way a current revision meets lists it was not built from.
    test("a remove whose stored lists no longer hold what it was asked raises before it writes anything", function()
        ResetProfile();
        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local ticks = { TickOf(entry.id, preview, "Mmm"), TickOf(entry.id, preview, "$state1") };
        local list = entry.payload.layers[MATE][CLASS][1];
        check(list[2].value == "$state1", "the setup: the mate's cell");
        table.remove(list, 2);
        local ok = pcall(UI.RemoveFromStore, entry.id, preview.revision, ticks);
        check(not ok, "a remove of what the lists no longer hold answered a map");
        check(#list == 1 and list[1].value == "Mmm", "the remove wrote before it raised");
    end);

    test("a remove refuses the live source, and answers nil and removes nothing at a stale revision", function()
        local db = ResetProfile();
        local live = UI.GetStoreBuckets(LIVE);
        check(not pcall(UI.RemoveFromStore, LIVE, live.revision, { TickOf(LIVE, live, "Mmm") }), "the live source was cut");
        check(StoredWith(db, "Mmm") ~= nil, "the profile lost an action");

        local entry = SnapshotOfAccount();
        local preview = UI.GetStoreBuckets(entry.id);
        local mmm = TickOf(entry.id, preview, "Mmm");
        DebindStorage.SetEntryText(entry, "renamed", "");
        check(UI.RemoveFromStore(entry.id, preview.revision, { mmm }) == nil, "a remove at a revision that moved");
        check(PayloadValues(DebindStorage.GetEntryPayload(entry)):find("Mmm", 1, true), "the entry lost an action");
    end);

    ---------------------------------------------------------------------------
    -- The key view: a snapshot's cells grouped by key
    ---------------------------------------------------------------------------

    --- A snapshot whose cells are `layers` (`[owner][class][spec] = list`), written in before anything reads
    --- the entry, so that the first `GetEntryPayload` sanitizes them as it does any stored entry's. Its
    --- characters are this one and the mate.
    local function SnapshotWith(layers)
        ResetProfile();
        local entry = SnapshotOfAccount();
        entry.payload.layers = layers;
        return entry, UI.GetStoreBuckets(entry.id);
    end

    --- The key headers as "key=count", the keyless one as "none=count".
    local function KeyHeadersText(headers)
        local out = {};
        for i, header in ipairs(headers) do
            out[i] = tostring(header.key or "none") .. "=" .. header.count;
        end
        return table.concat(out, ",");
    end

    local function KeyHeader(headers, key)
        for _, header in ipairs(headers) do
            if (header.key == key) then
                return header;
            end
        end
        error("no key header for " .. tostring(key), 2);
    end

    --- The values of the rows of the key header for `key`, in the order the core gives.
    local function KeyRowValues(entry, preview, key)
        local headers = UI.GetStoreKeyHeaders(entry.id, preview.revision);
        local out = {};
        for i, row in ipairs(UI.GetStoreKeyRows(entry.id, preview.revision, KeyHeader(headers, key).id)) do
            out[i] = tostring(UI.GetStoreRowCopy(entry.id, preview.revision, row.cell, row.index).value);
        end
        return table.concat(out, ",");
    end

    -- "SHIFT-A" goes after "A" and before "B": the key it ends in comes first, then fewer modifiers. In the order
    -- of the strings it would come after "B". The keyless go by name, which is neither where they stand in the cells
    -- (Zloose, Aclass, Own2) nor the order their layers would fire in (Own2, Aclass, Zloose).
    test("the key headers stand in key order with the keyless last by name, each counting and listing its rows", function()
        local entry, preview = SnapshotWith({
            account = {
                GENERAL = { [0] = { Spell("Gen", "B"), Spell("Zloose", nil) } },
                [CLASS] = { [0] = { Spell("Cls", "SHIFT-A"), Spell("Aclass", nil) } },
            },
            [GUID] = { [CLASS] = { [0] = { Spell("Own", "A"), Spell("Own2", nil) } } },
        });
        local headers = UI.GetStoreKeyHeaders(entry.id, preview.revision);
        check(KeyHeadersText(headers) == "A=1,SHIFT-A=1,B=1,none=3", "headers: " .. KeyHeadersText(headers));
        local bucketIds, seen = {}, {};
        for _, bucket in ipairs(preview.buckets) do
            bucketIds[bucket.id] = true;
        end
        local total = 0;
        for _, header in ipairs(headers) do
            check(not bucketIds[header.id] and not seen[header.id], "a key header shares the id " .. header.id);
            seen[header.id] = true;
            check(#header.members == header.count, header.id .. " lists " .. #header.members .. " of " .. header.count);
            total = total + header.count;
        end
        check(total == preview.total, "the key headers count " .. total .. " of " .. preview.total);
        check(KeyHeader(headers, "A").members[1] == TickOf(entry.id, preview, "Own"), "A's member is not Own's row id");
        local loose = KeyHeader(headers, nil).members;
        local want = { [TickOf(entry.id, preview, "Zloose")] = true, [TickOf(entry.id, preview, "Own2")] = true,
            [TickOf(entry.id, preview, "Aclass")] = true };
        check(#loose == 3 and want[loose[1]] and want[loose[2]] and want[loose[3]] and loose[1] ~= loose[2]
            and loose[2] ~= loose[3] and loose[1] ~= loose[3], "the keyless members are not their row ids");
        local values = KeyRowValues(entry, preview, nil);
        check(values == "Aclass,Own2,Zloose", "the keyless order: " .. values);
    end);

    -- Gp's importance puts it ahead of everything. Then the narrower layer: this character's and the mate's
    -- character layers, then the account's class layer, then General. The two characters tie up to `seq`, which
    -- each counts in its own layer: A3 is stored ahead of A1 with the higher number, and the mate's B2 has the
    -- number A1 has. Compared by `seq`, B2 would stand among this character's two.
    test("inside a key the actions stand in firing order, two characters' split by owner and not by seq", function()
        local entry, preview = SnapshotWith({
            account = {
                GENERAL = { [0] = { Spell("Gen", "K", { seq = 1 }), Spell("Gp", "K", { seq = 2, priority = 1 }) } },
                [CLASS] = { [0] = { Spell("Cls", "K", { seq = 1 }) } },
            },
            [GUID] = { [CLASS] = { [0] = { Spell("A3", "K", { seq = 2 }), Spell("A1", "K", { seq = 1 }) } } },
            [MATE] = { [CLASS] = { [0] = { Spell("B2", "K", { seq = 1 }) } } },
        });
        local values = KeyRowValues(entry, preview, "K");
        check(values == "Gp,A1,A3,B2,Cls,Gen", "the order: " .. values);
    end);

    test("a cell with no address joins its key's group after General, and a row names its layer header", function()
        local entry, preview = SnapshotWith({
            account = {
                GENERAL = { [0] = { Spell("Zgen", "K") } },
                NOSUCHCLASS = { [0] = { Spell("Lost", "K") } },
            },
            [GUID] = { [CLASS] = { [0] = { Spell("Own", "K") } } },
            [MATE] = { [CLASS] = { [9] = { Spell("Nine", "K") } } },
        });
        local values = KeyRowValues(entry, preview, "K");
        check(values == "Own,Zgen,Lost,Nine", "the order: " .. values);
        local headers = UI.GetStoreKeyHeaders(entry.id, preview.revision);
        local rows = UI.GetStoreKeyRows(entry.id, preview.revision, KeyHeader(headers, "K").id);
        local nowhere;
        for _, bucket in ipairs(preview.buckets) do
            if (bucket.kind == "nowhere") then
                nowhere = bucket;
            end
        end
        check(rows[4].bucket == nowhere.id, "Nine's row names " .. tostring(rows[4].bucket));
        check(rows[4].id == TickOf(entry.id, preview, "Nine"), "Nine's row id is not the layer view's");
        check(rows[1].bucket == Header(preview.buckets, "self", CLASS, 0).id, "Own's row names " .. tostring(rows[1].bucket));
    end);

    -- A cell with no layer ranks after every layer, whatever numbers the scope ranks are: here General's is made the
    -- smallest, so one past General's would stand the cell ahead of this character's layer.
    test("a cell with no address stays after every layer when the scope ranks are numbered otherwise", function()
        local entry, preview = SnapshotWith({
            account = { GENERAL = { [0] = { Spell("Zgen", "K") } } },
            [GUID] = { [CLASS] = { [0] = { Spell("Own", "K") } } },
            [MATE] = { [CLASS] = { [9] = { Spell("Nine", "K") } } },
        });
        local real = DebindPrivate.GetLayerScopeRank;
        DebindPrivate.GetLayerScopeRank = function(layerID)
            return layerID == 1 and 0 or real(layerID) + 10;
        end;
        local ok, values = pcall(KeyRowValues, entry, preview, "K");
        DebindPrivate.GetLayerScopeRank = real;
        check(ok, values);
        check(values == "Zgen,Own,Nine", "the order: " .. values);
    end);

    -- **A guard**: an entry's cells come out of `GetEntryPayload`, which sanitizes them in place, so a key or an
    -- importance of the wrong type is gone before the key view reads them. It holds that nothing reads the entry
    -- around that door: the importance left as text would raise inside the comparison.
    test("a key of the wrong type lands keyless and an importance of the wrong type sorts as the default", function()
        local entry, preview = SnapshotWith({
            account = { GENERAL = { [0] = {
                Spell("Late", "K", { seq = 1, priority = 5 }),
                Spell("Odd", "K", { seq = 2, priority = "high" }),
                Spell("Num", 5),
            } } },
        });
        local headers = UI.GetStoreKeyHeaders(entry.id, preview.revision);
        check(KeyHeadersText(headers) == "K=2,none=1", "headers: " .. KeyHeadersText(headers));
        local values = KeyRowValues(entry, preview, "K");
        check(values == "Odd,Late", "the order: " .. values);
    end);

    test("the key view answers nil at a revision that moved, and raises for the live source", function()
        local entry, preview = SnapshotWith({ account = { GENERAL = { [0] = { Spell("Gen", "K") } } } });
        local headers = UI.GetStoreKeyHeaders(entry.id, preview.revision);
        check(headers ~= nil, "nil before anything was written");
        DebindStorage.SetEntryText(entry, "renamed", nil);
        check(UI.GetStoreKeyHeaders(entry.id, preview.revision) == nil, "headers of a stale store");
        check(UI.GetStoreKeyRows(entry.id, preview.revision, headers[1].id) == nil, "rows of a stale store");
        local live = UI.GetStoreBuckets(LIVE);
        check(not pcall(UI.GetStoreKeyHeaders, LIVE, live.revision), "the live source was grouped by key");
        check(not pcall(UI.GetStoreKeyRows, LIVE, live.revision, "key|none"), "the live source's key rows");
    end);

    -- The window asks again for the rows of every open header whenever the reader folds or opens one.
    test("the order of a key's rows is worked out once for a revision", function()
        local entry, preview = SnapshotWith({ account = { GENERAL = { [0] = { Spell("Gen", "K"), Spell("Two", "K") } } } });
        local id = KeyHeader(UI.GetStoreKeyHeaders(entry.id, preview.revision), "K").id;
        local real, asked = DebindPrivate.MakeOrderRecord, 0;
        DebindPrivate.MakeOrderRecord = function(...)
            asked = asked + 1;
            return real(...);
        end;
        local ok, err = pcall(function()
            UI.GetStoreKeyRows(entry.id, preview.revision, id);
            local once = asked;
            UI.GetStoreKeyRows(entry.id, preview.revision, id);
            check(once > 0 and asked == once, "records made " .. once .. " and then " .. asked);
        end);
        DebindPrivate.MakeOrderRecord = real;
        check(ok, err);
    end);

    return T;
end
