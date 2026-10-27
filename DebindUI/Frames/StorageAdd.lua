local _, DebindUI = ...;

-- The add window drawn: what Views.StorageAdd says is up. How the ticked actions of the Storage panel go into this
-- character's bindings: for a snapshot that is not Clique's, a box for the general layer and one for this class's,
-- and the character of the snapshot whose layers this character gets; for a Clique snapshot, which layer all of it
-- goes into and what becomes of its specialization conditions. Every answer is sent to the model and drawn back
-- from the view, so that what is on screen is what a press would hand the core.
DebindUIStorageAddMixin = {};

-- The layers a Clique snapshot can go into and what can become of its specialization numbers, in the order the
-- store lists them (Constants.STORE_CLIQUE_LAYERS and _SPECS): the layers as they stand everywhere in the window,
-- the specializations with the one a reader is meant to want first.
local CLIQUE_LAYERS = DebindUI.Core.Constants.STORE_CLIQUE_LAYERS;
local CLIQUE_SPECS = DebindUI.Core.Constants.STORE_CLIQUE_SPECS;
local CLIQUE_SPEC_LABELS = {
	layers = "STORAGE_ADD_SPECS_LAYERS",
	convert = "STORAGE_ADD_SPECS_CONVERT",
	drop = "STORAGE_ADD_SPECS_DROP",
};

local GROUP_GAP, LABEL_GAP = 16, 6;

-- The label of a layer an add puts actions into, as the window names it everywhere else: the General layer, this
-- class's, this character's.
local function LayerLabel(layer)
	local Core = DebindUI.Core;
	local class = Core.Constants.PLAYER_CLASS;
	if (layer == "general") then
		return DebindUI.LayerNames.CellLabel("general");
	elseif (layer == "class") then
		return DebindUI.LayerNames.CellLabel("class", class, 0);
	end
	return DebindUI.LayerNames.CellLabel("character", class, 0, (UnitName("player")));
end

-- A character of the snapshot as the dropdown names it: the label of this character's own layer, under that
-- character's name. The name is the sender's text, made plain by the model.
local function CharacterLabel(character)
	local name = DebindUI.LayerNames.CharacterName(character.name, character.realm, character.key);
	return DebindUI.LayerNames.CellLabel("character", DebindUI.Core.Constants.PLAYER_CLASS, 0, name);
end

function DebindUIStorageAddMixin:OnLoad()
	local L = DebindUI.Core.L;
	self.Title:SetText(L["STORAGE_ADD"]);
	self.CharacterLabel:SetText(L["STORAGE_ADD_CHARACTER"]);
	self.LayerLabel:SetText(L["STORAGE_ADD_LAYER"]);
	self.SpecsLabel:SetText(L["STORAGE_ADD_SPECS"]);
	self.CancelButton:SetText(CANCEL);
	self.AddButton:SetText(L["STORAGE_ADD_QUARANTINED"]);

	local TriState = DebindUI.TriStateCheck;
	self.GeneralCheck.Text:SetText(LayerLabel("general"));
	self.ClassCheck.Text:SetText(LayerLabel("class"));
	for part, check in pairs({ general = self.GeneralCheck, class = self.ClassCheck }) do
		TriState.NormalizeCheckMark(check);
		TriState.ExtendHitRectOverLabel(check);
		check:SetScript("OnClick", function()
			self.store:Dispatch({ type = "SetStorageAddPart", part = part, on = check:GetChecked() == true });
		end);
	end

	-- The menus are generated when they open, from the view drawn last.
	self.CharacterDropdown:SetupMenu(function(_, root)
		local view = self.view;
		if (view == nil or view.characters == nil) then
			return;
		end
		for _, character in ipairs(view.characters) do
			root:CreateRadio(CharacterLabel(character), function()
				return self.view ~= nil and self.view.character == character.index;
			end, function()
				self.store:Dispatch({ type = "SetStorageAddCharacter", index = character.index });
			end);
		end
		root:CreateRadio(NONE, function()
			return self.view ~= nil and self.view.character == nil;
		end, function()
			self.store:Dispatch({ type = "SetStorageAddCharacter" });
		end);
	end);

	self.LayerDropdown:SetupMenu(function(_, root)
		for _, layer in ipairs(CLIQUE_LAYERS) do
			root:CreateRadio(LayerLabel(layer), function()
				return self.view ~= nil and self.view.layer == layer;
			end, function()
				self.store:Dispatch({ type = "SetStorageAddLayer", layer = layer });
			end);
		end
	end);

	self.SpecsDropdown:SetupMenu(function(_, root)
		local className = DebindUI.Core.Constants.CLASS_NAMES[DebindUI.Core.Constants.PLAYER_CLASS];
		for _, specs in ipairs(CLIQUE_SPECS) do
			local radio = root:CreateRadio(format(L[CLIQUE_SPEC_LABELS[specs]], className), function()
				return self.view ~= nil and self.view.specs == specs;
			end, function()
				self.store:Dispatch({ type = "SetStorageAddSpecs", specs = specs });
			end);
			if (specs == "layers") then
				radio:SetTooltip(function(tooltip, elementDescription)
					GameTooltip_SetTitle(tooltip, MenuUtil.GetElementText(elementDescription));
					GameTooltip_AddNormalLine(tooltip, L["STORAGE_ADD_SPECS_LAYERS_DESC"]);
				end);
			end
		end
	end);

	self.CancelButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "CloseStorageAdd" });
	end);
	self.AddButton:SetScript("OnClick", function()
		self.store:Dispatch({ type = "AddStoreSelection" });
	end);
	-- What the button promises, and when it is grey why.
	self.AddButton:SetScript("OnEnter", function(button)
		local view = self.view;
		GameTooltip:SetOwner(button, "ANCHOR_RIGHT");
		GameTooltip_SetTitle(GameTooltip, L["STORAGE_ADD_QUARANTINED"]);
		GameTooltip_AddNormalLine(GameTooltip, L["STORAGE_ADD_QUARANTINED_DESC"]);
		if (view ~= nil and view.reason ~= nil) then
			GameTooltip_AddErrorLine(GameTooltip, view.reason);
		end
		GameTooltip:Show();
	end);
	self.AddButton:SetScript("OnLeave", GameTooltip_Hide);
end

-- Subscribed for good, since a hidden window cannot open itself (the main window's reason).
function DebindUIStorageAddMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.StorageAdd.nodes, function(model)
		self:Apply(Views.StorageAdd.View(model));
	end);
end

-- Stacks what is shown from the top of `ContentArea` and fits the dialog's height to it.
function DebindUIStorageAddMixin:Layout()
	local area = self.ContentArea;
	local width = area:GetWidth();
	local y = 0;
	local function Stack(region, gap, keepWidth)
		if (not region:IsShown()) then
			return;
		end
		region:ClearAllPoints();
		region:SetPoint("TOPLEFT", area, "TOPLEFT", 0, -(y + gap));
		if (not keepWidth) then
			region:SetWidth(width);
		end
		y = y + gap + (region.GetStringHeight and region:GetStringHeight() or region:GetHeight());
	end
	Stack(self.Text, 0);
	Stack(self.GeneralCheck, GROUP_GAP, true);
	Stack(self.ClassCheck, self.GeneralCheck:IsShown() and 0 or GROUP_GAP, true);
	Stack(self.CharacterLabel, GROUP_GAP);
	Stack(self.CharacterDropdown, LABEL_GAP);
	Stack(self.LayerLabel, GROUP_GAP);
	Stack(self.LayerDropdown, LABEL_GAP);
	-- The red text on General says "this layer", so it hangs off the dropdown that picked it.
	Stack(self.SpecsText, self.view.layer == "general" and LABEL_GAP or GROUP_GAP);
	Stack(self.SpecsLabel, GROUP_GAP);
	Stack(self.SpecsDropdown, LABEL_GAP);
	-- ContentArea's insets (40 above, 25 below) and the button row under the stack.
	self:SetHeight(40 + y + 24 + self.AddButton:GetHeight() + 25);
end

function DebindUIStorageAddMixin:Apply(view)
	if (not view.shown) then
		self.view = nil;
		self:Hide();
		return;
	end
	local L = DebindUI.Core.L;
	self.view = view;
	-- Shown before anything is laid out: a frame that was never shown can report the width its anchors give
	-- it as 0, and a width of 0 on a line of text unwraps it.
	--
	-- **On every draw, not only the first:** the model says whether the window is open and the frame follows it,
	-- and Show on a frame that is shown runs no OnShow.
	self:Show();

	local text = view.clique and "STORAGE_ADD_CLIQUE_TEXT" or (view.noPlace and "STORAGE_ADD_NO_PLACE" or "STORAGE_ADD_TEXT");
	self.Text:SetText(L[text]);
	self.Text:SetTextColor((view.noPlace and RED_FONT_COLOR or HIGHLIGHT_FONT_COLOR):GetRGB());

	local general, class = view.general, view.class;
	self.GeneralCheck:SetShown(general ~= nil and general.shown);
	self.ClassCheck:SetShown(class ~= nil and class.shown);
	if (general ~= nil) then
		self.GeneralCheck:SetChecked(general.on);
		self.ClassCheck:SetChecked(class.on);
	end
	local characters = view.characters or {};
	self.CharacterLabel:SetShown(#characters > 0);
	self.CharacterDropdown:SetShown(#characters > 0);
	self.LayerLabel:SetShown(view.clique);
	self.LayerDropdown:SetShown(view.clique);

	local asksSpecs = view.clique and view.asksSpecs;
	local onGeneral = view.clique and view.layer == "general";
	self.SpecsText:SetShown(asksSpecs);
	if (asksSpecs) then
		self.SpecsText:SetText(L[onGeneral and "STORAGE_ADD_SPECS_GENERAL" or "STORAGE_ADD_SPECS_TEXT"]);
		self.SpecsText:SetTextColor((onGeneral and RED_FONT_COLOR or NORMAL_FONT_COLOR):GetRGB());
	end
	self.SpecsLabel:SetShown(asksSpecs and not onGeneral);
	self.SpecsDropdown:SetShown(asksSpecs and not onGeneral);

	self.CharacterDropdown:GenerateMenu();
	self.LayerDropdown:GenerateMenu();
	self.SpecsDropdown:GenerateMenu();
	self.AddButton:SetEnabled(view.canAdd);
	self:Layout();
end
