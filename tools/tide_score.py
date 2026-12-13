"""Original score and Foley for the input replay, timed to game physics ticks."""
import numpy as np
from scipy import signal
from scipy.io.wavfile import write
R=48000
rng=np.random.default_rng(715)
gate=1658/30
N=(1658+510)*1600
mix=np.zeros((N,2))
def place(start,x,pan):
    k=round(start*R)
    n=min(len(x),N-k)
    if n>0:
        mix[k:k+n]+=x[:n,None]*np.sqrt([1-pan,1+pan])
def time(length):
    return np.arange(round(length*R))/R
def chime(start,note,vol=.065,dur=2.4,pan=0,bell=False):
    t=time(dur)
    hz=440*2**((note-69)/12)
    wave=0
    for m,w in [(1,1),(2.008,.28),(3.13 if bell else 3.001,.21),(4.38 if bell else 4.002,.08),(5.7,.04)]:
        wave+=w*np.sin(2*np.pi*hz*m*t)*np.exp(-t*(5.2+m*.88)/dur)
    place(start,wave*vol*np.minimum(t*150,1),pan)
def strings(start,note,dur,v,pan):
    t=time(dur)
    hz=440*2**((note-69)/12)
    env=np.sin(np.pi*t/dur)**1.4
    for det in [-.003,0,.003]:
        phase=t*hz*(1+det)*2*np.pi+.11*np.sin(2*np.pi*4.6*t)
        tone=sum(np.sin(phase*k+det*300)/k**1.7 for k in range(1,7))
        place(start,tone*v*env*(.9+.1*np.sin(3.4*t)),pan+det*100)
def wash(start,dur,low,high,vol,pan=0,hit=False):
    t=time(dur)
    x=signal.sosfilt(signal.butter(3,[low,high],fs=R,btype='bandpass',output='sos'),rng.standard_normal(len(t)))
    env=np.exp(-6*t/dur)*np.minimum(250*t,1) if hit else np.sin(np.pi*t/dur)**1.6
    place(start,x/np.std(x)*env*vol,pan)
def thud(at,v):
    t=time(1.35)
    place(at,np.sin(2*np.pi*(48*t+3.3*(1-np.exp(-30*t))))*np.exp(-6*t)*v*np.minimum(400*t,1),0)
    wash(at,1.25,55,370,v*.46,0,True)
    wash(at,.37,800,4500,v*.19,0,True)
def bubble(at,v,pan):
    t=time(.14)
    place(at,v*np.sin(6.283*(365*t+1880*t*t))*np.sin(t*np.pi/.14)*np.exp(-t*22),pan)
for i in range(14):
    wash(5*i,8,160,1400,.012,(-1)**i*.7)
    wash(5*i,8,2300,7000,.004,(-1)**i*-.55)
for i in range(85):
    bubble(rng.uniform(0,25.5),rng.uniform(.014,.056),rng.uniform(-.9,.9))
for k,notes in enumerate([[38,45,53,60,64],[34,41,50,57,60],[41,48,53,57,65],[36,43,52,55,62],[38,45,53,60,64],[34,41,50,57,60],[33,40,49,55,64]]):
    at=k*3.6
    for i,n in enumerate(notes):
        strings(at-.0,n,5.3,.016 if i<3 else .009,(i-2)*.2)
    for i,j in enumerate([1,2,4,3,2,3,4]):
        chime(at+.45*i,notes[j]+12,.046 if i else .069,2.8,.5*np.sin(i))
for at in [1.15,14.2,21.3,25.35]:
    for j,n in enumerate([74,81,77,76]):
        chime(at+j*.37,n,.088,3.4,j*.18-.3,True)
wash(9.9,1.6,340,2700,.044)
for at in [11.63,25.36,54.51]:
    chime(at,78,.11,3.1,0,True)
    chime(at,49,.155,4.6,0,True)
    thud(at,.16)
wash(11.54,1.6,60,260,.059)
wash(23.1,2.3,130,1500,.048)
wash(24.98,1.1,1200,5200,.072,0,True)
for k in range(14):
    at=25.7+k*1.92
    bass=[38,38,34,36,38,38,31,33,34,36,38,36,33,38][k]
    for n in [bass,bass+7,bass+12]:
        strings(at,n,2.8,.021,0)
    for j in range(8):
        chime(at+j*.24,bass+[12,19,24,19,12,19,26,24][j],.051,.58,.42*(-1)**j)
    for j in [0,.72,1.2]:
        thud(at+j,.123 if not j else .083)
for i in [65,460,900,1349]:
    at=26+i/60
    wash(at-.66,.75,970,3400,.039)
    wash(at,1.55,95,890,.06)
    bubble(at+.09,.127,0)
for i in [193,585,1021,1470]:
    at=26+i/60
    thud(at,.39)
    for j,n in enumerate([79,86,91,98]):
        chime(at+j*.066,n,.06,1.8,.59*(-1)**j,True)
    if i!=193:
        for j in range(6):
            chime(at+1.16+j*.22,92-j*2,.038,.7,.5*np.cos(j),True)
for i in [287,734,1601]:
    at=26+i/60
    wash(at-.21,.43,540,3700,.055)
    for j,n in enumerate([62,69,74,77,81]):
        chime(at+j*.061,n,.097,2.6,0,True)
    thud(at,.23)
thud(44.8,.22)
chime(52.65,38,.16,5)
wash(53,3.15,120,1900,.045)
for j in range(9):
    chime(gate+.36+j*.33,[50,57,62,65,69,74,77,81,88][j],.058,3.6,-.55+j*.13)
wash(gate+1.6,5.3,42,150,.079)
wash(gate+2.9,4.4,620,5800,.034)
thud(gate+3.61,.33)
for k,chord in enumerate([[34,41,50,57,65,69],[36,43,52,55,62,67],[38,45,54,57,64,69],[31,38,47,54,62,69],[38,45,50,54,61,64]]):
    at=gate+3.25+k*2.35
    for j,n in enumerate(chord):
        strings(at,n,4.55,.021 if j<3 else .014,(j-2.5)*.18)
        chime(at+1+j*.156,n+12,.059,3.35,.4*np.cos(j))
for j,n in enumerate([74,81,78,76,86]):
    chime(gate+10.45+j*.78,n,.082,4.5,0,True)
dry=mix.copy()
for s in [.11,.193,.31,.46,.622,.866,1.112,1.378]:
    k=int(R*s)
    mix[k:]+=dry[:-k,::-1]*(.185*np.exp(-s*1.65))
mix=np.tanh(mix*2.3)*.88
mix[-2*R:]*=np.linspace(1,0,2*R)[:,None]
write('.godot/tide.wav',R,(mix*32767).astype(np.int16))
