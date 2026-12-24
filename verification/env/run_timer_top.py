"""Compile and run tb_timer_top in all configurations with Icarus Verilog.

Usage: python run_timer_top.py --work <folder> [--rtl <rtl folder>] [--old] [--tests 1,2,...]
--old leaves out the v0.22 functions, for a run on RTL v0.21.
The compiler is taken from PATH or from the environment variable OSSCAD (its bin folder).
Exit code 0 means that no test failed.
"""
import argparse
import os
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
IP = HERE.parents[1]
ROOT = IP.parent
CONFIGS = [(32, 0, 4, 4), (64, 0, 4, 4), (32, 1, 4, 4), (64, 1, 4, 4), (32, 0, 3, 2), (32, 0, 8, 8)]
TESTS = [1, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15, 16, 17, 18, 104, 106]
NEW = [20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 121, 129]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", required=True)
    ap.add_argument("--rtl", default=str(IP / "rtl"))
    ap.add_argument("--old", action="store_true")
    ap.add_argument("--tests")
    ap.add_argument("--configs", help="comma-separated configuration numbers, 0 to 5")
    a = ap.parse_args()
    osscad = os.environ.get("OSSCAD")
    env = dict(os.environ)
    if osscad:
        env["PATH"] = os.pathsep.join([osscad, str(Path(osscad).parent / "lib"), env["PATH"]])
    iverilog, vvp = (shutil.which(x, path=env["PATH"]) for x in ("iverilog", "vvp"))
    if not iverilog or not vvp:
        sys.exit("iverilog or vvp not found")
    work = Path(a.work)
    work.mkdir(parents=True, exist_ok=True)
    rtl = Path(a.rtl)
    files = []
    for line in (rtl / "filelist.f").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("//") and not line.startswith("#"):
            files.append(ROOT / line[6:] if line.startswith("../../") else rtl / line)
    have = {f.name for f in files}
    files += [f for d in ("rtl_lib", "rtl_cells") for f in sorted((ROOT / "000_Common" / d).glob("*.sv")) if f.name not in have]
    tests = [int(x) for x in a.tests.split(",")] if a.tests else TESTS + ([] if a.old else NEW)

    configs = [CONFIGS[int(x)] for x in a.configs.split(",")] if a.configs else CONFIGS

    def build(c):
        out = work / ("w%d_a%d_c%d_o%d.vvp" % c)
        cmd = [iverilog, "-g2012", "-s", "tb_timer_top", "-o", str(out), "-I", str(HERE)]
        cmd += ["-Ptb_timer_top.%s=%d" % kv for kv in zip(("TB_W", "TB_ASYNC", "TB_CAP", "TB_OUT"), c)]
        cmd += [] if a.old else ["-DTB_V022"]
        r = subprocess.run(cmd + [str(f) for f in files] + [str(HERE / "tb_timer_top.sv")], capture_output=True, text=True, env=env)
        (work / (out.stem + "_build.log")).write_text(r.stdout + r.stderr, encoding="utf-8")
        return r.returncode, out

    def run(job):
        out, t = job
        r = subprocess.run([vvp, "-n", str(out), "+TEST=%d" % t], capture_output=True, text=True, env=env)
        (work / ("%s_t%d.log" % (out.stem, t))).write_text(r.stdout + r.stderr, encoding="utf-8")
        res = [x for x in r.stdout.splitlines() if x.startswith("RESULT")]
        return out.stem, t, (res[-1].split()[1] if res else "FAIL")

    with ThreadPoolExecutor(4) as ex:
        built = list(ex.map(build, configs))
        for rc, out in built:
            if rc:
                sys.exit("compile failed: %s\n%s" % (out.stem, (work / (out.stem + "_build.log")).read_text()[:3000]))
        results = list(ex.map(run, [(out, t) for _, out in built for t in tests]))
    names = [out.stem for _, out in built]
    print("%-6s" % "test" + "".join("%-14s" % n for n in names))
    for t in tests:
        print("%-6d" % t + "".join("%-14s" % next(r[2] for r in results if r[0] == n and r[1] == t) for n in names))
    count = {k: sum(1 for r in results if r[2] == k) for k in ("PASS", "FAIL", "SKIP")}
    print("TOTAL", count)
    return 1 if count["FAIL"] else 0


if __name__ == "__main__":
    sys.exit(main())
