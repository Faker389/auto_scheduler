import 'package:calendar/auth/user_Logged_data.dart';
import 'package:calendar/database/db_actions.dart';
import 'package:calendar/database/widget_bridge.dart';
import 'package:calendar/firebase_options.dart';
import 'package:desktop_webview_auth/desktop_webview_auth.dart';
import 'package:desktop_webview_auth/google.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  // Singleton pattern
  static final AuthService _instance = AuthService._internal();

  factory AuthService() {
    return _instance;
  }

  AuthService._internal();

  static const String googleServerClientId =
      '262268557195-npud6uupe1n7lqmp8q5g6a2f6f3f28fc.apps.googleusercontent.com';

  // Get current user
  User? get currentUser => FirebaseAuth.instance.currentUser;

  Stream<User?> get authStateChanges => FirebaseAuth.instance.authStateChanges();

  // Check if user is logged in
  bool get isLoggedIn => FirebaseAuth.instance.currentUser != null;

  Future<UserCredential?> signInWithGoogle() async {
    try {
      late final UserCredential userCredential;

      if (kIsWeb) {
        final provider = GoogleAuthProvider();
        userCredential = await FirebaseAuth.instance.signInWithPopup(provider);
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        final result = await DesktopWebviewAuth.signIn(
          GoogleSignInArgs(
            clientId: googleServerClientId,
            redirectUri:
                'https://${DefaultFirebaseOptions.windows.authDomain}/__/auth/handler',
            scope: 'openid email profile',
          ),
        );

        if (result == null ||
            (result.idToken == null && result.accessToken == null)) {
          return null;
        }

        final credential = GoogleAuthProvider.credential(
          accessToken: result.accessToken,
          idToken: result.idToken,
        );
        userCredential = await FirebaseAuth.instance.signInWithCredential(
          credential,
        );
      } else {
        final googleUser = await GoogleSignIn(
          serverClientId: googleServerClientId,
        ).signIn();

        if (googleUser == null) {
          return null;
        }

        final googleAuth = await googleUser.authentication;
        if (googleAuth.idToken == null && googleAuth.accessToken == null) {
          throw Exception('Google did not return authentication tokens.');
        }

        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        userCredential = await FirebaseAuth.instance.signInWithCredential(
          credential,
        );
      }

      await cacheUserData(userCredential.user);
      return userCredential;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'web-context-cancelled') {
        return null;
      }
      rethrow;
    }
  }

  Future<UserCredential?> signInWithFacebook() async {
    try {
      late final UserCredential userCredential;

      if (kIsWeb) {
        final provider = FacebookAuthProvider();
        userCredential = await FirebaseAuth.instance.signInWithPopup(provider);
      } else if (defaultTargetPlatform == TargetPlatform.windows) {
        userCredential = await FirebaseAuth.instance.signInWithProvider(
          FacebookAuthProvider(),
        );
      } else {
        final result = await FacebookAuth.instance.login();

        if (result.status == LoginStatus.cancelled) {
          return null;
        }

        if (result.status != LoginStatus.success || result.accessToken == null) {
          throw Exception(result.message ?? 'Facebook sign-in failed.');
        }

        final credential = FacebookAuthProvider.credential(
          result.accessToken!.tokenString,
        );
        userCredential = await FirebaseAuth.instance.signInWithCredential(
          credential,
        );
      }

      await cacheUserData(userCredential.user);
      return userCredential;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-closed-by-user' ||
          e.code == 'cancelled-popup-request' ||
          e.code == 'web-context-cancelled') {
        return null;
      }
      rethrow;
    }
  }

  /// Ensures the authenticated user has a Firestore profile and refresh Hive.
  Future<void> cacheUserData(User? user) async {
    if (user == null) return;

    final dbActions = DbActions();
    final usersCollection = dbActions.firestore.collection('users');
    final userReference = usersCollection.doc(user.uid);
    final existingUser = await userReference.get();

    if (!existingUser.exists) {
      final fallbackName = user.displayName?.trim().isNotEmpty == true
          ? user.displayName!.trim()
          : (user.email?.split('@').first.trim().isNotEmpty == true
              ? user.email!.split('@').first
              : 'User');

      await userReference.set({
        'email': user.email ?? '',
        'friends': [],
        'incomingInvites': [],
        'pendingFriends': [],
        'plan': 'default',
        'schedulers': [],
        'phoneNumber': user.phoneNumber ?? '',
        'name': fallbackName,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    final userDocument = await userReference.get();
    await HiveService().storeUserData(userDocument, user.uid);
  }

  // Logout method
  Future<void> logout() async {
    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // Google Sign-In is not available on every platform.
    }

    try {
      await FacebookAuth.instance.logOut();
    } catch (_) {
      // Facebook Sign-In is not available on every platform.
    }

    await FirebaseAuth.instance.signOut();
    await WidgetBridge.clear();
    await HiveService().clearUserData();
  }
}
