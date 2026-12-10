"""Guards for SPEC section 4: a stamp has the shape of an e-mail address.

Django's ``EmailValidator`` accepts ``2026@346.534`` before Django 5.2 (and ``urlize`` turns it
into a ``mailto:`` link); from 5.2 both leave it alone. These work the same on every version:

    email = models.EmailField(validators=[validate_not_stamp])
    email = forms.EmailField(validators=[validate_not_stamp])
    validate_email_not_stamp("someone@example.org")      # a drop-in for validate_email
"""
from __future__ import annotations

from typing import Any

from django.core.exceptions import ValidationError
from django.core.validators import EmailValidator
from django.utils.deconstruct import deconstructible
from django.utils.translation import gettext_lazy as _

from .._core import is_stamp

__all__ = ["validate_not_stamp", "StampSafeEmailValidator", "validate_email_not_stamp"]


def validate_not_stamp(value: Any) -> None:
    """Raises ``ValidationError`` if the value is an Earth Metric Time stamp."""
    if is_stamp(value):
        raise ValidationError(_("This is a time (an Earth Metric Time stamp), not an e-mail address."),
                              code="emt_stamp", params={"value": value})


@deconstructible
class StampSafeEmailValidator(EmailValidator):
    """``EmailValidator`` that first refuses EMT stamps, on every Django version."""

    def __call__(self, value: Any) -> None:
        validate_not_stamp(value)
        super().__call__(value)


validate_email_not_stamp = StampSafeEmailValidator()
