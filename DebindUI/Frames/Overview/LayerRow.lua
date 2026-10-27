local _, DebindUI = ...;

-- The layer list's row: what it draws under the name. LayerRow.xml mixes it in after the action row
-- (Templates.lua), so this Apply stands over that one and calls it.
DebindUILayerRowMixin = {};

local KEY_WARNING_GAP = 4;
local QUALITY_OFFSET_X, QUALITY_OFFSET_Y = -3, 2;

-- Grey says the action does not run for this character, orange that the key has a problem; an action
-- that does not run has its problems left unsaid (Overview.LayerRow), so the two never meet. A held key
-- is green over both: grey would hide the change on an action that has no key yet, and the problem
-- orange tells is the stored key's.
local function KeyText(row)
	local text = row.keyText;
	if (text == nil) then
		return "";
	elseif (row.pending) then
		return DebindUI.ActionText.PENDING_FONT_COLOR:WrapTextInColorCode(text);
	elseif (row.inactive) then
		return INACTIVE_COLOR:WrapTextInColorCode(text);
	elseif (row.keyIssue) then
		return DebindUI.ActionText.IssueColor(row.keyIssue):WrapTextInColorCode(text);
	end
	return text;
end

-- It names the target and nothing else: a problem with the target is the mark's to tell, and a colour
-- here would make one word answer two questions.
local function TargetText(row)
	local unit = row.action and row.action.unit;
	if (unit == nil) then
		return "";
	end
	local text = "@" .. DebindUI.ActionText.UNIT_LABELS[unit].name;
	return row.inactive and INACTIVE_COLOR:WrapTextInColorCode(text) or text;
end

-- The client's own atlas for the reagent's quality, as the item button takes it from the same call
-- (Blizzard_ItemButton). The client's own code tests for the call before it uses it.
--
-- Asked on every Apply and not kept per item: the answer is nil until the item's data has loaded, and
-- a kept nil would hide the arrival that redraws the row (Templates.lua's Load). Written only when it
-- differs from the last. action.value is a number or a name for an item (SanitizeAction).
local function QualityAtlas(action)
	if (action == nil or action.type ~= DebindUI.Core.Constants.ITEM or not C_TradeSkillUI.GetItemReagentQualityInfo) then
		return nil;
	end
	local info = C_TradeSkillUI.GetItemReagentQualityInfo(action.value);
	return info and info.iconInventory;
end

-- Is the cursor on this row? A mark counts as this row: it takes the mouse to carry its own tooltip, and
-- what the reader points at is still the row. Asked of the client and not of geometry (`IsMouseOver`), which
-- answers true for a row the ScrollBox has clipped away.
function DebindUILayerRowMixin:HasCursor()
	if (self:IsMouseMotionFocus()) then
		return true;
	end
	local marks = self.Marks;
	return marks.Hover:IsMouseMotionFocus() or marks.Conditional:IsMouseMotionFocus() or marks.Issue:IsMouseMotionFocus();
end

-- A frame with the keyboard enabled takes every key wherever the cursor is, and a key pressed off a row has
-- no row to land on and has to reach the game. The one other way to arrange that is to propagate per key,
-- which `SetPropagateKeyboardInput` refuses in combat, so the keyboard is the row's only while the cursor is
-- on it and propagation is never called.
local function SetKeyboard(self, on)
	if (on ~= self.keyboard) then
		self.keyboard = on;
		self:EnableKeyboard(on);
	end
end

function DebindUILayerRowMixin:ShouldTakeKeyboard()
	return self.binding == true and self:HasCursor();
end

-- Every press over a row in the bind mode is a key, the left and right buttons included: they are keys too
-- (with the hover condition), so no exception is made for them.
function DebindUILayerRowMixin:Capture(input)
	local key = DebindUI.KeyInput.Chord(input);
	if (key) then
		self.onKey(self.row.action, key);
	end
end

-- ESC over a row clears that row's key; ESC with the cursor on none is not heard here and reaches the game,
-- which ends the mode (Window.handlers.Escape).
function DebindUILayerRowMixin:OnKeyDown(key)
	if (key == "ESCAPE") then
		self.onKey(self.row.action, nil);
		return;
	end
	self:Capture(key);
end

-- Enabled only in the mode: kept on, the wheel would never reach the list, which a row covers.
function DebindUILayerRowMixin:OnMouseWheel(delta)
	self:Capture(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN");
end

-- A left click with something held is the drop as well (OnClick), so a row takes it by either.
function DebindUILayerRowMixin:OnReceiveDrag()
	self.onDrop();
end

function DebindUILayerRowMixin:OnClick(button)
	if (self.binding) then
		self:Capture(button);
		return;
	end
	if (button == "LeftButton" and self.onDrop()) then
		return;
	end
	DebindUIActionRowMixin.OnClick(self, button);
end

function DebindUILayerRowMixin:OnEnter()
	DebindUIActionRowMixin.OnEnter(self);
	SetKeyboard(self, self.binding == true);
end

-- What is left may be a mark, which is this row too.
function DebindUILayerRowMixin:OnLeave()
	DebindUIActionRowMixin.OnLeave(self);
	SetKeyboard(self, self:ShouldTakeKeyboard());
end

-- Compared with what this frame was last given, as the action row's Apply is: a row applied again with
-- the same values writes nothing.
function DebindUILayerRowMixin:Apply(row)
	DebindUIActionRowMixin.Apply(self, row);

	-- Rows come out of a pool, and one the cursor already sits on when the mode comes on sees no OnEnter, so
	-- the mode is applied here as well as at the edges.
	local binding = row.binding == true;
	if (binding ~= self.binding) then
		self.binding = binding;
		if (binding) then
			self:RegisterForClicks("AnyUp");
		else
			self:RegisterForClicks("LeftButtonUp", "RightButtonUp");
		end
		self:EnableMouseWheel(binding);
	end
	SetKeyboard(self, self:ShouldTakeKeyboard());

	local keyText = KeyText(row);
	local warn = row.keyIssue ~= nil;
	local keyMoved = keyText ~= self.keyShown;
	if (keyMoved) then
		self.keyShown = keyText;
		self.BindingText:SetText(keyText);
	end
	-- Behind the key's text, which is as wide as it is: the cell is far wider than any key. The width is
	-- the text's own and the font of this cell never changes, so it is taken again only with the text.
	if (warn ~= self.warned or (warn and keyMoved)) then
		self.warned = warn;
		self.KeyWarning:SetShown(warn);
		if (warn) then
			self.KeyWarning:ClearAllPoints();
			self.KeyWarning:SetPoint("LEFT", self.BindingText, "LEFT", self.BindingText:GetStringWidth() + KEY_WARNING_GAP, 0);
		end
	end

	local target = TargetText(row);
	if (target ~= self.targetShown) then
		self.targetShown = target;
		self.InfoText:SetText(target);
	end

	self:ApplyNewDot(row);

	local marks = self.Marks;
	local moved = marks.Hover:Apply(row.hover, row.action, row.inactive);
	moved = marks.Conditional:Apply(row.conditional, row.action, row.inactive) or moved;
	moved = marks.Issue:Apply(row.issue, row.action, row.inactive) or moved;
	if (moved) then
		marks:Layout();
	end

	local atlas = QualityAtlas(row.action);
	if (atlas ~= self.qualityAtlas) then
		self.qualityAtlas = atlas;
		if (atlas) then
			if (not self.Quality) then
				self.Quality = self:CreateTexture(nil, "OVERLAY");
				self.Quality:SetPoint("TOPLEFT", self.Icon, "TOPLEFT", QUALITY_OFFSET_X, QUALITY_OFFSET_Y);
				self.Quality:SetDrawLayer("OVERLAY", 7);
			end
			self.Quality:SetAtlas(atlas, TextureKitConstants.UseAtlasSize);
			self.Quality:SetShown(true);
		elseif (self.Quality) then
			self.Quality:SetShown(false);
		end
	end
end
