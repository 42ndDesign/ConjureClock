# Changelog

## 0.2.0
- No gameplay changes. Every change and release is now checked automatically: lint, a type check against the WoW API, and a load test in a simulated client.
- Small code cleanups those checks found.

## 0.1.1
- Key characters by GUID. WoW Forever has no realms and first names aren't unique, so two characters named "Aurless" were treated as one and the timer was lost.
- Show the class next to the name when two tracked characters share a first name.
- Add `/cc whoami` to show how the current character is identified.
- Remove the "Items vanish while logged out" option; they always do.

## 0.1.0
- First version: movable countdown indicator, warnings at 5/2/1 min with on-screen, chat, sound and flash options, settings panel and `/cc` commands.
