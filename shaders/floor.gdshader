shader_type spatial;
// Islak beton zemin: karo derzleri, su birikintileri, gider kanalı.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, wpos.xz * 0.12).r;
	float n2 = texture(noise_tex, wpos.xz * 0.9).r;
	vec3 c = mix(vec3(0.40, 0.42, 0.44), vec3(0.54, 0.55, 0.57), n2);
	vec2 f = fract(wpos.xz / 2.0);
	float joint = 1.0 - smoothstep(0.004, 0.009, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
	c *= 1.0 - 0.35 * joint;
	float wet = smoothstep(0.48, 0.62, n);
	float drain = 1.0 - smoothstep(0.09, 0.11, abs(wpos.z - 2.7));
	c = mix(c * (1.0 - 0.45 * wet), vec3(0.1), drain * 0.85) * 0.85;
	ALBEDO = c;
	ROUGHNESS = mix(0.88, 0.32, wet);
	METALLIC = drain * 0.4;
}
