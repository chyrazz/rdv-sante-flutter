import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Sur le web, le navigateur gère les cookies : on demande l'envoi des credentials.
http.Client createHttpClient() => BrowserClient()..withCredentials = true;
