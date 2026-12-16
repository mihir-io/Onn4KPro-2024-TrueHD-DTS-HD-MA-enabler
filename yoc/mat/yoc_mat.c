/* YOC IEC passthrough decoder, 48 kHz TrueHD only. No re-encoding.
   Use the input timestamps to pace the carrier. Each audio sample spans
   64 bytes on the HDMI carrier at
   192 kHz x 8 x 16 bits and preserve the elementary stream byte for byte. */
typedef unsigned char u8;
typedef unsigned int u32;
enum { PERIOD=61440, STRIDE=64, PCM=3840, MAX_AU=8190 };
typedef struct {
    u32 have, need, synced, stamp, cursor, used, magic;
    u8 unit[MAX_AU+2];
    u8 packet[PERIOD];
} State;
// Keep the framing state at the far end of the enlarged zeroed allocation,
// away from the vendor decoder header. Validate on each write after seeks.
enum { STATE_OFFSET=0xe000, MAT_MAGIC=0x4d415431 };
_Static_assert(sizeof(State)+STATE_OFFSET <= 0x20000,"decoder allocation");
static void validate(State *s) {
    if (s->magic!=MAT_MAGIC || s->have>=MAX_AU || s->need>MAX_AU ||
        (s->need&1) || (s->have>=10 && s->have>=s->need) ||
        s->synced>1 || s->stamp>65535 || (s->used&1) || s->used>61416 ||
        (s->synced && (s->used<28 || (int)s->cursor < -MAX_AU-64 ||
                       (int)s->cursor>=PERIOD || (s->cursor&63)!=8))) {
        s->have=s->need=s->synced=s->stamp=s->cursor=s->used=0;
        s->magic=MAT_MAGIC;
    }
}

static const u8 prefix[] = {
    0x72,0xf8,0x1f,0x4e,0x16,0,0xf0,0xef,
    0x9e,0x07,0x03,0,0x01,0x84,0x01,0x01,0,0x80,0xa5,0x56,0xf4,0x3b,0x83,0x81,
    0x80,0x49,0xe0,0x77};
static const u8 middle[] = {0xc1,0xc3,0x49,0x42,0xfa,0x3b,0x83,0x82,0x80,0x49,0xe0,0x77};
static void begin(State *s) {
    for(u32 i=0;i<PERIOD;i++) s->packet[i]=0;
    for(u32 i=0;i<sizeof(prefix);i++) s->packet[i]=prefix[i];
    for(u32 i=0;i<sizeof(middle);i++) s->packet[30716+i]=middle[i];
    s->packet[61416]=0xc2; s->packet[61417]=0xc3;
    s->packet[61418]=0xc4; s->packet[61419]=0xc0;
    s->packet[61430]=0x11; s->packet[61431]=0x97;
    s->used=28;
}
static void output(State *s,u8 *dest) {
    for (u32 i=0;i<PERIOD;i++) dest[i]=s->packet[i];
    begin(s);
}
static int major(const u8 *a) {
    return a[4]==0xf8 && a[5]==0x72 && a[6]==0x6f && a[7]==0xba;
}
static int accept(State *s,u8 *dest) {
    u8 *a=s->unit;
    u32 ts=(a[2]<<8)|a[3];
    u32 delta=(ts-s->stamp)&65535;
    // A seek or bad header must not produce a train of empty packets.
    // Restrict spacing so that even a maximum-size unit can emit at most
    // one complete burst per call. Real encoders vary the input clock.
    if(delta>(PERIOD-MAX_AU-64)/STRIDE) s->synced=0;
    int sent=0;
    if(!s->synced) {
        if(!major(a) || (a[8]>>4)!=0) return 0;
        begin(s);
        s->cursor=8;
        s->synced=1;
    } else {
        s->cursor+=delta*STRIDE;
    }
    s->stamp=ts;
    // After a boundary-spanning unit, a short delta can leave the
    // target in the previous packet. Continue immediately in that case.
    if((int)s->cursor >= 2*PERIOD || s->used>61416 || (s->used&1) ||
       s->need>MAX_AU || (s->need&1)) {s->synced=0;return 0;}
    u32 pos=(int)s->cursor<0?0:s->cursor;
    if(pos<s->used) pos=s->used;
    if(pos>=PERIOD) {
        output(s,dest);
        sent=1;
        pos-=PERIOD;
        s->cursor-=PERIOD;
        if(pos<28) pos=28;
    }
    for(u32 i=0;i<s->need;i+=2) {
        if(pos>=30716 && pos<30728) pos=30728;
        if(pos>=61416) {
            if(sent) {s->synced=0;return 1;}
            output(s,dest);
            sent=1;
            // The preceding unit began before the boundary. Its next
            // timestamp is still relative to that start, even if it spans
            // two bursts. Unsigned addition wraps back into the next burst.
            s->cursor-=PERIOD;
            pos=28;
        }
        s->packet[pos++]=a[i+1];
        s->packet[pos++]=a[i];
    }
    s->used=pos;
    return sent;
}
static int feed(State *s,const u8 *input,u32 count,u8 *dest,u32 *consumed) {
    u32 k=0;
    validate(s);
    while(k<count) {
        u8 *a=s->unit;
        if(s->have<10) {
            a[s->have++]=input[k++];
            if(s->have<10) continue;
            s->need=2*(((a[0]&15)<<8)|a[1]);
            if(s->need<10 || s->need>MAX_AU || (!s->synced && !major(a))) {
                s->synced=0;
                for(u32 j=0;j<9;j++) a[j]=a[j+1];
                s->have=9;
                continue;
            }
        }
        u32 n=s->need, got=s->have;
        if(n>MAX_AU || n<10 || (n&1) || got>n) {
            s->magic=0;
            validate(s);
            continue;
        }
        while(k<count && got<n) a[got++]=input[k++];
        s->have=got;
        if(s->have==s->need) {
            s->have=0;
            if(accept(s,dest)) {*consumed=k;return 1;}
        }
    }
    *consumed=k;
    return 0;
}
#ifdef HOST_TEST
#include <stdio.h>
#include <stdlib.h>
#ifdef _WIN32
#include <io.h>
#include <fcntl.h>
#endif
int main(int argc,char **argv) {
#ifdef _WIN32
    _setmode(0,_O_BINARY);_setmode(1,_O_BINARY);
#endif
    static State st;
    static u8 input[131072],out[PERIOD];
    u32 size=atoi(argv[1]),n;
    if(!size||size>sizeof(input))return 2;
    while((n=fread(input,1,size,stdin))>0) {
        u32 off=0;
        while(off<n) {
            u32 got=0;
            if(feed(&st,input+off,n-off,out,&got))fwrite(out,1,sizeof(out),stdout);
            if(!got||got>n-off)return 3;
            off+=got;
        }
    }
    return 0;
}
#else
/* -1 tail-calls the unmodified firmware. All storage belongs to this
   decoder instance and is released with it. No globals or allocations on write. */
__attribute__((visibility("hidden")))
int yoc_mat(u8 *d,const u8 *src,u32 count) {
    #define U(off) (*(u32 *)(d+(off)))
    #define P(off) (*(u8 **)(d+(off)))
    if(!d || !src || !count || count>0x40000 || U(0)!=0x0e000000 ||
       U(0x100)!=0x0e000000 || d[0x104] || U(0x108)!=48000 ||
       U(0x58)<PERIOD || U(0x7c)<PERIOD || U(0x10)<PCM ||
       !P(0x54) || !P(0x78) || !P(0xc)) return -1;
    State *s=(State *)(d+STATE_OFFSET);
    u32 consumed=0;
    U(0x5c)=U(0x80)=U(0x14)=0;
    u8 *burst=P(0x54);
    if(feed(s,src,count,burst,&consumed)) {
        u8 *mirror=P(0x78),*pcm=P(0xc);
        for(u32 i=0;i<PERIOD;i++)mirror[i]=burst[i];
        for(u32 i=0;i<PCM;i++)pcm[i]=0;
        U(0x18)=2; U(0x1c)=48000; U(0x14)=PCM;
        U(0x4c)=U(0x70)=0x0d000000;
        U(0x50)=U(0x74)=0x24000000;
        U(0x5c)=U(0x80)=PERIOD;
        U(0x60)=U(0x84)=8;
        U(0x64)=U(0x88)=192000;
    }
    return consumed;
}
#endif
