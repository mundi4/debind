-- The balloon two places hold (`DebindUI/Frames/Balloon.lua`): what its words and its button do to its box, and
-- the macro window's use of it (`Frames/EditMacro.lua`). The widgets are stand-ins that keep what they were
-- told. Whether the macro window's stands is `editmacro_spec`'s, the gear's `settings_spec`'s, and that the
-- gear's is handed its words is `listbinder_spec`'s.

return function(DebindPrivate, _, ctx)
    ctx.LoadDebindUI(DebindPrivate);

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

    --- A widget any method of which may be called (a capitalised name, as the client's are): `calls` holds the
    --- last arguments of each and `counts` how often it was called.
    local function Stub(fields)
        local stub = { calls = {}, counts = {} };
        for key, value in pairs(fields or {}) do
            stub[key] = value;
        end
        return setmetatable(stub, { __index = function(self, name)
            if (not name:find("^%u")) then
                return nil;
            end
            local fn = function(_, ...)
                self.calls[name] = { ... };
                self.counts[name] = (self.counts[name] or 0) + 1;
            end;
            rawset(self, name, fn);
            return fn;
        end });
    end

    local function Balloon(lines, textHeight)
        return Mixin(Stub({
            Text = Stub({ GetNumLines = function() return lines; end, GetHeight = function() return textHeight; end }),
            OkayButton = Stub(),
        }), DebindUIBalloonMixin);
    end

    -- 61 and 16 are what the balloon at the gear stood on when it was the only one.
    test("with a button it says the button's words and leaves the button its room, as the one at the gear always has", function()
        local balloon = Balloon(2, 24);
        balloon:Init("Words", "Got It");
        balloon:OnShow();
        check(balloon.Text.calls.SetText[1] == "Words" and balloon.OkayButton.calls.SetText[1] == "Got It", "the words");
        check(balloon.OkayButton.calls.SetShown[1] == true, "the button is not shown");
        local point, x, y = unpack(balloon.Text.calls.SetPoint);
        check(point == "LEFT" and x == 15 and y == 16, "the text stands at " .. tostring(x) .. ", " .. tostring(y));
        check(balloon.calls.SetHeight[1] == 61 + 24, "the box is " .. tostring(balloon.calls.SetHeight[1]) .. " tall");
        check(balloon.Text.calls.SetJustifyH[1] == "LEFT", "two lines are not to the left");
    end);

    test("with no button there is none to press and no room left for one", function()
        local balloon = Balloon(1, 12);
        balloon:Init("Words");
        balloon:OnShow();
        check(balloon.OkayButton.calls.SetShown[1] == false, "the button is shown");
        check(balloon.Text.calls.SetPoint[3] == 1, "the text stands at " .. tostring(balloon.Text.calls.SetPoint[3]));
        check(balloon.calls.SetHeight[1] == 31 + 12, "the box is " .. tostring(balloon.calls.SetHeight[1]) .. " tall");
        check(balloon.Text.calls.SetJustifyH[1] == "CENTER", "one line is not in the middle");
    end);

    test("the macro window shows it with the view and writes nothing to the box being typed in", function()
        local editBox = Stub({ HasFocus = function() return true; end, GetText = function() return "/cast AB"; end });
        local tip = Stub();
        local frame = Mixin({ BodyView = {
            Name = Stub(), Icon = Stub(), Count = Stub(), Editor = { EditBox = editBox }, SaveButton = { Tip = tip },
        } }, DebindUIEditMacroMixin);
        frame:DrawBody({ body = "/cast A", unsaved = true });
        check(tip.calls.SetShown and tip.calls.SetShown[1] == true, "not shown over a change");
        frame:DrawBody({ body = "/cast A", unsaved = false });
        check(tip.calls.SetShown[1] == false, "shown over none");
        check(editBox.counts.SetText == nil and editBox.counts.SetFocus == nil and editBox.counts.ClearFocus == nil,
            "the box being typed in was written to");
    end);

    return T;
end
