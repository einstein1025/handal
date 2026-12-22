"""앱 아이콘 만들기: docs/app-icon-source.webp (투명 바탕 원본 그림) 하나로 필요한 그림을 모두 만든다.

    python docs/make_app_icon.py      (Pillow 가 필요해요: pip install pillow)

- AppIcon.png         밝은 화면: 파란 지갑과 이어지는 하늘색 바탕
- AppIcon-Dark.png    어두운 화면: 밝은 화면과 같은 그림. 바탕을 비워 두면 아이폰이 검은 회색을 깔아서
                      파란 지갑과 어울리지 않는다 (사용자 의견 2026-12-23)
- AppIcon-Tinted.png  한 가지 색으로 물들인 화면: 흑백, 바탕은 투명
- BrandMark.png       앱 안에서 쓰는 그림 (ShellBrandMark)
"""
import io
from pathlib import Path

from PIL import Image, ImageCms, ImageDraw, ImageFilter

DOCS = Path(__file__).resolve().parent
ASSETS = DOCS.parent / "App" / "Assets.xcassets"
SIZE = 1024
FILL = 0.80  # 아이콘 한 변에서 그림이 차지하는 비율


def load_art():
    source = Image.open(DOCS / "app-icon-source.webp")
    profile = source.info.get("icc_profile")
    image = source.convert("RGBA")
    alpha = image.getchannel("A")
    if profile:
        rgb = ImageCms.profileToProfile(
            image.convert("RGB"), ImageCms.ImageCmsProfile(io.BytesIO(profile)), ImageCms.createProfile("sRGB"))
        image = rgb.convert("RGBA")
    # 그림 바깥에 남은 아주 옅은 얼룩은 지운다
    box = alpha.point(lambda v: 255 if v > 60 else 0).getbbox()
    clean = alpha.point(lambda v: 0 if v < 16 else v)
    image.putalpha(clean)
    return image.crop(box)


def placed(art, size, fill):
    scale = size * fill / max(art.size)
    small = art.resize((round(art.width * scale), round(art.height * scale)), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(small, ((size - small.width) // 2, (size - small.height) // 2))
    return canvas


def light(layer):
    # 색을 바꾸면 App/Features/Shell/ShellBrandMark.swift 의 타일 색도 같이 바꾼다
    top, bottom = (226, 241, 255), (160, 206, 255)
    column = Image.new("RGB", (1, SIZE))
    for y in range(SIZE):
        t = y / (SIZE - 1)
        column.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    base = column.resize((SIZE, SIZE)).convert("RGBA")
    # 지갑 뒤를 은은하게 밝혀서 테두리가 또렷하게 보이게 한다
    spot = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(spot).ellipse((112, 92, 912, 892), fill=150)
    glow = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    glow.putalpha(spot.filter(ImageFilter.GaussianBlur(150)))
    base.alpha_composite(glow)
    shadow = Image.new("RGBA", (SIZE, SIZE), (8, 60, 170, 0))
    blurred = layer.getchannel("A").filter(ImageFilter.GaussianBlur(24)).point(lambda v: round(v * 0.34))
    moved = Image.new("L", (SIZE, SIZE), 0)
    moved.paste(blurred, (0, 22))
    shadow.putalpha(moved)
    base.alpha_composite(shadow)
    base.alpha_composite(layer)
    return base.convert("RGB")


def tinted(layer):
    # 파란색은 그냥 흑백으로 바꾸면 너무 어두워서, 밝기를 끌어올린다
    gray = layer.convert("RGB").convert("L", (0.30, 0.45, 0.25, 0))
    gray = gray.point(lambda v: round(255 * (v / 255) ** 0.72))
    return Image.merge("RGBA", (gray, gray, gray, layer.getchannel("A")))


def main():
    art = load_art()
    layer = placed(art, SIZE, FILL)
    icons = ASSETS / "AppIcon.appiconset"
    light_icon = light(layer)
    light_icon.save(icons / "AppIcon.png", optimize=True)
    light_icon.save(DOCS / "app-icon.png", optimize=True)
    light_icon.save(icons / "AppIcon-Dark.png", optimize=True)
    tinted(layer).save(icons / "AppIcon-Tinted.png", optimize=True)
    brand = ASSETS / "BrandMark.imageset"
    brand.mkdir(exist_ok=True)
    placed(art, 360, 1.0).save(brand / "BrandMark.png", optimize=True)


if __name__ == "__main__":
    main()
