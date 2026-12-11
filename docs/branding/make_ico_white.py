"""从白底 LOGO 生成全尺寸 ICO：按主体裁切，所有尺寸同一构图"""
import sys

from PIL import Image, ImageChops, ImageEnhance, ImageFilter

src, dst = sys.argv[1], sys.argv[2]

im = Image.open(src).convert('RGB')
white = Image.new('RGB', im.size, (255, 255, 255))
diff = ImageChops.difference(im, white).convert('L')

# 只保留主体（阈值过滤掉极淡的阴影/白噪）
bbox = diff.point(lambda p: 255 if p > 28 else 0).getbbox()
x0, y0, x1, y1 = bbox
side = int(max(x1 - x0, y1 - y0) * 1.06)
cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
left = cx - side // 2
top = cy - side // 2

# 白底画布，超出图像范围的部分补白
canvas = Image.new('RGB', (side, side), (255, 255, 255))
canvas.paste(
    im.crop((max(0, left), max(0, top),
             min(im.width, left + side), min(im.height, top + side))),
    (max(0, -left), max(0, -top)),
)

sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
frames = []
for s in sizes:
    f = canvas.resize((s, s), Image.LANCZOS).convert('RGBA')
    if s <= 48:
        rgb = ImageEnhance.Color(f.convert('RGB')).enhance(1.35)
        rgb = ImageEnhance.Contrast(rgb).enhance(1.18)
        f = rgb.convert('RGBA').filter(
            ImageFilter.UnsharpMask(radius=0.8, percent=160, threshold=0))
    frames.append(f)

frames[-1].save(dst, format='ICO', sizes=[(s, s) for s in sizes])
print('ok', dst, 'frames', len(frames), 'side', side, 'bbox', bbox)
