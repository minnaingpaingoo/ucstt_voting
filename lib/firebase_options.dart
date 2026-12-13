import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Usage:
/// ```dart
/// import 'firebase_options.dart';
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  // ── Web (Admin Panel) ─────────────────────────────────────────────────────
  // Source: Firebase Console → Project Settings → Web app
  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAQVhbLenKG9rWati85MVfSiXbKT6yu0qQ',
    authDomain: 'ucstt-voting.firebaseapp.com',
    projectId: 'ucstt-voting',
    storageBucket: 'ucstt-voting.firebasestorage.app',
    messagingSenderId: '818735150264',
    appId: '1:818735150264:web:7cf1aa68cb60159faf304d',
    measurementId: 'G-TWLKRDL5VH',
  );

  // ── Android ───────────────────────────────────────────────────────────────
  // Source: android/app/google-services.json
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBfHFZ_bcl-Z-RMfoysauL_JvcMQL2XI9c',
    authDomain: 'ucstt-voting.firebaseapp.com',
    projectId: 'ucstt-voting',
    storageBucket: 'ucstt-voting.firebasestorage.app',
    messagingSenderId: '818735150264',
    appId: '1:818735150264:android:ddc011cef74474bfaf304d',
  );

  // ── iOS ───────────────────────────────────────────────────────────────────
  // Source: ios/Runner/GoogleService-Info.plist
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDiwsxujJ61-xcZtTkOILd25idhgwGTYBk',
    authDomain: 'ucstt-voting.firebaseapp.com',
    projectId: 'ucstt-voting',
    storageBucket: 'ucstt-voting.firebasestorage.app',
    messagingSenderId: '818735150264',
    appId: '1:818735150264:ios:fec668f829ec59fbaf304d',
    iosBundleId: 'com.example.ucsttVoting',
    // Shared OAuth 2.0 client (from ANDROID_CLIENT_ID in GoogleService-Info.plist).
    // Used for Google Sign-In token exchange on iOS.
    iosClientId:
        '818735150264-imadg3hjlda5ei7ccakjhqquup1nao5e.apps.googleusercontent.com',
  );
}
