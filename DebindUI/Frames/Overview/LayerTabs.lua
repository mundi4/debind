local _, DebindUI = ...;

-- The layer tabs under the layer list, the side tabs beside it and the layer's name over it. Which tab
-- is chosen, which side tabs stand, in what order and with what count is the model's
-- (Overview.LayerTabsView); the words and pictures are the client's, asked where they are drawn.
local LayerTabs = {};
DebindUI.LayerTabs = LayerTabs;

-- Read as this file loads, so LayerNames.lua is listed before it in DebindUI.xml: ahead of it the
-- local is nil and the first label asked for raises.
local LayerNames = DebindUI.LayerNames;

-- Either answer may be missing (a skill line may return nothing, a specialization's icon is nilable), and
-- SetNormalTexture takes no nil.
local function SideIcon(side)
	local icon;
	if (side <= 2) then
		local line;
		if (side == 1) then
			line = C_SpellBook.GetSpellBookSkillLineInfo(Enum.SpellBookSkillLineIndex.General);
		else
			line = DebindUI.Core.Client.ClassSkillLine();
		end
		icon = line and line.iconID;
	else
		-- One value: SetNormalTexture would take the role and the primary stat after it.
		icon = (select(4, C_SpecializationInfo.GetSpecializationInfo(side - 2)));
	end
	return icon or DebindUI.Core.Constants.QUESTION_MARK_ICON;
end

local function TabOnEnter(tab)
	local L, id = DebindUI.Core.L, tab:GetID();
	GameTooltip:SetOwner(tab, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, LayerNames.TabLabel(id));
	GameTooltip_AddNormalLine(GameTooltip, L[id == 2 and "TAB_DESC_CHARACTER" or "TAB_DESC_SHARED"]);
	GameTooltip_AddBlankLineToTooltip(GameTooltip);
	GameTooltip_AddNormalLine(GameTooltip, L["TAB_LAYERS_TOGETHER"]);
	GameTooltip:Show();
end

-- Read off what was last applied, which is what the reader sees.
local function SideTabOnEnter(sideTab)
	local L, side = DebindUI.Core.L, sideTab:GetID();
	local title = LayerNames.LayerLabel(sideTab.layerTab, side);
	GameTooltip:SetOwner(sideTab, "ANCHOR_RIGHT");
	GameTooltip_SetTitle(GameTooltip, sideTab.offSpec and format(L["INACTIVE_SPEC_LABEL"], title) or title);
	GameTooltip_AddNormalLine(GameTooltip, LayerNames.LayerPath(sideTab.layerTab, side));
	-- With the lines about this layer rather than after the one about every layer. Not in the issue
	-- colour: nothing is wrong, it is only not now.
	if (sideTab.offSpec) then
		GameTooltip_AddNormalLine(GameTooltip, L["INACTIVE_SPEC_DESC"]);
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip);
	GameTooltip_AddNormalLine(GameTooltip, L["TAB_LAYERS_TOGETHER"]);
	GameTooltip:Show();
end

-- The chosen layer tab is disabled by PanelTemplates_SelectTab, so a press is always on the other.
-- A side tab is a CheckButton, which turns its own check over before OnClick; that is put back, and
-- the check moves when the model draws it. `drop(target)` sends what the cursor holds to the layer a tab stands
-- for (Window.lua), target being { tab = id } or { side = id }.
function LayerTabs.Init(layerPanel, dispatch, drop)
	for _, tab in ipairs(layerPanel.Tabs) do
		-- A click and a drop on a tab end on the same layer, whichever runs first: the press moves to the tab's
		-- layer, a drop after it finds that tab standing, and a drop before it has moved there already.
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN);
			dispatch({ type = "PickLayerTab", tab = tab:GetID() });
		end);
		tab:SetScript("OnReceiveDrag", function()
			drop({ tab = tab:GetID() });
		end);
		tab:SetScript("OnEnter", TabOnEnter);
		tab:SetScript("OnLeave", GameTooltip_Hide);
	end
	local count = DebindUI.Core.CharacterSpecLayers();
	for _, sideTab in ipairs(layerPanel.SideTabs) do
		local side = sideTab:GetID();
		if (side <= 2 + count) then
			sideTab:SetNormalTexture(SideIcon(side));
		end
		-- The same holds here as for the tabs: a click and a drop end on the same layer.
		sideTab:SetScript("OnClick", function()
			sideTab:SetChecked(sideTab.checked);
			if (not sideTab.checked) then
				PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN);
				dispatch({ type = "PickSideTab", side = side });
			end
		end);
		sideTab:SetScript("OnReceiveDrag", function()
			drop({ side = side });
		end);
		sideTab:SetScript("OnEnter", SideTabOnEnter);
		sideTab:SetScript("OnLeave", GameTooltip_Hide);
	end
end

local function SameSideTabs(a, b)
	if (a == nil or #a ~= #b) then
		return false;
	end
	for i, entry in ipairs(a) do
		local other = b[i];
		if (entry.side ~= other.side or entry.offSpec ~= other.offSpec or entry.checked ~= other.checked) then
			return false;
		end
	end
	return true;
end

-- Whether a tab is to draw another count than it does, keeping the one it is handed.
local function CountMoved(tab, entry)
	if (tab.count == entry.count and tab.found == entry.found) then
		return false;
	end
	tab.count, tab.found = entry.count, entry.found;
	return true;
end

-- While something narrows the lists the number is how many of the layer's actions still stand, and its
-- colour says so: green where the search finds one of them, grey where none stands or they stand only with a
-- key neighbour it finds. Compared apart from the layout (SameSideTabs), which a count moving alone does not
-- touch.
local function DrawCounts(layerPanel, view)
	for id, entry in ipairs(view.tabs) do
		local tab = layerPanel.Tabs[id];
		if (CountMoved(tab, entry)) then
			-- The tab's text is one string, so only a colour code colours the number alone.
			local text = "(" .. entry.count .. ")";
			if (entry.found ~= nil) then
				text = (entry.found and GREEN_FONT_COLOR or DISABLED_FONT_COLOR):WrapTextInColorCode(text);
			end
			tab:SetText(LayerNames.TabLabel(id) .. " " .. text);
			PanelTemplates_TabResize(tab, 0);
		end
	end
	for _, entry in ipairs(view.sideTabs) do
		local sideTab = layerPanel.SideTabs[entry.side];
		if (CountMoved(sideTab, entry)) then
			local color = HIGHLIGHT_FONT_COLOR;
			if (entry.found ~= nil) then
				color = entry.found and GREEN_FONT_COLOR or DISABLED_FONT_COLOR;
			end
			sideTab.Count:SetText(entry.count);
			sideTab.Count:SetTextColor(color:GetRGB());
		end
	end
end

-- view is Overview.LayerTabsView's. A tab never passed to PanelTemplates_SetTab draws its active and
-- inactive art on top of each other.
function LayerTabs.Apply(layerPanel, view)
	DrawCounts(layerPanel, view);
	local tabMoved = view.layerTab ~= layerPanel.layerTab;
	if (tabMoved) then
		layerPanel.layerTab = view.layerTab;
		PanelTemplates_SetTab(layerPanel, view.layerTab);
	elseif (SameSideTabs(layerPanel.sideTabs, view.sideTabs)) then
		return;
	end
	layerPanel.sideTabs = view.sideTabs;
	local sideTabs = layerPanel.SideTabs;
	for _, sideTab in ipairs(sideTabs) do
		sideTab:Hide();
	end
	local previous;
	for _, entry in ipairs(view.sideTabs) do
		local sideTab = sideTabs[entry.side];
		-- One entry is always checked: PickSideTab refuses a side tab that does not stand, and
		-- PickLayerTab moves to one that does, so the layer stands under a side tab drawn here.
		if (entry.checked) then
			layerPanel.List.HeaderArea.LayerName:SetText(LayerNames.LayerLabel(view.layerTab, entry.side));
		end
		sideTab.layerTab, sideTab.offSpec, sideTab.checked = view.layerTab, entry.offSpec, entry.checked;
		sideTab:GetNormalTexture():SetDesaturated(entry.offSpec);
		sideTab:SetChecked(entry.checked);
		-- Only the first side tab is anchored in the XML. The class's heads the column under the
		-- character tab and takes the first one's place, which stays laid out while hidden. The
		-- off-spec ones stand apart from the rest.
		if (previous) then
			sideTab:ClearAllPoints();
			sideTab:SetPoint("TOP", previous, "BOTTOM", 0, (entry.offSpec and not previous.offSpec) and -40 or -17);
		elseif (sideTab ~= sideTabs[1]) then
			sideTab:ClearAllPoints();
			sideTab:SetPoint("TOP", sideTabs[1], "TOP");
		end
		sideTab:Show();
		previous = sideTab;
	end
end
