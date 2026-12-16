"""Generate variable TrueHD input timestamps on the synthetic 48 kHz track."""
from pathlib import Path
import sys, subprocess
p=Path(sys.argv[1])/'local-test'
raw=bytearray((p/'test.thd').read_bytes())
i=n=0
# Keep overall time constant but include both signs, rollovers and steps > 80.
while i<len(raw):
    size=2*(int.from_bytes(raw[i:i+2],'big')&0xfff)
    assert 10<=size<=8190 and i+size<=len(raw)
    ts=int.from_bytes(raw[i+2:i+4],'big')
    new=(ts+(0,47,30,15)[n%4])&65535
    diff=ts^new
    raw[i]^=((diff^(diff>>4)^(diff>>8)^(diff>>12))&15)<<4
    raw[i+2:i+4]=new.to_bytes(2,'big')
    i+=size
    n+=1
ref=subprocess.run(['ffmpeg.exe','-loglevel','error','-f','truehd','-i','pipe:0','-c:a','copy','-f','spdif','pipe:1'],input=raw,stdout=subprocess.PIPE,check=True).stdout
assert len(ref)>=398*61440,len(ref)
for chunk in [1,19,16384,65536]:
    actual=subprocess.run([p/'mat-test.exe',str(chunk)],input=raw,stdout=subprocess.PIPE,check=True).stdout
    if actual!=ref:
        k=next((i for i,(a,b) in enumerate(zip(actual,ref)) if a!=b),min(len(actual),len(ref)))
        raise AssertionError((chunk,k,len(actual),len(ref)))
    print('variable clock',n,'AUs,',len(ref)//61440,'bursts at chunk size',chunk)
