"""Pack the painted gestures onto the same ground line as each character's resting pose."""

from pathlib import Path

from PIL import Image
from hermit_profile import PATCH, raised_fan_patch


SOURCE = Path(__file__).resolve().parent
DESTINATION = SOURCE.parents[2] / "assets" / "art" / "story"
CELL = 512

# Source bounds include outstretched props that cross the source sheet's cell edges.
# The last three numbers are drawn height, horizontal centre and sole baseline.
SHEETS = {
    "traveler_gestures": [
        ((147, 5, 361, 511), 445, 255, 482),   # examining the grain stamp
        ((650, 11, 882, 511), 445, 278, 482),  # accepting the bamboo token
        ((1110, 12, 1458, 511), 443, 274, 482),  # holding the bridge
        ((110, 516, 449, 1022), 447, 282, 482),  # stepping out
        ((634, 516, 914, 1023), 444, 288, 482),  # showing the waterway
        ((1140, 516, 1449, 1023), 428, 290, 482),  # asking a witness
    ],
    "village_gestures": [
        ((91, 30, 464, 493), 441, 286, 493),  # boy pointing out the boat
        ((576, 12, 927, 505), 470, 259, 499),  # grandfather marking a rest
        ((987, 8, 1499, 497), 467, 253, 503),  # warning with the fan
        ((6, 513, 468, 1007), 475, 261, 501),  # pointing out the road
        ((504, 506, 952, 1004), 484, 235, 507),  # delivering the dispatch
        ((1057, 544, 1524, 1000), 437, 235, 507),  # offering a lantern
    ],
    "road_gestures": [
        ((38, 7, 490, 508), 482, 255, 501),  # barring the bridge
        ((550, 5, 957, 507), 484, 252, 503),  # beckoning a challenger
        ((1131, 23, 1458, 503), 474, 268, 506),  # whispering directions
        ((78, 537, 477, 1010), 431, 252, 508),  # taking down the rope
        ((511, 511, 944, 1016), 480, 237, 507),  # offering the cake
        ((1083, 511, 1479, 1020), 495, 248, 506),  # calling the neighbours
    ],
}


def pack():
    for name, poses in SHEETS.items():
        with Image.open(SOURCE / "portrait-sources" / f"{name}.png") as source:
            source = source.convert("RGBA")
        # The cutouts contain a little near-transparent encoder noise in the gutters.
        source.putalpha(source.getchannel("A").point(
            lambda a: round(max(0, min(1, (a - 6) / 247)) * 255)
        ))
        sheet = Image.new("RGBA", (3 * CELL, 2 * CELL))
        for index, (bounds, height, centre, baseline) in enumerate(poses):
            cutout = source.crop(bounds)
            cutout = cutout.crop(cutout.getchannel("A").getbbox())
            width = round(cutout.width * height / cutout.height)
            cutout = cutout.resize((width, height), Image.Resampling.LANCZOS)
            x = centre - width // 2
            y = baseline - height
            assert 1 <= x and x + width < CELL and 1 <= y and baseline < CELL
            sheet.paste(cutout, (index % 3 * CELL + x, index // 3 * CELL + y))
        if name == "village_gestures":
            sheet.paste(raised_fan_patch(), (2*CELL+PATCH[0], 0))
        sheet.save(DESTINATION / f"{name}.png")


if __name__ == "__main__":
    pack()
