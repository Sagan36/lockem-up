shader_type canvas_item;
render_mode unshaded;

// Lightweight full-screen atmospheric vignette & tension grading (zero per-pixel noise).
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.34;
uniform float danger_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float blackout_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 mood_tint : source_color = vec4(0.06, 0.08, 0.10, 0.06);

void fragment() {
	vec2 centered = UV - vec2(0.5);
	float dist = length(centered * vec2(1.22, 1.0));
	float vig = smoothstep(0.36, 0.88, dist) * (vignette_strength + blackout_amount * 0.32);
	float beat = 0.5 + 0.5 * sin(TIME * 6.0);
	float rim = smoothstep(0.42, 0.86, dist) * danger_pulse * (0.42 + 0.30 * beat);
	vec3 col = mix(vec3(0.02, 0.025, 0.03), vec3(0.72, 0.10, 0.09), clamp(rim * 1.35, 0.0, 1.0));
	col = mix(col, mood_tint.rgb, mood_tint.a);
	COLOR = vec4(col, clamp(vig + rim * 0.38 + mood_tint.a * 0.4, 0.0, 0.72));
}
