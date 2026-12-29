extends RefCounted
## Version 1-L, byte mode, mask 0. The payload is only a local IPv4 address.

static func _multiply(x: int, y: int) -> int:
	var product := 0
	for bit in 8:
		if y & (1<<bit):
			product ^= x
		x <<= 1
		if x & 256:
			x ^= 0x11d
	return product

static func _words(ip: String) -> PackedByteArray:
	var data := PackedByteArray([0x40 | (ip.length()>>4)])
	var carry := (ip.length() & 15)<<4
	for byte in ip.to_ascii_buffer():
		data.append(carry | (byte>>4))
		carry=(byte & 15)<<4
	data.append(carry)
	var pad := 236
	while data.size()<19:
		data.append(pad)
		pad ^= 236 ^ 17
	var ecc := PackedByteArray([0,0,0,0,0,0,0])
	var generator := [127,122,154,164,11,68,117]
	for byte in data:
		var factor := byte ^ int(ecc[0])
		for i in 7:
			ecc[i]=(ecc[i+1] if i<6 else 0) ^ _multiply(generator[i],factor)
	data.append_array(ecc)
	return data

static func render(ip: String) -> Image:
	if not ip.is_valid_ip_address() or ":" in ip or ip.length()>15:
		return null
	var grid := PackedInt32Array()
	grid.resize(441)
	grid.fill(-1)
	for i in 21:
		grid[6*21+i]=1-i%2
		grid[i*21+6]=1-i%2
	for center in [Vector2i(3,3),Vector2i(17,3),Vector2i(3,17)]:
		for dy in range(-4,5):
			for dx in range(-4,5):
				var cell: Vector2i=center+Vector2i(dx,dy)
				if Rect2i(0,0,21,21).has_point(cell):
					grid[cell.y*21+cell.x]=int(maxi(absi(dx),absi(dy)) not in [2,4])
	for i in 15:
		var flag := (0x77c4>>i)&1
		var a := Vector2i(8,i if i<6 else i+1) if i<8 else Vector2i(7 if i==8 else 14-i,8)
		var b := Vector2i(20-i,8) if i<8 else Vector2i(8,i+6)
		grid[a.y*21+a.x]=flag
		grid[b.y*21+b.x]=flag
	grid[13*21+8]=1
	var stream := _words(ip)
	var index := 0
	var right := 20
	var up := true
	while right>0:
		if right==6:
			right=5
		for row in 21:
			var y := 20-row if up else row
			for x in [right,right-1]:
				if grid[y*21+x]!=-1:
					continue
				var value := (stream[index>>3]>>(7-index%8))&1
				grid[y*21+x]=value ^ int((int(x)+y)%2==0)
				index+=1
		right-=2
		up=not up
	var image := Image.create(29,29,false,Image.FORMAT_RGB8)
	image.fill(Color.WHITE)
	for i in 441:
		if grid[i]==1:
			image.set_pixel(4+i%21,4+floori(i/21.0),Color.BLACK)
	image.resize(232,232,Image.INTERPOLATE_NEAREST)
	return image
