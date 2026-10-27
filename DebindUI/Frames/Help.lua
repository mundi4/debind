local _, DebindUI = ...;

-- The help window drawn: the page Views.Help says is up, the picker and the back button, and where the page
-- is scrolled to. Which page, the pages behind it and the place on it are the model's (Model/Help.lua).
DebindUIHelpMixin = {};

local INDENT = 20;
local MARKER_GAP = 4;
-- U+2022, spelled in bytes: a source file takes no non-ASCII character.
local BULLET = "\226\128\162";

-- Asked for when a page is drawn and not built at load: a font object named here would be a global this file
-- reads before the client has made it.
local BODY_FONTS;
local function BodyFont(kind)
	if (not BODY_FONTS) then
		BODY_FONTS = {
			heading = GameFontHighlightMedium,
			note = GameFontDisable,
		};
	end
	return BODY_FONTS[kind] or GameFontNormal;
end

local function GapBefore(previous, block)
	if (not previous) then
		return 0;
	elseif (block.kind == "heading") then
		return 16;
	elseif (previous.kind == "heading") then
		return 6;
	elseif (previous.kind == "item" and block.kind == "item") then
		return 4;
	end
	return 10;
end

function DebindUIHelpMixin:OnLoad()
	self:SetTitle(DebindUI.Core.L["ADDON_NAME"]);
	-- ESC and the game menu close it through the client's sweep of this list (OnHide sends CloseHelp).
	tinsert(UISpecialFrames, self:GetName());

	local scrollFrame = self.ScrollFrame;
	self.Dropdown:SetPoint("RIGHT", scrollFrame.ScrollBar, "RIGHT");
	-- Every scroll, so that the model holds the place a Back returns to. Hooked and not set: the scroll bar's
	-- wiring (ScrollUtil.InitScrollFrameWithScrollBar) owns the script.
	scrollFrame:HookScript("OnVerticalScroll", function(_, offset)
		-- The draw moves it itself, and a command sent from inside a draw is an error.
		if (not self.applying) then
			self.store:Dispatch({ type = "ScrollHelp", offset = offset });
		end
	end);
	scrollFrame.Content:SetScript("OnHyperlinkClick", function(_, link)
		self:OnHyperlinkClick(link);
	end);

	self.BackButton:SetOnClickHandler(function()
		self.store:Dispatch({ type = "HelpBack" });
	end);
	self.BackButton:SetEnabledState(false);

	self.bodyStrings = {};
	self.Dropdown:SetupMenu(function(_, root)
		for _, row in ipairs(self.menu or {}) do
			if (row.title) then
				root:CreateTitle(row.title);
			elseif (row.divider) then
				root:CreateDivider();
			else
				root:CreateRadio(row.text, function()
					return self.topic == row.name;
				end, function()
					self.store:Dispatch({ type = "ShowHelp", name = row.name });
				end);
			end
		end
	end);
end

-- The window is subscribed for good, since a hidden window cannot open itself (the same reason the main
-- window is).
function DebindUIHelpMixin:Bind(store)
	local Views = DebindUI.Views;
	self.store = store;
	store:Subscribe(self, Views.Help.nodes, function(model)
		self:Apply(Views.Help.View(model));
	end);
end

-- A link in a page, as written: debind:help:<page>. The text shown is the translated string with its colour
-- in it and decides nothing.
function DebindUIHelpMixin:OnHyperlinkClick(link)
	local name = link and link:match("^debind:help:(.+)$");
	if (name) then
		self.store:Dispatch({ type = "ShowHelp", name = name });
	end
end

local function AcquireFontString(self, index)
	local fontString = self.bodyStrings[index];
	if (not fontString) then
		fontString = self.ScrollFrame.Content:CreateFontString(nil, "ARTWORK");
		fontString:SetJustifyV("TOP");
		fontString:SetWordWrap(true);
		self.bodyStrings[index] = fontString;
	end
	fontString:ClearAllPoints();
	fontString:Show();
	return fontString;
end

-- A page laid out: each block a FontString of its own, and an item's marker a second one, so that a wrapped
-- line stands under the item's text and not under its number. The body is GameFontNormal, gold: in
-- GameFontHighlight it would be HIGHLIGHT_FONT_COLOR, and every word a page picks out in that colour would
-- stop standing out. The content frame's height is set here (see Help.xml).
local function Layout(self, view)
	local content = self.ScrollFrame.Content;
	local title = content.Title;
	title:SetText(view.title);

	local width = content:GetWidth();
	local used, y, previous = 0, title:GetStringHeight() + 12, nil;
	for _, block in ipairs(view.blocks) do
		y = y + GapBefore(previous, block);

		local x = 0;
		if (block.kind == "item") then
			x = block.level * INDENT;
			used = used + 1;
			local marker = AcquireFontString(self, used);
			marker:SetFontObject(GameFontNormal);
			marker:SetJustifyH("RIGHT");
			marker:SetWidth(INDENT);
			marker:SetText(block.marker == "-" and BULLET or block.marker);
			marker:SetPoint("TOPLEFT", x, -y);
			x = x + INDENT + MARKER_GAP;
		end

		used = used + 1;
		local fontString = AcquireFontString(self, used);
		fontString:SetFontObject(BodyFont(block.kind));
		fontString:SetJustifyH("LEFT");
		fontString:SetWidth(width - x);
		fontString:SetText(block.text);
		fontString:SetPoint("TOPLEFT", x, -y);

		y = y + fontString:GetStringHeight();
		previous = block;
	end

	for i = used + 1, #self.bodyStrings do
		self.bodyStrings[i]:Hide();
	end
	content:SetHeight(math.max(1, y));
	-- The range is measured again before a place is put inside it, or the place is cut to the previous page's.
	self.ScrollFrame:UpdateScrollChildRect();
end

-- Compared with what was last applied and not with IsShown: the model decides, the frame is not asked.
function DebindUIHelpMixin:Apply(view)
	if (not view.shown) then
		if (self.up) then
			self.up = false;
			-- The hide is ours; OnHide takes any other for the client's and tells the model.
			self.hiding = true;
			self:Hide();
			self.hiding = nil;
		end
		return;
	end

	self.applying = true;
	if (view.blocks ~= self.blocks) then
		self.blocks = view.blocks;
		Layout(self, view);
	end
	if (view.menu ~= self.menu or view.topic ~= self.topic) then
		self.menu = view.menu;
		self.topic = view.topic;
		-- The picker marks the page that is up, which a page opened from a link or from outside moves
		-- without the picker being touched.
		self.Dropdown:GenerateMenu();
	end
	self.BackButton:SetEnabledState(view.canGoBack);
	local scrollFrame = self.ScrollFrame;
	-- The range is read before the first Show, and that is right: a place other than 0 comes only from a Back,
	-- which the shown frame sent, and a hide the client made reaches the model (CloseHelp) in the handler step
	-- of the flush ahead of any draw (Store:Flush), so no draw puts a place on a frame that is down.
	--
	-- A place past the end of the page (a Back to a longer page's, or one the model keeps from before the
	-- page was measured) is the end: the place compared is the cut one, or it would be put again at every draw.
	local place = math.min(view.scroll, scrollFrame:GetVerticalScrollRange());
	if (place ~= scrollFrame:GetVerticalScroll()) then
		scrollFrame:SetVerticalScroll(place);
	end
	self.applying = nil;

	if (not self.up) then
		self.up = true;
		self:Show();
		self:Raise();
	end

	self:MarkChangelogIfOnScreen();
end

-- **Raised once the page is on screen, and not when the request came or when it is closed.** The client's
-- sweep of UISpecialFrames can take the window down on the way out of a loading screen, and a number raised
-- before that is a page the reader never gets (showing-the-changelog-on-login.md). IsVisible and not
-- IsShown: a window shown under a hidden parent (UIParent hidden) is not on screen. A page the reader
-- opened from the picker is read as well as one the login put up.
--
-- Asked at the end of a draw and at OnShow: whether it is visible changes with no draw when the parent
-- shows again, and the client runs a child's OnShow inside that Show.
function DebindUIHelpMixin:MarkChangelogIfOnScreen()
	if (self.topic == DebindUI.Help.CHANGELOG and self:IsVisible()) then
		DebindUI.Core.MarkChangelogSeen();
	end
end

function DebindUIHelpMixin:OnShow()
	self:MarkChangelogIfOnScreen();
end

-- A hide that was not the draw's: ESC, the game menu, or another window's sweep of UISpecialFrames. The
-- page goes down with the window. A frame that is still shown was hidden through its parent (UIParent in
-- Alt-Z) and is no close.
function DebindUIHelpMixin:OnHide()
	if (self.hiding or self:IsShown()) then
		return;
	end
	self.up = false;
	self.store:Dispatch({ type = "CloseHelp" });
end
