// 顾客走路动画 + 二次元漫画赛璐璐卡渲与描边：
// 顾客是静态三视图模型（无骨骼），用顶点形变做摆腿、摆臂和坐姿；
// 描边 pass 复用同一段 vertex()，行走与坐下时轮廓线同步贴合不脱壳。
// 模型局部空间：y ∈ [-0.5, 0.5]（脚底 -0.5，头顶 +0.5），正面朝 +X，左右沿 Z 轴。
shader_type spatial;
render_mode shading_model_toon, outline, cull_back;

// 不声明 source_color：部分平台/压缩贴图路径下贴图可能没带 sRGB 标志，
// 由 srgb_decode 在贴图未标 sRGB 时手动做 sRGB→线性解码，避免校验报错且颜色正确。
uniform sampler2D albedo_map : filter_linear_mipmap, repeat_enable;
uniform float srgb_decode = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.85;
uniform float walk_phase = 0.0;
uniform float walk_amount = 0.0;
uniform float sit_amount = 0.0;
uniform float arm_drop = 0.0;
uniform float lean_table = 0.0;

// 漫画赛璐璐卡渲参数（贴合雨夜烧烤酒吧的暖光氛围与动漫画风 UI）
uniform float toon_softness : hint_range(0.005, 0.5, 0.005) = 0.055;
uniform float color_boost : hint_range(0.8, 1.6, 0.02) = 1.16;
uniform float ambient_lift : hint_range(0.0, 0.25, 0.005) = 0.045;
uniform vec3 toon_shadow_hsv = vec3(-0.02, 0.24, 0.72);
uniform vec4 toon_skin_shadow_tint = vec4(0.95, 0.68, 0.60, 0.85);
uniform vec4 toon_rim_color = vec4(1.0, 0.82, 0.56, 3.2);

const float HIP_Y = -0.02;
const float KNEE_Y = -0.27;
const float SHOULDER_Y = 0.27;

void vertex() {
    // A-pose 角色自然收臂（绕肩在 YZ 平面向体侧内收，避免站立/就座时双臂僵硬外张）
    float drop = clamp(arm_drop, 0.0, 0.65);
    if (drop > 0.001) {
        vec3 ap = VERTEX;
        float sideSign = (ap.z >= 0.0) ? 1.0 : -1.0;
        float absZ = abs(ap.z);
        float armSide = smoothstep(0.105, 0.145, absZ);
        float armY = smoothstep(SHOULDER_Y + 0.05, SHOULDER_Y - 0.02, ap.y)
            * smoothstep(-0.24, -0.10, ap.y);
        float mask = armSide * armY;
        if (mask > 0.001) {
            float a = drop * mask;
            float cd = cos(a);
            float sd = sin(a);
            float shZ = 0.105;
            float dz = absZ - shZ;
            float dy = ap.y - SHOULDER_Y;
            float newAbsZ = dz * cd + dy * sd + shZ;
            float newY = -dz * sd + dy * cd + SHOULDER_Y;
            VERTEX = vec3(ap.x, newY, sideSign * newAbsZ);
            float nAbsZ = NORMAL.z * sideSign;
            float newNZ = nAbsZ * cd + NORMAL.y * sd;
            float newNY = -nAbsZ * sd + NORMAL.y * cd;
            NORMAL = vec3(NORMAL.x, newNY, sideSign * newNZ);
        }
    }

    float amt = clamp(walk_amount, 0.0, 1.0);
    if (amt > 0.001) {
        vec3 p = VERTEX;
        float s = sin(walk_phase);
        float c = cos(walk_phase);

        // z > 0 为左腿 / 左臂，z < 0 为右腿 / 右臂；裆部平滑过渡避免撕裂
        float sideSign = smoothstep(-0.025, 0.025, p.z) * 2.0 - 1.0;

        // ---- 腿：绕髋关节前后摆动，膝盖在向前迈步时弯曲 ----
        float legMask = smoothstep(HIP_Y + 0.02, HIP_Y - 0.06, p.y);
        float legAngle = s * sideSign * 0.42 * amt; // 正角 = 向前（+X）
        float ca = cos(legAngle);
        float sa = sin(legAngle);
        float dy = p.y - HIP_Y;
        vec3 legP = vec3(
            p.x * ca - dy * sa,
            p.x * sa + dy * ca + HIP_Y,
            p.z
        );
        // 膝盖位置（随大腿一起摆动后的坐标）
        float kneeDy = KNEE_Y - HIP_Y;
        float kneeX = -kneeDy * sa;
        float kneeY = kneeDy * ca + HIP_Y;
        float kneeMask = smoothstep(KNEE_Y + 0.05, KNEE_Y - 0.05, p.y);
        float kneeBend = -max(0.0, c * sideSign) * 0.55 * amt * kneeMask;
        float cb = cos(kneeBend);
        float sb = sin(kneeBend);
        float kdx = legP.x - kneeX;
        float kdy = legP.y - kneeY;
        legP.x = kdx * cb - kdy * sb + kneeX;
        legP.y = kdx * sb + kdy * cb + kneeY;

        p = mix(p, legP, legMask);

        // ---- 手臂：肩部以下、身体两侧（|z| 较大）的顶点绕肩前后摆动 ----
        float armSideMask = smoothstep(0.105, 0.135, abs(p.z));
        float armYMask = smoothstep(SHOULDER_Y + 0.04, SHOULDER_Y - 0.02, p.y)
            * smoothstep(-0.22, -0.13, p.y);
        float armMask = armSideMask * armYMask;
        // 手臂与同侧腿反相：左腿向前时左臂向后（-X）
        float armAngle = -s * sideSign * 0.34 * amt;
        float aa = cos(armAngle);
        float ab = sin(armAngle);
        float ady = p.y - SHOULDER_Y;
        vec3 armP = vec3(
            p.x * aa - ady * ab,
            p.x * ab + ady * aa + SHOULDER_Y,
            p.z
        );
        p = mix(p, armP, armMask);

        // ---- 重心：迈步时腿绕髋旋转会抬脚，整体下沉相同高度让脚掌贴地 ----
        p.y -= 0.48 * (1.0 - cos(legAngle));

        VERTEX = p;

        // 同步旋转法线，避免摆动后明暗方向错位
        float na = legMask * legAngle + armMask * armAngle;
        float cna = cos(na);
        float sna = sin(na);
        NORMAL = vec3(NORMAL.x * cna - NORMAL.y * sna, NORMAL.x * sna + NORMAL.y * cna, NORMAL.z);
    }

    // 坐姿 + 伏案/双手趴桌：严格使用站姿坐标 baseP 分离「腿部」与「手臂/上半身」，
    // 两者互不串扰，绝不会把裤腿或裙摆误判成手臂扯到桌面上。
    float sit = clamp(sit_amount, 0.0, 1.0);
    if (sit > 0.001) {
        vec3 baseP = VERTEX;
        float sideSign = (baseP.z >= 0.0) ? 1.0 : -1.0;
        float absZ = abs(baseP.z);

        // 站姿下严格识别双臂（位于躯干/大腿外侧 |z| > 0.116，垂直涵盖从肩到最底端手指尖 -0.24）
        float armMask = smoothstep(0.116, 0.145, absZ)
            * smoothstep(-0.24, -0.18, baseP.y)
            * smoothstep(SHOULDER_Y + 0.05, SHOULDER_Y - 0.02, baseP.y);

        // 1) 下半身坐姿（严格排除双臂，避免垂落的手跟着大腿前弯）
        float legMask = smoothstep(HIP_Y + 0.02, HIP_Y - 0.06, baseP.y) * (1.0 - armMask);
        vec3 sp = baseP;
        vec3 sn = NORMAL;
        if (legMask > 0.001) {
            float hipAngle = 1.42 * sit;
            float ca = cos(hipAngle);
            float sa = sin(hipAngle);
            float dy = baseP.y - HIP_Y;
            vec3 legP = vec3(
                baseP.x * ca - dy * sa,
                baseP.x * sa + dy * ca + HIP_Y,
                baseP.z
            );
            float kneeDy = KNEE_Y - HIP_Y;
            float kneeX = -kneeDy * sa;
            float kneeY = kneeDy * ca + HIP_Y;
            float kneeMask = smoothstep(KNEE_Y + 0.05, KNEE_Y - 0.05, baseP.y);
            float kneeBend = -1.42 * sit * kneeMask;
            float cb = cos(kneeBend);
            float sb = sin(kneeBend);
            float kdx = legP.x - kneeX;
            float kdy = legP.y - kneeY;
            legP.x = kdx * cb - kdy * sb + kneeX;
            legP.y = kdx * sb + kdy * cb + kneeY;
            sp = mix(sp, legP, legMask);
            float lna = (hipAngle + kneeBend) * legMask;
            float cln = cos(lna);
            float sln = sin(lna);
            sn = vec3(sn.x * cln - sn.y * sln, sn.x * sln + sn.y * cln, sn.z);
        }

        // 2) 伏案 / 双手趴桌姿态（lean_table ∈ [0, 1]）：
        //    基于站姿 baseP 区分手臂与躯干，双臂前伸折肘收拢平贴桌面，上半身前倾，头部微仰对视好友
        float lean = clamp(lean_table, 0.0, 1.0) * sit;
        if (lean > 0.001) {
            vec3 tp = sp;
            vec3 tn = sn;

            // 2a) 双臂绕肩前抬至桌面齐平 + 肘以下前臂平铺向桌心合拢，双手稳稳趴在桌面上表面
            if (armMask > 0.001) {
                float raiseAng = 1.24 * lean * armMask;
                float cr = cos(raiseAng);
                float sr = sin(raiseAng);
                float dySh = baseP.y - SHOULDER_Y;
                vec3 ap = vec3(
                    baseP.x * cr - dySh * sr,
                    baseP.x * sr + dySh * cr + SHOULDER_Y,
                    baseP.z
                );
                // 肘关节（原始 y ≈ 0.08 绕肩旋转后的位置）
                float elDy = 0.08 - SHOULDER_Y;
                float elX = -elDy * sr;
                float elY = elDy * cr + SHOULDER_Y;
                float foreMask = smoothstep(0.10, 0.00, baseP.y) * armMask;
                if (foreMask > 0.001) {
                    float elAng = 0.24 * lean * foreMask;
                    float ce = cos(elAng);
                    float se = sin(elAng);
                    float edx = ap.x - elX;
                    float edy = ap.y - elY;
                    ap.x = edx * ce - edy * se + elX;
                    ap.y = edx * se + edy * ce + elY;
                    // 前臂与双手往桌心略微收拢，呈惬意趴桌姿
                    ap.z -= sideSign * 0.085 * lean * foreMask;
                }
                tp = mix(tp, ap, armMask);
                float ana = raiseAng + 0.24 * lean * foreMask;
                float can = cos(ana);
                float san = sin(ana);
                tn = vec3(tn.x * can - tn.y * san, tn.x * san + tn.y * can, tn.z);
            }

            // 2b) 上半身（站姿 baseP.y > HIP_Y）与已抬起的双臂一起绕髋部自然前倾俯身
            float torsoMask = max(smoothstep(HIP_Y - 0.02, HIP_Y + 0.09, baseP.y), armMask);
            if (torsoMask > 0.001) {
                float bendAng = -0.32 * lean * torsoMask;
                float cb = cos(bendAng);
                float sb = sin(bendAng);
                float dyHip = tp.y - HIP_Y;
                tp = vec3(
                    tp.x * cb - dyHip * sb,
                    tp.x * sb + dyHip * cb + HIP_Y,
                    tp.z
                );
                tn = vec3(tn.x * cb - tn.y * sb, tn.x * sb + tn.y * cb, tn.z);
            }

            // 2c) 头部绕颈部微幅回仰，自然看向同桌好友或桌上烧烤
            float headMask = smoothstep(0.30, 0.36, baseP.y) * (1.0 - armMask);
            if (headMask > 0.001) {
                float neckY = 0.31;
                float neckX = 0.32 * lean * (neckY - HIP_Y);
                float headAng = 0.22 * lean * headMask;
                float ch = cos(headAng);
                float sh = sin(headAng);
                float hdx = tp.x - neckX;
                float hdy = tp.y - neckY;
                tp.x = hdx * ch - hdy * sh + neckX;
                tp.y = hdx * sh + hdy * ch + neckY;
                tn = vec3(tn.x * ch - tn.y * sh, tn.x * sh + tn.y * ch, tn.z);
            }

            sp = tp;
            sn = tn;
        }

        VERTEX = sp;
        NORMAL = normalize(sn);
    }
}

void fragment() {
    vec3 albedo = texture(albedo_map, UV).rgb;
    if (srgb_decode > 0.5) {
        albedo = mix(albedo / 12.92, pow((albedo + vec3(0.055)) / 1.055, vec3(2.4)),
            step(vec3(0.04045), albedo));
    }
    // 漫画风色彩提纯：适度提升饱和度让人物色块在暖暗雨夜店里更鲜明通透
    float luma = dot(albedo, vec3(0.2126, 0.7152, 0.0722));
    albedo = clamp(mix(vec3(luma), albedo, color_boost), vec3(0.0), vec3(1.0));

    // 两阶赛璐璐明暗色带（按主光 + 顶部室内暖光方向综合，避免夜店室内脸部全暗）
    vec3 keyDir = normalize(MAIN_LIGHT_DIRECTION * 0.55 + vec3(0.15, 0.80, 0.35));
    float ndotl = dot(NORMAL, keyDir);
    TOON_RAMP = smoothstep(-toon_softness, toon_softness, ndotl + 0.08);
    TOON_AREA_TYPE = 0.0;

    ALBEDO = albedo;
    ROUGHNESS = roughness_value;
    METALLIC = 0.0;
    AO = 0.94;
    // 轻微暖色环境提亮，防止暗部死黑
    EMISSION = albedo * ambient_lift;
}
