import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:my_chat_app/models/profile.dart';
import 'package:my_chat_app/utils/constants.dart';

part 'profiles_state.dart';

class ProfilesCubit extends Cubit<ProfilesState> {
  ProfilesCubit() : super(ProfilesInitial());

  final Map<String, Profile?> _profiles = {};

  Future<void> getProfile(String userId) async {
    if (_profiles[userId] != null) {
      return;
    }

    final data =
        await supabase.from('profiles').select().match({'id': userId}).single();

    if (data == null) {
      return;
    }
    _profiles[userId] = Profile.fromMap(data);

    emit(ProfilesLoaded(profiles: _profiles));
  }

  Future<void> loadAllProfiles() async {
    final data = await supabase.from('profiles').select();
    final rows = List<Map<String, dynamic>>.from(data);
    for (final row in rows) {
      final profile = Profile.fromMap(row);
      _profiles[profile.id] = profile;
    }
    emit(ProfilesLoaded(profiles: _profiles));
  }
}
