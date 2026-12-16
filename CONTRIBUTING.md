# Contributing

Thanks for helping out! This guide covers how the mod is built, tested and changed.

## Ground rules

- **The game's data is the authority.** Read rules from `GameInfo`, never hardcode them, and never guess at an API. If official scripts do not use a function, guard the call or leave it out.
- **Unmodded game only.** Use the base game and official DLC as references, not other mods.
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

Run them from PowerShell, for example:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\deploy.ps1
```

`deploy.ps1` deletes anything in the deployed `DistrictOptimizer` folder that is not in `mod`. `audit.ps1` reads a database the game writes at launch, so start a Gathering Storm game once first.
