local _, DebindPrivate   = ...;
local BindingDriver      = DebindPrivate.BindingDriver;

--- **Covers for the boss frames the client makes during a fight.**
---
--- 12.2.0 draws the bosses in frames `BossFrameContainer` takes from a pool, and the first of them is
--- usually made after the lockdown. A frame made then can be neither wrapped nor registered until the
--- fight ends, so the clicks and the hover land on something that could be: a button of ours, registered
--- before the fight as one more of Blizzard's boss frames, which the restricted side makes a child of the
--- new frame and sizes over it. When the fight ends the cover comes off and the frame is registered like
--- any other, so a cover is only ever on a frame its own fight brought.
---
--- **Nothing here calls into the container, its pool or edit mode.** What our code touches there is
--- tainted from then on, and the client goes on using it in the fight. A widget method that only answers
--- (`GetParent`, `HasAccessConstraints`) and a frame ref are the whole of it.
local BossFrameCovers    = {};
DebindPrivate.BossFrameCovers = BossFrameCovers;

--- Made the first time a rebuild finds something for them to do, and kept.
local _covers            = {};
local _watches           = {};

--- The container the restricted side was handed, and whether the watches run.
local _handed;
local _on                = false;
--- Whether the last rebuild sent out anything a boss frame could answer to.
local _reached           = false;
local _settleOwed        = false;

--- The container's frames refused under a lockdown, for the restricted side to hear of after it.
local _refusedInCombat   = {};

--- What the kit stands up in the container's place (`StandIn`).
local _standIn;

local function Container()
    return _standIn or BossFrameContainer;
end

local function IsConstrained(frame)
    return (frame.HasAccessConstraints and frame:HasAccessConstraints())
        or (frame.HasAnyForbiddenAspects and frame:HasAnyForbiddenAspects())
        or false;
end

--- **`SecureHandlerSetFrameRef` raises on a constrained frame**, and where this is asked the raise would
--- take the rest of a registration or of a rebuild with it. A frame that cannot even be asked is one.
local function CanHandOver(frame)
    local ok, isConstrained = pcall(IsConstrained, frame);
    return ok and not isConstrained;
end

local function IsChildOf(frame, parent)
    return frame:GetParent() == parent;
end

--- Whether the frame is one of the container's. **Under `pcall`, the compare with the call**: the hook
--- that asks hears every compact frame, nameplates among them, and those raise on nearly anything.
---
--- **Asked of the frame each time, not remembered from that hook.** Another addon may hand us the frame
--- ahead of it, and what is asked below has to come out the same by either door.
function BossFrameCovers.IsContainerFrame(frame)
    local container = Container();
    if (not container) then
        return false;
    end
    local ok, isChild = pcall(IsChildOf, frame, container);
    return ok and isChild;
end

--- Whether a frame that cannot be registered now is one a cover goes on, which the restricted side does
--- a tick after the client made the frame.
function BossFrameCovers.WillCover(frame)
    return _on and BossFrameCovers.IsContainerFrame(frame);
end

--- Tells the restricted side that a frame of the container was refused, so that no cover goes on it.
---
--- **`false` where a frame nobody has met has no row.** Without it the sweep could not tell the two
--- apart, and would put our clicks on a frame we had decided to keep off. A frame the client will not let
--- be handed over needs no mark: a snippet is never given one either (`GetChildList`).
---
--- **One refused in a fight has a cover for the rest of it**, since nothing we send crosses the lockdown.
--- It is marked when the fight ends.
function BossFrameCovers.Refused(frame)
    if (not BossFrameCovers.IsContainerFrame(frame) or not CanHandOver(frame)) then
        return;
    end
    if (InCombatLockdown()) then
        tinsert(_refusedInCombat, frame);
        return;
    end
    SecureHandlerSetFrameRef(BindingDriver, "clickcast_button", frame);
    SecureHandlerExecute(BindingDriver, [=[
		ccframes[self:GetFrameRef("clickcast_button")] = false
	]=]);
end

--- **Run for a watch frame each time the client writes whether its boss is there**
--- (`RegisterUnitWatch`), in the driver's environment.
---
--- **It covers every shown frame that has no row, not the woken boss's.** The container gives all its
--- frames back and takes them again in boss order, old ones first, so the new frame goes to the last
--- boss: with boss1 and boss3 up, boss2 arriving leaves the new one with boss3, whose watch is silent.
---
--- **It asks again on the next tick until the container has caught up**, by leaving a value in the
--- attribute that the client will write over. Caught up is every boss there is having a shown frame, and
--- one that left having none. Counting would call it caught up where one leaves as another comes, with
--- every frame still in its old place, and a frame that is not shown still carries the unit it had.
---
--- **One tick after that the hover slot is looked at**, since frames that trade bosses trade places as
--- well, and the container lays them out a frame later. A pointer that did not move gets no enter or
--- leave our bodies run on (`Wrapped_OnEnter` skips them where `motion` is false), so the slot would go
--- on naming the frame that moved away and Hover Cast would reach another boss. **It is only emptied**: a
--- slot filled by hand would not empty when the pointer left, because the leave body runs only after an
--- enter the client saw.
---
--- **`IsProtected` is asked before `IsShown`**, which raises in a fight on a frame that is not protected.
--- The container is protected only by its children, so it is not while it has none.
---
--- **No method of the driver is called while the container's frames are being asked, and the hover call
--- that needs one comes last.** On a frame with access constraints a handle method marks forbidden every
--- frame the running execution has touched (`PropagateForbiddenToReferencedFrames`), and the driver
--- forbidden is the end of every binding. The container has carried none so far; the day it does, what is
--- lost is this watch.
local BOSS_WATCH_SNIPPET = [=[
	if (name ~= "state-unitexists" or value == "again") then
		return
	end

	local unit = self:GetAttribute("unit")
	local exists = value and true or nil
	if (BossExists[unit] ~= exists) then
		BossExists[unit] = exists
		BossHoverCheck[unit] = "owed"
	elseif (BossHoverCheck[unit] == "due") then
		BossHoverCheck[unit] = nil
		local info = States.unitframe
		if (info and info.frameType == CONSTANTS.FRAMETYPE_BOSS) then
			local frame = info.frame
			local parent = frame:GetParent()
			if (parent and (parent == BossContainer or BossCovered[parent])
					and not (frame:IsVisible() and frame:IsUnderMouse())) then
				debind_driver:RunAttribute("setup_onleave")
			end
		end
		return
	end

	local caughtUp = not exists
	if (BossContainer:IsProtected() and BossContainer:IsShown()) then
		wipe(BossChildren)
		wipe(BossShown)
		BossContainer:GetChildList(BossChildren)
		for i = 1, #BossChildren do
			local child = BossChildren[i]
			local childUnit = child:IsObjectType("Button") and child:IsShown() and child:GetAttribute("unit")
			if (childUnit) then
				BossShown[childUnit] = true
				if (ccframes[child] == nil and not BossCovered[child]) then
					local cover = BossCovers[BossCoversUsed + 1]
					if (cover) then
						BossCoversUsed = BossCoversUsed + 1
						BossCovered[child] = cover
						cover:SetParent(child)
						cover:ClearAllPoints()
						cover:SetAllPoints(child)
						-- Over whatever the frame draws and takes the pointer with.
						cover:SetFrameLevel(child:GetFrameLevel() + 200)
						cover:Show()
					end
				end
			end
		end

		caughtUp = exists or not BossShown[unit]
		for there in pairs(BossExists) do
			if (not BossShown[there]) then
				caughtUp = false
			end
		end
	end

	if (not caughtUp) then
		self:SetAttribute("state-unitexists", "again")
	elseif (BossHoverCheck[unit]) then
		BossHoverCheck[unit] = "due"
		self:SetAttribute("state-unitexists", "again")
	end
]=];

--- **The unit is read off the frame under it, never written here**: the container moves its frames
--- between bosses in the middle of a fight. The client follows it as well: over a cover with no unit of
--- its own, `mouseover` was the boss of the frame under it (12.2.0, on a real boss).
---
--- **`togglemenu`, and never a `menu-function`.** A function an addon wrote into the attribute taints the
--- run that calls it, one of Blizzard's included, and on a boss the menu then dies with a Lua error on the
--- GUID it may not read.
local function MakeCover()
    local cover = CreateFrame("Button", nil, UIParent, "SecureUnitButtonTemplate");
    cover:Hide();
    cover:SetAttribute("useparent-unit", true);
    cover:SetAttribute("*type1", "target");
    cover:SetAttribute("*type2", "togglemenu");
    -- The frame under it goes on hearing the pointer, and so goes on showing its tooltip.
    cover:SetPropagateMouseMotion(true);

    DebindPrivate.TakeBlizzardFrame(cover, "boss");

    SecureHandlerSetFrameRef(BindingDriver, "boss_cover", cover);
    SecureHandlerExecute(BindingDriver, [=[
		BossCovers[#BossCovers + 1] = self:GetFrameRef("boss_cover")
	]=]);
    return cover;
end

local function MakeWatch(unit)
    local watch = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate");
    watch:SetAttribute("unit", unit);
    SecureHandlerWrapScript(watch, "OnAttributeChanged", BindingDriver,
        DebindPrivate.BakeSnippet(BOSS_WATCH_SNIPPET));
    return watch;
end

--- One cover per boss the client can show, which is the most frames the container has out at once.
local function MakeAll()
    SecureHandlerExecute(BindingDriver, [=[
		BossCovers = newtable()
		BossCoversUsed = 0
		BossCovered = newtable()
		BossExists = newtable()
		BossHoverCheck = newtable()
		BossChildren = newtable()
		BossShown = newtable()
	]=]);
    for i = 1, GetNumBossTokens() do
        _covers[i] = MakeCover();
        _watches[i] = MakeWatch("boss" .. i);
    end
end

local function Wanted()
    local container = Container();
    return container and _reached and DebindPrivate.TakesBlizzardFrames("boss")
        and (_standIn or not GetCVarBool("useLegacyBossFrames"))
        and CanHandOver(container) and true or false;
end

--- Puts the watches on or takes them off as things stand. `reached` is the rebuild's answer to whether
--- anything it sent out could be answered by a boss frame; everyone else leaves it out.
---
--- **In a fight it only owes**, since none of it crosses a lockdown.
function BossFrameCovers.Settle(reached)
    if (reached ~= nil) then
        _reached = reached;
    end
    if (InCombatLockdown()) then
        _settleOwed = true;
        return;
    end
    _settleOwed = false;

    local wanted = Wanted();
    if (wanted) then
        if (#_covers == 0) then
            MakeAll();
        end
        local container = Container();
        if (_handed ~= container) then
            _handed = container;
            SecureHandlerSetFrameRef(BindingDriver, "boss_container", container);
            SecureHandlerExecute(BindingDriver, [=[
				BossContainer = self:GetFrameRef("boss_container")
			]=]);
        end
    end
    if (wanted == _on) then
        return;
    end
    _on = wanted;
    for i = 1, #_watches do
        if (wanted) then
            RegisterUnitWatch(_watches[i], true);
        else
            UnregisterUnitWatch(_watches[i]);
        end
    end
end

--- What a fight held back here, for a fight that owes no rebuild. A rebuild settles it by itself.
function BossFrameCovers.OutOfCombat()
    if (_settleOwed) then
        BossFrameCovers.Settle();
    end
end

--- Takes every cover off once the fight is over. **Ahead of the frame queue** (`PLAYER_REGEN_ENABLED`),
--- which registers the frames they were on.
---
--- The slot goes first where a cover is in it: hidden under a still pointer, a cover gets no leave our
--- body runs on.
---
--- **The body runs as the driver, so it touches no frame but the driver** (`BOSS_WATCH_SNIPPET`).
function BossFrameCovers.TakeOff()
    for i = 1, #_refusedInCombat do
        BossFrameCovers.Refused(_refusedInCombat[i]);
    end
    wipe(_refusedInCombat);

    if (#_covers == 0) then
        return;
    end
    SecureHandlerExecute(BindingDriver, [=[
		local info = States.unitframe
		if (info) then
			for i = 1, #BossCovers do
				if (info == ccframes[BossCovers[i]]) then
					self:RunAttribute("setup_onleave")
				end
			end
		end
		wipe(BossCovered)
		BossCoversUsed = 0
	]=]);
    for i = 1, #_covers do
        _covers[i]:Hide();
        _covers[i]:ClearAllPoints();
        _covers[i]:SetParent(UIParent);
    end
end

--@debug@
--- **A container of the test kit's in the client's place**, nil to give it back. The kit cannot have the
--- real one make a frame: that would taint its pool. There is no boss either, so the first watch looks for
--- `unit`. The setting that picks the old boss frames is not asked. Answers the covers and the watches.
---
--- What the watches had seen is forgotten both ways, since a boss nobody watches any more would be waited
--- for without end.
function BossFrameCovers.StandIn(container, unit)
    BossFrameCovers.TakeOff();
    _standIn = container;
    BossFrameCovers.Settle();
    if (#_watches > 0) then
        SecureHandlerExecute(BindingDriver, [=[
			wipe(BossExists)
			wipe(BossHoverCheck)
		]=]);
        for i = 1, #_watches do
            _watches[i]:SetAttribute("unit", i == 1 and container and unit or "boss" .. i);
            _watches[i]:SetAttribute("state-unitexists", nil);
        end
    end
    return _covers, _watches;
end
--@end-debug@
