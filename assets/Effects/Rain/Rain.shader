// Procedural rain streak: no image asset is needed.
shader_type spatial;
render_mode shading_model_particle_unlit, blend_add, depth_draw_never, cull_disabled;

uniform float rain_level = 0.0;

void fragment() {
    float u = (UV.x - 0.5) * 2.0;
    float streak = sin(UV.y * 3.14159265) * exp(-u * u * 3.0);
    ALBEDO = vec3(0.5, 0.62, 0.85) * rain_level * streak * COLOR.rgb;
    ALPHA = streak * COLOR.a;
}
