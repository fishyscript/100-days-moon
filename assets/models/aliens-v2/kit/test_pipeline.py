"""End-to-end artifact assertions; run after selftest fixture/build/animation commands."""
import json
from pathlib import Path
import unittest

FOLDER=Path(__file__).resolve().parent.parent/'_selftest'


class PipelineTests(unittest.TestCase):
    def test_synthetic_build_artifacts(self):
        path=FOLDER/'mesh-report-Selftest.json'
        self.assertTrue(path.exists(),'synthetic Blender build has not run')
        report=json.loads(path.read_text())
        self.assertTrue(report['budget_pass'])
        self.assertTrue(report['export_roundtrip_fbx']['pass'])
        for suffix in ('.blend','.fbx','.glb'):
            self.assertGreater((FOLDER/f'Alien_Selftest{suffix}').stat().st_size,100)
        compare=json.loads((FOLDER/'compare.json').read_text())
        for view in ('front','back','left','top'):
            self.assertGreaterEqual(compare['views'][view]['iou'],.9,view)
        from rig import validate_rig
        validate_rig(json.loads((FOLDER/'rig-Selftest.json').read_text()))

    def test_synthetic_animation_artifacts(self):
        for name in ('walk','attack'):
            path=FOLDER/'anims'/f'{name}-report.json'
            self.assertTrue(path.exists(),f'{name} animation has not run')
            report=json.loads(path.read_text())
            self.assertTrue(report['xml_validation']['pass'])
            self.assertTrue(report['blender_action_validation']['pass'])
            if name=='walk':
                self.assertGreater(report['walk_slide']['stance_samples'],10)
                self.assertLess(report['walk_slide']['average_studs_per_second'],.3)
            else:
                self.assertEqual(report['xml_validation']['markers'],[{'name':'Strike','time':.42}])
                self.assertGreaterEqual(report['pose_references'][0]['iou'],.9)


if __name__=='__main__': unittest.main()
