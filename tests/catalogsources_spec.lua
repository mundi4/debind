-- What the catalog's sources build from the client (`DebindUI/Catalog/*.lua`): which group a row is in, what
-- is left out, what is greyed or marked, and the order. Only where our own rule decides the outcome; the
-- stand-ins answer what the client's own code says they do and nothing is asserted about them. The retail
-- world; the camelot spellbook is `catalogunlearned_spec`.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Sources = DebindUI.CatalogSources;
    local shim = require("wow_shim");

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

    --- `fn` with the globals `swaps` names replaced, and put back however it ends.
    local function With(swaps, fn)
        local before = {};
        for name, value in pairs(swaps) do
            -- rawget: reading a name nothing defines is what the shim counts as a spec reading an absent global.
            before[name] = rawget(_G, name);
            _G[name] = value;
        end
        local ok, err = pcall(fn);
        for name in pairs(swaps) do
            _G[name] = before[name];
        end
        if (not ok) then
            error(err, 0);
        end
    end

    --- The rows of a tab: `group:name` for each, in order.
    local function Rows(key)
        local out = {};
        for i, entry in ipairs(Sources.Build(key)) do
            out[i] = tostring(entry.group) .. ":" .. entry.name;
        end
        return table.concat(out, " | ");
    end

    local function ByName(key, name)
        for _, entry in ipairs(Sources.Build(key)) do
            if (entry.name == name) then
                return entry;
            end
        end
    end

    local function GroupsOf(key)
        local groups, last = {}, nil;
        for _, entry in ipairs(Sources.Build(key)) do
            if (entry.group ~= last) then
                groups[#groups + 1] = tostring(entry.group);
                last = entry.group;
            end
        end
        return table.concat(groups, ",");
    end

    ---------------------------------------------------------------------------
    -- Entries
    ---------------------------------------------------------------------------

    test("AddEntry refuses an entry with no group: every row stands under a heading", function()
        local entries = {};
        local ok, err = pcall(Sources.AddEntry, entries, {}, { type = Constants.SPELL, value = 1, name = "Heal", icon = 1 });
        check(not ok and tostring(err):find("group", 1, true), "an entry with no group was taken: " .. tostring(err));
        check(#entries == 0, "it was listed all the same");
        Sources.AddEntry(entries, {}, { type = Constants.SPELL, value = 1, name = "Heal", icon = 1, group = "G" });
        check(#entries == 1, "an entry with a group was refused");
    end);

    ---------------------------------------------------------------------------
    -- Collections
    ---------------------------------------------------------------------------

    test("mounts and toys: favourites first under a heading of their own, then by name; what is not collected or is hidden is left out", function()
        local world = shim.world;
        world.mounts[1] = { name = "Zebra", spellID = 11, icon = 1 };
        world.mounts[2] = { name = "Ape", spellID = 12, icon = 2 };
        world.mounts[3] = { name = "Moth", spellID = 13, icon = 3, favorite = true };
        world.mounts[4] = { name = "Unowned", spellID = 14, icon = 4, collected = false };
        world.mounts[5] = { name = "Hidden", spellID = 15, icon = 5, hidden = true };
        world.toys[1] = { itemID = 100, name = "Yoyo", icon = 6 };
        world.toys[2] = { itemID = 101, name = "Ball", icon = 7, favorite = true };
        world.toys[3] = { itemID = 102, name = "Lost", icon = 8, owned = false };
        local want = table.concat({
            L["SPELL_PICKER_GROUP_FAVORITE_MOUNTS"] .. ":Moth", L["SPELL_PICKER_GROUP_MOUNTS"] .. ":Ape",
            L["SPELL_PICKER_GROUP_MOUNTS"] .. ":Zebra", L["SPELL_PICKER_GROUP_FAVORITE_TOYS"] .. ":Ball",
            L["SPELL_PICKER_GROUP_TOYS"] .. ":Yoyo" }, " | ");
        check(Rows("collectible") == want, Rows("collectible"));
        local moth, ball = ByName("collectible", "Moth"), ByName("collectible", "Ball");
        check(moth.type == Constants.MOUNT and moth.value == 3 and moth.spellID == 13 and moth.isFavorite == true, "the mount");
        check(ball.type == Constants.ITEM and ball.value == 101 and ball.isFavorite == true, "the toy");
        check(ByName("collectible", "Ape").isFavorite == false, "a mount not marked is false, so that the favourites filter turns it away");
    end);

    ---------------------------------------------------------------------------
    -- Macros
    ---------------------------------------------------------------------------

    test("macros: the account's, then the character's under its name; the same name in both is offered twice; none, no tab", function()
        local world = shim.world;
        check(not Sources.IsAvailable("macro"), "a tab with no macros");
        world.macros.Heal = { icon = 1, body = "/cast Heal" };
        world.macros.Mine = { icon = 2, body = "/cast Mine", character = true };
        world.macros.Heal2 = { name = "Heal2", icon = 3, body = "/x" };
        check(Sources.IsAvailable("macro"), "no tab with macros");
        local want = L["SPELL_PICKER_GROUP_ACCOUNT_MACROS"] .. ":Heal | " .. L["SPELL_PICKER_GROUP_ACCOUNT_MACROS"] .. ":Heal2 | "
            .. format(L["SPELL_PICKER_GROUP_CHARACTER_MACROS"], UnitName("player")) .. ":Mine";
        check(Rows("macro") == want, Rows("macro"));
        local heal = ByName("macro", "Heal");
        check(heal.type == Constants.MACRO and heal.value == "Heal" and heal.tooltipText == "/cast Heal", "stored by name, tooltip the body");
    end);

    ---------------------------------------------------------------------------
    -- Items
    ---------------------------------------------------------------------------

    test("items: the equipment slots, empty ones too, then what the bags hold that is used, once and by name", function()
        local world = shim.world;
        world.spells[900] = { name = "Heal", iconID = 1 };
        world.spells[901] = { name = "Aura", iconID = 2, passive = true };
        world.items[1] = { name = "Potion", icon = 11, spell = 900 };
        world.items[2] = { name = "Ring", icon = 12, spell = 901 };
        world.items[3] = { name = "Rock", icon = 13 };
        world.items[4] = { name = "Bandage", icon = 14, spell = 900 };
        world.bags[0] = { 1, 2, 3, false };
        world.bags[1] = { 1, 4 };
        local entries = Sources.Build("item");
        local slots, bag = {}, {};
        for _, entry in ipairs(entries) do
            (entry.type == Constants.USESLOT and slots or bag)[#(entry.type == Constants.USESLOT and slots or bag) + 1] = entry;
        end
        check(#slots == 19 and slots[1].group == L["SPELL_PICKER_GROUP_EQUIPPED"], "the slots: " .. #slots);
        check(entries[19].type == Constants.USESLOT and entries[20].type == Constants.ITEM, "the slots come first");
        check(#bag == 2 and bag[1].name == "Bandage" and bag[2].name == "Potion", "the bags: " .. #bag);
        check(bag[1].group == L["SPELL_PICKER_GROUP_INVENTORY"] and bag[1].value == 4, "group and value");
    end);

    ---------------------------------------------------------------------------
    -- Commands and the Special tab
    ---------------------------------------------------------------------------

    -- The tab says who handles the press (owner, 2026-10-10): WoW's commands on one, what Debind does with
    -- the press on the other, a bar button's key on both.
    test("WoW commands are on the WoW Bindings tab and Debind's own actions on Special", function()
        shim.world.bindings = {
            { action = "ACTIONBUTTON1", keys = {} },
            { action = "TOGGLEWORLDMAP", keys = {} },
            { action = "JUMP", keys = {} },
        };
        With({ BINDING_NAME_ACTIONBUTTON1 = "Action Button 1", BINDING_NAME_TOGGLEWORLDMAP = "Open World Map",
            BINDING_NAME_JUMP = "Jump" }, function()
            local offered = {};
            for _, key in ipairs({ "command", "special" }) do
                for _, entry in ipairs(Sources.Build(key)) do
                    offered[entry.type .. ":" .. tostring(entry.value)] = key;
                end
            end
            local want = {
                ["command:ACTIONBUTTON1"] = "command", ["command:TOGGLEWORLDMAP"] = "command", ["command:JUMP"] = "command",
                ["actionbutton:ACTIONBUTTON1"] = "special", ["giveback:nil"] = "special", ["block:nil"] = "special",
                ["worldmarker:" .. tostring(WORLD_RAID_MARKER_ORDER[1])] = "special",
            };
            for key, tab in pairs(want) do
                check(offered[key] == tab, key .. " came from " .. tostring(offered[key]));
            end
            check(offered["actionbutton:JUMP"] == nil, "a command that presses no bar button came as one");
        end);
        shim.world.bindings = {};
    end);

    test("a command the client names nothing for is left out, and the headings come in the preferred order, the rest after", function()
        shim.world.bindings = {
            { action = "ZZZUNKNOWNCOMMAND", keys = {} },
            { action = "HEADER_X", keys = {} },
            { action = "CUSTOM", keys = {}, category = "BINDING_HEADER_NOSUCH" },
            { action = "JUMP", keys = {}, category = "BINDING_HEADER_MOVEMENT" },
            { action = "TOGGLEWORLDMAP", keys = {}, category = "BINDING_HEADER_INTERFACE" },
        };
        With({ BINDING_NAME_CUSTOM = "Custom", BINDING_NAME_JUMP = "Jump", BINDING_NAME_TOGGLEWORLDMAP = "Open World Map",
            BINDING_NAME_HEADER_X = "x" }, function()
            check(not ByName("command", "ZZZUNKNOWNCOMMAND"), "a command with no name stood");
            local groups = GroupsOf("command");
            check(groups == "Movement Keys,Interface Panel,BINDING_HEADER_NOSUCH", groups);
        end);
        shim.world.bindings = {};
    end);

    -- A heading's page rides on its group's entries (Model/Catalog.lua, Grouped takes the first entry's), and the
    -- list that group is built from has been searched and filtered: the entry that names it may be the one a
    -- filter hides. So every entry of a group names the page or none does, whatever the filter leaves.
    test("the entries of a group all lead to the same help page, or none does", function()
        local named = 0;
        for _, def in ipairs(Sources.tabs) do
            local pages = {};
            for _, entry in ipairs(Sources.Build(def.key)) do
                local seen = pages[entry.group];
                if (seen == nil) then
                    pages[entry.group] = { page = entry.helpPage };
                    named = named + (entry.helpPage and 1 or 0);
                else
                    check(seen.page == entry.helpPage, format("%s / %s: %s names %s and another entry of it %s",
                        def.key, tostring(entry.group), tostring(entry.name), tostring(entry.helpPage), tostring(seen.page)));
                end
            end
        end
        check(named > 0, "no group of any tab leads to a page, so nothing was checked");
    end);

    test("Special: a unit row exists only where the type can take the unit, and the setting of a switch is one row with no switch", function()
        local entries = Sources.Build("special");
        local function UnitRows(actionType)
            local units = {};
            for _, entry in ipairs(entries) do
                if (entry.type == actionType) then
                    units[#units + 1] = entry.props and entry.props.unit;
                end
            end
            return "," .. table.concat(units, ",") .. ",";
        end
        check(UnitRows(Constants.TARGET):find(",focus,", 1, true) and not UnitRows(Constants.TARGET):find(",target,", 1, true),
            "target: " .. UnitRows(Constants.TARGET));
        check(UnitRows(Constants.FOCUS):find(",target,", 1, true) and not UnitRows(Constants.FOCUS):find(",focus,", 1, true),
            "focus: " .. UnitRows(Constants.FOCUS));
        check(not UnitRows(Constants.TOGGLEMENU):find(",mouseover,", 1, true), "toggle menu: " .. UnitRows(Constants.TOGGLEMENU));
        for _, entry in ipairs(entries) do
            if (entry.type == Constants.TARGET) then
                check(entry.name ~= nil and entry.tooltipTitle:find(entry.name, 1, true), "a unit row's tooltip title names the unit");
            end
        end
        local switches = 0;
        for _, entry in ipairs(entries) do
            if (entry.type == Constants.SETSWITCH_TOGGLE) then
                switches = switches + 1;
                check(entry.value == nil, "the switch row names a switch");
            end
        end
        check(switches == 1, "switch rows: " .. switches);
    end);

    ---------------------------------------------------------------------------
    -- The spellbook, retail
    ---------------------------------------------------------------------------

    --- A book to read, stood in front of the world's own. `lines` is a list of
    --- `{ name, offSpecID, items = { { spellID, actionID, name, iconID, subName, itemType, isPassive, level } } }`
    --- and `pet` a list of items. Slots run across the lines in order, as the client numbers them.
    local function Book(lines, pet)
        local slots, offset = {}, 0;
        local infos = {};
        for i, line in ipairs(lines) do
            infos[i] = { name = line.name, offSpecID = line.offSpecID, itemIndexOffset = offset, numSpellBookItems = #line.items };
            for j, item in ipairs(line.items) do
                slots[offset + j] = item;
            end
            offset = offset + #line.items;
        end
        local function ItemOf(slot, bank)
            if (bank == Enum.SpellBookSpellBank.Pet) then
                return (pet or {})[slot];
            end
            return slots[slot];
        end
        return {
            GetNumSpellBookSkillLines = function() return #lines; end,
            GetSpellBookSkillLineInfo = function(index) return infos[index]; end,
            HasPetSpells = function() return pet and #pet or nil; end,
            GetSpellBookItemInfo = function(slot, bank)
                local item = ItemOf(slot, bank);
                if (not item) then return nil; end
                return { name = item.name, iconID = item.iconID or 1, subName = item.subName, spellID = item.spellID,
                    actionID = item.actionID or item.spellID, itemType = item.itemType or Enum.SpellBookItemType.Spell,
                    isPassive = item.isPassive };
            end,
            GetSpellBookItemLevelLearned = function(slot, bank)
                local item = ItemOf(slot, bank);
                return item and item.level;
            end,
        };
    end

    --- `fn` with the world's spellbook replaced by `book`, the character level 10, and everything put back.
    local function WithBook(book, fn)
        local before = {};
        for name, value in pairs(book) do
            before[name] = _G.C_SpellBook[name];
            _G.C_SpellBook[name] = value;
        end
        local level = _G.UnitLevel;
        _G.UnitLevel = function() return 10; end
        local ok, err = pcall(fn);
        _G.UnitLevel = level;
        for name, value in pairs(before) do
            _G.C_SpellBook[name] = value;
        end
        if (not ok) then
            error(err, 0);
        end
    end

    local function Spell(id, name, extra)
        local spell = extra or {};
        spell.name, spell.iconID = name, spell.iconID or 1;
        shim.world.spells[id] = spell;
        return { spellID = id, name = name };
    end

    test("the spell groups: the class, the specialization in play, the others labelled inactive, then General, Pet, Professions and the rest", function()
        local hearth = Spell(8690, "Hearthstone");
        local fireball = Spell(133, "Fireball");
        local blast = Spell(30451, "Arcane Blast");
        local scorch = Spell(2948, "Scorch");
        local growl = Spell(2649, "Growl");
        local fishing = Spell(7620, "Fishing", { subtext = "Apprentice" });
        local book = Book({
            { name = "General", items = { hearth } },
            { name = "Mage", items = { fireball } },
            { name = "Arcane", items = { blast } },
            { name = "Fire", offSpecID = 63, items = { scorch } },
        }, { growl });
        -- The professions' spells sit past every line, at the offset GetProfessionInfo gives.
        local base = book.GetSpellBookItemInfo;
        book.GetSpellBookItemInfo = function(slot, bank)
            if (bank == Enum.SpellBookSpellBank.Player and slot == 5) then
                return { name = "Fishing", iconID = 1, subName = "Apprentice", spellID = 7620, actionID = 7620,
                    itemType = Enum.SpellBookItemType.Spell };
            end
            return base(slot, bank);
        end;
        With({
            GetProfessions = function() return 1; end,
            GetProfessionInfo = function() return "Fishing", 1, 1, 75, 1, 4, 0; end,
        }, function()
        WithBook(book, function()
            check(GroupsOf("spell") == "Mage,Arcane,Fire (Inactive),General," .. L["PET"] .. "," .. TRADE_SKILLS .. ","
                .. L["SPELL_PICKER_GROUP_OTHERS"] .. "," .. L["SPELL_PICKER_GROUP_USER"], GroupsOf("spell"));
            check(ByName("spell", "Scorch").isOffSpec == true and ByName("spell", "Fireball").isOffSpec == nil, "off-spec mark");
            check(ByName("spell", "Fishing").subName == nil, "a profession spell's rank is no subtitle");
        end);
        end);
    end);

    test("Spells You Added: the ids typed, by name and then id and as typed, last in the tab, with the add row after them", function()
        local vars = DebindUI.GetUIVars();
        local before = vars.userSpells;
        local fireball = Spell(133, "Fireball");
        Spell(900, "Zap");
        Spell(901, "Alpha");
        Spell(903, "Alpha");
        local group = L["SPELL_PICKER_GROUP_USER"];
        local function RowsOfGroup()
            local rows = {};
            for _, entry in ipairs(Sources.Build("spell")) do
                if (entry.group == group) then
                    rows[#rows + 1] = entry;
                end
            end
            return rows;
        end
        local ok, err = pcall(function()
            -- 99999 names no spell: the client has none to show for it.
            vars.userSpells = { [900] = true, [901] = true, [99999] = true, [903] = true, [133] = true };
            WithBook(Book({ { name = "Mage", items = { fireball } } }), function()
                local rows, names = RowsOfGroup(), {};
                for i, entry in ipairs(rows) do
                    names[i] = entry.isAddRow and "+" or (entry.name .. entry.value);
                end
                check(table.concat(names, ",") == "Alpha901,Alpha903,Fireball133,Zap900,+", table.concat(names, ","));
                check(rows[1].type == Constants.SPELL and rows[1].userSpellID == 901 and rows[1].subName == nil, "the first row");
                check(rows[5].name == L["SPELL_PICKER_ADD_SPELL_BY_ID"] and rows[5].type == nil, "the add row");
                local groups = GroupsOf("spell");
                check(groups:sub(-#group) == group, "not the last group: " .. groups);
                local fireballs = 0;
                for _, entry in ipairs(Sources.Build("spell")) do
                    if (entry.name == "Fireball") then
                        fireballs = fireballs + 1;
                    end
                end
                check(fireballs == 2, "a spell in the book is also where the reader looks for what they added: " .. fireballs);

                vars.userSpells = nil;
                rows = RowsOfGroup();
                check(#rows == 1 and rows[1].isAddRow == true, "with none added the group is the add row alone");
            end);
        end);
        vars.userSpells = before;
        check(ok, tostring(err));
    end);

    test("a passive is left out, a pet's included, and a spell on two lines is offered once", function()
        local fireball = Spell(133, "Fireball");
        local aura = Spell(5000, "Aura", { passive = true });
        local petPassive = Spell(5001, "Pet Aura", { passive = true });
        local both = Spell(7, "Both");
        local book = Book({
            { name = "Mage", items = { fireball, { spellID = 5000, name = "Aura", isPassive = true }, both } },
            { name = "Fire", items = { both, { spellID = 5000, name = "Aura" } } },
        }, { { spellID = 5001, name = "Pet Aura", itemType = Enum.SpellBookItemType.PetAction } });
        WithBook(book, function()
            check(not ByName("spell", "Aura"), "a passive stood");
            check(not ByName("spell", "Pet Aura"), "a pet's passive stood: the field is false for a pet item, the spell asked directly");
            local count = 0;
            for _, entry in ipairs(Sources.Build("spell")) do
                count = count + (entry.name == "Both" and 1 or 0);
            end
            check(count == 1, "Both stood " .. count .. " times");
        end);
        check(aura and petPassive, "the world");
    end);

    test("a spell not learned yet is marked and says the level it comes at; another specialization's says nothing of the kind", function()
        local future = Spell(4000, "Pyroblast");
        local futureOff = Spell(4001, "Meteor");
        local book = Book({
            { name = "Mage", items = { { spellID = 4000, name = "Pyroblast", itemType = Enum.SpellBookItemType.FutureSpell, level = 40 } } },
            { name = "Fire", offSpecID = 63, items = { { spellID = 4001, name = "Meteor", itemType = Enum.SpellBookItemType.FutureSpell, level = 60 } } },
        });
        WithBook(book, function()
            local pyroblast, meteor = ByName("spell", "Pyroblast"), ByName("spell", "Meteor");
            check(pyroblast.isUnlearned and pyroblast.subName == format(SPELLBOOK_AVAILABLE_AT, 40), "Pyroblast: " .. tostring(pyroblast.subName));
            check(meteor.isUnlearned and meteor.isOffSpec and meteor.subName == nil, "Meteor: " .. tostring(meteor.subName));
        end);
        check(future and futureOff, "the world");
    end);

    test("a flyout is a row of its own and then the spells inside it; one not learned, or with nothing to open onto, is not offered", function()
        shim.world.flyouts[66] = { name = "Call Pet", icon = 5, slots = { 883, 83242 } };
        shim.world.flyouts[67] = { name = "Unlearned", slots = { 884 }, known = false };
        shim.world.flyouts[68] = { name = "Empty", slots = { 83242 } };
        shim.world.callPetSlots[83242] = { index = 1, petName = "" };
        Spell(883, "Call Pet 1");
        Spell(83242, "Call Pet 2");
        local book = Book({
            { name = "Hunter", items = {
                { actionID = 66, name = "Call Pet", itemType = Enum.SpellBookItemType.Flyout },
                { actionID = 67, name = "Unlearned", itemType = Enum.SpellBookItemType.Flyout },
                { actionID = 68, name = "Empty", itemType = Enum.SpellBookItemType.Flyout },
            } },
        });
        WithBook(book, function()
            check(Rows("spell"):find("Hunter:Call Pet | Hunter:Call Pet 1", 1, true) and not ByName("spell", "Call Pet 2"),
                "rows: " .. Rows("spell"));
            check(not ByName("spell", "Unlearned") and not ByName("spell", "Empty"),
                "a flyout that opens onto nothing stood: " .. Rows("spell"));
            local flyout = ByName("spell", "Call Pet");
            check(flyout.type == Constants.FLYOUT and flyout.value == 66 and flyout.spellBookSlot == 1, "the flyout entry");
        end);
        shim.world.flyouts[66], shim.world.flyouts[67], shim.world.flyouts[68] = nil, nil, nil;
        shim.world.callPetSlots[83242] = nil;
    end);

    test("a pet command is offered under Pet only where the game has its slash command, and stored with its name and icon", function()
        local book = Book({ { name = "Mage", items = {} } }, {
            { actionID = 117440514, name = "Attack", iconID = 132152, itemType = Enum.SpellBookItemType.PetAction },
            { actionID = 117440513, name = "Follow", iconID = 132002, itemType = Enum.SpellBookItemType.PetAction },
            { actionID = 100663299, name = "Assist", itemType = Enum.SpellBookItemType.PetAction },
            { actionID = 5, name = "Mystery", itemType = Enum.SpellBookItemType.PetAction },
        });
        WithBook(book, function()
            local rows = Rows("spell");
            check(rows:find(L["PET"] .. ":Attack | " .. L["PET"] .. ":Follow", 1, true), "rows: " .. rows);
            check(not ByName("spell", "Assist") and not ByName("spell", "Mystery"), "a command with no slash command or no known id stood");
            local attack = ByName("spell", "Attack");
            check(attack.type == Constants.PETACTION and attack.value == "PET_ATTACK"
                and attack.props.name == "Attack" and attack.props.icon == 132152, "the pet command entry");
        end);
    end);

    test("Everything Else is the last group, by name, with the spec-resolved types among the spells; a spell the book has is not repeated there", function()
        Spell(150544, "Random Favorite Mount");
        Spell(125439, "Revive Battle Pets");
        Spell(243819, "Summon Random Favorite Pet");
        local book = Book({ { name = "Mage", items = { { spellID = 125439, name = "Revive Battle Pets" } } } });
        shim.world.spells[125439].name = "Revive Battle Pets";
        WithBook(book, function()
            local entries, others = Sources.Build("spell"), {};
            for _, entry in ipairs(entries) do
                if (entry.group == L["SPELL_PICKER_GROUP_OTHERS"]) then
                    others[#others + 1] = entry;
                end
            end
            -- The reader's own spells come after it (Spells You Added).
            local last = #entries;
            while (entries[last].group == L["SPELL_PICKER_GROUP_USER"]) do
                last = last - 1;
            end
            check(entries[last].group == L["SPELL_PICKER_GROUP_OTHERS"], "the last group is not Everything Else");
            for i = 2, #others do
                check(others[i - 1].name <= others[i].name, "not by name at " .. i .. ": " .. others[i - 1].name .. ", " .. others[i].name);
            end
            local types = {};
            for _, entry in ipairs(others) do
                types[entry.type] = true;
            end
            for _, actionType in ipairs(DebindUI.Core.SpecSpellPickerTypes) do
                check(types[actionType], actionType .. " is not offered");
            end
            check(ByName("spell", "Revive Battle Pets").group == "Mage", "the book's spell was repeated in Everything Else");
            check(types[Constants.MOUNT] and ByName("spell", "Random Favorite Mount").value == 0, "the random mount is mount 0");
        end);
    end);

    return T;
end
