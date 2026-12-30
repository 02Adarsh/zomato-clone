from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import CuisineViewSet, MenuCategoryViewSet, MenuItemViewSet, RestaurantViewSet, nearby, search

router = DefaultRouter()
router.register("restaurants", RestaurantViewSet, basename="restaurant")
router.register("cuisines", CuisineViewSet, basename="cuisine")
router.register("menu-items", MenuItemViewSet, basename="menu-item")
router.register("menu-categories", MenuCategoryViewSet, basename="menu-category")

urlpatterns = [
    path("search/", search, name="search"),
    path("home/", nearby, name="home-feed"),
    path("", include(router.urls)),
]
