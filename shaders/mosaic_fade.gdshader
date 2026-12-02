shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float fade_amount : hint_range(0.0, 1.0) = 0.0;
uniform float mosaic_block : hint_range(1.0, 16.0) = 1.0;
uniform vec2 virtual_resolution = vec2(240.0, 160.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	if (mosaic_block > 1.01) {
		vec2 grid = max(vec2(1.0), virtual_resolution / mosaic_block);
		uv = (floor(uv * grid) + vec2(0.5)) / grid;
		uv = clamp(uv, vec2(0.0), vec2(1.0));
	}
	vec3 col = texture(screen_tex, uv).rgb;
	col *= (1.0 - fade_amount);
	COLOR = vec4(col, 1.0);
}
