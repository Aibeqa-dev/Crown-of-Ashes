import numpy as np
from scipy.spatial.transform import Rotation as R
def load(path,step=4):
    """global positions (metres) and rotations of a CMU recording in BVH, 120 frames a second thinned by step"""
    T=open(path).read().split('MOTION'); names=[];par=[];off=[];ch=[];st=[]
    for l in T[0].split('\n'):
        w=l.split()
        if not w: continue
        if w[0] in('ROOT','JOINT'): names.append(w[1]);par.append(st[-1] if st else -1);off.append(0);ch.append(0);cur=len(names)-1
        elif w[0]=='End': cur=None
        elif w[0]=='{': st.append(cur if cur is not None else -9)
        elif w[0]=='}': st.pop()
        elif w[0]=='OFFSET' and st[-1]!=-9: off[st[-1]]=[float(x) for x in w[1:]]
        elif w[0]=='CHANNELS': ch[st[-1]]=int(w[1])
    L=T[1].strip().split('\n')[2:]; D=np.array([l.split() for l in L[1::step]],float)
    P=np.zeros((len(D),len(names),3)); M=np.zeros((len(D),len(names),3,3)); k=0; off=np.array(off,float)
    for j,n in enumerate(names):
        if ch[j]==6: pos=D[:,k:k+3]; k+=3
        q=R.from_euler('ZYX',D[:,k:k+3],degrees=True).as_matrix(); k+=3
        if par[j]<0: P[:,j]=pos+off[j]; M[:,j]=q
        else: M[:,j]=M[:,par[j]]@q; P[:,j]=P[:,par[j]]+np.einsum('fij,j->fi',M[:,par[j]],off[j])
    return names,np.array(par),P*.056444,M
