"""Regression checks for joining a stream mid-unit, jump cuts and clock rollover."""
from pathlib import Path
import subprocess,sys
root=Path(sys.argv[1])/'local-test'
data=(root/'test.thd').read_bytes()
ref=(root/'ref.spdif').read_bytes()
def emit(stream,n):
    return subprocess.run([root/'mat-test.exe',str(n)],input=stream,stdout=subprocess.PIPE,check=True,timeout=12).stdout
i=0
units=[]
while i<len(data):
    units.append(i)
    count=2*(int.from_bytes(data[i:i+2],'big')&4095)
    assert count>=10 and i+count<=len(data)
    i+=count
assert len(units)>3000
def anchor(start):
    return next(k for k in range(start,len(units)) if data[units[k]+4:units[k]+8]==bytes.fromhex("f8726fba"))
k=anchor(2250)
assert k>2248
# Deliberately seek while bytes from the previous, incomplete burst are pending.
dst=data[units[k]:units[k+480]]
wanted=emit(dst,4096)
assert len(wanted)==19*61440
for n in (1,7,16384,65536):
    assert emit(data[:units[9]]+dst,n)==wanted
    assert emit(data[units[k-1]+3:units[k]]+dst,n)==wanted
    assert emit(bytes(19017)+dst,n)==wanted
    assert emit(bytes(65537),n)==b''
    assert emit(data[:-4],n)==ref
print("Reacquisition, mid-unit entry, noise, empty input and truncation passed at four chunk sizes.")
