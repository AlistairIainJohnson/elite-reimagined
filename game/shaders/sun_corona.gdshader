shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 color_core : source_color = vec3(1.0, 0.992, 0.949);
uniform vec3 color_corona : source_color = vec3(1.0, 0.588, 0.141);
uniform float sun_radius = 1600.0;
uniform float corona_scale = 3.4;
uniform float corona_intensity = 1.15;
uniform float turbulence_speed = 0.14;
uniform float star_seed = 7.0;
uniform bool fast_mode = false;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));

	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * noise2d(p);
		p = p * 2.03 + vec2(13.7, 29.1);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float dist_to_cam = length(CAMERA_POSITION_WORLD - NODE_POSITION_WORLD);
	float safe_d = max(dist_to_cam, sun_radius * 1.02);
	float limb_world_r = sun_radius * safe_d / sqrt(max(safe_d * safe_d - sun_radius * sun_radius, 1.0));

	vec2 p_uv = (UV - vec2(0.5)) * 2.0;
	float r_uv = length(p_uv);
	vec2 p_world = p_uv * (sun_radius * corona_scale);
	float r_rel = length(p_world) / max(limb_world_r, 1.0);

	// Distance outward from photosphere limb
	float d_out = max(0.0, r_rel - 0.96);

	// Smoothly suppress center so front disk plasma granulation stays crisp and limb blends seamlessly
	float disk_mask = smoothstep(0.76, 1.08, r_rel);

	// 1. Inner chromospheric halo hugging the limb
	float inner_halo = exp(-d_out * 4.2) * 1.05;

	// 2. Seamless 360° radial coronal streamers flowing outward
	vec2 dir = normalize(p_uv + vec2(1e-5, 0.0));
	float t = TIME * turbulence_speed * 0.6;
	float streamers;
	if (fast_mode) {
		float sc = noise2d(dir * 3.4 + vec2(star_seed * 2.3) - dir * (d_out * 0.8 + t * 0.45));
		streamers = pow(clamp(sc, 0.0, 1.0), 1.35) * exp(-d_out * 2.0) * 1.2;
	} else {
		float stream_coarse = fbm2(dir * 3.4 + vec2(star_seed * 2.3) - dir * (d_out * 0.8 + t * 0.45));
		float stream_fine = fbm2(dir * 9.5 + vec2(star_seed * 5.1 + 7.4) - dir * (d_out * 1.4 + t * 0.9));
		streamers = pow(clamp(stream_coarse * 0.65 + stream_fine * 0.35, 0.0, 1.0), 1.35) * exp(-d_out * 2.0) * 1.2;
	}

	// 3. Wide diffuse starlight scatter
	float wide_scatter = exp(-d_out * 1.05) * 0.30;

	// 4. Subtle optical 4-point primary & 45-degree secondary diffraction spikes
	float spikes_primary = (exp(-abs(p_uv.y) * 26.0) + exp(-abs(p_uv.x) * 26.0)) * exp(-d_out * 1.45) * 0.32;
	vec2 p_rot = vec2(p_uv.x + p_uv.y, p_uv.x - p_uv.y) * 0.70710678;
	float spikes_secondary = (exp(-abs(p_rot.y) * 34.0) + exp(-abs(p_rot.x) * 34.0)) * exp(-d_out * 2.0) * 0.09;

	// Guarantee exact zero well inside quad boundaries (no hard square edges)
	float edge_fade = smoothstep(1.0, 0.50, r_uv);

	float total_glow = (inner_halo + streamers + wide_scatter + spikes_primary + spikes_secondary) * disk_mask * edge_fade * corona_intensity;

	vec3 glow_col = mix(mix(color_core, color_corona, 0.45), color_corona, smoothstep(0.0, 0.35, d_out));
	glow_col = mix(glow_col, color_corona * 0.78, smoothstep(0.45, 1.5, d_out));

	ALBEDO = glow_col * total_glow;
	ALPHA = clamp(total_glow, 0.0, 1.0);
}
