local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local WaitUntil = Kit.WaitUntil
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local EnableProbes = Kit.EnableProbes
local EvalClickCast = Kit.EvalClickCast
local WaitForEvalAnswer = Kit.WaitForEvalAnswer
local LastWinner = Kit.LastWinner
local UNIT_TOKEN_ABSENT = Kit.UNIT_TOKEN_ABSENT
local MakeTestUnitFrame = Kit.MakeTestUnitFrame
local FreshNamedFrame = Kit.FreshNamedFrame
local CreateTestUnitFrame = Kit.CreateTestUnitFrame
local HoverEnter = Kit.HoverEnter
local HoverLeave = Kit.HoverLeave
local WaitForHoverSlot = Kit.WaitForHoverSlot
local FakeHeader = Kit.FakeHeader

--- The frames a click-cast test has to cover: one we made, and one of Blizzard's.
---
--- **Driving only our own frame would miss the thing that changed.** Blizzard's frames are the
--- ones whose `type1` the old routing took over, and they arrive through a different door --
--- `UpdateBlizzardFrames` rather than the Clique API -- so "it works on a frame the test built"
--- says nothing about them.
---
--- Blizzard's is skipped rather than failed when it is not registered: that is a user option
--- (`Options.frameBlacklist.blizzard`), not a fault.
local function ClickCastTargets()
    local targets = {}

    local frame, err = CreateTestUnitFrame("player", "group")
    if not frame then return nil, err end
    targets[#targets + 1] = { label = "our frame", frame = frame }

    if PlayerFrame and type(DebindPrivate.ccframes[PlayerFrame]) == "table" then
        -- Asked for where it already is. Moving or resizing one of Blizzard's frames to make it
        -- convenient would be the addon reaching into it, which is the thing being tested away.
        PlayerFrame.debindTestLeaveAlone = true
        targets[#targets + 1] = { label = "PlayerFrame", frame = PlayerFrame, blizzard = true }
    end

    return targets
end

-- Click-casting decides at the click now, in a wrapper on the frame rather than in attributes
-- stamped on it ahead of time. Clicking is the only way to reach that decision.
RegisterTest("Click-cast: the frame's wrapper picks a winner", {
    description = "A unit frame click reaches the wrapper and picks the record the condition matches, on our frame and on Blizzard's",
    run = function()
        if InCombatLockdown() then
            return Fail("registering a frame and wrapping are both blocked in combat")
        end

        local ok, err = EnableProbes()
        if not ok then
            return Fail("rebake failed: " .. tostring(err))
        end

        InsertAction({
            type = Constants.SPELL, value = 585, key = "BUTTON3",
            units = { unitframe = { frameTypes = Constants.FRAMETYPE_ALL } },
        })
        ApplyBindings()

        local targets, terr = ClickCastTargets()
        if not targets then return Fail(terr) end

        local seen = {}
        for _, target in ipairs(targets) do
            -- Hover is what the record is conditioned on, and the click-cast path reads it off the
            -- frame rather than the cache -- so it has to be under the cursor for real.
            HoverEnter(target.frame)
            AddTeardown(function() HoverLeave(target.frame) end)
            WaitForHoverSlot(true)

            local ran, rerr = EvalClickCast(target.frame, 3, 0)
            if not ran then return Fail(format("%s: %s", target.label, rerr)) end
            WaitForEvalAnswer()

            if LastWinner() == nil then
                return Fail(format("%s: it picked nothing, either nothing matched or "
                    .. "no key is registered for that button and modifier", target.label))
            end
            seen[#seen + 1] = format("%s=%d", target.label, LastWinner())

            HoverLeave(target.frame)
            WaitForHoverSlot(false)
        end

        return Pass(table.concat(seen, ", "))
    end,
})

-- **Another addon holds the name `ClickCastFrames`, and we stand behind it.** The harness cannot
-- see this: that table is stood up by `DebindCliqueFake`, which is only read once `DebindPublic` is
-- there, and the runner loads neither.
--
-- Three questions, and they are the three the rule turns on. Is the holder's table left where it
-- is; does a write it keeps for itself still leave it holding that frame; and does every write
-- reach us, whichever way it answered. Both answers are ours, because standing on top of whatever
-- it wrapped means both engines work there.
RegisterTest("Click-cast table: the holder keeps the name and we stand on top of it", {
    description = "We stand behind another addon's ClickCastFrames rather than taking it back, hand over the rows we held, and hear both its writes and its reads",
    run = function()
        if InCombatLockdown() then
            return Fail("registering a frame is blocked in combat")
        end
        if not DebindPrivate.AttachClickCastFrames then
            return Fail("DebindCliqueFake did not come up, there is no name to stand behind on this board")
        end

        local ours = _G.ClickCastFrames
        if type(ours) ~= "table" then
            return Fail(format("ClickCastFrames is not a table (%s)", type(ours)))
        end
        -- **The name is stood back up as ours first, and that is the precondition rather than a
        -- convenience.** Our rows only fill while we are holding the name, so on a board where a
        -- pack is already holding it there is nothing for the hand-over below to hand over and the
        -- case would measure an empty table. Taking the pointer for the length of one test does not
        -- touch what that pack has in its own store.
        local handed, mine
        AddTeardown(function()
            if mine then
                _G.ClickCastFrames = mine
                if handed then
                    mine[handed] = nil
                end
            end
            _G.ClickCastFrames = ours
            DebindPrivate.AttachClickCastFrames()
        end)

        _G.ClickCastFrames = {}
        DebindPrivate.AttachClickCastFrames()
        mine = _G.ClickCastFrames
        if mine == ours then
            return Fail("the name was not taken back, so there is nothing to hand a holder")
        end

        -- A frame registered while the name is ours, so the holder below arrives after it. Our rows
        -- sit beside the table rather than in it, so the `pairs` walk a holder builds its store from
        -- yields nothing -- and this is the frame that walk would have found had a plain table been
        -- sitting there.
        --
        -- **A unit the frame type can be read off, and not the absent token the other frames here
        -- use.** `RegisterFrame` leaves an already-registered frame on the row it has, but an
        -- `unknown` frameType deliberately does not close that question -- so on the absent token
        -- the hand-over below rebuilds the row for a reason that has nothing to do with what is
        -- being measured here.
        local err0
        handed, err0 = CreateTestUnitFrame("player", "player")
        if not handed then return Fail(err0) end
        mine[handed] = true
        local handedRow = DebindPrivate.ccframes[handed]
        if type(handedRow) ~= "table" then
            return Fail(format("the premise is gone: the frame never registered with us (ccframes=%s)",
                tostring(handedRow)))
        end

        -- A holder in the shape the real ones have: a store of its own in an upvalue, an `__index`
        -- that answers for the frames it decided to keep, and a `__newindex` that files every write.
        local kept, filed = {}, {}
        local theirs = setmetatable({}, {
            __index = function(_, frame) return kept[frame] end,
            __newindex = function(_, frame, value) filed[frame] = value end,
        })
        _G.ClickCastFrames = theirs

        DebindPrivate.AttachClickCastFrames()
        if _G.ClickCastFrames ~= theirs then
            return Fail("the holder's table was replaced, which loses every frame already written into it")
        end
        if filed[handed] ~= true then
            return Fail(format("the holder never heard about the frame we were already holding (filed=%s)",
                tostring(filed[handed])))
        end
        if DebindPrivate.ccframes[handed] ~= handedRow then
            return Fail("handing that frame over registered it a second time")
        end

        -- The frame the holder keeps. `kept` is what its `__index` answers out of, so writing it
        -- there first is that addon deciding before the write comes back to us. It stays theirs
        -- and it is ours as well. **Built without a registration**, so the write below is what
        -- registers it and the frame is not one we were already holding.
        local theirFrame = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        kept[theirFrame] = true
        _G.ClickCastFrames[theirFrame] = true
        if type(DebindPrivate.ccframes[theirFrame]) ~= "table" then
            return Fail(format("a frame the holder kept never reached us (ccframes=%s)",
                tostring(DebindPrivate.ccframes[theirFrame])))
        end
        if kept[theirFrame] ~= true then
            return Fail("the holder lost the frame it had kept")
        end

        -- And the frame it filed and dropped.
        local dropped = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        _G.ClickCastFrames[dropped] = true
        local droppedRow = DebindPrivate.ccframes[dropped]
        if type(droppedRow) ~= "table" then
            return Fail(format("a frame the holder dropped never reached us (ccframes=%s)",
                tostring(droppedRow)))
        end

        -- **A deregistration arriving from outside means nothing**, here as everywhere: being ours
        -- is the blacklist's answer and not the frame owner's
        -- (`taking-every-unit-frame-with-one-blacklist.md` §1-5).
        _G.ClickCastFrames[dropped] = nil
        if DebindPrivate.ccframes[dropped] ~= droppedRow then
            return Fail(format("a nil write behind the holder took our row (ccframes=%s)",
                tostring(DebindPrivate.ccframes[dropped])))
        end

        -- **A holder puts its proxy up and then wraps its own frames, and we know nothing about any
        -- of them** -- so none of those wraps was a reason to look at the name, and a registration a
        -- third addon wrote into that proxy meanwhile was heard by nobody. A proxy keeps its store
        -- in an upvalue, so no later pass can find it either.
        local later = setmetatable({}, {
            __index = function() end,
            __newindex = function() end,
        })
        _G.ClickCastFrames = later
        local beforeWrap = getmetatable(later).__newindex

        local stranger = FreshNamedFrame("DebindTestHolderStranger")
        if DebindPrivate.ccframes[stranger] then
            return Fail("the premise is gone: the stranger frame is one we already know about")
        end
        SecureHandlerWrapScript(stranger, "OnEnter", FakeHeader(), "-- theirs")
        AddTeardown(function() SecureHandlerUnwrapScript(stranger, "OnEnter") end)

        -- Waits for the tick the check is booked on, which is **not** what is asserted after it:
        -- the assertion is whether a write into that proxy then reaches us at all.
        local stood = WaitUntil(function() return getmetatable(later).__newindex ~= beforeWrap end, 2)
        if not stood then
            return Fail("a foreign wrap never sent us back to look at the name")
        end

        local third = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        later[third] = true
        if type(DebindPrivate.ccframes[third]) ~= "table" then
            return Fail(format("a registration written into the holder's proxy was never heard (ccframes=%s)",
                tostring(DebindPrivate.ccframes[third])))
        end

        return Pass("the name was left alone, the frame we already had went over, the kept and dropped ones both came to us, a nil write took nothing back, and a later proxy was heard")
    end,
})

-- **Does the hook stand on a real secure frame.** What the harness sees is the rule: narrowed, we
-- put it back (`tests/frames_spec.lua`). What only the game answers is whether hanging
-- `hooksecurefunc` on the frame's own method takes at all, and whether the call that puts it back
-- is refused for taint.
RegisterTest("Click-cast: another addon narrowing the frame is put back", {
    description = "We put RegisterForClicks and EnableMouseWheel back where someone else narrowed them",
    run = function()
        if InCombatLockdown() then
            return Fail("RegisterForClicks is blocked in combat")
        end

        local frame, err = CreateTestUnitFrame("player", "group")
        if not frame then return Fail(err) end

        -- There is no getter for what was last registered, so what is measured is the call our
        -- side makes to put it back.
        local seen
        local realRegisterForClicks = frame.RegisterForClicks
        frame.RegisterForClicks = function(self, ...)
            seen = table.concat({ ... }, " ")
            return realRegisterForClicks(self, ...)
        end
        AddTeardown(function() frame.RegisterForClicks = nil end)

        -- The call another click-casting engine makes to write its own edge on. A hook runs after
        -- the original returns, so this one line has to drag our own reassert along with it.
        frame:RegisterForClicks("AnyUp")
        if not seen then
            return Fail("our hook never ran, the narrowed frame stays as it is")
        end
        if not (strfind(seen, "AnyUp", 1, true) and strfind(seen, "AnyDown", 1, true)) then
            return Fail(format("what was put back is [%s], one edge does not arrive", seen))
        end

        -- And the wheel. That addon turns it off in the **line after** the one that narrows the
        -- clicks, so hooking only the clicks leaves it off a moment after we put things back.
        seen = nil
        frame:EnableMouseWheel(false)
        if not seen then
            return Fail("the call that turned the wheel off never called the restore")
        end

        return Pass(seen)
    end,
})

--- Puts something countable on the middle button of `frame`: `ran.frame` goes up each time the frame's
--- own action runs, and `ran.ours` each time the wrapper hands the click to us.
---
--- **Both ends are swapped for a counter, and what stands between is the shipped one**: our body in the
--- restricted environment, then `handler`, the client's function the frame's template names, under the
--- button name the body answered with. That is what the client's wrapper does with the two
--- (`Wrapped_Click`), and it cannot be sent through it from here (`Kit.RunClickWrapper`).
local function CountMiddleClicks(frame, handler)
    local ran = { frame = 0, ours = 0 }
    frame:SetAttribute("*type3", "attribute")
    frame:SetAttribute("*attribute-name3", "debindtest_ran")
    frame:SetAttribute("*attribute-value3", true)
    hooksecurefunc(frame, "SetAttribute", function(_, name)
        if name == "debindtest_ran" then
            ran.frame = ran.frame + 1
        end
    end)

    local ours = CreateFrame("Button")
    ours:RegisterForClicks("AnyUp", "AnyDown")
    ours:SetScript("OnClick", function() ran.ours = ran.ours + 1 end)
    frame:SetAttribute("*clickbutton-debind1", ours)

    --- Sends the edges, `true` for a press, and answers what each side ran for them.
    return function(...)
        ran.frame, ran.ours = 0, 0
        for i = 1, select("#", ...) do
            local down = select(i, ...)
            handler(frame, Kit.RunClickWrapper(frame, "MiddleButton", down) or "MiddleButton", down)
        end
        return ran.frame, ran.ours
    end
end

--- WoW's own click bindings come before the frame's action on a unit button
--- (`SecureUnitButton_OnClick`), and then there would be nothing to count.
local function MiddleButtonIsTheFrames()
    return not C_ClickBindings
        or C_ClickBindings.GetBindingType("MiddleButton", 0) == Enum.ClickBindingType.None
end

--- The reader's answer to which edge click casting acts on, for the length of the case.
local function CastOnMouseDown(value)
    DebindPrivate.Options.unitframeUseMouseDown = value
    DebindPrivate.ApplyOptions("unitframeUseMouseDown")
end

-- **A click we leave to the frame runs once.** What only the game answers is whether
-- `hooksecurefunc` on the method table every button shares is called for a frame's own
-- `RegisterForClicks`, and what the template's handler does with the edges it is handed.
RegisterTest("Click-cast: a click left to the frame runs once, on the edge the frame asked for", {
    description = "A unit button that asked for the release acts on the release alone, one that later asks for the press acts on the press alone, and a button that picks its own edge is left to it",
    run = function()
        if InCombatLockdown() then
            return Fail("registering a frame is blocked in combat")
        end
        if not MiddleButtonIsTheFrames() then
            return Fail("WoW's own click bindings hold the middle button, so the frame's action cannot be counted")
        end
        AddTeardown(function() CastOnMouseDown(nil) end)

        local frame = MakeTestUnitFrame("player")
        frame:RegisterForClicks("AnyUp")
        DebindPrivate.RegisterFrame(frame, "group")
        if type(DebindPrivate.ccframes[frame]) ~= "table" then
            return Fail("RegisterFrame did not take the unit button")
        end
        local Send = CountMiddleClicks(frame, SecureUnitButton_OnClick)

        local gated = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
        gated:SetAttribute("unit", "player")
        gated:RegisterForClicks("AnyUp")
        AddTeardown(function() Kit.StandDownTestFrame(gated) end)
        DebindPrivate.RegisterFrame(gated, "group")
        if type(DebindPrivate.ccframes[gated]) ~= "table" then
            return Fail("RegisterFrame did not take the action button")
        end
        local SendGated = CountMiddleClicks(gated, SecureActionButton_OnClick)

        --- One way of sending the edges, and how often the frame's own action has to run for it.
        local function Expect(send, want, label, ...)
            local ran = send(...)
            if ran ~= want then
                return Fail(format("%s: the frame's action ran %d times, not %d", label, ran, want))
            end
        end

        for _, onMouseDown in ipairs({ false, true }) do
            CastOnMouseDown(onMouseDown)
            local mode = onMouseDown and "casting on the press" or "casting on the release"

            frame:RegisterForClicks("AnyUp")
            local edge = Kit.ReadOwnEdge(frame)
            if edge ~= "up" then
                return Fail(format("the frame asked for the release and its row says %s", tostring(edge)))
            end
            local failed = Expect(Send, 0, mode .. ", asked for the release, a press", true)
                or Expect(Send, 1, mode .. ", asked for the release, a whole click", true, false)
            if failed then return failed end

            frame:RegisterForClicks("AnyDown")
            edge = Kit.ReadOwnEdge(frame)
            if edge ~= "down" then
                return Fail(format("the frame asked for the press and its row says %s", tostring(edge)))
            end
            failed = Expect(Send, 1, mode .. ", asked for the press, a whole click", true, false)
                or Expect(Send, 1, mode .. ", asked for the press, a release alone", false)
                or Expect(SendGated, 1, mode .. ", an action button, a whole click", true, false)
            if failed then return failed end
        end

        local edge = Kit.ReadOwnEdge(gated)
        if edge ~= "none" then
            return Fail(format("the action button picks its own edge and its row says %s", tostring(edge)))
        end

        return Pass("each click ran the frame's action once")
    end,
})

-- **Blizzard registers a compact frame for the release again in combat**, and from there on a reader
-- who casts on the press sends releases alone. The client side of it needs a fight; what is measured
-- here is what the wrapper's body does with those releases in the real restricted environment.
RegisterTest("Click-cast: casting on the press, a release with no press still casts", {
    description = "With the press chosen, releases that come alone are each taken by our binding, and a whole click is taken once",
    run = function()
        if InCombatLockdown() then
            return Fail("registering a frame is blocked in combat")
        end
        InsertAction({
            type = Constants.SPELL, value = 585, key = "BUTTON3",
            units = { unitframe = { frameTypes = Constants.FRAMETYPE_ALL } },
        })
        ApplyBindings()
        AddTeardown(function() CastOnMouseDown(nil) end)
        CastOnMouseDown(true)

        local frame, err = CreateTestUnitFrame("player", "group")
        if not frame then return Fail(err) end
        local Send = CountMiddleClicks(frame, SecureUnitButton_OnClick)

        for _, case in ipairs({
            { "a whole click", 1, true, false },
            { "a release alone", 1, false },
            { "the next release alone", 1, false },
            { "a whole click after them", 1, true, false },
        }) do
            local theirs, ours = Send(select(3, unpack(case)))
            if ours ~= case[2] or theirs ~= 0 then
                return Fail(format("%s: ours ran %d times, not %d, and the frame's action %d times",
                    case[1], ours, case[2], theirs))
            end
        end
        return Pass("each click cast once")
    end,
})

-- **Blizzard's own are marked by the door they come through**, and some of them are set up before any
-- of our files is read, so no hook could have heard what they asked for.
RegisterTest("Click-cast: Blizzard's unit frames act on the release alone", {
    description = "The restricted row of every Blizzard unit frame we took says its own action runs on the release",
    run = function()
        if InCombatLockdown() then
            return Fail("the restricted side cannot be asked in combat")
        end
        local seen = 0
        for frame, category in pairs(DebindPrivate.blizzardFrames) do
            if category and type(DebindPrivate.ccframes[frame]) == "table" then
                local edge = Kit.ReadOwnEdge(frame)
                if edge ~= "up" then
                    return Fail(format("a %s frame's row says %s", category, tostring(edge)))
                end
                seen = seen + 1
            end
        end
        -- Every one of them can be turned off (`Options.frameBlacklist.blizzard`), which is no fault.
        return Pass(format("%d frames", seen))
    end,
})
