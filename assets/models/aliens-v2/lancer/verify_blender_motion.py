"""Preserve authored motion between frames in the delivered Blender actions.

The shared kit checks/bakes actions at 30 Hz. This local helper checks feet at
120 Hz and, where needed, uses the existing XML export timeline for the bake.
It changes only the local animation .blend files and their reports.
"""
import json,math,sys
from pathlib import Path
import bpy
import numpy as np
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip,bake_action,posed_vertices
from geometry import Mesh
rig=json.loads((F/'rig-Lancer.json').read_text())
meshes=[Mesh(m['vertices'],m['faces'],m['part'],m['colour'],m['name']) for m in json.loads((F/'.runtime/mesh-cache.json').read_text())]
feet=[m for m in meshes if m.part.endswith('Foot')]
probes=[m for m in meshes if m.part.endswith(('Foot','Hand'))]

def check(c):
    low=1e9;error=0
    for t in np.linspace(0,c.duration,math.ceil(c.duration*120)+1):
        frame=1+float(t)*30;bpy.context.scene.frame_set(int(frame),subframe=frame-int(frame))
        bpy.context.view_layer.update();pose=c.pose(float(t))
        for m in probes:
            obj=bpy.data.objects[m.name]
            local=np.array([v.co for v in obj.data.vertices]);matrix=np.array(obj.matrix_world)
            actual=local@matrix[:3,:3].T+matrix[:3,3]
            if m.part.endswith('Foot'):low=min(low,float(actual[:,2].min()))
            error=max(error,float(np.max(abs(actual-posed_vertices(m,pose,rig)))))
    return {'sample_hz':120,'minimum_foot_z':low,'max_hand_or_foot_vertex_error_studs':error,
        'pass':low>=-.002 and error<.002}

summary=json.loads((F/'blender-motion-audit.json').read_text()) if (F/'blender-motion-audit.json').exists() else {}
names=(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []) or ['idle','walk','attack','jump','fall','toolHold']
for name in names:
    path=F/'anims'/f'{name}.blend';bpy.ops.wm.open_mainfile(filepath=str(path))
    bpy.context.preferences.filepaths.save_version=0
    c=Clip(json.loads(path.with_suffix('.json').read_text()))
    before=check(c);after=before;changed=False
    report_path=F/'anims'/f'{name}-report.json';report=json.loads(report_path.read_text())
    if not before['pass']:
        for action in list(bpy.data.actions):bpy.data.actions.remove(action)
        timeline=c.export_timeline()['times']
        c.sample_times=lambda fps=30:timeline
        dense=bake_action(c,rig,meshes)
        dense['sample_basis']='XML export timeline, including authored and interpolation-refinement samples'
        dense.pop('sample_fps',None)
        after=check(c);changed=True
        if not after['pass']:raise ValueError(f'{name} dense motion still differs: {after}')
        bpy.context.scene.frame_set(1);bpy.ops.wm.save_as_mainfile(filepath=str(path))
        report['kit_blender_action_validation']=report['blender_action_validation']
        report['blender_action_validation']=dense
    report['blender_between_frame_validation']={'before':before,'after':after,'rebaked':changed}
    report_path.write_text(json.dumps(report,indent=2)+'\n')
    summary[name]=report['blender_between_frame_validation']
    print('BETWEEN FRAME',name,json.dumps(summary[name]),flush=True)
(F/'blender-motion-audit.json').write_text(json.dumps(summary,indent=2)+'\n')
