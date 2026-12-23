import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:im_client_kit/im_client_kit.dart';
import 'package:im_core/im_core.dart';

/// Persists device identity and sensitive auth credentials in iOS Keychain / Android Keystore.
/// Falls back cleanly to in-memory storage during headless widget tests.
final class FlutterSecureCredentialStore implements ImSecureCredentialStore {
  FlutterSecureCredentialStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            aOptions: AndroidOptions(
              encryptedSharedPreferences: true,
              resetOnError: true,
            ),
          );

  static const String _deviceIdKey = 'im.device_id.v1';
  static const String _credentialsKey = 'im.auth_credentials.v1';

  final FlutterSecureStorage _storage;
  final InMemorySecureCredentialStore _fallback =
      InMemorySecureCredentialStore();
  DeviceId? _cachedDeviceId;
  ImStoredCredentials? _cachedCredentials;

  @override
  Future<DeviceId> loadOrCreateDeviceId() async {
    final cached = _cachedDeviceId;
    if (cached != null) return cached;
    try {
      final existing = await _storage.read(key: _deviceIdKey);
      if (existing != null && existing.trim().isNotEmpty) {
        final id = DeviceId(existing);
        _cachedDeviceId = id;
        return id;
      }
      final generated = DeviceId(UuidBytesCodec.generateV4());
      await _writeResilient(_deviceIdKey, generated.rawValue);
      _cachedDeviceId = generated;
      return generated;
    } on MissingPluginException {
      return _fallback.loadOrCreateDeviceId();
    } on PlatformException {
      final generated = DeviceId(UuidBytesCodec.generateV4());
      _cachedDeviceId = generated;
      await _resetCorruptedStorageAndWrite(_deviceIdKey, generated.rawValue);
      return generated;
    }
  }

  @override
  Future<ImStoredCredentials?> loadCredentials() async {
    final cached = _cachedCredentials;
    if (cached != null) return cached;
    try {
      final raw = await _storage.read(key: _credentialsKey);
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final json = jsonDecode(raw);
      if (json is! Map<String, Object?>) {
        return null;
      }
      final parsed = ImStoredCredentials.fromJson(json);
      _cachedCredentials = parsed;
      _cachedDeviceId ??= parsed.deviceId;
      return parsed;
    } on MissingPluginException {
      return _fallback.loadCredentials();
    } on PlatformException {
      // Android Keystore / EncryptedSharedPreferences decryption error after
      // backup restore or OEM keystore reset: wipe unreadable entry cleanly so
      // the caller can redirect to SignIn instead of crashing.
      await _safeDeleteAll();
      return null;
    } on FormatException {
      await _safeDeleteKey(_credentialsKey);
      return null;
    }
  }

  @override
  Future<void> saveCredentials(ImStoredCredentials credentials) async {
    _cachedCredentials = credentials;
    _cachedDeviceId = credentials.deviceId;
    final encoded = jsonEncode(credentials.toJson());
    try {
      await _writeResilient(_credentialsKey, encoded);
    } on MissingPluginException {
      await _fallback.saveCredentials(credentials);
    } on PlatformException {
      await _resetCorruptedStorageAndWrite(_credentialsKey, encoded);
    }
  }

  @override
  Future<void> deleteCredentials() async {
    _cachedCredentials = null;
    _cachedDeviceId = null;
    try {
      await _storage.delete(key: _credentialsKey);
      // Rotate deviceId on explicit sign-out so subsequent sign-ins never hit
      // server-side idempotencyConflict (HTTP 409) if remote revoke failed offline.
      await _storage.delete(key: _deviceIdKey);
    } on MissingPluginException {
      await _fallback.deleteCredentials();
    } on PlatformException {
      await _safeDeleteAll();
    }
  }

  Future<void> _writeResilient(String key, String value) async {
    await _storage.write(key: key, value: value);
  }

  Future<void> _resetCorruptedStorageAndWrite(String key, String value) async {
    await _safeDeleteAll();
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Keep in-memory cache alive for the current session even if Keystore is
      // temporarily unavailable on an OEM device.
    }
  }

  Future<void> _safeDeleteKey(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }

  Future<void> _safeDeleteAll() async {
    try {
      await _storage.deleteAll();
    } catch (_) {}
  }
}
