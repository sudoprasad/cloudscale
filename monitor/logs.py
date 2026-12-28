"""Ship one snapshot of lab pod logs to the port-forwarded Loki instance."""
import json, subprocess, time, urllib.request
def k(*args):
    return subprocess.check_output(["kubectl","--context","cloudscale","-n","cloudscale",*args],text=True)
streams=[]
for pod in k("get","pods","-l","app=api","-o","name").splitlines():
    lines=k("logs",pod,"--tail=80").splitlines()
    if lines:
        now=time.time_ns()-len(lines)
        streams.append({"stream":{"app":"api","pod":pod.split("/")[-1]},
                        "values":[[str(now+i),line] for i,line in enumerate(lines)]})
if not streams:
    raise SystemExit("No running API logs")
req=urllib.request.Request("http://127.0.0.1:13100/loki/api/v1/push",
    data=json.dumps({"streams":streams}).encode(),headers={"Content-Type":"application/json"})
with urllib.request.urlopen(req,timeout=10) as response:
    print("Loki",response.status,"streams",len(streams))
