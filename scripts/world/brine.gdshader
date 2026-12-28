shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
// Salt pan under a skin of brine: the reflected world shows through the wet parts, dry crust, plates and dirt cover the rest.
uniform sampler2D grit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cracks : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = length(VERTEX);
	float big = texture(grit, wp.xz * 0.011).r;
	float mid = texture(grit, wp.xz * 0.06 + 0.3).r;
	float fine = texture(grit, wp.xz * 0.4).r;
	float dry = smoothstep(0.47, 0.6, big * 0.6 + mid * 0.4);
	float plates = 1.0 - smoothstep(0.02, 0.1, texture(cracks, wp.xz * 0.055).r);
	plates *= 1.0 - smoothstep(50.0, 140.0, d);
	float grime = smoothstep(0.42, 0.72, mid * 0.5 + fine * 0.5);
	vec3 salt = mix(vec3(0.33, 0.37, 0.41), vec3(0.17, 0.195, 0.22), grime);
	vec3 col = mix(vec3(0.12, 0.145, 0.17), salt, dry);
	col = mix(col, vec3(0.42, 0.46, 0.5), plates * 0.45);           // salt pushed up along the seams
	ALBEDO = col * mix(0.8, 1.15, fine);
	ALPHA = clamp(mix(0.4, 0.93, dry) + plates * 0.3 + grime * 0.12, 0.0, 1.0);
	ROUGHNESS = mix(0.32, 0.9, dry);
	SPECULAR = 0.35;
}
