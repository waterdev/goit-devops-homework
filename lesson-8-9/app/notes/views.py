from django.shortcuts import redirect, render
from django.views.decorators.http import require_http_methods

from .forms import NoteForm
from .models import Note


@require_http_methods(["GET", "HEAD", "POST"])
def index(request):
    form = NoteForm(request.POST if request.method == "POST" else None)
    if form.is_bound and form.is_valid():
        form.save()
        return redirect("index")

    return render(request, "notes/index.html", {"form": form, "notes": Note.objects.all()})
