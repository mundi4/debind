local _, DebindUI = ...;

local HideTooltipOf = DebindUI.HideTooltipOf;

---------------------------------------------------------------------------
-- The tri-state box
--
-- Built of the client's stock atlases, as the addon list draws its own: a dimmed tick still says "all of
-- them", which is what the middle state must not say, so the middle is a dash.
---------------------------------------------------------------------------

-- The first of `names` the client has an atlas for, and its info. A missing atlas is a texture that draws
-- nothing: the camelot client has no `common-icon-minus`.
local function FirstAtlas(...)
	for i = 1, select("#", ...) do
		local name = select(i, ...);
		local info = C_Texture.GetAtlasInfo(name);
		if (info) then
			return name, info;
		end
	end
end

local CHECK_ALL = "checkmark-minimal";
-- Camelot's `common-button-list-minus` is a 13x4 bar, drawn to its own proportions; the other is square.
local CHECK_SOME, CHECK_SOME_INFO = FirstAtlas("common-icon-minus", "common-button-list-minus");
local SOME_MARK_ASPECT = (CHECK_SOME ~= "common-icon-minus" and CHECK_SOME_INFO) and CHECK_SOME_INFO.height / CHECK_SOME_INFO.width or 1;
-- The dash is drawn smaller than the tick: `checkmark-minimal` has whitespace inside its canvas and the dash
-- runs edge to edge, so the same size makes the dash the larger mark.
local SOME_MARK_SCALE = 0.55;

local function SetMark(checkButton, atlas)
	local mark = checkButton:GetCheckedTexture();
	local size = checkButton:GetWidth() * (atlas == CHECK_SOME and SOME_MARK_SCALE or 1);
	-- `false`: the atlas must not take the size back, or the SetSize below is undone.
	mark:SetAtlas(atlas, false);
	mark:SetSize(size, atlas == CHECK_SOME and size * SOME_MARK_ASPECT or size);
end

-- The checked texture carries no anchors of its own and stretches over the whole button, where a size does
-- nothing; pinned to one point, it is centred on the box art and not on the button.
local function NormalizeCheckMark(checkButton)
	local mark = checkButton:GetCheckedTexture();
	mark:ClearAllPoints();
	mark:SetPoint("CENTER", checkButton:GetNormalTexture(), "CENTER");
	SetMark(checkButton, CHECK_ALL);
end

-- `state` is StorageDetail's STATE_NONE, STATE_SOME or STATE_ALL.
local function SetTriState(checkButton, state)
	local Detail = DebindUI.StorageDetail;
	if (state == Detail.STATE_NONE) then
		checkButton:SetChecked(false);
		return;
	end
	checkButton:SetChecked(true);
	SetMark(checkButton, state == Detail.STATE_SOME and CHECK_SOME or CHECK_ALL);
end

-- A word beside a box is read as part of it, so it is clicked as part of it. Again whenever the caption
-- changes: the reach follows the text it has now.
local function ExtendHitRectOverLabel(checkButton)
	checkButton:SetHitRectInsets(0, -(checkButton.Text:GetStringWidth() + 4), 0, 0);
end

DebindUI.TriStateCheck = {
	NormalizeCheckMark = NormalizeCheckMark,
	SetTriState = SetTriState,
	ExtendHitRectOverLabel = ExtendHitRectOverLabel,
};

---------------------------------------------------------------------------
-- A header
---------------------------------------------------------------------------

-- One header of the column: a place the cells are put, with how many of its actions are ticked.
DebindUIStorageDetailHeaderMixin = {};

function DebindUIStorageDetailHeaderMixin:OnLoad()
	DebindUI.DimListHeader(self, HIGHLIGHT_FONT_COLOR);
	-- Only the left end moves; the right stays at the fold button.
	self.ButtonText:SetPoint("LEFT", self.Check, "RIGHT", 4, 1);
	NormalizeCheckMark(self.Check);
	self.Check:SetScript("OnClick", function()
		DebindUI.ListBinder.Press(self, "LeftButton", "check");
		-- The box turned itself over before this ran; what it shows is the model's to say.
		SetTriState(self.Check, self.state);
	end);
end

-- The press on the bar folds; the box takes its own click.
function DebindUIStorageDetailHeaderMixin:OnClick(button)
	DebindUI.ListBinder.Press(self, button);
end

function DebindUIStorageDetailHeaderMixin:ShowTooltip()
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, self.label);
	GameTooltip_AddNormalLine(GameTooltip, DebindUI.ActionText.CountText("actions", self.row.count));
	GameTooltip:Show();
end

function DebindUIStorageDetailHeaderMixin:OnEnter()
	self:ShowTooltip();
end

function DebindUIStorageDetailHeaderMixin:OnLeave()
	HideTooltipOf(self);
end

-- Compared with what this frame was last given, so a header applied again with the same values writes nothing. A
-- header of the key view says its key, one of the layer view the place its cells go.
function DebindUIStorageDetailHeaderMixin:Apply(row)
	self.row = row;
	local label = row.keyLabel or DebindUI.LayerNames.BucketLabel(row.bucket);
	local text = format(DebindUI.Core.L["EXPORT_LAYER_HEADER"], label, row.ticked, row.count);
	if (label ~= self.label or row.ticked ~= self.ticked or row.count ~= self.count) then
		self.label, self.ticked, self.count = label, row.ticked, row.count;
		self:SetHeaderText(text);
	end
	if (row.state ~= self.state) then
		self.state = row.state;
		SetTriState(self.Check, row.state);
	end
	if (row.collapsed ~= self.collapsed) then
		self.collapsed = row.collapsed;
		self.CollapseButton:UpdateCollapsedState(row.collapsed);
	end
	if (GameTooltip:IsOwned(self)) then
		self:ShowTooltip();
	end
end

---------------------------------------------------------------------------
-- A row
---------------------------------------------------------------------------

-- One action of the pick: the action row's name, icon and late values, and in front of them a box that is the
-- tick. The whole row takes the click.
DebindUIStorageDetailRowMixin = {};

-- The longest the text on the right gets: a key in the layer view, and in the key view the layer, which is longer
-- ("Oreo / Beast Mastery"). v1's two widths.
local KEY_TEXT_WIDTH = 120;
local LAYER_TEXT_WIDTH = 180;

function DebindUIStorageDetailRowMixin:OnLoad()
	self.Check:EnableMouse(false);
	NormalizeCheckMark(self.Check);
end

-- The tooltip of an action outside this character's world is drawn from the cell's class and specialization
-- (the model's `tooltip`); the layer line names the header the row stands under.
function DebindUIStorageDetailRowMixin:ShowTooltip()
	local row = self.row;
	if (row.action == nil) then
		return;
	end
	local opts = {};
	for field, value in pairs(row.tooltip) do
		opts[field] = value;
	end
	opts.layerLabel = DebindUI.LayerNames.BucketLabel(row.bucket);
	DebindUI.ActionTooltip.Show(self, self.tooltipAnchor, row.action, opts);
end

function DebindUIStorageDetailRowMixin:Apply(row)
	DebindUIActionRowMixin.Apply(self, row);
	local keyText, width = row.keyText or "", KEY_TEXT_WIDTH;
	if (row.layerText) then
		keyText, width = DebindUI.LayerNames.BucketLabel(row.bucket), LAYER_TEXT_WIDTH;
	end
	if (keyText ~= self.keyText) then
		self.keyText = keyText;
		self.Key:SetText(keyText);
		self.Key:SetWidth(math.min(self.Key:GetUnboundedStringWidth(), width));
	end
	if (row.ticked ~= self.ticked) then
		self.ticked = row.ticked;
		self.Check:SetChecked(row.ticked == true);
	end
end
