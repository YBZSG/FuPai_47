"""Sample painted costume folds from the development sheet for vertex baking."""
from pathlib import Path
import numpy as np
from PIL import Image

out=Path(__file__).resolve().parent
im=Image.open(out/'costume-study.png').convert('L')
# Corners run down the garment, clockwise in image space. Every patch lies
# inside its textile region, excluding paper background, hair and jewelry.
patches={
 'hero_sleeve':((473,204),(503,203),(539,336),(485,346)),
 'master_sleeve':((986,238),(1014,247),(982,428),(929,427)),
 'hero_torso':((370,220),(454,197),(452,304),(346,313)),
 'master_torso':((1004,169),(1038,149),(1061,217),(1020,255)),
 'hero_skirt':((325,443),(353,436),(456,632),(337,612)),
 'master_skirt':((1154,415),(1180,413),(1230,893),(1122,890)),
 'hero_pants':((277,682),(304,676),(299,787),(248,799)),
 'hero_belt':((345,320),(433,313),(444,345),(336,359)),
 'hero_scarf':((359,161),(450,145),(440,172),(370,195)),
 'hero_hat':((358,45),(401,43),(406,82),(300,102)),
 'master_collar':((1060,135),(1070,130),(1098,162),(1093,168)),
}
for key,(ul,ur,lr,ll) in patches.items():
    pic=im.transform((224,280),Image.Transform.QUAD,ul+ll+lr+ur,resample=Image.Resampling.BILINEAR)
    a=np.asarray(pic)/255.
    med=np.median(a); factor=np.clip((a/max(.09,med))**.63,.43,1.25)
    np.save(out/(key+'.npy'),factor.astype('f4'))
