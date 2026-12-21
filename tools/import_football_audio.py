"""Extract selected sounds from a locally licensed Football Simulator package."""
import gzip
import io
import sys
import tarfile
import wave
from pathlib import Path, PurePosixPath

import numpy as np

CLIPS = {"BallHitTheGoalNet": ("net",6), "BallHitTheWoodWork": ("post",5),
         "GoalKeeperHoldTheBall": ("glove",3), "PlayerShoot": ("shot",2),
         "PlayerPass1": ("pass",1), "PlayerCross": ("cross",1),
         "PlayerSlideTackle": ("slide",2), "RefereeLastWhistle": ("final",1),
         "RefereeShortWhistle": ("short",1), "RefereeLongWhistle": ("long",1)}
names = {f"{base}{i if count > 1 else ''}.wav": f"{key}{i}.wav"
         for base, (key, count) in CLIPS.items() for i in range(1, count + 1)}
out = Path(__file__).resolve().parents[1] / "assets/local_training/sounds"
out.mkdir(parents=True, exist_ok=True)
selected = {}
with gzip.open(sys.argv[1],"rb") as packed, tarfile.open(fileobj=packed, mode="r|") as tar:
    for member in tar:
        if member.isfile() and member.name.endswith("/pathname") and member.size < 4096:
            path = tar.extractfile(member).read().decode().splitlines()[0]
            if "/Arts/Sounds/Clips/FootballInGame/" in path and PurePosixPath(path).name in names:
                selected[member.name[:-8]+"asset"] = names[PurePosixPath(path).name]
written = set()
with gzip.open(sys.argv[1],"rb") as packed, tarfile.open(fileobj=packed, mode="r|") as tar:
    for member in tar:
        if not member.isfile() or member.name not in selected or member.size > 4000000:
            continue
        with wave.open(io.BytesIO(tar.extractfile(member).read())) as src:
            if src.getsampwidth()!=2:
                raise ValueError("Expected PCM16")
            data = np.frombuffer(src.readframes(src.getnframes()),dtype="<i2")
            mono = data.reshape(-1,src.getnchannels()).mean(axis=1)
            rate = src.getframerate()
        # Low-pass before decimation. Preserve a small pre-roll on each transient.
        if rate in (44100,48000):
            mono = np.convolve(mono,[0.0625,0.25,0.375,0.25,0.0625],mode="same")[::2]
            rate //= 2
        peak = np.abs(mono).max()
        if peak < 1:
            raise ValueError("Empty clip")
        start = max(0,np.argmax(np.abs(mono)>0.02*peak)-int(rate*0.006))
        samples = (mono[start:]*(24500.0/peak)).astype("<i2")
        with wave.open(str(out/selected[member.name]),"wb") as dest:
            dest.setparams((1,2,rate,0,"NONE","NONE"))
            dest.writeframes(samples.tobytes())
        written.add(selected[member.name])
print(len(written),"local clips. Missing:",sorted(set(names.values())-written))
