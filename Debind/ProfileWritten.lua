local _, DebindPrivate = ...;
local Constants          = DebindPrivate.Constants;
local NOTHING_TO_REBUILD = Constants.NOTHING_TO_REBUILD;

--- How every write to the profile ends: what a person changed in their actions, switches and options.
--- `kinds` is what it wrote, out of `Constants.PROFILE_WRITES`; `NOTHING_TO_REBUILD` when it moved
--- only what no rebuild reads (announced, nothing built); nil when it wrote nothing (announced
--- nowhere). **nil is `ActionsWritten`'s answer for an empty set**, which is how a press that
--- changes nothing ends without a special path.
---
--- **Once, at the end of the operation.** An operation made of others calls their bodies, not their
--- tails, so the rebuild is asked for once and `OnProfileChanged` goes out once. In a fight too: there
--- the rebuild is refused and owed until the fight ends, while the profile has already moved.
---
--- **A write that cannot say what it wrote is taken as having written everything**: `UpdateBindings`
--- builds all of it for a `kinds` it does not know. A development build raises instead, from inside
--- `UpdateBindings`, so the trace names this function and the writer is the frame above it.
--- Claiming less than it wrote is the one mistake no later rebuild makes up for.
---
--- **The copies of what was written are made equal to their originals first** (`SyncCopies`), so
--- whatever listens for `OnProfileChanged` reads copies that already say what was written. Here because
--- it is the one place every write passes. `everyCopy` is for a writer that cannot say what it touched
--- (the kit) and makes it every copy there is.
---
--- **An operation that raises does not come here.** What it wrote before raising is in the profile
--- with nothing announced; the error is the defect to fix, not a state to recover from.
---
--- `profileSerial` counts the writes, raised once the copies are made equal and ahead of anything that can
--- raise, so that a rebuild that fails still leaves it past what was built from the cells before the write. What is
--- built from the cells of the profile (the Storage tab's preview) holds the serial it was built at, and is stale
--- from here on. The signal follows the rebuild.
DebindPrivate.profileSerial = 0;

function DebindPrivate.ProfileWritten(kinds, everyCopy)
    if (kinds == nil) then
        return;
    end
    DebindPrivate.SyncCopies(everyCopy);
    DebindPrivate.profileSerial = DebindPrivate.profileSerial + 1;
    if (kinds ~= NOTHING_TO_REBUILD) then
        DebindPrivate.UpdateBindings(kinds);
    end
    DebindPrivate.Signals:TriggerEvent(DebindPrivate.Signals.Event.OnProfileChanged);
end
