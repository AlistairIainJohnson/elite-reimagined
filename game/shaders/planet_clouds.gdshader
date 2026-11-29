shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform vec3 sun_direction = vec3(0.45, 0.18, 0.87);
uniform float planet_seed = 7.0;
uniform float cloud_coverage = 0.46;
uniform vec3 color_clouds : source_color = vec3(0.863, 0.894, 0.925);
uniform vec3 color_sunset : source_color = vec3(0.878, 0.471, 0.220);
uniform bool fast_mode = false;

varying vec3 v_local_pos;
varying vec3 v_world_normal;

float hash31(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float noise3d(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm4(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	mat3 rot = mat3(
		vec3(0.80, 0.60, 0.00),
		vec3(-0.48, 0.64, 0.60),
		vec3(0.36, -0.48, 0.80)
	);
	for (int i = 0; i < 4; i++) {
		v += a * noise3d(p);
		p = rot * p * 2.08 + vec3(11.3, 5.1, 17.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_pos = normalize(VERTEX);
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 dir = normalize(v_local_pos);
	vec3 seed_vec = vec3(
		fract(planet_seed * 0.137) * 29.0,
		fract(planet_seed * 0.293) * 31.0,
		fract(planet_seed * 0.419) * 37.0
	);

	// Latitude shear for swirling planetary trade-wind bands
	float swirl = dir.y * 1.4;
	vec3 band_p = vec3(
		dir.x * cos(swirl) - dir.z * sin(swirl),
		dir.y * 1.65,
		dir.x * sin(swirl) + dir.z * cos(swirl)
	);
	float density;
	if (fast_mode) {
		density = noise3d(band_p * 2.5 + seed_vec * 0.7);
	} else {
		float warp = fbm4(band_p * 2.6 + seed_vec * 0.7);
		density = fbm4(band_p * vec3(3.1, 4.8, 3.1) + seed_vec * 0.7 + vec3(warp * 0.85));
	}

	float thresh = 1.0 - cloud_coverage * 0.72;
	float alpha = smoothstep(thresh - 0.06, thresh + 0.18, density);

	vec3 L = normalize(sun_direction);
	vec3 N = normalize(v_world_normal);
	float ndotl = dot(N, L);

	float day_lit = smoothstep(-0.10, 0.30, ndotl);
	float terminator = exp(-pow((ndotl - 0.02) * 5.8, 2.0));
	vec3 col = color_clouds * (day_lit * 0.86 + 0.03);
	col += color_sunset * terminator * 0.28;

	ALBEDO = clamp(col, vec3(0.0), vec3(0.84));
	ALPHA = alpha * (0.18 + 0.74 * smoothstep(-0.22, 0.25, ndotl));
}
