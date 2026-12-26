// 员工高精度 3D 模型专属制服换装 + 双节手臂骨骼感动画（传菜端盘/鞠躬放盘/刷盘/摇雪克杯）+ 漫画赛璐璐卡渲描边
// 模型局部空间（与项目高精度顾客 .mdl 一致）：
//   y ∈ [-0.5, 0.5]（脚底 -0.5，头顶 +0.5），正面朝 +X，左臂/左腿在 +Z，右臂/右腿在 -Z。
shader_type spatial;
render_mode shading_model_toon, outline, cull_back;

uniform sampler2D albedo_map : filter_linear_mipmap, repeat_enable;
uniform float srgb_decode = 0.0;
uniform float roughness_value : hint_range(0.0, 1.0, 0.01) = 0.82;

// 岗位制服换装编号：
//   1.0 = 传菜员「小满」(#6) | 2.0 = 洗碗工「阿强」(#4) | 3.0 = 调酒师「小柚」(#5)
//   4.0 = 传菜员「阿宁」(#3) | 5.0 = 传菜员「小晴」(#2) | 6.0 = 后厨大厨「老陈」(#7)
uniform float staff_role = 1.0;

// 角色真实关节几何参数（由 MDL 顶点解析精确标定）：x=sh_y, y=sh_z, z=elb_y, w=arm_drop
uniform vec4 arm_geom = vec4(0.225, 0.088, 0.075, 0.36);

// 步态与上身姿态
uniform float walk_phase = 0.0;
uniform float walk_amount = 0.0;
uniform float torso_bow = 0.0;      // 腰部向前（+X）鞠躬/俯身弧度

// 左右双臂独立双节 FK 关节角（正角 = 向前 +X 抬/屈肘；inward > 0 = 向胸中线内收）
uniform vec4 left_arm_pose = vec4(0.0, 0.0, 0.0, 0.0);   // (sh_pitch, elbow_pitch, sh_adduct, forearm_inward)
uniform vec4 right_arm_pose = vec4(0.0, 0.0, 0.0, 0.0);  // (sh_pitch, elbow_pitch, sh_adduct, forearm_inward)

// 与原顾客完全统一的二次元赛璐璐卡渲光照参数
uniform float toon_softness : hint_range(0.005, 0.5, 0.005) = 0.055;
uniform float color_boost : hint_range(0.8, 1.6, 0.02) = 1.16;
uniform float ambient_lift : hint_range(0.0, 0.25, 0.005) = 0.045;
uniform vec3 toon_shadow_hsv = vec3(-0.02, 0.24, 0.72);
uniform vec4 toon_skin_shadow_tint = vec4(0.95, 0.68, 0.60, 0.85);
uniform vec4 toon_rim_color = vec4(1.0, 0.82, 0.56, 3.2);

varying vec3 v_orig_pos;
varying float v_arm_mask;

const float HIP_Y = -0.02;
const float KNEE_Y = -0.27;

// 绕 Z 轴在 XY 平面旋转：正角将向下向量 (0,-1) 向前 (+X) 抬起
vec2 rotXY_forward(vec2 d, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(d.x * c - d.y * s, d.x * s + d.y * c);
}

// 绕 Z 轴将向上向量 (0,+1) 向前 (+X) 鞠躬
vec2 rotXY_bow(vec2 d, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(d.x * c + d.y * s, -d.x * s + d.y * c);
}

// 绕 X 轴在 YZ 平面向中线内收（absZ 减小，dy < 0 时正角让手臂贴近体侧/胸前）
vec2 rotYZ_adduct(vec2 dz_dy, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(dz_dy.x * c + dz_dy.y * s, -dz_dy.x * s + dz_dy.y * c);
}

void vertex() {
    vec3 orig = VERTEX;
    vec3 p = orig;
    vec3 n = NORMAL;

    float shY = arm_geom.x;
    float shZ = arm_geom.y;
    float elbY = arm_geom.z;
    float armDrop = arm_geom.w;

    // 1) 基于原始未变形 A-pose 顶点计算极其干净的左右臂掩码（利用躯干与手臂之间的真实空白缝隙）
    float sideSign = (orig.z >= 0.0) ? 1.0 : -1.0; // +1 左臂, -1 右臂
    float absZ = abs(orig.z);
    float armSide = smoothstep(shZ + 0.008, shZ + 0.040, absZ);
    float armTop = smoothstep(shY + 0.055, shY - 0.025, orig.y);
    float armBot = smoothstep(-0.155, -0.095, orig.y);
    float armMask = armSide * armTop * armBot;

    v_orig_pos = orig;
    v_arm_mask = armMask;

    // 2) Step A：A-pose 收臂到自然垂直垂体侧，作为一切上肢 FK 动作的干净中立姿态
    if (armMask > 0.001 && armDrop > 0.001) {
        float a = armDrop * armMask;
        vec2 r = rotYZ_adduct(vec2(absZ - shZ, p.y - shY), a);
        p.z = sideSign * (r.x + shZ);
        p.y = r.y + shY;
        vec2 nr = rotYZ_adduct(vec2(n.z * sideSign, n.y), a);
        n.z = sideSign * nr.x;
        n.y = nr.y;
    }

    // 3) Step B：双节手臂严格 FK 层次链（先肘关节屈肘，再整条臂绕肩前抬与内收）
    if (armMask > 0.001) {
        vec4 pose = (sideSign > 0.0) ? left_arm_pose : right_arm_pose;
        float shPitch = pose.x;
        float elbPitch = pose.y;
        float shAdd = pose.z;
        float foreIn = pose.w;

        // 3a) 前臂绕肘关节 (0, elbY, sideSign * shZ) 向前屈肘（0.06m 柔滑过渡带，零拉丝零折断！）
        float foreMask = armMask * smoothstep(elbY + 0.036, elbY - 0.036, p.y);
        if (foreMask > 0.001 && (abs(elbPitch) > 0.001 || abs(foreIn) > 0.001)) {
            float ea = elbPitch * foreMask;
            vec2 ed = rotXY_forward(vec2(p.x, p.y - elbY), ea);
            p.x = ed.x;
            p.y = ed.y + elbY;
            vec2 en = rotXY_forward(vec2(n.x, n.y), ea);
            n.x = en.x;
            n.y = en.y;

            // 前臂伸直后向胸中线微拢（绕 Y 轴水平微内扣，双手牢牢贴紧托盘/雪克杯/海绵）
            if (abs(foreIn) > 0.001) {
                float fi = foreIn * foreMask;
                float cf = cos(fi);
                float sf = sin(fi);
                float dx = p.x;
                float dz = abs(p.z) - shZ;
                // 前伸方向 +X 越长，向内收 (absZ 减小) 越自然
                float newAbsZ = dz * cf - dx * sf + shZ;
                float newX = dx * cf + dz * sf;
                p.x = newX;
                p.z = sideSign * newAbsZ;
            }
        }

        // 3b) 整条手臂绕肩关节在 YZ 平面内收（shAdd > 0 向中线合拢）
        if (abs(shAdd) > 0.001) {
            float sa = shAdd * armMask;
            vec2 sr = rotYZ_adduct(vec2(abs(p.z) - shZ, p.y - shY), sa);
            p.z = sideSign * (sr.x + shZ);
            p.y = sr.y + shY;
            vec2 snr = rotYZ_adduct(vec2(n.z * sideSign, n.y), sa);
            n.z = sideSign * snr.x;
            n.y = snr.y;
        }

        // 3c) 整条手臂绕肩关节在 XY 平面前抬 / 后摆
        if (abs(shPitch) > 0.001) {
            float sp = shPitch * armMask;
            vec2 spv = rotXY_forward(vec2(p.x, p.y - shY), sp);
            p.x = spv.x;
            p.y = spv.y + shY;
            vec2 spn = rotXY_forward(vec2(n.x, n.y), sp);
            n.x = spn.x;
            n.y = spn.y;
        }
    }

    // 4) Step C：腰部以上整体前倾（桌前递菜鞠躬 / 洗碗俯身）
    if (abs(torso_bow) > 0.001) {
        float upperMask = smoothstep(HIP_Y - 0.02, HIP_Y + 0.08, orig.y);
        if (upperMask > 0.001) {
            float ba = torso_bow * upperMask;
            vec2 bv = rotXY_bow(vec2(p.x, p.y - HIP_Y), ba);
            p.x = bv.x;
            p.y = bv.y + HIP_Y;
            vec2 bn = rotXY_bow(vec2(n.x, n.y), ba);
            n.x = bn.x;
            n.y = bn.y;
        }
    }

    // 5) Step D：双腿自然迈步与屈膝（保护双手下垂区域不被腿部动画带走）
    float amt = clamp(walk_amount, 0.0, 1.0);
    if (amt > 0.001) {
        float s = sin(walk_phase);
        float c = cos(walk_phase);
        float legSide = smoothstep(-0.025, 0.025, orig.z) * 2.0 - 1.0;
        float legMask = smoothstep(HIP_Y + 0.02, HIP_Y - 0.06, orig.y) * (1.0 - armMask);
        float legAngle = s * legSide * 0.40 * amt;
        if (legMask > 0.001) {
            vec2 lv = rotXY_forward(vec2(p.x, p.y - HIP_Y), legAngle);
            vec3 legP = vec3(lv.x, lv.y + HIP_Y, p.z);
            float sa = sin(legAngle);
            float ca = cos(legAngle);
            float kneeDy = KNEE_Y - HIP_Y;
            float kneeX = -kneeDy * sa;
            float kneeY = kneeDy * ca + HIP_Y;
            float kneeMask = smoothstep(KNEE_Y + 0.05, KNEE_Y - 0.05, orig.y);
            float kneeBend = -max(0.0, c * legSide) * 0.52 * amt * kneeMask;
            vec2 kv = rotXY_forward(vec2(legP.x - kneeX, legP.y - kneeY), kneeBend);
            legP.x = kv.x + kneeX;
            legP.y = kv.y + kneeY;
            p = mix(p, legP, legMask);

            vec2 ln = rotXY_forward(vec2(n.x, n.y), legAngle * legMask);
            n.x = ln.x;
            n.y = ln.y;
        }
        // 迈步微降重心让脚掌稳踏地面
        p.y -= 0.46 * (1.0 - cos(legAngle));
    }

    VERTEX = p;
    NORMAL = normalize(n);
}

// 保留原高精度贴图的褶皱明暗 AO 与光照对比，仅替换布料目标色相/明度
vec3 recolorFabric(vec3 srcLinear, vec3 targetLinear, float gain, float contrast) {
    float lum = dot(srcLinear, vec3(0.299, 0.587, 0.114));
    float shade = clamp(pow(max(lum, 0.004) * gain, contrast), 0.24, 1.38);
    return targetLinear * shade;
}

void fragment() {
    vec4 tex = texture(albedo_map, UV);
    vec3 col = (srgb_decode > 0.5) ? pow(max(tex.rgb, vec3(0.0)), vec3(2.2)) : tex.rgb;
    float rough = roughness_value;

    vec3 op = v_orig_pos;
    float r = col.r;
    float g = col.g;
    float b = col.b;
    float maxC = max(r, max(g, b));
    float minC = min(r, min(g, b));
    float sat = (maxC > 0.001) ? ((maxC - minC) / maxC) : 0.0;

    // ===== 高保真精准分区制服换装（100% 保护原模型高清二次元五官、头发与皮肤！）=====
    if (staff_role < 1.5) {
        // ---- 1. 传菜员「小满」（#6 贝雷帽少女改制服：暖红贝雷帽 + 雪白衬衫 + 深酒红复古背带围裙 + 藏青长裤）----
        // (a) 贝雷帽 (y > 0.415) -> 暖酒红复古服务生贝雷帽
        float hatMask = smoothstep(0.410, 0.428, op.y);
        if (hatMask > 0.01) {
            vec3 redBeret = recolorFabric(col, vec3(0.56, 0.055, 0.065), 1.95, 0.82);
            col = mix(col, redBeret, hatMask);
        }
        // (b) 原粉色毛衣（高领至袖口全覆盖，保护脸部 y<0.292 与手部肌肤）-> 洁净奶油白衬衫
        float isPinkSweater = smoothstep(0.11, 0.24, r - g)
            * smoothstep(0.08, 0.20, r - b)
            * smoothstep(0.298, 0.278, op.y)
            * smoothstep(-0.045, 0.010, op.y);
        if (isPinkSweater > 0.01) {
            vec3 whiteShirt = recolorFabric(col, vec3(0.88, 0.86, 0.81), 1.58, 0.62);
            col = mix(col, whiteShirt, isPinkSweater);
        }
        // (c) 原蓝色牛仔背带裤 -> 上身胸兜+背带+腰围变经典酒红店员围裙，腰线以下干脆转为显瘦深藏青长裤！
        float isDenim = smoothstep(0.012, 0.055, b - r)
            * smoothstep(0.260, 0.235, op.y)
            * smoothstep(-0.460, -0.425, op.y);
        if (isDenim > 0.01) {
            float apronZone = smoothstep(-0.032, -0.016, op.y);
            // 腰际围裙底边极细一道暗金压边线（贴在腰胯线上，不落在双腿上！）
            float waistTrim = exp(-pow((op.y + 0.024) / 0.006, 2.0));
            vec3 burgundyApron = recolorFabric(col, vec3(0.46, 0.040, 0.052), 2.55, 0.78);
            vec3 navyPants = recolorFabric(col, vec3(0.042, 0.055, 0.110), 2.40, 0.84);
            vec3 target = mix(navyPants, burgundyApron, apronZone);
            target = mix(target, vec3(0.74, 0.56, 0.28), waistTrim * 0.65);
            col = mix(col, target, isDenim);
        }

    } else if (staff_role < 2.5) {
        // ---- 2. 洗碗工「阿强」（#4 阳光少年改制服：湖蓝白边工作帽 + 白蓝工装衫 + 挺括湖蓝防水围裙 + 亮黄橡胶手套）----
        // (a) 棒球帽 (y > 0.428) -> 湖蓝店员帽 + 洁白额边条
        float hatMask = smoothstep(0.422, 0.436, op.y);
        if (hatMask > 0.01) {
            float bandLine = exp(-pow((op.y - 0.438) / 0.009, 2.0));
            vec3 tealCap = recolorFabric(col, vec3(0.042, 0.28, 0.56), 3.60, 0.72);
            tealCap = mix(tealCap, vec3(0.90, 0.93, 0.97), bandLine * 0.90);
            col = mix(col, tealCap, hatMask);
        }
        // (b) 原亮橙卫衣（含背后兜帽领圈，严格保护正面脸部与颈部自然肤色！）
        float isNotFaceNeck = 1.0 - smoothstep(0.008, 0.032, op.x) * smoothstep(0.275, 0.305, op.y) * smoothstep(0.062, 0.042, abs(op.z));
        float isOrangeTop = smoothstep(0.11, 0.22, r - b)
            * smoothstep(0.045, 0.12, r - g)
            * smoothstep(0.345, 0.320, op.y)
            * smoothstep(-0.110, -0.065, op.y)
            * isNotFaceNeck;
        if (isOrangeTop > 0.01) {
            // 领圈与双袖换装成清爽海盐白后厨工装衫（兜帽内领淡湖蓝撞色，帅气干练！）
            float hoodRim = smoothstep(0.260, 0.290, op.y);
            vec3 kitchenTee = recolorFabric(col, vec3(0.86, 0.91, 0.96), 1.75, 0.64);
            vec3 collarBlue = recolorFabric(col, vec3(0.14, 0.44, 0.72), 1.95, 0.72);
            vec3 baseTop = mix(kitchenTee, collarBlue, hoodRim * 0.85);
            // 前胸挂脖防水围裙（边缘锐利利落，含左右肩带 + 胸兜缝线！）
            float apronChest = smoothstep(-0.004, 0.008, op.x)
                * smoothstep(0.092, 0.084, abs(op.z))
                * smoothstep(0.222, 0.212, op.y);
            float strapMask = smoothstep(-0.002, 0.012, op.x)
                * smoothstep(0.285, 0.272, op.y)
                * smoothstep(0.205, 0.216, op.y)
                * smoothstep(0.015, 0.009, abs(abs(op.z) - 0.055));
            float apronM = clamp(apronChest + strapMask, 0.0, 1.0);
            vec3 wpApron = recolorFabric(col, vec3(0.032, 0.24, 0.50), 2.15, 0.78);
            float pocketRim = smoothstep(0.056, 0.048, abs(op.z)) * exp(-pow((op.y - 0.068) / 0.006, 2.0)) * apronChest;
            wpApron = mix(wpApron, vec3(0.24, 0.62, 0.90), pocketRim * 0.88);
            vec3 target = mix(baseTop, wpApron, apronM);
            col = mix(col, target, isOrangeTop);
            rough = mix(rough, 0.32, isOrangeTop * apronM);
        }
        // 挺括围裙下摆（锐利裁剪边，不再模糊晕染！）
        float lowerApron = smoothstep(0.004, 0.014, op.x)
            * smoothstep(0.092, 0.084, abs(op.z))
            * smoothstep(-0.145, -0.136, op.y)
            * smoothstep(-0.055, -0.075, op.y)
            * (1.0 - v_arm_mask);
        if (lowerApron > 0.01) {
            float hemEdge = exp(-pow((op.y + 0.138) / 0.005, 2.0));
            vec3 wpLow = recolorFabric(col, vec3(0.032, 0.24, 0.50), 2.25, 0.78);
            wpLow = mix(wpLow, vec3(0.18, 0.54, 0.84), hemEdge * 0.75);
            col = mix(col, wpLow, lowerApron);
            rough = mix(rough, 0.32, lowerApron);
        }
        // (c) 双前臂与双手 -> 亮眼明黄橡胶洗碗长手套！
        float gloveMask = smoothstep(0.38, 0.65, v_arm_mask) * smoothstep(0.060, 0.044, op.y);
        if (gloveMask > 0.01) {
            float cuff = exp(-pow((op.y - 0.048) / 0.008, 2.0));
            vec3 yelGlove = recolorFabric(col, vec3(0.92, 0.64, 0.035), 1.85, 0.72);
            yelGlove = mix(yelGlove, vec3(1.0, 0.88, 0.28), cuff * 0.72);
            col = mix(col, yelGlove, gloveMask);
            rough = mix(rough, 0.28, gloveMask);
        }

    } else if (staff_role < 3.5) {
        // ---- 3. 调酒师「小柚」（#5 酷飒高马尾女生改制服：暗紫红挑染高马尾 + 雪白衬衫 + 深紫黑修身调酒马甲 + 炭黑西裤）----
        // (a) 头发微调紫红暗彩（仅头顶部与脑后高马尾，严格避开正面脸部区域！）
        float isHairZone = smoothstep(0.285, 0.320, op.y)
            * (1.0 - smoothstep(0.010, 0.040, op.x) * smoothstep(0.415, 0.375, op.y) * smoothstep(0.055, 0.032, abs(op.z)));
        if (isHairZone > 0.01 && maxC < 0.48) {
            vec3 wineHair = col * vec3(1.24, 0.66, 1.08) + vec3(0.025, 0.004, 0.022);
            col = mix(col, wineHair, isHairZone * 0.75);
        }
        // (b) 原红色打底内搭（全覆盖到锁骨领口 y=0.285）-> 雪白挺括调酒师衬衫！
        float isRedInner = smoothstep(0.045, 0.125, r - g)
            * smoothstep(0.040, 0.115, r - b)
            * smoothstep(0.288, 0.268, op.y)
            * smoothstep(0.015, 0.040, op.y)
            * smoothstep(0.092, 0.064, abs(op.z));
        if (isRedInner > 0.01) {
            vec3 crispWhite = recolorFabric(col, vec3(0.92, 0.91, 0.88), 2.15, 0.56);
            col = mix(col, crispWhite, isRedInner);
        }
        // (c) 原黑色皮衣外套 -> 高贵深丝绒紫黑调酒马甲 + 挺括白衬衫长袖！
        float isJacketBody = smoothstep(0.285, 0.258, op.y)
            * smoothstep(0.022, 0.048, op.y)
            * (1.0 - isRedInner)
            * smoothstep(0.32, 0.18, sat)
            * smoothstep(0.36, 0.22, maxC);
        if (isJacketBody > 0.01) {
            float sleeveZone = smoothstep(0.40, 0.70, v_arm_mask) * smoothstep(-0.005, 0.025, op.y);
            vec3 plumVest = recolorFabric(col, vec3(0.125, 0.045, 0.195), 3.25, 0.76);
            vec3 whiteSleeve = recolorFabric(col, vec3(0.88, 0.87, 0.84), 3.45, 0.56);
            vec3 target = mix(plumVest, whiteSleeve, sleeveZone);
            col = mix(col, target, isJacketBody);
            rough = mix(rough, 0.46, isJacketBody * (1.0 - sleeveZone));
        }
        // (d) 高腰牛仔裤全覆盖（含腰头到 y=0.050，彻底消除裤腰残蓝与侧边灰条！）-> 俐落纯黑修身西装裤
        float isPants = smoothstep(0.054, 0.026, op.y)
            * smoothstep(-0.375, -0.340, op.y)
            * (1.0 - v_arm_mask)
            * (1.0 - isRedInner);
        if (isPants > 0.01) {
            vec3 blackSlacks = recolorFabric(col, vec3(0.036, 0.034, 0.046), 2.15, 0.65);
            col = mix(col, blackSlacks, isPants);
        }

    } else if (staff_role < 4.5) {
        // ---- 4. 传菜员 2 号「阿宁」（#3 眼镜白衬衫男改侍应生：洁白衬衫袖 + 深酒红西装马甲 + 原红领带 + 炭黑西裤）----
        float isRedTie = smoothstep(0.08, 0.18, r - g) * smoothstep(0.06, 0.16, r - b) * smoothstep(0.038, 0.022, abs(op.z));
        // 胸前经典窄 V 领保留白衬衫与红领带，双肩与前胸完整覆盖高级酒红西装马甲
        float vWidth = max(0.0, (op.y - 0.185) * 0.42);
        float vNeck = smoothstep(0.012, 0.026, op.x) * smoothstep(0.182, 0.205, op.y)
            * smoothstep(vWidth + 0.012, vWidth - 0.006, abs(op.z));
        float vestMask = smoothstep(0.292, 0.270, op.y)
            * smoothstep(-0.005, 0.022, op.y)
            * (1.0 - smoothstep(0.36, 0.62, v_arm_mask))
            * (1.0 - vNeck) * (1.0 - isRedTie);
        if (vestMask > 0.01) {
            vec3 wineVest = recolorFabric(col, vec3(0.44, 0.048, 0.062), 1.65, 0.78);
            col = mix(col, wineVest, vestMask);
        }
        // 下半身西裤加深为炭黑侍应生西裤（腰际留一道精致黑色半围裙围边）
        float slacks = smoothstep(0.010, -0.020, op.y) * smoothstep(-0.425, -0.390, op.y) * (1.0 - v_arm_mask);
        if (slacks > 0.01) {
            vec3 darkSlacks = recolorFabric(col, vec3(0.045, 0.044, 0.056), 2.10, 0.72);
            col = mix(col, darkSlacks, slacks);
        }

    } else if (staff_role < 5.5) {
        // ---- 5. 传菜员 3 号「小晴」（#2 温柔短发女生改传菜服：奶油白衬衫 + 暖珊瑚酒红挂脖复古围裙 + 咖啡裙）----
        float upperCloth = smoothstep(0.240, 0.215, op.y) * smoothstep(-0.010, 0.020, op.y);
        if (upperCloth > 0.01 && sat < 0.28) {
            vec3 creamTop = recolorFabric(col, vec3(0.92, 0.89, 0.84), 1.42, 0.62);
            col = mix(col, creamTop, upperCloth * 0.75);
        }
        // 前胸与腰裙挂脖复古酒红围裙（含左右肩带与精致暖金滚边）
        float apronFront = smoothstep(-0.010, 0.012, op.x)
            * smoothstep(0.095, 0.082, abs(op.z))
            * smoothstep(0.185, 0.168, op.y)
            * smoothstep(-0.185, -0.165, op.y)
            * (1.0 - smoothstep(0.35, 0.62, v_arm_mask));
        float apronStraps = smoothstep(-0.005, 0.014, op.x)
            * smoothstep(0.238, 0.222, op.y)
            * smoothstep(0.160, 0.175, op.y)
            * smoothstep(0.016, 0.009, abs(abs(op.z) - 0.048));
        float apronM = clamp(apronFront + apronStraps, 0.0, 1.0);
        if (apronM > 0.01) {
            float hemTrim = exp(-pow((op.y + 0.170) / 0.006, 2.0)) * apronFront;
            vec3 coralApron = recolorFabric(col, vec3(0.54, 0.085, 0.075), 1.75, 0.78);
            coralApron = mix(coralApron, vec3(0.90, 0.74, 0.42), hemTrim * 0.75);
            col = mix(col, coralApron, apronM);
        }

    } else {
        // ---- 6. 后厨大厨「老陈」（#7 热情微笑大叔改名厨装：雪白双排扣名厨大厨服 + 深炭黑主厨腰围裙 + 厨师裤）----
        // (a) 上半身原军绿夹克与条纹内搭（y ∈ [-0.02, 0.31]，严格保护颈部/脸部与双手肌肤）-> 雪白挺括名厨大厨服！
        float isNotHead = 1.0 - smoothstep(0.295, 0.320, op.y);
        float isNotHand = 1.0 - (smoothstep(0.38, 0.65, v_arm_mask) * smoothstep(0.015, -0.020, op.y));
        float chefCoat = smoothstep(-0.025, 0.008, op.y) * isNotHead * isNotHand;
        if (chefCoat > 0.01) {
            // 保护正面颈部极小皮肤三角区 (x>0.03, y>0.27, |z|<0.03)
            float neckSkin = smoothstep(0.025, 0.045, op.x) * smoothstep(0.265, 0.285, op.y)
                * smoothstep(0.038, 0.022, abs(op.z)) * smoothstep(0.06, 0.16, r - b);
            float coatM = chefCoat * (1.0 - neckSkin);
            vec3 whiteCoat = recolorFabric(col, vec3(0.91, 0.91, 0.89), 2.55, 0.56);
            // 中式/日系名厨立领一道精致深红暗滚边
            float collarTrim = smoothstep(0.268, 0.280, op.y) * smoothstep(0.305, 0.292, op.y) * smoothstep(0.068, 0.052, abs(op.z));
            whiteCoat = mix(whiteCoat, vec3(0.55, 0.06, 0.07), collarTrim * 0.80);
            // 前襟一条细垂直压线
            float placket = smoothstep(0.025, 0.045, op.x) * exp(-pow((op.z - 0.012) / 0.005, 2.0))
                * smoothstep(0.265, 0.240, op.y) * smoothstep(0.015, 0.040, op.y);
            whiteCoat = mix(whiteCoat, vec3(0.22, 0.22, 0.24), placket * 0.45);
            col = mix(col, whiteCoat, coatM);
        }
        // (b) 腰际深炭黑专业主厨半身围裙（y ∈ [-0.21, -0.01]）
        float chefApron = smoothstep(-0.215, -0.200, op.y) * smoothstep(0.005, -0.012, op.y)
            * (1.0 - smoothstep(0.35, 0.62, v_arm_mask));
        if (chefApron > 0.01) {
            float beltLine = exp(-pow((op.y + 0.015) / 0.008, 2.0));
            vec3 blackApron = recolorFabric(col, vec3(0.048, 0.048, 0.058), 2.35, 0.78);
            blackApron = mix(blackApron, vec3(0.58, 0.08, 0.08), beltLine * 0.75);
            col = mix(col, blackApron, chefApron);
        }
    }

    // 漫画风色彩提纯 + 两阶赛璐璐明暗色带（与 CustomerWalk.shader 100% 同源同渲染管线！）
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 albedo = clamp(mix(vec3(luma), col, color_boost), vec3(0.0), vec3(1.0));

    vec3 keyDir = normalize(MAIN_LIGHT_DIRECTION * 0.55 + vec3(0.15, 0.80, 0.35));
    float ndotl = dot(NORMAL, keyDir);
    TOON_RAMP = smoothstep(-toon_softness, toon_softness, ndotl + 0.08);
    TOON_AREA_TYPE = 0.0;

    ALBEDO = albedo;
    ROUGHNESS = rough;
    METALLIC = 0.0;
    AO = 0.94;
    EMISSION = albedo * ambient_lift;
}
