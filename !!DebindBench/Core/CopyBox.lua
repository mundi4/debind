local _, Bench = ...;

--- A record as Lua table source that reads back to the same table. Keys are sorted, so the same
--- record always reads the same and two pasted copies can be compared line by line.
local function SortKeys(a, b)
    local ta, tb = type(a), type(b);
    if (ta ~= tb) then
        -- Numbers first, then strings, then anything else, which a record should never hold.
        return (ta == "number") or (ta == "string" and tb ~= "number");
    end
    if (ta == "number" or ta == "string") then
        return a < b;
    end
    return tostring(a) < tostring(b);
end

local function Literal(value)
    if (type(value) == "string") then
        return format("%q", value);
    end
    if (type(value) == "number") then
        -- `tostring` keeps 14 digits, which loses most time differences. 17 always reads back,
        -- and is used only where 14 does not, so 0.1 still reads 0.1.
        local text = tostring(value);
        if (tonumber(text) ~= value) then
            text = format("%.17g", value);
        end
        return text;
    end
    if (type(value) == "boolean" or value == nil) then
        return tostring(value);
    end
    return format("%q", "<" .. type(value) .. ">");
end

local RESERVED = {};
for word in ("and break do else elseif end false for function if in local nil not or repeat return then true until while")
        :gmatch("%a+") do
    RESERVED[word] = true;
end

local function KeyText(key)
    if (type(key) == "string" and key:match("^[%a_][%w_]*$") and not RESERVED[key]) then
        return key;
    end
    return "[" .. Literal(key) .. "]";
end

local function Write(out, value, indent, open)
    if (type(value) ~= "table") then
        out[#out + 1] = Literal(value);
        return;
    end
    if (open[value]) then
        out[#out + 1] = Literal("<cycle>");
        return;
    end
    local keys = {};
    for key in pairs(value) do
        keys[#keys + 1] = key;
    end
    if (#keys == 0) then
        out[#out + 1] = "{}";
        return;
    end
    table.sort(keys, SortKeys);
    open[value] = true;
    local inner = indent .. "    ";
    out[#out + 1] = "{\n";
    for i = 1, #keys do
        out[#out + 1] = inner .. KeyText(keys[i]) .. " = ";
        Write(out, value[keys[i]], inner, open);
        out[#out + 1] = ",\n";
    end
    out[#out + 1] = indent .. "}";
    open[value] = nil;
end

function Bench.Serialize(value)
    local out = {};
    Write(out, value, "", {});
    return table.concat(out);
end

local box;

local function Build()
    box = CreateFrame("Frame", "DebindBenchCopyFrame", UIParent, "BasicFrameTemplateWithInset");
    box:SetSize(520, 420);
    box:SetPoint("CENTER", 40, -40);
    box:SetFrameStrata("DIALOG");
    box:SetToplevel(true);
    box:SetClampedToScreen(true);
    box:SetMovable(true);
    box:EnableMouse(true);
    box:RegisterForDrag("LeftButton");
    box:SetScript("OnDragStart", box.StartMoving);
    box:SetScript("OnDragStop", box.StopMovingOrSizing);
    box:Hide();
    tinsert(UISpecialFrames, "DebindBenchCopyFrame");

    local scroll = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate");
    scroll:SetPoint("TOPLEFT", 12, -32);
    scroll:SetPoint("BOTTOMRIGHT", -34, 12);

    local edit = CreateFrame("EditBox", nil, scroll);
    edit:SetMultiLine(true);
    edit:SetAutoFocus(false);
    edit:SetFontObject(ChatFontNormal);
    edit:SetWidth(470);
    edit:SetScript("OnEscapePressed", function()
        box:Hide();
    end);
    scroll:SetScrollChild(edit);
    box.edit = edit;
    -- The box opens focused, so it gives the focus back however it closes: Escape, the close
    -- button, or the client closing special frames.
    box:SetScript("OnHide", function()
        edit:ClearFocus();
    end);
end

--- Shown selected, so Ctrl+C is all it takes.
function Bench.ShowCopyBox(title, text)
    if (not box) then
        Build();
    end
    box.TitleText:SetText(title);
    box.edit:SetText(text);
    box:Show();
    box.edit:SetFocus();
    box.edit:HighlightText();
end
