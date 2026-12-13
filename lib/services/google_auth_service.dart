import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Handles Google Sign-In for mobile (iOS + Android).
/// On web, use [GoogleAuthProvider] with signInWithPopup instead.
class GoogleAuthService {
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    // The serverClientId is required on Android to get an ID token for Firebase Auth.
    // Use the ANDROID_CLIENT_ID from GoogleService-Info.plist / google-services.json.
    serverClientId:
        '818735150264-imadg3hjlda5ei7ccakjhqquup1nao5e.apps.googleusercontent.com',
  );

  /// Signs the user in with Google and returns the [UserCredential].
  /// Returns null if the user cancelled sign-in.
  static Future<UserCredential?> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        // Web: use popup flow
        final provider = GoogleAuthProvider();
        return await FirebaseAuth.instance.signInWithPopup(provider);
      }

      // Mobile: trigger the Google Sign-In flow
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null; // user cancelled

      // Obtain auth details from the request
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      // Create a Firebase credential
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Sign in to Firebase with the credential
      return await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      rethrow;
    }
  }

  /// Signs the user out of both Google and Firebase.
  static Future<void> signOut() async {
    await Future.wait([
      _googleSignIn.signOut(),
      FirebaseAuth.instance.signOut(),
    ]);
  }

  /// Returns the currently signed-in Google user, if any.
  static GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  /// Returns true if a user is currently signed in.
  static bool get isSignedIn => FirebaseAuth.instance.currentUser != null;
}
