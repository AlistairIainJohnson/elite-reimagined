shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform vec3 sun_direction = vec3(0.45, 0.18, 0.87);
uniform vec3 color_atmosphere : source_color = vec3(0.251, 0.659, 1.0);
uniform vec3 color_sunset : source_color = vec3(0.878, 0.471, 0.220);
uniform float rim_power = 3.4;
uniform float atmosphere_intensity = 0.85;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 N = normalize(v_world_normal);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 L = normalize(sun_direction);

	float ndotv = clamp(dot(N, V), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, rim_power);
	// Softly feather all the way from the planet limb (ndotv ~ 0.48) out to zero at the outer boundary
	float outer_fade = pow(smoothstep(0.03, 0.48, ndotv), 2.0);

	float ndotl = dot(N, L);
	float sun_mask = smoothstep(-0.28, 0.45, ndotl);
	float terminator = exp(-pow((ndotl + 0.02) * 5.0, 2.0));

	vec3 scatter = mix(color_atmosphere, color_sunset, terminator * 0.65);
	float energy = rim * outer_fade * sun_mask * (atmosphere_intensity * 1.35);

	ALBEDO = clamp(scatter * energy, vec3(0.0), vec3(0.85));
	ALPHA = clamp(energy, 0.0, 0.85);
}
