local _, DebindUI = ...;

-- The icon of a custom macro whose stored one is the question mark, worked out of its body as the client
-- does for a macro of its own (Constants.QUESTION_MARK_ICON).
--
-- **The body is read here and never put into a macro slot**, as 4.2 did to have the client answer. That
-- needs a free slot and no fight, and making a macro sends UPDATE_MACROS, on which the core rebuilds and
-- this window draws again.
--
-- It stands outside Model/, which may not read the client, and is asked only where an icon is drawn: a
-- search or a sort asks NameAndIconForAction, which reads no body.
local MacroIcons = {};
DebindUI.MacroIcons = MacroIcons;

local Core = DebindUI.Core;
local Constants = Core.Constants;

-- The commands that name a spell or an item, by the client's own strings for them, which a locale adds its
-- own to.
local COMMANDS = {};
for _, name in ipairs({ "CAST", "USE", "CASTSEQUENCE", "CASTRANDOM", "USERANDOM" }) do
	local i = 1;
	local slash = _G["SLASH_" .. name .. i];
	while (slash) do
		COMMANDS[strlower(slash)] = name;
		i = i + 1;
		slash = _G["SLASH_" .. name .. i];
	end
end

local SHOW_COMMANDS = { ["#show"] = true, ["#showtooltip"] = true };
local LIST_COMMANDS = { CASTSEQUENCE = true, CASTRANDOM = true, USERANDOM = true };

-- The spell or item a clause names, its conditions already off, or nil. Of a list it is the first: which one
-- a sequence stands at is kept in the client's own tables (QueryCastSequence), which are left alone.
local function NameIn(command, clause)
	if (command == "CASTSEQUENCE") then
		clause = clause:gsub("^%s*reset=%S+", "");
	end
	if (LIST_COMMANDS[command]) then
		clause = clause:match("[^,%s][^,]*") or "";
	end
	-- `!` only keeps a press from toggling the spell off.
	local name = strtrim((strtrim(clause):gsub("^!", "")));
	return name ~= "" and name or nil;
end

-- The first name the line has once its conditions are set aside.
local function FirstNameWritten(command, text)
	for clause in text:gmatch("[^;]+") do
		local count;
		repeat
			clause, count = clause:gsub("^%s*%[[^%]]*%]", "");
		until (count == 0);
		local name = NameIn(command, clause);
		if (name) then
			return name;
		end
	end
	return nil;
end

-- { name, itemFirst }, or false for a body that names nothing. The first line whose conditions hold decides,
-- and a #showtooltip or #show that names something stands ahead of every other line.
--
-- **Where no line's conditions hold it is the first name written**, not the question mark the client would
-- show: the icon tells one row from another, and `[@mouseover,help]` holds for nobody while the reader looks
-- at the window. A unit of ours (`@unitframe`) is one the client does not know and never holds either.
local function Choose(body)
	local held, written;
	for line in body:gmatch("[^\r\n]+") do
		local word, text = line:match("^%s*([/#][^%s%[]+)(.*)$");
		word = word and strlower(word);
		local isShow = word ~= nil and SHOW_COMMANDS[word] == true;
		local command = word and COMMANDS[word];
		if (isShow or command) then
			-- The handlers' own order (SlashCommands.lua, CastSequenceManager.lua): only /cast prefers a spell.
			local itemFirst = not isShow and command ~= "CAST";
			local answer = SecureCmdOptionParse(Core.WithoutSwitchConditions(text));
			local name = answer and NameIn(command, answer);
			if (name and isShow) then
				return { name = name, itemFirst = itemFirst };
			elseif (name and not held) then
				held = { name = name, itemFirst = itemFirst };
			end
			local first = not written and FirstNameWritten(command, text);
			if (first) then
				written = { name = first, itemFirst = itemFirst };
			end
		end
	end
	return held or written or false;
end

-- As a spell row draws it first, which follows a talent's override. That index holds bare names, so a
-- `Name(Subtext)`, which is how a conversion writes one, is asked without its subtext as well; a spell this
-- specialization cannot obtain is the client's to answer.
local function SpellIcon(name)
	for _, spelling in ipairs({ name, (name:gsub("%s*%b()$", "")) }) do
		local _, icon = Core.NameAndIconForAction({ type = Constants.SPELL, value = spelling });
		if (icon ~= Constants.QUESTION_MARK_ICON) then
			return icon;
		end
	end
	local _, icon = Core.GetSpellNameAndIconID(name);
	return icon;
end

local function ItemIcon(name)
	local id = name:match("^item:(%d+)");
	return C_Item.GetItemIconByID(id and tonumber(id) or name);
end

local function IconOf(choice)
	local name = choice.name;
	-- A bare number is an equipment slot (SecureCmdItemParse).
	local slot = name:match("^%d+$") and tonumber(name);
	if (slot and slot >= INVSLOT_FIRST_EQUIPPED and slot <= INVSLOT_LAST_EQUIPPED) then
		local _, icon = Core.NameAndIconForAction({ type = Constants.USESLOT, value = slot });
		return icon;
	end
	if (choice.itemFirst) then
		return ItemIcon(name) or SpellIcon(name);
	end
	return SpellIcon(name) or ItemIcon(name);
end

-- **What is kept is the name a body chose and not its icon**: a talent's override and a worn trinket are
-- asked again at each draw, on events the window hears for its spell and slot rows. The choice stays until
-- the window closes, since a body with an option the client does not know may have it write to chat each
-- time the conditions are asked.
local chosen = {};

-- NameAndIconForAction's name and icon, for a place that draws the icon.
function MacroIcons.NameAndIcon(action)
	local name, icon = Core.NameAndIconForAction(action);
	local body = action.value;
	if (action.type == Constants.MACROTEXT and icon == Constants.QUESTION_MARK_ICON and type(body) == "string") then
		if (chosen[body] == nil) then
			chosen[body] = Choose(body);
		end
		icon = chosen[body] and IconOf(chosen[body]) or icon;
	end
	return name, icon;
end

function MacroIcons.Forget()
	wipe(chosen);
end
