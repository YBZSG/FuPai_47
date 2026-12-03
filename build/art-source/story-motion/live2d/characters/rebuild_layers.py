import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageCms, ImageDraw
from psd_tools import PSDImage
from psd_tools.constants import Resource
from psd_tools.psd.image_resources import ImageResource
from scipy.ndimage import distance_transform_edt

HERE = Path(__file__).resolve().parent
SIZE = (360, 360)

# Bottom to top in the source PSD. Each polygon owns visible pixels until a
# higher layer covers them. The final number is its hidden edge extension.
TRAVELER_SHAPES = (
    ("01_Legs_and_Boots", None, 4),
    ("02_Robe_Body", [
        (0, 0), (359, 0), (359, 160), (208, 162), (187, 154), (175, 156), (155, 163),
        (122, 165), (0, 165),
    ], 6),
    ("03_Rear_Coat_Tail", [
        (107, 143), (144, 145), (169, 145), (177, 170), (161, 202), (150, 213), (144, 223),
        (139, 245), (114, 269), (104, 270),
    ], 5),
    ("04_Front_Coat_Tail", [
        (160, 144), (196, 144), (214, 160), (220, 269), (209, 266), (201, 250), (194, 257),
        (187, 270), (185, 263), (177, 274), (175, 237), (174, 208), (164, 198),
    ], 5),
    ("05_Waistband", [
        (141, 143), (151, 134), (176, 132), (194, 136), (196, 147), (199, 163), (204, 202),
        (207, 209), (196, 204), (193, 196), (186, 195), (184, 180), (183, 148), (175, 151),
        (165, 154), (152, 158), (133, 172), (133, 163),
    ], 4),
    ("06_Far_Sleeve_and_Hand", [
        (204, 99), (211, 105), (217, 140), (218, 221), (204, 222), (202, 208), (197, 195),
        (196, 175), (194, 158), (194, 147), (191, 140), (197, 129), (202, 118),
    ], 5),
    ("07_Near_Sleeve", [
        (148, 105), (155, 92), (162, 87), (169, 87), (175, 94), (177, 109), (176, 124),
        (174, 136), (176, 145), (172, 158), (175, 170), (175, 187), (162, 190), (160, 174),
        (157, 159), (151, 159), (148, 154), (146, 143), (145, 127), (145, 118),
    ], 5),
    ("08_Near_Hand", [
        (161, 188), (174, 185), (178, 190), (179, 203), (177, 218), (160, 220), (158, 205),
    ], 4),
    ("09_Face_and_Neck", [
        (148, 28), (249, 28), (249, 86), (218, 83), (205, 88), (205, 99), (195, 111),
        (184, 96), (177, 87), (165, 82), (159, 73),
    ], 5),
    ("10_Hair", [
        (175, 55), (221, 52), (222, 56), (216, 58), (210, 59), (208, 64), (205, 63),
        (204, 70), (200, 68), (198, 75), (194, 71), (191, 78), (188, 78), (186, 82),
        (182, 81), (176, 82), (172, 74),
    ], 4),
    ("11_Red_Scarf_Tails", [
        (110, 66), (162, 67), (175, 74), (181, 79), (174, 84), (166, 86), (160, 88),
        (153, 97), (148, 102), (146, 101), (150, 91), (142, 91), (133, 95), (110, 97),
    ], 4),
    ("12_Red_Scarf_Collar", [
        (165, 78), (174, 75), (179, 74), (183, 77), (189, 82), (194, 88), (198, 91),
        (202, 88), (205, 92), (204, 100), (200, 104), (196, 104), (190, 101), (185, 95),
        (178, 90), (171, 86), (164, 85),
    ], 4),
    ("13_Bamboo_Hat", [
        (151, 26), (246, 26), (246, 51), (241, 52), (228, 58), (220, 60), (209, 62),
        (196, 64), (187, 66), (179, 69), (162, 72), (152, 72),
    ], 5),
)

PORTER_SHAPES = (
    ("01_Trousers_and_Shoes", None, 4),
    ("02_Blue_Tunic", [
        (0, 0), (359, 0), (359, 207), (225, 207), (216, 211), (211, 209), (204, 216),
        (198, 216), (192, 216), (183, 215), (178, 218), (167, 216), (158, 214), (150, 210),
        (142, 211), (140, 207), (0, 207),
    ], 6),
    ("03_Waist_Tie", [
        (151, 156), (168, 156), (188, 155), (204, 154), (214, 155), (223, 166), (225, 184),
        (220, 180), (221, 243), (216, 242), (211, 244), (207, 241), (207, 218), (200, 214),
        (201, 182), (198, 177), (193, 182), (190, 178), (194, 165), (174, 167), (155, 165),
    ], 5),
    ("04_Pole", [
        (76, 83), (129, 82), (155, 80), (216, 77), (267, 77), (267, 91), (216, 92),
        (196, 88), (177, 90), (157, 92), (133, 97), (105, 99), (78, 104),
    ], 5),
    ("05_Rope_and_Grain", [
        (61, 107), (99, 104), (100, 83), (104, 80), (111, 82), (116, 82), (121, 87),
        (122, 94), (116, 100), (112, 117), (130, 127), (126, 137), (137, 155), (140, 173),
        (142, 199), (130, 210), (102, 213), (60, 200),
    ], 5),
    ("06_Far_Sleeve", [
        (205, 86), (214, 91), (221, 104), (227, 110), (235, 108), (246, 112), (247, 137),
        (238, 145), (223, 145), (217, 139), (213, 128),
    ], 5),
    ("07_Far_Hand_Pole_Grip", [
        (226, 75), (249, 71), (249, 92), (244, 102), (243, 125), (239, 131), (233, 130),
        (229, 122), (228, 112), (231, 103), (233, 98), (224, 92),
    ], 4),
    ("08_Near_Sleeve", [
        (152, 86), (158, 83), (165, 89), (169, 100), (173, 118), (173, 130), (168, 145),
        (167, 157), (171, 163), (166, 175), (161, 177), (148, 174), (138, 180), (133, 169),
        (134, 149), (136, 119), (141, 104),
    ], 5),
    ("09_Near_Hand", [
        (143, 174), (150, 170), (160, 170), (164, 172), (165, 190), (167, 200), (176, 211),
        (175, 234), (154, 234), (151, 216), (153, 208), (149, 193),
    ], 4),
    ("10_Neck_Towel", [
        (151, 85), (160, 78), (167, 75), (173, 77), (179, 84), (184, 95), (188, 111),
        (193, 130), (193, 135), (188, 135), (184, 139), (178, 138), (173, 142), (170, 127),
        (169, 115), (166, 103), (161, 94), (154, 90), (148, 93),
    ], 4),
    ("11_Face_and_Neck", [
        (145, 12), (209, 12), (214, 68), (210, 77), (196, 76), (193, 85), (196, 100),
        (185, 90), (176, 82), (168, 75), (168, 67), (164, 62), (154, 58),
    ], 5),
    ("12_Hair_and_Bun", [
        (143, 15), (201, 20), (203, 36), (191, 41), (178, 47), (171, 54), (167, 61),
        (160, 58), (151, 52), (143, 37),
    ], 4),
    ("13_Headband_and_Ties", [
        (119, 46), (143, 43), (157, 42), (166, 42), (172, 39), (185, 33), (194, 31),
        (201, 35), (205, 41), (196, 41), (185, 46), (175, 51), (169, 55), (164, 56),
        (162, 53), (157, 53), (150, 65), (136, 76), (130, 70), (137, 67), (146, 56),
        (139, 58), (119, 65),
    ], 4),
)

MODELS = (
    ("FuPai_Traveler", "traveler_ask", TRAVELER_SHAPES),
    ("FuPai_Porter", "porter_thanks", PORTER_SHAPES),
)


def split_cell(cell, shapes):
    source = np.asarray(cell)
    alpha = source[:, :, 3]
    owner = np.zeros(alpha.shape, dtype=np.uint8)
    for index, (_, polygon, _) in enumerate(shapes):
        if polygon:
            mask = Image.new("1", SIZE)
            ImageDraw.Draw(mask).polygon(polygon, fill=1)
            owner[np.asarray(mask)] = index

    layers = []
    for index, (name, _, overlap) in enumerate(shapes):
        visible = (owner == index) & (alpha > 0)
        if not visible.any():
            raise ValueError(f"{name}: empty source layer")
        distance, nearest = distance_transform_edt(~visible, return_indices=True)
        hidden = (owner > index) & (alpha == 255) & (distance <= overlap)
        pixels = np.zeros_like(source)
        pixels[visible] = source[visible]
        pixels[hidden, :3] = source[nearest[0, hidden], nearest[1, hidden], :3]
        pixels[hidden, 3] = 255
        image = Image.fromarray(pixels)
        bounds = image.getbbox()
        layers.append((name, bounds, image.crop(bounds), int(visible.sum()), int(hidden.sum())))
    return layers


def write_psd(path, layers):
    if path.exists():
        raise FileExistsError(f"Use a new output directory for the rebuilt PSD: {path}")
    document = PSDImage.new("RGBA", SIZE, color=(0, 0, 0, 0), depth=8)
    profile = ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()
    document.image_resources[Resource.ICC_PROFILE] = ImageResource(key=Resource.ICC_PROFILE, data=profile)
    for name, (left, top, _, _), pixels, _, _ in layers:
        document.create_pixel_layer(pixels, name=name, top=top, left=left)
    document.save(path)


def verify_pixels(name, expected, actual):
    want = np.asarray(expected)
    got = np.asarray(actual)
    alpha_difference = np.count_nonzero(want[:, :, 3] != got[:, :, 3])
    color_difference = np.count_nonzero(np.any(want != got, axis=2) & (want[:, :, 3] > 0))
    if alpha_difference or color_difference:
        raise ValueError(f"{name}: {alpha_difference} alpha and {color_difference} visible RGBA pixel differences")


def verify_psd(path, cell, layers):
    document = PSDImage.open(path)
    if document.size != SIZE or len(document) != len(layers):
        raise ValueError(f"{path.name}: canvas or layer count differs")
    composite = Image.new("RGBA", SIZE)
    for entry, (name, bounds, expected, visible, hidden) in zip(document, layers):
        if entry.name != name or entry.bbox != bounds:
            raise ValueError(f"{path.name}: expected {name} at {bounds}, got {entry.name} at {entry.bbox}")
        actual = entry.topil(apply_icc=False).convert("RGBA")
        verify_pixels(name, expected, actual)
        composite.alpha_composite(actual, (entry.left, entry.top))
        print(f"  {name:<24} {visible:5} visible + {hidden:3} hidden")
    verify_pixels(path.name, cell, composite)
    print(f"{path.name}: {len(layers)} layers and composite match the 360 x 360 source cell")


def main():
    parser = argparse.ArgumentParser(description="Verify shipped character layers or rebuild both PSDs from the game atlases.")
    parser.add_argument("--atlas-dir", type=Path, default=HERE.parents[4] / "assets/art/story/portrait_motion")
    parser.add_argument("--output", type=Path, help="Write and verify new PSDs in this directory. Omit to verify the shipped PSDs.")
    args = parser.parse_args()
    if args.output:
        args.output.mkdir(parents=True, exist_ok=True)
    for name, atlas, shapes in MODELS:
        with Image.open(args.atlas_dir / f"{atlas}.png") as sheet:
            cell = sheet.crop((0, 0, *SIZE)).convert("RGBA")
        layers = split_cell(cell, shapes)
        path = (args.output or HERE) / f"{name}.psd"
        if args.output:
            write_psd(path, layers)
        verify_psd(path, cell, layers)


if __name__ == "__main__":
    main()
