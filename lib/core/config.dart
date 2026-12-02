/// URL de base de l'API RDV Santé (le backend Next.js d'origine).
///
/// Surchargeable au lancement :
///   flutter run --dart-define=API_BASE_URL=https://mon-serveur.example
/// ou depuis l'écran de connexion (icône « Serveur »).
///
/// 10.0.2.2 = « localhost de la machine » vu depuis l'émulateur Android.
class AppConfig {
  static const String defaultApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000',
  );
}
