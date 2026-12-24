from pathlib import Path
import json,subprocess as sp,sys
import numpy as np
from PIL import Image
out=Path(__file__).resolve().parents[1]
d=out/'media'
def load(i,id):
    return np.array(Image.open(d/f'{i}-{id}.png').convert('RGB'))
def diff(a,b):
    return np.abs(a.astype('i2')-b.astype('i2'))
def encode(i):
    first=load(i,'f000')
    assert not diff(first,load(i,'f120')).any()
    parts=[load(i,'final%03d'%j) for j in range(120)]
    for j in (0,60):
        f=load(i,'f%03d'%j)
        assert np.array_equal(first[:-160],f[:-160])
        assert np.array_equal(f[-160:],parts[j])
    deltas=[float(diff(parts[j],parts[(j+1)%120]).mean()) for j in range(120)]
    assert min(deltas)>0 and deltas[-1] < 1.5*max(deltas[:-1])
    # Only the 160-row crop changes. It includes the full floor behind the gaps between blocks.
    path=d/f'{i}.mp4'
    cmd=['ffmpeg','-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s','720x1280','-framerate','30','-i','pipe:0','-an','-vf','scale=out_color_matrix=bt709,format=yuv420p','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709','-c:v','libx264','-threads','4','-preset','fast','-crf','15','-g','30','-movflags','+faststart',str(path)]
    proc=sp.Popen(cmd,stdin=sp.PIPE)
    for strip in parts:
        first[-160:]=strip
        proc.stdin.write(first.tobytes())
    proc.stdin.close()
    assert proc.wait()==0
    track=json.loads(sp.check_output(['ffprobe','-loglevel','error','-select_streams','v:0','-show_entries','stream=width,height,nb_frames,r_frame_rate,duration','-of','json',str(path)]))['streams'][0]
    assert (track['width'],track['height'],track['nb_frames'],track['r_frame_rate'],float(track['duration']))==(720,1280,'120','30/1',4.)
    track.update(frame0vs120=0,mean119to0=deltas[-1],maxMeanDelta=max(deltas))
    print(i,track,flush=True)
    return track
if __name__=='__main__':
    reports={i:encode(i) for i in range(1,7)}
    (out/'video.json').write_text(json.dumps(reports,indent=2))

