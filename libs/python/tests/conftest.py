"""Shared fixtures. The vectors are read from the repository's vectors/vectors.json in full;
nothing is copied into the test suite."""
import importlib.util
import json
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[3]
VECTORS_PATH = REPO / "vectors" / "vectors.json"


@pytest.fixture(scope="session")
def vectors():
    with open(VECTORS_PATH, encoding="utf-8") as f:
        v = json.load(f)
    assert len(v["instants"]) == 6576, "vectors.json changed size: update the documented counts"
    return v


@pytest.fixture(scope="session")
def ref():
    """The reference implementation, imported from reference/emt_ref.py."""
    spec = importlib.util.spec_from_file_location("emt_ref", REPO / "reference" / "emt_ref.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod
