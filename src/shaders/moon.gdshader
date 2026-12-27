// SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
//
// SPDX-License-Identifier: MIT

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

#include "res://src/shaders/billboard.gdshaderinc"
#include "res://src/shaders/noise.gdshaderinc"

uniform vec3 sun = vec3(0.0);
uniform float energy = 1.0;

varying vec4 tint;
varying float phase;
varying float cracked;
varying float dark;
varying float seed;
varying vec3 light;

float bayer(vec2 pixel) {
	int index = int(mod(pixel.x, 4.0)) + int(mod(pixel.y, 4.0)) * 4;
	float matrix[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (matrix[index] + 0.5) / 16.0;
}

void vertex() {
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	light = normalize((VIEW_MATRIX * vec4(sun, 1.0)).xyz - center);
	billboard(MODELVIEW_MATRIX, VIEW_MATRIX, INV_VIEW_MATRIX, MODEL_MATRIX);
	tint = COLOR;
	phase = INSTANCE_CUSTOM.x;
	cracked = INSTANCE_CUSTOM.y;
	dark = INSTANCE_CUSTOM.z;
	seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0 || tint.a < bayer(FRAGCOORD.xy)) {
		discard;
	}
	vec3 normal = vec3(p.x, -p.y, sqrt(1.0 - r * r));
	float lambert = dot(normal, light);
	float band = lambert > 0.45 ? 1.0 : lambert > 0.05 ? 0.7 : 0.3;
	// the lit fraction: the terminator is the projected ellipse of a sphere lit from the side
	float terminator = sqrt(max(1.0 - p.y * p.y, 0.0)) * cos(phase * 3.14159265);
	float lit = smoothstep(terminator - 0.03, terminator + 0.03, p.x);
	vec3 soil = mix(vec3(0.34, 0.36, 0.42), vec3(0.62, 0.64, 0.7), fbm3(vec3(p * 3.0, seed * 17.0)));
	float craters = smoothstep(0.55, 0.9, noise3(vec3(p * 9.0, seed * 31.0)));
	soil *= 1.0 - 0.35 * craters;
	vec3 color = mix(soil * 0.12, mix(soil, tint.rgb, 0.55) * band, lit);
	color = mix(color, vec3(0.05, 0.05, 0.07) + soil * 0.08, dark);
	if (cracked > 0.5) {
		float seam = abs(p.y - 0.35 * sin(p.x * 6.0 + seed * 20.0)) + abs(p.x * 0.25 - 0.2 * sin(p.y * 9.0 + seed * 7.0)) * 0.6;
		float crack = 1.0 - smoothstep(0.04, 0.09, seam);
		color = mix(color, vec3(0.9, 0.18, 0.22), crack * (0.6 + 0.4 * sin(TIME * 3.0)));
	}
	color += tint.rgb * pow(1.0 - normal.z, 3.0) * 0.5 * lit * (1.0 - dark);
	ALBEDO = color * energy;
}
