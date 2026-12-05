class_name Solids
extends RefCounted
## Solid rectangles on the ground (x/z), looked up through a grid. Groups can be removed again, which is how
## a house interior is built when a job starts and thrown away when it is done.

const CELL := 16.0

var _rects := {}          # id -> Rect2
var _groups := {}         # group -> Array of ids
var _grid := {}           # Vector2i -> Array of ids
var _next := 0


func add(rect: Rect2, group := "") -> int:
	var id := _next
	_next += 1
	_rects[id] = rect
	if not _groups.has(group):
		_groups[group] = []
	_groups[group].append(id)
	for cell in _cells(rect):
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(id)
	return id


func remove_group(group: String) -> void:
	for id: int in _groups.get(group, []):
		var rect: Rect2 = _rects[id]
		for cell in _cells(rect):
			if _grid.has(cell):
				_grid[cell].erase(id)
		_rects.erase(id)
	_groups.erase(group)


func _cells(rect: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cx in range(int(floor(rect.position.x / CELL)), int(floor(rect.end.x / CELL)) + 1):
		for cz in range(int(floor(rect.position.y / CELL)), int(floor(rect.end.y / CELL)) + 1):
			out.append(Vector2i(cx, cz))
	return out


func count() -> int:
	return _rects.size()


func near(p: Vector2, r: float) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var seen := {}
	for cx in range(int(floor((p.x - r) / CELL)), int(floor((p.x + r) / CELL)) + 1):
		for cz in range(int(floor((p.y - r) / CELL)), int(floor((p.y + r) / CELL)) + 1):
			for id: int in _grid.get(Vector2i(cx, cz), []):
				if not seen.has(id):
					seen[id] = true
					out.append(_rects[id])
	return out


## Is this point inside something solid?
func blocked(p: Vector2, r := 0.0) -> bool:
	for rect in near(p, r + 0.5):
		if Rect2(rect.position - Vector2(r, r), rect.size + Vector2(r, r) * 2.0).has_point(p):
			return true
	return false


## Pushes a circle out of anything solid; returns the corrected position and sets `hit` if it had to move.
func push_out(p: Vector2, r: float) -> Vector2:
	for rect in near(p, r + 1.0):
		var nearest := Vector2(clampf(p.x, rect.position.x, rect.end.x), clampf(p.y, rect.position.y, rect.end.y))
		var off := p - nearest
		var dist := off.length()
		if dist < r:
			if dist > 0.0001:
				p = nearest + off / dist * r
			else:
				var left := p.x - rect.position.x
				var right := rect.end.x - p.x
				var top := p.y - rect.position.y
				var bottom := rect.end.y - p.y
				var least := minf(minf(left, right), minf(top, bottom))
				if least == left:
					p.x = rect.position.x - r
				elif least == right:
					p.x = rect.end.x + r
				elif least == top:
					p.y = rect.position.y - r
				else:
					p.y = rect.end.y + r
	return p
