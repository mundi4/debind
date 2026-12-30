<!--
**Why this page exists.** It answers somebody who already has a Switch and finds it other than they expected. On
`switches.md` it would stand in front of a reader who has not made one yet. The (i) beside *How it works here* opens it, and
that caption's three choices are the list the answer is given in.

**A starting value is not put back on every specialization change** (`ApplySwitchResets`): only where the setting that
answers has changed. A Switch set up only account-wide keeps its value, so "and when you change specialization" alone is
false for most Switches. `SWITCH_ANSWER_ON_DESC` and `SWITCH_ANSWER_OFF_DESC` say the same thing and move with this.

***As you left it* is the last turn by hand or by key**, not the last value: what *On* and *Off* put there is not remembered
(`SetSwitchValue`), so "comes back the way it was" is false after one of them.

**Picking *On* or *Off* turns the Switch there and then**, through the same function, and only in the setting in use. It
is said because it is one of the ways a Switch comes to be on with nobody having turned it.

**The layers are given as `ordering.md` gives them**, narrowest first, so that the two pages teach one order.

**The either/or example is pets** because no row of the condition menu holds a choice between two of them.

**The character is logged in to first** because *Set it for another* lists only the layers of the one being played
(`Switches.OverridableLayers`).

***Ignored* is shown with the case it is for**, an action shared by every character where one of them does without the
Switch. Described only by what it does, it reads as the same thing as off, which is its opposite for an action that runs
while the Switch is on.
-->

# Why is my Switch on or off?

That depends on *How it works here*, which you find on the *Switches* tab when you click the Switch.

- *Set manually*. It stays the way you last turned it, with a key or with the button on its row. When you log in, *Starts as* decides.
- *Set automatically*. It is on while the *Macro conditional* you write is true, and off while it is not. No key and no button turns it.
- *Ignored*. It does not matter here whether it is on or off: actions run as if they did not ask for it.

*Starts as* goes with *Set manually* and has three choices. *As you left it* keeps the Switch the way you last turned it yourself, separately for each character. *On* and *Off* turn it that way when you log in or reload the interface, and when a change of specialization brings a different setting into use (a Switch can have several, see below). Picked in the setting in use now, they also turn it at that moment. After that you can turn it as usual.

**One character can be different from the rest.** Say you want a Switch kept as you left it everywhere, but off at every login on your raiding character. Log in to that character, open *Set it for*, pick the character under *Set it for another*, and set *Starts as* to *Off*. Your other characters keep the setting they had.

A Switch can have several of these settings, and the narrowest one that covers you is used: this character in this specialization, then this character, then the class in this specialization, then the class, then the whole account. It is the blue one in *Set it for*. The others do nothing while you play this character in this specialization.

**Set automatically can say "either of these".** The conditions you pick in an action's menu must all be true at once. A Switch with the macro conditional **[pet:Felhunter][pet:Voidwalker]** is on while either pet is out, and an action that runs while that Switch is on runs with either. The macro conditional can ask for another Switch too, as in **[$aoe,combat]**.

**Ignored is for a character that does without the Switch.** Say an Account action uses your trinket only while **$burst** is on. On your healer you never want to turn **$burst** on, and the trinket should simply work. Make a setting for that character as above and pick *Ignored* in it, and it does. Leaving **$burst** off would do the opposite: the trinket would never be used.
