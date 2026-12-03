import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

// ─────────────────────────── Error Types ────────────────────────────────────

/// Strongly-typed result returned by [AuthRepository.signInWithGoogle].
sealed class AuthResult {
  const AuthResult();
}

class AuthSuccess extends AuthResult {
  final AuthUser user;
  const AuthSuccess(this.user);
}

class AuthCancelled extends AuthResult {
  const AuthCancelled();
}

class AuthNetworkError extends AuthResult {
  final String message;
  const AuthNetworkError(this.message);
}

class AuthFailure extends AuthResult {
  final String message;
  const AuthFailure(this.message);
}

// ─────────────────────────── Value Object ───────────────────────────────────

class AuthUser {
  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;

  const AuthUser({
    required this.uid,
    this.displayName,
    this.email,
    this.photoUrl,
  });
}

// ─────────────────────────── Abstract Interface ──────────────────────────────

abstract class AuthRepository {
  bool get isConfigured;
  String? get configurationError;
  AuthUser? get currentUser;

  /// Stream that emits whenever the signed-in user changes (or null on sign-out).
  Stream<AuthUser?> get authStateChanges;

  Future<void> init();

  /// Returns an [AuthResult] — always non-null so callers can discriminate
  /// between cancellation, network failure, and actual errors.
  Future<AuthResult> signInWithGoogle();

  /// Signs out of the current account then opens the account picker again.
  Future<AuthResult> switchAccount();

  Future<void> signOut();
}

// ─────────────────────────── Firebase Implementation ─────────────────────────

class FirebaseAuthRepository implements AuthRepository {
  static const String _serverClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '541760155515-1nff4srr1ec914i61u09e7ic6dm294qm.apps.googleusercontent.com',
  );

  bool _configured = false;
  String? _configError;
  bool _googleInitialized = false;

  @override
  bool get isConfigured => _configured;

  @override
  String? get configurationError => _configError;

  @override
  AuthUser? get currentUser {
    if (!_configured) return null;
    final user = FirebaseAuth.instance.currentUser;
    return user == null ? null : _toAuthUser(user);
  }

  @override
  Stream<AuthUser?> get authStateChanges {
    if (!_configured) return const Stream.empty();
    return FirebaseAuth.instance.authStateChanges().map(
      (user) => user == null ? null : _toAuthUser(user),
    );
  }

  AuthUser _toAuthUser(User user) => AuthUser(
        uid: user.uid,
        displayName: user.displayName,
        email: user.email,
        photoUrl: user.photoURL,
      );

  @override
  Future<void> init() async {
    if (_configured) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _configured = true;
      _configError = null;
    } catch (e) {
      _configured = false;
      _configError = 'ملف google-services.json أو إعدادات Firebase غير مضافة بعد.';
      debugPrint('Firebase init error: $e');
    }
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleInitialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _googleInitialized = true;
  }

  @override
  Future<AuthResult> signInWithGoogle() async {
    if (!_configured) {
      await init();
      if (!_configured) {
        return AuthFailure(_configError ?? 'Firebase غير مهيّأ');
      }
    }
    try {
      await _ensureGoogleSignInInitialized();

      // authenticate() throws GoogleSignInException on cancellation
      final account = await GoogleSignIn.instance.authenticate();
      // In google_sign_in ^7, .authentication is a synchronous getter
      // that returns GoogleSignInAuthentication(idToken) — no accessToken.
      final googleAuth = account.authentication;
      final cred = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(cred);
      final user = userCred.user;
      if (user == null) return const AuthFailure('لم يتم إرجاع مستخدم من Firebase.');

      final authUser = AuthUser(
        uid: user.uid,
        displayName: user.displayName ?? account.displayName,
        email: user.email ?? account.email,
        photoUrl: user.photoURL ?? account.photoUrl,
      );
      return AuthSuccess(authUser);
    } on GoogleSignInException catch (e) {
      // google_sign_in ^7 throws GoogleSignInException with a typed code
      debugPrint('GoogleSignInException: ${e.code} — ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const AuthCancelled();
      }
      if (e.code == GoogleSignInExceptionCode.interrupted) {
        return const AuthNetworkError('تعذّر إتمام تسجيل الدخول. تحقق من الاتصال وأعد المحاولة.');
      }
      return AuthFailure(e.description ?? e.toString());
    } on FirebaseAuthException catch (e) {
      debugPrint('FirebaseAuthException: ${e.code} — ${e.message}');
      if (e.code == 'network-request-failed') {
        return const AuthNetworkError('تحقق من الاتصال بالإنترنت وحاول مجددًا.');
      }
      return AuthFailure(e.message ?? e.code);
    } catch (e) {
      debugPrint('Google sign-in unknown error: $e');
      final msg = e.toString();
      if (msg.contains('canceled') || msg.contains('cancelled')) {
        return const AuthCancelled();
      }
      return AuthFailure(msg);
    }
  }

  @override
  Future<AuthResult> switchAccount() async {
    await signOut();
    return signInWithGoogle();
  }

  @override
  Future<void> signOut() async {
    try {
      if (_googleInitialized) await GoogleSignIn.instance.signOut();
      if (_configured) await FirebaseAuth.instance.signOut();
    } catch (e) {
      debugPrint('Sign-out error: $e');
    }
  }
}

// ─────────────────────────── No-op (Web / Test) ──────────────────────────────

/// Safe stub used in tests or when Firebase is unavailable.
class NoOpAuthRepository implements AuthRepository {
  @override
  bool get isConfigured => false;
  @override
  String? get configurationError => 'Auth not available on this platform.';
  @override
  AuthUser? get currentUser => null;
  @override
  Stream<AuthUser?> get authStateChanges => const Stream.empty();
  @override
  Future<void> init() async {}
  @override
  Future<AuthResult> signInWithGoogle() async => const AuthCancelled();
  @override
  Future<AuthResult> switchAccount() async => const AuthCancelled();
  @override
  Future<void> signOut() async {}
}
