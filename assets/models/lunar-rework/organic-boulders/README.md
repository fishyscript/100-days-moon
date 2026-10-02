# Large organic scenery boulders

Two plain HostRock silhouettes from the approved organic ore artwork are reused as non-mineable Formation_Medium variants:

- Compact: 16.32 x 15.18 x 10.26 studs before the existing placement scale and burial.
- Broad: 22.22 x 15.13 x 17.64 studs before placement scale and burial.

Each native source contains one MeshPart and no mineral layers, gameplay collider, mining attributes, ore tags, scripts, or glow. The existing rock publisher creates its usual simple scenery collision proxy and keeps its current count, clearance, overlap and part budgets.

The models use Slate with `LunarV3_Bedrock` at 12 studs per tile. SurfaceAppearance was removed from these scenery variants so enlarging the shape does not stretch the authored ore UV texture. Native mesh dimensions are preserved; model scale is intentionally 3.

They join the existing bedrock Formation_Medium choices rather than adding a separate spawner. Asset selection can therefore change within existing slots while the world-generation plan and resource quantities stay unchanged.
