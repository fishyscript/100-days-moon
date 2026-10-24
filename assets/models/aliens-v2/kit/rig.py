"""alien-rig-2 hierarchy and rigid pose transforms, entirely in Blender axes.

All rest frames are world aligned. pose_matrices maps REST WORLD vertices to
posed world vertices. A child deformation is parent @ T(pivot) @ local_motion
@ T(-pivot). Root translation is in its rest axes, before its rotation.
Empties instead use parent-local pivot differences, so animation channels can
be set directly without adding the pivot a second time.
"""
import numpy as np
from geometry import euler_matrix,mesh_stats

JOINTS={
    'Root':('HumanoidRootPart','LowerTorso'),
    'Waist':('LowerTorso','UpperTorso'),
    'Neck':('UpperTorso','Head'),
}
for side in ('Left','Right'):
    for joint,p0,p1 in [('Shoulder','UpperTorso',f'{side}UpperArm'),('Elbow',f'{side}UpperArm',f'{side}LowerArm'),('Wrist',f'{side}LowerArm',f'{side}Hand'),('Hip','LowerTorso',f'{side}UpperLeg'),('Knee',f'{side}UpperLeg',f'{side}LowerLeg'),('Ankle',f'{side}LowerLeg',f'{side}Foot')]:
        JOINTS[side+joint]=(p0,p1)
PARTS=tuple(v[1] for v in JOINTS.values())
COLLIDE={'LowerTorso','UpperTorso','Head','LeftUpperLeg','RightUpperLeg','LeftLowerLeg','RightLowerLeg'}


def pose_matrices(joints,pose=None):
    pose=pose or {};result={'HumanoidRootPart':np.eye(4)};pending=dict(joints)
    unknown=set(pose)-set(joints)
    if unknown: raise ValueError(f'unknown pose joints {unknown}')
    while pending:
        progressed=False
        for name,j in list(pending.items()):
            if j['part0'] not in result: continue
            value=pose.get(name,[0,0,0])
            rot=value.get('rot',[0,0,0]) if isinstance(value,dict) else value
            pos=value.get('pos',[0,0,0]) if isinstance(value,dict) else [0,0,0]
            if name!='Root' and np.any(pos): raise ValueError('only Root can translate')
            R=euler_matrix(rot);p=np.asarray(j['position'])
            local=np.eye(4);local[:3,:3]=R;local[:3,3]=p+np.array(pos)-R@p
            result[j['part1']]=result[j['part0']]@local
            del pending[name];progressed=True
        if not progressed: raise ValueError('cyclic or disconnected rig')
    return result


def make_rig(meshes,metadata,joints,root,equipment=None,attachments=None):
    stats={m.name:mesh_stats(m) for m in meshes}
    if len(stats)!=len(meshes): raise ValueError('duplicate mesh names')
    parts={}
    for part in PARTS:
        members=[m.name for m in meshes if m.part==part]
        if not members: raise ValueError(f'missing part {part}')
        leader=max(members,key=lambda name:stats[name]['surface_area'])
        parts[part]={'leader':leader,'members':members,'collide':part in COLLIDE,
                     'center':stats[leader]['center'],'size':stats[leader]['size']}
    if set(joints)!=set(JOINTS): raise ValueError('rig must have the 15 exact joint names')
    for name,(p0,p1) in JOINTS.items():
        if (joints[name]['part0'],joints[name]['part1'])!=(p0,p1): raise ValueError(f'incorrect edge {name}')
    equip=None
    if equipment:
        equip=dict(equipment)
        members=[m.name for m in meshes if m.part==equip['handleName']]
        if not members: raise ValueError('equipment has no mesh')
        leader=max(members,key=lambda name:stats[name]['surface_area'])
        equip.update(leader=leader,members=members,center=stats[leader]['center'])
    result={'schema':'alien-rig-2','axis_convention':'Right +X; front -Y; up +Z. One Blender unit = one stud.',
            **metadata,'rigType':'R15','hipHeight':root['center'][2]-root['size'][2]/2,'root':root,
            'parts':parts,'joints':joints,'equipment':equip,'attachments':attachments or [],
            'objectCenters':{n:s['center'] for n,s in stats.items()}}
    validate_rig(result)
    return result


def validate_rig(rig):
    if rig['schema']!='alien-rig-2' or rig['rigType']!='R15': raise ValueError('invalid rig schema')
    if set(rig['parts'])!=set(PARTS) or set(rig['joints'])!=set(JOINTS): raise ValueError('invalid rig topology')
    owned=[]
    for part,spec in rig['parts'].items():
        if spec['leader'] not in spec['members'] or spec['collide']!=(part in COLLIDE): raise ValueError(f'bad part {part}')
        if np.any(np.asarray(spec['size'])<=0): raise ValueError('zero-sized leader')
        owned+=spec['members']
    for name,(p0,p1) in JOINTS.items():
        j=rig['joints'][name]
        if (j['part0'],j['part1'])!=(p0,p1) or not np.isfinite(j['position']).all(): raise ValueError('invalid joint')
    if not np.isfinite(rig['root']['center']).all() or np.any(np.array(rig['root']['size'])<=0): raise ValueError('invalid root')
    if abs(rig['hipHeight']-(rig['root']['center'][2]-rig['root']['size'][2]/2))>1e-6: raise ValueError('invalid hipHeight')
    expected={'Scythe':('SwordHandle','RightLowerArm'),'Brute':('ClubHandle','RightHand'),'Lancer':('CannonHandle','RightLowerArm')}
    equipment=rig.get('equipment')
    if rig['body'] in expected:
        if equipment is None or (equipment['handleName'],equipment['limb'])!=expected[rig['body']]: raise ValueError('wrong equipment contract')
    if equipment:
        if equipment['limb'] not in PARTS or equipment['leader'] not in equipment['members']: raise ValueError('invalid equipment')
        owned+=equipment['members']
    if rig['body']=='Lancer':
        muzzles=[a for a in rig['attachments'] if a['name']=='Muzzle']
        if len(muzzles)!=1 or muzzles[0]['parent']!='CannonHandle': raise ValueError('Lancer needs exactly one CannonHandle.Muzzle')
    for attachment in rig['attachments']:
        if attachment['parent'] not in (*PARTS, equipment['handleName'] if equipment else ''): raise ValueError('invalid attachment parent')
        if not np.isfinite(attachment['position']).all() or not np.isfinite(attachment['look']).all() or np.linalg.norm(attachment['look'])<1e-8: raise ValueError('invalid attachment frame')
    if len(owned)!=len(set(owned)) or set(owned)!=set(rig['objectCenters']): raise ValueError('mesh ownership mismatch')
    if any(not n.startswith('ALN_') for n in owned): raise ValueError('invalid mesh naming')
    pose_matrices(rig['joints'])
    return {'pass':True,'parts':15,'joints':15,'objects':len(owned)}


def create_empties(rig,objects):
    """Parent Blender meshes without changing rest world geometry; root is viewport-only."""
    import bpy
    from mathutils import Matrix
    root=bpy.data.objects.new('HumanoidRootPart',None)
    bpy.context.collection.objects.link(root)
    root.empty_display_type='CUBE';root.empty_display_size=.5
    root.location=rig['root']['center'];root.scale=rig['root']['size']
    root.hide_render=True
    root['non_exported']=True
    # Rig parent must not inherit the display box's nonuniform scale.
    pivots={'HumanoidRootPart':np.array(rig['root']['center'])}
    empties={'HumanoidRootPart':root}
    # JSON mappings and callers need not declare ancestors before children.
    for joint in JOINTS:
        spec=rig['joints'][joint]
        part=spec['part1'];pivot=np.array(spec['position'])
        obj=bpy.data.objects.new(part,None);bpy.context.collection.objects.link(obj)
        obj.empty_display_type='PLAIN_AXES';obj.empty_display_size=.2
        obj.rotation_mode='XYZ';obj['joint']=joint
        obj.parent=empties[spec['part0']]
        if spec['part0']=='HumanoidRootPart':
            obj.matrix_parent_inverse=Matrix.Diagonal((*[1/v for v in rig['root']['size']],1))
        obj.location=pivot-pivots[spec['part0']]
        obj['rest_location']=list(obj.location)
        empties[part]=obj;pivots[part]=pivot
    bpy.context.view_layer.update()
    by_name={o.name:o for o in objects}
    for part,spec in rig['parts'].items():
        for name in spec['members']:
            obj=by_name[name];world=obj.matrix_world.copy();obj.parent=empties[part];obj.matrix_world=world
    if rig.get('equipment'):
        e=rig['equipment']
        for name in e['members']:
            obj=by_name[name];world=obj.matrix_world.copy();obj.parent=empties[e['limb']];obj.matrix_world=world
    bpy.context.view_layer.update()
    return empties
