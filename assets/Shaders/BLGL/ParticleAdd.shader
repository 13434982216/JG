shader_type spatial;
render_mode shading_model_particle_unlit, blend_add, depth_draw_never, cull_disabled;

uniform sampler2D main_tex : source_color, filter_linear_mipmap;

void fragment() {
    vec4 color = texture(main_tex, UV) * COLOR;
    ALBEDO = color.rgb;
    ALPHA = color.a;
}
