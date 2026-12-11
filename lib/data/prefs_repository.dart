import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/ai_config.dart';
import '../models/health_profile.dart';

class PrefsRepository {
  PrefsRepository._();
  static final PrefsRepository instance = PrefsRepository._();

  static const _keyAiConfigV1 = 'ai_config_v1';
  static const _keyAiConfigStoreV2 = 'ai_config_store_v2';
  static const _keyHealthProfile = 'health_profile_v1';
  static const _keySampleSeeded = 'sample_seeded_v1';
  static const _keyCommunityServerUrl = 'community_server_url_v1';
  static const _keyAnonDeviceId = 'anon_device_id_v1';

  Future<AiConfigStore> loadAiConfigStore() async {
    final prefs = await SharedPreferences.getInstance();
    final rawV2 = prefs.getString(_keyAiConfigStoreV2);
    if (rawV2 != null && rawV2.trim().isNotEmpty) {
      return AiConfigStore.fromJsonString(rawV2);
    }

    // Seamless migration from single-config v1 storage so existing API key is preserved.
    final rawV1 = prefs.getString(_keyAiConfigV1);
    if (rawV1 != null && rawV1.trim().isNotEmpty) {
      final legacy = AiConfig.fromJsonString(rawV1);
      final migrated = AiConfigStore(
        profiles: [legacy],
        activeId: legacy.id,
      );
      await prefs.setString(_keyAiConfigStoreV2, migrated.toJsonString());
      return migrated;
    }

    return AiConfigStore.initial();
  }

  Future<void> saveAiConfigStore(AiConfigStore store) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAiConfigStoreV2, store.toJsonString());
    // Keep v1 mirror in sync with active config for backward compatibility.
    await prefs.setString(_keyAiConfigV1, store.activeConfig.toJsonString());
  }

  Future<AiConfig> loadAiConfig() async {
    final store = await loadAiConfigStore();
    return store.activeConfig;
  }

  Future<AiConfigStore> setActiveAiConfig(String id) async {
    final store = await loadAiConfigStore();
    final next = store.setActive(id);
    await saveAiConfigStore(next);
    return next;
  }

  Future<AiConfigStore> upsertAiConfig(
    AiConfig config, {
    bool makeActive = false,
  }) async {
    final store = await loadAiConfigStore();
    final next = store.upsert(config, makeActive: makeActive);
    await saveAiConfigStore(next);
    return next;
  }

  Future<AiConfigStore> deleteAiConfig(String id) async {
    final store = await loadAiConfigStore();
    final next = store.remove(id);
    await saveAiConfigStore(next);
    return next;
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

  static const defaultCommunityServerUrl = 'https://long.961230.xyz:2096';

  Future<String> loadCommunityServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_keyCommunityServerUrl)) {
      return defaultCommunityServerUrl;
    }
    return (prefs.getString(_keyCommunityServerUrl) ?? '').trim();
  }

  Future<void> saveCommunityServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCommunityServerUrl, url.trim());
  }

  Future<String> getOrCreateAnonymousDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_keyAnonDeviceId);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing;
    }
    final rng = Random.secure();
    final bytes = List<int>.generate(12, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final created = 'dev_${DateTime.now().millisecondsSinceEpoch}_$hex';
    await prefs.setString(_keyAnonDeviceId, created);
    return created;
  }
}
