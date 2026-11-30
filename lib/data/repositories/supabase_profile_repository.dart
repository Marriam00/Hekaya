import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import 'profile_repository.dart';

class SupabaseProfileRepository extends ProfileRepository {
  SupabaseProfileRepository(this._client) : super() {
    _subscription = _client.auth.onAuthStateChange.listen((event) {
      final user = event.session?.user;
      if (user == null) {
        clear();
      } else {
        unawaited(load(user.id));
      }
    });
    final user = _client.auth.currentUser;
    if (user != null) unawaited(load(user.id));
  }

  final SupabaseClient _client;
  StreamSubscription<AuthState>? _subscription;
  final Map<String, Profile> _profiles = {};
  String _currentProfileId = '';
  int _loadVersion = 0;

  @override
  String get currentProfileId => _currentProfileId;

  @override
  List<Profile> get profiles => List.unmodifiable(_profiles.values);

  @override
  Profile get currentProfile {
    final profile = _profiles[_currentProfileId];
    if (profile != null) return profile;
    return Profile(
      id: _currentProfileId,
      displayName: 'Reader',
      bio: '',
      avatarUrl: '',
      createdAt: DateTime.now(),
    );
  }

  @override
  Profile? findProfile(String id) => _profiles[id];

  Future<void> load(String userId) async {
    final version = ++_loadVersion;
    _currentProfileId = userId;
    try {
      final row = await _client
          .from('profiles')
          .select(
            'id, display_name, bio, avatar_url, created_at, '
            'default_book_visibility, allow_borrowing',
          )
          .eq('id', userId)
          .single();
      if (version != _loadVersion) return;
      final profile = _fromRow(row);
      _profiles[userId] = profile;
      notifyListeners();
    } catch (_) {
      if (version == _loadVersion) notifyListeners();
    }
  }

  void clear() {
    _loadVersion++;
    _currentProfileId = '';
    _profiles.clear();
    notifyListeners();
  }

  @override
  Future<void> saveProfile(Profile profile) async {
    final name = profile.displayName.trim();
    if (name.isEmpty) throw StateError('Please enter a display name.');
    if (name.length > 60) {
      throw StateError('Display name must be 60 characters or fewer.');
    }
    await _client
        .from('profiles')
        .update({'display_name': name, 'bio': profile.bio.trim()})
        .eq('id', _currentProfileId);
    _profiles[_currentProfileId] = profile.copyWith(
      displayName: name,
      bio: profile.bio.trim(),
    );
    notifyListeners();
  }

  @override
  Future<void> updatePreferences({
    BookVisibility? defaultBookVisibility,
    bool? allowBorrowing,
  }) async {
    final updates = <String, Object>{};
    if (defaultBookVisibility != null) {
      updates['default_book_visibility'] =
          defaultBookVisibility == BookVisibility.public ? 'public' : 'private';
    }
    if (allowBorrowing != null) updates['allow_borrowing'] = allowBorrowing;
    if (updates.isEmpty) return;
    await _client.from('profiles').update(updates).eq('id', _currentProfileId);
    final current = currentProfile;
    _profiles[_currentProfileId] = current.copyWith(
      defaultBookVisibility: defaultBookVisibility,
      allowBorrowing: allowBorrowing,
    );
    notifyListeners();
  }

  Profile _fromRow(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final visibility = row['default_book_visibility'] == 'private'
        ? BookVisibility.private
        : BookVisibility.public;
    return Profile(
      id: id,
      displayName: (row['display_name'] as String? ?? '').trim(),
      bio: row['bio'] as String? ?? '',
      avatarUrl: row['avatar_url'] as String? ?? '',
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
      email: _client.auth.currentUser?.email ?? '',
      defaultBookVisibility: visibility,
      allowBorrowing: row['allow_borrowing'] as bool? ?? true,
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
