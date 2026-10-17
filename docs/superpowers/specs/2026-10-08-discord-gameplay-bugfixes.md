# Discord gameplay bug fixes — agreed scope

Date: October 8, 2026. Source: all 12 reports without the `fixed` tag in the [bug-reports forum](https://discord.com/channels/1521244698004689017/1548762643139919892), including their replies and available video evidence.

Implementation was approved on October 8, including lobby fixes after the other agent finished. Verification is recorded separately in the implementation report.

## User decisions

- Preserve the generator's existing block while living aliens are near it. Do not extend the block to the whole raid. Rejected fuel falls normally, remains recoverable, and produces a small personal notice: "You can't refuel during a raid while aliens are nearby."
- Keep physical grabbing of crafted output. Stay in the output view until the player successfully equips/uses/stores the item or explicitly drops it. Merely grabbing it must not close that view or force a drop.
- Remove the mining crack overlay.
- Replace the static, misleading crew-count warning in the game loading screen.
- Allow crafting spare weapons even when the crafter already owns the weapon or has a full equipment inventory. Actual equipment pickup rules and upgrade progression remain enforced.
- Stock applies to every recipe and is shared across the crew. It limits total successful crafts during an expedition; using, losing, dropping, or destroying an item never restores stock.
- The latest direction supersedes uniform stock multipliers: choose stock according to the item and balance it. Scale by the fixed original expedition crew, not the currently alive/connected count.
- Fix grinder geometry and drop placement. Facing its intake and dropping from a few studs away should work; standing close must not spawn the item behind the machine. Use geometry/pickup access fixes instead of automatic startup-fuel return.
- The later implementation approval permits lobby edits. Preserve the completed lobby work while fixing early entrants/counting and the countdown-at-zero presentation.

## Initial item-specific stock

These are proposed starting balance values, not full-expedition playtest results. Multiply each value by the original crew size; each recipe has its own counter.

| Recipe | Successful crafts per crew member |
|---|---:|
| SpaceKnife | 2 |
| EnergyRifle | 2 |
| LunarTechPickaxeT2 | 1 |
| LunarTechPickaxeT3 | 1 |
| LunarTechPickaxeT4 | 1 |
| LunarBraceletT2 | 1 |
| LunarBraceletT3 | 1 |
| OxygenCapacityUpgradeT1 | 1 |
| OxygenCapacityUpgradeT2 | 1 |
| OxygenCapacityUpgradeT3 | 1 |
| Battery | 24 |

Permanent upgrades need one application per player; weapons receive one spare allowance. A battery restores 50 charge and the rifle uses 10 charge per shot: 24 batteries provide 120 additional shots per crew member. Three batteries would provide only 15. Materials still limit actual production. These stock ceilings do not promise enough ore to exhaust every allowance.

Preserve material costs, shield-level unlocks, resource allocation, existing POI batteries, free starting equipment, and the opening emergency knife. Loot and starting equipment do not spend fabricator stock. Do not multiply the resource allocator's demand by stock caps.

## Complete report disposition

| Report | Disposition |
|---|---|
| [Bug](https://discord.com/channels/1521244698004689017/1557872267172647023) | Preserve nearby-alien fuel rejection; add recoverable-drop feedback. Video shows living aliens nearby, so this is not evidence that corpses themselves are invalid fuel. |
| [Ore Refinery Machine Doesn't Take all Ores](https://discord.com/channels/1521244698004689017/1557010591032545320) | Fix forward-drop placement and inconsistent capture volumes; test all ore forms and full bracelets. |
| [small bug](https://discord.com/channels/1521244698004689017/1555863757161369731) | Verify host-selection barrier/count behavior and fix guests stranded inside during the reentry cooldown. |
| [small visual bug](https://discord.com/channels/1521244698004689017/1556209259526754334) | Remove floating mining cracks, preserving other mining feedback. |
| [Crafted items clip and get stuck inside the crafting machine](https://discord.com/channels/1521244698004689017/1555703500216999936) | Fix first-grab lifecycle; inspect and verify physical output clearance. |
| [Device: PC](https://discord.com/channels/1521244698004689017/1555770084797059102) | Decorative rock pass-through explicitly confirmed intentional in the thread. No collision change. |
| [Softlocked?](https://discord.com/channels/1521244698004689017/1555934479544221818) | Make rejected startup fuel reachable in/front of the grinder. No automatic return or replacement fuel. |
| [Can't Leave Game?](https://discord.com/channels/1521244698004689017/1557008290016399441) | Reporter could not reproduce again and suspected connection/ping. No demonstrated game-code cause; retain as unverified rather than claim a fix. |
| [Ui not appearing](https://discord.com/channels/1521244698004689017/1555984721597563010) | Verify touch deposit guidance and material-credit feedback alongside intake fixes; remove false personal-inventory crafting rejection for weapons. Grinder is a physical intake, not a proximity-prompt menu. No evidence supports adding tutorial gating. |
| [Clipping bug](https://discord.com/channels/1521244698004689017/1555892457131221083) | Fix first-person neck/torso intrusion during sprint/look-down. Preserve first-person gameplay and intentional decorative rock collisions. |
| [Clipping bug 1](https://discord.com/channels/1521244698004689017/1555914461188202516) | Player pass-through on machines was identified as intentional/suggestion in replies. Preserve it; only item tray/output geometry is in scope. |
| [also not sure if bug](https://discord.com/channels/1521244698004689017/1555861602488819712) | Replace the static crew warning and show TELEPORTING... during lobby reservation/teleport rather than a frozen zero. |

The format/template post and reports already tagged `fixed` are excluded. Reading reports does not authorize replying, reacting, or changing tags; none were changed.

## Completion evidence

Source checks and offline rule tests prove code invariants only. Geometry, first-person rendering, drag physics, network ordering, and touch controls require a confirmed **game-place** Studio session. Record each fix as implemented, offline-verified, and/or Studio-verified separately. Publication and Discord status changes are separate actions.
