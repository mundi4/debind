local _, DebindUI = ...;

local HideTooltipOf = DebindUI.HideTooltipOf;

---------------------------------------------------------------------------
-- The Switches tab of the Storage panel's right column (Model/StorageSwitches.lua)
---------------------------------------------------------------------------

-- A switch: its name over its rows, folded by a press on the bar. One this profile lacks has a button that brings it
-- whole.
DebindUIStorageSwitchHeaderMixin = {};

-- The button is fitted again after its label, as a row's is. A press on it is the bar's press with an action
-- (ListBinder.Press), and the cursor on it keeps the bar's tooltip up.
function DebindUIStorageSwitchHeaderMixin:OnLoad()
	DebindUI.DimListHeader(self, HIGHLIGHT_FONT_COLOR);
	local button = self.AddButton;
	button:SetText(DebindUI.Core.L["STORAGE_SWITCH_ADD_WHOLE"]);
	DynamicResizeButton_Resize(button);
	button:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "add");
	end);
	button:SetScript("OnEnter", function()
		self:ShowTooltip();
	end);
	button:SetScript("OnLeave", function()
		HideTooltipOf(self);
	end);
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
	local L = DebindUI.Core.L;
	GameTooltip_AddNormalLine(GameTooltip, format(L["STORAGE_SWITCH_NEW"], L["STORAGE_SWITCH_ADD_WHOLE"]), true);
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
	if (row.isNew ~= self.isNew) then
		self.isNew = row.isNew;
		self.AddButton:SetShown(row.isNew);
		-- The template ends the title at the fold button, which a long name would run under this one to reach.
		self.ButtonText:SetPoint("RIGHT", row.isNew and self.AddButton or self.CollapseButton, "LEFT", -4, 1);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

-- The longest the value gets beside the name, v1's: a fixed width would cut a name short beside a short value, and
-- no cap would let an expression push the name off the row.
local VALUE_TEXT_WIDTH = 180;

-- One cell of the pick that sets a switch: where it came from, what it holds, a mark where the profile holds it alike,
-- and [Add to...].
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
	-- The value ends at the mark where there is one, else at the button: an empty mark between the two would leave the
	-- space around it.
	if (row.held ~= self.held) then
		self.held = row.held;
		self.Held:SetText(row.held and DebindUI.Core.L["STORAGE_SWITCH_ROW_HELD"] or "");
		self.Value:SetPoint("RIGHT", row.held and self.Held or self.AddButton, "LEFT", -8, 0);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end
