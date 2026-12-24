"""기구 아이콘을 앱용 SVG로 바꾼다.

사용법: python3 Tools/icons.py <@iconify/json 폴더>
기록에는 아이콘의 뜻(barbell 등)만 저장되므로, 아래 표만 바꾸면 다른 그림으로 갈아 끼울 수 있다.
"""
import json
import pathlib
import shutil
import sys

ICONS = {
    "barbell": "uix-solid:barbell-loaded", "dumbbell": "uix-solid:dumbbell", "ez-bar": "uix-solid:axle-bar",
    "plate": "uix-solid:kilo-plate", "bench-press": "uix-solid:bench-press", "bench": "uix-solid:adjustable-bench",
    "rack": "uix-solid:squat-rack", "lat-pulldown": "uix-solid:lat-pulldown", "cable": "uix-solid:cable-machine",
    "crossover": "uix-solid:cable-crossover", "leg-curl": "uix-solid:leg-curl", "leg-extension": "uix-solid:leg-extension",
    "weight-stack": "uix-solid:bumper-plates-stack", "rings": "uix-solid:gymnastic-rings",
    "suspension": "uix-solid:suspension-trainer", "band": "uix-solid:elastic-band", "ab-wheel": "uix-solid:ab-wheel",
    "roller": "uix-solid:foam-roller", "ball": "uix-solid:stability-ball", "mat": "uix-solid:yoga-mat",
    "box": "uix-solid:plyo-box", "rope": "uix-solid:jump-rope", "treadmill": "uix-solid:treadmill",
    "bike": "uix-solid:air-bike", "back-extension": "uix-solid:hyperextension-bench",
}
target = pathlib.Path(__file__).parent.parent / "App/Assets.xcassets/Equipment"
shutil.rmtree(target, ignore_errors=True)
target.mkdir()
info = {"author": "xcode", "version": 1}
(target / "Contents.json").write_text(json.dumps({"info": info}))
sets = {}
for key, source in ICONS.items():
    prefix, name = source.split(":")
    if prefix not in sets:
        sets[prefix] = json.loads((pathlib.Path(sys.argv[1]) / f"json/{prefix}.json").read_text())
    icon = sets[prefix]["icons"][name]
    width, height = (icon.get(side, sets[prefix].get(side, 24)) for side in ("width", "height"))
    folder = target / f"equipment-{key}.imageset"
    folder.mkdir()
    (folder / "icon.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">'
        + icon["body"].replace("currentColor", "#000000") + "</svg>")
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": "icon.svg", "idiom": "universal"}], "info": info,
        "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"}}))
