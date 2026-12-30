-- **The boss frames 12.2.0 brought, and the covers that stand in for one created during a fight.**
--
-- The client makes these frames in a pool inside `BossFrameContainer`, usually the first time a boss
-- appears, which is after the lockdown. Nothing of ours can be wrapped on a frame then, so a button
-- registered before the fight is put over it from the restricted side (`BossFrameCovers.lua`).
--
-- The container here is a stand-in that hands its frames out the way `CompactUnitFrameContainer.lua`
-- does: every refresh gives all of them back and takes them again in boss order, old frames first. What
-- it cannot show is the client's: that a secure button really lands on a frame made in a fight.

return function(DebindPrivate)
    local Constants = DebindPrivate.Constants;
    local L = DebindPrivate.L;
    local shim = require("wow_shim");
    local frames = require("wow_frames");
    local restricted = require("restricted");

    local T = { passed = 0, failures = {} };

    local GUID = "Player-1-BOSSCOVERS";
    local interp;
    local container;
    local said = {};
    DebindPrivate.DisplayMessage = function(message) said[#said + 1] = message; end;

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    local function equal(got, want, msg)
        if (got ~= want) then
            error(msg .. ": " .. tostring(got) .. ", not " .. tostring(want), 2);
        end
    end

    ---------------------------------------------------------------------------
    -- The client's half
    ---------------------------------------------------------------------------

    --- Runs `fn`, then hands the restricted side what it sent there.
    local function Crossing(fn, ...)
        local mark = frames.mark();
        fn(...);
        if (interp) then
            interp:replay(frames.since(mark));
        end
    end

    local function Container()
        local frame = frames.newFrame("Frame", "BossFrameContainer", _G.UIParent);
        frame.pool = {};
        -- Protected only through its children, so not at all while it has none.
        function frame:IsProtected()
            return #self.__children > 0, false;
        end
        return frame;
    end

    --- One `RefreshMembers`: `bosses` are the tokens' numbers in order, and `order` says which pool frame
    --- each gets where that is not the first, the second and so on.
    local function Refresh(bosses, order)
        for _, frame in ipairs(container.pool) do
            frame:Hide();
        end
        for i, boss in ipairs(bosses) do
            local frame = container.pool[order and order[i] or i];
            if (not frame) then
                frame = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
                frame.ignoreCUFNameRequirement = true;
                container.pool[#container.pool + 1] = frame;
            end
            frame:Show();
            frame:SetAttribute("unit", "boss" .. boss);
            frame:RegisterForClicks("AnyUp");
            Crossing(_G.CompactUnitFrame_SetUpFrame, frame);
        end
        container:SetShown(#bosses > 0);
    end

    local function Exist(...)
        shim.world.units = { party1 = { id = "friend", reaction = "help" } };
        for _, boss in ipairs({ ... }) do
            shim.world.units["boss" .. boss] = { id = "boss" .. boss, reaction = "harm" };
        end
    end

    --- The bosses there are, in the world and in the container both.
    local function Engage(...)
        Exist(...);
        Refresh({ ... });
    end

    local function StartFight()
        shim.world.inCombat = true;
    end

    local function EndFight()
        shim.world.inCombat = false;
        Crossing(function()
            check(frames.fireEvent("PLAYER_REGEN_ENABLED") > 0, "nothing is listening for PLAYER_REGEN_ENABLED");
        end);
    end

    local function SetLegacy(on)
        shim.world.cvars.useLegacyBossFrames = on;
        Crossing(frames.fireEvent, "CVAR_UPDATE", "useLegacyBossFrames", on and "1" or "0");
    end

    ---------------------------------------------------------------------------
    -- What came of it
    ---------------------------------------------------------------------------

    --- Our covers: the unit buttons that read their unit off whatever they are put on.
    local function Covers()
        local covers = {};
        for frame in pairs(DebindPrivate.blizzardFrames) do
            if (frame:GetAttribute("useparent-unit")) then
                covers[#covers + 1] = frame;
            end
        end
        return covers;
    end

    local function Watches()
        local n = 0;
        for frame in pairs(frames.unitWatched) do
            if ((frame:GetAttribute("unit") or ""):find("^boss%d+$")) then
                n = n + 1;
            end
        end
        return n;
    end

    --- The one cover on a frame, or nil. More than one is a failure of its own.
    local function CoverOn(frame)
        local found;
        for _, cover in ipairs(Covers()) do
            if (cover:GetParent() == frame) then
                check(not found, "two covers on one frame");
                found = cover;
            end
        end
        if (found) then
            check(found:IsShown(), "the cover on the frame is hidden");
            check(found.__over == frame, "the cover is not sized over the frame it is on");
        end
        return found;
    end

    local function UnitOf(frame)
        return restricted.handleFor(interp, frame):GetEffectiveAttribute("unit");
    end

    local function Row(frame)
        return interp.env.ccframes[restricted.handleFor(interp, frame)];
    end

    local function Slot()
        local row = interp.env.States.unitframe;
        return row and row.frame and row.frame.__frame or nil;
    end

    ---------------------------------------------------------------------------
    -- Setting up
    ---------------------------------------------------------------------------

    local seq = 0;
    local function action(t)
        seq = seq + 1;
        t.type = t.type or Constants.SPELL;
        t.value = t.value or 585;
        t.seq = seq;
        return t;
    end

    local function OnFrame(condition)
        return { units = { unitframe = condition } };
    end

    --- A click-cast binding a boss frame answers to.
    local function ClickCast()
        return { action({ key = "BUTTON2", unit = "unitframe",
            conditions = OnFrame({ reaction = Constants.REACTION_HARM }) }) };
    end

    local function Bind(actions, options)
        _G.DebindVars = {
            dbver = Constants.DB_VERSION,
            options = options,
            layers = {
                account = { GENERAL = { [0] = actions } },
                [GUID] = { [Constants.PLAYER_CLASS] = {} },
            },
            characters = { [GUID] = { switches = {} } },
            migrated = {},
            switches = { account = { GENERAL = { [0] = {} } } },
        };
        DebindPrivate.InitDB();
        Crossing(function()
            check(DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true) == true, "the rebuild declined");
        end);
        if (not interp) then
            interp = restricted.new(DebindPrivate, shim.world);
        end
    end

    local loggedIn;

    --- Every case starts out of a fight, with an empty container of its own and a click-cast binding.
    local function test(name, fn)
        local ok, err = pcall(function()
            shim.world.inCombat = false;
            shim.world.spells[585] = { name = "Smite" };
            shim.world.cvars.useLegacyBossFrames = false;
            Exist();
            container = Container();
            _G.BossFrameContainer = container;
            Bind(ClickCast());
            if (not loggedIn) then
                loggedIn = true;
                Crossing(function()
                    check(frames.fireEvent("PLAYER_LOGIN") > 0, "nothing is listening for PLAYER_LOGIN");
                end);
            end
            EndFight();
            interp:unitWatchTick();
            interp:clearHoverSlot();
            wipe(said);
            fn();
        end);
        shim.world.inCombat = false;
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    ---------------------------------------------------------------------------
    -- A frame met outside a fight
    ---------------------------------------------------------------------------

    test("a frame of the container is registered as a boss frame", function()
        Engage(1);
        local row = DebindPrivate.ccframes[container.pool[1]];
        check(type(row) == "table", "no row: " .. tostring(row));
        equal(row.frameType, Constants.FRAMETYPE_BOSS, "the kind");
        equal(row.ownEdge, "up", "the edge its own action runs on");
        check(Row(container.pool[1]), "the restricted side has no row for it");
    end);

    -- The nameplate unit frame carries the same mark, and asking it for anything can raise.
    test("a compact frame outside the container is left alone, whatever it answers", function()
        local elsewhere = frames.newFrame("Button", nil, _G.UIParent, "SecureUnitButtonTemplate");
        elsewhere.ignoreCUFNameRequirement = true;
        _G.CompactUnitFrame_SetUpFrame(elsewhere);
        equal(DebindPrivate.ccframes[elsewhere], nil, "one outside the container");

        local nameplate = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
        nameplate.ignoreCUFNameRequirement = true;
        nameplate.GetParent = function() error("calling 'GetParent' on bad self"); end;
        _G.CompactUnitFrame_SetUpFrame(nameplate);
        equal(DebindPrivate.ccframes[nameplate], nil, "one that raises");
    end);

    test("a frame of the container is not registered with boss frames off in the settings", function()
        Bind(ClickCast(), { frameBlacklist = { blizzard = { boss = false }, addons = {} } });
        Engage(1);
        equal(DebindPrivate.ccframes[container.pool[1]], nil, "the row");
    end);

    ---------------------------------------------------------------------------
    -- When there are covers at all
    ---------------------------------------------------------------------------

    test("a cover is one of Blizzard's boss frames to us, and its menu is its own", function()
        Bind(ClickCast(), { frameBlacklist = { blizzard = {}, addons = {}, other = false } });
        local covers = Covers();
        equal(#covers, 5, "covers");
        for _, cover in ipairs(covers) do
            local row = DebindPrivate.ccframes[cover];
            check(type(row) == "table", "a cover was refused");
            equal(row.frameType, Constants.FRAMETYPE_BOSS, "the kind");
            equal(row.ownEdge, "up", "the edge");
            equal(Row(cover).ownEdge, "up", "the edge on the restricted side");
            equal(cover:GetAttribute("*type1"), "target", "*type1");
            equal(cover:GetAttribute("*type2"), "togglemenu", "*type2");
            -- A function an addon wrote taints the menu, and on a boss it dies with a Lua error.
            equal(cover:GetAttribute("menu-function"), nil, "menu-function");
            equal(cover:GetAttribute("unit"), nil, "a unit of its own");
            check(cover.__propagatesMotion, "the pointer does not reach the frame under the cover");
            check(not cover:IsShown(), "a cover is shown before any boss");
            check(cover:GetParent() ~= container, "a cover is a child of the container, which lays its children out");
        end
    end);

    --- `off` for each reason there may be nothing to do.
    test("no watch runs where nothing could reach a boss frame", function()
        equal(Watches(), 5, "setup: watches with a click-cast binding");

        Bind(ClickCast(), { frameBlacklist = { blizzard = { boss = false }, addons = {} } });
        equal(Watches(), 0, "boss frames off in the settings");
        Bind(ClickCast());
        equal(Watches(), 5, "and on again");

        _G.BossFrameContainer = nil;
        Bind(ClickCast());
        equal(Watches(), 0, "a client without the container");
        _G.BossFrameContainer = container;

        local GROUP = Constants.FRAMETYPE_GROUP;
        for _, case in ipairs({
            { "nothing bound", {}, 0 },
            { "a key that reads no frame", { action({ key = "F1" }) }, 0 },
            { "a click-cast on group frames alone",
                { action({ key = "BUTTON2", conditions = OnFrame({ frameTypes = GROUP }) }) }, 0 },
            { "a click-cast on group and boss frames",
                { action({ key = "BUTTON2",
                    conditions = OnFrame({ frameTypes = GROUP + Constants.FRAMETYPE_BOSS }) }) }, 5 },
            { "a mouse button with no word on frames", { action({ key = "BUTTON3" }) }, 5 },
            { "a key at the pointed unit", { action({ key = "F1", unit = "unitframe" }) }, 5 },
            { "a key that wants a boss frame",
                { action({ key = "F1", conditions = OnFrame({ frameTypes = Constants.FRAMETYPE_BOSS }) }) }, 5 },
            { "a key that wants no frame", { action({ key = "F1", conditions = OnFrame({ exists = false }) }) }, 5 },
            { "a body that names the pointed unit",
                { action({ type = Constants.MACROTEXT, key = "F1", value = "/cast [@unitframe] Smite" }) }, 5 },
            { "a custom target set from the pointed unit",
                { action({ type = Constants.SETCUSTOM, key = "F1", value = 1 }) }, 5 },
        }) do
            Bind(case[2]);
            equal(Watches(), case[3], case[1]);
        end
    end);

    test("no cover is made on a client whose boss frames are the old ones", function()
        SetLegacy(true);
        equal(Watches(), 0, "the watches as the setting moves");
        SetLegacy(false);
        equal(Watches(), 5, "and as it moves back");
    end);

    test("the setting moving in a fight is followed when the fight ends", function()
        StartFight();
        local mark = frames.mark();
        SetLegacy(true);
        equal(#frames.since(mark), 0, "crossings during the lockdown");
        EndFight();
        equal(Watches(), 0, "after the fight");
        StartFight();
        SetLegacy(false);
        equal(Watches(), 0, "in the next one");
        EndFight();
        equal(Watches(), 5, "after that");
    end);

    ---------------------------------------------------------------------------
    -- Covering
    ---------------------------------------------------------------------------

    test("a frame made in a fight is covered, and the cover follows its unit", function()
        StartFight();
        Engage(1);
        local frame = container.pool[1];
        equal(DebindPrivate.ccframes[frame], nil, "setup: registered in a fight");
        interp:unitWatchTick();

        local cover = CoverOn(frame);
        check(cover, "nothing covers it");
        check(cover:GetFrameLevel() > frame:GetFrameLevel(), "the cover is under the frame");
        equal(UnitOf(cover), "boss1", "the cover's unit");
        frame:SetAttribute("unit", "boss4");
        equal(UnitOf(cover), "boss4", "after the container moved the frame to another boss");
    end);

    -- The container gives every frame back and takes them again in boss order, old frames first. The new
    -- frame is then the last boss's, whose own watch has nothing to say.
    test("a new frame that went to a boss already there is covered", function()
        for _, backwards in ipairs({ false, true }) do
            container = Container();
            _G.BossFrameContainer = container;
            Bind(ClickCast());
            StartFight();
            Engage(1, 3);
            interp:unitWatchTick(backwards);
            interp:unitWatchTick(backwards);
            Engage(1, 2, 3);
            interp:unitWatchTick(backwards);
            equal(container.pool[3]:GetAttribute("unit"), "boss3", "setup: whose the new frame is");
            for i = 1, 3 do
                check(CoverOn(container.pool[i]), "frame " .. i .. " is not covered, backwards " .. tostring(backwards));
            end
            Exist();
            EndFight();
            interp:unitWatchTick();
        end
    end);

    test("a frame that comes some ticks after its boss is covered", function()
        StartFight();
        Exist(1);
        for _ = 1, 3 do interp:unitWatchTick(); end
        Refresh({ 1 });
        interp:unitWatchTick();
        check(CoverOn(container.pool[1]), "nothing covers it");
    end);

    test("a container that is empty or hidden is asked again on the next tick", function()
        StartFight();
        Exist(1);
        -- No child yet, so it is not protected, and asking it whether it is shown would raise.
        interp:unitWatchTick();
        interp:unitWatchTick();
        Refresh({ 1 });
        container:Hide();
        interp:unitWatchTick();
        equal(CoverOn(container.pool[1]), nil, "in a hidden container");
        container:Show();
        interp:unitWatchTick();
        check(CoverOn(container.pool[1]), "nothing covers it once the container shows");
    end);

    test("a watch rests once every boss has a frame", function()
        StartFight();
        Engage(1);
        for _ = 1, 3 do interp:unitWatchTick(); end
        for frame in pairs(frames.unitWatched) do
            check(frame:GetAttribute("state-unitexists") ~= "again",
                tostring(frame:GetAttribute("unit")) .. " is still asking");
        end
    end);

    test("a frame we registered, refused or stepped off is not covered", function()
        Engage(1, 2);
        local registered, stood = container.pool[1], container.pool[2];
        check(DebindPrivate.ccframes[registered] and DebindPrivate.ccframes[stood], "setup: registered");

        -- An engine that answers our wrap by wrapping over it, which is what steps us off.
        local theirs = frames.newFrame("Frame", nil, nil, "SecureHandlerBaseTemplate");
        local wrap = _G.SecureHandlerWrapScript;
        local answering;
        _G.SecureHandlerWrapScript = function(frame, script, header, ...)
            wrap(frame, script, header, ...);
            if (frame == stood and header == DebindPrivate.BindingDriver and not answering) then
                answering = true;
                _G.SecureHandlerWrapScript(frame, script, theirs, "-- theirs, on top again");
            end
        end;
        Crossing(_G.SecureHandlerWrapScript, stood, "OnEnter", theirs, "-- theirs");
        _G.SecureHandlerWrapScript = wrap;
        equal(DebindPrivate.ccframes[stood], false, "setup: stood down");
        equal(Row(stood), false, "the restricted side's row of a frame we stepped off");

        -- One refused outside a fight.
        local refused = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
        refused.ignoreCUFNameRequirement = true;
        refused.IsAnchoringRestricted = function() return true; end;
        container.pool[3] = refused;
        Engage(1, 2, 3);
        equal(DebindPrivate.ccframes[refused], false, "setup: refused");
        equal(Row(refused), false, "the restricted side's row of a frame we refused");

        StartFight();
        interp:unitWatchTick();
        interp:unitWatchTick();
        for i = 1, 3 do
            equal(CoverOn(container.pool[i]), nil, "the cover on frame " .. i);
        end
    end);

    test("a frame refused in a fight is known as refused by the next one", function()
        StartFight();
        local refused = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
        refused.ignoreCUFNameRequirement = true;
        refused.IsAnchoringRestricted = function() return true; end;
        container.pool[1] = refused;
        local mark = frames.mark();
        Engage(1);
        equal(DebindPrivate.ccframes[refused], false, "setup: refused");
        for _, call in ipairs(frames.since(mark)) do
            check(call.kind ~= "SetFrameRef" and call.kind ~= "Execute", call.kind .. " during the lockdown");
        end
        Exist();
        EndFight();
        equal(Row(refused), false, "the restricted side's row");
        interp:unitWatchTick();
        interp:unitWatchTick();
        StartFight();
        Engage(1);
        interp:unitWatchTick();
        equal(CoverOn(refused), nil, "the cover on it");
    end);

    ---------------------------------------------------------------------------
    -- A frame nobody may touch
    ---------------------------------------------------------------------------

    -- `SecureHandlerSetFrameRef` raises on one, and that would be the end of the registration or of the
    -- rebuild it was called from.
    test("a constrained frame is never handed to the driver", function()
        local handed = {};
        local hand = _G.SecureHandlerSetFrameRef;
        _G.SecureHandlerSetFrameRef = function(header, label, frame)
            if (frame.HasAccessConstraints and frame:HasAccessConstraints()) then
                handed[#handed + 1] = label;
            end
            hand(header, label, frame);
        end;
        local ok, err = pcall(function()
            local refused = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
            refused.ignoreCUFNameRequirement = true;
            refused.IsForbidden = function() return true; end;
            refused.HasAccessConstraints = function() return true; end;
            container.pool[1] = refused;
            Engage(1);
            equal(DebindPrivate.ccframes[refused], false, "setup: refused");

            container = Container();
            container.HasAccessConstraints = function() return true; end;
            _G.BossFrameContainer = container;
            Bind(ClickCast());
            equal(Watches(), 0, "watches on a container nobody may touch");
        end);
        _G.SecureHandlerSetFrameRef = hand;
        check(ok, err);
        equal(table.concat(handed, ", "), "", "handed over");
    end);

    -- **The client marks every frame an execution has touched as forbidden** once a body calls a method
    -- on a constrained one. The driver among them would take every binding down with it.
    test("a container constrained in a fight costs the driver nothing", function()
        StartFight();
        Engage(1);
        interp:unitWatchTick();
        container.HasAccessConstraints = function() return true; end;
        Engage(1, 2);
        local ok = pcall(interp.unitWatchTick, interp);
        check(not ok, "setup: the sweep did not reach the container");
        check(not interp.driver:IsForbidden(), "the driver went down with it");
        container.HasAccessConstraints = nil;
        -- The watch and what it touched are forbidden from here on, which no later case is about.
        for frame in pairs(interp.handles) do
            frame.__forbidden = nil;
        end
    end);

    ---------------------------------------------------------------------------
    -- After the fight
    ---------------------------------------------------------------------------

    test("the covers come off after the fight, the frames are registered, and the covers go on again", function()
        for fight = 1, 3 do
            StartFight();
            local bosses = {};
            for i = 1, fight + 2 do bosses[i] = i; end
            Engage(unpack(bosses));
            interp:unitWatchTick();
            for i = 1, #bosses do
                local covered = CoverOn(container.pool[i]) ~= nil;
                equal(covered, fight == 1 or i == #bosses, "fight " .. fight .. ", a cover on frame " .. i);
            end
            Exist();
            Refresh({});
            EndFight();
            interp:unitWatchTick();
            interp:unitWatchTick();
            for i = 1, #bosses do
                equal(CoverOn(container.pool[i]), nil, "after fight " .. fight .. ", the cover on frame " .. i);
                check(DebindPrivate.ccframes[container.pool[i]], "frame " .. i .. " is not registered");
                check(Row(container.pool[i]), "frame " .. i .. " has no row on the restricted side");
            end
            for _, cover in ipairs(Covers()) do
                check(not cover:IsShown(), "a cover stays shown after the fight");
            end
        end
    end);

    test("the hover slot is let go with the cover it held, and only then", function()
        StartFight();
        Engage(1);
        interp:unitWatchTick();
        local cover = CoverOn(container.pool[1]);
        interp:hoverEnter(cover);
        equal(Slot(), cover, "setup: the slot");
        equal(interp.env.UnitAliasMap.unitframe, "boss1", "setup: the pointed unit");
        EndFight();
        equal(Slot(), nil, "the slot after the fight");
        equal(interp.env.UnitAliasMap.unitframe, nil, "the pointed unit after the fight");

        interp:hoverEnter(container.pool[1]);
        StartFight();
        EndFight();
        equal(Slot(), container.pool[1], "a frame of its own through a fight");
    end);

    -- The box a reader sees when a frame could not be registered in a fight. A covered one works.
    test("the line about frames left unregistered is about the ones left uncovered", function()
        StartFight();
        Engage(1, 2);
        equal(#said, 0, "lines for covered frames");
        for i = 1, 2 do
            local raid = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
            DebindPrivate.RegisterFrame(raid, "group");
            equal(#said, 1, "lines after frame " .. i .. " with nothing over it");
        end
        equal(said[1], L["UNABLE_TO_REGISTER_UNIT_FRAME_IN_COMBAT"], "the line");
    end);

    test("a boss frame made in a fight with no covers is told like any other", function()
        Bind({ action({ key = "F1" }) });
        StartFight();
        Engage(1);
        equal(#said, 1, "lines");
    end);

    -- Another click-casting addon may hook the same call ahead of us and hand us the frame first.
    test("a boss frame another addon hands us first is known all the same", function()
        StartFight();
        Exist(1);
        local made = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
        made:SetAttribute("unit", "boss1");
        DebindPrivate.RegisterFrame(made);
        equal(#said, 0, "lines for a frame a cover goes on");
        EndFight();

        local refused = frames.newFrame("Button", nil, container, "SecureUnitButtonTemplate");
        refused.IsAnchoringRestricted = function() return true; end;
        Crossing(DebindPrivate.RegisterFrame, refused);
        equal(DebindPrivate.ccframes[refused], false, "setup: refused");
        equal(Row(refused), false, "the restricted side's row of one refused");
    end);

    --- Leaves a click-cast binding in the profile that no rebuild has seen.
    local function BindUnbuilt()
        Bind({});
        equal(Watches(), 0, "setup: watches");
        _G.DebindVars.layers.account.GENERAL[0] = ClickCast();
        DebindPrivate.InitDB();
        DebindPrivate.LoadProfile();
    end

    -- The rebuild a login or a reload owes is built there, while nothing is locked yet.
    test("a fight that starts on an owed rebuild has its covers", function()
        BindUnbuilt();
        DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING);
        Crossing(frames.fireEvent, "PLAYER_REGEN_DISABLED");
        equal(Watches(), 5, "watches as the lockdown starts");
        StartFight();
        Engage(1);
        interp:unitWatchTick();
        check(CoverOn(container.pool[1]), "nothing covers the frame");
        Crossing(frames.drainTimers);
    end);

    test("a rebuild refused in a fight raises nothing there, and makes the covers after it", function()
        BindUnbuilt();
        Engage(1);
        StartFight();
        local mark = frames.mark();
        DebindPrivate.UpdateBindings(Constants.REBUILD.EVERYTHING, true);
        SetLegacy(false);
        equal(#frames.since(mark), 0, "crossings during the lockdown");
        EndFight();
        Crossing(frames.drainTimers);
        equal(Watches(), 5, "watches after the rebuild the fight held back");
    end);

    ---------------------------------------------------------------------------
    -- The hover slot in a fight
    ---------------------------------------------------------------------------

    --- Two bosses, the pointer on the first one's frame.
    local function PointedAtTheFirst()
        StartFight();
        Engage(1, 2);
        for _ = 1, 3 do interp:unitWatchTick(); end
        container.pool[1].__underMouse = true;
        interp:hoverEnter(CoverOn(container.pool[1]));
        equal(interp.env.UnitAliasMap.unitframe, "boss1", "setup: the pointed unit");
    end

    -- The frames trade bosses, and with them places. The pointer has not moved, so nobody is told.
    test("a frame that moved out from under a still pointer leaves the slot", function()
        PointedAtTheFirst();
        local cover = Slot();
        Exist(1, 2, 3);
        Refresh({ 1, 2, 3 }, { 2, 1, 3 });
        interp:unitWatchTick();
        equal(Slot(), cover, "setup: looked at before the container has laid its frames out");
        container.pool[1].__underMouse = nil;
        container.pool[2].__underMouse = true;
        interp:unitWatchTick();
        equal(Slot(), nil, "the slot");
        equal(interp.env.UnitAliasMap.unitframe, nil, "the pointed unit");
    end);

    -- As many frames as bosses, and not the same ones: counting them would look at the slot while
    -- everything is still where it was.
    test("one boss leaving as another comes is waited out before the slot is looked at", function()
        PointedAtTheFirst();
        Exist(1, 3);
        for _ = 1, 3 do interp:unitWatchTick(); end
        Refresh({ 1, 3 }, { 2, 1 });
        container.pool[1].__underMouse = nil;
        container.pool[2].__underMouse = true;
        interp:unitWatchTick();
        interp:unitWatchTick();
        equal(Slot(), nil, "the slot");
    end);

    -- The hidden frame goes on naming the boss it had, so a boss that is back seems to have its frame.
    test("a boss coming back is waited out before the slot is looked at", function()
        PointedAtTheFirst();
        Engage(1);
        for _ = 1, 3 do interp:unitWatchTick(); end
        equal(container.pool[2]:GetAttribute("unit"), "boss2", "setup: the hidden frame's unit");
        Exist(1, 2);
        for _ = 1, 3 do interp:unitWatchTick(); end
        Refresh({ 1, 2 }, { 2, 1 });
        container.pool[1].__underMouse = nil;
        container.pool[2].__underMouse = true;
        interp:unitWatchTick();
        interp:unitWatchTick();
        equal(Slot(), nil, "the slot");
    end);

    test("a frame still under the pointer keeps the slot", function()
        PointedAtTheFirst();
        local cover = Slot();
        Exist(1, 2, 3);
        Refresh({ 1, 2, 3 });
        for _ = 1, 3 do interp:unitWatchTick(); end
        equal(Slot(), cover, "the slot");
    end);

    test("a frame whose boss left leaves the slot, registered or covered", function()
        for _, registered in ipairs({ false, true }) do
            container = Container();
            _G.BossFrameContainer = container;
            Bind(ClickCast());
            if (registered) then
                Engage(1, 2);
            end
            StartFight();
            Engage(1, 2);
            for _ = 1, 3 do interp:unitWatchTick(); end
            local pointed = registered and container.pool[2] or CoverOn(container.pool[2]);
            container.pool[2].__underMouse = true;
            interp:hoverEnter(pointed);
            equal(Slot(), pointed, "setup: the slot, registered " .. tostring(registered));

            -- The unit goes first and the container's own pass comes later: until then the frame shows.
            Exist(1);
            interp:unitWatchTick();
            interp:unitWatchTick();
            Refresh({ 1 });
            interp:unitWatchTick();
            interp:unitWatchTick();
            equal(Slot(), nil, "the slot, registered " .. tostring(registered));
            Exist();
            Refresh({});
            EndFight();
            for _ = 1, 3 do interp:unitWatchTick(); end
        end
    end);

    test("a frame that is not the container's keeps the slot", function()
        local raid = frames.newFrame("Button", nil, nil, "SecureUnitButtonTemplate");
        raid:SetAttribute("unit", "party1");
        local boss = frames.newFrame("Button", nil, _G.UIParent, "SecureUnitButtonTemplate");
        boss:SetAttribute("unit", "party1");
        Crossing(DebindPrivate.RegisterFrame, raid, "group");
        Crossing(DebindPrivate.RegisterFrame, boss, "boss");
        for _, frame in ipairs({ raid, boss }) do
            interp:hoverEnter(frame);
            StartFight();
            Engage(1);
            for _ = 1, 3 do interp:unitWatchTick(); end
            equal(Slot(), frame, "the slot as a boss comes");
            Exist();
            Refresh({});
            for _ = 1, 3 do interp:unitWatchTick(); end
            equal(Slot(), frame, "the slot as it leaves");
            EndFight();
        end
    end);

    ---------------------------------------------------------------------------
    -- A click on a cover
    ---------------------------------------------------------------------------

    -- Its own `target` and `togglemenu` act on every edge they are given, so a click left to the cover
    -- must reach it once.
    test("a click on a cover is ours on a match, and the cover's own once otherwise", function()
        StartFight();
        Engage(1);
        interp:unitWatchTick();
        local cover = CoverOn(container.pool[1]);
        equal(interp:clickFrame(cover, "RightButton", true), "debindnull", "the press of a match");
        equal(interp:clickFrame(cover, "RightButton", false), "debind1", "the release of a match");

        shim.world.units.boss1.reaction = "help";
        for _, button in ipairs({ "RightButton", "LeftButton" }) do
            equal(interp:clickFrame(cover, button, true), "debindnull", "the press of a click left to it, " .. button);
            equal(interp:clickFrame(cover, button, false), nil, "the release of a click left to it, " .. button);
        end
    end);

    _G.BossFrameContainer = nil;
    return T;
end
