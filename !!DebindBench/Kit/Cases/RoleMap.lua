local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate, Constants
Kit.OnDebind(function(private)
    DebindPrivate, Constants = private, private.Constants
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local InsertAction = Kit.InsertAction
local ApplyBindings = Kit.ApplyBindings
local ReadRoleMap = Kit.ReadRoleMap
local WaitForRoleMap = Kit.WaitForRoleMap

-- The role headers are the only thing that fills `UnitRoles`, and a header can only hold as many
-- people as it has child frames. Those frames cannot be made during combat, so the rebuild has to
-- have made them already. **One short, and a raider past the last child has no role**: the condition
-- then answers wrong for that one unit, in a raid alone, and nothing raises.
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
