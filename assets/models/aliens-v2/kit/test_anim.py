"""Animation regression gates: channel holds, conversions, marker times, XML and slide."""
import importlib.util
import tempfile
from pathlib import Path
import unittest


class AnimationTests(unittest.TestCase):
    def require_anim(self):
        self.assertIsNotNone(importlib.util.find_spec('anim'),'animation module not implemented')

    def test_held_joints_and_interpolation(self):
        self.require_anim()
        from anim import Clip
        clip=Clip({'schema':'alien-anim-1','body':'Selftest','clip':'attack','loop':False,'priority':'Action',
            'keyframes':[{'time':0,'joints':{'Neck':[10,0,0]}},{'time':1,'easing':'Linear','joints':{'Root':{'rot':[0,0,90],'pos':[2,0,0]}}}]})
        self.assertEqual(clip.pose(.5)['Neck'],[10.,0.,0.])
        self.assertEqual(clip.pose(.5)['Root']['pos'],[1.,0.,0.])

    def test_axis_conversion_and_xml_marker_tree(self):
        self.require_anim()
        import numpy as np
        from anim import Clip,roblox_transform,export_xml,validate_xml
        from rig import JOINTS
        R,p=roblox_transform([90,0,0],[1,2,3])
        np.testing.assert_allclose(p,[-1,3,2])
        np.testing.assert_allclose(R@np.array([0,1,0]),[0,0,-1],atol=1e-8)
        clip=Clip({'schema':'alien-anim-1','body':'Selftest','clip':'attack','loop':False,'priority':'Action',
            'keyframes':[{'time':0,'joints':{}},{'time':1,'easing':'Cubic','direction':'InOut','joints':{'RightElbow':[20,0,0]}}],
            'markers':[{'name':'Strike','time':.42}]})
        folder=Path(__file__).resolve().parent.parent/'_selftest'
        folder.mkdir(exist_ok=True)
        path=folder/'unit-attack.rbxmx'
        export_xml(clip,path)
        result=validate_xml(path,clip)
        self.assertTrue(result['pass']);self.assertEqual(result['markers'],[{'name':'Strike','time':.42}])
        self.assertEqual(result['poses_per_keyframe'],16)
        # A corrupted matrix must fail even when every node name remains correct.
        text=path.read_text();path.write_text(text.replace('<R00>1</R00>','<R00>2</R00>',1))
        with self.assertRaises(ValueError):validate_xml(path,clip)

    def test_bad_enums_and_marker_times_rejected(self):
        self.require_anim()
        from anim import Clip
        base={'schema':'alien-anim-1','body':'Selftest','clip':'walk','loop':True,'priority':'Movement','keyframes':[{'time':0,'joints':{}},{'time':1,'joints':{}}]}
        with self.assertRaises(ValueError):Clip({**base,'priority':'Unknown'})
        with self.assertRaises(ValueError):Clip({**base,'markers':[{'name':'Strike','time':2}]})
        with self.assertRaises(ValueError):Clip({**base,'keyframes':[{'time':0,'easing':'Sine','joints':{}},{'time':1,'joints':{}}]})

    def test_nonlinear_marker_export_has_bounded_interpolation(self):
        self.require_anim()
        import xml.etree.ElementTree as ET
        import numpy as np
        from anim import Clip,export_xml,easing_value,EASING,DIRECTION
        clip=Clip({'schema':'alien-anim-1','body':'Selftest','clip':'attack','loop':False,'priority':'Action',
            'keyframes':[{'time':0,'easing':'Cubic','direction':'Out','joints':{}},{'time':1,'joints':{'RightElbow':[90,0,0]}}],
            'markers':[{'name':'Strike','time':.5}]})
        path=Path(__file__).resolve().parent.parent/'_selftest'/'unit-bounded.rbxmx'
        export_xml(clip,path)
        frames=ET.parse(path).getroot().findall("Item/Item[@class='Keyframe']")
        samples=[]
        for frame in frames:
            time=float(frame.findtext("Properties/float[@name='Time']"))
            pose=next(p for p in frame.iter('Item') if p.get('class')=='Pose' and p.findtext("Properties/string[@name='Name']")=='RightLowerArm')
            props=pose.find('Properties');cf=props.find('CoordinateFrame')
            # Roblox X rotation is opposite Blender X; read the actual XML angle.
            angle=-np.degrees(np.arctan2(float(cf.findtext('R21')),float(cf.findtext('R11'))))
            style=next(k for k,v in EASING.items() if v==int(props.findtext("token[@name='EasingStyle']")))
            direction=next(k for k,v in DIRECTION.items() if v==int(props.findtext("token[@name='EasingDirection']")))
            samples.append((time,angle,style,direction))
        max_error=0
        for left,right in zip(samples,samples[1:]):
            for alpha in (.25,.5,.75):
                t=left[0]+alpha*(right[0]-left[0])
                actual=left[1]+(right[1]-left[1])*easing_value(alpha,left[2],left[3])
                # Independent Cubic Out formula, not Clip.pose.
                expected=90*(1-(1-t)**3)
                max_error=max(max_error,abs(actual-expected))
        from anim import EXPORT_MAX_ANGLE_DEGREES
        self.assertLessEqual(max_error,EXPORT_MAX_ANGLE_DEGREES)
        self.assertEqual(samples[0][2:4],('Cubic','Out'))

    def test_walk_slide_rejects_static_and_airborne_feet(self):
        from anim import Clip,walk_slide
        from details import plate
        from rig import JOINTS
        rig={'joints':{j:{'part0':p0,'part1':p1,'position':[0,0,0]} for j,(p0,p1) in JOINTS.items()}}
        clip=Clip({'schema':'alien-anim-1','body':'Selftest','clip':'walk','loop':True,'priority':'Movement','walkSpeed':1,
                   'keyframes':[{'time':0,'joints':{}},{'time':1,'joints':{}}]})
        feet=[plate([x,0,.1],[.3,.4,.2],0,part=p,colour='Bone') for x,p in [(-.5,'LeftFoot'),(.5,'RightFoot')]]
        report=walk_slide(feet,rig,clip)
        self.assertFalse(report['pass']);self.assertAlmostEqual(report['average_studs_per_second'],1)
        for foot in feet:foot.vertices[:,2]+=2
        report=walk_slide(feet,rig,clip)
        self.assertFalse(report['pass']);self.assertEqual(report['stance_samples'],0)

    def test_fractional_constant_step_and_marker_keep_exact_time(self):
        import xml.etree.ElementTree as ET
        from anim import Clip,export_xml
        clip=Clip({'schema':'alien-anim-1','body':'Selftest','clip':'attack','loop':False,'priority':'Action',
                   'keyframes':[{'time':0,'easing':'Constant','joints':{}},
                                {'time':1/3,'easing':'Linear','joints':{'RightElbow':[90,0,0]}},
                                {'time':1,'joints':{}}], 'markers':[{'name':'Strike','time':1/3}]})
        path=Path(__file__).resolve().parent.parent/'_selftest'/'unit-fractional.rbxmx'
        result=export_xml(clip,path)
        self.assertEqual(result['markers'][0]['time'],1/3)
        times=[float(e.text) for e in ET.parse(path).getroot().findall("Item/Item/Properties/float[@name='Time']")]
        self.assertIn(1/3,times)


if __name__=='__main__':unittest.main()
