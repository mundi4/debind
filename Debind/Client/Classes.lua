local _, DebindPrivate = ...;

--- **Where the clients are asked for the same thing in different ways** (`preparing-the-code-for-camelot.md`
--- section 3). Each function here hands back one shape, and one of two rules picks how it gets it:
---
---   * **The call that answers right wherever it is there is used where it is there**, and an older
---     one where it is not (`PlayableClasses`). The call's existence decides nothing but whether it
---     can be made.
---   * **What the client's data is like comes from the client's own file** (`GameType_*.lua`, loaded
---     ahead of this one, which makes this table): whether spells have ranks, how the talent tree is
---     cut, where the book keeps the class's line. A call being there says nothing about the data.
---     Both clients are built from one code base, so what one of them has alone the other gains in a
---     later patch, as retail did in 12.1.7.
local Client = DebindPrivate.Client;

--- The classes somebody can play, as `{ id =, classFile = }`, in the client's own order.
---
--- **Camelot lists them by id, with holes.** `GetNumClasses()` is 9 there while index 6 and 10 are
--- empty and Druid is at 11, so walking to the count stops before Druid.
--- `C_SpecializationInfo.GetAllClassIDs()` is right on both: from 12.1.7 the one class menu both
--- clients load walks it and hands each id to `GetClassInfo` (`Blizzard_ClassMenu.lua`), where through
--- 12.1.5 it walked to the count. Retail before 12.1.7 does not have it, and its ids have no holes.
function Client.PlayableClasses()
    local out = {};
    local ids = C_SpecializationInfo.GetAllClassIDs and C_SpecializationInfo.GetAllClassIDs();
    if (ids) then
        for i = 1, #ids do
            local _, classFile = GetClassInfo(ids[i]);
            if (classFile) then
                out[#out + 1] = { id = ids[i], classFile = classFile };
            end
        end
        return out;
    end
    for index = 1, GetNumClasses() do
        local _, classFile, classID = GetClassInfo(index);
        if (classFile and classID) then
            out[#out + 1] = { id = classID, classFile = classFile };
        end
    end
    return out;
end
