extends SceneTree

# Offline only. Pass the folder containing licensed FBXs after --.
const CLIPS = {
	"Pass": ["Pass", 0.34, 0.94, 0.36],
	"Carry": ["DribbleNew", 0.0, 0.54, 0.54],
	"Back": ["Running Backward", 0.0, 14.0/24, 0.59],
	"Scissor": ["Scissor Kick", 0.38, 2.65, 1.19],
	"DiveL": ["Goalkeeper Diving Save", 0.39, 3.29, 0.84],
	"DiveR": ["Goalkeeper Diving Save", 0.39, 3.29, 0.84],
	"Low": ["GK BallSave Low", 0.45, 1.17, 0.55],
}

# Source, trim start/end, playback duration, take index. Some exports contain
# multiple earlier takes or more than forty seconds of static lead-in.
const KEEPER = {
	"Ready":["GoalkeeperIdleAlert",0.0,4.59,4.59,-1],
	"Hold":["GoalkeeperIdleWithBall",0.0,3.22,3.22,-1],
	"StepL":["GoalkeeperSideStepAnimation",0.0,0.533,0.533,0],
	"StepR":["GoalkeeperSideStepAnimation",0.0,0.533,0.533,0],
	"BlockL":["BodyBlock",0.24,2.55,0.72,0],
	"BlockR":["BodyBlock",0.24,2.55,0.72,0],
	"Gather":["GoalkeeperScoopBall",0.18,2.28,0.69,-2],
	"Waist":["GoalkeeperMiddleLowerCatchBall",0.15,1.83,0.58,-1],
	"Chest":["Catch",0.02,1.18,0.53,0],
	"High":["GoalkeeperHighCatchBall",0.25,1.53,0.61,0],
	"Punch":["PunchHighCentre",40.74,41.73,0.52,0],
	"Roll":["GoalkeeperBelowHandThrow",0.61,1.91,0.54,0],
	"Throw":["GoalkeeperOverhandThrow",0.85,2.03,0.57,0],
	"Punt":["GoalkeeperDropKick",1.55,3.26,0.74,0],
	"SaveL":["DiveCatch",0.32,3.38,0.86,0],
	"SaveR":["DiveCatch",0.32,3.38,0.86,0],
}

func _initialize():
	run.call_deferred()

func run():
	var args = OS.get_cmdline_user_args()
	var keeper := args.size()==2 and args[1]=="keeper"
	var clips := KEEPER if keeper else CLIPS
	if not keeper and args.size() != 1:
		quit(2)
		return
	for skin in ["studio", "striker"]:
		var model = load("res://assets/models/skins/"+skin+"_001.glb").instantiate()
		root.add_child(model)
		var rig = model.find_children("*","Skeleton3D",true,false)[0]
		var library = AnimationLibrary.new()
		for key in clips:
			var data = clips[key]
			var doc = FBXDocument.new()
			var state = FBXState.new()
			state.set_handle_binary_image(GLTFState.HANDLE_BINARY_DISCARD_TEXTURES)
			if doc.append_from_file(args[0].path_join(data[0]+".fbx"),state) != OK:
				quit(1)
				return
			var scene = doc.generate_scene(state)
			root.add_child(scene)
			var source = scene.find_children("*","Skeleton3D",true,false)[0]
			var player = scene.find_children("*","AnimationPlayer",true,false)[0]
			player.play(player.get_animation_list()[data[4] if keeper else 0])
			var anim = bake(key,source,player,rig,skin=="studio",model.get_path_to(rig),data)
			library.add_animation(key,anim)
			print(skin," ",key," ",anim.get_track_count())
			scene.free()
		model.free()
		if ResourceSaver.save(library,"res://assets/local_training/"+skin+("_keeper.res" if keeper else "_motion.res"),ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
	quit()

func bake(key,src: Skeleton3D,player,target: Skeleton3D,studio: bool,path,data):
	var names = ["pelvis","spine_01","spine_02","spine_03","neck_01","head"] if studio else ["Hips","Spine","Chest","Neck","Head"]
	var bones = ["Hips","Spine","Spine1","Spine2","Neck","Head"] if studio else ["Hips","Spine","Spine2","Neck","Head"]
	var mirrored = key in ["DiveR","StepR","BlockR","SaveR"]
	var links = {}
	for side in ["L","R"]:
		var prefix = "Left" if (side=="L") != (mirrored) else "Right"
		var parts = ["clavicle","upperarm","lowerarm","hand","thigh","calf","foot","ball"] if studio else ["Shoulder","UpperArm","LowerArm","Hand","UpperLeg","LowerLeg","Foot","Toe"]
		for j in 8:
			if j%4!=3:
				links[names.size()] = names.size()+1
			names.append(parts[j]+"_"+(side.to_lower() if studio else side))
			bones.append(prefix+["Shoulder","Arm","ForeArm","Hand","UpLeg","Leg","Foot","ToeBase"][j])
	var mirror = Basis.from_scale(Vector3(-1,1,1)) if mirrored else Basis.IDENTITY
	var anim = Animation.new()
	anim.length = data[3]
	var cyclic = key in ["Carry","Back","Ready","Hold","StepL","StepR"]
	if cyclic:
		anim.loop_mode = Animation.LOOP_LINEAR
	var hip_name := src.get_bone_name(0)
	if hip_name.ends_with("_Hips"):
		var prefix := hip_name.trim_suffix("Hips")
		for i in bones.size():
			bones[i] = prefix+bones[i]
	var offsets = {}
	target.reset_bone_poses()
	for i in names.size():
		var t = target.find_bone(names[i])
		var s = src.find_bone(bones[i])
		var tr = target.get_bone_global_rest(t)
		var sr = src.get_bone_global_rest(s)
		var align = Basis.IDENTITY
		if links.has(i):
			var a = target.get_bone_global_rest(target.find_bone(names[i+1])).origin-tr.origin
			var b = src.get_bone_global_rest(src.find_bone(bones[i+1])).origin-sr.origin
			align = Basis(Quaternion(a.normalized(),mirror*b.normalized()))
		offsets[t] = [s,sr.basis.orthonormalized().inverse()*mirror*align*tr.basis.orthonormalized()]
		anim.track_set_path(anim.add_track(Animation.TYPE_ROTATION_3D),str(path)+":"+names[i])
	var hips = target.find_bone(names[0])
	var rest = src.get_bone_global_rest(src.find_bone(bones[0])).origin.y
	var height = target.get_bone_rest(hips).origin
	var pos = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos,str(path)+":"+names[0])
	var count = ceili(anim.length*30)
	for frame in count+1:
		var phase = float(frame)/count
		var time = phase*anim.length
		var sample = lerpf(data[1],data[2],0 if cyclic and frame==count else phase)
		if key in ["DiveL","DiveR","SaveL","SaveR"]:
			# Match the lateral reach window, skip the long hold, then recover.
			if time<=0.48:
				sample = lerpf(data[1],1.55,time/0.48)
			elif time<=0.55:
				sample = lerpf(1.55,2.26,(time-0.48)/0.07)
			else:
				sample = lerpf(2.26,data[2],(time-0.55)/(anim.length-0.55))
		player.seek(sample,true,true)
		for i in names.size():
			var t = target.find_bone(names[i])
			var entry = offsets[t]
			var parent = target.get_bone_parent(t)
			var base = target.get_bone_global_pose(parent).basis.orthonormalized() if parent>=0 else Basis.IDENTITY
			var desired = mirror*src.get_bone_global_pose(entry[0]).basis.orthonormalized()*entry[1]
			var rot = (base.inverse()*desired).get_rotation_quaternion().normalized()
			if i>=names.size()-16 and (names.size()-i)%4==1:
				rot = target.get_bone_rest(t).basis.get_rotation_quaternion()
			target.set_bone_pose_rotation(t,rot)
			anim.rotation_track_insert_key(i,time,rot)
		var y = src.get_bone_global_pose(src.find_bone(bones[0])).origin.y
		var point = height*Vector3(1,y/rest,1)
		if hip_name.begins_with("mixamorig5") or key=="Punch":
			# These exports store an arbitrary action frame as the bind pose.
			point.y = height.y*y/(0.91 if key!="Punch" else 0.87)
		target.set_bone_pose_position(hips,point)
		var floor_delta = -INF
		for index in [-1,-2,-9,-10]:
			var foot = target.find_bone(names[index])
			floor_delta = maxf(floor_delta,target.get_bone_global_rest(foot).origin.y-target.get_bone_global_pose(foot).origin.y)
		point.y += maxf(0,floor_delta)
		anim.position_track_insert_key(pos,time,point)
	return anim
