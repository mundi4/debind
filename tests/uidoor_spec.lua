-- The door DebindUI is given (`Debind/UI.lua`): what it hands out for an action is the copy
-- (`CopyOfAction`) and never the stored table, what it takes in is turned back into the original
-- before the core sees it, and no file of DebindUI names the core's private table.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local UI = DebindPrivate.UIDoor;
    local LoadBench = dofile(ctx.root .. "/benchaddon.lua");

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

    local function Raises(fn, fragment)
        local ok, err = pcall(fn);
        check(not ok, "it did not raise");
        check(tostring(err):find(fragment, 1, true), "it raised something else: " .. tostring(err));
    end

    local ME = "Player-1-UIDOOR";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq)
        return { type = Constants.SPELL, value = value, key = key, seq = seq };
    end

    --- A fresh profile with `first` in layer 1 and `second` in layer 2. Answers the two stored arrays.
    local function Load(first, second)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = { account = { GENERAL = { [0] = first or {} } } },
            characters = { [ME] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        local other = DebindPrivate.GetProfileLayer(2);
        for i = 1, #(second or {}) do
            other:Insert(second[i]);
        end
        DebindPrivate.ProfileWritten(DebindPrivate.ActionsWritten(second or {}));
        return DebindPrivate.GetProfileLayer(1).actions, other.actions;
    end

    test("a layer is handed over as the copies of its actions, in the order it stores them", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1), Spell(3, "F3", 1) }, { Spell(4, "F4", 1) });
        for layerID, stored in pairs({ [1] = first, [2] = second }) do
            local copies = UI.CopiesOfLayer(layerID);
            check(#copies == #stored, "layer " .. layerID .. " holds " .. #copies .. " copies of " .. #stored);
            for i = 1, #stored do
                check(copies[i] ~= stored[i], "layer " .. layerID .. ", " .. i .. ": the stored action itself");
                check(copies[i] == DebindPrivate.CopyOfAction(stored[i]), "layer " .. layerID .. ", " .. i .. ": not the action's copy");
            end
        end
    end);

    test("the key groups are each (key, arrivalID) once, and the keyless actions come as a count and as copies in the walk's order", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, nil, nil), Spell(3, "F1", 2), { type = Constants.SPELL, value = 4, key = "F1", arrivalID = 7, seq = 1 } },
            { Spell(5, "F2", 1), Spell(6, nil, nil) });
        local groups, keylessCount = UI.CollectKeyGroups();
        local text = {};
        for i, group in ipairs(groups) do
            text[i] = group.key .. "/" .. tostring(group.arrivalID);
        end
        check(table.concat(text, " ") == "F1/nil F1/7 F2/nil", "groups: " .. table.concat(text, " "));
        check(keylessCount == 2, "keyless count: " .. tostring(keylessCount));
        local keyless = UI.CopiesOfKeyless();
        check(#keyless == 2 and keyless[1] == DebindPrivate.CopyOfAction(first[2]) and keyless[2] == DebindPrivate.CopyOfAction(second[2]),
            "the keyless copies are not the keyless actions' own, in the walk's order");
    end);

    test("the actions on a key come as copies, in the order they fire, each row still carrying its layer", function()
        local first, second = Load({ Spell(1, "F1", 1) }, { Spell(2, "F1", 1) });
        local rows = UI.CollectCopiesForKey("F1");
        check(#rows == 2, "rows: " .. #rows);
        check(rows[1].action == DebindPrivate.CopyOfAction(second[1]) and rows[1].layerID == 2, "the first row is not layer 2's copy");
        check(rows[2].action == DebindPrivate.CopyOfAction(first[1]) and rows[2].layerID == 1, "the second row is not layer 1's copy");
        check(rows[1].action ~= second[1] and rows[2].action ~= first[1], "a row holds a stored action");
    end);

    test("the layer of a copy is asked of the layers, and a stored action is refused", function()
        local first, second = Load({ Spell(1, "F1", 1) }, { Spell(2, "F2", 1) });
        check(UI.FindLayerID(DebindPrivate.CopyOfAction(first[1])) == 1, "layer 1's copy is not found in layer 1");
        check(UI.FindLayerID(DebindPrivate.CopyOfAction(second[1])) == 2, "layer 2's copy is not found in layer 2");
        Raises(function() UI.FindLayerID(first[1]); end, "a table CopyOfAction did not hand out");
    end);

    -- The copy's own layerID is told at the tail of a write (`SyncCopies`), and only if the write went
    -- through `Remove`, `Insert` or a call that tells it which copies to fill. A copy is made wrong here on
    -- purpose, to show that `FindLayerID` asks the layers and not the copy's field.
    test("a copy whose original left its layer unannounced is found in none", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        DebindPrivate.GetProfileLayer(1):Remove(first[1]);
        check(copy.layerID == 1, "the setup announced the removal");
        check(UI.FindLayerID(copy) == nil, "a layer is found for it");
    end);

    test("a copy whose original was deleted is found in no layer", function()
        local first = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        DebindPrivate.DeleteActions({ copy });
        check(UI.FindLayerID(copy) == nil, "a layer is found for it");
    end);

    -- **A name is read off the action's fields, so the table it is handed need not be a copy**: the Storage
    -- panel names an action no layer holds from a field copy of it.
    test("a name and icon are the core's for the fields of any table, a copy and a field copy included", function()
        local item = { type = Constants.SPELL, value = 585, key = "F1", seq = 1 };
        local first = Load({ item });
        local name, icon = DebindPrivate.NameAndIconForAction(item);
        local copyName, copyIcon = UI.NameAndIconForAction(DebindPrivate.CopyOfAction(first[1]));
        check(copyName == name and copyIcon == icon, "name " .. tostring(copyName) .. ", icon " .. tostring(copyIcon));
        local fieldName, fieldIcon = UI.NameAndIconForAction({ type = Constants.SPELL, value = 585 });
        check(fieldName == name and fieldIcon == icon, "a field copy: " .. tostring(fieldName) .. ", icon " .. tostring(fieldIcon));
    end);

    test("a layer's scope is what the tabs place it by", function()
        Load();
        local expected = {
            [1] = { nil, nil }, [2] = { nil, 0 }, [3] = { nil, 1 }, [6] = { nil, 4 },
            [7] = { true, 0 }, [8] = { true, 1 }, [11] = { true, 4 },
        };
        for layerID, want in pairs(expected) do
            local isCharacterSpecific, spec = UI.GetLayerScope(layerID);
            check(isCharacterSpecific == want[1] and spec == want[2],
                "layer " .. layerID .. ": " .. tostring(isCharacterSpecific) .. ", " .. tostring(spec));
        end
    end);

    test("a core function replaced after the door was built is the one the door reaches", function()
        Load({ Spell(1, "F1", 1) });
        local names = { "GetUnitFullName", "CharacterSpecLayers", "GetLayerID", "GetKeyDisplayText", "CompareKeys",
            "CopiesOfLayer", "CollectKeyGroups", "CopiesOfKeyless", "CopiesOfDuplicateActions", "ClassSpecCatalog", "SpecSetHoldsClass", "SpecSetHoldsIndex",
            "GetSpellNameAndIconID", "AccountSelfCastEnabled", "AccountFocusCastEnabled", "SpecSetIsEmpty",
            "SpecIDForIndex", "EnumerateClassSpecs", "UnitConditionForBinding", "AccountHoverCastMode",
            "OrderSwapNeighbor", "ImportanceToStored", "GetSwitchNames", "ResolveSwitchDefinition",
            "UnitConditionRemembersAxis", "CreateSwitch", "SpecSetHoldsAnyOfClass", "SpecSetMaskFor", "SetClassInSpecSet",
            "ResolveBaseSpell", "IsBareWorldClick", "DisplayMessage", "UpdateActions", "DeleteActions", "MoveActions", "CopyActions", "SwapOrder",
            "ReplaceActions", "CreateAction", "ClimbBaseSpell", "GetFlyoutNameAndIcon", "IsEmptyCallPetSlot",
            "GetPetActionCommandByActionID", "GetPetActionMacroText", "NameAndIconForEntry", "EntryTakesUnit",
            "ResolveSwitchAnswer", "GetSwitchLayerKey", "GetSwitchValue", "CountSwitchReferences", "CountSwitchOverrides",
            "RenameSwitch", "MergeSwitch", "CountActionsAwaitingSwitch", "CountMergeOpposites", "CountRenameOpposites",
            "SwitchesCallingInExpression", "GetRenameRefusal", "GetMergeRefusal", "DeleteSwitch", "GetSwitchAnswerAt", "SameSwitchAnswer", "SetSwitchAnswer",
            "SetSwitchExpression", "RemoveSwitchOverride", "GetUndefinedSwitchInExpr", "PlainText", "PlainSwitchName", "LoadStore", "HoverCastMode", "HoverCastChoiceOf",
            "CastKeyChoiceOf", "NormalCastEnabled", "CastAutomaticsBlockedReason", "CastAutomaticOf",
            "NameAndIconForAction", "SpecNameForClass", "PlayableClassID", "IsKeyHandled", "MarkChangelogSeen",
            "PinnedSpellOf", "UndefinedSwitchNames" };
        for _, name in ipairs(names) do
            local real, asked = DebindPrivate[name], false;
            DebindPrivate[name] = function() asked = true; end;
            local ok, err = pcall(UI[name]);
            DebindPrivate[name] = real;
            check(ok, name .. " raised: " .. tostring(err));
            check(asked, name .. " did not reach the replacement");
        end
        local real, asked = DebindPrivate.CollectCopiesForKey, false;
        DebindPrivate.CollectCopiesForKey = function() asked = true; end;
        pcall(UI.CollectCopiesForKey, "F1");
        DebindPrivate.CollectCopiesForKey = real;
        check(asked, "CollectCopiesForKey did not reach the replacement");
        local realInfo, askedInfo = DebindPrivate.Client.FlyoutInfo, false;
        DebindPrivate.Client.FlyoutInfo = function() askedInfo = true; end;
        pcall(UI.Client.FlyoutInfo, 229);
        DebindPrivate.Client.FlyoutInfo = realInfo;
        check(askedInfo, "Client.FlyoutInfo did not reach the replacement");
        local realRanks, askedRanks = DebindPrivate.Client.SpellRanks, false;
        DebindPrivate.Client.SpellRanks = function() askedRanks = true; end;
        pcall(UI.Client.SpellRanks, 1);
        DebindPrivate.Client.SpellRanks = realRanks;
        check(askedRanks, "Client.SpellRanks did not reach the replacement");
        local realLine, askedLine = DebindPrivate.Client.ClassSkillLine, false;
        DebindPrivate.Client.ClassSkillLine = function() askedLine = true; end;
        pcall(UI.Client.ClassSkillLine);
        DebindPrivate.Client.ClassSkillLine = realLine;
        check(askedLine, "Client.ClassSkillLine did not reach the replacement");
        check(UI.Client.SPELLS_HAVE_RANKS == DebindPrivate.Client.SPELLS_HAVE_RANKS, "the door's SPELLS_HAVE_RANKS is not the core's");
        check(type(UI.SWITCH_DEFAULT_MODE) == "string" and UI.SWITCH_DEFAULT_MODE == DebindPrivate.SWITCH_DEFAULTS.mode,
            "the door's SWITCH_DEFAULT_MODE is not the core's default mode");
        for _, path in ipairs({ { "Talents", "ListOf" }, { "Talents", "GetSectionRows" }, { "Talents", "PruneCondition" },{ "Spells", "GetFamilies" }, { "Spells", "GetTalentSpellIDs" },
                { "SpecSpells", "ListSpellsForType" }, { "SpecSpells", "AnySpecHas" } }) do
            local core = DebindPrivate[path[1]];
            local realFn, askedFn = core[path[2]], false;
            core[path[2]] = function() askedFn = true; end;
            local okFn, errFn = pcall(UI[path[1]][path[2]]);
            core[path[2]] = realFn;
            check(okFn and askedFn, path[1] .. "." .. path[2] .. " did not reach the replacement: " .. tostring(errFn));
        end
    end);

    test("BindingsSuspended hands out a boolean of the core's flag and not the field", function()
        local real = DebindPrivate.updateBindingsSuspended;
        for given, want in pairs({ [true] = true, [false] = false }) do
            DebindPrivate.updateBindingsSuspended = given;
            check(UI.BindingsSuspended() == want, "the flag " .. tostring(given) .. " came out as " .. tostring(UI.BindingsSuspended()));
        end
        DebindPrivate.updateBindingsSuspended = nil;
        check(UI.BindingsSuspended() == false, "an unset flag came out as " .. tostring(UI.BindingsSuspended()));
        DebindPrivate.updateBindingsSuspended = real;
    end);

    -- The copy is the one there is for its action for good, so a layer told wrong would stay wrong. Only a
    -- development build checks it, so the shipped pass asks that nothing is raised.
    test("CopyOfActionAt is the copy CopyOfAction hands out, in whichever order they are asked", function()
        local first, second = Load({ Spell(1, "F1", 1), Spell(2, "F2", 1) }, { Spell(3, "F3", 1) });
        local early = DebindPrivate.CopyOfAction(first[1]);
        check(DebindPrivate.CopyOfActionAt(first[1], 1) == early, "not the copy already made");
        local at = DebindPrivate.CopyOfActionAt(second[1], 2);
        check(DebindPrivate.CopyOfAction(second[1]) == at and at.layerID == 2, "not the copy made first");
        check(at ~= second[1], "the stored action");
    end);

    test("CopyOfActionAt raises in a development build for a layer the action is not in", function()
        local first = Load({ Spell(1, "F1", 1) }, { Spell(3, "F3", 1) });
        local ok, err = pcall(DebindPrivate.CopyOfActionAt, first[1], 2);
        if (Constants.DEBUG) then
            check(not ok and tostring(err):find("the action is not in that layer", 1, true), "it raised: " .. tostring(err));
            check(DebindPrivate.CopyOfAction(first[1]).layerID == 1, "the wrong layer was kept");
        else
            check(ok, "a shipped build walked the layers: " .. tostring(err));
        end
    end);

    test("SwitchValueSerial hands out the core's counter by value, and as a function", function()
        Load();
        local real = DebindPrivate.switchValueSerial;
        DebindPrivate.switchValueSerial = 41;
        check(UI.SwitchValueSerial() == 41, "the counter came out as " .. tostring(UI.SwitchValueSerial()));
        DebindPrivate.switchValueSerial = 42;
        check(UI.SwitchValueSerial() == 42, "the counter did not follow the core: " .. tostring(UI.SwitchValueSerial()));
        check(UI.switchValueSerial == nil, "the field is on the door");
        DebindPrivate.switchValueSerial = real;
    end);

    test("the add doors reach the store's, looked up when they are called, with what the window gave", function()
        Load();
        local Store = DebindPrivate.Store;
        local realChoices, realAdd = Store.PreviewAddChoices, Store.PreviewAdd;
        local gotChoices, gotAdd;
        Store.PreviewAddChoices = function(...) gotChoices = { ... }; return "choices"; end;
        Store.PreviewAdd = function(...) gotAdd = { ... }; return "result"; end;
        local ticked, answers = {}, {};
        local choicesAnswer = UI.GetStoreAddChoices("live", 7, ticked);
        local addAnswer = UI.AddFromStore("live", 7, ticked, answers);
        Store.PreviewAddChoices, Store.PreviewAdd = realChoices, realAdd;
        check(choicesAnswer == "choices" and gotChoices[1] == "live" and gotChoices[2] == 7 and gotChoices[3] == ticked,
            "GetStoreAddChoices did not pass on what it was given");
        check(addAnswer == "result" and gotAdd[1] == "live" and gotAdd[2] == 7 and gotAdd[3] == ticked and gotAdd[4] == answers,
            "AddFromStore did not pass on what it was given");
    end);

    test("the share code and remove doors reach the store's, looked up when they are called, with what the window gave", function()
        Load();
        local Store = DebindPrivate.Store;
        local realCode, realRemove, realUnused = Store.PreviewShareCode, Store.PreviewRemove, Store.PreviewUnusedSwitches;
        local gotCode, gotRemove, gotUnused;
        Store.PreviewUnusedSwitches = function(...) gotUnused = { ... }; return "unused"; end;
        Store.PreviewShareCode = function(...) gotCode = { ... }; return "code"; end;
        Store.PreviewRemove = function(...) gotRemove = { ... }; return "removed"; end;
        local ticked, switches = {}, {};
        local codeAnswer = UI.ShareCodeFromStore("live", 7, ticked, switches);
        local unusedAnswer = UI.GetStoreUnusedSwitches("live", 9, ticked);
        local removeAnswer = UI.RemoveFromStore(3, 8, ticked);
        Store.PreviewShareCode, Store.PreviewRemove, Store.PreviewUnusedSwitches = realCode, realRemove, realUnused;
        check(codeAnswer == "code" and gotCode[1] == "live" and gotCode[2] == 7 and gotCode[3] == ticked and gotCode[4] == switches,
            "ShareCodeFromStore did not pass on what it was given");
        check(unusedAnswer == "unused" and gotUnused[1] == "live" and gotUnused[2] == 9 and gotUnused[3] == ticked,
            "GetStoreUnusedSwitches did not pass on what it was given");
        check(removeAnswer == "removed" and gotRemove[1] == 3 and gotRemove[2] == 8 and gotRemove[3] == ticked,
            "RemoveFromStore did not pass on what it was given");
    end);

    test("the awaited Switches door reaches the store's, looked up when it is called", function()
        Load();
        local Store = DebindPrivate.Store;
        local real = Store.PreviewAwaitedSwitches;
        local got;
        Store.PreviewAwaitedSwitches = function(...) got = { ... }; return "awaited"; end;
        local answer = UI.GetStoreAwaitedSwitches(3);
        Store.PreviewAwaitedSwitches = real;
        check(answer == "awaited" and got[1] == 3, "GetStoreAwaitedSwitches did not pass on what it was given");
    end);

    test("the key view's doors reach the store's, looked up when they are called, with what the window gave", function()
        Load();
        local Store = DebindPrivate.Store;
        local realHeaders, realRows = Store.PreviewKeyHeaders, Store.PreviewKeyRows;
        local gotHeaders, gotRows;
        Store.PreviewKeyHeaders = function(...) gotHeaders = { ... }; return "headers"; end;
        Store.PreviewKeyRows = function(...) gotRows = { ... }; return "rows"; end;
        local headersAnswer = UI.GetStoreKeyHeaders(3, 7);
        local rowsAnswer = UI.GetStoreKeyRows(3, 7, "key|none");
        Store.PreviewKeyHeaders, Store.PreviewKeyRows = realHeaders, realRows;
        check(headersAnswer == "headers" and gotHeaders[1] == 3 and gotHeaders[2] == 7,
            "GetStoreKeyHeaders did not pass on what it was given");
        check(rowsAnswer == "rows" and gotRows[1] == 3 and gotRows[2] == 7 and gotRows[3] == "key|none",
            "GetStoreKeyRows did not pass on what it was given");
    end);

    test("the Switches tab's doors reach the store's, looked up when they are called, with what the window gave", function()
        Load();
        local Store = DebindPrivate.Store;
        local real, got = Store.PreviewSwitchSources, nil;
        Store.PreviewSwitchSources = function(...) got = { ... }; return "rows", "reason"; end;
        local answer, reason = UI.GetStoreSwitchSources(3);
        Store.PreviewSwitchSources = real;
        check(answer == "rows" and reason == "reason" and got[1] == 3, "GetStoreSwitchSources did not pass on what it was given");
        local realFind = Store.PreviewSwitchSnapshot;
        Store.PreviewSwitchSnapshot = function(...) got = { ... }; return 9; end;
        answer = UI.FindStoreSwitchSnapshot("$burst");
        Store.PreviewSwitchSnapshot = realFind;
        check(answer == 9 and got[1] == "$burst", "FindStoreSwitchSnapshot did not pass on what it was given");
        local realWrite = Store.PreviewImportSwitchRow;
        Store.PreviewImportSwitchRow = function(...) got = { ... }; return "written"; end;
        answer = UI.ImportSwitchRowFromStore(3, 7, "row", 4);
        Store.PreviewImportSwitchRow = realWrite;
        check(answer == "written" and got[1] == 3 and got[2] == 7 and got[3] == "row" and got[4] == 4,
            "ImportSwitchRowFromStore did not pass on what it was given");
        for name, door in pairs({
            GetStoreSwitchPlan = { "PreviewSwitchPlan", { 3, 7, "$a" } },
            ImportSwitchFromStore = { "PreviewImportSwitch", { 3, 7, "$a", 9 } },
            HoldsStoreSwitchRow = { "PreviewHoldsSwitchRow", { "row" } },
        }) do
            local storeName, given = door[1], door[2];
            local realDoor = Store[storeName];
            Store[storeName] = function(...) got = { ... }; return "answered"; end;
            answer = UI[name](unpack(given));
            Store[storeName] = realDoor;
            check(answer == "answered" and #got == #given, name .. " did not reach " .. storeName);
            for i = 1, #given do
                check(got[i] == given[i], name .. " did not pass on what it was given");
            end
        end
    end);

    test("ToggleSwitchByHand reaches the core's, looked up when it is called", function()
        Load();
        local real, got = DebindPrivate.ToggleSwitchByHand, nil;
        DebindPrivate.ToggleSwitchByHand = function(...) got = { ... }; end;
        UI.ToggleSwitchByHand("$a");
        DebindPrivate.ToggleSwitchByHand = real;
        check(got and got[1] == "$a" and #got == 1, "the core was not given the name");
    end);

    -- The usage the core collects holds the stored actions (`here`, `pending`); the door's answer holds
    -- their copies and nothing else of the core's, and the rest of the shape is the core's own.
    test("the switch usage comes with a copy for every action it holds, pending ones too", function()
        local first, second = Load(
            { { type = Constants.SPELL, value = 1, key = "F1", seq = 1, conditions = { ["$burst"] = true } } },
            { { type = Constants.SPELL, value = 2, key = "F2", seq = 1, arrivalID = 7, conditions = { ["$burst"] = true } } });
        DebindPrivate.CreateSwitch("$burst");
        local core = DebindPrivate.CollectSwitchUsage()["$burst"];
        check(core and #core.here == 1 and #core.pending == 1, "the premise: the core lists "
            .. (core and #core.here or -1) .. " here and " .. (core and #core.pending or -1) .. " pending");
        -- The places carry their layer, so the copies are made with it and no layer is searched for.
        local realCopyOfAction = DebindPrivate.CopyOfAction;
        DebindPrivate.CopyOfAction = function() error("the wrapper asked CopyOfAction, which walks every layer", 2); end;
        local ok, got = pcall(UI.CollectSwitchUsage);
        DebindPrivate.CopyOfAction = realCopyOfAction;
        check(ok, tostring(got));
        local usage = got["$burst"];
        check(usage and #usage.here == 1 and #usage.pending == 1, "the door lists "
            .. (usage and #usage.here or -1) .. " here and " .. (usage and #usage.pending or -1) .. " pending");
        for field, original in pairs({ here = first[1], pending = second[1] }) do
            local place = usage[field][1];
            check(place.action ~= original, field .. ": the stored action left the core");
            check(place.action == DebindPrivate.CopyOfAction(original), field .. ": not the action's copy");
            check(place.layerID == core[field][1].layerID, field .. ": the layer did not come along");
        end
        check(usage.general.actions == core.general.actions and usage.pendingElsewhere == core.pendingElsewhere,
            "a tally was changed");
    end);

    -- The core answers the stored entry itself (or this character's `db.char`): a window holding it could
    -- write the account's record of a character.
    test("a character's identity comes as a copy of the fields the window prints, and nothing written to it reaches the core", function()
        Load();
        local OTHER = "Player-1-UIDOOROTHER";
        DebindPrivate.db.global.characters[OTHER] = { name = "Oreo-Realm", realm = "Realm", class = "MAGE", level = 42, race = "Human" };
        local got = UI.GetCharacterIdentity(OTHER);
        check(got ~= DebindPrivate.db.global.characters[OTHER], "the core's own entry was handed out");
        check(got.name == "Oreo-Realm" and got.realm == "Realm" and got.class == "MAGE" and got.level == 42,
            "the fields were not copied: " .. tostring(got.name) .. "/" .. tostring(got.realm) .. "/" .. tostring(got.class) .. "/" .. tostring(got.level));
        check(got.race == nil, "a field the window does not print came along");
        check(got.isPlayer == false, "another character was taken for this one");
        got.name, got.level = "Changed", 1;
        check(DebindPrivate.db.global.characters[OTHER].name == "Oreo-Realm" and DebindPrivate.db.global.characters[OTHER].level == 42,
            "a write to the copy reached the core");
        local mine = UI.GetCharacterIdentity(ME);
        check(mine ~= DebindPrivate.db.char and mine.isPlayer == true, "this character was not told from the others, or its db.char was handed out");
    end);

    -- The nil cases the window has to meet: a GUID the account holds layers for and never saw log in has no
    -- entry, and an entry written by an older build may lack a field.
    test("a GUID with no entry answers nil, and a field the entry lacks is nil in the copy", function()
        Load();
        check(UI.GetCharacterIdentity("Player-1-NEVERSEEN") == nil, "a GUID with no entry answered something");
        DebindPrivate.db.global.characters["Player-1-BARE"] = { name = "Bare" };
        local got = UI.GetCharacterIdentity("Player-1-BARE");
        check(got ~= nil and got.name == "Bare" and got.realm == nil and got.class == nil and got.level == nil,
            "the missing fields were not nil");
    end);

    test("this character's identity is answered before its entry is attached, and is told by playerGUID read at the call", function()
        Load();
        DebindPrivate.db.global.characters[ME] = nil;
        DebindPrivate.db.char.class = "DRUID";
        local got = UI.GetCharacterIdentity(ME);
        check(got and got.class == "DRUID" and got.isPlayer == true, "this character was not answered before the attach");
        local real = DebindPrivate.playerGUID;
        DebindPrivate.playerGUID = "Player-1-ANOTHER";
        local after = UI.GetCharacterIdentity(ME);
        DebindPrivate.playerGUID = real;
        check(after == nil or after.isPlayer == false, "playerGUID was read once, when the door loaded");
    end);

    --- The door's functions that take an action and pass the rest on (`UI.lua`'s second list).
    local ACTION_TAKERS = { "GetBindingIssue", "ListBindingIssues", "IsUnreachableAction",
        "SelfCastEnabled", "FocusCastEnabled", "FallbackStands", "FallsBackToSelf", "SpecConditionHolds",
        "ActionTakesUnit", "CanConvertToMacroText", "MacroTextEntryOf", "ReplaceLosses", "ActionNamesSwitch",
        "IsInactiveAction", "ActionHasNoSpell" };

    --- The door's functions that take an action and read its fields alone (`UI.lua`'s first list). Each is
    --- handed the table as it is, whatever table that is.
    local FIELD_READERS = { "HoverCastMode", "HoverCastChoiceOf", "CastKeyChoiceOf", "NormalCastEnabled",
        "CastAutomaticsBlockedReason", "CastAutomaticOf", "NameAndIconForAction" };

    -- A field copy no layer holds is what the Storage panel's tooltip asks these about; a door that turned it
    -- into an original would raise on it, and one that did for a copy would hand the core a table it keys on.
    test("each door function reading fields hands the core the table as given and answers for a field copy", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        local field = { type = Constants.SPELL, value = 1, key = "F1" };
        for _, name in ipairs(FIELD_READERS) do
            for _, given in ipairs({ copy, field }) do
                local real, got = DebindPrivate[name], nil;
                DebindPrivate[name] = function(...) got = { ... }; return "answer"; end;
                local ok, answer = pcall(UI[name], given, "second");
                DebindPrivate[name] = real;
                check(ok, name .. " raised: " .. tostring(answer));
                check(got and got[1] == given and got[2] == "second", name .. " did not pass the table on as given");
                check(answer == "answer", name .. " did not hand back the core's answer");
            end
        end
        local ok, err = pcall(UI.HoverCastMode, field);
        check(ok, "the real HoverCastMode raised on a field copy: " .. tostring(err));
    end);

    -- **What keeps a name on the pass-through list is that it reads fields and nothing keyed by the table**
    -- (`UI.lua`). A function that came to look the action up by its table (a cache keyed by the original)
    -- would answer for a field copy as for an action in no layer, without raising; so each is asked of an action
    -- that sets every value it reads, once as the copy and once as a field copy of it, and the answers are held
    -- to be one.
    test("each door function reading fields answers a field copy as it answers the copy", function()
        local stored = { type = Constants.SPELL, value = 585, key = "F1", seq = 1, casting = {
            hoverCastMode = "mouseover", hoverCast = "skip", selfCastKey = "usual", focusCastKey = "skip",
            normalCast = false, autoSelfCast = true, autoUnshift = false } };
        local first = Load({ stored });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        local field = CopyTable(copy);
        check(DebindPrivate.OriginalOfAction(field) == nil, "the field copy is registered");
        local asked = {
            HoverCastMode = { { }, "mouseover" }, HoverCastChoiceOf = { { }, "skip" },
            CastKeyChoiceOf = { { "selfCastKey" }, "usual" }, NormalCastEnabled = { { }, false },
            CastAutomaticsBlockedReason = { { }, nil }, CastAutomaticOf = { { "autoSelfCast" }, true },
            NameAndIconForAction = { { }, nil },
        };
        for _, name in ipairs(FIELD_READERS) do
            local args, want = asked[name][1], asked[name][2];
            local fromCopy = { UI[name](copy, unpack(args)) };
            local fromField = { UI[name](field, unpack(args)) };
            check(#fromCopy == #fromField and fromCopy[1] == fromField[1] and fromCopy[2] == fromField[2],
                name .. " answered a field copy " .. tostring(fromField[1]) .. " and the copy " .. tostring(fromCopy[1]));
            if (name ~= "NameAndIconForAction" and name ~= "CastAutomaticsBlockedReason") then
                check(fromCopy[1] == want, name .. " answered " .. tostring(fromCopy[1]) .. ", the setup wants " .. tostring(want));
            end
        end
    end);

    -- **A copy into the core reads right and answers wrong**: `IsUnreachableAction` and `FallbackStands`
    -- look the action up by its table, and find nothing for a copy without raising.
    test("each door function taking an action hands the core the original and the rest as given", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copy = DebindPrivate.CopyOfAction(first[1]);
        for _, name in ipairs(ACTION_TAKERS) do
            local real, got = DebindPrivate[name], nil;
            DebindPrivate[name] = function(...) got = { ... }; return "answer"; end;
            local ok, answer = pcall(UI[name], copy, "second", 3);
            DebindPrivate[name] = real;
            check(ok, name .. " raised: " .. tostring(answer));
            check(got and got[1] == first[1], name .. " handed the core something other than the original");
            check(got[2] == "second" and got[3] == 3, name .. " did not pass the rest on");
            check(answer == "answer", name .. " did not hand back the core's answer");
        end
    end);

    test("each door function taking an action refuses a stored action and nil at the door's caller", function()
        local first = Load({ Spell(1, "F1", 1) });
        for _, name in ipairs(ACTION_TAKERS) do
            for _, given in ipairs({ first[1], false }) do
                local ok, err = pcall(function() UI[name](given or nil); end);
                check(not ok, name .. " took " .. (given and "a stored action" or "nil"));
                check(tostring(err):find("uidoor_spec.lua", 1, true)
                        and tostring(err):find(name .. ": a table CopyOfAction did not hand out", 1, true),
                    name .. ": " .. tostring(err));
            end
        end
    end);

    --- The door's writes: they take copies, and the core reads them back to their originals itself.
    local WRITES = { "UpdateActions", "DeleteActions", "MoveActions", "CopyActions", "SwapOrder", "ReplaceActions" };

    -- **A write handed the original instead of the copy would be written twice over a table the core
    -- never meets as a copy**, and the core's own check of the copies would never run.
    test("each door write hands the core the copies as given and the rest after them", function()
        local first = Load({ Spell(1, "F1", 1) });
        local copies = { DebindPrivate.CopyOfAction(first[1]) };
        for _, name in ipairs({ "UpdateActions", "DeleteActions", "MoveActions", "CopyActions", "SwapOrder", "ReplaceActions", "CreateAction" }) do
            local real, got = DebindPrivate[name], nil;
            DebindPrivate[name] = function(...) got = { ... }; return "answer"; end;
            local ok, answer = pcall(UI[name], copies, 3);
            DebindPrivate[name] = real;
            check(ok, name .. " raised: " .. tostring(answer));
            check(got and got[1] == copies and got[2] == 3, name .. " did not pass its arguments on as given");
            check(answer == "answer", name .. " did not hand back the core's answer");
        end
    end);

    -- The position is not asked: the door's function is a tail call, so the core's error level reaches
    -- past it to whatever called the door, and a stack trace is what names that.
    test("each door write refuses a stored action and names itself", function()
        local first, second = Load({ Spell(1, "F1", 1) }, { Spell(2, "F2", 1) });
        local calls = {
            UpdateActions = function() UI.UpdateActions({ first[1] }); end,
            DeleteActions = function() UI.DeleteActions({ first[1] }); end,
            MoveActions = function() UI.MoveActions({ first[1] }, 2); end,
            CopyActions = function() UI.CopyActions({ first[1] }, 2); end,
            SwapOrder = function() UI.SwapOrder(first[1], DebindPrivate.CopyOfAction(second[1])); end,
            ReplaceActions = function() UI.ReplaceActions({ { copy = first[1], entry = { type = Constants.ITEM, value = 2 } } }); end,
        };
        for _, name in ipairs(WRITES) do
            local ok, err = pcall(calls[name]);
            check(not ok, name .. " took a stored action");
            check(tostring(err):find(name .. ": a table CopyOfAction did not hand out", 1, true),
                name .. ": " .. tostring(err));
        end
    end);

    test("the door's values are the core's own, taken once", function()
        check(UI.BINDING_TYPE_NAMES == DebindPrivate.BINDING_TYPE_NAMES and UI.BINDING_TYPE_NAMES[Constants.SPELL] ~= nil,
            "BINDING_TYPE_NAMES is not the core's table");
        check(UI.SpecSpellPickerTypes == DebindPrivate.SpecSpellPickerTypes and #UI.SpecSpellPickerTypes > 0,
            "SpecSpellPickerTypes is not the core's list");
        check(UI.CamelotSpells == DebindPrivate.CamelotSpells, "CamelotSpells is not the core's table");
    end);

    test("an action made through the door comes back as a copy of the stored one, and a bad entry stores nothing", function()
        local first = Load();
        local made = UI.CreateAction({ type = Constants.SPELL, value = 585 }, 1, "F5");
        check(made.key == "F5" and made.layerID == 1 and made.value == 585, "the copy: " .. tostring(made.key) .. ", " .. tostring(made.layerID));
        check(#first == 1, "the layer holds " .. #first);
        check(made ~= first[1] and DebindPrivate.OriginalOfAction(made) == first[1], "not the copy of what was stored");
        Raises(function() UI.CreateAction({ type = Constants.SPELL, value = 585, name = "x" }, 1); end, "the entry cannot carry name");
        check(#first == 1, "a refused entry stored an action");
    end);

    -- The name and the unit test of a row that is no action yet are the core's own rules, asked of the action
    -- the entry would make; the entry is the contract's (type, value, props) and nothing is stored.
    test("an entry's name, icon and unit test are what the action made of it answers, and nothing is stored", function()
        local first = Load();
        local entry = { type = Constants.USESLOT, value = 13 };
        local name, icon, bare = UI.NameAndIconForEntry(entry);
        local ename, eicon, ebare = DebindPrivate.NameAndIconForAction({ type = Constants.USESLOT, value = 13 });
        check(name == ename and icon == eicon and bare == ebare and name ~= nil, "name " .. tostring(name) .. " vs " .. tostring(ename));
        local pet = { type = Constants.PETACTION, value = "PET_ATTACK", props = { name = "Attack", icon = 132152 } };
        local petName, petIcon = UI.NameAndIconForEntry(pet);
        check(petName and petName:find("Attack", 1, true) and petIcon == 132152, "a pet command's stored name and icon: " .. tostring(petName));
        check(UI.EntryTakesUnit({ type = Constants.TARGET }, "focus") == true, "target should take focus");
        check(UI.EntryTakesUnit({ type = Constants.TARGET }, "target") == false, "target must refuse target");
        check(UI.EntryTakesUnit({ type = Constants.BLOCK }) == false, "a block takes no unit");
        check(#first == 0, "the layer was written to");
        Raises(function() UI.NameAndIconForEntry({ type = Constants.SPELL, value = 585, key = "F1" }); end, "the entry cannot carry key");
        Raises(function() UI.EntryTakesUnit(nil); end, "the entry is no table");
    end);

    test("the core answers nil for the original of a table that is no copy", function()
        local first = Load({ Spell(1, "F1", 1) });
        check(DebindPrivate.OriginalOfAction(first[1]) == nil, "a stored action has an original");
        check(DebindPrivate.OriginalOfAction({}) == nil, "a plain table has an original");
        check(DebindPrivate.OriginalOfAction(DebindPrivate.CopyOfAction(first[1])) == first[1], "a copy's original is not its action");
    end);

    test("a table that is no copy raises from the door at the door's caller", function()
        Load();
        local ok, err = pcall(function() UI.FindLayerID({}); end);
        check(not ok, "it did not raise");
        check(tostring(err):find("uidoor_spec.lua", 1, true) and tostring(err):find("FindLayerID: a table CopyOfAction did not hand out", 1, true),
            "the error does not name the door's function and point at its caller: " .. tostring(err));
    end);

    -- Not a lock: a program can build the name, and nothing here stops it. What it holds is that the way
    -- past the door is not one somebody takes without meaning to, and a later file that does is in this list.
    test("no file of DebindUI names the core's private table", function()
        check(#ctx.DebindUIFiles > 0, "no file was listed");
        for _, path in ipairs(ctx.DebindUIFiles) do
            local source = ctx.readFile(ctx.repoRoot .. "/DebindUI/" .. path);
            check(source ~= nil, path .. " could not be read");
            check(not source:find("DebindPrivate", 1, true), path .. " names DebindPrivate");
        end
    end);

    --- Every table reachable from `value`, as a set. Keys are walked too.
    local function TablesIn(value, found)
        found = found or {};
        if (type(value) == "table" and not found[value]) then
            found[value] = true;
            for k, v in pairs(value) do
                TablesIn(k, found);
                TablesIn(v, found);
            end
        end
        return found;
    end

    local function ShareNoTable(handedOut, held)
        local stored = TablesIn(held);
        for tbl in pairs(TablesIn(handedOut)) do
            check(not stored[tbl], "a table the store holds came out of the door");
        end
    end

    --- A store with one entry made from a profile that has an action on a class layer and one of another
    --- character, named and described.
    local function StoreAnEntry()
        _G.DebindStorageVars = nil;
        Load({ Spell(1, "F1", 1) });
        local entry = DebindPrivate.Store.CreateAccountEntry();
        DebindPrivate.Store.SetEntryText(entry, "Name |cffff0000", "Words");
        return entry;
    end

    test("a stored entry comes out as a record of values: no table the store holds, and no action", function()
        local entry = StoreAnEntry();
        local records = UI.GetStoreEntries();
        check(#records == 1, "records: " .. #records);
        local record = records[1];
        ShareNoTable(records, DebindPrivate.Store.GetEntries());
        check(record.action == nil and record.payload == nil and record.entry == nil, "the record carries the entry, the payload or an action");
        check(record.id == entry.id and record.received == entry.received, "id or date");
        check(record.name == "Name |cffff0000" and record.description == "Words", "the name or description: " .. tostring(record.name));
        check(record.source == "made", "source: " .. tostring(record.source));
        check(record.actions == 1 and record.keys == 1, "counts: " .. record.actions .. ", " .. record.keys);
        check(record.general == true and #record.classes == 0 and #record.characters == 0, "who it holds");
        check(record.only ~= nil and record.only.kind == "general", "only: " .. tostring(record.only and record.only.kind));
        check(record.foreign == false, "an entry made here reads as another addon's");
    end);

    -- The button reads the rule the export refuses by: any addon's data, not only the one an icon is drawn for.
    test("a record says the entry is another addon's by any addon it came from, as the export refuses it", function()
        local entry = StoreAnEntry();
        entry.payload.fromAddon = "somebody";
        local record = UI.GetStoreEntries()[1];
        check(record.foreign == true and record.source ~= "clique", "foreign " .. tostring(record.foreign) .. ", source " .. tostring(record.source));
    end);

    test("a record of an entry holding one action does not carry it, though the store's description does", function()
        StoreAnEntry();
        local held = DebindPrivate.Store.DescribePayload(DebindPrivate.Store.GetEntries()[1].payload);
        check(held.action ~= nil, "the setup: the store's description holds the one action");
        local record = UI.GetStoreEntries()[1];
        check(not TablesIn(record)[held.action], "the record carries the action");
    end);

    -- v1's row coloured itself by the class its cells name, an empty cell among them; what the entry holds
    -- (`classes`) leaves empty cells out. The record carries both.
    test("the class of a record is named by every cell, the empty ones too, and none where two classes are named", function()
        local entry = StoreAnEntry();
        entry.payload.layers.account.PRIEST = { [1] = {} };
        local record = UI.GetStoreEntries()[1];
        check(record.class == "PRIEST" and #record.classes == 0, "one empty cell: " .. tostring(record.class) .. ", " .. #record.classes);
        entry.payload.layers.account.MAGE = { [1] = {} };
        check(UI.GetStoreEntries()[1].class == nil, "two classes were named as one");
    end);

    test("the records come newest first", function()
        StoreAnEntry();
        local second = DebindPrivate.Store.CreateAccountEntry();
        local records = UI.GetStoreEntries();
        check(#records == 2 and records[1].id == second.id and records[2].id < second.id, "the order");
    end);

    test("what the live row counts carries no table, and is what a payload of the account would count", function()
        StoreAnEntry();
        local counts = UI.CountLive();
        ShareNoTable(counts, { DebindPrivate.GetProfileLayer(1).actions, DebindPrivate.db.global });
        local payload = DebindPrivate.Store.BuildAccountPayload();
        local held = DebindPrivate.Store.DescribePayload(payload);
        local keys, actions = DebindPrivate.Store.CountEntry({ payload = payload });
        check(counts.classes == #held.classes and counts.characters == #held.characters and counts.keys == keys and counts.actions == actions,
            "the counts differ from the payload's");
    end);

    test("making, naming and deleting an entry take and answer ids, and no entry leaves the door", function()
        _G.DebindStorageVars = nil;
        Load({ Spell(1, "F1", 1) });
        local fromCharacter = UI.CreateStoreEntryFromCharacter();
        local fromAccount = UI.CreateStoreEntryFromAccount();
        check(type(fromCharacter) == "number" and type(fromAccount) == "number" and fromCharacter ~= fromAccount, "ids: " .. tostring(fromCharacter) .. ", " .. tostring(fromAccount));
        check(#UI.GetStoreEntries() == 2, "both were stored");
        check(UI.SetStoreEntryText(fromAccount, "Mine", "Words") == true, "naming a held id");
        check(UI.GetStoreEntries()[1].name == "Mine" and UI.GetStoreEntries()[1].description == "Words", "the text was not written");
        check(UI.SetStoreEntryText(999, "x", "y") == false, "naming an id nobody holds");
        check(UI.DeleteStoreEntry(fromAccount) == true and UI.DeleteStoreEntry(fromAccount) == false, "deleting twice");
        check(#UI.GetStoreEntries() == 1 and UI.GetStoreEntries()[1].id == fromCharacter, "the wrong entry was deleted");
    end);

    -- The store's ImportEntry stood in: a real code needs the client's encoder, which headless has only
    -- where export_spec stands it up. What the door owns is what it hands on and what it answers.
    test("a pasted share code reaches the store's ImportEntry with its name, and comes back as an id or a reason", function()
        _G.DebindStorageVars = nil;
        Load({ Spell(1, "F1", 1) });
        local Store = DebindPrivate.Store;
        local kept, got = Store.ImportEntry, nil;
        local made = Store.CreateAccountEntry();
        Store.ImportEntry = function(...) got = { ... }; return made; end;
        local id, reason = UI.ImportStoreEntry("CODE", "Pasted");
        Store.ImportEntry = function() return nil, "BAD_PAYLOAD"; end;
        local none, why = UI.ImportStoreEntry("CODE", nil);
        Store.ImportEntry = kept;
        check(got[1] == "CODE" and got[2] == "Pasted", "the store was given " .. tostring(got[1]) .. ", " .. tostring(got[2]));
        check(id == made.id and reason == nil, "answered " .. tostring(id) .. ", " .. tostring(reason));
        check(none == nil and why == "BAD_PAYLOAD", "a refusal: " .. tostring(none) .. ", " .. tostring(why));
    end);

    --- `fn` with Clique loaded and holding `db` as its saved variables.
    local function WithClique(db, fn)
        local keptDetected, keptDB = DebindPrivate.CliqueDetected, rawget(_G, "CliqueDB3");
        DebindPrivate.CliqueDetected, _G.CliqueDB3 = true, db;
        local ok, err = pcall(fn);
        DebindPrivate.CliqueDetected, _G.CliqueDB3 = keptDetected, keptDB;
        check(ok, tostring(err));
    end

    local function CliqueBinding(key)
        return { type = "spell", spell = "Rejuvenation", key = key, sets = { default = true } };
    end

    test("Clique's profiles come as records of names and counts, and none while Clique is not loaded", function()
        _G.DebindStorageVars = nil;
        Load();
        local db = {
            profileKeys = { ["Arill - Fyrakk"] = "Healer" },
            profiles = { Healer = { bindings = { CliqueBinding("F"), CliqueBinding("G") } }, Spare = { bindings = {} } },
        };
        WithClique(db, function()
            local profiles = UI.GetCliqueProfiles();
            check(#profiles == 2 and profiles[1].name == "Healer" and profiles[2].name == "Spare", "the profiles");
            check(profiles[1].actions == 2 and #profiles[1].characters == 1 and profiles[1].characters[1] == "Arill - Fyrakk",
                "the first: " .. tostring(profiles[1].actions));
            ShareNoTable(profiles, { db, db.profiles, db.profiles.Healer, db.profiles.Healer.bindings });
            -- Its saved variables outlive it being switched off for this character.
            DebindPrivate.CliqueDetected = false;
            check(UI.GetCliqueProfiles() == nil, "Clique not loaded answered a list");
        end);
        -- Loaded, with no saved variables to read: no profile, and not "not loaded".
        WithClique(nil, function()
            local profiles = UI.GetCliqueProfiles();
            check(profiles ~= nil and #profiles == 0, "loaded Clique with no CliqueDB3 answered " .. tostring(profiles));
        end);
    end);

    test("a Clique profile is kept by its name and answered as an id; a name Clique no longer holds keeps nothing", function()
        _G.DebindStorageVars = nil;
        Load();
        local db = { profiles = { Alpha = { bindings = { CliqueBinding("A") } }, Healer = { bindings = { CliqueBinding("F") } } } };
        WithClique(db, function()
            local id = UI.CreateStoreEntryFromClique("Healer");
            local record = UI.GetStoreEntries()[1];
            check(type(id) == "number" and record.id == id and record.name == "Healer" and record.source == "clique",
                "the entry: " .. tostring(id) .. ", " .. tostring(record.name));
            check(DebindPrivate.Store.GetEntry(id).payload.layers.account.GENERAL[0][1].key == "F", "another profile's bindings were kept");
            db.profiles.Healer = nil;
            local gone, reason = UI.CreateStoreEntryFromClique("Healer");
            check(gone == nil and reason == nil and #UI.GetStoreEntries() == 1, "a gone profile: " .. tostring(gone) .. ", " .. tostring(reason));
            db.profiles.Broken = { bindings = { CliqueBinding("F") } };
            local Store = DebindPrivate.Store;
            local keptImpossible = Store.PayloadIsImpossible;
            Store.PayloadIsImpossible = function() return true; end;
            local refused, why = UI.CreateStoreEntryFromClique("Broken");
            Store.PayloadIsImpossible = keptImpossible;
            check(refused == nil and why == "IMPOSSIBLE_PAYLOAD" and #UI.GetStoreEntries() == 1, "a refusal: " .. tostring(why));
        end);
    end);

    test("StoreEnabled answers whether DebindStorage is switched on for this character, and only then", function()
        local shim = require("wow_shim");
        local kept, keptAsk = shim.world.addOnStates, _G.C_AddOns.GetAddOnEnableState;
        local asked;
        _G.C_AddOns.GetAddOnEnableState = function(name, character)
            asked = { name, character };
            return keptAsk(name, character);
        end;
        local on = UI.StoreEnabled();
        local theCharacter = asked and asked[2];
        shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.None };
        local off = UI.StoreEnabled();
        shim.world.addOnStates = { DebindStorage = Enum.AddOnEnableState.Some };
        local some = UI.StoreEnabled();
        shim.world.addOnStates = kept;
        _G.C_AddOns.GetAddOnEnableState = keptAsk;
        check(on == true and asked[1] == "DebindStorage" and theCharacter == ME, "asked of " .. tostring(theCharacter) .. ", not this character");
        check(off == false and some == false, "answers: " .. tostring(off) .. ", " .. tostring(some));
    end);

    -- What the kit reads of DebindUI reaches it through the bench (`DebindUI/DebindBench.lua`), which only
    -- a working tree has. The door stays out of it: the kit gets the parts it uses and nothing else.
    test("the bench is handed the parts of DebindUI the kit reads, and a released build hands it none", function()
        local bench, _, Forget = LoadBench(ctx);
        _G.DebindBench = bench;
        local ui;
        local ok, err = pcall(function() ui = ctx.LoadDebindUI(DebindPrivate); end);
        _G.DebindBench = nil;
        Forget();
        check(ok, tostring(err));
        if (ctx.shipped) then
            check(bench.debindUI == nil, "a released build handed the bench parts of DebindUI");
            return;
        end
        local parts = bench.debindUI;
        check(type(parts) == "table", "the bench was handed nothing of DebindUI");
        check(parts.Overview ~= nil and parts.Overview == ui.Overview, "Overview is not DebindUI's");
        check(parts.ItemList ~= nil and parts.ItemList == ui.ItemList, "ItemList is not DebindUI's");
        check(parts.Settings ~= nil and parts.Settings == ui.Settings, "Settings is not DebindUI's");
        local names = {};
        for name in pairs(parts) do
            names[#names + 1] = name;
        end
        table.sort(names);
        check(table.concat(names, " ") == "ItemList Overview Settings", "the bench was handed: " .. table.concat(names, " "));
    end);
    return T;
end
