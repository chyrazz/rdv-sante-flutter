import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/api_client.dart';
import 'services/auth_provider.dart';
import 'services/feedback_store.dart';
import 'services/forum_store.dart';
import 'services/patient_record_store.dart';
import 'services/rdv_api.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr');
  final prefs = await SharedPreferences.getInstance();

  final client = ApiClient(prefs);
  final api = RdvApi(client);
  final auth = AuthProvider(client, prefs);
  await auth.restore();

  runApp(MultiProvider(
    providers: [
      Provider<ApiClient>.value(value: client),
      Provider<RdvApi>.value(value: api),
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<FeedbackStore>(create: (_) => FeedbackStore(api, prefs)),
      ChangeNotifierProvider<ForumStore>(create: (_) => ForumStore(api, prefs)),
      ChangeNotifierProvider<PatientRecordStore>(create: (_) => PatientRecordStore(api, prefs)),
    ],
    child: const RdvApp(),
  ));
}
