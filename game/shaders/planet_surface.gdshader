shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 sun_direction = vec3(0.45, 0.18, 0.87);
uniform float planet_seed = 7.0;
uniform float sea_level = 0.48;
uniform float ice_cap_size = 0.22;
uniform float cloud_coverage = 0.46;
uniform float cloud_offset = 0.0;
uniform float city_lights_intensity = 1.0;
uniform bool fast_mode = false;

uniform vec3 color_deep_ocean : source_color = vec3(0.027, 0.118, 0.239);
uniform vec3 color_shallow_ocean : source_color = vec3(0.078, 0.325, 0.455);
uniform vec3 color_land : source_color = vec3(0.169, 0.416, 0.216);
uniform vec3 color_highland : source_color = vec3(0.490, 0.471, 0.267);
uniform vec3 color_mountain : source_color = vec3(0.357, 0.329, 0.294);
uniform vec3 color_ice : source_color = vec3(0.812, 0.863, 0.902);
uniform vec3 color_atmosphere : source_color = vec3(0.259, 0.659, 1.0);
uniform vec3 color_sunset : source_color = vec3(0.878, 0.471, 0.220);

varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

// Dave Hoskins 3D -> 1D hash (seamless across 3D sphere coordinates)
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

float fbm5(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	mat3 rot = mat3(
		vec3(0.80, 0.60, 0.00),
		vec3(-0.48, 0.64, 0.60),
		vec3(0.36, -0.48, 0.80)
	);
	for (int i = 0; i < 5; i++) {
		v += a * noise3d(p);
		p = rot * p * 2.03 + vec3(13.7, 7.3, 19.1);
		a *= 0.5;
	}
	return v;
}

float sample_elevation(vec3 dir, vec3 seed_vec) {
	vec3 q = dir * 2.4 + seed_vec;
	vec3 warp = vec3(
		fbm5(q + vec3(1.7, 9.2, 4.1)),
		fbm5(q + vec3(8.3, 2.8, 6.4)),
		fbm5(q + vec3(3.1, 5.7, 9.5))
	);
	float continents = fbm5(q + (warp - 0.5) * 1.45);
	float ridge_raw = 1.0 - abs(noise3d(dir * 9.5 + seed_vec * 1.7) * 2.0 - 1.0);
	float ridge = ridge_raw * ridge_raw * 0.18;
	return clamp(continents + ridge * smoothstep(sea_level - 0.04, sea_level + 0.16, continents), 0.0, 1.0);
}

void vertex() {
	v_local_pos = normalize(VERTEX);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 dir = normalize(v_local_pos);
	vec3 seed_vec = vec3(
		fract(planet_seed * 0.137) * 29.0,
		fract(planet_seed * 0.293) * 31.0,
		fract(planet_seed * 0.419) * 37.0
	);

	float elev;
	vec3 world_n;
	if (fast_mode) {
		vec3 q = dir * 2.4 + seed_vec;
		elev = clamp(noise3d(q) * 0.6 + noise3d(q * 2.5) * 0.4, 0.0, 1.0);
		world_n = normalize(v_world_normal);
	} else {
		elev = sample_elevation(dir, seed_vec);

		// Finite-difference slope for procedural terrain relief normals on land
		float eps = 0.014;
		vec3 up_ref = abs(dir.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
		vec3 t1 = normalize(cross(up_ref, dir));
		vec3 t2 = normalize(cross(dir, t1));

		float e1 = sample_elevation(normalize(dir + t1 * eps), seed_vec);
		float e2 = sample_elevation(normalize(dir + t2 * eps), seed_vec);

		float land_mask_bump = smoothstep(sea_level - 0.008, sea_level + 0.015, elev);
		float bump_strength = 2.6 * land_mask_bump;
		vec3 local_perturbed_n = normalize(dir - (t1 * (e1 - elev) + t2 * (e2 - elev)) / eps * (bump_strength * 0.05));
		world_n = normalize((MODEL_MATRIX * vec4(local_perturbed_n, 0.0)).xyz);
	}
	vec3 world_geom_n = normalize(v_world_normal);

	// Surface albedo across ocean depths, coastal shelves, lowlands, highlands, peaks, and polar caps
	float ocean_t = smoothstep(sea_level - 0.18, sea_level, elev);
	vec3 ocean_col = mix(color_deep_ocean, color_shallow_ocean, ocean_t);

	float land_h = clamp((elev - sea_level) / max(1.0 - sea_level, 0.05), 0.0, 1.0);
	float moisture = fast_mode ? noise3d(dir * 4.2 + seed_vec * 2.1) : fbm5(dir * 4.2 + seed_vec * 2.1);
	vec3 biome_land = mix(color_land, color_highland, smoothstep(0.18, 0.58, land_h + (0.5 - moisture) * 0.35));
	biome_land = mix(biome_land, color_mountain, smoothstep(0.55, 0.86, land_h));

	float land_mask = smoothstep(sea_level - 0.008, sea_level + 0.015, elev);
	vec3 albedo = mix(ocean_col, biome_land, land_mask);

	// Polar ice caps & high alpine snow
	float lat = abs(dir.y);
	float polar_noise = (fast_mode ? (noise3d(dir * 6.5 + seed_vec) - 0.5) : (fbm5(dir * 6.5 + seed_vec) - 0.5)) * 0.14;
	float ice_mask = smoothstep(1.0 - ice_cap_size - 0.06, 1.0 - ice_cap_size + 0.05, lat + polar_noise);
	float snow_peaks = smoothstep(0.76, 0.92, land_h) * land_mask;
	float combined_ice = clamp(max(ice_mask, snow_peaks), 0.0, 1.0);
	albedo = mix(albedo, color_ice, combined_ice);

	// Subtle cloud shadow projection onto surface
	vec3 cloud_p = vec3(
		dir.x * cos(cloud_offset) - dir.z * sin(cloud_offset),
		dir.y,
		dir.x * sin(cloud_offset) + dir.z * cos(cloud_offset)
	);
	float cloud_n = fast_mode ? noise3d(cloud_p * vec3(3.1, 4.8, 3.1) + seed_vec * 0.7) : fbm5(cloud_p * vec3(3.1, 4.8, 3.1) + seed_vec * 0.7);
	float shadow_thresh = 1.0 - cloud_coverage * 0.72;
	float cloud_shadow = smoothstep(shadow_thresh - 0.08, shadow_thresh + 0.14, cloud_n) * 0.28;

	// Sunlight & terminator scatter
	vec3 L = normalize(sun_direction);
	vec3 V = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	float ndotl = dot(world_n, L);
	float geom_ndotl = dot(world_geom_n, L);

	float diffuse = smoothstep(-0.04, 0.18, geom_ndotl) * max(ndotl, 0.02);
	float terminator = exp(-pow((geom_ndotl - 0.03) * 6.5, 2.0));
	vec3 lit = albedo * (diffuse * (1.0 - cloud_shadow) * 0.95 + 0.025);
	lit += color_sunset * terminator * (0.14 + 0.08 * land_mask);

	// Ocean solar specular glint (water only, suppressed on land & ice)
	vec3 H = normalize(L + V);
	float spec = pow(max(dot(world_geom_n, H), 0.0), 42.0);
	float water_mask = (1.0 - land_mask) * (1.0 - combined_ice);
	lit += vec3(0.85, 0.92, 1.0) * spec * water_mask * smoothstep(0.0, 0.22, geom_ndotl) * 0.42 * (1.0 - cloud_shadow);

	// Aerial perspective Fresnel haze on day limb
	float fresnel = pow(1.0 - max(dot(world_geom_n, V), 0.0), 3.0);
	lit += color_atmosphere * fresnel * smoothstep(-0.15, 0.5, geom_ndotl) * 0.26;

	// Night-side city lights clustered on inhabited lowland continents
	float night_mask = smoothstep(0.05, -0.22, geom_ndotl);
	float inhabitable = land_mask * (1.0 - combined_ice) * (1.0 - smoothstep(0.35, 0.75, land_h));
	float lights = 0.0;
	if (!fast_mode && city_lights_intensity > 0.01 && night_mask > 0.01 && inhabitable > 0.01) {
		float urban_cluster = smoothstep(0.56, 0.72, fbm5(dir * 12.0 + seed_vec * 3.1));
		float city_dots = smoothstep(0.68, 0.88, noise3d(dir * 68.0 + seed_vec * 5.0));
		lights = night_mask * inhabitable * urban_cluster * city_dots * city_lights_intensity;
	}
	lit += vec3(1.0, 0.72, 0.34) * lights * 0.65;

	// Enforce figure-ground luminance ceiling (<= 0.85 linear, never bloom)
	ALBEDO = clamp(lit, vec3(0.0), vec3(0.85));
}
