# ConjureClock

ConjureClock is a WoW Forever addon. It tracks conjured water, food, mana gems and healthstones left on your other characters. While you play an alt, it shows a countdown and warns you before they vanish.

- A movable indicator shows each character with conjured items and the time left. Names use class colors, and hovering shows the item list.
- Warnings fire at 5, 2 and 1 minute by default. Each one can show an on-screen message, a chat line, a sound and a flash. All of these are adjustable.
- Every option is in **Esc > Options > AddOns > ConjureClock**, and also available as `/cc` commands.

## How the time is worked out

ConjureClock scans bags on the character that owns the items. It saves what it finds to account-wide saved variables, so other characters can read it. Expiry uses the best source available:

1. **Item duration:** read from the item's tooltip, if it shows one.
2. **Logout + offline limit:** the logout time plus the offline limit (default 15 minutes, adjustable).
3. **Estimate:** used when no logout was recorded, such as after a crash or disconnect. It counts from the last 30-second heartbeat. These times show with a `~` prefix.

If more than one source applies, ConjureClock uses the earliest time. Logging back in to the owning character rescans its bags and clears the timer.

## Commands

| Command | Does |
|---|---|
| `/cc` | Open options |
| `/cc lock` / `unlock` | Lock or move the indicator |
| `/cc list` | Print tracked characters |
| `/cc test` | Preview each warning |
| `/cc demo [seconds]` | Start a fake timer (default 310 s) |
| `/cc warn 5 2 1` | Set up to three warning times, in minutes |
| `/cc offline <minutes>` | Set the offline limit |
| `/cc soundfile <path>` | Use a custom sound file |
| `/cc forget <name\|demo\|all>` | Remove saved characters |
| `/cc reset` | Move the indicator back to the center |
| `/cc on` / `off` | Enable or disable |

`/conjureclock` works anywhere `/cc` does.

## Notes

- Install ConjureClock on every character. It can only see a character's items if that character has logged in with the addon enabled.
- Alt data is shared through saved variables, which the game writes when you log out. Switching characters works. Some WoW Forever beta builds lose other characters' saved data when the client restarts.
- Bags are scanned outside combat only.

## Development

Every push runs the shared checks from [42ndDesign/addon-ci](https://github.com/42ndDesign/addon-ci): luacheck and
a smoke test against a fake client, once per class. A release tag only packages and uploads if these pass.
New WoW API calls need adding to `.luacheckrc`.

## License

MIT, see [LICENSE](LICENSE).
