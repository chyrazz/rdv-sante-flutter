import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/theme.dart';
import '../models/user.dart';
import '../services/auth_provider.dart';
import '../widgets/common.dart';

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({required this.title, required this.children, this.actions, this.showBack = true});
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final bool showBack;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: (showBack || actions != null)
            ? AppBar(
                title: const SizedBox.shrink(),
                automaticallyImplyLeading: showBack,
                actions: actions,
                backgroundColor: Colors.transparent,
                shape: const Border(),
              )
            : null,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                  boxShadow: const [
                    BoxShadow(color: Color(0x140F172A), blurRadius: 24, offset: Offset(0, 8)),
                  ],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _Brand(),
                  Text(
                    title,
                    style: const TextStyle(
                        color: AppColors.inkStrong, fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 18),
                  ...children,
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset('assets/med.png', width: 48, height: 48),
          ),
          const SizedBox(width: 12),
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('RDV Santé',
                style: TextStyle(
                    color: AppColors.inkStrong, fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Prenez rendez-vous avec votre médecin',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          ]),
        ]),
      );
}

// --- Connexion -----------------------------------------------------------------

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().login(_email.text, _password.text);
    } catch (e) {
      if (mounted) {
        showSnack(context, errorText(e), error: true);
        if (e is ApiException && e.status == 403) {
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => VerifyEmailScreen(email: _email.text.trim()),
          ));
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _serverDialog() async {
    final client = context.read<ApiClient>();
    final url = await promptText(context, 'Adresse du serveur',
        hint: 'https://…', initial: client.baseUrl, maxLength: 200, multiline: false);
    if (url != null && url.trim().isNotEmpty) {
      await client.setBaseUrl(url);
      if (mounted) showSnack(context, 'Serveur : ${client.baseUrl}');
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Connexion',
        showBack: false,
        actions: [
          IconButton(tooltip: 'Serveur', icon: const Icon(Icons.dns_outlined), onPressed: _serverDialog),
        ],
        children: [
          const _Brand(),
          Form(
            key: _form,
            child: Column(children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-mail', prefixIcon: Icon(Icons.mail_outline)),
                validator: (v) => _emailRe.hasMatch((v ?? '').trim()) ? null : 'E-mail invalide.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) => (v ?? '').isEmpty ? 'Mot de passe requis.' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _submit, label: 'Se connecter', icon: Icons.login),
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
            child: const Text('Mot de passe oublié ?'),
          ),
          const Divider(),
          OutlinedButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: const Text('Créer un compte'),
          ),
          if (kDebugMode) ...[
          const SizedBox(height: 18),
          const Text('Comptes de démonstration',
              style: TextStyle(color: AppColors.subtle, fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in const ['sarra@demo.tn', 'ahmed@demo.tn', 'amel@demo.tn', 'yassine@demo.tn', 'mariem@demo.tn'])
              ActionChip(
                label: Text(e),
                onPressed: () => setState(() {
                  _email.text = e;
                  _password.text = 'Password123!';
                }),
              ),
          ]),
          ],
        ],
      );
}

// --- Inscription -----------------------------------------------------------------

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  Role _role = Role.patient;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().register(
            name: _name.text, email: _email.text, password: _password.text, role: _role);
      if (!mounted) return;
      showSnack(context, 'Compte créé. Vérifiez votre e-mail pour l\'activer.');
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (_) => VerifyEmailScreen(email: _email.text.trim()),
      ));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Créer un compte',
        children: [
          Form(
            key: _form,
            child: Column(children: [
              SegmentedButton<Role>(
                segments: const [
                  ButtonSegment(value: Role.patient, label: Text('Patient'), icon: Icon(Icons.person)),
                  ButtonSegment(value: Role.doctor, label: Text('Médecin'), icon: Icon(Icons.medical_services)),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nom complet'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Nom requis.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail'),
                validator: (v) => _emailRe.hasMatch((v ?? '').trim()) ? null : 'E-mail invalide.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mot de passe',
                  helperText: '8 caractères min., une majuscule, un chiffre',
                ),
                validator: (v) => passwordError(v ?? ''),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _submit, label: 'S\'inscrire', icon: Icons.person_add),
        ],
      );
}

// --- Vérification de l'e-mail ------------------------------------------------------

class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, this.email = ''});
  final String email;
  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _token = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (_token.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().verifyEmail(_token.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Vérifier l\'e-mail',
        children: [
          const Icon(Icons.mark_email_read_outlined, size: 56),
          const SizedBox(height: 12),
          Text(
            widget.email.isEmpty
                ? 'Collez le code de vérification reçu par e-mail (le paramètre « token » du lien).'
                : 'Un e-mail a été envoyé à ${widget.email}. Collez le code de vérification (le paramètre « token » du lien) pour activer votre compte.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          TextField(controller: _token, decoration: const InputDecoration(labelText: 'Code de vérification')),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _submit, label: 'Vérifier', icon: Icons.verified),
        ],
      );
}

// --- Mot de passe oublié / réinitialisation ---------------------------------------

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (!_emailRe.hasMatch(_email.text.trim())) {
      showSnack(context, 'E-mail invalide.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().forgotPassword(_email.text);
      if (!mounted) return;
      showSnack(context, 'Si ce compte existe, un e-mail de réinitialisation a été envoyé.');
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ResetPasswordScreen()));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Mot de passe oublié',
        children: [
          const Text('Saisissez votre e-mail : nous vous enverrons un lien de réinitialisation.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'E-mail'),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _submit, label: 'Envoyer', icon: Icons.send),
          TextButton(
            onPressed: () => Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const ResetPasswordScreen())),
            child: const Text('J\'ai déjà un code'),
          ),
        ],
      );
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _token = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().resetPassword(_token.text, _password.text);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AuthScaffold(
        title: 'Nouveau mot de passe',
        children: [
          Form(
            key: _form,
            child: Column(children: [
              TextFormField(
                controller: _token,
                decoration: const InputDecoration(labelText: 'Code reçu par e-mail'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Code requis.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Nouveau mot de passe'),
                validator: (v) => passwordError(v ?? ''),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          BusyButton(busy: _busy, onPressed: _submit, label: 'Réinitialiser', icon: Icons.lock_reset),
        ],
      );
}
