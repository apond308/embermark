shader_type sky;
uniform vec3 top_col : source_color;
uniform vec3 hor_col : source_color;
uniform sampler2D clouds : repeat_enable, filter_linear_mipmap;
void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = mix(hor_col, top_col, pow(h, 0.55));
	vec2 p = EYEDIR.xz / (h + 0.18);
	float a = textureLod(clouds, p * 0.10 + TIME * 0.0006, 0.0).r;
	float b = textureLod(clouds, p * 0.27 - TIME * 0.0009, 0.0).r;
	float d = smoothstep(0.35, 0.8, a * 0.7 + b * 0.3);
	c = mix(c, mix(c * 0.55, c * 1.35 + 0.03, b), d * smoothstep(0.0, 0.16, h));
	COLOR = c;
}
