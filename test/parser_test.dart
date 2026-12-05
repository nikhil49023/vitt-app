// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/native_pdf_parser.dart';
import 'package:vitt_app/core/services/transaction_categorizer.dart';
import 'package:vitt_app/core/services/notification_transaction_service.dart';

void main() {
  group('NativePdfParser Unit Tests', () {
    test('Parse traditional bank statement with multi-line description', () {
      final statementText = """
Statement Period: 01-Jan-2026 to 31-Jan-2026
Opening Balance: 10000.00
02-Jan-2026 UPI/602931298492/Swiggy/Paid
          to Swiggy Bangalore
          150.00 12000.00
03-Jan-2026 INTEREST RECEIVED
          50.00 CR 12050.00
""";
      final txs = NativePdfParser.parseTextForTransactions(statementText);
      expect(txs.length, 2);
      
      // Verify first transaction (debit/expense)
      expect(txs[0]['date'], '2026-01-02');
      expect(txs[0]['amount'], 150.0);
      expect(txs[0]['type'], 'expense');
      expect(txs[0]['description'], contains('Swiggy'));
      expect(txs[0]['category'], 'Food & Dining');
      
      // Verify second transaction (credit/income)
      expect(txs[1]['date'], '2026-01-03');
      expect(txs[1]['amount'], 50.0);
      expect(txs[1]['type'], 'income');
      expect(txs[1]['description'].toLowerCase(), contains('interest received'));
    });

    test('Parse credit card statement', () {
      final ccText = """
CREDIT CARD STATEMENT
Statement Date: 05-Jan-2026
03-Jan-26 AMAZON SELLER SERVICES IN 1299.00
04-Jan-26 CRED PAYMENT RECEIVED -5000.00
""";
      final txs = NativePdfParser.parseTextForTransactions(ccText);
      expect(txs.length, 2);

      // Purchase
      expect(txs[0]['date'], '2026-01-03');
      expect(txs[0]['amount'], 1299.0);
      expect(txs[0]['type'], 'expense');
      expect(txs[0]['description'].toLowerCase(), contains('amazon'));
      expect(txs[0]['category'], 'Shopping');

      // Payment to card
      expect(txs[1]['date'], '2026-01-04');
      expect(txs[1]['amount'], 5000.0);
      expect(txs[1]['type'], 'income');
    });

    test('Parse UPI screenshot receipt', () {
      final receiptText = """
Transaction Successful
Paid to
Vijay Super Market
₹150
UPI Ref No: 1234567890
""";
      final txs = NativePdfParser.parseTextForTransactions(receiptText);
      expect(txs.length, 1);
      expect(txs[0]['amount'], 150.0);
      expect(txs[0]['description'], contains('Vijay Super Market'));
      expect(txs[0]['type'], 'expense');
      expect(txs[0]['category'], 'Groceries');
    });

    test('Parse utility bill', () {
      final billText = """
BESCOM Electricity Bill
Consumer No: 123456
Bill Date: 10 Jan 2026
Due Date: 25 Jan 2026
Total Amount Due: ₹1,250.00
""";
      final txs = NativePdfParser.parseTextForTransactions(billText);
      expect(txs.length, 1);
      expect(txs[0]['amount'], 1250.0);
      expect(txs[0]['description'].toLowerCase(), contains('bescom'));
      expect(txs[0]['category'], 'Utilities');
    });

    test('Parse unusual format bank statement using aggressive line-by-line fallback', () {
      // A raw log format where the state-machine gets out of sync because there are no clear table boundaries,
      // but each line is self-contained with a date and decimal amount.
      final unusualText = """
Some header stuff
Statement generated on 2026-06-30
RANDOM LINE WITH NO DATA
2026-05-10 DEBIT TRANSACTION FROM CAFE COFFEE DAY 340.00
Another random noise line
2026-05-12 PAYROLL SALARY CREDITED 52000.00 CR
Page footer 1 of 2
""";
      final txs = NativePdfParser.parseTextForTransactions(unusualText);
      expect(txs.length, 2);

      // Verify coffee transaction
      expect(txs[0]['date'], '2026-05-10');
      expect(txs[0]['amount'], 340.0);
      expect(txs[0]['type'], 'expense');
      expect(txs[0]['description'].toLowerCase(), contains('cafe coffee day'));

      // Verify salary transaction
      expect(txs[1]['date'], '2026-05-12');
      expect(txs[1]['amount'], 52000.0);
      expect(txs[1]['type'], 'income');
      expect(txs[1]['description'].toLowerCase(), contains('salary'));
    });

    test('Ignore promotional offers, scratch cards, and banner ads in bank statement', () {
      final promoStatement = """
Statement Period: 01-Jan-2026 to 31-Jan-2026
Opening Balance: 15000.00
PROMOTIONAL BANNER: Win up to ₹500 Cashback on Swiggy order! Valid till 30-Jan-2026. T&C apply.
05-Jan-2026 UPI/602931298492/Swiggy/Paid
          to Swiggy Bangalore
          250.00 14750.00
SPONSORED: Apply for Personal Loan at 10.5% p.a. Get up to ₹500,000 instant loan!
08-Jan-2026 Scratch Card Won ₹50 Flat Cashback on PhonePe Recharge
10-Jan-2026 SALARY CREDITED COMPANY LTD
          85000.00 CR 99750.00
SPECIAL OFFER: Save up to 20% on Flipkart with HDFC Card. Discount of ₹1200 valid till 15-Feb-2026.
""";

      final txs = NativePdfParser.parseTextForTransactions(promoStatement);
      print('DEBUG TXS: $txs');
      
      // Should ONLY parse real transactions (Swiggy 250.0 and Salary 85000.0), IGNORING all 3 promo banners!
      expect(txs.length, 2);
      expect(txs[0]['amount'], 250.0);
      expect(txs[0]['description'], contains('Swiggy'));
      expect(txs[1]['amount'], 85000.0);
      expect(txs[1]['description'].toLowerCase(), contains('salary'));
    });

    test('Parse Bill of Supply and filter GST Tax breakdowns', () {
      final billOfSupply = """
GST BILL OF SUPPLY - COMPOSITION DEALER
SUPPLIER: ACME INDUSTRIAL TRADERS
GSTIN: 29AAAAA0000A1Z5
Bill Date: 12-Feb-2026

Item Description           Qty    Rate       Taxable Value
Component Metal Plate       10    ₹1,500.00   ₹15,000.00
Assembly Screws Pack        50    ₹50.00      ₹2,500.00

CGST @ 9%                                      ₹1,575.00
SGST @ 9%                                      ₹1,575.00
SUBTOTAL                                      ₹17,500.00
ROUND OFF                                         ₹0.00
GRAND TOTAL PAYABLE                           ₹20,650.00
""";

      final txs = NativePdfParser.parseTextForTransactions(billOfSupply);
      expect(txs.isNotEmpty, isTrue);
      // Grand Total should be extracted, CGST and SGST lines skipped as standalone txs
      final mainTx = txs.firstWhere((t) => (t['amount'] as double) >= 17500.0);
      expect(mainTx['amount'], 20650.0);
      expect(mainTx['description'], contains('ACME INDUSTRIAL TRADERS'));
    });

    test('Parse Bill of Materials (BOM)', () {
      final bomDoc = """
BILL OF MATERIALS (BOM)
Project: Solar Inverter Assembly v2.1
Date: 15-Mar-2026

Part No     Item Description         Qty   Unit Price   Extended Price
INV-001     Power Microcontroller     2    ₹850.00      ₹1,700.00
INV-002     High Voltage MOSFET       8    ₹320.00      ₹2,560.00
INV-003     Aluminum Heat Sink        1    ₹1,400.00    ₹1,400.00

TOTAL BOM COST                                          ₹5,660.00
""";

      final txs = NativePdfParser.parseTextForTransactions(bomDoc);
      expect(txs.isNotEmpty, isTrue);
      final bomTx = txs.first;
      expect(bomTx['amount'], 5660.0);
      expect(bomTx['description'], contains('Solar Inverter Assembly'));
    });

    test('Filter OCR status bar timestamp "10==13 am" and extract real merchant', () {
      // Simulates real OCR screenshot where top line contains garbled timestamp (10==13 am) and battery status
      final ocrReceiptWithTimestamp = """
10==13 am
5G 98%
Payment Successful
Paid to
Deccan Fast Food Center
₹320.00
UPI Ref: 482910482910
Date: 18-Aug-2026
""";

      final txs = NativePdfParser.parseTextForTransactions(ocrReceiptWithTimestamp);
      expect(txs.isNotEmpty, isTrue);
      expect(txs[0]['amount'], 320.0);
      // Ensure merchant is accurately extracted and NOT "10==13 am" or "1013 Am"
      expect(txs[0]['merchant'], isNot(contains('10==13')));
      expect(txs[0]['merchant'], isNot(contains('1013')));
      expect(txs[0]['merchant'], isNot(contains('am')));
      expect(txs[0]['merchant'], 'Deccan Fast Food Center');
      expect(txs[0]['category'], 'Food & Dining');
    });

    test('TransactionCategorizer filters garbled and normal timestamps to Transaction', () {
      expect(TransactionCategorizer.extractCleanMerchant('10==13 am'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('10:13 AM'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('10.13 pm'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('5G 100% 10:13 AM'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('06='), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('05'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('06 ☰'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('06 = Swiggy Bangalore'), 'Swiggy');
      expect(TransactionCategorizer.extractCleanMerchant('Paid to Swiggy Bangalore'), 'Swiggy');
      expect(TransactionCategorizer.extractCleanMerchant('UPI/482910482910/ZOMATO/Payment'), 'Zomato');
      expect(TransactionCategorizer.extractCleanMerchant('Vijay Super Market'), 'Vijay Super Market');
    });

    test('Filter row numbers and OCR table artifacts (06=, 05, 06 ☰) in bank statements', () {
      final statementWithRowNumbers = """
Statement of Account
Date: 01-Jan-2026 to 31-Jan-2026
05 ☰ 05-Jan-2026 UPI/504561234/Zomato/zomato@hdfcbank 450.00 12,500.00
06 = 06-Jan-2026 UPI/504561235/Uber Rides Bangalore 180.00 12,320.00
07 | 07-Jan-2026 BESCOM Electricity Bill Payment 1,250.00 11,070.00
""";

      final txs = NativePdfParser.parseTextForTransactions(statementWithRowNumbers);
      expect(txs.length, 3);

      // Verify Zomato (Row 05)
      expect(txs[0]['date'], '2026-01-05');
      expect(txs[0]['amount'], 450.0);
      expect(txs[0]['description'], 'Zomato');
      expect(txs[0]['description'], isNot('05'));
      expect(txs[0]['description'], isNot('05 ☰'));
      expect(txs[0]['category'], 'Food & Dining');

      // Verify Uber (Row 06)
      expect(txs[1]['date'], '2026-01-06');
      expect(txs[1]['amount'], 180.0);
      expect(txs[1]['description'], 'Uber');
      expect(txs[1]['description'], isNot('06='));
      expect(txs[1]['description'], isNot('06 ='));
      expect(txs[1]['category'], 'Transportation');

      // Verify BESCOM (Row 07)
      expect(txs[2]['date'], '2026-01-07');
      expect(txs[2]['amount'], 1250.0);
      expect(txs[2]['description'].toLowerCase(), contains('bescom'));
      expect(txs[2]['category'], 'Utilities');
    });

    test('WhatsApp Pay Notifications: Accurate Detection & Zero Chat Confusion', () async {
      final notifService = NotificationTransactionService();
      final now = DateTime(2026, 8, 21, 10, 15);

      // 1. Official Outgoing Payment
      final outResult = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'You paid ₹350 to Chai Point',
        timestamp: now,
      );
      expect(outResult, isNotNull);
      expect(outResult!['amount'], 350.0);
      expect(outResult['type'], 'expense');
      expect(outResult['merchant'], 'Chai Point');
      expect(outResult['category'], 'Food & Dining');
      expect(outResult['paymentMethod'], 'WhatsApp Pay (UPI)');

      // 2. Official Incoming Payment
      final inResult = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'Payment received: ₹1,500 from Rohit Kumar',
        timestamp: now,
      );
      expect(inResult, isNotNull);
      expect(inResult!['amount'], 1500.0);
      expect(inResult['type'], 'income');
      expect(inResult['merchant'], 'Rohit Kumar');
      expect(inResult['category'], 'Income & Transfers');

      // 3. Casual WhatsApp Chat Messages (MUST BE REJECTED - RETURN NULL)
      final chat1 = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'Rahul: Bro I paid rs 500 for lunch?',
        timestamp: now,
      );
      expect(chat1, isNull);

      final chat2 = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'Hostel Group (3 messages): Rahul: Can you send 200 rs?',
        timestamp: now,
      );
      expect(chat2, isNull);

      final chat3 = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'Ananya: I will pay ₹500 tomorrow',
        timestamp: now,
      );
      expect(chat3, isNull);

      final chat4 = await notifService.parseNotificationForTesting(
        package: 'com.whatsapp',
        body: 'Priya: Payment requested: ₹400',
        timestamp: now,
      );
      expect(chat4, isNull);
    });

    test('Filter OCR timestamps with Unicode delimiters (02≡55 pm, 01≡27 pm, 07≡28 pm)', () {
      // Test individual timestamp cleaning
      expect(TransactionCategorizer.extractCleanMerchant('02≡55 pm'), isNot(contains('02≡55')));
      expect(TransactionCategorizer.extractCleanMerchant('02≡55 pm'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('01≡27 pm'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('07≡28 pm'), 'Transaction');
      expect(TransactionCategorizer.extractCleanMerchant('11≡13 am'), 'Transaction');

      // Test statement containing OCR timestamps alongside merchant
      final ocrText = """
Paid to
Swiggy
02≡55 pm
₹350
UPI Ref: 9876543210
""";
      final txs = NativePdfParser.parseTextForTransactions(ocrText);
      expect(txs.length, 1);
      expect(txs[0]['amount'], 350.0);
      expect(txs[0]['description'], 'Swiggy');
      expect(txs[0]['description'], isNot(contains('02≡55')));
      expect(txs[0]['description'], isNot(contains('pm')));
    });
  });
}


