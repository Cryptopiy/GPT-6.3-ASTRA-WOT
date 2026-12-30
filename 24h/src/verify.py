#!/usr/bin/env python3
"""Фоновые проверки распакованных исходников. Нужны только Python 3.9+ и Godot 4.7.2."""
import argparse
from collections import Counter
import datetime
from itertools import product
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

BASE = Path(__file__).resolve().parent
PROJECT = BASE / "ThunderFord"

# Команда (относительно res://), обязательный фрагмент журнала.
CORE = [
    ("lab/feedback --test-logic", "FEEDBACK "),
    ("lab/wake_check --test-logic", "WAKE "),
    ("lab/hud_feedback --test-logic", "HUD FEEDBACK "),
    ("lab/death_tail --test-logic", "DEATH "),
    ("lab/emblem --check", "EMBLEM "),
    ("lab/flow", "FLOW "),
    ("lab/engage", "ENGAGEMENT "),
    ("lab/director_test", "DIRECTOR "),
    ("lab/atmos_test", "ATMOS "),
    ("lab/map_test", "PAPER "),
    ("valley/lab/change", "restored "),
    ("forces/lab/contract", "CONTRACT checks "),
    ("forces/lab/escort all", "ESCORT "),
    ("garage/lab/mechanics", "PASS MECHANICS"),
    ("garage/lab/sortie", "PASS SORTIE"),
    ("lab/input_test --test-logic", "INPUT "),
    ("lab/timing", "TIMING "),
]

EXTRA = [
    ("garage/lab/finish", "PASS FINISH views=44 GL=false errors=0"),
    ("lab/observer_test --test-logic --survey", "OBSERVER 621/621 failures=0"),
    ("lab/career", "CAREER "),
    ("lab/future_profile", "failed=0 temporary_dirs="),
    ("lab/transition_mix --test-logic", "MIX 4712/4712 cases=216 restarts=216 new_shots=432 failures=0"),
    ("lab/vehicle_cycle", "PASS VEHICLE_CYCLE histories=10 errors=0"),
    ("lab/voices_mix", "VOICES 585/585 max=40 windows=18 released=564 failures=0"),
    ("lab/hud_test", "HUD "),
    ("lab/first_run", "FIRST RUN "),
    ("lab/map_labels", "PLACES "),
    ("lab/routes --test-logic --survey", "ROUTES "),
    ("lab/markers", "MARKERS "),
    ("lab/zone_clip --stress", "ZONE_CLIP checks="),
    ("lab/projections", "PROJECTIONS "),
    ("lab/event_record", "EVENT_RECORD "),
    ("lab/particles --frames=240", "PARTICLES "),
    ("lab/particles --view", "PLAYBACK "),
    ("valley/lab/tracks", "TRACKS_COMPLETE "),
    ("valley/lab/depth --full", "DEPTH_COMPLETE "),
    ("audio/lab/transitions --require-bank", "TRANSITIONS "),
    ("audio/lab/release --require-bank", "RELEASE "),
    ("audio/lab/esc_input --require-bank", "RELEASE "),
    ("audio/lab/lifecycle --test-logic --require-bank", "LIFECYCLE "),
    ("forces/lab/escort synthetic all", "ESCORT "),
    ("forces/lab/crossings valley checks", "CROSSINGS failures=0"),
    ("forces/lab/crossings valley assault", "ASSAULT seed=172 arrivals=10/10"),
    ("forces/lab/formation valley", "FORMATION runs=244 reached=244 recalled=244"),
]

DRIVE = [
    ("forces/lab/exercise mode=0,1,2 model=0,1 level=0,1,2 seed=172 driver=tactical adapt metrics", "RUN tactical "),
    ("forces/lab/exercise mode=1 model=0,1 level=1 seed=172 driver=hull metrics", "RUN hull "),
    ("forces/lab/exercise mode=0,2 model=0 level=2 seed=172 driver=field metrics", "RUN field "),
    ("forces/lab/exercise mode=2 model=0 level=1 seed=172 driver=field metrics", "RUN field "),
    ("forces/lab/alternatives seed=172 both required", "ALTERNATIVES runs=56"),
]
RUN = re.compile(r"^RUN (\w+) mode=(\d+) model=(\d+) level=(\d+) seed=172 result=(\d+)\b", re.M)


def arguments(command):
    if command == "import":
        return ["--import"]
    if command == "start":
        return ["--quit-after", "8", "--", "--qa"]
    script, *options = command.split()
    if script not in ("lab/emblem", "audio/lab/transitions", "audio/lab/release", "audio/lab/esc_input"):
        options.insert(0, "--qa")
    return ["--script", "res://" + script + ".gd", "--", *options]


def review(command, marker, body):
    problems = [s for s in body.splitlines() if re.search(
        r"SCRIPT ERROR|ERROR:|FATAL|Assertion failed|^FAIL(?:ED)? |(?:failures|errors)[ =][1-9]\d*", s)]
    if marker and marker not in body:
        problems.append("Нет итоговой строки " + marker)
    if command == "lab/future_profile":
        profile = re.search(r"^TF1H checks=(\d+) failed=0 temporary_dirs=(\d+) io_error=false\s*$", body, re.M)
        if not profile or int(profile[1]) < 86 or int(profile[2]) < 28:
            problems.append("Неполная проверка переноса профиля")
    if command == "lab/voices_mix" and not re.search(r"^MASTER frames=\d+ zero=[1-9]\d* dropped=0 ",body,re.M):
        problems.append("Звук пропустил кадры или не пройдена проверка тишины")
    if command.startswith(("audio/lab/release ", "audio/lab/esc_input ")):
        if not re.search(r"^RELEASE (\d+)/\1 pairs=20 guards=26 failures=0\s*$", body, re.M):
            problems.append("Неполная проверка звуковых переходов")
        if not re.search(r"^MASTER .* silence_peak=0(?:\.0+)? dropped=0 .* boundaries=698\s*$", body, re.M):
            problems.append("Нарушена тишина или потеряны данные микшера")
        if "esc_input" in command:
            keys = [int(n) for n in re.findall(r"^ESC_INPUT (\d+) ", body, re.M)]
            if keys != list(range(1, 41)):
                problems.append("Не все 40 нажатий Esc прошли через игровой обработчик")
    if command.startswith("forces/lab/escort "):
        routes = [int(n) for n in re.findall(r"^ESCORT (\d+) ok=true\b", body, re.M)]
        if sorted(routes) != list(range(14)):
            problems.append("Пройдены не все 14 маршрутов")
    if command.startswith("forces/lab/formation "):
        serials = [int(n) for n in re.findall(r"^CASE (\d+) .* ok=true\s*$", body, re.M)]
        if sorted(serials) != list(range(1, 245)) or "touched=0 contacts=0 ticks=0" not in body:
            problems.append("Неполная серия построений или обнаружено касание корпусов")
    if command.startswith("forces/lab/crossings ") and "CROSSINGS failures=0" not in body:
        problems.append("Нет результата проверки переправы")
    if command.startswith(("forces/lab/exercise ", "forces/lab/alternatives ")):
        runs = RUN.findall(body)
        if command.startswith("forces/lab/exercise "):
            args = dict(a.split("=") for a in command.split() if "=" in a)
            expected = Counter(product(*(args[a].split(",") for a in ("mode", "model", "level"))))
            if any(r[0] != args["driver"] for r in runs):
                problems.append("Непредусмотренный профиль управления")
        else:
            expected = Counter({("0", "1", "2"): 8, ("1", "0", "2"): 24, ("1", "1", "2"): 24})
        if Counter(r[1:4] for r in runs) != expected:
            problems.append("Неполная серия боёв")
        if any(r[4] not in ("1", "2") for r in runs):
            problems.append("Есть незавершённые бои")
    return problems


def check(engine, tasks, logdir, profile):
    env = dict(os.environ, APPDATA=str(profile), LOCALAPPDATA=str(profile),
               XDG_DATA_HOME=str(profile), XDG_CACHE_HOME=str(profile / "cache"),
               XDG_CONFIG_HOME=str(profile / "config"))
    initial = [engine, "--headless", "--audio-driver", "Dummy", "--path", str(PROJECT)]
    failures = []
    victories = set()
    for index, (command, marker) in enumerate(tasks, 1):
        label = command.split()[0].replace("/", "_")
        name = logdir / f"{index:02d}_{label}"
        cmd = initial + ["--log-file", str(name.with_suffix(".godot.log"))] + arguments(command)
        print(f"[{index}/{len(tasks)}] {command}", flush=True)
        begin = time.monotonic()
        with name.with_suffix(".log").open("wb") as output:
            try:
                result = subprocess.run(cmd, env=env, cwd=PROJECT, stdout=output,
                                        stderr=subprocess.STDOUT, timeout=3600, check=False)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = 124
        body = name.with_suffix(".log").read_text(encoding="utf-8", errors="replace")
        engine_log = name.with_suffix(".godot.log")
        if engine_log.exists():
            engine_text = engine_log.read_text(encoding="utf-8", errors="replace")
            if not body.strip() or (marker and marker not in body and marker in engine_text):
                body = engine_text
            else:
                body += "\n" + "\n".join(s for s in engine_text.splitlines() if "ERROR" in s)
        problems = review(command, marker, body)
        if (command, marker) in DRIVE and not code and not problems:
            victories.update(r[1:4] for r in RUN.findall(body) if r[4] == "1")
        duration = time.monotonic() - begin
        if code or problems:
            failures.append(command)
            print(f"  Сбой, код {code}, {duration:.1f} с. " + " / ".join(problems[:3]), flush=True)
            if command == "import":
                break
        else:
            print(f"  OK   {duration:.1f} с", flush=True)
    if all(t in tasks for t in DRIVE):
        missing = set(product("012", "01", "012")) - victories
        print(f"Варианты с победой {18-len(missing)} из 18")
        if missing:
            failures.append("Нет победы (задача, машина, сложность) " + str(sorted(missing)))
    if failures:
        print("Проверить в журнале\n" + "\n".join(failures))
        return 1
    print(f"Пройдено {len(tasks)} из {len(tasks)}")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot", nargs="?", default="godot", help="путь к Godot 4.7.2")
    parser.add_argument("--full", action="store_true", help="дополнительные тесты карты, повреждений и звука")
    parser.add_argument("--drive", action="store_true", help="также проверить прохождение боёв")
    args = parser.parse_args()
    candidate = Path(args.godot).expanduser()
    engine = str(candidate.resolve()) if candidate.is_file() else shutil.which(args.godot)
    if not engine or not (PROJECT / "project.godot").is_file():
        parser.error("Проверьте путь к движку и папке ThunderFord рядом с verify.py")
    date = datetime.datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    logdir = BASE / "checks" / date
    logdir.mkdir(parents=True)
    print("Журналы", logdir, flush=True)
    tasks = [("import", ""), ("start", "THUNDER_READY ")] + CORE
    if args.full:
        tasks += EXTRA
    if args.drive:
        tasks += DRIVE
    with tempfile.TemporaryDirectory(prefix="ThunderFord_test_") as folder:
        return check(engine, tasks, logdir, Path(folder))


if __name__ == "__main__":
    sys.exit(main())
