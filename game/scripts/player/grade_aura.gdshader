shader_type canvas_item;
// 등급 오라 (기획서 2-2): 그림 바깥에 등급 색 빛. 그림에 가까울수록 진하고 멀수록 옅음.
// 그림 자체는 칠하지 않음 (앞의 진짜 그림이 덮음)

uniform vec4 aura_color : source_color = vec4(1.0);
uniform float radius = 3.0;   // 빛이 퍼지는 거리 (그림 픽셀 단위)

void fragment() {
	float a = 0.0;
	for (int i = 0; i < 12; i++) {
		float ang = float(i) * 0.5235988;
		vec2 d = vec2(cos(ang), sin(ang)) * TEXTURE_PIXEL_SIZE;
		a = max(a, texture(TEXTURE, UV + d).a);                       // 1픽셀: 진하게
		a = max(a, texture(TEXTURE, UV + d * radius * 0.6).a * 0.55);  // 중간
		a = max(a, texture(TEXTURE, UV + d * radius).a * 0.25);        // 바깥: 옅게
	}
	float inside = texture(TEXTURE, UV).a;
	COLOR = vec4(aura_color.rgb, a * (1.0 - inside) * aura_color.a);
}
