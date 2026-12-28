// Blurs the live camera feed behind the tactical lobby and tints it dark blue.
shader_type canvas_item;

uniform float lod : hint_range(0.0, 5.0) = 2.8;
uniform vec4 tint : source_color = vec4(0.05, 0.07, 0.11, 0.80);

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * (1.0 + lod * 1.35);
	vec3 acc = texture(TEXTURE, UV).rgb * 0.20;
	acc += texture(TEXTURE, UV + vec2(px.x, 0.0)).rgb * 0.12;
	acc += texture(TEXTURE, UV - vec2(px.x, 0.0)).rgb * 0.12;
	acc += texture(TEXTURE, UV + vec2(0.0, px.y)).rgb * 0.12;
	acc += texture(TEXTURE, UV - vec2(0.0, px.y)).rgb * 0.12;
	acc += texture(TEXTURE, UV + px).rgb * 0.08;
	acc += texture(TEXTURE, UV - px).rgb * 0.08;
	acc += texture(TEXTURE, UV + vec2(px.x, -px.y)).rgb * 0.08;
	acc += texture(TEXTURE, UV + vec2(-px.x, px.y)).rgb * 0.08;

	vec3 col = mix(acc, tint.rgb, clamp(tint.a, 0.0, 1.0));

	// Subtle scanlines keep the tactical-HUD feel of the reference screens.
	float scan = 0.97 + 0.03 * sin(UV.y * 720.0 * 1.4);
	col *= scan;

	// Corner darkening.
	float vig = smoothstep(0.35, 0.95, length((UV - vec2(0.5)) * vec2(1.25, 1.0)));
	col *= 1.0 - vig * 0.45;

	COLOR = vec4(col, 1.0);
}
