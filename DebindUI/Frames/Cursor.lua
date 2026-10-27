local _, DebindUI = ...;

-- What the cursor holds, as the entry ({ type, value }) the layer list's drop makes an action of. The cursor is
-- the client's and not the model's, so it is asked here, once, by the frame that receives the drop, and what it
-- answered travels with the command (DropAction). Asked every time: a copy kept beside it drifts from what the
-- client holds.
--
-- A thing the cursor holds that no action can be made of answers nil, and so does an empty cursor.
local Cursor = {};
DebindUI.Cursor = Cursor;

local Constants = DebindUI.Core.Constants;

-- The cursor of a random favourite mount carries this id, and an action carries 0 for it: the core reads 0 as
-- "a random favourite mount" (ActionNames.lua names it by 150544, the catalog's row has value 0).
local RANDOM_FAVORITE_MOUNT_CURSOR_ID = 268435455;

function Cursor.Entry()
	local cursorType, info1, _, info3 = GetCursorInfo();
	if (cursorType == "spell") then
		local spellID = info3 and DebindUI.Core.ClimbBaseSpell(info3);
		if (spellID) then
			return { type = Constants.SPELL, value = spellID };
		end
	elseif (cursorType == "macro") then
		-- The cursor carries a slot number, and an action may only carry a name: a slot is a position in a
		-- name-ordered list, so storing it would bind whatever later comes to sit there, with nothing marked
		-- because nothing broke. No name means the macro is gone since it was picked up, and the drop is refused.
		local name = GetMacroInfo(info1);
		if (name) then
			return { type = Constants.MACRO, value = name };
		end
	elseif (cursorType == "item") then
		return { type = Constants.ITEM, value = info1 };
	elseif (cursorType == "mount") then
		return { type = Constants.MOUNT, value = info1 == RANDOM_FAVORITE_MOUNT_CURSOR_ID and 0 or info1 };
	elseif (cursorType == "flyout") then
		-- A flyout slot already on an action bar.
		return { type = Constants.FLYOUT, value = info1 };
	end
	return nil;
end
