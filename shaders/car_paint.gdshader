shader_type spatial;
// Araba boyası / camı + kir katmanları.
// dirt_tex (UV2): R = çamur, G = trafik filmi, B = köpük, A = ıslaklık

uniform vec3 paint_color : source_color = vec3(0.74, 0.08, 0.05);
uniform bool is_glass = false;
uniform sampler2D dirt_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float foam_dirt = 0.0; // köpüğün çözdüğü kirle kahverengileşmesi (0..1)

varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec4 d = texture(dirt_tex, UV2);
	float n1 = texture(noise_tex, UV2 * 7.0).r;
	float n2 = texture(noise_tex, UV2 * 21.0 + vec2(0.37, 0.11)).r;

	vec3 base;
	float rough;
	float metal;
	if (is_glass) {
		base = vec3(0.03, 0.045, 0.06);
		rough = 0.03;
		metal = 0.7;
	} else {
		base = paint_color;
		rough = 0.16;
		metal = 0.35;
		float trim = 1.0 - smoothstep(0.44, 0.47, lpos.y);
		float under = smoothstep(-0.25, -0.6, lnorm.y);
		float plastic = max(trim, under);
		base = mix(base, vec3(0.045), plastic);
		rough = mix(rough, 0.7, plastic);
		metal = mix(metal, 0.0, plastic);
		float side = smoothstep(0.7, 0.9, abs(lnorm.z));
		float door = (1.0 - smoothstep(0.0, 0.007, abs(lpos.x - 0.24)))
			+ (1.0 - smoothstep(0.0, 0.007, abs(lpos.x - 1.30)))
			+ (1.0 - smoothstep(0.0, 0.007, abs(lpos.x + 0.84)));
		base *= 1.0 - 0.7 * clamp(door, 0.0, 1.0) * side * step(0.47, lpos.y) * step(lpos.y, 0.93);
		float handle = step(abs(lpos.x - 0.05), 0.08) * step(abs(lpos.y - 0.86), 0.018) * side;
		base = mix(base, vec3(0.08), handle);
	}

	// Trafik filmi: matlaştıran gri-kahve tabaka
	float film = d.g;
	vec3 film_col = mix(vec3(0.40, 0.36, 0.30), vec3(0.52, 0.47, 0.40), n2);
	base = mix(base, film_col, film * (is_glass ? 0.5 : 0.62));
	rough = mix(rough, 0.78, film);
	metal = mix(metal, 0.0, film);

	// Çamur: düzensiz kenarlı kalın tabaka
	float mud = smoothstep(0.22, 0.58, d.r + (n1 - 0.5) * 0.6);
	vec3 mud_col = mix(vec3(0.21, 0.15, 0.09), vec3(0.44, 0.34, 0.22), n2);
	base = mix(base, mud_col, mud);
	rough = mix(rough, 0.96, mud);
	metal = mix(metal, 0.0, mud);

	// Islaklık: temiz yüzey daha parlak
	rough = mix(rough, rough * 0.3, d.a * (1.0 - mud) * (1.0 - film));

	// Köpük: aşağı doğru yavaşça akan desen
	vec2 fuv = vec2((lpos.x + lpos.z) * 1.7, lpos.y * 2.2 + TIME * 0.035);
	float n3 = texture(noise_tex, fuv).r;
	float n4 = texture(noise_tex, fuv * 4.0).r;
	float foam = smoothstep(0.16, 0.48, d.b + (n3 - 0.5) * 0.5);
	vec3 foam_col = mix(vec3(0.97, 0.98, 1.0), vec3(0.74, 0.65, 0.52), foam_dirt * 0.75 * smoothstep(0.3, 0.8, n4));
	float bubbles = smoothstep(0.35, 0.75, n4);
	base = mix(base, foam_col * (0.78 + 0.22 * bubbles) + vec3(-0.02, 0.0, 0.03) * (1.0 - bubbles), foam);
	rough = mix(rough, 0.55, foam);
	metal = mix(metal, 0.0, foam);

	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
}
