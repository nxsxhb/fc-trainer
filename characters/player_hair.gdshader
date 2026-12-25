shader_type spatial;
render_mode cull_disabled;
// Short dark hair of a modelled look (see PlayerLook), wet with gel. The
// mesh's tangent is the direction of growth, not of the texture, so highlights
// lie across the strands. Vertex colour: red says how much open sky a point
// sees between its neighbours; green how far the hairs stick together, from
// 0 = loose and clipped, a dull sheen, to 1 = a wet lock, sharp glints; blue
// and alpha hold the scalp's own direction below the point (0.5 = none), as
// its parts along the growth and across it.

#include "res://characters/player_shade.gdshaderinc"

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Red = lean along the growth, green = lean across it.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Red = turn of the single hairs away from the growth (0.5 = none), green = roughness.
uniform sampler2D strand_tex : filter_linear_mipmap_anisotropic, repeat_disable;

uniform float relief : hint_range(0.0, 2.0) = 1.0;
// Brightness of the sharp, uncoloured glint and of the wide, brownish one.
uniform float glint : hint_range(0.0, 2.0) = 1.0;
uniform float gleam : hint_range(0.0, 2.0) = 1.0;
// How much more of the painted colour comes back from the locks than it holds.
uniform float locks_bright : hint_range(0.0, 4.0) = 1.5;

const float CLEAR = 0.007;  // metres back in the sun's shadow map: locks do not shade themselves in stripes
const float LOCKS = 0.859;  // the locks' pictures lie right of here in the textures, the clipped hair's left
const float FAR_SKY = 0.5;  // what the visible parts of the top see of the sky, on average
const float FAR_SHEEN = 0.5;  // and how strongly they shine together
varying vec3 place;
varying vec3 calm;
varying vec3 strand;
varying flat float far_sky;
varying flat float clipped;  // 1 = the clipped hair, 0 = a lock
varying float to_viewer;  // how far the head's own surface faces the viewer
varying float blur;
varying float wet;

vec3 surroundings(vec3 d, float rough) {
	vec3 light = mix(vec3(0.03, 0.05, 0.02), vec3(0.09, 0.10, 0.11), smoothstep(-0.10 - rough, 0.10 + rough, d.y));
	light = mix(light, vec3(0.03, 0.035, 0.05), smoothstep(0.15, 0.45 + rough, d.y));
	float width = 0.05 + 0.6 * rough * rough;
	float lamps = exp(-pow((d.y - 0.55) / width, 2.0)) * 0.05 / width;
	lamps *= 0.3 + 0.7 * smoothstep(-0.3, 0.6, sin(atan(d.x, d.z) * 4.0));
	return light + vec3(5.0, 5.1, 5.3) * lamps;
}

void vertex() {
	vec2 lie = COLOR.ba * 2.0 - 1.0;
	calm = MODELVIEW_NORMAL_MATRIX * (NORMAL * sqrt(max(1.0 - dot(lie, lie), 0.0)) + TANGENT * lie.x + BINORMAL * lie.y);
	clipped = UV.x > LOCKS ? 0.0 : 1.0;
	far_sky = clipped < 0.5 ? FAR_SKY : max(COLOR.r, FAR_SKY);
	place = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (PROJECTION_MATRIX[3][3] > 0.5) {  // drawing the shadow map
		VERTEX = (inverse(MODELVIEW_MATRIX) * vec4(place - vec3(0.0, 0.0, CLEAR), 1.0)).xyz;
	}
}

void fragment() {
	LIGHT_VERTEX = place;
	// From afar one dot covers many locks and would show just one of them, a
	// different one in every frame. Their directions, shade and glints
	// melt together there: the scalp's direction and a soft sheen remain.
	blur = smoothstep(0.0008, 0.006, length(fwidth(place)));
	to_viewer = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 lean = (texture(normal_tex, UV).rg * 2.0 - 1.0) * relief;
	vec4 hair = texture(strand_tex, UV);
	vec3 n = normalize(NORMAL + TANGENT * lean.x + BINORMAL * lean.y);
	n = normalize(mix(n, normalize(calm), blur));
	float turn = (hair.r - 0.5) * 2.0;
	vec3 along = TANGENT + BINORMAL * turn;
	strand = normalize(along - n * dot(along, n));
	// Clamped: on the rim of a tiny triangle these are guessed from outside it,
	// far below 0 or above 1, which made black and white dots.
	float sky = mix(clamp(COLOR.r, 0.0, 1.0), far_sky, blur);
	wet = clamp(COLOR.g, 0.0, 1.0);
	NORMAL = n;
	ALBEDO = texture(color_tex, UV).rgb * mix(locks_bright, HAIR_BRIGHT, clipped);
	ROUGHNESS = mix(hair.g, 0.75, blur);
	SPECULAR = 0.5;
	AO = sky;
	AO_LIGHT_AFFECT = 0.8;
	vec3 facing = normalize(VIEW - strand * dot(VIEW, strand));
	vec3 d = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, normalize(mix(n, facing, 0.4 * (1.0 - blur)))), 0.0)).xyz;
	RADIANCE = vec4(surroundings(d, ROUGHNESS) * sky * sky * mix(0.7, 1.0, wet * (1.0 - blur)), 1.0);
}

float lobe(vec3 t, vec3 h, float sharp) {
	float c = dot(t, h);
	return pow(max(1.0 - c * c, 0.0), sharp * 0.5) * sqrt(sharp) * 0.1;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	vec3 h = normalize(LIGHT + VIEW);
	float lit = smoothstep(-0.25, 0.55, facing);
	float skim = 0.04 + 0.96 * pow(1.0 - max(dot(VIEW, h), 0.0), 5.0);
	float first = lobe(normalize(strand - NORMAL * 0.12), h, mix(24.0, 90.0, wet)) * mix(1.8, 7.0, wet);
	float second = lobe(normalize(strand + NORMAL * 0.16), h, 12.0) * mix(0.03, 0.07, wet);
	float mirror = max(dot(NORMAL, h), 0.0);
	float far = blur * (1.0 - clipped);
	first = mix(first, FAR_SHEEN * pow(mirror, 5.0), far);
	second = mix(second, 0.022 * mirror * mirror, far);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * clamp(facing * 0.75 + 0.25, 0.0, 1.0);
	SPECULAR_LIGHT += LIGHT_COLOR / PI * ATTENUATION * lit * (vec3(1.0, 0.98, 0.95) * first * skim * glint + vec3(1.0, 0.86, 0.74) * second * gleam + velvet_rim(to_viewer) * max(facing, 0.0) * clipped);
}
