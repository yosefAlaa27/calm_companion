import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/mizan_logo.dart';

/// Standalone login screen shown when the app launches and no user is signed in.
/// Navigates back (via [onSignedIn]) when authentication succeeds.
/// [onContinueAsGuest] lets the user skip login entirely.
class LoginScreen extends StatefulWidget {
  final AuthRepository authRepository;
  final ValueChanged<AuthUser> onSignedIn;
  final VoidCallback onContinueAsGuest;

  const LoginScreen({
    super.key,
    required this.authRepository,
    required this.onSignedIn,
    required this.onContinueAsGuest,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  _LoginState _state = _LoginState.idle;
  String? _errorMessage;

  Future<void> _handleSignIn() async {
    if (_state == _LoginState.loading) return;
    setState(() {
      _state = _LoginState.loading;
      _errorMessage = null;
    });

    final result = await widget.authRepository.signInWithGoogle();

    if (!mounted) return;

    switch (result) {
      case AuthSuccess(:final user):
        setState(() => _state = _LoginState.idle);
        widget.onSignedIn(user);

      case AuthCancelled():
        // User dismissed the account picker — go back to idle silently
        setState(() => _state = _LoginState.idle);

      case AuthNetworkError(:final message):
        setState(() {
          _state = _LoginState.error;
          _errorMessage = message;
        });

      case AuthFailure(:final message):
        setState(() {
          _state = _LoginState.error;
          _errorMessage = message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final loading = _state == _LoginState.loading;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 32,
              vertical: 24,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // ── App Icon / Logo ──────────────────────────────────────
                const MizanLogo(size: 88),
                const SizedBox(height: 24),

                // ── Title ────────────────────────────────────────────────
                Text(
                  l10n.translate('app_title'),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.translate('login_subtitle'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 48),

                // ── Google Sign-In Button (branded) ──────────────────────
                GoogleSignInButton(
                  loading: loading,
                  label: l10n.translate('continue_with_google'),
                  onPressed: loading ? null : _handleSignIn,
                ),
                const SizedBox(height: 16),

                // ── Error banner ─────────────────────────────────────────
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: cs.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline_rounded,
                            color: cs.onErrorContainer, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(
                              color: cs.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Continue as Guest ────────────────────────────────────
                TextButton(
                  onPressed: loading ? null : widget.onContinueAsGuest,
                  child: Text(
                    l10n.translate('continue_as_guest'),
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),

                // ── Privacy note ─────────────────────────────────────────
                const SizedBox(height: 32),
                Text(
                  l10n.translate('login_privacy_note'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.outlineVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _LoginState { idle, loading, error }
