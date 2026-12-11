shader_type sky;

// Baked Equirectangular Starscape Shader for Elite Reimagined (Forward+ & WebGL2)
// Replaces per-pixel 3D FBM nebulae + 3-layer hash starfield with a single texture fetch.
uniform sampler2D sky_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float witchspace_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec3 space_void_color : source_color = vec3(0.06, 0.015, 0.09);
uniform vec3 nebula_tint_violet : source_color = vec3(0.38, 0.08, 0.48);
uniform float nebula_intensity : hint_range(0.0, 1.0) = 0.45;
uniform bool fast_mode = false;

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec2 sky_uv = vec2(
		atan(dir.x, -dir.z) / 6.28318530718 + 0.5,
		acos(clamp(dir.y, -1.0, 1.0)) / 3.14159265359
	);
	vec3 col = texture(sky_tex, sky_uv).rgb * 1.4;
	if (witchspace_mix > 0.001) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 w_col = mix(space_void_color, nebula_tint_violet, clamp(lum * 3.5, 0.0, 1.0)) * (0.55 + nebula_intensity) + col * 0.65;
		col = mix(col, w_col, witchspace_mix);
	}
	COLOR = min(col, vec3(0.48));
}
