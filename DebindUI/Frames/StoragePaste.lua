local _, DebindUI = ...;

-- The paste window drawn: what Views.StoragePaste says is up. **The text is the boxes'.** They are cleared when
-- the window opens (`opened` moved), the one place anything writes to them: in v1 the clearing sat in OnShow and
-- threw away a half-typed code every time the window was swept away and put back. A draw after that sets only
-- the refusal and [Import].
DebindUIStoragePasteMixin = {};

-- The least space kept between the name box and the refusal over the buttons.
local ERROR_GAP = 8;

function DebindUIStoragePasteMixin:OnLoad()
	self.baseHeight = self:GetHeight();
	-- **Hung by its top**, where the template centres it: the window grows with a refusal and shrinks when typing
	-- takes it away, and grown from the centre it would move the box the reader is typing in under the cursor.
	self:ClearAllPoints();
	self:SetPoint("TOP", UIParent, "CENTER", 0, self.baseHeight / 2);
	local L = DebindUI.Core.L;
	self.Title:SetText(L["IMPORT_PASTE_TITLE"]);
	self.InputLabel:SetText(L["IMPORT_PASTE_INPUT_LABEL"]);
	self.NameBox.Label:SetText(L["IMPORT_PASTE_NAME"]);
	self.CancelButton:SetText(CANCEL);
	self.ImportButton:SetText(L["IMPORT_PASTE_ACCEPT"]);
	-- The placeholder inside the box. The template's `instructions` KeyValue would set it from the XML, but it
	-- names a global and ours is an L key.
	InputScrollFrame_SetInstructions(self.Input, L["IMPORT_PASTE_INSTRUCTIONS"]);

	local codeBox, nameBox = self.Input.EditBox, self.NameBox;
	codeBox:SetFontObject(ChatFontNormal);
	-- One limit for the one field: the name window edits the same `payload.name`.
	nameBox:SetMaxLetters(DebindUI.Storage.NAME_MAX_CHARS);
	-- **The template's own handler runs first.** It is the only thing that hides the placeholder, and it measures
	-- the scroll range again; replaced outright, the placeholder stayed drawn over the pasted code. Ours after it
	-- tells the model only a change the reader made: the clearing on opening is a draw, which sends nothing.
	codeBox:SetScript("OnTextChanged", function(box, isUserInput)
		InputScrollFrame_OnTextChanged(box, isUserInput);
		if (isUserInput) then
			self.store:Dispatch({ type = "StoragePasteTextChanged", text = box:GetText() });
		end
	end);
	for _, box in ipairs({ codeBox, nameBox }) do
		box:SetScript("OnEscapePressed", function()
			box:ClearFocus();
			self.store:Dispatch({ type = "CloseStoragePaste" });
		end);
	end
	self.ImportButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "ImportStorePaste", text = codeBox:GetText(), name = nameBox:GetText() });
	end);
	self.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseStoragePaste" });
	end);
end

-- Subscribed for good, since a hidden window cannot open itself (the main window's reason).
function DebindUIStoragePasteMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.StoragePaste.nodes, function(model)
		self:Apply(Views.StoragePaste.View(model));
	end);
end

function DebindUIStoragePasteMixin:Apply(view)
	local codeBox, nameBox = self.Input.EditBox, self.NameBox;
	if (not view.shown) then
		codeBox:ClearFocus();
		nameBox:ClearFocus();
		self.opened = nil;
		self:Hide();
		return;
	end
	if (view.opened ~= self.opened) then
		self.opened = view.opened;
		codeBox:SetText("");
		nameBox:SetText("");
		self:Show();
		codeBox:SetFocus();
	end
	self:FitRefusal(view.reason);
	self.ImportButton:SetEnabled(view.canImport);
end

-- The refusal and the height it needs. The refusal hangs off the buttons and grows upward, so the window grows by what
-- it needs past the room the layout leaves under the name box. That room is measured, not written down: what is
-- measured now is the room at the base height plus whatever the window has grown by. Measured once the window is
-- shown, which it is by here: a part sized by its anchors can measure 0 before.
function DebindUIStoragePasteMixin:FitRefusal(reason)
	local errorText = self.ErrorText;
	errorText:SetText(reason or "");
	if (reason == nil) then
		self:SetHeight(self.baseHeight);
		return;
	end
	local room = self.NameBox:GetBottom() - errorText:GetBottom() - (self:GetHeight() - self.baseHeight);
	self:SetHeight(self.baseHeight + math.max(0, errorText:GetStringHeight() + ERROR_GAP - room));
end
