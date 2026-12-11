shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;

// CRT look
uniform float curvature = 0.08;
uniform float scanline_strength = 0.3;
uniform float scanline_px = 4.0;
uniform float vignette = 0.5;
uniform float aberration = 0.003;
uniform float flicker = 0.025;
uniform float mask_strength = 0.35;

// Cracks (driven from game.gd)
uniform float crack : hint_range(0.0, 1.0) = 0.0;
uniform float crack_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec2 crack_origin = vec2(0.5, 0.5);
uniform sampler2D crack_tex : filter_nearest, repeat_disable;
uniform float crack_span = 2.8;     // bigger = thinner cracks
uniform float crack_visible : hint_range(0.0, 1.0) = 1.0;

uniform float power_on : hint_range(0.0, 1.0) = 1.0;

// Screen shake (driven from game.gd)
uniform vec2 shake = vec2(0.0);

float hash1(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

void fragment() {
	float cr = crack * crack_visible;
	float fl = crack_flash * crack_visible;
	// barrel curvature
	vec2 c = SCREEN_UV * 2.0 - 1.0;
	c *= (1.0 + curvature * dot(c, c)) / (1.0 + curvature);
	vec2 uv = c * 0.5 + 0.5;
	uv += shake;
	
	if (power_on < 1.0) {
		uv.y = (uv.y - 0.5) / max(power_on, 0.004) + 0.5;
	}

	// cracks
	float line = 0.0;
	float hl = 0.0;
	if (cr > 0.0) {
		vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
		vec2 p = (uv - crack_origin) * aspect;
		float wob = 0.12 * sin(atan(p.y, p.x) * 5.0 + 3.0);
		float m = 1.0 - smoothstep(cr * 2.2 - 0.15, cr * 2.2, length(p) + wob);
		vec2 t = p / crack_span + 0.5;
		line = texture(crack_tex, t).r * m;
		hl = max(texture(crack_tex, t + vec2(0.002, -0.002)).r * m - line, 0.0);
		uv += vec2(0.004, -0.003) * line;   // glass refraction
	}

	// glitch bursts: rarer at first, almost constant as the glass breaks
	float g = smoothstep(0.2, 0.9, cr);
	float period = mix(2.5, 0.5, g);
	float cell = floor(TIME / period);
	float into = TIME - cell * period;
	float burst = step(into, 0.15 + 0.12 * hash1(cell)) * step(hash1(cell + 11.0), 0.5 + 0.5 * g);
	float gl = max(burst * g, fl * step(0.001, cr) * 0.8);   // hits also trigger a short burst
	if (gl > 0.0) {
		float band = floor(uv.y * 30.0);
		float tick = floor(TIME * 24.0);
		if (hash1(band + tick * 7.0) > 0.78) {
			uv.x += (hash1(band * 3.1 + tick) - 0.5) * 0.055 * gl;   // horizontal tear
		}
		uv.y += (hash1(tick) - 0.5) * 0.008 * gl;                   // vertical hop
	}

	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		// chromatic aberration (stronger during glitch bursts)
		vec2 off = vec2(aberration * length(c) + 0.014 * gl, 0.0);
		vec3 col;
		col.r = texture(screen_tex, uv + off).r;
		col.g = texture(screen_tex, uv).g;
		col.b = texture(screen_tex, uv - off).b;

		// scanlines
		float s = 0.5 + 0.5 * sin(FRAGCOORD.y * TAU / scanline_px);
		col *= 1.0 - scanline_strength * (1.0 - s);
		col *= 1.0 + scanline_strength * 0.5;

		// RGB phosphor stripes
		float m = mod(FRAGCOORD.x, 3.0);
		vec3 mask = vec3(m < 1.0 ? 1.0 : 0.7, (m >= 1.0 && m < 2.0) ? 1.0 : 0.7, m >= 2.0 ? 1.0 : 0.7);
		col *= mix(vec3(1.0), mask, mask_strength);

		// vignette + flicker
		col *= mix(1.0 - vignette, 1.0, smoothstep(1.4, 0.4, length(c)));
		col *= 1.0 + flicker * sin(TIME * 8.0);

		// cracks on top
		col = mix(col, vec3(0.0), line * 0.85);
		col += hl * 0.35 + fl * 0.6;

		col += (1.0 - power_on) * 0.8;
		COLOR = vec4(col, 1.0);
	}
}