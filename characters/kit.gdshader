shader_type spatial;
render_mode cull_disabled;
// The Quaternius body with a football kit painted on. Footballer bakes where
// the kit goes into the body mesh's vertex colours: r = shirt, g = shorts,
// b = socks, a = boots. Each channel crosses 0.5 exactly on the seam.
// Bare skin keeps the body's own textures.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_tex : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;

// Per player, set with set_instance_shader_parameter().
instance uniform vec4 shirt_color : source_color = vec4(0.15, 0.35, 0.9, 1.0);
instance uniform vec4 shorts_color : source_color = vec4(0.95, 0.95, 0.95, 1.0);
instance uniform vec4 socks_color : source_color = vec4(0.15, 0.35, 0.9, 1.0);
instance uniform vec4 boots_color : source_color = vec4(0.06, 0.06, 0.07, 1.0);

varying vec4 kit;

void vertex() {
	kit = COLOR;
}

// Sharp, anti-aliased edge along the 0.5 line.
float seam(float m) {
	float w = max(fwidth(m), 0.0001);
	return smoothstep(0.5 - w, 0.5 + w, m);
}

void fragment() {
	vec4 m = vec4(seam(kit.r), seam(kit.g), seam(kit.b), seam(kit.a));
	vec3 col = texture(albedo_tex, UV).rgb;
	col = mix(col, shirt_color.rgb, m.r);
	col = mix(col, shorts_color.rgb, m.g);
	col = mix(col, socks_color.rgb, m.b);
	col = mix(col, boots_color.rgb, m.a);
	float cloth = clamp(m.r + m.g + m.b + m.a, 0.0, 1.0);
	ALBEDO = col;
	// Cloth hides most of the skin's muscle detail and is less shiny.
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, vec3(0.5, 0.5, 1.0), cloth * 0.8);
	ROUGHNESS = mix(dot(texture(roughness_tex, UV), vec4(0.0, 1.0, 0.0, 0.0)), 0.8, cloth);
	METALLIC = 0.0;
}
