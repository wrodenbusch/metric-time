"""SPEC section 4: a stamp has the shape of an e-mail address and of user@host.

These tests record, by running them, what Python's common validators do with a stamp.
The strict ones reject it. The lenient ones (a typical regex, ``email.utils.parseaddr``,
``urllib``) do not, which is why the library ships ``is_stamp`` as a guard and never
calls any of them itself."""
import ipaddress
import re
from email.utils import parseaddr
from urllib.parse import quote, urlsplit

import pytest

import earthmetrictime as emt
from earthmetrictime import EMT

STAMPS = ["2026@346.534", "2026@046.534", "2026@100.5"]


@pytest.mark.parametrize("stamp", STAMPS)
def test_stdlib_does_not_classify_a_stamp_as_url_host_or_ip(stamp):
    parts = urlsplit(stamp)
    assert parts.scheme == "" and parts.netloc == "" and parts.hostname is None
    with pytest.raises(ValueError):
        ipaddress.ip_address(stamp)
    with pytest.raises(ValueError):
        ipaddress.ip_address(stamp.split("@")[1])
    # a DNS host name label may not contain '@'
    assert not re.fullmatch(r"(?!-)[A-Za-z0-9-]{1,63}(?<!-)(\.(?!-)[A-Za-z0-9-]{1,63}(?<!-))*", stamp)
    # a mention (@name) must start with '@' and a letter; nothing stored begins with '@'
    assert not re.fullmatch(r"@[A-Za-z_][A-Za-z0-9_]*", stamp)
    assert not re.search(r"(?<![\w.])@[A-Za-z_]\w*", stamp)


@pytest.mark.parametrize("stamp", STAMPS)
def test_email_validator_package_rejects(stamp):
    ev = pytest.importorskip("email_validator")
    with pytest.raises(ev.EmailNotValidError):
        ev.validate_email(stamp, check_deliverability=False)


@pytest.mark.parametrize("stamp", STAMPS)
def test_validators_package_rejects(stamp):
    validators = pytest.importorskip("validators")
    assert not validators.email(stamp)
    assert not validators.url(stamp)
    assert not validators.domain(stamp)
    assert not validators.hostname(stamp)


@pytest.mark.parametrize("stamp", STAMPS)
def test_django_validators(stamp):
    """Version-dependent, measured: Django's EmailValidator rejects a stamp from 5.2 on; before
    that it accepts one whose last label has two or more digits. Never a URL on any version.
    (tests/test_django.py covers the shipped guard, validate_not_stamp.)"""
    django = pytest.importorskip("django")
    from django.core.exceptions import ValidationError
    from django.core.validators import EmailValidator, URLValidator

    with pytest.raises(ValidationError):
        URLValidator()(stamp)
    fooled = django.VERSION < (5, 2) and len(stamp.rsplit(".", 1)[1]) >= 2
    if fooled:
        EmailValidator()(stamp)            # the hazard: accepted
    else:
        with pytest.raises(ValidationError):
            EmailValidator()(stamp)


@pytest.mark.parametrize("stamp", STAMPS)
def test_pydantic_rejects(stamp):
    pydantic = pytest.importorskip("pydantic")
    pytest.importorskip("email_validator")

    class Mail(pydantic.BaseModel):
        value: pydantic.EmailStr

    class Url(pydantic.BaseModel):
        value: pydantic.AnyUrl

    for model in (Mail, Url):
        with pytest.raises(pydantic.ValidationError):
            model(value=stamp)


@pytest.mark.parametrize("stamp", STAMPS)
def test_lenient_checks_are_fooled_so_guard_first(stamp):
    """The hazard itself, pinned: these DO accept a stamp. Code that uses them must ask
    ``is_stamp`` first."""
    naive = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")
    assert naive.fullmatch(stamp)                       # the regex on a thousand sign-up forms
    assert parseaddr(stamp) == ("", stamp)              # parseaddr parses, it does not validate
    assert emt.is_stamp(stamp)

    def looks_like_email(text):
        return not emt.is_stamp(text) and bool(naive.fullmatch(text))

    assert not looks_like_email(stamp)
    assert looks_like_email("someone@example.org")


def test_is_stamp_is_narrow():
    for text in ("someone@example.org", "2026@example.org", "user@346.534", "@346.534",
                 "2026@346.534 ", "2025@364", "2026emt346.534", "mjd61384", "", None, 2026):
        assert not emt.is_stamp(text)
    for text in STAMPS + ["2026@346", "-0001@000", "10000@000.1"]:
        assert emt.is_stamp(text)


def test_stamp_directly_after_slashes_is_userinfo():
    """SPEC 4.2: http://2026@046.534/ is user 2026 at a host; the URL helper avoids it."""
    parts = urlsplit("http://2026@046.534/")
    assert parts.username == "2026" and parts.hostname == "046.534"
    t = EMT.parse("2026@046.534")
    safe = t.url(3)
    assert safe == "2026%40046.534" == quote(t.stamp(3), safe="")
    assert "@" not in safe
    parts = urlsplit(f"https://earthmetrictime.com/at/{safe}?t={safe}")
    assert parts.username is None and parts.hostname == "earthmetrictime.com"
    assert EMT.parse_url(parts.path.rsplit("/", 1)[1]) == t
    assert "@" not in t.restricted(3) and EMT.parse(t.restricted(3)) == t
    assert re.fullmatch(r"[a-z0-9.]+", t.restricted(3))          # container-tag and DNS-label safe apart from '.'
