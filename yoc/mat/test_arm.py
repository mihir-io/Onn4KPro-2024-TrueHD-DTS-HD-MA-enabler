from pathlib import Path
import sys,struct
from unicorn import Uc,UC_ARCH_ARM,UC_MODE_THUMB,UC_HOOK_CODE
from unicorn.arm_const import *
from capstone import Cs,CS_ARCH_ARM,CS_MODE_THUMB
t=Path(sys.argv[1])/'local-test'
so=(t/'candidate.so').read_bytes()
cpu=Uc(UC_ARCH_ARM, UC_MODE_THUMB)
cpu.mem_map(0,0x300000)
cpu.mem_write(0x6a00,so[0x5a00:0xfea0])
cpu.mem_write(0x14000,so[0x11000:])
cpu.reg_write(UC_ARM_REG_C1_C0_2,0xf<<20)
cpu.reg_write(UC_ARM_REG_FPEXC,0x40000000)
for addr,size in [(0x14600,34),(0x10088,4),(0xfd5c,4)]:
 print([(i,p) for a,b,i,p in Cs(CS_ARCH_ARM,CS_MODE_THUMB).disasm_lite(bytes(cpu.mem_read(addr,size)),addr)])
D=0x20000
def word(off,x):cpu.mem_write(D+off,struct.pack('<I',x))
def val(off):return struct.unpack('<I',cpu.mem_read(D+off,4))[0]
def config(fmt,rate,iec=0):
 cpu.mem_write(D,bytes(0x20000))
 for a,v in [(0,fmt),(0x100,fmt),(0x104,iec),(0x108,rate),(0x4c,0xd000000),(0x50,fmt),(0x54,0x80000),(0x58,0x40000),(0xc,0xc0000),(0x10,0x40000),(0x78,0x100000),(0x7c,0x40000)]:
    word(a,v)
def call(data,stop=0x60000):
 cpu.mem_write(0x40000,data)
 for a,x in [(UC_ARM_REG_SP,0x1f0000),(UC_ARM_REG_LR,0x60001),(UC_ARM_REG_R0,D),(UC_ARM_REG_R1,0x40000),(UC_ARM_REG_R2,len(data))]:cpu.reg_write(a,x)
 cpu.emu_start(0x10089,stop,count=5000000)
 assert cpu.reg_read(UC_ARM_REG_PC)==stop,hex(cpu.reg_read(UC_ARM_REG_PC))
 return cpu.reg_read(UC_ARM_REG_R0)
for codec in (1,9,10,11,12,13,14,36):
 for rate in (48000,192000):
    for iec in (0,1):
        if codec==14 and iec==0 and rate==48000:continue
        config(codec<<24,rate,iec)
        assert call(bytes(64),0x1008c)==D
print("31 stock paths preserved")
config(14<<24,48000)
data=(t/'test.thd').read_bytes()
ref=(t/'ref.spdif').read_bytes()
off=0
for packet in range(4):
 size=call(data[off:off+16384])
 assert 0<size<=16384
 off+=size
 assert val(0x5c)==61440 and val(0x14)==3840 and val(0x60)==8 and val(0x64)==192000
 assert bytes(cpu.mem_read(0x80000,61440))==ref[packet*61440:(packet+1)*61440]
 assert cpu.reg_read(UC_ARM_REG_SP)==0x1f0000
print("4 ARM output frames matched with 8ch/192k carrier")

# Start each write with a damaged partial-frame state, then verify recovery
# using real Thumb code and the first synthetic packet. Also model stale
# data adjacent to the original decoder header during a fresh session.
for bad in [
    [0x3e9d4fea,0xf9ca3756,0x6fedad24,0xea3e0499,0,0,0x4d415431],
    [100,80,1,40,8,28,0x4d415431],
    [0,8191,1,40,8,28,0x4d415431],
    [3,60,1,0,0xffffffff,65535,0x4d415431],
    [0,0,1,0,61448,30,0x4d415431],
    [1,0,0,0,0,0,0xdeadbeef]]:
    config(14<<24,48000)
    cpu.mem_write(D+0x110,bytes([0xea])*0x4000)
    cpu.mem_write(D+0xe000,struct.pack('<7I',*bad))
    assert 0<call(data[:16384])<=16384
    assert bytes(cpu.mem_read(0x80000,61440))==ref[:61440]
    assert bytes(cpu.mem_read(D+0x110,0x4000))==bytes([0xea])*0x4000
print("6 invalid-state recovery checks matched the reference, including the failed seek")
