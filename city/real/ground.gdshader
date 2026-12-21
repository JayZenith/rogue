shader_type spatial;
// World-planar scanned surfaces for roads, paving and worn road paint.
uniform sampler2D tex_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : hint_roughness_g, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
uniform float metres = 3.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float bright = 1.0;
uniform float wet = 0.0;
uniform vec4 paint : source_color = vec4(1.0, 1.0, 1.0, 0.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos.x -= 2400.0;
}

void fragment() {
	vec2 uv = wpos.xz / metres;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (abs(wn.y) < 0.5) { uv = vec2(wpos.x + wpos.z, wpos.y) / metres; }
	vec3 c = texture(tex_diff, uv).rgb;
	float r = texture(tex_rough, uv).g;
	vec2 tn = texture(tex_nor, uv).xy * 2.0 - 1.0;
	// Large-scale staining hides the tiling.
	float m1 = texture(macro, wpos.xz * 0.011).r;
	float m2 = texture(macro, wpos.xz * 0.057 + 0.3).r;
	c *= tint * bright * mix(0.72, 1.24, m1) * mix(0.84, 1.14, m2);
	if (paint.a > 0.0) {
		float lum = dot(texture(tex_diff, uv).rgb, vec3(0.33));
		float keep = smoothstep(0.30, 0.52, m2 * 0.7 + lum * 0.8 + 0.12);
		c = mix(c, paint.rgb * (0.75 + lum), keep * paint.a);
		r = mix(r, 0.6, keep);
	}
	float damp = smoothstep(0.60, 0.72, m1 * 0.65 + m2 * 0.35) * wet;
	c *= mix(1.0, 0.5, damp);
	r = mix(r, 0.12, damp);
	if (wn.y > 0.5) {
		vec3 n = normalize(vec3(tn.x, 1.0, -tn.y) * vec3(1.0 - damp * 0.8, 1.0, 1.0 - damp * 0.8));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	if (wn.y > 0.5 && paint.a == 0.0) {
		// Trodden gum and drips, only where they are big enough to resolve.
		float px = length(fwidth(wpos.xz));
		vec2 gc = floor(wpos.xz * 2.6);
		vec2 h = fract(sin(vec2(dot(gc, vec2(127.1, 311.7)), dot(gc, vec2(269.5, 183.3)))) * 43758.5);
		float gd = length(fract(wpos.xz * 2.6) - 0.15 - h * 0.7) / 2.6;
		float gum = (1.0 - smoothstep(0.012, 0.02 + px, gd - h.x * 0.014)) * step(0.62, h.y) * (1.0 - smoothstep(0.01, 0.03, px));
		c *= 1.0 - gum * 0.55;
	}
	ALBEDO = c;
	ROUGHNESS = r;
	SPECULAR = 0.5;
}
