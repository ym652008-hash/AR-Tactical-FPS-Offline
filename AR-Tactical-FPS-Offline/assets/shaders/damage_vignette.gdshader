// Blood vignette drawn on the four screen edges when the player takes damage.
shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 blood_color : source_color = vec4(0.85, 0.02, 0.02, 1.0);

void fragment() {
	vec2 uv = UV;
	// Distance from the nearest edge, weighted so the corners bleed first.
	float edge_x = min(uv.x, 1.0 - uv.x) * 2.0;
	float edge_y = min(uv.y, 1.0 - uv.y) * 2.0;
	float edge = min(edge_x, edge_y);
	float mask = 1.0 - smoothstep(0.0, 0.62, edge);
	mask = pow(mask, 1.6);

	// Slight organic wobble so the stain does not look like a clean gradient.
	float wobble = 0.06 * sin(uv.x * 21.0 + uv.y * 13.0);
	float alpha = clamp(mask * intensity + wobble * intensity, 0.0, 1.0);
	if (intensity <= 0.001) {
		alpha = 0.0;
	}
	COLOR = vec4(blood_color.rgb, alpha * blood_color.a);
}
