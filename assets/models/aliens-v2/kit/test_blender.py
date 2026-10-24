"""Blender-only regression checks; ordinary Python discovery skips this class."""
import importlib.util
from pathlib import Path
import sys
import unittest
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path:sys.path.insert(0,str(HERE))


@unittest.skipUnless(importlib.util.find_spec('bpy'),'requires Blender runtime; selftest runs this separately')
class BlenderTests(unittest.TestCase):
    def test_parenting_accepts_unordered_joint_declarations(self):
        import bpy
        import numpy as np
        from rig import JOINTS,create_empties
        bpy.ops.wm.read_factory_settings(use_empty=True)
        joints={j:{'part0':p0,'part1':p1,'position':[i*.1,0,3+i*.05]} for i,(j,(p0,p1)) in enumerate(JOINTS.items())}
        rig={'root':{'center':[0,0,3],'size':[2,1,2]},'joints':dict(reversed(list(joints.items()))),'parts':{}}
        empties=create_empties(rig,[])
        for j in joints.values():
            np.testing.assert_allclose(empties[j['part1']].matrix_world.translation,j['position'],atol=1e-6)


if __name__=='__main__':
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(BlenderTests))
    if not result.wasSuccessful():raise RuntimeError('Blender regression failed')
