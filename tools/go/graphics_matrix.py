#!/usr/bin/env python3
"""Sequential real-GPU smoke runs of official samples, with resumable results."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
import time

ROOT=Path(__file__).resolve().parents[2]

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("samples",nargs="*",default=["Base3D","Pbr","MeshBatch","Skin","Flows","Particles2d","GpuParticles"])
    p.add_argument("--local-hx2go",type=Path,required=True)
    p.add_argument("--tag",default="first")
    p.add_argument("--native-compiler",action="store_true")
    p.add_argument("--frames",type=int,default=30)
    p.add_argument("--resume",action="store_true")
    args=p.parse_args()
    out=ROOT/".platform-test/go/graphics-matrix"
    out.mkdir(parents=True,exist_ok=True)
    results_file=out/f"results-{args.tag}.json"
    results=json.loads(results_file.read_text()) if args.resume and results_file.is_file() else []
    done={r["sample"] for r in results}
    for sample in args.samples:
        if sample in done: continue
        start=time.monotonic()
        cmd=[sys.executable,str(ROOT/"tools/go/graphics.py"),sample,"--local-hx2go",str(args.local_hx2go),"--headless","--run","--smoke-frames",str(args.frames),*(["--native-compiler"] if args.native_compiler else [])]
        try:
            r=subprocess.run(cmd,cwd=ROOT,text=True,capture_output=True,timeout=900)
            code=r.returncode;log=r.stdout+r.stderr
        except subprocess.TimeoutExpired as e:
            code=124;log=str(e)
        (out/f"{args.tag}-{sample}.log").write_text(log)
        ok=code==0 and "HEAPS-GO-PRESENT-PASS" in log
        results.append({"sample":sample,"ok":ok,"exit":code,"seconds":round(time.monotonic()-start,2),"log":log[-12000:]})
        results_file.write_text(json.dumps(results,indent=2)+"\n")
        print(sample,"PASS" if ok else "FAIL",log[-500:],flush=True)
    print("SUMMARY",sum(r["ok"] for r in results),"/",len(results),flush=True)
    if any(not r["ok"] for r in results): raise SystemExit(1)
if __name__ == "__main__":main()
