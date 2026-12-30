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

-----------------------------------------------------------
-- Test Cases: Boss Frame Covers (live)
-----------------------------------------------------------

-- The rules are `tests/bosscovers_spec.lua`'s, over a sandbox of our own. What only the client shows is
-- here: that its sandbox lets the sweep do what it does, that its state driver wakes the sweep again, and
-- what it tells a frame that comes and goes under a still pointer.
--
-- **The container is the kit's own**: anything of ours touching the real one would taint its pool. So
-- nothing here sees the client make a frame, nor the lockdown, nor a click, which has to be a real one.

local function Applies()
    if not BossFrameContainer then
        return false, "this client has no boss frame container"
    end
    if not DebindPrivate.TakesBlizzardFrames("boss") then
        return false, "Blizzard's boss frames are off in the settings screen"
    end
    return true
end

--- A container and what stands ready for it. The player is the boss. `fill` puts in what is there before
--- the boss comes.
local function StandInContainer(fill)
    Kit.InsertAction({
        type = Constants.SPELL, value = 585, key = "BUTTON3",
        units = { unitframe = { frameTypes = Constants.FRAMETYPE_BOSS } },
    })
    Kit.ApplyBindings()

    local container = CreateFrame("Frame", nil, UIParent)
    container:SetSize(100, 100)
    container:SetPoint("CENTER")
    if fill then
        fill(container)
    end
    local covers, watches = DebindPrivate.BossFrameCovers.StandIn(container, "player")
    AddTeardown(function()
        DebindPrivate.BossFrameCovers.StandIn(nil)
        container:Hide()
    end)
    return container, covers, watches
end

--- **Without a name, and new each time**: a frame an earlier run registered has a row, and one with a row
--- is not covered.
local function AddBossFrame(container)
    local frame = CreateFrame("Button", nil, container, "SecureUnitButtonTemplate")
    frame:SetSize(60, 30)
    frame:SetPoint("CENTER")
    frame:SetAttribute("unit", "player")
    return frame
end

local function WaitForCover(covers, frame)
    return WaitUntil(function()
        for _, cover in ipairs(covers) do
            if cover:GetParent() == frame then
                return cover
            end
        end
    end, 2)
end

RegisterTest("Boss frame covers: a frame that comes late is covered", {
    description = "The sweep asks again until a boss has its frame, then puts a cover on it that takes its clicks for its unit",
    applies = Applies,
    run = function()
        if InCombatLockdown() then
            return Fail("covers cannot be made in combat")
        end

        local container, covers, watches = StandInContainer()
        if #covers == 0 then
            return Fail("no cover was made")
        end

        -- The body leaves this in the attribute while the boss has no frame, and the driver writes over it
        -- on its next tick. A client that did not would never run the body again.
        if not WaitUntil(function() return watches[1]:GetAttribute("state-unitexists") == "again" end, 2) then
            return Fail(format("the watch holds %s with no frame to cover, it should be asking again",
                tostring(watches[1]:GetAttribute("state-unitexists"))))
        end

        local frame = AddBossFrame(container)
        local cover = WaitForCover(covers, frame)
        if not cover then
            return Fail("nothing covered a frame added after the boss came")
        end

        if not cover:IsVisible() then
            return Fail("the cover is on the frame and does not show")
        end
        local width, height = cover:GetSize()
        if math.abs(width - 60) > 0.5 or math.abs(height - 30) > 0.5 then
            return Fail(format("the cover is %.1f by %.1f, the frame is 60 by 30", width, height))
        end
        if cover:GetFrameLevel() <= frame:GetFrameLevel() then
            return Fail(format("the cover is at level %d, under the frame's %d",
                cover:GetFrameLevel(), frame:GetFrameLevel()))
        end
        if not cover:CanPropagateMouseMotion() then
            return Fail("the frame under the cover does not hear the pointer")
        end

        if Kit.ReadEffectiveUnit(cover) ~= "player" then
            return Fail(format("the cover's unit is %s, the frame's is player", tostring(Kit.ReadEffectiveUnit(cover))))
        end
        -- The container moves a frame to another boss by this one write.
        Kit.SetFrameUnit(frame, Kit.UNIT_TOKEN_ABSENT)
        if Kit.ReadEffectiveUnit(cover) ~= Kit.UNIT_TOKEN_ABSENT then
            return Fail(format("the frame's unit moved and the cover's is %s", tostring(Kit.ReadEffectiveUnit(cover))))
        end
        Kit.SetFrameUnit(frame, "player")

        for _, edge in ipairs({
            { false, "casting on the release", "debindnull", "debind1" },
            { true, "casting on the press", "debind1", "debindnull" },
        }) do
            local onMouseDown, mode, wantPress, wantRelease = unpack(edge)
            Kit.CastOnMouseDown(onMouseDown)
            local press = Kit.RunClickWrapper(cover, "MiddleButton", true)
            local release = Kit.RunClickWrapper(cover, "MiddleButton", false)
            if press ~= wantPress or release ~= wantRelease then
                return Fail(format("%s, a bound click on the cover answered %s and %s, it should be %s and %s",
                    mode, tostring(press), tostring(release), wantPress, wantRelease))
            end
        end

        return Pass("asked again, covered, unit and click follow the frame on both edges")
    end,
})

-- The emptying calls a body of the driver's from inside the watch's, and asks a frame's handle about the
-- pointer. Where the sandbox does not allow either, the slot stays and nothing says so.
RegisterTest("Boss frame covers: a frame the pointer is not on leaves the hover slot", {
    description = "Once a boss has its frame, the hover slot lets go of a frame of the container that is not under the pointer",
    applies = Applies,
    run = function()
        if InCombatLockdown() then
            return Fail("registering a frame is blocked in combat")
        end

        local frame
        StandInContainer(function(container)
            frame = AddBossFrame(container)
            -- Off the screen, where no pointer is.
            frame:ClearAllPoints()
            frame:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -500, -500)
            DebindPrivate.RegisterFrame(frame, "boss")
        end)
        if type(DebindPrivate.ccframes[frame]) ~= "table" then
            return Fail("RegisterFrame did not take the frame")
        end

        -- **In the frame the watch was set in**, so ahead of the tick it answers on.
        Kit.HoverEnter(frame)
        AddTeardown(function() Kit.HoverLeave(frame) end)
        if Kit.GetHoverUnit() ~= "player" then
            return Fail(format("hover=%s after entering, it should be player", tostring(Kit.GetHoverUnit())))
        end
        if not Kit.WaitForHoverSlot(false, 2) then
            return Fail("the slot still holds a frame the pointer is not on")
        end
        return Pass("the slot let go")
    end,
})

-- Why the slot has to be emptied by hand (`BOSS_WATCH_SNIPPET`): the client's wrapper runs our enter and
-- leave bodies only where `motion` is true. Were it true here, the emptying would be work for nothing.
RegisterTest("Boss frame covers: a frame under a still pointer comes and goes without motion", {
    description = "OnEnter and OnLeave say motion=false for a frame shown and hidden under a pointer that does not move",
    run = function()
        local entered, left
        local frame = CreateFrame("Frame", nil, UIParent)
        frame:SetAllPoints(UIParent)
        frame:SetFrameStrata("TOOLTIP")
        frame:SetFrameLevel(9000)
        frame:Hide()
        frame:EnableMouse(true)
        frame:SetMouseClickEnabled(false)
        frame:SetScript("OnEnter", function(_, motion) entered = { motion = motion } end)
        frame:SetScript("OnLeave", function(_, motion) left = { motion = motion } end)
        AddTeardown(function() frame:Hide() end)

        local x, y = GetCursorPosition()
        frame:Show()
        WaitUntil(function() return entered end, 1)
        frame:Hide()
        WaitUntil(function() return left end, 1)

        local nowX, nowY = GetCursorPosition()
        if x ~= nowX or y ~= nowY then
            return Fail("the pointer moved during the case: leave it still inside the game window")
        end
        if not entered or not left then
            return Fail(format("enter %s, leave %s: leave the pointer inside the game window",
                entered and "came" or "did not come", left and "came" or "did not come"))
        end
        if entered.motion or left.motion then
            return Fail(format("enter said motion=%s and leave motion=%s, both should be false",
                tostring(entered.motion), tostring(left.motion)))
        end
        return Pass("both came with motion=false")
    end,
})
