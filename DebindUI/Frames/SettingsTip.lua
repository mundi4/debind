local _, DebindUI = ...;

-- The balloon that points at the gear. Nothing else on screen says the way to the settings screen is there: it
-- is the client's small icon in the title bar, the seat that says "minor options", and the help plate cannot
-- point at it, since its canvas leaves the title bar out (Frames/HelpPlate.lua). Whether it stands is the
-- model's (`state.window.settingsTip`).
--
-- **A copy of the client's HelpTip, and the reason is taint**, as with HelpPlate. The client keeps one
-- HelpTip.framePool for the whole game and HelpTip:Show takes a frame out of it, so calling it from here would
-- leave our taint on a table the action bar reads on its way to a tip of its own (ActionButton.lua,
-- UpdateSpellAlert), and anything that path reaches after that read carries it. `hideHelptips` is not read
-- either: it answers for the client's own tutorials.
DebindUISettingsTipMixin = {};

-- HelpTip's numbers: what the box adds to its text above and below, and for the button.
local VERTICAL_PADDING, BUTTON_HEIGHT = 31, 30;

function DebindUISettingsTipMixin:OnLoad()
	local arrow, glow = self.Arrow.Arrow, self.Arrow.Glow;
	arrow:ClearAllPoints();
	arrow:SetPoint("CENTER");
	glow:ClearAllPoints();
	glow:SetPoint("CENTER", arrow, "CENTER", 0, 4);
	SetClampedTextureRotation(arrow, 180);
	SetClampedTextureRotation(glow, 180);
	self.OkayButton:SetText(HELP_TIP_BUTTON_GOT_IT);
	self.Text:SetText(DebindUI.Core.L["SETTINGS_TIP"]);
end

-- Measured when it comes on screen, and not at load, when the text has no height yet.
function DebindUISettingsTipMixin:OnShow()
	-- One line in the middle and more to the left, as HelpTip has it.
	self.Text:SetJustifyH(self.Text:GetNumLines() == 1 and "CENTER" or "LEFT");
	self:SetHeight(VERTICAL_PADDING + BUTTON_HEIGHT + self.Text:GetHeight());
end
