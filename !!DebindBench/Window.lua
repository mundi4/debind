local _, Bench = ...;

--- **One window, one section per feature.** A feature registers its section with `AddSection` and
--- the window never names a feature; `RemoveSection(key)` takes one out again. A section is
---
---   key       the feature's record (`Bench.Records(key)`). The section draws from that table and
---             nothing else, which is what a session reads from the saved variables after a
---             `/reload`; the copy button hands out the same table
---   title     the section's heading
---   text      `text(record)` returns what to show, for a section that is only words
---   draw      `draw(body, record)` for a section that builds its own widgets on `body`. Returns
---             the height it used. A section gives `text` or `draw`, not both
---   actions   optional `{ { label = , run = }, ... }`, a button each in the heading
---
--- **Nothing is built or drawn while the window is closed.** The frames are made the first time
--- it opens, and `Refresh` from a feature costs a lookup until then.
local sections = {};

local WIDTH = 560;
local HEIGHT = 520;
local PAD = 12;
local SECTION_GAP = 14;
local HEADING_HEIGHT = 24;
local BODY_WIDTH = WIDTH - 2 * PAD - 30;

local window;

function Bench.AddSection(section)
    sections[#sections + 1] = section;
end

function Bench.Section(key)
    for i = 1, #sections do
        if (sections[i].key == key) then
            return sections[i];
        end
    end
end

--- The helper behind a `text` section, and there for a `draw` section with words in it too.
function Bench.DrawText(body, text)
    local fontString = body.benchText;
    if (not fontString) then
        fontString = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight");
        fontString:SetPoint("TOPLEFT");
        fontString:SetWidth(BODY_WIDTH);
        fontString:SetJustifyH("LEFT");
        fontString:SetJustifyV("TOP");
        body.benchText = fontString;
    end
    fontString:SetText(text);
    return fontString:GetStringHeight();
end

local function BuildHeading(holder, section)
    local title = holder:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge");
    title:SetPoint("TOPLEFT", 0, -4);
    title:SetText(section.title);

    local right = -2;
    local buttons = { { label = "복사", run = function()
        Bench.ShowCopyBox(section.title, Bench.Serialize(Bench.Records(section.key)));
    end } };
    for i = 1, #(section.actions or {}) do
        buttons[#buttons + 1] = section.actions[i];
    end
    for i = #buttons, 1, -1 do
        local action = buttons[i];
        local button = CreateFrame("Button", nil, holder, "UIPanelButtonTemplate");
        button:SetText(action.label);
        button:SetSize(button:GetFontString():GetStringWidth() + 24, 22);
        button:SetPoint("TOPRIGHT", right, 0);
        button:SetScript("OnClick", function()
            action.run();
        end);
        right = right - button:GetWidth() - 4;
    end
end

local function Layout()
    local y = 0;
    for i = 1, #sections do
        -- None where the section raised before its frames were made.
        local holder = window.holders[sections[i].key];
        if (holder) then
            holder:ClearAllPoints();
            holder:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, -y);
            holder:SetHeight(HEADING_HEIGHT + holder.bodyHeight);
            y = y + HEADING_HEIGHT + holder.bodyHeight + SECTION_GAP;
        end
    end
    window.content:SetHeight(math.max(y, 1));
end

--- Takes a section out of the window. Its frames are hidden rather than freed, since the client
--- never frees a frame.
function Bench.RemoveSection(key)
    for i = #sections, 1, -1 do
        if (sections[i].key == key) then
            tremove(sections, i);
        end
    end
    local holder = window and window.holders[key];
    if (holder) then
        holder:Hide();
        window.holders[key] = nil;
        Layout();
    end
end

local function DrawSection(section)
    local holder = window.holders[section.key];
    if (not holder) then
        holder = CreateFrame("Frame", nil, window.content);
        holder:SetWidth(BODY_WIDTH);
        BuildHeading(holder, section);
        holder.body = CreateFrame("Frame", nil, holder);
        holder.body:SetPoint("TOPLEFT", 0, -HEADING_HEIGHT);
        holder.body:SetSize(BODY_WIDTH, 1);
        window.holders[section.key] = holder;
    end
    -- An earlier error is written here, and a `draw` section never writes this string itself, so
    -- left alone it would stay over the widgets once the section draws again.
    if (holder.body.benchText) then
        holder.body.benchText:SetText("");
    end
    local record = Bench.Records(section.key);
    local height;
    if (section.draw) then
        height = section.draw(holder.body, record);
    else
        height = Bench.DrawText(holder.body, section.text(record));
    end
    holder.bodyHeight = height or 0;
    holder.body:SetHeight(math.max(holder.bodyHeight, 1));
end

--- A section that raises is shown as its error, so one broken feature leaves the rest of the
--- window standing.
local function DrawSectionSafely(section)
    local ok, err = pcall(DrawSection, section);
    if (not ok) then
        geterrorhandler()(err);
        local holder = window.holders[section.key];
        if (holder) then
            holder.bodyHeight = Bench.DrawText(holder.body, "|cffff4040" .. tostring(err) .. "|r");
            holder.body:SetHeight(math.max(holder.bodyHeight, 1));
        end
    end
end

local function DrawAll()
    for i = 1, #sections do
        DrawSectionSafely(sections[i]);
    end
    Layout();
end

local function Build()
    window = CreateFrame("Frame", "DebindBenchFrame", UIParent, "BasicFrameTemplateWithInset");
    window:SetSize(WIDTH, HEIGHT);
    window:SetPoint("CENTER");
    window:SetFrameStrata("HIGH");
    window:SetToplevel(true);
    window:SetClampedToScreen(true);
    window:SetMovable(true);
    window:EnableMouse(true);
    window:RegisterForDrag("LeftButton");
    window:SetScript("OnDragStart", window.StartMoving);
    window:SetScript("OnDragStop", window.StopMovingOrSizing);
    window.TitleText:SetText("Debind Bench");
    window:Hide();
    tinsert(UISpecialFrames, "DebindBenchFrame");

    local scroll = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate");
    scroll:SetPoint("TOPLEFT", PAD, -32);
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, PAD);
    window.content = CreateFrame("Frame", nil, scroll);
    window.content:SetSize(BODY_WIDTH, 1);
    scroll:SetScrollChild(window.content);

    window.holders = {};
    window:SetScript("OnShow", DrawAll);
end

function Bench.ToggleWindow()
    if (not window) then
        Build();
    end
    window:SetShown(not window:IsShown());
end

function Bench.IsWindowShown()
    return window ~= nil and window:IsShown();
end

--- What a feature calls after it writes its record. Nothing happens while the window is closed;
--- opening it draws every section afresh.
function Bench.Refresh(key)
    if (not Bench.IsWindowShown()) then
        return;
    end
    local section = Bench.Section(key);
    if (section) then
        DrawSectionSafely(section);
        Layout();
    end
end
