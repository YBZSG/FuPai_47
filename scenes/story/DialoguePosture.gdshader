shader_type canvas_item;

uniform vec2 posture = vec2(0.0);
uniform float side_pixels = 1.0;
uniform float sole_fraction = 1.0;

void vertex() {
	// A single affine deformation keeps every point on the painted ground line fixed.
	float distance_above_sole = side_pixels - VERTEX.y / sole_fraction;
	VERTEX += vec2(posture.x, -posture.y) * distance_above_sole;
}
