"""Coverage run of the Timer with Verilator: build, run all tests and merge, for each configuration. Linux or WSL.

  timer_cov_sim.py --work <folder> [--configs 0,7] [--jobs 6] [--keep]

<folder> gets <name>.pkl for each configuration: {(kind, module, line, column, point): hits}, summed over the
instances of a module, with kind line, expr or toggle. The build folder needs about 1 GB for each configuration
and is removed after the run. A test that fails ends the run with an error at the end.

Tool: Verilator 5.054. Its verilated_cov.h counts the toggles of signals wider than 64 bits in the wrong words
(the loop over the bits of a word does not stop at the end of the word). A corrected copy is used when the text of the
defect is found; an unknown version without that text is used as it is.
"""
import argparse
import collections
import pickle
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE.parent / "env"))
from run_timer_top import CONFIGS  # noqa: E402

# One process for each group; the tests of a group run one after the other in one simulation (+SEQ).
SEQ = ["1,3,4,5,6,7,8,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,104,106,121,129,223",
       "40,48", "41", "46", "42,43,44,45", "47,49", "50,51"]
SEQ_SAFE = ["225,226,227", "228,229,230,231,232", "332", "224,330,331"]
DEFECT = "j < width - i * VL_EDATASIZE"

I = re.compile(r'\s*vlSelf->__vlCoverInsert\((vlSelf|vlSymsp)->__Vcoverage \+ (\d+), first, (true|false), (.*)\);\s*$')
T = re.compile(r'\s*vlSelf->__vlCoverToggleInsert\((-?\d+), (-?\d+), (\w+), (vlSelf|vlSymsp)->__Vcoverage \+ (\d+), first, (true|false), (.*)\);\s*$')
S1 = "struct CovI {bool s; unsigned o; bool l; const char* f; int a, b; const char *h, *p, *c, *x1, *x2, *x3, *x4, *x5;};\n"
S2 = "struct CovT {int b, e; bool r; bool s; unsigned o; bool l; const char* f; int a, c; const char *h, *p, *n;};\n"


def shorten(folder):
    """Turns the registration calls of the coverage points into tables; the compile time falls from hours to minutes."""
    n = 0
    for f in folder.glob("*Slow.cpp"):
        src = f.read_text(encoding="utf-8")
        if f.name.endswith("root__Slow.cpp"): continue            # definitions only
        if "__vlCoverInsert(vl" not in src and "__vlCoverToggleInsert(" not in src: continue
        out, buf, kind = [], [], None; n0 = n
        def flush():
            nonlocal n
            if not buf: return
            if kind == "I":
                out.append("    { static const CovI t[] = {\n" + ",\n".join(buf) + "};\n      for (const CovI& q : t) vlSelf->__vlCoverInsert((q.s ? vlSymsp->__Vcoverage : vlSelf->__Vcoverage) + q.o, first, q.l, q.f, q.a, q.b, q.h, q.p, q.c, q.x1, q.x2, q.x3, q.x4, q.x5); }\n")
            else:
                out.append("    { static const CovT t[] = {\n" + ",\n".join(buf) + "};\n      for (const CovT& q : t) vlSelf->__vlCoverToggleInsert(q.b, q.e, q.r, (q.s ? vlSymsp->__Vcoverage : vlSelf->__Vcoverage) + q.o, first, q.l, q.f, q.a, q.c, q.h, q.p, q.n); }\n")
            n += len(buf); buf.clear()
        first = True
        for line in src.splitlines(True):
            m = I.match(line); k = "I"
            if m: e = "{%s,%s,%s,%s}" % ("true" if m[1] == "vlSymsp" else "false", m[2], m[3], m[4])
            else:
                m = T.match(line); k = "T"
                if m: e = "{%s,%s,%s,%s,%s,%s,%s}" % (m[1], m[2], m[3], "true" if m[4] == "vlSymsp" else "false", m[5], m[6], m[7])
            if m:
                if kind != k: flush()
                kind = k; buf.append(e)
            else:
                flush()
                if first and line.startswith("VL_ATTR_COLD"):
                    out.append(S1 + S2); first = False
                out.append(line)
        flush()
        text = "".join(out)
        assert (n == n0 or first is False)
        f.write_text(text, encoding="utf-8", newline="\n")


def merge(files):
    """Adds the coverage files; one key for all instances of a module."""
    out = collections.defaultdict(int)
    memo = {}
    for f in files:
        for x in open(f, encoding="latin-1"):
            if x[0] != "C":
                continue
            i = x.rindex("'")
            k = memo.get(x[3:i])
            if k is None:
                d = dict(p.split("\x02", 1) for p in x[3:i].split("\x01") if "\x02" in p)
                g = d["page"].split("/")
                k = memo[x[3:i]] = (g[0][2:], g[1].split("__")[0], int(d["l"]), int(d.get("n") or 0), d.get("o", ""))
            out[k] += int(x[i + 1:])
    return dict(out)


def build(c, folder, jobs):
    folder.mkdir(parents=True)
    rtl = ROOT / "015_Timer/rtl"
    env = ROOT / "015_Timer/verification/env"
    files = [str((rtl / x.strip()).resolve()) for x in (rtl / "filelist.f").read_text().splitlines()
             if x.strip() and not x.strip().startswith(("#", "//"))]
    (folder / "cov.vlt").write_text('`verilator_config\ncoverage_off -file "*tb_timer_top*"\ncoverage_off -file "*tb_timer_model*"\n')
    cmd = ["verilator", "--cc", "--exe", "--main", "--timing", "--coverage-line", "--coverage-toggle", "--coverage-expr",
           "--coverage-max-width", "100000", "-Wno-fatal", "-Wno-lint", "-Wno-style", "-Wno-MULTIDRIVEN",
           "--top-module", "tb_timer_top", "--Mdir", ".", "--output-split", "15000", "--output-split-cfuncs", "2000",
           "-DTB_V022", "-DTB_SAFE"]
    cmd += ["-DTB_ASIL_B"] * (c[4] >= 1) + ["-DTB_ASIL_D"] * (c[4] == 2)
    cmd += ["-GTB_%s=%d" % kv for kv in zip(("W", "ASYNC", "CAP", "OUT", "ASIL"), c)]
    cmd += ["-I" + str(env), "-y", str(ROOT / "000_Common/rtl_lib"), "-y", str(ROOT / "000_Common/rtl_cells")]
    cmd += files + ["cov.vlt", str(env / "tb_timer_model.sv"), str(env / "tb_timer_top.sv")]
    with open(folder / "gen.log", "w") as f:
        if subprocess.run(cmd, cwd=folder, stdout=f, stderr=f).returncode:
            sys.exit("verilator failed, see %s" % (folder / "gen.log"))
    root = subprocess.run(["verilator", "--getenv", "VERILATOR_ROOT"], capture_output=True, text=True).stdout.strip()
    head = (Path(root) / "include/verilated_cov.h").read_text()
    if DEFECT in head:
        good = "j < ((width - i * VL_EDATASIZE < VL_EDATASIZE) ? width - i * VL_EDATASIZE : VL_EDATASIZE)"
        (folder / "verilated_cov.h").write_text(head.replace(DEFECT, good))
    shorten(folder)
    with open(folder / "make.log", "w") as f:
        if subprocess.run(["make", "-j%d" % jobs, "-f", "Vtb_timer_top.mk", "OPT_FAST=-O1", "OPT_SLOW=-O0", "OPT_GLOBAL=-O2",
                           "VK_PCH_FAST=", "VK_PCH_SLOW=", "VK_PCH_I_FAST=", "VK_PCH_I_SLOW=", "Vtb_timer_top"],
                          cwd=folder, stdout=f, stderr=f).returncode:
            sys.exit("make failed, see %s" % (folder / "make.log"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--work", required=True, type=Path)
    ap.add_argument("--configs", help="comma-separated numbers of CONFIGS in run_timer_top.py; default all")
    ap.add_argument("--jobs", type=int, default=6)
    ap.add_argument("--keep", action="store_true", help="keep the build folder")
    a = ap.parse_args()
    if not shutil.which("verilator"):
        sys.exit("verilator not found")
    work = a.work.resolve()
    failed = 0
    for i in (map(int, a.configs.split(",")) if a.configs else range(len(CONFIGS))):
        c = CONFIGS[i]
        name = "w%d_a%d_c%d_o%d_s%d" % c
        folder = work / ("build_" + name)
        if folder.exists():
            shutil.rmtree(folder)
        build(c, folder, a.jobs)

        def run(job):
            n, seq = job
            r = subprocess.run(["./Vtb_timer_top", "+SEQ=" + seq, "+verilator+coverage+file+s%d.dat" % n],
                               cwd=folder, capture_output=True, text=True)
            (work / ("%s_s%d.log" % (name, n))).write_text(r.stdout + r.stderr)
            res = [x.split()[1:3] for x in r.stdout.splitlines() if x.startswith("RESULT")]
            return seq, r.returncode, res
        res = []
        with ThreadPoolExecutor(a.jobs) as ex:
            for seq, rc, x in ex.map(run, enumerate(SEQ + (SEQ_SAFE if c[4] else []))):
                bad = [t for s, t in x if s == "FAIL"]
                if rc or bad or len(x) != len(seq.split(",")):
                    failed += 1
                    print("ERROR %s tests %s: exit code %d, %d of %d results, failed: %s" % (name, seq, rc, len(x), len(seq.split(",")), " ".join(bad)))
                res += [s for s, _ in x]
        pickle.dump(merge(folder.glob("s*.dat")), open(work / (name + ".pkl"), "wb"))
        print(name, dict(collections.Counter(res)), flush=True)
        if not a.keep:
            shutil.rmtree(folder)
    print("RESULT %s" % ("FAIL" if failed else "PASS"))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
