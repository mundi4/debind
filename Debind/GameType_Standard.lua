local _, DebindPrivate = ...;

--- `Constants.GAME_TYPE` on retail. Loaded on that client only (`Debind.toc`).
DebindPrivate.GAME_TYPE = "standard";

--- What this client's data is like, under the names `GameType_Camelot.lua` answers for camelot, whose
--- comments say what each one means and why it is written down and not asked.
local Client = {};
DebindPrivate.Client = Client;

Client.SPELLS_HAVE_RANKS = false;
Client.TALENTS_IN_NAMED_GROUPS = false;

--- The book's own second line. `GetClassSkillLineInfo` is here too since 12.1.7, but Blizzard's retail
--- code never asks it and what it answers here is not measured.
function Client.ClassSkillLine()
    return C_SpellBook.GetSpellBookSkillLineInfo(Enum.SpellBookSkillLineIndex.Class);
end

--- `UnitName`'s two returns as one name. Here the second is the realm, answered only for a unit
--- from another one.
function DebindPrivate.JoinUnitName(name, realm)
    if (realm and realm ~= "") then
        return FULL_PLAYER_NAME:format(name, realm);
    end
    return name;
end
