local _, Dev = ...

local DebindPrivate, Constants
Dev.OnDebindLoaded(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Dev.RegisterTest
local Pass = Dev.Pass
local Fail = Dev.Fail
local WaitUntil = Dev.WaitUntil
local AddTeardown = Dev.AddTeardown
local InsertAction = Dev.InsertAction
local ApplyBindings = Dev.ApplyBindings
local EnableProbes = Dev.EnableProbes
local EvalClickCast = Dev.EvalClickCast
local WaitForEvalAnswer = Dev.WaitForEvalAnswer
local LastWinner = Dev.LastWinner
local UNIT_TOKEN_ABSENT = Dev.UNIT_TOKEN_ABSENT
local MakeTestUnitFrame = Dev.MakeTestUnitFrame
local FreshNamedFrame = Dev.FreshNamedFrame
local CreateTestUnitFrame = Dev.CreateTestUnitFrame
local HoverEnter = Dev.HoverEnter
local HoverLeave = Dev.HoverLeave
local WaitForHoverSlot = Dev.WaitForHoverSlot
local FakeHeader = Dev.FakeHeader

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
        local NAME = "Click-cast winner"

        if InCombatLockdown() then
            return Fail(NAME, "registering a frame and wrapping are both blocked in combat")
        end

        local ok, err = EnableProbes()
        if not ok then
            return Fail(NAME, "rebake failed: " .. tostring(err))
        end

        InsertAction({
            type = Constants.SPELL, value = 585, key = "BUTTON3",
            units = { unitframe = { frameTypes = Constants.FRAMETYPE_ALL } },
        })
        ApplyBindings()

        local targets, terr = ClickCastTargets()
        if not targets then return Fail(NAME, terr) end

        local seen = {}
        for _, target in ipairs(targets) do
            -- Hover is what the record is conditioned on, and the click-cast path reads it off the
            -- frame rather than the cache -- so it has to be under the cursor for real.
            HoverEnter(target.frame)
            AddTeardown(function() HoverLeave(target.frame) end)
            WaitForHoverSlot(true)

            local ran, rerr = EvalClickCast(target.frame, 3, 0)
            if not ran then return Fail(NAME, format("%s: %s", target.label, rerr)) end
            WaitForEvalAnswer()

            if LastWinner() == nil then
                return Fail(NAME, format("%s: it picked nothing, either nothing matched or "
                    .. "no key is registered for that button and modifier", target.label))
            end
            seen[#seen + 1] = format("%s=%d", target.label, LastWinner())

            HoverLeave(target.frame)
            WaitForHoverSlot(false)
        end

        return Pass(NAME, table.concat(seen, ", "))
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
    description = "남의 ClickCastFrames를 되찾지 않고 그 뒤에 서서, 우리가 들고 있던 행을 건네주고 쓰기와 읽기를 다 듣는다",
    run = function()
        local NAME = "ClickCastFrames holder"

        if InCombatLockdown() then
            return Fail(NAME, "registering a frame is blocked in combat")
        end
        if not DebindPrivate.AttachClickCastFrames then
            return Fail(NAME, "DebindCliqueFake did not come up, there is no name to stand behind on this board")
        end

        local ours = _G.ClickCastFrames
        if type(ours) ~= "table" then
            return Fail(NAME, format("ClickCastFrames is not a table (%s)", type(ours)))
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
            return Fail(NAME, "the name was not taken back, so there is nothing to hand a holder")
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
        if not handed then return Fail(NAME, err0) end
        mine[handed] = true
        local handedRow = DebindPrivate.ccframes[handed]
        if type(handedRow) ~= "table" then
            return Fail(NAME, format("the premise is gone: the frame never registered with us (ccframes=%s)",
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
            return Fail(NAME, "the holder's table was replaced, which loses every frame already written into it")
        end
        if filed[handed] ~= true then
            return Fail(NAME, format("the holder never heard about the frame we were already holding (filed=%s)",
                tostring(filed[handed])))
        end
        if DebindPrivate.ccframes[handed] ~= handedRow then
            return Fail(NAME, "handing that frame over registered it a second time")
        end

        -- The frame the holder keeps. `kept` is what its `__index` answers out of, so writing it
        -- there first is that addon deciding before the write comes back to us. It stays theirs
        -- and it is ours as well. **Built without a registration**, so the write below is what
        -- registers it and the frame is not one we were already holding.
        local theirFrame = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        kept[theirFrame] = true
        _G.ClickCastFrames[theirFrame] = true
        if type(DebindPrivate.ccframes[theirFrame]) ~= "table" then
            return Fail(NAME, format("a frame the holder kept never reached us (ccframes=%s)",
                tostring(DebindPrivate.ccframes[theirFrame])))
        end
        if kept[theirFrame] ~= true then
            return Fail(NAME, "the holder lost the frame it had kept")
        end

        -- And the frame it filed and dropped.
        local dropped = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        _G.ClickCastFrames[dropped] = true
        local droppedRow = DebindPrivate.ccframes[dropped]
        if type(droppedRow) ~= "table" then
            return Fail(NAME, format("a frame the holder dropped never reached us (ccframes=%s)",
                tostring(droppedRow)))
        end

        -- **A deregistration arriving from outside means nothing**, here as everywhere: being ours
        -- is the blacklist's answer and not the frame owner's
        -- (`taking-every-unit-frame-with-one-blacklist.md` §1-5).
        _G.ClickCastFrames[dropped] = nil
        if DebindPrivate.ccframes[dropped] ~= droppedRow then
            return Fail(NAME, format("a nil write behind the holder took our row (ccframes=%s)",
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
            return Fail(NAME, "the premise is gone: the stranger frame is one we already know about")
        end
        SecureHandlerWrapScript(stranger, "OnEnter", FakeHeader(), "-- theirs")
        AddTeardown(function() SecureHandlerUnwrapScript(stranger, "OnEnter") end)

        -- Waits for the tick the check is booked on, which is **not** what is asserted after it:
        -- the assertion is whether a write into that proxy then reaches us at all.
        local stood = WaitUntil(function() return getmetatable(later).__newindex ~= beforeWrap end, 2)
        if not stood then
            return Fail(NAME, "a foreign wrap never sent us back to look at the name")
        end

        local third = MakeTestUnitFrame(UNIT_TOKEN_ABSENT)
        later[third] = true
        if type(DebindPrivate.ccframes[third]) ~= "table" then
            return Fail(NAME, format("a registration written into the holder's proxy was never heard (ccframes=%s)",
                tostring(DebindPrivate.ccframes[third])))
        end

        return Pass(NAME, "the name was left alone, the frame we already had went over, the kept and dropped ones both came to us, a nil write took nothing back, and a later proxy was heard")
    end,
})

-- **Does the hook stand on a real secure frame.** What the harness sees is the rule: narrowed, we
-- put it back (`tests/frames_spec.lua`). What only the game answers is whether hanging
-- `hooksecurefunc` on the frame's own method takes at all, and whether the call that puts it back
-- is refused for taint.
RegisterTest("Click-cast: another addon narrowing the frame is put back", {
    description = "We put RegisterForClicks and EnableMouseWheel back where someone else narrowed them",
    run = function()
        local NAME = "Click input reasserted"

        if InCombatLockdown() then
            return Fail(NAME, "RegisterForClicks is blocked in combat")
        end

        local frame, err = CreateTestUnitFrame("player", "group")
        if not frame then return Fail(NAME, err) end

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
            return Fail(NAME, "our hook never ran, the narrowed frame stays as it is")
        end
        if not (strfind(seen, "AnyUp", 1, true) and strfind(seen, "AnyDown", 1, true)) then
            return Fail(NAME, format("what was put back is [%s], one edge does not arrive", seen))
        end

        -- And the wheel. That addon turns it off in the **line after** the one that narrows the
        -- clicks, so hooking only the clicks leaves it off a moment after we put things back.
        seen = nil
        frame:EnableMouseWheel(false)
        if not seen then
            return Fail(NAME, "the call that turned the wheel off never called the restore")
        end

        return Pass(NAME, seen)
    end,
})
