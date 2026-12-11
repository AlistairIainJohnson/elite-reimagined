extends SceneTree

## One-off offline baker for starscape.gdshader -> equirectangular PNG.
## Run: godot --path . -s tools/bake_starscape.gd

const WIDTH: int = 4096
const HEIGHT: int = 2048
const OUT_PATH: String = "res://assets/sky/starscape_4k.png"

const BAKE_SHADER := """
shader_type canvas_item;

uniform vec3 space_void_color = vec3(0.008, 0.012, 0.022);
uniform vec3 nebula_tint_cyan = vec3(0.05, 0.10, 0.15);
uniform vec3 nebula_tint_violet = vec3(0.09, 0.04, 0.11);
uniform float star_density = 240.0;
uniform float star_max_brightness = 0.40;
uniform float nebula_intensity = 0.08;

vec3 hash33(vec3 p) {
    p = fract(p * vec3(443.897, 441.423, 437.195));
    p += dot(p, p.yxz + 19.19);
    return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3D(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);

    float n000 = dot(hash33(i + vec3(0.0, 0.0, 0.0)) - 0.5, f - vec3(0.0, 0.0, 0.0));
    float n100 = dot(hash33(i + vec3(1.0, 0.0, 0.0)) - 0.5, f - vec3(1.0, 0.0, 0.0));
    float n010 = dot(hash33(i + vec3(0.0, 1.0, 0.0)) - 0.5, f - vec3(0.0, 1.0, 0.0));
    float n110 = dot(hash33(i + vec3(1.0, 1.0, 0.0)) - 0.5, f - vec3(1.0, 1.0, 0.0));
    float n001 = dot(hash33(i + vec3(0.0, 0.0, 1.0)) - 0.5, f - vec3(0.0, 0.0, 1.0));
    float n101 = dot(hash33(i + vec3(1.0, 0.0, 1.0)) - 0.5, f - vec3(1.0, 0.0, 1.0));
    float n011 = dot(hash33(i + vec3(0.0, 1.0, 1.0)) - 0.5, f - vec3(0.0, 1.0, 1.0));
    float n111 = dot(hash33(i + vec3(1.0, 1.0, 1.0)) - 0.5, f - vec3(1.0, 1.0, 1.0));

    return 0.5 + 0.5 * mix(
        mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
        mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
        f.z
    );
}

vec3 calculate_nebulae(vec3 dir) {
    vec3 warp = vec3(
        noise3D(dir * 1.8),
        noise3D(dir * 1.8 + vec3(4.3, 1.7, 2.8)),
        noise3D(dir * 1.8 + vec3(1.2, 5.1, 3.4))
    ) * 0.45;
    vec3 p = dir * 2.2 + warp;
    float n1 = noise3D(p);
    float n2 = noise3D(p * 2.2);
    float n3 = noise3D(p * 4.5);
    float gas = smoothstep(0.48, 0.88, n1 * 0.55 + n2 * 0.30 + n3 * 0.15);
    float dust = smoothstep(0.45, 0.65, noise3D(dir * 3.8 + vec3(2.1, 1.1, 3.1)));
    gas *= (1.0 - dust * 0.65);
    float tint_mix = smoothstep(0.50, 0.80, n2);
    return mix(nebula_tint_violet, nebula_tint_cyan, tint_mix) * (gas * nebula_intensity);
}

vec3 calculate_spiral_galaxy(vec3 dir) {
    const vec3 G_DIR = vec3(0.56949, 0.37966, -0.72935);
    const vec3 G_UP = vec3(-0.31623, 0.94868, 0.0);
    vec3 g_right = normalize(cross(G_DIR, G_UP));
    vec3 g_up = cross(g_right, G_DIR);
    if (dot(dir, G_DIR) < 0.93) return vec3(0.0);
    vec3 diff = dir - G_DIR;
    float gx = dot(diff, g_right);
    float gy = dot(diff, g_up) * 2.4;
    float r = length(vec2(gx, gy));
    if (r > 0.32) return vec3(0.0);
    float angle = atan(gy, gx);
    float spiral = angle - 3.8 * log(r * 28.0 + 1.0);
    float arms = pow(cos(spiral * 2.0) * 0.5 + 0.5, 3.0);
    vec3 core_col = vec3(0.92, 0.85, 0.68) * (exp(-r * 24.0) * 0.35);
    float disc = exp(-r * 10.0) * (0.08 + 0.25 * arms);
    float dust_lane = smoothstep(0.005, 0.025, abs(gy - gx * 0.15 + 0.015));
    disc *= mix(0.35, 1.0, dust_lane);
    float rim_falloff = smoothstep(0.32, 0.12, r);
    vec3 arm_col = vec3(0.65, 0.78, 0.92) * (disc * rim_falloff);
    return min(core_col + arm_col, vec3(0.38));
}

vec3 calculate_galactic_belt(vec3 dir) {
    const vec3 POLE = vec3(0.18257, 0.91287, 0.36515);
    float dist = abs(dot(dir, POLE));
    if (dist > 0.40) return vec3(0.0);
    float belt = smoothstep(0.40, 0.0, dist);
    float noise = noise3D(dir * 5.0) * 0.5 + noise3D(dir * 12.0) * 0.5;
    belt *= (0.4 + 0.6 * noise);
    return vec3(0.018, 0.024, 0.035) * (belt * 0.45);
}

vec3 calculate_stars(vec3 dir) {
    vec3 stars = vec3(0.0);
    vec3 p1 = dir * star_density;
    vec3 h1 = hash33(floor(p1));
    if (h1.x > 0.86) {
        float dist = length((fract(p1) - 0.5) - (h1 - 0.5) * 0.4);
        float brightness = smoothstep(0.24, 0.0, dist) * (0.10 + h1.y * 0.16);
        stars += mix(vec3(0.85, 0.88, 1.0), vec3(1.0, 0.92, 0.80), h1.z) * brightness;
    }
    vec3 p2 = dir * (star_density * 0.42);
    vec3 h2 = hash33(floor(p2));
    if (h2.x > 0.94) {
        float dist2 = length((fract(p2) - 0.5) - (h2 - 0.5) * 0.3);
        float brightness2 = smoothstep(0.26, 0.0, dist2) * (0.18 + h2.y * 0.14);
        stars += mix(vec3(0.9, 0.95, 1.0), vec3(1.0, 0.85, 0.70), h2.z) * brightness2;
    }
    vec3 p3 = dir * 35.0;
    vec3 h3 = hash33(floor(p3));
    if (h3.x > 0.985) {
        vec3 f3 = fract(p3) - 0.5;
        float core_star = smoothstep(0.28, 0.0, length(f3)) * star_max_brightness;
        float spike_h = smoothstep(0.04, 0.0, abs(f3.x)) * smoothstep(0.40, 0.0, abs(f3.y)) * 0.08;
        float spike_v = smoothstep(0.04, 0.0, abs(f3.y)) * smoothstep(0.40, 0.0, abs(f3.x)) * 0.08;
        stars += mix(vec3(0.92, 0.98, 1.0), vec3(1.0, 0.88, 0.65), h3.z) * (core_star + spike_h + spike_v);
    }
    return min(stars, vec3(star_max_brightness));
}

void fragment() {
    // Exact inverse of starscape_baked.gdshader spherical UV mapping
    float theta = (UV.x - 0.5) * 6.28318530718;
    float phi = UV.y * 3.14159265359;
    vec3 dir = normalize(vec3(sin(phi) * sin(theta), cos(phi), -sin(phi) * cos(theta)));

    vec3 col = space_void_color;
    col += calculate_galactic_belt(dir);
    col += calculate_nebulae(dir);
    col += calculate_spiral_galaxy(dir);
    col += calculate_stars(dir);
    col = min(col, vec3(0.48));
    COLOR = vec4(col, 1.0);
}
"""


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(WIDTH, HEIGHT)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.transparent_bg = false

	var rect := ColorRect.new()
	rect.size = Vector2(WIDTH, HEIGHT)
	var sh := Shader.new()
	sh.code = BAKE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	rect.material = mat
	vp.add_child(rect)
	root.add_child(vp)

	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

	var img: Image = vp.get_texture().get_image()
	var abs_out: String = ProjectSettings.globalize_path(OUT_PATH)
	var err: Error = img.save_png(abs_out)
	print("Baked starscape to %s (err=%d, size=%dx%d)" % [abs_out, err, img.get_width(), img.get_height()])
	quit(0 if err == OK else 1)
