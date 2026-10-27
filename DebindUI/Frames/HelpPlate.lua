local _, DebindUI = ...;

-- The help plate: an (i) over each of a panel's two columns, with a balloon on hover. The model says which
-- plate stands (Window.HelpPlate); this lays it over the window and takes it down.
--
-- This is a second copy of Blizzard_HelpPlate, and the reason is taint. That addon keeps one canvas, one balloon
-- and one tile pool for the whole client, and HelpPlate.Show writes its module locals (currentHelpInfo,
-- forTutorial) on the way. Calling it from here would leave our taint on values the map and the spell book read
-- when they raise their own plates, and anything their path reaches after that read carries it. The blocked-action
-- line in the chat frame names the addon that touched the value, which would be us, in somebody else's window.
--
-- The art is still theirs, and none of it is copied: HelpPlateTile, MainHelpPlateButton and the glow box the
-- balloon is built from are virtual templates, so inheriting one makes a frame of our own that draws the same
-- picture. The balloon is the one piece written out again, because HelpPlateTooltip is a named frame and not a
-- template (HelpPlate.xml). Nothing of theirs is called except what works on the frame it is handed and reads no
-- module local of theirs (Blizzard_HelpPlate.lua): HelpPlateTileMixin.OnEnter/OnLeave on our tile, the Reset and
-- AnimateOut that HelpPlateButtonMixin gives our tile's button, and HelpPlateTooltipMixin:Init on our balloon.
-- Their tutorial path (an (i) pulsing for a reader who has never opened a window) is not here: ours opens when
-- the (?) is pressed and at no other time.
local HelpPlate = {};
DebindUI.HelpPlate = HelpPlate;

-- What each plate points at, by the key the model names (Window.PANELS with helpPlate set): the frame of the
-- window to light, the side its balloon opens to and the text (an L key). A balloon opens to the outside of
-- its own column: opened inward, a box 220 wide would cover the next column and half of what is being
-- explained would be hidden while it is read.
local SECTIONS = {
	overview = {
		{ frame = function(window) return window.Overview.ResultPanel; end, direction = "LEFT", text = "OVERVIEW_HELP_RESULT" },
		{ frame = function(window) return window.Overview.LayerPanel.List; end, direction = "RIGHT", text = "OVERVIEW_HELP_LAYER" },
	},
	switches = {
		{ frame = function(window) return window.Switches.List; end, direction = "LEFT", text = "SWITCHES_HELP_LIST" },
		{ frame = function(window) return window.Switches.Detail; end, direction = "RIGHT", text = "SWITCHES_HELP_DETAIL" },
	},
};

HelpPlate.SECTIONS = SECTIONS;

-- The title strip stays outside the plate. The canvas takes the mouse over everything it covers and hands
-- nothing through, so a plate that started at the window's top edge would leave the window impossible to drag
-- and to close while it was up. The close button is 24 tall in the corner (UIPanelCloseButtonDefaultAnchors) and
-- the strip the window is dragged by (TitleContainer) 20, so 26 clears both. It also clears the (?), which has to
-- stay pressable to put the plate away: MainHelpPlateButton insets its hit rectangle by 20 on every side, so
-- that is the middle 24 x 24 of its 64, and the button is anchored 20 above the window's top edge, which puts the
-- rectangle between the top edge and 24 below it.
local TOP_INSET = 26;

local BUTTON_SIZE = 46;

-- The key of the plate last applied, nil for none. The model decides; this is only what the frames were last
-- left showing, so that a draw with the same value writes nothing.
local applied = nil;
local tiles = {};

local function GetTile(index)
	local tile = tiles[index];
	if (not tile) then
		tile = CreateFrame("Frame", nil, DebindUIHelpPlateCanvas, "HelpPlateTile");
		tiles[index] = tile;
	end
	return tile;
end

local function ShowTooltip(anchorTo, text, direction)
	DebindUIHelpPlateTooltip:Init(anchorTo, text, direction);
end

local function HideTooltip()
	DebindUIHelpPlateTooltip:Hide();
end

-- The (?) of a panel. The template's OnEnter, OnLeave and OnHide are replaced and not kept:
-- MainHelpPlateButtonMixin puts up and takes down the client's single shared balloon, which is what this file
-- stays out of. OnMouseDown and OnMouseUp only nudge the (i) a pixel and play the click, and stay. The plate
-- is not raised or taken down by the button showing or hiding: the model says which stands. `getStore` is asked
-- when the button is pressed, since a panel is handed its store after it loads.
function HelpPlate.WireButton(button, getStore)
	button:SetScript("OnClick", function()
		getStore():Dispatch({ type = "ToggleHelpPlate" });
	end);
	button:SetScript("OnEnter", function()
		-- No fallback to MAIN_HELP_BUTTON_TOOLTIP: the text is the template's KeyValue, and one that went missing is
		-- to show up in the kit (the balloon case compares it) and not be papered over here.
		ShowTooltip(button, button.mainHelpPlateButtonTooltipText, "RIGHT");
	end);
	button:SetScript("OnLeave", HideTooltip);
	button:SetScript("OnHide", HideTooltip);
end

-- Everything down at once, and the tiles put back as Show expects to find them. Button:Reset stops the slide
-- and drops the OnFinished a fly-out left on it, so the next Show starts from a button at full alpha in its
-- own place and no stale callback fires into a plate that has already gone. OnLeave puts the box back as it is
-- with the cursor away, so the next plate starts at rest however the last one was left: hidden under the
-- cursor, or entered with no leave after it.
local function FinalizeHide()
	for _, tile in ipairs(tiles) do
		HelpPlateTileMixin.OnLeave(tile);
		tile.Button:Reset();
		tile.Button:Hide();
		tile:Hide();
	end
	DebindUIHelpPlateCanvas:Hide();
	HideTooltip();
end

-- Every rectangle is measured here, as the plate goes up. The window changes with the panel and the reader
-- moves it about the screen, so coordinates kept from an earlier plate would point at empty air. The canvas
-- hangs off UIParent and not off the window, so what is measured on the window is carried into the canvas's
-- scale first (Blizzard_SpellBookFrameTutorials.lua does the same sum for the same reason).
local function Show(window, key)
	local sections = SECTIONS[key];
	if (sections == nil) then
		error("DebindUI: a help plate for " .. tostring(key) .. ", which has no sections", 0);
	end
	local L = DebindUI.Core.L;
	local canvas = DebindUIHelpPlateCanvas;
	-- Cleared through the finalizer and not through Hide: a fly-out from the last plate may still be in the
	-- air, and it would land on this one.
	FinalizeHide();

	local relativeScale = window:GetEffectiveScale() / canvas:GetEffectiveScale();
	local left = window:GetLeft() * relativeScale;
	local top = window:GetTop() * relativeScale - TOP_INSET;

	for index, section in ipairs(sections) do
		local frame = section.frame(window);
		local x = frame:GetLeft() * relativeScale - left;
		local y = frame:GetTop() * relativeScale - top;
		local width = frame:GetWidth() * relativeScale;
		local height = frame:GetHeight() * relativeScale;
		local text = L[section.text];
		local direction = section.direction;

		local tile = GetTile(index);
		tile:ClearAllPoints();
		tile:SetSize(width, height);
		tile:SetPoint("TOPLEFT", x, y);
		-- The template's own handlers light the box; these add the balloon. Set and not hooked, since what they
		-- read changes from one plate to the next.
		tile:SetScript("OnEnter", function()
			HelpPlateTileMixin.OnEnter(tile);
			ShowTooltip(tile.Button, text, direction);
		end);
		tile:SetScript("OnLeave", function()
			HelpPlateTileMixin.OnLeave(tile);
			HideTooltip();
		end);
		tile:Show();

		-- The point is set before the show: the button's OnShow slides it in from where its point says.
		tile.Button:ClearAllPoints();
		tile.Button:SetPoint("TOPLEFT", canvas, "TOPLEFT", x + (width - BUTTON_SIZE) / 2, y - (height - BUTTON_SIZE) / 2);
		tile.Button:Show();
	end

	canvas:ClearAllPoints();
	canvas:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -TOP_INSET);
	canvas:SetSize(window:GetWidth() * relativeScale, window:GetHeight() * relativeScale - TOP_INSET);
	canvas:Show();
end

-- Each (i) flies back to the canvas's corner and fades as it goes (HelpPlateButtonMixin:AnimateOut, 0.3s), the
-- way it arrived played backwards; the yellow boxes and the canvas stay until the last one lands.
local function FlyOut()
	local flying = 0;
	for _, tile in ipairs(tiles) do
		if (tile:IsShown()) then
			flying = flying + 1;
			tile.Button:AnimateOut(function(button)
				button:Hide();
				flying = flying - 1;
				if (flying == 0) then
					FinalizeHide();
				end
			end);
		end
	end
	if (flying == 0) then
		FinalizeHide();
	end
end

-- Down on the spot, with no fly-out: for a window the client took down, whose canvas would otherwise stay over
-- the screen (it is not the window's child) until the model's close arrives.
function HelpPlate.HideNow()
	FinalizeHide();
	applied = nil;
end

-- The last step of the window's draw. `key` is the plate that stands, nil for none; window is the one the
-- plate is laid over, with its panels already shown or hidden (DebindUIWindowMixin:Apply).
--
-- The fly-out is for a plate a person took away: it was up, it is not now, and the window is still up on
-- the panel it was for. A plate that goes with its panel or its window is not being dismissed but carried off
-- screen, and an (i) flying across what the reader has already left would animate nothing they look at.
function HelpPlate.Apply(window, view)
	local key = view.helpPlate;
	-- A close reaches HideNow through HideAsApplied (the window's Apply, or the client's own hide) before this
	-- runs, so a fly-out still in the air when the window goes is already down here, and nothing is left for
	-- the same key to skip.
	if (key == applied) then
		return;
	end
	local was = applied;
	applied = key;
	if (key ~= nil) then
		Show(window, key);
	elseif (view.shown and view.panel == was) then
		FlyOut();
	else
		FinalizeHide();
	end
end
