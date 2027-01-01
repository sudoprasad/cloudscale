"""CloudScale Task 11B. Run from the project root with Python 3.8+."""
import argparse
import os
import tempfile
import csv
import hashlib
import json
import re
import subprocess
import sys
import time
from pathlib import Path

K = ['kubectl', '--context', 'cloudscale', '-n', 'cloudscale']
def k(*args, obj=None):
    p = subprocess.run(K + list(args), text=True, capture_output=True,
                       input=json.dumps(obj) if obj is not None else None, timeout=35)
    if p.returncode:
        raise RuntimeError(' '.join(args[:3]) + ': ' + p.stderr.strip())
    return p.stdout

def get(kind, *args):
    return json.loads(k('get', kind, *args, '-o', 'json'))

def check(ok, msg):
    if not ok:
        raise RuntimeError(msg)

def cap(old, new):
    patch = [{'op':'test','path':'/spec/maxReplicas','value':old},
             {'op':'replace','path':'/spec/maxReplicas','value':new}]
    k('patch','hpa','api','--type=json','-p',json.dumps(patch))

def state(limit):
    h = get('hpa','api')
    check(h['spec']['maxReplicas'] == limit, 'HPA limit changed externally')
    s = h.get('status', {})
    cpu = next((m['resource']['current'].get('averageUtilization')
                for m in s.get('currentMetrics', [])
                if m.get('resource',{}).get('name') == 'cpu'), None)
    d = get('deployment','api')
    return cpu, s.get('desiredReplicas'), d['spec']['replicas'], d['status'].get('readyReplicas',0)

def idle(limit):
    for _ in range(36):
        cpu, desired, replicas, ready = state(limit)
        if cpu is not None and cpu < 55 and desired == replicas == ready == 2:
            return
        time.sleep(5)
    raise RuntimeError('Expected two ready replicas and CPU below 55%. Check kubectl describe hpa api.')

def run(folder, mode, job, script, limit):
    folder.mkdir()
    name = folder.parent.name + '-' + mode
    job['metadata']['name'] = name
    pod = job['spec']['template']['spec']
    next(v for v in pod['volumes'] if v['name']=='scripts')['configMap']['name'] = name
    cm = {'apiVersion':'v1','kind':'ConfigMap','metadata':{'name':name},'data':{'load.js':script}}
    print(mode, 'starting', flush=True)
    created = []
    rows = []
    try:
        for kind, obj in [('configmap',cm),('job',job)]:
            k('create','-f','-',obj=obj)
            created.append(kind)
        start = time.monotonic()
        finished = None
        with (folder/'samples.csv').open('x') as f, (folder/'resources.txt').open('x') as resources:
            w = csv.writer(f)
            w.writerow(['seconds','phase','hpa_cpu_percent','hpa_desired','deployment_desired','ready'])
            while True:
                t = int(time.monotonic()-start)
                cpu, desired, replicas, ready = state(limit)
                row = (t,'cooldown' if finished is not None else 'test',cpu,desired,replicas,ready)
                rows.append(row)
                w.writerow(row)
                f.flush()
                resources.write(f'\n{t}s\n' + k('top','pods'))
                resources.flush()
                if len(rows)%6 == 1:
                    print(mode, t, 's', row[1], 'CPU %', cpu, 'desired', desired, 'ready', ready, flush=True)
                if finished is None:
                    status = get('job',name).get('status',{})
                    flags = [c['type'] for c in status.get('conditions',[]) if c['status']=='True']
                    if 'Complete' in flags or 'Failed' in flags:
                        finished = t
                        log = k('logs','job/'+name)
                        (folder/'k6.log').write_text(log)
                        result = 'Complete' if 'Complete' in flags else 'Failed'
                        (folder/'job-status.txt').write_text(result+'\n')
                        print(mode, result, flush=True)
                        check(result=='Complete' or 'http_reqs' in log, 'k6 failed. Inspect k6.log')
                    check(t < 450, 'Job timed out')
                if finished is not None and t-finished >= (90 if limit==2 else 180):
                    break
                time.sleep(5)
        (folder/'hpa.txt').write_text(k('describe','hpa','api'))
        return rows,log,result
    finally:
        if 'job' in created and not (folder/'k6.log').exists():
            try:
                (folder/'partial.log').write_text(k('logs','job/'+name,'--pod-running-timeout=5s'))
            except Exception as e:
                print(e, file=sys.stderr)
        for kind in reversed(created):
            try:
                k('delete',kind,name,'--ignore-not-found','--timeout=25s')
            except Exception as e:
                print('Check cleanup of',kind,name,e,file=sys.stderr)

def report(mode, data, peak):
    rows,log,result = data
    active = [r for r in rows if r[1]=='test']
    cpu = [r[2] for r in active if r[2] is not None]
    lines = [line.strip() for line in log.splitlines()
             if re.search(r'\b(checks|http_req_duration|http_req_failed|http_reqs|vus|vus_max)\.+:',line)]
    actual = re.search(r'\bvus\.+:.*?max=(\d+)',log)
    reached = actual and int(actual[1])==peak
    first = next((str(r[0])+'s' for r in rows if r[5]>2),'never observed')
    good = result=='Complete' and reached and cpu and (mode!='fixed' or all(r[4:]==(2,2) for r in active))
    transitions = []
    last = None
    for t,phase,util,want,count,ready in rows:
        if (want,ready)!=last:
            transitions.append(f'{t}s {phase} CPU={util}% desired={want} ready={ready}')
            last = (want,ready)
    return '\n'.join([f'{mode} | Job {result} | {"OK" if good else "REVIEW"}',
        f'Observed peak VUs: {actual[1] if actual else "unknown"} / requested {peak}',
        f'Peak HPA CPU during test: {max(cpu) if cpu else "unknown"}% (target 55%)',
        f'Ready during test: {min(r[5] for r in active)} to {max(r[5] for r in active)}',
        f'First >2 ready since Job creation (sampled): {first}',
        f'Final ready after cooldown: {rows[-1][5]}'] + transitions + lines)+'\n', bool(good)

def publish(path, text):
    # Publish a completed file only. A hard link never replaces an existing path.
    with tempfile.NamedTemporaryFile(dir=path.parent, mode='w', encoding='utf-8') as f:
        f.write(text)
        f.flush()
        os.fsync(f.fileno())
        os.link(f.name, path)
    check(path.stat().st_size==len(text.encode()), 'Summary size mismatch')

def read_run(folder):
    with (folder/'samples.csv').open() as f:
        rows = [(int(t),phase,*[int(v) if v else None for v in fields])
                for t,phase,*fields in csv.reader(f) if t!='seconds']
    status = folder/'job-status.txt'
    result = status.read_text().strip() if status.exists() else 'unrecorded'
    return rows,(folder/'k6.log').read_text(),result

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--vus',type=int,required=True)
    p.add_argument('--trial',type=int,required=True)
    p.add_argument('--review',action='store_true',help='Read existing results offline without changing evidence')
    a = p.parse_args()
    check(a.vus>=5 and a.trial>0,'Use at least 5 VUs and a positive trial number')
    root = Path('evidence/task11b')/f'pair-{a.vus}-{a.trial}'
    if a.review:
        for mode in ('fixed','scaled'):
            print(report(mode,read_run(root/mode),a.vus)[0])
        return
    check(not root.exists(),f'{root} exists. Choose another --trial.')
    script = Path('tests/load.js').read_text()
    check('__ENV.PEAK' in script,'Expected __ENV.PEAK in tests/load.js')
    job = json.loads(k('create','--dry-run=client','-f','k8s/load.yaml','-o','json'))
    check(job['kind']=='Job' and job['metadata'].get('namespace','cloudscale')=='cloudscale','Check load Job')
    pod = job['spec']['template']['spec']
    container = next(c for c in pod['containers'] if c['name']=='k6')
    env = next(e for e in container['env'] if e['name']=='PEAK')
    env['value'] = str(a.vus)
    check(any(v.get('configMap') and v['name']=='scripts' for v in pod['volumes']),'Expected scripts volume')
    h = get('hpa','api')
    spec = h['spec']
    check(spec['scaleTargetRef']['name']=='api' and spec['scaleTargetRef']['kind']=='Deployment'
          and spec['minReplicas']==2 and spec['maxReplicas']==5 and len(spec['metrics'])==1
          and spec['metrics'][0]['resource']['name']=='cpu'
          and spec['metrics'][0]['resource']['target']['averageUtilization']==55,'Expected api HPA 2–5, CPU 55%')
    for j in get('jobs')['items']:
        check(any(c['type'] in ('Complete','Failed') and c['status']=='True'
                  for c in j.get('status',{}).get('conditions',[])), 'Another Job is unfinished')
    k('top','pods')
    idle(5)
    root.mkdir(parents=True,exist_ok=False)
    print('Evidence:',root,flush=True)
    (root/'settings.json').write_text(json.dumps(dict(vus=a.vus,trial=a.trial,hpa=spec,
        load_sha256=hashlib.sha256(script.encode()).hexdigest(),image=container['image']),indent=2))
    ok = True
    sections = []
    for mode in ('fixed','scaled'):
        if mode=='fixed':
            try:
                cap(5,2)
                idle(2)
                data = run(root/mode,mode,job,script,2)
            finally:
                if get('hpa','api')['spec']['maxReplicas']==2:
                    cap(2,5)
        else:
            idle(5)
            data = run(root/mode,mode,job,script,5)
        section, valid = report(mode,data,a.vus)
        publish(root/mode/'summary.txt',section)
        sections.append(section)
        print(section,flush=True)
        ok = ok and valid
    publish(root/'summary.txt','\n'.join(sections))
    print('Saved',root/'summary.txt')
    check(ok,'Review summary and logs before using this comparison.')

if __name__=='__main__':
    try:
        main()
    except (Exception,KeyboardInterrupt) as exc:
        sys.exit(f'Stopped: {exc or type(exc).__name__}. Check kubectl --context cloudscale -n cloudscale get hpa api')
