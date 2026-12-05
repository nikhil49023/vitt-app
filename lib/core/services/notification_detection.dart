/// Conservative evidence gate. Package names are exact Android identities;
/// notification text alone is never sufficient to trust a sender.
enum DetectionDisposition { accepted, review, rejected }

class NotificationDetection {
  const NotificationDetection(
    this.disposition,
    this.reason,
    this.package,
    this.timestamp, {
    this.transaction,
  });
  final DetectionDisposition disposition;
  final String reason;
  final String package;
  final DateTime timestamp;
  final Map<String, dynamic>? transaction;
}

class NotificationEvidence {
  static final _rejected = RegExp(
    r'\b(otp|one.time.password|verification.code|secret.code|do.not.share|failed|failure|declined|pending|processing|unsuccessful|cancelled|canceled|requested|request|collect.request|offer|promotion|promotional|sponsored|apply.now|apply.for|job|vacancy|hiring|earn.up.to|win.up.to|scratch.card|due|scheduled|will.be|not.(?:paid|debited|credited|received)|could.not)\b',
    caseSensitive: false,
  );
  static final _completed = RegExp(
    r'\b(debited|credited|withdrawn|deposited|paid|spent|purchased|received|refunded|sent|transferred)\b|\b(?:payment|transaction)\s+(?:was\s+)?(?:successful|completed)\b',
    caseSensitive: false,
  );
  static String? rejectionReason(String body) {
    if (_rejected.hasMatch(body)) {
      return 'Not a completed financial transaction';
    }
    if (RegExp(
          r'\b(?:available|avl|closing|current)\s*\.?\s*bal(?:ance)?\b',
          caseSensitive: false,
        ).hasMatch(body) &&
        !_completed.hasMatch(body)) {
      return 'Balance update without a completed transaction';
    }
    return null;
  }

  static bool hasCompletedEvidence(String body) => _completed.hasMatch(body);
}
