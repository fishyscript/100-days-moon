# Game HUD batch 1

Approved loading, vitals, day and generator designs. Editable Figma source:
[Game HUD - Batch 1](https://www.figma.com/design/8qCmbehUiwvtTiMoKdqDqU/Moon-UI-Kit?node-id=35-86).
`manifest.json` records screen/export nodes, texture dimensions and Roblox IDs.

`source/loading-moon-background.png` is the clean ImageGen source. `exports` contains production Figma PNG exports. `references` contains the four approved concept images; these are visual references, not baked UI textures.

## Runtime ownership

- `LoadingScreen.luau`: React title, six protocol lines, progress and final warning over the moon image. Existing loading/bootstrap handoff remains in place.
- `LunarHUDPresentation.luau`: attaches artwork and native text to the established GameHUD paths. Vitals retain independent radial masks; fuel retains its native fill frame.
- `VitalsHUDController` and `SurvivalHUDController`: existing attributes remain the data source. No new remotes or gameplay changes.
- `HologramReveal.luau`: cancellable generator reveal using the established glitch keyframes; reduced-motion path settles immediately.
- `GameConfig.HUD.LUNAR_STYLE`, `LOADING_SCREEN` and `GENERATOR_BILLBOARD`: palette, asset IDs, layout and animation tuning.

The generator retains its existing part dimensions, horizontal orbit and range intent. Its surface now has higher pixel density; manual range visibility allows the closing animation to complete before the SurfaceGui is disabled.

## Moon background edit prompt

Edit this approved game loading-screen concept into its production BACKGROUND ART asset only. Preserve EXACTLY the moon shape, placement, scale, detailed craters, cool silver-cyan edge light and heavy shadow, sparse stars, navy-black space, faint cyan orbital arc, subtle scan texture and blurred dark rocky foreground at the very bottom. 16:9 widescreen composition. Remove ALL text, letters, numbers, typography, cyan title vertical bar, horizontal dividing rules, square checklist bullets, progress bar, corner brackets, red warning text and every foreground UI graphic. Seamlessly fill removed elements with the quiet very dark navy space background. Left 49 percent must remain empty, dark and low detail to receive live game text. Keep huge moon on RIGHT, with bright right edge and shadowed left limb. No new objects. This is the final raster background underneath functional Roblox React UI, not a mockup; absolutely no baked text, labels, indicators, or watermark.

## Verification

See `docs/UI_BATCH1_IMPLEMENTATION_2026-09-15.md` for source checks, Studio observations and remaining visual checks. Uploaded textures and a successful Rojo build do not prove asset visibility in a published game. This batch was not published.
