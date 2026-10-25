"""Regression gates for planted recoil, knee snap and touchdown motion."""
import json
import unittest
import numpy as np
import posefit as p
from anim import walk_slide


class MotionChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.scene=p.Scene()

    def clip(self,name):return p.Clip(json.loads((p.F/'anims'/f'{name}.json').read_text()))

    def test_attack_contact_rotation(self):
        clip=self.clip('attack')
        for side in ('Left','Right'):
            start=self.scene.foot(clip.pose(.18),side)[2]
            for t in np.linspace(.18,.62,89):
                current=self.scene.foot(clip.pose(t),side)[2]
                self.assertLess(np.max(abs(current-start)),.003)

    def test_walk_peak_slide(self):
        report=walk_slide(self.scene.meshes,self.scene.rig,self.clip('walk'),120)
        self.assertTrue(report['pass'])
        self.assertLess(report['max_studs_per_second'],.3)

    def test_walk_knee_snap(self):
        clip=self.clip('walk')
        for side in ('Left','Right'):
            states=[p.euler_matrix(clip.pose(t)[side+'Knee']) for t in np.arange(0,clip.duration+1e-6,1/120)]
            angles=[np.degrees(np.arccos(np.clip((np.trace(a.T@b)-1)/2,-1,1))) for a,b in zip(states,states[1:])]
            self.assertLess(max(angles),12)

    def test_walk_vertical_touchdown(self):
        clip=self.clip('walk');dt=1/120
        for end in (0,clip.duration):
            t=dt if end==0 else end-dt
            z0=self.scene.foot(clip.pose(end),'Left')[1][2]
            z1=self.scene.foot(clip.pose(t),'Left')[1][2]
            self.assertLess(abs(z1-z0)/dt,.6)


if __name__=='__main__':unittest.main()
