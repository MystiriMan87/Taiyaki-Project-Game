shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float curvature = 0.08;
uniform float scanline_strength = 0.3;
uniform float scanline_px = 4.0;
uniform float vignette = 0.5;
uniform float aberration = 0.003;
uniform float flicker = 0.025;
uniform float mask_strength = 0.35;  //RGB phosphor stripes
uniform float crack : hint_range(0.0, 1.0) = 0.0;
uniform float crack_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec2 crack_origin = vec2(0.5, 0.5);
uniform sampler2D crack_tex : filter_nearest, repeat_disable;
uniform float crack_span = 2.8;   // how much screen the texture covers (bigger = thinner cracks)
uniform vec2 shake = vec2(0.0);






void fragment() {
	vec2 c = SCREEN_UV * 2.0 - 1.0;
	c *= (1.0 + curvature * dot(c, c)) / (1.0 + curvature);
	vec2 uv = c * 0.5 + 0.5;
	uv += shake;
	
	float line = 0.0;
	float hl = 0.0;
	if (crack > 0.0) {
		vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		vec2 p = (uv - crack_origin) * aspect;
		float wob = 0.12 * sin(atan(p.y, p.x) * 5.0 + 3.0);
		float m = 1.0 - smoothstep(crack * 2.2 - 0.15, crack * 2.2, length(p) + wob);
		vec2 t = p / crack_span + 0.5;
		line = texture(crack_tex, t).r * m;
		hl = max(texture(crack_tex, t + vec2(0.002, -0.002)).r * m - line, 0.0);
		uv += vec2(0.004, -0.003) * line;   // glass refraction
	}
	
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
		col = mix(col, vec3(0.0), line * 0.85);
		col += hl * 0.35 + crack_flash * 0.6;
		COLOR = vec4(col, 1.0);
	}
}
	