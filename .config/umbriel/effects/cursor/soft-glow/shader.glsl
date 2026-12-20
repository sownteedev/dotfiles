const float GLOW_RADIUS_PX = 22.0;
const float GLOW_STRENGTH = 0.28;
const float PULSE_SPEED = 2.0;

vec4 cursor(vec2 uv) {
    vec4 native = umbriel_sample(uv);
    vec4 accent = umbriel_palette_count > 0 ? umbriel_palette_at(0.0) : vec4(0.25, 0.78, 0.65, 1.0);
    vec2 offset_px = (uv - umbriel_pointer) * umbriel_size;
    float distance_squared = dot(offset_px, offset_px);
    float pulse = 0.85 + 0.15 * sin(umbriel_time * PULSE_SPEED);
    float halo = exp(-distance_squared / (GLOW_RADIUS_PX * GLOW_RADIUS_PX)) * GLOW_STRENGTH * pulse;
    return vec4(mix(native.rgb, accent.rgb * native.a, halo), native.a);
}
