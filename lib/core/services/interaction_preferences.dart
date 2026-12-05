import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Local accessibility choices augment, and never override, system preferences.
class InteractionPreferences extends ChangeNotifier {
  InteractionPreferences._();
  static final instance = InteractionPreferences._();
  bool reduceMotion = false;
  bool hapticsEnabled = true;
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    reduceMotion = prefs.getBool('reduce_motion') ?? false;
    hapticsEnabled = prefs.getBool('haptics_enabled') ?? true;
    notifyListeners();
  }

  Future<void> setReduceMotion(bool value) async {
    reduceMotion = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(
      'reduce_motion',
      value,
    );
  }

  Future<void> setHapticsEnabled(bool value) async {
    hapticsEnabled = value;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(
      'haptics_enabled',
      value,
    );
  }
}

abstract final class AppMotion {
  static const press = Duration(milliseconds: 120);
  static const stateChange = Duration(milliseconds: 220);
  static const reveal = Duration(milliseconds: 300);
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context) ||
      InteractionPreferences.instance.reduceMotion;
  static Duration duration(BuildContext context, Duration normal) =>
      reduced(context) ? Duration.zero : normal;
}
