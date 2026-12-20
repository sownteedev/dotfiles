vec4 animation(vec2 uv) {
    float progress = umbriel_clamped_progress;
    float distance_from_center = abs(uv.x - 0.5);
    float edge = mix(-0.04, 0.56, progress);
    float reveal = 1.0 - smoothstep(edge - 0.035, edge + 0.035, distance_from_center);
    float opacity = smoothstep(0.0, 0.25, progress);
    return umbriel_sample(uv) * reveal * opacity;
}
