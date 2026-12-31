from django.contrib.auth.base_user import BaseUserManager


class UserManager(BaseUserManager):
    use_in_migrations = True

    def _clean_phone(self, phone):
        if phone is None:
            return None
        digits = "".join(ch for ch in str(phone) if ch.isdigit())
        return digits[-10:] if digits else None

    def _clean_email(self, email):
        if email is None or not str(email).strip():
            return None
        return str(email).strip().lower()

    def get_by_natural_key(self, username):
        """Case-insensitive email lookup for Django admin/authentication."""
        return self.get(email__iexact=username)

    def create_user(self, phone=None, name="", password=None, email=None, **extra):
        phone = self._clean_phone(phone)
        email = self._clean_email(email)
        if not phone and not email:
            raise ValueError("A mobile number or email address is required.")
        user = self.model(
            phone=phone,
            email=email,
            name=name or (email.split("@")[0].title() if email else f"User {phone[-4:]}"),
            **extra,
        )
        if password:
            user.set_password(password)
        else:
            user.set_unusable_password()
        user.save(using=self._db)
        return user

    def create_superuser(self, phone=None, name="Admin", password=None, email=None, **extra):
        # Django's createsuperuser passes USERNAME_FIELD (email) as a keyword;
        # Phone remains a compatibility field for legacy local records; email is the
        # Django authentication identifier in email-only mode.
        extra.setdefault("role", "admin")
        extra.setdefault("is_staff", True)
        extra.setdefault("is_superuser", True)
        extra.setdefault("is_phone_verified", bool(phone))
        if not password:
            raise ValueError("Superuser needs a password.")
        return self.create_user(
            phone=phone, name=name, password=password, email=email, **extra
        )
