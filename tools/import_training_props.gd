extends SceneTree
## Run locally with --script res://tools/import_training_props.gd -- path/to/AssetPack1.fbx
## Keep only the two static meshes, with original scene coordinates and materials removed.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	var fbx := FBXDocument.new()
	var state := FBXState.new()
	state.set_handle_binary_image(GLTFState.HANDLE_BINARY_DISCARD_TEXTURES)
	if fbx.append_from_file(args[0],state)!=OK:
		quit(1)
		return
	var scene := fbx.generate_scene(state)
	var path := "res://assets/local_training/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	var count := 0
	for node in scene.find_children("*","MeshInstance3D",true,false):
		if node.name not in ["Cone","Seat"]:
			continue
		var source: Mesh = node.mesh
		var xf: Transform3D = node.transform
		var bounds: AABB = xf*source.get_aabb()
		var center := bounds.get_center()
		center.y = bounds.position.y
		var st := SurfaceTool.new()
		var top_z := 0.0
		var top_count := 0
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var points := source.get_faces()
		for point in points:
			var v: Vector3 = xf*point-center
			var h := v.y/bounds.size.y
			if h>0.88:
				top_z += v.z
				top_count += 1
			var paint := Color("e9f5f5") if h>0.44 and h<0.71 else Color("ff641c")
			if node.name=="Seat":
				paint = Color("1d344b") if h<0.4 else Color("2c94d7")
			st.set_color(paint)
			st.add_vertex(v)
		print(node.name," upper centre z ",top_z/maxi(1,top_count))
		st.generate_normals()
		st.index()
		var mesh := st.commit()
		print(node.name," ",mesh.get_aabb()," triangles ",points.size()/3)
		if ResourceSaver.save(mesh,path+str(node.name)+".res",ResourceSaver.FLAG_COMPRESS)==OK:
			count += 1
	scene.free()
	quit(0 if count==2 else 1)
