"""Rebuild Reki launcher assets from the calendar glyph. Requires Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[1]
res = root / 'android/app/src/main/res'
ios = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
ink = '#171719'


def icon(size, adaptive=False):
    scale = 4
    image = Image.new('RGBA' if adaptive else 'RGB', (1024*scale,)*2,
                      (0,0,0,0) if adaptive else 'white')
    draw = ImageDraw.Draw(image)
    def coord(n):
        return round((512 + (n-512)*(.75 if adaptive else 1))*scale)
    def rect(x,y,w,h,r,color):
        draw.rounded_rectangle(tuple(map(coord,(x,y,x+w,y+h))),
                               coord(r)-coord(0),fill=color)
    rect(176,215,672,632,163,ink)
    rect(244,283,536,496,95,(0,0,0,0) if adaptive else 'white')
    for x in (331,623):
        rect(x,151,70,186,35,ink)
    rect(326,430,372,60,30,ink)
    rect(326,592,172,60,30,ink)
    rect(566,553,138,138,69,'#ff3b30')
    return image.resize((size,size),Image.Resampling.LANCZOS)


for path in ios.glob('*.png'):
    icon(Image.open(path).width).save(path)
for path in res.glob('mipmap-*/ic_launcher.png'):
    pixels = Image.open(path).width
    icon(pixels).save(path)
    icon(pixels*9//4, True).save(path.with_name('reki_foreground.png'))
