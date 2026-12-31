local _, Bench = ...
local Kit = Bench.Kit

local DebindPrivate
Kit.OnDebind(function(private)
    DebindPrivate = private
end)

local RegisterTest = Kit.RegisterTest
local Pass = Kit.Pass
local Fail = Kit.Fail
local WaitUntil = Kit.WaitUntil
local AddTeardown = Kit.AddTeardown

-----------------------------------------------------------
-- What the client does that our code stands on
-----------------------------------------------------------

-- **None of our code is in the path of a case here**, so a pass holds until the client changes, and each is
-- asked once per game build (`oncePerBuild`, `Runner.lua`). A case that went through a function of ours
-- would go on reading as passed after we broke that function. What is read off Debind is the ids of two of
-- its tables, and `dataStamp` asks again when they change.

local function OnCamelot()
    return select(4, GetBuildInfo()) < 100000
end

--- What `ids` hold, as one short text: any id added, taken out or changed answers another.
local function StampOf(ids)
    table.sort(ids)
    local sum = 0
    for i = 1, #ids do
        sum = (sum * 31 + ids[i]) % 2147483647
    end
    return format("%d ids, %d", #ids, sum)
end

-- Why `BOSS_WATCH_SNIPPET` empties the hover slot itself: the client's wrapper runs our enter and leave
-- bodies only where `motion` is true.
RegisterTest("Client: a frame under a still pointer comes and goes without motion", {
    description = "OnEnter and OnLeave say motion=false for a frame shown and hidden under a pointer that does not move",
    oncePerBuild = true,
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

-- What an equipment slot action rests on: its attribute is the bare slot number. Read as an item id, the
-- press uses item 13, a real item, in place of the trinket, and nothing raises.
RegisterTest("Client: a bare number is an equipment slot to the item parser", {
    description = "SecureCmdItemParse reads \"13\" as the slot 13 and not as an item id",
    oncePerBuild = true,
    run = function()
        local name, bag, slot = SecureCmdItemParse("13")
        if bag ~= nil or tostring(slot) ~= "13" then
            return Fail(format("parsed as bag=%s slot=%s, it should be bag=nil slot=13", tostring(bag), tostring(slot)))
        end
        return Pass(format("slot 13, worn=%s", tostring(name)))
    end,
})

--- The ids of camelot's dispel and buff lists (`SpecSpells_Camelot.lua`), each with where it stands.
local function DispelAndBuffIDs()
    local ids, where = {}, {}
    for spec, fields in pairs(DebindPrivate.SpecSpellData) do
        for _, field in ipairs({ "dispel", "dispel2", "raidbuff" }) do
            for _, entry in ipairs(fields[field] or {}) do
                for _, spellID in pairs({ entry.cast, entry.known }) do
                    ids[#ids + 1] = spellID
                    where[spellID] = format("%d %s %d", spec, field, spellID)
                end
            end
        end
    end
    return ids, where
end

-- The ids were read off trainer records and wowhead. One mistyped passes every headless spec, which takes
-- the table as given, and the action casts nothing on that class. **Retail is left out**: the shadow
-- priest's 213634 is a talent and answers nothing on a character without it (`SpecSpells_Mainline.lua`), so
-- a name check there fails on a correct id.
RegisterTest("Client: every camelot dispel and buff id is a spell", {
    description = "Each entry of every class's dispel, dispel2 and raidbuff list in camelot's table has a spell name",
    oncePerBuild = true,
    dataStamp = function()
        return StampOf((DispelAndBuffIDs()))
    end,
    applies = function()
        return OnCamelot(), "not the camelot client"
    end,
    run = function()
        local ids, where = DispelAndBuffIDs()
        local missing = {}
        for _, spellID in ipairs(ids) do
            if not C_Spell.GetSpellName(spellID) then
                missing[#missing + 1] = where[spellID]
            end
        end
        if #missing > 0 then
            return Fail("no spell for " .. table.concat(missing, ", "))
        end
        if #ids == 0 then
            return Fail("the table had no entries to ask about")
        end
        return Pass(format("%d ids", #ids))
    end,
})

--- Every first rank in the generated table (`ClassSpells_Camelot.lua`), every class's. None where the table
--- did not load.
local function UnlearnedCandidates()
    local ids = {}
    for spellID, entry in pairs(DebindPrivate.CamelotSpells or {}) do
        if type(entry) == "table" then
            ids[#ids + 1] = spellID
        end
    end
    return ids
end

-- A candidate the client cannot name is dropped from the unlearned rows without a word, so an id the table
-- carries from an older build would simply never show.
RegisterTest("Client: a spell nobody has learned has its name", {
    description = "Each first rank in the generated table of camelot's spells has a spell name and icon",
    oncePerBuild = true,
    dataStamp = function()
        return StampOf(UnlearnedCandidates())
    end,
    applies = function()
        return OnCamelot(), "not the camelot client"
    end,
    run = function()
        local ids = UnlearnedCandidates()
        local missing = {}
        for _, spellID in ipairs(ids) do
            local info = C_Spell.GetSpellInfo(spellID)
            if not (info and info.name and info.iconID) then
                missing[#missing + 1] = spellID
            end
        end
        if #missing > 0 then
            table.sort(missing)
            return Fail("no spell for " .. table.concat(missing, ", "))
        end
        if #ids == 0 then
            return Fail("the table had no entries to ask about")
        end
        return Pass(format("%d ids", #ids))
    end,
})

--- The spells of this character's book that stand in it at two ranks or more, a list of ranks each.
local function RankedBookSpells()
    local byName, order = {}, {}
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
            local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
            local name = item and item.spellID and C_Spell.GetSpellName(item.spellID)
            if name then
                if not byName[name] then
                    byName[name] = {}
                    order[#order + 1] = name
                end
                local ranks = byName[name]
                ranks[#ranks + 1] = { id = item.spellID, name = name, subtext = C_Spell.GetSpellSubtext(item.spellID) }
            end
        end
    end
    local ranked = {}
    for i = 1, #order do
        if #byName[order[i]] > 1 then
            ranked[#ranked + 1] = byName[order[i]]
        end
    end
    return ranked
end

-- A pinned rank goes out as this text (`ComposeSpellCastName`). Resolved to the highest rank instead, the
-- press casts that one, and nothing on the screen says so.
RegisterTest("Client: Name(Rank N) is that rank's own spell", {
    description = "The name with a rank's subtext resolves to that rank's id, for every spell in the book with two ranks",
    oncePerBuild = true,
    applies = function()
        if not OnCamelot() then
            return false, "spells have no ranks on this client"
        end
        if #RankedBookSpells() == 0 then
            return false, "no spell in this character's book has two ranks"
        end
        return true
    end,
    run = function()
        local wrong, count = {}, 0
        for _, ranks in ipairs(RankedBookSpells()) do
            for _, rank in ipairs(ranks) do
                local text = format("%s(%s)", rank.name, rank.subtext or "")
                local info = C_Spell.GetSpellInfo(text)
                count = count + 1
                if not (info and info.spellID == rank.id) then
                    wrong[#wrong + 1] = format("%s -> %s (wanted %d)", text, tostring(info and info.spellID), rank.id)
                end
            end
        end
        if #wrong > 0 then
            return Fail(table.concat(wrong, ", "))
        end
        return Pass(format("%d ranks", count))
    end,
})

-- What brings back a key whose macro did not exist: the rebuild hangs on this event alone
-- (`Events.UPDATE_MACROS`), and `boundkey_spec` holds everything after it with an event it sends itself.
RegisterTest("Client: making a macro sends UPDATE_MACROS", {
    description = "UPDATE_MACROS comes after CreateMacro",
    oncePerBuild = true,
    run = function()
        local MACRO = "DebindTestMacro"
        if InCombatLockdown() then
            return Fail("a macro cannot be created in combat")
        end

        local heard = false
        local listener = CreateFrame("Frame")
        listener:RegisterEvent("UPDATE_MACROS")
        listener:SetScript("OnEvent", function() heard = true end)
        local function Heard() return heard end
        AddTeardown(function()
            listener:UnregisterAllEvents()
            if not InCombatLockdown() and GetMacroIndexByName(MACRO) > 0 then
                DeleteMacro(MACRO)
            end
        end)

        -- One left by a session that ended here. Its going may send the event as well, which would be
        -- heard as the making's.
        if GetMacroIndexByName(MACRO) > 0 then
            DeleteMacro(MACRO)
            WaitUntil(Heard, 1)
            heard = false
        end

        -- Asked of the store and not of the return value: `CreateMacro` raises where there is no room, and
        -- the 0 it could answer is true in Lua.
        pcall(CreateMacro, MACRO, 132219, "/say debtest")
        if GetMacroIndexByName(MACRO) == 0 then
            return Fail("the macro could not be created, the macro slots may be full")
        end
        if not WaitUntil(Heard, 3) then
            return Fail("the macro is there and UPDATE_MACROS never came")
        end
        return Pass("came")
    end,
})

-- What leaves a self or focus chord to an addon that holds it (`CastChords.lua`, `DirectLanding`): the
-- rebuild takes our overrides off and reads what is left. Were another owner's not reported, we would bind
-- over it and that addon's key would be dead with nothing said.
RegisterTest("Client: another owner's override answers once ours is taken off", {
    description = "A key two frames hold reports the other's override once one clears its own, whichever was set first",
    oncePerBuild = true,
    keys = { Kit.TEST_KEYS[1] },
    run = function()
        local KEY = Kit.TEST_KEYS[1]
        if InCombatLockdown() then
            return Fail("an override cannot be set in combat")
        end
        local ours, theirs = CreateFrame("Frame"), CreateFrame("Frame")
        AddTeardown(function()
            ClearOverrideBindings(ours)
            ClearOverrideBindings(theirs)
        end)

        local answer
        for _, order in ipairs({ { ours, theirs }, { theirs, ours } }) do
            for _, owner in ipairs(order) do
                SetOverrideBindingClick(owner, owner == ours, KEY, owner == ours and "DebindTestOurs" or "DebindTestTheirs")
            end
            ClearOverrideBindings(ours)
            answer = Kit.KeyAnswer(KEY)
            if answer ~= "CLICK DebindTestTheirs:LeftButton" then
                return Fail(format("with theirs set %s, %s answers %q", order[1] == theirs and "first" or "last", KEY, answer))
            end
            ClearOverrideBindings(theirs)
        end
        return Pass(answer)
    end,
})

-- **What the role map's hook is built on** (`UnitWatch.lua`): it rides the header's last child, which is
-- written with the same `nil` on almost every pass. Where a write that changes nothing raises nothing, the
-- role map stops moving on any layout the roster did not change, and nothing says so. Documented nowhere.
RegisterTest("Client: unchanged attribute writes still raise a wrapped handler", {
    description = "SetAttribute with the value already there fires a wrapped OnAttributeChanged",
    oncePerBuild = true,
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

        -- The first write is a real change, so it is not evidence. The two after it are.
        target:SetAttribute("debindprobe", "raid1")
        local baseline = fired
        target:SetAttribute("debindprobe", "raid1")
        target:SetAttribute("debindprobe", "raid1")

        if fired <= baseline then
            return Fail(format("only the changing write fired (%d), so the role map would "
                .. "stop updating whenever the roster held still", fired))
        end

        -- What the header does to every child past the ones it filled.
        local before = fired
        target:SetAttribute("debindprobenil", nil)
        target:SetAttribute("debindprobenil", nil)
        if fired <= before then
            return Fail("writing nil onto an absent attribute raised nothing")
        end

        return Pass(format("%d fires for 5 writes", fired))
    end,
})

-- What a `DEB2:` string carries its cells through (`DebindStorage/Export.lua`), whose keys are the address
-- of what is in them: a spec's number, and `"1"` for the character of an older string. One that comes back
-- as the other type puts every action in another layer, or in none.
RegisterTest("Client: CBOR, deflate and base64 hand a table's keys back with their types", {
    description = "The number keys 0 and 5 and the string key \"1\" come back from C_EncodingUtil as they went in",
    oncePerBuild = true,
    run = function()
        local util = C_EncodingUtil
        if not util then
            return Fail("this client has no C_EncodingUtil")
        end
        local text = util.EncodeBase64(util.CompressString(
            util.SerializeCBOR({ ["1"] = { [0] = "zero", [5] = "five" }, [2] = "two" }),
            Enum.CompressionMethod.Deflate, Enum.CompressionLevel.OptimizeForSize))
        local back = util.DeserializeCBOR(util.DecompressString(util.DecodeBase64(text), Enum.CompressionMethod.Deflate))
        if type(back) ~= "table" or type(back["1"]) ~= "table" then
            return Fail("the string key \"1\" is not there")
        end
        if back[2] ~= "two" or back["1"][0] ~= "zero" or back["1"][5] ~= "five" then
            return Fail(format("[2] is %s, [0] is %s and [5] is %s", tostring(back[2]), tostring(back["1"][0]),
                tostring(back["1"][5])))
        end
        return Pass("0, 2, 5 and \"1\" came back as they went in")
    end,
})

-- **All the tail-key beat stands on** (`BuildJudgeSnippet`): the manager writes `statehidden` on a
-- `state-visibility` driver that answers `show` on every one of its passes, changed or not. A compare added
-- to that branch of `resolveDriver` would stop every beat with no error, and nothing falls back. A frame of
-- the kit's own counts its writes against the passes `Kit.BeatWitness` counts.
RegisterTest("Client: the manager writes a show driver's statehidden on every pass", {
    description = "A state-visibility driver that always answers show has statehidden written on every pass of the state driver manager",
    oncePerBuild = true,
    run = function()
        local TICKS = 3
        if InCombatLockdown() then
            return Fail("a driver cannot be registered in combat")
        end
        local function Within(n)
            local period = tonumber(SecureStateDriverManager:GetAttribute("updatetime")) or 0.2
            return n * period + 1
        end

        local shown = CreateFrame("Frame", nil, nil, "SecureHandlerAttributeTemplate")
        shown:SetAttribute("_onattributechanged", [[
            if (name == "statehidden") then
                self:SetAttribute("seen", (self:GetAttribute("seen") or 0) + 1)
            end
        ]])
        RegisterAttributeDriver(shown, "state-visibility", "show")
        AddTeardown(function()
            if not InCombatLockdown() then
                UnregisterAttributeDriver(shown, "state-visibility")
            end
        end)
        -- Both counts are read between two of the manager's passes, so each pass either counted on
        -- both sides or on neither. The first wait lands on such a boundary.
        local witness = Kit.BeatWitness()
        local function Ticks() return witness:GetAttribute("ticks") or 0 end
        local first = Ticks()
        if not WaitUntil(function() return Ticks() > first end, Within(1)) then
            return Fail("the manager did not tick for the witness")
        end
        local fromTicks, fromSeen = Ticks(), shown:GetAttribute("seen") or 0
        if not WaitUntil(function() return Ticks() >= fromTicks + TICKS end, Within(TICKS)) then
            return Fail("the manager did not tick for the witness")
        end
        local ticks, seen = Ticks() - fromTicks, (shown:GetAttribute("seen") or 0) - fromSeen
        if seen < ticks then
            return Fail(format("statehidden was written %d times in %d manager passes", seen, ticks))
        end
        return Pass(format("%d writes in %d passes", seen, ticks))
    end,
})

-- **What pulling the beat in is** (`BeatPull.lua`): the event raised before the call returns, also for a
-- spell already loaded. A client that raised it later or not at all would leave every pull without an
-- answer: nothing breaks, and a key waits for the manager's own pass with Update Keys Every Frame on.
RegisterTest("Client: the spell load event comes inside the call for a loaded spell", {
    description = "C_Spell.RequestLoadSpellData for Auto Attack raises SPELL_DATA_LOAD_RESULT before it returns, every time",
    oncePerBuild = true,
    run = function()
        local CALLS = 20
        local EVENT = "SPELL_DATA_LOAD_RESULT"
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
