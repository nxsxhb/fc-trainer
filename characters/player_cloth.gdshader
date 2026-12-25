shader_type spatial;
render_mode cull_disabled;
// Knitted cloth of a modelled look (see PlayerLook): shirt, shorts and socks.
#include "res://characters/player_layers.gdshaderinc"
#include "res://characters/player_shade.gdshaderinc"

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Green = roughness, blue = metal (the silver lettering).
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;

uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
// Soft glow of cloth fibres at a grazing angle.
uniform float sheen : hint_range(0.0, 1.0) = 0.0;
// Brightness of the inner face of thin cloth, and the sunlight that comes through it.
uniform float inside : hint_range(0.0, 1.0) = 0.5;
uniform float thin : hint_range(0.0, 1.0) = 0.0;
// Strength of folds, seams and knit.
uniform float relief : hint_range(0.0, 2.0) = 1.0;
// Share of the painted colour that comes back. The scene has no tone mapping:
// a white that returns everything burns out in the sun and loses its folds.
uniform float bright : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	LIGHT_VERTEX = place;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 color = texture(color_tex, UV).rgb * bright * (FRONT_FACING ? 1.0 : inside);
	vec2 lean = texture(normal_tex, UV, 0.6).rg * 2.0 - 1.0;  // a little soft, against moire
	float rest = sqrt(max(1.0 - dot(lean, lean), 0.0));
	float up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).y;  // without the relief, or thin seams glitter
	NORMAL = normalize(NORMAL * mix(1.0, rest, relief) + (TANGENT * lean.x + BINORMAL * lean.y) * relief);
	float sky = clamp(COLOR.r, 0.0, 1.0);
	shade = mix(shade_tint * hollow(color, sky), vec3(1.0), orm.b) * from_above((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
	ALBEDO = color * shade;
	METALLIC = orm.b;
	ROUGHNESS = orm.g * roughness;
	SPECULAR = specular * sqrt(open_sky(up, ROUGHNESS, sky));
	AO = sky;
	AO_LIGHT_AFFECT = 0.25;
}

void light() {
	float n = dot(NORMAL, LIGHT);
	float nl = max(n, 0.0);
	float nv = max(dot(NORMAL, VIEW), 0.02);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	// The threads face every way and let some light through, so cloth keeps more
	// light on a slope than a smooth wall, and its folds have no hard edge.
	const float WRAP = 0.16;
	float soft = max((n + WRAP) / (1.0 + WRAP), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (soft + thin * max(-n, 0.0)) / shade;

	vec3 own = ALBEDO / shade;
	vec3 f0 = mix(vec3(0.16 * specular * specular), own, METALLIC);
	vec3 skim = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
	// Fibres that stand up from the knit (the "Charlie" sheen of Estevez and Kulla, 2017).
	float across = sqrt(max(1.0 - nh * nh, 0.0));
	float fuzz = (2.0 + 2.5) * pow(across, 2.5) / (2.0 * PI) / (4.0 * (nl + nv - nl * nv));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl * (gloss(nh, nl, nv, ROUGHNESS) * skim + fuzz * sheen * sqrt(own));
}
