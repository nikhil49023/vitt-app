import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    final directory = Directory('build/advisor_benchmarks')
      ..createSync(recursive: true);
    final file = File(
      '${directory.path}/model-setup-${DateTime.now().toUtc().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString('${jsonEncode(data)}\n');
    stdout.writeln('Model setup report: ${file.path}');
  },
);
