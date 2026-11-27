import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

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

abstract class AuthRepository {
  bool get isConfigured;
  String? get configurationError;
  AuthUser? get currentUser;
  Future<void> init();
  Future<AuthUser?> signInWithGoogle();
  Future<AuthUser?> switchAccount();
  Future<void> signOut();
}

class FirebaseAuthRepository implements AuthRepository {
  static const String _serverClientId =
      '541760155515-1nff4srr1ec914i61u09e7ic6dm294qm.apps.googleusercontent.com';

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
    if (user == null) return null;
    return AuthUser(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
    );
  }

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
      debugPrint('Firebase not configured yet: $e');
    }
  }

  Future<void> _ensureGoogleSignInInitialized() async {
    if (_googleInitialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: _serverClientId);
    _googleInitialized = true;
  }

  @override
  Future<AuthUser?> signInWithGoogle() async {
    if (!_configured) {
      await init();
      if (!_configured) return null;
    }
    try {
      await _ensureGoogleSignInInitialized();
      final account = await GoogleSignIn.instance.authenticate();
      final auth = account.authentication;
      final cred = GoogleAuthProvider.credential(idToken: auth.idToken);
      final userCred = await FirebaseAuth.instance.signInWithCredential(cred);
      final user = userCred.user;
      if (user == null) return null;
      return AuthUser(
        uid: user.uid,
        displayName: user.displayName ?? account.displayName,
        email: user.email ?? account.email,
        photoUrl: user.photoURL ?? account.photoUrl,
      );
    } catch (e) {
      debugPrint('Google sign-in failed: $e');
      return null;
    }
  }

  @override
  Future<AuthUser?> switchAccount() async {
    await signOut();
    return signInWithGoogle();
  }

  @override
  Future<void> signOut() async {
    try {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
      if (_configured) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (e) {
      debugPrint('Sign-out error: $e');
    }
  }
}
