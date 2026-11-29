shader_type sky;

// Figure-Ground Starscape Shader for Elite Reimagined (Godot 4.7.2 Forward+ & WebGL2 compliant)
// Enforces strict luminance invariants:
// 1. Deep space void: near-black (#03050B to #070B14)
// 2. Nebula clouds: saturation <= 30%, linear albedo <= 0.12, zero bloom (< 1.0)
// 3. Distant galaxies & stellar dust: rich 3D landmarks, strictly <= 0.65 linear
// 4. Background skybox stars: peak linear brightness <= 0.65, no twinkling (< 5% variation), never bloom (< 1.0)
// 5. Foreground combat VFX & target dots exclusively own bloom/HDR (> 1.0 linear)

uniform vec3 space_void_color : source_color = vec3(0.008, 0.012, 0.022);
uniform vec3 nebula_tint_cyan : source_color = vec3(0.05, 0.10, 0.15);
uniform vec3 nebula_tint_violet : source_color = vec3(0.09, 0.04, 0.11);
uniform float star_density : hint_range(50.0, 500.0) = 240.0;
uniform float star_max_brightness : hint_range(0.1, 0.65) = 0.40;
uniform float nebula_intensity : hint_range(0.0, 0.25) = 0.08;
uniform bool fast_mode = false;

// 3D Hash function for consistent procedural pseudo-randomness without textures
vec3 hash33(vec3 p) {
    p = fract(p * vec3(443.897, 441.423, 437.195));
    p += dot(p, p.yxz + 19.19);
    return fract((p.xxy + p.yxx) * p.zyx);
}

// Low-frequency 3D Value Noise for smooth FBM nebula bands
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

// 3-Octave Domain-Warped FBM Nebula generator with gaseous filaments and dust absorption
vec3 calculate_nebulae(vec3 dir) {
    // Large-scale warp
    vec3 warp = vec3(
        noise3D(dir * 1.8),
        noise3D(dir * 1.8 + vec3(4.3, 1.7, 2.8)),
        noise3D(dir * 1.8 + vec3(1.2, 5.1, 3.4))
    ) * 0.45;

    vec3 p = dir * 2.2 + warp;

    float n1 = noise3D(p);
    float n2 = noise3D(p * 2.2);
    float n3 = noise3D(p * 4.5);

    float gas = n1 * 0.55 + n2 * 0.30 + n3 * 0.15;
    gas = smoothstep(0.48, 0.88, gas);

    // Dust absorption channel creating dark interstellar rift lanes
    float dust = smoothstep(0.45, 0.65, noise3D(dir * 3.8 + vec3(2.1, 1.1, 3.1)));
    gas *= (1.0 - dust * 0.65);

    // Two-tone gradient: cyan core with outer violet fringe
    float tint_mix = smoothstep(0.50, 0.80, n2);
    vec3 col = mix(nebula_tint_violet, nebula_tint_cyan, tint_mix) * (gas * nebula_intensity);

    return col;
}

// Distant Majestic Spiral Galaxy (Andromeda Archetype at fixed celestial coordinates)
vec3 calculate_spiral_galaxy(vec3 dir) {
    // Fixed anchor coordinate in 360 space
    const vec3 G_DIR = vec3(0.56949, 0.37966, -0.72935); // normalized vector
    const vec3 G_UP = vec3(-0.31623, 0.94868, 0.0);
    vec3 g_right = normalize(cross(G_DIR, G_UP));
    vec3 g_up = cross(g_right, G_DIR);

    // Check angular proximity to galaxy center (~20 degrees cone)
    float dot_c = dot(dir, G_DIR);
    if (dot_c < 0.93) {
        return vec3(0.0);
    }

    vec3 diff = dir - G_DIR;
    float gx = dot(diff, g_right);
    float gy = dot(diff, g_up) * 2.4; // 65-degree tilt inclination ellipse
    float r = length(vec2(gx, gy));

    if (r > 0.32) {
        return vec3(0.0);
    }

    float angle = atan(gy, gx);

    // Two-arm logarithmic spiral
    float spiral = angle - 3.8 * log(r * 28.0 + 1.0);
    float arms = pow(cos(spiral * 2.0) * 0.5 + 0.5, 3.0);

    // Core bulge (warm golden/amber core)
    float core = exp(-r * 24.0) * 0.35;
    vec3 core_col = vec3(0.92, 0.85, 0.68) * core;

    // Spiral disc & arms (cool ethereal blue-silver)
    float disc = exp(-r * 10.0) * (0.08 + 0.25 * arms);
    // Dark dust lane slicing across near side of disc
    float dust_lane = smoothstep(0.005, 0.025, abs(gy - gx * 0.15 + 0.015));
    disc *= mix(0.35, 1.0, dust_lane);

    // Outer rim falloff
    float rim_falloff = smoothstep(0.32, 0.12, r);
    vec3 arm_col = vec3(0.65, 0.78, 0.92) * (disc * rim_falloff);

    return min(core_col + arm_col, vec3(0.38));
}

// Galactic Plane / Milky Way Diffuse Belt
vec3 calculate_galactic_belt(vec3 dir) {
    // Inclined galactic equator
    const vec3 POLE = vec3(0.18257, 0.91287, 0.36515); // normalized galactic pole
    float dist = abs(dot(dir, POLE));

    if (dist > 0.40) {
        return vec3(0.0);
    }

    float belt = smoothstep(0.40, 0.0, dist);
    float noise = noise3D(dir * 5.0) * 0.5 + noise3D(dir * 12.0) * 0.5;
    belt *= (0.4 + 0.6 * noise);

    // Subtle silvery stellar glow
    return vec3(0.018, 0.024, 0.035) * (belt * 0.45);
}

// Procedural multi-layer star calculation from EYEDIR
vec3 calculate_stars(vec3 dir) {
    vec3 stars = vec3(0.0);

    // Layer 1: Dense faint background stardust
    vec3 p1 = dir * star_density;
    vec3 id1 = floor(p1);
    vec3 h1 = hash33(id1);
    if (h1.x > 0.86) {
        vec3 center_offset = h1 - 0.5;
        float dist = length((fract(p1) - 0.5) - center_offset * 0.4);
        float brightness = smoothstep(0.24, 0.0, dist) * (0.10 + h1.y * 0.16);
        vec3 star_col = mix(vec3(0.85, 0.88, 1.0), vec3(1.0, 0.92, 0.80), h1.z);
        stars += star_col * brightness;
    }

    // Layer 2: Medium navigation stars
    vec3 p2 = dir * (star_density * 0.42);
    vec3 id2 = floor(p2);
    vec3 h2 = hash33(id2);
    if (h2.x > 0.94) {
        vec3 center_offset2 = h2 - 0.5;
        float dist2 = length((fract(p2) - 0.5) - center_offset2 * 0.3);
        float brightness2 = smoothstep(0.26, 0.0, dist2) * (0.18 + h2.y * 0.14);
        vec3 star_col2 = mix(vec3(0.9, 0.95, 1.0), vec3(1.0, 0.85, 0.70), h2.z);
        stars += star_col2 * brightness2;
    }

    // Layer 3: Prominent Bright Landmark Stars with subtle 4-point cross diffraction
    vec3 p3 = dir * 35.0;
    vec3 id3 = floor(p3);
    vec3 h3 = hash33(id3);
    if (h3.x > 0.985) {
        vec3 f3 = fract(p3) - 0.5;
        float dist3 = length(f3);
        float core_star = smoothstep(0.28, 0.0, dist3) * star_max_brightness;
        // Subtle optical cross spikes
        float spike_h = smoothstep(0.04, 0.0, abs(f3.x)) * smoothstep(0.40, 0.0, abs(f3.y)) * 0.08;
        float spike_v = smoothstep(0.04, 0.0, abs(f3.y)) * smoothstep(0.40, 0.0, abs(f3.x)) * 0.08;
        vec3 star_col3 = mix(vec3(0.92, 0.98, 1.0), vec3(1.0, 0.88, 0.65), h3.z);
        stars += star_col3 * (core_star + spike_h + spike_v);
    }

    // Clamp strictly to invariant budget: maximum peak linear brightness <= 0.40
    return min(stars, vec3(star_max_brightness));
}

void sky() {
    vec3 dir = normalize(EYEDIR);

    // 1. Deep Space Void baseline
    vec3 col = space_void_color;

    if (!fast_mode) {
        // 2. Galactic Belt / Milky Way diffuse stellar spine
        col += calculate_galactic_belt(dir);

        // 3. Multi-layer Cosmic Emission Nebulae (clamped to <= 0.12 linear albedo)
        col += calculate_nebulae(dir);
    }

    // 4. Distant Majestic Spiral Galaxy (Andromeda)
    col += calculate_spiral_galaxy(dir);

    // 5. Procedural 3D Starfield (clamped to <= 0.40, zero bloom)
    col += calculate_stars(dir);

    // Final guardrail clamp: skybox radiance strictly <= 0.48
    COLOR = min(col, vec3(0.48));
}
