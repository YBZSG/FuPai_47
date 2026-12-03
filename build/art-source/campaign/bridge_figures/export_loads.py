"""Keep the carried props from the original actors without exporting their old bodies."""
from pathlib import Path
from copy import deepcopy
import struct,json,sys
from reduce_figures import load_glb

def extract(src,target,prop):
    j,raw=load_glb(src)
    d={"asset":{"version":"2.0"},"scenes":[{"nodes":[0]}],"scene":0,"nodes":[],"meshes":[],"accessors":[],"bufferViews":[]}
    binary=bytearray();views={};accessors={}
    def acc(i):
        if i in accessors:return accessors[i]
        a=deepcopy(j["accessors"][i]);idx=a["bufferView"]
        if idx not in views:
            b=deepcopy(j["bufferViews"][idx]);o=b.get("byteOffset",0);size=b["byteLength"]
            binary.extend(bytes((-len(binary))%4));b["byteOffset"]=len(binary);binary.extend(raw[o:o+size])
            views[idx]=len(d["bufferViews"]);d["bufferViews"].append(b)
        a["bufferView"]=views[idx];accessors[i]=len(d["accessors"]);d["accessors"].append(a)
        return accessors[i]
    def node(i):
        x=j["nodes"][i];n=deepcopy(x);out=len(d["nodes"]);d["nodes"].append(n);n["name"]=n["name"].split("__")[-1]
        if "mesh" in n:
            m=deepcopy(j["meshes"][n["mesh"]]);n["mesh"]=len(d["meshes"]);d["meshes"].append(m)
            for p in m["primitives"]:
                p["indices"]=acc(p["indices"]);p["attributes"]={k:acc(v) for k,v in p["attributes"].items()}
        if "children" in n:n["children"]=[node(k) for k in x["children"]]
        return out
    node(next(i for i,n in enumerate(j["nodes"]) if n["name"].endswith("__"+prop)))
    d["nodes"][0].pop("translation",None)
    binary.extend(bytes((-len(binary))%4));d["buffers"]=[{"byteLength":len(binary)}]
    h=json.dumps(d,separators=(",",":")).encode();h+=b" "*((-len(h))%4)
    target.write_bytes(struct.pack("<4sII",b"glTF",2,28+len(h)+len(binary))+struct.pack("<I4s",len(h),b"JSON")+h+struct.pack("<I4s",len(binary),b"BIN\0")+binary)
if __name__=="__main__":
    base=Path(sys.argv[1]);out=Path(sys.argv[2])
    for who,prop in (("thrower","StoneHeld"),("porter","Yoke")):extract(base/(who+".glb"),out/(prop+".glb"),prop)

