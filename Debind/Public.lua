local _, DebindPrivate = ...
local BindingDriver      = DebindPrivate.BindingDriver;
local Constants          = DebindPrivate.Constants;
local LLL                = DebindPrivate.L;

DebindPublic           = {};
DebindPublic.header    = BindingDriver;
DebindPublic.Units     = setmetatable({}, {
	__index = DebindPrivate.Units,
	__newindex = function() end,
});

function DebindPublic:SetCustomTarget(alias, value)
	if (InCombatLockdown()) then
		DebindPrivate.DisplayMessage(LLL["ERROR_MESSAGE_CANNOT_SET_CUSTOM_TARGET_IN_COMBAT"], 1, 0, 0);
		return;
	end

	if (alias == 1 or alias == 2) then
		alias = "custom" .. alias;
	end

	if (alias == "custom1" or alias == "custom2") then
		DebindPrivate.UnitWatch:SetAttribute(alias, value);
	end
end

function DebindPublic:RegisterFrame(button, ...)
	DebindPrivate.RegisterFrame(button, ...);
end

--- **The shape stays and the call does nothing.** An addon that hands a frame over and takes it
--- back is answering a question we no longer ask: a unit frame is ours because the reader has not
--- put it on the blacklist, and nobody else's word moves that
--- (`taking-every-unit-frame-with-one-blacklist.md` §1-5). Removing the name would
--- raise inside whoever calls it.
function DebindPublic:UnregisterFrame()
end

function DebindPublic:UpdateRegisteredClicks(button)
	DebindPrivate.UpdateRegisteredClicks(button);
end

--- **`SWITCH_CHANGED` was here and is not any more (2026-08-22).** Anything listening made every
--- switch value have to be current the instant it moved, and that reachability is what stopped a
--- computed switch from being worked out only when something asks
--- (`trimming-the-restricted-hot-paths.md`). Nothing in the addon listened and the event
--- was never announced anywhere. If a reason to publish switch values comes back, it comes back
--- as something cheaper than a broadcast on every flip.
local VALID_EVENTNAMES = {
	UNIT_CHANGED = true,
};

function DebindPublic.RegisterCallback(target, eventname, method, ...)
	if (not VALID_EVENTNAMES[eventname]) then
		return;
	end
	if (DebindPublic == target) then
		error("RegisterCallback(): use your own 'self'", 2);
	end
	DebindPrivate.RegisterCallback(target, eventname, method, ...);
end

function DebindPublic.UnregisterCallback(target, eventname)
	if (not VALID_EVENTNAMES[eventname]) then
		return;
	end
	if (DebindPublic == target) then
		error("UnregisterCallback(): use your own 'self'", 2);
	end
	DebindPrivate.UnregisterCallback(target, eventname);
end

--- `LoadAddOn` for one of ours, with `value` parked on `_G[globalName]` for the length of the call
--- only: the addon catches it at the top of its first file, and nothing else gets to. **What was there
--- is put back also when the call raises**, which is what "for the length of the call" has to mean:
--- a table left on `_G` is there for every addon to read.
---
--- **A raise is answered as a load that failed** (`false` and the error), as `LoadAddOn` answers one,
--- and not raised again: the load at this file's top level would take the file down with it. **The
--- error handler and not `pcall`**, so the report carries the stack of the failure.
local function LoadWithGlobal(addonName, globalName, value)
	local prev = _G[globalName];
	_G[globalName] = value;
	local ok, loaded, reason = xpcall(function()
		return C_AddOns.LoadAddOn(addonName);
	end, function(err)
		geterrorhandler()(err);
		return err;
	end);
	_G[globalName] = prev;
	if (not ok) then
		return false, loaded;
	end
	return loaded, reason;
end

--- `LoadAddOn` for one of ours that takes Debind's private table as it loads: the companions
--- (`DebindStorage`, `DebindCliqueFake`). DebindUI is handed the door instead (`LoadUIAddOn`).
local function LoadWithPrivate(addonName)
	return LoadWithGlobal(addonName, "DebindPrivate", DebindPrivate);
end

if (not DebindPrivate.CliqueDetected) then
	LoadWithPrivate("DebindCliqueFake");
end

--- Loads `DebindUI`, handing it the door (`UI.lua`) and not `DebindPrivate`, so the window is never in
--- reach of anything but what the door lets through.
---
--- **`LoadAddOn`'s yes is not enough.** The client goes on to the next file when one raises and answers
--- success all the same, and the signal a door sends then reaches nobody. So a load that did not end in
--- the window's own word (`WindowStands`, `UI.lua`) is answered as one that failed. A second call loads
--- nothing and gets the same answer until a reload.
function DebindPrivate.LoadUIAddOn()
	local loaded, reason = LoadWithGlobal("DebindUI", "DebindUIDoor", DebindPrivate.UIDoor);
	if (loaded and not DebindPrivate.windowStands) then
		return false, "INCOMPLETE";
	end
	return loaded, reason;
end

--- Loads `DebindStorage`, which is LoadOnDemand, and answers whether `DebindPrivate.Store` stands.
---
--- **What is asked is whether the handover happened, not whether the addon is in.** `Store` is set
--- while the table is parked (`LoadWithPrivate`) and nowhere else, so an addon somebody else's `LoadAddOn` brought
--- in is in memory having been handed nothing, and every caller dereferences that table. Loading it
--- again is no way out either: `LoadAddOn` on something already loaded returns at once without
--- running a line.
function DebindPrivate.LoadStore()
	if (DebindPrivate.Store) then
		return true;
	end
	LoadWithPrivate("DebindStorage");
	return DebindPrivate.Store ~= nil;
end

--- **What keeps the window shut, said once**: why, or nil when it may open. Every way to the window
--- asks it, the login's changelog (`ShowChangelogIfUnread`) as the doors do, and each answers the
--- reason in its own way.
local function WindowShutReason()
	-- **Stood down, so there is no window to open.** What would come up is the empty profile
	-- `StandDown` handed out, and the user would start putting bindings into a place that saves
	-- nothing (`Profile.lua`).
	if (DebindPrivate.profileIsNewer) then
		return "newer";
	end
	-- The same refusal after a ladder that failed (`TryMigrateDB`).
	if (DebindPrivate.migrationFailed) then
		return "migrationFailed";
	end
	return nil;
end

--- **The one door to the window**: `/deb`, `/deb overview`, `/deb settings`, the addon compartment
--- button and other addons all come through here, so what keeps the window shut is said once.
local function RequestWindow(event)
	local shut = WindowShutReason();
	if (shut == "newer") then
		DebindPrivate.ReportNewerProfile();
		return
	end
	if (shut == "migrationFailed") then
		if (DebindPrivate.Constants.DEBUG) then
			error("Debind stood down: the profile failed to migrate at login. The first error has the stack.", 0);
		end
		DebindPrivate.ReportFailedMigration();
		return
	end
	if (GameMenuFrame:IsShown()) then
		DebindPrivate.DisplayMessage(LLL["CANNOT_OPEN_WITH_GAME_MENU"], 1, 0, 0)
		return
	end
	local loaded, reason = DebindPrivate.LoadUIAddOn();
	if (not loaded) then
		-- Switched off in the AddOns list: the reader's own choice, so it is told and not raised.
		if (reason == "DISABLED") then
			DebindPrivate.DisplayMessage(LLL["UI_ADDON_DISABLED"], 1, 0, 0);
			return
		end
		-- Told as well as raised: the client hides Lua errors by default, and a press that shows nothing
		-- reads as a dead command.
		DebindPrivate.DisplayMessage(LLL["UI_ADDON_LOAD_FAILED"], 1, 0, 0);
		error("DebindUI did not load: " .. tostring(reason), 0);
	end
	DebindPrivate.Signals:TriggerEvent(event);
end

function DebindPublic:ToggleUI()
	RequestWindow(DebindPrivate.Signals.Event.OnWindowRequested);
end

--- The changelog page, once per number. Called from `PLAYER_ENTERING_WORLD`
--- (`showing-the-changelog-on-login.md`). `DebindUI` is loaded here if it is not yet, for the help
--- window's page and nothing else of the window.
---
--- **Silent where a door would report**: a login is nobody's press, and a stood-down profile has
--- already said so (`Events.lua`, `PLAYER_LOGIN`).
---
--- **The number is `DebindUI`'s to raise** (`MarkChangelogSeen`), when the page is on screen: nothing
--- here knows that it is. Left unraised, the next `PLAYER_ENTERING_WORLD` asks again.
---
--- **A load that failed is reported and not raised**, as a door raises it (`RequestWindow`): this runs
--- inside the login's last work, and a raise would end that before it reaches the rest. **And once**:
--- the login asks again at every zone change, and an addon that did not load stays unloaded until a
--- reload, so `changelogLoadFailed` keeps the next asks quiet.
function DebindPrivate.ShowChangelogIfUnread()
	if (DebindPrivate.changelogLoadFailed or WindowShutReason() ~= nil
			or DebindPrivate.db.global.changelogSeen >= DebindPrivate.Constants.CHANGELOG_VERSION) then
		return;
	end
	local loaded, reason = DebindPrivate.LoadUIAddOn();
	if (not loaded) then
		DebindPrivate.changelogLoadFailed = true;
		-- Switched off by the reader: nothing to report, and a login is nobody's press to tell it to.
		if (reason ~= "DISABLED") then
			geterrorhandler()("DebindUI did not load: " .. tostring(reason));
		end
		return;
	end
	DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnChangelogRequested);
end

--- The account has been shown the changelog page of this build. Never lowers the number, and does nothing
--- once it has been raised: the help window asks at the end of a draw and again at OnShow, so a single
--- appearance can ask twice.
function DebindPrivate.MarkChangelogSeen()
	local db = DebindPrivate.db.global;
	if (db.changelogSeen < DebindPrivate.Constants.CHANGELOG_VERSION) then
		db.changelogSeen = DebindPrivate.Constants.CHANGELOG_VERSION;
	end
end

SlashCmdList["DEBIND"] = function(msg)
	msg = strlower(msg);
	local chunks = {};
	for s in msg:gmatch("%S+") do
		tinsert(chunks, s)
	end

	-- `/deb reset` and `/deb reset confirm`, and **only while the addon has stood down** from a
	-- profile it cannot read (`Profile.lua`). Nothing here is a general "wipe my settings" command;
	-- the two steps exist because that state has no other way out inside the game. **Ahead of the
	-- doors**, which raise in a development build after a ladder that failed.
	if (DebindPrivate.HandleStandDownReset(chunks)) then
		return;
	end

	if (chunks[1] == "custom1" or chunks[1] == "custom2") then
		DebindPublic:SetCustomTarget(chunks[1], chunks[2]);
		return;
	end

	if (chunks[1] == "overview") then
		RequestWindow(DebindPrivate.Signals.Event.OnOverviewRequested);
		return;
	end

	if (chunks[1] == "settings") then
		RequestWindow(DebindPrivate.Signals.Event.OnSettingsRequested);
		return;
	end

	DebindPublic:ToggleUI();
end

--- **Both buttons do the same thing.** A click that answers with nothing reads as broken, and a
--- second meaning for the right button would be one more thing that could.
function Debind_CompartmentFunc(name, mouseButton, btn)
	DebindPublic:ToggleUI();
end

--- The arguments are Blizzard's (`funcOnEnter` in `Blizzard_Minimap/AddonCompartment.lua`).
function Debind_CompartmentOnEnter(name, btn)
	GameTooltip:SetOwner(btn, "ANCHOR_LEFT");
	GameTooltip_SetTitle(GameTooltip, C_AddOns.GetAddOnMetadata(name, "Title") or name);
	GameTooltip:Show();
end

function Debind_CompartmentOnLeave()
	GameTooltip:Hide();
end

SLASH_DEBIND1 = "/debind";
SLASH_DEBIND2 = "/deb";
--- The old name. Fingers remember it; taking it away buys nothing.
SLASH_DEBIND3 = "/debounce";

_G.DebindPublic = setmetatable(DebindPublic, { __newindex = function() end });

--- Compatibility alias for the pre-rename name.
---
--- This is the only global other addons and user macros were ever told to call, so renaming it
--- without an alias would silently break code we cannot see or fix. Same table, not a copy - a
--- caller reaching either name gets the same object and the same `__newindex` guard.
---
--- Keep it. There is no version at which dropping it becomes safe, and it costs one line.
_G.DebouncePublic = _G.DebindPublic;

if (_G.Grid2) then
	local Grid2 = _G.Grid2;
	local UnitIsUnit = UnitIsUnit;

	--- **`hover` was in this list and came out on 2026-08-22.**
	---
	--- What that status lit was a mark on the unit whose frame the cursor is on -- which the
	--- cursor is already marking. The other six are not like that: they were pointed somewhere a
	--- while ago or resolved automatically, and nothing on screen says who they are now. That
	--- difference is what this list turns on.
	---
	--- What went with it is the report itself. `SetUnit` no longer crosses to the insecure side
	--- when the hovered unit moves (`SecureBindings.lua`), and that crossing happened twice per
	--- frame the cursor swept. So `DebindPublic.Units.unitframe` is nil from here on.
	local aliases = { "custom1", "custom2", "tank", "healer", "maintank", "mainassist" };
	for i = 1, #aliases do
		local theAlias = aliases[i];
		-- **Stays `debounce_` after the rename.** Grid2 persists this key in its own saved
		-- variables to remember which statuses a user attached to which indicators. Renaming it
		-- would not migrate anything - it would just make those statuses vanish from layouts we
		-- have no way to reach or repair. Same reasoning as the `DebouncePublic` alias above.
		local statusKey = "debounce_" .. theAlias;
		local Status = Grid2.statusPrototype:new(statusKey);

		-- Grid2 keys its frames by unit token, so refreshing an indicator needs the *roster*
		-- token for our target - not whatever token Debind happens to hold, which may be
		-- "mouseover" or a custom unit that Grid2 never draws.
		--
		-- Resolving that through `UnitGUID` is not an option under Midnight. The GUID can come
		-- back as a secret value, and Grid2 refuses to file those in `roster_units` at all
		-- (`GridRoster.lua`), so the lookup would quietly miss and the status would simply never
		-- light up - no error, no clue. Walking the roster and comparing tokens costs one pass
		-- per target change and never touches a GUID.
		--
		-- `UnitIsUnit` can come back secret under Midnight for the same reason. An identity
		-- we cannot confirm counts as "not the same unit" - and `IsActive` below must hand
		-- Grid2 a plain boolean, because Grid2 boolean-tests the result and a secret there
		-- raises inside Grid2's own code.
		local function SameUnit(a, b)
			local same = UnitIsUnit(a, b);
			if (issecretvalue and issecretvalue(same)) then
				return false;
			end
			return same == true;
		end

		-- The roster also holds "target"/"focus" alongside the group tokens, and those point at
		-- the same player. Prefer the group token, or the indicator update lands on a frame
		-- Grid2 is not drawing.
		local function FindRosterUnit(unit)
			if (not unit) then
				return nil;
			end
			local fallback;
			for rosterUnit in Grid2:IterateRosterUnits() do
				if (SameUnit(rosterUnit, unit)) then
					if (Grid2:IsPlayerInRaid(rosterUnit) or Grid2:UnitIsPet(rosterUnit)) then
						return rosterUnit;
					end
					fallback = fallback or rosterUnit;
				end
			end
			return fallback;
		end

		local curUnit, curTarget, oldTarget
		local function UpdateTarget()
			curUnit = DebindPublic.Units[theAlias];
			oldTarget = curTarget;
			curTarget = FindRosterUnit(curUnit);
		end

		function Status:OnEnable()
			DebindPublic.RegisterCallback(self, "UNIT_CHANGED");
			self:RegisterMessage("Grid_UnitUpdated");
			UpdateTarget();
		end

		function Status:OnDisable()
			DebindPublic.UnregisterCallback(self, "UNIT_CHANGED");
			self:UnregisterMessage("Grid_UnitUpdated");
			curUnit, curTarget, oldTarget = nil, nil, nil;
		end

		function Status:UNIT_CHANGED(_, alias)
			if (alias == theAlias) then
				UpdateTarget()
				if oldTarget then self:UpdateIndicators(oldTarget) end
				if curTarget then self:UpdateIndicators(curTarget) end
			end
		end

		-- The roster reshuffled. Our target may have moved to a different token, or picked up a
		-- frame it did not have a moment ago, so re-resolve and repaint both ends - the old code
		-- recomputed the token but never asked for a redraw, leaving the mark on the old frame
		-- until the next target change.
		--
		-- Only bother when the update concerns us. This fires per unit, and the roster walk is
		-- not free.
		function Status:Grid_UnitUpdated(_, unit)
			if (not curUnit) then
				return;
			end
			if (unit == curTarget or SameUnit(unit, curUnit)) then
				local prev = curTarget;
				curTarget = FindRosterUnit(curUnit);
				if (prev ~= curTarget) then
					if prev then self:UpdateIndicators(prev) end
					if curTarget then self:UpdateIndicators(curTarget) end
				end
			end
		end

		function Status:IsActive(unit)
			return curTarget ~= nil and SameUnit(unit, curTarget)
		end

		function Status:GetText()
			return theAlias;
		end

		Status.GetColor = Grid2.statusLibrary.GetColor

		local function Create(baseKey, dbx)
			Grid2:RegisterStatus(Status, { "color", "text" }, baseKey, dbx)
			return Status;
		end

		Grid2.setupFunc[statusKey] = Create
		Grid2:DbSetStatusDefaultValue(statusKey, { type = statusKey, color1 = { r = .8, g = .8, b = .8, a = .75 } })
	end

	-- Two cosmetic fixes for Grid2's config list, both of which have to wait for Grid2Options.
	--
	-- The icon: without it our statuses wear the generic "Miscellaneous" category icon,
	-- indistinguishable from anything else that landed there. `optionParams` is keyed by `dbx.type`, which for us is the
	-- status key. Passing no category leaves them under Miscellaneous - only the icon changes.
	--
	-- The label: Grid2 shows `L[statusName]` for a status it has no translation for, which means
	-- the raw key - a user reading the list sees `debounce_custom1`. **This is the reason the key
	-- itself does not need renaming.** What was wrong was the word on screen, not the key in the
	-- database, and the two are separate here.
	--
	-- Writing into another addon's locale table is allowed where writing its SavedVariables is
	-- not: `Grid2Options.L` is AceLocale's in-memory table, it persists nothing, and a mistake
	-- costs one wrong label until the next reload. AceLocale puts no `__newindex` on what
	-- `GetLocale` hands back, and it already fills the table itself the same way - a missing key
	-- gets `rawset(self, key, key)` on first lookup. Our keys carry our own prefix, so nothing
	-- else can collide with them.
	--
	-- The names come from the same strings the rest of our UI uses for these units, so somebody
	-- who set up "Custom Target 1" in Debind finds that same wording here.
	local function DecorateStatusOptions()
		local Grid2Options = _G.Grid2Options;
		if (not Grid2Options) then
			return false;
		end
		for i = 1, #aliases do
			local theAlias = aliases[i];
			local statusKey = "debounce_" .. theAlias;
			Grid2Options:RegisterStatusOptions(statusKey, nil, nil, { titleIcon = Constants.ADDON_ICON });
			Grid2Options.L[statusKey] = format("%s: %s", LLL["ADDON_NAME"], LLL["UNIT_" .. strupper(theAlias)]);
		end
		return true;
	end

	-- Grid2Options is load-on-demand, so it usually does not exist yet - it arrives when the user
	-- first opens the config window. Register now if something already pulled it in, otherwise
	-- wait for it and then stop listening.
	if (not DecorateStatusOptions()) then
		local watcher = CreateFrame("Frame");
		watcher:RegisterEvent("ADDON_LOADED");
		watcher:SetScript("OnEvent", function(self, _, addonName)
			if (addonName == "Grid2Options") then
				DecorateStatusOptions();
				self:UnregisterEvent("ADDON_LOADED");
				self:SetScript("OnEvent", nil);
			end
		end);
	end
end
