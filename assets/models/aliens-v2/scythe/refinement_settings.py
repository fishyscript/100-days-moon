"""Scythe-only refinement of the approved dense-surface inputs."""

def apply_refinement(settings):
    for loft in settings['lofts']:
        name, part = loft['name'], loft['part']
        if name == 'HeadNeck':
            loft['path'] = [[0, -.10, 5.01], [0, -.29, 5.45], [0, -.61, 5.98]]
            loft['profile'] = [[0,.29,.29,.26,.25],[.3,.245,.245,.23,.22],
                               [.7,.19,.19,.20,.19],[1,.155,.155,.17,.16]]
            loft['profile_source'] = 'Master: long forward-sloping narrow flesh neck, fixed basal joint.'
            loft['radius_scale'] = [1, 1]
        if name.startswith('NeckShoulder'):
            s = 1 if loft['path'][0][0] > 0 else -1
            loft['path'] = [[s*.55,.06,5.10],[s*.40,.02,5.34],[s*.22,-.08,5.70]]
            loft['profile'] = [[0,.18,.18,.16,.16],[.5,.15,.15,.14,.14],[1,.095,.095,.085,.085]]
        if part.endswith('Foot'):
            # Retain the measured digitigrade contour. The heavy heel pad and
            # dark sampled armour are replaced by local light instep/toes.
            loft['radius_scale'] = [.91,.94]
            settings['parts'][part].update(colour='ChitinLight', relief=False, regions=[], budget=150)
    # The neck needs enough facets to retain its narrowing, while large areas of
    # torso have explicit raised plates rather than noisy sampled colour islands.
    settings['parts']['Head']['budget'] = 490
    settings['refinement_authority'] = 'tmp/codex-briefs/alien-surface-apply.md; scythe master.png'
