shader_type spatial;
// Server-rack cabinet front. Every bay is a procedurally populated 40U rack
// (1U/2U servers, GPU sleds, storage shelves, switches, blanks) behind a
// perforated door with a parallax interior. The racks are the Warden's
// compute: they react live to the fight through global uniforms.
global uniform vec4 rk_boss;      // xyz boss pos, w heat (<0 = asleep)
global uniform vec4 rk_wave;      // xyz origin, w age in seconds (<0 = none)
global uniform vec4 rk_wave_col;  // rgb colour, a strength
global uniform vec4 rk_player;    // xyz player pos, w overclock 0..1
uniform float led_energy = 3.8;
uniform float time_scale = 1.0;
uniform float turned = 1000.0;    // racks past this z have gone over to red
varying vec3 lp;
varying vec3 ln;
varying vec3 wp;
varying vec3 seed;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float h31(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }

// Anti-aliased rectangle coverage: centre c, half size hs.
float rect(vec2 p, vec2 c, vec2 hs, vec2 fw) {
	vec2 d = hs - abs(p - c);
	vec2 k = clamp(d / max(fw, vec2(1e-4)) + 0.5, 0.0, 1.0);
	return k.x * k.y;
}

// Smooth random activity: interpolated random levels (no harsh pops).
float activity(float id, float rate) {
	float t = TIME * time_scale * rate + id * 17.0;
	float a = h21(vec2(id, floor(t)));
	float b = h21(vec2(id, floor(t) + 1.0));
	return mix(a, b, smoothstep(0.0, 1.0, fract(t)));
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = MODEL_MATRIX[3].xyz;
}

vec3 interior(vec2 q, float bay, vec3 tint) {
	// Board-level glow seen through the door: component grid + hot spots.
	vec2 cell = floor(q / vec2(0.045, 0.036));
	float h = h31(vec3(cell, bay));
	vec2 f = fract(q / vec2(0.045, 0.036)) - 0.5;
	float blob = exp(-dot(f, f) * 9.0);
	float on = step(0.72, h) * (0.55 + 0.45 * activity(h * 90.0, 0.7 + h * 2.0));
	vec3 c = mix(vec3(0.05, 0.45, 1.0), vec3(1.0, 0.42, 0.08), step(0.93, h));
	return mix(c, tint, 0.6 * length(tint)) * blob * on + vec3(0.004, 0.01, 0.02);
}

void fragment() {
	vec3 an = abs(ln);
	vec3 col = vec3(0.03, 0.036, 0.05);
	vec3 emit = vec3(0.0);
	float metal = 0.55;
	float rough = 0.42;
	float bay = h31(floor(seed * 3.0));

	// ---- live fight state ----
	float awake = step(0.0, rk_boss.w);
	float dboss = distance(wp.xz, rk_boss.xz);
	float near = awake * exp(-dboss / 11.0);
	float rage = clamp(near * (0.55 + rk_boss.w * 1.4), 0.0, 1.0);
	float band = 0.0;
	if (rk_wave.w >= 0.0) {
		float r = rk_wave.w * 34.0;
		float d = distance(wp, rk_wave.xyz);
		band = exp(-pow((d - r) / 2.2, 2.0)) * exp(-rk_wave.w * 0.55) * rk_wave_col.a;
	}
	float oc = rk_player.w * exp(-distance(wp.xz, rk_player.xz) / 6.0);
	vec3 tint = mix(vec3(0.0), vec3(1.0, 0.08, 0.03), rage);
	tint = mix(tint, vec3(0.1, 0.9, 1.0), oc);
	tint = mix(tint, rk_wave_col.rgb, clamp(band, 0.0, 1.0));
	float over = smoothstep(turned - 1.0, turned + 1.0, wp.z);
	tint = mix(tint, vec3(1.0, 0.03, 0.015), over);
	float power = mix(led_energy, max(led_energy, 2.6) + 9.0 * exp(-abs(wp.z - turned) * 0.6), over);
	float speed = 1.0 + 4.0 * rage + 3.0 * band;

	if (an.x > 0.5) {
		// Front face, in metres: fx across the 1.08 m bay, fy up the 3.1 m cabinet.
		float sx = sign(ln.x);
		vec2 m = vec2(0.54 + lp.z * sx, lp.y + 1.55);
		vec2 fw = fwidth(m);
		float px = max(fw.x, fw.y);
		// Camera vector in face space for the door parallax.
		vec3 v = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec2 vt = vec2(v.z * sx, v.y);
		float vn = max(abs(v.x), 0.2);

		if (px > 0.016) {
			// Far LOD: per-U averaged panel tone + blinking LED dust.
			float u = floor((m.y - 0.12) / 0.072);
			float sid = h31(vec3(seed.xz, u));
			float lane = floor(m.x / 0.035);
			float on = step(0.90, h21(vec2(sid, lane))) * step(0.3, activity(sid * 40.0 + lane, 4.0 * speed));
			float inside = step(0.12, m.y) * step(m.y, 3.0) * step(0.05, m.x) * step(m.x, 1.03);
			col = vec3(0.095, 0.098, 0.105) * (0.7 + 0.7 * sid) * (1.0 - 0.6 * step(fract((m.y - 0.12) / 0.072), 0.14) * (1.0 - smoothstep(0.03, 0.07, px)));
			vec3 lc = mix(mix(vec3(0.1, 0.95, 0.5), vec3(0.1, 0.6, 1.0), step(0.5, sid)), tint, clamp(length(tint), 0.0, 1.0));
			emit = lc * on * inside * power * 0.30 * (1.0 - 0.6 * smoothstep(0.03, 0.09, px)) * (1.0 + 2.5 * band + 0.8 * rage) + rk_wave_col.rgb * band * 0.18 * inside;
			emit += mix(vec3(0.1, 0.6, 1.0), tint, length(tint) * 0.8) * step(3.04, m.y) * step(m.y, 3.06) * (1.2 + 6.0 * band);
			ALBEDO = col; METALLIC = 0.6; ROUGHNESS = 0.45; EMISSION = emit;
		} else {
		float post = 1.0 - rect(m, vec2(0.54, 1.55), vec2(0.49, 1.6), fw);
		float plinth = 1.0 - step(0.12, m.y);
		float crown = step(3.0, m.y);
		if (post > 0.5 || plinth > 0.5 || crown > 0.5) {
			col = vec3(0.105, 0.112, 0.13);
			// Square mounting holes on the posts.
			float hole = rect(vec2(fract(m.y / 0.024) * 0.024, m.x < 0.54 ? m.x : 1.08 - m.x), vec2(0.012, 0.025), vec2(0.004, 0.006), fw);
			col *= 1.0 - 0.7 * hole * post;
			if (plinth > 0.5) col *= 0.6 + 0.4 * step(0.5, fract(m.x * 40.0));
			if (crown > 0.5) {
				// Cabinet status strip.
				float strip = rect(m, vec2(0.54, 3.05), vec2(0.42, 0.006), fw);
				emit += mix(vec3(0.1, 0.6, 1.0), tint, length(tint) * 0.8) * strip * (1.2 + 6.0 * band + 2.0 * rage);
			}
			metal = 0.7;
		} else {
			float uy = (m.y - 0.12) / 0.072;
			float ui = floor(uy);
			float blk = floor(ui / 5.0);
			float k = ui - blk * 5.0;
			float p = h31(vec3(floor(seed.xz * 1.7), blk));
			float s = k; float hU = 1.0; float type = 0.0;
			if (p < 0.30) { type = 0.0; }
			else if (p < 0.52) { type = 1.0; s = k < 2.0 ? 0.0 : (k < 4.0 ? 2.0 : 4.0); hU = k < 4.0 ? 2.0 : 1.0; if (k >= 4.0) type = 0.0; }
			else if (p < 0.67) { type = k < 1.0 ? 2.0 : 3.0; s = k < 1.0 ? 0.0 : 1.0; hU = k < 1.0 ? 1.0 : 4.0; }
			else if (p < 0.80) { type = 4.0; s = 0.0; hU = 5.0; }
			else if (p < 0.88) { type = 2.0; s = 0.0; hU = 5.0; }
			else { type = 5.0; }
			float y0 = 0.12 + (blk * 5.0 + s) * 0.072;
			float hh = hU * 0.072;
			vec2 q = vec2(m.x - 0.05, m.y - y0); // slot-local metres, 0.98 x hh
			float sid = h31(vec3(seed.xz, blk * 5.0 + s));
			float seam = 1.0 - smoothstep(0.0, 0.0025 + px, min(q.y, hh - q.y));
			col = vec3(0.155, 0.160, 0.172) * (0.7 + 0.6 * sid);
			// Ears + handles.
			float ear = step(q.x, 0.03) + step(0.95, q.x);
			col = mix(col, vec3(0.17, 0.18, 0.20), ear);
			float handle = rect(q, vec2(0.015, hh * 0.5), vec2(0.004, hh * 0.32), fw) + rect(q, vec2(0.965, hh * 0.5), vec2(0.004, hh * 0.32), fw);
			col += vec3(0.12) * handle;

			float led_mask = 0.0;
			vec3 led_col = vec3(0.1, 0.95, 0.5);
			float grill = 0.0;
			vec2 grill_lo = vec2(0.0), grill_hi = vec2(0.0);
			if (type == 0.0) {
				// 1U: status LEDs, vented grill, four 2.5" caddies.
				for (int i = 0; i < 3; i++) {
					float fi = float(i);
					float a = activity(sid * 50.0 + fi, (2.0 + fi * 3.0) * speed);
					led_mask += rect(q, vec2(0.05 + fi * 0.014, hh * 0.5), vec2(0.0035, 0.0025), fw) * (i == 0 ? 1.0 : step(0.45, a));
				}
				grill_lo = vec2(0.1, 0.008); grill_hi = vec2(0.6, hh - 0.008);
				for (int i = 0; i < 4; i++) {
					float cx = 0.65 + float(i) * 0.075;
					float cad = rect(q, vec2(cx, hh * 0.5), vec2(0.033, hh * 0.36), fw);
					col = mix(col, vec3(0.025, 0.028, 0.035), cad);
					led_mask += rect(q, vec2(cx + 0.026, hh * 0.5), vec2(0.0025, 0.0025), fw) * step(0.35, activity(sid * 91.0 + float(i), 9.0 * speed));
				}
			} else if (type == 1.0) {
				// 2U: twelve vertical drive caddies, each with an activity LED.
				float cw = 0.07;
				float ci = clamp(floor((q.x - 0.07) / cw), 0.0, 11.0);
				float cx = 0.07 + (ci + 0.5) * cw;
				float cad = rect(q, vec2(cx, hh * 0.5), vec2(cw * 0.42, hh * 0.42), fw);
				col = mix(col, vec3(0.022, 0.026, 0.034), cad);
				float slot_lines = step(0.5, fract(q.y / 0.006)) * cad;
				col *= 1.0 - 0.3 * slot_lines;
				led_mask += rect(q, vec2(cx, hh * 0.15), vec2(0.004, 0.0025), fw) * step(0.3, activity(sid * 33.0 + ci, 7.0 * speed)) * step(0.07, q.x) * step(q.x, 0.91);
				led_mask += rect(q, vec2(0.045, hh * 0.7), vec2(0.004, 0.003), fw);
			} else if (type == 3.0) {
				// 4U GPU sled: full-width honeycomb with a hot interior.
				grill_lo = vec2(0.05, 0.012); grill_hi = vec2(0.93, hh - 0.03);
				float bar = rect(q, vec2(0.49, hh - 0.014), vec2(0.42, 0.003), fw);
				emit += mix(vec3(0.1, 0.8, 1.0), tint, length(tint)) * bar * (1.5 + 4.0 * band) * (0.6 + 0.4 * activity(sid * 7.0, speed));
			} else if (type == 4.0) {
				// Storage shelf: 3 x 12 drive bays.
				vec2 cell = vec2(0.077, hh / 3.0);
				vec2 ci = clamp(floor((q - vec2(0.03, 0.0)) / cell), vec2(0.0), vec2(11.0, 2.0));
				vec2 cc = vec2(0.03, 0.0) + (ci + 0.5) * cell;
				float cad = rect(q, cc, cell * 0.44, fw);
				col = mix(col, vec3(0.03, 0.034, 0.045), cad);
				float id = ci.x + ci.y * 12.0;
				led_mask += rect(q, cc + vec2(cell.x * 0.32, -cell.y * 0.3), vec2(0.0025, 0.0025), fw) * step(0.4, activity(sid * 13.0 + id, 6.0 * speed));
				led_col = vec3(0.1, 0.6, 1.0);
			} else if (type == 5.0) {
				// Switch: 24 ports with link LEDs and patch cables.
				float pw = 0.034;
				float pi = clamp(floor((q.x - 0.08) / pw), 0.0, 23.0);
				float pcx = 0.08 + (pi + 0.5) * pw;
				float port = rect(q, vec2(pcx, hh * 0.45), vec2(pw * 0.36, hh * 0.26), fw);
				col = mix(col, vec3(0.006), port);
				float ph = h21(vec2(sid, pi));
				vec3 cable = ph < 0.3 ? vec3(0.06, 0.25, 0.6) : (ph < 0.55 ? vec3(0.7, 0.55, 0.05) : (ph < 0.7 ? vec3(0.6, 0.08, 0.1) : vec3(0.0)));
				col = mix(col, cable * 0.35, port * step(0.001, length(cable)) * step(0.5, fract(q.y / 0.01)) * 0.8);
				led_mask += rect(q, vec2(pcx, hh * 0.85), vec2(0.004, 0.003), fw) * step(0.3, activity(sid * 5.0 + pi, 12.0 * speed));
				led_col = vec3(0.3, 1.0, 0.2);
			} else {
				// Blank panel: brushed metal.
				col = vec3(0.06, 0.066, 0.082) * (0.9 + 0.1 * h21(vec2(floor(m.y * 900.0), 1.0)));
				metal = 0.75;
			}
			if (grill_hi.x > 0.0) {
				float inside = rect(q, (grill_lo + grill_hi) * 0.5, (grill_hi - grill_lo) * 0.5, fw);
				// Hex perforation, fading to average openness when sub-pixel.
				vec2 g = q / 0.007;
				vec2 r = vec2(1.0, 1.732);
				vec2 a = mod(g, r) - r * 0.5;
				vec2 b = mod(g - r * 0.5, r) - r * 0.5;
				float dh = min(length(a), length(b));
				float holes = 1.0 - smoothstep(0.32, 0.32 + px / 0.007, dh);
				holes = mix(holes, 0.32, smoothstep(0.0012, 0.004, px));
				grill = inside * holes;
				float depth = type == 3.0 ? 0.09 : 0.05;
				vec2 iq = m - vt / vn * depth;
				vec3 inner = interior(iq, bay, tint) * (type == 3.0 ? 2.2 : 1.0);
				col = mix(col, vec3(0.008), grill);
				emit += inner * grill * (1.2 + 5.0 * band + 1.5 * rage);
			}
			col *= 1.0 - 0.85 * seam;
			led_col = mix(led_col, tint, clamp(length(tint), 0.0, 1.0));
			emit += vec3(0.10, 0.003, 0.001) * over * (1.0 - seam);
			emit += led_col * led_mask * power * 1.6 * (1.0 + 2.5 * band + 0.8 * rage);
			// Wave washes the whole server face, like a power surge.
			emit += rk_wave_col.rgb * band * 0.18 * (1.0 - seam);
		}
		// Close to, the aisle's own light: brightest under each belt, so nothing is black.
		emit += col * vec3(0.80, 0.92, 1.10) * (0.10 + 0.22 * smoothstep(0.4, 3.0, m.y)) * power * 0.38 * (1.0 - over);
		ALBEDO = col; METALLIC = metal; ROUGHNESS = rough; EMISSION = emit;
		}
	} else if (an.z > 0.5) {
		col = vec3(0.04, 0.045, 0.06) * (0.8 + 0.2 * step(0.5, fract(lp.y * 3.0)));
		metal = 0.6;
	} else {
		col = vec3(0.035, 0.04, 0.052);
	}
	if (an.x <= 0.5) { ALBEDO = col; METALLIC = metal; ROUGHNESS = rough; EMISSION = emit; }
}
