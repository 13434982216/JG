// 飘落花瓣 / 柳叶粒子（柔和透明、轻微亮度增强）
shader_type spatial;
render_mode shading_model_particle_unlit, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D main_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float brightness = 0.85;

void fragment() {
    vec4 c = texture(main_tex, UV) * COLOR;
    ALBEDO = c.rgb * brightness;
    ALPHA = c.a;
}
