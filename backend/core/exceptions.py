from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import status
from rest_framework.response import Response
from rest_framework.views import exception_handler


def api_exception_handler(exc, context):
    """Normalise every error into {detail, errors, code} for the Flutter client."""
    if isinstance(exc, DjangoValidationError):
        exc = DjangoValidationError(detail=getattr(exc, "message_dict", exc.messages))

    response = exception_handler(exc, context)
    if response is None:
        return None

    data = response.data
    if isinstance(data, dict) and "detail" in data and len(data) == 1:
        payload = {"detail": data["detail"], "errors": {}, "code": response.status_code}
    elif isinstance(data, dict):
        payload = {"detail": "Validation failed.", "errors": data, "code": response.status_code}
    else:
        payload = {"detail": data, "errors": {}, "code": response.status_code}

    response.data = payload
    return response


def bad_request(detail):
    from rest_framework.exceptions import ValidationError

    raise ValidationError({"detail": detail}, code=status.HTTP_400_BAD_REQUEST)
