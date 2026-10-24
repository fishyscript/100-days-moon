"""Regression tests for observable geometry/coordinate contracts; run with Blender Python."""
import importlib.util
from pathlib import Path
import unittest


class CoreTests(unittest.TestCase):
    def test_reference_axes_holes_and_clip(self):
        self.assertIsNotNone(importlib.util.find_spec('refs'), 'reference module not implemented')
        import numpy as np
        from refs import Reference, foreground_mask
        rgb = np.full((100, 120, 3), 220, dtype=np.uint8)
        rgb[10:90, 20:100] = [40, 25, 30]
        rgb[40:50, 50:60] = 220
        rgb[2:4, 2:4] = 0
        mask, bbox = foreground_mask(rgb)
        self.assertEqual(bbox, (20, 10, 100, 90))
        self.assertEqual(int(mask.sum()), 6400)
        for view, point, expected in [
            ('front', (1, 0, 2), (70, 70)),
            ('back', (1, 0, 2), (50, 70)),
            ('left', (0, 1, 2), (70, 70)),
            ('top', (1, 2, 0), (70, 30)),
        ]:
            ref = Reference.from_rgb(rgb, view, height=8, **({'origin_px': [60,50], 'studs_per_pixel': .1} if view == 'top' else {}))
            np.testing.assert_allclose(ref.project(np.array([point]))[0, :2], expected)
        ref = Reference.from_rgb(rgb, 'front', height=8)
        np.testing.assert_allclose(ref.extent('z', 2, clip={'x': [-1, 1]}), [-1,1])
        self.assertIsNone(ref.extent('z', 20))
        with self.assertRaises(ValueError):
            Reference.from_rgb(rgb, 'top', height=8)

    def test_closed_loft_from_images(self):
        self.assertIsNotNone(importlib.util.find_spec('loft'), 'loft module not implemented')
        import numpy as np
        from refs import Reference
        from loft import loft_segment
        from geometry import mesh_stats
        rgb = np.full((100,100,3), 220, dtype=np.uint8)
        rgb[10:90,30:70] = 20
        refs = {v: Reference.from_rgb(rgb, v, height=8) for v in ['front','left']}
        m = loft_segment({'name':'Torso','part':'UpperTorso','axis':'z','range':[0,8], 'rings':9, 'sides':12, 'exponent':2, 'width_view':'front', 'depth_view':'left', 'colour':'Chitin','cap':['start','end']}, refs)
        stats = mesh_stats(m)
        self.assertEqual(stats['boundary_edges'], 0)
        self.assertEqual(stats['nonmanifold_edges'], 0)
        self.assertGreater(stats['signed_volume'], 0)
        self.assertEqual(stats['zero_area_triangles'], 0)
        np.testing.assert_allclose(stats['bounds_min'], [-2,-2,0], atol=.01)
        np.testing.assert_allclose(stats['bounds_max'], [2,2,8], atol=.01)

    def test_pose_rotation_about_world_aligned_pivot(self):
        self.assertIsNotNone(importlib.util.find_spec('rig'), 'rig module not implemented')
        import numpy as np
        from rig import pose_matrices
        joints = {'Root': {'part0':'HumanoidRootPart','part1':'LowerTorso','position':[0,0,3]}, 'Waist': {'part0':'LowerTorso','part1':'UpperTorso','position':[0,0,4]}}
        mats = pose_matrices(joints, {'Root':{'rot':[0,0,90], 'pos':[1,2,0]}, 'Waist':[90,0,0]})
        p = mats['UpperTorso'] @ [0,0,5,1]
        np.testing.assert_allclose(p, [2,2,4,1], atol=1e-8)

    def test_raster_depth_and_pixel_placement(self):
        self.assertIsNotNone(importlib.util.find_spec('compare'), 'rasterizer not implemented')
        import numpy as np
        from geometry import Mesh
        from compare import Camera, rasterize
        cam=Camera.from_spec({'view':'front','width':10,'height':10,'studs_per_pixel':1,'origin_px':[5,5]})
        a=Mesh([[-2,-1,-2],[2,-1,-2],[2,-1,2],[-2,-1,2]],[(0,1,2,3)],'Head','Bone')
        b=Mesh([[-2,1,-2],[2,1,-2],[2,1,2],[-2,1,2]],[(0,1,2,3)],'Head','Chitin')
        mask,rgb=rasterize([a,b],cam,{'Bone':[201,187,166],'Chitin':[43,35,38]})
        self.assertEqual(int(mask.sum()),16)
        np.testing.assert_array_equal(rgb[4,4],[201,187,166])

    def test_detail_primitives_closed_and_outward(self):
        self.assertIsNotNone(importlib.util.find_spec('details'), 'detail module not implemented')
        from details import spike,claw,blade,plate,glow_patch,eye_slit,tusk
        from geometry import mesh_stats
        kwargs={'part':'Head','colour':'Bone'}
        meshes=[spike([0,0,0],[0,0,1],.2,**kwargs), claw([0,0,0],[1,0,1],.3,.2,**kwargs),
                tusk([0,0,0],[0,1,1],.2,**kwargs),blade([[0,0],[1,0],[.6,.3],[1,1],[0,1]],.1,'xz',**kwargs),
                plate([0,0,1],[1,.2,1],.05,[10,20,30],**kwargs),
                glow_patch([0,-.5,1],[.5,.1],[0,-1,0],part='Head'),
                eye_slit([0,-.5,1],.5,.05,[0,-1,0],part='Head')]
        for m in meshes:
            s=mesh_stats(m)
            self.assertEqual(s['boundary_edges'],0,m.name)
            self.assertEqual(s['nonmanifold_edges'],0,m.name)
            self.assertEqual(s['zero_area_triangles'],0,m.name)
            self.assertGreater(s['signed_volume'],0,m.name)

    def test_projected_paint_and_force_colour(self):
        self.assertIsNotNone(importlib.util.find_spec('paint'), 'paint module not implemented')
        import numpy as np
        from paint import paint_segment
        from details import plate
        from refs import Reference
        refs={}
        for view,colour in [('front',[201,187,166]),('back',[43,35,38]),('left',[201,187,166])]:
            rgb=np.full((80,80,3),220,np.uint8);rgb[10:70,10:70]=colour
            refs[view]=Reference.from_rgb(rgb,view,height=6)
        mesh=plate([0,0,3],[2,2,2],0,[0,0,0],part='Head',colour='Chitin')
        palette={'Bone':[201,187,166],'Chitin':[43,35,38]}
        pieces=paint_segment(mesh,refs,palette,{'min_island_faces':1})
        self.assertEqual({m.colour for m in pieces},{'Bone','Chitin'})
        self.assertEqual(len(paint_segment(mesh,refs,palette,{'paint':False})),1)

    def test_curved_detail_frames_do_not_flip(self):
        import numpy as np
        from details import claw
        mesh=claw([0,0,0],[1,1,1],.3,.3,part='Head')
        rings=mesh.vertices.reshape(7,8,3)
        radius=rings[:,0]-rings.mean(axis=1)
        radius/=np.linalg.norm(radius,axis=1)[:,None]
        self.assertTrue(np.all(np.sum(radius[:-1]*radius[1:],axis=1)>.8), 'ring frame twists on a smooth arc')


if __name__ == '__main__':
    unittest.main()
