from django.db import models


class TimeStampedModel(models.Model):
    """Abstract base that every domain model inherits for audit columns."""

    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        abstract = True
        ordering = ("-created_at",)
