"""The command line, in-process and as `python -m earthmetrictime`."""
import json
import subprocess
import sys

from earthmetrictime import EMT
from earthmetrictime._cli import explain, main


def run(capsys, *argv):
    code = main(list(argv))
    out = capsys.readouterr()
    return code, out.out, out.err


def test_now(capsys):
    code, out, _ = run(capsys)
    assert code == 0 and abs((EMT.parse(out.strip()) - EMT.now()).ns) < 5 * 10**9
    code, out, _ = run(capsys, "now", "-p", "3", "--form", "time")
    assert code == 0 and out.strip().endswith("emt") and len(out.strip()) == 6
    code, out, _ = run(capsys, "now", "--form", "all")
    assert [line.split()[0] for line in out.splitlines()] == [
        "stamp", "date", "time", "clock", "short", "mjd", "restricted", "url", "iso"]
    code, out, _ = run(capsys, "now", "--json")
    data = json.loads(out)
    assert EMT(int(data["unix_ns"])).stamp() == data["stamp"] and "week_year" in data and "year" not in data
    t = EMT(int(data["unix_ns"]))
    assert (data["iso_week"], data["quarter_number"], data["words"], data["display"]) == (
        t.iso_week, t.quarter_number, t.words(), t.words("display"))


def test_convert_both_directions(capsys):
    code, out, _ = run(capsys, "convert", "2026@346.534", "2026-12-10T12:48:57.6Z", "unix:1796906937.6",
                       "mjd61384.534", "2026%40346.534", "2026emt346.534", "534emt", "2027-01-01")
    assert code == 0
    assert out.splitlines() == [
        "2026-12-10T12:48:57.6Z", "2026@346.53400", "2026@346.53400", "2026-12-10T12:48:57.6Z",
        "2026-12-10T12:48:57.6Z", "2026-12-10T12:48:57.6Z", "12:48:57.6 UTC", "2026@368.00000"]
    code, out, _ = run(capsys, "convert", "-p", "3", "2026-12-10T12:48:57.6Z", "2026@346")
    assert out.splitlines() == ["2026@346.534", "2026-12-10T00:00:00.000Z"]
    code, out, err = run(capsys, "convert", "2025@364", "2026@346")
    assert code == 2 and out.strip() == "2026-12-10T00:00:00Z" and "cannot read '2025@364'" in err
    code, out, _ = run(capsys, "convert", "the 11th Thursday of Q4 2026", "leap Thursday 2026")
    assert code == 0 and out.splitlines() == ["2026-12-10T00:00:00Z", "2026-12-31T00:00:00Z"]


def test_explain(capsys):
    text = explain("2026@346.534")
    assert "week-year   2026" in text and "day         346" in text
    # SPEC 3a: displays show the weekday by name and weeks and quarters counted from 1.
    assert "weekday     Thursday  (ISO weekday 4; field weekday = 3, from 0)" in text
    assert "week        50 · Q4, week 11 of the quarter" in text
    assert "in words    the 11th Thursday of Q4 2026  /  the 50th Thursday of 2026" in text
    leap = explain("2026@367")
    assert "week        53 · the leap week, in no quarter" in leap and "leap Thursday 2026" in leap
    assert "moon        13, day 11  (moon 13, day 11, 2026)" in text
    assert "moon        none: the leap week belongs to no moon" in leap
    code, out, _ = run(capsys, "convert", "moon 13, day 11, 2026")
    assert out.strip() == "2026-12-10T00:00:00Z"
    assert explain("the 11th Thursday of Q4 2026").splitlines()[2] == explain("2026@346").splitlines()[2]
    assert "2026-12-10T12:48:57.6Z <= t < 2026-12-10T12:50:24Z" in text and "mjd61384.534" in text
    assert "said        five thirty-four E M T" in text
    assert "NOTE" not in text
    new_year = explain("2027-01-01T00:00:00Z")
    assert "week-year   2026" in new_year and "leap week" in new_year
    assert "Gregorian year here is 2027, the week-year is 2026" in new_year
    assert "12:49:07.968 <= t < 12:49:08.832" in explain("534.12emt")
    assert "end of the day" in explain("999emt")
    code, out, err = run(capsys, "explain", "nonsense")
    assert code == 2 and out == "" and "cannot read" in err


def test_module_entry_point():
    out = subprocess.run([sys.executable, "-m", "earthmetrictime", "convert", "2026@346.534"],
                         capture_output=True, text=True, check=True)
    assert out.stdout == "2026-12-10T12:48:57.6Z\n"
