// How skin and cloth of a modelled look answer the pitch's light. Its sky is
// one flat colour, which the engine mirrors from every side, even from below,
// and its ambient light is far bluer than its sun. Taken as they are, they
// turn shaded skin grey and shaded red cloth purple.

// Colour of the light in the shade, against the scene's ambient light: there,
// most light has bounced off sunlit skin, cloth and grass before.
uniform vec3 shade_tint = vec3(1.12, 1.0, 0.82);
// What the ambient light's share of the colour was multiplied with; light()
// divides by it, as the sun's own colour stays as it is.
varying vec3 shade;

// The scene's ambient light is the same from every side. Outdoors more of it
// comes from above, which is what shows folds and muscles in the shade.
const float FROM_ABOVE = 0.26;

float from_above(float up) {
	return 1.0 + FROM_ABOVE * up;
}

// Share of the mirrored sky that is really there: open sky above, stands at
// eye level, dark grass below, and nothing where the body is in the way. The
// rougher the surface, the wider the part of the sky that it mirrors at once.
float open_sky(float up, float rough, float sky) {
	return smoothstep(0.12 - rough, 0.12 + rough, up) * sky;
}

// Light that reaches a hollow has met its walls before and has their colour
// (Jimenez et al. 2016, "Practical Realtime Strategies for Accurate Indirect Occlusion").
vec3 hollow(vec3 color, float sky) {
	vec3 a = 2.0404 * color - 0.3324;
	vec3 b = -4.7951 * color + 0.6417;
	vec3 c = 2.7552 * color + 0.6903;
	return max(vec3(1.0), (sky * a + b) * sky + c);
}

// Clipped hair: how much more of the painted colour comes back than it holds,
// as the scalp shines through, and its pale rim towards the light. Its hairs
// stand up from the head and show their sides there, as velvet does.
const float HAIR_BRIGHT = 1.4;

vec3 velvet_rim(float to_viewer) {
	float rim = 1.0 - clamp(to_viewer, 0.0, 1.0);
	return vec3(1.0, 0.92, 0.82) * 0.06 * rim * rim;
}

// Shine of a rough surface: GGX with the visibility term of Hammon (2017).
float gloss(float nh, float nl, float nv, float rough) {
	float a = rough * rough;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	return a * a / (PI * d * d) * 0.5 / mix(2.0 * nl * nv, nl + nv, a);
}
