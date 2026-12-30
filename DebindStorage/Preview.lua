local _, DebindStorage = ...;

local DebindPrivate = DebindStorage.DebindPrivate;
local Constants     = DebindPrivate.Constants;
local luatype       = type;

--- What the Storage tab's right column asks of the cells a source holds, without being handed an action.
--- A **source** is `Constants.STORE_LIVE_SOURCE` (the whole account as the profile stores it) or the id of an entry.
---
--- **The questions share one cache.** `PreviewBuckets` walks the source's cells and answers the headers, one per
--- place `ImportAddress` would put the cells, so that a header says where [Add to my bindings] will put what
--- is under it; it also keeps the cells it walked. `PreviewRows`, `PreviewCopy` and `PreviewMembers` read what
--- was kept. A row is `(cell, index)`: the stored array's index, pending
--- actions left out and nothing renumbered.
---
--- **The key view is the same cells grouped by key** (`PreviewKeyHeaders`, `PreviewKeyRows`), an entry's only: the
--- live source holds every character's cells, and one character's actions never fire in place of another's, so no
--- one firing order runs across them.
--- It reads the same cache and names a row by the same id, so that a tick holds when the reader switches views.
---
--- **What the window ticked comes back as a set of tables here and nowhere else** (`PreviewSelection`, which
--- `PreviewAddChoices`, `PreviewAdd`, `PreviewUnusedSwitches`, `PreviewShareCode` and `PreviewRemove` stand on). A
--- tick is a registered copy or a row id, and the set the store's verbs take is built from them at the moment of the
--- press and never leaves.
--- `RemoveEntryActions` shifts the indices of an entry, so `PreviewRemove` answers where each id it shifted went:
--- the shape of an id is this file's, and the window keeps ticks by id without reading one.
---
--- **Each carries the revision `PreviewBuckets` answered with, and answers nil once it is not current**:
--- `DebindPrivate.profileSerial` for the live source, `storeSerial` for an entry. An index past a delete or a
--- move names another action or none, and a window that drew before it heard of the write must be told so
--- rather than shown a wrong row. The window builds the headers again on the write it hears of.
---
--- **What a row id names holds while the list it indexes is the one the revision was read at.** In the live
--- source a cell no layer of this session holds is never added to or removed from (a write reaches only the layers
--- `LoadLayer` made, and an add places nothing in another class's cells), so its ids hold for the session; its
--- fields can change (a switch renamed everywhere), which is why the rows are sorted by the names read when
--- the revision was. In an entry the one write that shifts the indices is `RemoveEntryActions`, and it ends in
--- `StoreChanged`, which moves `storeSerial` and so the revision.
local LIVE = Constants.STORE_LIVE_SOURCE;

--- The caches, `[source] = { revision, cells = { [cellId] = cell }, bucketCells = { [bucketId] = { cell, ... } },
--- bucketOrder = { bucketId, ... },
--- order = { [bucketId] = the header's { cell, index } entries in drawing order, once asked for },
--- keys = the key view's groups, once asked for (KeyGroups) }`.
--- A cell is `{ id, owner, class, spec, ownerKind, list, indices, layerID, bucketId }`:
--- `list` the stored array (an entry's: the filtered copy `ForEachPayloadLayer` hands over, whose indices are
--- the stored ones once `GetEntryPayload` has tightened the list), `indices` the ones that are exportable,
--- `layerID` the layer of this session that holds the list, nil for a cell nothing loaded.
local built = {};

local function SerialOf(source)
    if (source == LIVE) then
        return DebindPrivate.profileSerial;
    end
    return DebindStorage.storeSerial;
end

--- A key of any type as text that two keys never share, and that can be run into others without any two
--- runs coming out alike: the type, the length and then the text, so where it ends is in it. A key out of a
--- string somebody else wrote may hold any character, the separators of the ids included.
local function Tag(value)
    local text = tostring(value);
    return luatype(value):sub(1, 1) .. #text .. ":" .. text;
end

local function OwnerKind(owner)
    if (owner == DebindStorage.ACCOUNT_OWNER) then
        return "account";
    elseif (owner == DebindPrivate.playerGUID) then
        return "self";
    end
    return "other";
end

--- The class a header or a row says its cell is of: the cell's own, a string, and nil for one that is of none.
--- **The one place that is decided.** The account's General is stored under the key "GENERAL", which names no
--- class (`Constants.CLASS_IDS` has no such entry), and a class key that is no string is a hand-made one. What
--- reads a record's class as a class (the tooltip, the label) must not meet either.
local function RecordClass(owner, class)
    if (luatype(class) ~= "string" or (owner == DebindStorage.ACCOUNT_OWNER and class == "GENERAL")) then
        return nil;
    end
    return class;
end

--- The layer number a cell is placed at (`LAYER_INFOS`): 1 general, 2 to 6 class by specialization, 7 to 11
--- character by specialization. `spec` is not checked here: PlaceOf hands over only one that passed `ImportAddress`'s
--- `IsSpecSlot`, the one place a specialization number is judged, and NoPlaceRank walks 0 to 4.
local function LayerNumberOf(scope, spec)
    if (scope == "general") then
        return 1;
    elseif (scope == "class") then
        return spec == 0 and 2 or spec + 2;
    elseif (scope == "character") then
        return 7 + spec;
    end
    return nil;
end

--- Whether the client has a name for specialization `spec` of `class`, which is what a label for the layer is
--- made of. Specialization 0 is the class itself and always has one. False for a number past the end of a real
--- class, which only a hand-made string carries.
local function HasSideName(class, spec)
    return spec == 0 or DebindPrivate.SpecNameForClass(class, spec) ~= nil;
end

--- Where a cell's class stands among one owner's cells: "0" the general cell (`class` nil, as `RecordClass` has
--- it), "1" this class, "2" another class this client has, "3" one it does not (`known` false). **The one place the
--- classes are ranked**: the headers (PlaceOf) and the switch rows (PreviewSwitchSources) both rank them by it, and
--- each breaks a tie inside a band by the class's key.
local function ClassBand(class, known)
    if (not known) then
        return "3";
    elseif (class == nil) then
        return "0";
    elseif (class == Constants.PLAYER_CLASS) then
        return "1";
    end
    return "2";
end

--- Where an owner's cells that have nowhere to go stand among its headers: after every band of ClassBand.
local NOWHERE_RANK = "4";

--- Where a cell sits in the headers: `{ key, sortKey, kind, scope, class, spec, layerNumber }`. **By the address
--- `ImportAddress` answers where it answers**, which is where [Add to my bindings] puts it: a camelot reader's
--- specialization cells fold into the class layer, as they will once added.
---
--- **A class this client does not have is one bucket per class key** ("unknown", owner,
--- `importing-switches-row-by-row.md` 2-4), every specialization of it together: the string is not wrong, it is
--- the other client's, and the header says which class. They stand after the other classes, by key. **A key
--- nobody has a name for is a bucket of its own too** (owner, 2026-10-27), so two of them stand as two headers
--- that both read "Unknown class"; only a hand-made string carries one.
---
--- Every other cell with no address is one bucket for the owner and not one per address (a typo per header
--- would put somebody's typos on screen): "nowhere".
local function PlaceOf(owner, class, spec)
    local rawClass = class;
    local scope, toClass, toSpec = DebindStorage.ImportAddress(owner, class, spec);
    local reason;
    if (scope) then
        class, spec = toClass or class, toSpec or spec;
    else
        -- Without an address the second value is the reason, not a class.
        reason = toClass;
        -- **A character's cell of another class keeps the name of that character's layer** ("Oreo / Balance"),
        -- though ImportAddress has nowhere to put it: the header says whose cell it is, and what an add leaves
        -- out is the add's own count (`skipped`). Another class's account cells are the same, a header with a
        -- name that nothing is ever placed under.
        if (reason == "OTHER_CLASS") then
            scope = "character";
        end
    end
    local layerNumber = scope and LayerNumberOf(scope, spec) or nil;
    class = RecordClass(owner, class);
    if (layerNumber and (layerNumber == 1 or HasSideName(class, spec))) then
        local sortKey = ClassBand(class, true);
        if (layerNumber ~= 1) then
            sortKey = sortKey .. tostring(class) .. format("%02d", layerNumber);
        end
        return { key = Tag(class) .. Tag(layerNumber), sortKey = sortKey, kind = "layer",
            scope = scope, class = class, spec = spec, layerNumber = layerNumber };
    end
    if (reason == "UNKNOWN_CLASS") then
        -- `class` is `RecordClass`'s, nil for a key that is no string, and the raw key below keeps two such keys apart.
        return { key = "~" .. Tag(reason) .. Tag(rawClass), sortKey = ClassBand(class, false) .. tostring(class or ""),
            kind = "unknown", class = class };
    end
    return { key = "~" .. Tag(reason), sortKey = NOWHERE_RANK, kind = "nowhere" };
end

--- A character's name and realm as the source names them, plain strings or nil.
local function IdentityOf(source, payload, owner)
    local identity;
    if (OwnerKind(owner) == "account") then
        return nil, nil;
    elseif (source == LIVE) then
        identity = DebindPrivate.GetCharacterIdentity(owner);
    elseif (luatype(payload.characters) == "table") then
        identity = payload.characters[owner];
    end
    if (luatype(identity) ~= "table") then
        return nil, nil;
    end
    return luatype(identity.name) == "string" and identity.name or nil,
        luatype(identity.realm) == "string" and identity.realm or nil;
end

--- The id of the cell at `owner, class, spec`, the address of an action list and of a switch row alike.
local function CellId(owner, class, spec)
    return Tag(owner) .. "|" .. Tag(class) .. "|" .. Tag(spec);
end

--- The id of switch `name`'s row in that cell. The cell alone would be one id for every switch's root.
local function SwitchRowId(owner, class, spec, name)
    return CellId(owner, class, spec) .. "#" .. Tag(name);
end

--- The `owner, class, spec, name` that `SwitchRowId` made `rowId` of, or nil for a text it never makes. Each part says
--- its own length, so a key that holds a separator is read whole; and the id made again from what was read decides, so
--- that no other text passes for one.
local function SwitchRowAddress(rowId)
    local parts, at = {}, 1;
    for i = 1, 4 do
        local kind, size, from = strmatch(rowId, "^(%a)(%d+):()", at);
        if (not kind) then
            return nil;
        end
        local past = from + tonumber(size);
        local text = strsub(rowId, from, past - 1);
        parts[i] = kind == "n" and tonumber(text) or text;
        at = past + 1;
    end
    local owner, class, spec, name = parts[1], parts[2], parts[3], parts[4];
    if (SwitchRowId(owner, class, spec, name) ~= rowId) then
        return nil;
    end
    return owner, class, spec, name;
end

local function AddCell(cells, list, owner, class, spec, layerID, exportableOnly)
    local indices = {};
    for i = 1, #list do
        local action = list[i];
        if (luatype(action) == "table" and (not exportableOnly or DebindStorage.IsExportable(action))) then
            indices[#indices + 1] = i;
        end
    end
    -- A cell with nothing to show has no header: the live row would otherwise stand a header for every empty
    -- layer `LoadLayer` made.
    if (#indices == 0) then
        return;
    end
    cells[#cells + 1] = { id = CellId(owner, class, spec), owner = owner, ownerTag = Tag(owner), class = class, spec = spec,
        ownerKind = OwnerKind(owner), list = list, indices = indices, layerID = layerID };
end

--- The cells of the live source: every list the account stores, a loaded layer's included.
local function LiveCells()
    DebindStorage.SanitizeAccountOnce();
    local layerOf = {};
    for layerID, layer in DebindPrivate.EnumerateAllProfileLayers() do
        layerOf[layer.actions] = layerID;
    end
    local cells = {};
    DebindPrivate.ForEachAccountLayer(function(list, owner, class, spec)
        if (luatype(list) == "table") then
            AddCell(cells, list, owner, class, spec, layerOf[list], true);
        end
    end);
    return cells;
end

--- The cells of an entry, from `GetEntryPayload` and nowhere else: it tightens the lists in place and sends the
--- arrival numbers away, and the indices are the ones it leaves. Nil and the reason for an entry it refuses.
local function EntryCells(id)
    local entry = DebindStorage.GetEntry(id);
    if (not entry) then
        return nil, "GONE";
    end
    local payload, reason = DebindStorage.GetEntryPayload(entry);
    if (not payload) then
        return nil, reason;
    end
    local cells = {};
    DebindStorage.ForEachPayloadLayer(payload, function(actions, owner, class, spec)
        AddCell(cells, actions, owner, class, spec, nil, false);
    end);
    return cells, nil, payload;
end

local function ByOwner(lhs, rhs)
    local order = { account = 0, self = 1, other = 2 };
    if (lhs.kind ~= rhs.kind) then
        return order[lhs.kind] < order[rhs.kind];
    end
    local lname, rname = strlower(lhs.name or lhs.key), strlower(rhs.name or rhs.key);
    if (lname ~= rname) then
        return lname < rname;
    end
    local lrealm, rrealm = strlower(lhs.realm or ""), strlower(rhs.realm or "");
    if (lrealm ~= rrealm) then
        return lrealm < rrealm;
    end
    return lhs.tag < rhs.tag;
end

--- The headers of `source`, in the order they stand, and the revision they were read at. Nil and the reason for
--- an entry that cannot be read.
---
--- `{ revision, total, buckets = { { id, kind, scope, class, spec, ownerKind, ownerKey, ownerName,
--- ownerRealm, count } } }`. `kind` is "layer" (`scope` "general", "class" or "character"; `class` nil for
--- general), "unknown" (one per class nobody plays here, its `class` `RecordClass`'s) or "nowhere" (the last two
--- carry no `scope`). Owners go account, this character, then the rest by name; inside an owner, general, this
--- class, the other classes, the unknown ones by class, nowhere. The names are
--- somebody else's text where the source is an entry: the window makes them plain.
function DebindStorage.PreviewBuckets(source)
    -- What was kept for another entry goes first, whether or not this one can be read.
    for key in pairs(built) do
        if (key ~= LIVE and key ~= source) then
            built[key] = nil;
        end
    end
    local cells, reason, payload;
    if (source == LIVE) then
        cells = LiveCells();
    else
        cells, reason, payload = EntryCells(source);
        if (not cells) then
            built[source] = nil;
            return nil, reason;
        end
    end

    local owners, ownerList = {}, {};
    local cache = { revision = SerialOf(source), cells = {}, bucketCells = {}, bucketOrder = {}, order = {} };
    local total = 0;
    for _, cell in ipairs(cells) do
        cache.cells[cell.id] = cell;
        local group = owners[cell.ownerTag];
        if (not group) then
            local name, realm = IdentityOf(source, payload, cell.owner);
            group = { tag = cell.ownerTag, kind = cell.ownerKind, key = tostring(cell.owner), name = name,
                realm = realm, buckets = {}, byKey = {} };
            owners[cell.ownerTag] = group;
            ownerList[#ownerList + 1] = group;
        end
        local place = PlaceOf(cell.owner, cell.class, cell.spec);
        local bucket = group.byKey[place.key];
        if (not bucket) then
            bucket = { id = "owner|" .. group.tag .. "|" .. place.key, kind = place.kind, scope = place.scope,
                class = place.class, spec = place.spec, ownerKind = group.kind, ownerKey = group.key,
                ownerName = group.name, ownerRealm = group.realm, count = 0, sortKey = place.sortKey };
            group.byKey[place.key] = bucket;
            group.buckets[#group.buckets + 1] = bucket;
            cache.bucketCells[bucket.id] = {};
        end
        cell.bucketId = bucket.id;
        bucket.count = bucket.count + #cell.indices;
        total = total + #cell.indices;
        local inBucket = cache.bucketCells[bucket.id];
        inBucket[#inBucket + 1] = cell;
    end

    sort(ownerList, ByOwner);
    local buckets = {};
    for _, group in ipairs(ownerList) do
        sort(group.buckets, function(lhs, rhs)
            if (lhs.sortKey ~= rhs.sortKey) then
                return lhs.sortKey < rhs.sortKey;
            end
            return lhs.id < rhs.id;
        end);
        for _, bucket in ipairs(group.buckets) do
            bucket.sortKey = nil;
            buckets[#buckets + 1] = bucket;
            cache.bucketOrder[#cache.bucketOrder + 1] = bucket.id;
        end
    end

    built[source] = cache;
    return { revision = cache.revision, total = total, buckets = buckets };
end

--- What was kept for `source` if it is still current at `revision`, else nil.
local function Kept(source, revision)
    local cache = built[source];
    if (not cache or cache.revision ~= revision or revision ~= SerialOf(source)) then
        return nil;
    end
    return cache;
end

local OrderedEntries;

--- The id of the row at `index` of `cell`, **written here and nowhere else**: the window keeps a tick under it, and
--- the members, the rows of both views, the selection and a remove's renumbering must all name an action alike.
local function RowId(cell, index)
    return cell.id .. "#" .. index;
end

--- A row as a record of values: `{ id, cell, index, loaded, class, spec, ownerKind, ownerKey, bucket }`. `id` names
--- the row (`cell#index`) and is what a tick of a cell nothing loaded is kept under; `loaded` says the copy is a
--- registered one; `bucket` is the header of the layer view the cell stands under.
local function RowRecord(cell, index)
    return {
        id = RowId(cell, index),
        cell = cell.id,
        index = index,
        loaded = cell.layerID ~= nil,
        class = RecordClass(cell.owner, cell.class),
        spec = luatype(cell.spec) == "number" and cell.spec or nil,
        ownerKind = cell.ownerKind,
        ownerKey = tostring(cell.owner),
        bucket = cell.bucketId,
    };
end

--- The rows of one header, in the order they are drawn, as `RowRecord`s, or nil for a stale `revision`.
---
--- **By name, with a key's actions kept together**: the main list settled on name order because a list of one
--- layer has no firing order to claim, and the group is the thing that travels, so groups are ordered by the
--- name of their first action. The tie of two groups with one name is broken by `CompareKeys`, and the tie of
--- two actions by where they stand, so that two builds never swap places.
function DebindStorage.PreviewRows(source, revision, bucketId)
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    local cells = cache.bucketCells[bucketId];
    if (not cells) then
        error("PreviewRows: " .. tostring(bucketId) .. " is no header of this source", 2);
    end

    -- The order is worked out once for a revision: it asks the name of every action, and the window asks for
    -- the rows again whenever the reader folds or opens a header.
    local ordered = cache.order[bucketId];
    if (not ordered) then
        ordered = OrderedEntries(cells);
        cache.order[bucketId] = ordered;
    end
    local rows = {};
    for _, entry in ipairs(ordered) do
        rows[#rows + 1] = RowRecord(entry.cell, entry.index);
    end
    return rows;
end

--- The `{ cell, index }` of a header's cells in the order they are drawn.
OrderedEntries = function(cells)
    local groups, byKey, order = {}, {}, 0;
    for _, cell in ipairs(cells) do
        for _, index in ipairs(cell.indices) do
            order = order + 1;
            local action = cell.list[index];
            local name = strlower(DebindPrivate.NameAndIconForAction(action) or "");
            local entry = { cell = cell, index = index, name = name, order = order };
            local group;
            if (action.key == nil) then
                -- A keyless action binds to nothing with any other, so each is a group of its own.
                group = { key = nil, rows = {}, sortName = name, order = order };
                groups[#groups + 1] = group;
            else
                group = byKey[action.key];
                if (not group) then
                    group = { key = action.key, rows = {}, sortName = name, order = order };
                    byKey[action.key] = group;
                    groups[#groups + 1] = group;
                elseif (name < group.sortName) then
                    group.sortName = name;
                end
            end
            group.rows[#group.rows + 1] = entry;
        end
    end
    for _, group in ipairs(groups) do
        sort(group.rows, function(lhs, rhs)
            if (lhs.name ~= rhs.name) then
                return lhs.name < rhs.name;
            end
            return lhs.order < rhs.order;
        end);
    end
    sort(groups, function(lhs, rhs)
        if (lhs.sortName ~= rhs.sortName) then
            return lhs.sortName < rhs.sortName;
        end
        if (lhs.key ~= nil and rhs.key ~= nil) then
            return DebindPrivate.CompareKeys(lhs.key, rhs.key);
        end
        if ((lhs.key == nil) ~= (rhs.key == nil)) then
            return rhs.key ~= nil;
        end
        return lhs.order < rhs.order;
    end);

    local ordered = {};
    for _, group in ipairs(groups) do
        for _, entry in ipairs(group.rows) do
            ordered[#ordered + 1] = entry;
        end
    end
    return ordered;
end

--- What the key view is asked of: an entry, the live source being turned away (the file's header says why).
local function CheckKeySource(source, name)
    if (source == LIVE) then
        error(name .. ": the live source is not grouped by key", 3);
    end
end

--- The `layerRank` and `specRank` a bucket's actions are ordered by (`grouping-the-storage-preview-by-key.md` 2),
--- from the place of one of its cells, which every cell of a bucket shares: the scope of the layer it is placed in
--- and the specialization number itself, whatever this character plays, since an entry need not be its own. A
--- bucket with no layer ranks `noPlaceRank` (NoPlaceRank).
---
--- **`PlaceOf` is asked again here and not kept from the headers**, which would keep it for the live source too, which
--- is never grouped by key. It answers the same within a revision: it reads `ImportAddress` and the client's class
--- and specialization tables, which are the game's static data, and the cell, which the revision holds still.
local function RankOf(cell, noPlaceRank)
    local place = PlaceOf(cell.owner, cell.class, cell.spec);
    if (place.layerNumber) then
        return DebindPrivate.GetLayerScopeRank(place.layerNumber), place.spec;
    end
    return noPlaceRank, 0;
end

--- The rank of a cell with no layer: one past every layer a cell can be placed in (`LayerNumberOf`), each asked of
--- `GetLayerScopeRank`, so that no numbering of the bands puts it level with or ahead of one.
local function NoPlaceRank()
    local broadest = DebindPrivate.GetLayerScopeRank(LayerNumberOf("general", 0));
    for _, scope in ipairs({ "class", "character" }) do
        for spec = 0, 4 do
            broadest = math.max(broadest, DebindPrivate.GetLayerScopeRank(LayerNumberOf(scope, spec)));
        end
    end
    return broadest + 1;
end

--- The key view's groups of a cache, worked out once for a revision: `{ order = { group, ... }, byId = { [id] =
--- group }, rows = { [id] = the group's entries in drawing order, once asked for } }`. A group is `{ id, key,
--- entries = { { cell, index, bucketId, walk, layerRank, specRank }, ... } }`, `key` nil for the keyless one. The
--- ranks are worked out here, a bucket at a time, and not with the headers: only the key view reads them.
---
--- **`walk` is where the entry stands with `seq` taken out of the order**: owner by owner and bucket by bucket as
--- the layer view stands them, and inside a bucket by `seq`, then by where it is stored. Two characters' actions on
--- one key tie up to `seq`, which each counts in its own layer, so compared by it they would interleave on numbers
--- that mean nothing side by side; by `walk` each owner's stay together, in `seq`'s order inside each.
local function KeyGroups(cache)
    if (cache.keys) then
        return cache.keys;
    end
    local order, byId, walk = {}, {}, 0;
    local noPlaceRank = NoPlaceRank();
    for _, bucketId in ipairs(cache.bucketOrder) do
        local cells = cache.bucketCells[bucketId];
        local layerRank, specRank = RankOf(cells[1], noPlaceRank);
        local entries = {};
        for _, cell in ipairs(cells) do
            for _, index in ipairs(cell.indices) do
                entries[#entries + 1] = { cell = cell, index = index, bucketId = bucketId, seq = cell.list[index].seq or math.huge,
                    position = #entries + 1, layerRank = layerRank, specRank = specRank };
            end
        end
        sort(entries, function(lhs, rhs)
            if (lhs.seq ~= rhs.seq) then
                return lhs.seq < rhs.seq;
            end
            return lhs.position < rhs.position;
        end);
        for _, entry in ipairs(entries) do
            walk = walk + 1;
            entry.walk = walk;
            local key = entry.cell.list[entry.index].key;
            local id = key == nil and "key|none" or "key|" .. Tag(key);
            local group = byId[id];
            if (not group) then
                group = { id = id, key = key, entries = {} };
                byId[id] = group;
                order[#order + 1] = group;
            end
            group.entries[#group.entries + 1] = entry;
        end
    end
    sort(order, function(lhs, rhs)
        if ((lhs.key == nil) ~= (rhs.key == nil)) then
            return rhs.key == nil;
        end
        return DebindPrivate.CompareKeys(lhs.key, rhs.key);
    end);
    cache.keys = { order = order, byId = byId, rows = {} };
    return cache.keys;
end

--- The key view's headers of the entry `source`, in key order (`CompareKeys`) with the keyless last, or nil for a
--- stale `revision`. `{ { id, key, count, members = { row id, ... } } }`: an entry's cells are never loaded, so what
--- can be ticked under a header is the row ids of its actions, as `PreviewMembers` lists them. `key` is nil for the
--- keyless header. A header's id is never a layer header's, so the window keeps the folds of both views in one set.
function DebindStorage.PreviewKeyHeaders(source, revision)
    CheckKeySource(source, "PreviewKeyHeaders");
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    local headers = {};
    for i, group in ipairs(KeyGroups(cache).order) do
        local members = {};
        for j, entry in ipairs(group.entries) do
            members[j] = RowId(entry.cell, entry.index);
        end
        headers[i] = { id = group.id, key = group.key, count = #members, members = members };
    end
    return headers;
end

--- The entries of a key group in the order they fire: `CompareActionOrder` over `MakeOrderRecord`, `seq` taken out
--- and `walk` standing in its place (KeyGroups). The keyless group fires nothing, so it goes by name.
---
--- **The record is made of the entry's own action, and not of `BuildAction`'s**, which v1 made it of so that a key
--- or an importance of the wrong type would sort as it lands. An entry's cells come out of `GetEntryPayload`, whose
--- `SanitizePayload` has already put every action through `SanitizeAction` in place, which is what drops such a key
--- and stores the importance. What `BuildAction` adds past that, `FoldSpellRank`, rewrites a spell's `value`, which
--- no field of the record is read from.
local function OrderedKeyEntries(group)
    local entries = {};
    for i, entry in ipairs(group.entries) do
        entries[i] = entry;
    end
    if (group.key == nil) then
        local names = {};
        for _, entry in ipairs(entries) do
            names[entry] = strlower(DebindPrivate.NameAndIconForAction(entry.cell.list[entry.index]) or "");
        end
        sort(entries, function(lhs, rhs)
            if (names[lhs] ~= names[rhs]) then
                return names[lhs] < names[rhs];
            end
            return lhs.walk < rhs.walk;
        end);
        return entries;
    end
    local records = {};
    for _, entry in ipairs(entries) do
        local record = DebindPrivate.MakeOrderRecord(entry.cell.list[entry.index], entry.layerRank, entry.specRank);
        record.seq = nil;
        records[entry] = record;
    end
    local Compare = DebindPrivate.CompareActionOrder;
    sort(entries, function(lhs, rhs)
        if (Compare(records[lhs], records[rhs])) then
            return true;
        elseif (Compare(records[rhs], records[lhs])) then
            return false;
        end
        return lhs.walk < rhs.walk;
    end);
    return entries;
end

--- The rows of one key header of the entry `source`, in the order they fire, as `RowRecord`s, or nil for a stale
--- `revision`. A row's `bucket` is what the window names its layer by, where the layer view writes its key.
function DebindStorage.PreviewKeyRows(source, revision, headerId)
    CheckKeySource(source, "PreviewKeyRows");
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    local keys = KeyGroups(cache);
    local group = keys.byId[headerId];
    if (not group) then
        error("PreviewKeyRows: " .. tostring(headerId) .. " is no key header of this source", 2);
    end
    -- Once for a revision, as a layer header's: it makes a binding of every action, and the window asks again
    -- whenever the reader folds or opens a header.
    local ordered = keys.rows[headerId];
    if (not ordered) then
        ordered = OrderedKeyEntries(group);
        keys.rows[headerId] = ordered;
    end
    local rows = {};
    for i, entry in ipairs(ordered) do
        rows[i] = RowRecord(entry.cell, entry.index);
    end
    return rows;
end

--- The action at `(cell, index)` as a table the window may read: for a cell a layer of this session holds, the
--- registered copy `CopyOfActionAt` keeps (the writes take it); for any other cell and for an entry a plain
--- field copy, which is registered nowhere, so that a write handed it raises and does not skip it in silence.
--- Nil for a stale `revision`. The second value says which kind it is.
function DebindStorage.PreviewCopy(source, revision, cellId, index)
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    local cell = cache.cells[cellId];
    local action = cell and cell.list[index];
    if (luatype(action) ~= "table") then
        error("PreviewCopy: " .. tostring(cellId) .. " holds no action at " .. tostring(index), 2);
    end
    if (cell.layerID) then
        return DebindPrivate.CopyOfActionAt(action, cell.layerID), true;
    end
    return CopyTable(action), false;
end

--- What can be ticked, by header: `{ [bucketId] = { key, ... } }`. A key is the registered copy for a cell a
--- layer of this session holds, whose index moves with a delete and a move, and the row's `id` for any other,
--- whose index does not. Nil for a stale `revision`.
function DebindStorage.PreviewMembers(source, revision)
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    local members = {};
    for bucketId, cells in pairs(cache.bucketCells) do
        local keys = {};
        for _, cell in ipairs(cells) do
            for _, index in ipairs(cell.indices) do
                if (cell.layerID) then
                    keys[#keys + 1] = DebindPrivate.CopyOfActionAt(cell.list[index], cell.layerID);
                else
                    keys[#keys + 1] = RowId(cell, index);
                end
            end
        end
        members[bucketId] = keys;
    end
    return members;
end

--- The set of the source's own action tables that `ticked` names, the form every verb of the store takes
--- (`options.selection` of `CommitPayload`, `AddChoices`). `ticked` is what the window ticked:
--- the registered copy of an action a layer of this session holds and the row's `id` (`cell#index`) for any other
--- (`PreviewMembers`). A copy is turned back to its original by `OriginalOfAction`, and a row id is read in the
--- cell it names, so that for an entry the set holds the payload's own tables and for the live source the
--- stored ones. Nil for a stale `revision`.
---
--- **It never leaves the core.** The window holds copies and ids, and what a verb is handed is built from them
--- here at the moment of the press. A tick that names no action the source lists at `revision` is the window's
--- defect and raises: an unknown one let through would be an action quietly left out of the add.
function DebindStorage.PreviewSelection(source, revision, ticked)
    local cache = Kept(source, revision);
    if (not cache) then
        return nil;
    end
    if (luatype(ticked) ~= "table") then
        error("PreviewSelection: the ticks are no array", 2);
    end
    -- What a tick can name: the originals of the cells a layer holds, and the unloaded cells' row ids.
    local loaded, byRowId = {}, {};
    for _, cell in pairs(cache.cells) do
        for _, index in ipairs(cell.indices) do
            if (cell.layerID) then
                loaded[cell.list[index]] = true;
            else
                byRowId[RowId(cell, index)] = cell.list[index];
            end
        end
    end
    local selection = {};
    for _, key in ipairs(ticked) do
        local action;
        if (luatype(key) == "table") then
            action = DebindPrivate.OriginalOfAction(key);
            action = loaded[action] and action or nil;
        else
            action = byRowId[key];
        end
        if (action == nil) then
            error("PreviewSelection: " .. tostring(key) .. " names no action of this source", 2);
        end
        selection[action] = true;
    end
    return selection;
end

--- The payload of `source`, in this version's shape: an entry's after `GetEntryPayload`, and for the live source
--- the view of the account as it stands, whose actions are the stored ones and which never goes through
--- `GetEntryPayload`. Nil and the reason for an entry that is gone or cannot be read.
local function ReadPayload(source)
    if (source == LIVE) then
        return DebindStorage.BuildLiveView();
    end
    local entry = DebindStorage.GetEntry(source);
    if (not entry) then
        return nil, "GONE";
    end
    return DebindStorage.GetEntryPayload(entry);
end

--- The payload the verbs take for `source` (ReadPayload).
---
--- **Raises for an entry that is gone or unreadable**, and that cannot happen where this is asked: only once the
--- revision is found current (`PreviewSelection`, `SwitchPayloadOf`'s callers), and what the window was handed of an
--- entry at a current revision was built from a `GetEntryPayload` that answered, with every write that could
--- change that moving `storeSerial`.
local function PayloadOf(source)
    local payload, reason = ReadPayload(source);
    if (not payload) then
        error(tostring(source) .. " was found current, and its payload is gone: " .. tostring(reason), 3);
    end
    return payload;
end

--- What an add of the ticked actions asks the reader, or nil for a stale `revision`. `{ clique, hasSpecs, general, class, characters, character }`:
---
--- - `clique`: the source was made from a Clique profile, which is asked a layer and not what to take. `hasSpecs`
---   is whether a ticked action still carries a specialization restriction, which is when it is asked about those.
--- - otherwise `AddChoices`' answer: `general` and `class` say whether a ticked action sits in a cell that has
---   a place, `characters` lists `{ index, key, name, realm }` of the characters of this class with one, and
---   `character` is the `index` it starts on. **A character is answered by its `index`**, so that no key out of a
---   string somebody else wrote is handed to the window and back.
function DebindStorage.PreviewAddChoices(source, revision, ticked)
    local selection = DebindStorage.PreviewSelection(source, revision, ticked);
    if (not selection) then
        return nil;
    end
    local payload = PayloadOf(source);
    if (payload.fromAddon == DebindStorage.FROM_ADDON_CLIQUE) then
        local hasSpecs = false;
        for action in pairs(selection) do
            if (DebindStorage.CliqueActionHasSpecs(action)) then
                hasSpecs = true;
                break;
            end
        end
        return { clique = true, hasSpecs = hasSpecs };
    end
    local choices = DebindStorage.AddChoices(payload, selection);
    local characters, start = {}, nil;
    for i, owner in ipairs(choices.characters) do
        local name, realm = IdentityOf(source, payload, owner);
        characters[i] = { index = i, key = tostring(owner), name = name, realm = realm };
        if (owner == choices.character) then
            start = i;
        end
    end
    return { clique = false, general = choices.general, class = choices.class, characters = characters, character = start };
end

--- The switches `actions` name that are not in `undefined`, `UndefinedSwitchNames`' answer for the same actions: the
--- ones this profile already defines, once each, sorted.
local function DefinedSwitchNames(actions, undefined)
    local seen, names = {}, {};
    for _, name in ipairs(undefined) do
        seen[name] = true;
    end
    for _, action in ipairs(actions) do
        DebindPrivate.ForEachSwitchInAction(action, function(name)
            if (not seen[name]) then
                seen[name] = true;
                names[#names + 1] = name;
            end
        end);
    end
    sort(names);
    return names;
end

local CLIQUE_LAYERS, CLIQUE_SPECS = Constants.STORE_CLIQUE_LAYER_SET, Constants.STORE_CLIQUE_SPEC_SET;

--- Adds the ticked actions to this character's profile, badged as pending. `answers` is the window's:
--- `{ general, class, character }` (a `character` being an `index` of `PreviewAddChoices`' list, or nil for none)
--- for a source that is not Clique's, `{ layer, specs }` for one that is. Nil for a stale `revision`.
---
--- Else `{ placed, skipped, missingSwitches, absentSwitches, definedSwitches }`, or `{ reason }`, which is `NOTHING_TO_PLACE`, the
--- one reason `CommitPayload` gives. `skipped` counts what the ticked had no place for, which an unticked action is not.
--- Of the switches the placed actions use that this profile does not define, `missingSwitches` names the ones the
--- source can bring in, those it holds a row of (`PreviewImportSwitch`), and `absentSwitches` the others.
--- **Every one of them is absent for the live source**, which is this profile. `definedSwitches` names the ones the
--- profile does define: those actions follow this profile's switch from here on, whatever the source
--- set for that name. **Whether the two are set alike is not asked**: two switches worked by hand differ in little
--- but their starting value, so two that mean different things would nearly always read as the same.
---
--- **Both sources are placed through `CommitPayload`**, with the payload `PayloadOf` answered, so an entry's is
--- read once. The live source's actions are the stored ones, which `GetEntryPayload` would rewrite in place
--- (`showing-live-bindings-in-storage.md` 2-2).
function DebindStorage.PreviewAdd(source, revision, ticked, answers)
    local selection = DebindStorage.PreviewSelection(source, revision, ticked);
    if (not selection) then
        return nil;
    end
    if (luatype(answers) ~= "table") then
        error("PreviewAdd: the answers are no table", 2);
    end
    local payload = PayloadOf(source);
    local options = { selection = selection };
    if (payload.fromAddon == DebindStorage.FROM_ADDON_CLIQUE) then
        if (not CLIQUE_LAYERS[answers.layer] or (answers.specs ~= nil and not CLIQUE_SPECS[answers.specs])) then
            error("PreviewAdd: " .. tostring(answers.layer) .. " and " .. tostring(answers.specs) .. " answer no Clique question", 2);
        end
        options.layer, options.specs = answers.layer, answers.specs;
    else
        local owners = DebindStorage.AddChoices(payload, selection).characters;
        options.parts = { general = answers.general == true, class = answers.class == true,
            character = answers.character ~= nil and owners[answers.character] or nil };
    end
    local placed, skipped, actions = DebindStorage.CommitPayload(payload, options);
    if (not placed) then
        return { reason = skipped };
    end
    local undefined = DebindPrivate.UndefinedSwitchNames(actions);
    local held, missing, absent = {}, {}, {};
    if (source ~= LIVE and not DebindStorage.IsForeignPayload(payload)) then
        DebindStorage.ForEachPayloadSwitchRow(payload, function(_, name)
            held[name] = true;
        end);
    end
    for _, name in ipairs(undefined) do
        local list = held[name] and missing or absent;
        list[#list + 1] = name;
    end
    return { placed = placed, skipped = skipped, missingSwitches = missing, absentSwitches = absent,
        definedSwitches = DefinedSwitchNames(actions, undefined) };
end

--- The switches `source` holds that a share code of the ticked actions would leave out, by name, sorted: what the
--- sender may pick to carry besides (`PreviewShareCode`'s `switches`). Empty where the code carries them all. Nil
--- for a stale `revision`.
---
--- **What would travel is `FilterPayload`'s own answer**, for the live source too, whose view is a payload that
--- holds the stored actions: a second reading of which switches an action takes along would one day list a switch
--- that goes anyway, or miss one that does not.
function DebindStorage.PreviewUnusedSwitches(source, revision, ticked)
    local selection = DebindStorage.PreviewSelection(source, revision, ticked);
    if (not selection) then
        return nil;
    end
    local payload = PayloadOf(source);
    local seen, names = {}, {};
    DebindStorage.ForEachPayloadSwitchRow(DebindStorage.FilterPayload(payload, selection), function(_, name)
        seen[name] = true;
    end);
    DebindStorage.ForEachPayloadSwitchRow(payload, function(_, name)
        if (not seen[name]) then
            seen[name] = true;
            names[#names + 1] = name;
        end
    end);
    sort(names);
    return names;
end

--- The switches `source` holds that actions of this profile wait for (`CountActionsAwaitingSwitch`), by name,
--- sorted. Empty for a source that cannot be read, which the question before a delete is still asked of.
---
--- **Under `pcall`, because the delete is how an entry that cannot be read leaves**, so nothing on its way may
--- depend on reading it: a step can raise over stored bytes instead of answering a reason (`Vars` brings each
--- entry forward under its own for the same reason). The raise is still reported, since the step is ours.
function DebindStorage.PreviewAwaitedSwitches(source)
    local seen, names = {}, {};
    local ok, payload = pcall(ReadPayload, source);
    if (not ok) then
        geterrorhandler()(payload);
        return names;
    end
    if (not payload) then
        return names;
    end
    DebindStorage.ForEachPayloadSwitchRow(payload, function(_, name)
        if (not seen[name]) then
            seen[name] = true;
            if (DebindPrivate.CountActionsAwaitingSwitch(name) > 0) then
                names[#names + 1] = name;
            end
        end
    end);
    sort(names);
    return names;
end

--- The share code of the ticked actions, `{ code }`, or `{ reason }` for whatever the export turns down. Nil
--- for a stale `revision`. `switches` is an array of the names to carry besides the ones those actions use, out of
--- `PreviewUnusedSwitches`' list, or nil for none; what their expressions name goes along. A name the source does not
--- hold raises (`BuildSwitchCells`).
---
--- **The live source is read from the profile at the moment of the press**, as a "From This Account" snapshot
--- is (`BuildAccountPayload`), and never through `GetEntryPayload`, which would rewrite the stored actions in
--- place. An entry goes out through `ExportPayload` with the payload `PayloadOf` read, so it is read once and the
--- refusal of another addon's data stays that function's.
function DebindStorage.PreviewShareCode(source, revision, ticked, switches)
    local selection = DebindStorage.PreviewSelection(source, revision, ticked);
    if (not selection) then
        return nil;
    end
    if (switches ~= nil and luatype(switches) ~= "table") then
        error("PreviewShareCode: the switches are no array", 2);
    end
    local code, reason;
    if (source == LIVE) then
        code, reason = DebindStorage.EncodeExportPayload(DebindStorage.BuildAccountPayload(selection, switches));
    else
        code, reason = DebindStorage.ExportPayload(PayloadOf(source), selection, switches);
    end
    if (not code) then
        return { reason = reason };
    end
    return { code = code };
end

--- Takes the ticked or named rows out of the entry `source` (`RemoveEntryActions`), and answers `{ removed,
--- renumbered }`. Nil for a stale `revision`.
---
--- `renumbered` names, for every cell the remove took from, where each row id went: `false` for an id whose
--- action went (an emptied cell's ids among them), the new id for one the remove shifted down. An id not in it
--- names what it named. The window applies it to the ticks it keeps, which are filtered when read and never
--- pruned: left as they were, an id past the cut would tick the action that moved into its place.
---
--- **Raises for the live source**: nothing on it edits (`showing-live-bindings-in-storage.md` 1), and the window
--- greys the items that would ask.
function DebindStorage.PreviewRemove(source, revision, ticked)
    if (source == LIVE) then
        error("PreviewRemove: nothing is taken out of the live source", 2);
    end
    local selection = DebindStorage.PreviewSelection(source, revision, ticked);
    if (not selection) then
        return nil;
    end
    -- Before the remove, which shifts what the cells index. An entry's cell lists every index of its list
    -- (`AddCell`), so the action at `index` moves down by the number taken ahead of it.
    local renumbered = {};
    for _, cell in pairs(built[source].cells) do
        local took = 0;
        for _, index in ipairs(cell.indices) do
            local id = RowId(cell, index);
            if (selection[cell.list[index]]) then
                took = took + 1;
                renumbered[id] = false;
            elseif (took > 0) then
                renumbered[id] = RowId(cell, index - took);
            end
        end
    end
    -- **Counted over the stored lists before the write**, which `RemoveEntryActions` makes and signals inside itself.
    -- The tables of a payload `GetEntryPayload` has tightened are distinct, so at a current revision the lists hold
    -- exactly what was named. Anything else is an entry gone or changed under a revision still called current, and
    -- the map worked out above would move the window's ticks onto other actions in silence.
    local entry = DebindStorage.GetEntry(source);
    local asked, held = 0, 0;
    for _ in pairs(selection) do
        asked = asked + 1;
    end
    if (entry ~= nil and luatype(entry.payload) == "table") then
        DebindStorage.ForEachPayloadLayer(entry.payload, function(_, _, _, _, list)
            for i = 1, #list do
                if (selection[list[i]]) then
                    held = held + 1;
                end
            end
        end);
    end
    if (held ~= asked) then
        error("PreviewRemove: " .. tostring(source) .. " holds " .. held .. " of the " .. asked .. " actions it was asked for", 2);
    end
    local removed = DebindStorage.RemoveEntryActions(entry, selection);
    return { removed = removed, renumbered = renumbered };
end

--- The id of the newest entry holding a row of the switch `name`, or nil. **By id**, which is the order the
--- window lists entries in. An entry out of another addon holds no switches.
---
--- **Each read under `pcall`**, for the reason `PreviewAwaitedSwitches` gives: one damaged entry would
--- otherwise take the answer for every switch with it. Newest first, so that nothing older than the answer
--- is read.
function DebindStorage.PreviewSwitchSnapshot(name)
    local entries = { unpack(DebindStorage.GetEntries()) };
    table.sort(entries, function(a, b)
        return a.id > b.id;
    end);
    for _, entry in ipairs(entries) do
        local ok, payload = pcall(DebindStorage.GetEntryPayload, entry);
        if (not ok) then
            geterrorhandler()(payload);
        elseif (payload and not DebindStorage.IsForeignPayload(payload)) then
            local holds = false;
            DebindStorage.ForEachPayloadSwitchRow(payload, function(_, held)
                holds = holds or held == name;
            end);
            if (holds) then
                return entry.id;
            end
        end
    end
    return nil;
end

-- ---------------------------------------------------------------------------------------------
-- The Switches tab (`importing-switches-row-by-row.md` 2-1)
-- ---------------------------------------------------------------------------------------------

--- Every switch row of `source`, `{ revision, items = { { name, rows } } }`, or nil and the reason for an entry that
--- cannot be read. `revision` is what `PreviewImportSwitchRow` is handed back. The switches go by name, and a switch's
--- rows by owner as the headers of the Actions tab go (`ByOwner`), then by class (ClassBand) and by specialization.
--- **A class's cell at a specialization with no layer stays among its class's rows**, where the Actions tab heads it
--- with the cells that have nowhere to go, after every class: a header is where its actions land, and a row is the
--- cell it came from (`importing-switches-row-by-row.md` 2-4).
---
--- **Every row, whoever's it is** (owner, 2026-10-14): not this class's cells and one character's, which the add of
--- the actions takes (`AddChoices`).
---
--- A row is a record of values, `{ id, name, scope, class, spec, ownerKey, ownerName, ownerRealm, mode, resetValue,
--- expr }`. **It says the cell it came from, not a place it would land** (`importing-switches-row-by-row.md` 2-4),
--- since it lands nowhere until the reader picks a layer: `scope` is "general", "class" for the account's other cells
--- and "character", and `class` is `RecordClass`'s. The names are somebody else's text where the source is an entry.
function DebindStorage.PreviewSwitchSources(source)
    local payload, reason = ReadPayload(source);
    if (not payload) then
        return nil, reason;
    end
    local owners, ownerList, byName, items = {}, {}, {}, {};
    DebindStorage.ForEachPayloadSwitchRow(payload, function(row, name, owner, class, spec)
        local group = owners[owner];
        if (not group) then
            local ownerName, ownerRealm = IdentityOf(source, payload, owner);
            group = { tag = Tag(owner), kind = OwnerKind(owner), key = tostring(owner), name = ownerName, realm = ownerRealm };
            owners[owner] = group;
            ownerList[#ownerList + 1] = group;
        end
        local item = byName[name];
        if (not item) then
            item = { name = name, rows = {} };
            byName[name] = item;
            items[#items + 1] = item;
        end
        local scope = "character";
        if (group.kind == "account") then
            scope = class == "GENERAL" and "general" or "class";
        end
        local known = scope == "general" or DebindPrivate.PlayableClassID(class) ~= nil;
        local recordClass = RecordClass(owner, class);
        item.rows[#item.rows + 1] = {
            id = SwitchRowId(owner, class, spec, name), name = name, scope = scope, class = recordClass, spec = spec,
            ownerKey = group.key, ownerName = group.name, ownerRealm = group.realm, mode = row.mode,
            resetValue = row.resetValue, expr = row.expr,
            group = group, classKey = ClassBand(recordClass, known) .. tostring(recordClass or ""),
        };
    end);

    sort(ownerList, ByOwner);
    for i, group in ipairs(ownerList) do
        group.rank = i;
    end
    sort(items, function(lhs, rhs) return lhs.name < rhs.name; end);
    for _, item in ipairs(items) do
        sort(item.rows, function(lhs, rhs)
            if (lhs.group ~= rhs.group) then
                return lhs.group.rank < rhs.group.rank;
            elseif (lhs.classKey ~= rhs.classKey) then
                return lhs.classKey < rhs.classKey;
            end
            return lhs.spec < rhs.spec;
        end);
        for _, row in ipairs(item.rows) do
            row.group, row.classKey = nil, nil;
        end
    end
    return { revision = SerialOf(source), items = items };
end

--- The payload of `source` for `caller`, a verb of the Switches tab (PayloadOf). Raises for another addon's data, which
--- carries no switches: the window greys the tab that would ask.
local function SwitchPayloadOf(source, caller)
    local payload = PayloadOf(source);
    if (DebindStorage.IsForeignPayload(payload)) then
        error(caller .. ": another addon's data carries no switches", 3);
    end
    return payload;
end

--- Writes the row `rowId` of `source` (`PreviewSwitchSources`) on this character's layer `layerID`
--- (`ImportSwitchRow`), and answers `{ was }`, what the layer held before it as `{ mode, resetValue, expr }`, nil for a
--- layer that had no row. `{ reason = "SWITCH_MISSING" }` for a switch this profile lacks (`PreviewImportSwitch` makes
--- it). Nil for a stale `revision`, and for a layer that has no key.
---
--- **The row is read again here and never taken from the window**, so what is written is the source as it is at the
--- press.
---
--- **Raises for another addon's data**, and for an id that names no row at a current revision, which is the window's
--- defect: the rows it was handed are the ones read now.
function DebindStorage.PreviewImportSwitchRow(source, revision, rowId, layerID)
    if (revision ~= SerialOf(source)) then
        return nil;
    end
    local payload = SwitchPayloadOf(source, "PreviewImportSwitchRow");
    local owner, class, spec, name = SwitchRowAddress(rowId);
    local classes = owner ~= nil and payload.switches and payload.switches[owner];
    local specs = classes and classes[class];
    local cell = specs and specs[spec];
    local row = cell and cell[name];
    if (not row) then
        error("PreviewImportSwitchRow: " .. tostring(rowId) .. " names no row of " .. tostring(source), 2);
    end
    local written, modeOrWhy, resetValue, expr = DebindPrivate.ImportSwitchRow(name, layerID, row);
    if (not written) then
        return modeOrWhy and { reason = modeOrWhy } or nil;
    end
    return { was = modeOrWhy and { mode = modeOrWhy, resetValue = resetValue, expr = expr } or nil };
end

--- Whether this profile holds what `row`, a record of `PreviewSwitchSources`, says, at the address it came from.
---
--- **Off the record alone, with no source read and no revision asked**: the window asks this of every row it draws, at
--- every draw, since a snapshot's rows are not built again for a write to the profile, and `GetEntryPayload` cleans the
--- whole entry each time it is called. What is answered is about the row on screen, which the record is.
function DebindStorage.PreviewHoldsSwitchRow(row)
    local owner, class, spec, name = SwitchRowAddress(row.id);
    if (owner == nil) then
        error("PreviewHoldsSwitchRow: " .. tostring(row.id) .. " is the id of no row", 2);
    end
    return DebindPrivate.HoldsSwitchRow(name, owner, class, spec, row);
end

--- What bringing `name`, a switch `payload` holds and this profile lacks, writes: the plan the window shows, and the
--- rows `ImportSwitches` takes. **The one function both are made in**, so that what is shown and what is written cannot
--- come apart. Nil where the payload has no row of `name`.
---
--- **The switches its macro conditionals call come too, to the end**, where the payload holds them and this profile
--- does not: without them the conditional counts them as off. **Only a row that is written is followed**, and only
--- under the expression answer, as `BuildSwitchCells` follows one: what a row left out calls is needed by nothing that
--- comes, and under another answer the words decide nothing.
local function PlanSwitch(payload, name)
    local held = {};
    DebindStorage.ForEachPayloadSwitchRow(payload, function(row, rowName, owner, class, spec)
        local rows = held[rowName] or {};
        held[rowName] = rows;
        rows[#rows + 1] = { name = rowName, owner = owner, class = class, spec = spec, row = row };
    end);
    if (not held[name]) then
        return nil;
    end

    local plan = { names = { name }, mine = {}, absent = {}, defaults = {}, rows = 0, skipped = 0 };
    local writes, seen = {}, { [name] = true };
    local function Follow(expr)
        DebindPrivate.ForEachSwitchReadIn(expr, function(called)
            if (not seen[called]) then
                seen[called] = true;
                local list = plan.absent;
                if (DebindPrivate.ResolveSwitchDefinition(called)) then
                    list = plan.mine;
                elseif (held[called]) then
                    list = plan.names;
                end
                list[#list + 1] = called;
            end
        end);
    end

    -- `names` grows as the walk finds more, so its end is asked each time round.
    local at = 1;
    while (plan.names[at]) do
        local coming, hasRoot = plan.names[at], false;
        for _, found in ipairs(held[coming]) do
            if (DebindPrivate.TakesSwitchRowAt(found.owner, found.class, found.spec)) then
                writes[#writes + 1] = found;
                plan.rows = plan.rows + 1;
                hasRoot = hasRoot or (found.owner == DebindStorage.ACCOUNT_OWNER and found.class == "GENERAL");
                if (found.row.mode == Constants.SWITCH_MODES.EXPR and luatype(found.row.expr) == "string") then
                    Follow(found.row.expr);
                end
            else
                plan.skipped = plan.skipped + 1;
            end
        end
        if (not hasRoot) then
            plan.defaults[#plan.defaults + 1] = coming;
            writes[#writes + 1] = { name = coming, owner = DebindStorage.ACCOUNT_OWNER, class = "GENERAL", spec = 0,
                row = DebindPrivate.SWITCH_DEFAULTS };
        end
        at = at + 1;
    end

    -- The rows were walked with `pairs`, so the names were found in no order the reader could follow.
    sort(plan.names, function(lhs, rhs)
        if (lhs == name or rhs == name) then
            return lhs == name and rhs ~= name;
        end
        return lhs < rhs;
    end);
    sort(plan.mine);
    sort(plan.absent);
    sort(plan.defaults);
    return plan, writes;
end

--- PlanSwitch for `caller`, a verb of the window, at a current revision: the plan and its rows, or `{ reason }`.
local function AskSwitchPlan(source, revision, name, caller)
    local payload = SwitchPayloadOf(source, caller);
    if (DebindPrivate.ResolveSwitchDefinition(name)) then
        return { reason = "SWITCH_EXISTS" };
    end
    local plan, writes = PlanSwitch(payload, name);
    if (not plan) then
        error(caller .. ": " .. tostring(source) .. " holds no switch " .. tostring(name), 3);
    end
    plan.revision, plan.profileRevision = revision, DebindPrivate.profileSerial;
    return plan, writes;
end

--- What bringing switch `name` whole out of `source` would write, for the window to show ahead of the press:
---
--- - `names`: the switches that come, `name` first and then those the macro conditionals call, by name.
--- - `mine`: the ones they call that this profile has. None of the source's rows of them come, and mine stay as they
---   are.
--- - `absent`: the ones they call that neither has.
--- - `rows`: how many of the source's rows are written, over all of `names`; `skipped`: how many are left out because
---   the profile takes no row at their address (`TakesSwitchRowAt`).
--- - `defaults`: the ones of `names` whose General row the source does not have, made with `SWITCH_DEFAULTS`. That row
---   is not counted in `rows`, being none of the source's.
--- - `revision` and `profileRevision`: what it was read at, which `PreviewImportSwitch` is handed back.
---
--- `{ reason = "SWITCH_EXISTS" }` for a switch this profile has: the profile can have moved since the window drew, with
--- no `revision` of a snapshot to show for it. Nil for a stale `revision`. **Raises for another addon's data and for a
--- switch the source has no row of**, which at a current revision is the window's defect.
function DebindStorage.PreviewSwitchPlan(source, revision, name)
    if (revision ~= SerialOf(source)) then
        return nil;
    end
    return (AskSwitchPlan(source, revision, name, "PreviewSwitchPlan"));
end

--- Writes what `PreviewSwitchPlan` answered at `revision` and `profileRevision`, all of it or none (`ImportSwitches`),
--- and answers that plan. `{ reason = "STALE" }` where the source or the profile has moved past them: a switch made or
--- deleted since changes which names come, so what would be written is not what the reader said yes to. Raises as
--- `PreviewSwitchPlan` does.
function DebindStorage.PreviewImportSwitch(source, revision, name, profileRevision)
    if (revision ~= SerialOf(source) or profileRevision ~= DebindPrivate.profileSerial) then
        return { reason = "STALE" };
    end
    local plan, writes = AskSwitchPlan(source, revision, name, "PreviewImportSwitch");
    if (writes) then
        DebindPrivate.ImportSwitches(writes);
    end
    return plan;
end
