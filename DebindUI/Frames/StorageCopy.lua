local _, DebindUI = ...;

-- The copy window drawn: what Views.StorageCopy says is up. **The text is the box's once it is up.** It is written
-- when the window opens on new text (`opened` moved), selected, with the cursor in the box, so that Ctrl-C is all
-- that is left to do; a draw after that leaves the box alone.
--
-- **Editing is not blocked, on purpose.** A guard that put the text back on every keystroke cannot cover a paste
-- copied half way or a string somebody wrote by hand, so the import side has to be safe against any string
-- whatever this window does; once it is, an edited string is one more string it turns away.
DebindUIStorageCopyMixin = {};

-- The question before a share code (Views.StorageCopySwitches): a box for each Switch the code would leave out.
-- Every tick is sent to the model and drawn back from the view.
DebindUIStorageCopySwitchesMixin = {};

local SWITCH_ROW_HEIGHT = 26;

function DebindUIStorageCopySwitchesMixin:OnLoad()
	local L = DebindUI.Core.L;
	self.boxes = {};
	self.Title:SetText(L["STORAGE_COPY_SWITCHES_TITLE"]);
	self.Text:SetText(L["STORAGE_COPY_SWITCHES_TEXT"]);
	self.CancelButton:SetText(CANCEL);
	self.CreateButton:SetText(L["STORAGE_COPY"]);
	self.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseStorageCopy" });
	end);
	self.CreateButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CreateStoreShareCodeWithSwitches" });
	end);
end

function DebindUIStorageCopySwitchesMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.StorageCopySwitches.nodes, function(model)
		self:Apply(Views.StorageCopySwitches.View(model));
	end);
end

-- The box of row `index`, made the first time a question is that long and kept.
function DebindUIStorageCopySwitchesMixin:BoxAt(index)
	local box = self.boxes[index];
	if (box == nil) then
		box = CreateFrame("CheckButton", nil, self.List.Content, "DebindUIStorageCopySwitchTemplate");
		box:SetPoint("TOPLEFT", 0, -(index - 1) * SWITCH_ROW_HEIGHT);
		DebindUI.TriStateCheck.NormalizeCheckMark(box);
		box:SetScript("OnClick", function()
			self.store:Dispatch({ type = "SetStorageCopySwitch", index = index, on = box:GetChecked() == true });
		end);
		self.boxes[index] = box;
	end
	return box;
end

function DebindUIStorageCopySwitchesMixin:Apply(view)
	if (not view.shown) then
		self:Hide();
		return;
	end
	for index, row in ipairs(view.rows) do
		local box = self:BoxAt(index);
		box.Text:SetText(row.label);
		DebindUI.TriStateCheck.ExtendHitRectOverLabel(box);
		box:SetChecked(row.on);
		box:SetShown(true);
	end
	for index = #view.rows + 1, #self.boxes do
		self.boxes[index]:SetShown(false);
	end
	self.List.Content:SetHeight(#view.rows * SWITCH_ROW_HEIGHT);
	if (view.opened ~= self.opened) then
		self.opened = view.opened;
		self.List:SetVerticalScroll(0);
	end
	self:Show();
end

-- The height the line under the box adds, for a macro's text.
local NOTE_HEIGHT = 18;

function DebindUIStorageCopyMixin:OnLoad()
	self.baseHeight = self:GetHeight();
	local box = self.Output.EditBox;
	box:SetFontObject(ChatFontNormal);
	box:SetScript("OnEscapePressed", function()
		box:ClearFocus();
		self.store:Dispatch({ type = "CloseStorageCopy" });
	end);
	self.CloseButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseStorageCopy" });
	end);
end

-- Subscribed for good, since a hidden window cannot open itself (the main window's reason).
function DebindUIStorageCopyMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.StorageCopy.nodes, function(model)
		self:Apply(Views.StorageCopy.View(model));
	end);
end

function DebindUIStorageCopyMixin:Apply(view)
	local box = self.Output.EditBox;
	if (not view.shown) then
		box:ClearFocus();
		self:Hide();
		return;
	end
	if (view.opened == self.opened) then
		return;
	end
	self.opened = view.opened;
	self.Title:SetText(view.title);
	self.Note:SetText(view.note or "");
	self.Note:SetShown(view.note ~= nil);
	self:SetHeight(self.baseHeight + (view.note ~= nil and NOTE_HEIGHT or 0));
	box:SetText(view.text);
	self:Show();
	box:SetFocus();
	box:HighlightText();
end
