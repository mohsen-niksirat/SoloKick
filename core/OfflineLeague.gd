extends RefCounted
## Six clubs, five rounds. The player's result is always supplied by the match.
const CLUB := "SoloKick"
const SCOUTS := [
	["Rami", "DEF", "tackling", 82, 460],
	["Noah", "MID", "pass", 84, 520],
	["Leo", "FWD", "shot", 86, 600],
	["Idris", "DEF", "speed", 88, 690],
	["Emil", "MID", "dribble", 90, 740],
	["Alex", "FWD", "speed", 92, 820],
]

static func signing(id:int, games:int=0) -> Dictionary:
	var player:Array=SCOUTS[id]
	var stats:Dictionary={"speed":72,"tackling":64,"shot":68,"pass":72,"stamina":78,"dribble":70}
	stats[{"DEF":"tackling","MID":"pass","FWD":"shot"}[player[1]]]=79
	stats[player[2]]=mini(99,player[3]+mini(6,int(games/2)))
	return {"name":player[0],"role":player[1],"skill":player[2],"fee":player[4],"stats":stats,"number":31+id,"key":-101-id}

static func round_results(season:int,day:int,rivals:Array,gf:int,ga:int,margin:int) -> Array:
	var i:=day-1
	var results:=[{"home":CLUB,"away":rivals[i],"gf":gf,"ga":ga,"result":signi(margin)}]
	var rng:=RandomNumberGenerator.new()
	rng.seed=season*7919+day
	for offset in [1,2]:
		var a:=rng.randi_range(0,2)+int(rng.randf()<0.25)
		var b:=rng.randi_range(0,2)+int(rng.randf()<0.25)
		results.append({"home":rivals[posmod(i+offset,5)],"away":rivals[posmod(i-offset,5)],"gf":a,"ga":b,"result":signi(a-b)})
	return results

static func standings(rounds:Array,rivals:Array) -> Array:
	var rows:={}
	for club in [CLUB]+rivals:
		rows[club]={"club":club,"w":0,"d":0,"l":0,"gf":0,"ga":0,"pts":0,"gd":0}
	for fixtures in rounds:
		for fixture in fixtures:
			for home in [true,false]:
				var row:Dictionary=rows[fixture.home if home else fixture.away]
				var margin:=int(fixture.result)*(1 if home else -1)
				row.gf+=int(fixture.gf if home else fixture.ga)
				row.ga+=int(fixture.ga if home else fixture.gf)
				row.gd=row.gf-row.ga
				row["w" if margin>0 else "l" if margin<0 else "d"]+=1
				row.pts+=3 if margin>0 else 0 if margin<0 else 1
	var table:=rows.values()
	table.sort_custom(func(a,b):
		for key in ["pts","gd","gf","w"]:
			if a[key]!=b[key]:
				return a[key]>b[key]
		return a.club<b.club)
	return table

static func valid_rounds(value:Variant,day:int,rivals:Array) -> bool:
	if not value is Array or value.size()!=day-1 or day>5:
		return false
	for i in value.size():
		if not value[i] is Array or value[i].size()!=3:
			return false
		var expected:=round_results(1,i+1,rivals,0,0,0)
		for j in 3:
			var f:Variant=value[i][j]
			if not f is Dictionary or f.get("home")!=expected[j].home or f.get("away")!=expected[j].away:
				return false
			for key in ["gf","ga","result"]:
				if typeof(f.get(key)) not in [TYPE_INT,TYPE_FLOAT]:
					return false
	return true
