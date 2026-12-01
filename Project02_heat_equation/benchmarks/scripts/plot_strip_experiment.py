"""Plot single-thread CPU solve time versus the number of column strips."""

import argparse
import csv
import math
from pathlib import Path

import matplotlib

from plot_error_experiment import select_result


EXPERIMENT_DIR = Path(__file__).resolve().parent.parent / "performance_experiment"
DEFAULT_EXPERIMENT = "Strip_experiment"
WORKLOAD_FIELDS = ("nx", "ny", "thermal_diffusivity", "dt", "steps")
INTEGER_FIELDS = {"partition_count", "nx", "ny", "steps"}


def read_results(path):
    rows = []
    with path.open(newline="", encoding="utf-8-sig") as source:
        reader = csv.DictReader(source)
        columns = set(reader.fieldnames or ())
        count_field = "partition_count" if "partition_count" in columns else "partition_cout"
        required = {count_field, *WORKLOAD_FIELDS, "ns_per_calu"}
        if not required <= columns:
            raise ValueError(f"{path}: missing columns {sorted(required - columns)}")

        for record in reader:
            location = f"{path}:{reader.line_num}"
            if None in record or any(record[name] is None for name in required):
                raise ValueError(f"{location}: incomplete or extra CSV fields")
            record["partition_count"] = record[count_field]
            try:
                row = {
                    name: (int if name in INTEGER_FIELDS else float)(record[name])
                    for name in ("partition_count", *WORKLOAD_FIELDS, "ns_per_calu")
                }
            except ValueError as error:
                raise ValueError(f"{location}: {error}") from error
            if any(not math.isfinite(value) or value <= 0 for value in row.values()):
                raise ValueError(f"{location}: counts, parameters and time must be finite and positive")
            if row["nx"] < 3 or row["ny"] < 3:
                raise ValueError(f"{location}: grid dimensions must be at least 3")
            rows.append(row)

    if not rows:
        raise ValueError(f"{path}: no measurements")
    for name in WORKLOAD_FIELDS:
        if len({row[name] for row in rows}) != 1:
            raise ValueError(f"{path}: {name} must stay fixed during the strip scan")
    if len({row["partition_count"] for row in rows}) != len(rows):
        raise ValueError(f"{path}: expected one measurement per requested strip count")
    return sorted(rows, key=lambda row: row["partition_count"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--experiment", default=DEFAULT_EXPERIMENT, metavar="NAME",
                        help="result filename prefix (default: %(default)s)")
    parser.add_argument("--timestamp", metavar="YYYYMMDD_HHMMSS",
                        help="plot a specific run instead of the latest result")
    parser.add_argument("--show", action="store_true", help="also open a plot window")
    args = parser.parse_args()

    if not args.show:
        matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.ticker import MaxNLocator

    try:
        result_path, timestamp = select_result(
            EXPERIMENT_DIR / "results", args.experiment, args.timestamp)
        rows = read_results(result_path)
    except (OSError, ValueError, OverflowError) as error:
        parser.error(str(error))

    config = rows[0]
    counts = [row["partition_count"] for row in rows]
    timings = [row["ns_per_calu"] for row in rows]
    best = min(rows, key=lambda row: row["ns_per_calu"])
    best_count, best_time = best["partition_count"], best["ns_per_calu"]

    fig, ax = plt.subplots(figsize=(9, 5), layout="constrained")
    ax.plot(counts, timings, color="#2563eb", marker="o", markersize=3,
            linewidth=1.4, label="Measured solve time")
    if counts[0] == 1:
        baseline = timings[0]
        ax.axhline(baseline, color="#64748b", linestyle="--", linewidth=1.2,
                   label=f"One strip: {baseline:.4f} ns")
        print(f"Relative to the one-strip run: {baseline / best_time:.3f}x")
    ax.scatter(best_count, best_time, s=52, color="#d97706", zorder=3,
               label=f"Fastest observed: {best_count} strips, {best_time:.4f} ns")

    run = f" | {timestamp}" if timestamp else ""
    ax.set_title(f"CPU column strip scan{run}\n"
                 f"{config['nx']:,} × {config['ny']:,} grid | {config['steps']} steps"
                 f" | dt={config['dt']:g} | alpha={config['thermal_diffusivity']:g}")
    ax.set_xlabel("Requested column strips (single CPU thread)")
    ax.set_ylabel("Solve wall time / (nx × ny × steps) (ns)")
    ax.xaxis.set_major_locator(MaxNLocator(nbins=8, integer=True))
    ax.grid(True, alpha=0.25)
    ax.legend()

    suffix = f"_{timestamp}" if timestamp else ""
    figure_path = EXPERIMENT_DIR / "figures" / f"{args.experiment}{suffix}.png"
    figure_path.parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(figure_path, dpi=200)
    print(f"Input: {result_path}")
    print(f"Measurements: {len(rows)} | Fastest: {best_count} strips at {best_time:.6g} ns")
    print(f"Figure written to: {figure_path}")
    if args.show:
        plt.show()
    plt.close(fig)


if __name__ == "__main__":
    main()
