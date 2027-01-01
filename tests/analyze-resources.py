import csv
import sys
import statistics
from collections import defaultdict
from pathlib import Path

if len(sys.argv) != 2:
    raise SystemExit(
        "Usage: python3 tests/analyze-resources.py fixed-1"
    )

run = sys.argv[1]

directory = Path("evidence/task10")
source = directory / f"{run}-resources.csv"

if not source.exists():
    raise SystemExit(f"File missing: {source}")

pods = defaultdict(list)
samples = defaultdict(list)
replicas = []

with source.open(newline="") as file:
    for row in csv.DictReader(file):

        pod = row["Pod"]
        cpu = float(row["CPU_m"])
        memory = float(row["Memory_MiB"])

        pods[pod].append((cpu, memory))

        if pod.startswith("api-"):
            samples[row["TimestampUTC"]].append(
                (cpu, memory)
            )

        replicas.append(int(row["ReadyReplicas"]))

if not samples:
    raise SystemExit("No API samples found")

lines = []

def report(text=""):
    print(text)
    lines.append(text)

report("========================================")
report(f"CLOUDSCALE RESOURCE ANALYSIS: {run}")
report("========================================")

for pod, values in sorted(pods.items()):

    cpu = [v[0] for v in values]
    memory = [v[1] for v in values]

    report()
    report(f"Pod: {pod}")
    report(f"Samples: {len(values)}")
    report(f"Average CPU: {statistics.mean(cpu):.2f}m")
    report(f"Peak CPU: {max(cpu):.2f}m")
    report(f"Average Memory: {statistics.mean(memory):.2f} MiB")
    report(f"Peak Memory: {max(memory):.2f} MiB")

total_cpu = [
    sum(v[0] for v in timestamp)
    for timestamp in samples.values()
]

total_memory = [
    sum(v[1] for v in timestamp)
    for timestamp in samples.values()
]

average_cpu_per_pod = [
    statistics.mean(v[0] for v in timestamp)
    for timestamp in samples.values()
]

report()
report("===== COMBINED API STATISTICS =====")
report(f"API sample intervals: {len(samples)}")
report(f"Average combined CPU: {statistics.mean(total_cpu):.2f}m")
report(f"Peak combined CPU: {max(total_cpu):.2f}m")
report(f"Average combined memory: {statistics.mean(total_memory):.2f} MiB")
report(f"Peak combined memory: {max(total_memory):.2f} MiB")
report(f"Peak average CPU per pod: {max(average_cpu_per_pod):.2f}m")
report(f"Minimum ready replicas: {min(replicas)}")
report(f"Maximum ready replicas: {max(replicas)}")

utilization = [
    cpu / 200 * 100
    for cpu in average_cpu_per_pod
]

above_target = sum(value > 55 for value in utilization)

report(f"Peak CPU request utilization: {max(utilization):.2f}%")
report(f"Samples above 55% target: {above_target}/{len(utilization)}")

report()
report("Measured across the complete resource recording window.")

output = directory / f"{run}-resource-summary.txt"
output.write_text("\n".join(lines) + "\n")

print(f"\nSaved report: {output}")
