local ADDON_NAME, DebindPrivate = ...;
local L                       = DebindPrivate.L;
local Constants               = DebindPrivate.Constants;

--- What to write where a key goes; not for a nil key, which each place words itself. Here because
--- DebindUI's model reads no client global (`tools/check-model.js`).
---
--- **The key is made plain and not the answer**: a string somebody else wrote holds any text as a key, and
--- the client's own answer for a gamepad button is markup that has to draw.
function DebindPrivate.GetKeyDisplayText(key)
    return GetBindingText(DebindPrivate.PlainActionText(key));
end

--- `UnitName`'s two returns, or nil where the unit has no name to give.
---
--- 12.1 can answer with secrets for units outside our access (arena enemies). A secret name
--- cannot be formatted or concatenated, and **either half secret is no name at all**: a first
--- name kept alone is not one person on camelot. Every caller treats nil as "nothing to show".
function DebindPrivate.PlainUnitName(unit)
    local name, second = UnitName(unit);
    if (issecretvalue and (issecretvalue(name) or issecretvalue(second))) then
        return nil;
    end
    return name, second;
end

--- **The name a character is stored and shown by**, the player's included: `UnitName`'s first
--- return alone is not one on camelot (`JoinUnitName`).
function DebindPrivate.GetUnitFullName(unit)
    local name, second = DebindPrivate.PlainUnitName(unit);
    if (not name) then
        return nil;
    end
    return DebindPrivate.JoinUnitName(name, second);
end

--- A working copy's TOC still holds the packager's keyword unsubstituted, which is what the `@`
--- test catches.
function DebindPrivate.GetVersionLabel()
    local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version");
    if (version and not version:find("@", 1, true)) then
        return version;
    end
    return DebindPrivate.DEV_STAMP or "dev";
end

--- Somebody else's text made safe to draw: at most `maxChars` characters, and no `|` left standing alone.
--- **A `|` is the client's markup** (`|c` colour, `|H` link, `|T` texture, `|n` line break), and
--- text from a string somebody else wrote could recolour a row, fake a link or stretch the list.
--- Doubled, it draws as itself. A pasted entry's name and description go through it, and so does
--- what a broken action was (`NameAndIconForAction`).
---
--- **A `||` is kept as it is.** It is one `|` already made safe: an edit box hands a typed `|` back that way,
--- and text that has been through here once comes out of a second time the same.
---
--- One line unless `multiline`: a name sits on a row, and a description is typed in a box that
--- takes line breaks. Every other control character is a space either way.
---
--- Cut before it is escaped, so the cut cannot split a doubled `|` and leave a live one. Nil for
--- anything that is not a string or is empty once trimmed.
function DebindPrivate.PlainText(text, maxChars, multiline)
    if (type(text) ~= "string") then
        return nil;
    end
    if (multiline) then
        text = text:gsub("\r\n?", "\n"):gsub("[^%S\n]+", " "):gsub("[%c]", function(c)
            return c == "\n" and c or " ";
        end);
        text = strtrim(text);
    else
        text = strtrim((text:gsub("[%c]+", " ")));
    end
    if (text == "") then
        return nil;
    end

    local count, cut = 0, nil;
    for start in text:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1;
        if (count > maxChars) then
            cut = start;
            break;
        end
    end
    if (cut) then
        text = strtrim(text:sub(1, cut - 1)) .. "...";
    end

    return (text:gsub("|+", function(run)
        return #run % 2 == 1 and run .. "|" or run;
    end));
end

--- The most letters of a name `PlainActionText` leaves. The window's own box takes 32, and what a turn into a
--- macro names it by is a client's name or a sentence of ours around a switch's (`Convert`), which run longer.
local ACTION_TEXT_MAX_CHARS = 100;

--- A text an action holds, on one line and through `PlainText`, for wherever it is drawn: the name it came
--- with, a value that names something the client did not find (`NameAndIconForAction`), the spell of a `known`
--- condition, a key. **What is looked up by the text takes the stored one**, never this.
---
--- **A second time through changes nothing**, since a stored entry's names go through it on every read
--- (`SanitizePayload`): the cut leaves room for its own three dots and for the second half of a `||` it
--- fell inside, so what it made is never cut again.
function DebindPrivate.PlainActionText(text)
    local plain = DebindPrivate.PlainText(text, math.huge) or "";
    if (DebindPrivate.PlainText(plain, ACTION_TEXT_MAX_CHARS) == plain or plain == "") then
        return plain;
    end
    return DebindPrivate.PlainText(plain, ACTION_TEXT_MAX_CHARS - 4);
end

--- A switch's name as anything on screen or in chat says it, through `PlainText`. **An action out of a string
--- somebody else wrote names a switch by any text at all**: a condition key only has to start with a `$`, and an
--- on/off/toggle target or the button of a `/click DebindSwitch` line not even that. The condition stays, marked
--- and stopping the action, since the action without it would run where its sender said it must not; so the name
--- is drawn, and has to be made safe to draw here.
---
--- Cut past what a name may hold, except for a switch this profile has: the reader picks that one by its name.
function DebindPrivate.PlainSwitchName(name)
    local maxChars = DebindPrivate.Switches[name] and math.huge or Constants.MAX_SWITCH_NAME_LETTERS + 1;
    return DebindPrivate.PlainText(name, maxChars) or "";
end

function DebindPrivate.DisplayMessage(message, r, g, b)
    if (b == nil) then
        local info = ChatTypeInfo["SYSTEM"];
        r, g, b = info.r, info.g, info.b;
    end
    if (Constants.DEBUG) then
        DEFAULT_CHAT_FRAME:AddMessage(GetTime() .. "  " .. L["_MESSAGE_PREFIX"] .. message, r, g, b);
    else
        DEFAULT_CHAT_FRAME:AddMessage(L["_MESSAGE_PREFIX"] .. message, r, g, b);
    end
end

