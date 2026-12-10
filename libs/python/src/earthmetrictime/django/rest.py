"""Django REST framework serializer field.

    from earthmetrictime.django.rest import EMTSerializerField

    class EventSerializer(serializers.Serializer):
        seen = EMTSerializerField()                 # "2026@346.534" in, EMT inside, stamp out
        seen_iso = serializers.DateTimeField(source="seen_datetime")   # keep ISO alongside

Output is the shortest lossless stamp by default, or a fixed ``precision``. Input is strict EMT
text; pass ``accept_iso=True`` to also take ISO 8601. ``ModelSerializer`` maps
:class:`~earthmetrictime.django.fields.EMTField` and ``EMTStampField`` to this field once this
module has been imported.
"""
from __future__ import annotations

from typing import Any, Optional

from django.utils.translation import gettext_lazy as _
from rest_framework import serializers

from .._instant import EMT
from . import fields as _fields

__all__ = ["EMTSerializerField"]


class EMTSerializerField(serializers.Field):
    default_error_messages = {
        "invalid": _("Enter an Earth Metric Time stamp such as 2026@346.534."),
    }

    def __init__(self, *, precision: Optional[int] = None, accept_iso: bool = False, **kwargs: Any) -> None:
        self.precision = precision
        self.accept_iso = accept_iso
        for text_only in ("max_length", "min_length", "allow_blank", "trim_whitespace"):
            kwargs.pop(text_only, None)  # ModelSerializer passes these for text columns
        super().__init__(**kwargs)

    def to_internal_value(self, data: Any) -> EMT:
        if isinstance(data, EMT):
            return data
        if not isinstance(data, str):
            self.fail("invalid")
        try:
            return EMT.from_any(data) if self.accept_iso else EMT.parse(data)
        except (ValueError, TypeError):
            self.fail("invalid")
        raise AssertionError  # pragma: no cover  (self.fail always raises)

    def to_representation(self, value: Any) -> str:
        t = EMT.from_any(value)
        return t.lossless() if self.precision is None else t.stamp(self.precision)


def _register() -> None:
    mapping = serializers.ModelSerializer.serializer_field_mapping
    mapping[_fields.EMTField] = EMTSerializerField
    mapping[_fields.EMTStampField] = EMTSerializerField


_register()
