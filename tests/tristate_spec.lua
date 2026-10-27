-- The box that ticks all, some or none (`DebindUI/Frames/StorageDetail.lua`): built of the client's own atlases,
-- the dash of the middle state being one the camelot client does not have under the retail name. Once per client.

return function(DebindPrivate, _, ctx)
    local DebindUI = ctx.LoadDebindUI(DebindPrivate);
    local shim = require("wow_shim");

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

    --- A check button as far as the box reaches it: its two textures and what it was told.
    local function CheckBox()
        local newFrame = shim.frames.newFrame;
        local box = newFrame("CheckButton");
        box.normalTexture, box.markTexture = newFrame("Texture"), newFrame("Texture");
        function box.markTexture:SetAtlas(atlas) self.atlas = atlas; end
        function box.markTexture:SetSize(width, height) self.width, self.height = width, height; end
        function box:GetNormalTexture() return self.normalTexture; end
        function box:GetCheckedTexture() return self.markTexture; end
        function box:SetChecked(checked) self.checked = checked; end
        function box:GetWidth() return 24; end
        return box;
    end

    test("the mark of some is a dash in the atlas the client has, and of all a tick", function()
        local box = CheckBox();
        DebindUI.TriStateCheck.NormalizeCheckMark(box);
        check(box.markTexture.atlas == "checkmark-minimal" and box.markTexture.width == 24, "the tick");
        DebindUI.TriStateCheck.SetTriState(box, "some");
        local camelot = shim.world.client == "camelot";
        local expected = camelot and "common-button-list-minus" or "common-icon-minus";
        check(box.checked == true and box.markTexture.atlas == expected, "the dash is " .. tostring(box.markTexture.atlas));
        check(box.markTexture.width == 24 * 0.55, "the dash's width " .. tostring(box.markTexture.width));
        -- The retail dash is square; camelot's is a bar of its own proportions.
        check((box.markTexture.height == box.markTexture.width) == (not camelot), "the dash's height " .. tostring(box.markTexture.height));
        DebindUI.TriStateCheck.SetTriState(box, "all");
        check(box.checked == true and box.markTexture.atlas == "checkmark-minimal" and box.markTexture.width == 24, "all");
        DebindUI.TriStateCheck.SetTriState(box, "none");
        check(box.checked == false, "none");
    end);

    return T;
end
