# Crimson Impact revision 2

User request: make the Blender model more dramatic and closer to the approved reference. The user clarified that the crimson formations will not be mineable.

This revision preserves the first model and changes only the Crimson asset family:

- A taller, thicker central crystal crown with multiple large leaning branches.
- More secondary growth and fine luminous crystal facets.
- Additional broken meteor shell fragments and branching center fissures.
- Layered, irregular basalt ridges, shallow radial ejecta and scattered impact fragments.
- An irregular regolith presentation patch with fine procedural grain, excluded from exports.
- Separate center-vein pulse and static crystal highlights, so the whole site does not flash.

The Blender pulse remains a smooth three-second cycle. The main landmark is decorative, with no mining logic or authored mineable content. The optional cave surround stays separate and has an open passage.

Files in this folder supersede the first Crimson model for the next review. The original folder and original three-model bundle are retained for comparison. Studio implementation still requires the user's model approval; no Studio instances or game scripts are changed here.

Verification uses actual FBX/GLB reimports of main and optional meshes, checking named modules, triangle counts, bounds, UVs, decoded palette images and positive signed volume for closed surfaces. It also probes the cave opening and samples the keyed pulse values. Results are in `validation.json`.
