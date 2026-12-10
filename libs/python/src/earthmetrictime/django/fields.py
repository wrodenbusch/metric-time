"""Model fields whose Python value is an :class:`earthmetrictime.EMT`."""
from __future__ import annotations

import datetime as _dt
from typing import Any, Optional

from django.core.exceptions import ValidationError
from django.db import models
from django.utils.translation import gettext_lazy as _

from .._instant import EMT
from . import forms as _forms

__all__ = ["EMTField", "EMTStampField"]

_UTC = _dt.timezone.utc


def _coerce(value: Any) -> EMT:
    try:
        return EMT.from_any(value)
    except (ValueError, TypeError):
        raise ValidationError(_("“%(value)s” is not an Earth Metric Time stamp."),
                              code="invalid", params={"value": value}) from None


class EMTField(models.DateTimeField):
    """Stored as an ordinary ``DateTimeField`` column (UTC, microseconds) that every other tool
    can read; the model attribute is an :class:`EMT`. Sub-microsecond digits are floored on save.

    Assign or filter with an ``EMT``, a ``datetime`` (naive = UTC, whatever ``TIME_ZONE`` says),
    a ``date``, or EMT / ISO 8601 text: ``Event.objects.filter(seen__gte=EMT.parse("2026@346"))``.
    ``auto_now`` and ``auto_now_add`` work and give EMT values.
    """

    description = _("Earth Metric Time instant (stored as a UTC date-time)")

    def from_db_value(self, value: Any, expression: Any, connection: Any) -> Optional[EMT]:
        return None if value is None else EMT.from_datetime(value)

    def to_python(self, value: Any) -> Optional[EMT]:
        if value is None or isinstance(value, EMT):
            return value
        return _coerce(value)

    def get_prep_value(self, value: Any) -> Optional[_dt.datetime]:
        if value is None:
            return None
        return _coerce(value).to_datetime()

    def get_db_prep_value(self, value: Any, connection: Any, prepared: bool = False) -> Any:
        if not prepared:
            value = self.get_prep_value(value)
        if value is not None and not connection.features.supports_timezones:
            # SQLite/MySQL: Django stores naive values in the connection's zone, which is UTC
            # unless the project overrides DATABASES[...]["TIME_ZONE"]
            from django.utils import timezone
            value = timezone.make_naive(value, connection.timezone)
        return connection.ops.adapt_datetimefield_value(value) if value is not None else None

    def pre_save(self, model_instance: Any, add: bool) -> Any:
        if self.auto_now or (self.auto_now_add and add):
            value = EMT.now()
            setattr(model_instance, self.attname, value)
            return value
        return getattr(model_instance, self.attname)

    def value_to_string(self, obj: Any) -> str:
        value = self.value_from_object(obj)
        return "" if value is None else _coerce(value).lossless()

    def formfield(self, **kwargs: Any) -> Any:
        kwargs.setdefault("form_class", _forms.EMTFormField)
        return models.Field.formfield(self, **kwargs)


class EMTStampField(models.CharField):
    """Stored as text: the stamp with 14 fraction digits, which carries the nanosecond exactly.
    Use it when the column itself should read as EMT or when microseconds are not enough.

    The text is fixed-width for week-years 0000-9999, so within that range it sorts and compares
    correctly as a string (``__gte``, ``order_by``). The model attribute is an :class:`EMT`.
    """

    description = _("Earth Metric Time stamp (stored as lossless text)")
    DIGITS = 14

    def __init__(self, *args: Any, **kwargs: Any) -> None:
        kwargs.setdefault("max_length", 32)
        super().__init__(*args, **kwargs)

    def from_db_value(self, value: Any, expression: Any, connection: Any) -> Optional[EMT]:
        return None if value in (None, "") else EMT.parse(value)

    def to_python(self, value: Any) -> Optional[EMT]:
        if value is None or isinstance(value, EMT):
            return value
        if value == "":
            return None
        return _coerce(value)

    def get_prep_value(self, value: Any) -> Optional[str]:
        if value is None or value == "":
            return None if self.null else ""
        return _coerce(value).stamp(self.DIGITS)

    def value_to_string(self, obj: Any) -> str:
        value = self.value_from_object(obj)
        return "" if value is None else _coerce(value).stamp(self.DIGITS)

    def formfield(self, **kwargs: Any) -> Any:
        kwargs.setdefault("form_class", _forms.EMTFormField)
        kwargs.pop("max_length", None)
        defaults = {"required": not self.blank, "label": self.verbose_name, "help_text": self.help_text}
        defaults.update(kwargs)
        form_class = defaults.pop("form_class")
        return form_class(**defaults)
