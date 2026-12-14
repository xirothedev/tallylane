#!/usr/bin/env python3
"""Composite the Tallylane demo from its local timeline and native device captures."""
import argparse
from bisect import bisect_right
from dataclasses import dataclass
from functools import lru_cache
from itertools import repeat
import json
import math
from pathlib import Path
import subprocess
import tempfile

from PIL import Image, ImageColor, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent
ICON = ROOT / 'assets/tallylane-icon.png'
SOUNDTRACK = ROOT / 'assets/product-launch.mp3'
MOVIE = 'tallylane-product-demo.mp4'
FONT = '/System/Library/Fonts/Avenir Next.ttc'
WIDTH, HEIGHT, FPS = 3840, 2160, 30
LANCZOS = Image.Resampling.LANCZOS
INK, MUTED = '#171c25', '#4f5d6e'
DEVICES = {
    'ipad': (842, 318, 2638, 'tablet'),
    'iphone': (238, 938, 902, 'phone'),
}


@dataclass(frozen=True)
class Take:
    file: Path
    begin: float
    end: float
    duration: float


@dataclass(frozen=True)
class Chapter:
    id: str
    start: float
    title: str
    description: str
    iphone: tuple[Take, ...]
    ipad: tuple[Take, ...]


def read_timeline():
    timeline = json.loads((ROOT / 'timeline.json').read_text(encoding='utf-8'))
    chapters = []
    for entry in timeline['chapters']:
        takes = {}
        for device in DEVICES:
            takes[device] = tuple(
                Take(ROOT / take['file'], take.get('in', 0), take.get('out', 0), take['duration'])
                for take in entry.get(device, [])
            )
        chapters.append(Chapter(
            entry['id'], entry['start'], entry['title'], entry['description'], **takes,
        ))

    missing = {
        take.file for chapter in chapters for device in DEVICES for take in getattr(chapter, device)
        if not take.file.is_file()
    }
    missing.update(path for path in (ICON, Path(FONT)) if not path.is_file())
    if missing:
        raise FileNotFoundError('\n'.join(str(path) for path in sorted(missing)))
    return timeline['duration'], chapters


def clamp(value):
    return max(0.0, min(1.0, value))


def smooth(value):
    value = clamp(value)
    return value * value * (3 - 2 * value)


def command(*args):
    return ["ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-y", *map(str, args)]


@lru_cache(maxsize=40)
def load_still(path, size):
    return Image.open(path).convert("RGB").resize(size, LANCZOS)


@lru_cache(maxsize=32)
def round_mask(size, radius):
    # Render the edge at twice its final resolution for clean rounded corners.
    width, height = size
    mask = Image.new("L", (width * 2, height * 2))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, width * 2 - 1, height * 2 - 1),
                                           radius * 2, fill=255)
    return mask.resize(size, LANCZOS)


def alpha_paste(canvas, color, mask, at):
    canvas.paste(color, at, mask)


def blend_color(start, end, ratio):
    return tuple(round(a + (b - a) * ratio) for a, b in zip(ImageColor.getrgb(start), ImageColor.getrgb(end)))


@lru_cache(maxsize=24)
def device_shell(width, kind):
    device_inset = 9 if kind == "phone" else 11
    inset = device_inset + max(2, round(width * .008))
    radius = round(width * .13) if kind == "phone" else round(width * .037)
    screen_height = round(width * (2622 / 1206 if kind == "phone" else 1668 / 2420))
    body_w, body_h = width + inset * 2, screen_height + inset * 2
    body_size = body_w, body_h
    edge = round_mask(body_size, radius + inset)
    ridge_color = Image.new("RGB", (1, body_h))
    for y in range(body_h):
        k = y / max(1, body_h - 1)
        color = blend_color("#d9e0e7", "#666f7d", k ** 0.70)
        ridge_color.putpixel((0, y), color)
    aluminum = ridge_color.resize(body_size)
    pad = 83
    shade_size = body_w + pad * 2, body_h + pad * 2 + 18
    shade = Image.new("L", shade_size)
    shade.paste(46, (pad, pad + 18), edge)
    shade = shade.filter(ImageFilter.GaussianBlur(25))
    return inset, radius, screen_height, aluminum, edge, shade, pad


@lru_cache
def font(size, weight=2):
    return ImageFont.truetype(FONT, size, index=weight)


def text_tile(lines, size, leading, color, weight, align):
    text_font = font(size, weight)
    width = math.ceil(max(text_font.getlength(line) for line in lines)) + 24
    height = (len(lines) - 1) * leading + size * 2
    image = Image.new("RGBA", (width, height))
    draw = ImageDraw.Draw(image)
    x = width // 2 if align == "center" else 11
    anchor = "mt" if align == "center" else "lt"
    for i, line in enumerate(lines):
        draw.text((x, 10 + leading * i), line, fill=color, font=text_font, anchor=anchor)
    return image


@lru_cache(maxsize=45)
def copy_layer(lines, size, leading, color, weight, align, alpha=255):
    image = text_tile(lines, size, leading, color, weight, align)
    if alpha != 255:
        image.putalpha(image.getchannel("A").point(lambda px: px * alpha // 255))
    return image


def copy(canvas, lines, x, y, size, t, *, weight=2, color=INK, align="left",
         delay=0.0, intro=True, leading=None):
    if isinstance(lines, str):
        lines = (lines,)
    leading = leading or round(size * 1.11)
    opacity = smooth((t - delay) / .35) if intro else 1
    if opacity == 0:
        return
    scale = round(opacity * 255)
    tile = copy_layer(lines, size, leading, color, weight, align, scale)
    start_x = round(x - tile.width / 2) if align == "center" else round(x - 11)
    canvas.paste(tile, (start_x, round(y - 10 + 11 * (1 - opacity))), tile)


@lru_cache
def logo(size):
    return load_still(ICON, (size, size))


def decode(source, size, directory):
    file, start, end, duration = source.file, source.begin, source.end, source.duration
    count = round(duration * FPS)
    if file.suffix == '.png':
        return repeat(load_still(file, size), max(1, count))
    width, height = size
    # Decode native Simulator video with orientation metadata, then resample directly to the device.
    length = end - start
    ratio = duration / length
    raw = Path(directory) / f'{abs(hash((source, size)))}.rgb'
    filters = (
        f'trim=start=0:end={length:.5f},setpts=(PTS-STARTPTS)*{ratio:.8f},'
        f'fps={FPS}:start_time=0,scale={width}:{height}:flags=lanczos,'
        f'tpad=stop_mode=clone:stop_duration={duration:.5f}'
    )
    subprocess.run(command(
        '-threads', 2, '-ss', start, '-i', file, '-an', '-filter_threads', 2,
        '-vf', filters, '-frames:v', count, '-threads', 1, '-pix_fmt', 'rgb24', '-f', 'rawvideo', raw,
    ), check=True)

    def frames():
        try:
            with raw.open('rb') as handle:
                for _ in range(count):
                    pixels = handle.read(width * height * 3)
                    if not pixels:
                        raise ValueError(f'Empty decode for {file.name} at {start}')
                    yield Image.frombytes('RGB', size, pixels)
        finally:
            raw.unlink(missing_ok=True)
    return frames()


def screen_stream(batches, size, folder):
    final = None
    for source in batches:
        for frame in decode(source, size, folder):
            final = frame
            yield frame
    if final is None:
        raise ValueError('Missing device footage')
    while True:
        yield final


def screen_size(device):
    _, _, width, kind = DEVICES[device]
    return width, device_shell(width, kind)[2]


@lru_cache
def stage():
    canvas = Image.new('RGB', (WIDTH, HEIGHT), 'white')
    for x, y, width, kind in DEVICES.values():
        inset, radius, _, aluminum, edge, shade, pad = device_shell(width, kind)
        alpha_paste(canvas, '#080b12', shade, (x - inset - pad, y - inset - pad))
        canvas.paste(aluminum, (x - inset, y - inset), edge)
        rail = aluminum.width - 4, aluminum.height - 4
        alpha_paste(canvas, '#0e1218', round_mask(rail, radius + inset - 2),
                         (x - inset + 2, y - inset + 2))
    return canvas


@lru_cache
def phone_edge():
    # The phone overlaps the tablet just as it does in the supplied reference.
    inset, radius, height, aluminum, edge, shade, shade_pad = device_shell(902, 'phone')
    rail = aluminum.width - 4, aluminum.height - 4
    body = aluminum.copy()
    alpha_paste(body, '#0e1218', round_mask(rail, radius + inset - 2), (2, 2))
    return inset, radius, height, body, edge, shade, shade_pad


def composition(chapter, t, iphone=None, ipad=None):
    if chapter.id == 'closing':
        canvas = Image.new('RGB', (WIDTH, HEIGHT), 'white')
        name = font(202, 2)
        row_width = 175 + 40 + name.getlength('Tallylane')
        left = (WIDTH - row_width) / 2
        alpha_paste(canvas, logo(175), round_mask((175, 175), 39), (round(left), 938))
        copy(canvas, 'Tallylane', left + 215, 930, 202, t + .06, color=INK)
        copy(canvas, chapter.description, 1920, 1208, 60, t, align='center',
                  color=MUTED, weight=5, delay=.18)
        return canvas
    canvas = stage().copy()
    x, y, width, kind = DEVICES['ipad']
    _, radius, height, _, _, _, _ = device_shell(width, kind)
    canvas.paste(ipad, (x, y), round_mask((width, height), radius))
    x, y, width, _ = DEVICES['iphone']
    inset, radius, height, body, edge, shade, shade_pad = phone_edge()
    alpha_paste(canvas, '#080b12', shade, (x - inset - shade_pad, y - inset - shade_pad))
    canvas.paste(body, (x - inset, y - inset), edge)
    canvas.paste(iphone, (x, y), round_mask((width, height), radius))
    if chapter.id == 'opening':
        x, y = 912, 16
        alpha_paste(canvas, logo(136), round_mask((136, 136), 30), (x, y + 10))
        copy(canvas, 'Tallylane', x + 174, y, 164, t + .08, color=INK)
        copy(canvas, chapter.description, x + 6, 188, 54, t, weight=5, color=MUTED, delay=.25)
        return canvas

    title_size = 132 if len(chapter.title) <= 24 else 122
    copy(canvas, chapter.title, 906, 26, title_size, t + .17, color=INK)
    copy(canvas, chapter.description, 912, 198, 52, t + .03, weight=5, color=MUTED, delay=.12)
    return canvas


def save_poster(chapter, destination):
    screens = {
        device: load_still(getattr(chapter, device)[0].file, screen_size(device))
        for device in DEVICES
    }
    composition(chapter, 1.2, **screens).save(destination, lossless=True)


def render(duration, chapters, destination, cache_dir, soundtrack):
    boundaries = [round(chapter.start * FPS) for chapter in chapters]
    audio_codec = ('-c:a', 'aac', '-b:a', '320k') if soundtrack == SOUNDTRACK else ('-c:a', 'copy')
    encoder = subprocess.Popen(command(
        '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{WIDTH}x{HEIGHT}', '-r', FPS, '-i', 'pipe:0',
        '-i', soundtrack, '-map', '0:v:0', '-map', '1:a:0', '-c:v', 'libx264',
        '-profile:v', 'high', '-preset', 'veryfast', '-crf', 14, '-threads:v', 6, '-pix_fmt', 'yuv420p',
        '-g', 60, '-vf', 'scale=out_color_matrix=bt709:out_range=tv',
        '-color_primaries', 'bt709', '-color_trc', 'bt709', '-colorspace', 'bt709',
        *audio_codec, '-t', duration, '-movflags', '+faststart', destination,
    ), stdin=subprocess.PIPE)

    current = -1
    last_frame = None
    outgoing = None
    streams = {}
    try:
        for frame in range(round(FPS * duration)):
            index = bisect_right(boundaries, frame) - 1
            chapter = chapters[index]
            offset = frame - boundaries[index]
            if current != index:
                outgoing = last_frame if chapter.id == 'closing' else None
                current = index
                streams = {
                    device: screen_stream(getattr(chapter, device), screen_size(device), cache_dir)
                    for device in DEVICES if getattr(chapter, device)
                }
                print(f'{frame / FPS:05.2f}  {chapter.id}', flush=True)
            last_frame = composition(chapter, offset / FPS, **{
                device: next(stream) for device, stream in streams.items()
            })
            output = last_frame
            if outgoing is not None and offset < 6:
                output = Image.blend(outgoing, last_frame, smooth((offset + 1) / 6))
            else:
                outgoing = None
            encoder.stdin.write(output.tobytes())
    finally:
        encoder.stdin.close()
        result = encoder.wait()
    if result:
        raise RuntimeError(f'Video encoder failed with status {result}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-dir', type=Path, default=ROOT)
    parser.add_argument('--poster-only', action='store_true')
    args = parser.parse_args()
    duration, chapters = read_timeline()
    soundtrack = SOUNDTRACK if SOUNDTRACK.is_file() else ROOT / MOVIE
    if not args.poster_only and not soundtrack.is_file():
        parser.error(f'Audio is missing. Keep {MOVIE} beside render.py or add {SOUNDTRACK.name} in assets/.')
    args.output_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='.demo-render-', dir=args.output_dir) as staging:
        staged = Path(staging)
        poster = 'tallylane-product-demo-poster.webp'
        save_poster(chapters[0], staged / poster)
        if not args.poster_only:
            with tempfile.TemporaryDirectory(prefix='tallylane-demo-frames-') as frames:
                render(duration, chapters, staged / MOVIE, frames, soundtrack)
            (staged / MOVIE).replace(args.output_dir / MOVIE)
        (staged / poster).replace(args.output_dir / poster)


if __name__ == '__main__':
    main()
