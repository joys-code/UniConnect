/// Form validators that return an error message or null.
class Validators {
  Validators._();

  static String? required(String? v, [String field = 'This field']) =>
      (v == null || v.trim().isEmpty) ? '$field is required' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email is required';
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim());
    return ok ? null : 'Enter a valid email';
  }

  static String? password(String? v, {bool optional = false}) {
    if (v == null || v.isEmpty) return optional ? null : 'Password is required';
    return v.length < 6 ? 'At least 6 characters' : null;
  }

  static String? otp(String? v) {
    final code = (v ?? '').trim();
    if (code.isEmpty) return 'OTP code is required';
    if (!RegExp(r'^\d{6,8}$').hasMatch(code)) {
      return 'Enter the 6 to 8 digit OTP code';
    }
    return null;
  }
}
