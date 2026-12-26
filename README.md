<!-- export-addons-octowow -->
# OctoFThreatColors — OctoWoW Forever

Recolours enemy nameplate health bars according to your threat, so you can see at a glance what you are holding.

Target client: OctoWoW Forever (interface 16001).

## How it works

For every attackable unit with a visible nameplate, the addon asks the game for your threat status and paints the health bar:

| Colour | Threat status | Meaning |
|---|---|---|
| Red | 3 | You firmly have the threat |
| Yellow | 2 | You have it but are about to lose it |
| Green | 1 or 0 | You do not have it |
| Blue | 1 or 0 | Another tank has it |
| Game colour | none | The enemy is not in combat with you |

The colour is re-applied whenever the game repaints the bar, when threat changes, and every 0.25 s as a safety net. If the client hides the threat value, the bar is left unchanged. Enemy nameplates must be enabled.

## Commands

| Command | Effect |
|---|---|
| `/tc` | Turn colouring on or off (the game's colour is restored) |
| `/tc config` | Open the colour picker window |
| `/tc color mine\|losing\|other\|tank RRGGBB` | Set a colour by hex code |
| `/tc tank [name]`, `/tc untank [name]` | Add or remove a tank by hand (without a name: your target) |
| `/tc tanks` | List the tanks added by hand |
| `/tc reset` | Restore the default colours |

Another tank is recognised by the group role TANK, the raid main tank assignment, or your manual list.
Settings are saved.

## Installation

1. On GitHub, use **Code → Download ZIP** and unzip it.
2. Copy `octofthreatcolors` into `_forever_\Interface\AddOns` inside your game folder.
3. Restart the game completely (a `/reload` is not enough for new files).

## Credits

Tin — version 1.1.0.

## Licence

MIT, as declared in the `.toc` file.

See [CHANGELOG.md](CHANGELOG.md) for the history of this repository.
