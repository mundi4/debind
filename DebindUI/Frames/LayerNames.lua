local _, DebindUI = ...;

local LayerNames = {};
DebindUI.LayerNames = LayerNames;

function LayerNames.TabLabel(tab)
	if (tab == 1) then
		return DebindUI.Core.L["SHARED_BINDINGS"];
	end
	return DebindUI.Core.GetUnitFullName("player");
end

function LayerNames.SideLabel(side)
	if (side == 1) then
		return DebindUI.Core.L["GENERAL"];
	elseif (side == 2) then
		return (UnitClass("player"));
	end
	local _, specName = C_SpecializationInfo.GetSpecializationInfo(side - 2);
	return specName;
end

-- Named by what sets it apart: General, Mage, Mage / Arcane, Oreo, Oreo / Balance. An account
-- specialization is named under its class because Restoration, Holy, Protection and Frost are each
-- two classes' name.
function LayerNames.LayerLabel(tab, side)
	if (side <= 2) then
		return tab == 2 and LayerNames.TabLabel(2) or LayerNames.SideLabel(side);
	end
	return format(DebindUI.Core.L["ORDER_LAYER_LABEL"], tab == 2 and LayerNames.TabLabel(2) or LayerNames.SideLabel(2),
		LayerNames.SideLabel(side));
end

-- The label of a layer by where it is stored rather than by the tabs of this character, in the colours the
-- Storage panel and the Switches panel draw it in: the account's General in the account colour, anything else
-- in its class's (ClassColor, grey for a class nobody plays here). Named by what sets it apart, as LayerLabel
-- names this character's: General, Mage, Mage / Arcane, Oreo, Oreo / Balance.
--
--   scope      "general", "class" (the account's cell of `class`) or "character" (a character's).
--   class      the cell's class key; nil for General, and for a key that is no class (`RecordClass`).
--   spec       0 for the class as a whole, else the specialization index.
--   ownerName  the character's name for a character's cell, as the caller writes it.
--
-- Nil for a specialization number the class has no name for: the caller says it has nowhere to go.
function LayerNames.CellLabel(scope, class, spec, ownerName)
	local ActionText = DebindUI.ActionText;
	if (scope == "general") then
		return ActionText.ACCOUNT_COLOR:WrapTextInColorCode(DebindUI.Core.L["GENERAL"]);
	end
	local color = ActionText.ClassColor(class);
	local first = color:WrapTextInColorCode(scope == "character" and ownerName or DebindUI.ClassName(class));
	if (spec == 0) then
		return first;
	end
	local specName = DebindUI.Core.SpecNameForClass(class, spec);
	if (not specName) then
		return nil;
	end
	return format(DebindUI.Core.L["ORDER_LAYER_LABEL"], first, color:WrapTextInColorCode(specName));
end

-- What a row of the Storage panel's Switches tab is called: the cell it came from (the model's row), by
-- CellLabel's names. **A specialization the client has no name for is called by its number** (owner, 2026-10-14),
-- which is what the cell is stored under: every one of a class nobody plays here is.
--
-- **A character's cell is the character's name alone, a class nobody plays here included** (owner, 2026-10-27):
-- grey "Mate", where the Actions tab heads that character's actions of the class "Mate / Death Knight". A row is
-- where it came from and a header where it lands (`importing-switches-row-by-row.md` 2-4), and a character has one
-- class, so its rows are not told apart by one.
--
-- **The realm only `withRealm`, which is the row's tooltip.** The row's width is fixed and a realm's length is not,
-- and what gets cut is the end, the specialization, which is what tells one character's rows apart.
function LayerNames.SourceLabel(row, withRealm)
	local L = DebindUI.Core.L;
	local owner = row.scope == "character"
		and LayerNames.CharacterName(row.ownerName, withRealm and row.ownerRealm or nil, row.ownerKey) or nil;
	local label = LayerNames.CellLabel(row.scope, row.class, row.spec, owner);
	if (label) then
		return label;
	end
	return format(L["ORDER_LAYER_LABEL"], LayerNames.CellLabel(row.scope, row.class, 0, owner),
		DebindUI.ActionText.ClassColor(row.class):WrapTextInColorCode(SPECIALIZATION .. " " .. row.spec));
end

-- A character's name, with its realm only where that is not this one: what `Ambiguate(full, "none")` does, and
-- the client's way everywhere it names a player. The realm is joined by `FULL_PLAYER_NAME`, which every locale
-- has. Where a string named nobody it is the key it keyed the character by, which the caller has made plain.
function LayerNames.CharacterName(name, realm, key)
	if (name == nil) then
		return format(DebindUI.Core.L["STORAGE_ADD_CHARACTER_UNNAMED"], key);
	end
	if (realm == nil or realm == "" or realm == GetNormalizedRealmName()) then
		return name;
	end
	return format(FULL_PLAYER_NAME, name, realm);
end

-- What a header of the Storage panel is called (the model's header record): the layer it is put in; for the cells
-- of a class nobody plays here, which have none, that class (CellLabel's account name for it); and for the other
-- cells with no layer to go to, the words for that. Under the character's name where it is one's.
function LayerNames.BucketLabel(bucket)
	local L = DebindUI.Core.L;
	local owner = bucket.ownerKind ~= "account" and LayerNames.CharacterName(bucket.ownerName, bucket.ownerRealm, bucket.ownerKey) or nil;
	if (bucket.kind == "layer") then
		-- A name the client has no word for is a header the core would have put with the cells that have no layer.
		return LayerNames.CellLabel(bucket.scope, bucket.class, bucket.spec, owner);
	end
	local text;
	if (bucket.kind == "unknown") then
		text = LayerNames.CellLabel("class", bucket.class, 0);
	else
		text = L["STORAGE_PREVIEW_ELSEWHERE"];
	end
	return owner and format(L["ORDER_LAYER_LABEL"], owner, text) or text;
end

-- A side tab stands in a column that does not say which layer tab it hangs off, so the line says it.
-- The character's layers already name the character in their title and say whose they are instead.
function LayerNames.LayerPath(tab, side)
	local L = DebindUI.Core.L;
	if (tab == 2) then
		return side == 2 and L["LAYER_PATH_CHARACTER"] or format(L["LAYER_PATH_CHARACTER_SPEC"], LayerNames.SideLabel(side));
	end
	local tabLabel, sideLabel = LayerNames.TabLabel(1), LayerNames.SideLabel(math.min(side, 2));
	-- ruRU calls the account tab and its General side tab the same word ("Obshchie").
	local path = tabLabel == sideLabel and tabLabel or format(L["LAYER_PATH"], tabLabel, sideLabel);
	if (side > 2) then
		path = format(L["LAYER_PATH"], path, LayerNames.SideLabel(side));
	end
	return path;
end
