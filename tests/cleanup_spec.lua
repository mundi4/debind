-- The clean up portrait's model (`DebindUI/Model/CleanUp.lua`, the `duplicates` question in
-- `Model/StaticPopup.lua`): how many repeats the window says there are, what pressing asks, and what the yes
-- writes. Which actions are repeats is `identity_spec.lua`'s; here is that the window reaches only the
-- loaded profile, asks only when there is something to ask, and deletes only what is still a repeat. It is
-- driven by commands to a store, over the real core. No WoW client needed.

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local Views = DebindUI.Views;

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

    local ME = "Player-1-CLEANUP";
    _G.UnitGUID = function() return ME; end

    local function Spell(value, key, seq, extra)
        local action = { type = Constants.SPELL, value = value, key = key, seq = seq };
        for field, v in pairs(extra or {}) do
            action[field] = v;
        end
        return action;
    end

    local OTHER_CLASS = Constants.PLAYER_CLASS == "WARRIOR" and "MAGE" or "WARRIOR";

    --- A fresh profile: `first` in layer 1, and `elsewhere` for the layers that are not this character's.
    local function Load(first, elsewhere)
        local layers = { account = { GENERAL = { [0] = first or {} } } };
        if (elsewhere) then
            layers.account[OTHER_CLASS] = { [0] = elsewhere() };
            layers["Player-1-SOMEONEELSE"] = { [Constants.PLAYER_CLASS] = { [0] = elsewhere() } };
        end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = {},
            layers = layers,
            characters = { [ME] = { switches = {} }, ["Player-1-SOMEONEELSE"] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        return DebindPrivate.GetProfileLayer(1).actions;
    end

    local store;

    local function Send(command)
        store:Dispatch(command);
        store:Flush();
    end

    --- The window open, which is when the walk is made.
    local function Start()
        store = DebindUI.NewStore();
        Send({ type = "ToggleWindow" });
    end

    local function CleanUpView()
        return Views.CleanUp.View(store.model);
    end

    local function Question()
        return store.model.state.staticPopup;
    end

    local function Yes()
        Send({ type = "AnswerPopup", id = Question().id, answer = "accept" });
    end

    test("with no repeat the portrait is dark and pressing it asks nothing", function()
        Load({ Spell(1, "F1", 1), Spell(2, "F1", 2) });
        Start();
        check(CleanUpView().duplicates == 0, "counted " .. CleanUpView().duplicates);
        Send({ type = "RemoveDuplicates" });
        check(Question().kind == nil, "asked " .. tostring(Question().kind));
    end);

    test("a repeat lights it, and pressing asks to remove the one that does not run first", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(1, "F1", 2), Spell(2, "F1", 3) });
        Start();
        check(CleanUpView().duplicates == 1, "counted " .. CleanUpView().duplicates);
        Send({ type = "RemoveDuplicates" });
        check(Question().kind == "duplicates", "asked " .. tostring(Question().kind));
        check(#Question().targets == 1 and #Question().copies == 1, "the question names " .. #Question().targets);
        check(Question().targets[1] == DebindPrivate.CopyOfAction(stored[2]), "it is not the later of the two");
    end);

    test("the yes removes the repeats and leaves what the key does as it was", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(1, "F1", 2), Spell(2, "F1", 3) });
        local keeper, other = stored[1], stored[3];
        Start();
        Send({ type = "RemoveDuplicates" });
        Yes();
        local left = DebindPrivate.GetProfileLayer(1).actions;
        check(#left == 2 and left[1] == keeper and left[2] == other, "left " .. #left);
        check(left[1].seq == 1 and left[2].seq == 2, "the group is not 1..n again: " .. left[1].seq .. " " .. left[2].seq);
        Send({ type = "ProfileChanged" });
        check(CleanUpView().duplicates == 0, "still counted " .. CleanUpView().duplicates);
    end);

    test("a no, or the window closing, removes nothing", function()
        Load({ Spell(1, "F1", 1), Spell(1, "F1", 2) });
        Start();
        Send({ type = "RemoveDuplicates" });
        Send({ type = "ClosePopup", id = Question().id });
        check(#DebindPrivate.GetProfileLayer(1).actions == 2, "a cancel wrote");
        Send({ type = "RemoveDuplicates" });
        Send({ type = "CloseWindow" });
        check(Question().kind == nil, "the question outlived the window");
        check(#DebindPrivate.GetProfileLayer(1).actions == 2, "a close wrote");
    end);

    -- **The loaded profile is this character's eleven layers.** Another class's layers and another
    -- character's own layers are in the saved variables and in no walk the window makes.
    test("repeats in another class's or another character's layers are neither counted nor removed", function()
        local function Twins()
            return { Spell(5, "F2", 1), Spell(5, "F2", 2) };
        end
        Load({ Spell(1, "F1", 1) }, Twins);
        local vars = _G.DebindVars;
        Start();
        check(CleanUpView().duplicates == 0, "counted " .. CleanUpView().duplicates);
        Send({ type = "RemoveDuplicates" });
        check(Question().kind == nil, "asked " .. tostring(Question().kind));
        check(#vars.layers.account[OTHER_CLASS][0] == 2, "another class's layer was written");
        check(#vars.layers["Player-1-SOMEONEELSE"][Constants.PLAYER_CLASS][0] == 2, "another character's layer was written");
    end);

    -- The sentence says nothing a key does will change. An action deleted while the question stood can make
    -- a listed copy the only one left, and that one has to stay.
    test("a yes does not remove a copy that stopped being a repeat while the question stood", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(1, "F1", 2) });
        local keeper = stored[1];
        Start();
        Send({ type = "RemoveDuplicates" });
        DebindPrivate.DeleteActions({ DebindPrivate.CopyOfAction(keeper) });
        Yes();
        check(#DebindPrivate.GetProfileLayer(1).actions == 1, "left " .. #DebindPrivate.GetProfileLayer(1).actions);
    end);

    test("a yes removes the listed copies that are still repeats when others stopped being", function()
        local stored = Load({ Spell(1, "F1", 1), Spell(1, "F1", 2), Spell(2, "F2", 1), Spell(2, "F2", 2) });
        local keepers = { stored[1], stored[3] };
        Start();
        Send({ type = "RemoveDuplicates" });
        check(#Question().targets == 2, "the question names " .. #Question().targets);
        DebindPrivate.DeleteActions({ DebindPrivate.CopyOfAction(keepers[2]) });
        Yes();
        local left = DebindPrivate.GetProfileLayer(1).actions;
        check(#left == 2 and left[1] == keepers[1], "left " .. #left);
        check(left[2].key == "F2", "the F2 copy that became the only one was removed");
    end);

    test("while the bind mode is on the press is dropped and the portrait is locked", function()
        Load({ Spell(1, "F1", 1), Spell(1, "F1", 2) });
        Start();
        check(CleanUpView().locked == false, "locked outside the mode");
        Send({ type = "ToggleBindMode" });
        check(CleanUpView().locked == true, "not locked in the mode");
        Send({ type = "RemoveDuplicates" });
        check(Question().kind == nil, "asked while the mode held keys");
    end);

    test("the walk is made only while the window is open", function()
        Load({ Spell(1, "F1", 1), Spell(1, "F1", 2) });
        store = DebindUI.NewStore();
        check(CleanUpView().duplicates == 0, "counted with the window closed");
        Send({ type = "ToggleWindow" });
        check(CleanUpView().duplicates == 1, "not counted once it opened");
    end);

    return T;
end
