import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_config.dart';
import '../models/health_profile.dart';

class PrefsRepository {
  PrefsRepository._();
  static final PrefsRepository instance = PrefsRepository._();

  static const _keyAiConfig = 'ai_config_v1';
  static const _keyHealthProfile = 'health_profile_v1';
  static const _keySampleSeeded = 'sample_seeded_v1';

  Future<AiConfig> loadAiConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return AiConfig.fromJsonString(prefs.getString(_keyAiConfig));
  }

  Future<void> saveAiConfig(AiConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiConfig, config.toJsonString());
  }

  Future<HealthProfile> loadHealthProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return HealthProfile.fromJsonString(prefs.getString(_keyHealthProfile));
  }

  Future<void> saveHealthProfile(HealthProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyHealthProfile, profile.toJsonString());
  }

  Future<bool> hasSeededSample() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keySampleSeeded) ?? false;
  }

  Future<void> markSampleSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySampleSeeded, true);
  }
}
