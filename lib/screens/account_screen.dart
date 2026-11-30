import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show OAuthProvider, AuthException;

import '../app_scope.dart';
import '../sync/sync_controller.dart';
import '../theme.dart';
import '../widgets/dialogs.dart';
import '../widgets/raised_card.dart';

/// Sign in to sync, or see sync status and sign out.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = AppScope.syncOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListenableBuilder(
              listenable: sync,
              builder: (context, _) {
                if (!sync.available) {
                  return const _Message(
                    'Sign-in is turned off in this build, so lists stay on this device.',
                  );
                }
                return sync.user == null
                    ? const _SignIn()
                    : _SignedIn(sync: sync);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
  );
}

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'Something went wrong. Check your connection and try again.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    await _run(() async {
      await AppScope.syncOf(context).sendEmailCode(email);
      _codeSent = true;
    });
  }

  Future<void> _verify() => _run(
    () => AppScope.syncOf(context).verifyEmailCode(_email.text, _code.text),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final sync = AppScope.syncOf(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        Text(
          'Keep your lists\neverywhere.',
          style: t.displaySmall?.copyWith(fontSize: 34),
        ),
        const SizedBox(height: 12),
        Text(
          'Sign in to back up your lists and sync them across your phone, '
          'computer and the web. Lists you already made here come with you.',
          style: t.bodyMedium,
        ),
        const SizedBox(height: 28),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() => sync.signInWith(OAuthProvider.google)),
          icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
          label: const Text('Continue with Google'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() => sync.signInWith(OAuthProvider.apple)),
          icon: const Icon(Icons.apple),
          label: const Text('Continue with Apple'),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(child: Divider(color: OrdoColors.outline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('or use email', style: t.bodyMedium),
            ),
            const Expanded(child: Divider(color: OrdoColors.outline)),
          ],
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _email,
          enabled: !_codeSent,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(hintText: 'you@example.com'),
          onSubmitted: (_) => _sendCode(),
        ),
        if (_codeSent) ...[
          const SizedBox(height: 16),
          Text(
            'We sent a 6-digit code to ${_email.text.trim()}.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 8,
            decoration: const InputDecoration(
              hintText: 'Code',
              counterText: '',
            ),
            onSubmitted: (_) => _verify(),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: t.bodyMedium?.copyWith(color: OrdoColors.danger),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : (_codeSent ? _verify : _sendCode),
          child: Text(_codeSent ? 'Sign in' : 'Email me a code'),
        ),
        if (_codeSent)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _codeSent = false),
            child: const Text('Use a different email'),
          ),
      ],
    );
  }
}

class _SignedIn extends StatelessWidget {
  const _SignedIn({required this.sync});
  final SyncController sync;

  String _statusText() {
    switch (sync.status) {
      case SyncStatus.syncing:
        return 'Syncing…';
      case SyncStatus.offline:
        return "Can't reach the server. Changes are saved here and will sync later.";
      case SyncStatus.idle:
      case SyncStatus.signedOut:
        final at = sync.lastSynced;
        if (at == null) return 'Waiting to sync';
        final t = TimeOfDay.fromDateTime(at);
        return 'Synced at ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _signOut(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Sign out?',
      message: 'Your lists stay safe in your account. They will be removed from this device until you sign in again.',
      action: 'Sign out',
    );
    if (ok) await sync.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final user = sync.user!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: [
        RaisedCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SIGNED IN',
                style: t.labelLarge?.copyWith(
                  color: OrdoColors.accent,
                  letterSpacing: 2,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              Text(user.email ?? 'Your account', style: t.titleLarge),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    sync.status == SyncStatus.offline
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done_outlined,
                    size: 18,
                    color: OrdoColors.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_statusText(), style: t.bodyMedium)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: sync.status == SyncStatus.syncing ? null : sync.syncNow,
          icon: const Icon(Icons.sync),
          label: const Text('Sync now'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => _signOut(context),
          style: TextButton.styleFrom(foregroundColor: OrdoColors.danger),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
