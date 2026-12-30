/// Friendly wrapper around every failure the UI might meet.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.code, this.errors});

  final String message;
  final int? statusCode;
  final String? code;
  final Map<String, dynamic>? errors;

  bool get isUnauthorized => statusCode == 401;
  bool get isCartConflict => statusCode == 409 || code == 'cart_conflict';

  /// First field-level validation error, if any.
  String? get firstFieldError {
    if (errors == null || errors!.isEmpty) return null;
    final value = errors!.values.first;
    if (value is List && value.isNotEmpty) return value.first.toString();
    return value.toString();
  }

  @override
  String toString() => message;
}
