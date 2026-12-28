#!/usr/bin/env python3
"""Where a played session dropped frames or froze: reads the logs of core/frame_log.gd.

    python3 tools/frame_report.py               the last session
    python3 tools/frame_report.py --list        the sessions kept
    python3 tools/frame_report.py --session=2   the one before the last (or a path to a file)
    python3 tools/frame_report.py --top=30      more of the longest frames
    python3 tools/frame_report.py --all         the frames under the curtain and in menus too
    python3 tools/frame_report.py --from=60 --to=90   only these seconds, one line each

Judge smoothness by "smoothness", not by FPS: a second with one frame held twice as long still
counts 59 FPS, and is seen as a jerk. Times are milliseconds. "work" is a frame without its waits for the screen; what the phases
mean is in core/frame_log.gd. Needs only Python's standard library.
"""
import argparse
import json
import os
import sys
from collections import defaultdict
from pathlib import Path

# The phases that are work, by what to call them.
PHASES = {
    "wake": "coroutines (process_frame)",
    "process": "_process",
    "late": "deferred calls, _draw, timers, freed nodes",
    "render": "renderer (CPU)",
    "physics": "_physics_process",
    "engine": "physics engine",
    "log": "this log",
}


def folder() -> Path:
    if sys.platform == "win32":
        base = Path(os.environ.get("APPDATA", "")) / "Godot"
    elif sys.platform == "darwin":
        base = Path.home() / "Library/Application Support/Godot"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "godot"
    return base / "app_userdata/Nelvar/perf"


def read(path: Path) -> list:
    lines = []
    for text in path.read_text(encoding="utf-8").splitlines():
        try:
            lines.append(json.loads(text))
        except json.JSONDecodeError:
            pass  # The game was killed while it wrote the last line.
    return lines


def clock(seconds: float) -> str:
    return f"{int(seconds) // 60}:{seconds % 60:04.1f}"


def pairs(values: dict, count: int, least: float = 0.0) -> str:
    rows = sorted(values.items(), key=lambda item: -item[1])
    return ", ".join(f"{name} {value:.2f}" for name, value in rows[:count] if value > least) or "-"


def cause(hitch: dict) -> str:
    """What a long frame went on most: a phase, or the wait for the screen or the GPU."""
    phases = hitch["phases"]
    work = {name: phases[name] for name in PHASES}
    wait = max(phases["draw"] - phases["render"], 0.0)
    name = max(work, key=work.get)
    # Any frame waits for the screen: only what is over one refresh is a cause.
    if wait + phases["out"] - hitch["budget"] > work[name]:
        if wait < phases["out"]:
            return "outside the frame (input, area signals, frame cap, the system)"
        return "GPU busy" if hitch["gpu"] > hitch["wall"] * 0.5 else "wait at the swap (screen, system)"
    if name in ("process", "physics"):
        inside = {k: v for k, v in hitch["by"].items() if k.startswith(name)}
        if inside:
            return max(inside, key=inside.get)
    return PHASES[name]


def show_start(start: dict) -> None:
    print(f"{start['date']}  commit {start['commit']}  {start['cpu']} ({start['cores']} threads), {start['gpu']}")
    print(f"window {start['window'][0]}x{start['window'][1]}, {start['refresh']:.0f} Hz, "
          f"vsync {'on' if start['vsync'] else 'off'}, cap {start['max_fps'] or 'none'}")
    if start.get("debugger"):
        print("!! Run with a debugger attached (F5 in the editor): scripts, and most of all threads beside the\n"
              "   game (the next map being made), run several times slower than in `godot --path .` or a release.")
    print()


# A frame this many times longer than the screen (or the cap) asks was dropped: the screen
# showed the one before it again (HITCH_BUDGETS in core/frame_log.gd).
DROP = 1.5


def smoothness(rows: list) -> str:
    """How many seconds had a dropped frame, and how many were dropped a second. Seconds faster
    than the screen (VSync switched off) are left out: a drop says nothing there."""
    whole = [row for row in rows if row["frames"] * row["wall"]["avg"] >= 500.0]
    synced = [row for row in whole if row["wall"]["avg"] > row["budget"] * 0.9]
    if not synced:
        return "no seconds in step with the screen"
    jerky = sum(row["wall"]["max"] > row["budget"] * DROP for row in synced)
    text = f"dropped frames in {100.0 * jerky / len(synced):.0f}% of seconds"
    # Logs before 2026-12-25 do not count them.
    if all("drops" in row for row in synced):
        length = sum(row["frames"] * row["wall"]["avg"] for row in synced) / 1000.0
        text += f", {sum(row['drops'] for row in synced) / length:.1f} a second"
    if len(whole) > len(synced):
        text += f" (without {len(whole) - len(synced)} s faster than the screen: VSync off?)"
    return text


def show_maps(seconds: list) -> None:
    """Each map: how it ran, and what an average frame went on."""
    maps = defaultdict(list)
    for second in seconds:
        maps[second["map"] or second["state"]].append(second)
    for name, rows in maps.items():
        frames = sum(row["frames"] for row in rows)

        def mean(get) -> float:
            return sum(get(row) * row["frames"] for row in rows) / frames

        def merged(key: str) -> dict:
            total = defaultdict(float)
            for row in rows:
                for label, value in row[key].items():
                    total[label] += value * row["frames"] / frames
            return total

        length = sum(row["frames"] * row["wall"]["avg"] for row in rows) / 1000.0
        print(f"== {name}: {length:.0f} s, {1000.0 / mean(lambda r: r['wall']['avg']):.0f} FPS, "
              f"{sum(row['hitches'] for row in rows)} long frames")
        print(f"   smoothness: {smoothness(rows)}")
        print(f"   frame avg {mean(lambda r: r['wall']['avg']):.2f}, worst {max(r['wall']['max'] for r in rows):.1f}"
              f" | work avg {mean(lambda r: r['work']['avg']):.2f}, p95 {mean(lambda r: r['work']['p95']):.2f},"
              f" worst {max(r['work']['max'] for r in rows):.1f}"
              f" | GPU avg {mean(lambda r: r['gpu']['avg']):.2f}, worst {max(r['gpu']['max'] for r in rows):.1f}")
        phases = merged("phases")
        print(f"   phases: {pairs({k: phases[k] for k in PHASES}, 7)}")
        print(f"   nodes:  {pairs(merged('by'), 10)}")
        print(f"   pieces: {pairs(merged('spans'), 6)}")
        # The cost of one enemy of a kind, over the seconds it was there.
        cost, heads = defaultdict(float), defaultdict(int)
        for row in rows:
            for kind, count in row["enemies"].items():
                heads[kind] += count
                for part in ("process", "physics"):
                    cost[kind] += row["by"].get(f"{part}: enemy {kind}", 0.0)
        each = {f"{kind} (x{heads[kind] / len(rows):.1f})": cost[kind] / heads[kind] for kind in cost}
        print(f"   one enemy a frame: {pairs(each, 8)}\n")


def second_line(row: dict) -> str:
    enemies = sum(row["enemies"].values())
    flags = " painting" if row.get("painting") else ""
    return (f"{clock(row['t']):>7} {row['map'] or row['state']:<16} {row['frames']:>3} FPS  "
            f"frame max {row['wall']['max']:>6.1f}  work avg {row['work']['avg']:>5.2f} max {row['work']['max']:>6.1f}  "
            f"GPU {row['gpu']['avg']:>5.2f}  enemies {enemies}, draw calls {row['draw_calls']}, "
            f"nodes {row['nodes']}{flags} | {pairs(row['by'], 3)}")


def hitch_lines(hitch: dict, events: list) -> str:
    text = (f"{clock(hitch['t']):>7} {hitch['map'] or '-'} [{hitch['state']}] at {hitch['at']}: "
            f"{hitch['wall']:.1f} ms, work {hitch['work']:.1f}, GPU {hitch['gpu']:.1f}, "
            f"physics steps {hitch['steps']} <- {cause(hitch)}\n"
            f"          phases: {pairs(hitch['phases'], 5, 0.3)}\n"
            f"          nodes:  {pairs(hitch['by'], 5, 0.2)}")
    if hitch["spans"]:
        text += f"\n          pieces: {pairs(hitch['spans'], 5)}"
    if hitch["added"] or hitch["removed"]:
        what = ", ".join(f"{name} x{count:.0f}" for name, count in list(hitch["added_what"].items())[:6])
        text += f"\n          nodes in {hitch['added']}, out {hitch['removed']}: {what or '-'}"
    for note in hitch["notes"][:6]:
        text += f"\n          note: {note}"
    near = [f"{e['what']} = {e.get('value', e.get('map', ''))}" for e in events if abs(e["t"] - hitch["t"]) < 0.5]
    if near:
        text += f"\n          near it: {'; '.join(near)}"
    return text


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--session", default="1")
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--top", type=int, default=12)
    parser.add_argument("--from", dest="since", type=float)
    parser.add_argument("--to", dest="until", type=float)
    options = parser.parse_args()

    files = sorted(folder().glob("frames_*.jsonl"), reverse=True)
    if options.list:
        for number, path in enumerate(files, 1):
            seconds = [line for line in read(path) if line["k"] == "second"]
            maps = list(dict.fromkeys(row["map"] for row in seconds if row["map"]))
            print(f"{number:>2}  {path.name}  {clock(seconds[-1]['t']) if seconds else '0:00'}  {', '.join(maps)}")
        return
    if not options.session.isdigit():
        path = Path(options.session)
    elif 0 < int(options.session) <= len(files):
        path = files[int(options.session) - 1]
    else:
        sys.exit(f"No such session in {folder()}: play the game from the editor first.")

    lines = read(path)
    print(path)
    for start in (line for line in lines if line["k"] == "start"):
        show_start(start)

    def wanted(line: dict) -> bool:
        return (options.all or line["state"] == "play") \
            and (options.since is None or line["t"] >= options.since) \
            and (options.until is None or line["t"] <= options.until)

    events = [line for line in lines if line["k"] == "event"]
    seconds = [line for line in lines if line["k"] == "second" and wanted(line)]
    hitches = [line for line in lines if line["k"] == "hitch" and wanted(line)]
    if not seconds:
        sys.exit("Nothing was played in it (--all shows the menus and the curtain).")
    show_maps(seconds)
    if options.since is not None or options.until is not None:
        for row in seconds:
            print(second_line(row))
    else:
        print("-- The heaviest seconds (by work)")
        for row in sorted(seconds, key=lambda row: -row["work"]["avg"])[:8]:
            print(second_line(row))

    print(f"\n-- Long frames by what they went on ({len(hitches)} kept in detail)")
    groups = defaultdict(list)
    for hitch in hitches:
        groups[cause(hitch)].append(hitch["wall"])
    for name, walls in sorted(groups.items(), key=lambda item: -sum(item[1])):
        print(f"   {len(walls):>4} x  avg {sum(walls) / len(walls):>6.1f}  worst {max(walls):>6.1f}  {name}")
    print(f"\n-- The longest frames")
    for hitch in sorted(hitches, key=lambda hitch: -hitch["wall"])[:options.top]:
        print(hitch_lines(hitch, events))


if __name__ == "__main__":
    main()
