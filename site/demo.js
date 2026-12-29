// A one-city sketch of what the mod does, using a few Gathering Storm adjacency rules.

const SIZE = 44;
const DIRECTIONS = [[1, 0], [0, 1], [-1, 1], [-1, 0], [0, -1], [1, -1]];
const RESTARTS = 60;

// M mountain, F woods, J rainforest, m mine, s strategic resource, w wonder, C City Center, ~ water
const ROWS = [
	"MMFF",
	".M.F.",
	"JJ..m.",
	"J..C..m",
	".....m",
	".w..s",
	"~~..",
];

// Pairs of tiles that the river runs between, from its mouth to its source
const RIVER = [
	["-2,2", "-1,2"], ["-1,1", "-1,2"], ["0,1", "-1,2"], ["0,1", "0,2"], ["0,1", "1,1"],
	["1,0", "1,1"], ["1,0", "2,0"], ["2,-1", "2,0"], ["2,-1", "3,-1"],
];

const LEVELS = [
	{ name: "Ignore", weight: 0 },
	{ name: "Low", weight: 0.5 },
	{ name: "Normal", weight: 1 },
	{ name: "High", weight: 2 },
];

const COLORS = { Science: "#1f6fb5", Faith: "#66727c", Gold: "#94690a", Production: "#a3501b", Culture: "#8a3c9c" };

const DISTRICTS = [
	{ name: "Campus", yield: "Science", icon: "M-4-12h8M-2-12v8l-8 13h20l-8-13v-8M-6 3H6", rules: [
		{ of: "M", label: "mountains" }, { of: "J", per: 2, label: "rainforest" }] },
	{ name: "Holy Site", yield: "Faith", icon: "M0-13c7 7 10 11 10 15a10 9 0 0 1-20 0c0-4 3-8 10-15M0-1c3 3 4 5 4 6a4 4 0 0 1-8 0c0-1 1-3 4-6", rules: [
		{ of: "M", label: "mountains" }, { of: "F", per: 2, label: "woods" }] },
	{ name: "Commercial Hub", yield: "Gold", icon: "M-11-1a11 11 0 1 0 22 0a11 11 0 1 0-22 0M4-5c-6-4-10 2-4 4s2 8-4 4M0-8V6", rules: [
		{ river: 2, label: "river" }] },
	{ name: "Industrial Zone", yield: "Production", icon: "M-12 10V-2l8 5v-5l8 5v-15h7v22zM-6 10V7M1 10V7", rules: [
		{ district: "Aqueduct", each: 2, label: "Aqueduct" }, { of: "s", label: "strategic resources" }, { of: "m", per: 2, label: "mines" }] },
	{ name: "Theater Square", yield: "Culture", icon: "M-11-11q11 5 22 0v9q0 9-11 13q-11-4-11-13zM-6-3h3M3-3h3M-5 3q5 5 10 0", rules: [
		{ of: "w", each: 2, label: "wonders" }] },
	{ name: "Government Plaza", color: "#33475f", icon: "M-12-4L0-12L12-4zM-8-3V7M0-3V7M8-3V7M-12 10h24", rules: [] },
	{ name: "Aqueduct", color: "#23717c", icon: "M-13-8h26M-13-3h26M-11 10V4a4 4 0 0 1 8 0v6M3 10V4a4 4 0 0 1 8 0v6", rules: [] },
];
const PLAZA = DISTRICTS.findIndex(d => d.name === "Government Plaza");
const AQUEDUCT = DISTRICTS.findIndex(d => d.name === "Aqueduct");

const tiles = readTiles();
const byKey = new Map(tiles.map((tile, index) => [tile.key, index]));
for (const tile of tiles) {
	tile.near = DIRECTIONS.map(([q, r]) => byKey.get(`${tile.q + q},${tile.r + r}`)).filter(i => i !== undefined);
	tile.river = RIVER.some(pair => pair.includes(tile.key));
}
const city = tiles.findIndex(tile => tile.type === "C");
const open = tiles.flatMap((tile, index) => ".FJ".includes(tile.type) ? [index] : []);

const levels = Object.fromEntries(Object.keys(COLORS).map(name => [name, 2]));
let plan = [];
let chosen = 0;

function readTiles() {
	return ROWS.flatMap((row, line) => {
		const r = line - 3;
		const first = Math.max(-3, -3 - r);
		return [...row].map((type, i) => {
			const q = first + i;
			return { type, q, r, key: `${q},${r}`, x: SIZE * Math.sqrt(3) * (q + r / 2), y: SIZE * 1.5 * r };
		});
	});
}

// An Aqueduct joins the City Center to a mountain or a river, but not the river between the two.
function suitsAqueduct(index) {
	const tile = tiles[index];
	const watered = RIVER.some(pair => pair.includes(tile.key) && !pair.includes(tiles[city].key));
	return tile.near.includes(city) && (watered || tile.near.some(i => tiles[i].type === "M"));
}

const canPlace = (district, index) => district !== AQUEDUCT || suitsAqueduct(index);

function bonuses(district, layout) {
	const { rules, yield: earned } = DISTRICTS[district];
	if (!earned) return [];
	const tile = tiles[layout[district]];
	const occupants = tile.near.map(i => layout.indexOf(i));
	const count = rule => {
		if (rule.river) return tile.river ? 1 : 0;
		if (rule.district) return occupants.filter(d => d >= 0 && DISTRICTS[d].name === rule.district).length;
		return tile.near.filter((i, n) => tiles[i].type === rule.of && occupants[n] < 0).length;
	};
	const found = rules.map(rule => ({ label: rule.label, amount: Math.floor(count(rule) / (rule.per || 1)) * (rule.river || rule.each || 1) }));
	const districts = occupants.filter(d => d >= 0).length + (tile.near.includes(city) ? 1 : 0);
	found.push({ label: "districts", amount: Math.floor(districts / 2) });
	found.push({ label: "Government Plaza", amount: occupants.includes(PLAZA) ? 1 : 0 });
	return found.filter(bonus => bonus.amount > 0);
}

const total = (district, layout) => bonuses(district, layout).reduce((sum, bonus) => sum + bonus.amount, 0);

function score(layout) {
	return DISTRICTS.reduce((sum, district, i) =>
		district.yield ? sum + total(i, layout) * LEVELS[levels[district.yield]].weight : sum, 0);
}

function randomizer(seed) {
	return () => (seed = (seed * 48271) % 2147483647) / 2147483647;
}

function randomLayout(random) {
	const layout = DISTRICTS.map(() => -1);
	for (const district of [AQUEDUCT, ...DISTRICTS.keys()]) {
		if (layout[district] >= 0) continue;
		const free = open.filter(i => !layout.includes(i) && canPlace(district, i));
		layout[district] = free[Math.floor(random() * free.length)];
	}
	return layout;
}

// Moves districts one at a time, trading places when a tile is taken, until nothing improves.
function improve(layout) {
	let best = score(layout);
	for (let improved = true; improved;) {
		improved = false;
		for (const district of DISTRICTS.keys()) {
			for (const target of open) {
				const from = layout[district];
				const other = layout.indexOf(target);
				if (target === from || !canPlace(district, target) || (other >= 0 && !canPlace(other, from))) continue;
				layout[district] = target;
				if (other >= 0) layout[other] = from;
				const next = score(layout);
				if (next > best) {
					best = next;
					improved = true;
				} else {
					layout[district] = from;
					if (other >= 0) layout[other] = target;
				}
			}
		}
	}
	return best;
}

// Starts from the current plan, so districts only move when that earns more.
function solve() {
	const random = randomizer(7);
	let best = plan.length ? [...plan] : randomLayout(random);
	let bestScore = improve(best);
	for (let i = 0; i < RESTARTS; i++) {
		const layout = randomLayout(random);
		const value = improve(layout);
		if (value > bestScore) [best, bestScore] = [layout, value];
	}
	return best;
}

function corners(size) {
	return Array.from({ length: 6 }, (_, i) => {
		const angle = Math.PI / 3 * i - Math.PI / 2;
		return [size * Math.cos(angle), size * Math.sin(angle)];
	});
}

function hexagon(size, x = 0, y = 0) {
	return `M${corners(size).map(([cx, cy]) => `${(x + cx).toFixed(1)} ${(y + cy).toFixed(1)}`).join("L")}Z`;
}

function riverPath() {
	return RIVER.map(pair => {
		const [a, b] = pair.map(key => tiles[byKey.get(key)]);
		const [x, y] = [(a.x + b.x) / 2, (a.y + b.y) / 2];
		const [dx, dy] = [(b.y - a.y) / (2 * Math.sqrt(3)), (a.x - b.x) / (2 * Math.sqrt(3))];
		return `M${x - dx} ${y - dy}L${x + dx} ${y + dy}`;
	}).join("");
}

const tree = (x, y) => `<path d="M${x} ${y - 15}l9 17h-18z"/><path class="lit" d="M${x} ${y - 15}l-9 17h9z"/><path d="M${x - 1.5} ${y + 2}h3v5h-3z"/>`;
const palm = (x, y) => `<circle cx="${x}" cy="${y}" r="9"/><path class="lit" d="M${x - 9} ${y}a9 9 0 0 1 9-9q-1 8-9 9"/><path d="M${x - 1.5} ${y + 7}h3v7h-3z"/>`;
const RELIEF = {
	M: `<path d="M-27 18L-5-22L8-2L13-9L28 18Z"/><path class="lit" d="M-27 18L-5-22L-3-6L-9 2L-7 18Z"/>`,
	F: tree(-12, 2) + tree(12, 0) + tree(0, 15),
	J: palm(-12, -4) + palm(11, -7) + palm(1, 9),
	m: `<path d="M-23 16Q-18-12 0-14Q18-12 23 16Z"/><path class="lit" d="M-23 16Q-18-12 0-14Q-10-4-11 16Z"/><path d="M-7 16V4a7 7 0 0 1 14 0v12z" class="shaft"/>`,
	s: `<path d="M0-17L15-4L9 15H-9L-15-4Z"/><path class="lit" d="M0-17L-15-4L-9 15L-3-2Z"/>`,
	w: `<path d="M-6 13L-4-17L0-24L4-17L6 13Z"/><path class="lit" d="M-6 13L-4-17L0-24V13Z"/><path d="M-13 13h26v6h-26z"/>`,
	C: `<path class="city" d="M-22 16V-3l7-6l7 6v5h4v-14l5-8l5 8V2h3v-6l6-5l7 5v20z"/>`,
};

const map = document.getElementById("map");
const why = document.getElementById("why");
const priorities = document.getElementById("priorities");

function drawMap() {
	const isWater = tile => tile.type === "~";
	map.innerHTML = `
		<path class="water" d="${tiles.filter(isWater).map(t => hexagon(SIZE - 1, t.x, t.y)).join("")}"/>
		<path class="land" d="${tiles.filter(t => !isWater(t)).map(t => hexagon(SIZE - 3, t.x, t.y)).join("")}"/>
		<path class="river" d="${riverPath()}"/>
		${tiles.map(t => RELIEF[t.type] ? `<g class="relief" transform="translate(${t.x} ${t.y})">${RELIEF[t.type]}</g>` : "").join("")}
		${DISTRICTS.map((d, i) => `
			<g class="district" data-district="${i}" role="button" tabindex="0"><g class="tile">
				<path class="pulse" d="${hexagon(SIZE - 1)}" style="animation-delay:${i * 0.18}s"/>
				<path d="${hexagon(SIZE - 5)}" fill="${d.color || COLORS[d.yield]}"/>
				<path class="ring" d="${hexagon(SIZE - 1)}"/>
				<path class="icon" d="${d.icon}" transform="translate(0 ${d.yield ? -9 : 0})"/>
				<text y="23"></text>
			</g></g>`).join("")}`;
}

function drawPriorities() {
	priorities.innerHTML = Object.entries(COLORS).map(([name, color]) => `
		<button type="button" id="priority-${name.toLowerCase()}" data-yield="${name}" style="--yield:light-dark(${color}, color-mix(in srgb, ${color} 55%, white))">
			<span>${name}</span><b></b><span class="pips" aria-hidden="true"><i></i><i></i><i></i></span><span class="level"><span></span><svg viewBox="0 0 10 14" width="8" height="11" aria-hidden="true"><path d="M2 5l3-3 3 3M2 9l3 3 3-3"/></svg></span>
		</button>`).join("");
}

function explain() {
	const { name, yield: earned } = DISTRICTS[chosen];
	if (!earned) return `${name}: no bonus of its own, but it boosts nearby districts`;
	const found = bonuses(chosen, plan);
	const parts = found.map(bonus => `+${bonus.amount} from ${bonus.label}`).join(", ");
	return `${name}: +${total(chosen, plan)} ${earned}${parts && ` (${parts})`}`;
}

function refresh() {
	map.querySelectorAll(".district").forEach((group, i) => {
		const { x, y } = tiles[plan[i]];
		const { name, yield: earned } = DISTRICTS[i];
		const bonus = `+${total(i, plan)}`;
		group.style.transform = `translate(${x}px, ${y}px)`;
		group.classList.toggle("chosen", i === chosen);
		group.setAttribute("aria-pressed", i === chosen);
		group.setAttribute("aria-label", earned ? `${name}, ${bonus} ${earned}` : name);
		if (earned) group.querySelector("text").textContent = bonus;
	});
	priorities.querySelectorAll("button").forEach(button => {
		const level = levels[button.dataset.yield];
		button.dataset.level = level;
		button.querySelector("b").textContent = `+${total(DISTRICTS.findIndex(d => d.yield === button.dataset.yield), plan)}`;
		button.querySelector(".level span").textContent = LEVELS[level].name;
		button.querySelectorAll("i").forEach((pip, i) => pip.classList.toggle("on", i < level));
	});
	why.textContent = explain();
}

const stopHinting = () => map.classList.remove("hinting");

function choose(target) {
	const group = target.closest(".district");
	if (!group) return false;
	chosen = Number(group.dataset.district);
	stopHinting();
	refresh();
	return true;
}

map.addEventListener("click", event => choose(event.target));
map.addEventListener("keydown", event => {
	if ((event.key === "Enter" || event.key === " ") && choose(event.target)) event.preventDefault();
});
priorities.addEventListener("click", event => {
	const button = event.target.closest("button");
	if (!button) return;
	const name = button.dataset.yield;
	levels[name] = (levels[name] + 1) % LEVELS.length;
	chosen = DISTRICTS.findIndex(d => d.yield === name);
	plan = solve();
	stopHinting();
	refresh();
});

map.classList.add("hinting");
drawMap();
drawPriorities();
plan = solve();
refresh();
