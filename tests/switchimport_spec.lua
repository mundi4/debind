-- A payload's switches: what `SanitizePayload` leaves of them (`DebindStorage/Import.lua`), and the rows the
-- Storage tab's Switches side is handed (`PreviewSwitchSources`, `DebindStorage/Preview.lua`).
--
-- What has to hold: nothing a client could not have written gets past the door, every row that does is handed
-- over whoever's it is (`importing-switches-row-by-row.md` 2-1), named by the cell it came from (2-4), in one
-- order, and as values the window cannot write back through.

return function(DebindPrivate, DebindStorage)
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
    local MODES = Constants.SWITCH_MODES;
    local CLASS = Constants.PLAYER_CLASS;
    local GUID = "Player-1-TESTGUID";
    local ALT = "Player-1-ALTDRUID";
    -- A character of a class the shim plays and this character does not.
    local MAGE = "Player-1-SOMEMAGE";

    local function Row(mode, resetValue, expr)
        return { mode = mode, resetValue = resetValue, expr = expr };
    end

    --- Mine: `$burst` starting on, with a row on this class's first specialization.
    local function ResetProfile()
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } }, [GUID] = { [CLASS] = {} } },
            characters = { [GUID] = { name = "Tester", class = CLASS } },
            switches = { account = {
                GENERAL = { [0] = { ["$burst"] = Row(MODES.MANUAL, true) } },
                [CLASS] = { [1] = { ["$burst"] = Row(MODES.MANUAL, false) } },
            } },
            migrated = {},
        };
        DebindPrivate.InitDB();
    end

    --- The sender's: `$burst` at the root, on this class's specializations 1 and 2, on a mage's class cell, on an alt
    --- of this class and on a mage; `$fresh` at the root and on this class.
    local function Payload()
        return {
            v = DebindStorage.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } },
            switches = {
                account = {
                    GENERAL = { [0] = {
                        ["$burst"] = Row(MODES.MANUAL, false),
                        ["$fresh"] = Row(MODES.MANUAL, true),
                    } },
                    [CLASS] = {
                        [0] = { ["$fresh"] = Row(MODES.EXPR, nil, "[combat]") },
                        [1] = { ["$burst"] = Row(MODES.MANUAL, false) },
                        [2] = { ["$burst"] = Row(MODES.IGNORE) },
                    },
                    MAGE = { [0] = { ["$burst"] = Row(MODES.IGNORE) } },
                },
                [ALT] = { [CLASS] = { [0] = { ["$burst"] = Row(MODES.IGNORE) } } },
                [MAGE] = { MAGE = { [0] = { ["$burst"] = Row(MODES.MANUAL, true) } } },
            },
            characters = {
                [ALT] = { name = "Alt", class = CLASS },
                [MAGE] = { name = "Mage", class = "MAGE" },
            },
        };
    end

    ---------------------------------------------------------------------------
    -- The payload's switches through `SanitizePayload` (`importing-switches-row-by-row.md` 2-5)
    ---------------------------------------------------------------------------

    local MAX_LETTERS = Constants.MAX_SWITCH_EXPR_LETTERS;
    -- One letter of three bytes, so that a count of bytes and a count of letters part.
    local WIDE_LETTER = "\234\176\128";

    --- `payload` sanitized, and its row `name` at `owner, class, spec`, or nil.
    local function SanitizedRow(payload, owner, class, spec, name)
        DebindStorage.SanitizePayload(payload);
        local cell = payload.switches and payload.switches[owner] and payload.switches[owner][class]
            and payload.switches[owner][class][spec];
        return cell and cell[name];
    end

    --- A payload holding one row, `row`, as the root of `$a`.
    local function OneRow(row)
        return { v = DebindStorage.PAYLOAD_VERSION, dbver = Constants.DB_VERSION,
            switches = { account = { GENERAL = { [0] = { ["$a"] = row } } } } };
    end

    test("an address no client writes is dropped, and a specialization slot is kept", function()
        local payload = Payload();
        payload.switches.account.GENERAL[1] = { ["$burst"] = Row(MODES.IGNORE) };
        payload.switches.account[CLASS][5] = { ["$burst"] = Row(MODES.IGNORE) };
        payload.switches.account[CLASS][1.5] = { ["$burst"] = Row(MODES.IGNORE) };
        payload.switches.account[CLASS].x = { ["$burst"] = Row(MODES.IGNORE) };
        payload.switches[ALT].GENERAL = { [0] = { ["$burst"] = Row(MODES.IGNORE) } };
        payload.switches[ALT][CLASS][4] = { ["$burst"] = Row(MODES.IGNORE) };
        DebindStorage.SanitizePayload(payload);
        local account = payload.switches.account;
        check(account.GENERAL[1] == nil, "the general cell at specialization 1 stood");
        check(account[CLASS][5] == nil, "a specialization past any client's stood");
        check(account[CLASS][1.5] == nil, "a fraction of a specialization stood");
        check(account[CLASS].x == nil, "a specialization that is no number stood");
        check(payload.switches[ALT].GENERAL == nil, "a character's general cell stood");
        check(payload.switches[ALT][CLASS][4]["$burst"].mode == MODES.IGNORE, "specialization 4 was dropped");
        check(account[CLASS][2]["$burst"].mode == MODES.IGNORE, "a row at a good address was dropped");
    end);

    test("a class this client does not have keeps its rows", function()
        check(select(2, DebindStorage.ImportAddress("account", "NOSUCHCLASS", 0)) == "UNKNOWN_CLASS",
            "the shim plays the class this test needs it not to");
        local payload = Payload();
        payload.switches.account.NOSUCHCLASS = { [3] = { ["$burst"] = Row(MODES.MANUAL, true) } };
        local row = SanitizedRow(payload, "account", "NOSUCHCLASS", 3, "$burst");
        check(row and row.mode == MODES.MANUAL and row.resetValue == true, "the row of a class this client lacks went");
    end);

    test("a name no switch is filed under is dropped", function()
        local payload = Payload();
        local cell = payload.switches.account.GENERAL[0];
        cell["$Upper"] = Row(MODES.MANUAL, true);
        cell["no spaces"] = Row(MODES.MANUAL, true);
        cell["$a-b"] = Row(MODES.MANUAL, true);
        cell[5] = Row(MODES.MANUAL, true);
        DebindStorage.SanitizePayload(payload);
        local names = {};
        for name in pairs(payload.switches.account.GENERAL[0]) do
            names[#names + 1] = tostring(name);
        end
        table.sort(names);
        check(table.concat(names, ",") == "$burst,$fresh", "names left: " .. table.concat(names, ","));
    end);

    -- The row alone: the action keeps the name it calls, or it would call another.
    test("a row under a name longer than a switch may be given is dropped, and the actions calling it keep the name", function()
        local longest = "$" .. string.rep("a", 31);
        local payload = Payload();
        payload.switches.account.GENERAL[0][longest] = Row(MODES.MANUAL, true);
        payload.switches.account.GENERAL[0][longest .. "a"] = Row(MODES.MANUAL, true);
        payload.layers = { account = { GENERAL = { [0] = {
            { type = Constants.SPELL, value = 1, key = "A", seq = 1, conditions = { [longest .. "a"] = true } },
            { type = Constants.SETSWITCH_ON, value = longest .. "a", key = "B", seq = 1 },
        } } } };
        DebindStorage.SanitizePayload(payload);
        local cell = payload.switches.account.GENERAL[0];
        check(cell[longest] ~= nil, "a name as long as the limit was dropped");
        check(cell[longest .. "a"] == nil, "a name one letter too long stood");
        local list = payload.layers.account.GENERAL[0];
        check(list[1].conditions[longest .. "a"] == true and list[2].type == Constants.SETSWITCH_ON and list[2].value == longest .. "a",
            "an action lost the name it calls");
    end);

    test("a mode nothing knows drops the row, and no mode is kept", function()
        check(SanitizedRow(OneRow({ mode = "sideways" }), "account", "GENERAL", 0, "$a") == nil, "a mode nothing knows stood");
        check(SanitizedRow(OneRow({ mode = 2 }), "account", "GENERAL", 0, "$a") == nil, "a numeric mode stood");
        check(SanitizedRow(OneRow({ resetValue = true }), "account", "GENERAL", 0, "$a") ~= nil, "a row with no mode went");
        check(SanitizedRow(OneRow(7), "account", "GENERAL", 0, "$a") == nil, "a row that is no table stood");
    end);

    test("a field of the wrong type is dropped, a field the wire does not carry goes, and false stays false", function()
        local row = SanitizedRow(OneRow({ mode = MODES.MANUAL, resetValue = "yes", extra = 1 }), "account", "GENERAL", 0, "$a");
        check(row and row.mode == MODES.MANUAL, "the row went for a field of the wrong type");
        check(row.resetValue == nil, "a starting value that is no boolean stood");
        check(row.extra == nil, "a field the wire does not carry stood");
        local off = SanitizedRow(OneRow(Row(MODES.MANUAL, false)), "account", "GENERAL", 0, "$a");
        check(off and off.resetValue == false, "a starting value of false became " .. tostring(off and off.resetValue));
    end);

    -- The Switches tab's row tooltip draws the expression as it is, so a lone `|` would be markup.
    test("an expression with a lone | drops its row, under any answer, and a doubled one is kept", function()
        for _, expr in ipairs({ "|cffff0000[combat]", "[combat]|", "|||", "a|b||" }) do
            check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, expr)), "account", "GENERAL", 0, "$a") == nil, expr .. " stood");
            check(SanitizedRow(OneRow(Row(MODES.MANUAL, true, expr)), "account", "GENERAL", 0, "$a") == nil,
                expr .. " stood on a row of another answer");
        end
        for _, expr in ipairs({ "||a", "[combat]||[stealth]", "||||" }) do
            local row = SanitizedRow(OneRow(Row(MODES.EXPR, nil, expr)), "account", "GENERAL", 0, "$a");
            check(row and row.expr == expr, expr .. " went");
        end
    end);

    -- The Switches tab's box holds `MAX_SWITCH_EXPR_LETTERS`, and a longer expression would be cut there and written
    -- back cut.
    test("an expression past the box's letters drops its row, counted in letters and not bytes", function()
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, string.rep("a", MAX_LETTERS + 1))), "account", "GENERAL", 0, "$a") == nil,
            "an expression one letter too long stood");
        local full = string.rep("a", MAX_LETTERS);
        local row = SanitizedRow(OneRow(Row(MODES.EXPR, nil, full)), "account", "GENERAL", 0, "$a");
        check(row and row.expr == full, "an expression as long as the box went");
        local wide = string.rep(WIDE_LETTER, MAX_LETTERS);
        row = SanitizedRow(OneRow(Row(MODES.EXPR, nil, wide)), "account", "GENERAL", 0, "$a");
        check(row and row.expr == wide, "a full box of three-byte letters went");
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, wide .. WIDE_LETTER)), "account", "GENERAL", 0, "$a") == nil,
            "three-byte letters past the box stood");
    end);

    -- The box hands a typed "|" back as "||" and counts it as one letter, so a full box holds more bytes than letters.
    test("a doubled | is one letter, as the box counts it", function()
        local full = string.rep("||", 60) .. string.rep("a", MAX_LETTERS - 60);
        local row = SanitizedRow(OneRow(Row(MODES.EXPR, nil, full)), "account", "GENERAL", 0, "$a");
        check(row and row.expr == full, "a full box with sixty | typed into it went");
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, full .. "||")), "account", "GENERAL", 0, "$a") == nil,
            "one | past a full box stood");
    end);

    test("an expression with a control character or of another type drops its row", function()
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, "[combat]\n[stealth]")), "account", "GENERAL", 0, "$a") == nil,
            "a line break stood");
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, "\0")), "account", "GENERAL", 0, "$a") == nil, "a zero byte stood");
        check(SanitizedRow(OneRow(Row(MODES.EXPR, nil, 5)), "account", "GENERAL", 0, "$a") == nil, "a number stood");
    end);

    test("what the drops empty goes, up to the switches", function()
        local payload = Payload();
        payload.switches.account.MAGE[0]["$burst"] = { mode = "sideways" };
        payload.switches.account[CLASS][2]["$burst"] = { mode = "sideways" };
        payload.switches[MAGE].MAGE[0]["$burst"] = { mode = "sideways" };
        payload.switches.account.GENERAL[0][5] = { mode = "sideways" };
        DebindStorage.SanitizePayload(payload);
        check(payload.switches.account.MAGE == nil, "an emptied class stood");
        check(payload.switches.account[CLASS][2] == nil, "an emptied cell stood");
        check(payload.switches[MAGE] == nil, "an emptied owner stood");

        local empty = OneRow({ mode = "sideways" });
        DebindStorage.SanitizePayload(empty);
        check(empty.switches == nil, "switches left empty stood");
        local broken = OneRow(nil);
        broken.switches = "switches";
        DebindStorage.SanitizePayload(broken);
        check(broken.switches == nil, "switches that are no table stood");
    end);

    -- `importing-switches-row-by-row.md` 6-3 item 6: `characters` holds the keys the payload names.
    test("a character the drops leave unnamed loses its identity, and one still named keeps it", function()
        local payload = Payload();
        payload.switches[MAGE].MAGE[0]["$burst"] = { mode = "sideways" };
        payload.characters[GUID] = { name = "Tester", class = CLASS };
        payload.layers[GUID] = { [CLASS] = { [0] = {} } };
        DebindStorage.SanitizePayload(payload);
        check(payload.characters[MAGE] == nil, "the mage whose rows all went is still in characters");
        check(payload.characters[ALT] ~= nil, "the alt with rows left lost its identity");
        check(payload.characters[GUID] ~= nil, "a character with a layer and no switch lost its identity");

        local lone = OneRow(Row(MODES.MANUAL, true));
        lone.characters = { [MAGE] = { name = "Mage", class = "MAGE" } };
        DebindStorage.SanitizePayload(lone);
        check(lone.characters == nil, "characters naming nobody stood");
    end);

    test("an entry stored before is cleaned the next time it is opened", function()
        ResetProfile();
        _G.DebindStorageVars = nil;
        local entry = DebindStorage.StorePayload(Payload(), "stored");
        entry.payload.switches.account.GENERAL[0]["$fresh"].expr = "|cffff0000";
        entry.payload.switches.account.GENERAL[1] = { ["$burst"] = Row(MODES.IGNORE) };
        local payload = DebindStorage.GetEntryPayload(entry);
        check(payload == entry.payload, "the payload opened is not the one stored");
        check(payload.switches.account.GENERAL[0]["$fresh"] == nil, "the row with a lone | stood");
        check(payload.switches.account.GENERAL[1] == nil, "the address no client writes stood");
        check(payload.switches.account.GENERAL[0]["$burst"] ~= nil, "a good row went");
    end);

    -- A pasted string and a converted profile both end in `StoreEntry`.
    test("a payload is sanitized as it is kept", function()
        ResetProfile();
        _G.DebindStorageVars = nil;
        local payload = Payload();
        payload.switches.account.GENERAL[0]["$fresh"].expr = "|cffff0000";
        local entry = DebindStorage.StorePayload(payload, "kept");
        check(entry, "the payload was refused");
        check(entry.payload.switches.account.GENERAL[0]["$fresh"] == nil, "the row with a lone | stood");
        check(entry.payload.switches.account.GENERAL[0]["$burst"] ~= nil, "a good row went");
    end);

    ---------------------------------------------------------------------------
    -- Through the door (`PreviewSwitchSources`): every row of the pick, for the Storage tab's Switches side
    ---------------------------------------------------------------------------

    local UI = DebindPrivate.UIDoor;
    -- A class no client has, named to sort ahead of MAGE by its key, so that its cell is seen to go after every class
    -- this client has, as the Actions tab's headers go.
    local NOCLASS = "ABSENTCLASS";

    --- The payload kept as an entry, with an empty store first. `edit` changes the payload before it is kept.
    local function Entry(edit)
        _G.DebindStorageVars = nil;
        local payload = Payload();
        if (edit) then
            edit(payload);
        end
        return DebindStorage.StorePayload(payload, "switches");
    end

    --- Where each of `rows` came from, in their order: the owner's key, the class and the specialization.
    local function Where(rows)
        local parts = {};
        for i, row in ipairs(rows) do
            parts[i] = row.ownerKey .. ":" .. tostring(row.class) .. ":" .. row.spec;
        end
        return table.concat(parts, " ");
    end

    --- Besides the payload's own rows, this character's on a specialization and an account cell of a class nobody
    --- plays here. The alt is named in lower case and the mage's character in upper, so that names ordered as the
    --- Actions tab orders its owners (folded) and names ordered by their bytes come out different.
    local function Wide(payload)
        payload.switches[GUID] = { [CLASS] = { [3] = { ["$burst"] = Row(MODES.IGNORE) } } };
        payload.switches.account[NOCLASS] = { [0] = { ["$burst"] = Row(MODES.IGNORE) } };
        payload.characters[GUID] = { name = "Tester", class = CLASS };
        payload.characters[ALT].name = "alt";
        payload.characters[MAGE].name = "Bob";
    end

    test("every row of the snapshot is handed over, whoever's it is, the account first, a class nobody plays here after the rest, and the characters by name", function()
        check(select(2, DebindStorage.ImportAddress("account", NOCLASS, 0)) == "UNKNOWN_CLASS",
            "the shim plays the class this test needs it not to");
        ResetProfile();
        local items = UI.GetStoreSwitchSources(Entry(Wide).id).items;
        check(#items == 2 and items[1].name == "$burst" and items[2].name == "$fresh", "the switches stand out of order");
        local want = table.concat({ "account:nil:0", "account:" .. CLASS .. ":1", "account:" .. CLASS .. ":2", "account:MAGE:0",
            "account:" .. NOCLASS .. ":0", GUID .. ":" .. CLASS .. ":3", ALT .. ":" .. CLASS .. ":0", MAGE .. ":MAGE:0" }, " ");
        check(Where(items[1].rows) == want, "the rows of $burst:\n" .. Where(items[1].rows) .. "\nagainst:\n" .. want);
        check(Where(items[2].rows) == "account:nil:0 account:" .. CLASS .. ":0", "the rows of $fresh: " .. Where(items[2].rows));
    end);

    test("a row says the cell it came from and what it holds, as values", function()
        ResetProfile();
        local rows = {};
        for _, item in ipairs(UI.GetStoreSwitchSources(Entry(Wide).id).items) do
            for _, row in ipairs(item.rows) do
                rows[item.name .. " " .. Where({ row })] = row;
                for field, value in pairs(row) do
                    check(type(value) ~= "table", item.name .. "'s row holds a table in " .. field);
                end
            end
        end
        local root = rows["$burst account:nil:0"];
        check(root.scope == "general" and root.class == nil and root.mode == MODES.MANUAL
            and root.resetValue == false, "the root");
        local class = rows["$burst account:" .. CLASS .. ":2"];
        check(class.scope == "class" and class.class == CLASS and class.mode == MODES.IGNORE, "this class's cell");
        -- What the label names it by and judges it by (`DebindUI.ClassName`, `ClassColor`).
        local unknown = rows["$burst account:" .. NOCLASS .. ":0"];
        check(unknown.scope == "class" and unknown.class == NOCLASS, "the cell of a class nobody plays here");
        local alt = rows["$burst " .. ALT .. ":" .. CLASS .. ":0"];
        check(alt.scope == "character" and alt.ownerName == "alt" and alt.ownerKey == ALT, "the alt's cell");
        local mine = rows["$burst " .. GUID .. ":" .. CLASS .. ":3"];
        check(mine.scope == "character" and mine.ownerName == "Tester", "this character's cell");
        local expr = rows["$fresh account:" .. CLASS .. ":0"];
        check(expr.mode == MODES.EXPR and expr.expr == "[combat]", "the expression");
    end);

    -- The root of every switch is one cell, so an id of the cell alone would be one for both roots.
    test("every row has an id of its own, and the same one when asked again", function()
        ResetProfile();
        local id = Entry(Wide).id;
        local function Ids()
            local ids = {};
            for _, item in ipairs(UI.GetStoreSwitchSources(id).items) do
                for _, row in ipairs(item.rows) do
                    ids[#ids + 1] = row.id;
                end
            end
            return ids;
        end
        local first, seen = Ids(), {};
        for _, rowId in ipairs(first) do
            check(not seen[rowId], "two rows share " .. rowId);
            seen[rowId] = true;
        end
        check(table.concat(first, " ") == table.concat(Ids(), " "), "asked again, the ids moved");
    end);

    test("an entry gone answers why", function()
        ResetProfile();
        _G.DebindStorageVars = nil;
        local answer, reason = UI.GetStoreSwitchSources(999);
        check(answer == nil and reason == "GONE", "answered " .. tostring(answer) .. ", " .. tostring(reason));
    end);

    test("the live source hands over the account's rows of the switches its actions use, named from the profile", function()
        ResetProfile();
        local db = DebindPrivate.db.global;
        db.layers.account.GENERAL[0] = { { type = Constants.SPELL, value = 1, key = "A", seq = 1, conditions = { ["$burst"] = true } } };
        db.switches[GUID] = { [CLASS] = { [0] = { ["$burst"] = Row(MODES.IGNORE) } } };
        DebindPrivate.InitDB();
        local items = UI.GetStoreSwitchSources(Constants.STORE_LIVE_SOURCE).items;
        check(#items == 1 and items[1].name == "$burst", "the live source holds " .. #items .. " switches");
        local want = "account:nil:0 account:" .. CLASS .. ":1 " .. GUID .. ":" .. CLASS .. ":0";
        check(Where(items[1].rows) == want, "the rows: " .. Where(items[1].rows));
        local root, mine = items[1].rows[1], items[1].rows[3];
        check(root.mode == MODES.MANUAL and root.resetValue == true, "the root is not the profile's");
        check(mine.scope == "character" and mine.ownerName == "Tester" and mine.mode == MODES.IGNORE, "this character's row");
    end);

    ---------------------------------------------------------------------------
    -- Writing one row (`PreviewImportSwitchRow`, `ImportSwitchRow`): `importing-switches-row-by-row.md` 2-1 and 2-3
    ---------------------------------------------------------------------------

    local CLASS0 = DebindPrivate.GetLayerID(0, false);
    local CLASS1 = DebindPrivate.GetLayerID(1, false);
    local CLASS2 = DebindPrivate.GetLayerID(2, false);
    local CHAR0 = DebindPrivate.GetLayerID(0, true);

    --- What layer `layerID` of mine holds for `name`, as "mode/resetValue/expr", or "none".
    local function At(name, layerID)
        local key = layerID ~= 1 and DebindPrivate.GetSwitchLayerKey(layerID) or nil;
        local mode, resetValue, expr = DebindPrivate.GetSwitchAnswerAt(name, key);
        if (mode == nil) then
            return "none";
        end
        return tostring(mode) .. "/" .. tostring(resetValue) .. "/" .. tostring(expr);
    end

    --- The source `source` as the door hands it, and a function that writes its row of `name` from `where` (as
    --- Where names a row) on `layerID`, at the revision read here.
    local function Writer(source)
        local answer = UI.GetStoreSwitchSources(source);
        return function(name, where, layerID)
            for _, item in ipairs(answer.items) do
                if (item.name == name) then
                    for _, row in ipairs(item.rows) do
                        if (Where({ row }) == where) then
                            return UI.ImportSwitchRowFromStore(source, answer.revision, row.id, layerID);
                        end
                    end
                end
            end
            error("no row " .. name .. " " .. where, 2);
        end, answer;
    end

    test("a row is written on the layer picked and on no other, whoever's cell it came from", function()
        ResetProfile();
        local Write = Writer(Entry().id);
        local result = Write("$burst", "account:" .. CLASS .. ":2", CLASS2);
        check(result and result.made == false and result.withRoot == false, "the answer: " .. tostring(result and result.made));
        check(At("$burst", CLASS2) == MODES.IGNORE .. "/nil/nil", "the layer picked holds " .. At("$burst", CLASS2));
        check(At("$burst", 1) == MODES.MANUAL .. "/true/nil", "the root became " .. At("$burst", 1));
        check(At("$burst", CLASS1) == MODES.MANUAL .. "/false/nil", "another layer became " .. At("$burst", CLASS1));
        check(At("$burst", CHAR0) == "none", "a layer nobody picked was written");
        Write("$burst", ALT .. ":" .. CLASS .. ":0", CHAR0);
        check(At("$burst", CHAR0) == MODES.IGNORE .. "/nil/nil", "the alt's row did not land on my character layer");
        Write("$burst", "account:nil:0", CLASS0);
        check(At("$burst", CLASS0) == MODES.MANUAL .. "/false/nil", "the snapshot's root did not land on my class layer");
        check(At("$burst", 1) == MODES.MANUAL .. "/true/nil", "writing the snapshot's root elsewhere moved mine");
    end);

    test("the row written later on a layer is the one it holds", function()
        ResetProfile();
        local Write = Writer(Entry().id);
        Write("$burst", "account:MAGE:0", CLASS2);
        Write("$burst", MAGE .. ":MAGE:0", CLASS2);
        check(At("$burst", CLASS2) == MODES.MANUAL .. "/true/nil", "the layer holds " .. At("$burst", CLASS2));
        Write("$burst", "account:MAGE:0", CLASS2);
        check(At("$burst", CLASS2) == MODES.IGNORE .. "/nil/nil", "the layer holds " .. At("$burst", CLASS2));
    end);

    -- `SetSwitchAnswer` leaves the expression on a row whose answer moves away from it; a reader who takes the
    -- snapshot's other answer has not asked to lose what they typed.
    test("the expression is written with the expression answer, and kept under another", function()
        ResetProfile();
        DebindPrivate.db.global.switches.account[CLASS][2] = { ["$burst"] = { mode = MODES.EXPR, expr = "[combat,nostealth]" } };
        local Write = Writer(Entry(function(payload)
            payload.switches.account[CLASS][1]["$burst"] = Row(MODES.EXPR, nil, "[stealth]");
        end).id);
        Write("$burst", "account:" .. CLASS .. ":2", CLASS2);
        check(At("$burst", CLASS2) == MODES.IGNORE .. "/nil/[combat,nostealth]", "the layer holds " .. At("$burst", CLASS2));
        Write("$burst", "account:" .. CLASS .. ":1", CLASS2);
        check(At("$burst", CLASS2) == MODES.EXPR .. "/nil/[stealth]", "the layer holds " .. At("$burst", CLASS2));
    end);

    -- The doors are `SanitizePayload` and the Switches tab's box; behind them the core writes what it is given. The
    -- live source hands over the profile's rows unsanitized, so an expression judged again at the write would leave
    -- the answer written and the expression not, the layer computed from what it held before.
    test("a row the doors did not see is written whole, answer and expression", function()
        ResetProfile();
        local long = "[combat]" .. string.rep(",nostealth", 15);
        local db = DebindPrivate.db.global;
        db.layers.account.GENERAL[0] = { { type = Constants.SPELL, value = 1, key = "A", seq = 1, conditions = { ["$burst"] = true } } };
        db.switches.account[CLASS][2] = { ["$burst"] = Row(MODES.EXPR, nil, long) };
        DebindPrivate.InitDB();
        check(not Constants.IsValidSwitchExpression(long), "the setup: the expression is one the doors drop");
        local Write = Writer(Constants.STORE_LIVE_SOURCE);
        Write("$burst", "account:" .. CLASS .. ":2", CHAR0);
        check(At("$burst", CHAR0) == MODES.EXPR .. "/nil/" .. long, "the layer holds " .. At("$burst", CHAR0));
    end);

    -- `importing-switches-row-by-row.md` 2-3 (owner): whichever layer a row goes to, a switch I lack is made with the
    -- snapshot's General row.
    test("a switch I lack is made with the snapshot's General row, whichever layer the row goes to", function()
        ResetProfile();
        local Write = Writer(Entry().id);
        local result = Write("$fresh", "account:" .. CLASS .. ":0", CLASS2);
        check(result and result.made == true and result.withRoot == true, "the answer");
        check(At("$fresh", 1) == MODES.MANUAL .. "/true/nil", "the root is " .. At("$fresh", 1));
        check(At("$fresh", CLASS2) == MODES.EXPR .. "/nil/[combat]", "the layer picked holds " .. At("$fresh", CLASS2));
        check(At("$fresh", CLASS0) == "none", "the row went to its own cell's layer as well");

        ResetProfile();
        Write = Writer(Entry().id);
        result = Write("$fresh", "account:" .. CLASS .. ":0", 1);
        check(result and result.made == true and result.withRoot == false, "the answer, on General");
        check(At("$fresh", 1) == MODES.EXPR .. "/nil/[combat]", "General holds " .. At("$fresh", 1));
    end);

    test("a switch the snapshot has no General row of is made with the defaults", function()
        ResetProfile();
        local Write = Writer(Entry(function(payload)
            payload.switches.account.GENERAL[0]["$fresh"] = nil;
        end).id);
        local result = Write("$fresh", "account:" .. CLASS .. ":0", CLASS2);
        check(result and result.made == true and result.withRoot == false, "the answer");
        check(At("$fresh", 1) == DebindPrivate.SWITCH_DEFAULTS.mode .. "/nil/nil", "the root is " .. At("$fresh", 1));
        check(At("$fresh", CLASS2) == MODES.EXPR .. "/nil/[combat]", "the layer picked holds " .. At("$fresh", CLASS2));
    end);

    -- A character layer has no key while there is no `playerGUID`, and nil is the root's key.
    test("a layer with no key is written nothing, and the root is left alone", function()
        ResetProfile();
        local Write = Writer(Entry().id);
        local guid = DebindPrivate.playerGUID;
        DebindPrivate.playerGUID = nil;
        local ok, result = pcall(Write, "$burst", "account:" .. CLASS .. ":2", CHAR0);
        DebindPrivate.playerGUID = guid;
        check(ok, tostring(result));
        check(result == nil, "it answered that it wrote");
        check(At("$burst", 1) == MODES.MANUAL .. "/true/nil", "the root became " .. At("$burst", 1));
    end);

    test("a write at a revision the store has moved past writes nothing", function()
        ResetProfile();
        local id = Entry().id;
        local Write = Writer(id);
        DebindStorage.StorePayload(Payload(), "another");
        check(Write("$burst", "account:" .. CLASS .. ":2", CLASS2) == nil, "it answered that it wrote");
        check(At("$burst", CLASS2) == "none", "the layer was written");
    end);

    test("another addon's data and an id that names no row are the window's defect and raise", function()
        ResetProfile();
        local foreign = Entry(function(payload)
            payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
        end);
        local Write, answer = Writer(foreign.id);
        check(#answer.items > 0, "the setup: the entry hands over no rows");
        check(not pcall(Write, "$burst", "account:" .. CLASS .. ":2", CLASS2), "a write from another addon's data was taken");
        check(At("$burst", CLASS2) == "none", "the layer was written");
        local id = Entry().id;
        local current = UI.GetStoreSwitchSources(id).revision;
        check(not pcall(UI.ImportSwitchRowFromStore, id, current, "no|such#row", CLASS2), "an id naming no row was taken");
    end);

    return T;
end
