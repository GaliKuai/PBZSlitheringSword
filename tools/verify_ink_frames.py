"""Validate shipped alpha masks, their loop and their manifest."""
from pathlib import Path
import hashlib
import json

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
folder = ROOT / 'UI/Ink'
manifest = json.loads((folder / 'manifest.json').read_text('utf-8'))
assert manifest['frames'] == 16 and manifest['period'] == 2.4 and manifest['margin'] == 21
assert manifest['outward_scale'] == 3 and abs(manifest['source_stroke_coverage_scale'] - 2) < 1e-9
frames = []
for name, digest in manifest['files'].items():
    path = folder / name
    assert hashlib.sha256(path.read_bytes()).hexdigest() == digest, name
    image = Image.open(path)
    assert image.mode == 'RGBA' and image.size == tuple(manifest['size'])
    data = np.array(image)
    assert (data[:, :, :3] == 255).all(), 'black RGB would prevent tinting'
    alpha = data[:, :, 3]
    assert not alpha[[0, -1], :].any() and not alpha[:, [0, -1]].any(), 'clipped outer edge'
    y, x = np.mgrid[:alpha.shape[0], :alpha.shape[1]]
    wx = (x + .5) / alpha.shape[1] * ((245 - 12) / 3 + 42) - 21
    wy = (y + .5) / alpha.shape[0] * (9.6 + 42) - 21
    centre = (wx > 2.2) & (wx < (245 - 12) / 3 - 2.2) & (wy > 2.2) & (wy < 7.4)
    assert not alpha[centre].any(), 'centre must remain transparent'
    assert alpha.max() >= 180 and ((alpha > 0) & (alpha < 100)).sum() > 500
    frames.append(alpha.astype(float))
changes = [float(np.abs(frames[(i + 1) % 16] - frames[i]).mean()) for i in range(16)]
assert min(changes) > .1 and max(changes) < np.median(changes) * 1.8, 'discontinuous loop seam'
presets=json.loads((folder/'Presets/manifest.json').read_text('utf-8'))
assert set(presets)=={f'{spread}x{thickness}' for spread in range(1,6) for thickness in range(1,5)}
for key,entry in presets.items():
    spread,thickness=map(int,key.split('x'))
    margin=7*spread
    assert entry['margin']==margin and len(entry['files'])==16
    assert entry['size']==[round(((245-12)/3+2*margin)*4),round((9.6+2*margin)*4)]
    for name,digest in entry['files'].items():
        path=folder/'Presets'/key/name
        assert hashlib.sha256(path.read_bytes()).hexdigest()==digest
        image=Image.open(path)
        assert image.mode=='RGBA' and image.size==tuple(entry['size'])
        data=np.array(image);alpha=data[:,:,3]
        assert (data[:,:,:3]==255).all()
        assert not alpha[[0,-1],:].any() and not alpha[:,[0,-1]].any()
        y,x=np.mgrid[:alpha.shape[0],:alpha.shape[1]]
        wx=(x+.5)/alpha.shape[1]*((245-12)/3+2*margin)-margin
        wy=(y+.5)/alpha.shape[0]*(9.6+2*margin)-margin
        centre=(wx>2.2)&(wx<(245-12)/3-2.2)&(wy>2.2)&(wy<7.4)
        assert not alpha[centre].any(),key+' centre must remain transparent'
        if key=='3x2':assert digest==manifest['files'][name],'default preset changed'
print(json.dumps(dict(passed=True, frames=16, size=manifest['size'],
    presets=len(presets),preset_frames=sum(len(p['files']) for p in presets.values()),
    loop_mean_alpha_changes=changes, decoded_bytes=16 * frames[0].size * 4,
    native_import_tested=False), indent=2))
