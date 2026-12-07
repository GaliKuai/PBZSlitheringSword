"""Adapt the user-supplied transparent ink border to a looping HUD ribbon.

Build-time only: Python + Pillow + numpy. No image processing in the game.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
FRAMES = 16
PERIOD = 2.4
WIDTH, HEIGHT, MARGIN, SCALE = (245 - 12) / 3, 9.6, 21, 4
OUTWARD_SCALE = 3


def sample(alpha, x, y):
    x = np.clip(x, 0, alpha.shape[1] - 1.001)
    y = np.clip(y, 0, alpha.shape[0] - 1.001)
    ix, iy = x.astype(int), y.astype(int)
    fx, fy = x - ix, y - iy
    return ((1 - fy) * ((1 - fx) * alpha[iy, ix] + fx * alpha[iy, ix + 1])
            + fy * ((1 - fx) * alpha[iy + 1, ix] + fx * alpha[iy + 1, ix + 1]))


def frame(alpha, phase):
    w, h = round((WIDTH + 2 * MARGIN) * SCALE), round((HEIGHT + 2 * MARGIN) * SCALE)
    yy, xx = np.mgrid[:h, :w].astype(float)
    x, y = (xx + .5) / w * (WIDTH + 2 * MARGIN) - MARGIN, (yy + .5) / h * (HEIGHT + 2 * MARGIN) - MARGIN
    # Stretch only coordinates outside the original bar; its interior stays put.
    x = np.where(x < 0, x / OUTWARD_SCALE, np.where(x > WIDTH, WIDTH + (x - WIDTH) / OUTWARD_SCALE, x))
    y = np.where(y < 0, y / OUTWARD_SCALE, np.where(y > HEIGHT, HEIGHT + (y - HEIGHT) / OUTWARD_SCALE, y))
    out = np.zeros_like(x)
    for edge in range(4):
        horizontal = edge < 2
        u = x / WIDTH if horizontal else y / HEIGHT
        normal = (y if edge == 0 else HEIGHT - y) if horizontal else (x if edge == 2 else WIDTH - x)
        theta = phase + edge * 1.7
        # Periodic deformation preserves filaments; no hard UV wrap or flashing.
        tangent = u + .035 * np.sin(theta + u * 5) + .012 * np.sin(2 * theta - u * 9)
        ripple = 5 * np.sin(theta + u * 8) + 2 * np.sin(2 * theta - u * 13)
        if edge == 0:
            sx, sy = 70 + tangent * 535, 60 + normal * 8 + ripple
        elif edge == 1:
            sx, sy = 70 + (1 - tangent) * 535, 775 - normal * 8 - ripple
        elif edge == 2:
            sx, sy = 94 + normal * 8 + ripple, 80 + tangent * 690
        else:
            sx, sy = 565 - normal * 8 - ripple, 80 + (1 - tangent) * 690
        ink = sample(alpha, sx, sy)
        # Fade before the texture boundary and keep the centre of the bar clear.
        outside = np.clip((normal + 7 - .8) / 2.5, 0, 1)
        inside = np.clip((2.1 - normal) / 1.4, 0, 1)
        along = np.clip((u + .07) / .07, 0, 1) * np.clip((1.07 - u) / .07, 0, 1)
        density = .8 + .2 * np.sin(theta - u * 7)
        ink = np.power(ink / 255, .65) * outside * inside * along * density * 1.1
        out = np.maximum(out, ink)
    out[[0, -1], :] = 0
    out[:, [0, -1]] = 0
    rgba = np.full((h, w, 4), 255, dtype=np.uint8)
    rgba[:, :, 3] = np.rint(np.clip(out, 0, 1) * 255).astype(np.uint8)
    return Image.fromarray(rgba)


def srgb_to_linear(a):
    a = np.asarray(a, dtype=float) / 255
    return np.where(a <= .04045, a / 12.92, ((a + .055) / 1.055) ** 2.4)


def linear_to_srgb(a):
    return np.rint(np.where(a <= .0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - .055) * 255).astype(np.uint8)


def preview(frames, target):
    target.mkdir(parents=True, exist_ok=True)
    # Match the current user's colour values, plus the exact -45 degree shear.
    purple = srgb_to_linear([91, 57, 154])
    tint = np.array([0, 0, 0], dtype=np.uint8)
    fill = tuple(linear_to_srgb(purple * .92 + srgb_to_linear([246, 206, 255]) * .08))
    pictures = []
    k = 4
    for tick in range(FRAMES * 4):
        picture = Image.new('RGBA', (1440, 360), (30, 31, 34, 255))
        draw = ImageDraw.Draw(picture)
        for segment in range(3):
            pos = tick / 2 + segment * FRAMES / 3
            index, frac = int(pos) % FRAMES, pos % 1
            tex = Image.blend(frames[index], frames[(index + 1) % FRAMES], frac)
            rgba = np.array(tex)
            rgba[:, :, :3] = tint
            elapsed = tick * .075
            ready_until = 4.2
            progress = min(1, elapsed / .22) if elapsed <= ready_until else max(0, 1 - (elapsed - ready_until) / .30)
            envelope = progress * progress * (3 - 2 * progress)
            breath = .55 + .45 * (.5 + .5 * math.cos(elapsed * 2 * math.pi / PERIOD))
            rgba[:, :, 3] = np.rint(rgba[:, :, 3] * .95 * envelope * breath).astype(np.uint8)
            tex = Image.fromarray(rgba)
            # Slate's default pivot is the centre; positive screen Y shears left.
            tex = tex.transform((tex.width + tex.height, tex.height), Image.Transform.AFFINE,
                                (1, 1, -tex.height, 0, 1, 0), Image.Resampling.BICUBIC)
            left = round(50 + segment * (WIDTH + 6) * k)
            top = 100
            bx, by = left + round(MARGIN * k + tex.height / 2), top + MARGIN * k
            hh, ww = HEIGHT * k, WIDTH * k
            pts = [(bx + hh / 2, by), (bx + ww + hh / 2, by),
                   (bx + ww - hh / 2, by + hh), (bx - hh / 2, by + hh)]
            draw.polygon(pts, fill=fill, outline=(175, 168, 160))
            picture.alpha_composite(tex, (left, top))
        pictures.append(picture.convert('RGB'))
    pictures[4].save(target / 'ink-motion-preview.png')
    pictures[0].save(target / 'ink-motion-preview.gif', save_all=True, append_images=pictures[1:],
                     duration=75, loop=0, disposal=2)


def main():
    global MARGIN, OUTWARD_SCALE
    parser = argparse.ArgumentParser()
    parser.add_argument('--reference', type=Path, default=ROOT / 'tools/assets/ink-reference.png')
    parser.add_argument('--preview', type=Path)
    parser.add_argument('--all-presets', action='store_true')
    args = parser.parse_args()
    reference = Image.open(args.reference).convert('RGBA')
    if reference.size != (658, 851):
        raise ValueError('Expected the supplied 658x851 reference')
    alpha = np.array(reference.getchannel('A'), dtype=float)
    # Expand the source filaments before the outward geometry warp. Choose the
    # dilation blend by integrated alpha so the stroke coverage doubles without
    # replacing the source's translucent branches with a solid outline.
    base_alpha = alpha
    original_coverage = alpha.sum()
    def thickened(thickness):
        # Preserve the established thickness=2 recipe exactly (its kernel is
        # smaller than the one needed for thickness=4).
        for size in range(3, 64, 2):
            dilated=np.array(reference.getchannel('A').filter(ImageFilter.MaxFilter(size)),dtype=float)
            if dilated.sum()>=original_coverage*thickness:break
        blend=min(1,original_coverage*(thickness-1)/(dilated.sum()-original_coverage))
        return base_alpha+(dilated-base_alpha)*blend
    alpha=thickened(2)
    frames = [frame(alpha, i * 2 * math.pi / FRAMES) for i in range(FRAMES)]
    target = ROOT / 'UI/Ink'
    target.mkdir(parents=True, exist_ok=True)
    hashes = {}
    for i, image in enumerate(frames):
        path = target / f'frame{i:02}.png'
        image.save(path, optimize=True)
        hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
    report = dict(frames=FRAMES, period=PERIOD, size=frames[0].size, margin=MARGIN,
                  outward_scale=OUTWARD_SCALE, source_stroke_coverage_scale=float(alpha.sum()/original_coverage),
                  reference_sha256=hashlib.sha256(args.reference.read_bytes()).hexdigest(), files=hashes)
    (target / 'manifest.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    if args.all_presets:
        presets={}
        for thickness in range(1,5):
            source=thickened(thickness)
            for spread in range(1,6):
                MARGIN,OUTWARD_SCALE=7*spread,spread
                key=f'{spread}x{thickness}'
                folder=target/'Presets'/key;folder.mkdir(parents=True,exist_ok=True)
                files={}
                for index in range(FRAMES):
                    picture=frame(source,index*2*math.pi/FRAMES)
                    path=folder/f'frame{index:02}.png';picture.save(path,optimize=True)
                    files[path.name]=hashlib.sha256(path.read_bytes()).hexdigest()
                presets[key]=dict(size=picture.size,margin=MARGIN,files=files)
                print('built '+key,flush=True)
        (target/'Presets/manifest.json').write_text(json.dumps(presets,indent=2)+'\n',encoding='utf-8')
        MARGIN,OUTWARD_SCALE=21,3
    if args.preview:
        preview(frames, args.preview)
    print(json.dumps({k: v for k, v in report.items() if k != 'files'}))


if __name__ == '__main__':
    main()
