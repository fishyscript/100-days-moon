"""Regression checks for fixed-scale cameras and the exact silhouette accelerator."""
import importlib.util
from pathlib import Path
import unittest
import numpy as np

class PoseFitTests(unittest.TestCase):
    def test_euler_branch_crossing_preserves_short_continuous_motion(self):
        import posefit as p
        import posefit_polish as polish
        self.assertTrue(hasattr(polish,'compatible_angles'), 'Euler branch continuity missing')
        result=polish.compatible_angles([180,89,180],[0,89,0])
        self.assertLess(np.max(abs(result-np.array([0,89,0]))),3)
        np.testing.assert_allclose(p.euler_matrix(result),p.euler_matrix([180,89,180]),atol=1e-12)

    def test_polished_walk_contacts_between_source_keys(self):
        import json
        import posefit as p
        from anim import walk_slide
        scene=p.Scene();clip=p.Clip(json.loads((p.F/'anims/walk.json').read_text()))
        result=walk_slide(scene.meshes,scene.rig,clip,240)
        self.assertLess(result['average_studs_per_second'],.3)

    def test_polished_jump_takeoff_clears_floor_between_keys(self):
        import json
        import posefit as p
        scene=p.Scene();clip=p.Clip(json.loads((p.F/'anims/jump.json').read_text()))
        worst=min(scene.foot(clip.pose(float(t)),s)[0] for t in np.linspace(0,.32,161) for s in ('Left','Right'))
        self.assertGreater(worst,-.002)

    def test_root_projection_makes_planted_hocks_reachable(self):
        import posefit as p
        import posefit_polish as polish
        self.assertTrue(hasattr(polish, 'project_root_to_reach'), 'reachable pelvis projection missing')
        scene=p.Scene();pose=p.Clip(__import__('json').loads((p.OUT/'baseline/walk.json').read_text())).pose(0)
        targets=[(s,scene.foot(pose,s)[1],scene.foot(pose,s)[2]) for s in ('Left','Right')]
        pose['Root']['pos'][2]+=8
        polish.project_root_to_reach(scene,pose,targets)
        self.assertLess(max(p.solve_leg(scene,pose,*v) for v in targets),1e-4)

    def test_dense_timeline_keeps_exact_keys_without_duplicate_times(self):
        from posefit_polish import times_for
        times=[round(t,8) for t in times_for(.48,(.12,.24,.36))]
        self.assertTrue(all(b>a for a,b in zip(times,times[1:])))
        self.assertIn(.12,times)

    def test_walk_passing_leaves_swing_foot_airborne(self):
        import posefit as p
        self.assertTrue(hasattr(p, 'grounded_sides'), 'per-pose contact schedule is missing')
        self.assertEqual(p.grounded_sides('walk', .12), ('Left',))
        self.assertEqual(p.grounded_sides('walk', 0), ('Left','Right'))
        self.assertEqual(p.grounded_sides('fall', 0), ())

    def test_local_fitter_exists(self):
        self.assertTrue(Path(__file__).with_name('posefit.py').exists(), 'local pose fitter is missing')

    def test_raster_matches_kit_at_pixel_centres(self):
        if not Path(__file__).with_name('posefit.py').exists():
            self.skipTest('fitter not implemented')
        import posefit as p
        from geometry import Mesh
        from compare import Camera, rasterize
        mesh = Mesh(np.array([[-1, 0, 0], [1, 0, 0], [.2, 0, 2], [-.7, 0, 1]]), [(0,1,2),(0,2,3)], 'Head', 'test')
        for offset in ([17.5, 30.1], [2.3, 12.8], [36, 40]):
            camera = Camera.from_spec(dict(view='front', width=40, height=40, studs_per_pixel=.09, origin_px=offset))
            actual = p.triangle_mask(camera.project(mesh.vertices), mesh.triangles(), 40, 40)
            expected = rasterize([mesh], camera, {'test':[100,100,100]})[0]
            np.testing.assert_array_equal(actual, expected)

    def test_airborne_camera_does_not_ground_mask_bottom(self):
        if not Path(__file__).with_name('posefit.py').exists():
            self.skipTest('fitter not implemented')
        import posefit as p
        from refs import Reference
        rgb = np.zeros((100,150,3), np.uint8)
        mask = np.zeros((100,150), bool); mask[20:60,40:70] = True
        ref = Reference('left',rgb,mask,(40,20,70,60),6.6/900,np.array([80.,96.]))
        small = p.downsample(ref, 2)
        self.assertEqual(small.studs_per_pixel, 2*6.6/900)
        np.testing.assert_array_equal(small.origin_px, [40,48])
        self.assertNotEqual(small.origin_px[1], 30)

if __name__ == '__main__':
    unittest.main()
