shader_type canvas_item;
// 장비 아이콘 등급 연출 (2026-11-30): S 대각선 빛줄기, SS 빛줄기 + 주황 테두리 빛, SSS 빛줄기 + 금빛 테두리 + 반짝이.
// 숫자는 UiKit.item_icon이 tuning item_shine에서 넣음.

uniform float sweep = 0.0;          // 빛줄기 세기 (0이면 없음)
uniform float sweep_speed = 0.5;    // 1초에 몇 번 지나가는지
uniform vec4 glow_color : source_color = vec4(1.0, 0.6, 0.2, 0.0);   // a = 테두리 빛 세기
uniform float sparkle = 0.0;        // 반짝이 세기

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 px = max(TEXTURE_PIXEL_SIZE, vec2(1.0 / 64.0));   // 큰 새 그림에서도 빛 테두리·반짝이 굵기가 예전과 비슷하게
	// 테두리 빛: 그림 바깥 1~2픽셀
	if (glow_color.a > 0.0 && c.a < 0.99) {
		float a = 0.0;
		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.7853982;
			vec2 d = vec2(cos(ang), sin(ang)) * px;
			a = max(a, texture(TEXTURE, UV + d).a);
			a = max(a, texture(TEXTURE, UV + d * 2.0).a * 0.5);
		}
		float pulse = 0.75 + 0.25 * sin(TIME * 3.0);
		// 빛을 그림 뒤에 깔음 (활시위처럼 가는 선이 끊기지 않게)
		c = vec4(mix(glow_color.rgb, c.rgb, c.a), max(c.a, a * glow_color.a * pulse));
	}
	// 대각선 빛줄기 (그림 위에서만)
	if (sweep > 0.0 && c.a > 0.5) {
		float t = fract(TIME * sweep_speed) * 2.6 - 0.8;
		float band = 1.0 - smoothstep(0.0, 0.12, abs((UV.x + UV.y) * 0.5 - t));
		c.rgb += vec3(band * sweep);
	}
	// 반짝이: 그림 위에서만, 칸마다 다른 때에 잠깐 밝은 둥근 점
	if (sparkle > 0.0 && c.a > 0.5) {
		vec2 cell = floor(UV / (px * 3.0));
		float h = hash(cell);
		float blink = step(0.985, h) * max(0.0, sin(TIME * 4.0 + h * 40.0));
		float dot_soft = 1.0 - smoothstep(0.15, 0.5, length(fract(UV / (px * 3.0)) - 0.5));
		c = mix(c, vec4(1.0, 0.95, 0.6, 1.0), blink * sparkle * dot_soft);
	}
	COLOR = c;
}
