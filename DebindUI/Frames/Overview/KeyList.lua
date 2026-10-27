local _, DebindUI = ...;

DebindUIKeyHeaderMixin = {};

-- Nothing folds yet, and the title reaches over the fold button's place, which it otherwise stops short of.
function DebindUIKeyHeaderMixin:OnLoad()
	DebindUI.DimListHeader(self, HIGHLIGHT_FONT_COLOR);
	self.CollapseButton:Hide();
	self.ButtonText:SetPoint("RIGHT", -8, 1);
end

-- onPress is handed over by the binder (ListBinder.lua's InitRow).
function DebindUIKeyHeaderMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

-- tooltipAnchor is the list's, from its template's KeyValues.
function DebindUIKeyHeaderMixin:ShowTooltip()
	DebindUI.ActionTooltip.ShowHeader(self, self.tooltipAnchor, self.row);
end

function DebindUIKeyHeaderMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIKeyHeaderMixin:OnLeave()
	DebindUI.ActionTooltip.HideIfOwned(self);
end

-- The cursor is on the heading or on its mark: the mark takes the mouse to carry its own tooltip, and what
-- the reader points at is still the heading.
function DebindUIKeyHeaderMixin:HasCursor()
	return self:IsMouseMotionFocus() or self.IssueMark:IsMouseMotionFocus();
end

-- An arrival's heading is blue: the group waits on the reader to take it or turn it away. A group whose
-- key the last rebuild left to the game, and the keyless pile, are grey. The tooltip is written again
-- for every heading applied while it is under the cursor, as a row's is (DebindUIActionRowMixin:Apply).
function DebindUIKeyHeaderMixin:Apply(row)
	self.row = row;
	local grey = row.leftToGame or row.pile;
	if (row.label ~= self.label or row.arrival ~= self.arrival or grey ~= self.grey) then
		self.label, self.arrival, self.grey = row.label, row.arrival, grey;
		local color = row.arrival and DebindUI.ActionText.IMPORTED_FONT_COLOR or grey and INACTIVE_COLOR or nil;
		self:SetHeaderText(color and color:WrapTextInColorCode(row.label) or row.label);
	end
	-- Ahead of the mark, as a row's is: a mark hidden under the cursor gives the heading's tooltip back
	-- itself (DropTooltip), and the heading would write it a second time after it.
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
	self.IssueMark:Apply(row.issue, row);
end

-- A key list row: the action row (DebindUIActionRowMixin, mixed in ahead of this) and the new dot and the
-- word at its right end.
DebindUIKeyRowMixin = {};

-- The most room the word may take, so a long one does not push the name out of the row. The name is what
-- is read first in this list.
local REASON_WIDTH_LIMIT = 170;

-- The word is as wide as its text, and the name's right edge hangs on its left edge (KeyList.xml), so
-- room the word does not use goes to the name. The width is set free before it is measured: left at
-- the last text's width, the measure would come back cut to it, and a row out of the pool would keep the
-- width of the row it had before.
function DebindUIKeyRowMixin:Apply(row)
	DebindUIActionRowMixin.Apply(self, row);
	self:ApplyNewDot(row);
	local text = "";
	if (row.reasonText) then
		local color = row.reasonIsProblem and DebindUI.ActionText.IssueColor(true) or INACTIVE_COLOR;
		text = color:WrapTextInColorCode(row.reasonText);
	end
	if (text ~= self.reasonText) then
		self.reasonText = text;
		local reason = self.ReasonText;
		reason:SetText(text);
		reason:SetWidth(0);
		if (reason:GetWidth() > REASON_WIDTH_LIMIT) then
			reason:SetWidth(REASON_WIDTH_LIMIT);
		end
	end
end
