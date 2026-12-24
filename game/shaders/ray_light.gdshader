shader_type canvas_item;
render_mode blend_add, unshaded;

// Soft warm volumetric falloff for raytraced prison lamps & flashlights.
// Uses gentle power attenuation so overlapping pools stay rich amber and never clip to white.
uniform float intensity = 0.68;

void fragment() {
	float a = pow(clamp(COLOR.a, 0.0, 1.0), 1.25) * intensity;
	COLOR = vec4(COLOR.rgb, clamp(a, 0.0, 0.42));
}
