import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'screens/auth_screens.dart';
import 'screens/home_shell.dart';
import 'services/auth_provider.dart';
import 'services/feedback_store.dart';

class RdvApp extends StatelessWidget {
  const RdvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RDV Santé',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0E7C86)),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AuthGate(),
    );
  }
}

/// Connexion ou espace patient / médecin selon la session.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Lie le stockage hors-ligne des feedbacks à l'utilisateur connecté.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.read<FeedbackStore>().bind(auth.user);
    });
    if (!auth.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final user = auth.user;
    return user == null ? const LoginScreen() : HomeShell(key: ValueKey(user.id), user: user);
  }
}
