-- The frame shell itself (`wow_frames.lua`), where what it answers has to be what the client answers:
-- every spec that builds a frame reads the client through it, so a shell that answers differently
-- turns each of them into a measurement of the shell.
return function()
    local frames = require("wow_frames");

    local T = { passed = 0, failures = {} };

    local function test(name, fn)
        local ok, err = pcall(fn);
        if (ok) then
            T.passed = T.passed + 1;
        else
            T.failures[#T.failures + 1] = name .. ": " .. tostring(err);
        end
    end

    local function check(cond, msg)
        if (not cond) then
            error(msg or "check failed", 2);
        end
    end

    -- The client takes a widget type in any case (`CreateFrame("FRAME")`), and a region is never one
    -- of its parent's children, however its type was spelled.
    test("a region is never among its parent's children, in any spelling of its type", function()
        local parent = frames.newFrame("Frame");
        frames.newFrame("FONTSTRING", nil, parent);
        frames.newFrame("texture", nil, parent);
        local button = frames.newFrame("BUTTON", nil, parent);
        local children = { parent:GetChildren() };
        check(#children == 1 and children[1] == button, "children: " .. #children);
        check(button:GetObjectType() == "Button", "the type reads " .. tostring(button:GetObjectType()));
    end);

    -- A hook goes after what is there, not in its place: a unit button keeps `SecureUnitButton_OnClick`
    -- under somebody's hook, and that handler is how the registry tells it apart.
    test("a hook runs after the handler already there, with the same arguments", function()
        local frame = frames.newFrame("Frame");
        local ran = {};
        frame:SetScript("OnShow", function(_, arg) ran[#ran + 1] = "set " .. tostring(arg); end);
        frame:HookScript("OnShow", function(_, arg) ran[#ran + 1] = "hook " .. tostring(arg); end);
        frame:GetScript("OnShow")(frame, 7);
        check(table.concat(ran, ", ") == "set 7, hook 7", "ran: " .. table.concat(ran, ", "));

        local alone = frames.newFrame("Frame");
        local hooked = function() end;
        alone:HookScript("OnShow", hooked);
        check(alone:GetScript("OnShow") == hooked, "a hook with nothing under it is not the handler");
    end);

    test("a region a frame creates answers that frame as its parent, and is not among its children", function()
        local frame = frames.newFrame("Frame");
        local texture, text = frame:CreateTexture(), frame:CreateFontString();
        check(texture:GetParent() == frame and text:GetParent() == frame, "a region has no parent");
        check(select("#", frame:GetChildren()) == 0, "a region is among the children");
    end);

    return T;
end
