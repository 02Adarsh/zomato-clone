from django.db.models import Avg, Count
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response

from core.permissions import IsOwnerOrReadOnly

from .models import Review, ReviewVote
from .serializers import CreateReviewSerializer, OwnerResponseSerializer, ReviewSerializer


class ReviewViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    filterset_fields = ["restaurant"]
    ordering_fields = ("created_at", "rating", "helpful_count")
    ordering = ("-created_at",)

    def get_queryset(self):
        qs = Review.objects.filter(is_hidden=False).select_related("user", "restaurant")
        if self.action in {"list", "retrieve"}:
            return qs
        return qs.filter(user=self.request.user)

    def get_serializer_class(self):
        if self.action == "create":
            return CreateReviewSerializer
        return ReviewSerializer

    def get_permissions(self):
        if self.action in {"list", "retrieve", "summary"}:
            return [AllowAny()]
        return [IsAuthenticated()]

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        review = serializer.save()
        return Response(ReviewSerializer(review, context={"request": request}).data,
                        status=status.HTTP_201_CREATED)

    def destroy(self, request, *args, **kwargs):
        review = self.get_object()
        if review.user != request.user and not request.user.is_staff:
            return Response({"detail": "Not allowed."}, status=status.HTTP_403_FORBIDDEN)
        review.delete()
        return Response(status=status.HTTP_204_NO_CONTENT)

    @action(detail=False, methods=["get"], permission_classes=[AllowAny])
    def summary(self, request):
        """Rating histogram used by the restaurant page."""
        restaurant_id = request.query_params.get("restaurant")
        qs = Review.objects.filter(is_hidden=False)
        if restaurant_id:
            qs = qs.filter(restaurant_id=restaurant_id)
        agg = qs.aggregate(avg=Avg("rating"), count=Count("id"),
                           delivery=Avg("delivery_rating"))
        histogram = {
            star: qs.filter(rating=star).count() for star in range(5, 0, -1)
        }
        return Response(
            {
                "average": round(agg["avg"] or 0, 1),
                "count": agg["count"] or 0,
                "delivery_average": round(agg["delivery"] or 0, 1),
                "histogram": histogram,
            }
        )

    @action(detail=True, methods=["post"])
    def helpful(self, request, pk=None):
        review = self.get_object()
        vote, created = ReviewVote.objects.get_or_create(review=review, user=request.user)
        if not created:
            vote.delete()
            Review.objects.filter(pk=review.pk).update(
                helpful_count=max(0, review.helpful_count - 1)
            )
            return Response({"helpful": False})
        review.refresh_from_db()
        return Response({"helpful": True, "helpful_count": review.helpful_count})

    @action(detail=True, methods=["post"], permission_classes=[IsAuthenticated])
    def respond(self, request, pk=None):
        """Restaurant owner replies to a review."""
        review = self.get_object()
        if not (request.user.is_staff or review.restaurant.owner == request.user):
            return Response({"detail": "Only the restaurant can respond."},
                            status=status.HTTP_403_FORBIDDEN)
        serializer = OwnerResponseSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        from django.utils import timezone

        review.owner_response = serializer.validated_data["response"]
        review.owner_responded_at = timezone.now()
        review.save(update_fields=["owner_response", "owner_responded_at"])
        return Response(ReviewSerializer(review, context={"request": request}).data)
