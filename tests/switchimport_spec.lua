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
    -- GUIDs as the client writes them: a row is written under no other owner (`TakesSwitchRowAt`).
    local GUID = "Player-1-0000C0DE";
    _G.UnitGUID = function() return GUID; end
    local ALT = "Player-1-0A17D401";
    -- A character of a class the shim plays and this character does not.
    local MAGE = "Player-1-0A17D402";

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

    test("the live source hands over the account's rows of every switch, used by an action or not, named from the profile", function()
        ResetProfile();
        local db = DebindPrivate.db.global;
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
    -- Writing one row of a switch I have (`PreviewImportSwitchRow`, `ImportSwitchRow`): `importing-switches-row-by-row.md` 2-1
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
        check(result and result.reason == nil and result.was == nil, "a layer with no row answers that it held one");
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

    -- Nothing undoes the write, so what it went over is said while it is still known.
    test("the write answers what the layer held before it, the whole row", function()
        ResetProfile();
        DebindPrivate.db.global.switches.account[CLASS][2] = { ["$burst"] = Row(MODES.EXPR, nil, "[stealth]") };
        local Write = Writer(Entry().id);
        local was = Write("$burst", "account:" .. CLASS .. ":2", CLASS2).was;
        check(was and was.mode == MODES.EXPR and was.resetValue == nil and was.expr == "[stealth]", "the class layer's row");
        was = Write("$burst", "account:nil:0", 1).was;
        check(was and was.mode == MODES.MANUAL and was.resetValue == true, "the root's row");
        was = Write("$burst", "account:nil:0", 1).was;
        check(was and was.resetValue == false, "written again, the answer is not the row the write before it left");
    end);

    -- Made from one row, the switch would have a name, and with a name it can no longer be brought whole.
    test("one row of a switch I lack is refused with the reason, on any layer, and makes nothing", function()
        ResetProfile();
        local Write = Writer(Entry().id);
        local serial = DebindPrivate.profileSerial;
        for _, layerID in ipairs({ 1, CLASS2, CHAR0 }) do
            local result = Write("$fresh", "account:" .. CLASS .. ":0", layerID);
            check(result and result.reason == "SWITCH_MISSING" and result.was == nil, "the answer on layer " .. layerID);
        end
        check(DebindPrivate.Switches["$fresh"] == nil, "the switch was made");
        check(DebindPrivate.CountSwitchOverrides("$fresh") == 0, "a row was written under a name nothing defines");
        check(DebindPrivate.profileSerial == serial, "a refusal was announced as a write");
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
        -- An id of the right shape that this source has no row under.
        local ghost = answer.items[1].rows[1].id:gsub("%$burst", "$ghost");
        check(not pcall(UI.ImportSwitchRowFromStore, id, current, ghost, CLASS2), "an id of a row the source does not have was taken");
    end);

    ---------------------------------------------------------------------------
    -- A switch I lack, whole (`PreviewSwitchPlan`, `PreviewImportSwitch`, `ImportSwitches`)
    ---------------------------------------------------------------------------

    --- Every row the profile stores of `name`, wherever it is, as "owner:class:spec=mode/resetValue/expr", in one order.
    local function Stored(name)
        local out = {};
        for owner, classes in pairs(DebindPrivate.db.global.switches) do
            for class, specs in pairs(classes) do
                for spec, cell in pairs(specs) do
                    local row = cell[name];
                    if (row) then
                        out[#out + 1] = owner .. ":" .. class .. ":" .. spec .. "=" .. tostring(row.mode) .. "/"
                            .. tostring(row.resetValue) .. "/" .. tostring(row.expr);
                    end
                end
            end
        end
        table.sort(out);
        return table.concat(out, " ");
    end

    local function Sorted(list)
        table.sort(list);
        return table.concat(list, " ");
    end

    --- Everything `switches` holds, as text, to see that a refusal left it as it was.
    local function Everything()
        local names, seen = {}, {};
        for _, classes in pairs(DebindPrivate.db.global.switches) do
            for _, specs in pairs(classes) do
                for _, cell in pairs(specs) do
                    for name in pairs(cell) do
                        if (not seen[name]) then
                            seen[name] = true;
                            names[#names + 1] = name;
                        end
                    end
                end
            end
        end
        table.sort(names);
        for i, name in ipairs(names) do
            names[i] = name .. "{" .. Stored(name) .. "}";
        end
        return table.concat(names, " ");
    end

    --- The plan for `name` out of the entry `id`, at its revision now, and a function that writes that plan.
    local function Plan(id, name)
        local revision = UI.GetStoreSwitchSources(id).revision;
        local plan = UI.GetStoreSwitchPlan(id, revision, name);
        return plan, function()
            return UI.ImportSwitchFromStore(id, plan.revision, name, plan.profileRevision);
        end;
    end

    local function Names(list)
        return table.concat(list, " ");
    end

    --- `$fresh` of the payload on every kind of address the profile takes besides its own two: another class's
    --- specialization, an alt of this class and a character of another.
    local function Spread(payload)
        payload.switches.account.MAGE[3] = { ["$fresh"] = Row(MODES.IGNORE) };
        payload.switches[ALT][CLASS][4] = { ["$fresh"] = Row(MODES.MANUAL, false) };
        payload.switches[MAGE].MAGE[2] = { ["$fresh"] = Row(MODES.EXPR, nil, "[stealth]") };
    end

    test("a switch I lack comes whole, every row at the address it has in the snapshot and nowhere else", function()
        ResetProfile();
        local plan, Write = Plan(Entry(Spread).id, "$fresh");
        check(plan.rows == 5 and plan.skipped == 0, "the plan counts " .. plan.rows .. " and " .. plan.skipped);
        check(Names(plan.names) == "$fresh" and #plan.mine == 0 and #plan.absent == 0 and #plan.defaults == 0, "the plan's names");
        local mine = Stored("$burst");
        check(Stored("$fresh") == "", "asking for the plan wrote something");
        local done = Write();
        check(done and done.reason == nil and done.rows == 5 and Names(done.names) == "$fresh", "the answer of the write");
        local want = Sorted({
            "account:GENERAL:0=" .. MODES.MANUAL .. "/true/nil",
            "account:" .. CLASS .. ":0=" .. MODES.EXPR .. "/nil/[combat]",
            "account:MAGE:3=" .. MODES.IGNORE .. "/nil/nil",
            ALT .. ":" .. CLASS .. ":4=" .. MODES.MANUAL .. "/false/nil",
            MAGE .. ":MAGE:2=" .. MODES.EXPR .. "/nil/[stealth]",
        });
        check(Stored("$fresh") == want, "stored:\n" .. Stored("$fresh") .. "\nagainst:\n" .. want);
        check(Stored("$burst") == mine, "a switch I have was written: " .. Stored("$burst"));
    end);

    -- The words under another answer are what the sender goes back to; and a row that is the snapshot's own table would
    -- have an edit of mine change the snapshot.
    test("a row comes with the words it keeps under another answer, and as a table of its own", function()
        ResetProfile();
        local entry = Entry(function(payload)
            payload.switches.account.GENERAL[0]["$fresh"] = Row(MODES.MANUAL, true, "[$elsewhere]");
            payload.switches.account[CLASS][0]["$fresh"] = { resetValue = false };
        end);
        local plan, Write = Plan(entry.id, "$fresh");
        check(#plan.absent == 0, "words that decide nothing were followed: " .. Names(plan.absent));
        Write();
        check(At("$fresh", 1) == MODES.MANUAL .. "/true/[$elsewhere]", "the root holds " .. At("$fresh", 1));
        check(DebindPrivate.db.global.switches.account[CLASS][0]["$fresh"].mode == MODES.MANUAL, "a row with no mode was stored with none");
        DebindPrivate.SetSwitchAnswer("$fresh", nil, MODES.IGNORE);
        check(entry.payload.switches.account.GENERAL[0]["$fresh"].mode == MODES.MANUAL, "my edit reached the snapshot");
        DebindPrivate.DeleteSwitch("$fresh");
        check(DebindPrivate.SWITCH_DEFAULTS.mode == MODES.MANUAL, "the defaults were handed out as a row");
    end);

    -- Rule: only what a login on this client reads. The Switches tab shows these rows all the same.
    test("a row at an address no login here reads is left out and counted, and the rest comes", function()
        ResetProfile();
        local MARKUP = "|TInterface\\Icons\\INV_Misc_QuestionMark:0|t";
        local bad = {
            { "account", NOCLASS, 0 }, { "account", "MAGE", 4 }, { "account", "*", 0 },
            { ALT, "*", 0 }, { ALT, NOCLASS, 1 }, { MAGE, "MAGE", 4 },
            { "Somebody", CLASS, 0 }, { "1", CLASS, 0 }, { "Player-1-", CLASS, 0 }, { "Player-x-0A17D401", CLASS, 0 },
            { MARKUP .. ALT, CLASS, 0 }, { ALT .. MARKUP, CLASS, 0 }, { ALT .. "\n", CLASS, 0 },
        };
        local entry = Entry(function(payload)
            for _, address in ipairs(bad) do
                local owner, class, spec = address[1], address[2], address[3];
                payload.switches[owner] = payload.switches[owner] or {};
                payload.switches[owner][class] = payload.switches[owner][class] or {};
                payload.switches[owner][class][spec] = payload.switches[owner][class][spec] or {};
                payload.switches[owner][class][spec]["$fresh"] = Row(MODES.IGNORE);
            end
        end);
        for _, item in ipairs(UI.GetStoreSwitchSources(entry.id).items) do
            check(item.name ~= "$fresh" or #item.rows == #bad + 2, "the premise: the tab stands " .. #item.rows .. " rows");
        end
        local plan, Write = Plan(entry.id, "$fresh");
        check(plan.rows == 2 and plan.skipped == #bad, "the plan counts " .. plan.rows .. " and " .. plan.skipped);
        Write();
        check(Stored("$fresh") == Sorted({ "account:GENERAL:0=" .. MODES.MANUAL .. "/true/nil",
            "account:" .. CLASS .. ":0=" .. MODES.EXPR .. "/nil/[combat]" }), "stored: " .. Stored("$fresh"));
        for owner in pairs(DebindPrivate.db.global.switches) do
            check(owner == "account", "an owner was left behind: " .. owner);
        end
    end);

    -- The snapshot calls both characters mages. What this account knows of a character decides, and of MAGE it knows
    -- nothing, so its rows come under both classes.
    test("a row under a class its character is not is left out where this account knows the character, and comes where it does not", function()
        ResetProfile();
        DebindPrivate.db.global.characters[ALT] = { name = "Alt", class = CLASS };
        local plan, Write = Plan(Entry(function(payload)
            local switches = payload.switches;
            payload.characters[ALT].class = "MAGE";
            switches[ALT].MAGE = { [0] = { ["$fresh"] = Row(MODES.IGNORE) } };
            switches[ALT][CLASS][1] = { ["$fresh"] = Row(MODES.IGNORE) };
            switches[GUID] = { MAGE = { [0] = { ["$fresh"] = Row(MODES.IGNORE) } }, [CLASS] = { [2] = { ["$fresh"] = Row(MODES.IGNORE) } } };
            switches[MAGE].MAGE[0]["$fresh"] = Row(MODES.IGNORE);
            switches[MAGE][CLASS] = { [0] = { ["$fresh"] = Row(MODES.IGNORE) } };
        end).id, "$fresh");
        check(plan.rows == 6 and plan.skipped == 2, "the plan counts " .. plan.rows .. " and " .. plan.skipped);
        Write();
        local switches = DebindPrivate.db.global.switches;
        check(switches[ALT].MAGE == nil and switches[ALT][CLASS][1]["$fresh"] ~= nil, "the alt's rows: " .. Stored("$fresh"));
        check(switches[GUID].MAGE == nil and switches[GUID][CLASS][2]["$fresh"] ~= nil, "my rows: " .. Stored("$fresh"));
        check(switches[MAGE].MAGE[0]["$fresh"] ~= nil and switches[MAGE][CLASS][0]["$fresh"] ~= nil,
            "the unknown character's rows: " .. Stored("$fresh"));
    end);

    test("a switch the snapshot has no General row of says so in the plan and is made with the defaults", function()
        ResetProfile();
        local plan, Write = Plan(Entry(function(payload)
            payload.switches.account.GENERAL[0]["$fresh"] = nil;
        end).id, "$fresh");
        check(Names(plan.defaults) == "$fresh" and plan.rows == 1, "the plan: " .. Names(plan.defaults) .. ", " .. plan.rows);
        Write();
        check(At("$fresh", 1) == DebindPrivate.SWITCH_DEFAULTS.mode .. "/nil/nil", "the root is " .. At("$fresh", 1));
        check(At("$fresh", CLASS0) == MODES.EXPR .. "/nil/[combat]", "its row holds " .. At("$fresh", CLASS0));
    end);

    --- `$fresh` calls `$b` and itself, `$b` calls `$c`, mine and one nobody has, and `$c` calls back to `$fresh`. The
    --- rows of `$c` at a class nobody plays here call `$left`, which nothing that comes needs.
    local function Chain(payload)
        local general = payload.switches.account.GENERAL[0];
        payload.switches.account[CLASS][0]["$fresh"] = Row(MODES.EXPR, nil, "[$b,$fresh]");
        general["$b"] = Row(MODES.MANUAL, true);
        payload.switches[MAGE].MAGE[0]["$b"] = Row(MODES.EXPR, nil, "[$c][no$burst,$gone][$gone]");
        general["$c"] = Row(MODES.EXPR, nil, "[no$fresh]");
        payload.switches.account[NOCLASS] = { [0] = { ["$c"] = Row(MODES.EXPR, nil, "[$left,$nowhere]") } };
        general["$left"] = Row(MODES.IGNORE);
        general["$other"] = Row(MODES.IGNORE);
    end

    test("the switches its macro conditionals call come with it to the end, mine are left as they are, and what neither has is named", function()
        ResetProfile();
        local mine = Stored("$burst");
        local plan, Write = Plan(Entry(Chain).id, "$fresh");
        check(Names(plan.names) == "$fresh $b $c", "the names: " .. Names(plan.names));
        check(Names(plan.mine) == "$burst", "mine: " .. Names(plan.mine));
        check(Names(plan.absent) == "$gone", "absent: " .. Names(plan.absent));
        check(plan.rows == 5 and plan.skipped == 1, "the counts: " .. plan.rows .. ", " .. plan.skipped);
        Write();
        check(Names(DebindPrivate.GetSwitchNames()) == "$b $burst $c $fresh", "I have " .. Names(DebindPrivate.GetSwitchNames()));
        check(Stored("$b") == Sorted({ "account:GENERAL:0=" .. MODES.MANUAL .. "/true/nil",
            MAGE .. ":MAGE:0=" .. MODES.EXPR .. "/nil/[$c][no$burst,$gone][$gone]" }), "stored of $b: " .. Stored("$b"));
        check(Stored("$burst") == mine, "mine was written: " .. Stored("$burst"));
    end);

    -- The names come out of `pairs`: the switch asked for goes first whatever it is called.
    test("the switch asked for is named first, the others by name", function()
        ResetProfile();
        local plan = Plan(Entry(function(payload)
            local general = payload.switches.account.GENERAL[0];
            general["$z"] = Row(MODES.EXPR, nil, "[$y,$a,$m]");
            general["$y"], general["$a"], general["$m"] = Row(MODES.IGNORE), Row(MODES.IGNORE), Row(MODES.IGNORE);
        end).id, "$z");
        check(Names(plan.names) == "$z $a $m $y", "the names: " .. Names(plan.names));
    end);

    -- A switch made since is the case that matters: `$b` shown as coming would go over the one I have just made.
    test("a plan the profile has moved past is refused, writes nothing, and can be asked for again", function()
        ResetProfile();
        local id = Entry(Chain).id;
        local _, Write = Plan(id, "$fresh");
        DebindPrivate.CreateSwitch("$b");
        local before = Everything();
        local answer = Write();
        check(answer and answer.reason == "STALE" and answer.names == nil, "the answer: " .. tostring(answer and answer.reason));
        check(Everything() == before, "a refused write wrote: " .. Everything());
        local plan, Again = Plan(id, "$fresh");
        check(Names(plan.names) == "$fresh" and Names(plan.mine) == "$b", "asked again: " .. Names(plan.names) .. ", mine " .. Names(plan.mine));
        check(Again().reason == nil and DebindPrivate.Switches["$fresh"] ~= nil, "the plan asked for again was not written");
    end);

    test("a plan the store has moved past is refused, and one asked for at an old revision is not made", function()
        ResetProfile();
        local id = Entry().id;
        local revision = UI.GetStoreSwitchSources(id).revision;
        local _, Write = Plan(id, "$fresh");
        DebindStorage.StorePayload(Payload(), "another");
        check(Write().reason == "STALE" and DebindPrivate.Switches["$fresh"] == nil, "a plan of an older store was written");
        check(UI.GetStoreSwitchPlan(id, revision, "$fresh") == nil, "a plan was made at an old revision");
        _, Write = Plan(id, "$fresh");
        DebindStorage.DeleteEntry(id);
        check(Write().reason == "STALE", "a plan of an entry that is gone was not refused");
    end);

    test("a switch I have is brought by no plan, and says why", function()
        ResetProfile();
        local id = Entry().id;
        local before, revision = Everything(), UI.GetStoreSwitchSources(id).revision;
        check(UI.GetStoreSwitchPlan(id, revision, "$burst").reason == "SWITCH_EXISTS", "the plan");
        check(UI.ImportSwitchFromStore(id, revision, "$burst", DebindPrivate.profileSerial).reason == "SWITCH_EXISTS", "the write");
        check(Everything() == before, "a switch I have was written: " .. Everything());
    end);

    test("a switch the source does not hold, and another addon's data, are the window's defect and raise", function()
        ResetProfile();
        local id = Entry().id;
        check(not pcall(Plan, id, "$nosuch"), "a plan was made of a switch the source does not hold");
        local foreign = Entry(function(payload)
            payload.fromAddon = DebindStorage.FROM_ADDON_CLIQUE;
        end);
        check(not pcall(Plan, foreign.id, "$fresh"), "a plan was made of another addon's data");
    end);

    -- The core takes no row on the plan's word: each of these is refused with the good rows ahead of it unwritten.
    test("rows the core cannot write whole raise, and leave no switch, no row and no announcement", function()
        local function Good()
            return { name = "$new", owner = "account", class = "GENERAL", spec = 0, row = Row(MODES.MANUAL, true) };
        end
        local function At0(name, owner, class, spec)
            return { name = name, owner = owner, class = class, spec = spec, row = Row(MODES.IGNORE) };
        end
        for what, last in pairs({
            ["a name I have"] = At0("$burst", "account", "GENERAL", 0),
            ["a name no switch is filed under"] = At0("$New", "account", "GENERAL", 0),
            ["a name that is none"] = At0("new", "account", "GENERAL", 0),
            ["a class nobody plays here"] = At0("$new", "account", NOCLASS, 0),
            ["the class of the rows that wait"] = At0("$new", ALT, "*", 0),
            ["a character's General"] = At0("$new", ALT, "GENERAL", 0),
            ["a switch with no root"] = At0("$rootless", ALT, CLASS, 0),
            ["an entry with no row"] = { name = "$new", owner = ALT, class = CLASS, spec = 0 },
        }) do
            ResetProfile();
            local before, serial = Everything(), DebindPrivate.profileSerial;
            check(not pcall(DebindPrivate.ImportSwitches, { Good(), At0("$new", ALT, CLASS, 1), last }), what .. " was taken");
            check(Everything() == before, what .. " left " .. Everything());
            check(DebindPrivate.profileSerial == serial, what .. " was announced");
        end
        -- A cell the profile cannot hold a row in, which only a hand makes: it raises where the cells are made.
        ResetProfile();
        DebindPrivate.db.global.switches[MAGE] = { MAGE = "broken" };
        check(not pcall(DebindPrivate.ImportSwitches, { Good(), At0("$new", MAGE, "MAGE", 0) }), "a broken cell was written in");
        check(DebindPrivate.Switches["$new"] == nil, "the switch stands without the row that raised");
    end);

    ---------------------------------------------------------------------------
    -- Whether I hold a row of the snapshot, at its own address (`PreviewHoldsSwitchRow`)
    ---------------------------------------------------------------------------

    --- Which rows of `name` in the entry `id` the profile holds, as Where names them.
    local function Held(id, name)
        local held = {};
        for _, item in ipairs(UI.GetStoreSwitchSources(id).items) do
            for _, row in ipairs(item.name == name and item.rows or {}) do
                if (UI.HoldsStoreSwitchRow(row)) then
                    held[#held + 1] = Where({ row });
                end
            end
        end
        return table.concat(held, " ");
    end

    test("a row is held where mine at the same address says the same, another class's and another character's too", function()
        ResetProfile();
        local id = Entry().id;
        check(Held(id, "$burst") == "account:" .. CLASS .. ":1", "held: " .. Held(id, "$burst"));
        local switches = DebindPrivate.db.global.switches;
        switches.account.MAGE = { [0] = { ["$burst"] = Row(MODES.IGNORE) } };
        switches[MAGE] = { MAGE = { [0] = { ["$burst"] = Row(MODES.MANUAL, true) } } };
        -- The alt's row says ignore as this one does, and stands at another specialization.
        switches[ALT] = { [CLASS] = { [1] = { ["$burst"] = Row(MODES.IGNORE) } } };
        local want = "account:" .. CLASS .. ":1 account:MAGE:0 " .. MAGE .. ":MAGE:0";
        check(Held(id, "$burst") == want, "held: " .. Held(id, "$burst"));
        switches[MAGE].MAGE[0]["$burst"].resetValue = nil;
        check(Held(id, "$burst") == "account:" .. CLASS .. ":1 account:MAGE:0", "another starting value is called the same");
        check(Held(id, "$fresh") == "", "a switch I lack is held");
    end);

    test("a field the answer does not read makes no difference, and the words of an expression do", function()
        ResetProfile();
        local cell = DebindPrivate.db.global.switches.account[CLASS];
        local id = Entry(function(payload)
            payload.switches.account[CLASS][3] = { ["$burst"] = Row(MODES.EXPR, nil, "[combat]") };
            payload.switches.account[CLASS][4] = { ["$burst"] = { resetValue = true } };
        end).id;
        cell[1]["$burst"].expr = "[stealth]";
        cell[2] = { ["$burst"] = Row(MODES.IGNORE, true, "[stealth]") };
        cell[3] = { ["$burst"] = Row(MODES.EXPR, nil, "[stealth]") };
        cell[4] = { ["$burst"] = Row(MODES.MANUAL, true) };
        local function Want(...)
            local parts = { ... };
            for i, spec in ipairs(parts) do
                parts[i] = "account:" .. CLASS .. ":" .. spec;
            end
            return table.concat(parts, " ");
        end
        check(Held(id, "$burst") == Want(1, 2, 4), "held: " .. Held(id, "$burst"));
        cell[3]["$burst"].expr = "[combat]";
        check(Held(id, "$burst") == Want(1, 2, 3, 4), "held with the same words: " .. Held(id, "$burst"));
    end);

    test("every row a switch came with is held after it, and the ones left out are not", function()
        ResetProfile();
        local id = Entry(function(payload)
            Spread(payload);
            payload.switches.account[NOCLASS] = { [0] = { ["$fresh"] = Row(MODES.IGNORE) } };
        end).id;
        local _, Write = Plan(id, "$fresh");
        Write();
        local all;
        for _, item in ipairs(UI.GetStoreSwitchSources(id).items) do
            all = item.name == "$fresh" and Where(item.rows) or all;
        end
        local want = all:gsub(" account:" .. NOCLASS .. ":0", "");
        check(want ~= all and Held(id, "$fresh") == want, "held: " .. Held(id, "$fresh") .. "\nof: " .. all);
    end);

    -- The window asks it of every row it draws. An id that holds the separators is read whole; no other text is one.
    test("the question reads no source, takes any owner's key, and raises for an id that is none", function()
        ResetProfile();
        local odd = "a|s3:x#b";
        local rows = {};
        for _, item in ipairs(UI.GetStoreSwitchSources(Entry(function(payload)
            payload.switches[odd] = { [CLASS] = { [0] = { ["$burst"] = Row(MODES.IGNORE) } } };
        end).id).items) do
            for _, row in ipairs(item.rows) do
                rows[#rows + 1] = row;
            end
        end
        DebindPrivate.db.global.switches[odd] = { [CLASS] = { [0] = { ["$burst"] = Row(MODES.IGNORE) } } };
        local getPayload, buildView = DebindStorage.GetEntryPayload, DebindStorage.BuildLiveView;
        DebindStorage.GetEntryPayload = function() error("an entry was read"); end;
        DebindStorage.BuildLiveView = function() error("the account was read"); end;
        local held = {};
        local ok, err = pcall(function()
            for _, row in ipairs(rows) do
                if (UI.HoldsStoreSwitchRow(row)) then
                    held[#held + 1] = row.ownerKey;
                end
            end
        end);
        DebindStorage.GetEntryPayload, DebindStorage.BuildLiveView = getPayload, buildView;
        check(ok, tostring(err));
        check(table.concat(held, " ") == "account " .. odd, "held of: " .. table.concat(held, " "));
        for _, id in ipairs({ "", "no|such#row", rows[1].id .. "x", (rows[1].id:gsub("^s7", "s07")) }) do
            check(not pcall(UI.HoldsStoreSwitchRow, { id = id, mode = MODES.IGNORE }), "an id that is none was taken: " .. id);
        end
    end);

    return T;
end
