shader_type canvas_item;
// 보스 부위 움직임: 그림 한 장에서 부위(목·팔·꼬리·날개…)를 관절 기준으로 휘게 함.
// 부위마다 관절(pivot)→끝(tip) 선분 + 반지름으로 영역을 잡고, 관절에서 멀수록 더 많이 돌림.
// 값은 BossRig(scripts/enemies/boss_rig.gd)가 config/boss_rigs.json을 읽어 프레임마다 넣음.

const int MAX_PARTS = 6;
uniform vec2 tex_size = vec2(160.0, 160.0);
uniform int part_count = 0;
uniform vec4 part_seg[MAX_PARTS];    // pivot.xy, tip.xy (그림 픽셀)
uniform vec4 part_shape[MAX_PARTS];  // 반지름, 가장자리 부드러움, 돌리는 각(라디안), 물결 세기(라디안)
uniform vec4 part_wave[MAX_PARTS];   // 물결 위상(라디안), 길이당 위상(라디안/픽셀), 늘이기(1=그대로), 안 씀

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
	if (src.x < 0.0 || src.y < 0.0 || src.x >= tex_size.x || src.y >= tex_size.y) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = (floor(src) + 0.5) / tex_size;   // 픽셀 그림이라 가장 가까운 칸
		COLOR = texture(TEXTURE, uv) * tint;
	}
}
