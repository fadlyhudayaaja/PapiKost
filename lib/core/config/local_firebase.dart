import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

const appCheckEnabled = bool.fromEnvironment('FIREBASE_APP_CHECK');
bool _localEmulators = false;
bool get localEmulators => _localEmulators;
const localProject = 'demo-papikost';

FirebaseAuth get appAuth => localEmulators
    ? FirebaseAuth.instanceFor(app: Firebase.app(localProject))
    : FirebaseAuth.instance;
FirebaseFirestore get appFirestore => localEmulators
    ? FirebaseFirestore.instanceFor(app: Firebase.app(localProject))
    : FirebaseFirestore.instance;

Future<void> initializeFirebase({bool useEmulators = false}) async {
  _localEmulators = kDebugMode && useEmulators;
  if (localEmulators) {
    await Firebase.initializeApp(demoProjectId: localProject);
    await appAuth.useAuthEmulator(
      '127.0.0.1',
      const int.fromEnvironment('AUTH_EMULATOR_PORT', defaultValue: 9099),
      automaticHostMapping: false,
    );
    appFirestore.useFirestoreEmulator(
      '127.0.0.1',
      const int.fromEnvironment('FIRESTORE_EMULATOR_PORT', defaultValue: 8086),
      automaticHostMapping: false,
    );
  } else {
    if (kIsWeb) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          projectId: 'papikost-913c2',
          authDomain: 'papikost-913c2.firebaseapp.com',
          appId: String.fromEnvironment(
            'FIREBASE_WEB_APP_ID',
            defaultValue: '1:121412823866:web:15a0511a91dbd48d6c3e03',
          ),
          apiKey: String.fromEnvironment(
            'FIREBASE_WEB_API_KEY',
            defaultValue: 'AIzaSyCmXq4K6_7wZeiXQ-DCogXTEMGFD5_RRVs',
          ),
          messagingSenderId: String.fromEnvironment(
            'FIREBASE_SENDER_ID',
            defaultValue: '121412823866',
          ),
        ),
      );
    } else {
      await Firebase.initializeApp();
    }
    if (appCheckEnabled) {
      await FirebaseAppCheck.instance.activate(
        providerWeb: kIsWeb
            ? ReCaptchaV3Provider(
                const String.fromEnvironment("RECAPTCHA_SITE_KEY"),
              )
            : null,
      );
    }
  }
}
