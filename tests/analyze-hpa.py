import csv
import sys
from pathlib import Path
from datetime import datetime

if len(sys.argv) != 2:
    raise SystemExit(
        "Usage: python3 tests/analyze-hpa.py scaled-1"
    )

run = sys.argv[1]

directory = Path("evidence/task11")
source = directory / f"{run}-hpa.csv"

if not source.exists():
    raise SystemExit(f"Missing file: {source}")

with source.open(newline="") as file:
    rows = list(csv.DictReader(file))

if not rows:
    raise SystemExit("No HPA observations found")

for row in rows:
    for key in [
        "ElapsedSeconds",
        "CurrentReplicas",
        "DesiredReplicas",
        "ReadyReplicas",
        "AvailableReplicas"
    ]:
        row[key] = int(row[key])

    row["CPUPercent"] = (
        float(row["CPUPercent"])
        if row["CPUPercent"] != "NA"
        else None
    )

cpu = [
    row["CPUPercent"]
    for row in rows
    if row["CPUPercent"] is not None
]

target = float(rows[0]["TargetCPU"])

output = []

def report(text=""):
    print(text)
    output.append(text)

report("========================================")
report(f"HPA EXPERIMENT ANALYSIS: {run}")
report("========================================")

report(f"Total observations: {len(rows)}")
report(f"Valid CPU samples: {len(cpu)}")

if cpu:
    report(f"Target CPU utilization: {target:.1f}%")
    report(f"Peak CPU utilization: {max(cpu):.2f}%")

    above = sum(value > target for value in cpu)
    tolerance = sum(value > target * 1.1 for value in cpu)

    report(f"Samples above target: {above}/{len(cpu)}")
    report(f"Samples above default upper tolerance: {tolerance}/{len(cpu)}")

report(
    f"Maximum desired replicas: "
    f"{max(r['DesiredReplicas'] for r in rows)}"
)

report(
    f"Maximum ready replicas: "
    f"{max(r['ReadyReplicas'] for r in rows)}"
)

report(
    f"Minimum ready replicas: "
    f"{min(r['ReadyReplicas'] for r in rows)}"
)

report(
    f"Final ready replicas: "
    f"{rows[-1]['ReadyReplicas']}"
)

decision = next(
    (r for r in rows if r["DesiredReplicas"] > 2),
    None
)

ready = next(
    (r for r in rows if r["ReadyReplicas"] > 2),
    None
)

report()
report("===== SCALING BEHAVIOR =====")

if decision:
    report(
        f"First scale-up decision observed at: "
        f"{decision['ElapsedSeconds']} seconds"
    )
    report(f"Decision timestamp: {decision['TimestampUTC']}")
else:
    report("No scale-up decision observed.")

if ready:
    report(
        f"First additional ready replica observed at: "
        f"{ready['ElapsedSeconds']} seconds"
    )

    report(f"Ready timestamp: {ready['TimestampUTC']}")

    if decision:
        delay = (
            ready["ElapsedSeconds"]
            - decision["ElapsedSeconds"]
        )
        report(f"Observed decision-to-readiness delay: {delay}s")

    down = next(
        (r for r in rows
         if r["ElapsedSeconds"] > ready["ElapsedSeconds"]
         and r["ReadyReplicas"] == 2
         and r["DesiredReplicas"] == 2),
        None
    )

    if down:
        report(
            f"First return to two replicas: "
            f"{down['ElapsedSeconds']} seconds"
        )
        report(f"Scale-down timestamp: {down['TimestampUTC']}")
    else:
        report("Return to two replicas was not observed.")
else:
    report("No additional ready replica observed.")

report()
report("===== REPLICA TRANSITIONS =====")

previous = None

for row in rows:
    state = (
        row["DesiredReplicas"],
        row["ReadyReplicas"]
    )

    if state != previous:
        report(
            f"Time={row['ElapsedSeconds']}s | "
            f"CPU={row['CPUPercent']}% | "
            f"Desired={state[0]} | Ready={state[1]}"
        )
        previous = state

report()
report("Times are relative to HPA recorder startup.")
report("Measurements are approximate due to polling.")

destination = directory / f"{run}-hpa-summary.txt"

destination.write_text("\n".join(output) + "\n")

print(f"\nSaved report: {destination}")
