class_name FlipWatch
extends Node
## Finds mirrored nodes that turn over from one frame to the next and straight back: on
## screen that is a flicker. `found` holds their names. Used by every played stage.

var found := {}
var looked := 0

var _nodes: Array[Node3D] = []
var _was := {}
var _t := 0


func _ready() -> void:
	process_priority = 1000
	process_mode = PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if _t % 30 == 0:
		_nodes.clear()
		_collect(get_tree().root)
	_t += 1
	var now := {}
	for n in _nodes:
		if not is_instance_valid(n) or not n.is_inside_tree() or not n.is_visible_in_tree():
			continue
		var b := n.global_basis
		var id := n.get_instance_id()
		var old: Array = _was.get(id, [])
		if old.size() == 2:
			looked += 1
			for axis in 3:
				if b[axis].dot(old[1][axis]) < 0.0 and old[1][axis].dot(old[0][axis]) < 0.0:
					var kind: String = n.get_script().get_global_name() if n.get_script() else n.get_class()
					found["%s under %s" % [kind, n.get_parent().name]] = true
		now[id] = [b] if old.is_empty() else [old[-1], b]
	_was = now


func _collect(n: Node) -> void:
	if n is Node3D and (n as Node3D).is_inside_tree() and (n as Node3D).global_basis.determinant() < 0.0:
		_nodes.append(n)
	for c in n.get_children():
		_collect(c)
