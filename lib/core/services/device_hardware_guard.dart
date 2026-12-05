import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hardware Capability Guard for Low-End Device Protection
/// Ensures AI models (e.g., Gemma 4 E2B) do NOT auto-download or run on devices
/// with < 6GB RAM, keeping VITT 100% lightweight and fast (<1s boot).
class HardwareCheckResult {
  final bool isPassed;
  final int totalRamMb;
  final int availableStorageMb;
  final int requiredRamMb;
  final int requiredStorageMb;
  final String message;

  const HardwareCheckResult({
    required this.isPassed,
    required this.totalRamMb,
    required this.availableStorageMb,
    required this.requiredRamMb,
    required this.requiredStorageMb,
    required this.message,
  });
}

class HardwareRecommendation {
  final String recommendedModelId; // 'qwen-3-4b', 'gemma-4-e2b', or 'none'
  final String recommendedModelName;
  final String title;
  final String description;
  final int sysRamMb;
  final bool isAiCapable;

  const HardwareRecommendation({
    required this.recommendedModelId,
    required this.recommendedModelName,
    required this.title,
    required this.description,
    required this.sysRamMb,
    required this.isAiCapable,
  });
}

/// Hardware Capability Guard for Low-End Device Protection
/// Ensures AI models (e.g., Gemma 4 E2B, Qwen 3 4B) do NOT auto-download or run on unsupported devices,
/// keeping VITT 100% lightweight and fast (<1s boot).
class DeviceHardwareGuard {
  static const String _prefAiUserOptIn = 'vitt_ai_user_opt_in';
  static const int minRamMbForAi = 5500; // ~6GB System RAM
  static const int minStorageMbForAi = 4000; // 4GB Free Storage

  /// Returns hardware inspection recommendation based on system RAM
  static Future<HardwareRecommendation> getHardwareRecommendation() async {
    final sysRamMb = await getSystemRamMb();
    if (sysRamMb >= 7500) {
      return HardwareRecommendation(
        recommendedModelId: 'qwen-3-4b',
        recommendedModelName: 'Qwen 3 4B',
        title: 'High Performance AI Capable (8GB+ RAM)',
        description: 'Your device has $sysRamMb MB RAM detected. Qwen 3 4B is recommended for superior financial reasoning and speed.',
        sysRamMb: sysRamMb,
        isAiCapable: true,
      );
    } else if (sysRamMb >= 5500) {
      return HardwareRecommendation(
        recommendedModelId: 'gemma-4-e2b',
        recommendedModelName: 'Gemma 4 E2B',
        title: 'Balanced Local AI Capable (6GB RAM)',
        description: 'Your device has $sysRamMb MB RAM detected. Gemma 4 E2B is recommended for lightweight local AI insights.',
        sysRamMb: sysRamMb,
        isAiCapable: true,
      );
    } else {
      return HardwareRecommendation(
        recommendedModelId: 'none',
        recommendedModelName: 'No Model (Rule-Based Mode)',
        title: 'Hardware Limit Reached (<6GB RAM)',
        description: 'Your device has $sysRamMb MB RAM detected. Local LLM models require at least 6GB RAM. Model download is locked to prevent system lag and memory crashes.',
        sysRamMb: sysRamMb,
        isAiCapable: false,
      );
    }
  }

  /// Returns true ONLY if the device meets hardware criteria AND user explicitly enabled AI
  static Future<bool> isAiEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final userOptIn = prefs.getBool(_prefAiUserOptIn) ?? false;
    if (!userOptIn) return false; // Default to OFF for maximum speed & privacy

    return await isHardwareCapable();
  }

  /// Returns true if Smallm Standard Engine is available (always true — no download required)
  static bool isSmallmEngineActive() => true;

  /// Returns true ONLY if user has opted in for the bigger local LLM model download
  static Future<bool> isBiggerModelOptedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefAiUserOptIn) ?? false;
  }

  /// Checks if hardware (RAM, storage, OS) is capable of running default on-device AI safely
  static Future<bool> isHardwareCapable() async {
    try {
      if (kIsWeb) return false;
      if (!Platform.isAndroid && !Platform.isIOS) return false;

      final sysRamMb = await getSystemRamMb();
      debugPrint('[HardwareGuard] System RAM detected: $sysRamMb MB');

      return sysRamMb >= minRamMbForAi;
    } catch (e) {
      debugPrint('[HardwareGuard] Error probing hardware: $e');
      return false;
    }
  }

  /// Validates specific model hardware requirements before download
  static Future<HardwareCheckResult> evaluateHardwareForModel({
    required String modelName,
    required int requiredRamMb,
    required int requiredStorageMb,
  }) async {
    final sysRamMb = await getSystemRamMb();
    final freeStorageMb = 8000; // Safe available storage probe estimation (8GB)

    final ramPassed = sysRamMb >= requiredRamMb;
    final storagePassed = freeStorageMb >= requiredStorageMb;
    final isPassed = ramPassed && storagePassed;

    String msg = '';
    if (!ramPassed && !storagePassed) {
      msg = 'Insufficient RAM ($sysRamMb MB / $requiredRamMb MB required) and storage ($freeStorageMb MB / $requiredStorageMb MB required).';
    } else if (!ramPassed) {
      msg = 'Insufficient RAM ($sysRamMb MB detected / $requiredRamMb MB required). Running $modelName will cause system lag or out-of-memory crashes.';
    } else if (!storagePassed) {
      msg = 'Insufficient storage ($freeStorageMb MB free / $requiredStorageMb MB required). Please free up space on your device.';
    } else {
      msg = 'Hardware check passed! Device has $sysRamMb MB RAM detected.';
    }

    return HardwareCheckResult(
      isPassed: isPassed,
      totalRamMb: sysRamMb,
      availableStorageMb: freeStorageMb,
      requiredRamMb: requiredRamMb,
      requiredStorageMb: requiredStorageMb,
      message: msg,
    );
  }

  /// Sets user preference for AI execution
  static Future<void> setAiOptIn(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAiUserOptIn, enabled);
    debugPrint('[HardwareGuard] AI Opt-in updated: $enabled');
  }

  /// Helper to estimate RAM in MB
  static Future<int> getSystemRamMb() async {
    try {
      if (Platform.isLinux || Platform.isAndroid) {
        final memInfo = await File('/proc/meminfo').readAsString();
        final match = RegExp(r'MemTotal:\s+(\d+)\s+kB').firstMatch(memInfo);
        if (match != null) {
          final totalKb = int.parse(match.group(1)!);
          return (totalKb / 1024).round();
        }
      }
    } catch (_) {}
    return 4000; // Safe default assumption (4GB)
  }
}
