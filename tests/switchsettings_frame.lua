-- The Settings frame of the Switches panel (`DebindUI/Frames/Switches.xml`) as the specs stand it up: the
-- mixin on a frame shell, with the children the XML gives it. A child answers only what the client's answers
-- and a call outside that is a missing method, so what the frame code asks of a dropdown or a box is
-- what these have.
--
-- The edit box is the client's in the one thing the settings frame depends on: ClearFocus runs the
-- OnEditFocusLost script before it returns, and a box loses the focus only when told to (or hidden). A
-- reader typing is `Type`, which needs the focus.

return function(shim)
    local M = {};

    local function Texted(kind)
        local frame = shim.frames.newFrame(kind);
        function frame:SetText(text) self.text = text; end
        function frame:GetText() return self.text; end
        function frame:SetTextColor(r, g, b) self.color = { r, g, b }; end
        function frame:SetEnabled(enabled) self.enabled = enabled; end
        return frame;
    end
    M.Texted = Texted;

    function M.NewEditBox()
        local box = shim.frames.newFrame("EditBox");
        box.text, box.enabled = "", true;
        function box:SetText(text)
            assert(type(text) == "string", "SetText wants a string, got " .. type(text));
            -- The client cuts a text put in at the box's limit, `||` counted as one letter while the invisible
            -- letters are not counted.
            local letters, at = 0, 1;
            while (self.maxLetters and at <= #text) do
                if (letters == self.maxLetters) then
                    text = text:sub(1, at - 1);
                    break;
                end
                at = at + ((self.countInvisibleLetters == false and text:sub(at, at + 1) == "||") and 2 or 1);
                letters = letters + 1;
            end
            self.text = text;
        end
        function box:GetText() return self.text; end
        function box:HasFocus() return self.focused == true; end
        function box:SetFocus()
            if (not self.focused) then
                self.focused = true;
            end
        end
        function box:ClearFocus()
            if (self.focused) then
                self.focused = false;
                local lost = self:GetScript("OnEditFocusLost");
                if (lost) then
                    lost(self);
                end
            end
        end
        function box:SetMaxLetters(letters) self.maxLetters = letters; end
        function box:SetCountInvisibleLetters(count) self.countInvisibleLetters = count; end
        function box:SetEnabled(enabled) self.enabled = enabled; end
        function box:IsEnabled() return self.enabled; end
        function box:SetTextColor(r, g, b) self.color = { r, g, b }; end
        --- The reader typing into the box they have the focus in.
        function box:Type(text)
            assert(self.focused and self.enabled, "typing into a box without the focus");
            self.text = text;
        end
        --- Enter or ESC pressed in the box: the script, if there is one.
        function box:Press(key)
            local handler = self:GetScript(key == "ENTER" and "OnEnterPressed" or "OnEscapePressed");
            if (handler) then
                handler(self);
            end
        end
        return box;
    end

    function M.NewDropdown()
        local dropdown = shim.frames.newFrame("DropdownButton");
        dropdown.enabled = true;
        function dropdown:SetupMenu(generator) self.generator = generator; end
        function dropdown:GenerateMenu() self.generated = (self.generated or 0) + 1; end
        function dropdown:SetSelectionText(callback) self.selectionText = callback; end
        function dropdown:SetEnabled(enabled) self.enabled = enabled; end
        function dropdown:SetMotionScriptsWhileDisabled(value) self.motionWhileDisabled = value; end
        --- The reader opening it.
        function dropdown:Open()
            return MenuUtil.CreateContextMenu(self, self.generator);
        end
        --- What the closed button says: the callback's text, or without one the checked radio's own text.
        function dropdown:ClosedText()
            if (self.selectionText) then
                return self.selectionText({});
            end
            local menu = self:Open();
            for _, row in ipairs(menu:Rows()) do
                if (menu:IsTicked(row)) then
                    return menu:TextOf(row);
                end
            end
            return nil;
        end
        return dropdown;
    end

    --- An (i) (DebindUIHelpLinkTemplate) that keeps what it was given: `page`, and `press`, which the template's
    --- OnClick calls with the page.
    function M.NewHelpLink()
        local link = shim.frames.newFrame("Button");
        function link:SetPage(page, press) self.page, self.press = page, press; end
        return link;
    end

    --- The frame with all its children, `Init` not yet run.
    function M.NewSettings()
        local settings = Mixin(shim.frames.newFrame("Frame"), DebindUISwitchSettingsMixin);
        for _, key in ipairs({ "NameLabel", "NameText", "LayerLabel", "ModeLabel", "StartLabel", "ExprLabel" }) do
            settings[key] = Texted("FontString");
        end
        settings.RenameButton, settings.DeleteButton = Texted("Button"), Texted("Button");
        settings.LayerDropdown, settings.ModeDropdown, settings.StartDropdown = M.NewDropdown(), M.NewDropdown(), M.NewDropdown();
        settings.ExprBox = M.NewEditBox();
        settings.HelpLink = M.NewHelpLink();
        return settings;
    end

    return M;
end
