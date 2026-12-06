class_name FixGame
extends Control
## The little repair games that pop up over the world: three timing games (wrench dial, plunger pumps, pipe cutter),
## a pipe-turning puzzle and a pressure gauge. Each one ends with a score from 0 to 1. The world keeps running
## behind it, so friends can see you working and the water keeps rising.

signal finished(score: float)
signal cancelled

const NAMES := {"wrench": "TIGHTEN IT UP", "plunger": "PLUNGE!", "cutter": "CUT THE OLD PIPE", "pipes": "FIT THE NEW PIPE", "pressure": "SET THE PRESSURE", "key": "BLEED THE RADIATOR", "roller": "ROLL ON THE PAINT"}
const HELP := {
	"wrench": "Click or press SPACE when the needle is in the green. Three good turns.",
	"plunger": "Click or press SPACE when the plunger hits the bottom. Six good pumps.",
	"cutter": "Click or press SPACE when the blade is over the line. Two clean cuts.",
	"pipes": "Click a tile to turn it. Join the pipe from the left to the right.",
	"key": "Click or press SPACE when the needle is in the green. Three quarter turns of the key.",
	"roller": "Click or press SPACE when the roller is on the stain. Three even strokes.",
	"pressure": "Hold SPACE or the mouse button to build pressure. Keep the needle in the green.",
}

var kind := ""
var sweet := 0.2
var hard := false
var _p := 0.0                # position 0..1 of the moving thing
var _dir := 1.0
var _speed := 1.0
var _zone := 0.5
var _hits := 0
var _need := 3
var _tries := 0
var _good := 0.0             # sum of accuracies
var _flash := 0.0
var _flash_colour := Color.WHITE
var _time := 0.0
# the pipe puzzle
var _tiles: Array = []       # [{type, rot}]
var _cols := 5
var _rows := 3
var _entry := 1
var _exit := 1
var _solved := false
# the pressure gauge
var _pressure := 0.2
var _inside := 0.0
var _vel := 0.0
var _done_at := -1.0


func start(new_kind: String, new_sweet: float, is_hard: bool) -> void:
	kind = new_kind
	sweet = new_sweet
	hard = is_hard
	_time = 0.0
	_hits = 0
	_tries = 0
	_good = 0.0
	_done_at = -1.0
	_solved = false
	_p = 0.0
	_dir = 1.0
	_flash = 0.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	_speed = (1.15 if hard else 0.9)
	match kind:
		"wrench", "key", "roller":
			_need = 3
		"plunger":
			_need = 6
			_speed = 1.5 if hard else 1.2
		"cutter":
			_need = 2
			_speed = 1.2 if hard else 0.95
		"pipes":
			_make_puzzle()
		"pressure":
			_pressure = 0.15
			_inside = 0.0
			_vel = 0.0
			_zone = randf_range(0.5, 0.75)
	if kind in ["wrench", "plunger", "cutter", "key", "roller"]:
		_zone = randf_range(0.3, 0.7)
	set_process(true)
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_flash = maxf(_flash - delta * 3.0, 0.0)
	if _done_at >= 0.0:
		if _time >= _done_at:
			visible = false
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			finished.emit(_final())
		queue_redraw()
		return
	match kind:
		"wrench", "plunger", "cutter", "key", "roller":
			_p += _dir * delta * _speed
			if _p > 1.0:
				_p = 1.0
				_dir = -1.0
			elif _p < 0.0:
				_p = 0.0
				_dir = 1.0
		"pressure":
			var holding := Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			var push := 1.1 if holding else -0.75
			_vel = lerpf(_vel, push, minf(delta * 4.0, 1.0))
			_pressure = clampf(_pressure + _vel * delta * 0.55 + sin(_time * 2.3) * delta * (0.09 if hard else 0.05), 0.0, 1.0)
			if absf(_pressure - _zone) <= sweet * 0.5:
				_inside += delta
				if _inside >= 3.5:
					_finish_soon()
			if _time > 22.0:
				_finish_soon()
	queue_redraw()


func _final() -> float:
	match kind:
		"pipes":
			return clampf(1.0 - maxf(_time - 8.0, 0.0) / 40.0, 0.5, 1.0)
		"pressure":
			return clampf(_inside / maxf(_time, 3.5) * 1.15, 0.35, 1.0)
		_:
			return clampf(_good / maxf(_tries, 1) * (float(_hits) / _need), 0.3, 1.0) if _hits >= _need else 0.3


func _finish_soon() -> void:
	_done_at = _time + 0.9
	_flash = 1.0
	_flash_colour = Color(0.4, 1.0, 0.5)


func _input(event: InputEvent) -> void:
	if not visible or _done_at >= 0.0:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		cancelled.emit()
		get_viewport().set_input_as_handled()
		return
	var act := false
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_E, KEY_ENTER]:
		act = true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		act = true
	if not act:
		return
	get_viewport().set_input_as_handled()
	match kind:
		"wrench", "plunger", "cutter", "key", "roller":
			_strike()
		"pipes":
			if event is InputEventMouseButton:
				_click_tile(event.position)
			elif kind == "pipes":
				pass


func _strike() -> void:
	_tries += 1
	var target := _zone if kind != "plunger" else 1.0
	var off := absf(_p - target)
	var half := sweet * 0.5 * (1.0 if kind != "plunger" else 0.7)
	if off <= half:
		_hits += 1
		_good += 1.0 - 0.5 * off / maxf(half, 0.001)
		_flash = 1.0
		_flash_colour = Color(0.4, 1.0, 0.5)
		if _hits >= _need:
			_finish_soon()
		elif kind != "plunger":
			_zone = randf_range(0.2, 0.8)
	else:
		_flash = 1.0
		_flash_colour = Color(1.0, 0.35, 0.3)


# ------------------------------------------------------------------ pipes

const N := 1
const E := 2
const S := 4
const W := 8


func _conn(tile: Dictionary) -> int:
	var base := (N | S) if tile.type == "straight" else ((N | E) if tile.type == "corner" else 0)
	var out := 0
	for dir in 4:
		if base & (1 << dir):
			out |= 1 << ((dir + int(tile.rot)) % 4)
	return out


func _make_puzzle() -> void:
	_cols = 5
	_rows = 3
	_tiles = []
	for i in _cols * _rows:
		_tiles.append({"type": ["empty", "straight", "corner"][randi() % 3], "rot": randi() % 4})
	_entry = randi() % _rows
	var row := _entry
	var path: Array = []
	var col := 0
	while col < _cols:
		path.append(Vector2i(col, row))
		var moves := randi() % 3
		if col < _cols - 1 and moves == 0 and row > 0 and not Vector2i(col, row - 1) in path:
			row -= 1
			continue
		if col < _cols - 1 and moves == 1 and row < _rows - 1 and not Vector2i(col, row + 1) in path:
			row += 1
			continue
		col += 1
	_exit = (path[-1] as Vector2i).y
	for i in path.size():
		var cell: Vector2i = path[i]
		var before: Vector2i = path[i - 1] if i > 0 else cell + Vector2i(-1, 0)
		var after: Vector2i = path[i + 1] if i < path.size() - 1 else cell + Vector2i(1, 0)
		var need := _bit(before - cell) | _bit(after - cell)
		var tile := {"type": "straight", "rot": 0}
		for t: String in ["straight", "corner"]:
			for r in 4:
				if _conn({"type": t, "rot": r}) == need:
					tile = {"type": t, "rot": r}
		# scramble, and make sure it starts unsolved
		tile.rot = (int(tile.rot) + 1 + randi() % 3) % 4
		_tiles[cell.y * _cols + cell.x] = tile
	if _check():
		(_tiles[(path[1] as Vector2i).y * _cols + (path[1] as Vector2i).x] as Dictionary).rot += 1


func _bit(d: Vector2i) -> int:
	if d == Vector2i(0, -1):
		return N
	if d == Vector2i(1, 0):
		return E
	if d == Vector2i(0, 1):
		return S
	return W


func _check() -> bool:
	var at := Vector2i(0, _entry)
	var came := W
	var steps := 0
	while steps < 30:
		steps += 1
		var tile: Dictionary = _tiles[at.y * _cols + at.x]
		var conn := _conn(tile)
		if not conn & came:
			return false
		var out := conn & ~came
		if out == 0:
			return false
		var next := at
		var arrive := 0
		match out:
			N:
				next += Vector2i(0, -1)
				arrive = S
			E:
				next += Vector2i(1, 0)
				arrive = W
			S:
				next += Vector2i(0, 1)
				arrive = N
			_:
				next += Vector2i(-1, 0)
				arrive = E
		if out == E and at.x == _cols - 1:
			return at.y == _exit
		if next.x < 0 or next.y < 0 or next.x >= _cols or next.y >= _rows:
			return false
		at = next
		came = arrive
	return false


func _grid_rect() -> Rect2:
	var tile := 84.0
	var size := Vector2(tile * _cols, tile * _rows)
	return Rect2((get_viewport_rect().size - size) * 0.5 + Vector2(0, 20), size)


func _click_tile(pos: Vector2) -> void:
	var rect := _grid_rect()
	if not rect.has_point(pos):
		return
	var tile := rect.size.x / _cols
	var cell := Vector2i(int((pos.x - rect.position.x) / tile), int((pos.y - rect.position.y) / tile))
	var t: Dictionary = _tiles[cell.y * _cols + cell.x]
	if t.type == "empty":
		return
	t.rot = (int(t.rot) + 1) % 4
	_flash = 0.4
	_flash_colour = Color(1, 1, 1)
	if _check():
		_solved = true
		_finish_soon()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if not visible:
		return
	var view := get_viewport_rect().size
	var panel := Rect2(view * 0.5 - Vector2(360, 230), Vector2(720, 460))
	draw_rect(Rect2(Vector2.ZERO, view), Color(0, 0, 0, 0.35))
	draw_rect(panel, Color(0.1, 0.12, 0.2, 0.94))
	draw_rect(panel, Color(1, 1, 1, 0.8), false, 3.0)
	var font := Ui.heading()
	var body := Ui.body(600)
	draw_string(font, panel.position + Vector2(0, 54), NAMES.get(kind, ""), HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 40, Color(1.0, 0.85, 0.3))
	draw_string(body, panel.position + Vector2(0, 90), HELP.get(kind, ""), HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 18, Color(0.85, 0.88, 0.95))
	draw_string(body, panel.position + Vector2(0, panel.size.y - 14), "ESC to step away", HORIZONTAL_ALIGNMENT_CENTER, panel.size.x, 15, Color(0.6, 0.65, 0.75))
	var mid := panel.position + Vector2(panel.size.x * 0.5, 270.0)
	match kind:
		"wrench", "key", "roller":
			_draw_dial(mid)
		"plunger":
			_draw_plunger(mid)
		"cutter":
			_draw_cutter(mid)
		"pipes":
			_draw_pipes()
		"pressure":
			_draw_pressure(mid)
	if _flash > 0.0:
		draw_rect(panel, Color(_flash_colour.r, _flash_colour.g, _flash_colour.b, _flash * 0.25))
	if kind in ["wrench", "plunger", "cutter", "key", "roller"]:
		for i in _need:
			var c := mid + Vector2((i - (_need - 1) * 0.5) * 34.0, 160.0)
			draw_circle(c, 11.0, Color(0.3, 1.0, 0.45) if i < _hits else Color(0.25, 0.28, 0.4))


func _draw_dial(mid: Vector2) -> void:
	var r := 120.0
	var a0 := deg_to_rad(-210.0)
	var span := deg_to_rad(240.0)
	draw_arc(mid, r, a0, a0 + span, 48, Color(0.3, 0.33, 0.45), 18.0)
	var zone_a := a0 + _zone * span
	var half := sweet * 0.5 * span
	draw_arc(mid, r, zone_a - half, zone_a + half, 20, Color(0.3, 0.9, 0.4), 18.0)
	var needle := a0 + _p * span
	draw_line(mid, mid + Vector2(cos(needle), sin(needle)) * (r + 8.0), Color(1.0, 0.45, 0.3), 6.0)
	draw_circle(mid, 14.0, Color(0.9, 0.9, 0.95))


func _draw_plunger(mid: Vector2) -> void:
	var top := mid - Vector2(0, 100)
	var bottom := mid + Vector2(0, 100)
	draw_rect(Rect2(mid.x - 60, top.y, 120, 200), Color(0.2, 0.3, 0.5, 0.6))
	draw_rect(Rect2(mid.x - 60, bottom.y - 22 - sweet * 100.0, 120, 22 + sweet * 100.0), Color(0.3, 0.9, 0.4, 0.45))
	var y := lerpf(top.y + 10.0, bottom.y - 10.0, _p)
	draw_rect(Rect2(mid.x - 4, top.y - 30, 8, y - top.y + 30), Color(0.6, 0.4, 0.2))
	draw_rect(Rect2(mid.x - 38, y - 8, 76, 16), Color(0.85, 0.2, 0.2))
	draw_rect(Rect2(mid.x - 24, y - 20, 48, 14), Color(0.85, 0.2, 0.2))


func _draw_cutter(mid: Vector2) -> void:
	var left := mid.x - 260.0
	draw_rect(Rect2(left, mid.y - 30, 520, 60), Color(0.85, 0.52, 0.28))
	draw_rect(Rect2(left, mid.y - 30, 520, 14), Color(1.0, 0.72, 0.45))
	var zx := left + _zone * 520.0
	draw_rect(Rect2(zx - sweet * 260.0, mid.y - 44, sweet * 520.0, 88), Color(0.3, 0.9, 0.4, 0.4))
	draw_line(Vector2(zx, mid.y - 44), Vector2(zx, mid.y + 44), Color(0.2, 1.0, 0.4), 3.0)
	var x := left + _p * 520.0
	draw_rect(Rect2(x - 4, mid.y - 60, 8, 120), Color(0.9, 0.9, 0.95))
	draw_colored_polygon(PackedVector2Array([Vector2(x - 14, mid.y - 70), Vector2(x + 14, mid.y - 70), Vector2(x, mid.y - 52)]), Color(0.9, 0.9, 0.95))


func _draw_pressure(mid: Vector2) -> void:
	var left := mid.x - 260.0
	draw_rect(Rect2(left, mid.y - 24, 520, 48), Color(0.2, 0.22, 0.34))
	draw_rect(Rect2(left + (_zone - sweet * 0.5) * 520.0, mid.y - 24, sweet * 520.0, 48), Color(0.3, 0.9, 0.4, 0.65))
	var x := left + _pressure * 520.0
	draw_rect(Rect2(x - 5, mid.y - 44, 10, 88), Color(1.0, 0.45, 0.3))
	draw_rect(Rect2(left, mid.y + 56, 520, 14), Color(0.2, 0.22, 0.34))
	draw_rect(Rect2(left, mid.y + 56, 520.0 * clampf(_inside / 3.5, 0.0, 1.0), 14), Color(0.3, 0.9, 0.4))
	draw_string(Ui.body(600), Vector2(left, mid.y + 100), "Hold steady for 3.5 seconds", HORIZONTAL_ALIGNMENT_LEFT, 520, 16, Color(0.8, 0.85, 0.95))


func _draw_pipes() -> void:
	var rect := _grid_rect()
	var tile := rect.size.x / _cols
	draw_rect(rect.grow(6), Color(0.07, 0.08, 0.14))
	for i in _tiles.size():
		var cell := Vector2i(i % _cols, i / _cols)
		var t: Dictionary = _tiles[i]
		var at := rect.position + Vector2(cell) * tile
		draw_rect(Rect2(at, Vector2(tile, tile)).grow(-2), Color(0.16, 0.18, 0.28))
		var centre := at + Vector2(tile, tile) * 0.5
		var conn := _conn(t)
		var colour := Color(0.3, 0.9, 0.5) if _solved else Color(0.85, 0.55, 0.3)
		if t.type == "empty":
			draw_circle(centre, 6.0, Color(0.25, 0.28, 0.4))
			continue
		for dir in 4:
			if conn & (1 << dir):
				var d := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)][dir] as Vector2
				draw_line(centre, centre + d * tile * 0.5, colour, 16.0)
		draw_circle(centre, 8.0, colour)
	# the source and the drain
	var source := rect.position + Vector2(-26, (_entry + 0.5) * tile)
	var drain := rect.position + Vector2(rect.size.x + 26, (_exit + 0.5) * tile)
	draw_line(source, source + Vector2(26, 0), Color(0.4, 0.75, 1.0), 16.0)
	draw_circle(source, 14.0, Color(0.4, 0.75, 1.0))
	draw_line(drain, drain - Vector2(26, 0), Color(0.7, 0.7, 0.75), 16.0)
	draw_circle(drain, 14.0, Color(0.7, 0.7, 0.75))
