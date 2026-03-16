import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    return web; // เราจะใช้ค่าเดียวกันไปก่อนเพื่อความง่าย
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: "AIzaSyAa9MAUJUdeF4fyNZnKnfDR_e9T4R9fOVg",
    authDomain: "geonote-a0888.firebaseapp.com",
    projectId: "geonote-a0888",
    storageBucket: "geonote-a0888.firebasestorage.app",
    messagingSenderId: "547027374172",
    appId: "1:547027374172:web:c87c10b4b68150812cd699",
    measurementId: "G-4BBN9PPMJ7"
  );
}