shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float curvature = 0.08;
uniform float scanline_strength = 0.3;
uniform float scanline_px = 4.0;
uniform float vignette = 0.5;
uniform float aberration = 0.003;
uniform float flicker = 0.025;
uniform float mask_strength = 0.35;   // new: RGB phosphor stripes

void fragment() {
	vec2 c = SCREEN_UV * 2.0 - 1.0;
	c *= (1.0 + curvature * dot(c, c)) / (1.0 + curvature);
	vec2 uv = c * 0.5 + 0.5;
	
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		vec2 off = vec2(aberration, 0.0) * length(c);
		vec3 col;
		col.r = texture(screen_tex, uv + off).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - off).b;
		
		float s = 0.5 + 0.5 * sin(FRAGCOORD.y * TAU / scanline_px);
		col *= 1.0 - scanline_strength * (1.0 - s);
		col *= 1.0 + scanline_strength * 0.5;
		
		float m = mod(FRAGCOORD.x, 3.0);
		vec3 mask = vec3(m < 1.0 ? 1.0 : 0.7, (m >= 1.0 && m < 2.0) ? 1.0 : 0.7, m >= 2.0 ? 1.0 : 0.7);
		col *= mix(vec3(1.0), mask, mask_strength);

		
		col *= mix(1.0 - vignette, 1.0, smoothstep(1.4, 0.4, length(c)));
		col *= 1.0 + flicker * sin(TIME * 8.0);
		COLOR = vec4(col, 1.0);
	}
}