import 'package:flutter/material.dart';
import '../../core/legal/legal_content.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Privacy & terms'),
        bottom: const TabBar(
          isScrollable: true,
          tabs: [
            Tab(text: 'Privacy'),
            Tab(text: 'Terms'),
            Tab(text: 'Licences'),
          ],
        ),
      ),
      body: TabBarView(
        children: [
          _page(context, LegalContent.privacy),
          _page(context, LegalContent.terms),
          _page(context, LegalContent.thirdParty, licences: true),
        ],
      ),
    ),
  );

  Widget _page(BuildContext context, String text, {bool licences = false}) =>
      SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Version ${LegalContent.version}'),
            const SizedBox(height: 16),
            SelectableText(
              text,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
            if (licences)
              TextButton(
                onPressed: () =>
                    showLicensePage(context: context, applicationName: 'VITT'),
                child: const Text('Open source licences'),
              ),
          ],
        ),
      );
}
