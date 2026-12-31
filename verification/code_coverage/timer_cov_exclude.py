"""Exclusion file of the Timer coverage: write it from the proofs, check it, and report the coverage.

  timer_cov_exclude.py write  --work <folder> [--out timer_exclusions.csv]
  timer_cov_exclude.py check  --work <folder> [--file timer_exclusions.csv] [--report <file.md>] [--goal 99]

<folder> holds, for each configuration, <name>.pkl (hits of each point, timer_cov_sim.py) and
<name>.proof (points that are proved unreachable, timer_cov_prove.py).

A point is excluded for one of the reasons in CATEGORY only. There is no entry for a point that a legal
stimulus can reach: such a point stays in the result and lowers it.

check fails when
  - an entry of the file matches no point of its configuration (the RTL has changed),
  - a point that is called unreachable was hit,
  - line, expression or toggle coverage of a configuration is below the goal.
"""
import argparse
import collections
import csv
import functools
import pickle
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
KINDS = ("line", "expr", "toggle")
# category: (text for the file, True when a hit contradicts the reason)
CATEGORY = {
    "CONST": ("The bit has one value in this build: every flop starts at its reset value, every input takes 0 and 1, "
              "and the values are propagated to a fixed point. The bit is tied by the parameters.", True),
    "CONST-T0": ("As CONST. The simulator counts the step from its start value to the constant at time 0, which is "
                 "no activity of the design, or a safety test forced the bit.", False),
    "NEVER-TRUE": ("The condition of the row or branch is 0 for every reachable value of its signals (same fixed point).", True),
    "DEAD-BRANCH": ("The point is inside the begin-end body of a branch that is proved to be never taken in this build "
                    "(NEVER-TRUE, PROOF or PROOF-APB for the branch itself).", True),
    "PROOF": ("Model check (IC3/PDR or SAT on the free flops): from reset and with any input, the bit never leaves its "
              "reset value or the condition is never true. This holds without a hardware fault; points of the "
              "safety checks that a fault reaches are hit by the fault tests and stay in the result.", True),
    "PROOF-APB": ("As PROOF, with inputs that follow the APB protocol: SETUP lasts one clock, ACCESS follows it, and the "
                  "request does not change before PREADY. An illegal APB master could reach the point.", True),
    "FULL-CASE": ("The default branch of a selection in which every value has a branch of its own.", True),
    "SIM-MODEL": ("Simulation model of metastability in a synchronizer cell, under `ifndef VLSIT_SYNTHESIS. It is not "
                  "in the netlist.", False),
    "ELAB": ("Function or table that is evaluated with parameters and generate indexes only. It gives constants and "
             "has no signal as input, so no stimulus changes it.", False),
}


def region(module):
    """Line ranges of a module that are excluded by hand, each with its category; found by text, not by number."""
    text = lambda p: (ROOT / p).read_text(encoding="utf-8").split("\n")
    out = []
    if module in ("m_vlsit_afifo_cell_sync", "m_vlsit_rst_sync"):
        t = text("000_Common/rtl_lib/%s.sv" % module)
        a = t.index("`else") + 1
        out.append((a, t.index("`endif", a) + 1, "SIM-MODEL"))
    if module == "m_vlsit_timer_csr_edc":
        t = text("015_Timer/rtl/%s.sv" % module)
        for f in ("func_no_reg", "func_code_rst"):
            a = next(i for i, x in enumerate(t) if "function automatic" in x and f + "(" in x)
            out.append((a + 1, next(i for i in range(a, len(t)) if t[i].strip() == "endfunction") + 1, "ELAB"))
            # every call has a constant argument: a parameter, a generate index or a literal
            for i, x in enumerate(t):
                for c in re.findall(r"(?<!automatic logic )(?<!\] )\b%s\((.*)\)" % f, x):
                    if i != a and not re.match(r"^(gen_reg, PARA_CHANNEL_COUNT, PARA_COUNTER_WIDTH|7'\(gen_reg\)|7'd\d+)\)?", c):
                        sys.exit("%s is called with a signal in line %d: %s" % (f, i + 1, c))
        # the branches of the generate loop that select by func_no_reg are elaborated, not executed
    if module == "m_vlsit_timer_crc8":
        t = text("015_Timer/rtl/%s.sv" % module)
        a = next(i for i, x in enumerate(t) if ": p_com_sel" in x)
        body = next(i for i in range(a, len(t)) if t[i] == "  end") + 1
        if any("i_data" in x for x in t[a:body]):
            sys.exit("p_com_sel of m_vlsit_timer_crc8 reads the data input")
        out.append((a + 1, body, "ELAB"))
    return out


def reason(kind, why):
    if why.startswith("fixed, counted"):
        return "CONST-T0"
    if why.startswith("fixed"):
        return "CONST"
    if why == "never true":
        return "NEVER-TRUE"
    if why.startswith("every value"):
        return "FULL-CASE"
    if why.startswith("model check"):
        return "PROOF-APB" if why.endswith("legal APB transfers") else "PROOF"
    sys.exit("unknown reason: " + why)


@functools.lru_cache(None)
def source(module):
    """Text of a module with blanks in place of the comments, and the start of each line."""
    f = ROOT / "015_Timer/rtl" / (module + ".sv")
    if not f.exists():
        return None
    t = re.sub(r"//[^\n]*", lambda m: " " * len(m[0]), f.read_text(encoding="utf-8").replace("\r\n", "\n"))
    t = re.sub(r"/\*.*?\*/", lambda m: re.sub(r"[^\n]", " ", m[0]), t, flags=re.S)
    return t, [0] + [i + 1 for i, c in enumerate(t) if c == "\n"]


def body(t, at):
    """(first, last) position of the begin-end block that starts at or after blanks from 'at', or None"""
    m = re.compile(r"\s*begin\b").match(t, at)
    if not m:
        return None
    depth = 0
    for x in re.compile(r"\b(begin|end)\b").finditer(t, at):
        depth += 1 if x[1] == "begin" else -1
        if depth == 0:
            return m.end(), x.start()


def dead_lines(module, line, column, which):
    """Lines strictly inside the body of the branch 'which' (if or else) of the if statement at this place."""
    src = source(module)
    if not src:
        return range(0)
    t, start = src
    at = t.find("if", start[line - 1] + column - (2 if which == "else" else 1))
    if at < 0 or t[at:at + 2] != "if" or t.count("\n", 0, at) + 1 != line:
        return range(0)
    i = t.index("(", at)
    depth = 0
    while True:
        depth += {"(": 1, ")": -1}.get(t[i], 0)
        i += 1
        if depth == 0:
            break
    b = body(t, i)
    if b and which == "else":
        m = re.compile(r"end\s*else\b").match(t, b[1])
        b = body(t, m.end()) if m else None
    if not b:
        return range(0)
    return range(t.count("\n", 0, b[0]) + 2, t.count("\n", 0, b[1]) + 1)


def excluded(work, name):
    """{point: category} of one configuration"""
    hits = pickle.load(open(work / (name + ".pkl"), "rb"))
    proof = pickle.load(open(work / (name + ".proof"), "rb"))
    out = {k: reason(k[0], w) for k, w in proof.items() if k in hits}
    for m in {k[1] for k in hits}:
        for a, b, cat in region(m):
            for k in hits:
                if k[1] == m and a <= k[2] <= b:
                    out[k] = cat
    # What is inside a branch that is never taken is not executed. The proof of a nested point looks at its own
    # condition only, so it can not see this.
    inside = collections.defaultdict(set)
    for k, cat in list(out.items()):
        if k[0] == "line" and k[4] in ("if", "elsif", "else") and cat in ("NEVER-TRUE", "PROOF", "PROOF-APB"):
            inside[k[1]].update(dead_lines(k[1], k[2], k[3], "else" if k[4] == "else" else "if"))
    for k in hits:
        if k[0] != "toggle" and k[2] in inside.get(k[1], ()) and k not in out:
            out[k] = "DEAD-BRANCH"
    # The proof can not place a row of a function. With eight outputs this one compares a 3-bit number with 8.
    for k in hits:
        if "_o8_" in name and k[:2] == ("expr", "m_vlsit_timer_dma") and k[4].endswith("i_tag[2:0]}}} < PARA_OUTPUT_COUNT[3:0])==0) => 0"):
            out[k] = "NEVER-TRUE"
    return hits, out


def ranges(xs):
    xs = sorted(xs)
    out = []
    for x in xs:
        if out and x == out[-1][1] + 1:
            out[-1][1] = x
        else:
            out.append([x, x])
    return "+".join(str(a) if a == b else "%d-%d" % (a, b) for a, b in out)


def unrange(t):
    return [x for p in t.split("+") for a in [p.split("-")] for x in range(int(a[0]), int(a[-1]) + 1)]


TOG = re.compile(r"^(.*?)((?:\[\d+\])*):([01]->[01])$")


def pack(points):
    """Points of one signal -> texts such as 'x[0-3][8-31] both'."""
    by = collections.defaultdict(set)
    for c in points:
        m = TOG.match(c)
        by[(m[1], tuple(int(x) for x in re.findall(r"\d+", m[2])))].add(m[3])
    groups = collections.defaultdict(set)
    for (s, ix), d in by.items():
        groups[(s, len(ix), "both" if len(d) == 2 else d.copy().pop())].add(ix)
    out = []
    for (s, n, d), ixs in sorted(groups.items()):
        rows = [((), ixs)]
        # last index as ranges, then equal rows are merged from the last index to the first
        cur = {ix: "" for ix in ixs}
        for _ in range(n):
            nxt = collections.defaultdict(set)
            for ix, tail in cur.items():
                nxt[(ix[:-1], tail)].add(ix[-1])
            merged = collections.defaultdict(list)
            for (head, tail), last in nxt.items():
                merged[head].append("[%s]%s" % (ranges(last), tail))
            cur = {h: "|".join(sorted(t)) if len(t) > 1 else t[0] for h, t in merged.items()}
            if any("|" in t for t in cur.values()) and _ < n - 1:
                cur = None
                break
        if cur is None:
            for ix in sorted(ixs):
                out.append("%s%s %s" % (s, "".join("[%d]" % i for i in ix), d))
        else:
            for t in (cur[()].split("|") if n else [""]):
                out.append("%s%s %s" % (s, t, d))
    return out


def unpack(item):
    s, d = item.rsplit(" ", 1)
    i = s.index("[") if "[" in s and re.search(r"(\[[\d+-]+\])+$", s) else len(s)
    m = re.match(r"^(.*?)((?:\[[\d+-]+\])*)$", s)
    names = [m[1]]
    for r in re.findall(r"\[([\d+-]+)\]", m[2]):
        names = [n + "[%d]" % x for n in names for x in unrange(r)]
    return ["%s:%s" % (n, x) for n in names for x in (("0->1", "1->0") if d == "both" else (d,))]


def names(work):
    n = sorted(p.stem for p in work.glob("*.pkl"))
    missing = [x for x in n if not (work / (x + ".proof")).exists()]
    if not n or missing:
        sys.exit("no coverage in %s, or no proof for: %s" % (work, " ".join(missing)))
    return n


def write(a):
    rows = collections.defaultdict(list)
    cfgs = names(a.work)
    for name in cfgs:
        hits, ex = excluded(a.work, name)
        g = collections.defaultdict(list)
        for k, cat in ex.items():
            if k[0] == "toggle":
                g[(k[0], k[1], k[2], k[3], TOG.match(k[4])[1], cat)].append(k[4])
            else:
                rows[(k[0], k[1], k[2], k[3], k[4], cat)].append(name)
        for (kind, m, l, c, _, cat), pts in g.items():
            for item in pack(pts):
                rows[(kind, m, l, c, item, cat)].append(name)
    with open(a.out, "w", encoding="utf-8", newline="") as f:
        f.write("# Coverage exclusions of the Timer RTL, written by timer_cov_exclude.py. Do not edit by hand.\n")
        f.write("# configurations: w<counter width>_a<PARA_ASYNC>_c<captures>_o<outputs>_s<PARA_ASIL_TARGET>\n")
        for c, (t, _) in CATEGORY.items():
            f.write("# %s: %s\n" % (c, t))
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["kind", "module", "line", "column", "point", "category", "configurations"])
        for k in sorted(rows, key=lambda k: (k[1], k[2], k[3], k[0], str(k[4]), k[5])):
            n = rows[k]
            w.writerow(list(k) + ["all" if len(n) == len(cfgs) else " ".join(sorted(n))])
    print("%s: %d entries for %d configurations" % (a.out, len(rows), len(cfgs)))


def check(a):
    rows = [r for r in csv.reader(x for x in open(a.file, encoding="utf-8") if not x.startswith("#"))][1:]
    cfgs = names(a.work)
    known = {x for r in rows if r[6] != "all" for x in r[6].split()}
    bad = ["configuration %s of the file has no result" % x for x in sorted(known - set(cfgs))]
    table, left, cats = [], collections.defaultdict(list), collections.Counter()
    for name in cfgs:
        hits = pickle.load(open(a.work / (name + ".pkl"), "rb"))
        out = {}
        for kind, m, l, c, item, cat, where in rows:
            if where != "all" and name not in where.split():
                continue
            if cat not in CATEGORY:
                bad.append("unknown category %s" % cat)
                continue
            for t in (unpack(item) if kind == "toggle" else [item]):
                k = (kind, m, int(l), int(c), t)
                if k not in hits:
                    bad.append("%s: no such point: %s" % (name, " ".join(map(str, k))))
                elif hits[k] and CATEGORY[cat][1]:
                    bad.append("%s: excluded as %s but hit %d times: %s" % (name, cat, hits[k], " ".join(map(str, k))))
                out[k] = cat
        line = [name]
        for kind in KINDS:
            al = [k for k in hits if k[0] == kind]
            keep = [k for k in al if k not in out]
            hit = sum(1 for k in keep if hits[k])
            pct = 100.0 * hit / len(keep)
            line += [100.0 * sum(1 for k in al if hits[k]) / len(al), hit, len(keep), pct]
            if pct < a.goal:
                bad.append("%s: %s coverage %.2f %% is below %.0f %%" % (name, kind, pct, a.goal))
            for k in keep:
                if not hits[k]:
                    left[k[:4] + (TOG.match(k[4])[1] if kind == "toggle" else k[4],)].append(name)
        table.append(line)
        cats.update(((k[0], c) for k, c in out.items()))
    txt = ["| Configuration | Line, all points | Line | Expression, all points | Expression | Toggle, all points | Toggle |",
           "|---|---|---|---|---|---|---|"]
    for t in table:
        txt.append("| `%s` | " % t[0] + " | ".join("%.2f %% | %d/%d = **%.2f %%**" % tuple(t[1 + 4 * i:5 + 4 * i]) for i in range(3)) + " |")
    txt += ["", "| Category | Line | Expression | Toggle | Reason |", "|---|---|---|---|---|"]
    for c, (t, _) in CATEGORY.items():
        txt.append("| %s | %d | %d | %d | %s |" % (c, cats[("line", c)], cats[("expr", c)], cats[("toggle", c)], t))
    txt += ["", "Points that no test reaches and that are not excluded:", ""]
    if left:
        txt += ["| Kind | Module | Line | Point | Configurations |", "|---|---|---|---|---|"]
        for k, n in sorted(left.items(), key=lambda x: (x[0][1], x[0][2])):
            u = sorted(set(n))
            txt.append("| %s | `%s` | %d | `%s` (%d) | %s |" % (k[0], k[1], k[2], k[4].replace("|", "\\|"), len(n), " ".join(u)))
    else:
        txt.append("None.")
    print("\n".join(txt))
    if a.report:
        Path(a.report).write_text("\n".join(txt) + "\n", encoding="utf-8", newline="\n")
    for x in bad[:40]:
        print("ERROR", x)
    print("RESULT %s: %d errors, %d entries, %d configurations" % ("FAIL" if bad else "PASS", len(bad), len(rows), len(cfgs)))
    return 1 if bad else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("action", choices=("write", "check"))
    ap.add_argument("--work", required=True, type=Path)
    ap.add_argument("--out", default=str(HERE / "timer_exclusions.csv"))
    ap.add_argument("--file", default=str(HERE / "timer_exclusions.csv"))
    ap.add_argument("--report")
    ap.add_argument("--goal", type=float, default=99.0)
    a = ap.parse_args()
    sys.exit(write(a) if a.action == "write" else check(a))
