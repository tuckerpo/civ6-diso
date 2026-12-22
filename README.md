# District Optimizer

A mod for Civilization VI that finds the best spots for your districts and marks them on the map.

Districts earn bonus yields from the tiles and districts next to them, called **adjacency bonuses**. A Campus likes mountains, for example, and an Industrial Zone likes Aqueducts. Finding the best spot for everything by hand takes a lot of counting. This mod does it with one click.

It plans all your cities **together**, so neighboring cities help each other instead of competing for the same tile. It only makes suggestions: nothing is ever built for you.

## What it does

- **Plans your whole empire,** including the districts you have already built.
- **Knows your civilization:** its unique districts, your leader's abilities, and beliefs and buildings that change the bonuses.
- **Plans ahead.** It includes districts you have not unlocked yet, and even cities you have not founded yet.
- **Places helpful neighbors too,** such as Aqueducts, Dams, Canals and the Government Plaza, where they boost the districts around them.
- **Finds homes for Preserves,** among tiles with good Appeal, with every other district planned around them. Off until you turn it on.
- **Suggests unique improvements,** such as Nubia's Pyramids or Spain's Missions, around the planned districts.
- **Follows your priorities,** if you care more about Science than Faith, for example, leaves out types you never build, and keeps the resources you want to keep.
- **Never spoils the map.** It only uses tiles and resources you have discovered.

## Installing

You need Civilization VI with the **Gathering Storm** expansion, on Windows.

### From Steam (easiest)

1. Open [District Optimizer on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3857435836) and click **Subscribe**.
2. Start the game, choose **Additional Content** in the main menu, and make sure **District Optimizer** is enabled.

Steam keeps it up to date for you.

### By hand

Only do this if you are not subscribed on Steam, so you don't end up with two copies.

1. At the top of this page, click the green **Code** button, then **Download ZIP**.
2. Open the downloaded file and find the folder named `mod` inside it.
3. Open your `Documents` folder, then `My Games`, then `Sid Meier's Civilization VI`, then `Mods`. If there is no `Mods` folder, create one.
4. Copy the `mod` folder there and rename it to `DistrictOptimizer`.
5. Start the game, choose **Additional Content** in the main menu, and make sure **District Optimizer** is enabled.

## Using it

The mod adds a button with a Campus icon to the row of buttons above the minimap.

| Do this | To |
| --- | --- |
| Left-click the button, or press **Ctrl+D** | Mark the best spots with map tacks |
| Right-click the button | Set your priorities, turn types of districts and improvements off, choose which resources to keep, plan the selected city, or hide or remove the tacks |
| Press **Ctrl+H** | Hide the tacks, or show them again |
| Select a city and press **Ctrl+K** | Plan that city alone, keeping the tacks of your other cities |

Run it again whenever something changes, such as a new city, a new belief, a newly revealed resource or more explored land. The old suggestions are replaced. To replan one city without moving the tacks of the others, use **Ctrl+K**: the other cities' tacks count as neighbors, and their tiles stay taken.

You can change the keys in the game's options, under **Optimize Districts**, **Optimize Districts of Selected City** and **Hide or Show District Tacks**.

### What the tacks mean

| Tack | Meaning |
| --- | --- |
| `DO: Babylon +4` | The district shown by the icon, for Babylon, would earn a bonus of +4 here |
| `DO: Babylon (+3 to neighbors)` | The district or improvement earns nothing itself, such as an Aqueduct, but adds 3 to the districts around it |
| `DO: Babylon +3, +2 Housing, +2 Amenities` | The city also gets Housing and Amenities because the district stands here, as with the River Goddess pantheon |
| `DO: Babylon, 4 Breathtaking, 2 Charming, +2 Housing` | A Preserve here would have 4 Breathtaking and 2 Charming tiles around it to add yields to |
| `DO: Babylon` | A district without a bonus, such as a unique one, placed where it does no harm |

The numbers assume that you build everything the mod suggests.

Tacks you placed yourself are never moved or removed, and the mod leaves their tiles free. To keep one of its suggestions for good, rename the tack so it no longer starts with `DO: `.

### Unique improvements

If your civilization has one of these improvements, the mod suggests tiles where it earns the most:

| Improvement | Civilization | Looks for |
| --- | --- | --- |
| Château | France | Rivers and wonders |
| Chemamull | Mapuche | High appeal |
| Golf Course | Scotland | City Centers and Entertainment Complexes |
| Great Wall | China | Other segments, along your border |
| Hacienda | Gran Colombia | Plantations and other Haciendas |
| Ice Hockey Rink | Canada | Tundra and snow |
| Kampung | Indonesia | Fishing Boats |
| Kurgan | Scythia | Pastures |
| Mekewap | Cree | Bonus and luxury resources |
| Mission | Spain | Campuses, Holy Sites and other continents |
| Outback Station | Australia | Pastures and other Outback Stations |
| Pairidaeza | Persia | City Centers and several districts |
| Polder | Netherlands | Other Polders |
| Pyramid | Nubia | City Centers and most districts |
| Rock-Hewn Church | Ethiopia | Mountains and hills |
| Sphinx | Egypt | Wonders and floodplains |
| Stepwell | India | Farms and Holy Sites |
| Terrace Farm | Inca | Mountains, fresh water, Aqueducts and other Terrace Farms |
| Ziggurat | Sumeria | Rivers |

Each city gets up to two of them, or up to three of a kind that boosts itself. Golf Courses and Ice Hockey Rinks are limited to one per city by the game. Those you have already built count toward the limit.

Districts come first: an improvement never takes a district's spot or lowers its bonus. Don't want them? Turn them off in the right-click panel.

### Planning future cities

Place a **City Center** map tack where you want to settle, then run the mod. It plans that spot as if your city already stood there.

Each suggested tack is labeled with its city. Name your City Center tack and its suggestions use that name. If you leave it unnamed, the mod names it **Planned city 1**, **Planned city 2** and so on. Once you found the city there, or rename it later, the labels follow the city's name.

If no city can be founded on a spot, it is skipped. Point at the button to see which tack was skipped and why. The most common reason is that it is too close to another city. If two of your tacks are too close to each other, only one of them is planned.

### Setting priorities

Mountains help both Campuses and Holy Sites, so which should get the best spot? Right-click the button and set each yield to **Ignore**, **Low**, **Normal** or **High**. The tacks update right away, and each saved game remembers its own choices.

Below the yields is an icon for each type of district and unique improvement you can plan. Click one to leave that type out, for example if you never build Neighborhoods or Dams. Districts you have already built still count as neighbors. **Reset** brings back all the defaults.

**Housing & Amenities** counts when they depend on where a district stands. With the River Goddess pantheon, for example, a Holy Site next to a river gives its city both. Each point counts half as much as a point of a yield, so River Goddess is worth +2 on **Normal**. The tack lists them after the adjacency bonus.

### Preserves and Appeal

Preserves suit a different way of playing, so they are left out until you ask for them: right-click the button and click the Preserve's icon. From then on, **Appeal comes first**. Every district goes where it helps the Preserves most or harms them least, and adjacency only decides between spots that are equally good for them.

A Preserve earns nothing itself. Its Grove and Sanctuary add yields to the unimproved tiles around it instead, and the better a tile's Appeal, the more it gets. The mod looks for the spot with the most to gain, and works out how the rest of the plan changes the Appeal there: Holy Sites, Theater Squares, Entertainment Complexes, Dams and Canals raise it, Industrial Zones and Encampments lower it, and so does clearing Woods.

**The tiles around a Preserve stay free.** No new district or unique improvement is suggested next to one unless there is no better way, because those tiles only earn while they are unimproved. Districts that raise Appeal go one step further out, where they still improve the same tiles.

The mod still plans districts that lower Appeal, just out of the way. If you don't want them, click their icons to leave them out. To give only some of your cities Preserves, turn them on, select a city and press **Ctrl+K**: your other cities keep their tacks. Preserves you have already built are always protected, even with the icon off.

The tack counts the Breathtaking (Appeal 4 or more) and Charming (2 or 3) tiles around the Preserve, once everything suggested is built. It counts only tiles that you can work and are likely to leave alone. Tiles with an improvement, a district, or a luxury or strategic resource do not count, and neither do mountains or another player's land. So leave the tiles around a Preserve unimproved.

### Keeping resources

Districts can be built over bonus resources, such as Cattle or Stone, which removes them. If you would rather keep some, for example because your pantheon improves Pastures, click their icons under **Resources to build over**. No new district is suggested on a dimmed resource. Luxury and strategic resources you have discovered are always kept.

## Using it with other mods

It needs no other mods, and has been tested together with:

- **Detailed Map Tacks**, which then shows its own yield numbers on the suggested tacks
- **More Lenses**

Some other mods change the buttons above the minimap, and ours may then be missing. **Ctrl+D** should still work.

## Good to know

- It suggests at most one new Dam and one new Canal per city each time you run it.
- It does not plan wonders or Neighborhoods.
- It does not suggest the Feitoria, Māori Pā, Open-Air Museum or Qhapaq Ñan, whose yields do not depend on a tile in your land, or the improvements you get from city-states.
- The number on an improvement's tack is what it earns because of where it stands. The yields it has everywhere are not included, and neither is the Ice Hockey Rink's bonus from a Stadium.
- Improvements count only the wonders, Farms, Pastures, Plantations and Fishing Boats you have already built.
- The Great Wall follows your borders as they are now. Run the mod again when they grow.
- It ignores Golden Age bonuses, because they end while the district stays. It also cannot see bonuses from Great People.
- Appeal is worked out as it will be once you build everything suggested. Wonders, improvements and districts you add on your own can still change it.
- The suggestions are very good, but a slightly better layout may occasionally exist.
- It has not been tested in multiplayer or without Gathering Storm, and is available in English only.

## Something wrong?

[Report it here](https://github.com/tuckerpo/civ6-diso/issues) (you need a free GitHub account). Please include:

- which civilization and leader you are playing
- what you expected, and what happened instead
- a screenshot showing the tacks

It also helps a lot to attach the game's log file:

1. In the game, press **Ctrl+L**. This runs the mod and records the details.
2. Before you start the game again, press the **Windows key + R**, paste this and press Enter: `%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs`
3. Attach the file named `Lua.log` from that folder. The game replaces it every time it starts.

Want to help improve the mod? See the [guide for developers](CONTRIBUTING.md).

## Support

The mod is free and always will be. If it saved you some counting, you can [buy me a coffee on Ko-fi](https://ko-fi.com/nergal_codes).
