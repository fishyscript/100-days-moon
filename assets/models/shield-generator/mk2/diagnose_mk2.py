import sys
sys.dont_write_bytecode=True
from pathlib import Path
import bpy, numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent))
import gen_kit as k
for view in ("right","three-quarter"):
 ref=k.load_image(HERE.parents[2]/"concepts"/"shield-generator-2026-10-19"/"mk2"/("view-"+view+".png"))
 im=k.load_image(HERE/("render-"+view+".png"))
 _,rm,_=k.aligned(ref,k.reference_mask(ref))
 _,mm,_=k.aligned(im,im[:,:,3]>127)
 diff=np.full((640,640,3),220,np.uint8)
 diff[rm&mm]=(80,80,80); diff[rm&~mm]=(220,50,50); diff[mm&~rm]=(30,90,220)
 k.save_png(HERE/("silhouette-difference-"+view+".png"),diff)
 for y in range(16,624,40):
  print(view,y,"missing",int((rm[y:y+40]&~mm[y:y+40]).sum()),"excess",int((mm[y:y+40]&~rm[y:y+40]).sum()))
