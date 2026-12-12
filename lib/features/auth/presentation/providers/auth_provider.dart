import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../data/models/user_model.dart';
import '../../../../data/repositories/auth_repository.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthProvider extends ChangeNotifier {
  AuthProvider({AuthRepository? repository})
    : _repository = repository ?? AuthRepository.instance;
  final AuthRepository _repository;
  AuthStatus _status = AuthStatus.initial;
  UserModel? _currentUser;
  String? _errorMessage;
  bool _isUpdatingProfile = false;
  int _sessionVersion = 0;

  StreamSubscription<UserModel>? _profile;

  int _endSession() {
    _sessionVersion++;
    unawaited(_profile?.cancel());
    _profile = null;
    _currentUser = null;
    _isUpdatingProfile = false;
    return _sessionVersion;
  }

  void _bind(UserModel user, int version) {
    _currentUser = user;
    _profile = _repository
        .watchProfile(user.id)
        .listen(
          (profile) {
            if (version != _sessionVersion || profile.id != user.id) return;
            _currentUser = profile;
            notifyListeners();
          },
          onError: (Object error) {
            if (version != _sessionVersion) return;
            final message = AuthRepository.errorMessage(error);
            _endSession();
            _errorMessage = message;
            _setStatus(AuthStatus.error);
          },
        );
    _setStatus(AuthStatus.authenticated);
  }

  @override
  void dispose() {
    _endSession();
    super.dispose();
  }

  AuthStatus get status => _status;
  UserModel? get currentUser => _currentUser;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isLoading => _status == AuthStatus.loading;
  bool get isUpdatingProfile => _isUpdatingProfile;
  String get userRole => _currentUser?.role ?? '';
  bool get isRenter => userRole == AppConstants.roleRenter;
  bool get isOwner => userRole == AppConstants.roleOwner;
  bool get isAdmin => userRole == AppConstants.roleAdmin;

  Future<void> checkAuthStatus() async {
    if (isLoading) return;
    final version = _endSession();
    _errorMessage = null;
    _setStatus(AuthStatus.loading);
    try {
      final user = await _repository.getCurrentUser();
      if (version != _sessionVersion) return;
      if (user == null) {
        _setStatus(AuthStatus.unauthenticated);
      } else {
        _bind(user, version);
      }
    } catch (error) {
      if (version != _sessionVersion) return;
      _errorMessage = AuthRepository.errorMessage(error);
      _setStatus(AuthStatus.error);
    }
  }

  Future<bool> login({required String email, required String password}) async {
    if (isLoading) return false;
    final version = _endSession();
    _errorMessage = null;
    _setStatus(AuthStatus.loading);
    try {
      final user = await _repository.login(email: email, password: password);
      if (version != _sessionVersion) return false;
      _bind(user, version);
      return true;
    } catch (error) {
      if (version != _sessionVersion) return false;
      _errorMessage = AuthRepository.errorMessage(error);
      _setStatus(AuthStatus.error);
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String phone,
    required String role,
  }) async {
    if (isLoading) return false;
    final version = _endSession();
    _errorMessage = null;
    _setStatus(AuthStatus.loading);
    try {
      await _repository.register(
        name: name,
        email: email,
        password: password,
        phone: phone,
        role: role,
      );
      if (version != _sessionVersion) return false;
      _setStatus(AuthStatus.unauthenticated);
      return true;
    } catch (error) {
      if (version != _sessionVersion) return false;
      _errorMessage = AuthRepository.errorMessage(error);
      _setStatus(AuthStatus.error);
      return false;
    }
  }

  Future<void> logout() async {
    final version = _endSession();
    _errorMessage = null;
    _setStatus(AuthStatus.loading);
    try {
      await _repository.logout();
    } finally {
      if (version == _sessionVersion) _setStatus(AuthStatus.unauthenticated);
    }
  }

  Future<void> submitIdentity(
    String uid,
    Map<String, String?> documents,
  ) async {
    if (_currentUser?.id != uid || !isAuthenticated) {
      throw const AuthFailure('Silakan masuk kembali.');
    }
    await _repository.submitIdentity(uid, documents);
  }

  Future<void> refreshProfile() async {
    final version = _sessionVersion;
    final user = await _repository.getCurrentUser();
    if (version != _sessionVersion) return;
    if (user == null) throw const AuthFailure('Silakan login kembali.');
    _currentUser = user;
    notifyListeners();
  }

  Future<bool> updateProfile({
    required String name,
    required String phone,
    String? bio,
    String? avatarUrl,
  }) async {
    if (_isUpdatingProfile || !isAuthenticated) return false;
    _isUpdatingProfile = true;
    final version = _sessionVersion;
    _errorMessage = null;
    notifyListeners();
    try {
      final user = await _repository.updateProfile(
        name: name,
        phone: phone,
        bio: bio,
        avatarUrl: avatarUrl,
      );
      if (version != _sessionVersion) return false;
      _currentUser = user;
      return true;
    } catch (error) {
      if (version != _sessionVersion) return false;
      _errorMessage = AuthRepository.errorMessage(error);
      return false;
    } finally {
      if (version == _sessionVersion) {
        _isUpdatingProfile = false;
        notifyListeners();
      }
    }
  }

  void clearError() {
    _errorMessage = null;
    if (_status == AuthStatus.error) _status = AuthStatus.unauthenticated;
    notifyListeners();
  }

  void _setStatus(AuthStatus status) {
    _status = status;
    notifyListeners();
  }
}
