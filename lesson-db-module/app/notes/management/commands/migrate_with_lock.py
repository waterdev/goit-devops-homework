from time import monotonic, sleep

from django.core.management import call_command
from django.core.management.base import BaseCommand
from django.db import OperationalError, connection


class Command(BaseCommand):
    help = "Run Django migrations under a PostgreSQL advisory lock."

    def handle(self, *args, **options):
        deadline = monotonic() + 120
        while True:
            try:
                connection.ensure_connection()
                break
            except OperationalError:
                if monotonic() >= deadline:
                    raise
                sleep(2)

        lock_id = 318407
        with connection.cursor() as cursor:
            cursor.execute("SELECT pg_advisory_lock(%s)", [lock_id])
            try:
                call_command("migrate", interactive=False)
            finally:
                cursor.execute("SELECT pg_advisory_unlock(%s)", [lock_id])
