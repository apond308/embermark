shader_type spatial;
render_mode unshaded, cull_disabled;
// Cooling slag: dark drifting crust plates with thin hot seams. COLOR.r = heat, 0 at the banks and 1 mid stream. UV is in metres.
uniform vec3 hot : source_color = vec3(1.0, 0.36, 0.08);
uniform float drift = 0.12;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i).x, h2(i + vec2(1, 0)).x, f.x), mix(h2(i + vec2(0, 1)).x, h2(i + vec2(1, 1)).x, f.x), f.y);
}
// distance to the nearest plate edge, and a random number for that plate
vec2 plates(vec2 p) {
	vec2 n = floor(p); vec2 f = fract(p); vec2 mr = vec2(0.0); vec2 mg = vec2(0.0); float md = 8.0;
	for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
		vec2 g = vec2(float(i), float(j)); vec2 r = g + h2(n + g) * 0.85 - f; float d = dot(r, r);
		if (d < md) { md = d; mr = r; mg = g; }
	}
	md = 8.0;
	for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
		vec2 g = mg + vec2(float(i), float(j)); vec2 r = g + h2(n + g) * 0.85 - f;
		if (dot(mr - r, mr - r) > 0.0001) md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
	}
	return vec2(md, h2(n + mg).y);
}
void fragment() {
	float heat = COLOR.r;
	vec2 p = UV + vec2(0.0, -TIME * drift);
	p += (vec2(vn(p * 0.9), vn(p * 0.9 + 17.0)) - 0.5) * 1.1;
	vec2 c = plates(p * 0.55);
	float open = smoothstep(0.35, 0.8, vn(UV * 0.16 + 5.0)) * heat;            // some reaches still run, most have skinned over
	float seam = 1.0 - smoothstep(0.015, 0.05 + 0.16 * open, c.x);
	float skin = smoothstep(0.55, 0.95, c.y) * open * 0.5;                    // a few plates still dull red
	float glow = clamp(seam * smoothstep(0.08, 0.55, heat) + skin, 0.0, 1.0) * (0.75 + 0.25 * sin(TIME * 0.6 + c.y * 20.0));
	float grain = vn(wp.xz * 5.0) * 0.6 + vn(wp.xz * 13.0) * 0.4;
	vec3 crust = vec3(0.028, 0.027, 0.029) * (0.6 + grain) * (0.8 + 0.5 * c.y);
	vec3 lit = mix(vec3(0.24, 0.02, 0.004), hot * 1.7, glow * glow);
	ALBEDO = mix(crust, lit, smoothstep(0.02, 0.45, glow));
}
