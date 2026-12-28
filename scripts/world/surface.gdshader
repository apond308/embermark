shader_type spatial;
// Weathered world surface: vertex colour x triplanar grit, cracks, rain streaks and bump.
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cracks : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bump : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float deck = 0.0;                                          // 1: steel deck plates instead of cast blocks
varying vec3 wp;
varying vec3 wn;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
float tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 w = pow(abs(n), vec3(5.0)); w /= (w.x + w.y + w.z);
	float up = smoothstep(0.55, 0.9, n.y);
	float fine = tri(grit, wp * 0.31, w);
	float grain = tri(grit, wp * 1.3 + 0.61, w);
	float mid = tri(grit, wp * 0.075 + 0.37, w);
	float big = texture(grit, wp.xz * 0.013).r;
	float crk = smoothstep(0.02, 0.12, tri(cracks, wp * 0.13, w));
	float streak = texture(grit, vec2((wp.x + wp.z) * 0.33, wp.y * 0.03)).r;
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float lum = dot(base, vec3(0.3, 0.59, 0.11));
	float snow = smoothstep(0.3, 0.62, lum) * up;
	float near = 1.0 - smoothstep(12.0, 45.0, length(VERTEX));      // small grain only close up, so distance stays calm
	float shade = mix(1.0, mix(0.84, 1.16, smoothstep(0.3, 0.7, grain)), near) * mix(0.62, 1.32, smoothstep(0.2, 0.8, fine));
	shade *= mix(0.66, 1.32, smoothstep(0.32, 0.68, mid)) * mix(0.78, 1.22, big);
	bool made = COLOR.a < 0.9;                                      // anything placed by hand, as opposed to ground and rock
	if (made) shade = mix(1.0, shade, mix(0.6, 0.34, deck));        // even tone: soot and damp, not blotches
	shade *= mix(mix(0.62, 1.22, streak), 1.0, up);
	if (!made || deck < 0.5) shade *= mix(mix(0.5, 0.78, up), 1.0, crk);
	shade = mix(shade, 1.0, snow * 0.55);                           // snow stays clean, rock stays rough
	// trodden, wet patches on open ground
	float wet = up * (1.0 - snow * 0.6) * smoothstep(0.52, 0.6, mid * 0.65 + fine * 0.35);
	shade *= mix(1.0, 0.72, wet);
	// built surfaces (vertex alpha below 0.75): cast panels with seams, drips and slight tone differences
	if (COLOR.a > 0.4 && COLOR.a < 0.75) {
		vec2 q = abs(n.y) > 0.7 ? wp.xz / vec2(2.6, 2.6) : vec2(abs(n.x) > abs(n.z) ? wp.z : wp.x, wp.y) / vec2(2.8, 1.7);
		if (deck > 0.5) q *= vec2(0.62, 0.8); else q.x += floor(q.y) * 0.37;
		vec2 cell = floor(q); vec2 f = fract(q);
		float tone = fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.5);
		vec2 e = min(f, 1.0 - f) * vec2(2.8, 1.7);
		float aa = max(fwidth(q.x), fwidth(q.y)) * 2.0;
		float seam = 1.0 - smoothstep(0.018, 0.045 + aa, min(e.x, e.y));
		float bolt = 1.0 - smoothstep(0.03, 0.045 + aa, length(e - vec2(0.16)));
		float drip = (1.0 - up) * smoothstep(0.5, 0.72, streak) * f.y * f.y;
		float ridge = deck * step(0.5, tone) * step(0.3, f.x) * step(f.x, 0.7) * step(0.5, fract(f.y * 9.0)) * step(0.12, f.y) * step(f.y, 0.88) * (1.0 - smoothstep(14.0, 32.0, length(VERTEX)));
		shade *= (1.0 - 0.22 * ridge) * mix(0.86, 1.1, tone) * (1.0 - 0.55 * seam) * (1.0 - 0.3 * bolt) * (1.0 - 0.4 * drip);
	}
	vec3 col = base * shade;
	col = mix(col, col * vec3(0.94, 0.9, 0.84), smoothstep(0.5, 0.75, mid) * 0.5);
	ALBEDO = clamp(col, 0.0, 1.0);
	vec2 tx = texture(bump, wp.zy * 0.9).xy * 2.0 - 1.0;
	vec2 ty = texture(bump, wp.xz * 0.9).xy * 2.0 - 1.0;
	vec2 tz = texture(bump, wp.xy * 0.9).xy * 2.0 - 1.0;
	vec3 b = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + b * 0.62), 0.0)).xyz);
	ROUGHNESS = mix(mix(0.95, 0.72, mid), 0.42, wet) - (made ? 0.25 * deck : 0.0);
	SPECULAR = 0.3;
}
