shader_type spatial;
render_mode diffuse_lambert_wrap;
// People up close. Skin lets a little light round the corner, has pores and is
// not all equally shiny. Cloth has a weave, and black cloth is not a hole.
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D mottle : filter_linear_mipmap, repeat_enable;
uniform float cloth = 0.0;
uniform float shade = 1.0;

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float y = dot(c, vec3(0.2126, 0.7152, 0.0722));
	float near = 1.0 - smoothstep(1.2, 4.5, -VERTEX.z);
	if (cloth > 0.5) {
		c = c * shade + vec3(0.034, 0.036, 0.042) * (1.0 - smoothstep(0.0, 0.075, y));
		ROUGHNESS = 0.86;
		SPECULAR = 0.3;
		NORMAL_MAP = texture(grain, UV * vec2(46.0, 62.0)).xyz;
		NORMAL_MAP_DEPTH = 0.30 * (1.0 - smoothstep(0.5, 1.7, -VERTEX.z)); // further off it is only moire
	} else {
		float hair = 1.0 - smoothstep(0.012, 0.045, y);
		c = mix(vec3(y), c, 0.66) * vec3(1.08, 1.13, 1.17);
		float m = texture(mottle, UV * 5.0).r;
		c *= 1.0 + (m - 0.5) * 0.14;
		ROUGHNESS = mix(0.44 + 0.24 * m, 0.70, hair);
		SPECULAR = 0.36;
		NORMAL_MAP = texture(grain, UV * 21.0).xyz;
		NORMAL_MAP_DEPTH = 0.38 * near * (1.0 - hair);
		BACKLIGHT = c * vec3(0.13, 0.06, 0.045) * (1.0 - hair);
		// What comes through from the lit side: under a chin is dark red, not black.
		EMISSION = c * vec3(0.075, 0.052, 0.044) * (1.0 - hair);
	}
	ALBEDO = c;
}
