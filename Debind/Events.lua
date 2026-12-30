local ADDON_NAME, DebindPrivate = ...;
local L                           = DebindPrivate.L;
local REBUILD                     = DebindPrivate.Constants.REBUILD;

local dump                        = DebindPrivate.dump;
local EventFrame                  = CreateFrame("Frame");
local Events                      = {};

function Events.ADDON_LOADED(_, addonName)
    if (addonName == ADDON_NAME) then
        EventFrame:UnregisterEvent("ADDON_LOADED");
        DebindPrivate.InitDB();
    end
end

--- The identity fields, **refreshed on every login** - they have to follow renames, level-ups and
--- faction changes, and for a later export/import to show a human *"the Paladin named X, level
--- 80, in this file"* the entry has to carry enough to introduce itself.
---
--- **The reason this is here and not in `InitDB` (ADDON_LOADED) is `realm`, and only `realm`.**
--- Everything else is already available when the addon's files load, but
--- `GetNormalizedRealmName()` does not answer until PLAYER_LOGIN. Splitting the refresh across two
--- events for the sake of one field is worse than keeping it whole here.
---
--- `realm` arriving late costs nothing because **it is not used to identify anything** - the entry
--- is keyed by GUID, and the realm identifier is already inside it (the `205` in
--- `Player-205-0A1B2C3D`). The name is there for people to read.
local function RefreshIdentity()
    local entry = DebindPrivate.db.char;
    if (not entry) then
        return;
    end

    entry.name    = DebindPrivate.GetUnitFullName("player");
    entry.realm   = GetNormalizedRealmName();
    entry.class   = select(2, UnitClass("player"));
    entry.race    = select(2, UnitRace("player"));
    entry.sex     = UnitSex("player");
    entry.level   = UnitLevel("player");
    entry.faction = UnitFactionGroup("player");

    entry.firstSeen = entry.firstSeen or time();
    entry.lastSeen  = time();
end

--- **What moves the self and focus chords without an event**, hooked once, at the login, beside the
--- events that rebuild: a rebuild queued before the profile is up has nothing to build from.
---
--- **The cast key modifiers move with no event at all**, not even when the options window closes
--- (`handing-the-rest-of-a-key-to-the-game.md` §6-1, measured). The window writes them through
--- `SetModifiedClick`, and so does anything else that changes them. Switching between the account
--- and the character binding set is the one other way they move, and that one raises
--- `UPDATE_BINDINGS`.
---
--- **Another addon's override on a chord is that addon's**, and a chord is bound only where nothing
--- else holds it (`CastChordsOf`). Overrides move with no event either. The restricted environment's
--- own `SetBindingClick` and friends reach the client through copies `RestrictedFrames.lua` took
--- at load and never come through here, which is the part a rebuild only catches the next time it
--- runs. Our own driver's are left out, or a rebuild's `ClearOverrideBindings` would queue the next.
local bindingSourcesHooked = false;
local function HookBindingSources()
    if (bindingSourcesHooked) then
        return;
    end
    bindingSourcesHooked = true;

    hooksecurefunc("SetModifiedClick", function(action)
        if (action == "SELFCAST" or action == "FOCUSCAST") then
            DebindPrivate.UpdateBindings(REBUILD.CAST_CHORDS);
        end
    end);

    local function OnOverride(owner, _, key)
        if (owner ~= DebindPrivate.BindingDriver and DebindPrivate.IsCastChordCandidate(key)) then
            DebindPrivate.UpdateBindings(REBUILD.CAST_CHORDS);
        end
    end
    hooksecurefunc("SetOverrideBinding", OnOverride);
    hooksecurefunc("SetOverrideBindingClick", OnOverride);
    hooksecurefunc("SetOverrideBindingSpell", OnOverride);
    hooksecurefunc("SetOverrideBindingItem", OnOverride);
    hooksecurefunc("SetOverrideBindingMacro", OnOverride);
    hooksecurefunc("ClearOverrideBindings", function(owner)
        if (owner ~= DebindPrivate.BindingDriver and DebindPrivate.CastChordsYielded()) then
            DebindPrivate.UpdateBindings(REBUILD.CAST_CHORDS);
        end
    end);
end

function Events.PLAYER_LOGIN()
    -- **Stood down, so this is where this file's events end.** It returns above the
    -- `RegisterEvent` lines below, so none of them is registered, `PLAYER_LOGOUT` among them, and
    -- nothing gets written on the way out. **The rest of the addon does not stop with it**: every
    -- event and hook another file registers as it loads still runs. The profile any of it reaches
    -- through `DebindPrivate.db` is the detached table `StandDown` built, so nothing it does reaches
    -- the stored one.
    --
    -- `RunLegacyMigration` is the reason the return has to be *here* rather than only in `InitDB`:
    -- it reaches the stored table by a different path, this one.
    if (DebindPrivate.profileIsNewer) then
        DebindPrivate.ReportNewerProfile();
        return;
    end
    -- The same stand-down after a ladder that failed (`TryMigrateDB`).
    if (DebindPrivate.migrationFailed) then
        return;
    end

    -- If importing the old SavedVariables fails it simply falls through - it has no right to delay
    -- bindings.
    if (DebindPrivate.RunLegacyMigration()) then
        -- Order matters. The import swaps out the `options`/`switches` tables wholesale, so
        -- rebind the references **first**, then re-read the layers.
        DebindPrivate.BindDerivedTables();
        DebindPrivate.LoadProfile();
        -- The cells `InitDB` sanitized are not the ones loaded now.
        DebindPrivate.SanitizeLoadedLayers();
        -- **The snapshot was taken in `InitDB`, before any of this arrived.** The gates that decide
        -- which frames are ours read it and not the live table, so without this the whole session
        -- runs on what an account with no profile at all had.
        DebindPrivate.TakeOptionsSnapshot(DebindPrivate.db.global.options);
    end
    RefreshIdentity();

    EventFrame:RegisterEvent("PLAYER_LOGOUT");
    -- **A login into a fight is built by this one**, before the lockdown, and nothing else builds
    -- it until the fight ends (`BuildQueuedBeforeCombat`). It comes later in this same frame, so
    -- it has to be registered here, in this handler, and not on a timer.
    EventFrame:RegisterEvent("PLAYER_REGEN_DISABLED");
    EventFrame:RegisterEvent("PLAYER_REGEN_ENABLED");
    EventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED");
    EventFrame:RegisterEvent("PLAYER_PVP_TALENT_UPDATE");
    EventFrame:RegisterEvent("UPDATE_BINDINGS");
    EventFrame:RegisterEvent("UPDATE_MACROS");
    EventFrame:RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED");
    EventFrame:RegisterEvent("CVAR_UPDATE");
    EventFrame:RegisterEvent("PLAYER_ENTERING_WORLD");
    EventFrame:RegisterEvent("PLAYER_LEVEL_UP");
    EventFrame:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE");
    HookBindingSources();
    DebindPrivate.ApplyOptions();
    DebindPrivate.UpdateBlizzardFrames(true);

    --- Here for the reason the pack boxes below are here: the globals it asks for belong to another
    --- addon, and at our own `ADDON_LOADED` one that loads after us has not run its files yet.
    DebindPrivate.AttachPackHooks();
    -- Ahead of the rebuild below, whose own pass judges a tail key on it.
    DebindPrivate.SeedPetBattle();
    -- **Queued like any other**: everything a build reads is final by now, and before it the
    -- specialization, the talents and the known spells are not (`what-the-game-has-ready-at-login.md`).
    -- Out of a fight the next frame builds it; into one, `PLAYER_REGEN_DISABLED` does, still in this
    -- frame. Not `TALENTS`, which would wait for a value and be owed again after the fight.
    DebindPrivate.UpdateBindings(REBUILD.EVERYTHING);

    -- The version rides on the front of a line that was already printed, rather than taking a line
    -- of its own. It is here so that a bug report can carry it without anyone having to ask.
    --
    -- Composed here rather than written into `LOGIN_MESSAGE`, so that the three locales keep the
    -- one sentence they already have and no translator is handed work for a change that did not
    -- alter what the sentence says. The separator is what keeps the version from reading as the
    -- first word of it.
    --
    -- **ASCII, deliberately.** Each locale loads its own font file and players replace those, so a
    -- dash or a middle dot is a glyph that may or may not be there -- and when it is not, the
    -- separator that was meant to make the version legible renders as a box instead.
    DebindPrivate.DisplayMessage(format("%s |cffa0a0a0-|r %s",
        DebindPrivate.GetVersionLabel(), L["LOGIN_MESSAGE"]));
    -- **An old copy still installed is the one thing the rename prints.** A disabled companion addon
    -- needs answering, and a line that scrolls past while the user is reading loot and quest text is
    -- not where that goes.
    if (DebindPrivate.CheckLegacyAddonConflict()) then
        DebindPrivate.DisplayMessage(L["WARNING_MESSAGE_LEGACY_ADDON_STILL_INSTALLED"],
            WARNING_FONT_COLOR:GetRGBA());
    end

    --- **In this tick, never on a timer.** A unit frame addon that runs its own click casting can
    --- put its own table over `ClickCastFrames`, and the ones that do it do it from their own
    --- handler for this same event. From then on every registration goes there instead of here,
    --- its own frames and every other addon's alike. A tick later would sit after every addon's
    --- login handler and is the obvious place for this, and it is the wrong one.
    ---
    --- Logging in during a fight was measured: the whole sequence from the first `ADDON_LOADED`
    --- through `PLAYER_ENTERING_WORLD`, `PLAYER_REGEN_DISABLED` and the first event that answers
    --- `InCombatLockdown()` true arrives **before the first `OnUpdate` of the session**. There is
    --- 160ms between this event and lockdown and not one frame in it, so every delay lands after
    --- lockdown, and a frame claimed under lockdown waits for the fight to end. Reconnecting into
    --- an encounter is the login where the bindings matter most. The rebuild above is not under
    --- this rule: `PLAYER_REGEN_DISABLED` builds it in the same window.
    ---
    --- **`PLAYER_ENTERING_WORLD` catches what this one is too early for.** It is a separate event,
    --- so it is dispatched after every addon's handler for this one, and it measured 156ms later
    --- and still out of lockdown. Attaching in both places is the whole of the window.
    if (DebindPrivate.AttachClickCastFrames) then
        DebindPrivate.AttachClickCastFrames();
    end
end

--- Registered from `PLAYER_LOGIN` above, so the first one to arrive is the login's own. Also comes
--- on every zone change, which costs a table read while the name is already ours.
---
--- **This is the moment it needs.** Every addon's login handler has run, so the frames
--- exist and whoever was going to take `ClickCastFrames` has taken it, and combat has not been
--- re-applied yet, so a frame can still be wired. It is also the last such moment: after this the
--- next one out of lockdown is `PLAYER_REGEN_ENABLED`, which is a fight away.
function Events.PLAYER_ENTERING_WORLD()
    if (DebindPrivate.AttachClickCastFrames) then
        DebindPrivate.AttachClickCastFrames();
    end
    DebindPrivate.CollectOUFFrames();

    -- **Here and not at `PLAYER_LOGIN`.** The help window is a `UISpecialFrames` entry, and a sweep of
    -- those on the way out of the loading screen takes down a window opened before it: the page is never
    -- on screen. This event is a client that has finished loading in.
    DebindPrivate.ShowChangelogIfUnread();

    -- **Last, so all of Debind's login has run when the bench hears it**: every `PLAYER_LOGIN` handler
    -- is behind this event, and this handler is the login's last work. The test kit starts a run asked
    -- for across a reload on it (`!!DebindBench/Kit/Runner.lua`); nothing orders the bench's own
    -- handlers after Debind's, since the bench loads first. It goes out at every zone change too, and
    -- the kit acts only while a run is still asked for.
    local Bench = DebindPrivate.Bench;
    if (Bench) then
        Bench.Report("enteredWorld");
    end
end

function Events.PLAYER_LOGOUT()
    DebindPrivate.SettleForLogout();
end

function Events.TRAIT_CONFIG_UPDATED(_, configID)
    if (configID == C_ClassTalents.GetActiveConfigID()) then
        DebindPrivate.UpdateBindings(REBUILD.TALENTS);
    end
end

function Events.PLAYER_PVP_TALENT_UPDATE()
    DebindPrivate.UpdateBindings(REBUILD.TALENTS);
end

--- **A spell learned is an input to the build, and `SPELLS_CHANGED` is too frequent to watch for
--- it** (2026-09-30, owner). A spell the client could not name at the last rebuild went on its key
--- by id (`DescribeBinding`), and the rebuild also settles `[known:]` answers against the
--- character's level (`Spells.lua`'s `IsFixed`) and marks the rows whose spell is missing. All of
--- that stands as it was until something rebuilds.
---
--- Both events, because each one covers a case the other may not: retail teaches on level up, and
--- camelot at a trainer (`LEARNED_SPELL_IN_SKILL_LINE`, seen there on 70009 by the probe). A level up
--- that teaches several spells still rebuilds once, on the next frame.
function Events.PLAYER_LEVEL_UP()
    DebindPrivate.UpdateBindings(REBUILD.SPELLS);
end

function Events.LEARNED_SPELL_IN_SKILL_LINE()
    DebindPrivate.UpdateBindings(REBUILD.SPELLS);
end

function Events.PLAYER_REGEN_ENABLED()
    --- **Before the queue, because it decides what is in it next time.** The login pass only
    --- covers an addon that was holding `ClickCastFrames` by then; one that takes it later is
    --- caught here.
    if (DebindPrivate.AttachClickCastFrames) then
        DebindPrivate.AttachClickCastFrames();
    end

    --- A tick is long enough for a fight to start, and the pass that takes our top back is refused
    --- in one (`FrameRegistry.lua`). It keeps what it could not do.
    DebindPrivate.RetopPending();

    --- Ahead of the queue, which registers the frames the covers were on.
    DebindPrivate.BossFrameCovers.TakeOff();

    if (#DebindPrivate.FrameQueue > 0) then
        for i = 1, #DebindPrivate.FrameQueue do
            local entry = DebindPrivate.FrameQueue[i];
            DebindPrivate.RegisterFrame(entry[1], entry[2]);
        end
        wipe(DebindPrivate.FrameQueue);
    end
    if (#DebindPrivate.RegisterClickQueue > 0) then
        for i = 1, #DebindPrivate.RegisterClickQueue do
            DebindPrivate.UpdateRegisteredClicks(DebindPrivate.RegisterClickQueue[i]);
        end
        wipe(DebindPrivate.RegisterClickQueue);
    end
    -- The values that cross to a secure frame could not while the fight was on (`ApplyOptions`),
    -- and this is the only place they are asked for again. It reads the answers as they stand now
    -- rather than ones recorded when the crossing was refused.
    if (DebindPrivate.secureValuesSuspended) then
        DebindPrivate.ApplyOptions("unitframeUseMouseDown");
    end

    -- **Ahead of the rebuild**, whose own pass judges a tail key on it, as at login.
    DebindPrivate.FlushPetBattle();

    local rebuilding = DebindPrivate.RebuildAfterCombat();

    -- **All of these are the rebuild's own when one is coming.**
    --
    -- A binding context that opened or closed during the fight could not reach the restricted side
    -- either. The rebuild carries the claimed keys over itself (`ApplyGiveBack`); handed over here
    -- as well, the same crossing and the same pass over every key we hold would run twice.
    --
    -- The rebuild settles a foreign period held off during the fight after it has written its own
    -- (`FinishBindingUpdate`). Ahead of it, that period would be reverted to a 0 the rebuild is
    -- about to take off, and the first revert puts on a wrap that never comes off.
    --
    -- The rebuild settles the boss frame covers on what it built (`FinishBindingUpdate`).
    if (not rebuilding) then
        DebindPrivate.FlushContextKeys();
        DebindPrivate.StateDriverPeriod.OutOfCombat();
        DebindPrivate.BossFrameCovers.OutOfCombat();
    end
end

function Events.PLAYER_REGEN_DISABLED()
    DebindPrivate.BuildQueuedBeforeCombat();
end

function Events.UPDATE_BINDINGS()
    DebindPrivate.UpdateBindings(REBUILD.GAME_BINDINGS);
end

--- **A `MACRO` action naming a macro that does not exist is now left out of the build entirely**
--- (`GetMissingMacroName` -> `BINDING_ISSUE_MISSING_MACRO` -> `BuildKeyMap`), so the macro store is
--- an input to what the keys are, and nothing was watching it.
---
--- What that cost: create the missing macro and the row stops being marked - the window says nothing
--- is wrong - while the key stays dead until something unrelated rebuilds, or a `/reload`. The same
--- shape at login, where the store may not be answerable yet in the `PLAYER_LOGIN` tick: every
--- `MACRO` action would drop for the whole session.
---
--- Queued rather than immediate. Renaming a macro fires this per keystroke in the macro editor and
--- there is nothing to be first for.
function Events.UPDATE_MACROS()
    DebindPrivate.UpdateBindings(REBUILD.MACROS);
end

function Events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED()
    DebindPrivate.UpdateBindings(REBUILD.TALENTS);
    DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnSpecializationChanged);
end

function Events.CVAR_UPDATE(_, name, value)
    if (name == "ActionButtonUseKeyDown") then
        -- The click edge too, where the reader left that one to the game (`ApplyOptions`).
        DebindPrivate.ApplyOptions("unitframeUseMouseDown");
        DebindPrivate.UpdateBindings(REBUILD.CVAR);
    elseif (name == "empowerTapControls") then
        -- **No rebuild.** What this answers is read at the press, so nothing baked moves with it
        -- (`ApplyOptions`).
        DebindPrivate.ApplyOptions("empowerTapControls");
    elseif (name == "useLegacyBossFrames") then
        DebindPrivate.BossFrameCovers.Settle();
    end
end

EventFrame:RegisterEvent("ADDON_LOADED");
EventFrame:RegisterEvent("PLAYER_LOGIN");

EventFrame:SetScript("OnEvent", function(_, event, ...)
    if (Events[event]) then
        Events[event](event, ...);
    end
end);
