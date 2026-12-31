# Code coverage of the Timer RTL

Goal: at least 99 % line, expression and toggle coverage in each of the 22 parameter configurations of
`verification/env/run_timer_top.py`, after the exclusions of `timer_exclusions.csv`.

| File | Content |
|---|---|
| `timer_cov_sim.py` | Builds each configuration with Verilator, runs all tests and merges the coverage (Linux or WSL) |
| `timer_cov_prove.py`, `timer_cov_linecond.py` | Prove which points that no test reached can not be reached (yosys with the slang plugin, yosys-abc) |
| `timer_cov_exclude.py` | Writes the exclusion file, checks it and reports the result |
| `timer_exclusions.csv` | The exclusions: point, category and configurations. The head of the file gives the reason of each category |
| `timer_coverage.md` | Result of each configuration, number of points in each category, and the points that stay open |

## How to repeat

```sh
python3 timer_cov_sim.py --work <folder>                                  # all configurations, Linux or WSL
python timer_cov_prove.py --work <folder> --config 32,0,4,4,0             # once for each configuration
python timer_cov_exclude.py write --work <folder>
python timer_cov_exclude.py check --work <folder> --report timer_coverage.md
```

`check` fails when an entry matches no point (the RTL has changed), when a point that is called unreachable was hit,
or when a value is below 99 %.

## Rules for an exclusion

- A point is excluded only when it is proved unreachable in that configuration, or when it is no logic of the design:
  the simulation model of the synchronizer cells, and functions that give constants during elaboration.
- A point inside the body of a branch that is proved to be never taken is excluded with the branch (`DEAD-BRANCH`).
  The proof of a nested point looks at its own condition only.
- A point that a legal stimulus can reach is never excluded. It stays in the result and is listed in `timer_coverage.md`.
- `PROOF-APB` needs a master that follows the APB protocol. These points are listed on their own for this reason.
- The proofs hold without a hardware fault. The safety checks are covered by tests that force faults.
- Each proof run also asks about 30 points that the simulation did reach. An answer "unreachable" for one of them ends
  the run with an error, except for the signals that the fault tests of a safety build force.

## What the numbers mean

- Verilator adds the points of all instances of a module, so a value is for the module and not for each instance.
- Line coverage includes branches. Expression coverage counts the rows of the truth table of a condition.
- Coverage shows that code was executed, not that it is correct. The results are checked by the tests and by the
  independent model `verification/env/tb_timer_model.sv`.
- Verilator 5.054 counts toggles of signals wider than 64 bits in the wrong words. `timer_cov_sim.py` uses a corrected
  copy of the header.
