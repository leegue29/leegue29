shader_type canvas_item;
// 보스 부위 움직임: 그림 한 장에서 부위(목·팔·꼬리·날개…)를 관절 기준으로 휘게 함.
// 부위마다 관절(pivot)→끝(tip) 선분 + 반지름으로 영역을 잡고, 관절에서 멀수록 더 많이 돌림.
// 값은 BossRig(scripts/enemies/boss_rig.gd)가 config/boss_rigs.json을 읽어 프레임마다 넣음.

const int MAX_PARTS = 6;
uniform vec2 tex_size = vec2(160.0, 160.0);
uniform bool smooth_art = false;     // 고해상도 그림: 칸에 맞추지 않고 부드럽게
uniform int part_count = 0;
uniform vec4 part_seg[MAX_PARTS];    // pivot.xy, tip.xy (그림 픽셀)
uniform vec4 part_shape[MAX_PARTS];  // 반지름, 가장자리 부드러움, 돌리는 각(라디안), 물결 세기(라디안)
uniform vec4 part_wave[MAX_PARTS];   // 물결 위상(라디안), 길이당 위상(라디안/픽셀), 늘이기(1=그대로), 안 씀

uniform float rage = 0.0;            // 분노 모드 (0~1): 몸 둘레 불꽃 빛 (2026-12-06)
uniform vec4 glow_color : source_color = vec4(1.0, 0.3, 0.1, 1.0);

varying vec4 tint;   // modulate (번쩍임·색) — fragment의 COLOR에는 이미 그림 색이 곱해져 있어서 따로 받음

void vertex() {
	tint = COLOR;
}

vec2 rot(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void fragment() {
	vec2 p = UV * tex_size;
	vec2 disp = vec2(0.0);
	for (int i = 0; i < MAX_PARTS; i++) {
		if (i >= part_count) {
			break;
		}
		vec2 a = part_seg[i].xy;
		vec2 ab = part_seg[i].zw - a;
		float len2 = max(dot(ab, ab), 1.0);
		float t = clamp(dot(p - a, ab) / len2, 0.0, 1.0);
		float d = length(p - (a + ab * t));
		float r = part_shape[i].x;
		float m = 1.0 - smoothstep(r, r + part_shape[i].y, d);
		if (m <= 0.0) {
			continue;
		}
		float along = smoothstep(0.0, 0.45, t);   // 관절 근처는 거의 안 돌아서 이음새가 안 찢어짐
		float wave = part_shape[i].w * sin(part_wave[i].x - part_wave[i].y * t * sqrt(len2));
		float ang = (part_shape[i].z + wave * t) * along * m;
		vec2 q = rot(p - a, -ang);
		float st = mix(1.0, part_wave[i].z, along * m);   // 내밀기(목을 뻗기 등)
		disp += (a + q / st) - p;
	}
	vec2 src = p + disp;
	vec4 col = vec4(0.0);
	if (!(src.x < 0.0 || src.y < 0.0 || src.x >= tex_size.x || src.y >= tex_size.y)) {
		vec2 uv = (smooth_art ? src : floor(src) + 0.5) / tex_size;   // 픽셀 그림은 가장 가까운 칸
		col = texture(TEXTURE, uv) * tint;
	}
	if (rage > 0.0 && col.a < 0.5) {
		// 분노: 그림 바깥 2~10px(그림 픽셀)에 일렁이는 불꽃 테두리 (위쪽으로 더 길게)
		float best = 0.0;
		for (int r = 1; r <= 5; r++) {
			for (int k = 0; k < 8; k++) {
				float a = float(k) * 0.785398;
				vec2 o = vec2(cos(a), sin(a)) * float(r) * 2.0;
				o.y = o.y > 0.0 ? o.y * 1.6 : o.y * 0.6;   // 아래쪽(+y) 그림을 찾으면 위로 뻗는 불꽃
				vec2 q = smooth_art ? src + o : floor(src + o) + 0.5;
				if (q.x > 0.0 && q.y > 0.0 && q.x < tex_size.x && q.y < tex_size.y && texture(TEXTURE, q / tex_size).a > 0.5) {
					best = max(best, 1.0 - float(r - 1) / 5.0);
				}
			}
		}
		float flick = 0.65 + 0.35 * sin(TIME * 9.0 + floor(src.x / 3.0) * 1.7 + floor(src.y / 3.0) * 0.9);
		float g = best * flick * rage;
		if (g > 0.05) {
			vec3 c = mix(glow_color.rgb, vec3(1.0, 0.85, 0.4), best * best * 0.6);
			col = vec4(c * 1.3, min(1.0, g * 1.1)) * vec4(1.0, 1.0, 1.0, tint.a);
		}
	}
	COLOR = col;
}
