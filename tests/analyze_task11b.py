"""Offline paired CloudScale analysis. Python 3.8+, no dependencies."""
import argparse, csv, re, statistics as st
from pathlib import Path

def read(folder, peak):
    log = (folder/'k6.log').read_text()
    def match(regex, text=log):
        m = re.search(regex, text)
        if not m:
            raise ValueError(f'{folder}: missing {regex}')
        return m
    status = folder/'job-status.txt'
    if status.exists() and status.read_text().strip() != 'Complete':
        raise ValueError(f'{folder}: incomplete job')
    if int(match(r'\bvus\.+:.*?max=(\d+)')[1]) != peak:
        raise ValueError(f'{folder}: unexpected VU count')
    req = match(r'\bhttp_reqs\.+:\s*(\d+)\s+([\d.]+)/s')
    failed = match(r'http_req_failed\.+:.*?([0-9]+) out of (\d+)')
    if failed[2] != req[1]:
        raise ValueError(f'{folder}: request totals disagree')
    duration = match(r'http_req_duration\.+:([^\n]+)')[1]
    def ms(key):
        m = match(re.escape(key)+r'=([\d.]+)(ms|µs|us|μs|ns|s)',duration)
        return float(m[1])*{'ms':1,'s':1000,'µs':.001,'us':.001,'μs':.001,'ns':.000001}[m[2]]
    with (folder/'samples.csv').open() as f:
        rows = list(csv.DictReader(f))
    active = [r for r in rows if r['phase']=='test']
    cpu = max(int(r['hpa_cpu_percent']) for r in active if r['hpa_cpu_percent'])
    ready = max(int(r['ready']) for r in active)
    final = int(rows[-1]['ready'])
    return [int(req[1]),float(req[2]),*[ms(k) for k in ('avg','med','p(95)','p(99)')],int(failed[1]),cpu,ready,final]

def report(pairs, peak):
    out = [f'# CloudScale | {peak} peak VUs per run','',
           '| Trial | HPA peak CPU | Peak ready (fixed / HPA) | Final ready (fixed / HPA) | P99 ms (fixed / HPA) |',
           '|---|---:|---:|---:|---:|']
    for t,(a,b) in enumerate(pairs,1):
        out.append(f'| {t} | {b[7]}% | {a[8]} / {b[8]} | {a[9]} / {b[9]} | {a[5]:.2f} / {b[5]:.2f} |')
    out += ['', 'Each run has equal weight. Values are means ± sample SD. Change uses the fixed mean as baseline. Percentiles are averaged across runs, with no pooling of requests.', '',
            '| Metric | Fixed | HPA enabled | Change |','|---|---:|---:|---:|']
    for i,label in enumerate(['Requests','Requests/s','Average ms','Median ms','P95 ms','P99 ms','Failed requests','Peak CPU (%)']):
        x,y = [[pair[j][i] for pair in pairs] for j in (0,1)]
        fmt = lambda v: f'{st.mean(v):.2f} ± {st.stdev(v):.2f}'
        delta = f'{100*(st.mean(y)/st.mean(x)-1):+.2f}%' if sum(x) else '—'
        out.append(f'| {label} | {fmt(x)} | {fmt(y)} | {delta} |')
    out += ['', f'Across {len(pairs)} pairs, {sum(b[8]>2 for a,b in pairs)} HPA runs exceeded two ready replicas during load. '
            f'HTTP failures totaled {sum(r[6] for pair in pairs for r in pair):,} across {sum(r[0] for pair in pairs for r in pair):,} requests.',
            '', 'Each fixed run preceded its HPA run. Run order and changing cluster conditions could affect the comparison. Run-level summaries cannot establish when slow requests occurred or what caused them.']
    return '\n'.join(out)+'\n'

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--vus',type=int,default=60)
    p.add_argument('--trials',type=int,default=3)
    p.add_argument('--out',type=Path)
    args=p.parse_args()
    if args.trials<2: p.error('At least two trials required')
    root=Path('evidence/task11b')
    pairs=[[read(root/f'pair-{args.vus}-{t}'/mode,args.vus) for mode in ('fixed','scaled')] for t in range(1,args.trials+1)]
    result=report(pairs,args.vus)
    print(result)
    if args.out:
        if args.out.exists(): p.error('Output exists. Choose a fresh path.')
        with args.out.open('x',encoding='utf8') as f: f.write(result)
