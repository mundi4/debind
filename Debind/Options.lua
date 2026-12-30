local _, DebindPrivate = ...;
local Constants = DebindPrivate.Constants;

local luatype = type;

--- What has to happen after a write for it to take effect, as `SetOption` answers it. The rebuild is
--- asked for here; the reload is the reader's to do.
local REBUILD, RELOAD = "rebuild", "reload";

--- The units a reader may keep themselves out of. `damager` is not one: it answers the role map rather
--- than a `@unit`, so leaving yourself out of it would leave your own role unknown to every binding that
--- reads that map.
DebindPrivate.EXCLUDE_PLAYER_UNITS = { "tank", "healer", "maintank", "mainassist" };

--- `members` of an option whose names are not ours to list: the folders of other addons.
local ANY_NAME = {};

--- **Every option there is, and the only list of them.** The readers, the one writer, the reset, the
--- account backup, the check of a received one and the login snapshot all go by it, so an option is added
--- here and nowhere else. `tools/check-options.js` fails on a core file that reads a stored option past it.
---
--- * `path`: where `DebindPrivate.Options` stores it. With `members` a table stands there, holding one
---   value per name, and `GetOption` and `SetOption` are given the name.
--- * `default`: the value while nothing is stored. Its type is the option's type, and the option is
---   stored only while it is something else: absent has to go on meaning the default, which is how every
---   profile so far was written.
--- * `values`: the values it takes, in the order a list shows them. Or `min`, `max` and `step`. A
---   boolean needs neither.
--- * `stored`: what is stored for a value, where that is not the value itself.
--- * `after`: `REBUILD`, `RELOAD`, or nil for an option read where it is used. **`RELOAD` is a promise
---   that nothing changes before one**, kept by every gate reading `OptionAtLogin`.
---   `tools/check-reload-options.js` reads the rows for it, so a row stays on one line.
local OPTIONS = {
    { name = "selfCast", path = { "selfCast" }, default = true, after = REBUILD },
    { name = "focusCast", path = { "focusCast" }, default = true, after = REBUILD },
    { name = "hoverCastMode", path = { "hoverCastMode" }, default = "unitframe", values = { "unitframe", "mouseover" }, after = REBUILD },
    { name = "giveBackWhenNoActionRuns", path = { "giveBackWhenNoActionRuns" }, default = false, after = REBUILD },
    { name = "giveBackOnReplacedBar", path = { "giveBackOnReplacedBar" }, default = false, after = REBUILD },
    { name = "giveBackInPetBattle", path = { "giveBackInPetBattle" }, default = true, after = REBUILD },
    { name = "giveBackInBindingContext", path = { "giveBackInBindingContext" }, default = true, after = REBUILD },
    { name = "excludePlayer", path = { "excludePlayer" }, default = false, members = DebindPrivate.EXCLUDE_PLAYER_UNITS, after = REBUILD },
    { name = "unitframeUseMouseDown", path = { "unitframeUseMouseDown" }, default = "game", values = { "game", "down", "up" }, stored = { down = true, up = false }, after = REBUILD },
    { name = "blizzardFrames", path = { "frameBlacklist", "blizzard" }, default = true, members = { "player", "pet", "target", "party", "raid", "boss", "arena" }, after = RELOAD },
    { name = "addonFrames", path = { "frameBlacklist", "addons" }, default = true, members = ANY_NAME, after = RELOAD },
    { name = "otherAddonFrames", path = { "frameBlacklist", "other" }, default = true, after = RELOAD },
    { name = "switchMessages", path = { "switchMessages" }, default = true },
    { name = "stateDriverPeriod", path = { "stateDriverPeriod" }, default = Constants.STATE_DRIVER_UPDATETIME_DEFAULT, min = 0, max = Constants.STATE_DRIVER_UPDATETIME_DEFAULT, step = 0.01, after = REBUILD },
};

local byName = {};
for _, row in ipairs(OPTIONS) do
    byName[row.name] = row;
end

local function RowOf(name)
    local row = byName[name];
    if (not row) then
        error("Debind: no option named " .. tostring(name), 3);
    end
    return row;
end

local function Holds(list, value)
    for i = 1, #list do
        if (list[i] == value) then
            return true;
        end
    end
    return false;
end

local function Takes(row, value)
    if (luatype(value) ~= luatype(row.default)) then
        return false;
    end
    if (row.values) then
        return Holds(row.values, value);
    end
    -- NaN fails both comparisons.
    return row.min == nil or (value >= row.min and value <= row.max);
end

--- The value `raw` stands for, or nil where the option has no such value.
local function ValueOf(row, raw)
    if (row.stored) then
        for value, stored in pairs(row.stored) do
            if (stored == raw) then
                return value;
            end
        end
        return nil;
    end
    if (Takes(row, raw)) then
        return raw;
    end
    return nil;
end

--- What `options` holds at the row's `path`, or nil once a step of it is no table.
local function StoredAt(row, options)
    local at = options;
    for _, step in ipairs(row.path) do
        if (luatype(at) ~= "table") then
            return nil;
        end
        at = at[step];
    end
    return at;
end

local function RawOf(row, options, member)
    local at = StoredAt(row, options);
    if (row.members) then
        if (luatype(at) ~= "table") then
            return nil;
        end
        return at[member];
    end
    return at;
end

--- **A stored value the option does not take reads as the default and is left as it is** until the
--- reader writes that option: a later version may have written it, and this one has no reason to lose it.
local function Read(row, options, member)
    local value = ValueOf(row, RawOf(row, options, member));
    if (value == nil) then
        return row.default;
    end
    return value;
end

--- The value in effect. `member` names which one of an option that has `members`; a name with nothing
--- stored reads as the default, one no list has included.
function DebindPrivate.GetOption(name, member)
    return Read(RowOf(name), DebindPrivate.Options, member);
end

--- What `raw` would read as, were it what the option stores.
function DebindPrivate.OptionValueOf(name, raw)
    local row = RowOf(name);
    local value = ValueOf(row, raw);
    if (value == nil) then
        return row.default;
    end
    return value;
end

--- The one writer. Answers the row's `after`, or nil where that was stored already and nothing was
--- written. **A value or a name the option does not have raises and writes nothing**: everything that can
--- be picked was offered from the row (`DescribeOption`), so one that is not in it is the caller's defect.
---
--- In a fight too: it is stored now, and the rebuild it asks for runs when the fight ends
--- (`ApplyOptions`).
function DebindPrivate.SetOption(name, value, member)
    local row = RowOf(name);
    if (row.members == nil) then
        if (member ~= nil) then
            error("Debind: the option " .. name .. " has no " .. tostring(member), 2);
        end
    elseif (luatype(member) ~= "string" or (row.members ~= ANY_NAME and not Holds(row.members, member))) then
        error("Debind: the option " .. name .. " has no " .. tostring(member), 2);
    end
    -- Ahead of the check: a slider holds its value in single precision, and its top end comes back a hair
    -- over `max`.
    if (row.step and luatype(value) == "number") then
        value = floor(value / row.step + 0.5) * row.step;
    end
    if (not Takes(row, value)) then
        error("Debind: the option " .. name .. " does not take " .. tostring(value), 2);
    end

    local raw;
    if (value ~= row.default) then
        if (row.stored) then
            raw = row.stored[value];
        else
            raw = value;
        end
    end
    if (RawOf(row, DebindPrivate.Options, member) == raw) then
        return nil;
    end

    local at, last = DebindPrivate.Options, #row.path;
    for i = 1, row.members and last or last - 1 do
        local step = row.path[i];
        if (luatype(at[step]) ~= "table") then
            at[step] = {};
        end
        at = at[step];
    end
    at[row.members and member or row.path[last]] = raw;

    DebindPrivate.ProfileWritten(row.after == REBUILD and Constants.REBUILD.OPTIONS or Constants.NOTHING_TO_REBUILD);
    return row.after;
end

local function CopyList(list)
    return list and { unpack(list) };
end

--- What an option may be, for a screen to offer: copies, so the row stays ours. `members` is nil too for
--- one whose names are not listed.
function DebindPrivate.DescribeOption(name)
    local row = RowOf(name);
    return {
        default = row.default,
        values = CopyList(row.values),
        members = row.members ~= ANY_NAME and CopyList(row.members) or nil,
        min = row.min,
        max = row.max,
        step = row.step,
    };
end

--- The two tables under `frameBlacklist`, planted where nothing is stored.
---
--- **One cell for the blacklist, with a table under it per kind of name.** The Blizzard side is
--- keyed by frame type and the addon side by folder name, and nothing stops an addon folder from
--- being called `raid`: flattened into one table those two collide and a row goes wrong with
--- nothing said. `other` sits beside them rather than inside `addons` for the same reason - a name
--- reserved in there is a name an addon may have.
function DebindPrivate.EnsureOptionsShape(options)
    if (options.frameBlacklist == nil) then
        options.frameBlacklist = {};
    end
    local blacklist = options.frameBlacklist;
    if (luatype(blacklist) ~= "table") then
        return;
    end
    if (blacklist.blizzard == nil) then
        blacklist.blizzard = {};
    end
    if (blacklist.addons == nil) then
        blacklist.addons = {};
    end
end

--- Every option back to its default.
function DebindPrivate.ResetOptions()
    local options = DebindPrivate.Options;
    for _, row in ipairs(OPTIONS) do
        options[row.path[1]] = nil;
    end
    DebindPrivate.EnsureOptionsShape(options);
    DebindPrivate.ProfileWritten(Constants.REBUILD.OPTIONS);
end

--- What the `RELOAD` options held at login, and **what every gate that reads one reads**
--- (`OptionAtLogin`). The stored table moves the moment a box is ticked and a frame already wired stays
--- wired, so a gate on the live value would leave half the screen on one answer and half on the other.
---
--- Empty until `InitDB` fills it, which is what the doors firing during the load see
--- (`ClickCastTable.lua` attaches at file scope), and empty for good in the profile `StandDown` hands out:
--- both read as the defaults.
DebindPrivate.optionsAtLogin = {};

--- **Also taken again after the pre-rename import** (`Legacy.lua`), which swaps `options` out at
--- PLAYER_LOGIN. Without that the session runs on the snapshot of an empty table and every gate
--- reading it answers "ours" for frames the reader had taken out.
function DebindPrivate.TakeOptionsSnapshot(options)
    local snapshot = {};
    for _, row in ipairs(OPTIONS) do
        if (row.after == RELOAD) then
            local top = row.path[1];
            local value = options[top];
            snapshot[top] = luatype(value) == "table" and CopyTable(value) or value;
        end
    end
    DebindPrivate.optionsAtLogin = snapshot;
end

--- `GetOption` for a `RELOAD` option, as it was at login.
function DebindPrivate.OptionAtLogin(name, member)
    return Read(RowOf(name), DebindPrivate.optionsAtLogin, member);
end

--- Whether an option read once at login has moved since. **Compared rather than flagged**, so setting a
--- box back the way it was answers no, and so does a reset of a profile already at the defaults.
function DebindPrivate.IsReloadRequired()
    local before, now = DebindPrivate.optionsAtLogin, DebindPrivate.Options;
    for _, row in ipairs(OPTIONS) do
        if (row.after == RELOAD) then
            if (row.members == nil) then
                if (Read(row, before) ~= Read(row, now)) then
                    return true;
                end
            else
                for _, side in ipairs({ before, now }) do
                    local held = StoredAt(row, side);
                    for member in pairs(luatype(held) == "table" and held or {}) do
                        if (Read(row, before, member) ~= Read(row, now, member)) then
                            return true;
                        end
                    end
                end
            end
        end
    end
    return false;
end

--- A copy of `options` with only what an option takes, for an account backup and for one received.
--- **A name under `members` is not checked against the list**: nothing asks for a name it does not know.
function DebindPrivate.CopyKnownOptions(options)
    local copy = {};
    for _, row in ipairs(OPTIONS) do
        local held = StoredAt(row, options);
        local taken;
        if (row.members) then
            if (luatype(held) == "table") then
                taken = {};
                for member, raw in pairs(held) do
                    if (luatype(member) == "string" and ValueOf(row, raw) ~= nil) then
                        taken[member] = raw;
                    end
                end
            end
        elseif (ValueOf(row, held) ~= nil) then
            taken = held;
        end
        if (taken ~= nil) then
            local at = copy;
            for i = 1, #row.path - 1 do
                at[row.path[i]] = at[row.path[i]] or {};
                at = at[row.path[i]];
            end
            at[row.path[#row.path]] = taken;
        end
    end
    return copy;
end
