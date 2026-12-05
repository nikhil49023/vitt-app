import '../theme/sovereign_theme.dart';
import 'package:flutter/material.dart';
import 'sovereign_app_logo.dart';

/// First-frame identity, with no artificial minimum startup delay.
class VittSplashScreen extends StatefulWidget {
  final VoidCallback onInitializationComplete;
  final Duration minDisplayDuration;
  const VittSplashScreen({
    super.key,
    required this.onInitializationComplete,
    this.minDisplayDuration = Duration.zero,
  });
  @override
  State<VittSplashScreen> createState() => _VittSplashScreenState();
}

class _VittSplashScreenState extends State<VittSplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onInitializationComplete();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VittBrandReveal(size: 88),
          SizedBox(height: 20),
          Text(
            'vitt.',
            style: SovereignTheme.displaySerif(fontSize: 44, context: context),
          ),
          SizedBox(height: 8),
          Text('Your money, clearly.'),
        ],
      ),
    ),
  );
}
