shader_type spatial;
render_mode cull_disabled;
// Surface of a modelled look: cloth, boots and skin (see PlayerLook). The
// mesh's vertex colour holds how much open sky each point sees when standing
// (red), so the kit stays dark under the arms and inside the sleeves, and how
// far a point lies under another layer (green).

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Green = roughness, blue = metal (the silver lettering). White if unused.
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;

uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
// Soft glow of cloth fibres at a grazing angle.
uniform float sheen : hint_range(0.0, 1.0) = 0.0;
// Brightness of the inner face of thin cloth.
uniform float inside : hint_range(0.0, 1.0) = 0.5;
uniform bool has_metal = true;
// Strength of folds, seams and knit.
uniform float relief : hint_range(0.0, 2.0) = 1.0;
// How much a glossy part mirrors of a floodlit ground: grass below, stands,
// a ring of lamps, dark sky. The scene has no sky of its own to reflect.
uniform float mirror : hint_range(0.0, 1.0) = 0.0;

vec3 surroundings(vec3 d, float rough) {
	vec3 light = mix(vec3(0.03, 0.05, 0.02), vec3(0.09, 0.10, 0.11), smoothstep(-0.10 - rough, 0.10 + rough, d.y));
	light = mix(light, vec3(0.03, 0.035, 0.05), smoothstep(0.15, 0.45 + rough, d.y));
	float width = 0.05 + 0.6 * rough * rough;
	float lamps = exp(-pow((d.y - 0.55) / width, 2.0)) * 0.05 / width;
	lamps *= 0.3 + 0.7 * smoothstep(-0.3, 0.6, sin(atan(d.x, d.z) * 4.0));
	return light + vec3(5.0, 5.1, 5.3) * lamps;
}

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

void fragment() {
	LIGHT_VERTEX = place;
	vec3 orm = texture(orm_tex, UV).rgb;
	ALBEDO = texture(color_tex, UV).rgb * (FRONT_FACING ? 1.0 : inside);
	NORMAL_MAP = texture(normal_tex, UV, 0.6).rgb;  // a little soft, against moire
	NORMAL_MAP_DEPTH = relief;
	ROUGHNESS = orm.g * roughness;
	METALLIC = has_metal ? orm.b : 0.0;
	SPECULAR = specular;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.25;
	RIM = sheen;
	RIM_TINT = 0.6;
	if (mirror > 0.0) {
		vec2 bump = (texture(normal_tex, UV).rg * 2.0 - 1.0) * relief;
		vec3 n = normalize(NORMAL + TANGENT * bump.x + BINORMAL * bump.y);
		vec3 d = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
		RADIANCE = vec4(surroundings(d, ROUGHNESS) * COLOR.r, mirror);
	}
}
