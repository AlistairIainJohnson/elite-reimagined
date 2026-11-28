shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// Figure-ground luminance invariant:
// Velocity stardust: desaturated cool grey, unshaded, alpha <= 0.35, never bloom.
uniform vec4 stardust_base_color : source_color = vec4(0.72, 0.78, 0.88, 0.35);

void fragment() {
	// UV.y: 0.0 at trailing tail tip, 1.0 at leading dust head
	// UV.x: 0.0 to 1.0 across width, 0.5 is the needle center axis

	// Lateral soft feathering across streak width (replaces harsh rectangular edges)
	float lateral_dist = abs(UV.x - 0.5) * 2.0; // 0.0 at center line, 1.0 at edge
	
	// Taper width toward tail: head has full width, tail tapers to an ultra-fine point
	float taper = mix(0.12, 1.0, smoothstep(0.0, 0.75, UV.y));
	float lateral_mask = smoothstep(taper, 0.0, lateral_dist);

	// Longitudinal trail gradient:
	// Tail fades smoothly to transparent zero
	float trail_gradient = pow(clamp(UV.y, 0.0, 1.0), 1.6);

	// Leading dust speck pinpoint at the very head (UV.y > 0.80)
	float head_speck = smoothstep(0.80, 0.98, UV.y);

	// Combine masks with instance color alpha
	// Head speck is a subtle pinpoint; tail smoothly attenuates into the void
	float alpha_val = (trail_gradient * 0.70 + head_speck * 0.60) * lateral_mask * COLOR.a;

	// Invariant: Alpha strictly <= 0.35, desaturated cool grey, unshaded, no bloom
	ALBEDO = COLOR.rgb * mix(vec3(0.92, 0.95, 1.0), vec3(1.0), head_speck);
	ALPHA = clamp(alpha_val, 0.0, 0.35);
}
