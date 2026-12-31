-- What a layer is called by where it is stored (`DebindUI/Frames/LayerNames.lua`, `CellLabel`, `SourceLabel`): the Storage
-- panel's headers and the Switches panel's rows name cells of other classes and other characters, which
-- `LayerLabel` (this character's tabs) cannot.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local LayerNames = DebindUI.LayerNames;
    local L = DebindPrivate.L;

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
            error(msg or "check failed", 2);
        end
    end

    --- The words of a label with the colour codes taken off.
    local function Plain(text)
        return (text:gsub("|c%w%w%w%w%w%w%w%w", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""));
    end

    local function Slash(first, second)
        return format(L["ORDER_LAYER_LABEL"], first, second);
    end

    test("the account's General is named General, in the account's colour", function()
        local label = LayerNames.CellLabel("general", nil, 0);
        check(Plain(label) == L["GENERAL"], "label " .. label);
        check(label == DebindUI.ActionText.ACCOUNT_COLOR:WrapTextInColorCode(L["GENERAL"]), "not the account colour: " .. label);
    end);

    test("a class's account cell is the class, and under it the specialization", function()
        check(Plain(LayerNames.CellLabel("class", "MAGE", 0)) == "Mage", LayerNames.CellLabel("class", "MAGE", 0));
        check(Plain(LayerNames.CellLabel("class", "MAGE", 2)) == Slash("Mage", "Fire"), LayerNames.CellLabel("class", "MAGE", 2));
        check(LayerNames.CellLabel("class", "MAGE", 2):find(DebindUI.ActionText.ClassColor("MAGE"):WrapTextInColorCode("Fire"), 1, true),
            "the specialization is not in the class's colour");
    end);

    test("a character's cell is the character, and under it the specialization", function()
        check(Plain(LayerNames.CellLabel("character", "MAGE", 0, "Zulu")) == "Zulu", LayerNames.CellLabel("character", "MAGE", 0, "Zulu"));
        check(Plain(LayerNames.CellLabel("character", "DRUID", 1, "Mate")) == Slash("Mate", "Balance"),
            LayerNames.CellLabel("character", "DRUID", 1, "Mate"));
    end);

    test("a specialization number the class has no name for has no label", function()
        check(LayerNames.CellLabel("class", "MAGE", 4) == nil, "a fourth mage specialization has a name");
        check(LayerNames.CellLabel("character", "MAGE", 9, "Zulu") == nil, "specialization 9 has a name");
    end);

    test("a character is named with its realm only where that is not this one, and by its key where nobody named it", function()
        local Name = LayerNames.CharacterName;
        check(Name("Mate", "TestRealm", "k") == "Mate" and Name("Mate", nil, "k") == "Mate" and Name("Mate", "", "k") == "Mate",
            "a name on this realm");
        check(Name("Mate", "Elsewhere", "k") == "Mate-Elsewhere", "a name on another: " .. Name("Mate", "Elsewhere", "k"));
        check(Name(nil, "Elsewhere", "Player-1-ABC") == format(L["STORAGE_ADD_CHARACTER_UNNAMED"], "Player-1-ABC"), "no name");
    end);

    test("a header is named by its layer, and one with no layer by the words for that under its character's name", function()
        local function Bucket(changes)
            local bucket = { id = "x", kind = "layer", scope = "class", class = "MAGE", spec = 2, ownerKind = "account", count = 1 };
            for k, v in pairs(changes) do
                bucket[k] = v;
            end
            return bucket;
        end
        check(LayerNames.BucketLabel(Bucket({})) == LayerNames.CellLabel("class", "MAGE", 2), "the account's mage layer");
        local mate = Bucket({ scope = "character", spec = 1, ownerKind = "other", ownerName = "Mate", ownerRealm = "Elsewhere", ownerKey = "k" });
        check(Plain(LayerNames.BucketLabel(mate)) == Slash("Mate-Elsewhere", "Arcane"), "a character's layer: " .. Plain(LayerNames.BucketLabel(mate)));
        check(LayerNames.BucketLabel(Bucket({ kind = "nowhere", ownerKind = "other", ownerName = "Mate", ownerKey = "k" }))
            == Slash("Mate", L["STORAGE_PREVIEW_ELSEWHERE"]), "nowhere, a character's");
        check(LayerNames.BucketLabel(Bucket({ kind = "nowhere", ownerKind = "other", ownerKey = "Player-1-ABC" }))
            == Slash(format(L["STORAGE_ADD_CHARACTER_UNNAMED"], "Player-1-ABC"), L["STORAGE_PREVIEW_ELSEWHERE"]), "nowhere, nobody named");
    end);

    -- The shim plays four classes and none of retail's later ones: a death knight is a class nobody plays here on
    -- either client, as it is on camelot.
    local GREY = GRAY_FONT_COLOR;

    test("a class is named by the client, else by retail's name in our locale, else by the words for that and never by its key", function()
        check(DebindUI.ClassName("MAGE") == "Mage", "a class the client has: " .. tostring(DebindUI.ClassName("MAGE")));
        check(DebindUI.ClassName("DEATHKNIGHT") == "Death Knight", "retail's: " .. tostring(DebindUI.ClassName("DEATHKNIGHT")));
        check(DebindUI.ClassName("EVOKER") == "Evoker", "retail's: " .. tostring(DebindUI.ClassName("EVOKER")));
        local unknown = L["STORAGE_PREVIEW_UNKNOWN_CLASS"];
        check(DebindUI.ClassName("NOSUCHCLASS") == unknown, "a key nobody has: " .. tostring(DebindUI.ClassName("NOSUCHCLASS")));
        check(DebindUI.ClassName("|cffff0000NOSUCH") == unknown and DebindUI.ClassName(5) == unknown and DebindUI.ClassName(nil) == unknown,
            "a hand-made key");
    end);

    test("a class nobody plays here is grey, and one somebody plays is its own colour", function()
        local Color = DebindUI.ActionText.ClassColor;
        check(Color("DEATHKNIGHT") == GREY and Color("NOSUCHCLASS") == GREY and Color(5) == GREY, "not grey");
        check(Color("MAGE") == GetClassColorObj("MAGE"), "the mage's colour");
    end);

    test("a class nobody plays here is named in grey, and a specialization of it has no label", function()
        check(LayerNames.CellLabel("class", "DEATHKNIGHT", 0) == GREY:WrapTextInColorCode("Death Knight"),
            "label " .. LayerNames.CellLabel("class", "DEATHKNIGHT", 0));
        check(LayerNames.CellLabel("class", "NOSUCHCLASS", 0) == GREY:WrapTextInColorCode(L["STORAGE_PREVIEW_UNKNOWN_CLASS"]),
            "label " .. LayerNames.CellLabel("class", "NOSUCHCLASS", 0));
        check(LayerNames.CellLabel("class", "DEATHKNIGHT", 1) == nil, "a specialization of a class nobody has");
    end);

    test("a header of a class nobody plays here is named by that class, in grey, under its character's name", function()
        local death = GREY:WrapTextInColorCode("Death Knight");
        local account = { id = "x", kind = "unknown", class = "DEATHKNIGHT", ownerKind = "account", count = 1 };
        check(LayerNames.BucketLabel(account) == death, "the account's: " .. LayerNames.BucketLabel(account));
        local mate = { id = "y", kind = "unknown", class = "DEATHKNIGHT", ownerKind = "other", ownerName = "Mate", ownerKey = "k", count = 1 };
        check(LayerNames.BucketLabel(mate) == Slash("Mate", death), "a character's: " .. LayerNames.BucketLabel(mate));
        -- A class key that is no string reaches the header as no class (`RecordClass`).
        local none = { id = "z", kind = "unknown", ownerKind = "account", count = 1 };
        check(LayerNames.BucketLabel(none) == GREY:WrapTextInColorCode(L["STORAGE_PREVIEW_UNKNOWN_CLASS"]), "no class: " .. LayerNames.BucketLabel(none));
    end);

    --- A row of the Storage panel's Switches tab as the model hands it: the account's mage cell at specialization 2,
    --- with `changes` laid over it.
    local function SourceRow(changes)
        local row = { scope = "class", class = "MAGE", spec = 2, ownerKey = "account" };
        for k, v in pairs(changes) do
            row[k] = v;
        end
        return row;
    end

    test("a switch row is named by the cell it came from, and a specialization with no name by its number", function()
        local Label = LayerNames.SourceLabel;
        check(Label(SourceRow({})) == LayerNames.CellLabel("class", "MAGE", 2), "the account's mage cell: " .. Label(SourceRow({})));
        check(Label(SourceRow({ scope = "general", class = nil, spec = 0 })) == LayerNames.CellLabel("general", nil, 0), "General");
        local mate = SourceRow({ scope = "character", class = "DRUID", spec = 1, ownerName = "Mate",
            ownerRealm = "Elsewhere", ownerKey = "k" });
        check(Plain(Label(mate)) == Slash("Mate", "Balance"), "a character's cell: " .. Plain(Label(mate)));
        check(Plain(Label(mate, true)) == Slash("Mate-Elsewhere", "Balance"), "with the realm: " .. Plain(Label(mate, true)));
        local nobody = SourceRow({ scope = "character", class = "DRUID", spec = 1, ownerRealm = "Elsewhere", ownerKey = "Player-1-ABC" });
        local unnamed = Slash(format(L["STORAGE_ADD_CHARACTER_UNNAMED"], "Player-1-ABC"), "Balance");
        check(Plain(Label(nobody)) == unnamed and Plain(Label(nobody, true)) == unnamed, "nobody named: " .. Plain(Label(nobody)));
        -- The shim's mage has three specializations.
        local number = SPECIALIZATION .. " 4";
        local fourth = Label(SourceRow({ spec = 4 }));
        check(Plain(fourth) == Slash("Mage", number), "the account's fourth mage specialization: " .. Plain(fourth));
        check(fourth:find(DebindUI.ActionText.ClassColor("MAGE"):WrapTextInColorCode(number), 1, true), "the number is not in the class's colour");
        local mateFourth = Label(SourceRow({ scope = "character", spec = 4, ownerName = "Mate", ownerKey = "k" }));
        check(Plain(mateFourth) == Slash("Mate", number), "a character's fourth mage specialization: " .. Plain(mateFourth));
    end);

    test("a switch row of a class nobody plays here is named by retail's name, in grey, and a specialization by its number", function()
        local Label = LayerNames.SourceLabel;
        local death, number = GREY:WrapTextInColorCode("Death Knight"), GREY:WrapTextInColorCode(SPECIALIZATION .. " 2");
        check(Label(SourceRow({ class = "DEATHKNIGHT", spec = 0 })) == death, "the account's cell: " .. Label(SourceRow({ class = "DEATHKNIGHT", spec = 0 })));
        check(Label(SourceRow({ class = "DEATHKNIGHT", spec = 2 })) == Slash(death, number), "the account's specialization");
        check(Label(SourceRow({ scope = "character", class = "DEATHKNIGHT", spec = 0, ownerName = "Mate", ownerKey = "k" }))
            == GREY:WrapTextInColorCode("Mate"), "a character's cell");
    end);

    -- The key is somebody else's text, which drawn would be markup.
    test("a switch row of a class nobody has a name for is named by the words for that, and never by its key", function()
        local Label = LayerNames.SourceLabel;
        local unknown = GREY:WrapTextInColorCode(L["STORAGE_PREVIEW_UNKNOWN_CLASS"]);
        local key = "|cffff0000NOSUCH";
        check(Label(SourceRow({ class = key, spec = 0 })) == unknown, "the account's cell");
        check(Label(SourceRow({ class = key, spec = 2 })) == Slash(unknown, GREY:WrapTextInColorCode(SPECIALIZATION .. " 2")),
            "the account's specialization");
    end);

    return T;
end
