-- **What the client layer hands the rest of the addon, on each client.** `Debind/Client/` is where
-- the two clients are asked for the same thing in different ways (`preparing-the-code-for-camelot.md`
-- §3), so every case here runs twice: once in the retail world and once in the camelot one, which
-- `run.lua` picks with the spec entry's `client`. A case states what both clients must end up with,
-- and the world decides what it takes to get there.

return function(DebindPrivate, DebindStorage, harness)
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local camelot = shim.world.client == "camelot";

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

    --- The class ids each world's client has, in its own order.
    local EXPECTED_CLASSES = camelot and { 1, 2, 3, 4, 5, 7, 8, 9, 11 } or { 1, 2, 8, 11 };

    local function Ids(list)
        local out = {};
        for i = 1, #list do
            out[i] = tostring(list[i]);
        end
        return table.concat(out, ",");
    end

    -- **The catalog is where a missing class shows**: the specialization menu, the class masks and
    -- "nothing is selected" all read it. On camelot `GetNumClasses()` is 9 and Druid is index 11,
    -- so a walk to the count stops before Druid.
    test("the class catalog holds every class the client has", function()
        local ids = {};
        for _, entry in ipairs(DebindPrivate.ClassSpecCatalog()) do
            ids[#ids + 1] = entry.id;
        end
        check(Ids(ids) == Ids(EXPECTED_CLASSES),
            "catalog " .. Ids(ids) .. ", client has " .. Ids(EXPECTED_CLASSES));
    end);

    -- **What a payload says it was made on** (`Constants.GAME_TYPE`), from the file this world
    -- loaded the way the TOC has the client load one.
    test("the game type is this client's, and a payload made here carries it", function()
        local expected = camelot and "camelot" or "standard";
        check(DebindPrivate.Constants.GAME_TYPE == expected,
            "GAME_TYPE " .. tostring(DebindPrivate.Constants.GAME_TYPE));
        _G.DebindVars = { dbver = DebindPrivate.Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } }, characters = {}, migrated = {} };
        DebindPrivate.InitDB();
        check(DebindStorage.BuildAccountPayload().gameType == expected, "payload");
    end);

    test("a class the client has is one a specialization condition can hold", function()
        check(DebindPrivate.ClassSpecMask(11) ~= 0, "Druid's mask is 0");
    end);

    -- **A flyout action can name a flyout this client does not have**: a string from retail carries
    -- its flyout ids across. Camelot raises for one where retail answers nothing, and the list, the
    -- icon and the button all ask.
    test("a flyout the client does not have answers nothing rather than raising", function()
        local ok, err = pcall(function()
            DebindPrivate.GetFlyoutNameAndIcon(229);
            DebindPrivate.GetFlyoutCastableSlots(229);
        end);
        check(ok, tostring(err));
    end);

    -- **A string lands where this client has a place for it** (2026-09-25, owner). A specialization
    -- layer of a class that has none here goes up to its class or character layer; a class nobody
    -- can play here has no place at all. Retail keeps every address it had.
    test("an arriving specialization layer goes up where the class has none", function()
        local Address = DebindStorage.ImportAddress;
        local scope, class, spec = Address("account", "MAGE", 2);
        check(scope == "class" and class == "MAGE" and spec == (camelot and 0 or 2),
            "class MAGE 2 -> " .. tostring(scope) .. "/" .. tostring(class) .. "/" .. tostring(spec));
        scope, class, spec = Address("1", DebindPrivate.Constants.PLAYER_CLASS, 3);
        check(scope == "character" and spec == (camelot and 0 or 3),
            "character 3 -> " .. tostring(scope) .. "/" .. tostring(spec));
    end);

    -- The rule the arriving strings go by above, held for what is loaded and walked too: camelot's
    -- character is in specialization 1 of 1, which once loaded and walked layers 3 and 8 that no tab
    -- could open.
    test("a class of one specialization loads no specialization layer, and walks none", function()
        _G.DebindVars = { dbver = DebindPrivate.Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = {} } } }, characters = {}, migrated = {} };
        DebindPrivate.InitDB();
        check((DebindPrivate.GetProfileLayer(3) == nil) == camelot and (DebindPrivate.GetProfileLayer(8) == nil) == camelot,
            "layer 3 loaded " .. tostring(DebindPrivate.GetProfileLayer(3) ~= nil)
            .. ", layer 8 loaded " .. tostring(DebindPrivate.GetProfileLayer(8) ~= nil));
        local walked = {};
        for _, layer in DebindPrivate.EnumerateProfileLayers() do
            walked[#walked + 1] = layer.layerID;
        end
        local expected = camelot and "7,2,1" or "8,7,3,2,1";
        check(Ids(walked) == expected, "walked " .. Ids(walked) .. ", expected " .. expected);
        local count, current = DebindPrivate.CharacterSpecLayers();
        check(count == (camelot and 0 or 4) and current == (not camelot and 1 or nil),
            "spec layers " .. tostring(count) .. ", in " .. tostring(current));
    end);

    test("a class this client cannot play has no place, and says so", function()
        local scope, reason = DebindStorage.ImportAddress("account", "DEATHKNIGHT", 0);
        check(scope == nil and reason == "UNKNOWN_CLASS",
            "DEATHKNIGHT -> " .. tostring(scope) .. ", " .. tostring(reason));
    end);

    -- **A class cell is only placed or not**, so a name this client lacks is not a broken string.
    test("a string holding a class this client does not have is not refused", function()
        local payload = {
            v = DebindStorage.PAYLOAD_VERSION, dbver = DebindPrivate.Constants.DB_VERSION,
            layers = { account = { DEATHKNIGHT = { [0] = {
                { type = DebindPrivate.Constants.SPELL, value = 1 } } } } },
        };
        check(not DebindStorage.PayloadIsImpossible(payload), "refused as impossible");
    end);

    -- **Each client reads its own spell data** (`SpecSpells.lua`). The shim's character is a druid,
    -- Balance on retail and the one specialization on camelot. A class-name fallback used to hand
    -- camelot retail's Revive, which that client does not have.
    --
    -- The second dispel is the first one again on retail. On camelot it is Abolish Poison over Cure
    -- Poison, and with neither known the row shows Cure Poison, the one learned first.
    test("a druid resolves its own client's spells", function()
        shim.world.specIndex = 1;
        local SpecSpells = DebindPrivate.SpecSpells;
        local C = DebindPrivate.Constants;
        local want = camelot and { dispel = 2782, dispel2 = 8946, raidbuff = 1126, rez = 437138 }
            or { dispel = 2782, dispel2 = 2782, raidbuff = 1126, rez = 50769 };
        check(SpecSpells.SpellForType(C.DISPEL) == want.dispel,
            "dispel " .. tostring(SpecSpells.SpellForType(C.DISPEL)));
        check(SpecSpells.SpellForType(C.DISPEL2) == want.dispel2,
            "dispel 2 " .. tostring(SpecSpells.SpellForType(C.DISPEL2)));
        check(SpecSpells.SpellForType(C.RAIDBUFF) == want.raidbuff,
            "raid buff " .. tostring(SpecSpells.SpellForType(C.RAIDBUFF)));
        check(SpecSpells.SpellForType(C.RESURRECT) == want.rez,
            "resurrect " .. tostring(SpecSpells.SpellForType(C.RESURRECT)));
        shim.world.specIndex = nil;
    end);

    -- **A character is named by its whole name.** Camelot's first names repeat on one realm and
    -- even on one account; the surname is what tells those characters apart.
    local function WholeName()
        if (camelot) then
            return "Tester" .. _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
                .. "Surname";
        end
        return "Tester";
    end

    test("a character's stored identity carries its whole name", function()
        local guid = UnitGUID("player");
        local C = DebindPrivate.Constants;
        _G.DebindVars = {
            dbver = C.DB_VERSION,
            layers = { [guid] = { [C.PLAYER_CLASS] = { [0] = {
                { type = C.SPELL, value = 1, key = "F1", seq = 1 } } } } },
            characters = {}, migrated = {}, legacyNeeded = false,
        };
        DebindPrivate.InitDB();
        check(frames.fireEvent("PLAYER_LOGIN") > 0, "nothing is listening for PLAYER_LOGIN");
        DebindPrivate.CleanUpDB();
        local entry = _G.DebindVars.characters[guid];
        check(entry and entry.name == WholeName(),
            "stored " .. tostring(entry and entry.name) .. ", expected " .. WholeName());
    end);

    -- **A spell's subtext rides into its cast name to tell same-named spells apart**, which retail
    -- needs for a specialization's own version of a shapeshift. On camelot the subtext is the rank
    -- ("Rank 1", measured on 69977), and a cast name carrying it keeps casting that rank after the
    -- next one is learned; the bare name casts the highest known.
    test("a cast name keeps the subtext only where it tells spells apart", function()
        local name = DebindPrivate.ComposeSpellCastName("Healing Touch", "Rank 1");
        local expected = camelot and "Healing Touch" or "Healing Touch(Rank 1)";
        check(name == expected, "cast name " .. tostring(name) .. ", expected " .. expected);
    end);

    -- **Each rank is its own book item and its own id.**
    local function TwoRanks()
        shim.world.spells[5185] = { name = "Healing Touch", subtext = "Rank 1" };
        shim.world.spells[5186] = { name = "Healing Touch", subtext = "Rank 2" };
        shim.world.spellbook[5185] = true;
        shim.world.spellbook[5186] = true;
        shim.world.lowRanks[5185] = true;
    end

    -- **A rank can also be pinned, per action** (2026-09-24, owner): classic players cast a lower
    -- rank on purpose. `value` says which spell and `pinnedSpell` which rank, an id or the cast
    -- text Clique held (`keeping-a-pinned-rank-apart-from-the-spell.md`).
    local ME = "Player-1-CLIENTRANK";

    local function Bind(actions)
        _G.UnitGUID = function() return ME; end
        _G.DebindVars = {
            dbver = DebindPrivate.Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = harness.Numbered(actions) } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
    end

    local function CastOn(key)
        local records = require("castmod").without(DebindPrivate.Constants, DebindPrivate.KeyMap[key]);
        return records and records[1] and records[1].castSpell;
    end

    -- The rank comes from the pin, not from `value`: the action stores the first rank and pins the
    -- second. A pin held as text is cast as that text, whoever's book it is.
    test("a pinned rank casts that rank, an unpinned action the highest", function()
        TwoRanks();
        local SPELL = DebindPrivate.Constants.SPELL;
        Bind({
            { type = SPELL, value = 5185, key = "F1", seq = 1, pinnedSpell = 5186 },
            { type = SPELL, value = 5185, key = "F2", seq = 1 },
            { type = SPELL, value = 5185, key = "F3", seq = 1, pinnedSpell = "Healing Touch(Rank 3)" },
        });
        check(CastOn("F1") == "Healing Touch(Rank 2)", "pinned casts " .. tostring(CastOn("F1")));
        local highest = camelot and "Healing Touch" or "Healing Touch(Rank 1)";
        check(CastOn("F2") == highest, "unpinned casts " .. tostring(CastOn("F2")));
        check(CastOn("F3") == "Healing Touch(Rank 3)", "pinned by text casts " .. tostring(CastOn("F3")));
    end);

    -- **The name a row and a tooltip show is the name the button casts by**, so a held rank is on
    -- screen without a line of its own.
    test("a pinned rank shows in the action's name", function()
        TwoRanks();
        local SPELL = DebindPrivate.Constants.SPELL;
        local function Shown(action)
            return tostring(select(3, DebindPrivate.NameAndIconForAction(action)));
        end
        local shown = Shown({ type = SPELL, value = 5185, pinnedSpell = 5186 });
        local text = Shown({ type = SPELL, value = 5185, pinnedSpell = "Healing Touch(Rank 3)" });
        local plain = Shown({ type = SPELL, value = 5185 });
        check(shown:find("Healing Touch(Rank 2)", 1, true), "pinned shows " .. shown);
        check(text:find("Healing Touch(Rank 3)", 1, true), "pinned by text shows " .. text);
        check(not plain:find("Rank", 1, true), "unpinned shows " .. plain);
    end);

    -- The ranks the rank menu offers: every book item under the spell's name, in book order.
    test("a spell's ranks are the book's items under its name", function()
        TwoRanks();
        shim.world.spells[774] = { name = "Rejuvenation", subtext = "Rank 1" };
        shim.world.spellbook[774] = true;
        local ranks = DebindPrivate.Client.SpellRanks(5186);
        local got = {};
        for i = 1, #ranks do
            got[i] = ranks[i].id .. "=" .. tostring(ranks[i].subtext);
        end
        local expected = camelot and "5185=Rank 1,5186=Rank 2" or "";
        check(table.concat(got, ",") == expected, "ranks " .. table.concat(got, ","));
    end);

    -- **A skill line the client has a number for may still have no description.** The book is
    -- walked by number, and one the client cannot describe has to be passed over like the one in
    -- `Spells.lua`'s walk, not raise inside the menu that asked.
    test("a skill line the client cannot describe is passed over, and the ranks still come", function()
        TwoRanks();
        local count, info = C_SpellBook.GetNumSpellBookSkillLines, C_SpellBook.GetSpellBookSkillLineInfo;
        local real = count();
        C_SpellBook.GetNumSpellBookSkillLines = function() return real + 1; end;
        C_SpellBook.GetSpellBookSkillLineInfo = function(index)
            if (index > real) then return nil; end
            return info(index);
        end;
        local ok, ranks = pcall(DebindPrivate.Client.SpellRanks, 5186);
        C_SpellBook.GetNumSpellBookSkillLines, C_SpellBook.GetSpellBookSkillLineInfo = count, info;
        check(ok, "it raised: " .. tostring(ranks));
        check(#ranks == (camelot and 2 or 0), "ranks: " .. #ranks);
    end);

    return T;
end
