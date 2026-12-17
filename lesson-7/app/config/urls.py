from django.urls import path

from notes.health import health, readiness
from notes.views import index


urlpatterns = [
    path("", index, name="index"),
    path("healthz/", health, name="health"),
    path("readyz/", readiness, name="readiness"),
]
