// Blinding white flash from a flashbang grenade, fading out over its lifetime.
shader_type canvas_item;

uniform float flash_alpha : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear;

void fragment() {
	vec3 screen = texture(SCREEN_TEXTURE, SCREEN_UV).rgb;
	vec3 white_hot = vec3(1.0, 0.99, 0.96);
	vec3 col = mix(screen, white_hot, clamp(flash_alpha, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}
