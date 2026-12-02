# Execution addendum 1: where the pre-registered jobs run (2026-12-02)

Written on 2026-12-02, **before any part of this study has run and before any outcome data have
been seen.** It changes where and how the jobs are executed. It changes no data rule, model,
prediction, probability, gate or reading rule in any pre-registration.

## Why

The eight jobs of this study were filed in MV2's shared compute queue between 2026-11-17 and
2026-11-19:

| job | part | published at commit |
|---|---|---|
| sc-probe-v1 | pipeline probe (reads no outcome data) | 43d605a |
| sc-county-v1 | 1, counties | 60f7c31 |
| sc-reconcile-v1 | 2, metro vs county, long difference vs panel | 993d76d |
| sc-remote-v1 | 3, remote-work shock within metros | 0e6c10d |
| sc-bartik-v1 | 4, shift-share job shock | fc53b00 |
| sc-ms-v1 | 5, Murphy-Shaheen specification grid | 1e1d533 |
| sc-lmw-v1 | 5b, LMW's own cell | 78246a3 |
| sc-ineq-v1 | 6, inequality or regulation | ab1e072 |

None of them has started. The queue runs jobs from a list of priority research fields first, and
roughly 290 jobs were waiting fleet-wide on 2026-12-02, so after 13 to 15 days these small CPU
jobs (1.5-2 GB each) were still not close to the front. Other projects of MV2's have run their
stalled jobs on his own Linux machine, and this study now does the same.

## What changes

- **Host.** The jobs run one after another on MV2's own Linux machine (4 cores, x86_64), as a
  user service at the lowest CPU weight with a 3 GB memory cap, using
  [tools/inspiron/run-hsc.sh](tools/inspiron/run-hsc.sh).
- **Code.** Unchanged. For each job the script fetches the job's files from this repository at
  the commit in the table above (the same files the queued job holds), runs its
  pinned-dependency fetcher, runs its unittest suite, and runs its main module only if the tests
  pass. The SHA-256 of every file used is saved next to the outputs (`files.sha256`).
- **Python.** The queue would have used the `python:3.12` container with unpinned `numpy`,
  `pandas` and `openpyxl` from `requirements.txt`. The machine's own `python3` is used in a
  virtual environment with the same three packages, unpinned. The exact Python and package
  versions are recorded in `RUN-INFO.txt`. The analysis code uses only the standard library and
  numpy.
- **Paths.** `--data-dir` and `--out-dir` point to folders in the user's home directory instead
  of `/data` and `/out`. Parts 1-6 share one data folder, as they shared one data key in the
  queue; the probe has its own.
- **Time limits.** Wall-clock limits are longer (90 minutes for the probe, 180-240 for each part,
  instead of 90-120), because the jobs run at the lowest CPU priority beside other work.
- **Order.** Filing order: probe, then parts 1, 2, 3, 4, 5, 5b, 6.

## What does not change

Every pre-registration (PREREGISTRATION*.md, including the dated notes in PREREGISTRATION-MS.md
and PREREGISTRATION-INEQ.md) stands as published: data sources, samples, models, predictions
with their probabilities, gates and reading rules.

## Rules fixed now, before any output

1. **Grading.** Each part is graded from the first complete run of that part. If the shared queue
   later runs the same job, that run is an independent re-run: it is reported next to the first,
   and any difference beyond rounding is reported, not hidden.
2. **Failures.** If a part's tests fail, a data source is dead, or the run stops with an error,
   only that fault is fixed, in a new version of the job (for example sc-county-v2), with a dated
   deviation entry in this repository written before that part's outcome numbers are read.
   A part's outcome numbers are never used to decide a fix.
3. **Publication.** All outputs (results files, logs, `steps.tsv`, `RUN-INFO.txt`) are published
   unedited under `results/<job>/`, whichever way they come out. The only change allowed is
   replacing the machine's home-directory path with `~` in logs.

Made by MV2 of Munim, Inc. (mv2@munimtech.com), with AI agents. Text CC BY 4.0; code Apache-2.0.
