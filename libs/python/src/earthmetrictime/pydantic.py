"""pydantic v2 types: validate and serialise EMT values in models.

    >>> from pydantic import BaseModel
    >>> from earthmetrictime.pydantic import EMTStamp, EMTDuration
    >>> class Event(BaseModel):
    ...     at: EMTStamp
    ...     took: EMTDuration = None
    >>> e = Event(at="2026@346.534", took="62.5md")
    >>> e.at.week_year, e.at.day, e.took.ns
    (2026, 346, 5400000000000)
    >>> e.model_dump_json()
    '{"at":"2026@346.534","took":"0.0625d"}'
    >>> Event.model_validate_json(e.model_dump_json()) == e
    True

Input may be an :class:`~earthmetrictime.EMT`, strict EMT text (stamp, restricted form or
``mjd`` day count) or, in Python mode, a ``datetime`` (naive = UTC). JSON output is the shortest
stamp that parses back to the same nanosecond, so a model round-trips exactly. An e-mail
address is not a stamp and a stamp is not an e-mail address: ``EmailStr`` rejects
``2026@346.534`` and ``EMTStamp`` rejects ``someone@example.org``.
"""
from __future__ import annotations

import datetime as _dt
from typing import Any

from pydantic import GetCoreSchemaHandler, GetJsonSchemaHandler
from pydantic.json_schema import JsonSchemaValue
from pydantic_core import core_schema

from ._instant import EMT, Duration

try:  # Annotated is in typing from 3.9
    from typing import Annotated
except ImportError:  # pragma: no cover
    from typing_extensions import Annotated

__all__ = ["EMTStamp", "EMTDuration", "STAMP_PATTERN", "DURATION_PATTERN"]

#: What ``EMT.parse`` accepts, as a JSON-Schema pattern (the calendar check, e.g. that day 364
#: exists in that week-year, is beyond a regular expression and is done by the validator).
STAMP_PATTERN = (r"^(-?[0-9]{4,}(@|emt)[0-9]{3}(\.[0-9]{1,18})?"
                 r"|(mjd|MJD ?)-?[0-9]+(\.[0-9]{1,18})?)$")
DURATION_PATTERN = r"^-?[0-9]+(\.[0-9]{1,18})?(d|md|ud|µd)$"


def _to_emt(value: Any) -> EMT:
    if isinstance(value, EMT):
        return value
    if isinstance(value, str):
        return EMT.parse(value)
    if isinstance(value, _dt.datetime):
        return EMT.from_datetime(value)
    raise ValueError("expected an Earth Metric Time stamp such as '2026@346.534'")


def _to_duration(value: Any) -> Duration:
    if isinstance(value, Duration):
        return value
    if isinstance(value, str):
        return Duration.parse(value)
    if isinstance(value, _dt.timedelta):
        return Duration.from_timedelta(value)
    raise ValueError("expected an Earth Metric Time duration such as '62.5md'")


class _StampAnnotation:
    @classmethod
    def __get_pydantic_core_schema__(cls, source: Any, handler: GetCoreSchemaHandler) -> core_schema.CoreSchema:
        return core_schema.json_or_python_schema(
            json_schema=core_schema.no_info_after_validator_function(EMT.parse, core_schema.str_schema()),
            python_schema=core_schema.no_info_plain_validator_function(_to_emt),
            serialization=core_schema.plain_serializer_function_ser_schema(
                lambda t: t.lossless(), when_used="json"),
        )

    @classmethod
    def __get_pydantic_json_schema__(cls, schema: core_schema.CoreSchema,
                                     handler: GetJsonSchemaHandler) -> JsonSchemaValue:
        return {
            "type": "string", "format": "emt-stamp", "pattern": STAMP_PATTERN,
            "title": "Earth Metric Time stamp",
            "description": "week-year@day.fraction, UTC; not an e-mail address. "
                           "https://earthmetrictime.com",
            "examples": ["2026@346.534"],
        }


class _DurationAnnotation:
    @classmethod
    def __get_pydantic_core_schema__(cls, source: Any, handler: GetCoreSchemaHandler) -> core_schema.CoreSchema:
        return core_schema.json_or_python_schema(
            json_schema=core_schema.no_info_after_validator_function(Duration.parse, core_schema.str_schema()),
            python_schema=core_schema.no_info_plain_validator_function(_to_duration),
            serialization=core_schema.plain_serializer_function_ser_schema(
                lambda d: d.lossless(), when_used="json"),
        )

    @classmethod
    def __get_pydantic_json_schema__(cls, schema: core_schema.CoreSchema,
                                     handler: GetJsonSchemaHandler) -> JsonSchemaValue:
        return {
            "type": "string", "format": "emt-duration", "pattern": DURATION_PATTERN,
            "title": "Earth Metric Time duration", "examples": ["0.0625d", "62.5md"],
        }


#: Use as a field type: ``at: EMTStamp``. The value is an :class:`earthmetrictime.EMT`.
EMTStamp = Annotated[EMT, _StampAnnotation]
#: Use as a field type: ``took: EMTDuration``. The value is an :class:`earthmetrictime.Duration`.
EMTDuration = Annotated[Duration, _DurationAnnotation]
