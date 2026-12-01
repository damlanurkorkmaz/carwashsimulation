shader_type spatial;
// Su / köpük jeti: yarı saydam, akan desen.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.9, 0.97, 1.0, 0.8);
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform float speed = 5.0;
uniform float density = 0.5;

void fragment() {
	float n = texture(noise_tex, vec2(UV.x * 2.0, UV.y * 2.5 + TIME * speed)).r;
	float rim = 0.35 + 0.65 * clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = color.a * rim * mix(1.0, smoothstep(0.25, 0.75, n), density);
}
