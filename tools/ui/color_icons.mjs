// Colour item and ore icons for the fabricator menu v3 draft (docs/specs/fabricator-menu-v3.md).
//
// Sticker style: a dark outer outline under flat two-tone fills, with a highlight
// stripe and a glow accent. Colours come from the camp-machine palette
// (assets/models/shield-generator/palette.json), the ore colours in
// src/shared/Config/MiningConfig.luau, and one accent per tier.
//
// Usage: node tools/ui/color_icons.mjs [out_dir]
// Writes one 160x160 SVG per icon into assets/ui/icons/color/ (default).

import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const OUT_DIR = process.argv[2] ?? "assets/ui/icons/color";
const OUTLINE = "#1B1E24";
const OUTLINE_WIDTH = 9;
const DETAIL_WIDTH = 2.5;

// Camp-machine palette, lightened slightly so it reads at icon size.
const C = {
	steel: "#C9D0D8",
	steelShade: "#8D97A3",
	steelDark: "#5A626C",
	sage: "#8E9A78",
	sageShade: "#646D54",
	sand: "#C9B48F",
	sandShade: "#9C875F",
	charcoal: "#3F444A",
	charcoalShade: "#2B2F33",
	yellow: "#E6AA36",
	orange: "#E07B43",
	cyan: "#5BF2FA",
	white: "#FFFFFF",
	tankWhite: "#EEF6FA",
	tankShade: "#AFC6D3",
};

// One accent per tier (glow windows, bands and tier pips).
const TIER = {
	1: { glow: "#5BF2FA", deep: "#1FA9B8" },
	2: { glow: "#86EA4A", deep: "#3E9A1E" },
	3: { glow: "#B98BFF", deep: "#6E40C9" },
	4: { glow: "#FF6276", deep: "#B0223A" },
};

const ORE = {
	Coal: { base: "#41474F", light: "#8B97A4", dark: "#25292E" },
	Iron: { base: "#7D838B", light: "#B5BBC2", dark: "#555A61", vein: "#DA894B", veinLight: "#F2B27A" },
	Lunacite: { base: "#5BC2EB", light: "#C4F1FF", dark: "#2B7DA6" },
	Crimsonite: { base: "#EB4C5B", light: "#FFA3AC", dark: "#9A2232" },
	// MiningConfig: Silver (210, 231, 241), Rosalite (244, 126, 177), Veridite (72, 214, 139).
	Silver: { base: "#9AA6AE", light: "#D2E7F1", dark: "#5F6A72", vein: "#D2E7F1", veinLight: "#FFFFFF" },
	Rosalite: { base: "#F47EB1", light: "#FFC6DE", dark: "#A8396C" },
	Veridite: { base: "#48D68B", light: "#B4F5D2", dark: "#1F8A52" },
};

// Field-item glow colours (GameConfig WORLD_ITEMS.DEFINITIONS Flare and MedGel).
const FLARE_GLOW = "#FF7896";
const FLARE_GLOW_LIGHT = "#FFD0DB";
const GEL = "#60E08E";
const GEL_DEEP = "#2E9E5C";

// A shape is { d, fill } (path) or { circle: [cx, cy, r], fill }, plus optional
// noOutline (details drawn after the outline layer only).
function el(shape, attrs) {
	if (shape.circle) {
		const [cx, cy, r] = shape.circle;
		return `<circle cx="${cx}" cy="${cy}" r="${r}" ${attrs}/>`;
	}
	const rule = shape.evenodd ? ` fill-rule="evenodd"` : "";
	return `<path d="${shape.d}"${rule} ${attrs}/>`;
}

function svg({ body, details = [], rotate = 0, scale = 1, pips = 0, tier = 1 }) {
	const outline = body
		.filter((s) => !s.noOutline)
		.map((s) =>
			el(s, `fill="${OUTLINE}" stroke="${OUTLINE}" stroke-width="${OUTLINE_WIDTH}" stroke-linejoin="round" stroke-linecap="round"`),
		)
		.join("");
	const fills = body.map((s) => el(s, `fill="${s.fill}"`)).join("");
	const lines = details
		.map((s) =>
			s.stroke
				? el(s, `fill="none" stroke="${s.stroke}" stroke-width="${s.width ?? DETAIL_WIDTH}" stroke-linecap="round" stroke-linejoin="round"`)
				: el(s, `fill="${s.fill}"`),
		)
		.join("");
	const t = `translate(80 80) rotate(${rotate}) scale(${scale}) translate(-80 -80)`;
	let pipSvg = "";
	for (let i = 0; i < pips; i++) {
		const cx = 146 - i * 17;
		pipSvg += `<circle cx="${cx}" cy="146" r="7.5" fill="${TIER[tier].glow}" stroke="${OUTLINE}" stroke-width="4"/>`;
	}
	return `<svg width="160" height="160" viewBox="0 0 160 160" xmlns="http://www.w3.org/2000/svg"><g transform="${t}">${outline}${fills}${lines}</g>${pipSvg}</svg>\n`;
}

// --- items ----------------------------------------------------------------

// basic: the starting pickaxe (not Lunar Tech): plain steel, no glow band or window, no pips.
function pickaxe(tier, basic = false) {
	const a = TIER[tier];
	return svg({
		rotate: 45,
		scale: 0.9,
		pips: basic ? 0 : tier,
		tier,
		body: [
			// handle
			{ d: "M71 44 H89 V146 Q89 153 80 153 Q71 153 71 146 Z", fill: C.sand },
			{ d: "M80 44 H89 V146 Q89 153 80 153 Z", fill: C.sandShade, noOutline: true },
			// grip wraps
			{ d: "M70 110 H90 V140 H70 Z", fill: C.charcoal },
			// thick crescent head with a shaded underside
			{ d: "M12 60 C30 28 56 14 80 14 C104 14 130 28 148 60 C128 46 104 40 80 40 C56 40 32 46 12 60 Z", fill: C.steel },
			{ d: "M12 60 C32 46 56 40 80 40 C104 40 128 46 148 60 C128 50 104 46 80 46 C56 46 32 50 12 60 Z", fill: C.steelShade, noOutline: true },
			// tier band along the head (Lunar Tech only)
			...(basic
				? []
				: [{ d: "M24 46 C42 30 60 22 80 22 C100 22 118 30 136 46 C118 36 100 31 80 31 C60 31 42 36 24 46 Z", fill: a.glow, noOutline: true }]),
			// collar, with a glow window on Lunar Tech tiers
			{ d: "M66 14 H94 Q97 14 97 17 V50 Q97 53 94 53 H66 Q63 53 63 50 V17 Q63 14 66 14 Z", fill: C.charcoal },
			...(basic ? [] : [{ d: "M71 23 H89 V40 H71 Z", fill: a.glow, noOutline: true }]),
		],
		details: [
			{ d: "M70 118 H90 M70 130 H90", stroke: C.charcoalShade, width: 3 },
			...(basic ? [{ circle: [80, 31, 5], fill: C.steelShade }] : [{ d: "M71 23 H79 V40 H71 Z", fill: C.white }]),
			{ circle: [80, 47, 2.6], fill: C.steelShade },
		],
	});
}

function bracelet(tier) {
	const a = TIER[tier];
	return svg({
		scale: 1,
		pips: tier,
		tier,
		body: [
			// band side: the outer wall visible below the top face
			{ d: "M20 70 A60 36 0 0 0 140 70 V84 A60 36 0 0 1 20 84 Z", fill: C.sageShade },
			// band top face
			{ d: "M20 70 A60 36 0 1 1 140 70 A60 36 0 1 1 20 70 Z M34 72 A46 24 0 1 0 126 72 A46 24 0 1 0 34 72 Z", fill: C.sage, evenodd: true },
			// inner wall seen through the hole (far side)
			{ d: "M34 72 A46 24 0 0 1 126 72 A46 18 0 0 0 34 72 Z", fill: C.sageShade, noOutline: true },
			// top-face highlight
			{ d: "M30 62 A56 30 0 0 1 130 62 A58 33 0 0 0 30 62 Z", fill: "#BAC5A2", noOutline: true },
			// front module and screen
			{ d: "M52 92 H108 Q114 92 114 98 V124 Q114 130 108 130 H52 Q46 130 46 124 V98 Q46 92 52 92 Z", fill: C.charcoal },
			{ d: "M54 100 H106 V122 H54 Z", fill: a.glow, noOutline: true },
		],
		details: [
			{ d: "M54 100 H72 V122 H54 Z", fill: C.white },
			{ circle: [96, 111, 4], fill: a.deep },
			{ d: "M46 118 H54 M106 118 H114", stroke: C.yellow, width: 3 },
		],
	});
}

function oxygen(tier) {
	const a = TIER[tier];
	return svg({
		rotate: 18,
		scale: 0.95,
		pips: tier,
		tier,
		body: [
			// knob and valve
			{ d: "M60 14 H100 Q104 14 104 18 V22 Q104 26 100 26 H60 Q56 26 56 22 V18 Q56 14 60 14 Z", fill: C.charcoal },
			{ d: "M72 24 H88 V40 H72 Z", fill: C.steelShade },
			// tank
			{ d: "M80 36 C98 36 108 46 108 62 V130 Q108 148 90 148 H70 Q52 148 52 130 V62 C52 46 62 36 80 36 Z", fill: C.tankWhite },
			{ d: "M92 38 C104 42 108 50 108 62 V130 Q108 148 90 148 H86 Q98 146 98 130 V62 C98 50 96 42 92 38 Z", fill: C.tankShade, noOutline: true },
			// tier band
			{ d: "M52 104 H108 V118 H52 Z", fill: a.glow, noOutline: true },
			{ d: "M52 116 H108 V120 H52 Z", fill: a.deep, noOutline: true },
		],
		details: [
			// O2 mark
			{ circle: [74, 76, 11], stroke: C.charcoal, width: 6 },
			{ d: "M88 76 Q88 70 93 70 Q98 70 98 75 Q98 79 88 88 H99", stroke: C.charcoal, width: 4.5 },
			{ d: "M60 52 V96", stroke: C.white, width: 5 },
		],
	});
}

const spaceKnife = svg({
	rotate: 45,
	scale: 0.98,
	body: [
		// blade
		{ d: "M66 96 V42 C66 32 72 20 80 10 C88 20 94 32 94 42 V96 Z", fill: C.steel },
		{ d: "M80 10 C88 20 94 32 94 42 V96 H80 Z", fill: C.steelShade, noOutline: true },
		// guard
		{ d: "M52 94 H108 Q112 94 112 98 V104 Q112 108 108 108 H52 Q48 108 48 104 V98 Q48 94 52 94 Z", fill: C.charcoal },
		{ d: "M48 94 H58 V108 H48 Z M102 94 H112 V108 H102 Z", fill: C.orange, noOutline: true },
		// handle
		{ d: "M70 108 H90 V140 Q90 148 80 148 Q70 148 70 140 Z", fill: C.charcoal },
		{ d: "M70 116 H90 V122 H70 Z M70 128 H90 V134 H70 Z", fill: C.orange, noOutline: true },
	],
	details: [
		{ d: "M80 22 V88", stroke: C.steelDark, width: 3 },
		{ circle: [80, 141, 4], fill: C.cyan },
	],
});

const energyRifle = svg({
	rotate: -28,
	scale: 0.98,
	body: [
		// stock
		{ d: "M10 88 L46 78 L50 104 L16 114 Q10 116 9 110 Z", fill: C.sand },
		// barrel and muzzle
		{ d: "M108 78 H146 V90 H108 Z", fill: C.steel },
		{ d: "M144 74 H154 V94 H144 Z", fill: C.cyan },
		// grip
		{ d: "M62 98 H80 L74 128 Q73 132 69 131 L58 129 Q55 128 56 124 Z", fill: C.charcoal },
		// body
		{ d: "M48 70 H108 Q114 70 114 76 V96 Q114 102 108 102 H48 Q42 102 42 96 V76 Q42 70 48 70 Z", fill: C.sage },
		{ d: "M42 90 H114 V96 Q114 102 108 102 H48 Q42 102 42 96 Z", fill: C.sageShade, noOutline: true },
		// energy cell
		{ d: "M82 100 H106 V114 H82 Z", fill: C.cyan },
		// scope
		{ d: "M60 56 H96 Q100 56 100 60 V66 Q100 70 96 70 H60 Q56 70 56 66 V60 Q56 56 60 56 Z", fill: C.charcoal },
	],
	details: [
		{ d: "M48 80 H104", stroke: C.orange, width: 4 },
		{ d: "M90 100 V114 M98 100 V114", stroke: "#1FA9B8", width: 2.5 },
		{ circle: [96, 63, 3.5], fill: C.cyan },
		{ d: "M112 82 H142", stroke: C.white, width: 2.5 },
	],
});

const battery = svg({
	rotate: 20,
	scale: 0.95,
	body: [
		{ d: "M70 16 H90 V28 H70 Z", fill: C.steelShade },
		{ d: "M64 24 H96 Q106 24 106 34 V136 Q106 146 96 146 H64 Q54 146 54 136 V34 Q54 24 64 24 Z", fill: C.charcoal },
		{ d: "M64 38 H96 V132 H64 Z", fill: C.cyan, noOutline: true },
		{ d: "M84 38 H96 V132 H84 Z", fill: "#2FC6D6", noOutline: true },
		{ d: "M54 120 H106 V126 H54 Z", fill: C.orange, noOutline: true },
	],
	details: [
		{ d: "M86 48 L68 88 H82 L74 116 L94 76 H80 Z", fill: C.white },
		{ d: "M68 44 V70", stroke: C.white, width: 4 },
	],
});

const repairHammer = svg({
	rotate: 40,
	scale: 0.86,
	body: [
		// handle with grip and ferrule
		{ d: "M70 54 H90 V146 Q90 154 80 154 Q70 154 70 146 Z", fill: C.charcoal },
		{ d: "M70 54 H90 V70 H70 Z", fill: C.yellow },
		{ d: "M70 140 H90 V146 H70 Z", fill: C.orange, noOutline: true },
		// head: face block and eye, then a claw curving down with a V notch at the tip
		{ d: "M28 24 Q28 18 34 18 H94 C118 18 136 34 142 64 L132 59 L127 68 C121 52 110 46 98 46 V62 H34 Q28 62 28 56 Z", fill: C.steel },
		{ d: "M28 50 H98 V62 H34 Q28 62 28 56 Z", fill: C.steelShade, noOutline: true },
		{ d: "M98 18 C120 20 136 36 142 64 L136 61 C130 40 116 28 98 26 Z", fill: "#E4E9EE", noOutline: true },
		// sage cheek panel with cyan window
		{ d: "M40 28 H70 V50 H40 Z", fill: C.sage, noOutline: true },
		{ d: "M45 33 H58 V45 H45 Z", fill: C.cyan, noOutline: true },
	],
	details: [
		{ circle: [64, 34, 2.6], fill: C.yellow },
		{ circle: [64, 44, 2.6], fill: C.yellow },
		{ d: "M70 92 H90 M70 104 H90 M70 116 H90", stroke: C.charcoalShade, width: 3 },
	],
});

// Field items (docs/assets/field-items.md): they match the Blender models' colours.
const flare = svg({
	rotate: 40,
	scale: 1.0,
	body: [
		// glass head, collar, orange tube with a yellow band, ribbed charcoal grip
		{ d: "M66 42 V30 C66 18 72 12 80 12 C88 12 94 18 94 30 V42 Z", fill: FLARE_GLOW },
		{ d: "M70 40 V30 C70 22 74 16 80 15 C76 20 76 26 76 32 V40 Z", fill: FLARE_GLOW_LIGHT, noOutline: true },
		{ d: "M63 42 H97 V54 H63 Z", fill: C.steel },
		{ d: "M66 54 H94 V112 H66 Z", fill: C.orange },
		{ d: "M84 54 H94 V112 H84 Z", fill: "#B0582C", noOutline: true },
		{ d: "M66 76 H94 V84 H66 Z", fill: C.yellow, noOutline: true },
		{ d: "M64 112 H96 V140 Q96 146 90 146 H70 Q64 146 64 140 Z", fill: C.charcoal },
	],
	details: [
		{ d: "M64 121 H96 M64 130 H96", stroke: C.charcoalShade, width: 3 },
		{ d: "M66 100 H94", stroke: C.steelDark, width: 2.5 },
		{ circle: [80, 154, 7], stroke: C.steelShade, width: 4 },
		{ d: "M58 16 L49 9 M102 16 L111 9 M56 31 H45 M104 31 H115", stroke: FLARE_GLOW, width: 4.5 },
	],
});

const medGel = svg({
	rotate: -40,
	scale: 1.04,
	body: [
		// needle shroud and nose, sand body with a gel window, yellow band, grip, orange cap
		{ d: "M72 16 H88 V30 H72 Z", fill: C.steelShade },
		{ d: "M64 44 L71 30 H89 L96 44 Z", fill: C.steel },
		{ d: "M62 44 H98 V106 H62 Z", fill: C.sand },
		{ d: "M88 44 H98 V106 H88 Z", fill: C.sandShade, noOutline: true },
		{ d: "M67 50 H93 V86 H67 Z", fill: GEL, noOutline: true },
		{ d: "M86 50 H93 V86 H86 Z", fill: GEL_DEEP, noOutline: true },
		{ d: "M62 92 H98 V99 H62 Z", fill: C.yellow, noOutline: true },
		{ d: "M60 106 H100 V128 H60 Z", fill: C.charcoal },
		{ d: "M62 128 H98 V142 Q98 148 92 148 H68 Q62 148 62 142 Z", fill: C.orange },
	],
	details: [
		{ d: "M76 57 H84 V64 H91 V72 H84 V79 H76 V72 H69 V64 H76 Z", fill: C.white },
		{ d: "M60 113 H100 M60 121 H100", stroke: C.charcoalShade, width: 3 },
		{ d: "M80 16 V8", stroke: C.steelDark, width: 3 },
	],
});

const scanner = svg({
	rotate: -14,
	scale: 0.92,
	body: [
		// antenna, chamfered sage body, charcoal grips, screen, radar dish at the front
		{ d: "M110 30 L126 8", fill: C.steelDark },
		{ d: "M40 36 L52 24 H108 L120 36 V138 Q120 146 112 146 H48 Q40 146 40 138 Z", fill: C.sage },
		{ d: "M108 24 L120 36 V138 Q120 146 112 146 H110 V36 Z", fill: C.sageShade, noOutline: true },
		{ d: "M40 106 H49 V146 H48 Q40 146 40 138 Z M111 106 H120 V138 Q120 146 112 146 H111 Z", fill: C.charcoal, noOutline: true },
		{ d: "M50 60 H110 V134 H50 Z", fill: C.charcoal, noOutline: true },
		{ d: "M55 65 H105 V129 H55 Z", fill: C.cyan, noOutline: true },
		{ circle: [80, 30, 16], fill: C.steel },
		{ circle: [80, 30, 10.5], fill: C.steelDark, noOutline: true },
		{ circle: [80, 30, 4.5], fill: C.cyan, noOutline: true },
	],
	details: [
		{ d: "M110 30 L126 8", stroke: C.steelDark, width: 5 },
		{ circle: [127, 7, 5], fill: C.orange },
		{ circle: [80, 97, 24], stroke: "#1FA9B8", width: 3 },
		{ circle: [80, 97, 12], stroke: "#1FA9B8", width: 3 },
		{ d: "M58 97 H102 M80 68 V126", stroke: "#1FA9B8", width: 2.5 },
		{ circle: [91, 86, 4.5], fill: C.orange },
		{ d: "M44 112 H49 M44 120 H49 M44 128 H49 M111 112 H116 M111 120 H116 M111 128 H116", stroke: C.charcoalShade, width: 2.5 },
		{ d: "M58 69 V90", stroke: C.white, width: 3.5 },
	],
});

const dataTape = svg({
	rotate: -12,
	scale: 0.95,
	body: [
		// charcoal cartridge, sand label with a cyan stripe, reel window
		{ d: "M22 44 Q22 36 30 36 H130 Q138 36 138 44 V120 Q138 128 130 128 H30 Q22 128 22 120 Z", fill: C.charcoal },
		{ d: "M34 46 H126 V80 H34 Z", fill: C.sand, noOutline: true },
		{ d: "M34 46 H126 V53 H34 Z", fill: C.cyan, noOutline: true },
		{ d: "M48 88 H112 V116 H48 Z", fill: C.charcoalShade, noOutline: true },
		{ circle: [64, 102, 10], fill: C.steel, noOutline: true },
		{ circle: [96, 102, 10], fill: C.steel, noOutline: true },
	],
	details: [
		{ d: "M42 62 H104 M42 71 H90", stroke: C.sandShade, width: 3 },
		{ circle: [64, 102, 3.5], fill: C.charcoal },
		{ circle: [96, 102, 3.5], fill: C.charcoal },
		{ d: "M74 102 H86", stroke: "#6B4A2E", width: 4 },
		{ circle: [30, 44, 2.6], fill: C.steelShade },
		{ circle: [130, 44, 2.6], fill: C.steelShade },
	],
});

// --- ores -----------------------------------------------------------------

function chunk(o, veins) {
	return svg({
		body: [
			{ d: "M24 96 L40 52 L78 34 L120 44 L140 84 L124 122 L80 134 L36 124 Z", fill: o.base },
			{ d: "M40 52 L78 34 L120 44 L96 70 L58 72 Z", fill: o.light, noOutline: true },
			{ d: "M96 70 L120 44 L140 84 L124 122 L104 100 Z", fill: o.dark, noOutline: true },
			...(veins ?? []),
		],
		details: [
			{ d: "M58 72 L96 70 L104 100 L72 108 L58 72", stroke: o.dark, width: 2.5 },
			{ d: "M24 96 L58 72 M72 108 L80 134", stroke: o.dark, width: 2.5 },
		],
	});
}

function crystals(o) {
	return svg({
		body: [
			// back crystal
			{ d: "M92 40 L112 22 L124 46 L118 112 L96 112 Z", fill: o.dark },
			// main crystal
			{ d: "M58 118 L60 42 L80 14 L100 42 L102 118 Z", fill: o.base },
			{ d: "M80 14 L100 42 L102 118 L80 118 Z", fill: o.dark, noOutline: true },
			{ d: "M66 46 L80 22 L80 110 L66 110 Z", fill: o.light, noOutline: true },
			// front-left crystal
			{ d: "M34 124 L30 80 L44 62 L58 82 L60 124 Z", fill: o.base },
			{ d: "M44 62 L58 82 L60 124 L46 124 Z", fill: o.dark, noOutline: true },
			// rock base
			{ d: "M22 120 Q24 110 36 110 H124 Q138 110 140 120 L134 140 H28 Z", fill: "#5A5F66" },
			{ d: "M24 128 H138 L134 140 H28 Z", fill: "#41454B", noOutline: true },
		],
		details: [{ d: "M70 52 L76 40", stroke: C.white, width: 4 }],
	});
}

// --- HUD clock status (docs/systems/HUDController.md, "Clock status icons") ----------

const SUN = { rays: "#FFB02E", disc: "#FFD447", light: "#FFF0A8", shade: "#F29A24" };
const MOON = { base: "#E4EAF6", shade: "#A9B5CC", crater: "#C2CCDE", star: "#9FE8FF" };
const FIRE = { outer: "#FF6A3D", mid: "#FFA53A", core: "#FFE27A" };
const ROCK = { base: "#6E625C", light: "#9A8C84", dark: "#463D39" };

function polar(r, degrees) {
	const a = (degrees * Math.PI) / 180;
	return [80 + r * Math.cos(a), 80 + r * Math.sin(a)];
}

function fmt([x, y]) {
	return `${x.toFixed(1)} ${y.toFixed(1)}`;
}

// A four-point sparkle centred on (cx, cy).
function sparkle(cx, cy, r, fill) {
	const w = r * 0.32;
	return {
		d: `M${cx} ${cy - r} Q${cx + w} ${cy - w} ${cx + r} ${cy} Q${cx + w} ${cy + w} ${cx} ${cy + r} Q${cx - w} ${cy + w} ${cx - r} ${cy} Q${cx - w} ${cy - w} ${cx} ${cy - r} Z`,
		fill,
	};
}

function sun() {
	let rays = "";
	for (let i = 0; i < 8; i++) {
		const angle = i * 45 - 90;
		rays += `M${fmt(polar(44, angle - 13))} L${fmt(polar(72, angle))} L${fmt(polar(44, angle + 13))} Z `;
	}
	return svg({
		body: [
			{ d: rays.trim(), fill: SUN.rays },
			{ circle: [80, 80, 40], fill: SUN.disc },
			// lower-right shade and an upper-left highlight
			{ d: `M${fmt(polar(40, 10))} A40 40 0 0 1 ${fmt(polar(40, 100))} A46 46 0 0 0 ${fmt(polar(40, 10))} Z`, fill: SUN.shade, noOutline: true },
		],
		details: [{ d: "M56 76 A26 26 0 0 1 76 56", stroke: SUN.light, width: 7 }],
	});
}

// A crescent: the outer disc less an offset disc, with craters and two sparkles.
function moon() {
	const [ax, ay, ar] = [76, 82, 54];
	const [bx, by, br] = [104, 62, 46];
	const dx = bx - ax;
	const dy = by - ay;
	const d = Math.hypot(dx, dy);
	const a = (ar * ar - br * br + d * d) / (2 * d);
	const h = Math.sqrt(ar * ar - a * a);
	const mx = ax + (a * dx) / d;
	const my = ay + (a * dy) / d;
	const p1 = [mx + (h * dy) / d, my - (h * dx) / d];
	const p2 = [mx - (h * dy) / d, my + (h * dx) / d];
	const crescent = `M${fmt(p1)} A${ar} ${ar} 0 1 0 ${fmt(p2)} A${br} ${br} 0 0 1 ${fmt(p1)} Z`;
	return svg({
		body: [
			{ d: crescent, fill: MOON.base },
			{ circle: [52, 104, 7], fill: MOON.crater, noOutline: true },
			{ circle: [72, 122, 5], fill: MOON.crater, noOutline: true },
			{ circle: [40, 78, 5], fill: MOON.crater, noOutline: true },
			sparkle(108, 70, 13, MOON.star),
			sparkle(136, 34, 10, MOON.star),
		],
		details: [{ d: `M38 60 Q44 44 58 36`, stroke: "#FFFFFF", width: 5 }],
	});
}

// A rock falling to the lower left with its flame trail behind it.
function meteor() {
	return svg({
		body: [
			{ d: "M30 104 Q46 62 120 18 Q150 6 140 36 Q100 110 58 132 Z", fill: FIRE.outer },
			{ d: "M44 102 Q62 70 120 30 Q136 24 130 40 Q98 98 60 120 Z", fill: FIRE.mid, noOutline: true },
			{ d: "M56 100 Q76 76 116 44 Q124 42 120 50 Q94 90 64 110 Z", fill: FIRE.core, noOutline: true },
			{ d: "M24 112 L36 88 L62 80 L82 96 L80 122 L58 140 L32 134 Z", fill: ROCK.base },
			{ d: "M62 80 L82 96 L80 122 L58 140 L66 110 Z", fill: ROCK.dark, noOutline: true },
			{ d: "M36 88 L62 80 L54 94 L34 104 Z", fill: ROCK.light, noOutline: true },
			{ circle: [46, 118, 6], fill: ROCK.dark, noOutline: true },
		],
	});
}

const icons = {
	HudSun: sun(),
	HudMoon: moon(),
	HudMeteorShower: meteor(),
	LunarBraceletT1: bracelet(1),
	LunarBraceletT2: bracelet(2),
	LunarBraceletT3: bracelet(3),
	Pickaxe: pickaxe(1, true),
	LunarTechPickaxeT2: pickaxe(2),
	LunarTechPickaxeT3: pickaxe(3),
	LunarTechPickaxeT4: pickaxe(4),
	OxygenCapacityUpgradeT1: oxygen(1),
	OxygenCapacityUpgradeT2: oxygen(2),
	OxygenCapacityUpgradeT3: oxygen(3),
	SpaceKnife: spaceKnife,
	EnergyRifle: energyRifle,
	Battery: battery,
	RepairHammer: repairHammer,
	OreCoal: chunk(ORE.Coal),
	OreIron: chunk(ORE.Iron, [
		{ d: "M50 96 L66 84 L74 98 L60 108 Z", fill: ORE.Iron.vein, noOutline: true },
		{ d: "M84 112 L100 104 L106 118 L90 124 Z", fill: ORE.Iron.vein, noOutline: true },
		{ d: "M66 50 L82 44 L86 56 L70 60 Z", fill: ORE.Iron.veinLight, noOutline: true },
	]),
	OreLunacite: crystals(ORE.Lunacite),
	OreCrimsonite: crystals(ORE.Crimsonite),
	Flare: flare,
	MedGel: medGel,
	Scanner: scanner,
	DataTape: dataTape,
	OreSilver: chunk(ORE.Silver, [
		{ d: "M50 96 L66 84 L74 98 L60 108 Z", fill: ORE.Silver.vein, noOutline: true },
		{ d: "M84 112 L100 104 L106 118 L90 124 Z", fill: ORE.Silver.vein, noOutline: true },
		{ d: "M66 50 L82 44 L86 56 L70 60 Z", fill: ORE.Silver.veinLight, noOutline: true },
	]),
	OreRosalite: crystals(ORE.Rosalite),
	OreVeridite: crystals(ORE.Veridite),
};

mkdirSync(OUT_DIR, { recursive: true });
for (const [name, text] of Object.entries(icons)) {
	writeFileSync(join(OUT_DIR, `${name}.svg`), text);
}
console.log(`Wrote ${Object.keys(icons).length} icons to ${OUT_DIR}`);
