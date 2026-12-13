/// Pure-Dart validation utilities for user registration credentials.
/// Kept independent of Flutter UI so it can be shared with repositories and unit tests.
enum RegistrationMethod {
  email,
  username,
}

class RegistrationValidator {
  static const int usernameMinLength = 4;
  static const int usernameMaxLength = 15;

  /// Only ASCII letters, digits, and underscores are allowed so usernames
  /// remain safe across PostgreSQL queries, PostgREST filters, and URLs.
  static final RegExp _usernameAllowedRegex = RegExp(r'^[a-zA-Z0-9_]+$');
  static final RegExp _whitespaceRegex = RegExp(r'\s');
  static final RegExp _emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');

  /// Validates an email address for registration.
  static String? validateEmail(String rawValue) {
    final email = rawValue.trim();
    if (email.isEmpty) {
      return 'Por favor ingresa tu correo electrónico.';
    }
    if (!_emailRegex.hasMatch(email)) {
      return 'Por favor ingresa un correo electrónico válido.';
    }
    return null;
  }

  /// Validates a username enforcing 4-15 chars, no spaces, and DB-safe characters only.
  static String? validateUsername(String rawValue) {
    if (rawValue.isEmpty) {
      return 'Por favor ingresa un nombre de usuario.';
    }
    if (_whitespaceRegex.hasMatch(rawValue)) {
      return 'El nombre de usuario no puede contener espacios.';
    }
    if (rawValue.length > usernameMaxLength) {
      return 'El nombre de usuario no puede superar los $usernameMaxLength caracteres.';
    }
    if (!_usernameAllowedRegex.hasMatch(rawValue)) {
      return 'Solo se permiten letras, números y guion bajo (_), sin símbolos.';
    }
    if (rawValue.length < usernameMinLength) {
      return 'El nombre de usuario debe tener al menos $usernameMinLength caracteres.';
    }
    return null;
  }

  /// Validates password length requirements.
  static String? validatePassword(String password) {
    if (password.isEmpty) {
      return 'Por favor ingresa una contraseña.';
    }
    if (password.length < 8) {
      return 'La contraseña debe tener al menos 8 caracteres.';
    }
    return null;
  }

  /// Validates password confirmation matches the password.
  static String? validateConfirmPassword(String password, String confirmPassword) {
    if (confirmPassword.isEmpty) {
      return 'Por favor confirma tu contraseña.';
    }
    if (password != confirmPassword) {
      return 'Las contraseñas no coinciden.';
    }
    return null;
  }
}
