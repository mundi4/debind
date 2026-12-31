-- **The beat pulled into the frame a state moved in, where the option asks for it**
-- (`BeatPull.lua`, `Rebuild.WatchList`).
--
-- Three things are asked. What the watcher is told to ask, one case for each kind of thing a
-- judgment column can read. What the plan wants of the manager. And the loop itself over rendered
-- frames: `frames.runFrame` runs every `OnUpdate` in the client's order, the shell's manager keeps
-- Blizzard's timer, and its pass is `Interp:beat()`, so "the key moved in the frame the unit died"
-- has an answer here.
--
-- What is **not** here: whether a pulled pass runs untainted. That shows only as a protected write
-- refused under a fight's lockdown, and nothing headless has one.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local restricted = require("restricted");

    local BeatPull = DebindPrivate.BeatPull;
    local WatchList = DebindPrivate.Rebuild.WatchList;
    local EXPR, MANUAL = Constants.SWITCH_MODES.EXPR, Constants.SWITCH_MODES.MANUAL;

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

    ---------------------------------------------------------------------------
    -- The watch list
    ---------------------------------------------------------------------------

    --- Judgment columns by key, as `Judgment.Build` makes them, from `{ kind, arg }` pairs.
    local function Columns(list)
        local columns = {};
        for _, pair in ipairs(list) do
            local kind, arg = pair[1], pair[2];
            local key = arg and (kind .. " " .. arg) or kind;
            columns[key] = { key = key, kind = kind, arg = arg };
        end
        return columns;
    end

    --- What a watch asks, as one string: its texts, then its units. A unit of a fixed token is
    --- there only for its place in the group (`%`). One whose token moves has `@` before it, `?`
    --- where it is classified, `%` where its place in the group is asked, and its words in braces.
    local function Asked(watch)
        local units = {};
        for _, unit in ipairs(watch.grouped) do
            units[#units + 1] = unit .. "%";
        end
        for _, unit in ipairs(watch.units) do
            units[#units + 1] = "@" .. unit.unit .. unit.suffix .. (unit.classify and "?" or "")
                .. (unit.grouped and "%" or "")
                .. (#unit.words > 0 and ("{" .. table.concat(unit.words, ",") .. "}") or "");
        end
        return table.concat(watch.texts, " | ") .. " || " .. table.concat(units, " ");
    end

    --- The classifying parse of a unit that is asked `exists`, written out here and not taken from
    --- the code that builds it.
    local function Parse(unit)
        local at = "[@" .. unit;
        return at .. ",noexists] 1; " .. at .. ",help,dead] 4; " .. at .. ",help] 2; " .. at .. ",harm,dead] 16; "
            .. at .. ",harm] 8; " .. at .. ",dead] 64; 32";
    end

    local SWITCHES = {
        ["$hand"] = { mode = MANUAL },
        ["$words"] = { mode = EXPR, expr = "[combat,@focus,harm][mod:shift,swimming][$hand,flyable][no$inner]" },
        ["$inner"] = { mode = EXPR, expr = "[@tanktarget,dead][nomounted,form:1][$words]" },
        ["$body"] = { mode = EXPR, expr = "[flying] yes [indoors]; [zzz:1]" },
        ["$bare"] = { mode = EXPR, expr = "[dead][@unitframe,help]" },
        ["$written"] = { mode = EXPR, expr = "[target=tank,exists][target=focus,harm]" },
        ["$asked"] = { mode = EXPR, expr = "[@party1,unithasvehicleui][@mouseover,noparty][raid][@tank,unithasvehicleui,dead][@custom1pet,zzz:2]" },
        ["$me"] = { mode = EXPR, expr = "[@player,exists]" },
        ["$press"] = { mode = EXPR, expr = "[@@,dead][@@target,harm][swimming]" },
        ["$odd"] = { mode = EXPR, expr = "[@tankpetpet,dead][@tankpettarget,dead]" },
    };

    -- One case for each row of what a column can read. The expectation is the rule: a word with an
    -- event on the manager or a wake of ours is not asked, and every other word is.
    for _, case in ipairs({
        { what = "the modifiers' kin the manager announces: stealth, the group, the form, the bonus bar",
            columns = { { "stealth" }, { "groups" }, { "forms" }, { "bonusbars" }, { "skyriding" } },
            asks = " || " },
        { what = "a target, a focus and a pet are asked how they are, and never who they are",
            columns = { { "unit", "target" }, { "unit", "focus" }, { "unit", "pet" } },
            asks = Parse("focus") .. " | " .. Parse("pet") .. " | " .. Parse("target") .. " || " },
        { what = "combat, for the tail of a fight only a pet is still in",
            columns = { { "combat" } }, asks = "[combat] || " },
        { what = "a mouseover, which has an event only where one appears",
            columns = { { "unit", "mouseover" } }, asks = Parse("mouseover") .. " || " },
        { what = "the pointed frame, by its unit, its type or its role",
            columns = { { "unit", "unitframe" } }, asks = " || @unitframe?" },
        { what = "the pointed frame's type alone",
            columns = { { "frameType" } }, asks = " || @unitframe" },
        { what = "the pointed frame's role alone",
            columns = { { "role" } }, asks = " || @unitframe" },
        { what = "flying", columns = { { "flying" } }, asks = "[flying] || " },
        { what = "flyable and advflyable are left to the zone events and the manager's own pass",
            columns = { { "flyable" }, { "advflyable" } }, asks = " || " },
        { what = "mounted, indoors and a known spell",
            columns = { { "mounted" }, { "indoors" }, { "known", "[known:Some Spell]" } },
            asks = "[indoors] | [known:Some Spell] | [mounted] || " },
        { what = "a switch set by hand moves on its own wake",
            columns = { { "switch", "$hand" } }, asks = " || " },
        { what = "an alias is asked how its unit is, by its token",
            columns = { { "unit", "tank" } }, asks = " || @tank?" },
        { what = "a unit's place in the party or the raid is asked of the unit, with no text",
            columns = { { "unitgroup", "targettarget" }, { "unitgroup", "healer" } },
            asks = " || targettarget% @healer%" },
        { what = "an alias asked how it is and where it is in the group is one unit",
            columns = { { "unit", "healer" }, { "unitgroup", "healer" } },
            asks = " || @healer?%" },
        { what = "the player is never asked exists, which a vehicle holds false",
            columns = { { "unit", "player" } },
            asks = "[@player,help,dead] 4; [@player,help] 2; [@player,harm,dead] 16; [@player,harm] 8; [@player,dead] 64; 32 || " },
        { what = "a replaced bar by its four words, and the pet battle by its own wake",
            columns = { { "bartakeover" } },
            asks = "[overridebar] | [possessbar] | [shapeshift] | [vehicleui] || " },
        { what = "a word the table does not name is asked",
            columns = { { "extrabar" } }, asks = "[extrabar] || " },
        { what = "a computed switch by the words of its expression, through the switches it reads",
            columns = { { "switch", "$words" } },
            asks = "[@focus,combat] | [@focus,harm] | [mounted] | [swimming] || @tanktarget{dead}" },
        { what = "only a bracket in a condition position is a condition, and an unknown word is asked",
            columns = { { "switch", "$body" } }, asks = "[flying] | [zzz:1] || " },
        { what = "a word with no unit is asked as it stands, and one on the pointed frame of the frame",
            columns = { { "switch", "$bare" } }, asks = "[dead] || @unitframe{help}" },
        { what = "a unit after target= is asked as written, an alias's name too",
            columns = { { "switch", "$written" } }, asks = "[@focus,harm] | [@tank,exists] || " },
        { what = "every word of a group is asked on the group's own unit",
            columns = { { "switch", "$asked" } },
            asks = "[@mouseover,party] | [@party1,unithasvehicleui] | [raid] || @custom1pet{zzz:2} @tank{dead,unithasvehicleui}" },
        { what = "an expression that asks the player exists is asked it, though a unit column never is",
            columns = { { "switch", "$me" } }, asks = "[@player,exists] || " },
        { what = "the press's own unit stays in a switch's text as written, and its words are asked on it",
            columns = { { "switch", "$press" } }, asks = "[@@,dead] | [@@target,harm] | [swimming] || " },
        { what = "an alias is one only where the composed text gets its token",
            columns = { { "switch", "$odd" } }, asks = "[@tankpetpet,dead] || @tankpettarget{dead}" },
        { what = "an alias in a unit column and in an expression is classified and asked the expression's words",
            columns = { { "unit", "tank" }, { "switch", "$asked" } },
            asks = "[@mouseover,party] | [@party1,unithasvehicleui] | [raid] || @custom1pet{zzz:2} @tank?{dead,unithasvehicleui}" },
    }) do
        test("the watch list: " .. case.what, function()
            local asked = Asked(WatchList(Columns(case.columns), SWITCHES));
            check(asked == case.asks, "asks\n  " .. asked .. "\nnot\n  " .. case.asks);
        end);
    end

    -- A Switch's conditional runs to about 1,100 letters, and nothing here may read only its head.
    test("the watch list reads a long expression to its last group", function()
        local groups = {};
        for i = 1, 130 do
            groups[i] = "[mod:alt]";
        end
        groups[#groups + 1] = "[swimming]";
        local expr = table.concat(groups);
        check(#expr > 1100, "the expression is only " .. #expr .. " letters");
        local asked = Asked(WatchList(Columns({ { "switch", "$long" } }), { ["$long"] = { mode = EXPR, expr = expr } }));
        check(asked == "[swimming] || ", "asks " .. asked);
    end);

    ---------------------------------------------------------------------------
    -- The loop, over rendered frames
    ---------------------------------------------------------------------------

    local GUID = "Player-1-BEATPULL";
    local interp;
    local manager = _G.SecureStateDriverManager;
    local passes = 0;

    -- Registered before the first rebuild, for the reason `eval_spec.lua` gives.
    local groupFrame = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
    DebindPrivate.RegisterFrame(groupFrame, "group");
    groupFrame:SetAttribute("unit", "party1");
    local targetFrame = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
    DebindPrivate.RegisterFrame(targetFrame, "target");
    targetFrame:SetAttribute("unit", "party1");

    -- The insecure side reads the world the restricted side reads. Before the first rebuild there is
    -- no interpreter, and the client's answer for an empty world is the shim's own.
    shim.world.conditionals = function(expr)
        if (interp) then
            return interp:parse(expr);
        end
        return "";
    end
    frames.managerPass = function()
        passes = passes + 1;
        interp:beat();
    end

    local seq = 0;
    local function action(t)
        seq = seq + 1;
        t.type = t.type or Constants.SPELL;
        t.value = t.value or (t.type == Constants.SPELL and 774 or nil);
        t.key = t.key or "F1";
        t.seq = seq;
        return t;
    end

    local function Tail(conditions)
        return { action({ conditions = conditions }), action({ type = Constants.GIVEBACK }) };
    end

    --- `computed` is the computed switches of the profile, by name, each its expression. The option
    --- is on unless `off`.
    local function Bind(actions, off, computed)
        local switches = { ["$s1"] = { mode = MANUAL } };
        for name, expr in pairs(computed or {}) do
            switches[name] = { mode = EXPR, expr = expr };
        end
        shim.world.spells[774] = { name = "Rejuvenation" };
        shim.world.bindings = {};
        shim.world.spellLoadEventSilent = nil;
        if (interp) then
            interp:resetState();
            interp:clearHoverSlot();
        end
        shim.world.units = { player = { id = "me", reaction = "help" } };
        groupFrame:SetAttribute("unit", "party1");
        _G.UnitGUID = function() return GUID; end
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = { updateKeysEveryFrame = not off or nil },
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = switches } } },
        };
        DebindPrivate.InitDB();
        local mark = frames.mark();
        check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        if (not interp) then
            interp = restricted.new(DebindPrivate, shim.world);
        else
            interp:replay(frames.since(mark));
        end
    end

    local function IsOurs(key)
        return (_G.GetBindingAction(key, true) or ""):sub(1, 6) == "CLICK ";
    end

    local function Frame()
        frames.runFrame(0.01);
    end

    --- Runs frames until the manager's own timer has just run out, so its next pass is a whole
    --- period of frames away: a key that moves in the one frame after this was not moved by it.
    local function Settle()
        for i = 1, 100 do
            local before = passes;
            Frame();
            if (i > 3 and passes > before) then
                Frame();
                if (passes == before + 1) then
                    return;
                end
            end
        end
        error("the manager's timer never settled", 2);
    end

    --- One frame, and how many passes ran in it.
    local function OneFrame()
        local before = passes;
        Frame();
        return passes - before;
    end

    test("a mouseover going away moves the key in that frame", function()
        Bind(Tail({ units = { mouseover = { reaction = Constants.REACTION_HELP } } }));
        check(BeatPull.Running(), "the watcher is not running with the option on");
        shim.world.units.mouseover = { id = "m", reaction = "help" };
        Settle();
        check(IsOurs("F1"), "F1 is not ours with a friendly mouseover -- bad premise");
        shim.world.units.mouseover = nil;
        check(OneFrame() == 1, "the frame the mouseover went away in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the mouseover went away");
        check(OneFrame() == 0, "a frame with nothing moved ran a pass");
    end);

    test("a unit dying moves the key in that frame", function()
        Bind(Tail({ units = { target = { dead = false } } }));
        shim.world.units.target = { id = "t", reaction = "harm" };
        Settle();
        check(IsOurs("F1"), "F1 is not ours with a living target -- bad premise");
        shim.world.units.target.dead = true;
        check(OneFrame() == 1, "the frame the target died in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the target died");
    end);

    test("the unit under a still cursor changing or going away moves the key in that frame", function()
        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }));
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        shim.world.units.party2 = { id = "p2", reaction = "harm" };
        interp:hoverEnter(groupFrame);
        check(BeatPull.Pointed() == groupFrame, "the insecure side does not know the pointed frame");
        Settle();
        check(IsOurs("F1"), "F1 is not ours on a friendly frame -- bad premise");

        -- The frame laid out again under the cursor: no enter, no leave.
        groupFrame:SetAttribute("unit", "party2");
        check(OneFrame() == 1, "the frame the unit changed in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the frame's unit turned hostile");

        groupFrame:SetAttribute("unit", "party1");
        check(OneFrame() == 1 and IsOurs("F1"), "the unit changing back did not take F1 in that frame");
        shim.world.units.party1 = nil;
        check(OneFrame() == 1, "the frame the unit went away in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the frame's unit went away");

        interp:hoverLeave(groupFrame);
        check(BeatPull.Pointed() == nil, "the insecure side still holds the frame the cursor left");
    end);

    -- The restricted side reads the frame's unit through `useparent-unit`, so the watcher has to.
    test("a frame that takes its unit from its parent is asked by that unit", function()
        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }));
        local parent = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
        parent:SetAttribute("unit", "party3");
        local child = frames.newFrame("Button", nil, parent, "SecureUnitButtonTemplate");
        child:SetAttribute("useparent-unit", true);
        local mark = frames.mark();
        DebindPrivate.RegisterFrame(child, "group");
        check(type(DebindPrivate.ccframes[child]) == "table", "the frame was not registered -- bad premise");
        frames.drainTimers();
        interp:replay(frames.since(mark));

        shim.world.units.party3 = { id = "p3", reaction = "help" };
        interp:hoverEnter(child);
        Settle();
        check(IsOurs("F1"), "F1 is not ours on a frame whose parent's unit is friendly -- bad premise");
        shim.world.units.party3.reaction = "harm";
        check(OneFrame() == 1, "the frame the parent's unit turned hostile in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the parent's unit turned hostile");
        interp:hoverLeave(child);
    end);

    -- The word left out of the watch: nothing pulls, and the manager's own pass judges it.
    test("flyable pulls nothing and is judged by the manager's own pass", function()
        Bind(Tail({ flyable = true }));
        Settle();
        check(not IsOurs("F1"), "F1 is ours where nothing can fly -- bad premise");
        interp.state.flyable = true;
        check(OneFrame() == 0, "flyable moving pulled a pass");
        check(not IsOurs("F1"), "F1 moved in the frame flyable moved");
        for _ = 1, 25 do
            Frame();
        end
        check(IsOurs("F1"), "the manager's own pass never judged flyable");
    end);

    -- A client that stops raising the event for a loaded spell: the pull does nothing, and the key
    -- is where it was before this file, on the manager's own pass.
    test("with no event raised the key still moves on the manager's own pass", function()
        Bind(Tail({ units = { mouseover = { reaction = Constants.REACTION_HELP } } }));
        shim.world.units.mouseover = { id = "m", reaction = "help" };
        Settle();
        check(IsOurs("F1"), "F1 is not ours with a friendly mouseover -- bad premise");
        shim.world.spellLoadEventSilent = true;
        shim.world.units.mouseover = nil;
        check(OneFrame() == 0, "a pass ran with no event raised");
        check(IsOurs("F1"), "F1 moved with no pass");
        for _ = 1, 25 do
            Frame();
        end
        check(not IsOurs("F1"), "the manager's own pass never let F1 go");
    end);

    -- **The watcher stands ahead of the manager within a frame only because it came to get its
    -- `OnUpdate` after the manager was shown.** Taken off and given back, it is ahead again.
    test("the watcher's pull is answered by the manager's OnUpdate of the same frame after a rebuild with no beat", function()
        Bind({ action({}) });
        check(not BeatPull.Running(), "the watcher runs with no beat");
        Bind(Tail({ units = { mouseover = { reaction = Constants.REACTION_HELP } } }));
        shim.world.units.mouseover = { id = "m", reaction = "help" };
        Settle();
        shim.world.units.mouseover = nil;
        check(OneFrame() == 1 and not IsOurs("F1"), "the pull was not answered in its own frame");
    end);

    ---------------------------------------------------------------------------
    -- Where the watcher runs
    ---------------------------------------------------------------------------

    test("the pull's event is on the manager only while a rebuild has a beat", function()
        Bind({ action({ conditions = { ["$s1"] = true } }), action({ type = Constants.GIVEBACK }) });
        check(not manager:IsEventRegistered(BeatPull.EVENT), "the event is on the manager with nothing measured on the beat");
        check(not BeatPull.Running(), "the watcher runs with nothing measured on the beat");
        Bind(Tail({ combat = true }));
        check(manager:IsEventRegistered(BeatPull.EVENT), "the event is not on the manager with a beat");
        check(BeatPull.Running(), "the watcher is not running with a beat");
        Bind({ action({}) });
        check(not manager:IsEventRegistered(BeatPull.EVENT), "the event stayed on the manager with no tail key");
        check(not BeatPull.Running(), "the watcher kept running with no tail key");
    end);

    --- Whether anything since `mark` wrote the manager's `updatetime`.
    local function WrotePeriod(mark)
        for _, e in ipairs(frames.since(mark)) do
            if (e.kind == "SetAttribute" and e.target == "SecureStateDriverManager" and e.name == "updatetime") then
                return true;
            end
        end
        return false;
    end

    test("the manager's period is written at neither value of the option", function()
        for _, off in ipairs({ false, true }) do
            local mark = frames.mark();
            Bind(Tail({ units = { mouseover = {} } }), off);
            check(not WrotePeriod(mark), "the rebuild wrote updatetime with the option " .. (off and "off" or "on"));
            check(manager:GetAttribute("updatetime") == nil,
                "the manager's period is " .. tostring(manager:GetAttribute("updatetime")));
        end
    end);

    test("with the option off nothing watches or pulls, and entering and leaving judge on the spot", function()
        Bind(Tail({ units = { mouseover = { reaction = Constants.REACTION_HELP } } }), true);
        check(not BeatPull.Running(), "the watcher runs");
        check(not manager:IsEventRegistered(BeatPull.EVENT), "the pull's event is on the manager");
        shim.world.units.mouseover = { id = "m", reaction = "help" };
        Settle();
        check(IsOurs("F1"), "F1 is not ours with a friendly mouseover -- bad premise");
        shim.world.units.mouseover = nil;
        check(OneFrame() == 0 and IsOurs("F1"), "the key moved in the frame the mouseover went away in");

        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }), true);
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        Settle();
        check(not IsOurs("F1"), "F1 is ours with no frame pointed -- bad premise");
        local before = passes;
        interp:hoverEnter(groupFrame);
        check(IsOurs("F1"), "entering a friendly frame did not take F1 on the spot");
        interp:hoverLeave(groupFrame);
        check(not IsOurs("F1"), "leaving the frame did not let F1 go on the spot");
        check(passes == before, "a pass ran between the enter and the leave");
    end);

    test("with the option on, entering and leaving write the slot only and the pulled beat judges in that frame", function()
        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }));
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        Settle();
        check(not IsOurs("F1"), "F1 is ours with no frame pointed -- bad premise");
        interp:hoverEnter(groupFrame);
        check(not IsOurs("F1"), "entering the frame judged on the spot");
        check(OneFrame() == 1, "the frame the cursor arrived in ran no pass");
        check(IsOurs("F1"), "F1 is not ours a frame after the cursor arrived on a friendly frame");
        interp:hoverLeave(groupFrame);
        check(IsOurs("F1"), "leaving the frame judged on the spot");
        check(OneFrame() == 1, "the frame the cursor left in ran no pass");
        check(not IsOurs("F1"), "F1 is still ours a frame after the cursor left");
    end);

    -- The hover bodies left the judging to the beat, and the unit's token is as it was: the frame is
    -- all that moved.
    test("with the option on, the cursor crossing onto another frame of the same unit is judged in that frame", function()
        Bind(Tail({ units = { unitframe = { frameTypes = Constants.FRAMETYPE_GROUP } } }));
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        interp:hoverEnter(groupFrame);
        Settle();
        check(IsOurs("F1"), "F1 is not ours on a group frame -- bad premise");
        interp:hoverLeave(groupFrame);
        interp:hoverEnter(targetFrame);
        local ran = OneFrame();
        local ours = IsOurs("F1");
        interp:hoverLeave(targetFrame);
        check(ran == 1, "the frame the cursor changed frames in ran no pass");
        check(not ours, "F1 is still ours a frame after the cursor crossed onto a target frame");
    end);

    -- **`setup_onleave` run with no leave behind it judges on the spot, at either value of the
    -- option**: nothing tells the watcher, so the slot-only form would leave the key where it was
    -- for a period. The boss watch and a cover coming off empty the slot this way.
    test("with the option on, the slot emptied with no leave lets the key go on the spot, and the same frame entered again takes it in that frame", function()
        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }));
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        interp:hoverEnter(groupFrame);
        Settle();
        check(IsOurs("F1"), "F1 is not ours on a friendly frame -- bad premise");
        local before = passes;
        interp:clearHoverSlot();
        check(passes == before and not IsOurs("F1"), "the slot emptied with no leave left F1 ours");

        -- No leave came, so the insecure side still holds the frame.
        check(BeatPull.Pointed() == groupFrame, "the insecure side let go of the frame -- bad premise");
        interp:hoverEnter(groupFrame);
        local ran = OneFrame();
        local ours = IsOurs("F1");
        interp:hoverLeave(groupFrame);
        check(ran == 1 and ours, "entering the frame again did not take F1 in that frame");
    end);

    test("with the option on, entering a frame that is no longer registered empties the slot on the spot", function()
        Bind(Tail({ units = { unitframe = { reaction = Constants.REACTION_HELP } } }));
        local gone = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
        gone:SetAttribute("unit", "party1");
        local mark = frames.mark();
        DebindPrivate.RegisterFrame(gone, "group");
        check(type(DebindPrivate.ccframes[gone]) == "table", "the frame was not registered -- bad premise");
        frames.drainTimers();
        interp:replay(frames.since(mark));
        -- The row goes as it does for a frame the addon stood down from, and the wrapper stays.
        interp.driverHandle:RunFor(restricted.handleFor(interp, gone), interp.driver:GetAttribute("DeinitFrame"));

        shim.world.units.party1 = { id = "p1", reaction = "help" };
        interp:hoverEnter(groupFrame);
        Settle();
        check(IsOurs("F1"), "F1 is not ours on a friendly frame -- bad premise");
        -- The cursor is on the other frame with no leave of the first.
        local before = passes;
        interp:hoverEnter(gone);
        local ours = IsOurs("F1");
        interp:hoverLeave(groupFrame);
        check(passes == before and not ours, "F1 stayed ours with the cursor on a frame that has no row");
    end);

    ---------------------------------------------------------------------------
    -- The watcher's own tick
    ---------------------------------------------------------------------------

    -- Handed straight to the watcher, with no rebuild: the question is what one tick sees.
    test("an alias's unit is asked by the token it stands on", function()
        Bind({ action({}) });
        shim.world.units.raid1 = { id = "r1", reaction = "help" };
        shim.world.units.raid2 = { id = "r2", reaction = "help" };
        local was = DebindPrivate.Units.tank;
        DebindPrivate.Units.tank = "raid1";
        BeatPull.Apply({ texts = {}, grouped = {}, units = {
            { unit = "tank", suffix = "", classify = true, grouped = true, words = {} },
        } });
        local ok, err = pcall(function()
            check(BeatPull.Ask() == false, "a tick with nothing moved says something moved");
            shim.world.units.raid1.dead = true;
            check(BeatPull.Ask() == true, "the alias's unit dying was not seen");
            check(BeatPull.Ask() == false, "the same answer moved twice");
            shim.world.units.raid1.inParty = true;
            check(BeatPull.Ask() == true, "the alias's unit joining the party was not seen");
            DebindPrivate.Units.tank = "raid2";
            check(BeatPull.Ask() == true, "the alias moving to a living unit was not seen");
            DebindPrivate.Units.tank = nil;
            check(BeatPull.Ask() == true, "the alias emptying was not seen");
        end);
        -- Whatever the checks said: a watcher left running here stands ahead of nothing a later
        -- case counts on.
        BeatPull.Apply(nil);
        DebindPrivate.Units.tank = was;
        check(ok, err);
        check(BeatPull.Ask() == false, "a watcher handed nothing still asks");
    end);

    -- A frame's type and role go with the frame, and nothing asked of its unit tells one frame's
    -- from another's.
    test("a token moving is a move with nothing asked of the unit", function()
        Bind({ action({}) });
        local was = DebindPrivate.Units.tank;
        DebindPrivate.Units.tank = "raid1";
        BeatPull.Apply({ texts = {}, grouped = {}, units = {
            { unit = "tank", suffix = "", classify = false, grouped = false, words = {} },
        } });
        local ok, err = pcall(function()
            check(BeatPull.Ask() == false, "a tick with nothing moved says something moved");
            DebindPrivate.Units.tank = "raid2";
            check(BeatPull.Ask() == true, "the token moving was not seen");
            check(BeatPull.Ask() == false, "the same token moved twice");
            DebindPrivate.Units.tank = nil;
            check(BeatPull.Ask() == true, "the token going away was not seen");
        end);
        BeatPull.Apply(nil);
        DebindPrivate.Units.tank = was;
        check(ok, err);
    end);

    -- **The watcher's parse is the beat's own, unit by unit** (`ClassifyPieces`, `UnitAsksExists`).
    -- `tank` is there when its token is, so neither side asks it `exists`, and a unit that goes
    -- with the token standing is a move the beat would not see either. An expression that writes
    -- `exists` is asked it, on the unit it names.
    test("an alias is asked exists only where the beat asks it", function()
        Bind({ action({}) });
        shim.world.units.raid1 = { id = "r1", reaction = "other" };
        shim.world.units.raid1target = { id = "r1t", reaction = "other" };
        local was = DebindPrivate.Units.tank;
        DebindPrivate.Units.tank = "raid1";
        BeatPull.Apply({ texts = {}, grouped = {}, units = {
            { unit = "tank", suffix = "", classify = true, grouped = false, words = {} },
        } });
        local ok, err = pcall(function()
            shim.world.units.raid1 = nil;
            check(BeatPull.Ask() == false, "tank was asked exists, which the beat does not ask it");
            BeatPull.Apply({ texts = {}, grouped = {}, units = {
                { unit = "tank", suffix = "target", classify = false, grouped = false, words = { "exists" } },
            } });
            shim.world.units.raid1target = nil;
            check(BeatPull.Ask() == true, "the tank's target going away was not seen");
        end);
        BeatPull.Apply(nil);
        DebindPrivate.Units.tank = was;
        check(ok, err);
    end);

    -- The composed text of a computed switch holds a raid slot no raid has for an alias with no
    -- unit (`COMPOSE_MACROTEXT_SNIPPET`), and a word that does not read its unit still moves there.
    test("a word on an alias with no unit is still asked", function()
        Bind({ action({}) });
        local was = DebindPrivate.Units.tank;
        DebindPrivate.Units.tank = nil;
        BeatPull.Apply({ texts = {}, grouped = {}, units = {
            { unit = "tank", suffix = "", classify = false, grouped = false, words = { "mounted" } },
        } });
        local ok, err = pcall(function()
            check(BeatPull.Ask() == false, "a tick with nothing moved says something moved");
            interp.state.mounted = true;
            check(BeatPull.Ask() == true, "mounting was not seen while the alias had no unit");
        end);
        BeatPull.Apply(nil);
        interp.state.mounted = false;
        DebindPrivate.Units.tank = was;
        check(ok, err);
    end);

    -- `[@player,party]` answers false whatever the player's group, and the beat's cell is read by
    -- the two calls, which answer true.
    test("a unit's place in the group is asked by the calls the beat makes", function()
        Bind({ action({}) });
        BeatPull.Apply({ texts = {}, grouped = { "player" }, units = {} });
        local ok, err = pcall(function()
            check(BeatPull.Ask() == false, "a tick with nothing moved says something moved");
            shim.world.units.player.inParty = true;
            check(BeatPull.Ask() == true, "the player coming into a party was not seen");
            shim.world.units.player.inRaid = true;
            check(BeatPull.Ask() == true, "the player coming into a raid was not seen");
            check(BeatPull.Ask() == false, "the same answer moved twice");
        end);
        BeatPull.Apply(nil);
        check(ok, err);
    end);

    -- 12.1 can turn a frame we registered into one that raises on a call from addon code. The
    -- watcher runs on every rendered frame and inside a rebuild (`BeatPull.Apply`).
    test("a pointed frame that raises when read is a frame with no unit", function()
        Bind({ action({}) });
        local frame = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
        frame.GetAttribute = function() error("forbidden", 0); end
        BeatPull.OnFrameEnter(frame);
        local ok, err = pcall(function()
            BeatPull.Apply({ texts = {}, grouped = {}, units = {
                { unit = "unitframe", suffix = "", classify = true, grouped = false, words = {} },
            } });
            check(BeatPull.Ask() == false, "a frame that cannot be read moved something");
        end);
        BeatPull.Apply(nil);
        BeatPull.OnFrameLeave(frame);
        check(ok, "reading the pointed frame raised: " .. tostring(err));
    end);

    -- A secret says this side cannot tell whether the unit is there, and the restricted side may
    -- still read it as there: the token stays, so what can be asked of the unit still is.
    test("a pointed frame's unit is dropped for a plain false and kept for a secret", function()
        Bind({ action({}) });
        shim.world.units.party1 = { id = "p1", reaction = "help" };
        local SECRET = {};
        local exists, secret = _G.UnitExists, rawget(_G, "issecretvalue");
        BeatPull.OnFrameEnter(groupFrame);
        BeatPull.Apply({ texts = {}, grouped = {}, units = {
            { unit = "unitframe", suffix = "", classify = false, grouped = false, words = {} },
        } });
        local ok, err = pcall(function()
            check(BeatPull.Ask() == false, "a tick with nothing moved says something moved");
            _G.issecretvalue = function(value) return value == SECRET; end
            _G.UnitExists = function() return SECRET; end
            check(BeatPull.Ask() == false, "a secret answer dropped the frame's unit");
            _G.UnitExists = function() return false; end
            check(BeatPull.Ask() == true, "the unit going away with its token standing was not seen");
        end);
        _G.UnitExists = exists;
        _G.issecretvalue = secret;
        BeatPull.Apply(nil);
        BeatPull.OnFrameLeave(groupFrame);
        check(ok, err);
    end);

    ---------------------------------------------------------------------------
    -- The watcher held against the beat
    ---------------------------------------------------------------------------

    -- **What the beat measures and what the watcher asks are written twice** (`BuildJudgeSnippet`,
    -- `Rebuild.WatchList`), and this is what holds the two together. Over a profile for each kind
    -- of judgment column, every piece of state this harness can change is changed alone, and back.
    -- Where the beat that follows lands a column in another cell, the watcher's tick has to have
    -- answered otherwise than the tick before, or the change is one `ANNOUNCED_FLIPS` names: an
    -- event on the manager brings its pass in, and the watcher is told to leave it.
    --
    -- **Its reach is the harness's.** Not changed here, because nothing headless can: a role
    -- changing on a unit that stays (the roster's own wake hands it over), a role-made alias's
    -- token (`tank`, `healer`: `custom1` and `custom2` stand for an alias that is asked `exists`
    -- and the pointed frame for one that is not), a secret answer to a caller outside the
    -- restricted environment, and the words the interpreter has no answer for (`swimming`,
    -- `unithasvehicleui` among them).
    do
        local HELP, GROUP_PARTY = Constants.REACTION_HELP, Constants.UNITGROUP_PARTY;
        local TOKENS = { "target", "focus", "mouseover", "pet", "party1", "party2", "raid1", "raid2", "raid1target" };

        local function UnitTail(unit, condition)
            return Tail({ units = { [unit] = condition } });
        end

        local PROFILES = {};
        local function Profile(name, actions, computed)
            PROFILES[#PROFILES + 1] = { name = name, actions = actions, computed = computed };
        end
        for _, unit in ipairs({ "target", "focus", "mouseover", "pet", "custom1", "custom2", "unitframe" }) do
            Profile("how " .. unit .. " is", UnitTail(unit, { reaction = HELP, dead = false }));
            Profile("where " .. unit .. " is in the group", UnitTail(unit, { group = GROUP_PARTY }));
        end
        Profile("how player is", UnitTail("player", { dead = false }));
        Profile("where player is in the group", UnitTail("player", { group = GROUP_PARTY }));
        Profile("the pointed frame's type", UnitTail("unitframe", { frameTypes = Constants.FRAMETYPE_GROUP }));
        Profile("the pointed frame's role", UnitTail("unitframe", { role = Constants.ROLE_TANK + Constants.ROLE_NONE }));
        for _, field in ipairs({ "combat", "stealth", "mounted", "indoors", "flyable", "advflyable", "flying",
            "skyriding", "extrabar" }) do
            Profile(field, Tail({ [field] = true }));
        end
        Profile("groups", Tail({ groups = Constants.GROUP_PARTY }));
        Profile("forms", Tail({ forms = 2 ^ 1 }));
        Profile("bonusbars", Tail({ bonusbars = 2 ^ 1 }));
        Profile("bartakeover", Tail({ bartakeover = Constants.BARTAKEOVER_REPLACED }));
        Profile("known", Tail({ known = "Some Spell" }));
        for _, expr in ipairs({
            "[@mouseover,dead]", "[@focus,exists]", "[@target,harm]", "[@target,party]", "[@player,raid]",
            "[@player,exists,nodead]", "[target=pet,help]", "[dead]", "[mounted,nocombat]", "[indoors][flying]",
            "[@custom1,harm]", "[@custom1,exists]", "[@custom1target,exists]", "[@custom2,nodead]",
            "[@custom1,mounted]", "[@unitframe,help]", "[@unitframe,exists]", "[@unitframe,party]",
            "[stealth][form:1]", "[mod:shift]", "[group:party]", "[channeling]",
        }) do
            Profile("a switch computed from " .. expr, Tail({ ["$c"] = true }), { ["$c"] = expr });
        end

        --- The state changed alone: `{ name, change }`, `change` answering what puts it back.
        local FLIPS = {};
        local function Flip(name, change)
            FLIPS[#FLIPS + 1] = { name = name, change = change };
        end
        local function Field(name, t, key, value)
            Flip(name, function()
                local owner = t();
                local was = owner[key];
                owner[key] = value;
                return function() owner[key] = was; end
            end);
        end
        local function Units() return shim.world.units; end
        for _, token in ipairs({ "player", "target", "focus", "mouseover", "pet", "party1", "raid1", "raid2", "raid1target" }) do
            local function Unit() return shim.world.units[token]; end
            if (token ~= "player") then
                Field(token .. " goes away", Units, token, nil);
            end
            Field(token .. " dies", Unit, "dead", true);
            Field(token .. " becomes a ghost", Unit, "ghost", true);
            Field(token .. " turns hostile", Unit, "reaction", "harm");
            Field(token .. " turns neutral", Unit, "reaction", "other");
            Field(token .. " comes into the party", Unit, "inParty", true);
            Field(token .. " comes into the raid", Unit, "inRaid", true);
        end
        local function State() return interp.state; end
        for _, word in ipairs({ "combat", "stealth", "extrabar", "vehiclebar", "overridebar", "shapeshiftbar",
            "mounted", "indoors", "outdoors", "flyable", "advflyable", "flying", "channeling" }) do
            Field(word, State, word, true);
        end
        Field("a pet battle", State, "petbattle", true);
        Flip("a possession", function()
            interp.state.vehiclebar, interp.state.possessbar = true, true;
            return function() interp.state.vehiclebar, interp.state.possessbar = false, false; end
        end);
        Field("form 1", State, "form", 1);
        Field("bonus bar 1", State, "bonusbar", 1);
        Field("bonus bar 5", State, "bonusbar", 5);
        Field("a party", State, "group", "party");
        Field("a raid", State, "group", "raid");
        Field("bar page 2", State, "actionBarPage", 2);
        Field("shift held", function() return shim.world.modifiers; end, "SHIFT", true);
        Field("a spell learnt", function() return interp.state.known; end, "Some Spell", true);
        for _, alias in ipairs({ "custom1", "custom2" }) do
            Flip(alias .. " moves to another unit", function()
                local was = interp.env.UnitAliasMap[alias];
                interp:setCustomTarget(alias, "raid2");
                return function() interp:setCustomTarget(alias, was); end
            end);
            Flip(alias .. " is emptied", function()
                local was = interp.env.UnitAliasMap[alias];
                interp:setCustomTarget(alias, nil);
                return function() interp:setCustomTarget(alias, was); end
            end);
        end
        Flip("the frame under the cursor gets another unit", function()
            groupFrame:SetAttribute("unit", "party2");
            return function() groupFrame:SetAttribute("unit", "party1"); end
        end);
        Flip("the cursor leaves the frame", function()
            interp:hoverLeave(groupFrame);
            return function() interp:hoverEnter(groupFrame); end
        end);

        --- The changes an event on the manager announces, which the watcher leaves to it
        --- (`ANNOUNCED` in `WatchList.lua`), the two words left to the zone events (`TOO_DEAR`), and
        --- the pet battle, which the beat does not measure: its cell is pushed where it starts and
        --- ends.
        local ANNOUNCED_FLIPS = {
            ["stealth"] = "UPDATE_STEALTH", ["form 1"] = "UPDATE_SHAPESHIFT_FORM",
            ["bonus bar 1"] = "UPDATE_BONUS_ACTIONBAR", ["bonus bar 5"] = "UPDATE_BONUS_ACTIONBAR",
            ["a party"] = "GROUP_ROSTER_UPDATE", ["a raid"] = "GROUP_ROSTER_UPDATE",
            ["bar page 2"] = "ACTIONBAR_PAGE_CHANGED", ["shift held"] = "MODIFIER_STATE_CHANGED",
            ["flyable"] = "the zone events", ["advflyable"] = "the zone events",
            ["a pet battle"] = "SetPetBattle",
        };

        --- Every unit there and alive, with `reaction` towards the player.
        local function Stand(reaction)
            shim.world.units.player.reaction = reaction;
            for _, token in ipairs(TOKENS) do
                shim.world.units[token] = { id = token, reaction = reaction };
            end
            interp:setCustomTarget("custom1", "raid1");
            interp:setCustomTarget("custom2", "raid1");
            interp:hoverEnter(groupFrame);
            interp:beat();
            BeatPull.Ask();
        end

        for _, profile in ipairs(PROFILES) do
            test("the watcher sees what moves the beat: " .. profile.name, function()
                Bind(profile.actions, nil, profile.computed);
                check(BeatPull.Running(), "the watcher is not running -- bad premise");
                local J = interp.env.Judge;
                local movedOnce, missed = false, {};
                --- One change, `back` where it is the change undone.
                local function Step(base, name, fn)
                    local generation = J.generation;
                    local result = fn();
                    local asked = BeatPull.Ask();
                    interp:beat();
                    if (J.generation ~= generation) then
                        movedOnce = true;
                        if (not asked and not ANNOUNCED_FLIPS[name:gsub(", undone$", "")]) then
                            missed[#missed + 1] = name .. " (" .. base .. ")";
                        end
                    end
                    return result;
                end
                local ok, err = pcall(function()
                    -- A unit that is neither friend nor foe is one whose going away the
                    -- classifying parse of a unit never asked `exists` cannot tell.
                    for _, base in ipairs({ "help", "other" }) do
                        Stand(base);
                        for _, flip in ipairs(FLIPS) do
                            local back = Step(base, flip.name, flip.change);
                            Step(base, flip.name .. ", undone", back);
                        end
                    end
                end);
                interp:hoverLeave(groupFrame);
                interp:setCustomTarget("custom1", nil);
                interp:setCustomTarget("custom2", nil);
                check(ok, err);
                check(movedOnce, "no change moved a cell, so nothing was asked of the watcher -- bad premise");
                check(#missed == 0, "the beat moved a cell and the watcher's tick answered as before, on: "
                    .. table.concat(missed, "; "));
            end);
        end
    end

    ---------------------------------------------------------------------------
    -- The plan
    ---------------------------------------------------------------------------

    local function PlanFor(actions, off)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = { updateKeysEveryFrame = not off or nil },
            layers = { account = { GENERAL = { [0] = actions } } },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = { ["$s1"] = { mode = MANUAL } } } } },
        };
        DebindPrivate.InitDB();
        return DebindPrivate.BuildBindingPlan(DebindPrivate.CollectBindingContext());
    end

    --- true or false as the plan asks for the event to go on or come off, nil where it does not
    --- name it.
    local function Registers(plan, name)
        for i = 1, #plan.events do
            if (plan.events[i].name == name) then
                return plan.events[i].register;
            end
        end
        return nil;
    end

    test("the plan wants the pull only with a beat and the option on", function()
        for _, case in ipairs({
            { what = "a beat with the option on", actions = Tail({ mounted = true }), watch = true, event = true },
            { what = "no tail key", actions = { action({}) }, watch = false, event = false },
            { what = "a tail the beat measures nothing for",
                actions = { action({ conditions = { ["$s1"] = true } }), action({ type = Constants.GIVEBACK }) },
                watch = false, event = false },
            { what = "a beat with the option off", actions = Tail({ mounted = true }), off = true, watch = false, event = false },
        }) do
            local plan = PlanFor(case.actions, case.off);
            check((plan.watch ~= nil) == case.watch, case.what .. ": the watch is " .. tostring(plan.watch));
            check(Registers(plan, BeatPull.EVENT) == case.event,
                case.what .. ": the event is " .. tostring(Registers(plan, BeatPull.EVENT)));
        end
        local plan = PlanFor(Tail({ mounted = true }));
        check(plan.updatetime == nil, "the plan carries a period of " .. tostring(plan.updatetime));
        check(Asked(plan.watch) == "[mounted] || ", "the plan's watch asks " .. Asked(plan.watch));
    end);

    ---------------------------------------------------------------------------
    -- The hook that tells the insecure side the pointed frame
    ---------------------------------------------------------------------------

    -- Another addon wrapping over us has every wrapper taken off and put back, ours last. A hook
    -- sitting over one of those wrappers goes with it.
    test("the pointed frame is still told after another addon wrapped over us", function()
        local frame = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
        local mark = frames.mark();
        DebindPrivate.RegisterFrame(frame, "group");
        check(type(DebindPrivate.ccframes[frame]) == "table", "the frame was not registered -- bad premise");
        -- Whatever the registration left for the next tick is done before they wrap.
        frames.drainTimers();
        interp:replay(frames.since(mark));
        local theirs = frames.newFrame("Frame", nil, nil, "SecureHandlerBaseTemplate");
        mark = frames.mark();
        SecureHandlerWrapScript(frame, "OnEnter", theirs, "-- theirs");
        SecureHandlerWrapScript(frame, "OnLeave", theirs, "-- theirs");
        frames.drainTimers();
        interp:replay(frames.since(mark));
        check(frames.wrapperChain(frame, "OnEnter")[1].header == DebindPrivate.BindingDriver,
            "ours is not back on top -- bad premise");
        interp:hoverEnter(frame);
        check(BeatPull.Pointed() == frame, "entering the frame told the insecure side nothing");
        interp:hoverLeave(frame);
        check(BeatPull.Pointed() == nil, "leaving the frame told the insecure side nothing");
    end);

    return T;
end
