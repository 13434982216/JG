shader_type compute;
render_mode flow_control_prefer;
workgroup_size(8, 8, 1);
#include "res://urhox-libs/Rendering/TextureBaker/Shaders/BakeTexture.shaderinc"

// Four-point star spark: a sharp core with thin spikes, a smaller diagonal star and a soft two-layer glow.
// Bake: texture TextureBaker/Source/StarSparkCS.shader --name star-spark --size 128 --samples 2
vec4 star_spark(vec2 uv, float t)
{
    vec2 p = bake_centered(uv);
    float r = length(p);
    float px = bake_pixel();
    float core = bake_fill(sd_star(p, 0.92, 4.0, 3.4), px);
    vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.70710678;
    float diagonal = bake_fill(sd_star(q, 0.42, 4.0, 3.2), px) * 0.55;
    float glow = exp(-r * r * 12.0) * 0.95 + exp(-r * 4.0) * 0.3;
    float alpha = sat(max(max(core, diagonal), glow)) * bake_edge_fade(uv, 0.04);
    float heat = sat(core * 0.6 + exp(-r * r * 40.0));
    vec3 color = mix(vec3(1.0, 0.55, 0.16), vec3(1.0, 0.97, 0.9), heat);
    return vec4(color, alpha);
}

void compute() { BAKE_TEXTURE(star_spark); }
