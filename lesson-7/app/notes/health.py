from django.db import OperationalError, connection
from django.http import HttpResponse


def health(request):
    return HttpResponse("ok", content_type="text/plain")


def readiness(request):
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
    except OperationalError:
        return HttpResponse("database unavailable", status=503, content_type="text/plain")
    return health(request)
