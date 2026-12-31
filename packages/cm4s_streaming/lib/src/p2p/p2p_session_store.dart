import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cm4s_core/cm4s_core.dart';

/// Trwały magazyn deskryptora aktywnej sesji P2P oraz niepoufnej migawki stanu.
/// SEC-1 / SEC-2: Nigdy nie zapisuje jawnych kluczy strumienia ani tokenów OAuth
/// w `SharedPreferences` — klucze są rekurencyjnie oczyszczane przed zapisem.
class P2PSessionStore {
  static const String kSessionDescriptorKey = 'cm4s_active_p2p_session_v1';
  static const String kSessionStateSnapshotKey = 'cm4s_active_p2p_state_v1';
  static const String kDismissedSessionIdKey = 'cm4s_dismissed_p2p_session_v1';

  Future<P2PSessionDescriptor?> loadSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kSessionDescriptorKey);
      return P2PSessionDescriptor.tryFromJson(raw);
    } catch (e) {
      debugPrint('[P2PSessionStore] loadSession error: $e');
      return null;
    }
  }

  Future<void> saveSession(P2PSessionDescriptor descriptor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kSessionDescriptorKey, descriptor.toJson());
      if (descriptor.isSessionActive && !descriptor.terminatedByController) {
        final dismissed = prefs.getString(kDismissedSessionIdKey);
        if (dismissed == descriptor.sessionId) {
          await prefs.remove(kDismissedSessionIdKey);
        }
      }
    } catch (e) {
      debugPrint('[P2PSessionStore] saveSession error: $e');
    }
  }

  Future<void> clearSession({String? markDismissedSessionId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kSessionDescriptorKey);
      await prefs.remove(kSessionStateSnapshotKey);
      if (markDismissedSessionId != null &&
          markDismissedSessionId.trim().isNotEmpty) {
        await prefs.setString(
          kDismissedSessionIdKey,
          markDismissedSessionId.trim(),
        );
      }
    } catch (e) {
      debugPrint('[P2PSessionStore] clearSession error: $e');
    }
  }

  Future<String?> loadDismissedSessionId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(kDismissedSessionIdKey);
    } catch (e) {
      debugPrint('[P2PSessionStore] loadDismissedSessionId error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> loadStateSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kSessionStateSnapshotKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (e) {
      debugPrint('[P2PSessionStore] loadStateSnapshot error: $e');
    }
    return null;
  }

  Future<void> saveStateSnapshot(Map<String, dynamic> snapshot) async {
    try {
      final sanitized = sanitizeMapForPersistence(snapshot);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kSessionStateSnapshotKey, jsonEncode(sanitized));
    } catch (e) {
      debugPrint('[P2PSessionStore] saveStateSnapshot error: $e');
    }
  }

  Future<void> clearStateSnapshot() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(kSessionStateSnapshotKey);
    } catch (e) {
      debugPrint('[P2PSessionStore] clearStateSnapshot error: $e');
    }
  }

  /// Usuwa wszelkie wrażliwe pola (klucze RTMP, tokeny, sekrety) przed zapisem na dysk.
  static Map<String, dynamic> sanitizeMapForPersistence(
    Map<String, dynamic> input,
  ) {
    final result = <String, dynamic>{};
    for (final entry in input.entries) {
      final lower = entry.key.toLowerCase();
      if (lower == 'streamkey' ||
          lower.contains('stream_key') ||
          lower.contains('accesstoken') ||
          lower.contains('refreshtoken') ||
          lower.contains('clientsecret') ||
          lower.contains('password') ||
          lower == 'authorization') {
        continue;
      }
      final value = entry.value;
      if (value is Map) {
        result[entry.key] = sanitizeMapForPersistence(
          Map<String, dynamic>.from(value),
        );
      } else if (value is List) {
        result[entry.key] = value.map((item) {
          if (item is Map) {
            return sanitizeMapForPersistence(Map<String, dynamic>.from(item));
          }
          return item;
        }).toList();
      } else {
        result[entry.key] = value;
      }
    }
    return result;
  }
}
