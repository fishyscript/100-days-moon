// Meteor warning ring textures (docs/assets/meteor-shower-vfx.md). White on transparent: the
// Decal's Color3 tints them (MeteorConfig PRESENTATION RING_COLOR / FILL_COLOR).
//   node assets/vfx/MeteorRing/make_ring.mjs   -> MeteorRing.svg, MeteorRingFill.svg
// Rasterise at 512 px with headless Chrome (see the brief).
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const OUT = dirname(fileURLToPath(import.meta.url));
const C = 256;

function arc(r0, r1, a0, a1) {
	const p = (r, a) => `${(C + r * Math.cos(a)).toFixed(2)} ${(C + r * Math.sin(a)).toFixed(2)}`;
	const large = a1 - a0 > Math.PI ? 1 : 0;
	return `M${p(r1, a0)} A${r1} ${r1} 0 ${large} 1 ${p(r1, a1)} L${p(r0, a1)} A${r0} ${r0} 0 ${large} 0 ${p(r0, a0)} Z`;
}

// Ring: a solid outer band, a dashed inner band, and four inward chevrons.
let ring = `<circle cx="${C}" cy="${C}" r="238" fill="none" stroke="#fff" stroke-width="22"/>`;
const dashes = 16;
for (let i = 0; i < dashes; i++) {
	const a0 = (i / dashes) * 2 * Math.PI + 0.06;
	const a1 = ((i + 0.55) / dashes) * 2 * Math.PI + 0.06;
	ring += `<path d="${arc(196, 212, a0, a1)}" fill="#fff" fill-opacity="0.75"/>`;
}
for (let i = 0; i < 4; i++) {
	const a = (i / 4) * 2 * Math.PI + Math.PI / 4;
	const tip = 134, base = 188, half = 0.17;
	const pt = (r, t) => `${(C + r * Math.cos(t)).toFixed(2)},${(C + r * Math.sin(t)).toFixed(2)}`;
	ring += `<polygon points="${pt(base, a - half)} ${pt(tip, a)} ${pt(base, a + half)} ${pt(base - 10, a)}" fill="#fff"/>`;
}
writeFileSync(join(OUT, "MeteorRing.svg"), `<svg width="512" height="512" viewBox="0 0 512 512" xmlns="http://www.w3.org/2000/svg">${ring}</svg>\n`);

// Fill: a disc, denser at the rim so its growing edge reads as a countdown.
const fill = `<defs><radialGradient id="g" cx="50%" cy="50%" r="50%">
<stop offset="0" stop-color="#fff" stop-opacity="0.35"/>
<stop offset="0.86" stop-color="#fff" stop-opacity="0.55"/>
<stop offset="0.95" stop-color="#fff" stop-opacity="1"/>
<stop offset="1" stop-color="#fff" stop-opacity="0"/>
</radialGradient></defs><circle cx="${C}" cy="${C}" r="250" fill="url(#g)"/>`;
writeFileSync(join(OUT, "MeteorRingFill.svg"), `<svg width="512" height="512" viewBox="0 0 512 512" xmlns="http://www.w3.org/2000/svg">${fill}</svg>\n`);
console.log("wrote MeteorRing.svg and MeteorRingFill.svg");
