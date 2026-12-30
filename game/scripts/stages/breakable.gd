class_name Breakable
extends BeltActor
## 파괴 오브젝트 (기획서 4-1 '일반 전투: 파괴 오브젝트', 4-4 2층 '불타는 수레 파괴').
## 아군의 기본 공격으로 부숨 (적은 못 부숨, 스킬·AI는 노리지 않음). 수치·종류는 tuning breakables.
##  - crate / crate_iron / crate_gold (일반·중급·고급 상자): 부수면 금화 / 회복 / 포션. 등급이 높을수록 단단하고 많이 줌,
##    고급은 금화+포션을 늘 주고 반짝임. 그림은 tuning의 texture(닫힘)·open_texture(열림, 부술 때 잠깐 뜸)
##  - barrel(화약통): 부수면 터져서 주변 적에게 화염 피해
##  - cage(감옥 우리, 34층 포로 해방): 부수면 포로가 풀려나 파티 회복 (tuning floors.events)
##  - cart(불타는 수레, 2층): 부수기 전까지 곁의 아군·적에게 화상, 부수면 금화 (tuning floors.objects)
##  - snow_mound(눈더미, 28층 설원 위장 기습): 아군이 가까이 오면 숨은 몬스터가 튀어나옴, 먼저 부수면 금화
##  - nest(독침 둥지, 36층): 부수기 전까지 몇 초마다 몬스터가 기어 나옴, 부수면 금화
## 그림이 있으면 그림 + 움직이는 연출(_draw_live), 없으면 도형으로 그림.
## 층에 들어갈 때 미리 만들어 두고, 부서지면 숨기기만 함 (전투 중 만들거나 지우지 않음, CLAUDE.md 성능 규칙).

signal smashed(b: Breakable, attacker: Node2D)

var kind: String = "crate"
var cfg: Dictionary = {}
var extra: Dictionary = {}   # 층 오브젝트 설정 (tuning floors.objects의 그 줄): 눈더미·둥지의 거리·간격
var spawned: int = 0         # 둥지: 지금까지 기어 나온 수
var next_at: float = -1.0    # 둥지: 다음에 기어 나올 게임 시간 (-1 = 아직 안 정함)
var _shake: float = 0.0
var _stage: FloorStage
var _tex: Texture2D = null


func setup(stage: FloorStage, k: String, pos: Vector2) -> void:
	_stage = stage
	kind = k
	cfg = DataDB.get_tuning()["breakables"]["types"][k]
	position = pos
	max_hp = int(cfg.get("hits", 1))
	hp = max_hp
	var sz: Array = cfg.get("size", [24, 24])
	setup_body(Vector2(float(sz[0]), float(sz[1])), LAYER_ENEMY_HURT, 0)
	_shadow_size = Vector2(float(sz[0]) * 0.55, 4)
	_tex = stage.texture(String(cfg["texture"])) if cfg.has("texture") and ResourceLoader.exists(String(cfg["texture"])) else null


## 아군에게 한 대 맞음 (FloorStage.deal_hit). 부서지면 true
func take_hit(attacker: Node2D) -> bool:
	if is_dead:
		return false
	hp -= 1
	_shake = 0.15
	AudioBus.sfx("hit_light")
	if hp > 0:
		return false
	is_dead = true
	hurtbox.set_deferred("monitorable", false)
	visible = false
	smashed.emit(self, attacker)
	return true


## 맞지 않고 스스로 사라짐 (눈더미에서 몬스터가 튀어나옴). 보상 신호는 안 보냄
func burst() -> void:
	if is_dead:
		return
	is_dead = true
	hurtbox.set_deferred("monitorable", false)
	visible = false


func _process(delta: float) -> void:
	clock += delta
	_shake = maxf(0.0, _shake - delta)
	if body != null:
		body.position = Vector2(randf_range(-1.5, 1.5) if _shake > 0.0 else 0.0, -z)
	queue_redraw()


func _draw() -> void:
	var sz: Array = cfg.get("size", [24, 24])
	var w: float = float(sz[0])
	var h: float = float(sz[1])
	var off: Vector2 = body.position if body != null else Vector2.ZERO
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.35))
	draw_circle(Vector2.ZERO, w * 0.55, Color(0, 0, 0, 0.35))   # 그림자
	draw_set_transform(off, 0.0, Vector2.ONE)
	if _tex != null:   # 그림 (발밑 가운데가 원점, tuning texture — 상자는 prepare_chests.py, 나머지는 prepare_objects.py)
		var ts: Vector2 = HdArt.size_of(_tex)
		var tw: float = ts.x
		var th: float = ts.y
		HdArt.draw(self, _tex, Vector2(-tw / 2.0, -th))
		if bool(cfg.get("sparkle", false)):
			_draw_sparkles(tw, th)
		_draw_live(tw, th)
	elif kind == "cart":
		draw_rect(Rect2(-w / 2.0, -h * 0.75, w, h * 0.55), Color(0.45, 0.28, 0.14))   # 짐칸
		draw_rect(Rect2(-w / 2.0, -h * 0.75, w, h * 0.55), Color(0.25, 0.15, 0.08), false, 2.0)
		for wx: float in [-w * 0.3, w * 0.3]:   # 바퀴
			draw_circle(Vector2(wx, -h * 0.18), h * 0.18, Color(0.2, 0.14, 0.1))
		for i: int in 3:   # 불꽃
			var fh: float = 10.0 + 4.0 * sin(clock * (8.0 + i * 3.0) + i)
			draw_circle(Vector2(-w * 0.3 + i * w * 0.3, -h * 0.75 - fh * 0.4), 4.0 + i % 2, Color(1.0, 0.45 + 0.2 * i, 0.1, 0.85))
	elif kind == "cage":
		draw_rect(Rect2(-w / 2.0, -h, w, h), Color(0.12, 0.12, 0.16, 0.6))
		draw_circle(Vector2(0, -h * 0.55), 5.0, Color(0.85, 0.7, 0.55))   # 갇힌 사람 (그림이 없어 도형)
		draw_rect(Rect2(-5, -h * 0.45, 10, h * 0.45), Color(0.45, 0.4, 0.35))
		for i: int in 5:
			var bx: float = -w / 2.0 + w * float(i) / 4.0
			draw_line(Vector2(bx, -h), Vector2(bx, 0), Color(0.55, 0.58, 0.62), 2.0)
		draw_rect(Rect2(-w / 2.0, -h, w, 3), Color(0.4, 0.42, 0.46))
		draw_rect(Rect2(-w / 2.0, -3, w, 3), Color(0.4, 0.42, 0.46))
	elif kind == "snow_mound":   # 눈더미 (그림이 없어 도형): 둥근 눈 더미 + 가끔 깜빡이는 눈 두 개
		draw_set_transform(off, 0.0, Vector2(1.0, h / w * 1.6))
		draw_circle(Vector2(0, -w * 0.18), w * 0.5, Color(0.88, 0.92, 0.98))
		draw_set_transform(off, 0.0, Vector2.ONE)
		draw_circle(Vector2(-w * 0.18, -h * 0.75), 3.0, Color(1, 1, 1))
		if fmod(clock + position.x * 0.01, 3.0) > 2.6:   # 숨은 몬스터의 눈
			for ex: float in [-3.0, 3.0]:
				draw_circle(Vector2(ex + w * 0.08, -h * 0.45), 1.2, Color(0.9, 0.2, 0.2))
	elif kind == "nest":   # 독침 둥지 (그림이 없어 도형): 흙더미 + 구멍 3개
		draw_set_transform(off, 0.0, Vector2(1.0, h / w * 1.6))
		draw_circle(Vector2(0, -w * 0.18), w * 0.5, Color(0.42, 0.33, 0.22))
		draw_set_transform(off, 0.0, Vector2.ONE)
		for i: int in 3:
			draw_circle(Vector2((-0.25 + 0.25 * i) * w, -h * (0.5 + 0.15 * float(i % 2))), 2.5, Color(0.1, 0.07, 0.05))
		draw_circle(Vector2(0, -h * 0.9), 2.0 + sin(clock * 4.0), Color(0.55, 0.8, 0.3, 0.6))   # 독 기운
	elif kind == "barrel":
		draw_rect(Rect2(-w / 2.0, -h, w, h), Color(0.55, 0.22, 0.12))
		draw_rect(Rect2(-w / 2.0, -h * 0.8, w, 3), Color(0.25, 0.2, 0.18))
		draw_rect(Rect2(-w / 2.0, -h * 0.3, w, 3), Color(0.25, 0.2, 0.18))
		draw_rect(Rect2(-3, -h * 0.62, 6, 6), Color(1, 0.8, 0.2))   # 위험 표시
	else:
		draw_rect(Rect2(-w / 2.0, -h, w, h), Color(0.6, 0.42, 0.22))
		draw_rect(Rect2(-w / 2.0, -h, w, h), Color(0.35, 0.22, 0.1), false, 2.0)
		draw_line(Vector2(-w / 2.0, -h), Vector2(w / 2.0, 0), Color(0.35, 0.22, 0.1), 2.0)
		draw_line(Vector2(w / 2.0, -h), Vector2(-w / 2.0, 0), Color(0.35, 0.22, 0.1), 2.0)


## 그림 위에 겹치는 움직이는 연출: 수레 불꽃 일렁임, 눈더미 속 숨은 눈, 둥지 독 기운
func _draw_live(w: float, h: float) -> void:
	match kind:
		"cart":
			for i: int in 3:
				var fh: float = 3.0 + 2.0 * sin(clock * (8.0 + i * 3.0) + i)
				var p: Vector2 = Vector2((-0.22 + 0.22 * i) * w, -h * 0.72)
				draw_circle(p - Vector2(0, fh), 2.0 + float(i % 2), Color(1.0, 0.55 + 0.15 * i, 0.15, 0.75))
		"snow_mound":
			if fmod(clock + position.x * 0.01, 3.0) > 2.6:
				for ex: float in [-3.0, 3.0]:
					draw_circle(Vector2(ex + w * 0.08, -h * 0.45), 1.2, Color(0.9, 0.2, 0.2))
		"nest":
			draw_circle(Vector2(0, -h - 2.0), 2.0 + sin(clock * 4.0), Color(0.55, 0.8, 0.3, 0.6))


## 고급 상자 반짝임: 십자 모양 별 3개가 번갈아 깜빡임
func _draw_sparkles(w: float, h: float) -> void:
	for i: int in 3:
		var a: float = sin(clock * 3.0 + i * 2.1)
		if a <= 0.2:
			continue
		var p: Vector2 = Vector2((-0.35 + 0.35 * i) * w, -h * (0.55 + 0.3 * float(i % 2)))
		var r: float = 2.0 + 3.0 * a
		var c: Color = Color(1, 0.95, 0.6, a)
		draw_line(p - Vector2(r, 0), p + Vector2(r, 0), c, 1.0)
		draw_line(p - Vector2(0, r), p + Vector2(0, r), c, 1.0)
