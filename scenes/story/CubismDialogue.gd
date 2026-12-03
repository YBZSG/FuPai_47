extends RefCounted

const WEIGHT := preload("res://data/story/acting_weight.json")
const POSTURE := preload("res://data/story/acting_posture.json")

# Each drawing is timed against the non-looping Cubism gesture or weight-transfer curve.
static func arrival(step: int, walking: bool) -> float:
	if step == 0 or step == StoryArt.STEPS_PER_KEY:
		return float(step) / StoryArt.STEPS_PER_KEY
	var phase := float(step) / StoryArt.STEPS_PER_KEY
	var samples: Array = WEIGHT.data["curves"]["ParamFootTransfer" if walking else "ParamGesture"]
	var upper := samples.bsearch(phase)
	var blend := inverse_lerp(samples[upper - 1], samples[upper], phase)
	return (upper - 1 + blend) / float(WEIGHT.data["fps"])

# Only the breathing phrase repeats. Walking and the actor's place on the stage belong to the scene.
static func posture(seconds: float, speaking: bool) -> Vector2:
	var curves: Dictionary = POSTURE.data["curves"]
	var lean: Array = curves["ParamBodyAngleX" if speaking else "ParamListenBodyAngleX"]
	var breath: Array = curves["ParamBreath" if speaking else "ParamListenBreath"]
	var position := fposmod(seconds * float(POSTURE.data["fps"]), lean.size() - 1)
	var index := floori(position)
	var blend := position - index
	var angle := lerpf(lean[index], lean[index + 1], blend)
	var inhale := lerpf(breath[index], breath[index + 1], blend)
	return Vector2(deg_to_rad(angle) * .58, (inhale - .35) * (.008 if speaking else .005))
