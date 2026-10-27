local _, DebindPrivate = ...;
local Constants = DebindPrivate.Constants;

local band      = bit.band;

--- Every specialization one class has, in the client's order, as `{ id = , index = , name = }`.
---
--- **The index is what the condition stores** and the id is what names a row
--- (`legacy/giving-the-spec-condition-a-class-key.md` §3). They part on a class of
--- two: its third row is index 5, not 3.
---
--- **The initial specialization is visited on top of the count, not inside it.** The count stops
--- at the named ones, and a class with two of those has its initial one at index 5 all the same
--- (`Constants.INITIAL_SPEC_INDEX`), so a loop that ran to the count would drop it and a loop that
--- ran to 5 would ask for two specializations that do not exist.
---
--- **The initial one has an id and no name**, and its row carries `name = nil` rather than a word
--- picked here. What a nameless specialization is called on screen is the drawing side's to say.
---
--- `GetSpecializationInfoForClassID` is a global rather than one of `C_SpecializationInfo`'s, and
--- it is the only way to name a specialization of a class that is not this character's.
function DebindPrivate.EnumerateClassSpecs(classID, out)
    out = out or {};
    local count = C_SpecializationInfo.GetNumSpecializationsForClassID(classID) or 0;
    for index = 1, count do
        local id, name = GetSpecializationInfoForClassID(classID, index);
        if (id) then
            out[#out + 1] = { id = id, index = index, name = name };
        end
    end
    local initialID = GetSpecializationInfoForClassID(classID, Constants.INITIAL_SPEC_INDEX);
    if (initialID) then
        out[#out + 1] = { id = initialID, index = Constants.INITIAL_SPEC_INDEX };
    end
    return out;
end

--- The name of specialization `index` of the class `classFile`, or nil where the class or the client has none: a
--- class this client does not have, an index past its last, the initial one. Nobody draws a specialization
--- under a name that is not there, so a label made of it is not made at all.
function DebindPrivate.SpecNameForClass(classFile, index)
    local classID = type(classFile) == "string" and Constants.CLASS_IDS[classFile] or nil;
    if (not classID) then
        return nil;
    end
    for _, row in ipairs(DebindPrivate.EnumerateClassSpecs(classID)) do
        if (row.index == index) then
            return row.name;
        end
    end
    return nil;
end

local specCatalog, specMaskByClassID, playableClassIDs;

--- Every class somebody can play, in the client's own order, each carrying its specializations
--- (`EnumerateClassSpecs`). The one enumeration behind both places that draw specializations by
--- name: the condition menu groups it and the tooltip flattens it.
---
--- **Not `Constants.CLASS_IDS`, which holds more than the playable classes.** That table is built
--- from `C_CreatureInfo.GetClassInfo` over a range of ids, and ids nobody can play answer it too:
--- `Adventurer` came out as a class of its own in the condition menu. The playable ones are what
--- the client's own class menu walks, which is `Client.PlayableClasses`.
---
--- **Built once and kept.** Nothing in it moves while the client is up, and both readers are on a
--- path that runs per draw.
---
--- **The order is the client's own, and it is what makes a tooltip line stable.** Walking the
--- stored set with `pairs` instead would name the same specializations in a different order on two
--- draws of one action.
function DebindPrivate.ClassSpecCatalog()
    if (specCatalog) then
        return specCatalog;
    end
    specCatalog = {};
    specMaskByClassID = {};
    playableClassIDs = {};
    for _, class in ipairs(DebindPrivate.Client.PlayableClasses()) do
        playableClassIDs[class.classFile] = class.id;
        local entry = {
            id = class.id,
            classFile = class.classFile,
            specs = DebindPrivate.EnumerateClassSpecs(class.id),
        };
        specCatalog[#specCatalog + 1] = entry;
        -- **Summed here rather than where it is asked.** The specialization judgment asks for it
        -- once per binding per rebuild, and a second table with a life of its own is a second
        -- thing to drop.
        local mask = 0;
        for i = 1, #entry.specs do
            mask = mask + Constants.SpecIndexFlag(entry.specs[i].index);
        end
        specMaskByClassID[class.id] = mask;
    end
    return specCatalog;
end

--- The id of `classFile` where somebody can play it on this client, else nil: the catalog's classes.
---
--- **The one judgment of a class nobody plays here**: `ImportAddress` turns such a cell away
--- (`UNKNOWN_CLASS`) and the window paints the class grey. Not `Constants.CLASS_NAMES`, which answers
--- for classes nobody plays (`Adventurer`): judged by it, a cell the import turns away would be drawn as
--- one somebody plays.
function DebindPrivate.PlayableClassID(classFile)
    if (playableClassIDs == nil) then
        DebindPrivate.ClassSpecCatalog();
    end
    return classFile ~= nil and playableClassIDs[classFile] or nil;
end

--- The bits one class actually carries. **The initial specialization is one of them**: it is a
--- state a character of that class can be sitting in, so leaving it out would make "while I am a
--- druid" false in one of the worlds it names.
---
--- **One mask per class and not one for all of them.** A class of two specializations has 1, 2 and
--- 5 and nothing at 3 or 4, so a shared mask would hold bits that stand for nothing there, and a
--- stored value carrying one of them would read as a specialization that does not exist.
---
--- Off the catalog, which is where it is summed. 0 for a class nobody plays, which is a class the
--- catalog does not carry.
function DebindPrivate.ClassSpecMask(classID)
    if (specMaskByClassID == nil) then
        DebindPrivate.ClassSpecCatalog();
    end
    return specMaskByClassID[classID] or 0;
end

--- One class's mask off a stored condition. nil where the class holds nothing, and **0 where what
--- is stored is not a mask at all.**
---
--- **The guard under `SanitizeAction`**, which drops a class whose value is no mask at every door.
--- An edit made with `/run` in the session reaches the rebuild through none of them, and
--- `band` on a boolean raises inside it. 0 rather than nil, because a value nobody can read must make
--- the condition true less often rather than more: the direction a keybinding addon must not fail
--- in is the one that takes somebody else's key.
local function MaskFor(specs, classID)
    local mask = specs[classID];
    if (mask == nil) then
        return nil;
    end
    if (type(mask) ~= "number") then
        return 0;
    end
    return mask;
end

--- Whether a class's whole box is ticked: every specialization of the class, the initial one
--- included. Half ticked is not whole, so the box has no third state to draw. One answer for the
--- menu's class box and the tooltip line that folds a class to its name.
function DebindPrivate.SpecSetHoldsClass(specs, classID)
    if (specs == nil) then
        return false;
    end
    local mask = MaskFor(specs, classID);
    if (mask == nil) then
        return false;
    end
    local classMask = DebindPrivate.ClassSpecMask(classID);
    if (classMask == 0) then
        return false;
    end
    return band(mask, classMask) == classMask;
end

--- Does this condition hold **one** specialization of one class.
function DebindPrivate.SpecSetHoldsIndex(specs, classID, index)
    if (specs == nil) then
        return false;
    end
    local mask = MaskFor(specs, classID);
    if (mask == nil) then
        return false;
    end
    if (index == nil) then
        return false;
    end
    return band(mask, Constants.SpecIndexFlag(index)) ~= 0;
end

--- Put one whole class in, or take it out. **Out is written as no key at all**, which is the one
--- shape a class holding nothing has, so an empty mask never has to be told from a missing one.
---
--- `specs` is the caller's own table, so a nil here is the caller's bug. The readers above accept
--- nil because for them it means "no condition".
function DebindPrivate.SetClassInSpecSet(specs, classID, turnOn)
    local mask = turnOn and DebindPrivate.ClassSpecMask(classID) or 0;
    if (mask ~= 0) then
        specs[classID] = mask;
    else
        specs[classID] = nil;
    end
    return specs;
end

--- One class's mask, guarded, for a caller outside this file. **Every reader of a stored mask goes
--- through `MaskFor`**, because the value under a class id is whatever a shared string put there
--- and `band` on a boolean raises inside the rebuild.
function DebindPrivate.SpecSetMaskFor(specs, classID)
    if (specs == nil) then
        return nil;
    end
    return MaskFor(specs, classID);
end

--- Does this condition hold **any** specialization of one class, which is what paints that class's
--- row in the menu. A class whose box is ticked answers yes and so does one with a single
--- specialization under it ticked; the two are told apart by the box, not by this.
function DebindPrivate.SpecSetHoldsAnyOfClass(specs, classID)
    if (specs == nil) then
        return false;
    end
    local mask = MaskFor(specs, classID);
    if (mask == nil) then
        return false;
    end
    return band(mask, DebindPrivate.ClassSpecMask(classID)) ~= 0;
end

--- Is there a specialization this condition holds. **A condition holding none says the same thing
--- as no condition at all**, so the menu drops it rather than keeping two ways to say it.
function DebindPrivate.SpecSetHoldsAnything(specs)
    if (specs == nil) then
        return false;
    end
    local catalog = DebindPrivate.ClassSpecCatalog();
    for i = 1, #catalog do
        if (DebindPrivate.SpecSetHoldsAnyOfClass(specs, catalog[i].id)) then
            return true;
        end
    end
    return false;
end

--- Does a condition that is there hold no specialization at all, which is the issue the reader is
--- meant to see (`BINDING_ISSUE_SPECS_NONE_SELECTED`).
---
--- **Unticking the last box is how the reader reaches it**, and the table is left standing for
--- exactly that (`ActionMenuTree.lua`'s `WriteSpecs`): switching the axis off is the `Off` radio, and a
--- key that fires nowhere is told so rather than quietly becoming a key with no condition.
function DebindPrivate.SpecSetIsEmpty(specs)
    if (specs == nil) then
        return false;
    end
    return not DebindPrivate.SpecSetHoldsAnything(specs);
end

--- The id of one of **this character's** specializations, by index. nil where the index names
--- nothing, which is what a class with fewer specializations answers for the indices it skips.
function DebindPrivate.SpecIDForIndex(index)
    if (index == nil) then
        return nil;
    end
    return (C_SpecializationInfo.GetSpecializationInfo(index));
end

--- Whether this binding's specialization condition holds for the character right now.
---
--- **The one condition answered out here instead of on the restricted side.** A specialization
--- cannot change in combat and the change rebuilds everything
--- (`Events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED`), so a binding that fails this is left out of
--- the build rather than given a state driver, a solver column and a snippet line
--- (`.zzz/clique-savedvars.md`, the `sets.specN` row).
---
--- **A nil index takes the binding out, not in.** The client documents the index as never nil and
--- none has been seen (`what-the-game-has-ready-at-login.md`). Should one come, the safe answer is
--- the one that binds nothing, since the alternative is a key that fires the wrong action.
---
--- `spec` is the world being asked about, nil for the one being played.
---
--- **An action answers this as well as a binding does.** What it reads is `conditions.specs`, and
--- `FillBinding` carries that field across untouched.
function DebindPrivate.SpecConditionHolds(actionOrBinding, spec)
    local conditions = actionOrBinding.conditions;
    local specs = conditions and conditions.specs;
    if (specs == nil) then
        return true;
    end
    -- **A condition holding nothing at all is not another specialization's.** No specialization
    -- satisfies it, so a reader waiting for the right one to come round will wait forever: the
    -- action is wrong, and it already has a word for that
    -- (`BINDING_ISSUE_SPECS_NONE_SELECTED`).
    --
    -- **The issue gate is what keeps it off the key**, the same gate every other issue goes
    -- through (`Debind.lua`). Answered `false` here as well, `BuildKeyMap` would also leave it out
    -- of `ActiveActions`, and a reader that asks only the actions in it would call a dead key
    -- fine.
    --
    -- **A set whose masks are unreadable arrives here as an empty one and takes the same road.**
    -- `MaskFor` turns a value a shared string left under a class id into 0, so it holds nothing,
    -- and `SPECS_NONE_SELECTED` is an OMIT outcome (`Constants.BINDING_ISSUE_OUTCOMES`).
    if (DebindPrivate.SpecSetIsEmpty(specs)) then
        return true;
    end
    local classID = Constants.CLASS_IDS[Constants.PLAYER_CLASS];
    if (classID == nil) then
        -- The same direction a specialization that is not settled yet takes, and for the same
        -- reason: a class nobody can name is a condition nobody can judge, and the answer that
        -- binds nothing beats the one that fires the wrong thing.
        return false;
    end
    local mask = MaskFor(specs, classID);
    if (mask == nil) then
        -- **A class with no key is a class nobody picked.** The condition names who it is for, so
        -- a class left out of it is one the key is not for.
        return false;
    end
    if (spec == nil) then
        spec = C_SpecializationInfo.GetSpecialization();
    end
    if (spec == nil) then
        return false;
    end
    return band(mask, Constants.SpecIndexFlag(spec)) ~= 0;
end
