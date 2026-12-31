import os
from unittest.mock import patch

from django.test import TestCase, override_settings


@override_settings(
    DEBUG=False,
    APP_VERSION="1.0.0",
    APP_BUILD_NUMBER=1,
    APP_UPDATE_URL="",
    APP_UPDATE_NOTES="",
    APP_UPDATE_MANDATORY=False,
)
class AppVersionViewTests(TestCase):
    def test_public_update_metadata_and_build_comparison(self):
        env = {
            "APP_LATEST_VERSION": "1.1.0",
            "APP_LATEST_BUILD": "2",
            "APP_UPDATE_URL": "https://example.com/zomato-1.1.0.apk",
            "APP_UPDATE_NOTES": "Bug fixes and faster login",
            "APP_UPDATE_MANDATORY": "false",
        }
        with patch.dict(os.environ, env, clear=False):
            response = self.client.get("/api/v1/app/version/?build=1")
        self.assertEqual(response.status_code, 200)
        data = response.json()
        self.assertEqual(data["latest_version"], "1.1.0")
        self.assertEqual(data["latest_build"], 2)
        self.assertEqual(data["apk_url"], env["APP_UPDATE_URL"])
        self.assertTrue(data["update_available"])
        self.assertFalse(data["mandatory"])

    def test_production_rejects_insecure_apk_url(self):
        with patch.dict(
            os.environ,
            {"APP_UPDATE_URL": "http://example.com/zomato.apk"},
            clear=False,
        ):
            response = self.client.get("/api/v1/app/version/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["apk_url"], "")
        self.assertNotIn("update_available", response.json())
