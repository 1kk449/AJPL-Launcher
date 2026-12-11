"""透明 LOGO -> 全尺寸 ICO（保留透明通道，按主体裁成正方形）"""
import sys

from PIL import Image, ImageEnhance, ImageFilter

src, dst = sys.argv[1], sys.argv[2]

im = Image.open(src).convert('RGBA')
alpha = im.getchannel('A')
bbox = alpha.getbbox()
x0, y0, x1, y1 = bbox
side = int(max(x1 - x0, y1 - y0) * 1.04)
cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
left, top = cx - side // 2, cy - side // 2

canvas = Image.new('RGBA', (side, side), (0, 0, 0, 0))
crop = im.crop((max(0, left), max(0, top),
                min(im.width, left + side), min(im.height, top + side)))
canvas.paste(crop, (max(0, -left), max(0, -top), ))

sizes = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
frames = []
for s in sizes:
    f = canvas.resize((s, s), Image.LANCZOS)
    if s <= 48:
        rgb = f.convert('RGB')
        rgb = ImageEnhance.Color(rgb).enhance(1.25)
        rgb = ImageEnhance.Contrast(rgb).enhance(1.1)
        rgb = rgb.filter(ImageFilter.UnsharpMask(radius=0.7, percent=140, threshold=0))
        f = rgb.convert('RGBA')
        f.putalpha(canvas.resize((s, s), Image.LANCZOS).getchannel('A'))
    frames.append(f)

frames[-1].save(dst, format='ICO', sizes=[(s, s) for s in sizes],
                append_images=frames[:-1])
print('ok', dst, 'side', side, 'bbox', bbox, 'frames', len(frames))
