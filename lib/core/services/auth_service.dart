import 'package:firebase_auth/firebase_auth.dart';

import '../config/local_firebase.dart';

class AuthService {
  AuthService([this._override]);
  final FirebaseAuth? _override;
  FirebaseAuth get _auth => _override ?? appAuth;

  User? get currentUser => _auth.currentUser;
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) => _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) => _auth.createUserWithEmailAndPassword(email: email, password: password);

  Future<void> signOut() => _auth.signOut();
}
