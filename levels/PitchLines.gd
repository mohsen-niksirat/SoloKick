extends RefCounted
## One opaque surface for the entire pitch. Vector2 coordinates map to world X/Z.
var surface := SurfaceTool.new()
var stroke: float

func build(width: float, length: float) -> ArrayMesh:
	var m := MatchRules.markings(length)
	stroke = m.stroke
	var w := width*0.5
	var l := length*0.5
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	_line(Vector2(-w,0),Vector2(w,0))
	_arc(Vector2.ZERO,m.circle,0,TAU,80)
	_dot(Vector2.ZERO)
	for end in [-1.0,1.0]:
		var z: float = end*l
		_line(Vector2(-w,z),Vector2(w,z))
		_line(Vector2(end*w,-l),Vector2(end*w,l))
		for box in [m.box,m.goal_area]:
			var x: float = box.x*0.5
			var edge: float = z-end*box.y
			_line(Vector2(-x,edge),Vector2(x,edge))
			for side in [-x,x]:
				_line(Vector2(side,z),Vector2(side,edge))
		var spot := Vector2(0,z-end*m.spot)
		_dot(spot)
		# Only draw the part of the exclusion circle outside the box.
		var spread := acos((m.box.y-m.spot)/m.arc)
		var facing: float = -end*PI*0.5
		_arc(spot,m.arc,facing-spread,facing+spread,32)
		for side in [-1.0,1.0]:
			var angle := atan2(-end,-side)
			_arc(Vector2(side*w,z),m.corner,angle-PI/4,angle+PI/4,12)
	return surface.commit()

func _triangle(a: Vector2,b: Vector2,c: Vector2) -> void:
	surface.add_vertex(Vector3(a.x,0,a.y))
	surface.add_vertex(Vector3(b.x,0,b.y))
	surface.add_vertex(Vector3(c.x,0,c.y))

func _line(a: Vector2,b: Vector2) -> void:
	var along := (b-a).normalized()*stroke*0.5
	var across := Vector2(-along.y,along.x)
	a -= along
	b += along
	_triangle(a-across,b-across,b+across)
	_triangle(a-across,b+across,a+across)

func _arc(center: Vector2,radius: float,start: float,finish: float,count: int) -> void:
	var inner := radius-stroke*0.5
	var outer := radius+stroke*0.5
	var u := Vector2.from_angle(start)
	for i in count:
		var v := Vector2.from_angle(lerpf(start,finish,float(i+1)/count))
		_triangle(center+u*inner,center+u*outer,center+v*outer)
		_triangle(center+u*inner,center+v*outer,center+v*inner)
		u = v

func _dot(center: Vector2) -> void:
	for i in 20:
		_triangle(center,center+Vector2.from_angle(TAU*i/20)*stroke*1.4,center+Vector2.from_angle(TAU*(i+1)/20)*stroke*1.4)
