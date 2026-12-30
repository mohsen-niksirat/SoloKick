extends RefCounted
## One indexed surface shared by both stands. UV.x selects the body part.
static func _part(st:SurfaceTool, centre:Vector3, dimensions:Vector3, tag:float) -> void:
	var box:=BoxMesh.new()
	box.size=dimensions
	var arrays:=box.get_mesh_arrays()
	for index in arrays[Mesh.ARRAY_INDEX]:
		st.set_normal(arrays[Mesh.ARRAY_NORMAL][index])
		st.set_uv(Vector2(tag,0))
		st.add_vertex(centre+arrays[Mesh.ARRAY_VERTEX][index])

static func build(material:ShaderMaterial) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_part(st,Vector3(0,0.02,0),Vector3(0.39,0.52,0.24),0)
	_part(st,Vector3(0,0.425,-0.015),Vector3(0.245,0.275,0.24),1)
	_part(st,Vector3(0,0.55,0.012),Vector3(0.265,0.10,0.25),2)
	_part(st,Vector3(0,-0.29,-0.055),Vector3(0.365,0.16,0.36),3)
	for side:float in [-1.0,1.0]:
		_part(st,Vector3(side*0.235,0.105,0),Vector3(0.105,0.23,0.14),4)
		_part(st,Vector3(side*0.235,-0.10,-0.02),Vector3(0.096,0.20,0.10),5)
	st.index()
	st.set_material(material)
	return st.commit()
