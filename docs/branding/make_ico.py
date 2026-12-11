"""从 LOGO.png 生成全尺寸 Windows ICO（所有尺寸同一构图，避免列表小图标与预览不一致）"""
import sys

from PIL import Image, ImageChops, ImageEnhance, ImageFilter

src, dst = sys.argv[1], sys.argv[2]

im = Image.open(src).convert('RGBA')
base = im.getpixel((4, 4))

# 用较高阈值找主体范围（排除外发光），再补 3% 边距
bg_img = Image.new('RGBA', im.size, base)
diff = ImageChops.difference(im.convert('RGB'), bg_img.convert('RGB')).convert('L')
bbox = diff.point(lambda p: 255 if p > 60 else 0).getbbox()
x0, y0, x1, y1 = bbox
side = int(max(x1 - x0, y1 - y0) * 1.03)
cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
left, top = cx - side // 2, cy - side // 2

canvas = Image.new('RGBA', (side, side), base)
canvas.paste(
    im.crop((max(0, left), max(0, top), min(im.width, left + side), min(im.height, top + side))),
    (max(0, -left), max(0, -top)),
)
sq = canvas

sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
frames = []
for s in sizes:
    f = sq.resize((s, s), Image.LANCZOS)
    if s <= 48:
        f = ImageEnhance.Contrast(f).enhance(1.10)
        f = f.filter(ImageFilter.UnsharpMask(radius=1.0, percent=90, threshold=0))
    frames.append(f)

frames[-1].save(dst, format='ICO', sizes=[(s, s) for s in sizes])
print('ok', dst, 'frames', len(frames), 'side', side, 'bg', base)
