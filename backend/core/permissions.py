from rest_framework.permissions import BasePermission, SAFE_METHODS


class IsOwnerOrReadOnly(BasePermission):
    """Only the object's `user` (or staff) may mutate it; anyone may read."""

    def has_object_permission(self, request, view, obj):
        if request.method in SAFE_METHODS:
            return True
        owner = getattr(obj, "user", getattr(obj, "owner", None))
        return bool(request.user and (request.user.is_staff or owner == request.user))


class IsRestaurantOwner(BasePermission):
    """Restaurant-side users only (menu & order management)."""

    message = "Only restaurant partners can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and (user.is_staff or user.role == "restaurant"))


class IsDeliveryPartner(BasePermission):
    message = "Only delivery partners can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and (user.is_staff or user.role == "delivery"))


class IsCustomer(BasePermission):
    message = "Only customers can perform this action."

    def has_permission(self, request, view):
        user = request.user
        return bool(user and user.is_authenticated and (user.is_staff or user.role == "customer"))
