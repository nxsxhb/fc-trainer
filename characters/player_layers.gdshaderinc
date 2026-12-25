// What the surfaces of a modelled look have in common (see PlayerLook). The
// mesh's vertex colour holds how much open sky each point sees when standing
// (red), so the player stays dark under the arms and inside the sleeves, and
// how far a point lies under another layer (green).
//
// Keeps the layers in order when limbs swing: the shirt's body is drawn a
// little behind its real place, so an arm brushing it stays in front, and the
// shorts under its hem further still. Points move straight away from the
// viewer, which changes nothing else on screen. Needs a mesh imported without
// "shadow meshes", as those have no vertex colour.

const float FULL = 0.08;  // metres at green = 1
const float ROOM = 0.025;  // the shirt's own share
const float CLEAR = 0.004;  // everything's step back in the sun's shadow map, against specks
varying vec3 place;

void vertex() {
	place = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bool sun = PROJECTION_MATRIX[3][3] > 0.5;  // drawing the shadow map
	if (sun || COLOR.g > 0.0) {
		vec3 back = sun ? vec3(0.0, 0.0, -max(COLOR.g * FULL - ROOM, CLEAR)) : normalize(place) * COLOR.g * FULL;
		VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(place + back, 1.0)).xyz;
	}
}
