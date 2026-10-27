local _, DebindUI = ...;

-- What a press is as a key: the one place the client's own names and the chord order are applied, for every
-- frame that reads the keyboard or the mouse as a key (the key assign window, a row in the bind mode).
local KeyInput = {};
DebindUI.KeyInput = KeyInput;

-- `input` is what a script is given: a key name, a mouse button ("LeftButton", "Button4"), or the wheel's
-- "MOUSEWHEELUP" and "MOUSEWHEELDOWN". The chord is read from the modifiers held at the instant it is called.
-- nil for none: a modifier alone is half a chord, and "UNKNOWN" is a key the client has no name for.
function KeyInput.Chord(input)
	if (input == nil or input == "UNKNOWN") then
		return nil;
	end
	local key = GetConvertedKeyOrButton(input);
	if (IsMetaKey(key)) then
		return nil;
	end
	return CreateKeyChordStringUsingMetaKeyState(key);
end
