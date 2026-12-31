from datetime import time

from django.test import TestCase
from rest_framework.test import APIClient
from rest_framework_simplejwt.tokens import RefreshToken

from accounts.models import Address, User
from restaurants.models import MenuCategory, MenuItem, Restaurant

from .models import Order


class EmailUserCheckoutTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            email="customer@example.com", name="Email Customer", password=None
        )
        self.owner = User.objects.create_user(
            email="owner@example.com", name="Email Owner", password=None
        )
        self.restaurant = Restaurant.objects.create(
            owner=self.owner,
            name="Email Test Restaurant",
            locality="Test Locality",
            city="Patna",
            state="Bihar",
            min_order=0,
            opening_time=time(0, 0),
            closing_time=time(23, 59),
        )
        self.category = MenuCategory.objects.create(
            restaurant=self.restaurant, name="Test menu"
        )
        self.item = MenuItem.objects.create(
            restaurant=self.restaurant,
            category=self.category,
            name="Test dish",
            price=100,
            is_available=True,
        )
        self.address = Address.objects.create(
            user=self.user,
            receiver_name="Email Customer",
            receiver_phone="",
            line1="1 Email Street",
            city="Patna",
            state="Bihar",
            pincode="800001",
        )
        self.client = APIClient()
        self.client.credentials(
            HTTP_AUTHORIZATION=f"Bearer {RefreshToken.for_user(self.user).access_token}"
        )

    def test_cart_and_checkout_work_without_a_phone_number(self):
        self.assertIsNone(self.user.phone)
        response = self.client.post(
            "/api/v1/cart/items/", {"menu_item": self.item.pk, "quantity": 2}, format="json"
        )
        self.assertEqual(response.status_code, 201, response.data)

        response = self.client.get("/api/v1/cart/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(str(response.data["totals"]["subtotal"]), "200.00")

        response = self.client.post(
            "/api/v1/orders/",
            {"address": self.address.pk, "payment_method": "cod", "tip": 10},
            format="json",
        )
        self.assertEqual(response.status_code, 201, response.data)
        order = Order.objects.get(pk=response.data["order"]["id"])
        self.assertEqual(order.user, self.user)
        self.assertEqual(order.delivery_phone, "")
        self.assertEqual(order.items.count(), 1)
        self.assertEqual(order.items.first().quantity, 2)
        self.assertFalse(order.restaurant.menu_items.filter(pk=self.item.pk).first() is None)

        response = self.client.get(f"/api/v1/orders/{order.pk}/")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(response.data["restaurant_phone"], "")
        self.assertEqual(response.data["rider"], None)

        response = self.client.get("/api/v1/cart/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["items"], [])
