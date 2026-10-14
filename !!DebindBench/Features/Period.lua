local _, Bench = ...;

--- The state driver manager's period: one put in place of the reader's stored period, and what the
--- manager runs on now.
---
--- **The override is a setting** (`Settings("stateDriverPeriod").override`), so it outlives a
--- `/reload`, and Debind asks for it from `StateDriverPeriod.Chosen`. It never touches the reader's
--- stored option, which the settings slider writes. A period reaches the manager through a rebuild
--- alone (`StateDriverPeriod.lua`'s header), so setting one queues a rebuild.
local KEY = "stateDriverPeriod";

Bench.Saves(KEY);

local function Override()
    return Bench.Settings(KEY).override;
end

Bench.OnAsk(KEY, Override);

local function SetOverride(value)
    Bench.Settings(KEY).override = value;
    Bench.debind.UpdateBindings(Bench.debind.Constants.REBUILD.OPTIONS);
    Bench.Refresh(KEY);
end

local function Show(value)
    return value == nil and "none" or tostring(value);
end

--- **The values that move without a report**: the manager's attribute is anyone's to write, and
--- `ZeroedByUs` changes inside a rebuild. Copied into the record each time the section is drawn,
--- so the record holds what was last seen and the section draws only the record.
local function Sample(record)
    local period = Bench.debind and Bench.debind.StateDriverPeriod;
    record.override = Override();
    record.stored = period and period.Stored();
    record.chosen = period and period.Chosen();
    record.zeroedByUs = period and period.ZeroedByUs();
    record.manager = SecureStateDriverManager:GetAttribute("updatetime");
    local last = Bench.Records("rebuild").last;
    record.rebuilt = last ~= nil;
    record.wanted = last and last.updatetime;
    record.at = time();
end

local function Text(record)
    local lines = {};
    if (record.override ~= nil) then
        lines[#lines + 1] = "|cffffd200Overriding: " .. Show(record.override) .. "|r";
    else
        lines[#lines + 1] = "Not overriding";
    end
    lines[#lines + 1] = format("Chosen: %s (stored %s)", Show(record.chosen), Show(record.stored));
    lines[#lines + 1] = "Wanted by the last rebuild: " .. (record.rebuilt and Show(record.wanted) or "no rebuild recorded");
    lines[#lines + 1] = "Manager updatetime: " .. Show(record.manager)
        .. (record.zeroedByUs and " (0 put there by Debind)" or "");
    lines[#lines + 1] = "Sampled: " .. Bench.Clock(record.at);
    return table.concat(lines, "\n");
end

local function DebindLoaded()
    if (not Bench.debind) then
        Bench.Print("Debind is not loaded");
        return false;
    end
    return true;
end

local function Choose(value)
    return function()
        if (DebindLoaded()) then
            SetOverride(value);
        end
    end
end

Bench.AddSection({
    key = KEY,
    title = "State driver period",
    text = Text,
    sample = Sample,
    every = 0.5,
    actions = {
        { label = "0", run = Choose(0) },
        { label = "0.05", run = Choose(0.05) },
        { label = "0.1", run = Choose(0.1) },
        { label = "0.2", run = Choose(0.2) },
        { label = "Off", run = Choose(nil) },
    },
});

-- No number in the help: it is written as the bench loads, before Debind's default can be read. The
-- usage line below prints the range from that default.
Bench.AddCommand("period", "override the state driver period, 0 up to the default, or off", function(rest)
    if (not DebindLoaded()) then
        return;
    end
    if (rest == "off") then
        SetOverride(nil);
        Bench.Print("No longer overriding the period");
        return;
    end
    local value = tonumber(rest);
    local default = Bench.debind.Constants.STATE_DRIVER_UPDATETIME_DEFAULT;
    -- `value ~= value` is NaN, which the client's `tonumber` is believed to make of "nan" (its
    -- `strtod` reads it) and no comparison refuses.
    if (not value or value ~= value or value < 0 or value > default) then
        Bench.Print(format("/debbench period <0 to %s> | off", tostring(default)));
        return;
    end
    SetOverride(value);
    Bench.Print("Overriding the period with " .. tostring(value) .. " from the next rebuild");
end);

--- **Said at every login while it stands.** An override left in place from an earlier session
--- changes how every key with a beat behaves, and nothing else on screen says so.
local loginFrame = CreateFrame("Frame");
loginFrame:RegisterEvent("PLAYER_LOGIN");
loginFrame:SetScript("OnEvent", function()
    if (Override() ~= nil) then
        Bench.Print("Overriding the state driver period with " .. tostring(Override()) .. " (/debbench period off)");
    end
end);
