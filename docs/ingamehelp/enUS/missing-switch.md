<!--
**Why this page exists.** The reader has somebody else's action, or their own from a snapshot, and may never have heard
of a Switch. So it starts from what they are looking at, the mark and the line under it, and says in the same sentence
what a Switch is. On `switches.md` it was the last paragraph, and the three cases do not fit in one.

**It is opened from** the menu of an action marked for this and the (i) on the Switches side of the Storage tab.

**The words in the first sentence are the mark's own**: `ORDER_FLAG_ISSUE` and `BINDING_ERROR_UNDEFINED_SWITCH`.

**Both ways out are given, and the snapshot first**: a snapshot carries how the sender set the Switch up, and one made by
hand starts from the defaults. The one made by hand is also the only way for a Switch that is in no snapshot.

**On or off, and the key, are said after both ways**, since the reader who took the first one is left with an action that
has lost its mark and may still not run.

**A name already in use is on this page although nothing is missing then**, because the same reader meets it on the
next action they add, and nothing on screen marks it: the action works, and by a Switch that may mean something else.
-->

# What if I don't have the Switch an action uses?

An action marked *Needs checking* with **There is no Switch named $aoe** uses a Switch you do not have. A Switch is an on/off value that you turn with a key, and an action can be set to run only while it is on, or only while it is off; [](switches.md) shows what one is good for. Until you have a Switch by that name, the action does nothing, and its key runs the next action on it.

This happens because an action you add from a snapshot does not bring its Switch along, and a share code you paste is a snapshot too. It also happens when you delete a Switch that actions still use. There are two ways to get it.

1. **Add it from the snapshot.** Right-click the action and pick *Find $aoe in Storage*. That opens the *Switches* side of the snapshot that has it. Press *Add this Switch* there, and it comes with everything the sender set for it.
2. **Make it yourself.** If the chat says no snapshot holds it, press *New Switch* on the *Switches* tab and give it the same name; the $ in front is added for you. If the action came from somebody else, ask them how theirs was set up.

Either way the mark goes away. The action then runs only while the Switch is the way it asks for, on or off, which you see under *Switches* in its right-click menu. A Switch you made is off. One from a snapshot goes by the setting that is used for the character you are on. If that is *Set manually*, the Switch is on when *Starts as* is *On*, and off if not. If it is *Set automatically*, the Switch is on while its macro conditional is true. If it is *Ignored*, the action runs either way. More is in [](switch-on-or-off.md).

**The key that turns the Switch does not come with it.** That key is an action of its own, such as *Toggle $aoe*, so add it from the snapshot too if it is there, or make one as [](switches.md) shows. A Switch that is *Set automatically* or *Ignored* needs no key.

**If you already have a Switch by that name, the action uses yours.** Nothing is marked, and what the sender set for theirs is not used. Check that the two mean the same thing: your **$aoe** may be for something else. If it is, right-click the action and pick another Switch under *Switches*. If you would rather have one of the sender's settings on your Switch, open the snapshot in *Storage*, and on its *Switches* side press *Add...* beside that setting.
