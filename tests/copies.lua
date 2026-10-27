-- The writes the UI makes, put the way it makes them: the copies of the actions are changed and
-- handed back to `UpdateActions`. A spec that needs an
-- action's key given, taken off, moved or deleted says so through these rather than writing the
-- original, which no longer has an operation of its own for any of them. Deleting and moving are
-- core functions of their own; the rest goes through `UpdateActions`.

return function(DebindPrivate)
    local Copies = {};

    --- Hands `fn` the copies of `actions` and passes them back to `UpdateActions` when it returns.
    function Copies.Update(actions, fn)
        local copies = {};
        for i = 1, #actions do
            copies[i] = DebindPrivate.CopyOfAction(actions[i]);
        end
        fn(copies);
        DebindPrivate.UpdateActions(copies);
    end

    function Copies.SetKey(actions, key)
        Copies.Update(actions, function(copies)
            for i = 1, #copies do
                copies[i].key = key;
            end
        end);
    end

    --- [Convert to a Custom Macro]: the entry the core makes of the action, written through
    --- `ReplaceActions`. Answers whether there was a body to write.
    function Copies.ConvertToMacroText(action)
        local entry = DebindPrivate.MacroTextEntryOf(action);
        if (entry == nil) then
            return false;
        end
        DebindPrivate.ReplaceActions({ { copy = DebindPrivate.CopyOfAction(action), entry = entry } });
        return true;
    end

    function Copies.ClearKey(actions)
        Copies.SetKey(actions, nil);
    end

    function Copies.TakeBadgesOff(actions)
        Copies.Update(actions, function(copies)
            for i = 1, #copies do
                copies[i].arrivalID = nil;
            end
        end);
    end

    function Copies.Delete(actions)
        local copies = {};
        for i = 1, #actions do
            copies[i] = DebindPrivate.CopyOfAction(actions[i]);
        end
        DebindPrivate.DeleteActions(copies);
    end

    function Copies.Move(actions, layerID)
        local copies = {};
        for i = 1, #actions do
            copies[i] = DebindPrivate.CopyOfAction(actions[i]);
        end
        DebindPrivate.MoveActions(copies, layerID);
    end

    --- Copies of `actions` into a layer. Answers the copies of the new actions.
    function Copies.Copy(actions, layerID)
        local copies = {};
        for i = 1, #actions do
            copies[i] = DebindPrivate.CopyOfAction(actions[i]);
        end
        return DebindPrivate.CopyActions(copies, layerID);
    end

    --- `ReplaceActions` over one stored action: its copy goes in with `entry`.
    function Copies.Replace(action, actionType, value, props)
        return DebindPrivate.ReplaceActions({ {
            copy = DebindPrivate.CopyOfAction(action),
            entry = { type = actionType, value = value, props = props },
        } });
    end

    --- `SwapOrder` over the copies of two stored actions.
    function Copies.Swap(action, neighbor)
        return DebindPrivate.SwapOrder(
            action and DebindPrivate.CopyOfAction(action),
            neighbor and DebindPrivate.CopyOfAction(neighbor));
    end

    --- One key group onto `key`, its occupants let go of it first when `unbindOccupants`.
    function Copies.MoveKeyGroup(actions, key, occupants, unbindOccupants)
        local all = {};
        for i = 1, #actions do
            all[#all + 1] = actions[i];
        end
        local unbinding = {};
        if (unbindOccupants and occupants) then
            for i = 1, #occupants do
                all[#all + 1] = occupants[i];
                unbinding[occupants[i]] = true;
            end
        end
        Copies.Update(all, function(copies)
            for i = 1, #copies do
                if (unbinding[all[i]]) then
                    copies[i].key = nil;
                else
                    copies[i].key = key;
                end
            end
        end);
    end

    return Copies;
end
