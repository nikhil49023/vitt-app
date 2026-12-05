import 'package:flutter/material.dart';
import '../services/interaction_preferences.dart';

class InteractionPreferencesTile extends StatelessWidget {
  const InteractionPreferencesTile({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: InteractionPreferences.instance,
    builder: (context, _) => Column(
      children: [
        SwitchListTile.adaptive(
          title: const Text('Reduce motion'),
          subtitle: const Text(
            'Use immediate changes. System reduced motion is always respected.',
          ),
          value: InteractionPreferences.instance.reduceMotion,
          onChanged: InteractionPreferences.instance.setReduceMotion,
        ),
        SwitchListTile.adaptive(
          title: const Text('Haptic feedback'),
          subtitle: const Text(
            'Subtle feedback for selections and confirmations.',
          ),
          value: InteractionPreferences.instance.hapticsEnabled,
          onChanged: InteractionPreferences.instance.setHapticsEnabled,
        ),
      ],
    ),
  );
}
