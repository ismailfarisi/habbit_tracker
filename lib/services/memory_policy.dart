import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../agent/coach_memory.dart';

/// Private, scoped to the current OpenRouter key, model and approved profile.
/// App exports never transfer these choices to a different device.
class MemoryPolicy {
  static const _key = 'coach.consent.v1';
  static const _secure = FlutterSecureStorage();
  final bool capture;
  final CoachMemory? profile;
  final String model;
  final String _account;
  const MemoryPolicy.off()
    : capture = false,
      profile = null,
      model = '',
      _account = '';
  const MemoryPolicy._(this.capture, this.profile, this.model, this._account);
  bool applies(String apiKey, String currentModel) =>
      apiKey.isNotEmpty && apiKey == _account && model == currentModel;
  static Future<String> _binding(
    String key,
    String model,
    CoachMemory? profile,
  ) async => base64Encode(
    (await Sha256().hash(
      utf8.encode(jsonEncode([key, model, profile?.encode()])),
    )).bytes,
  );

  static Future<void> clear() => _secure.delete(key: _key);

  static Future<MemoryPolicy> save(
    String apiKey,
    String model, {
    required bool capture,
    CoachMemory? profile,
  }) async {
    if (!capture && profile == null) {
      await clear();
      return const MemoryPolicy.off();
    }
    if (apiKey.isEmpty) throw StateError('Configure OpenRouter first');
    final binding = await _binding(apiKey, model, profile);
    await _secure.write(
      key: _key,
      value: jsonEncode({
        'capture': capture,
        'profile': profile != null,
        'binding': binding,
      }),
    );
    return MemoryPolicy._(capture, profile, model, apiKey);
  }

  static Future<MemoryPolicy> load(
    String apiKey,
    String model,
    Future<CoachMemory> Function() read,
  ) async {
    try {
      final raw = await _secure.read(key: _key);
      if (raw == null || apiKey.isEmpty) return const MemoryPolicy.off();
      final choices = jsonDecode(raw) as Map;
      final profile = choices['profile'] == true ? await read() : null;
      if (await _binding(apiKey, model, profile) == choices['binding']) {
        return MemoryPolicy._(
          choices['capture'] == true,
          profile,
          model,
          apiKey,
        );
      }
    } catch (_) {
      /* Unreadable consent is never a grant. */
    }
    return const MemoryPolicy.off();
  }
}
