local _, DebindUI = ...;

local Constants = DebindUI.Core.Constants;

-- What only the window keeps, in DebindUI's own saved variable `DebindUIVars2`: the tips somebody closed and
-- the spells added by id, and whatever else the window comes to remember. It came out of the core's
-- `DebindUIVars` (declared by Debind, which no build after this one makes; Debind only reads it once, here),
-- so that the window and what it saves can leave the core together.
--
-- Not raised by the ladder. When its shape changes, UI_VARS_VERSION goes up and everything but `tipsSeen` and
-- `userSpells` is dropped: what is lost is a position and a filter, while a closed tip coming back or a spell
-- the reader typed in going missing is a loss they would notice. A newer version is dropped the same way,
-- since this build cannot read that shape.
local KEPT = { "tipsSeen", "userSpells" };

-- `saved` is the table DebindUIVars2 held, `old` the core's DebindUIVars (either may be nil or anything). The
-- kept keys of `old` are added to `saved`'s and nothing is taken from either: two builds can have written
-- either in turn, and a spell somebody typed in is not one to choose between.
function DebindUI.PrepareUIVars(saved, old)
	local vars = type(saved) == "table" and saved or {};
	if (vars.version ~= Constants.UI_VARS_VERSION) then
		local kept = {};
		for _, key in ipairs(KEPT) do
			kept[key] = type(vars[key]) == "table" and vars[key] or nil;
		end
		wipe(vars);
		for key, value in pairs(kept) do
			vars[key] = value;
		end
		vars.version = Constants.UI_VARS_VERSION;
	end
	if (type(old) == "table") then
		for _, key in ipairs(KEPT) do
			if (type(old[key]) == "table") then
				vars[key] = vars[key] or {};
				for item, value in pairs(old[key]) do
					if (vars[key][item] == nil) then
						vars[key][item] = value;
					end
				end
			end
		end
	end
	return vars;
end

-- Makes DebindUIVars2 what PrepareUIVars answers and clears DebindUIVars, so that the carry happens once. A
-- DebindUIVars that is not there is not made: the core makes none either. Once is enough because the core's
-- InitDB runs once, at the ADDON_LOADED of Debind, and DebindUI is loaded only after it (it takes the door
-- Debind hands it and asserts without): nothing writes DebindUIVars again after this reads it.
function DebindUI.TakeUIVars()
	local vars = DebindUI.PrepareUIVars(_G.DebindUIVars2, _G.DebindUIVars);
	_G.DebindUIVars2 = vars;
	if (_G.DebindUIVars ~= nil) then
		_G.DebindUIVars = nil;
	end
	return vars;
end

-- The client hands an addon its saved variables just before its ADDON_LOADED, after its files have run and
-- its frames have loaded (an XML OnLoad included). A table taken before that is thrown away when they arrive,
-- and so is everything written to it, the carry from DebindUIVars with it. So nothing is taken at load: the
-- event takes them (OnAddonLoaded), and a read before it is an error and not a table that is lost.
function DebindUI.OnAddonLoaded(addonName)
	if (addonName == "DebindUI") then
		DebindUI.uiVars = DebindUI.TakeUIVars();
	end
end

function DebindUI.GetUIVars()
	if (DebindUI.uiVars == nil) then
		error("DebindUI: the saved variables were read before DebindUI's ADDON_LOADED", 2);
	end
	return DebindUI.uiVars;
end

local eventFrame = CreateFrame("Frame");
eventFrame:RegisterEvent("ADDON_LOADED");
eventFrame:SetScript("OnEvent", function(self, _, addonName)
	if (addonName == "DebindUI") then
		self:UnregisterEvent("ADDON_LOADED");
		DebindUI.OnAddonLoaded(addonName);
	end
end);

-- The spells the reader added by id: `userSpells` is [spellID] = true, account wide, each stored as it was
-- typed (neither climbed to a base spell nor folded to a first rank).
function DebindUI.UserSpells()
	return DebindUI.GetUIVars().userSpells or {};
end

local function CheckSpellID(spellID)
	if (type(spellID) ~= "number") then
		error("DebindUI: a spell id that is " .. tostring(spellID), 3);
	end
end

function DebindUI.AddUserSpell(spellID)
	CheckSpellID(spellID);
	local vars = DebindUI.GetUIVars();
	vars.userSpells = vars.userSpells or {};
	vars.userSpells[spellID] = true;
end

function DebindUI.RemoveUserSpell(spellID)
	CheckSpellID(spellID);
	local spells = DebindUI.GetUIVars().userSpells;
	if (spells) then
		spells[spellID] = nil;
	end
end
