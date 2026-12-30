shader_type canvas_item;
// 흑백으로 그린 공용 이펙트에 속성 색을 입힘 (2026-12-29). 그림의 밝기 = 뜨거움: 가장 밝은 심지만 희게 남고 나머지는 속성 색

uniform float core_from : hint_range(0.0, 1.0) = 0.86;   // 이 밝기부터 희어짐
uniform float core : hint_range(0.0, 1.0) = 0.75;       // 심지가 희어지는 세기
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 p = texture(TEXTURE, UV);
	vec3 body = tint.rgb * mix(0.65, 1.1, p.r);
	COLOR = vec4(mix(body, vec3(1.0), smoothstep(core_from, 1.0, p.r) * core), p.a * tint.a);
}
