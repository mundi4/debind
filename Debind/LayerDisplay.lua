local _, DebindPrivate = ...;

--- **What a layer is called, and the picture that stands for it.**
---
--- Five layers, and every one of them is named to the reader out of the words the client already
--- has: the character's name, the class, the specialization. Nothing here invents a word
--- (`writing-user-facing-text.md`).
---
--- **The tab coordinates go in and out of here, and nothing further.** Which tab is open is the
--- overview window's business and stays there (`GetLayerID`); a `layerID` is enough for everything
--- below, so the sharing panels and the switches tab can ask without a window being open at all
--- (`breaking-up-debindui.md`, "창보다 위로 올릴 것").
local LLL                    = DebindPrivate.L;
local Constants              = DebindPrivate.Constants;
local DebindUI               = DebindPrivate.DebindUI;

--- GetLayerID의 역방향. 레이어가 어느 탭 좌표에 사는지 돌려준다.
---
--- Layer 7 comes out of both (nil, true) and (0, true), and it goes back to side tab 2, the class.
--- A character has one class, so what covers all of its specializations is that class; side tab
--- 1 would be "General", a name the account tab also has, and a label saying it sends the reader
--- to the account-wide layer. `UpdateSideTabs` hides side tab 1 under tab 2 for the same reason.
local function GetLayerTabs(layerID)
	if (layerID >= 7) then
		return 2, layerID - 7 + 2;
	end
	return 1, layerID == 1 and 1 or layerID;
end

--- A tab label is **one word**. It used to be "Shared Bindings" / "%s-only Bindings", which no
--- longer fits a line once there are three tabs. "Bindings" is true of every tab, so it does not
--- tell them apart, and the window title says it again, so nothing is lost.
---
--- **One value.** A label goes last into `GameTooltip_SetTitle`, where a second return is taken for
--- the colour: camelot's `UnitName("player")` answered the surname there (70009), and `UnitClass`
--- always carries the class file and id.
local function GetTabLabel(tabID)
	if (tabID == 1) then
		return LLL["SHARED_BINDINGS"];
	else
		return DebindPrivate.GetUnitFullName("player");
	end
end

local function GetSideTabLabel(sideTabID)
	if (sideTabID == 1) then
		return LLL["GENERAL"];
	elseif (sideTabID == 2) then
		return (UnitClass("player"));
	else
		local _, specName = C_SpecializationInfo.GetSpecializationInfo(sideTabID - 2);
		return specName;
	end
end


--- A storage address as a `layerID`. `scope` is the `"general"` / `"class"` / `"character"` that
--- `ImportAddress` answers for a payload's cell.
---
--- **The numbers describe anybody's layers.** Which class they belong to is not in them, which is
--- why it is the second argument to the label rather than something the id has to carry -- and why
--- an address out of somebody else's string maps straight onto one.
---
--- Nil for a spec past the end. A hand-made string can name spec 9 and there is no eleventh layer
--- for it to be; the caller draws it or drops it, and this does not decide that.
local function GetLayerIDForAddress(scope, spec)
	spec = spec or 0;
	if (spec < 0 or spec > 4 or spec ~= floor(spec)) then
		return nil;
	end
	if (scope == "general") then
		return 1;
	elseif (scope == "class") then
		return spec == 0 and 2 or spec + 2;
	elseif (scope == "character") then
		return 7 + spec;
	end
	return nil;
end

--- `GetSideTabLabel` for a **named** class: spec 0 is the class itself, above that its
--- specializations.
---
--- The side tab version reads `UnitClass("player")` and `GetSpecializationInfo`, which is right for
--- that row -- it is this character's layers -- and wrong for anything else. Nil for a spec number
--- past the end of a real class, which only a hand-made string carries: one naming a class this
--- client does not have is never asked, since it has no address here (`ImportAddress`).
local function GetSideLabelForClass(class, spec)
	if (spec == 0) then
		return Constants.CLASS_NAMES[class] or class;
	end
	local classID = Constants.CLASS_IDS[class];
	if (not classID) then
		return nil;
	end
	local _, specName = GetSpecializationInfoForClassID(classID, spec);
	return specName;
end

--- **`class` says whose class layer it is, and nil means this character's.** A `layerID` is a
--- coordinate that never mentions a class -- it says general, class, class-by-spec, character,
--- character-by-spec -- so the same eleven numbers describe anybody's class layers and what was
--- missing was only the one value. Every call site that means "mine" passes nothing and reads as it
--- did. **`owner` is the same for a character layer's character**: nil is this one, and a stored
--- payload names its own (`StorageUI.lua`'s preview).
---
--- Answers the tab and side tab halves, which `GetColoredLayerLabel` paints, and the class name
--- an account specialization layer is named under.
---
--- **A specialization number the class has no name for has no label** (nil), which only a hand-made
--- string carries; its caller says it has nowhere to go rather than calling it General.
local function GetLayerLabelParts(layerID, class, owner)
	local tab, sideTab = GetLayerTabs(layerID);
	local scope;

	if (tab ~= 2) then
		scope = LLL["SHARED_BINDINGS"];
	else
		scope = owner or DebindPrivate.GetUnitFullName("player");
	end

	local side, className;
	if (not class) then
		side = GetSideTabLabel(sideTab);
		className = GetSideTabLabel(2);
	else
		className = GetSideLabelForClass(class, 0);
		if (sideTab == 1) then
			side = LLL["GENERAL"];
		elseif (sideTab == 2) then
			side = className;
		else
			side = GetSideLabelForClass(class, sideTab - 2);
		end
	end

	return tab, scope, side, className;
end

--- **A layer is named by what sets it apart, not by the tabs that lead to it**: General, Mage,
--- Mage / Arcane, Oreo, Oreo / Balance. The account tab's own word is left out, since a name with
--- no character in it can only be the account's. An account specialization is named under its
--- class because Restoration, Holy, Protection and Frost are each two classes' name.
local function ComposeLayerLabel(layerID, scope, side, className)
	local tab, sideTab = GetLayerTabs(layerID);
	if (sideTab <= 2) then
		return tab == 2 and scope or side;
	end
	return format(LLL["ORDER_LAYER_LABEL"], tab == 2 and scope or className, side);
end

local function GetLayerLabel(layerID, class, owner)
	local _, scope, side, className = GetLayerLabelParts(layerID, class, owner);
	return side and ComposeLayerLabel(layerID, scope, side, className);
end

--- Is this layer outside the world the live key map was built for?
---
--- Only a specialization layer can answer yes, and only while a different one is in play. **The
--- bin list can be sitting on one**: its side tabs reach every specialization's layer, not only
--- the current one, so what it draws there is not what the solver was answering about.
---
--- `IsActionLive` below is what reads it, so this is the test that greys a row out.
---
--- **Asked of the layer, not rebuilt from the tab coordinates.** The layer carries the number it
--- was loaded for (`Profile.lua`'s `LoadLayer`); a side tab is a drawing position that happens to
--- encode the same thing.
local function IsLayerOffWorld(layerID)
	local layer = layerID and DebindPrivate.GetProfileLayer(layerID);
	local spec = layer and layer.spec;
	return spec ~= nil and spec > 0 and spec ~= C_SpecializationInfo.GetSpecialization();
end

--- The spec index a layer is for, 0 for one every spec reads: what an action tooltip takes as the
--- cell's `spec` (`AddActionToTooltip`). **A layer ID, not a layer**: that is what the lists' rows
--- carry, and taking it as a table raised on every hover.
local function LayerSpec(layerID)
	local layer = layerID and DebindPrivate.GetProfileLayer(layerID);
	return layer and layer.spec or 0;
end

--- Would this action be part of what the key does, for a reader looking at this layer?
---
--- **Three things and no more.** The layer has to be one this character is in, the action has to
--- have a key, and it must not still be waiting to be accepted. A condition on the action is not
--- one of them, and that is the whole point of the function: the reader put every condition in the
--- same place, so the window cannot single one of them out. The specialization condition is the
--- only one this side can answer at all, and answering it here would draw that row differently
--- from the row beside it that is waiting on combat.
---
--- **Not `IsInactiveAction`.** That one reads the set the rebuild fills, which is narrower on
--- purpose: it also drops an action whose specialization condition is false right now. That is the
--- answer a key heading wants, where the question is whether pressing the key sends anything at all
--- (`DebindUI.lua`'s `BuildKeyboardElements`), and the wrong one for a row, where the question is
--- what the reader put there. A row draws itself and every cell in it from this function.
local function IsActionLive(action, layerID)
	return action.key ~= nil
		and action.arrivalID == nil
		and not IsLayerOffWorld(layerID);
end

--- 사이드탭 아이콘. 사이드탭 줄과 순서 목록의 행이 **같은 그림**을 써야 하므로 한 군데서
--- 낸다 - 어긋나면 사용자가 왼쪽에서 배운 그림이 오른쪽에서 다른 뜻이 된다.
--- **아이콘 하나만 돌려준다.** `GetSpecializationInfo`는 `select(4, …)`에서도 세 개를
--- 뱉으므로(icon, role, primaryStat) 그대로 흘리면 `Texture:SetTexture(icon, role, primaryStat)`가
--- 되어 뒤 둘이 wrapMode 인자로 먹힌다. 사이드탭은 `SetNormalTexture`라 인자를 하나만 받아
--- 티가 안 났고, 순서 목록의 레이어 아이콘에서만 드러난다.
local function GetSideTabIcon(sideTabID)
	if (sideTabID == 1) then
		local line = DebindPrivate.Client.GeneralSkillLine();
		return line and line.iconID;
	elseif (sideTabID == 2) then
		local line = DebindPrivate.Client.ClassSkillLine();
		return line and line.iconID;
	end
	local icon = select(4, C_SpecializationInfo.GetSpecializationInfo(sideTabID - 2));
	return icon;
end

--- **The account-wide layer is not a class and takes the one colour no class owns**
--- (2026-09-21, 소유자). White is a priest, gold is close enough to a rogue to be read as one,
--- and grey is what this window paints something that is off.
DebindUI.ACCOUNT_COLOR = ITEM_QUALITY_COLORS[Enum.ItemQuality.Artifact].color;

--- `GetLayerLabel`, painted: the account and the general layer in `ACCOUNT_COLOR`, the rest in the
--- class's colour (`class`, this character's where nil). Answers the label and its two halves,
--- painted the same way, for a caller that draws one of them on its own.
local function GetColoredLayerLabel(layerID, class, owner)
	local tab, scope, side, className = GetLayerLabelParts(layerID, class, owner);
	if (not side) then
		return nil;
	end
	local classColor = GetClassColorObj(class or Constants.PLAYER_CLASS) or NORMAL_FONT_COLOR;
	scope = (tab == 1 and DebindUI.ACCOUNT_COLOR or classColor):WrapTextInColorCode(scope);
	side = (layerID == 1 and DebindUI.ACCOUNT_COLOR or classColor):WrapTextInColorCode(side);
	className = className and classColor:WrapTextInColorCode(className);
	return ComposeLayerLabel(layerID, scope, side, className), scope, side;
end

DebindUI.GetLayerTabs = GetLayerTabs;
DebindUI.GetTabLabel = GetTabLabel;
DebindUI.GetSideTabLabel = GetSideTabLabel;
DebindUI.GetLayerLabel = GetLayerLabel;
DebindUI.GetColoredLayerLabel = GetColoredLayerLabel;
DebindUI.GetLayerIDForAddress = GetLayerIDForAddress;
DebindUI.IsLayerOffWorld = IsLayerOffWorld;
DebindUI.LayerSpec = LayerSpec;
DebindUI.IsActionLive = IsActionLive;
DebindUI.GetSideTabIcon = GetSideTabIcon;
