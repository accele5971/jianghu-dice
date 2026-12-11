## 角色小人 sprite sheet（art_contract「角色小人規格」）：每格 32×32（小型生物 16×16），
## 列 0–3 行走 下左右上（4 格）、4–7 攻擊 下左右上（4 格）、8 受擊（下左右上各 1 格）、9 待機 3 格＋倒地。
## 格子大小依 manifest（cell）或圖高 / 10 推得；錨點為腳底（預設格子底邊往上 1 px 的中點）。
extends RefCounted

const DIRS := {"down": 0, "left": 1, "right": 2, "up": 3}

var texture: Texture2D
var cell := 32
var fps_walk := 6.0
var fps_attack := 10.0
var anchor := Vector2(16, 31)
var _atlas := {}


func _init(tex: Texture2D, manifest: Dictionary = {}, id := "") -> void:
	texture = tex
	var entry = {}
	for holder in [manifest.get("sprites", {}), manifest.get("sheets", {}), manifest.get("files", {}), manifest]:
		if holder is Dictionary and holder.get(id) is Dictionary:
			entry = holder[id]
			break
		if holder is Dictionary and holder.get(id + ".png") is Dictionary:
			entry = holder[id + ".png"]
			break
	cell = int(entry.get("cell", 0))
	if cell <= 0:
		cell = int(tex.get_height() / 10) if tex.get_height() >= 10 else 32
	var f = entry.get("fps", manifest.get("fps", {}))
	if f is Dictionary:
		fps_walk = float(f.get("walk", fps_walk))
		fps_attack = float(f.get("attack", fps_attack))
	var a = entry.get("anchor", manifest.get("anchor", null))
	if a is Array and a.size() >= 2:
		anchor = Vector2(float(a[0]), float(a[1]))
	elif a is Dictionary:
		anchor = Vector2(float(a.get("x", cell / 2)), float(a.get("y", cell - 1)))
	else:
		anchor = Vector2(cell / 2, cell - 1)
	# manifest 的錨點以 32 格為準時，16 格的小型生物按比例換算
	if anchor.x >= cell or anchor.y >= cell:
		anchor = Vector2(cell / 2, cell - 1)


func columns() -> int:
	return int(texture.get_width() / cell)


func frame(row: int, col: int) -> Texture2D:
	var key := row * 100 + col
	if _atlas.has(key):
		return _atlas[key]
	var a := AtlasTexture.new()
	a.atlas = texture
	a.region = Rect2(col * cell, row * cell, cell, cell)
	_atlas[key] = a
	return a


func walk(dir: String, i: int) -> Texture2D:
	return frame(DIRS.get(dir, 0), i % 4)


func attack(dir: String, i: int) -> Texture2D:
	return frame(4 + DIRS.get(dir, 0), clampi(i, 0, 3))


func hurt(dir: String) -> Texture2D:
	return frame(8, DIRS.get(dir, 0))


func idle(i: int) -> Texture2D:
	return frame(9, i % 3)


func down() -> Texture2D:
	return frame(9, 3)
