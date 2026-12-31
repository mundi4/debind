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
local CleanupActions = Kit.CleanupActions
local ApplyBindings = Kit.ApplyBindings
local IsOurClick = Kit.IsOurClick
local UNIT_TOKEN_ABSENT = Kit.UNIT_TOKEN_ABSENT
local CreateTestUnitFrame = Kit.CreateTestUnitFrame
local SetFrameUnit = Kit.SetFrameUnit
local HoverEnter = Kit.HoverEnter
local HoverLeave = Kit.HoverLeave
local FakeHeader = Kit.FakeHeader
local KeyAnswer = Kit.KeyAnswer
local KEY_A = Kit.TEST_KEYS[1]

-----------------------------------------------------------
-- Test Cases: the beat pulled in (`Debind/BeatPull.lua`)
-----------------------------------------------------------

-- What the watcher asks and which transitions move a key in their own frame are headless
-- (`tests/beatpull_spec.lua`), over a manager that keeps Blizzard's timer. The cases here hold the
-- three facts of the client that spec takes as given: the load event comes inside the call, a
-- frame given its `OnUpdate` after the manager was shown runs ahead of it, and a hook on a script
-- is part of what `GetScript` answers.
--
-- **Whether a pulled pass runs untainted is out of the kit's reach.** Taint shows only as a
-- protected write refused under a fight's lockdown, and the kit does not run in a fight. That the
-- beat's body ran says nothing: `OnAttributeChanged` starts secure whoever wrote the attribute.
-- No case here calls a script of the manager's, which is the one thing that would taint it.

--- A tail key on the pointed frame's reaction, which the beat measures and the watcher asks.
local function BindOnPointedFrame(key)
    CleanupActions()
    AddTeardown(CleanupActions)
    InsertAction({
        type = Constants.SPELL, value = 585, key = key,
        units = { unitframe = { reaction = Constants.REACTION_HELP } },
    })
    ApplyBindings()
end

-- **Only the client orders the frames' `OnUpdate`s and raises the event.** Headless has an order
-- of its own making (`wow_frames.lua`, `runFrame`). What is asked: the unit of the frame under a
-- still cursor goes, no enter or leave comes, and the pass that lets the key go runs in the frame
-- the watcher pulled in. A pass a frame later is the watcher standing behind the manager.
RegisterTest("Pull: a move the watcher sees is judged in the frame it pulls in", {
    description = "With the period at its default, the unit of the frame under the cursor going away is seen by the watcher, and the beat it pulls runs in that same frame and lets the key go",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat, so nothing would be bound")
        end
        if not Constants.DEBUG then
            return Fail("the beat and the pull report only in a development build, so nothing can be judged")
        end
        local BeatPull = DebindPrivate.BeatPull

        BindOnPointedFrame(KEY)
        if not BeatPull.Running() then
            return Fail("the watcher is not running for a tail key on the default period")
        end

        local frame, err = CreateTestUnitFrame("player", "group")
        if not frame then return Fail(err) end
        local function Ours() return IsOurClick(KeyAnswer(KEY)) end

        local pulledAt, beatAt
        local pulledBefore, timedBefore = DebindPrivate.OnBeatPulled, DebindPrivate.OnBeatTimed
        AddTeardown(function()
            DebindPrivate.OnBeatPulled, DebindPrivate.OnBeatTimed = pulledBefore, timedBefore
        end)
        DebindPrivate.OnBeatPulled = function()
            pulledAt = pulledAt or GetTime()
        end
        -- Only a beat after the pull counts: the manager's own pass can fall ahead of it in a frame.
        DebindPrivate.OnBeatTimed = function()
            if pulledAt and not beatAt then
                beatAt = GetTime()
            end
        end

        -- The body the wrapper runs, and what the frame's own script tells the insecure side: the
        -- kit cannot fire `OnEnter`, so it does the two by hand.
        HoverEnter(frame)
        BeatPull.OnFrameEnter(frame)
        AddTeardown(function()
            HoverLeave(frame)
            BeatPull.OnFrameLeave(frame)
        end)
        if not WaitUntil(Ours, 2) then
            return Fail("the key was not taken over the friendly frame")
        end
        -- The watcher pulls once for the frame it has just been told of. Wait that out.
        WaitUntil(function() return beatAt end, 1)
        coroutine.yield(0)
        pulledAt, beatAt = nil, nil
        coroutine.yield(0)
        coroutine.yield(0)
        if pulledAt then
            return Fail("the watcher pulled with nothing moved, so the pull below would not be this move's")
        end

        SetFrameUnit(frame, UNIT_TOKEN_ABSENT)
        if not WaitUntil(function() return pulledAt end, 1) then
            return Fail("the watcher did not pull when the frame's unit went")
        end
        -- One more frame, so the frame of the pull has ended whichever side of it this case runs on.
        coroutine.yield(0)
        if not beatAt then
            return Fail("no beat came in the frame of the pull or the one after")
        end
        if beatAt ~= pulledAt then
            return Fail(format("the beat came %.0f ms after the pull, in a later frame: the watcher runs behind the manager",
                (beatAt - pulledAt) * 1000))
        end
        if Ours() then
            return Fail("the pulled beat ran and the key is still held with the frame's unit gone")
        end
        return Pass("the beat ran in the frame of the pull and let the key go")
    end,
})

-- **The event's timing is the client's alone.** The pull is nothing but this event, and a client
-- that raised it later or not at all for a spell already loaded would leave every pull without an
-- answer: nothing breaks, and the key waits for the manager's own pass as it did before. This is
-- the case that says so.
RegisterTest("Pull: the load event comes inside the call for a loaded spell", {
    description = "C_Spell.RequestLoadSpellData for Auto Attack raises SPELL_DATA_LOAD_RESULT before it returns, every time",
    run = function()
        local CALLS = 20
        local EVENT = DebindPrivate.BeatPull.EVENT
        local seen = 0
        local listener = CreateFrame("Frame")
        listener:SetScript("OnEvent", function() seen = seen + 1 end)
        listener:RegisterEvent(EVENT)
        AddTeardown(function() listener:UnregisterEvent(EVENT) end)

        local inside = 0
        for _ = 1, CALLS do
            local before = seen
            C_Spell.RequestLoadSpellData(6603)
            if seen > before then
                inside = inside + 1
            end
        end
        if inside ~= CALLS then
            return Fail(format("the event came inside %d of %d calls", inside, CALLS))
        end
        return Pass(format("inside all %d calls", CALLS))
    end,
})

-- **The manager is Blizzard's, and so is what a rebuild leaves on it.** Headless records the
-- writes on a shell (`tests/beatpull_spec.lua`); here the manager is the one every addon's
-- drivers run on. The period it had is the period it has after a rebuild with a beat, and the
-- pull's event is on it only while there is one.
RegisterTest("Pull: a rebuild leaves the manager's period alone and listens only with a beat", {
    description = "A rebuild with a tail key on the default period leaves the manager's updatetime as it was and registers the pull's event on it; a rebuild with none takes the event off and stops the watcher",
    keys = { KEY_A },
    run = function()
        local KEY = KEY_A
        local manager = SecureStateDriverManager
        if InCombatLockdown() then
            return Fail("a rebuild is refused in combat")
        end
        local BeatPull = DebindPrivate.BeatPull

        CleanupActions()
        AddTeardown(CleanupActions)
        ApplyBindings()
        if BeatPull.Running() then
            return Fail("the watcher runs with no action in the profile")
        end
        if manager:IsEventRegistered(BeatPull.EVENT) then
            return Fail("something else holds the pull's event on the manager, so nothing can be judged")
        end
        local before = manager:GetAttribute("updatetime")

        BindOnPointedFrame(KEY)
        if manager:GetAttribute("updatetime") ~= before then
            return Fail(format("the rebuild moved the manager's updatetime from %s to %s", tostring(before),
                tostring(manager:GetAttribute("updatetime"))))
        end
        if not manager:IsEventRegistered(BeatPull.EVENT) then
            return Fail("the pull's event is not on the manager with a beat")
        end
        if not BeatPull.Running() then
            return Fail("the watcher is not running with a beat")
        end

        CleanupActions()
        ApplyBindings()
        if manager:IsEventRegistered(BeatPull.EVENT) then
            return Fail("the pull's event stayed on the manager with no beat")
        end
        if BeatPull.Running() then
            return Fail("the watcher kept running with no beat")
        end
        if manager:GetAttribute("updatetime") ~= before then
            return Fail(format("the manager's updatetime ended on %s, from %s", tostring(manager:GetAttribute("updatetime")),
                tostring(before)))
        end
        return Pass("the period stood, and the event and the watcher came and went with the beat")
    end,
})

-- **What `GetScript` answers for a hooked script is the client's.** The insecure side learns the
-- pointed frame from a hook on the frame's own `OnEnter` and `OnLeave`, put on under every wrapper
-- (`FrameRegistry.lua`, `ReassembleBody`). It is still called only if a wrapper going on over it
-- finds the handler together with its hooks; headless has that as the shell's own rule
-- (`wow_frames.lua`, `HookScript`).
--
-- **The scripts are called with `motion` false**, which is how the client calls them when a frame
-- moves under a still cursor. A wrapper runs no body then and still calls what it found
-- (`SecureHandlers.lua`, `Wrapped_OnEnter`), so the call goes down every wrapper to the frame's own
-- handler with nothing restricted run. A body is refused to a tainted caller, and the kit is one.
RegisterTest("Pull: the frame's own enter and leave reach the insecure side under the wrappers", {
    description = "A registered frame's OnEnter and OnLeave tell the insecure side which frame is pointed, through our wrapper and again after another addon wrapped over it",
    run = function()
        if InCombatLockdown() then
            return Fail("a frame cannot be wrapped in combat")
        end
        local BeatPull = DebindPrivate.BeatPull
        local frame, err = CreateTestUnitFrame("player", "group")
        if not frame then return Fail(err) end
        AddTeardown(function() BeatPull.OnFrameLeave(frame) end)

        local function Enter() frame:GetScript("OnEnter")(frame, false) end
        local function Leave() frame:GetScript("OnLeave")(frame, false) end

        Enter()
        if BeatPull.Pointed() ~= frame then
            return Fail("entering told the insecure side nothing under our own wrapper")
        end
        Leave()
        if BeatPull.Pointed() ~= nil then
            return Fail("leaving told the insecure side nothing under our own wrapper")
        end

        -- Theirs go on over ours, and the reassembly a tick later takes every wrapper off and puts
        -- them back.
        local header = FakeHeader()
        SecureHandlerWrapScript(frame, "OnEnter", header, "-- theirs")
        SecureHandlerWrapScript(frame, "OnLeave", header, "-- theirs")
        coroutine.yield(0)
        coroutine.yield(0)
        if type(DebindPrivate.ccframes[frame]) ~= "table" then
            return Fail("the frame was stood down after one foreign wrap, so nothing can be judged")
        end

        Enter()
        if BeatPull.Pointed() ~= frame then
            return Fail("entering told the insecure side nothing after another addon wrapped over us")
        end
        Leave()
        if BeatPull.Pointed() ~= nil then
            return Fail("leaving told the insecure side nothing after another addon wrapped over us")
        end
        return Pass("told under our wrapper, and under theirs and ours put back")
    end,
})
