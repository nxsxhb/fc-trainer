shader_type spatial;
render_mode cull_disabled;
// Skin of a modelled look (see PlayerLook), for the face and the limbs.
#include "res://characters/player_layers.gdshaderinc"
#include "res://characters/player_shade.gdshaderinc"

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Green = roughness, blue = painted hair, which is no skin: the brows, and,
// with a roughness near 1, the short hairs along the edge of the clipped hair.
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
// A patch of fine lines and pores that repeats: red and green = slope, blue =
// uneven tone.
uniform sampler2D grain_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.45;
uniform bool has_hair = false;
// Evens out the painted colour, which was mixed under a film of mirrored sky.
uniform vec3 tone = vec3(1.0);
// How deep the fine lines are, and how uneven the tone of larger areas is.
uniform float grain : hint_range(0.0, 2.0) = 0.0;
uniform float mottle : hint_range(0.0, 1.0) = 0.0;
// Share of a second, sharper shine: skin oil and sweat.
uniform float sweat : hint_range(0.0, 1.0) = 0.25;

// How far red, green and blue light bend round the edge of the shade. Skin
// lets red light through for a millimetre or two, the others hardly.
const vec3 BEND = vec3(0.08, 0.025, 0.015);
const float PATCH = 0.026;  // metres across the patch of fine lines
const float EDGE_BRIGHT = 0.8;  // brings the painted edge hairs to the tone of the clipped hair
varying vec3 form;  // the surface without its finest lines
varying float skin;
varying float edge_hair;
varying float open;  // 0 in a crease, where no lamp or sun is mirrored

// The patch in one size all over the body, however much the painted texture is
// stretched there: a blend of the two nearest halvings, so nothing jumps.
vec3 patch_at(vec2 uv, float size) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	float metres = sqrt(length(cross(dFdx(place), dFdy(place))) / max(abs(dx.x * dy.y - dx.y * dy.x), 1e-14));
	float level = log2(max(metres / size, 1.0));
	float k = exp2(floor(level));
	return mix(textureGrad(grain_tex, uv * k, dx * k, dy * k).rgb, textureGrad(grain_tex, uv * k * 2.0, dx * k * 2.0, dy * k * 2.0).rgb, fract(level));
}

void fragment() {
	LIGHT_VERTEX = place;
	vec3 color = texture(color_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	skin = has_hair ? 1.0 - orm.b : 1.0;
	edge_hair = (1.0 - skin) * smoothstep(0.85, 0.93, orm.g);
	vec2 lean = texture(normal_tex, UV, 0.6).rg * 2.0 - 1.0;
	form = normalize(NORMAL * sqrt(max(1.0 - dot(lean, lean), 0.0)) + TANGENT * lean.x + BINORMAL * lean.y);
	vec2 line = (patch_at(UV, PATCH).rg * 2.0 - 1.0) * grain * skin;
	NORMAL = normalize(form + TANGENT * line.x + BINORMAL * line.y);
	float uneven = (patch_at(UV, PATCH * 7.0).b - 0.5) * mottle;
	color *= mix(vec3(1.0 + (EDGE_BRIGHT - 1.0) * edge_hair), tone * (1.0 + uneven * vec3(0.7, 1.0, 1.1)), skin);

	float sky = clamp(COLOR.r, 0.0, 1.0);
	open = smoothstep(0.15, 0.75, sky);
	shade = mix(vec3(1.0), shade_tint * hollow(color, sky), skin) * from_above((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	ALBEDO = color * shade;
	METALLIC = 1.0 - skin - edge_hair;
	ROUGHNESS = orm.g * roughness;
	float up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y;
	SPECULAR = specular * sqrt(open_sky(up, ROUGHNESS, sky)) * (1.0 - edge_hair);
	AO = sky;
	AO_LIGHT_AFFECT = 0.25;
}

void light() {
	float n = dot(NORMAL, LIGHT);
	float smooth_n = dot(form, LIGHT);
	// Red light spreads under the skin: it knows little of the fine lines, and
	// it seeps a little past the rim of a shadow.
	vec3 lit = mix(vec3(n), vec3(smooth_n), vec3(0.85, 0.5, 0.35));
	lit = clamp((lit + BEND) / (1.0 + BEND), 0.0, 1.0);
	vec3 sun = mix(vec3(ATTENUATION), vec3(sqrt(ATTENUATION)), vec3(0.5, 0.12, 0.0) * skin);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit * sun / shade;

	vec3 h = normalize(LIGHT + VIEW);
	float nl = max(n, 0.0);
	float nv = max(dot(NORMAL, VIEW), 0.02);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float f0 = 0.16 * specular * specular;
	float skim = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
	float shine = mix(gloss(nh, nl, nv, ROUGHNESS), gloss(nh, nl, nv, ROUGHNESS * 0.55), sweat);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl * shine * skim * skin * open;
	SPECULAR_LIGHT += LIGHT_COLOR / PI * ATTENUATION * velvet_rim(dot(form, VIEW)) * nl * edge_hair;
}
