shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 sun_direction = vec3(0.45, 0.18, 0.87);
uniform vec3 planet_center = vec3(0.0, 0.0, 0.0);
uniform float planet_radius = 3200.0;
uniform float planet_seed = 7.0;
uniform vec3 color_ring : source_color = vec3(0.56, 0.52, 0.47);

varying vec3 v_world_pos;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// UV.x encodes normalized radial position [0..1] from inner to outer ring edge
	float r = clamp(UV.x, 0.0, 1.0);
	float edge_fade = smoothstep(0.0, 0.08, r) * smoothstep(1.0, 0.90, r);

	float bands = sin(r * 46.0 + planet_seed * 1.7) * 0.5 + 0.5;
	float fine = sin(r * 130.0 + planet_seed * 3.1) * 0.5 + 0.5;
	float cassini_gap = 1.0 - exp(-pow((r - 0.58) * 18.0, 2.0)) * 0.88;
	float ring_density = (0.35 + 0.45 * bands + 0.20 * fine) * cassini_gap * edge_fade;

	// Cylindrical shadow cast by the planet sphere onto the ring plane
	vec3 rel = v_world_pos - planet_center;
	vec3 L = normalize(sun_direction);
	float proj = dot(rel, L);
	float shadow = 1.0;
	if (proj < 0.0) {
		float perp_dist = length(rel - L * proj);
		shadow = smoothstep(planet_radius * 0.96, planet_radius * 1.06, perp_dist);
	}

	vec3 tint = color_ring * (0.75 + 0.25 * hash11(floor(r * 32.0) + planet_seed));
	ALBEDO = clamp(tint * (0.08 + 0.78 * shadow), vec3(0.0), vec3(0.82));
	ALPHA = clamp(ring_density * 0.78, 0.0, 0.82);
}
