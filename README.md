# District Optimizer

A Civilization VI mod that works out where your districts earn the most adjacency, then marks the spots with map tacks.

One click plans every city you own **together**, so districts in neighboring cities help each other instead of competing for the same tile. It only suggests: nothing is ever built for you.

## Features

- **Whole-empire planning.** Considers all your cities and the districts you have already built.
- **Knows your civilization.** Accounts for unique districts, leader abilities, beliefs such as Work Ethic, and buildings that change adjacency or restrict placement.
- **Plans ahead.** Includes districts you have not unlocked yet, and cities you have not founded yet.
- **Supporting districts too.** Places Aqueducts, Dams, Canals, Entertainment Complexes and the Government Plaza where they boost their neighbors.
- **Your priorities.** Choose which yields matter most, separately for each game.
- **No spoilers.** Uses only tiles and resources you have revealed.

## How to use it

The mod adds a button with a Campus icon to the toolbar above the minimap.

| Action | Result |
| --- | --- |
| Left-click the button, or press **Ctrl+D** | Plan your districts and place the tacks |
| Right-click the button | Open the priorities panel, which can also remove the tacks |

You can change the hotkey in the game's key binding options, under **Optimize Districts**.

Run it again whenever things change: a new city, a newly revealed resource, a new belief, or more of the map explored. Old suggestions are replaced.

## Reading the tacks

| Tack | Meaning |
| --- | --- |
| `DO: Campus +4` | The Campus would earn +4 adjacency here |
| `DO: Aqueduct (+3 to neighbors)` | Earns nothing itself, but adds 3 to the districts around it |
| `DO: Ikanda` | A unique district with no adjacency, placed where it does no harm |

Numbers assume the whole plan gets built.

Your own tacks are never moved or removed, and their tiles are left free. To keep a suggestion permanently, rename its tack so it no longer starts with `DO: `.

## Planning future cities

Place a **City Center** map tack where you want to settle, then run the optimizer. That spot is planned as if the city already existed.

Tacks where a city cannot be founded, such as on water or too close to another city, are skipped. The button's tooltip tells you which and why. When two tacks are too close together, only one of them is planned.

## Priorities

Mountains help Campuses and Holy Sites alike, so which should get the best spot? Right-click the button to set each yield to **Ignore**, **Low**, **Normal** or **High**. The tacks update right away, and your choices are stored in your save.

## Installation

1. Download this repository.
2. Copy the `mod` folder to `Documents\My Games\Sid Meier's Civilization VI\Mods` and rename it to `DistrictOptimizer`.
3. Start the game and enable **District Optimizer** under **Additional Content**.

The mod is built for **Gathering Storm** and does not depend on any other mod. Other rulesets are untested.

## Compatibility

Tested together with:

- **Detailed Map Tacks**, which shows live yields on the suggested tacks
- **More Lenses**

Other mods that replace the minimap toolbar may hide the button. The hotkey works without it.

## Known limitations

- Suggests at most one new Dam and one new Canal per city in each run.
- Does not plan wonders or Neighborhoods.
- Golden Age dedications that copy adjacency into another yield are ignored, because they end while the district stays. Great People with the same effect are not detected.
- Australia's appeal bonuses use the current appeal, not how new districts would change it.
- The layout search is thorough but not exhaustive, so a slightly better plan may occasionally exist.
- English only, and untested in multiplayer.
- Work Ethic has been tested only outside the game so far.

## Reporting a problem

Open an issue with your civilization, what you expected, and a screenshot of the tacks. Press **Ctrl+L** in the game to write diagnostics, then attach `Lua.log` from `%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs`. The game overwrites it at every launch, so copy it first.

Want to help? See [CONTRIBUTING.md](CONTRIBUTING.md).
