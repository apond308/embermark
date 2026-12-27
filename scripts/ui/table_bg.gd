extends ColorRect
## The field table: brushed steel plates, a slate survey sheet smouldering along its edge, cold lamp light and falling ash. One shader, no textures.
const CODE := "
shader_type canvas_item;
uniform vec2 px = vec2(1280.0, 720.0);
uniform vec4 sheet = vec4(0.40, 0.09, 1.04, 0.93); // left, top, right, bottom in uv
uniform float seed = 0.0;
uniform float sheet_light = 1.0;
uniform vec2 lamp = vec2(0.66, 0.42);
uniform float burn = 0.0;      // 0 = edge only, 1 = whole sheet gone
float h21(vec2 p){ p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h21(i), h21(i+vec2(1,0)), f.x), mix(h21(i+vec2(0,1)), h21(i+vec2(1,1)), f.x), f.y); }
float fbm(vec2 p){ float a = 0.5, s = 0.0; for(int i=0;i<4;i++){ s += a*vn(p); p = p*2.03 + 17.1; a *= 0.5; } return s; }
void fragment(){
	vec2 asp = vec2(px.x / px.y, 1.0);
	vec2 p = UV * asp;
	// brushed steel plates with seams, scratches and rivets
	vec2 pl = vec2(p.x * 1.6 + 0.3, p.y * 2.4 + 0.2); vec2 pi = floor(pl); vec2 pf = fract(pl);
	float brush = vn(vec2(p.x * 7.0 + pi.y * 9.0, p.y * 260.0)); float stain = fbm(p * 3.1 + pi * 7.0);
	vec3 wood = mix(vec3(0.034, 0.042, 0.049), vec3(0.088, 0.104, 0.118), stain * 0.75 + brush * 0.16 + h21(pi) * 0.12);
	vec2 em = min(pf, 1.0 - pf) / vec2(1.6, 2.4); float ed = min(em.x, em.y);
	wood *= 0.35 + 0.65 * smoothstep(0.0, 0.004, ed); wood += vec3(0.02, 0.024, 0.028) * smoothstep(0.003, 0.0, abs(ed - 0.006));
	float rv = length(em - vec2(0.026)); wood = mix(wood, vec3(0.15, 0.17, 0.19), smoothstep(0.0085, 0.0065, rv) * 0.7); wood *= 1.0 - 0.6 * smoothstep(0.003, 0.0, abs(rv - 0.0095));
	// sheet
	float n = fbm(p * 5.0 + seed) - 0.5; float n2 = fbm(p * 22.0 + seed * 2.0) - 0.5;
	vec2 lo = (UV - sheet.xy) * asp, hi = (sheet.zw - UV) * asp;
	float d = min(min(lo.x, hi.x), min(lo.y, hi.y)) + n * 0.10 + n2 * 0.022 - burn * 1.2 - 0.006 * sin(TIME * 0.31 + p.x * 3.0);
	float shadow = smoothstep(-0.05, 0.03, d + 0.02);
	vec3 col = wood * mix(1.0, 0.35, shadow);
	float hgt = fbm(p * 1.55 + seed * 3.7 + 4.0) + 0.25 * fbm(p * 4.0 + seed);
	float lines = abs(fract(hgt * 17.0) - 0.5) * 2.0; float lw = fwidth(hgt * 17.0) * 1.4;
	float line = smoothstep(1.0 - lw * 1.5, 1.0, lines);
	float major = step(0.8, fract(floor(hgt * 17.0 + 0.5) / 5.0 + 0.01));
	vec3 vellum = mix(vec3(0.205, 0.228, 0.245), vec3(0.345, 0.375, 0.392), fbm(p * 9.0) * 0.6 + hgt * 0.4);
	float sea = smoothstep(0.47, 0.455, hgt);
	vellum = mix(vellum, vec3(0.085, 0.118, 0.142), sea * 0.8);
	vellum = mix(vellum, vec3(0.60, 0.65, 0.68), line * (0.13 + 0.20 * major));
	vec2 grid = abs(fract(p * 6.0) - 0.5); float gl = smoothstep(0.494, 0.499, max(grid.x, grid.y));
	vellum = mix(vellum, vec3(0.60, 0.65, 0.68), gl * 0.10);
	vellum *= sheet_light;
	vellum = mix(vec3(0.016, 0.018, 0.020), vellum, smoothstep(0.004, 0.075, d)); // char
	col = mix(col, vellum, smoothstep(0.0, 0.003, d));
	// lamp
	float fl = 0.95 + 0.05 * sin(TIME * 2.1) * sin(TIME * 3.7 + 1.0);
	float r = distance(p, lamp * asp);
	col *= mix(0.42, 1.25, smoothstep(1.15, 0.0, r)) * fl;
	col *= mix(vec3(0.88, 0.96, 1.06), vec3(1.02, 1.0, 0.97), smoothstep(1.0, 0.1, r));
	// smouldering edge
	float hot = smoothstep(0.50, 0.82, fbm(p * 7.0 + vec2(TIME * 0.05, -TIME * 0.03) + seed));
	float rim = exp(-abs(d - 0.004) * 260.0) * hot; float halo = exp(-abs(d) * 28.0) * hot;
	col += vec3(1.0, 0.36, 0.07) * rim * 1.05 + vec3(1.0, 0.80, 0.5) * rim * rim * 0.55 + vec3(0.50, 0.13, 0.03) * halo * 0.17;
	// sparks
	for(int k=0;k<3;k++){ float fk = float(k); float sc = 9.0 + fk * 5.0;
		vec2 q = p * sc + vec2(sin(TIME * 0.4 + fk * 2.0 + p.y * 3.0) * 0.5, -TIME * (0.16 + 0.07 * fk));
		vec2 c = floor(q); float r1 = h21(c + fk * 31.0);
		if(r1 > 0.93){ vec2 o = vec2(h21(c + 5.0), h21(c + 9.0)) * 0.6 + 0.2; float sd = length(fract(q) - o);
			vec3 fc = r1 > 0.988 ? vec3(1.0, 0.42, 0.12) : vec3(0.42, 0.46, 0.49);
			col += fc * smoothstep(0.05, 0.0, sd) * (0.45 + 0.35 * sin(TIME * 1.4 + r1 * 90.0)) * 0.7; } }
	COLOR = vec4(col, 1.0);
}"
static var _shader: Shader
var mat := ShaderMaterial.new()

func _init(sheet := Vector4(0.40, 0.09, 1.04, 0.93), light := 1.0, seed_ := 0.0, lamp := Vector2(0.66, 0.42)) -> void:
	if not _shader: _shader = Shader.new(); _shader.code = CODE
	mat.shader = _shader; material = mat; mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat.set_shader_parameter("sheet", sheet); mat.set_shader_parameter("sheet_light", light); mat.set_shader_parameter("seed", seed_); mat.set_shader_parameter("lamp", lamp)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _ready() -> void:
	resized.connect(_fit); _fit()
func _fit() -> void: mat.set_shader_parameter("px", size)
