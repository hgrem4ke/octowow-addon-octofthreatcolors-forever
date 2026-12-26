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
| Brown | 1 or 0 | A designated tank has it |
| Green | 1, 0 or none | You do not have it, or your group or pet is fighting it |
| Game colour | none | Nobody in your group is fighting it |

The colour is re-applied whenever the game repaints the bar, when threat changes, and every 0.25 s as a safety net. If the client hides the threat value, the bar is left unchanged. Enemy nameplates must be enabled.

## Commands

| Command | Effect |
|---|---|
| `/tc` | Turn colouring on or off (the game's colour is restored) |
| `/tc menu` | Colour window (colour picker or RGB values) |
| `/tc tank` | Designate or remove your target as tank |
| `/tc list`, `/tc clear` | Show or empty the list of designated tanks |
| `/tc debug` | Show what the addon reads for your target |

Tanks are designated by hand: `/tc tank`, or right-click a group member and choose **Designate tank**.
Group pets are taken into account, and DaylightUI and EllesmereUI nameplates are supported.

## Installation

1. On GitHub, use **Code → Download ZIP** and unzip it.
2. Copy `octofthreatcolors` into `_forever_\Interface\AddOns` inside your game folder.
3. Restart the game completely (a `/reload` is not enough for new files).

## Credits

Tin and Sordurar — version 1.5.0.

## Licence

MIT, as declared in the `.toc` file.

See [CHANGELOG.md](CHANGELOG.md) for the history of this repository.
