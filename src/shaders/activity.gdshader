// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// A fleet host's activity ring: a camera-facing ring around its moon (no glow). The outer band is
// a rainbow that turns, faster and brighter the busier the host, with a bright bead chasing round
// per running job; inside it a thin dashed ring in the pool's colour turns the other way; a state
// change bursts the pool's colour over the ring. Idle, the ring is a faint slow band.
// Instance colour: the pool's colour, alpha the moon's. Instance custom: activity (0 idle .. 1
// busy), beads (running jobs), flash (0..1), seed (so no two rings turn in step).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://src/shaders/billboard.gdshaderinc"

uniform float energy = 1.25;

varying vec4 tint;
varying float activity;
varying float beads;
varying float flash;
varying float seed;

void vertex() {
	billboard(MODELVIEW_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	tint = COLOR;
	activity = INSTANCE_CUSTOM.x;
	beads = INSTANCE_CUSTOM.y;
	flash = INSTANCE_CUSTOM.z;
	seed = INSTANCE_CUSTOM.w;
}

vec3 rainbow(float t) {
	return 0.5 + 0.5 * cos(TAU * (t + vec3(0.0, 0.33, 0.67)));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float turn = atan(p.y, p.x) / TAU;
	float t = TIME + seed * 37.0;
	// the outer band: a rainbow turning with the activity, the pool's colour showing through
	float speed = 0.04 + 0.4 * activity;
	float band = smoothstep(0.64, 0.67, r) * (1.0 - smoothstep(0.93, 0.96, r));
	vec3 hue = mix(rainbow(turn + t * speed), tint.rgb, 0.3);
	// the beads: one per running job, chasing round the band
	float count = max(beads, 1.0);
	float chase = fract(turn * count - t * (0.5 + 1.0 * activity));
	float bead = beads > 0.5 ? smoothstep(0.4, 0.9, 1.0 - abs(chase - 0.5) * 2.0) : 0.0;
	float base = 0.08 + 0.42 * activity;
	float outer = band * (base + bead * 0.9);
	// the inner band: a thin dashed ring in the pool's colour, turning the other way
	float inner = smoothstep(0.50, 0.53, r) * (1.0 - smoothstep(0.57, 0.60, r));
	float dash = 0.5 + 0.5 * sin((turn - t * 0.12 * (1.0 + 2.0 * activity)) * TAU * 14.0);
	inner *= (0.2 + 0.8 * dash) * (0.25 + 0.75 * activity);
	// the burst: the pool's colour washing over the ring as the host's state changed
	float burst = flash * smoothstep(0.45, 0.8, r) * (1.0 - smoothstep(0.92, 1.0, r));
	vec3 color = hue * outer + tint.rgb * (inner + burst * 1.8);
	float alpha = (outer + inner + burst) * tint.a;
	ALBEDO = color * energy;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
