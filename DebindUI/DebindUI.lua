local _, DebindUI = ...;

-- Debind puts the door (Debind/UI.lua) on _G only while LoadAddOn runs (LoadUIAddOn in
-- Debind/Public.lua), so this file loads first and the frames' OnLoad can read it. DebindUI reaches
-- the core through that table and is never given anything else of it.
DebindUI.Core = assert(_G.DebindUIDoor, "DebindUI: loaded without the door Debind hands it");

-- Debugging only: a chat tab of its own for the new window's output while it is being built. It
-- opens a tab in the user's chat settings, so it goes before DebindUI ships.
local CHAT_WINDOW_NAME = "Debind";

local function FindOrOpenChatFrame()
	for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
		-- A closed window keeps its name, but its slot is free and FCF_OpenNewWindow hands it to the
		-- next window opened under any name.
		if (GetChatWindowInfo(i) == CHAT_WINDOW_NAME and FCF_IsChatWindowIndexActive(i)) then
			return FCF_GetChatFrameByID(i);
		end
	end
	-- noDefaultChannels: the window carries Debind's output, not Say/Guild/Party.
	return FCF_OpenNewWindow(CHAT_WINDOW_NAME, true);
end

-- nil when every chat window slot is taken.
local chatFrame = FindOrOpenChatFrame();
DebindUI.CHAT_FRAME_NAME = chatFrame and chatFrame:GetName();

function DebindUI.PrintMessage(text, r, g, b)
	local frame = DebindUI.CHAT_FRAME_NAME and _G[DebindUI.CHAT_FRAME_NAME] or DEFAULT_CHAT_FRAME;
	frame:AddMessage(text, r, g, b);
end
