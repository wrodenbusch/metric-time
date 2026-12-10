"""Form field: the user types a stamp (or ISO 8601), the cleaned value is an EMT."""
from __future__ import annotations

from typing import Any, Optional

from django import forms
from django.core.exceptions import ValidationError
from django.utils.translation import gettext_lazy as _

from .._instant import EMT

__all__ = ["EMTFormField"]


class EMTFormField(forms.CharField):
    """Cleans to an :class:`earthmetrictime.EMT`. Accepts strict EMT text (``2026@346.534``,
    ``2026emt346.534``, ``mjd61384.534``) and, unless ``accept_iso=False``, ISO 8601 text.
    Initial values and re-displayed values are shown as a stamp with ``precision`` digits."""

    default_error_messages = {
        "invalid": _("Enter an Earth Metric Time stamp such as 2026@346.534."),
    }

    def __init__(self, *, precision: int = 5, accept_iso: bool = True, **kwargs: Any) -> None:
        self.precision = precision
        self.accept_iso = accept_iso
        kwargs.setdefault("strip", True)
        super().__init__(**kwargs)

    def to_python(self, value: Any) -> Optional[EMT]:
        if isinstance(value, EMT):
            return value
        text = super().to_python(value)
        if text in self.empty_values:
            return None
        try:
            return EMT.from_any(text) if self.accept_iso else EMT.parse(text)
        except (ValueError, TypeError):
            raise ValidationError(self.error_messages["invalid"], code="invalid") from None

    def prepare_value(self, value: Any) -> Any:
        if isinstance(value, EMT):
            return value.stamp(self.precision)
        if value is not None and not isinstance(value, str):
            try:
                return EMT.from_any(value).stamp(self.precision)
            except (ValueError, TypeError):
                return value
        return value

    def has_changed(self, initial: Any, data: Any) -> bool:
        try:
            return self.to_python(initial) != self.to_python(data)
        except ValidationError:
            return True
