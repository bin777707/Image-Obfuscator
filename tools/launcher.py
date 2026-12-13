#!/usr/bin/env python3
"""Regenerate fixed white icons and the black adaptive foreground from the original 1271x1271 outline.

Optional, not a build dependency: python -m pip install pillow numpy scipy
Usage: python tools/launcher.py '/path/to/outline.png'
The prepared Android resources and 1024-pixel PNG are already in this project.
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

root = Path(__file__).resolve().parents[1]
res = root / 'android/app/src/main/res'
if len(sys.argv) != 2:
    raise SystemExit('Pass the original RGBA outline image as the only argument.')
source = np.asarray(Image.open(sys.argv[1]).convert('RGBA'), dtype='float32')
light = .2126 * source[:,:,0] + .7152 * source[:,:,1] + .0722 * source[:,:,2]
coverage = np.clip((249-light)/235, 0, 1) * (source[:,:,3]/255)
coverage = gaussian_filter(np.clip((coverage-.013)*1.04, 0, 1), .37)
mask = Image.fromarray((coverage*255+.5).astype('uint8'))
mask = mask.crop(mask.getbbox())


def art(size, fraction, foreground=False):
    scale = size*fraction/mask.width
    alpha = mask.resize((round(mask.width*scale), round(mask.height*scale)), Image.Resampling.LANCZOS)
    matte = Image.new('L', (size,size))
    matte.paste(alpha, ((size-alpha.width)//2, (size-alpha.height)//2))
    out = Image.new('RGBA', matte.size, (0,0,0,0))
    out.putalpha(matte)
    if foreground:  # Only the ink layer uses alpha. The adaptive background is solid white.
        return out
    white = Image.new('RGB', matte.size, (255, 255, 255))
    white.paste(out, (0, 0), matte)
    return white


brand = root / 'docs/branding'
brand.mkdir(parents=True, exist_ok=True)
master = art(1024, .78)
master.save(brand / 'icon.png', optimize=True)
master.save(brand / 'icon.ico', sizes=[(i,i) for i in (16,24,32,48,64,96,128,256)])
art(144,.80).save(root / 'assets/mark.png', optimize=True)
for density, size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
    folder = res / ('mipmap-'+density)
    folder.mkdir(parents=True,exist_ok=True)
    art(size,.77).save(folder/'ic_launcher.png',optimize=True)
    # Foreground for 108 dp adaptive art. Strokes remain within the central 66 dp circle.
    art(round(size*108/48),.478,foreground=True).save(folder/'ic_art.png',optimize=True)
