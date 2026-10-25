"""Observable tests for the opt-in organic surface path (Blender Python)."""
import importlib.util
import unittest
import numpy as np
from geometry import Mesh, mesh_stats
from refs import Reference


class SurfaceTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(importlib.util.find_spec('surface'), 'surface module missing')
        import surface
        self.s = surface

    def test_bone_frame_and_dense_asymmetric_section(self):
        rgb = np.full((160,160,3),220,np.uint8)
        rgb[10:150,55:120] = [70,35,45]
        refs = {v:Reference.from_rgb(rgb,v,studs_per_pixel=.02,origin_px=[80,150]) for v in ('front','left')}
        spec = {'name':'test','part':'Head','path':[[0,0,.1],[0,0,2.6]],
                'u':[1,0,0],'views':['front','left'],'spacing':.05,'sides':16,'exponent':2.4}
        mesh, record = self.s.dense_loft(spec,refs)
        self.assertGreaterEqual(record['stations'],51)
        self.assertLessEqual(record['max_station_spacing'],.050001)
        self.assertGreater(mesh.vertices[:,0].max(),abs(mesh.vertices[:,0].min())*1.4)
        stats=mesh_stats(mesh)
        self.assertEqual(stats['boundary_edges'],0)
        self.assertEqual(stats['nonmanifold_edges'],0)
        self.assertGreater(stats['signed_volume'],0)
        centers,tangents,u,v=self.s.path_frames([[0,0,0],[0,1,1],[0,2,1]],.05,[1,0,0])
        np.testing.assert_allclose(np.sum(tangents*u,axis=1),0,atol=1e-8)
        np.testing.assert_allclose(np.cross(u,v),tangents,atol=1e-8)

    def test_family_keeps_illumination_out_of_hue_decision(self):
        colours=np.array([[255,35,42],[150,75,90],[75,37,45],[210,197,174],[103,98,90],[65,53,58],[128,111,111]])
        self.assertEqual(self.s.classify_family(colours).tolist(),
                         ['Crimson','Flesh','Flesh','Bone','Bone','Chitin','ChitinLight'])

    def test_relief_closed_rim_and_flesh_underplate(self):
        mesh=Mesh([[-1,-1,0],[1,-1,0],[1,1,0],[-1,1,0],[0,0,0]],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'UpperTorso','Chitin')
        pieces,record=self.s.plate_relief(mesh,['Chitin']*4,['chest']*4,.06)
        base=next(m for m in pieces if m.colour=='Flesh')
        plate=next(m for m in pieces if m.colour=='Chitin')
        self.assertEqual(len(base.faces),4)
        self.assertAlmostEqual(plate.vertices[:,2].max(),.06)
        stats=mesh_stats(plate)
        self.assertEqual(stats['boundary_edges'],0)
        self.assertEqual(stats['nonmanifold_edges'],0)
        self.assertGreater(stats['signed_volume'],0)
        self.assertEqual(record[0]['region'],'chest')

    def test_curved_detail_has_closed_taper(self):
        mesh=self.s.tapered_detail([[0,0,0],[0,-.2,.5],[0,-.5,1]], [.15,.12,.004], part='Head')
        stats=mesh_stats(mesh)
        self.assertEqual(stats['boundary_edges'],0)
        self.assertEqual(stats['zero_area_triangles'],0)
        self.assertGreater(stats['signed_volume'],0)

    def test_light_chitin_is_retained_inside_same_plate(self):
        mesh=Mesh([[-1,-1,0],[1,-1,0],[1,1,0],[-1,1,0],[0,0,0]],
                  [(0,1,4),(1,2,4),(2,3,4),(3,0,4)],'UpperTorso','Chitin')
        pieces,_=self.s.plate_relief(mesh,['Chitin','ChitinLight']*2,['chest']*4)
        self.assertEqual({m.colour for m in pieces},{'Flesh','Chitin','ChitinLight'})

    def test_pinched_plate_boundary_does_not_make_nonmanifold_rim(self):
        # Two surface fans touch at one vertex; their extruded rims need distinct
        # copies of that vertex even when connected elsewhere in the region.
        vertices=[[x,y,0] for y in range(5) for x in range(5)];faces=[]
        for y in range(4):
            for x in range(4):
                if (x,y) in ((1,1),(2,2)):continue
                a=y*5+x;faces.extend([(a,a+1,a+6),(a,a+6,a+5)])
        mesh=Mesh(vertices,faces,'Head','Chitin')
        pieces,_=self.s.plate_relief(mesh,['Chitin']*len(faces),['x']*len(faces))
        self.assertTrue(all(mesh_stats(m)['nonmanifold_edges']==0 for m in pieces))


if __name__=='__main__': unittest.main()
