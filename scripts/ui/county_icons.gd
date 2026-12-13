extends RefCounted

## Small woodcut silhouettes on a 24-unit grid. Keep the caller's transform
## intact, especially on enlarged interaction marks and inventory cards.
var canvas: CanvasItem
var center: Vector2
var scale: float
var ink: Color
var cut := Color(0.065, 0.06, 0.055, 0.94)


func _init(target: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	canvas = target
	center = c
	scale = s
	ink = color


func _points(coords: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		pts.append(center + Vector2(coords[i], coords[i + 1]) * scale)
	return pts


func _fill(coords: Array, hollow := false) -> void:
	canvas.draw_colored_polygon(_points(coords), cut if hollow else ink)


func _line(coords: Array, width := 1.6, hollow := false) -> void:
	canvas.draw_polyline(_points(coords), cut if hollow else ink, width * scale, true)


func _oval(x: float, y: float, rx: float, ry: float, hollow := false) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var angle := TAU * i / 20.0
		pts.append(center + Vector2(cos(angle) * rx + x, sin(angle) * ry + y) * scale)
	canvas.draw_colored_polygon(pts, cut if hollow else ink)


func _steam(x: float, y: float) -> void:
	_line([x, y, x - 1, y - 2, x + 0.6, y - 4.4, x, y - 6.5], 1.45)


func draw(id: StringName) -> void:
	match id:
		&"letter":
			_fill([-10,-7, 10,-7, 10,7, -10,7])
			_line([-10,-6, 0,1, 10,-6], 1.45, true)
			_line([-9,7, -3,-0.5], 1.1, true)
			_line([9,7, 3,-0.5], 1.1, true)
		&"bus":
			_fill([-8,-7, -5,-10, 5,-10, 8,-7, 8,7, -8,7])
			_fill([-6,-5, 6,-5, 6,1, -6,1], true)
			for x in [-5,5]:
				_oval(x,4,1.5,1.5,true)
				_line([x,6, x,10], 3.0)
		&"planter":
			for y in [-4, 7]:
				_fill([-10,y, 10,y, 8,y+4, -8,y+4])
				for x in [-4,4]:
					_fill([x,y, x-4,y-3, x-5,y-6, x,y-3, x+4,y-6, x+3,y-2])
		&"book", &"reading":
			for side in [-1,1]:
				_fill([side,-5, side*5,-8, side*10,-8, side*10,5, side*5,5, side,8])
				if id == &"reading":
					for y in [-4, -1, 2]:
						_line([side*3,y+1, side*6,y, side*8,y], 1.2, true)
			_line([-11,7, -6,7, 0,10, 6,7, 11,7], 1.45)
		&"seed":
			_fill([-8,-10, 8,-10, 8,10, -8,10])
			_line([-8,-6, 8,-6], 1.6, true)
			_fill([-5,6, -4,0, 0,-3, 5,-3, 5,1, 2,5], true)
			_line([-5,6, 1,0], 1.4)
		&"crock":
			_fill([-8,-4, 8,-4, 10,1, 7,10, -7,10, -10,1])
			_line([-9,-6, 9,-6], 2.3)
			_oval(0,-8,5,2.6)
			_line([-9,0, 9,0], 1.5, true)
			_line([-8,5, 8,5], 1.5, true)
		&"sewing":
			_fill([-10,8, -10,5, 2,5, 2,-2, -5,-2, -5,1, -9,1, -9,-6, 7,-6, 7,5, 10,5, 10,8])
			_line([-7,0, -7,4], 1.4)
			_line([3,-10, 3,-5], 3.1)
			_oval(9,-2,1.5,4)
		&"salvage":
			_fill([-10,-9, 10,-9, 10,2, -10,2])
			for x in [-6,0,6]:
				_line([x,-7, x,0], 3.6, true)
				_line([x-1.6,-4, x+1.6,-4], 1.3)
			_line([-11,4, 11,4], 1.7)
			for x in [-8,8]:
				_line([x,4, x,10], 2.5)
		&"cloth":
			_fill([-10,-5, 0,-9, 10,-5, 0,0])
			for y in [-1,3]:
				_line([-10,y, 0,y+5, 10,y], 2.6)
		&"scrap":
			_fill([-10,2, -5,-9, -2,-5, 2,-6, 1,2, -3,5])
			_fill([-10,9, 0,5, 6,-9, 10,-5, 8,1, 10,7])
			_oval(5,4,2,2,true)
		&"wire":
			_oval(-2,0,8.5,8.5)
			_oval(-2,0,5.8,5.8,true)
			_oval(-2,0,3.9,3.9)
			_oval(-2,0,1.8,1.8,true)
			_line([3,-6, 9,4, 9,10], 1.8)
		&"curtain":
			_line([-11,-9, 11,-9], 2.3)
			_fill([-9,-7, -1,-7, -3,6, -9,9])
			_fill([9,-7, 1,-7, 3,6, 9,9])
			for x in [-5,5]:
				_line([x,-6, x*1.2,5], 1.3, true)
		&"quilt":
			_fill([-9,-9, 9,-9, 9,9, -9,9])
			for offset in [-6,6]:
				_line([offset,-9, -offset,3, offset/2.0,10], 1.5, true)
			_line([-9,-5, 9,-5], 1.45, true)
		&"satchel":
			_line([-7,-3, -3,-9, 3,-9, 7,-3], 2.1)
			_fill([-10,-4, 10,-4, 9,9, -9,9])
			_line([-9,0, 0,3, 9,0], 1.5, true)
			_line([0,0, 0,6], 2.8, true)
		&"lamp":
			_line([-5,-4, -4,-8, 0,-10, 4,-8, 5,-4], 1.7)
			_fill([-6,-4, 6,-4, 8,-1, -8,-1])
			_fill([-7,6, 7,6, 9,10, -9,10])
			for x in [-5,5]:
				_line([x,-2, x,7], 1.65)
			_oval(0,2,2.2,2.6)
		&"flour", &"millet":
			_fill([-5,-10, 0,-9, 5,-10, 3,-6, 7,-2, 9,6, 7,10, -7,10, -9,6, -7,-2, -3,-6])
			_line([-4,-6, 4,-6], 1.6, true)
			if id == &"flour":
				_line([0,8, 0,-3], 1.4, true)
				for y in [1, 5]:
					_line([-4,y-3, 0,y, 4,y-3], 1.6, true)
			else:
				for x in [-4, 0, 4]:
					_oval(x, 5, 1.35, 1.6, true)
					_oval(x * 0.65, 0.5, 1.2, 1.4, true)
		&"tea":
			_fill([-4,5, -4,-1, -1,-5, 9,-10, 8,-2, 4,4, 0,6])
			_fill([-7,4, -10,1, -11,-6, -7,-4, -5,-1])
			_line([-7,10, -3,5, 4,-3], 1.6)
			_line([-3,5, 4,-3], 1.3, true)
		&"kraut":
			_fill([-6,-8, 6,-8, 5,-5, 9,-2, 7,7, 4,10, -4,10, -7,7, -9,-2, -5,-5])
			_line([-7,-10, 7,-10], 1.6)
			_line([-6,-5, 6,-5], 1.6, true)
			_fill([0,-2, 4,2, 0,6, -4,2], true)
		&"tin":
			_fill([-9,-6, 9,-6, 9,7, 6,9, -6,9, -9,7])
			_oval(0, -6, 9, 3.5)
			_oval(0, -6, 7, 1.9, true)
			_fill([-7,2, -4,-1, 1,-1, 4,1, 7,-1, 7,5, 4,3, 1,5, -4,5], true)
			_oval(-4, 1.5, 0.85, 0.85)
		&"bread":
			_oval(0, 3, 10.7, 6)
			_oval(0, 0, 11, 6.8, true)
			_oval(0, -1.8, 10.5, 6)
			_line([-6,-2, -1,-5, 4,-4, 6,-1, 2,1, -2,0], 1.35, true)
		&"hot_tea":
			_line([4,0, 10,0, 10,5, 5,7], 2.0)
			_fill([-9,-2, 6,-2, 5,10, -8,10])
			_line([-10,-2, 7,-2], 1.8)
			_line([-9,0, 6,0], 1.4, true)
			_steam(-4,-4)
			_steam(1,-4)
		&"dumplings":
			for xy in [[-3,-4], [3,4]]:
				var x: int = xy[0]
				var y: int = xy[1]
				_fill([x-8,y+3, x-6,y-2, x-2,y-5, x+3,y-5, x+7,y-1, x+8,y+3, x+2,y+2, x-2,y+2])
				for dx in [-3, 0, 3]:
					_line([x+dx,y-4, x+dx+1,y-1], 1.3, true)
		&"porridge", &"noodles", &"stew":
			_fill([-10,0, 10,0, 8,5, 4,8, 4,10, -4,10, -4,8, -8,5])
			_oval(0, 0, 10, 3)
			_oval(0, 0, 8.5, 1.65, true)
			match id:
				&"porridge":
					_line([0,1, 9,-9], 2.0)
					_oval(0, 0, 3, 1.5)
					_steam(-4, -4)
				&"noodles":
					_line([-7,-6, 10,-11], 1.4)
					_line([-7,-5, 11,-7], 1.4)
					for x in [-5, -2, 1]:
						_line([x,-6, x-0.5,-3, x+1,1], 1.45)
				&"stew":
					_fill([-7,0, -6,-4, -2,-3, -1,0])
					_fill([0,0, 2,-2, 6,-3, 7,0])
					_steam(0,-4)
					_line([-9,2, -12,2], 2.5)
					_line([9,2, 12,2], 2.5)
