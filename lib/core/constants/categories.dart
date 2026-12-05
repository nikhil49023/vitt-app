import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Centralized category definitions for the entire app.
/// Use these constants throughout the app to ensure consistency
/// between transactions, budgets, and analytics.
class Categories {
  Categories._(); // Private constructor to prevent instantiation

  // ==================== EXPENSE CATEGORIES ====================

  static const List<String> expense = [
    'Food & Dining',
    'Groceries',
    'Transportation',
    'Shopping',
    'Entertainment',
    'Utilities',
    'Healthcare',
    'Education',
    'Investment',
    'Insurance',
    'EMI & Loans',
    'Rent & Housing',
    'Personal Care',
    'Travel',
    'Subscriptions',
    'Transfer',
    'Other',
  ];

  // ==================== INCOME CATEGORIES ====================

  static const List<String> income = [
    'Salary & Income',
    'Business',
    'Freelance',
    'Investment Returns',
    'Rental Income',
    'Dividend',
    'Interest',
    'Gift',
    'Refund',
    'Other Income',
  ];

  // ==================== ALL CATEGORIES ====================

  /// Combined list of all categories
  static List<String> get all => [...expense, ...income];

  // ==================== BUDGET CATEGORIES ====================

  /// Categories suitable for budgeting (expense categories only)
  static List<String> get budgetable =>
      expense.where((c) => c != 'Transfer').toList();

  // ==================== ICONS ====================

  static const Map<String, IconData> icons = {
    // Expense
    'Food & Dining': Icons.restaurant,
    'Groceries': Icons.local_grocery_store,
    'Transportation': Icons.directions_car,
    'Shopping': Icons.shopping_bag,
    'Entertainment': Icons.movie,
    'Utilities': Icons.lightbulb,
    'Healthcare': Icons.medical_services,
    'Education': Icons.school,
    'Investment': Icons.trending_up,
    'Insurance': Icons.security,
    'EMI & Loans': Icons.credit_card,
    'Rent & Housing': Icons.home,
    'Personal Care': Icons.face,
    'Travel': Icons.flight,
    'Subscriptions': Icons.subscriptions,
    'Transfer': Icons.compare_arrows,
    'Other': Icons.category,
    // Income
    'Salary & Income': Icons.attach_money,
    'Business': Icons.business,
    'Freelance': Icons.work,
    'Investment Returns': Icons.show_chart,
    'Rental Income': Icons.apartment,
    'Dividend': Icons.pie_chart,
    'Interest': Icons.percent,
    'Gift': Icons.card_giftcard,
    'Refund': Icons.replay,
    'Other Income': Icons.add_circle,
  };

  /// Get icon for a category, with fallback
  static IconData getIcon(String category) {
    return icons[category] ?? Icons.category;
  }

  // ==================== COLORS ====================

  static Map<String, Color> get colors => {
    // Expense
    'Food & Dining': AppColors.warning,
    'Groceries': AppColors.income,
    'Transportation': AppColors.brandBlueSoft,
    'Shopping': AppColors.expense,
    'Entertainment': AppColors.insightPurple,
    'Utilities': AppColors.premium,
    'Healthcare': AppColors.expense,
    'Education': AppColors.aiAccent,
    'Investment': AppColors.income,
    'Insurance': AppColors.brandBlue,
    'EMI & Loans': AppColors.brandInk,
    'Rent & Housing': AppColors.brandBlueSoft,
    'Personal Care': AppColors.expense,
    'Travel': AppColors.brandBlueSoft,
    'Subscriptions': AppColors.insightPurple,
    'Transfer': AppColors.textFaint,
    'Other': AppColors.textFaint,
    // Income
    'Salary & Income': AppColors.income,
    'Business': AppColors.income,
    'Freelance': AppColors.aiAccent,
    'Investment Returns': AppColors.income,
    'Rental Income': AppColors.premium,
    'Dividend': AppColors.insightPurple,
    'Interest': AppColors.income,
    'Gift': AppColors.warning,
    'Refund': AppColors.aiAccent,
    'Other Income': AppColors.textFaint,
  };

  /// Get color for a category, with fallback
  static Color getColor(String category) {
    return colors[category] ?? Colors.grey;
  }

  // ==================== CATEGORY KEYWORDS (for auto-categorization) ====================

  static const Map<String, List<String>> keywords = {
    'Food & Dining': [
      'swiggy',
      'zomato',
      'restaurant',
      'cafe',
      'food',
      'dining',
      'lunch',
      'dinner',
      'breakfast',
      'biryani',
      'pizza',
      'burger',
      'chai',
      'coffee',
      'tea',
      'snacks',
      'mess',
      'canteen',
      'dhaba',
      'hotel',
      'eatsure',
      'dominos',
      'kfc',
      'mcdonalds',
      'subway',
      'haldiram',
      'barbeque',
      'freshmen',
      'behrouz',
      'starbucks',
      'burger king',
      'pizza hut',
      'bistro',
      'diner',
      'coffee day',
      'ccd',
      'tim hortons',
      'taco bell',
      'oven story',
      'faasos',
      'box8',
      'wow momo',
    ],
    'Groceries': [
      'bigbasket',
      'grofers',
      'blinkit',
      'zepto',
      'dmart',
      'reliance fresh',
      'more megastore',
      'grocery',
      'vegetables',
      'fruits',
      'kirana',
      'supermarket',
      'provision',
      'ration',
      'jiomart',
      'amazon fresh',
      "nature's basket",
      "spencer's",
      'daily needs',
      'milk',
      'dairy',
      'bakery',
      'meat',
      'fish',
    ],
    'Transportation': [
      'uber',
      'ola',
      'rapido',
      'metro',
      'bus',
      'railway',
      'irctc',
      'petrol',
      'diesel',
      'fuel',
      'parking',
      'toll',
      'fastag',
      'auto',
      'cab',
      'taxi',
      'flight',
      'air',
      'indigo',
      'spicejet',
      'vistara',
      'redbus',
      'makemytrip',
      'cleartrip',
      'goibibo',
      'yatra',
      'ixigo',
      'blue smart',
      'indriver',
      'rly',
      'rail',
      'shell',
      'hpcl',
      'bpcl',
      'ioc',
    ],
    'Shopping': [
      'amazon',
      'flipkart',
      'myntra',
      'ajio',
      'nykaa',
      'meesho',
      'snapdeal',
      'shopclues',
      'paytm mall',
      'tata cliq',
      'lifestyle',
      'westside',
      'pantaloons',
      'max',
      'h&m',
      'zara',
      'uniqlo',
      'decathlon',
      'croma',
      'reliance digital',
      'trends',
      'zudio',
      'nike',
      'adidas',
      'puma',
      'skechers',
      "levi's",
      'marks & spencer',
    ],
    'Entertainment': [
      'netflix',
      'prime video',
      'hotstar',
      'disney',
      'youtube',
      'spotify',
      'gaana',
      'jio saavn',
      'pvr',
      'inox',
      'bookmyshow',
      'cinema',
      'movie',
      'games',
      'pubg',
      'dream11',
      'fantasy',
      'subscription',
      'ott',
      'cinepolis',
      'apple music',
      'audible',
      'sony liv',
      'zee5',
      'gaming',
      'steam',
      'playstation',
      'xbox',
    ],
    'Utilities': [
      'electricity',
      'water',
      'gas',
      'broadband',
      'internet',
      'wifi',
      'jio',
      'airtel',
      'vi',
      'vodafone',
      'bsnl',
      'act fibernet',
      'tata sky',
      'dish tv',
      'dth',
      'mobile recharge',
      'postpaid',
      'prepaid',
      'phone bill',
      'bescom',
      'bwssb',
      'mahavitaran',
      'adhani',
      'torrent power',
      'billdesk',
      'razorpay',
    ],
    'Healthcare': [
      'hospital',
      'clinic',
      'doctor',
      'pharma',
      'pharmacy',
      'medicine',
      'apollo',
      'medplus',
      'netmeds',
      '1mg',
      'pharmeasy',
      'tata 1mg',
      'diagnostic',
      'lab',
      'pathology',
      'consultation',
      'health',
      'medical',
      'dental',
      'eye',
      'practo',
      'cult.fit',
      'gym',
      'fitness',
    ],
    'Education': [
      'school',
      'college',
      'university',
      'course',
      'udemy',
      'coursera',
      'unacademy',
      'byju',
      'vedantu',
      'books',
      'stationery',
      'tuition',
      'coaching',
      'exam',
      'fees',
      'library',
      'kindle',
      'skillshare',
    ],
    'Investment': [
      'mutual fund',
      'sip',
      'zerodha',
      'groww',
      'upstox',
      'angel',
      'stocks',
      'shares',
      'trading',
      'demat',
      'nse',
      'bse',
      'investment',
      'fd',
      'fixed deposit',
      'ppf',
      'nps',
      'bonds',
      'gold',
      'sovereign',
      'smallcase',
      'kuvera',
      'indmoney',
    ],
    'Insurance': [
      'insurance',
      'lic',
      'hdfc life',
      'icici pru',
      'max life',
      'term',
      'health insurance',
      'motor insurance',
      'policy',
      'premium',
      'policybazaar',
      'digit',
      'acko',
      'navi',
    ],
    'EMI & Loans': [
      'emi',
      'loan',
      'installment',
      'credit card bill',
      'credit card payment',
      'card payment',
      'billdesk ccard',
      'hdfc loan',
      'sbi loan',
      'icici loan',
      'home loan',
      'car loan',
      'personal loan',
      'education loan',
      'gold loan',
      'bajaj finserv',
      'bajaj finance',
      'bnpl',
      'simpl',
      'lazypay',
      'kreditbee',
      'moneyview',
      'paylater',
      'zestmoney',
      'earlysalary',
      'stashfin',
    ],
    'Salary & Income': [
      'salary',
      'salary credited',
      'wages',
      'income',
      'payroll',
      'stipend',
      'inward remittance',
      'payment received',
      'freelance',
      'bonus',
      'incentive',
      'commission',
      'refund',
      'interest credited',
      'dividend credited',
      'dividend',
      'interest received',
      'cashback',
    ],
    'Transfer': [
      'self transfer',
      'fund transfer',
      'account transfer',
      'transferred to',
      'transfer to',
      'sent to',
      'p2p transfer',
      'money transfer',
      'wallet transfer',
      'wire transfer',
      'internal transfer',
      'own account',
    ],
    'Rent & Housing': [
      'rent',
      'house rent',
      'pg',
      'hostel',
      'accommodation',
      'maintenance',
      'society',
      'apartment',
      'flat',
      'deposit',
      'caution',
      'nobroker',
    ],
    'Personal Care': [
      'salon',
      'spa',
      'parlour',
      'haircut',
      'beauty',
      'cosmetics',
      'skincare',
      'grooming',
      'urban company',
      'looks',
      'javed habib',
    ],
    'Travel': [
      'trip',
      'vacation',
      'holiday',
      'oyo',
      'airbnb',
      'booking.com',
      'agoda',
      'trivago',
      'hotels',
      'resort',
      'travel',
      'tourism',
    ],
    'Subscriptions': [
      'subscription',
      'membership',
      'premium',
      'annual',
      'monthly plan',
      'cloud storage',
      'icloud',
      'google one',
      'dropbox',
    ],
  };

  /// Cleans raw cryptic narrations (e.g. UPI/ZOMATO/9876543210@oksbi/REMARK -> Zomato)
  static String cleanNarration(String raw) {
    if (raw.trim().isEmpty) return 'Transaction';

    var cleaned = raw.trim();
    // 1. Strip payment rail prefixes
    cleaned = cleaned.replaceAll(
      RegExp(
        r'^(UPI|IMPS|NEFT|RTGS|POS|ACH|INB|PAYTM|GPAY|PHONEPE)/',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'^(UPI|IMPS|NEFT|POS|ACH|INB)-', caseSensitive: false),
      '',
    );
    cleaned = cleaned.replaceAll(
      RegExp(r'^(POS\s*\d*\s*AT\s*)', caseSensitive: false),
      '',
    );

    // 2. Strip VPA handles and reference numbers (e.g. @oksbi, /1234567890)
    cleaned = cleaned.replaceAll(RegExp(r'/[0-9]{8,18}/?'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'@[a-zA-Z0-9]+'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\b[0-9]{10,}\b'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    if (cleaned.isEmpty) return raw.trim();

    // Capitalize first letter cleanly
    return cleaned[0].toUpperCase() + cleaned.substring(1);
  }

  /// Categorize a transaction description using two-pass hybrid matching
  static String categorize(String description) {
    if (description.isEmpty) return 'Other';

    final clean = cleanNarration(description).toLowerCase();

    // Pass 1: High-entropy Merchant RegEx rules
    if (RegExp(
      r'\b(swiggy|zomato|eatsure|dominos|kfc|mcdonald|starbucks|burger king|pizza hut|subway|faasos|box8|wow momo)\b',
    ).hasMatch(clean)) {
      return 'Food & Dining';
    }
    if (RegExp(
      r'\b(blinkit|zepto|bigbasket|grofers|dmart|jiomart|kirana|instamart|nature basket|spencer|supermarket|grocery|milk|dairy)\b',
    ).hasMatch(clean)) {
      return 'Groceries';
    }
    if (RegExp(
      r'\b(uber|ola|rapido|fastag|petrol|diesel|fuel|shell|hpcl|bpcl|ioc|metro|irctc|redbus|indigo|vistara|rapido)\b',
    ).hasMatch(clean)) {
      return 'Transportation';
    }
    if (RegExp(
      r'\b(amazon|flipkart|myntra|ajio|nykaa|meesho|tata cliq|zara|h&m|decathlon|croma|zudio|uniqlo)\b',
    ).hasMatch(clean)) {
      return 'Shopping';
    }
    if (RegExp(
      r'\b(netflix|prime video|hotstar|spotify|youtube|pvr|inox|bookmyshow|sony liv|zee5|apple music|gaana)\b',
    ).hasMatch(clean)) {
      return 'Entertainment';
    }
    if (RegExp(
      r'\b(bescom|bwssb|electricity|water|gas|broadband|airtel|jio|vi|vodafone|bsnl|tata play|dth|postpaid|prepaid)\b',
    ).hasMatch(clean)) {
      return 'Utilities';
    }
    if (RegExp(
      r'\b(apollo|medplus|netmeds|1mg|pharmeasy|hospital|clinic|doctor|pharma|medicine|diagnostic|cult\.fit|gym)\b',
    ).hasMatch(clean)) {
      return 'Healthcare';
    }
    if (RegExp(
      r'\b(zerodha|groww|upstox|mutual fund|sip|stocks|angel one|smallcase|kuvera|indmoney|nps|ppf)\b',
    ).hasMatch(clean)) {
      return 'Investment';
    }
    if (clean == 'transfer') {
      return 'Transfer';
    }
    if (RegExp(
      r'\b(cred bill|bajaj finserv|bajaj finance|emi|loan|home loan|car loan|personal loan|education loan|simpl|lazypay|kreditbee)\b',
    ).hasMatch(clean)) {
      return 'EMI & Loans';
    }
    if (RegExp(
      r'\b(salary|payroll|wages|stipend|bonus|salary credited|interest credited|inward remittance)\b',
    ).hasMatch(clean)) {
      return 'Salary & Income';
    }
    if (RegExp(
      r'\b(self transfer|fund transfer|account transfer|transferred to|transfer to|sent to|p2p transfer|money transfer|wallet transfer)\b',
    ).hasMatch(clean)) {
      return 'Transfer';
    }

    // Pass 2: Keyword list fallback matching
    for (final entry in keywords.entries) {
      for (final keyword in entry.value) {
        if (clean.contains(keyword)) {
          return entry.key;
        }
      }
    }

    return 'Other';
  }

  // ==================== CATEGORY TYPE HELPERS ====================

  /// Check if a category is an income category
  static bool isIncome(String category) {
    return income.contains(category);
  }

  /// Check if a category is an expense category
  static bool isExpense(String category) {
    return expense.contains(category);
  }

  /// Get categories for a transaction type
  static List<String> getForType(String type) {
    final lowerType = type.toLowerCase();
    if (lowerType == 'income' ||
        lowerType == 'credit' ||
        lowerType == 'deposit') {
      return income;
    }
    return expense;
  }

  // ==================== CATEGORY NORMALIZATION ====================

  /// Normalize category name to match standard categories
  /// Handles legacy category names and variations
  static String normalize(String category) {
    final lower = category.toLowerCase().trim();

    // Handle legacy/alternate names
    final mappings = {
      'food': 'Food & Dining',
      'food & dining': 'Food & Dining',
      'transport': 'Transportation',
      'transportation': 'Transportation',
      'bills': 'Utilities',
      'bills & utilities': 'Utilities',
      'utilities': 'Utilities',
      'health': 'Healthcare',
      'healthcare': 'Healthcare',
      'medical': 'Healthcare',
      'shopping': 'Shopping',
      'entertainment': 'Entertainment',
      'education': 'Education',
      'investment': 'Investment',
      'salary': 'Salary & Income',
      'income': 'Salary & Income',
      'salary & income': 'Salary & Income',
      'rent': 'Rent & Housing',
      'rent/housing': 'Rent & Housing',
      'rent & housing': 'Rent & Housing',
      'housing': 'Rent & Housing',
      'personal': 'Personal Care',
      'personal care': 'Personal Care',
      'groceries': 'Groceries',
      'grocery': 'Groceries',
      'emi': 'EMI & Loans',
      'emi & loans': 'EMI & Loans',
      'loans': 'EMI & Loans',
      'insurance': 'Insurance',
      'transfer': 'Transfer',
      'travel': 'Travel',
      'subscriptions': 'Subscriptions',
      'other': 'Other',
      'other income': 'Other Income',
    };

    // Additional alternate mappings not covered above
    const extraMappings = {
      'investments': 'Investment',
      'uncategorized': 'Other',
      'daily expenses': 'Other',
      'personal transfer': 'Transfer',
      'cash withdrawal': 'Other',
      'others': 'Other',
      'large expense': 'Other',
      'major expense': 'Other',
      'housing': 'Rent & Housing',
      'bills & utilities': 'Utilities',
      'legal': 'Other',
      'bills': 'Utilities',
      'business': 'Business',
      'freelance income': 'Freelance',
      'rental income': 'Rental Income',
    };

    return extraMappings[lower] ?? mappings[lower] ?? category;
  }
}
