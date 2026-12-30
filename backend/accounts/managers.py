from django.contrib.auth.base_user import BaseUserManager


class UserManager(BaseUserManager):
    use_in_migrations = True

    def _clean_phone(self, phone):
        return "".join(ch for ch in str(phone) if ch.isdigit())[-10:]

    def create_user(self, phone, name="", password=None, **extra):
        if not phone:
            raise ValueError("A mobile number is required.")
        phone = self._clean_phone(phone)
        user = self.model(phone=phone, name=name or f"User {phone[-4:]}", **extra)
        if password:
            user.set_password(password)
        else:
            user.set_unusable_password()
        user.save(using=self._db)
        return user

    def create_superuser(self, phone, name="Admin", password=None, **extra):
        extra.setdefault("role", "admin")
        extra.setdefault("is_staff", True)
        extra.setdefault("is_superuser", True)
        extra.setdefault("is_phone_verified", True)
        if not password:
            raise ValueError("Superuser needs a password.")
        return self.create_user(phone, name, password, **extra)
