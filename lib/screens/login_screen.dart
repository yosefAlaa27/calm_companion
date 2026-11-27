import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/auth_service.dart';
import '../theme/tokens.dart';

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
    final isAr = l10n.locale.languageCode == 'ar';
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
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Icon(
                    Icons.balance_rounded,
                    size: 48,
                    color: cs.onPrimaryContainer,
                  ),
                ),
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
                _GoogleSignInButton(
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

// ─────────────────────── Branded Google Button ───────────────────────────────

class _GoogleSignInButton extends StatelessWidget {
  final bool loading;
  final String label;
  final VoidCallback? onPressed;

  const _GoogleSignInButton({
    required this.loading,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Google brand colours per their sign-in button guidelines
    final buttonBg = isDark ? const Color(0xFF4285F4) : Colors.white;
    final buttonFg = isDark ? Colors.white : const Color(0xFF1F1F1F);
    final buttonBorder = isDark ? Colors.transparent : const Color(0xFFDADADA);

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: buttonBg,
          foregroundColor: buttonFg,
          side: BorderSide(color: buttonBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          elevation: isDark ? 0 : 1,
        ).copyWith(
          overlayColor: WidgetStateProperty.all(
            cs.primary.withValues(alpha: 0.08),
          ),
        ),
        child: loading
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDark ? Colors.white : const Color(0xFF4285F4),
                  ),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _GoogleLogo(size: 22),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: buttonFg,
                        letterSpacing: 0.1,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Draws the Google "G" logo using plain Canvas — no image asset required.
class _GoogleLogo extends StatelessWidget {
  final double size;
  const _GoogleLogo({this.size = 24});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GoogleLogoPainter(),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);

    // Background circle (white)
    canvas.drawCircle(
        center, r, Paint()..color = Colors.white);

    // Draw the coloured "G" arcs
    const blue = Color(0xFF4285F4);
    const red = Color(0xFFEA4335);
    const yellow = Color(0xFFFBBC05);
    const green = Color(0xFF34A853);

    final rect = Rect.fromCircle(center: center, radius: r * 0.76);
    final strokeW = r * 0.38;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.butt;

    // Blue — right arm (top-right to bottom-right)
    paint.color = blue;
    canvas.drawArc(rect, -0.52, 1.57, false, paint); // ~-30° for 90°

    // Red — top arc
    paint.color = red;
    canvas.drawArc(rect, -2.62, 1.57, false, paint); // ~-150° for 90°

    // Yellow — bottom-left
    paint.color = yellow;
    canvas.drawArc(rect, 2.09, 1.05, false, paint);

    // Green — bottom-right
    paint.color = green;
    canvas.drawArc(rect, 3.14, 1.05, false, paint);

    // White cutout for the horizontal bar of "G"
    final barPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final barRect = Rect.fromLTWH(
      center.dx - strokeW * 0.1,
      center.dy - strokeW * 0.5,
      r * 0.76,
      strokeW,
    );
    canvas.drawRect(barRect, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
