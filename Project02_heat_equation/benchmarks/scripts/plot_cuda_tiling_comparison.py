"""Plot direct and shared-memory CUDA timings from the same benchmark run."""

import argparse
import csv
import math
from pathlib import Path

import matplotlib

from plot_error_experiment import select_result


EXPERIMENT_DIR = Path(__file__).resolve().parent.parent / "cuda_experiment"
DEFAULT_EXPERIMENT = "cuda_experiment"
TILED_BLOCK = "32 × 4"  # Fixed by numerical_solve_cuda_tiled; absent from the CSV.
WORKLOAD_FIELDS = ("nx", "ny", "thermal_diffusivity", "dt", "steps")
# All four timing columns are already divided by nx * ny * steps in the writer.
TIMING_PANELS = (
    ("Full solve call", "total_ns_per_calu", "tiled_total_time_ns"),
    ("Device advance (CUDA events)", "kernel_ns_per_calu", "tiled_kernel_time_ns"),
)
INTEGER_FIELDS = {"threads", "nx", "ny", "steps"}


def read_results(path):
    fields = ("threads", *WORKLOAD_FIELDS,
              *(field for _, direct, tiled in TIMING_PANELS for field in (direct, tiled)))
    with path.open(newline="", encoding="utf-8-sig") as source:
        reader = csv.DictReader(source)
        missing = set(fields) - set(reader.fieldnames or ())
        if missing:
            raise ValueError(f"{path}: missing tiling comparison columns {sorted(missing)}")

        rows = []
        for record in reader:
            try:
                if None in record:
                    raise ValueError("unexpected extra CSV fields")
                row = {field: (int if field in INTEGER_FIELDS else float)(record[field])
                       for field in fields}
                if any(not math.isfinite(value) or value <= 0 for value in row.values()):
                    raise ValueError("all parameters and timings must be finite and positive")
            except (TypeError, ValueError, OverflowError) as error:
                raise ValueError(f"{path}:{reader.line_num}: {error}") from error
            rows.append(row)

    if not rows:
        raise ValueError(f"{path}: no measurements")
    if len({row["threads"] for row in rows}) != len(rows):
        raise ValueError(f"{path}: expected one measurement per direct block size")
    for field in WORKLOAD_FIELDS:
        if len({row[field] for row in rows}) != 1:
            raise ValueError(f"{path}: {field} changes within the run")
    return sorted(rows, key=lambda row: row["threads"])


def plot_run(plt, rows, timestamp):
    fig, axes = plt.subplots(1, 2, figsize=(11, 5.2), sharey=True, layout="constrained")
    threads = [row["threads"] for row in rows]
    for ax, (title, direct, tiled) in zip(axes, TIMING_PANELS):
        ax.plot(threads, [row[direct] for row in rows], color="#2563eb", marker="o",
                markersize=4, linewidth=1.7, label="Direct global loads")
        # The tiled launch uses the same block shape in every row of the direct sweep.
        ax.scatter(threads, [row[tiled] for row in rows], color="#d97706", marker="D",
                   s=30, zorder=3, label=f"Shared memory ({TILED_BLOCK} threads)")
        ax.set_xscale("log", base=2)
        ax.set_xticks(threads, [str(count) for count in threads])
        ax.set_xlabel("Direct version threads per block")
        ax.set_title(title)
        ax.grid(True, alpha=0.25)
        ax.legend()

    axes[0].set_ylabel("Time / (nx × ny × steps) (ns)")
    config = rows[0]
    run = f" | {timestamp}" if timestamp else ""
    fig.suptitle(f"CUDA stencil: direct loads vs shared-memory tiling{run}\n"
                 f"{config['nx']:,} × {config['ny']:,} grid | {config['steps']} steps"
                 f" | dt={config['dt']:g} | alpha={config['thermal_diffusivity']:g}")
    fig.supxlabel("Each orange point is a repeat at the fixed tiled block shape.\n"
                  "The benchmark runs tiled on the field advanced by direct in that row.",
                  fontsize=9)
    return fig


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--experiment", default=DEFAULT_EXPERIMENT, metavar="NAME")
    parser.add_argument("--timestamp", action="append", metavar="YYYYMMDD_HHMMSS",
                        help="run to plot, repeatable (default: latest run)")
    parser.add_argument("--show", action="store_true", help="also open the plot windows")
    args = parser.parse_args()

    if not args.show:
        matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    try:
        for requested_timestamp in args.timestamp or [None]:
            path, timestamp = select_result(
                EXPERIMENT_DIR / "results", args.experiment, requested_timestamp)
            rows = read_results(path)
            fig = plot_run(plt, rows, timestamp)
            suffix = f"_{timestamp}" if timestamp else ""
            figure_path = EXPERIMENT_DIR / "figures" / f"{args.experiment}_tiling{suffix}.png"
            figure_path.parent.mkdir(parents=True, exist_ok=True)
            fig.savefig(figure_path, dpi=200)
            print(f"{path.name}: {len(rows)} measurements -> {figure_path}")
            if not args.show:
                plt.close(fig)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    if args.show:
        plt.show()


if __name__ == "__main__":
    main()
