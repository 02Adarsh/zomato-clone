from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils import timezone

from core.models import TimeStampedModel


class Review(TimeStampedModel):
    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="reviews")
    restaurant = models.ForeignKey("restaurants.Restaurant", on_delete=models.CASCADE,
                                   related_name="reviews")
    order = models.ForeignKey("orders.Order", null=True, blank=True, on_delete=models.SET_NULL,
                              related_name="reviews")
    rating = models.PositiveSmallIntegerField(
        validators=[MinValueValidator(1), MaxValueValidator(5)]
    )
    delivery_rating = models.PositiveSmallIntegerField(null=True, blank=True,
                                                       validators=[MinValueValidator(1), MaxValueValidator(5)])
    comment = models.TextField(max_length=1000, blank=True)
    images = models.JSONField(default=list, blank=True, help_text="List of image URLs")
    is_verified_order = models.BooleanField(default=False)
    is_hidden = models.BooleanField(default=False)
    helpful_count = models.PositiveIntegerField(default=0)
    owner_response = models.TextField(blank=True)
    owner_responded_at = models.DateTimeField(null=True, blank=True)

    class Meta(TimeStampedModel.Meta):
        indexes = [models.Index(fields=["restaurant", "-created_at"])]

    def __str__(self):
        return f"{self.user.name} → {self.restaurant.name} ({self.rating}★)"

    def save(self, *args, **kwargs):
        if self.order_id and self.order and self.order.status == "delivered":
            self.is_verified_order = True
        super().save(*args, **kwargs)
        self.restaurant.recalculate_rating()


class ReviewVote(models.Model):
    review = models.ForeignKey(Review, on_delete=models.CASCADE, related_name="votes")
    user = models.ForeignKey("accounts.User", on_delete=models.CASCADE, related_name="review_votes")
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = ("review", "user")

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)
        Review.objects.filter(pk=self.review_id).update(
            helpful_count=models.F("helpful_count") + 1
        )
