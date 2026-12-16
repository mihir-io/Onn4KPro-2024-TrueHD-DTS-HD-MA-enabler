"""Build YOC-only raw TrueHD packetization for the verified non-MS12 IEC decoder."""
from pathlib import Path
import subprocess,struct,hashlib,sys,base64
from elftools.elf.elffile import ELFFile
from keystone import Ks,KS_ARCH_ARM,KS_MODE_THUMB
home=Path(__file__).resolve().parent
folder=Path(sys.argv[1])
zig=Path(sys.argv[2])
out=folder/'local-test'
def run(*a):subprocess.run([zig,*a],cwd=out,check=True)
c=home/'yoc_mat.c'
arm=['cc','-target','thumb-linux-gnueabi','-mcpu=cortex_a7','-O2','-ffreestanding','-fno-builtin','-fno-unwind-tables','-fno-asynchronous-unwind-tables','-fno-stack-protector','-fPIC','-c']
run(*arm,c,'-o','mat.o')
run(*arm,home/'yoc_entry.S','-o','entry.o')
(out/'mat.ld').write_text('''SECTIONS {
 .payload 0x14600 : ALIGN(4) { *(.text.entry) *(.text .text.*) *(.rodata .rodata.*) }
 /DISCARD/ : { *(.ARM.exidx*) *(.ARM.extab*) *(.comment) *(.note*) }
}''')
run('ld.lld','-m','armelf_linux_eabi','-T','mat.ld','--defsym=old_process=0x1008d','-e','yoc_entry','-o','mat.elf','entry.o','mat.o')
with open(out/'mat.elf','rb') as stream:
 e=ELFFile(stream)
 assert e.header.e_entry==0x14601
 sec=e.get_section_by_name('.payload')
 body=sec.data()
 for s in e.iter_sections():
    if s.data_size and s['sh_flags']&2:assert s.name=='.payload',s.name
 print('payload',len(body),body[:36].hex())
ks=Ks(KS_ARCH_ARM,KS_MODE_THUMB)
def asm(pc,s):return bytes(ks.asm(s,pc)[0])
original=(folder/'generated/libamladecs.so').read_bytes()
sha=lambda d:hashlib.sha256(d).hexdigest()
assert sha(original)=='2d7b0b747256a6087441877efa96666dd79fbff5c5545d64781a2bcc1b42888a'
b=bytearray(original)
off=struct.unpack_from('<I',b,28)[0]+32*(struct.unpack_from('<H',b,44)[0]-1)
ph=struct.unpack_from('<8I',b,off)
assert ph[:6]==(1,0x11000,0x14000,0x14000,0x51c,0x51c)
n=0x600+len(body)
assert b[0xed5c:0xed60].hex()=='4ff48871' and b[0xf088:0xf08c].hex()=='f0b587b0'
patches=[(0xed5c,asm(0xfd5c,'mov.w r1,#0x20000')),(0xf088,asm(0x10088,'b.w #0x14600')),(off+16,struct.pack('<II',n,n)),(0x11600,body)]
assert len(patches[0][1])==len(patches[1][1])==4
for at,data in patches:
 if at>len(b):b.extend(bytes(at-len(b)))
 b[at:at+len(data)]=data
print('MAT decoder',sha(b))
(out/'candidate.so').write_bytes(b)
(out/'mat.delta').write_text(''.join(f'0x{at+i:x} '+base64.b64encode(blob[i:i+72]).decode()+'\n' for at,blob in patches for i in range(0,len(blob),72)))
if 'buildonly' not in sys.argv:
 run('cc','-O2','-DHOST_TEST',c,'-o','mat-test.exe')
 ref=(out/'ref.spdif').read_bytes()
 raw=(out/'test.thd').read_bytes()
 for size in (1,17,411,4096,16384,65536):
    res=subprocess.run([out/'mat-test.exe',str(size)],input=raw,stdout=subprocess.PIPE,check=True).stdout
    if len(res)<len(ref) or res[:len(ref)]!=ref:
        k=next((i for i,(x,y) in enumerate(zip(res,ref)) if x!=y),min(len(ref),len(res)))
        print('mismatch',k,len(res),len(ref),res[k:k+16].hex(),ref[k:k+16].hex())
        raise AssertionError('reference mismatch')
    assert len(res)-len(ref) in (0,61440)
    print('matched',len(ref)//61440,'complete bursts at',size,'byte chunks')
