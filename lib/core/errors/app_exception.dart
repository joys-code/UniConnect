/// Errors with a user-friendly [message] that the UI can show directly
/// (e.g. in a SnackBar).
class AppException implements Exception {
  const AppException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NotFoundException extends AppException {
  const NotFoundException(super.message);
}

class DuplicateException extends AppException {
  const DuplicateException(super.message);
}

class ValidationException extends AppException {
  const ValidationException(super.message);
}

class ScheduleConflictException extends AppException {
  const ScheduleConflictException(super.message);
}

/// The server could not be reached (no internet, wrong address, server off).
class NetworkException extends AppException {
  const NetworkException([
    super.message =
        'You appear to be offline or the server is unreachable. '
        'Check your internet connection and try again.',
  ]);
}

/// Returns `true` when [error] indicates an offline / unreachable connection.
bool isOfflineErrorMessage(String? message) {
  if (message == null || message.trim().isEmpty) return false;
  final m = message.toLowerCase();
  return m.contains('offline') ||
      m.contains('cannot reach') ||
      m.contains('unreachable') ||
      m.contains('internet') ||
      m.contains('connection') ||
      m.contains('taking too long') ||
      m.contains('timed out') ||
      m.contains('timeout') ||
      m.contains('socket') ||
      m.contains('network');
}

/// The server rejected the request (wrong role, expired login, …).
class ApiException extends AppException {
  const ApiException(this.statusCode, super.message);

  final int statusCode;
}
