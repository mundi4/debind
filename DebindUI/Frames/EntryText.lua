local _, DebindUI = ...;

-- The name window drawn: what Views.EntryText says is up. **The text is the boxes'.** They are written when the
-- window comes up on an entry (`Apply`), the one place that does, and a draw never writes to a box that has the
-- focus: the reader's typing is ahead of anything the state could put back. [Save] sends what the boxes hold, for
-- the entry the window was drawn for.
DebindUIEntryTextMixin = {};

function DebindUIEntryTextMixin:OnLoad()
	local L = DebindUI.Core.L;
	self.Title:SetText(L["STORAGE_ENTRY_EDIT"]);
	self.NameBox.Label:SetText(L["IMPORT_PASTE_NAME"]);
	self.InputLabel:SetText(L["STORAGE_ENTRY_EDIT_DESCRIPTION"]);
	self.CancelButton:SetText(CANCEL);
	self.SaveButton:SetText(SAVE);

	local nameBox, descriptionBox = self.NameBox, self.Input.EditBox;
	descriptionBox:SetFontObject(ChatFontNormal);
	for _, box in ipairs({ nameBox, descriptionBox }) do
		box:SetScript("OnEscapePressed", function()
			box:ClearFocus();
			self.store:Dispatch({ type = "CloseEntryText" });
		end);
	end
	nameBox:SetScript("OnEnterPressed", function()
		self:Save();
	end);
	self.SaveButton:SetScript("OnClick", function()
		self:Save();
	end);
	self.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseEntryText" });
	end);
end

function DebindUIEntryTextMixin:Save()
	if (self.entryID == nil) then
		return;
	end
	self.store:Dispatch({ type = "SaveEntryText", id = self.entryID, name = self.NameBox:GetText(),
		description = self.Input.EditBox:GetText() });
end

-- Subscribed for good, since a hidden window cannot open itself (the main window's reason).
function DebindUIEntryTextMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.EntryText.nodes, function(model)
		self:Apply(Views.EntryText.View(model));
	end);
end

function DebindUIEntryTextMixin:Apply(view)
	if (not view.shown) then
		self.NameBox:ClearFocus();
		self.Input.EditBox:ClearFocus();
		self.entryID = nil;
		self:Hide();
		return;
	end
	if (view.id ~= self.entryID) then
		self.entryID = view.id;
		-- **A box takes the whole stored text, even past its limit**, so [Save] writes back what it was opened on
		-- unless the reader changed it. A name or a description can be longer than the limits when it was not typed
		-- here: a pasted code carries its own, a Clique profile's name is Clique's, and v1 stored both uncut. A box
		-- held to its limit would cut it on SetText, and a save of the name alone would drop the end of the
		-- description, though the row's "..." (PlainText) tells the reader there is more. The fix is here and not
		-- in the store because cutting on arrival cannot reach what v1 already stored without rewriting every
		-- user's saved entries. Typing in a fresh entry stays under NAME_MAX_CHARS and DESCRIPTION_MAX_CHARS.
		local Storage = DebindUI.Storage;
		self.NameBox:SetMaxLetters(math.max(Storage.NAME_MAX_CHARS, strlenutf8(view.name)));
		self.Input.EditBox:SetMaxLetters(math.max(Storage.DESCRIPTION_MAX_CHARS, strlenutf8(view.description)));
		self.NameBox:SetText(view.name);
		self.Input.EditBox:SetText(view.description);
		self:Show();
		-- The first keystroke replaces the name.
		self.NameBox:SetFocus();
		self.NameBox:HighlightText();
	end
end
