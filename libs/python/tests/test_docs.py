"""Documentation examples are executed: every doctest in the package's docstrings and every
``pycon`` block of README.md."""
import doctest
import importlib
import re
from pathlib import Path

import pytest

README = Path(__file__).resolve().parents[1] / "README.md"
FLAGS = doctest.ELLIPSIS | doctest.NORMALIZE_WHITESPACE | doctest.IGNORE_EXCEPTION_DETAIL

CORE = ["earthmetrictime", "earthmetrictime._core", "earthmetrictime._instant"]
OPTIONAL = {"earthmetrictime.numpy": ["numpy"], "earthmetrictime.pandas": ["pandas"],
            "earthmetrictime.arrow": ["arrow"], "earthmetrictime.pendulum": ["pendulum"],
            "earthmetrictime.dateutil": ["dateutil"], "earthmetrictime.pydantic": ["pydantic"],
            "earthmetrictime.jinja2": ["jinja2"]}


@pytest.mark.parametrize("name", CORE + sorted(OPTIONAL))
def test_docstring_examples(name):
    for need in OPTIONAL.get(name, []):
        pytest.importorskip(need)
    module = importlib.import_module(name)
    result = doctest.testmod(module, optionflags=FLAGS)
    assert result.failed == 0
    # EMT, Duration, Fields, Labels and ParseError report the public module "earthmetrictime",
    # so their examples are collected (and counted) under the package, not the private modules.
    if name not in ("earthmetrictime._core", "earthmetrictime._instant"):
        assert result.attempted > 0


def test_public_class_examples():
    """doctest.testmod skips methods whose class reports another module, so the public classes
    defined in private modules are searched directly; this also counts what ran."""
    import earthmetrictime
    from earthmetrictime import _core, _instant
    finder, runner = doctest.DocTestFinder(), doctest.DocTestRunner(optionflags=FLAGS)
    names = set()
    for cls, mod in ((earthmetrictime.EMT, _instant), (earthmetrictime.Duration, _instant),
                     (earthmetrictime.Fields, _core), (earthmetrictime.Labels, _core)):
        for test in finder.find(cls, cls.__name__, module=False, globs=dict(vars(mod))):
            if test.examples:
                names.add(test.name)
                runner.run(test)
    assert runner.failures == 0
    for want in ("EMT", "EMT.words", "EMT.parse_words", "EMT.next_quarterly", "EMT.labels", "EMT.parse"):
        assert want in names, want



def _readme_sections():
    text = README.read_text(encoding="utf-8")
    sections = re.split(r"^## ", text, flags=re.M)
    out = []
    for section in sections:
        title = section.splitlines()[0]
        blocks = re.findall(r"```pycon\n(.*?)```", section, flags=re.S)
        if blocks:
            out.append((title, "\n".join(blocks)))
    return out


def test_readme_examples():
    """All pycon blocks run in one shared namespace, in order, like a reader following along."""
    sections = _readme_sections()
    assert len(sections) >= 5
    needs = {"Adapters": ["numpy", "pandas"], "Frameworks": ["pydantic", "jinja2"]}
    globs = {}
    ran = 0
    for title, source in sections:
        if any(importlib.util.find_spec(m) is None for m in needs.get(title, [])):
            continue
        test = doctest.DocTestParser().get_doctest(source, globs, f"README: {title}", str(README), 0)
        runner = doctest.DocTestRunner(optionflags=FLAGS)
        runner.run(test, clear_globs=False)
        globs = test.globs
        result = runner.summarize(verbose=False)
        assert result.failed == 0, title
        ran += result.attempted
    assert ran >= 25


def test_core_imports_no_optional_dependency():
    """`import earthmetrictime` must not pull in numpy, pandas, arrow, pendulum or dateutil."""
    import subprocess
    import sys
    code = ("import sys, earthmetrictime, earthmetrictime._cli, earthmetrictime.logging; "
            "bad = [m for m in ('numpy','pandas','arrow','pendulum','dateutil','pydantic','django','sqlalchemy','jinja2') if m in sys.modules]; "
            "print(bad); sys.exit(1 if bad else 0)")
    out = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True)
    assert out.returncode == 0, out.stdout + out.stderr
