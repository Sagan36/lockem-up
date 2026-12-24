shader_type canvas_item;

// Lightweight GPU coastal ocean shader (pure trig waves — very low GPU cost).
uniform vec4 deep_color : source_color = vec4(0.11, 0.24, 0.34, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.17, 0.36, 0.48, 1.0);
uniform vec4 glint_color : source_color = vec4(0.76, 0.90, 0.96, 1.0);
uniform float wave_speed = 0.65;
uniform float shimmer_strength = 0.28;

void fragment() {
	vec2 p = UV * 36.0;
	float t = TIME * wave_speed;
	float w1 = sin(p.x * 0.9 + t * 1.4 + cos(p.y * 0.6 - t * 0.7)) * 0.5 + 0.5;
	float w2 = cos(p.y * 1.3 - t * 1.1 + sin(p.x * 0.5 + t * 0.8)) * 0.5 + 0.5;
	float blend = clamp(w1 * 0.55 + w2 * 0.45, 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, blend);
	float crest = smoothstep(0.82, 0.96, blend);
	col = mix(col, glint_color.rgb, crest * shimmer_strength);
	COLOR = vec4(col, 1.0);
}
