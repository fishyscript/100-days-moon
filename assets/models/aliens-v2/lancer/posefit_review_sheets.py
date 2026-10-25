"""Dependency-free labeled contact sheet of all final pose overlays."""
import json
import numpy as np
import posefit as p

# Tiny 3x5 capitals keep this helper portable in bundled Blender Python.
FONT=dict(zip('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.-:> ',[
 '111101101101111','010110010010111','111001111100111','111001111001111','101101111001001',
 '111100111001111','111100111101111','111001001001001','111101111101111','111101111001111',
 '010101111101101','110101110101110','111100100100111','110101101101110','111100110100111',
 '111100110100100','111100101101111','101101111101101','111010010010111','001001001101111',
 '101101110101101','100100100100111','101111111101101','101111111111101','111101101101111',
 '111101111100100','111101101111001','111101110101101','111100111001111','111010010010010',
 '101101101101111','101101101101010','101101111111101','101101010101101','101101010010010',
 '111001010100111','000000000000010','000000111000000','000010000010000','100010001010100','000000000000000']))


def label(canvas,text,x,y,color=(25,25,25),scale=2):
    for char in text.upper():
        glyph=FONT.get(char,FONT[' '])
        for k,bit in enumerate(glyph):
            if bit=='1':canvas[y+(k//3)*scale:y+(k//3+1)*scale,x+(k%3)*scale:x+(k%3+1)*scale]=color
        x+=4*scale


def main():
    delivery=json.loads((p.OUT/'delivery.json').read_text())
    canvas=np.full((420*4,384*4,3),244,np.uint8)
    for i,row in enumerate(delivery['poses']):
        x=i%4*384;y=i//4*420
        rgb=p.read_png(p.OUT/row['overlay'])
        iy=np.minimum((np.arange(384)+.5)*rgb.shape[0]/384,rgb.shape[0]-1).astype(int)
        ix=np.minimum((np.arange(384)+.5)*rgb.shape[1]/384,rgb.shape[1]-1).astype(int)
        canvas[y:y+384,x:x+384]=rgb[iy[:,None],ix,:3]
        label(canvas,f'{row["clip"]} {row["time"]:g}S {row["view"]}',x+5,y+388)
        label(canvas,f'{row["before_iou"]:.3f} > {row["after_iou"]:.3f}',x+5,y+404)
    label(canvas,'RED: REFERENCE ONLY',390,1300,color=(240,55,55))
    label(canvas,'CYAN: MODEL ONLY',390,1320,color=(0,170,190))
    label(canvas,'GRAY: OVERLAP',390,1340,color=(110,110,110))
    p.write_png(p.OUT/'final-overlays.png',canvas)
    print(p.OUT/'final-overlays.png')


if __name__=='__main__':main()
