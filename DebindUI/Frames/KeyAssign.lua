local _, DebindUI = ...;

-- The key assign window drawn: what Views.KeyAssign says is up, and the keys and mouse buttons it is open to
-- read, sent to the store as AssignKey. It stands over the selection and holds no targets of its own.
DebindUIKeyAssignMixin = {};

local ROW_PITCH = 24;
local ICON_SIZE = 20;
-- Between one section and the next: the instruction, the key line, the rows, the buttons. One value for
-- all of them, so no pair reads as belonging together; the step from a caption to the rows under it is
-- smaller on purpose, since the two are one section.
local GAP = 16;
local CAPTION_GAP = 8;
local ROW_INDENT = 12;
local UNBIND_MIN_WIDTH = 120;
local UNBIND_PADDING = 24;

local function CreateRow(frame)
	local row = {};
	row.Icon = frame:CreateTexture(nil, "ARTWORK");
	row.Icon:SetSize(ICON_SIZE, ICON_SIZE);
	row.Name = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall");
	row.Name:SetJustifyH("LEFT");
	row.Name:SetMaxLines(1);
	-- Its own span and not a point on the icon: a RIGHT point would set both axes, and the right edge
	-- belongs to the frame while the line belongs to the icon.
	row.Key = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall");
	row.Key:SetJustifyH("RIGHT");
	row.Key:SetJustifyV("MIDDLE");
	row.Key:SetHeight(ICON_SIZE);
	row.Key:SetMaxLines(1);
	return row;
end

local function HideRow(row)
	row.Icon:Hide();
	row.Name:Hide();
	row.Key:Hide();
end

local function SetIcon(texture, icon)
	if (type(icon) == "string" and icon:sub(1, 2) == "A:") then
		texture:SetAtlas(icon:sub(3));
	else
		texture:SetTexture(icon);
	end
end

-- The wheel goes to the topmost frame that enabled the wheel, and a button does not: without this a
-- scroll over [Cancel] would roll on into the window's own reading of it and bind the wheel.
local function SwallowWheel() end

function DebindUIKeyAssignMixin:OnLoad()
	local L = DebindUI.Core.L;
	self:EnableMouseWheel(true);
	self.Title:SetText(L["KEY_CAPTURE_TITLE"]);
	self.Description:SetText(L["KEY_CAPTURE_DESC"]);
	self.CurrentKeyLabel:SetText(L["KEY_CAPTURE_CURRENT_KEY"]);
	self.TargetsLabel:SetText(L["KEY_CAPTURE_TARGETS"]);
	self.CancelButton:SetText(CANCEL);
	self.UnbindButton:SetText(L["UNBIND"]);

	self.rows = {};
	for i = 1, DebindUI.KeyAssign.MAX_ROWS do
		self.rows[i] = CreateRow(self);
		HideRow(self.rows[i]);
	end

	self.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseKeyAssign" });
	end);
	self.UnbindButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "UnbindKeyAssign" });
	end);
	for _, button in ipairs({ self.CancelButton, self.UnbindButton }) do
		button:EnableMouseWheel(true);
		button:SetScript("OnMouseWheel", SwallowWheel);
	end
end

-- The window is subscribed for good, since a hidden window cannot open itself (the same reason the main
-- window is).
function DebindUIKeyAssignMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.KeyAssign.nodes, function(model)
		self:Apply(Views.KeyAssign.View(model));
	end);
end

local function LayoutRow(self, row, view, y)
	row.Icon:ClearAllPoints();
	row.Icon:SetPoint("TOPLEFT", self.ContentArea, "TOPLEFT", ROW_INDENT, y);
	SetIcon(row.Icon, view.icon);
	row.Name:ClearAllPoints();
	row.Name:SetPoint("LEFT", row.Icon, "RIGHT", 6, 0);
	row.Name:SetText(view.name or "");
	-- Placed at the row's height whether it is shown or not: the name's right edge is anchored to it, and
	-- only a span with the row's own height shares the icon's line. Anchored to the content area's edge the
	-- name would get a RIGHT point at the area's vertical middle.
	row.Key:ClearAllPoints();
	row.Key:SetPoint("TOPRIGHT", self.ContentArea, "TOPRIGHT", 0, y);
	if (view.keyText) then
		row.Key:SetText(view.keyText);
		-- A key is white and the absence of one grey: the reader scanning this column is looking for the
		-- rows that have nothing yet as much as for the key the others are on.
		row.Key:SetTextColor((view.hasKey and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB());
		row.Key:Show();
		row.Name:SetPoint("RIGHT", row.Key, "LEFT", -6, 0);
	else
		row.Key:Hide();
		row.Name:SetPoint("RIGHT", row.Key, "RIGHT", 0, 0);
	end
	row.Icon:Show();
	row.Name:Show();
end

-- What the view says is up, drawn from the top down: `y` is where the next piece starts, so the frame's
-- height is whatever the stack took and not a second sum of the same pieces.
function DebindUIKeyAssignMixin:Apply(view)
	if (not view.shown) then
		self:Hide();
		return;
	end
	local L = DebindUI.Core.L;
	local content = self.ContentArea;
	local y = 0;

	-- Two horizontal points give the paragraph the width to wrap inside, so its height is the answer for
	-- this string in this locale.
	self.Description:ClearAllPoints();
	self.Description:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y);
	self.Description:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, y);
	y = y - self.Description:GetStringHeight() - GAP;

	self.CurrentKeyLabel:ClearAllPoints();
	self.CurrentKeyLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y);
	self.CurrentKey:SetText(view.currentText);
	self.CurrentKey:SetTextColor((view.hasKey and HIGHLIGHT_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB());
	y = y - math.max(self.CurrentKeyLabel:GetStringHeight(), self.CurrentKey:GetStringHeight()) - GAP;

	self.TargetsLabel:ClearAllPoints();
	self.TargetsLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y);
	y = y - self.TargetsLabel:GetStringHeight() - CAPTION_GAP;

	for i, row in ipairs(self.rows) do
		if (view.rows[i]) then
			LayoutRow(self, row, view.rows[i], y);
			y = y - ROW_PITCH;
		else
			HideRow(row);
		end
	end

	self.MoreText:SetShown(view.more > 0);
	if (view.more > 0) then
		self.MoreText:ClearAllPoints();
		self.MoreText:SetPoint("TOPLEFT", content, "TOPLEFT", ROW_INDENT + ICON_SIZE + 6, y);
		self.MoreText:SetText(format(L["KEY_CAPTURE_MORE"], view.more));
		y = y - ROW_PITCH;
	end

	self.UnbindButton:SetEnabled(view.hasKey);
	-- The same words the set-key row uses for the same thing. The button grows leftwards from the middle
	-- to fit them and stays clear of [Cancel].
	local unbind = L["UNBIND"];
	if (view.acceptsOnUnbind) then
		unbind = format(L["ACTION_SET_KEY_ACCEPT"], unbind, L["APPROVE_IMPORT"]);
	end
	self.UnbindButton:SetText(unbind);
	self.UnbindButton:SetWidth(math.max(UNBIND_MIN_WIDTH, self.UnbindButton:GetTextWidth() + UNBIND_PADDING));
	-- What the frame is taller than ContentArea by is the template's insets, and does not move when the
	-- height does: ContentArea is anchored to the frame on all four sides.
	local insets = self:GetHeight() - content:GetHeight();
	self:SetHeight(-y + GAP + self.CancelButton:GetHeight() + insets);
	self:Show();
end

-- Taken off the edit boxes before the first key arrives: a focused EditBox reads the keyboard ahead of
-- everyone, and the key meant for the binding would be typed into it. Not in Apply, which runs for every
-- draw of a window that is already up.
function DebindUIKeyAssignMixin:OnShow()
	local focus = GetCurrentKeyBoardFocus();
	if (focus) then
		focus:ClearFocus();
	end
	self.pressed = nil;
end

-- Every input that could be a key comes through here (DebindUI.KeyInput.Chord).
function DebindUIKeyAssignMixin:Capture(input)
	local key = DebindUI.KeyInput.Chord(input);
	if (key) then
		self.store:Dispatch({ type = "AssignKey", key = key });
	end
end

-- Nothing here calls SetPropagateKeyboardInput: a frame with the keyboard enabled keeps what it receives,
-- which is the point (a `1` pressed here must not also fire the first action bar slot), and not calling it
-- is also what lets this window work in combat, where that call is refused.
--
-- ESC is [Cancel] and not an eraser: [Unbind key] is on screen saying so.
function DebindUIKeyAssignMixin:OnKeyDown(key)
	if (key == "ESCAPE") then
		self.store:Dispatch({ type = "CloseKeyAssign" });
		return;
	end
	self:Capture(key);
end

-- A button counts on the way up, and only if this window saw it go down. The press that opened the window
-- belongs to the menu row that was clicked: its release lands here, and answering it would bind the left
-- button to the selection without the reader touching anything.
function DebindUIKeyAssignMixin:OnMouseDown(button)
	self.pressed = self.pressed or {};
	self.pressed[button] = true;
end

function DebindUIKeyAssignMixin:OnMouseUp(button)
	if (not self.pressed or not self.pressed[button]) then
		return;
	end
	self.pressed[button] = nil;
	self:Capture(button);
end

-- The wheel has no press and release to pair, so it answers where it arrives.
function DebindUIKeyAssignMixin:OnMouseWheel(delta)
	self:Capture(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN");
end
