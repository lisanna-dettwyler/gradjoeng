// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// The warp gate's portal membrane: the disc inside the ring, unlit and additive, with a swirl that
// turns faster as the queue works, ripples running inward, a bright rim and a soft core, a burst
// on a warp and a sputter (a dark flicker) on a drop-out. tint is the gate's colour of the moment,
// time the world's clock, activity 0 (idle) to 1 (merging), pulse 1 at a warp fading to 0, and
// sputter 1 at a drop-out fading to 0.
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.5, 0.4, 0.9, 1.0);
uniform float time = 0.0;
uniform float activity = 0.2;
uniform float pulse = 0.0;
uniform float sputter = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x);
	float spin = time * (0.6 + 2.4 * activity);
	float swirl = 0.5 + 0.5 * sin(a * 3.0 + spin - r * 9.0 + pulse * 6.0);
	float ripple = 0.5 + 0.5 * sin(r * 22.0 - time * (3.0 + 6.0 * activity) + pulse * 10.0);
	float rim = exp(-abs(r - 0.93) * 16.0);
	float core = exp(-r * r * (3.0 - 2.0 * pulse));
	float flicker = 1.0 - sputter * (0.5 + 0.5 * step(0.5, fract(time * 19.0 + r)));
	float light = (0.55 + 0.5 * activity + 0.9 * pulse) * (0.35 + 0.65 * swirl) + 0.25 * ripple * (0.3 + activity) + rim * (0.7 + 0.8 * pulse) + core * (0.35 + 1.2 * pulse);
	ALBEDO = vec3(0.0);
	EMISSION = tint.rgb * light * flicker;
	ALPHA = clamp(light, 0.0, 1.0) * (1.0 - smoothstep(0.9, 1.0, r)) * flicker;
}
