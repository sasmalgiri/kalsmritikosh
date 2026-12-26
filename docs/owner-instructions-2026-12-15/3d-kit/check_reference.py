#!/usr/bin/env python3
"""Check the fixture alone, or pass a native capture JSON path to compare projected points.
No network, app launch, customer data or third-party modules required.
"""
from pathlib import Path
import hashlib, json, math, sys

def require(ok, msg):
    if not ok:
        raise ValueError(msg)

def vec(a,b,t=1):
    return [x+t*y for x,y in zip(a,b)]

def dot(a,b):
    return sum(x*y for x,y in zip(a,b))

def cross(a,b):
    x,y,z=a
    u,v,w=b
    return [y*w-z*v,z*u-x*w,x*v-y*u]

def unit(a):
    m=math.sqrt(dot(a,a))
    return [x/m for x in a]

def check_xy(a,b,limit,msg):
    require(len(a)==len(b) and all(math.isfinite(x) for x in a+b) and math.dist(a,b)<=limit,msg)

def project(p,c):
    w,h=c["width"],c["height"]
    small=w<620
    y,t,d=c["yaw"],c["tilt"],c["distance"]
    d+=min(1,d/1000)*(abs(math.sin(y))*(81 if small else 125)+abs(math.sin(t-.36))*245)
    f=1000*min(w/(520 if small else 1000),(h-(37 if small else 0))/(695 if small else 602))
    r=[math.cos(y),0,-math.sin(y)]
    back=[math.sin(y)*math.cos(t),math.sin(t),math.cos(y)*math.cos(t)]
    up=cross(back,r)
    q=vec(p,c["target"],-1)
    distance=d-dot(q,back)
    require(distance>3 and distance<6000,"point outside camera range")
    return [w/2+f*dot(q,r)/distance,h/2-(17 if small else 0)-f*dot(q,up)/distance]

data=json.loads(Path(__file__).with_name("INV-2041-reference.json").read_text(encoding="utf8"))
nodes={x["id"]:x for x in data["nodes"]}
edges={x["id"]:x for x in data["links"]}
require(len(nodes)==9 and len(edges)==11 and len(data["poses"])==15,"reference sizes")
for x in data["sourceLines"]:
    require(hashlib.sha256(x["line"].encode()).hexdigest()==x["sha256"],"source line mismatch")
x=data["sourceLines"][2]
require(hashlib.sha256(x["line"].replace("Reverses P-42","Reverses P-41").encode()).hexdigest()!=x["sha256"],"changed line undetected")
for e in edges.values():
    require(e["from"] in nodes and e["to"] in nodes,"unknown endpoint")
require({n for n in data["traceIDs"]}=={"acct","b","inv","s2","s3","r"},"wrong trace")
s,c=math.sin(.36),math.cos(.36)
axis=[0,s,c]
for pose in data["poses"]:
    small=pose["width"]<620
    xyz={}
    for k,n in nodes.items():
        x,y,z=n["phone" if small else "desk"]
        pos=[(x-(261 if small else 505))*(1-z),0,0]
        pos=vec(pos,[0,c,-s],((329 if small else 297)-y)*(1-z))
        pos=vec(pos,axis,1000*z*pose["spread"])
        xyz[k]=pos
        check_xy(pos,pose["nodeXYZ"][k],.0001,k+" world")
        check_xy(project(pos,pose),pose["projectedXY"][k],.0001,k+" projection")
    for k,e in edges.items():
        a,b=xyz[e["from"]],xyz[e["to"]]
        side=unit(cross(unit(vec(b,a,-1)),axis))
        control=vec(vec(a,vec(b,a,-1),.5),side,e["bend"]*1.8)
        control=vec(control,axis,(58 if k=="e10" else 18)*pose["spread"])
        def curve(t):
            return [(1-t)**2*x + 2*(1-t)*t*m+t*t*y for x,m,y in zip(a,control,b)]
        def margin(i):
            return (.78 if small else 1)*(nodes[i]["radius"]-(8 if i=="acct" else 2))
        start,end=0,1
        while start<.35 and math.dist(a,curve(start))<margin(e["from"]):
            start+=.005
        while end>.65 and math.dist(b,curve(end))<margin(e["to"]):
            end-=.005
        check_xy(project(curve((start+end)/2),pose),pose["edgeMidXY"][k],.0001,k+" midpoint")
print("Reference OK. 3 source lines, 15 poses, 135 node positions, 165 curve midpoints.")
if len(sys.argv)==2:
    native=json.loads(Path(sys.argv[1]).read_text(encoding="utf8"))["poses"]
    idx={x["id"]:x for x in native}
    require(len(idx)==len(native)==15,"missing or repeated native poses")
    for pose in data["poses"]:
        other=idx[pose["id"]]
        for group,tolerance in [("projectedXY",2.0),("edgeMidXY",3.0)]:
            require(set(other[group])==set(pose[group]),"check IDs in "+group)
            for k,expected in pose[group].items():
                check_xy(expected,other[group][k],tolerance,pose["id"]+" "+k+" "+group+" outside tolerance")
    print("Native capture file matches reference tolerances. Still check rendered output and data behaviour.")
elif len(sys.argv)!=1:
    raise SystemExit("Usage: python3 check_reference.py [native-capture.json]")
