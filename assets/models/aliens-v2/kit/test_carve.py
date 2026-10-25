"""Analytic visual-hull tests; run with Blender's bundled Python."""
import importlib.util
import unittest
import numpy as np
from refs import Reference


class CarveTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(importlib.util.find_spec('carve'), 'additive carve module is missing')
        import carve
        self.carve = carve

    def refs(self):
        refs = {}
        for view in ('front', 'back', 'left', 'top'):
            rgb = np.full((40, 40, 3), 220, np.uint8)
            rgb[10:30, 10:30] = [43, 35, 38]
            refs[view] = Reference.from_rgb(rgb, view, studs_per_pixel=.1, origin_px=[20, 20])
        return refs

    def test_cube_intersection_and_outward_surface(self):
        origin, solid = self.carve.voxel_hull(self.refs(), {'bounds': [[-1.5]*3, [1.5]*3], 'voxel_size': .1})
        self.assertEqual(int(solid.sum()), 20**3)
        from geometry import mesh_stats
        mesh = self.carve.voxel_surface(solid, origin, .1, 'Head')
        stats = mesh_stats(mesh)
        self.assertEqual(stats['nonmanifold_edges'], 0)
        self.assertEqual(stats['boundary_edges'], 0)
        self.assertAlmostEqual(stats['signed_volume'], 8, places=5)

    def test_override_is_spatially_bounded(self):
        refs = self.refs()
        refs['back'].mask[:, 10:20] = False
        settings = {'bounds': [[-1.5]*3, [1.5]*3], 'voxel_size': .1,
                    'overrides': [{'box': [[0,-1,-1],[.5,1,1]], 'ignore': ['back'], 'reason': 'synthetic mismatch'}]}
        origin, solid = self.carve.voxel_hull(refs, settings)
        self.assertEqual(int(solid.sum()), 15*20*20)

    def test_dilation_does_not_wrap_image_edges(self):
        mask = np.zeros((5, 5), bool); mask[0,0] = True
        grown = self.carve.dilate(mask, 1)
        self.assertEqual(grown.sum(), 4)
        self.assertFalse(grown[-1,-1])

    def test_bone_clips_and_joint_overlap(self):
        points = np.array([[-.2,0,0],[.2,0,0],[.8,0,0]])
        bones = [{'part':'UpperTorso','start':[-1,0,0],'end':[0,0,0], 'box':[[-2,-1,-1],[0,1,1]]},
                 {'part':'LeftUpperArm','start':[0,0,0],'end':[1,0,0], 'box':[[0,-1,-1],[2,1,1]]}]
        labels = self.carve.assign_labels(points, bones)
        self.assertEqual(labels.tolist(), [0,1,1])
        masks = self.carve.overlap_labels(points, labels, bones,
            {'LeftShoulder':{'part0':'UpperTorso','part1':'LeftUpperArm','position':[0,0,0]}}, {'LeftShoulder':.3})
        self.assertEqual(masks['LeftUpperArm'].tolist(), [True,True,True])
        self.assertEqual(masks['UpperTorso'].tolist(), [True,False,False])

    def test_shadowed_flesh_and_lit_chitin_keep_families(self):
        families = self.carve.colour_families(np.array([[94,43,58],[47,22,29],[110,89,96],[201,187,166],[255,42,52],[110,96,101]]))
        self.assertEqual(families.tolist(), ['Flesh','Flesh','Chitin','Bone','Crimson','Chitin'])

    def test_shadowed_bone_does_not_become_chitin(self):
        self.assertEqual(self.carve.colour_families([[80,75,66],[26,25,25]]).tolist(), ['Bone','Chitin'])

    def test_occluded_samples_cannot_borrow_surface_paint(self):
        points=np.array([[.5,.05,.5],[.5,.8,.5],[2,.05,.5]])
        visibility=(np.zeros(3),.1,{(1,1):np.zeros((10,10))})
        self.assertEqual(self.carve.visible_samples(points,np.array([0,1,0]),visibility).tolist(),[True,False,False])

    def test_double_sided_zero_volume_fragment_is_not_a_rigid_part(self):
        from geometry import Mesh
        flat=Mesh([[0,0,0],[1,0,0],[0,1,0]],[(0,1,2),(2,1,0)],'Head','Chitin')
        self.assertIsNone(self.carve.positive_components(flat))


if __name__ == '__main__':
    unittest.main()
