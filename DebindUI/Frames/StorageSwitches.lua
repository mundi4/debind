local _, DebindUI = ...;

local HideTooltipOf = DebindUI.HideTooltipOf;

---------------------------------------------------------------------------
-- The Switches tab of the Storage panel's right column (Model/StorageSwitches.lua)
---------------------------------------------------------------------------

-- A switch: its name over its rows, folded by a press on the bar.
DebindUIStorageSwitchHeaderMixin = {};

function DebindUIStorageSwitchHeaderMixin:OnLoad()
	DebindUI.DimListHeader(self, HIGHLIGHT_FONT_COLOR);
end

function DebindUIStorageSwitchHeaderMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

-- Only a switch this profile lacks has a tooltip: of one it has, there is nothing to say past the name on the bar.
function DebindUIStorageSwitchHeaderMixin:ShowTooltip()
	if (not self.isNew) then
		HideTooltipOf(self);
		return;
	end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, self.label);
	GameTooltip_AddNormalLine(GameTooltip, DebindUI.Core.L["STORAGE_SWITCH_NEW"], true);
	GameTooltip:Show();
end

function DebindUIStorageSwitchHeaderMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIStorageSwitchHeaderMixin:OnLeave()
	HideTooltipOf(self);
end

-- Compared with what this frame was last given, so a header applied again with the same values writes nothing. A
-- switch made under the cursor takes its tooltip down.
function DebindUIStorageSwitchHeaderMixin:Apply(row)
	if (row.name ~= self.label) then
		self.label = row.name;
		self:SetHeaderText(row.name);
	end
	if (row.collapsed ~= self.collapsed) then
		self.collapsed = row.collapsed;
		self.CollapseButton:UpdateCollapsedState(row.collapsed);
	end
	self.isNew = row.isNew;
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- The longest the value gets beside the name, v1's: a fixed width would cut a name short beside a short value, and
-- no cap would let an expression push the name off the row.
local VALUE_TEXT_WIDTH = 180;

-- One cell of the pick that sets a switch: where it came from, what it holds, and [Add to...].
DebindUIStorageSwitchRowMixin = {};

-- UIPanelDynamicResizeButtonTemplate fits the button to its label in its own OnLoad, which runs before this one sets
-- the label, so it is fitted again. A press on it is the row's press (ListBinder.Press), and its menu opens on it.
function DebindUIStorageSwitchRowMixin:OnLoad()
	local button = self.AddButton;
	button:SetText(DebindUI.Core.L["STORAGE_SWITCH_ADD"]);
	DynamicResizeButton_Resize(button);
	button:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "add");
	end);
end

-- The value whole, which the row may have cut.
function DebindUIStorageSwitchRowMixin:ShowTooltip()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, self.label);
	GameTooltip_AddHighlightLine(GameTooltip, self.value, true);
	GameTooltip:Show();
end

function DebindUIStorageSwitchRowMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIStorageSwitchRowMixin:OnLeave()
	HideTooltipOf(self);
end

-- Compared with what this frame was last given, so a row applied again with the same values writes nothing. The name
-- and the value are made here, for the rows on screen, and not for every row of the pick in the model's build
-- (`importing-switches-row-by-row.md` 6-3 item 7); the binder gives a row on screen its row again at every draw.
-- The expression is drawn as stored, as the Switches panel draws it: a snapshot's came past `SanitizePayload`, which
-- drops one holding a lone "|", and the live row's is the profile's, which is not checked again (owner: a profile
-- the user edited by hand is not ours to answer for).
function DebindUIStorageSwitchRowMixin:Apply(row)
	local label = DebindUI.LayerNames.SourceLabel(row);
	if (label ~= self.label) then
		self.label = label;
		self.Name:SetText(label);
	end
	local value = DebindUI.ActionText.DescribeSwitchRow(row.mode, row.resetValue, row.expr);
	if (value ~= self.value) then
		self.value = value;
		self.Value:SetText(value);
		self.Value:SetWidth(math.min(self.Value:GetUnboundedStringWidth(), VALUE_TEXT_WIDTH));
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end
