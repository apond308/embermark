shader_type canvas_item;
// Film grain and a dark rim over the 3D view, under the HUD. Blends with alpha only, so it never has to read the screen back.
uniform float grain = 0.15;
uniform float rim = 0.42;
float h(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
void fragment() {
	vec2 px = floor(FRAGCOORD.xy / max(1.0, floor(1.0 / SCREEN_PIXEL_SIZE.y / 720.0)));
	float t = floor(TIME * 24.0);
	float n = h(px + vec2(fract(t * 0.7549) * 911.0, fract(t * 0.5698) * 577.0));
	float n2 = h(floor(px * 0.5) + vec2(fract(t * 0.3247) * 733.0, fract(t * 0.6823) * 389.0));
	float g = (n * 0.65 + n2 * 0.35) - 0.5;
	float ga = abs(g) * grain;
	float gc = g > 0.0 ? 0.62 : 0.0;
	vec2 q = (UV - 0.5) * vec2(1.0, 0.92);
	float va = smoothstep(0.36, 0.78, length(q)) * rim;
	float a = 1.0 - (1.0 - ga) * (1.0 - va);
	COLOR = vec4(vec3(gc * ga * (1.0 - va) / max(a, 0.0001)) * vec3(0.94, 0.98, 1.0), a);
}
