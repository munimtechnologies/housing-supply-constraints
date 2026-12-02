#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Munim, Inc. Licensed under the Apache License, Version 2.0 (Apache-2.0).
# Made with AI agents working in the name of MV2 of Munim, Inc.
#
# housing-supply-constraints: run the eight jobs that waited in the shared compute queue
# (filed 2026-11-17 to 2026-11-19, never started) on MV2's own Linux machine instead.
# See ADDENDUM-EXEC-1.md. Each job runs exactly as it was filed:
#   1. its files are fetched from this repository at the commit the part was published with,
#   2. its pinned-dependency fetcher runs (if it has one),
#   3. its unittest suite runs, and only if that passes,
#   4. its main module runs with --data-dir and --out-dir.
# Differences from the queue's python:3.12 container: the machine's own python3 in a venv
# (version and package versions in out/RUN-INFO.txt), --data-dir/--out-dir under
# ~/mv2-housing instead of /data and /out, and longer wall-clock limits.
#
# Start (lowest CPU weight):
#   systemd-run --user --collect --unit=mv2-housing-batch -p CPUWeight=1 -p MemoryMax=3G sh ~/mv2-housing/run-hsc.sh
# Resumable: a job whose out/<job>/done.txt exists is skipped.
set -u
B="$HOME/mv2-housing"
OUT="$B/out"
PY="$B/venv/bin/python"
RAW="https://raw.githubusercontent.com/munimtechnologies/housing-supply-constraints"
mkdir -p "$OUT" "$B/data" "$B/data-probe" "$B/w"
cd "$B" || exit 1

log() { echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $*" >> "$OUT/progress.log"; }

# step JOB STEPNAME CMD... : runs CMD in the current directory, logs exit code and seconds
step() {
  sj="$1"; sn="$2"; shift 2
  t0=$(date +%s)
  "$@" > "$OUT/$sj/$sn.stdout.txt" 2> "$OUT/$sj/$sn.stderr.txt"
  rc=$?
  t1=$(date +%s)
  printf '%s\t%s\t%s\n' "$sn" "$rc" "$((t1 - t0))" >> "$OUT/$sj/steps.tsv"
  log "$sj $sn rc=$rc seconds=$((t1 - t0))"
  return $rc
}

finish() { echo "$2" > "$OUT/$1/done.txt"; log "$1 finished: $2"; }

# ---------------------------------------------------------------- environment
log "batch start; nproc $(nproc)"
if [ ! -x "$PY" ]; then
  python3 -m venv "$B/venv" > "$OUT/setup.txt" 2>&1
fi
if ! "$PY" -m pip install --quiet --disable-pip-version-check numpy pandas openpyxl >> "$OUT/setup.txt" 2>&1 \
   || ! "$PY" -c "import numpy, pandas, openpyxl" >> "$OUT/setup.txt" 2>&1; then
  log "setup failed (see setup.txt)"
  date -u +%Y-%m-%dT%H:%M:%SZ > "$OUT/SETUP-FAILED.txt"
  exit 1
fi
{
  echo "started_utc $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "python $("$PY" --version 2>&1)"
  echo "machine $(uname -m) nproc $(nproc)"
  echo "script_sha256 $(sha256sum "$0" | cut -d' ' -f1)"
  "$PY" -m pip freeze --disable-pip-version-check
} > "$OUT/RUN-INFO.txt" 2>&1

# ---------------------------------------------------------------- one job
# part JOB COMMIT "FILES" FETCHER(or -) TESTMODULE MAINFILE DATADIR MINUTES
part() {
  J="$1"; C="$2"; FILES="$3"; FETCH="$4"; TEST="$5"; MAIN="$6"; DD="$7"; MIN="$8"
  if [ -f "$OUT/$J/done.txt" ]; then
    log "$J already done ($(cat "$OUT/$J/done.txt")), skipped"
    return 0
  fi
  rm -rf "$OUT/$J" "$B/w/$J"
  mkdir -p "$OUT/$J/out" "$B/w/$J"
  log "$J start at commit $C"
  echo "$C" > "$OUT/$J/commit.txt"
  for f in $FILES; do
    if ! curl -fsSL --retry 5 --retry-delay 30 -o "$B/w/$J/$f" "$RAW/$C/$f" 2>> "$OUT/$J/fetch.txt"; then
      finish "$J" "fetch-failed $f"
      return 0
    fi
  done
  cd "$B/w/$J" || { finish "$J" no-workdir; return 0; }
  if [ "$FETCH" != "-" ]; then
    if ! step "$J" run-00-deps timeout 600 "$PY" "$FETCH"; then
      finish "$J" deps-failed
      cd "$B"
      return 0
    fi
  fi
  sha256sum ./*.py > "$OUT/$J/files.sha256"
  if step "$J" run-01-tests timeout 1800 "$PY" -m unittest -v "$TEST"; then
    if step "$J" run-02-main timeout "$((MIN * 60))" "$PY" "$MAIN" --data-dir "$DD" --out-dir "$OUT/$J/out"; then
      finish "$J" ok
    else
      finish "$J" run-failed
    fi
  else
    finish "$J" tests-failed
  fi
  cd "$B"
}

# ---------------------------------------------------------------- the eight jobs, in filing order
# Pipeline probe first (reads no outcome data), then parts 1-6. Parts 1-6 share one data folder,
# as they shared the queue's data_key "housing-supply-constraints"; the probe had its own.
part sc-probe-v1 43d605af45accc2fdeee3f73a93421a96c611afa \
  "probe.py test_probe.py" - test_probe probe.py "$B/data-probe" 90
part sc-county-v1 60f7c3111b2ee90308ef0960d3dfae61af893703 \
  "sc_analysis.py test_sc_analysis.py" - test_sc_analysis sc_analysis.py "$B/data" 180
part sc-reconcile-v1 993d76ddeacf70065837faa6d6ec2d39c74b832d \
  "sc_analysis.py reconcile.py test_reconcile.py" - test_reconcile reconcile.py "$B/data" 240
part sc-remote-v1 0e6c10dcb241ba1e9294f4ac7c0c9e6c722efe1e \
  "remote.py test_remote.py fetch_deps.py" fetch_deps.py test_remote remote.py "$B/data" 240
part sc-bartik-v1 fc53b0083790fb4171b493b8f7fdd6e24792ff60 \
  "bartik.py test_bartik.py fetch_deps_bartik.py" fetch_deps_bartik.py test_bartik bartik.py "$B/data" 240
part sc-ms-v1 1e1d5335ec44df334d3cf846450aad1734e61f1b \
  "ms.py test_ms.py fetch_deps_ms.py" fetch_deps_ms.py test_ms ms.py "$B/data" 240
part sc-lmw-v1 78246a34a75518b9cc4eaf85dce188d7205c266d \
  "lmw.py test_lmw.py fetch_deps_lmw.py" fetch_deps_lmw.py test_lmw lmw.py "$B/data" 180
part sc-ineq-v1 ab1e0722ec45fcd120dddfe0a292b16c09ba9b35 \
  "ineq.py test_ineq.py fetch_deps_ineq.py" fetch_deps_ineq.py test_ineq ineq.py "$B/data" 180

log "batch end"
date -u +%Y-%m-%dT%H:%M:%SZ > "$OUT/ALL-DONE.txt"
