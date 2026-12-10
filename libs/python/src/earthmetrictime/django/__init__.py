"""Django integration. Add the app to get the template filters:

    INSTALLED_APPS = [..., "earthmetrictime.django"]

    # models.py
    from earthmetrictime.django.fields import EMTField
    class Event(models.Model):
        seen = EMTField()                 # a timestamptz column; the attribute is an EMT

    # templates
    {% load emt %}  {{ event.seen|emt:3 }}  {{ event.seen|emt_time }}  {{ event.seen|emt_html }}

Also: ``earthmetrictime.django.fields.EMTStampField`` (a sortable, lossless text column),
``earthmetrictime.django.forms.EMTFormField`` and ``earthmetrictime.django.rest.EMTSerializerField``
(Django REST framework). Importing this package does not import Django.
"""
default_app_config = "earthmetrictime.django.apps.EarthMetricTimeConfig"
