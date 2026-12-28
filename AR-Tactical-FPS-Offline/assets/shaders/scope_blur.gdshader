// Tactical scope overlay.
// Inside the lens the screen stays sharp, the rim becomes a dark metal ring,
// and everything outside the lens is heavily blurred and darkened.
shader_type canvas_item;

uniform float radius = 0.38;
uniform float softness = 0.015;
uniform float border_thickness = 0.018;
uniform float outside_darkness = 0.88;
uniform vec2 screen_aspect = vec2(1.777, 1.0);
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 centered = (uv - vec2(0.5)) * screen_aspect;
	float d = length(centered);

	vec3 sharp = texture(SCREEN_TEXTURE, uv).rgb;
	vec3 blurred = textureLod(SCREEN_TEXTURE, uv, 3.8).rgb;
	vec3 outside = blurred * (1.0 - clamp(outside_darkness, 0.0, 1.0));

	float inner = 1.0 - smoothstep(radius - softness, radius + softness, d);
	float ring_in = smoothstep(radius - softness, radius + softness, d);
	float ring_out = 1.0 - smoothstep(radius + border_thickness - softness, radius + border_thickness + softness, d);
	float ring = ring_in * ring_out;

	// Dark gunmetal ring with a soft sheen that follows the rim.
	float ang = atan(centered.y, centered.x);
	float sheen = 0.5 + 0.5 * cos(ang * 2.0 - 1.1);
	vec3 ring_col = mix(vec3(0.015, 0.016, 0.018), vec3(0.42, 0.43, 0.45), sheen * 0.55);
	// Inner shadow just inside the lens edge gives the glass depth.
	float glass_shadow = smoothstep(radius - 0.045, radius, d) * inner;

	vec3 col = mix(outside, sharp, inner);
	col = mix(col, ring_col, ring);
	col *= 1.0 - glass_shadow * 0.55;

	COLOR = vec4(col, 1.0);
}
