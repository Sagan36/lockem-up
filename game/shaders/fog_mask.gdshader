shader_type canvas_item;
render_mode unshaded;

// Underground Layer -1 torchlight fog-of-war mask shader (ready for subterranean mining).
uniform vec2 light_uv = vec2(0.5, 0.5);
uniform float light_radius = 0.28;
uniform float darkness = 0.90;

void fragment() {
	vec2 diff = (UV - light_uv) * vec2(1.777, 1.0);
	float d = length(diff);
	float flicker = 0.012 * sin(TIME * 9.0) + 0.008 * cos(TIME * 14.3);
	float mask = smoothstep(light_radius * 0.45 + flicker, light_radius + flicker, d);
	COLOR = vec4(0.02, 0.02, 0.03, mask * darkness);
}
