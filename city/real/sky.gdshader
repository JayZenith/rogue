shader_type sky;
// Photographed sky (Poly Haven, CC0). The raw sun disc is clamped because the
// DirectionalLight supplies it; below the horizon becomes sunlit street grey.
uniform sampler2D pano : filter_linear, repeat_enable;
uniform vec3 street = vec3(0.30, 0.29, 0.28);

void sky() {
	vec3 c = texture(pano, SKY_COORDS).rgb;
	c = min(c, vec3(AT_CUBEMAP_PASS ? 6.0 : 40.0));
	c = mix(c, street, smoothstep(0.01, -0.06, EYEDIR.y));
	COLOR = c;
}
