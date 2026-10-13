local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local AddTeardown = Kit.AddTeardown
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local ReadRoleMap = Kit.ReadRoleMap
local WaitForRoleMap = Kit.WaitForRoleMap

-- The client behaviour the role map's hook is built on: does `SetAttribute` with a value the
-- frame already holds still raise a **wrapped** `OnAttributeChanged`?
--
-- **Only the game can answer.** It is not documented anywhere, and the headless harness records
-- wrapped bodies rather than running them. It was measured in game on
-- 2026-08-28; this is what will notice the day the client stops doing it.
--
-- If it goes red, the role map stops updating on any layout where the roster did not change, and
-- nothing else says so -- `UnitWatch.lua`'s hook rides the header's last child, and that child is
-- written with the same `nil` on almost every pass.
RegisterTest("Unchanged attribute writes still raise a wrapped handler", {
    description = "SetAttribute with the value already there fires OnAttributeChanged, which the role map's hook needs",
    run = function()
        if InCombatLockdown() then
            return Fail("wrapping is blocked in combat")
        end

        local header = CreateFrame("Frame", nil, nil, "SecureFrameTemplate")
        local target = CreateFrame("Frame", nil, nil, "SecureFrameTemplate")

        local fired = 0
        function target:DebindTestRoleProbe()
            fired = fired + 1
        end

        SecureHandlerWrapScript(target, "OnAttributeChanged", header, [[
            self:CallMethod("DebindTestRoleProbe")
        ]])
        AddTeardown(function()
            SecureHandlerUnwrapScript(target, "OnAttributeChanged")
        end)

        -- The first write is a real change, so it is not evidence. The two after it are not.
        target:SetAttribute("debindprobe", "raid1")
        local baseline = fired
        target:SetAttribute("debindprobe", "raid1")
        target:SetAttribute("debindprobe", "raid1")

        if fired <= baseline then
            return Fail(format("only the changing write fired (%d), so the role map would "
                .. "stop updating whenever the roster held still", fired))
        end

        -- Writing `nil` onto a field that is already absent is the case the tidy loop actually
        -- runs on every child past the ones it filled.
        local before = fired
        target:SetAttribute("debindprobenil", nil)
        target:SetAttribute("debindprobenil", nil)
        if fired <= before then
            return Fail("writing nil onto an absent attribute raised nothing")
        end

        return Pass(format("%d fires for 5 writes", fired))
    end,
})

-- The role headers are the only thing that fills `UnitRoles`, and a header can only hold as many
-- people as it has child frames. Those frames cannot be made during combat, so the rebuild has to
-- have made them already.
--
-- **The hook has to be on the header's highest child.** `configureChildren` writes `unit` on every
-- child it has and the highest one is the last of those writes, so a hook anywhere below it reads
-- a half-placed arrangement. Growing the header moves it, and this is where that lands in a real
-- header rather than a recording.
RegisterTest("A role condition widens the role headers", {
    description = "Asking about a role gives tank/healer/damager a slot per raid member and leaves the hook on the last one",
    run = function()
        if InCombatLockdown() then
            return Fail("growing a header needs the secure handler API")
        end

        InsertAction({
            type = Constants.SPELL, value = 585, key = "BUTTON3",
            units = { unitframe = { role = Constants.ROLE_TANK,
                frameTypes = Constants.FRAMETYPE_ALL } },
        })
        ApplyBindings()

        local seen = {}
        for _, alias in ipairs({ "tank", "healer", "damager" }) do
            local header = DebindPrivate.UnitWatchHeaders[alias]
            if not header then
                return Fail(alias .. " has no header")
            end
            if not header:IsShown() then
                return Fail(alias .. " was not shown")
            end

            local count = 0
            while header:GetAttribute("child" .. (count + 1)) do
                count = count + 1
            end
            if count ~= Constants.MAX_ROLE_SLOTS then
                return Fail(format("%s has %d children, wanted %d",
                    alias, count, Constants.MAX_ROLE_SLOTS))
            end
            if header:GetAttribute("unitsPerColumn") ~= Constants.MAX_ROLE_SLOTS then
                return Fail(format("%s fills only %s of them",
                    alias, tostring(header:GetAttribute("unitsPerColumn"))))
            end
            seen[#seen + 1] = alias .. "=" .. count
        end

        -- **The table standing is what says all three stand.** Looking at the headers alone misses
        -- three switched on with no table, where nothing judges the role and the condition passes quietly.
        ReadRoleMap()
        local roleMap = WaitForRoleMap()
        if not roleMap then
            return Fail("the restricted environment never answered")
        end
        if not roleMap.present then
            return Fail("the headers are up but the role map is not")
        end

        return Pass(table.concat(seen, ", ") .. format(", map=%d", roleMap.count))
    end,
})
