from django.contrib import admin

from .models import Review, ReviewVote


@admin.register(Review)
class ReviewAdmin(admin.ModelAdmin):
    list_display = ("user", "restaurant", "rating", "is_verified_order", "is_hidden", "created_at")
    list_filter = ("rating", "is_verified_order", "is_hidden")
    search_fields = ("user__phone", "restaurant__name", "comment")
    list_editable = ("is_hidden",)


@admin.register(ReviewVote)
class ReviewVoteAdmin(admin.ModelAdmin):
    list_display = ("review", "user", "created_at")
