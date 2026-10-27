local _, Bench = ...;

--- `/debbench itemload` and `/debbench spellload`: what the client answers for a load through
--- Blizzard's `Item` and `Spell`, so that `tests/wow_shim.lua`'s stand-ins can be held to it. The row
--- (`LateValue` and `Load`, DebindUI/Frames/Templates.lua) stands on answers no change of ours can
--- move: which ids the existence check refuses, whether the loader raises on those, whether a load's
--- callback runs inside the request or later, and what `NameAndIconForAction` reads before and after
--- the load (ActionNames.lua, Spells.lua).
---
--- **Nothing is read off an id before it is asked for** but the existence check and the cache check:
--- reading a value may itself start a load, and the request would then measure that load. Whether it
--- does is measured on ids of their own that are never asked for ("read only"), with the result event
--- watched for every id touched.
local WAIT = 10;

local function Answer(fn, ...)
    local ok, answer = pcall(fn, ...);
    return ok and tostring(answer) or ("raised " .. tostring(answer));
end

local function SpellInfoField(id, field)
    local info = C_Spell.GetSpellInfo(id);
    return info and info[field];
end

--- Mage, priest and warlock spells, for a character of another class. On a client with ranks each is
--- the spell's first rank.
local OTHER_CLASS_SPELLS = { 116, 2061, 348, 133, 585, 172 };

local KINDS = {
    item = {
        event = "ITEM_DATA_LOAD_RESULT",
        Exists = function(id) return C_Item.DoesItemExistByID(id); end,
        Cached = function(id) return C_Item.IsItemDataCachedByID(id); end,
        Values = function(id)
            return format("GetItemNameByID %s, GetItemIconByID %s",
                Answer(C_Item.GetItemNameByID, id), Answer(C_Item.GetItemIconByID, id));
        end,
        Ask = function(id, callback)
            return Item:CreateFromItemID(id):ContinueWithCancelOnItemLoad(callback);
        end,
        --- The Hearthstone, which a character carries, then old raid legendaries a character is
        --- unlikely to have seen. Whether each was cached is the "before" column.
        Ids = function()
            return {
                { "carried", 6948, "ask" },
                { "old legendary", 19019, "ask" },
                { "old legendary", 17182, "ask" },
                { "old legendary", 32837, "ask" },
                { "old legendary, GetItemInfoInstant read", 49623, "instant" },
                { "old legendary, name and icon read", 71086, "read" },
                { "id 1", 1, "ask" },
                { "zero", 0, "ask" },
                { "negative", -1, "ask" },
                { "far past every item", 999999999, "ask" },
            };
        end,
    },
    spell = {
        event = "SPELL_DATA_LOAD_RESULT",
        Exists = function(id) return C_Spell.DoesSpellExist(id); end,
        Cached = function(id) return C_Spell.IsSpellDataCached(id); end,
        Values = function(id)
            return format("GetSpellInfo name %s, iconID %s, GetSpellSubtext %s",
                Answer(SpellInfoField, id, "name"), Answer(SpellInfoField, id, "iconID"),
                Answer(C_Spell.GetSpellSubtext, id));
        end,
        Ask = function(id, callback)
            return Spell:CreateFromSpellID(id):ContinueWithCancelOnSpellLoad(callback);
        end,
        Ids = function()
            local ids = { { "Auto Attack, every character's", 6603, "ask" } };
            for i, id in ipairs(OTHER_CLASS_SPELLS) do
                ids[#ids + 1] = { "another class's", id, i <= 3 and "ask" or "read" };
            end
            ids[#ids + 1] = { "zero", 0, "ask" };
            ids[#ids + 1] = { "negative", -1, "ask" };
            ids[#ids + 1] = { "far past every spell", 999999999, "ask" };
            return ids;
        end,
    },
};

local frames = {};

local function Run(kindName)
    local kind = KINDS[kindName];
    local function State(id)
        return format("exists %s, cached %s", Answer(kind.Exists, id), Answer(kind.Cached, id));
    end

    local ids = kind.Ids();
    local results = {};
    local frame = frames[kindName] or CreateFrame("Frame");
    frames[kindName] = frame;
    frame:SetScript("OnEvent", function(_, _, id, success)
        local result = results[id];
        if (result) then
            result.events[#result.events + 1] = format("%s@%.0fms", tostring(success), debugprofilestop() - result.started);
        end
    end);
    frame:RegisterEvent(kind.event);

    for _, entry in ipairs(ids) do
        local id, mode = entry[2], entry[3];
        if (not results[id]) then
            local result = { before = State(id), events = {} };
            results[id] = result;
            result.started = debugprofilestop();
            if (mode == "ask") then
                local inCall = true;
                local ok, err = pcall(kind.Ask, id, function()
                    result.arrived = format("%s, %.0fms: %s; %s", inCall and "inside the request" or "later",
                        debugprofilestop() - result.started, State(id), kind.Values(id));
                end);
                inCall = false;
                result.request = ok and "asked" or ("raised " .. tostring(err));
            elseif (mode == "read") then
                result.read = kind.Values(id);
            elseif (mode == "instant") then
                result.read = format("GetItemInfoInstant %s", Answer(C_Item.GetItemInfoInstant, id));
            end
        end
    end

    Bench.Print(format("%sload: asked; the report follows in %ds", kindName, WAIT));
    C_Timer.After(WAIT, function()
        frame:UnregisterEvent(kind.event);
        frame:SetScript("OnEvent", nil);
        for _, entry in ipairs(ids) do
            local label, id, mode = entry[1], entry[2], entry[3];
            local result = results[id];
            local what;
            if (mode == "ask") then
                what = format("request %s | callback %s", result.request,
                    result.arrived or format("not within %ds", WAIT));
            else
                what = "not asked; read: " .. result.read;
            end
            Bench.Print(format("%s %s %d | before: %s | %s | %s %s | after: %s; %s",
                kindName, label, id, result.before, what, kind.event,
                #result.events > 0 and table.concat(result.events, " ") or "none",
                State(id), kind.Values(id)));
        end
    end);
end

Bench.AddCommand("itemload", "what the client answers for an item load", function() Run("item"); end);
Bench.AddCommand("spellload", "what the client answers for a spell load", function() Run("spell"); end);
