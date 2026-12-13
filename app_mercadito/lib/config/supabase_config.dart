/// Configuración pública de conexión a Supabase y Google OAuth.
///
/// Contiene únicamente claves públicas de cliente (`SUPABASE_URL` y
/// `SUPABASE_PUBLISHABLE_KEY`). Las claves secretas (`sb_secret_*`) nunca deben
/// incluirse en el código fuente del cliente.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://wtloprillcxigkoyniuw.supabase.co',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_0e8QtnkFN8GCZ76WNlgNBA_D3QkpHFz',
  );

  /// Client ID de tipo "Aplicación Web" en Google Cloud Console (`elmercaditoapp`).
  /// Requerido como `serverClientId` para obtener `idToken` en Android/iOS.
  static const String googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
    defaultValue:
        '429394988304-k4l66mcps1b8jdjm3qoth8qr0bnv0a57.apps.googleusercontent.com',
  );

  /// Client ID de iOS (`outhios`) en Google Cloud Console (`elmercaditoapp`).
  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue:
        '429394988304-8sdl3rmjmvr0moofkk5esdvfti687hh9.apps.googleusercontent.com',
  );

  /// Referencia del Client ID Android (`oauthandroid`) registrado en Google Cloud
  /// para el paquete `com.elmercaditoapp`. Nunca usar como `serverClientId`.
  static const String googleAndroidClientId =
      '429394988304-qc4ilcalpbrh5445miqjbd1buhnhna6j.apps.googleusercontent.com';

  /// Deep link de retorno para flujos OAuth de Supabase en móvil.
  static const String oauthRedirectUrl = 'com.elmercaditoapp://login-callback/';

  static bool get isConfigured =>
      supabaseUrl.trim().isNotEmpty && supabasePublishableKey.trim().isNotEmpty;

  static bool get hasGoogleWebClientId => googleWebClientId.trim().isNotEmpty;
}
