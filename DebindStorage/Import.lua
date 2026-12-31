local _, DebindStorage = ...;

local DebindPrivate = DebindStorage.DebindPrivate;
local Constants     = DebindPrivate.Constants;
local luatype       = type;

--- The receiving end: a pasted string waits until the reader says to bring it in, and then becomes
--- actions in the profile. The reverse of `Export.lua`, and only that. Deciding *which* entry to
--- commit, and what to do with the result afterwards, belongs to the window and to the main
--- window's Overview.
---
--- **An entry is outside the profile until it is committed**, which is the decision the design turns
--- on (`building-export-import.md`): once actions are in the profile they scatter -- the
--- overview sorts by name, layers split them -- so what arrived together has to keep saying so, and
--- the key is what carries it across.
---
--- **Everything that lands is quarantined.** Each action carries `arrivalID`, and while that is set
--- `BuildKeyMap` skips it: the actions are in the profile, drawn and editable, and reach no key
--- until the reader takes the badge off. So committing never changes what any key does, which is
--- what lets it run without asking anything first - **even though each of them keeps the key it was
--- sent on**, which is routinely one the reader already uses
--- (`building-export-import.md` 12절).


--- The shape of a stored **entry** -- the record below, not the payload inside it.
---
--- **Two shapes sit in one row and each has its own number.** `payload.v` says what the payload is,
--- and that number belongs to the wire: it moves when a string's shape moves, and the reader it
--- answers to is somebody holding a string an older version wrote (`Export.lua`). This one says
--- what the row around that payload is, and nothing outside this addon ever sees it.
---
--- **Keeping them apart is what lets either move alone.** Folded into one, a change to the record
--- here would have to move the wire number, and every string sitting in somebody else's notes would
--- be turned away for a change that never left this disk.
---
--- **A field added is not a bump** - the rule `PAYLOAD_VERSION` states, for the same reason: a reader
--- that skips what it does not know survives an addition on its own.
---
--- It was called `STORE_VERSION` and its comment said "bump when a stored entry changes shape",
--- which is why it got bumped for something that is not a shape change at all: keeping the payload
--- instead of the string it arrived in. **The same payload either way** - compressed in a `text`
--- field or sitting there decoded - so nothing about the serialized shape moved. What moved was
--- where it lived.
---
--- **2 (2026-09-28) moved the name into the payload.** `entry.name` was the reader's label for the
--- row alone; `payload.name` travels with the string, and one place holds it. The same step drops
--- the `character`, `realm` and `guid` a row made here carried beside its payload: whose cells a
--- payload holds is its own `characters`, and a second answer on the row is one the next reader
--- picks up instead. What that character did say, that the row was made here, it leaves as
--- `receivedFrom`.
local ENTRY_VERSION             = 2;

--- `entry.receivedFrom`: whether the row was read straight off a profile, this account's or another
--- addon's on disk, or pasted in as a string. **How it arrived, not whose it is**: that is the
--- payload's `fromAddon`, which travels with it, and this does not.
local RECEIVED_FROM_PROFILE     = "profile";
local RECEIVED_FROM_STRING      = "string";
DebindStorage.RECEIVED_FROM_PROFILE = RECEIVED_FROM_PROFILE;
DebindStorage.RECEIVED_FROM_STRING = RECEIVED_FROM_STRING;

--- The highest spec number the profile has a place for (`LAYER_INFOS` in `Profile.lua` runs each
--- block from 0 to 4). A descriptor naming a spec past this is not a spec we cannot represent, it
--- is a number no client produces -- so it is refused rather than folded to something nearby.
local MAX_SPEC                = 4;

--- **There is no expiry.** Two constants and two functions stood here, and a pin on the row to
--- opt out of them: an entry was judged old after a month and called out three days before, and
--- nothing ever removed one. So the row showed a date on which nothing happens and the pin
--- exempted the reader from a sweep that does not exist.
---
--- **The design is not rejected, it is unbuilt.** Received strings do pile up, and the one thing
--- that may not happen is one of them vanishing without having said so - which is why the answer is a
--- clear-out that **asks**, not a sweep, and why nothing here should judge anything until there is
--- something to ask with (`building-export-import.md`). Judgement with no action is worse
--- than neither: it puts a promise on screen.


-- ---------------------------------------------------------------------------------------------
-- Source layers
-- ---------------------------------------------------------------------------------------------

--- Every layer list in a payload, handed its cell: `fn(list, owner, class, spec)`.
---
--- **The path is the address.** The payload nests the way storage does --
--- `layers[owner][class][spec]` -- so there is no descriptor to read and nothing to translate;
--- walking the string and walking the profile are the same walk (`reshaping-stored-layers.md`
--- 1-1).
---
--- **The keys are handed over as they are**, whatever their type. What they may be is
--- `ImportAddress`'s question, so a cell under a key nobody can place is counted rather than left
--- out of the walk unseen.
---
--- The address is only where it *claims* to be. `ImportAddress` is what says whether it is one this
--- profile has a place for, and the two are separate so a caller can count what it turned down.
---
--- Every branch is type-checked on the way down, because a pasted string is untrusted input and
--- none of this may error. A branch that is not a table is not walked, which is the same answer as
--- a branch that is not there.
---
--- **The elements are checked too, and that is not the same check.** This walk used to stop at the
--- lists and hand them over whole, so one number sitting where an action belongs raised in whatever
--- read it next -- and every caller reads them: counting on paste, planning, building. Filtering
--- here is what lets each of them say `ipairs` and stop worrying.
---
--- **The stored list comes last, and two callers take it.** Everything that reads a payload wants
--- the filtered copy. `RemoveEntryActions` edits one and has to reach the table the payload actually
--- holds; `PreviewRemove` counts in that same table what the edit would take, before it writes,
--- since a count over the copy would not see the list the edit cuts. Handing it over here rather
--- than walking the cells again is what keeps the shape of a payload written down once.
function DebindStorage.ForEachPayloadLayer(payload, fn)
    local layers = luatype(payload.layers) == "table" and payload.layers or nil;
    if (not layers) then
        return;
    end

    for owner, classes in pairs(layers) do
        if (luatype(classes) == "table") then
            for class, specTbl in pairs(classes) do
                if (luatype(specTbl) == "table") then
                    for spec, list in pairs(specTbl) do
                        -- The list handed on, with anything that is not an action table left out.
                        -- A copy, because the callers walk it with `ipairs` and one hole would stop
                        -- them early -- and because what is dropped has to be dropped for every
                        -- caller alike, not per caller.
                        if (luatype(list) == "table") then
                            local actions = {};
                            for i = 1, #list do
                                if (luatype(list[i]) == "table") then
                                    actions[#actions + 1] = list[i];
                                end
                            end
                            fn(actions, owner, class, spec, list);
                        end
                    end
                end
            end
        end
    end
end

--- `spec` for a class of `classID`: held to the count of its specialization layers, nil for a number
--- past it, and 0 for a class that has none. **Asked of `SpecLayerCount` rather than of `GetLayerID`**,
--- which asserts on a spec past the count: a string from a class with more specializations than ours
--- (the other client, or one edited by hand) carries one as ordinary input. `LoadLayer` loads no layer
--- past the count, so what is put there sits pending in a table no tab opens, no accept reaches and no
--- login cleans up.
local function SpecWithinClass(classID, spec)
    local specLayers = DebindPrivate.SpecLayerCount(classID);
    if (specLayers == 0) then
        return 0;
    end
    return spec <= specLayers and spec or nil;
end

--- Is `spec` a specialization slot some client writes, 0 to `MAX_SPEC`? Asked of an action cell
--- (`ImportAddress`) and of a switch cell (`IsSwitchCellAddress`) alike.
---
--- **A slot number, not just a number in range.** `1.5` passes all three comparisons and becomes
--- `layers.account.DRUID[1.5]` - a table no `GetProfileLayer` reads and `CleanUpDB` never walks, so
--- every paste of such a string would leave one more behind in the account file. NaN is worse:
--- **every** comparison against it is false, so a check written as "reject when out of range" lets it
--- through, and it raises where the value is used as an index, halfway through placing an entry.
--- `spec == floor(spec)` turns a fraction away, the range an infinity, and `spec == spec` NaN.
local function IsSpecSlot(spec)
    return luatype(spec) == "number" and spec == spec and spec == floor(spec)
        and spec >= 0 and spec <= MAX_SPEC;
end

--- Does this profile have a place for the payload cell `owner, class, spec`? Returns
--- `scope, class, spec` -- the three the profile is keyed by (`layers.account.GENERAL[0]`,
--- `layers.account[class][spec]`, `layers[guid][class][spec]`) -- or nil and, where there is one to
--- say, the reason.
---
--- **A layer is not something to translate.** Both profiles use the same coordinate system: one
--- general layer, then class by spec, then character by spec. What differs between two accounts is
--- *which class*, and that is a value of the coordinate, not a coordinate of its own. A mage's
--- spec 2 layer is a mage's spec 2 layer on every account, so it goes there verbatim -- no falling
--- back, no dropping the spec, no swapping the class for the reader's. `building-export-import.md`.
---
--- This answers where a cell stands, not whether an add puts anything there: `PlanArrival` takes this
--- class's account cells and one character's, and counts the rest as left out. A mage's account cell
--- read by a druid has an address here and is not placed. Versions 3.3 to 4.1.x did place it, in the
--- mage's cell, which this session cannot see; v4.2 stopped, and an arrival those versions made may
--- still be in saved data.
---
--- **The one real translation is the character.** The receiving character is one, so a character
--- cell of its class means *this* character at that spec, whatever the cell's key. **One of
--- another class has nowhere to go** (`OTHER_CLASS`): put in by number, a mage's spec 2 would land
--- in a druid's spec 2, which is Feral and not Fire (`reshaping-stored-layers.md` 2절).
---
--- A spec this class does not have has nowhere to go either, in an account cell as in a character's:
--- `layers[guid][class][4]` on a three-spec class is a table nothing will ever read and nothing will
--- ever clean up. Answering nil is what gets it counted and said out loud instead.
function DebindStorage.ImportAddress(owner, class, spec)
    if (owner == nil) then
        return nil;
    end
    if (owner == DebindStorage.ACCOUNT_OWNER and class == "GENERAL") then
        if (spec ~= 0) then
            return nil;
        end
        return "general";
    end

    if (not IsSpecSlot(spec)) then
        return nil;
    end

    -- **A cell's class is a key straight into storage** (`layers.account[class]`), so one that no
    -- character here can be would stand up a table no screen can reach and nothing ever clears --
    -- `CleanUpDB` walks the eleven loaded layers and would never see it. A made-up name is one; a death
    -- knight's layer on camelot is the other (2026-09-25, owner).
    local classID = DebindPrivate.PlayableClassID(class);
    if (not classID) then
        return nil, "UNKNOWN_CLASS";
    end

    -- **A class with no specialization layers takes them into its class or character layer**
    -- (2026-09-25, owner). Every camelot class has one specialization and so no such layer, and a
    -- string from retail carries them; left where they are, they sit in a layer no tab opens. The
    -- one place above that refuses to fall back is about a layer that exists.
    if (owner == DebindStorage.ACCOUNT_OWNER) then
        spec = SpecWithinClass(classID, spec);
        if (spec == nil) then
            return nil;
        end
        return "class", class, spec;
    end

    if (class ~= Constants.PLAYER_CLASS) then
        return nil, "OTHER_CLASS";
    end
    spec = SpecWithinClass(classID, spec);
    if (spec == nil) then
        return nil;
    end
    return "character", nil, spec;
end

-- ---------------------------------------------------------------------------------------------
-- One action
-- ---------------------------------------------------------------------------------------------

--- A wire action turned into a profile action: a copy, brought into the shape the profile stores by
--- `SanitizeAction`, the function a load runs on the same data.
---
--- **Nothing is filtered here first.** A filter of its own drops what sanitize keeps: a `specs` that
--- is no table is nothing picked there and no condition at all here, so one string would land two
--- ways depending on the door it came through, and a broken `type` would lose the name `formerly`
--- keeps.
---
--- **`arrivalID` is the receiving store's.** The wire does not carry one (`ACTION_FIELDS`), and the
--- badge `Build` puts on is the only one an arrival has; a hand-made one is taken off unread rather
--- than judged.
---
--- **Nothing is rebuilt on the way in any more.**
--- A `setstate` used to arrive as a `setstate = { mode, state }` subtable with no value, and this is
--- where it was turned back into the bitpack the profile stored. §9-1 made the stored form a `type`
--- and a name, so what arrives is what lands (`unifying-action-migration.md` §3-1). Reading the old
--- subtable is `BringPayloadForward`'s now, one door earlier, where every other version step lives.
local function BuildAction(source)
    local action = CopyTable(source);
    action.arrivalID = nil;
    DebindPrivate.SanitizeAction(action);
    DebindStorage.FoldSpellRank(action);
    return action;
end
DebindStorage.BuildAction = BuildAction;

local SWITCH_MODE_VALUES = {};
for _, mode in pairs(Constants.SWITCH_MODES) do
    SWITCH_MODE_VALUES[mode] = true;
end

--- One payload switch row cut to the three fields `SWITCH_FIELDS` carries, or nil to drop it. A mode
--- nothing knows drops the row, and so does an expression `IsValidSwitchExpression` refuses, which only a
--- hand-edited string holds: with the bad part cut out it would mean something else, and taken off alone it
--- would leave a row computed from nothing. A starting value of the wrong type drops only that field.
---
--- **The expression drops the row under any answer** (owner), though under the manual one it decides
--- nothing.
---
--- **Its length drops nothing** (owner). An honest sender's can be past what our box lets be typed, since a
--- rename and the dbver 7 step lengthen one, and nothing tells the reader that a row was dropped.
local function KeptSwitchRow(row)
    if (row.mode ~= nil and not SWITCH_MODE_VALUES[row.mode]) then
        return nil;
    end
    if (row.expr ~= nil and not Constants.IsValidSwitchExpression(row.expr)) then
        return nil;
    end
    local kept = { mode = row.mode, expr = row.expr };
    if (luatype(row.resetValue) == "boolean") then
        kept.resetValue = row.resetValue;
    end
    return kept;
end

--- Is `switches[owner][class][spec]` an address some client writes: the account's general cell, or a
--- class's cell at a specialization slot? **A character has no general cell**: no client writes one,
--- so a character's `GENERAL` is dropped with the rest (`importing-switches-row-by-row.md` 2-5).
---
--- **The class is not asked to be one this client has.** A row is shown whoever's it is, and retail's
--- classes are missing on camelot without the string being wrong (`importing-switches-row-by-row.md`
--- 2-5).
local function IsSwitchCellAddress(owner, class, spec)
    if (luatype(owner) ~= "string" or luatype(class) ~= "string") then
        return false;
    end
    if (class == "GENERAL") then
        return owner == DebindStorage.ACCOUNT_OWNER and spec == 0;
    end
    return IsSpecSlot(spec);
end

--- `payload.switches` cut down **in place** to what a client could have written: an address that is
--- one, a name a switch can be filed under, a row `KeptSwitchRow` keeps. What is left empty goes too.
---
--- **The name has to be one a switch is filed under, in lower case.** `ImportSwitches` files a row under
--- the name as it came, and raises on any other.
---
--- **A walk of its own, not `ForEachPayloadSwitchRow`**, which hands over rows alone: this has to
--- take out a cell, a class or an owner that is no table or is left empty. So the shape of the cells
--- is written in both, and a step that changes it (`BringPayloadForward`) changes both.
local function SanitizePayloadSwitches(payload)
    local switches = payload.switches;
    if (luatype(switches) ~= "table") then
        payload.switches = nil;
        return;
    end
    for owner, classes in pairs(switches) do
        if (luatype(classes) == "table") then
            for class, specs in pairs(classes) do
                if (luatype(specs) == "table") then
                    for spec, cell in pairs(specs) do
                        if (luatype(cell) == "table" and IsSwitchCellAddress(owner, class, spec)) then
                            for name, row in pairs(cell) do
                                cell[name] = Constants.IsValidSwitchName(name) and name == strlower(name)
                                    and luatype(row) == "table" and KeptSwitchRow(row) or nil;
                            end
                            if (next(cell) == nil) then
                                specs[spec] = nil;
                            end
                        else
                            specs[spec] = nil;
                        end
                    end
                end
                if (luatype(specs) ~= "table" or next(specs) == nil) then
                    classes[class] = nil;
                end
            end
        end
        if (luatype(classes) ~= "table" or next(classes) == nil) then
            switches[owner] = nil;
        end
    end
    if (next(switches) == nil) then
        payload.switches = nil;
    end
end

--- Takes out of `payload.characters` every key neither `layers` nor `switches` names, so that it
--- holds the keys the payload names and no others after the sanitize has taken cells away
--- (`importing-switches-row-by-row.md` 6-3 item 6).
local function PruneCharacters(payload)
    local characters = payload.characters;
    if (luatype(characters) ~= "table") then
        return;
    end
    local layers = luatype(payload.layers) == "table" and payload.layers or {};
    local switches = luatype(payload.switches) == "table" and payload.switches or {};
    for owner in pairs(characters) do
        if (luatype(layers[owner]) ~= "table" and switches[owner] == nil) then
            characters[owner] = nil;
        end
    end
    if (next(characters) == nil) then
        payload.characters = nil;
    end
end

--- Every action list in `payload` through `SanitizeActionList`, and its switches through
--- `SanitizePayloadSwitches`, **in place**: the stored entries' door, going in and coming out
--- (`sanitizing-actions-with-one-function.md` §2-2). The preview, the counts, the switch rows and a
--- string made again all read the stored payload as it is, and check nothing again.
---
--- **An action's `name` that somebody else wrote is made plain here** (`PlainActionText`), and nowhere later:
--- once the action is in the profile nothing says whose the name is, and one the reader typed is drawn with
--- the colours they gave it. So a snapshot read off this account keeps its names (`receivedFrom`, the row's),
--- or adding it back would take them from the reader. A payload with no `receivedFrom` counts as somebody
--- else's.
---
--- **An arrival number is taken off first, as `BuildAction` does.** No wire carries one, and
--- `SanitizeAction` reads a broken one as "remove this action", which is the profile's answer for
--- a badge and not the payload's.
---
--- Run only on a payload `BringPayloadForward` has raised: the fields mean what this version says.
function DebindStorage.SanitizePayload(payload, receivedFrom)
    local ownNames = receivedFrom == RECEIVED_FROM_PROFILE and not DebindStorage.IsForeignPayload(payload);
    DebindStorage.ForEachPayloadLayer(payload, function(_, _, _, _, list)
        for _, action in pairs(list) do
            if (luatype(action) == "table") then
                action.arrivalID = nil;
            end
        end
        DebindPrivate.SanitizeActionList(list);
        if (not ownNames) then
            for _, action in ipairs(list) do
                action.name = action.name and DebindPrivate.PlainActionText(action.name);
            end
        end
    end);
    SanitizePayloadSwitches(payload);
    PruneCharacters(payload);
end

--- Does this payload hold something that raises **before anything sanitizes it**?
---
--- **A `key` of NaN, and nothing else.** It raises the moment it is used as a table index, which the
--- count in the caller does on the raw payload. `ImportAddress` turns the same value away for `spec`
--- and says why.
---
--- **An action nothing can run does not turn the string away.** It lands as `INVALID`, saying what it
--- was, with its key and conditions, and the reader can replace it or delete it (`sanitizing-actions-
--- with-one-function.md` §6-6 item 2). That replaced the 2026-08-18 rule of refusing the whole
--- string over one such action.
function DebindStorage.PayloadIsImpossible(payload)
    local found = false;
    DebindStorage.ForEachPayloadLayer(payload, function(list)
        for _, source in ipairs(list) do
            if (source.key ~= nil and source.key ~= source.key) then
                found = true;
            end
        end
    end);
    return found;
end


-- ---------------------------------------------------------------------------------------------
-- Stored entries
-- ---------------------------------------------------------------------------------------------

--- The payload table of `entry`, or nil where what is stored there is none: a file edited by hand, or a row a
--- development build left when an entry kept its string. **The one place that is asked** for whatever reads an
--- entry without opening it (`GetEntryPayload`): the row and its counts are drawn for such an entry too, since
--- the delete on the row is how it leaves.
function DebindStorage.StoredPayload(entry)
    return luatype(entry.payload) == "table" and entry.payload or nil;
end

--- NaN and the infinities are numbers too, and `n - n` is 0 for neither.
local function IsFinite(n)
    return luatype(n) == "number" and n - n == 0;
end

--- The rows made fit to list, before anything reads one. **What is no table is no entry** and goes. An `id`
--- that is no number, or that a row before it has, is replaced: the list sorts by it, and the delete takes
--- the first row that answers to it. `nextID` goes past every id kept, or the next one given out could be
--- another row's. A `received` the row could not print becomes now, the first time the row was seen here.
local function RepairEntryRows(vars)
    local entries = vars.entries;
    for i = #entries, 1, -1 do
        if (luatype(entries[i]) ~= "table") then
            tremove(entries, i);
        end
    end
    local nextID, taken = IsFinite(vars.nextID) and vars.nextID or 1, {};
    for _, entry in ipairs(entries) do
        if (IsFinite(entry.id) and not taken[entry.id]) then
            taken[entry.id] = true;
            nextID = math.max(nextID, entry.id + 1);
        else
            entry.id = nil;
        end
    end
    for _, entry in ipairs(entries) do
        if (entry.id == nil) then
            entry.id = nextID;
            nextID = nextID + 1;
        end
        if (not DebindStorage.IsPrintableTime(entry.received)) then
            entry.received = time();
        end
    end
    vars.nextID = nextID;
end

--- `DebindStorageVars`, made if it is not there yet.
---
--- Built on demand rather than from an `ADDON_LOADED` handler. Nothing in this addon runs before
--- the window is opened -- that is the whole reason it is `LoadOnDemand` -- so there is no earlier
--- moment for a handler to be the right answer to.
---
--- **Which makes this the only moment a migration could run**, for the same reason: there is no
--- earlier one. The entry version's steps run here (`ENTRY_VERSION`).
---
--- **The payloads are raised and sanitized here, once a session** (`BringPayloadForward`,
--- `SanitizePayload`, in place). The row is
--- drawn from its payload before anybody opens it (`Debind/UI.lua`'s `RecordOfEntry`), so an entry stored
--- as v2 has to be v3 by the time the list is drawn, not only once it is opened. One that cannot be
--- raised is left as it was: its row still draws, and opening it says why (`GetEntryPayload`).
---
--- **Each under its own `pcall`.** A step that raises on one entry would otherwise raise out of
--- every call that reaches the stored entries, the delete that is the only way out for that entry
--- included.
local broughtForward;

local function BringEntryForward(entry)
    if (DebindStorage.BringPayloadForward(entry.payload)) then
        DebindStorage.SanitizePayload(entry.payload, entry.receivedFrom);
    end
end

local function Vars()
    local vars = _G.DebindStorageVars;
    if (not vars) then
        vars = {};
        _G.DebindStorageVars = vars;
    end
    vars.entries = vars.entries or {};
    -- A table with no version is one this call just made, or one nothing was ever stored in.
    vars.version = vars.version or ENTRY_VERSION;
    if (broughtForward ~= vars) then
        RepairEntryRows(vars);
    end
    -- **What a version 1 row can hold is what 3.3 to 4.1 wrote, and nothing else is asked.** Every one
    -- of them stored a decoded table as `payload`, and none of them wrote `name` or `created` into
    -- it: the name lived on the row and nothing stamped a time. A row breaking either is one somebody
    -- edited by hand. One with no table to write into still gives up its own fields, and gets an empty one
    -- that is not kept.
    if (vars.version < 2) then
        for _, entry in ipairs(vars.entries) do
            local payload = DebindStorage.StoredPayload(entry) or {};
            payload.name = entry.name;
            entry.name = nil;

            -- **The character beside the payload is the only record of a row made here**, so it
            -- becomes `receivedFrom` before it goes. A 4.1 payload has no `created` either, and one
            -- made here was made the moment it was received.
            --
            -- **A 4.1 Clique row counts as read off a profile** (owner, 2026-10-03). 4.1 took a
            -- Clique share code in the paste box as well, and nothing on the row says which way one
            -- came in; whose names such a row holds is asked of its `fromAddon` (`SanitizePayload`).
            -- **Any other `source` came in a share code.** 4.1 wrote none but that one, and stored what a
            -- string held there without asking.
            if (entry.character ~= nil) then
                entry.receivedFrom = RECEIVED_FROM_PROFILE;
                payload.created = entry.received;
            elseif (payload.source == DebindStorage.FROM_ADDON_CLIQUE) then
                entry.receivedFrom = RECEIVED_FROM_PROFILE;
            else
                entry.receivedFrom = RECEIVED_FROM_STRING;
            end
            entry.character = nil;
            entry.realm = nil;
            entry.guid = nil;
        end
        vars.version = 2;
    end

    if (broughtForward ~= vars) then
        broughtForward = vars;
        for _, entry in ipairs(vars.entries) do
            pcall(BringEntryForward, entry);
        end
    end

    return vars;
end

--- The entries whose read raised, and was reported. **Once a session each**: every draw that shows the entry
--- reads it again.
local reportedUnreadable = setmetatable({}, { __mode = "k" });

--- The payload of a stored entry, or nil plus the reason it could not be read. **It never raises over what is
--- stored**: a step or the sanitize meeting something no build wrote is one more reason, `UNREADABLE`, and what
--- it raised goes to the error handler, since the step is ours. The window draws the reason in place of the rows,
--- and the delete, which is how such an entry leaves, asks here on its way.
---
--- **The payload is what is stored, not the string it came in.** Four reasons for keeping the
--- string were written down and all four turned out to be true of both shapes
--- (`building-export-import.md`). What decided it points the other way: `DecodeExportString`
--- refuses a string outright once its `payload.v` has moved, so stored strings are stored values nothing
--- can bring forward, while a payload can be walked the way `Migration.lua` walks `dbver`. What is
--- left over is disk size, and holding a smaller thing we cannot read is the worse end of that
--- trade.
---
--- **The gate `ImportEntry` stands is stood again here.** An entry that got in before the gate existed
--- is closed by this one, which is why the gate needs nothing rewritten behind it -- there is only
--- something to refuse. **Everything that reads a payload for its contents comes through here**, so
--- past this line it is one of ours.
---
--- What draws the entry's row, or edits the entry, reads the payload without asking, through
--- `StoredPayload`: that row has to be drawable for an entry this refuses -- deleting it is the only thing
--- left to do with it -- so each of them takes a field for what it is only once it has asked its type.
---
--- **The payload version is asked first, and it is asked for the same reason.** `ImportEntry` asks it of a
--- string through `DecodeExportString`; this asks it of a payload that has been sitting in
--- SavedVariables since some earlier version. The two questions used to be one door apart: what is
--- pasted was asked and what is stored was not, so the entries most likely to be old were the ones
--- nothing asked. It answers the same thing on every payload there is today, and stops doing so the
--- day a `payload.v` step is written -- which is what `BringPayloadForward` is for, and why it comes
--- before the check below rather than after. `PayloadIsImpossible` reads fields whose meaning the
--- payload version decides, so asking it about a payload of an unknown version is asking the wrong
--- question.
function DebindStorage.GetEntryPayload(entry)
    local ok, payload, reason = xpcall(function()
        local payload, reason = DebindStorage.BringPayloadForward(entry.payload);
        if (not payload) then
            return nil, reason;
        end

        if (DebindStorage.PayloadIsImpossible(payload)) then
            return nil, "IMPOSSIBLE_PAYLOAD";
        end

        DebindStorage.SanitizePayload(payload, entry.receivedFrom);
        return payload;
    end, function(err)
        if (not reportedUnreadable[entry]) then
            reportedUnreadable[entry] = true;
            geterrorhandler()(err);
        end
        return err;
    end);
    if (not ok) then
        return nil, "UNREADABLE";
    end
    return payload, reason;
end

--- How many groups and how many actions an entry holds.
---
--- **Counted on the spot rather than written down when the entry was made.** Both numbers were
--- fields on the record while the string was what got stored, because answering them any other way
--- meant decoding every row of the list to draw it. The payload is right there now, so a stored
--- copy would only be a second place for the same fact to live.
---
--- **A key is a group**, so counting the distinct keys is counting the groups. An action with no
--- key at all is in nobody's, and adds to the total but to no group.
function DebindStorage.CountEntry(entry)
    local groupCount, actionCount = 0, 0;
    local payload = DebindStorage.StoredPayload(entry);
    if (not payload) then
        return groupCount, actionCount;
    end

    local seenKeys = {};
    DebindStorage.ForEachPayloadLayer(payload, function(list)
        for _, action in ipairs(list) do
            actionCount = actionCount + 1;
            local key = action.key;
            -- NaN is no table key, and a payload this version cannot raise has not been sanitized.
            if (key ~= nil and key == key and not seenKeys[key]) then
                seenKeys[key] = true;
                groupCount = groupCount + 1;
            end
        end
    end);

    return groupCount, actionCount;
end

--- What a payload holds, for a row to be called by and a tooltip to list
--- (`showing-what-an-entry-holds.md` 3절). Only cells with an action in them count.
---
---   actions      how many
---   action       the one action, where there is exactly one
---   key          the one key, where every action is on it
---   general      whether the account's general layer has any
---   classes      every class key with a layer, the account's or a character's, sorted
---   characters   the character keys with a layer, sorted. **A second axis beside `classes`, not
---                a part of it** (owner, 2026-09-29): a mage class layer and a druid character are
---                two classes and one character
---   anonymous    whether a character key the payload names has no `characters` entry, which is
---                what a v2 string's character layer becomes (`RaiseV2`) and nothing else marks
---   only         the narrowest scope, where one covers everything in it (3-2): `{ kind =
---                "character", owner =, class = }`, `{ kind = "class", class = }` or
---                `{ kind = "general" }`. **Scopes nest**: a character's layers come with its class
---                and general, so naming the character says all three. Nil where they do not nest,
---                which is two characters, or a class layer that is not the one character's class.
function DebindStorage.DescribePayload(payload)
    local out = { actions = 0, general = false, classes = {}, characters = {}, anonymous = false };
    local key, sameKey = nil, true;
    local classSeen, characterSeen = {}, {};
    DebindStorage.ForEachPayloadLayer(payload, function(list, owner, class)
        if (#list == 0) then
            return;
        end
        for _, action in ipairs(list) do
            out.actions = out.actions + 1;
            out.action = action;
            if (action.key == nil or (key ~= nil and action.key ~= key)) then
                sameKey = false;
            end
            key = key or action.key;
        end
        if (owner == DebindStorage.ACCOUNT_OWNER and class == "GENERAL") then
            out.general = true;
            return;
        end
        if (not classSeen[class]) then
            classSeen[class] = true;
            out.classes[#out.classes + 1] = class;
        end
        if (owner ~= DebindStorage.ACCOUNT_OWNER and not characterSeen[owner]) then
            characterSeen[owner] = true;
            out.characters[#out.characters + 1] = owner;
        end
    end);

    if (out.actions ~= 1) then
        out.action = nil;
    end
    out.key = sameKey and key or nil;

    local function ByString(lhs, rhs) return tostring(lhs) < tostring(rhs); end
    table.sort(out.classes, ByString);
    table.sort(out.characters, ByString);

    -- `classes` holds the character's own class, so one class in all is that one.
    if (#out.characters == 1) then
        if (#out.classes == 1) then
            out.only = { kind = "character", owner = out.characters[1], class = out.classes[1] };
        end
    elseif (#out.characters == 0 and #out.classes == 1) then
        out.only = { kind = "class", class = out.classes[1] };
    elseif (#out.characters == 0 and #out.classes == 0 and out.general) then
        out.only = { kind = "general" };
    end

    local characters = luatype(payload.characters) == "table" and payload.characters or {};
    for _, tbl in ipairs({ payload.layers, payload.switches }) do
        if (luatype(tbl) == "table") then
            for owner in pairs(tbl) do
                if (owner ~= DebindStorage.ACCOUNT_OWNER and luatype(characters[owner]) ~= "table") then
                    out.anonymous = true;
                end
            end
        end
    end

    return out;
end

--- Every write to the stored entries says so as it finishes, so that what shows them hears it however
--- the write was reached. `storeSerial` counts them, for what is built from an entry's cells
--- (`Preview.lua`) to know it is out of date.
DebindStorage.storeSerial = 0;

local function StoreChanged()
    DebindStorage.storeSerial = DebindStorage.storeSerial + 1;
    DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnStoreChanged);
end

--- Seats a payload in the store and hands back the row it became.
---
--- **Both ways in end here**, so an entry made from this profile and one pasted out of a string are
--- the same kind of thing from the moment they exist. **The row holds nothing about whose it is**:
--- that is the payload's `characters` and the keys of its cells, and a copy on the row is a second
--- answer that goes on being read after the payload's has moved.
local function StoreEntry(payload, receivedFrom)
    local vars = Vars();
    local entry = {};

    -- Every way in comes past the ladder or builds at this version, the conversions included.
    DebindStorage.SanitizePayload(payload, receivedFrom);

    entry.id = vars.nextID;
    entry.receivedFrom = receivedFrom;
    -- **When this row appeared here**, which is what the list sorts and dates by. For a pasted
    -- string that is when it was pasted; for one made here it is when it was made. When the setting
    -- itself was made is `payload.created`, which travels with the string.
    entry.received = time();
    -- **What arrived, not the string it arrived in.** The string is not kept: nothing reads it
    -- back, and a copy of the same contents in a form we may one day be unable to decode is worth
    -- less than the payload beside it (`GetEntryPayload`).
    entry.payload = payload;

    vars.nextID = vars.nextID + 1;
    vars.entries[#vars.entries + 1] = entry;

    StoreChanged();
    return entry;
end

--- `StoreEntry` behind the gate both converted and pasted payloads pass: a converter can be wrong
--- too, and what it made is refused where the reader is looking rather than on every later open.
---
--- **`IMPOSSIBLE_PAYLOAD` is its one refusal**, and so the only reason `StorePayload` answers. A Clique
--- profile's refusal is said in one sentence whatever the reason (`CreateStoreEntry` in
--- `DebindUI/Model/Storage.lua`), which is right only while that holds: a new reason here needs a
--- sentence of its own there.
local function StoreCheckedPayload(payload, name, receivedFrom)
    if (DebindStorage.PayloadIsImpossible(payload)) then
        return nil, "IMPOSSIBLE_PAYLOAD";
    end
    payload.name = name or payload.name;
    return StoreEntry(payload, receivedFrom);
end

--- Takes a pasted string in and keeps it as an entry.
---
--- **Decoded before it is stored**, so a string that cannot be read is refused where the user is
--- looking at it rather than becoming an entry that fails every time it is opened.
--- Returns the entry, or nil plus the same reason codes `DecodeExportString` uses, plus
--- `IMPOSSIBLE_PAYLOAD` for the check below.
---
--- **`name` is what the reader chose to call it**, and it goes into the payload over whatever name
--- the string carried: the reader is the one looking at this list. Free text and optional. It asked
--- who the string came from once: nothing *sends* a string, it is
--- copied off a page or out of a notes file, and the reader restoring their own backup had no
--- answer to give, so the field stayed empty exactly where a name would have been most use.
function DebindStorage.ImportEntry(text, name)
    -- **A Clique share code comes through the same box** (`importing-clique-profiles.md` §1). It
    -- holds a binding list, which becomes a payload here, and from then on it is an entry like any
    -- other.
    if (DebindStorage.IsCliqueString(text)) then
        local bindings, reason = DebindStorage.DecodeCliqueString(text);
        if (not bindings) then
            return nil, reason;
        end
        return StoreCheckedPayload((DebindStorage.PayloadFromCliqueBindings(bindings)), name,
            RECEIVED_FROM_STRING);
    end

    local payload, reason = DebindStorage.DecodeExportString(text);
    if (not payload) then
        return nil, reason;
    end
    return StoreCheckedPayload(payload, name, RECEIVED_FROM_STRING);
end

--- Keeps a payload converted from another addon's profile, read off disk, as an entry.
function DebindStorage.StorePayload(payload, name)
    return StoreCheckedPayload(payload, name, RECEIVED_FROM_PROFILE);
end

--- Writes what the reader typed as an entry's name and description (`showing-what-an-entry-holds.md`
--- 4절). Each is trimmed, and nothing left is nil: a name of spaces is no name, and **no name is
--- itself something the row shows** rather than a gap to fill.
---
--- **A received entry is written the same way, and the sender's own text is gone.** There is one
--- field of each, in the payload, so the next string made from this row carries what the reader
--- wrote. Received is the reader's copy from the moment it arrives.
function DebindStorage.SetEntryText(entry, name, description)
    local payload = entry and DebindStorage.StoredPayload(entry);
    if (not payload) then
        return false;
    end
    local function Clean(text)
        text = luatype(text) == "string" and strtrim(text) or "";
        return text ~= "" and text or nil;
    end
    name, description = Clean(name), Clean(description);
    if (name == payload.name and description == payload.description) then
        return true;
    end
    payload.name = name;
    payload.description = description;
    StoreChanged();
    return true;
end

--- Makes an entry out of this character's whole profile and keeps it.
---
--- **There is no picking first**: everything a profile holds is already the answer, and asking would
--- put a step in front of the one press. Narrowing is what the entry itself is for afterwards -- a
--- row can have actions deleted out of it, and what gets handed out is ticked at the moment it is
--- handed out (`FilterPayload`).
---
--- **Badged actions are left out**, by `BuildExportPayload` asking `IsExportable`. So a fresh entry
--- never shows a blue row: what is in it is what this reader has approved, which is also what makes
--- it worth anything as a backup -- the thing a key group operation can take away is an approved
--- action, and a badged one still has its own entry sitting in the list to be added again.
function DebindStorage.CreateEntry()
    return StoreEntry(DebindStorage.BuildExportPayload(), RECEIVED_FROM_PROFILE);
end

--- `CreateEntry` for the whole account (`BuildAccountPayload`).
function DebindStorage.CreateAccountEntry()
    return StoreEntry(DebindStorage.BuildAccountPayload(), RECEIVED_FROM_PROFILE);
end

--- Takes a set of actions out of an entry, for good. Answers how many it found.
---
--- **The one edit an entry has** (`building-export-import.md` 12절). Adding, reordering and
--- changing an action are all absent and each for its own reason; what is left is throwing part of
--- it away, and that exists because making an entry takes the whole profile -- eleven layers of it,
--- with no screen in front to pick from -- so a reader who wants to hand over one part has to be
--- able to cut the rest out of the copy.
---
--- **A set rather than one action, because the panel already has a set.** The ticks are a
--- multi-selection the reader made for the other two verbs, and a second selection state alongside
--- it is the thing the overview turned down once already for having no answer to when it clears.
---
--- **It does not come back.** Unlike a tick, which is a different answer every time the entry is
--- used, this is the entry changing: the profile is still there and the string was already made, so
--- the way back is another entry rather than an undo of this one.
---
--- **The stored lists, not the copies `ForEachPayloadLayer` hands out.** Removing from a copy would
--- report success and change nothing.
---
--- An emptied list goes with its actions, and so does every table above it that it leaves empty. A
--- payload carrying `layers.account.GENERAL = { [0] = {} }` claims a layer it has nothing for, and
--- everything downstream would have to know an address can be empty -- the preview would draw a
--- header over nothing and `PlanArrival` would offer somewhere to put it.
---
--- **A character nothing names any more loses its `characters` entry**, which holds the keys the
--- payload names and no others. A character whose override rows are still in `switches` keeps it.
---
--- **The switches are left alone, whatever was cut.** Their rows are not kept in step with the actions:
--- an account snapshot holds every switch, used by an action or not (`BuildAccountPayload`), and the
--- Switches tab brings them from here whether or not an action of the entry still names them. What a
--- string takes of them is settled as it is made (`FilterPayload`).
function DebindStorage.RemoveEntryActions(entry, actions)
    local payload = entry and DebindStorage.StoredPayload(entry);
    if (not payload or luatype(actions) ~= "table") then
        return 0;
    end

    local removed = 0;
    local emptied = {};

    DebindStorage.ForEachPayloadLayer(payload, function(_, owner, class, spec, list)
        local took = 0;
        -- Backwards, because removing shifts everything above the index down.
        for i = #list, 1, -1 do
            if (actions[list[i]]) then
                tremove(list, i);
                took = took + 1;
            end
        end
        removed = removed + took;

        -- **Only a layer this emptied.** A payload that arrived holding an empty list is left as it
        -- arrived: tidying one nobody touched would make an untouched entry change on a press that
        -- did nothing to it.
        if (took > 0 and #list == 0) then
            emptied[#emptied + 1] = { owner, class, spec };
        end
    end);

    -- After the walk, so nothing it is standing on is taken out from under it.
    local layers = payload.layers;
    for _, cell in ipairs(emptied) do
        local owner, class, spec = cell[1], cell[2], cell[3];
        local classes = layers[owner];
        classes[class][spec] = nil;
        if (next(classes[class]) == nil) then
            classes[class] = nil;
        end
        if (next(classes) == nil) then
            layers[owner] = nil;
            local switches = luatype(payload.switches) == "table" and payload.switches or {};
            if (luatype(payload.characters) == "table" and switches[owner] == nil) then
                payload.characters[owner] = nil;
                if (next(payload.characters) == nil) then
                    payload.characters = nil;
                end
            end
        end
    end

    if (removed > 0) then
        StoreChanged();
    end
    return removed;
end

function DebindStorage.GetEntries()
    return Vars().entries;
end

function DebindStorage.GetEntry(id)
    local entries = Vars().entries;
    for i = 1, #entries do
        if (entries[i].id == id) then
            return entries[i];
        end
    end
    return nil;
end

function DebindStorage.DeleteEntry(id)
    local entries = Vars().entries;
    for i = 1, #entries do
        if (entries[i].id == id) then
            tremove(entries, i);
            StoreChanged();
            return true;
        end
    end
    return false;
end

-- ---------------------------------------------------------------------------------------------
-- The whole entry
-- ---------------------------------------------------------------------------------------------

--- The payload cell each answer to "which layer" for a Clique payload stands for (`PlanArrival`),
--- `owner, class`. The character's owner key is any that is not the account's.
local CLIQUE_CELLS = {
    general = { DebindStorage.ACCOUNT_OWNER, "GENERAL" },
    class = { DebindStorage.ACCOUNT_OWNER, Constants.PLAYER_CLASS },
    character = { "1", Constants.PLAYER_CLASS },
};

--- This character's class's specializations as an index mask, **without the initial one**
--- (소유자, 2026-09-24).
local function NamedSpecMask()
    local mask = 0;
    for _, spec in ipairs(DebindPrivate.EnumerateClassSpecs(Constants.CLASS_IDS[Constants.PLAYER_CLASS])) do
        if (spec.index ~= Constants.INITIAL_SPEC_INDEX) then
            mask = mask + Constants.SpecIndexFlag(spec.index);
        end
    end
    return mask;
end

--- Clique's `spec1`..`spec5` flags as our index mask, or nil where they restrict nothing. They are
--- numbers with no class (Clique's `IsBindingCorrectSpec` compares them to `GetSpecialization()`).
---
--- **Every one of this class's specializations ticked is no condition at all** (소유자, 2026-09-24),
--- and it is settled here, before anything is asked: the dialog asks about specializations only
--- when an action is left that this answers for.
local function CliqueSpecMask(untranslated)
    if (luatype(untranslated) ~= "table") then
        return nil;
    end
    local mask = 0;
    for index = 1, 5 do
        if (untranslated["spec" .. index] == true) then
            mask = mask + Constants.SpecIndexFlag(index);
        end
    end
    local named = NamedSpecMask();
    if (mask == 0 or bit.band(mask, named) == named) then
        return nil;
    end
    return mask;
end

--- Whether an action of a Clique payload still carries a specialization restriction for this
--- character's class once `CliqueSpecMask` has had its say. The add dialog asks it of the ticked
--- actions to decide whether to ask about specializations at all.
function DebindStorage.CliqueActionHasSpecs(action)
    return luatype(action) == "table" and CliqueSpecMask(action.untranslated) ~= nil;
end

--- Sorts `characters`, the payload character keys of this class, and answers the one a choice
--- starts on. `seen` is the same keys as a set.
---
--- **The key that is this character wins, then a lone candidate, then nobody.** Two strangers of
--- this class give no ground to pick one, and one picked anyway would be a guess the reader did
--- not see.
local function PickCharacter(characters, seen)
    sort(characters, function(lhs, rhs) return tostring(lhs) < tostring(rhs); end);
    if (seen[DebindPrivate.playerGUID]) then
        return DebindPrivate.playerGUID;
    elseif (#characters == 1) then
        return characters[1];
    end
    return nil;
end

--- What adding the ticked actions of `payload` can take for this character: `general` and `class`
--- say whether any ticked action sits in the account's general cell or in this class's account
--- cells, `characters` lists the character keys with a ticked action in a cell of this class, and
--- `character` is the one picked before anybody chooses (`reshaping-stored-layers.md` 6-2,
--- `PickCharacter`).
function DebindStorage.AddChoices(payload, selection)
    local choices = { general = false, class = false, characters = {} };
    local seen = {};
    DebindStorage.ForEachPayloadLayer(payload, function(list, owner, class, spec)
        -- **Only a cell `PlanArrival` can place from is a choice.** One with no address is counted as left out
        -- whatever the reader answers, so a box or a character for it would be asked and change nothing.
        if (not DebindStorage.ImportAddress(owner, class, spec)) then
            return;
        end
        local ticked = false;
        for _, action in ipairs(list) do
            if (not selection or selection[action]) then
                ticked = true;
                break;
            end
        end
        if (not ticked) then
            return;
        end
        if (owner == DebindStorage.ACCOUNT_OWNER) then
            if (class == "GENERAL") then
                choices.general = true;
            elseif (class == Constants.PLAYER_CLASS) then
                choices.class = true;
            end
        elseif (class == Constants.PLAYER_CLASS and not seen[owner]) then
            seen[owner] = true;
            choices.characters[#choices.characters + 1] = owner;
        end
    end);
    choices.character = PickCharacter(choices.characters, seen);
    return choices;
end

--- Where each action of `payload` lands, and what it becomes.
---
--- Returns a flat list of `{ scope, class, spec, action }`. **Nothing is written here** - building
--- the list and putting it in the profile are separate so the caller can find out that a payload
--- has nowhere to go before any of it has gone there.
---
--- **The address is the path it was found at**, and it is a **storage** address rather than a layer
--- ID: layer IDs are this character's view of the profile, and a mage's layer has no ID in a
--- druid's session at all (`ImportAddress`). A key group is not an address and never was -- a key
--- crosses layers, so one group routinely lands in two places while staying one group.
---
--- Actions this version has no address for are left out, and the count comes back so the caller can
--- say so. What reaches that: a class name no client has, a spec number past the end of the store,
--- and a character-scoped spec this character does not have.
---
--- **Every action keeps the key it was sent on, and the badge is what holds it back.** The badge is
--- `arrivalID`, one number for this whole call, and while it is set the action is in the profile and
--- reaches no key (`BuildKeyMap`). With `key` it is also which group the action lands in, so an
--- arrival that came in on a key the reader already uses stands under its own heading rather than
--- merging into theirs (`building-export-import.md` 12절).
---
--- There used to be a rename here instead: the key was replaced with a number of ours, so that
--- landing on a key the reader used could not become a merge they cannot undo. The pair does that
--- job now without taking the key away, and what the rename cost is in the same 12절.
---
--- **Everything lands badged, and there is no option for otherwise** (2026-08-23, 소유자). There was
--- one: the accept-on-arrival verb skipped the badge and put the actions straight on the sender's
--- keys. That is the same thing accepting does, and accepting asks first where a key is already in
--- use -- so the door that skipped the badge was the door that skipped the question. That verb
--- lands here like any other now, and the approval runs afterwards.
---
--- `options.selection` is a set of the payload's action tables to take, or nil for all of them.
--- **Unticked is not skipped** -- that is an answer the reader gave, where `skipped` counts what
--- this version had nowhere to put. Both end up absent and only one of them is worth saying out
--- loud.
---
--- **The tick is on an action because that is where the preview puts it.** It used to be on a line
--- -- four of them, one per place a payload could land, offered by a dialog the press opened. The
--- preview column replaced both: a reader looking at the actions themselves has no reason to be
--- asked about the layers first, and the answer is no longer worth a window of its own
--- (`building-export-import.md` 12절). **A Clique entry is the exception** (below): it has no
--- layers to show, so where it goes is a question for the caller (`options.layer`).
---
--- **A Clique payload is the one that is asked where to go** (`importing-clique-profiles.md` §3).
--- The file names no layer and no class, so it waits in General and `options.layer` (`"general"`,
--- `"class"` or `"character"`, this character's own) places all of it. `options.specs` says what
--- becomes of the specialization numbers waiting in `untranslated`: `"layers"` puts a copy of the
--- action in each of those specializations' layers under the picked one, `"convert"` makes them
--- this class's condition and `"drop"` drops them. General drops them whatever is asked: one
--- class's condition on a layer every class reads means nothing.
---
--- **Any other payload adds for this class only** (`reshaping-stored-layers.md` 6-2).
--- `options.parts` is the dialog's answer, `{ general, class, character }`: whether to take the
--- general cell, whether to take this class's account cells, and the one character key whose cells
--- go into this character's. Left out, it is `AddChoices`'s answer. What the reader left out is not
--- counted. Another class's cells are counted: ticked, and this character cannot see where they
--- would land, so a pending action there could not be approved or rejected from here.
function DebindStorage.PlanArrival(payload, options)
    local placements, skipped = {}, 0;
    local selection = options and options.selection;
    local fromClique = payload.fromAddon == DebindStorage.FROM_ADDON_CLIQUE;
    local parts = not fromClique and (options and options.parts or DebindStorage.AddChoices(payload, selection));
    local layer = fromClique and options and options.layer or "general";
    local specsAnswer = fromClique and layer ~= "general" and options.specs;
    local named = fromClique and NamedSpecMask();
    -- **One number for the whole call**, because one call is one arrival. Every action of it lands
    -- badged with the same value, which is what keeps a set that spans four layers one set.
    --
    -- **Asked for lazily.** A plan that places nothing spends no number. The counter only ever
    -- counts up, so a plan that is built and then thrown away costs nothing but a gap.
    local arrivalID;

    DebindStorage.ForEachPayloadLayer(payload, function(list, listOwner, listClass, listSpec)
        --- How many of `list` the reader ticked: what is counted where a cell has nowhere to go.
        --- **An unticked one is an answer, not a loss**, which is what the add's message promises
        --- (`CommitSelected`: "Actions the reader unticked are not in here"). The preview draws every
        --- cell, those with no address included (`Preview.lua`'s `PlaceOf`), and its rows tick alike.
        local function CountTicked()
            local n = 0;
            for _, source in ipairs(list) do
                if (not selection or selection[source]) then
                    n = n + 1;
                end
            end
            return n;
        end

        if (fromClique) then
            local cell = CLIQUE_CELLS[layer];
            listOwner, listClass, listSpec = cell and cell[1], cell and cell[2], 0;
        end
        local scope, class, spec = DebindStorage.ImportAddress(listOwner, listClass, listSpec);
        -- **A cell with no address is counted before the reader's answers are asked**: no answer gives it a
        -- place, and one that left its class or its character out of the add did not leave this out.
        if (not scope) then
            skipped = skipped + CountTicked();
            return;
        end
        if (not fromClique) then
            if (listOwner == DebindStorage.ACCOUNT_OWNER) then
                if (listClass == "GENERAL") then
                    if (not parts.general) then
                        return;
                    end
                elseif (listClass == Constants.PLAYER_CLASS) then
                    if (not parts.class) then
                        return;
                    end
                else
                    skipped = skipped + CountTicked();
                    return;
                end
            elseif (listClass == Constants.PLAYER_CLASS and listOwner ~= parts.character) then
                return;
            end
        end

        --- One action built from `source`, badged, with nothing untranslated left on it.
        local function Build(source)
            local action = BuildAction(source);

            -- **The badge. Nothing else is done to the key**: it is the sender's, it is a real
            -- key, and it is half of the group this action lands in.
            arrivalID = arrivalID or DebindPrivate.NextArrivalID();
            action.arrivalID = arrivalID;

            -- **Nothing untranslated goes past here.** It is read only as the shape its source
            -- wrote, and a source this version does not know has no shape to read.
            action.untranslated = nil;
            return action;
        end

        for _, source in ipairs(list) do
            -- Unticked is offered and turned down, which is an answer rather than a failure, so it
            -- is passed over rather than counted.
            if (not selection or selection[source]) then
                local specMask = fromClique and CliqueSpecMask(source.untranslated);

                if (specsAnswer == "layers" and specMask) then
                    -- **Numbers this class has no specialization for have no layer**, and an action
                    -- left with none of its own is counted as having nowhere to go.
                    local placed = false;
                    for index = 1, MAX_SPEC do
                        local flag = Constants.SpecIndexFlag(index);
                        if (bit.band(specMask, flag) ~= 0 and bit.band(named, flag) ~= 0) then
                            local specScope, specClass, specIndex =
                                DebindStorage.ImportAddress(listOwner, listClass, index);
                            if (specScope) then
                                placements[#placements + 1] = {
                                    scope = specScope, class = specClass, spec = specIndex,
                                    action = Build(source),
                                };
                                placed = true;
                            end
                        end
                    end
                    if (not placed) then
                        skipped = skipped + 1;
                    end
                else
                    local action = Build(source);
                    if (specsAnswer == "convert" and specMask) then
                        action.conditions = action.conditions or {};
                        action.conditions.specs = { [Constants.CLASS_IDS[Constants.PLAYER_CLASS]] = specMask };
                    end
                    placements[#placements + 1] = {
                        scope = scope, class = class, spec = spec, action = action,
                    };
                end
            end
        end
    end);

    return placements, skipped;
end

--- Commits a payload into the profile, badged. The payload is in this version's shape: an entry's
--- after `GetEntryPayload`, or the live row's (`BuildLiveView`), whose actions are the stored ones and
--- must not go through `GetEntryPayload`. `PlanArrival` builds copies (`BuildAction`) and writes
--- nothing to `payload`.
---
--- `options` is `PlanArrival`'s, and comes from the dialog the press opened rather than from the
--- entry. **Which lines to take is not stored**: that answer is worth exactly one press. Stored on
--- the entry, an answer outlives the moment it was ticked and a reader who came back a week later
--- gets something other than what they asked for -- "leave the keys out" was one of these, before
--- it stopped being a question at all.
---
--- **Switch definitions are not touched, and nothing about them is kept** (owner, 2026-10-03). A
--- placed action names this profile's switches from the moment it lands, and one naming a switch
--- this profile lacks stands marked until a switch of that name exists or the condition is dropped
--- (`importing-switches-apart-from-actions.md`). Writing a switch here would
--- change what the reader's *existing* actions do, and making one would leave it behind when the
--- actions are rejected.
function DebindStorage.CommitPayload(payload, options)
    local placements, skipped = DebindStorage.PlanArrival(payload, options);
    if (#placements == 0) then
        return nil, "NOTHING_TO_PLACE";
    end

    DebindPrivate.PlaceArrivedActions(placements);

    -- **What went in, for the caller that has something else to do to it.** The tables here are the
    -- ones now sitting in the profile - `PlaceArrivedActions` inserts these, it does not copy them -
    -- so accepting this arrival and no other is a matter of handing this list on.
    local actions = {};
    for i = 1, #placements do
        actions[i] = placements[i].action;
    end

    return #placements, skipped, actions;
end

