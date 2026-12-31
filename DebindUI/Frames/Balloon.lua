-- A balloon that hangs under a control and points up at it. Whoever holds one gives it its words once (Init)
-- and shows and hides it from the model: it keeps no state, and whether it is ever closed for good is its
-- holder's.
--
-- **A copy of the client's HelpTip, and the reason is taint**, as with HelpPlate. The client keeps one
-- HelpTip.framePool for the whole game and HelpTip:Show takes a frame out of it, so calling it from here would
-- leave our taint on a table the action bar reads on its way to a tip of its own (ActionButton.lua,
-- UpdateSpellAlert), and anything that path reaches after that read carries it. `hideHelptips` is not read
-- either: it answers for the client's own tutorials.
DebindUIBalloonMixin = {};

-- HelpTip's numbers: what the box adds to its text above and below, and for the button. The text stands 1 above
-- the middle of the room it has, which the button takes from the bottom.
local VERTICAL_PADDING, BUTTON_HEIGHT = 31, 30;
local TEXT_X, TEXT_Y = 15, 1;

function DebindUIBalloonMixin:OnLoad()
	local arrow, glow = self.Arrow.Arrow, self.Arrow.Glow;
	arrow:ClearAllPoints();
	arrow:SetPoint("CENTER");
	glow:ClearAllPoints();
	glow:SetPoint("CENTER", arrow, "CENTER", 0, 4);
	SetClampedTextureRotation(arrow, 180);
	SetClampedTextureRotation(glow, 180);
end

-- `buttonText` is what the button under the text says. With none there is no button: a balloon that tells how
-- things stand is not the reader's to close.
function DebindUIBalloonMixin:Init(text, buttonText)
	self.Text:SetText(text);
	self.buttonHeight = buttonText ~= nil and BUTTON_HEIGHT or 0;
	self.OkayButton:SetShown(buttonText ~= nil);
	if (buttonText ~= nil) then
		self.OkayButton:SetText(buttonText);
	end
	self.Text:ClearAllPoints();
	self.Text:SetPoint("LEFT", TEXT_X, TEXT_Y + self.buttonHeight / 2);
end

-- Measured when it comes on screen, and not at load, when the text has no height yet.
function DebindUIBalloonMixin:OnShow()
	-- One line in the middle and more to the left, as HelpTip has it.
	self.Text:SetJustifyH(self.Text:GetNumLines() == 1 and "CENTER" or "LEFT");
	self:SetHeight(VERTICAL_PADDING + self.buttonHeight + self.Text:GetHeight());
end
