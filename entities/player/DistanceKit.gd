extends MultiMeshInstance3D
## A single draw per distant player. All dimensions are in pitch metres.
static var shape: SphereMesh
const PHASES := 24
const SPEEDS := 6
# Only limb transforms are shared. Each player retains their own colours.
static var _poses: Dictionary = {}
var _pose_id := -1
var _building: Array[Transform3D] = []
var elapsed := 0.0

func setup(p: Node) -> void:
	if not shape:
		shape = SphereMesh.new()
		shape.radial_segments = 8
		shape.rings = 4
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		shape.material = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = shape
	multimesh.instance_count = 18
	multimesh.custom_aabb = AABB(Vector3(-1,-0.3,-1),Vector3(2,2.5,2))
	var kit: Dictionary = p.kit_materials
	var shirt := Color.ROYAL_BLUE if p.team == 0 else Color.CRIMSON
	var shorts := shirt.darkened(0.3)
	var sock := Color.WHITE
	if not kit.is_empty():
		shirt = kit.gk_base.albedo_color if p.role == "GK" else kit.primary.albedo_color
		shorts = kit.gk_sec.albedo_color if p.role == "GK" else kit.shorts.albedo_color
		sock = kit.socks.albedo_color
	var skin := Color.html(str(p._last_dna.get("skin_tone","#DEAC79")))
	var hair := skin if p._last_dna.get("hair_style","") == "bald" else Color.html(str(p._last_dna.get("hair_color","#261C16")))
	var shoe := Color.html(str(p._last_dna.get("boot_color","#262632")))
	var colors := [shirt,shorts,skin,hair,shirt,skin,skin,shorts,skin,sock,shoe]
	for i in 18:
		multimesh.set_instance_color(i,colors[i if i < 4 else 4+(i-4)%7])
	segment(0,Vector3(0,0.9,0),Vector3(0,1.45,0),0.44,0.30)
	segment(1,Vector3(0,0.78,0),Vector3(0,0.98,0),0.39,0.29)
	segment(2,Vector3(0,1.43,0),Vector3(0,1.69,0),0.235,0.25)
	segment(3,Vector3(0,1.63,0.018),Vector3(0,1.72,0.018),0.245,0.25)

func segment(i: int, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	var axis := b-a
	var basis := Basis(Quaternion(Vector3.UP,axis.normalized()))
	var transform_part := Transform3D(basis.scaled_local(Vector3(width,axis.length()+0.09,depth)),(a+b)*0.5)
	if i < 4:
		multimesh.set_instance_transform(i,transform_part)
	else:
		_building.append(transform_part)

func pose(phase: float, speed: float) -> void:
	var stride := roundi(clampf(speed/5.0,0,1)*SPEEDS)
	var frame := posmod(roundi(phase*PHASES/TAU),PHASES) if stride else 0
	var key := stride*PHASES+frame
	if key == _pose_id:
		return
	_pose_id = key
	if not _poses.has(key):
		_building = []
		_build_pose(frame*TAU/PHASES,float(stride)/SPEEDS)
		_poses[key] = _building
	var limbs: Array[Transform3D] = _poses[key]
	for i in limbs.size():
		multimesh.set_instance_transform(i+4,limbs[i])

func _build_pose(phase: float, run: float) -> void:
	for index in 2:
		var s := float(index*2-1)
		var i := 4+index*7
		var swing := sin(phase)*s*run
		var shoulder := Vector3(s*0.19,1.36,0)
		var elbow := shoulder+Vector3(s*0.08,-0.25,0.15*swing)
		var hand := elbow+Vector3(0,-0.21+0.08*run,-0.08-0.10*run+0.08*swing)
		segment(i,shoulder,elbow,0.15,0.15)
		segment(i+1,elbow,hand,0.10,0.10)
		segment(i+2,hand,hand+Vector3.DOWN*0.05,0.09,0.085)
		var hip := Vector3(s*0.1,0.86,0)
		var knee := hip+Vector3(0,-0.38+0.09*maxf(swing,0),-0.05-0.18*swing)
		var foot := Vector3(s*0.105,0.11+0.22*maxf(-cos(phase)*s,0)*run,-0.31*swing)
		segment(i+3,hip,knee,0.195,0.18)
		segment(i+4,knee,knee.lerp(foot,0.28),0.135,0.14)
		segment(i+5,knee.lerp(foot,0.26),foot,0.125,0.13)
		segment(i+6,foot+Vector3(0,-0.045,0.03),foot+Vector3(0,-0.045,-0.15),0.12,0.11)
