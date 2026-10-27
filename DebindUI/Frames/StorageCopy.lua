local _, DebindUI = ...;

-- The copy window drawn: what Views.StorageCopy says is up. **The text is the box's once it is up.** It is written
-- when the window opens on new text (`opened` moved), selected, with the cursor in the box, so that Ctrl-C is all
-- that is left to do; a draw after that leaves the box alone.
--
-- **Editing is not blocked, on purpose.** A guard that put the text back on every keystroke cannot cover a paste
-- copied half way or a string somebody wrote by hand, so the import side has to be safe against any string
-- whatever this window does; once it is, an edited string is one more string it turns away.
DebindUIStorageCopyMixin = {};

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
