# Contributing

Thanks for helping out! This guide covers how the mod is built, tested and changed.

## Ground rules

- **The game's data is the authority.** Read rules from `GameInfo`, never hardcode them, and never guess at an API. If official scripts do not use a function, guard the call or leave it out.
- **Unmodded game only.** Use the base game and official DLC as references for rules and APIs. Read another mod only to stay compatible with it.
- **Suggest, never act.** The mod places map tacks and nothing else.
- **No spoilers.** Ignore unrevealed tiles and resources.
- **No dependencies** or external services.

## Setup

You need Windows, Civilization VI with Gathering Storm, and a Lua interpreter on your `PATH`. The scripts look for `texlua`/`texluac` (included with MiKTeX and TeX Live), then `lua`/`luac`. Use Lua 5.3 or later.

| Command | Purpose |
| --- | --- |
| `tools\check.ps1` | Check XML, file lists and Lua syntax, then run the tests |
| `tools\deploy.ps1` | Run the checks, then mirror `mod` into the game's Mods folder |
| `tools\audit.ps1` | Check every playable leader against the game's own rules database |
| `tools\export_gamedata.ps1` | Export that database for the audit, which runs it for you |
| `tools\make_release.ps1 1.3.1` | Run the checks, then tag the current commit as `v1.3.1`. The number must match `VERSION` in `diso_main.lua` and have a section in `CHANGELOG.md`. Pushing the tag publishes a GitHub release with those notes and a zip of the mod |

Run them from PowerShell, for example:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\deploy.ps1
```

`deploy.ps1` deletes anything in the deployed `DistrictOptimizer` folder that is not in `mod`. Unsubscribe from the Workshop version before testing a deployed copy: both share a mod ID, and the game may load the Workshop files instead. `audit.ps1` reads a database the game rebuilds for each game it loads, so load a Gathering Storm game without other mods just before running it.

## Architecture

Everything the game loads is in `mod`. The Lua modules in `mod/ui` each have one job:

| Module | Job |
| --- | --- |
| `diso_main` | Button, hotkeys and overall flow |
| `diso_map` | Reads the map as the player knows it |
| `diso_rules` | Builds adjacency rules and build limits for a player |
| `diso_placement` | Decides where a district or improvement could be built |
| `diso_adjacency` | Calculates adjacency (pure) |
| `diso_solver` | Searches for the best district layout (pure) |
| `diso_improver` | Places unique improvements around the finished layout (pure) |
| `diso_cities` | Collects founded and planned cities, and explains skipped City Center tacks |
| `diso_planner` | Turns all of that into a solver problem and a plan |
| `diso_tacks` | Creates, finds, hides and removes map tacks, and tells Detailed Map Tacks about them |
| `diso_settings`, `diso_panel` | Stores and edits yield priorities, which types to plan, and which resources to keep |
| `diso_validator` | Compares our numbers with the game's |

The pure modules must not touch the game's API, which keeps them testable outside it.

## Working with other mods

**Detailed Map Tacks** keeps its own list of tacks and has to be told about changes. `diso_tacks` sends it two `LuaEvents.DMT_UpdatePinYields` calls per run. It remembers tile contents for the length of a call, so the first registers every tack and the second lets them see each other. Do not send one event per tack: it redraws every tack after each call, which took about 5 seconds for 60 tacks. Without that mod, nobody listens to the event.

The button lives in the minimap panel's `OptionsStack`. If another mod removes that control, only the hotkeys work.

## How rules work

Most adjacency comes from the `Adjacency_YieldChanges` and `District_Adjacencies` tables. Abilities, pantheons and buildings add more through modifiers. `diso_rules` recognizes those by effect type:

- `EFFECT_SOURCES` lists effects that grant adjacency.
- `LIMIT_EFFECTS` lists effects that restrict or extend placement.
- `COMFORT_EFFECTS` lists effects that grant Housing or Amenities. Only those that ask for a district on a certain tile are used, such as River Goddess and the Khmer's Holy Sites by rivers. They become rules with the made-up yield `COMFORT`, which has its own priority. The solver weighs them, but leaves them out of the reported adjacency.
- `COPY_EFFECTS` lists effects that grant adjacency again as another yield, such as Work Ethic. They raise a district's value to the solver, not its reported adjacency.

- `FEATURE_APPEAL_EFFECTS` lists effects that change the appeal of a feature, such as Brazil's rainforests.

A new leader using a known effect needs no code. For a new effect, add it to the right table and add an expectation to `tests/leaders.lua`.

## How the solver works

Trying every layout is not feasible, so the solver uses local search. It places each district greedily, then keeps moving and swapping districts while the weighted total improves. It repeats this from several starting orders and keeps the best result. Shuffling is deterministic, so the same map always gives the same plan.

`tests/solver_test.lua` compares it with brute force on small maps and with a much longer search on a full-size city. It also prints the time for a 12-city empire. The game freezes while the solver runs, so watch that number. In the game, the `PLAN` log entry includes the time taken: about 0.4 seconds for 18 cities.

## How appeal works

The game tells us each tile's appeal as it is now, including rivers, wonders and city-wide bonuses. We only work out what the plan changes. Every tile gives its neighbors the sum of the `Appeal` columns of its terrain, feature, improvement and district. Building a district replaces the improvement and any removable feature, so the neighbors' appeal shifts by the difference. `DISO_Adjacency.Develop` does that, and the solver calls it for every move when a slot depends on appeal.

Three things are not in the database, but show in the game: water always has an appeal of 0 and mountains 4, unfinished districts change nothing until they are done (we count our own ahead of time), and a pillaged improvement seems to cost its own tile and its neighbors 1 each until it is repaired. That last one rests on a single Camp, so we do not correct for it.

`Adjacent_AppealYieldChanges` lists what a Preserve's buildings add to the tiles around it, and `AppealHousingChanges` its housing. The first become rules with the made-up yield `APPEAL`, which stays out of the reported adjacency, like `COMFORT`. It has no priority of its own: `APPEAL_VALUE` makes it outweigh adjacency, and Preserves are off by default because of that. Building on a tile a Preserve could use marks it `spoiled`, and `WeighAppeal` in `diso_planner` charges the Preserve for each: a cost rather than a ban, so it can still be planned beside tacks that have to stay. A district can change a Preserve's yields from two tiles away, so the solver also scores Preserves in the second ring around each move.

## How improvements are placed

No unique improvement feeds a district's adjacency, so `diso_improver` runs once the districts stand. It hands the solver a second problem: the districts stay fixed, and each city gets a few slots per improvement. District adjacency weighs so much there that no improvement is worth lowering it, for example by clearing woods next to a Holy Site. Improvements that boost their own kind need a partner, so every slot earns a tiny extra amount that lets a first one be placed before the next. Any that end up earning and giving nothing are dropped.

`GetImprovements` in `diso_rules` picks them from the game's data, not by name: every unique improvement with a yield that depends on its tile. Those yields come from three places:

- the `Improvement_Adjacencies` table
- `ImprovementModifiers` that adjust a plot's yield. `CONDITIONS` lists the requirements we understand; others are logged as `Unsupported improvement modifier`
- `YieldFromAppeal`

`CanImprove` in `diso_placement` covers the placement columns. The database does not explain `BuildInLine` and `BuildOnFrontier`, which only the Great Wall uses among the improvements we plan. We follow its description, "in a line along the borders of your empire": each segment is on owned land next to a tile that is not ours, and touches at most two others, without three in a bunch.

## Tests

| File | Covers |
| --- | --- |
| `tests/adjacency_test.lua` | The adjacency calculation |
| `tests/solver_test.lua` | Solver quality, constraints and speed |
| `tests/appeal_test.lua` | Appeal after building, and placing Preserves, against an independent count |
| `tests/improver_test.lua` | Picking tiles for improvements |
| `tests/smoke_test.lua` | The whole mod running against a small fake game |
| `tests/leaders.lua` | Every playable leader against real data, through `tools\audit.ps1` |

The fake game only knows what we taught it. When the real game behaves differently, make the fake match, confirm the test fails, and then fix the mod.

## Testing in the game

Passing tests are not enough: try every change in the game. Close it before deploying: it reloads changed mod files at once, so `deploy.ps1` refuses to run while it is open.

Press **Ctrl+L** to plan and also compare our numbers with the game's. The result goes to `%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs\Lua.log`:

| Line | Meaning |
| --- | --- |
| `PLAN` | The suggested layout, and how long it took. `PLAN turn 9 for Babylon` when only one city was planned |
| `SKIPPED` | A City Center tack where no city can be founded, and why |
| `RELABEL` | A city you founded or renamed, how many tacks took its name, and which city centers the tacks serve |
| `DISTRICT` | Who owns each district near our cities, and whether it is finished or pillaged |
| `CHECK` | How many adjacency values were compared, how many differ, and how many of those are unexplained |
| `MISMATCH` | A value that differs, with the rules and neighbors involved |
| `APPEAL` | What is left of each tile's appeal after subtracting what its neighbors give, and on how many tiles. Water and mountains are left out. Rivers, pillaged tiles, wonders and city-wide bonuses explain a few values; many different ones mean our sums are wrong. Each `odd` tile, other than 0 or +1 by a river, is listed with what its neighbors should give |
| `PLACEMENT` | On how many tiles we and the game agree that a district or improvement fits, with up to three examples of each kind of difference. If the game does not let interface scripts ask about improvements, only our own count is shown |
| `UNIQUE` | The same comparison for other civilizations' unique districts, using only their basic rules |
| `RULES` | The adjacency rules seen so far |

Some differences are expected:

- **Near unexplored tiles:** the game counts them, we do not.
- **Near inactive tiles** (unfinished districts, or anything pillaged): the game does not count them. We do, because the plan assumes they will be completed or repaired.
- **`only ours` placements:** the game rejects districts you cannot build yet or the city already has, tiles you do not own, and resources you cannot clear yet.
- **`only engine` Aqueducts:** the function we compare with does not seem to check for a river, mountain or fresh water. We do.

Anything else is worth investigating, especially a `MISMATCH` with `placeable true`.

## Making a change

- Branch from the default branch and keep commits small, with one idea in each.
- Write short, readable Lua. Comment only what the code cannot say itself.
- List new files under `<Files>` in `DistrictOptimizer.modinfo`, and new Lua modules under `ImportFiles` too. `check.ps1` catches missing `<Files>` entries.
- Keep `README.md` and the Workshop page in `docs/workshop.txt` in step, and free of technical terms. Both are for players.
- Put player-facing text in `mod/text/en_US/diso_text.xml`.
- Update `VERSION` in `diso_main.lua` when the change affects players.
- In the pull request, say what you tested in the game, and with which civilization.
- GitHub Actions runs `tools\check.ps1` on every pull request and every push to `main`. It cannot run `audit.ps1`, which needs the game.
