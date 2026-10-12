local _, Bench = ...;

--- **What other addons do**: which events each one registers, and what each one writes to Blizzard's
--- state driver manager. This is why the bench's name starts with `!!`: it loads ahead of every
--- addon, so a hook put on here is in place before any of them runs. Blizzard's own interface code
--- runs before every addon, so what it registers before this loads is not seen.
---
--- **The hooks go on as this file loads, and stay**: the saved setting arrives only after this
--- addon's files have run, and a hook put on any later misses the addons that loaded meanwhile.
--- While watching is off, a hooked call costs one check. Watching starts or stops at once, and a
--- `/reload` is what it takes to see an addon's registrations from its load.
local EVENTS = "addonEvents";
local MANAGER = "stateDriverManager";

local watching = false;

--- Who a call came from, out of a `debugstack` taken inside the hook: the innermost addon folder
--- other than this one and Blizzard's, and **"X via Blizzard_Y" when Blizzard's code stands between**.
--- Blizzard's code calls for others -- `RegisterAttributeDriver` writes to the manager for whoever
--- called it -- but it also registers on its own account when an addon loads a Blizzard addon or
--- builds a frame from a Blizzard template; naming both keeps either from passing for the other.
---
--- **A path cut short stops the reading.** Lua 5.1 cuts a source name over 60 characters to "..."
--- and its tail; whether the client does is not measured. When the folder is gone, whose call it was
--- is unknown, and the addon further down did not make it.
---
--- The folder is matched with either slash and whatever wraps the path, since the form of a
--- `debugstack` line is not measured either.
function Bench.CallerAddon(stack)
    local blizzard;
    for line in stack:gmatch("[^\n]+") do
        local name = line:match("AddOns[/\\]([^/\\\"%]]+)[/\\]");
        if (name == nil) then
            if (line:match("^%[?%.%.%.") or line:match("^%[string \"@?%.%.%.")) then
                return blizzard and "? via " .. blizzard or "?";
            end
        elseif (name ~= "!!DebindBench") then
            if (not name:match("^Blizzard_")) then
                return blizzard and name .. " via " .. blizzard or name;
            end
            blizzard = blizzard or name;
        end
    end
    return blizzard or "?";
end

--- Deep enough to get past this file, the hook and a Blizzard helper to the addon behind them, and
--- no deeper: a stack is taken on every registration while watching.
local function Caller()
    return Bench.CallerAddon(debugstack(1, 12, 0));
end

local function Entry(byAddon, addon, key)
    local entries = byAddon[addon];
    if (not entries) then
        entries = {};
        byAddon[addon] = entries;
    end
    local entry = entries[key];
    if (not entry) then
        entry = {};
        entries[key] = entry;
    end
    return entry;
end

local function Count(entry, field)
    entry[field] = (entry[field] or 0) + 1;
end

local function OnEvents(frame, field, event, ...)
    if (not watching) then
        return;
    end
    local addon = Caller();
    local record = Bench.Records(EVENTS);
    record.addons = record.addons or {};
    local entry = Entry(record.addons, addon, event or "*");
    Count(entry, field);
    if (select("#", ...) > 0) then
        entry.units = entry.units or {};
        for i = 1, select("#", ...) do
            entry.units[tostring((select(i, ...)))] = true;
        end
    end
    if (frame == SecureStateDriverManager) then
        local manager = Bench.Records(MANAGER);
        manager.events = manager.events or {};
        Count(Entry(manager.events, addon, event or "*"), field);
    end
end

local function Value(value)
    if (type(value) == "table" and value.GetName) then
        return value:GetName() or "<unnamed frame>";
    end
    return tostring(value);
end

--- `setframe` and `setstate` are how `RegisterAttributeDriver` hands a driver to the manager, and
--- `updatetime` is the manager's period.
local function OnManagerAttribute(_, name, value)
    if (not watching) then
        return;
    end
    local record = Bench.Records(MANAGER);
    record.attributes = record.attributes or {};
    local entry = Entry(record.attributes, Caller(), tostring(name));
    Count(entry, "count");
    entry.last = Value(value);
end

--- **The method table of each widget type listed, once each.** A frame's methods live in the table
--- its type's metatable indexes, shared by every frame of that type, made before or after this.
--- Whether types share one table is not measured, so each is asked and the tables are told apart. A
--- type the client cannot make is passed over; a type not listed is not watched.
---
--- **`Browser`, `Checkout`, `MovieFrame` and `OffScreenFrame` are left out on purpose.** One is made
--- here in every development session, and making one of those may start more than a frame -- a web
--- view, the shop, video, off-screen rendering -- which is not measured and which `pcall` would not
--- catch. Nobody registers events on them.
local TYPES = {
    "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "Slider", "StatusBar", "Cooldown",
    "GameTooltip", "MessageFrame", "ScrollingMessageFrame", "SimpleHTML", "Model", "PlayerModel",
    "ColorSelect", "ModelScene", "DressUpModel", "CinematicModel", "TabardModel",
    "FogOfWarFrame", "UnitPositionFrame", "ArchaeologyDigSiteFrame", "QuestPOIFrame", "ScenarioPOIFrame",
};

local hooked = {};
for _, frameType in ipairs(TYPES) do
    local ok, frame = pcall(CreateFrame, frameType);
    local meta = ok and frame and getmetatable(frame);
    local methods = meta and meta.__index;
    if (type(methods) == "table" and not hooked[methods] and methods.RegisterEvent) then
        hooked[methods] = true;
        hooksecurefunc(methods, "RegisterEvent", function(self, event)
            OnEvents(self, "registered", event);
        end);
        if (methods.RegisterAllEvents) then
            hooksecurefunc(methods, "RegisterAllEvents", function(self)
                OnEvents(self, "registered", nil);
            end);
        end
        hooksecurefunc(methods, "RegisterUnitEvent", function(self, event, ...)
            OnEvents(self, "registered", event, ...);
        end);
        hooksecurefunc(methods, "UnregisterEvent", function(self, event)
            OnEvents(self, "unregistered", event);
        end);
        hooksecurefunc(methods, "UnregisterAllEvents", function(self)
            OnEvents(self, "unregistered", nil);
        end);
    end
end
hooksecurefunc(SecureStateDriverManager, "SetAttribute", OnManagerAttribute);

--- **Every start is empty**, at login or in the middle of a session. Counted across starts, every
--- addon's registrations at load would add up once per `/reload`, and a watch turned on later would
--- hand out an earlier session's counts as part of this one.
local function Start()
    for _, key in ipairs({ EVENTS, MANAGER }) do
        local record = wipe(Bench.Records(key));
        record.since = time();
    end
end

function Bench.Watch(on)
    on = on and true or false;
    Bench.Settings("watch").on = on or nil;
    if (on and not watching) then
        Start();
    end
    watching = on;
end

local loaded = CreateFrame("Frame");
loaded:RegisterEvent("ADDON_LOADED");
loaded:SetScript("OnEvent", function(self, _, addon)
    if (addon ~= "!!DebindBench") then
        return;
    end
    self:UnregisterEvent("ADDON_LOADED");
    Bench.Watch(Bench.Settings("watch").on == true);
end);

--- **The cost is said where it is switched on.** Watching takes a stack on every registration in the
--- client, and nameplates and unit frames register on every unit change: a measurement taken
--- meanwhile is a measurement of this too.
local function Status(record)
    if (not watching) then
        return "보지 않는 중. /debbench watch on 뒤 /reload 해야 로드 때부터 잡힌다";
    end
    return "보는 중" .. (record.since and ", " .. Bench.Clock(record.since) .. "부터" or "")
        .. ". 등록마다 스택을 뜨므로 시간을 잴 때는 끈다";
end

local function Sorted(set)
    local keys = {};
    for key in pairs(set or {}) do
        keys[#keys + 1] = key;
    end
    table.sort(keys);
    return keys;
end

--- "*" is every event at once (`RegisterAllEvents`, `UnregisterAllEvents`), not one more event.
local function EventsText(record)
    local lines = { Status(record) };
    for _, addon in ipairs(Sorted(record.addons)) do
        local events = record.addons[addon];
        local line = format("%s: 이벤트 %d개", addon, #Sorted(events) - (events["*"] and 1 or 0));
        local all = events["*"];
        if (all and all.registered) then
            line = line .. format(", 전부 등록 %d번", all.registered);
        end
        if (all and all.unregistered) then
            line = line .. format(", 전부 해제 %d번", all.unregistered);
        end
        lines[#lines + 1] = line;
    end
    return table.concat(lines, "\n");
end

local function ManagerText(record)
    local lines = { Status(record) };
    for _, addon in ipairs(Sorted(record.attributes)) do
        for _, name in ipairs(Sorted(record.attributes[addon])) do
            local entry = record.attributes[addon][name];
            lines[#lines + 1] = format("%s: %s %d번, 마지막 %s", addon, name, entry.count, entry.last);
        end
    end
    for _, addon in ipairs(Sorted(record.events)) do
        local events = {};
        for _, event in ipairs(Sorted(record.events[addon])) do
            local entry = record.events[addon][event];
            events[#events + 1] = format("%s +%d -%d", event, entry.registered or 0, entry.unregistered or 0);
        end
        lines[#lines + 1] = addon .. "의 이벤트: " .. table.concat(events, ", ");
    end
    return table.concat(lines, "\n");
end

local function Toggle(on)
    return function()
        Bench.Watch(on);
        Bench.Refresh(EVENTS);
        Bench.Refresh(MANAGER);
    end
end

Bench.AddSection({
    key = EVENTS,
    title = "다른 애드온의 이벤트",
    text = EventsText,
    actions = { { label = "켜기", run = Toggle(true) }, { label = "끄기", run = Toggle(false) } },
});

Bench.AddSection({
    key = MANAGER,
    title = "State driver 매니저에 닿은 것",
    text = ManagerText,
});

Bench.AddCommand("watch", "다른 애드온이 등록하는 이벤트와 매니저에 쓰는 것을 본다. on | off", function(rest)
    if (rest ~= "on" and rest ~= "off") then
        Bench.Print("/debbench watch on | off");
        return;
    end
    Toggle(rest == "on")();
    Bench.Print(rest == "on" and "보기 시작한다. 로드 때부터 보려면 /reload. 시간을 잴 때는 끈다" or "보지 않는다");
end);
