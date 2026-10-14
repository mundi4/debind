-- The test kit's keys (`Kit.TEST_KEYS`), the checks a case asserting what a key answers fails on
-- (`Kit.StartCase` over its declared `keys`, and `Kit.CastChordsFree` for the chords it reads), and
-- the one read such a case makes (`Kit.KeyAnswer`), asked of the real kit (`benchaddon.lua`) over
-- the shim's binding table.
--
-- The world puts SELFCAST on CTRL and FOCUSCAST on ALT unless a case says otherwise
-- (`wow_shim.lua`).

return function(DebindPrivate, _, ctx)
    local Constants = DebindPrivate.Constants;
    local frames = require("wow_frames");
    local shim = require("wow_shim");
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

    local GUID = "Player-1-KITKEYS";

    --- A profile holding `actions`, rebuilt, so the last rebuild binds what they sit on.
    local function Rebuild(actions)
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = {},
        };
        DebindPrivate.InitDB();
        check(DebindPrivate.UpdateBindings(DebindPrivate.Constants.REBUILD.EVERYTHING, nil, true) == true, "the rebuild declined");
    end

    --- Runs `fn(Kit)` over the game's own `gameBindings` and a rebuild with nothing on any key, and
    --- puts the world back even when it raises.
    local function WithKit(gameBindings, fn)
        shim.world.bindings = gameBindings or {};
        Rebuild({});
        local bench, _, Forget = LoadBench(ctx);
        local Kit = bench.Kit;
        Kit.HandDebind(DebindPrivate);
        local ok, err = pcall(fn, Kit);
        shim.world.bindings = {};
        Forget();
        if (not ok) then
            error(err, 0);
        end
    end

    local F6 = { { key = "F6", type = Constants.SPELL, value = 585, seq = 1 } };

    test("the two keys a case can need at once, distinct, and free here", function()
        WithKit(nil, function(Kit)
            check(#Kit.TEST_KEYS >= 2, #Kit.TEST_KEYS .. " key(s)");
            check(Kit.TEST_KEYS[1] ~= Kit.TEST_KEYS[2], "the first two are the same key");
            check(Kit.KeysFree(Kit.TEST_KEYS) == true, "the keys read as taken with nothing bound");
        end);
    end);

    test("a saved binding on a key takes it, and the reason names it", function()
        WithKit({ { action = "TOGGLEAUTORUN", keys = { "F7" } } }, function(Kit)
            local free, why = Kit.KeysFree({ "F6", "F7" });
            check(free == false, "F7 read as free");
            check(tostring(why):find("F7 is bound to TOGGLEAUTORUN", 1, true), "the reason reads " .. tostring(why));
        end);
    end);

    test("another owner's override on a key takes it", function()
        WithKit(nil, function(Kit)
            local other = frames.newFrame("Frame");
            _G.SetOverrideBindingClick(other, false, "F6", "OtherButton");
            local free, why = Kit.KeysFree({ "F6" });
            _G.ClearOverrideBindings(other);
            check(free == false, "F6 read as free");
            check(tostring(why):find("F6 is bound to CLICK OtherButton:LeftButton", 1, true),
                "the reason reads " .. tostring(why));
        end);
    end);

    -- **A cleanup whose rebuild did not run leaves the case before's keys bound**, and that binding is
    -- ours, not somebody else's.
    test("a key the last rebuild still holds is named as Debind's own", function()
        WithKit(nil, function(Kit)
            Rebuild(F6);
            check(DebindPrivate.IsKeyOurs("F6"), "the rebuild did not bind F6, so this asks nothing");
            local free, why = Kit.KeysFree({ "F6" });
            check(free == false, "F6 read as free");
            check(tostring(why):find("Debind still holds F6", 1, true), "the reason reads " .. tostring(why));
        end);
    end);

    -- **Spelled the way the client spells a binding**, so a chord made over a key with a modifier of
    -- its own is the one the client answers for.
    test("a chord is the key with one modifier added, in the client's order", function()
        WithKit(nil, function(Kit)
            check(Kit.ChordOf("F6", "CTRL") == "CTRL-F6", Kit.ChordOf("F6", "CTRL"));
            check(Kit.ChordOf("SHIFT-F6", "ALT") == "ALT-SHIFT-F6", Kit.ChordOf("SHIFT-F6", "ALT"));
            check(Kit.ChordOf("ALT-F6", "SHIFT") == "ALT-SHIFT-F6", Kit.ChordOf("ALT-F6", "SHIFT"));
            check(not pcall(Kit.ChordOf, "ALT-F6", "ALT"), "a modifier the key already holds made a chord");
        end);
    end);

    -- The Self Cast Key on NONE is where only the focus chord exists.
    test("a chord a case reads, bound by somebody else, fails it and is named", function()
        shim.withCastKeys("NONE", "ALT", function()
            WithKit({ { action = "TOGGLEAUTORUN", keys = { "ALT-F6" } } }, function(Kit)
                Rebuild(F6);
                local free, why = Kit.CastChordsFree("F6", { "ALT" });
                check(free == false, "ALT-F6 read as free");
                check(tostring(why):find("ALT-F6 is bound to TOGGLEAUTORUN", 1, true), "the reason reads " .. tostring(why));
            end);
        end);
    end);

    -- **Only the chords the case reads.** The both-held chord is the tester's here, and the case asking
    -- about the self and focus chords has nothing riding on it.
    test("a chord the case does not read leaves it free", function()
        shim.withCastKeys("ALT", "SHIFT", function()
            WithKit({ { action = "TOGGLEAUTORUN", keys = { "ALT-SHIFT-F6" } } }, function(Kit)
                Rebuild(F6);
                local free, why = Kit.CastChordsFree("F6", { "ALT", "SHIFT" });
                check(free == true, "ALT-SHIFT-F6 took the case's chords: " .. tostring(why));
            end);
        end);
    end);

    -- The override stands in for the chord the client would hold for us: no interpreter runs here.
    test("a chord answering our own button is free", function()
        shim.withCastKeys("NONE", "ALT", function()
            WithKit(nil, function(Kit)
                Rebuild(F6);
                local ours = frames.newFrame("Frame");
                _G.SetOverrideBindingClick(ours, false, "ALT-F6", DebindPrivate.DefaultClickFrame:GetName(), "x");
                local free, why = Kit.CastChordsFree("F6", { "ALT" });
                _G.ClearOverrideBindings(ours);
                check(free == true, "our own chord read as taken: " .. tostring(why));
            end);
        end);
    end);

    -- **A rebuild that did not bind the key answers for the one before it**, so the chords are not
    -- asked of it.
    test("chords of a key the last rebuild did not bind are not answered for", function()
        WithKit(nil, function(Kit)
            check(not DebindPrivate.IsKeyOurs("F6"), "the rebuild bound F6, so this asks nothing");
            local free, why = Kit.CastChordsFree("F6", { "ALT" });
            check(free == false, "F6's chords read as free with F6 never bound");
            check(tostring(why):find("did not bind F6", 1, true), "the reason reads " .. tostring(why));
        end);
    end);

    test("a case starts where its declared keys are free, and fails naming the one that is not", function()
        WithKit({ { action = "TOGGLEAUTORUN", keys = { "F7" } } }, function(Kit)
            check(Kit.StartCase({ keys = { "F6" } }) == true, "a free F6 did not start");
            check(Kit.StartCase({}) == true, "a case with no keys did not start");
            local ready, why = Kit.StartCase({ keys = { "F6", "F7" } });
            check(ready == false, "a taken F7 started");
            check(tostring(why):find("F7 is bound to TOGGLEAUTORUN", 1, true), "the reason reads " .. tostring(why));
        end);
    end);

    test("a case reads its declared keys and the chords it asked about, and nothing else", function()
        WithKit(nil, function(Kit)
            local key, other = Kit.TEST_KEYS[1], Kit.TEST_KEYS[2];
            local chord = Kit.ChordOf(key, "ALT");
            check(Kit.StartCase({ keys = { key } }) == true, "the case did not start");
            check(Kit.KeyAnswer(key) == "", "a free " .. key .. " answered " .. tostring(Kit.KeyAnswer(key)));
            check(not pcall(Kit.KeyAnswer, chord), chord .. " was read before CastChordsFree asked about it");

            Rebuild({ { key = key, type = Constants.SPELL, value = 585, seq = 1 } });
            check(Kit.CastChordsFree(key, { "ALT" }) == true, chord .. " read as taken");
            local owner = frames.newFrame("Frame");
            _G.SetOverrideBindingClick(owner, false, chord, "OtherButton");
            local answer = Kit.KeyAnswer(chord);
            _G.ClearOverrideBindings(owner);
            check(answer == "CLICK OtherButton:LeftButton", chord .. " answered " .. tostring(answer));
            check(not pcall(Kit.KeyAnswer, Kit.ChordOf(key, "SHIFT")), "a chord nothing asked about was read");

            for _, refused in ipairs({ other, "CTRL-SHIFT-F11" }) do
                local ok, err = pcall(Kit.KeyAnswer, refused);
                check(not ok, refused .. " was read by a case that did not declare it");
                check(tostring(err):find(refused, 1, true), "refused with " .. tostring(err));
            end

            Kit.StartCase({});
            check(not pcall(Kit.KeyAnswer, key), key .. " was read by the next case, which declared nothing");
            check(not pcall(Kit.KeyAnswer, chord), chord .. " was read by the next case, which asked nothing");
        end);
    end);

    -- **A misspelled option declares nothing and says nothing**, so the case would start with its key
    -- never asked about.
    test("a case registered with an option the kit does not know, or keys that are not a list of keys, is refused", function()
        WithKit(nil, function(Kit)
            local run = function() end;
            check(not pcall(Kit.RegisterTest, "kitkeys: misspelled", { description = "", run = run, key = { "F6" } }),
                "an unknown option was taken");
            check(not pcall(Kit.RegisterTest, "kitkeys: not a list", { description = "", run = run, keys = "F6" }),
                "keys as a string was taken");
            check(not pcall(Kit.RegisterTest, "kitkeys: not keys", { description = "", run = run, keys = { 6 } }),
                "keys holding a number was taken");
            check(pcall(Kit.RegisterTest, "kitkeys: well formed", { description = "", run = run, keys = { "F6" } }),
                "a well formed case was refused");
        end);
    end);

    return T;
end
