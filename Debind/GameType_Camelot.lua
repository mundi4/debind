local _, DebindPrivate = ...;

--- `Constants.GAME_TYPE` on World of Warcraft: Forever. Loaded on that client only (`Debind.toc`).
DebindPrivate.GAME_TYPE = "camelot";

--- What this client's data is like, for `Client/` and through it for everything else.
--- `GameType_Standard.lua` answers the same names for retail. **It is written down here because no
--- call tells it**: 12.1.7 gave retail every call that had been this client's alone, and retail was
--- taken for a client with ranks until this file said so.
local Client = {};
DebindPrivate.Client = Client;

--- **Spells come in ranks, each rank its own id under one name**, and a spell's subtext is its rank
--- ("Rank 1", measured on 69977).
Client.SPELLS_HAVE_RANKS = true;

--- **The talent tree is three trees, told apart by the display group a node sits in** (Balance,
--- Feral Combat, Restoration for a druid, 69977) and not by what a node costs.
Client.TALENTS_IN_NAMED_GROUPS = true;

--- The class's line of the spell book. The book's own lines are one per talent tree (its second is
--- Restoration for a druid, 69977), so this one comes from a call of its own, which may answer nothing.
function Client.ClassSkillLine()
    return C_SpellBook.GetClassSkillLineInfo();
end

--- `UnitName`'s two returns as one name. **Here the second is the surname, not a realm**, and the
--- first name alone is not unique: two characters on one realm, even on one account, can share it.
--- Joined the way the client's own camelot `NameUtil.lua` joins them.
function DebindPrivate.JoinUnitName(name, surname)
    if (surname and surname ~= "") then
        return name .. _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname;
    end
    return name;
end
