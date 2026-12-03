"""Rigid common plan between the grain compound and its terrain pack."""
from dataclasses import dataclass
import bridge_path

@dataclass(frozen=True)
class GrainYard:
    seconds: int
    main_width: float
    wing_spacing: float
    porch_width: float

    @property
    def lift(self): return .165
    @property
    def anchor(self): return bridge_path.distance(self.seconds)
    @property
    def centre_y(self): return 10.85
    @property
    def apron_width(self): return 2*self.wing_spacing+7.2
    @property
    def shed_offset(self): return -self.apron_width/2-3.75

YARDS=(GrainYard(37,11.,10.5,8.5), GrainYard(84,15.,12.0,11.2))

def rigid_anchor(key):
    for i,yard in enumerate(YARDS):
        if key.endswith('_'+str(i)) and key.startswith(('Grain','CourtyardPine_')):
            return yard.anchor
    return None
