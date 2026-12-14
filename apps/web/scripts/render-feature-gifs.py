"""Cut the Features previews from the approved 4K product demo."""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / 'docs/demo/tallylane-product-demo.mp4'
OUTPUT = ROOT / 'apps/web/public/media/features'
WIDTH, HEIGHT, FPS = 576, 432, 10

# Each preview lists source intervals followed by a crop in UHD coordinates.
# The crops follow the action on iPad so text remains readable at card width.
PREVIEWS = {
    'receipt': (((5.65, 9.35),), (1568, 1176, 1350, 625)),
    'draft': (((12.30, 15.95),), (1712, 1284, 1280, 586)),
    'search': (((18.30, 22.10),), (1840, 1380, 1200, 430)),
    'task': (((29.20, 31.82),), (1552, 1164, 1904, 474)),
    'agent': (((32.98, 34.12), (36.65, 38.36)), (1680, 1260, 1480, 772)),
    'automation': (((52.75, 54.65), (58.40, 61.40)), (1552, 1164, 1904, 490)),
}


def encode(name, intervals, crop):
    transform = f'crop={":".join(map(str, crop))},scale={WIDTH}:{HEIGHT}:flags=lanczos'
    ffmpeg = ['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin', '-y']
    inputs = []
    for start, end in intervals:
        inputs.extend(['-ss', f'{start:.3f}', '-t', f'{end - start:.3f}', '-i', str(SOURCE)])

    # Join the selected moments, then build one palette for the entire GIF.
    chain = [
        f'[{i}:v]{transform},fps={FPS},setsar=1,setpts=PTS-STARTPTS[t{i}]'
        for i in range(len(intervals))
    ]
    tracks = ''.join(f'[t{i}]' for i in range(len(intervals)))
    chain.append(f'{tracks}concat=n={len(intervals)}:v=1:a=0,split[frames][colors]')
    chain.append('[colors]palettegen=max_colors=96:stats_mode=diff[palette]')
    chain.append('[frames][palette]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle[gif]')
    subprocess.run([
        *ffmpeg, *inputs, '-filter_complex_threads', '2', '-filter_complex', ';'.join(chain),
        '-map', '[gif]', '-an', '-loop', '0', str(OUTPUT / f'{name}.gif'),
    ], check=True)
    with tempfile.TemporaryDirectory() as temp:
        still = Path(temp) / 'still.png'
        subprocess.run([
            *ffmpeg, '-ss', f'{intervals[-1][1] - .12:.3f}', '-i', str(SOURCE),
            '-frames:v', '1', '-vf', transform, '-an', str(still),
        ], check=True)
        subprocess.run([
            'cwebp', '-quiet', '-q', '90', str(still), '-o', str(OUTPUT / f'{name}.webp'),
        ], check=True)


if __name__ == '__main__':
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for clip_name, (source_intervals, source_crop) in PREVIEWS.items():
        encode(clip_name, source_intervals, source_crop)
