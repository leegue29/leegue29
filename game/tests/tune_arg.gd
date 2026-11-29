class_name TuneArg
## 측정용: --tune=monsters.9.poison_touch=0.15 처럼 tuning 값 하나를 이번 실행에서만 바꿈 (파일은 안 바뀜)
## autoplay·playtest_check가 씀

static func apply(spec: String) -> void:
	var eq: int = spec.rfind("=")
	var keys: PackedStringArray = spec.substr(0, eq).split(".")
	var node: Variant = DataDB.get_tuning()
	for i: int in keys.size() - 1:
		node = node[int(keys[i])] if node is Array else node[keys[i]]
	var value: Variant = str_to_var(spec.substr(eq + 1))
	if node is Array:
		node[int(keys[-1])] = value
	else:
		node[keys[-1]] = value
	print("[Tune] %s = %s" % [spec.substr(0, eq), var_to_str(value)])
