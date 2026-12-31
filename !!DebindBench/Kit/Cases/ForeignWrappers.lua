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
local CreateTestUnitFrame = Kit.CreateTestUnitFrame
local GetHoverUnit = Kit.GetHoverUnit
local FakeHeader = Kit.FakeHeader

-----------------------------------------------------------
-- Test Cases: standing on top of another addon's wrappers
--
-- `standing-on-top-of-foreign-wrappers.md`. The order of the chain and what each
-- script's gate does are headless (`tests/reassemble_spec.lua`); what needs the client is
-- everything the shim cannot be: that the sandbox accepts `RunFor` onto another header's handle at
-- all, and that a key another engine binds from inside its own body still reaches the binding table.
--
-- **`OnLeave` is what these drive, and that is not a choice.** Everything `Reassemble` takes off a
-- frame goes straight back on, so the enter and click chains are Blizzard's to walk and a real
-- cursor crossing a real frame is the only thing that walks them (`RunWrappedEnter` says why). The
-- one body we run ourselves is the leave body the client can no longer reach, and that one is
-- reachable from here.
--
-- **The other addon is one fake header and nothing else.** Standing a real unit frame pack up
-- would make the run depend on which pack is installed.
-----------------------------------------------------------

--- Runs our own body for one of the two hover scripts on this frame.
---
--- **The wrapped script itself cannot be fired from here, and that is settled rather than
--- suspected.** Every pre body in the chain reaches `CallRestrictedClosure`, which carries
--- `if (not issecure()) then error("Cannot call restricted closure from insecure code") end`
--- (`RestrictedExecution.lua`). `issecure()` is true only where the client called the handler from
--- C, which for these scripts means a real cursor crossing a real frame. `IsWrapEligible` is not
--- the gate -- it is `(not InCombatLockdown()) or frame:IsProtected()` and says nothing about who
--- called. **`securecall` cannot lift it and never could**: it keeps a callee's taint off the
--- caller, and clearing the caller's taint on the way in is the one thing it must not do, or the
--- whole idea of taint would be one call away from nothing. It is not an error trap either --
--- Blizzard writes `securecall(pcall, ...)` wherever it wants one.
---
--- **So this goes in through the door the rest of the kit already uses.** A snippet reached by
--- `SecureHandlerExecute` runs secure, because the client invokes the attribute handler itself, and
--- from inside it `RunFor` is as secure as the wrapper would have been.
---
--- **Enter runs our body alone, because that is all our wrapper holds.** Anything another addon
--- put on that script is a wrapper of its own further down the chain, and reaching it needs the
--- cursor.
local function RunWrappedEnter(frame)
    SecureHandlerSetFrameRef(DebindPrivate.BindingDriver, "debindtest_hover", frame)
    SecureHandlerExecute(DebindPrivate.BindingDriver, [[
        local button = self:GetFrameRef("debindtest_hover")
        self:RunFor(button, self:GetAttribute("setup_onenter"))
    ]])
end

--- Leave runs what the wrapper carries, which is our body and then the one leave body the client
--- can no longer reach.
---
--- **The two return values are honoured** rather than the post being called unconditionally. The
--- client runs a post body only where the pre answered a second value, and one of the cases below
--- exists to catch us failing to answer with one.
---
--- **`message` is named for our post the way the client names it.** `Wrapped_OnLeave` compiles a
--- post with the signature `self,message`; `RunFor` compiles with `self,...`, so without the line
--- in front our own body would read `message` as a global and hand the foreign post a nil. This is
--- the same prologue `FrameRegistry.lua` puts in front of the foreign body for the same reason.
local function RunWrappedLeave(frame)
    SecureHandlerSetFrameRef(DebindPrivate.BindingDriver, "debindtest_hover", frame)
    SecureHandlerExecute(DebindPrivate.BindingDriver, [[
        local button = self:GetFrameRef("debindtest_hover")
        local allow, message = self:RunFor(button, self:GetAttribute("setup_onleave_wrap"))
        if (allow ~= false and message ~= nil) then
            self:RunFor(button, "local message = ...\n" .. self:GetAttribute("setup_onleave_post"), message)
        end
    ]])
end

--- The other addon's header. Its pre bodies bind a key of its own and write a global into its own
--- managed environment, which is the pair of things a replay could get wrong: the key says the
--- body ran, and the environment says it ran in the right one. The key is a test key, so what it
--- answers is that body's binding and nobody else's (`Kit.KeyAnswer`).
local FAKE_KEY = Kit.TEST_KEYS[1]
local FAKE_ENTER = format([[
    fake_hovered = self
    control:SetBindingClick(true, %q, self:GetName(), "fake")
]], FAKE_KEY)
local FAKE_CLEAR = format([[
    fake_hovered = nil
    self:ClearBinding(%q)
]], FAKE_KEY)

--- Reads `fake_hovered` out of the fake header's **own** environment. Asked there rather than of
--- anything of ours: a value in one of our tables would not say whose environment ran the body,
--- and that is the half `RunFor` on their handle is there to buy.
local function FakeHovered()
    local header = FakeHeader()
    header.__hovered = nil
    SecureHandlerExecute(header, [[
        self:CallMethod("ReportHovered", fake_hovered and fake_hovered:GetName() or nil)
    ]])
    return header.__hovered
end

--- A frame with a hover binding on it, so filling and emptying the slot is something to look at.
local function HoverBoundFrame()
    InsertAction({
        type = Constants.SPELL, value = 585, key = "BUTTON3",
        units = { unitframe = {} },
    })
    ApplyBindings()
    return CreateTestUnitFrame("player", "group")
end

-- **Both engines work on one frame**, and the leave half is the one that could not be had before:
-- the client runs one leave body, so whoever is outermost takes it, and it was them. Ours empties
-- the hover slot on the way out and theirs binds their own key, in that order. Refused by the sandbox,
-- it is the other addon that quietly stops working, and we are the last anybody would suspect.
RegisterTest("Foreign wrappers: their leave and our hover both work on one frame", {
    description = "With another addon's wrap over ours, its leave and our hover both work",
    keys = { FAKE_KEY },
    run = function()
        if InCombatLockdown() then
            return Fail("wrapping a protected frame is blocked in combat")
        end

        local frame, err = HoverBoundFrame()
        if not frame then return Fail(err) end

        local header = FakeHeader()
        SecureHandlerWrapScript(frame, "OnLeave", header, FAKE_ENTER)
        AddTeardown(function()
            SecureHandlerExecute(header, FAKE_CLEAR)
        end)

        RunWrappedEnter(frame)
        if GetHoverUnit() ~= "player" then
            return Fail(format("our own enter did not fill the slot (hover=%s)",
                tostring(GetHoverUnit())))
        end

        RunWrappedLeave(frame)

        local bound = Kit.KeyAnswer(FAKE_KEY)
        if bound ~= "CLICK " .. frame:GetName() .. ":fake" then
            return Fail(format("their body did not bind %s (got %q)", FAKE_KEY, bound))
        end
        if FakeHovered() ~= frame:GetName() then
            return Fail(format("their body ran somewhere else: fake_hovered=%s",
                tostring(FakeHovered())))
        end
        if GetHoverUnit() ~= nil then
            return Fail(format("the cursor left and the slot still holds %s",
                tostring(GetHoverUnit())))
        end

        return Pass("their leave body ran in their own environment and our slot emptied")
    end,
})

-- **A post body runs on what its own pre answered with.** Ours is the wrapper the client calls now,
-- so a message their leave body produced has to be carried out of our own pre, back in through the
-- client, and handed on in our post -- three places it could be dropped, none of which raises
-- anything.
RegisterTest("Foreign wrappers: their post body is handed their own message", {
    description = "The post body of a leave we run in its place receives the message its own pre body returned",
    run = function()
        if InCombatLockdown() then
            return Fail("wrapping a protected frame is blocked in combat")
        end

        local frame, err = HoverBoundFrame()
        if not frame then return Fail(err) end

        local header = FakeHeader()
        SecureHandlerWrapScript(frame, "OnLeave", header, [[
            return nil, "carried"
        ]], [[
            fake_post = message
        ]])

        RunWrappedEnter(frame)
        RunWrappedLeave(frame)

        header.__post = nil
        SecureHandlerExecute(header, [[
            self:CallMethod("ReportPost", fake_post)
        ]])
        if header.__post ~= "carried" then
            return Fail(format("their post body saw %s", tostring(header.__post)))
        end

        return Pass("their post body was handed its own message")
    end,
})
