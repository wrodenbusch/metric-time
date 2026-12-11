"""Django model fields, form field, template filters and the DRF serializer field, against an
in-memory SQLite database. Skipped when Django is not installed."""
import datetime as dt

import pytest

django = pytest.importorskip("django")

from django.conf import settings  # noqa: E402

if not settings.configured:
    settings.configure(
        INSTALLED_APPS=["django.contrib.contenttypes", "earthmetrictime.django"],
        DATABASES={"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}},
        USE_TZ=True,
        TIME_ZONE="America/St_Johns",       # deliberately awkward: results must not depend on it
        TEMPLATES=[{"BACKEND": "django.template.backends.django.DjangoTemplates", "APP_DIRS": True}],
        DEFAULT_AUTO_FIELD="django.db.models.BigAutoField",
        SECRET_KEY="test",
    )
    django.setup()

from django import forms  # noqa: E402
from django.core import serializers as dj_serializers  # noqa: E402
from django.core.exceptions import ValidationError  # noqa: E402
from django.core.validators import EmailValidator, URLValidator  # noqa: E402
from django.db import connection, models  # noqa: E402
from django.template import Context, Template  # noqa: E402

import earthmetrictime as emt  # noqa: E402
from earthmetrictime import EMT  # noqa: E402
from earthmetrictime.django.fields import EMTField, EMTStampField  # noqa: E402
from earthmetrictime.django.forms import EMTFormField  # noqa: E402

T = EMT.parse("2026@346.534")
UTC = dt.timezone.utc
AWARE = dt.datetime(2026, 12, 10, 12, 48, 57, 600000, tzinfo=UTC)
STAMPS = ["2026@346.534", "2026@046.534", "2026@100.5"]


class Event(models.Model):
    seen = EMTField()
    exact = EMTStampField(null=True, blank=True)
    created = EMTField(auto_now_add=True)
    note = models.CharField(max_length=20, default="")

    class Meta:
        app_label = "earthmetrictime"


@pytest.fixture(scope="module", autouse=True)
def table():
    with connection.schema_editor() as editor:
        editor.create_model(Event)
    yield
    with connection.schema_editor() as editor:
        editor.delete_model(Event)


@pytest.fixture(autouse=True)
def clean(table):
    Event.objects.all().delete()


def test_model_field_round_trip_and_lookups():
    exact = EMT(T.unix_ns + 123_456_789)
    a = Event.objects.create(seen=exact, exact=exact, note="a")
    Event.objects.create(seen=AWARE + dt.timedelta(days=30), note="b")              # datetime accepted
    Event.objects.create(seen="2027@000", exact="2027@000", note="c")              # EMT text accepted
    Event.objects.create(seen=dt.datetime(2026, 1, 1), note="d")                   # naive = UTC, not St John's
    got = Event.objects.get(pk=a.pk)
    assert isinstance(got.seen, EMT) and isinstance(got.created, EMT)
    assert got.seen.unix_ns == exact.unix_ns - exact.unix_ns % 1000                # microseconds, floored
    assert got.exact == exact                                                      # text column: nanoseconds kept
    assert abs((got.created - EMT.now()).ns) < 10 * 10**9
    assert Event.objects.get(note="d").seen == EMT.from_iso("2026-01-01T00:00:00Z")
    assert Event.objects.get(note="b").exact is None
    assert list(Event.objects.filter(seen__gte=EMT.parse("2026@346.6")).order_by("seen").values_list("note", flat=True)) == ["c", "b"]
    assert list(Event.objects.order_by("seen").values_list("note", flat=True)) == ["d", "a", "c", "b"]
    assert list(Event.objects.filter(seen__lt=AWARE).values_list("note", flat=True)) == ["d"]
    assert Event.objects.filter(exact=exact).count() == 1
    assert list(Event.objects.filter(exact__gte=EMT.parse("2026@346")).order_by("exact").values_list("note", flat=True)) == ["a", "c"]
    assert Event.objects.values_list("seen", flat=True).order_by("seen").first() == EMT.from_iso("2026-01-01")
    # what is stored is an ordinary UTC timestamp and a fixed-width stamp
    with connection.cursor() as cursor:
        cursor.execute("select seen, exact from earthmetrictime_event where note = 'a'")
        raw_seen, raw_exact = cursor.fetchone()
    assert str(raw_seen).startswith("2026-12-10 12:48:57.723456")
    assert raw_exact == exact.stamp(14) and len(raw_exact) == 23 and EMT.parse(raw_exact) == exact
    with pytest.raises(ValidationError):
        Event(seen="someone@example.org").full_clean()
    with pytest.raises(ValidationError):
        Event.objects.filter(seen="nonsense")


def test_model_field_vectors(vectors):
    """Rows datetime can hold: stored through both column types and read back."""
    lo, hi = EMT.from_datetime(dt.datetime.min).unix_ns, EMT.from_datetime(dt.datetime.max).unix_ns
    rows = [r for r in vectors["instants"] if lo <= int(r["unix_ns"]) <= hi and 0 <= r["week_year"] <= 9999]
    assert len(rows) == 6208
    Event.objects.bulk_create([Event(seen=EMT(int(r["unix_ns"])), exact=EMT(int(r["unix_ns"])), note=str(i))
                               for i, r in enumerate(rows)])
    got = {int(e.note): e for e in Event.objects.all()}
    assert len(got) == len(rows)
    for i, r in enumerate(rows):
        ns = int(r["unix_ns"])
        assert got[i].exact.unix_ns == ns and got[i].exact.stamp(9) == r["stamp9"]
        assert got[i].seen.unix_ns == ns - ns % 1000 and got[i].seen.stamp(5) == r["stamp5"]
    # the text column sorts as the instants do (week-years 0000-9999)
    by_text = list(Event.objects.order_by("exact").values_list("note", flat=True))
    by_time = [str(i) for i, _ in sorted(enumerate(rows), key=lambda p: int(p[1]["unix_ns"]))]
    assert by_text == by_time


def test_serialization_and_deconstruct():
    Event.objects.create(seen=T, exact=T, note="x")
    text = dj_serializers.serialize("json", Event.objects.all())
    assert '"seen": "2026@346.534"' in text and '"exact": "2026@346.53400000000000"' in text
    Event.objects.all().delete()
    for obj in dj_serializers.deserialize("json", text):
        obj.save()
    assert Event.objects.get().seen == T == Event.objects.get().exact
    name, path, args, kwargs = EMTField(null=True).deconstruct()
    assert path == "earthmetrictime.django.fields.EMTField" and kwargs == {"null": True}
    assert EMTStampField().deconstruct()[1] == "earthmetrictime.django.fields.EMTStampField"
    assert EMTField().get_internal_type() == "DateTimeField" and EMTStampField().get_internal_type() == "CharField"


def test_form_field_and_model_form():
    f = EMTFormField()
    assert f.clean("2026@346.534") == T == f.clean(" 2026@346.534 ") == f.clean("mjd61384.534")
    assert f.clean("2026-12-10T12:48:57.6Z") == T
    assert f.prepare_value(T) == "2026@346.53400" and f.prepare_value(AWARE) == "2026@346.53400"
    assert EMTFormField(precision=3).prepare_value(T) == "2026@346.534"
    assert EMTFormField(required=False).clean("") is None
    for bad in ("someone@example.org", "2025@364", "tomorrow", "2026@346.534x"):
        with pytest.raises(ValidationError):
            f.clean(bad)
    with pytest.raises(ValidationError):
        EMTFormField(accept_iso=False).clean("2026-12-10T12:48:57.6Z")
    with pytest.raises(ValidationError):
        f.clean("")
    assert not f.has_changed(T, "2026@346.534") and f.has_changed(T, "2026@346.535")

    class EventForm(forms.ModelForm):
        class Meta:
            model = Event
            fields = ["seen", "exact", "note"]

    form = EventForm({"seen": "2026@346.534", "exact": "", "note": "from form"})
    assert isinstance(form.fields["seen"], EMTFormField) and isinstance(form.fields["exact"], EMTFormField)
    assert form.is_valid(), form.errors
    saved = form.save()
    assert Event.objects.get(pk=saved.pk).seen == T and Event.objects.get(pk=saved.pk).exact is None
    bad = EventForm({"seen": "someone@example.org", "note": "x"})
    assert not bad.is_valid() and "seen" in bad.errors
    assert 'value="2026@346.53400"' in str(EventForm(instance=saved)["seen"])


def test_template_filters(vectors):
    def render(src, **ctx):
        return Template("{% load emt %}" + src).render(Context(ctx))

    assert render("{{ w|emt }}", w=AWARE) == "2026@346.53400"
    assert render("{{ w|emt:3 }} {{ w|emt_time }} {{ w|emt_time:5 }} {{ w|emt_date }} {{ w|emt_short }}", w=AWARE) == \
        "2026@346.534 534emt 534.00emt 2026@346 @346.534"
    assert render("{{ w|emt:3 }}", w=T) == "2026@346.534" == render("{{ w|emt:3 }}", w="2026-12-10T12:48:57.6Z")
    assert render("{{ w|emt:3 }}", w=dt.datetime(2026, 12, 10, 12, 48, 57, 600000)) == "2026@346.534"   # naive = UTC
    assert render("{{ w|emt_spoken }}", w=T) == "five thirty-four E M T"
    assert render("{{ w|emt_words }}", w=T) == "the 11th Thursday of Q4 2026"
    assert render('{{ w|emt_words:"display" }}|{{ w|emt_words:"season" }}', w=AWARE) == \
        "Thursday · week 50 · Q4|the 11th Thursday of Fall 2026"
    assert render('{{ w|emt_words }}', w=dt.date(2027, 1, 1)) == "leap Friday 2026"
    assert render('[{{ w|emt_words:"month" }}][{{ n|emt_words }}]', w=T, n=None) == "[][]"
    assert render('{{ w|emt_words:"moon" }}', w=T) == "moon 13, day 11, 2026"
    assert render('{{ d|emt_duration_words }}|{{ d|emt_duration_words:"formal" }}|{{ s|emt_duration_words }}',
                  d=dt.timedelta(minutes=30), s="1dd") == "2 centi|2 centidays|1 deci"
    assert render('[{{ d|emt_duration_words }}][{{ d|emt_duration_words:"x" }}]', d="nonsense") == "[][]"
    assert render("{{ w|emt_html:3 }}", w=T) == '<time datetime="2026-12-10T12:48:57.600Z">2026@346.534</time>'
    assert render("{{ w|emt:0 }}", w=dt.date(2027, 1, 1)) == "2026@368"
    assert render("[{{ w|emt }}][{{ n|emt }}][{{ w|emt:'x' }}][{{ e|emt_time }}]", w="garbage", n=None, e="") == "[][][][]"
    # a local-zone-aware datetime: same instant, same stamp
    from django.utils import timezone
    assert render("{{ w|emt:3 }}", w=timezone.localtime(AWARE)) == "2026@346.534"
    for row in vectors["instants"][::37]:
        t = EMT(int(row["unix_ns"]))
        assert render("{{ t|emt:9 }}|{{ t|emt_time:5 }}|{{ t|emt_date }}", t=t) == \
            f"{row['stamp9']}|{row['time5']}|{row['date']}"


def test_drf_serializer_field():
    rf = pytest.importorskip("rest_framework")
    from rest_framework import serializers

    from earthmetrictime.django.rest import EMTSerializerField

    class EventSerializer(serializers.Serializer):
        seen = EMTSerializerField()
        shown = EMTSerializerField(precision=3, source="seen", read_only=True)
        iso = serializers.DateTimeField(source="seen_datetime", read_only=True)   # ISO stays alongside

    s = EventSerializer(data={"seen": "2026@346.534"})
    assert s.is_valid(), s.errors
    assert s.validated_data["seen"] == T
    exact = EMT(T.unix_ns + 1)
    out = EventSerializer({"seen": exact, "seen_datetime": exact.to_datetime()}).data
    assert out["seen"] == exact.lossless() and EMT.parse(out["seen"]) == exact
    assert out["shown"] == "2026@346.534" and out["iso"].startswith("2026-12-10T")
    for bad in ("someone@example.org", "2025@364", "2026-12-10T12:48:57.6Z", 5, None, ""):
        bad_s = EventSerializer(data={"seen": bad})
        assert not bad_s.is_valid() and "seen" in bad_s.errors, bad
    assert EMTSerializerField(accept_iso=True).to_internal_value("2026-12-10T12:48:57.6Z") == T

    class EventModelSerializer(serializers.ModelSerializer):
        class Meta:
            model = Event
            fields = ["id", "seen", "exact", "note"]

    ms = EventModelSerializer(data={"seen": "2026@346.534", "exact": "2026@346.534", "note": "drf"})
    assert isinstance(ms.fields["seen"], EMTSerializerField) and isinstance(ms.fields["exact"], EMTSerializerField)
    assert ms.is_valid(), ms.errors
    obj = ms.save()
    assert EventModelSerializer(Event.objects.get(pk=obj.pk)).data["seen"] == "2026@346.534"
    assert rf.VERSION


#: Measured in Docker against Django 4.2.30, 5.0.14, 5.1.15, 5.2.20, 6.0.11 and 6.1.4: before 5.2
#: EmailValidator accepts a stamp whose last label has two or more digits, and urlize links every
#: stamp as mailto:. From 5.2 on both leave stamps alone.
STRICT_DJANGO = django.VERSION >= (5, 2)


def _fooled(stamp):
    """Does this Django's own EmailValidator take the stamp for an e-mail address?"""
    return not STRICT_DJANGO and len(stamp.rsplit(".", 1)[1]) >= 2


@pytest.mark.parametrize("stamp", STAMPS)
def test_django_and_drf_email_validators_and_a_stamp(stamp):
    """SPEC section 4, pinned per Django version; the shipped guard works on all of them."""
    from earthmetrictime.django.validators import (
        StampSafeEmailValidator, validate_email_not_stamp, validate_not_stamp)

    def accepts(check):
        try:
            check(stamp)
        except ValidationError:
            return False
        return True

    assert accepts(EmailValidator()) == _fooled(stamp)
    assert accepts(forms.EmailField().clean) == _fooled(stamp)
    assert not accepts(URLValidator()) and not accepts(forms.URLField().clean)      # never a URL
    # the guard: identical on every version
    assert not accepts(validate_not_stamp) and not accepts(validate_email_not_stamp)
    assert not accepts(StampSafeEmailValidator()) and not accepts(forms.EmailField(validators=[validate_not_stamp]).clean)
    validate_email_not_stamp("someone@example.org")
    validate_not_stamp("someone@example.org")
    with pytest.raises(ValidationError):
        validate_email_not_stamp("not an address")
    assert forms.EmailField(validators=[validate_not_stamp]).clean("someone@example.org") == "someone@example.org"
    assert EMTFormField().clean(stamp) == EMT.parse(stamp) and emt.is_stamp(stamp)
    assert StampSafeEmailValidator() == StampSafeEmailValidator()          # deconstructible, for migrations
    try:
        from rest_framework import serializers
    except ImportError:
        return

    def drf_accepts(field):
        try:
            field.run_validation(stamp)
        except serializers.ValidationError:
            return False
        return True

    assert drf_accepts(serializers.EmailField()) == _fooled(stamp)                   # DRF uses Django's validator
    assert not drf_accepts(serializers.URLField())
    assert not drf_accepts(serializers.EmailField(validators=[validate_not_stamp]))


def test_urlize_and_a_stamp():
    """`urlize` links a bare stamp as mailto: before Django 5.2 (pinned); `emt_html` output,
    which wraps the stamp in <time>, is what templates should use."""
    from django.utils.html import urlize
    bare = urlize("seen at 2026@346.534 today")
    assert ("mailto:" in bare) == (not STRICT_DJANGO), bare
    assert "mailto:" in urlize("write to someone@example.org today")
    safe = Template("{% load emt %}{{ w|emt_html:3 }}").render(Context({"w": T}))
    assert "mailto:" not in safe and "<time" in safe
