shader_type spatial;
render_mode unshaded, shadows_disabled;
// Linear LED fixtures. `alert` 0..1 kills most of them; survivors stutter.
uniform float alert = 0.0;
uniform float power = 1.0;
uniform float cut = 1000.0; // lamps beyond this z have been switched off
varying float k;
varying float kz;
float h(float x) { return fract(sin(x * 91.7) * 43758.5); }
void vertex() { k = h(MODEL_MATRIX[3].x * 3.1 + MODEL_MATRIX[3].z); kz = MODEL_MATRIX[3].z; }
void fragment() {
	// Failure rolls from the core end down the hall.
	float gone = smoothstep(0.0, 0.12, alert * 1.3 - (kz + 60.0) / 130.0);
	float e = 1.0;
	if (k < 0.93) { e = 1.0 - gone; }
	else if (k < 0.985) { e = mix(1.0, step(0.45, h(floor(TIME * 14.0) + k * 77.0)) * 0.7, gone); }
	else { e = mix(1.0, 0.12, gone); }
	e *= step(kz, cut);
	ALBEDO = mix(vec3(0.05), vec3(5.2, 5.7, 6.2), e * power);
}
