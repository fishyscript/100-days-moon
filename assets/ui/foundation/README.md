# Foundation UI source assets

Original project-owned source assets for the Product-Foundation gate.

| File | Production target | Notes |
| --- | --- | --- |
| `foundation-panel-frame-9slice.png` | 1024 x 1024 RGBA | Empty lunar-industrial frame; configure as a 9-slice after upload. |
| `foundation-icons-atlas.png` | 512 x 512 RGBA | Four-by-four atlas with padded 128-pixel cells; the final two cells are intentionally empty. |
| `mission-control-emblem.png` | 256 x 256 RGBA | Monochrome helmet, lunar horizon, and dish insignia. |
| `telemetry-noise.png` | 256 x 256 RGBA | Low-contrast source texture; render at no more than four percent opacity. |

The PNGs were generated with the built-in image generator using the lunar
mission-control specification in the implementation plan, then chroma-keyed,
resized, and alpha-validated locally. Original keyed renders are retained in
`source/`.

All four PNG IDs are configured in `FoundationConfig.HUD.ASSETS`. The four
Foundation UI audio slots are intentionally blank until original,
experience-owned replacements are uploaded and authorized. The React
implementation provides native visual fallbacks and remains silent while an
audio slot is unavailable.

## Replacement audio briefs

| Cue | Target brief |
| --- | --- |
| Objective received | 0.18-0.30 seconds. A quiet rising two-pulse uplink chirp that reads as new information, not success. |
| Step complete | 0.25-0.40 seconds. A crisp low mechanical latch followed by a soft high confirmation tone; restrained and non-arcade. |
| Tutorial complete | 0.70-1.00 seconds. A fuller three-note ascent using the same tonal family as step complete; serious, warm, and conclusive. |
| Run data sealed | 0.40-0.65 seconds. A low data-lock click that resolves into one clean high confirmation tone; neutral enough for both win and loss recaps. |

All cues should be original, experience-owned, non-looping, and non-spatial.
Use 44.1 or 48 kHz, leave no leading silence or long reverb tail, keep peaks at
or below -1 dBFS, and avoid voices, cartoon reward sounds, heavy glitches, and
constant static.
