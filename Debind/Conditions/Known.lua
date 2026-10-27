local _, DebindPrivate = ...;
local Constants             = DebindPrivate.Constants;

local GetSpellNameAndIconID = DebindPrivate.GetSpellNameAndIconID;

--- What this binding's `known` condition asks about: the spell it names, or where it says `true`
--- the spell the binding casts (`making-known-a-spell-name.md`). nil where there is no condition,
--- and where `true` has no spell to fall back on.
---
--- **What it casts, not what the row shows.** A spec-resolved binding casts `spellToCast`, and on
--- camelot the row can show the lower of two spells while this binding casts the upper
--- (`SpecSpells.lua`); asked about `spell`, it would cast one spell under the other's `known`.
---
--- **One answer for the three places that ask.** The conditional baked into the record, the
--- solver's column key and the overview's "no spell" mark all have to name the same thing, and
--- they used to spell the derivation out one at a time.
--- A boolean is the shape that asks about the action, and `false` is one of those: it never
--- reaches storage (`GetBindingInfoForAction` strips it) but the solver models both answers on one
--- axis, and both are about the same spell.
---
--- **The action's spell is named too** (2026-09-12, owner). What goes out is then one shape
--- whatever the condition stored, and two actions asking about the same spell share a state key
--- even when one of them is a `Dispel` and the other holds the spell itself. The id is what is
--- left when the client cannot name it, which is where `[known:]` answers false anyway.
function DebindPrivate.KnownSpellAsked(binding)
    local asked = binding.conditions and binding.conditions.known;
    if (asked == nil) then
        return nil;
    end
    if (type(asked) == "boolean") then
        local spell = binding.spellToCast or binding.spell or binding.value;
        return spell and (GetSpellNameAndIconID(spell) or spell);
    end
    return asked;
end

--- What a binding that takes this entry of `SpecSpells.lua`'s list asks about: the same answer
--- `KnownSpellAsked` gives once `FillBinding` has put the entry on it.
function DebindPrivate.KnownSpellOfEntry(entry)
    return entry.known or GetSpellNameAndIconID(entry.cast) or entry.cast;
end

--- Does this binding's `known` condition have a spell to ask about? **The second condition the
--- insecure side settles by itself**, for the same reason as `SpecConditionHolds`: a spec-resolved
--- type asks about the spell this specialization resolves to (`binding.spell`), a specialization
--- that has none leaves the condition false for every press in this build, and a specialization
--- change rebuilds everything.
---
--- **Only `true` can answer no**, because only `true` asks about the action
--- (`making-known-a-spell-name.md`). A condition carrying a spell of its own asks the same
--- question whatever this specialization resolves to, and a specialization that cannot answer it
--- is answering false rather than having nothing to answer.
---
--- Only those three types can answer no. Every other type asks about a value the action stores,
--- which is there or the action would not have been built.
function DebindPrivate.KnownConditionCanHold(binding)
    local conditions = binding.conditions;
    if (conditions == nil or conditions.known ~= true) then
        return true;
    end
    if (not Constants.SPEC_RESOLVED_TYPES[binding.type]) then
        return true;
    end
    return binding.spell ~= nil;
end

--- Whether the overview should say there is no spell behind this action, one of two ways. **There is no
--- spell to ask about** (`KnownConditionCanHold`): some classes have no such spell in any specialization.
--- **Or the spell exists and is not known** (`Spells.KnownMissing`). A reader sees one thing either way,
--- that spell is not there.
---
--- **An original that took one of several entries is missing only while every entry is**
--- (`SpecSpells.lua`). The original asks about one spell, and the key still casts any other entry that is
--- known: a camelot druid who has one of Cure Poison and Abolish Poison casts it.
---
--- **`entries` is there whenever `binding.entry` is.** `GetBindingInfoForAction` refills the binding with no
--- entry passed, so `binding.entry` is only ever set from the entries `SpellForType` gave in that same
--- fill (`ActionBindings.lua`'s `FillBinding`). A resurrection gets none. The second `SpellForType` call
--- below returns that list again, since nothing runs between the two.
---
--- **The answer is for the specialization being played**, binding and entries alike, and a caller asks it
--- only of an action in a live layer (the overview's reason asks it after the off-specialization step). The
--- v1 row skipped the question for a row drawn off-world; the check is not here, because no caller asks
--- one.
function DebindPrivate.ActionHasNoSpell(action)
    local binding = DebindPrivate.GetBindingInfoForAction(action);
    if (not DebindPrivate.KnownConditionCanHold(binding)) then
        return true;
    end
    local asked = DebindPrivate.KnownSpellAsked(binding);
    if (asked == nil or not DebindPrivate.Spells.KnownMissing(asked)) then
        return false;
    end
    if (binding.entry ~= nil) then
        local _, entries = DebindPrivate.SpecSpells.SpellForType(binding.type);
        for i = 1, #entries do
            if (not DebindPrivate.Spells.KnownMissing(DebindPrivate.KnownSpellOfEntry(entries[i]))) then
                return false;
            end
        end
    end
    return true;
end
