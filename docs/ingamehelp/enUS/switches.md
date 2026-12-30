<!--
**Why this page exists.** The Switches tab, the condition menu's *Switches* and the *Switch* action all open it, and none of
them says why anybody would want one. It is for somebody who has never made a Switch, and what only somebody who has one
running asks (what it starts as, one character set differently, the automatic kind, *Ignored*) is on
`switch-on-or-off.md`. A Switch that came with somebody else's action is `missing-switch.md`.

**It opens on what sends a reader there** (owner): the conditions having nothing for what they want. The first paragraph
says what a Switch is and what it does to an action in one go, since each half alone was read as a second way to do what
the condition menu already does.

**The example is several keys turned at once.** With one key, a reader who has a key free asks why not put the other
action there, and is right. How many enemies are in front of you is nothing the game's conditions answer, and no spell is
named, so the example belongs to no class.

**"the $ in front is added for you" and "A new Switch is off"** are there because a reader without them stopped at both.

**In combat is named on the key**, because that is where the difference is: the tab refuses during a fight
(`SWITCH_TOGGLE_IN_COMBAT`) and a key does not.

**The labels it names**: `SWITCHES`, `SWITCH_CREATE`, `SWITCH_CREATE_BUTTON`, `SPELL_PICKER_TITLE`,
`SPELL_PICKER_TAB_SPECIAL`, `TYPE_SETSWITCH`, `SWITCH_ACTION_*`, `SWITCH_TURN_ON`, `SWITCH_TURN_OFF`.

**Switch is a capitalised name** (owner: it is not a common noun).

**No worked macro** (owner). A line under one Switch and nothing else is a condition asked on a key pressed to use that
one thing, and a second line costs a spell name that ties the page to one class. The syntax and a link are enough.
-->

# What are Switches for?

Some things the game cannot tell Debind, such as whether you want to hit one enemy or all of them. A Switch is how you say it yourself: it is on or off, you turn it with a key, and an action can be set to run only while it is on, or only while it is off.

Say 1, 2 and 3 are your attacks for a single enemy, and you want all three to be your area attacks when a group comes.

1. Put the area attacks on 1, 2 and 3 as well, so that each key holds two actions.
2. Select the three area attacks (hold Ctrl to click more than one), right-click one of them, and under *Conditions* open *Switches* and pick *New Switch...*. Type aoe as its name; the $ in front is added for you. All three now run only while **$aoe** is on.
3. In the *Special* tab of *Add an action*, add a *Switch* action and give it a key of its own, F for example. Its right-click menu has a *Switch* row at the top: pick **$aoe** there, and leave it on *Toggles it*.

A new Switch is off, so 1, 2 and 3 are still your single-enemy attacks. Press F, in combat or out of it, and all three are your area attacks until you press F again.

The single-enemy attacks have no condition, and still do not get in the way: a press runs only the first action whose conditions are met, and actions with a condition come before those without, as [](ordering.md) explains.

The *Switches* tab lists every Switch, and shows whether each one you turn yourself is on or off. *Turn on* and *Turn off* there do what the key does, but not in combat.

Any number of actions can use the same Switch, each while it is on or while it is off. In a Custom Macro, write **[$aoe]** for on and **[no$aoe]** for off; more is in [](custom-macro.md).

Whether a Switch is on or off when you log in, and how to have one turn on and off without a key, is in [](switch-on-or-off.md). If somebody sent you an action that uses a Switch you do not have, see [](missing-switch.md).
