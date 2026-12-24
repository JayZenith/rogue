shader_type spatial;
render_mode cull_disabled;
// Leaf-card foliage: photographed maple leaves, spherical normals, wind.
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w.x -= 2400.0;
	float s = sin(TIME * 1.1 + w.x * 0.5 + w.z * 0.4) * 0.045 + sin(TIME * 3.7 + w.y * 3.0 + w.x * 2.0) * 0.012;
	VERTEX += vec3(s, 0.0, s * 0.6) * COLOR.b;
}

void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * tint * mix(0.45, 1.25, COLOR.r) * mix(vec3(0.9, 1.0, 0.8), vec3(1.15, 1.05, 0.8), COLOR.g);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	// Right against the lens it lets him be seen through it. (Not in the sun's shadow.)
	if (PROJECTION_MATRIX[3][3] == 0.0) {
		float near = smoothstep(0.7, 2.6, length(VERTEX));
		if (near < 0.98 && near < fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) { discard; }
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ROUGHNESS = 0.72;
	SPECULAR = 0.12;
	BACKLIGHT = t.rgb * vec3(0.9, 1.1, 0.4) * COLOR.r * 0.7;
}
