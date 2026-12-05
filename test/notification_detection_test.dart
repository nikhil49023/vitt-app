import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/notification_transaction_service.dart';
import 'package:vitt_app/core/services/notification_detection.dart';
import 'package:vitt_app/core/services/notification_capture_store.dart';

void main() {
  final service = NotificationTransactionService();
  final date = DateTime(2026, 9, 1, 12);
  const pkg = 'com.phonepe.app';
  test('Negative notification corpus produces zero automatic postings', () async {
    for (final body in [
      'Indeed job offer: salary ₹25,000, apply now',
      'Payment of ₹500 failed', '₹500 payment pending',
      'Payment request received for ₹500', 'You requested ₹500',
      'Win up to ₹500 cashback', '₹500 payment declined',
      'Available balance ₹500', 'Your credit card payment of ₹500 is due',
      '₹500 will be credited tomorrow', '₹500 not credited',
      'OTP 1234 to pay ₹500', 'Get an offer: ₹500 cashback credited',
    ]) {
      final result = await service.detectNotification(package: pkg, body: body, timestamp: date);
      expect(result.disposition, isNot(DetectionDisposition.accepted), reason: body);
    }
    for (final sender in ['com.indeed.android.jobsearch', 'com.phonepe.app.fake', 'com.whatsapp', 'com.android.messaging']) {
      expect((await service.detectNotification(package: sender, body: 'You paid ₹25000 to Acme', timestamp: date)).disposition, DetectionDisposition.rejected);
    }
  });
  test('Supported completed confirmation corpus has correct amounts and direction', () async {
    final cases = <String, (double, String)>{
      'Salary credited ₹25000 to your account': (25000, 'income'),
      'Your account credited INR 52,000.00 as salary': (52000, 'income'),
      'Refund credited ₹500 from Amazon': (500, 'income'),
      'You paid ₹350 to Chai Point': (350, 'expense'),
      '₹1,250 debited from a/c 1234': (1250, 'expense'),
      'Received Rs. 1,500 from Rohit': (1500, 'income'),
      'You sent ₹200 to Vijay': (200, 'expense'),
      '₹750 withdrawn at ATM': (750, 'expense'),
    };
    for (final entry in cases.entries) {
      final result = await service.detectNotification(package: pkg, body: entry.key, timestamp: date);
      expect(result.disposition, DetectionDisposition.accepted, reason: entry.key);
      expect(result.transaction!['amount'], entry.value.$1, reason: entry.key);
      expect(result.transaction!['type'], entry.value.$2, reason: entry.key);
    }
  });
  test('Uncertain transaction goes to review with provenance', () async {
    final result = await service.detectNotification(package: pkg, body: 'UPI transaction ₹500', timestamp: date);
    expect(result.disposition, DetectionDisposition.review);
    expect(result.package, pkg);
    expect(result.timestamp, date);
    expect(result.reason, isNotEmpty);
  });
  test('Replay is stable and repeated legitimate purchases have distinct identities', () {
    final first = {'package': pkg, 'timestamp': 100, 'text': 'You paid ₹50 to Cafe'};
    final second = {...first, 'timestamp': 101};
    final row = {'amount': 50, 'type': 'expense'};
    expect(NotificationCaptureStore.sourceHash(first, row), NotificationCaptureStore.sourceHash({...first}, row));
    expect(NotificationCaptureStore.sourceHash(first, row), isNot(NotificationCaptureStore.sourceHash(second, row)));
    final ref = {...first, 'text': 'You paid ₹50 to Cafe UPI Ref: 123456789012'};
    expect(NotificationCaptureStore.sourceHash(ref, row), NotificationCaptureStore.sourceHash({...ref, 'timestamp': 105}, row));
  });
}
