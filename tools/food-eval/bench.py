"""Time one photo on one CPU thread and record peak memory, one fresh process per model.

build/rt/bin/python bench.py               every model the app's TFLite 2.14 can run
build/rtnew/bin/python bench.py dq8        the dynamic-range files on LiteRT

Each model runs in its own `taskset -c 6` subprocess: 5 warm-up runs, then the median
of 30. Peak memory is the process's peak RSS minus its RSS before the model was loaded.
"""
import json
import resource
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).parent
BUILD = HERE / "build"

CHILD = r"""
import json, resource, statistics, sys, time
import numpy as np
try:
    from tflite_runtime.interpreter import Interpreter
except ImportError:
    from ai_edge_litert.interpreter import Interpreter
def rss_mb():
    return int(open("/proc/self/statm").read().split()[1]) * 4096 / 2**20
base = rss_mb()
it = Interpreter(model_path=sys.argv[1], num_threads=1)
it.allocate_tensors()
i = it.get_input_details()[0]
x = (np.random.RandomState(0).rand(*i["shape"]) * 255).astype(i["dtype"])
times = []
for n in range(35):
    t = time.perf_counter()
    it.set_tensor(i["index"], x)
    it.invoke()
    it.get_tensor(it.get_output_details()[0]["index"])
    if n >= 5:
        times.append((time.perf_counter() - t) * 1000)
peak = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 1024
print(json.dumps({"median_ms": statistics.median(times), "p90_ms": sorted(times)[26],
                  "peak_mb": peak - base, "peak_rss_mb": peak}))
"""


def main():
    variant = sys.argv[1] if len(sys.argv) > 1 else "wo8"
    models = sorted((BUILD / "models").glob(f"*-{variant}.tflite"))
    if variant == "wo8":
        models.insert(0, HERE / "../../app/src/main/assets/food/model.tflite")
    runtime = "litert" if variant == "dq8" else "tflite-2.14"
    out = {}
    for m in models:
        r = subprocess.run(["taskset", "-c", "6", sys.executable, "-c", CHILD, str(m)],
                           capture_output=True, text=True)
        line = r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr[-300:]
        name = "aiy-food-v1" if m.name == "model.tflite" else m.stem
        out[name] = json.loads(line) | {"runtime": runtime, "bytes": m.stat().st_size}
        print(name, out[name], flush=True)
    (BUILD / "results").mkdir(exist_ok=True)
    (BUILD / "results" / f"bench-{variant}.json").write_text(json.dumps(out, indent=1))


if __name__ == "__main__":
    main()
