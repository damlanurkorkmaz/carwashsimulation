shader_type spatial;
// Lastik + 5 kollu jant + fren tozu / köpük katmanları (dirt_tex, UV2).

uniform sampler2D dirt_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 lpos;
varying vec3 lnorm;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
}

void fragment() {
	vec4 d = texture(dirt_tex, UV2);
	float r = length(lpos.xz);
	bool cap = abs(lnorm.y) > 0.5;
	bool rim = cap && r < 0.215;

	vec3 base = vec3(0.035);
	float rough = 0.85;
	float metal = 0.0;
	if (cap && !rim) {
		// lastik yanağı: hafif halka deseni
		base = vec3(0.04) + 0.015 * step(0.27, r) * step(r, 0.275);
	}
	if (rim) {
		float a = atan(lpos.z, lpos.x);
		float spoke = 1.0 - smoothstep(0.2, 0.34, abs(sin(a * 2.5)));
		spoke *= step(0.05, r);
		float lip = smoothstep(0.188, 0.196, r);
		float hub = 1.0 - smoothstep(0.055, 0.062, r);
		float m = max(max(spoke, lip), hub);
		vec3 disc = vec3(0.22, 0.23, 0.24) * (0.8 + 0.2 * step(0.5, fract(r * 60.0)));
		base = mix(disc, vec3(0.80, 0.82, 0.85), m);
		rough = mix(0.5, 0.18, m);
		metal = m * 0.95;
		float lug = 0.0;
		for (int i = 0; i < 5; i++) {
			float la = float(i) * 1.2566 + 0.628;
			vec2 lp = vec2(cos(la), sin(la)) * 0.085;
			lug = max(lug, 1.0 - smoothstep(0.011, 0.014, distance(lpos.xz, lp)));
		}
		base = mix(base, vec3(0.9), lug);
	}

	float n1 = texture(noise_tex, UV2 * 6.0).r;
	float dust = smoothstep(0.2, 0.6, max(d.r, d.g * 0.85) + (n1 - 0.5) * 0.5);
	vec3 dust_col = mix(vec3(0.15, 0.12, 0.09), vec3(0.32, 0.25, 0.17), n1);
	base = mix(base, dust_col, dust * (rim ? 0.92 : 0.6));
	rough = mix(rough, 0.95, dust);
	metal = mix(metal, 0.0, dust);

	float foam = smoothstep(0.16, 0.48, d.b + (n1 - 0.5) * 0.45);
	base = mix(base, vec3(0.96), foam);
	rough = mix(rough, 0.55, foam);
	metal = mix(metal, 0.0, foam);
	rough = mix(rough, rough * 0.4, d.a * (1.0 - dust));

	ALBEDO = base;
	ROUGHNESS = rough;
	METALLIC = metal;
}
