// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

// A fleet host's activity ring: a solid camera-facing ring around its moon (no glow), split into
// arcs clockwise from the top, one colour per state the host is in (building, running, fetching,
// copying, uploading, waiting, idle, draining, down, failed: FleetMoons.ACTIVITY_ORDER, the
// colours FleetMoons.ACTIVITY_COLORS), each arc as long as the host's share in that state, a dark
// seam between arcs; inside it a thin ring in the pool's colour; a state change bursts the pool's
// colour over the ring. Instance colour: the pool's colour, alpha the moon's. Instance custom:
// the ten shares as bytes, three to a float (x: 0-2, y: 3-5, z: 6-8, w: 9, the flash as a byte,
// a spare byte), see FleetMoons.pack_activity. `flatness` mutes the colours for the flat view.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://src/shaders/billboard.gdshaderinc"

uniform float energy = 1.0;
uniform float flatness = 0.0;

const int STATES = 10;
const vec3 COLORS[STATES] = vec3[](
	vec3(0.235, 0.588, 1.0),    // building
	vec3(0.196, 0.941, 0.471),  // running
	vec3(1.0, 0.627, 0.235),    // fetching
	vec3(0.753, 0.314, 1.0),    // copying
	vec3(1.0, 0.549, 0.863),    // uploading
	vec3(0.541, 0.580, 0.784),  // waiting
	vec3(0.243, 0.275, 0.388),  // idle
	vec3(0.878, 0.722, 0.290),  // drain
	vec3(1.0, 0.196, 0.314),    // down
	vec3(1.0, 0.196, 0.314)     // failed
);

varying vec4 tint;
varying vec4 packed;

void vertex() {
	billboard(MODELVIEW_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	tint = COLOR;
	packed = INSTANCE_CUSTOM;
}

vec3 unpack3(float v) {
	float a = floor(v / 65536.0);
	float b = floor((v - a * 65536.0) / 256.0);
	float c = v - a * 65536.0 - b * 256.0;
	return vec3(a, b, c);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float shares[STATES];
	vec3 a = unpack3(packed.x);
	vec3 b = unpack3(packed.y);
	vec3 c = unpack3(packed.z);
	vec3 d = unpack3(packed.w);
	shares[0] = a.x; shares[1] = a.y; shares[2] = a.z;
	shares[3] = b.x; shares[4] = b.y; shares[5] = b.z;
	shares[6] = c.x; shares[7] = c.y; shares[8] = c.z;
	shares[9] = d.x;
	float flash = d.y / 255.0;
	float total = 0.0;
	int arcs = 0;
	for (int i = 0; i < STATES; i++) {
		total += shares[i];
		arcs += shares[i] > 0.0 ? 1 : 0;
	}
	if (total <= 0.0) {
		shares[6] = 1.0;
		total = 1.0;
		arcs = 1;
	}
	// clockwise from the top, 0..1 around the ring
	float turn = fract(0.25 - atan(p.y, p.x) / TAU);
	float along = turn * total;
	vec3 hue = COLORS[6];
	float seam = 1.0;
	float edge = 0.012 * total;
	float cumulative = 0.0;
	for (int i = 0; i < STATES; i++) {
		if (shares[i] <= 0.0) {
			continue;
		}
		float lo = cumulative;
		float hi = cumulative + shares[i];
		if (along >= lo && along < hi) {
			hue = COLORS[i];
			if (arcs > 1) {
				float to_edge = min(along - lo, hi - along);
				seam = smoothstep(0.0, edge, to_edge);
			}
		}
		cumulative = hi;
	}
	float px = fwidth(r);
	// the band: solid between 0.70 and 0.95 of the sprite, soft at its edges
	float band = smoothstep(0.70 - px, 0.70 + px, r) * (1.0 - smoothstep(0.95 - px, 0.95 + px, r));
	// the inner ring: thin, in the pool's colour
	float inner = smoothstep(0.56 - px, 0.56 + px, r) * (1.0 - smoothstep(0.605 - px, 0.605 + px, r));
	// the burst: the pool's colour washing over the ring as the host's state changed
	float burst = flash * smoothstep(0.45, 0.8, r) * (1.0 - smoothstep(0.92, 1.0, r));
	vec3 muted = mix(hue, vec3(dot(hue, vec3(0.3, 0.59, 0.11))), 0.45) * 0.85;
	vec3 arc = mix(hue, muted, flatness) * (0.35 + 0.65 * seam);
	vec3 color = arc * band + tint.rgb * (inner * 0.8 + burst * 1.6) * (1.0 - band * 0.5);
	float alpha = clamp(band * 0.92 + inner * 0.7 + burst, 0.0, 1.0) * tint.a;
	ALBEDO = color * energy;
	ALPHA = alpha;
}
