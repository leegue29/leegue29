class_name ObjectPool
extends RefCounted
## 오브젝트 풀 (기획서 9-4). 층에 들어갈 때 미리 만들어 두고, 전투 중에는 꺼내 쓰고 돌려놓기만 한다.
## 풀에 넣는 노드는 activate()/deactivate() 를 가져야 한다.

var _free: Array[Node] = []
var _used: Array[Node] = []


func _init(parent: Node, factory: Callable, count: int) -> void:
	for i: int in count:
		var node: Node = factory.call()
		parent.add_child(node)
		node.call("deactivate")
		_free.append(node)


## 꺼내기. 비어 있으면 steal_oldest=true일 때 가장 오래된 것을 다시 씀, 아니면 null.
func acquire(steal_oldest: bool = false) -> Node:
	var node: Node = null
	if not _free.is_empty():
		node = _free.pop_back()
	elif steal_oldest and not _used.is_empty():
		node = _used.pop_front()
		node.call("deactivate")
	else:
		return null
	_used.append(node)
	return node


func release(node: Node) -> void:
	if _used.has(node):
		_used.erase(node)
		node.call("deactivate")
		_free.append(node)


func active_count() -> int:
	return _used.size()


func active_nodes() -> Array[Node]:
	return _used.duplicate()
