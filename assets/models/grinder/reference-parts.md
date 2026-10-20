# Ore grinder reference parts

Authority: `../../concepts/grinder-2026-10-19/view-three-quarter.png`,
then front, left/right, back for concealed rear detail, and top. This list was
made from the master before building geometry. Prompt dimensions are estimates;
image proportions and the requested 9-stud overall width govern.

1. One low charcoal slab with cut front corners, sitting on Z=0.
2. Four splayed charcoal corner feet, raised inboard nests, one yellow hex cap
   and dark washer on each. No wheels.
3. Sage lower casing with tapered outer side panels and a projecting front
   centre fascia. Broad bevels and narrow panel seams.
4. One continuous low orange belt around the casing.
5. Flat charcoal intake floor, open at -Y; no front wall. This is the separate
   exact-name runtime box, with no bevel, rotation or merged wall geometry.
6. Two low sand tray walls, sloping upward toward the roller housing, with
   chamfered front noses and a narrow rear floor stop.
7. Shallow black/yellow diagonal hazard lip BELOW floor level; eight visible
   yellow runs in the master, with partial stripes at the ends.
8. One uninterrupted narrow cyan strip directly below the hazard lip,
   independently animatable.
9. Two sand side cheeks, broad top chamfers, inset dark roller opening,
   and a sand roof beam. Four dark roof bolts, two per side rail.
10. Two dark horizontal roller drums, axles along X, one above the other.
11. FIVE silver toothed bands per roller, counted in both master and front:
    ten bands total. The visible block-tooth rhythm is reconstructed with
    EIGHT teeth around each circumference; hidden teeth cannot be counted
    directly from these images. No fine gearing.
12. Four exterior side-facing charcoal bearings, each with a silver axle
    end: two per housing side. No front-facing bearing discs.
13. One sand banana-shaped drive cover on the RIGHT, behind the bearings;
    one dark lower retaining screw and dark pedestal.
14. Right-rear sage motor, axis X, faceted charcoal end cap, dark saddle,
    silver saddle fixings and one yellow retaining block.
15. Motor has two clearly visible front dark slots in the master; a lower
    groove is partly hidden by the retaining block. Use three slots as
    specified in the reference prompt, with the lower one occluded.
16. One curved black hose joining housing and motor top; two metal collars,
    dark faceted sockets. No extra cable runs.
17. Front charcoal status plate with four corner screws and THREE independent
    cyan horizontal bars.
18. One analog gauge to the right of the indicator: dark rim, sand face,
    sparse dark ticks, one needle pointing upper-left in the master.
19. One rectangular side vent per side, THREE horizontal black slots and
    FOUR corner screws.
20. Closed sand upper rear panel and plain sage lower service panel with
    FOUR corner screws, using `view-back.png` for otherwise hidden surfaces.

## Conflicts to retain in the evidence

- `master-01` prompt says six bands; the corrected master and front show five.
  Build five, a difference of one band per roller from the obsolete prompt.
- Front gauge needle points upper-right; master points upper-left. Build the
  master direction (approximately a 90-degree difference).
- Supplied measurements give front W/H 1.374856, back 1.285866.
  At W=9 this implies H=6.546 vs 6.999, a 0.453-stud disagreement.
- Left and right D/H differ by about 2.9%; their housing roof depth and
  front cheek slope also do not register as a mirrored pair.
- Top gives W/D=1.216387 (D=7.399 at W=9), but depicts a longer roof and
  shorter visible roller field than the side elevations imply.
- Prompt mouth W=5.5 and height=2.7 conflict with the front's roughly
  4.04-stud mouth at W=9. The master has perspective; dimensions from its
  projection alone are not a calibrated physical measurement.
- Exact MK1 palette is required. Its muted Sand/Yellow/Orange are visibly
  less saturated than this grinder concept. Do not silently recolour them.

Final geometry, camera parameters, raw comparisons, mask diagnostics and
remaining differences are recorded in `mesh-report.json`, `compare.json`
and `README.md`. A silhouette score alone is not proof of detail identity.

## Fix pass, 2026-10-20

Pixel landmarks were read from the supplied unmodified PNGs (approximate,
with bevel/shadow ambiguity). Front silhouette spans X=31..1223, giving
1192 pixels for W=9. Front mouth X=279..813 gives 534/1192*9=4.03 studs.
The explicit fix-pass mouth is 4.04, down from 5.50.

The master mouth spans approximately X=175..884, compared with roughly
X=145..1200 for the front-facing plinth: a projected ratio near .67.
The front mouth/plinth ratio is about .49. Perspective and the differing
underlying designs prevent these ratios from specifying the same geometry.
The master wins the low silhouette; the explicitly requested narrower
mouth remains 4.04. This constraint leaves a visible master mismatch.

The master roof front edge and plinth edges suggest roughly 18-24 degrees
azimuth and 8-16 degrees elevation, with perspective convergence. A bounded
224px camera-only check selected 24/8, distance 30, 78mm lens. The old
23/8, distance 50, 145mm camera is also rendered against the new mesh so
geometry improvement is reported separately. No mesh changes by view.

Master-prioritized authoring targets:

| Dimension | Before | Fix pass |
|---|---:|---:|
| Overall W / D / H | 9 / 7.5 / 6.61 | 9 / 5.6 / 5.07 |
| Plinth height | .79 | .51 |
| Body above plinth | 2.48 | 1.70 |
| Body shoulder top | 3.27 | 2.20 |
| Housing height / depth | 3.35 / 3.18 | 2.81 / 2.60 |
| Mouth W / D | 5.50 / 2.80 | 4.04 / 1.85 |
| Floor top | 2.85 | 2.05 |
| Tooth band spacing / width | .96 / .36 | .65 / .27 |

These are a reconstruction fit, not exact recoverable physical dimensions:
front alone still implies H~6.55, back H~7.00 and top D~7.40 at W=9.
Those conflicts are why the lower master-prioritized version regresses in
some orthographic comparisons. The unmodified segmentation, raw scores
and all six before/after images remain available.

Sources: `../../concepts/grinder-2026-10-19/view-three-quarter.png`,
`view-front.png` in the same folder, before-fix reports, fix-pass reviewer
instructions, and `build_grinder.py`. All final measurements are checked
against `mesh-report.json`; remaining differences are in the generated README.
