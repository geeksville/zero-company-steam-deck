#!/usr/bin/env python3
"""Keep SWZeroCompany's UE5 background worker threads off the Prime cores.

On heterogeneous big/Prime ARM SoCs (e.g. Odin 3 / SM8750: cpu0-5 capacity 836,
cpu6-7 Prime capacity 1024), UE5 spawns Background Work / PSOPrecompilePo /
BackgroundThrea threads at nice 3 across all CPUs 0-7. They contend with
GameThread / RenderThread 0 on the Prime cores and push Prime temps >90 C.

Runs unprivileged (no sudo): discovers Prime vs non-Prime CPUs from sysfs,
exits on homogeneous CPUs, and pins SWZeroCompany's background workers to the
non-Prime cores at nice 15 without touching GameThread/RenderThread/RHI/FG.
"""
import argparse
import glob
import os
import signal
import sys
import time

BG_THREAD_NAMES = frozenset({
    "Background Work",
    "PSOPrecompilePo",
    "BackgroundThrea",
})
TARGET_NICE = 15
GAME_EXE_SUBSTR = "SWZeroCompany"


def detect_non_prime_cpus():
    scores = {}
    for path in glob.glob("/sys/devices/system/cpu/cpu[0-9]*"):
        name = os.path.basename(path)
        if not name[3:].isdigit():
            continue
        cpu = int(name[3:])
        val = None
        for rel in ("cpu_capacity", "cpufreq/cpuinfo_max_freq"):
            try:
                txt = open(os.path.join(path, rel)).read().strip()
                if txt.isdigit():
                    val = int(txt)
                    break
            except OSError:
                pass
        if val is not None:
            scores[cpu] = val

    if len(scores) < 4:
        return set(), set()

    max_score = max(scores.values())
    if max_score == min(scores.values()):
        return set(), set()

    prime = {c for c, v in scores.items() if v == max_score}
    non_prime = {c for c in scores if c not in prime}
    if len(non_prime) < 4 or not prime:
        return set(), set()
    return non_prime, prime


def find_game_pids():
    pids = []
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            if open(f"/proc/{entry}/comm").read().strip() != "GameThread":
                continue
            cmdline = open(f"/proc/{entry}/cmdline", "rb").read()
            if GAME_EXE_SUBSTR.encode("ascii") in cmdline and b"CrashReportClient" not in cmdline:
                pids.append(int(entry))
        except OSError:
            continue
    return pids


def tune_pid(pid, non_prime, target_nice, tuned_tids, verbose=False):
    changed = 0
    seen = set()
    for task_dir in glob.glob(f"/proc/{pid}/task/*"):
        tid_str = os.path.basename(task_dir)
        if not tid_str.isdigit():
            continue
        tid = int(tid_str)
        seen.add(tid)
        if tid in tuned_tids:
            continue
        try:
            comm = open(f"{task_dir}/comm").read().strip()
        except OSError:
            continue
        if comm not in BG_THREAD_NAMES:
            continue
        try:
            if os.sched_getaffinity(tid) != non_prime:
                os.sched_setaffinity(tid, non_prime)
                changed += 1
            if os.getpriority(os.PRIO_PROCESS, tid) < target_nice:
                os.setpriority(os.PRIO_PROCESS, tid, target_nice)
                changed += 1
            tuned_tids.add(tid)
            if verbose:
                print(
                    f"[swzc-tuner] pid={pid} tid={tid} ({comm}) -> "
                    f"cpus={sorted(non_prime)} nice={target_nice}",
                    flush=True,
                )
        except OSError:
            pass
    tuned_tids.intersection_update(seen)
    return changed


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--nice", type=int, default=TARGET_NICE)
    parser.add_argument("--poll-idle", type=float, default=3.0)
    parser.add_argument("--poll-active", type=float, default=5.0)
    parser.add_argument("-v", "--verbose", action="store_true")
    args = parser.parse_args(argv)

    non_prime, prime = detect_non_prime_cpus()
    if not non_prime:
        if args.verbose or args.once:
            print("[swzc-tuner] homogeneous or small CPU topology; nothing to do", flush=True)
        return 0

    if args.verbose or args.once:
        print(
            f"[swzc-tuner] non-prime={sorted(non_prime)} prime={sorted(prime)} nice={args.nice}",
            flush=True,
        )

    stop = False

    def _stop(_sig, _frame):
        nonlocal stop
        stop = True

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    tuned_by_pid = {}
    while not stop:
        pids = find_game_pids()
        for old in list(tuned_by_pid):
            if old not in pids:
                del tuned_by_pid[old]
        for pid in pids:
            tuned = tuned_by_pid.setdefault(pid, set())
            n = tune_pid(pid, non_prime, args.nice, tuned, verbose=args.verbose)
            if n and not args.verbose:
                print(
                    f"[swzc-tuner] pid={pid}: tuned {len(tuned)} background worker threads -> "
                    f"cpus={sorted(non_prime)} nice={args.nice}",
                    flush=True,
                )
        if args.once:
            break
        sleep_s = args.poll_active if pids else args.poll_idle
        end = time.monotonic() + sleep_s
        while not stop and time.monotonic() < end:
            time.sleep(min(0.5, end - time.monotonic()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
