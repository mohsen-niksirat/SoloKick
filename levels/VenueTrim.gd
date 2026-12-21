extends Node3D
## Static architecture batched by material. No extra colliders or lights.
var blocks: Array[Transform3D] = []
var colors: Array[Color] = []
var strips: Array[Transform3D] = []
var glow: Array[Color] = []

func _block(pos: Vector3, dimensions: Vector3, tint: Color, lit := false) -> void:
	var t := Transform3D(Basis.from_scale(dimensions),pos)
	if lit:
		strips.append(t)
		glow.append(tint)
	else:
		blocks.append(t)
		colors.append(tint)

func _flush(parts: Array[Transform3D], paints: Array[Color], lit: bool) -> void:
	if parts.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if lit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = parts.size()
	for i in parts.size():
		mm.set_instance_transform(i,parts[i])
		mm.set_instance_color(i,paints[i])
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = mm
	batch.material_override = material
	batch.name = "Ribbon" if lit else "Architecture"
	add_child(batch)

func build(venue: int, w: float, l: float, tiers: int) -> void:
	var steel := Color("19293c")
	var slate := Color("364960")
	var ice := Color("dafffa")
	var accent: Color = [Color("bfff43"),Color("39dfef"),Color("ffd052")][venue]
	var half := w*0.5
	var end := l*0.5
	_block(Vector3(0,-0.65,0),Vector3(280,0.20,280),Color("1c3144"))
	_block(Vector3(0,-0.22,0),Vector3(w+26,0.38,l+22),steel)
	for side in [-1.0,1.0]:
		var team := Color("196dd8") if side < 0 else Color("d33750")
		var x: float = side * (half+0.46)
		_block(Vector3(x,0.08,0),Vector3(0.24,0.16,l),accent,true)
		if venue == 1:
			for j in range(9):
				var z := l*(j/8.0-0.5)
				_block(Vector3(x,1.35,z),Vector3(0.085,2.7,0.085),slate)
			_block(Vector3(x,2.7,0),Vector3(0.075,0.08,l),accent,true)
			for j in [-1,1]:
				var z: float = j*(end+1.5)
				_block(Vector3(x,4.0,z),Vector3(0.25,8.0,0.25),slate)
				_block(Vector3(x,8.0,z),Vector3(0.45,0.5,2.6),ice,true)
		elif venue == 0:
			for i in range(11):
				_block(Vector3(x,1.7,l*i/10.0-end),Vector3(0.09,3.4,0.10),steel)
			_block(Vector3(x,3.42,0),Vector3(0.10,0.10,l),accent,true)
			for i in range(7):
				var h := 3.8 + float((i*7+int(side)+3)%5)*1.6
				var z := (i-3)*9.0
				_block(Vector3(side*(half+18),h/2,z),Vector3(6,h,8),slate if i%2 else steel)
				for floor_id in range(1,int(h/2)):
					_block(Vector3(side*(half+14.95),floor_id*2,z),Vector3(0.1,0.3,5),Color("80b1ce"),true)
		elif venue == 2:
			var rear: float = side*(half+4.4+(tiers-1)*1.55)
			var roof := 3.8+(tiers-1)*0.85
			for i in range(7):
				_block(Vector3(rear,roof/2,(l-5)*(i/6.0-0.5)),Vector3(0.24,roof,0.24),slate)
			_block(Vector3(rear-side*1.4,roof,0),Vector3(4.8,0.32,l-2),steel)
			_block(Vector3(rear-side*3.84,roof,0),Vector3(0.10,0.22,l-2),ice,true)
			for k in 4:
				var z: float = side*(end+3.8+1.15*k)
				var h := 0.65+0.69*k
				_block(Vector3(0,h*0.5,z),Vector3(w+4,h,1.13),slate)
				for j in int(w+3):
					if j%9 == 0:
						continue
					var tint := team if (j+k)%4 else ice
					_block(Vector3(j-(w+2)*0.5,h+0.28,z),Vector3(0.58,0.56,0.54),tint)
					_block(Vector3(j-(w+2)*0.5,h+0.7,z),Vector3(0.28,0.28,0.28),Color("bc885d"))
			_block(Vector3(0,4.2,side*(end+7.7)),Vector3(w+4,0.26,0.18),accent,true)
		for s in [-1.0,1.0]:
			var z: float = side*(end+2.8)
			var width := half-3.1
			var center: float = s*(3.8+width*0.5)
			_block(Vector3(center,0.48,z),Vector3(width,0.96,0.18),steel)
			_block(Vector3(center,0.95,z),Vector3(width,0.06,0.19),accent,true)
			var label := Label3D.new()
			label.text = "///  SOLOKICK"
			label.font_size = 56
			label.pixel_size = 0.011
			label.outline_size = 0
			label.modulate = ice
			label.position = Vector3(center,0.47,z-side*0.11)
			label.rotation.y = PI if side > 0 else 0
			add_child(label)
	if venue!=1 and ResourceLoader.exists("res://assets/local_training/Seat.res"):
		var bench: Mesh = load("res://assets/local_training/Seat.res")
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		for side in [-1,1]:
			var seats := MeshInstance3D.new()
			seats.name = "BenchHome" if side<0 else "BenchAway"
			seats.mesh = bench
			seats.material_override = paint
			seats.rotation.y = -PI*0.5
			seats.position = Vector3(half+1.42,0.02,side*4.0)
			add_child(seats)
	_flush(blocks,colors,false)
	_flush(strips,glow,true)
