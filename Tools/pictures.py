"""Open Exercise Illustrations(CC0)의 운동 그림을 앱에서 쓸 작은 정사각형으로 바꾼다.

git clone --depth 1 https://github.com/hitmanrepo/open-exercise-illustrations pictures
python3 Tools/pictures.py pictures
Catalog.swift에 적힌 그림만 가져온다.
"""
import json, pathlib, re, shutil, sys
from PIL import Image, ImageChops, ImageFilter

SIZE = 256
BACKGROUND = (22, 25, 30)
root = pathlib.Path(__file__).parent.parent
out = root / "App/Assets.xcassets/Exercises"
source = pathlib.Path(sys.argv[1]) / "images"
catalog = (root / "Core/Sources/WorkoutCore/Catalog.swift").read_text()
info = {"author": "xcode", "version": 1}


def outline(image):
    """사람과 기구가 있는 범위. 바닥 조명은 서서히 변하므로 주변보다 뚜렷이 다른 곳만 센다."""
    small = image.convert("L").resize((image.width // 8, image.height // 8), Image.BOX)
    contrast = ImageChops.subtract(small.filter(ImageFilter.MaxFilter(3)), small.filter(ImageFilter.MinFilter(3)))
    left, top, right, bottom = contrast.point(lambda v: 255 if v > 22 else 0).getbbox()
    return left * 8, top * 8, right * 8, bottom * 8


shutil.rmtree(out, ignore_errors=True)
out.mkdir(parents=True)
(out / "Contents.json").write_text(json.dumps({"info": info}))
for name in sorted(set(re.findall(r'\("[^"]+", "([a-z0-9-]+)"\)', catalog))):
    folder = source / name
    files = {"end": folder / "hold.webp"} if (folder / "hold.webp").exists() else {
        "start": folder / "start.webp", "end": folder / "end.webp"}
    images = {phase: Image.open(path).convert("RGB") for phase, path in files.items()}
    # 두 자세를 같은 범위로 잘라야 움직임이 보인다.
    boxes = [outline(image) for image in images.values()]
    left, top = min(b[0] for b in boxes), min(b[1] for b in boxes)
    right, bottom = max(b[2] for b in boxes), max(b[3] for b in boxes)
    side = int(max(right - left, bottom - top) * 1.06)
    x, y = (left + right - side) // 2, (top + bottom - side) // 2
    for phase, image in images.items():
        # 어두운 기구가 작은 크기에서도 보이게 밝힌다.
        image = image.point([round(255 * (v / 255) ** 0.65) for v in range(256)] * 3)
        # 원본이 정사각형보다 좁으면 가장자리를 흐리게 이어 경계선을 없앤다.
        fade = side // 12
        mask = Image.new("L", image.size, 0)
        mask.paste(255, (fade, fade, image.width - fade, image.height - fade))
        mask = mask.filter(ImageFilter.BoxBlur(fade))
        inside = Image.new("L", image.size, 0)
        inside.paste(255, (max(left - 8, 0), max(top - 8, 0), right + 8, bottom + 8))
        mask = ImageChops.lighter(mask, inside.filter(ImageFilter.BoxBlur(4)))
        square = Image.new("RGB", (side, side), BACKGROUND)
        square.paste(image, (-x, -y), mask)
        square = square.resize((SIZE, SIZE), Image.LANCZOS)
        asset = out / f"exercise-{name}-{phase}.imageset"
        asset.mkdir()
        square.save(asset / "picture.jpg", quality=82)
        (asset / "Contents.json").write_text(json.dumps(
            {"images": [{"filename": "picture.jpg", "idiom": "universal"}], "info": info}))
