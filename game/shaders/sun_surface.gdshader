shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 color_core : source_color = vec3(1.0, 0.992, 0.949);
uniform vec3 color_mid : source_color = vec3(1.0, 0.737, 0.212);
uniform vec3 color_dark : source_color = vec3(0.722, 0.204, 0.024);
uniform float star_seed = 7.0;
uniform float granulation_scale = 6.5;
uniform float turbulence_speed = 0.14;
uniform float hdr_peak_energy = 2.4;
uniform bool fast_mode = false;

varying vec3 v_obj_dir;
varying vec3 v_world_pos;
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

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);

	return mix(nxy0, nxy1, f.z);
}

float fbm3(vec3 p) {
	float v = 0.0;
	float amp = 0.5;
	vec3 shift = vec3(17.1, 31.7, 11.3);
	for (int i = 0; i < 4; i++) {
		v += amp * noise3d(p);
		p = p * 2.04 + shift;
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	v_obj_dir = normalize(VERTEX);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 dir = normalize(v_obj_dir);
	vec3 seed_off = vec3(star_seed * 3.17, star_seed * 1.93, star_seed * 5.41);
	float t = TIME * turbulence_speed;

	float filaments;
	if (fast_mode) {
		filaments = noise3d(dir * granulation_scale + seed_off + vec3(t * 0.35));
	} else {
		// Domain-warped convective boiling cells
		vec3 warp_coord = dir * (granulation_scale * 0.55) + seed_off + vec3(t * 0.65, -t * 0.42, t * 0.51);
		vec3 warp = vec3(
			fbm3(warp_coord),
			fbm3(warp_coord + vec3(5.2, 1.3, 8.7)),
			fbm3(warp_coord + vec3(2.8, 9.1, 3.4))
		);
		vec3 conv_coord = dir * granulation_scale + (warp - vec3(0.5)) * 2.2 + seed_off + vec3(0.0, t * 0.35, -t * 0.25);
		float granules = fbm3(conv_coord);

		// Higher-frequency bright convective plasma filaments & fine solar granulation
		float fine = noise3d(dir * (granulation_scale * 3.6) + warp * 2.8 + vec3(t * 0.9, t * 0.4, -t * 0.7));
		float micro = noise3d(dir * (granulation_scale * 8.0) - warp * 1.6 + vec3(-t * 0.5, t * 0.8, 0.0));
		filaments = clamp(granules * 0.50 + fine * 0.34 + micro * 0.16, 0.0, 1.0);
	}

	// Sparse active magnetic sunspot regions
	float spot_field = fast_mode ? noise3d(dir * 3.4 + seed_off * 1.3) : fbm3(dir * 3.4 + seed_off * 1.3 + vec3(t * 0.08));
	float sunspot_mask = smoothstep(0.28, 0.43, spot_field);

	// Astrophysical limb darkening (center hot/bright, limb molten orange/amber)
	vec3 N = normalize(v_world_normal);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndotv = clamp(dot(N, V), 0.0, 1.0);
	float limb = pow(ndotv, 0.42);

	// Sharp bright flare cells & dark intergranular lanes
	float cell_ridge = smoothstep(0.26, 0.78, filaments);
	float heat_intensity = clamp((limb * 0.64 + cell_ridge * 0.46 - 0.08) * mix(0.58, 1.0, sunspot_mask), 0.0, 1.0);

	vec3 col = mix(color_dark, color_mid, smoothstep(0.0, 0.50, heat_intensity));
	col = mix(col, color_core, smoothstep(0.48, 0.94, heat_intensity));

	// Chromospheric edge flare along curved stellar horizon
	float rim_flare = pow(1.0 - ndotv, 3.4) * (0.65 + 0.35 * filaments);
	col = mix(col, mix(color_mid, color_core, 0.6), clamp(rim_flare * 0.65, 0.0, 0.68));

	float energy = mix(0.65, hdr_peak_energy, heat_intensity) + rim_flare * 0.45;
	ALBEDO = col * energy;
}
