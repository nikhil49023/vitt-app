import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/categories.dart';

/// Robust Service for categorizing transactions based on description keywords,
/// Indian UPI banking patterns, merchant normalization, and user custom rules.
class TransactionCategorizer {
  static const String otherParams = "Other";

  // In-memory custom user override rules
  static final Map<String, String> _customRules = {};
  static bool _rulesLoaded = false;

  static Future<void> loadCustomRules() async {
    if (_rulesLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('custom_merchant_category_rules');
      if (saved != null) {
        final Map<String, dynamic> decoded = jsonDecode(saved);
        _customRules.clear();
        decoded.forEach((k, v) => _customRules[k.toLowerCase()] = v.toString());
      }
      _rulesLoaded = true;
    } catch (e) {
      debugPrint('[TransactionCategorizer] Error loading custom rules: $e');
    }
  }

  /// Save a user override rule (e.g., "Swiggy" -> "Food & Dining")
  static Future<void> rememberMerchantCategory(
    String merchantOrTitle,
    String category,
  ) async {
    final clean = normalizeMerchant(merchantOrTitle).toLowerCase();
    if (clean.isEmpty) return;

    _customRules[clean] = category;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'custom_merchant_category_rules',
        jsonEncode(_customRules),
      );
    } catch (e) {
      debugPrint('[TransactionCategorizer] Error saving custom rule: $e');
    }
  }

  /// Advanced Merchant Extractor that isolates the human/store name from Indian banking narrations and OCR text.
  /// Removes timestamps, status bar noise, ref numbers, transaction IDs, bank codes, VPA handles, card masks, and city suffixes.
  static String extractCleanMerchant(String raw) {
    if (raw.isEmpty) return 'Transaction';
    String text = raw.trim();

    // 0. Check custom user override rules first
    final lowerRaw = text.toLowerCase();
    for (final entry in _customRules.entries) {
      if (lowerRaw.contains(entry.key)) {
        return _toTitleCase(entry.key);
      }
    }

    // 1. Direct Known Brand Matching (Instant high-confidence recognition)
    final knownBrands = {
      'swiggy': 'Swiggy',
      'zomato': 'Zomato',
      'blinkit': 'Blinkit',
      'zepto': 'Zepto',
      'bigbasket': 'BigBasket',
      'instamart': 'Instamart',
      'amazon': 'Amazon',
      'flipkart': 'Flipkart',
      'myntra': 'Myntra',
      'ajio': 'Ajio',
      'nykaa': 'Nykaa',
      'meesho': 'Meesho',
      'uber': 'Uber',
      'ola': 'Ola',
      'rapido': 'Rapido',
      'blusmart': 'BluSmart',
      'irctc': 'IRCTC',
      'netflix': 'Netflix',
      'spotify': 'Spotify',
      'hotstar': 'Disney+ Hotstar',
      'prime': 'Amazon Prime',
      'youtube': 'YouTube',
      'starbucks': 'Starbucks',
      'mcdonalds': "McDonald's",
      'dominos': "Domino's Pizza",
      'kfc': 'KFC',
      'burger king': 'Burger King',
      'subway': 'Subway',
      'pizza hut': 'Pizza Hut',
      'decathlon': 'Decathlon',
      'zudio': 'Zudio',
      'dmart': 'DMart',
      'jiomart': 'JioMart',
      'reliance digital': 'Reliance Digital',
      'croma': 'Croma',
      'apollo': 'Apollo Pharmacy',
      'medplus': 'MedPlus',
      'pharmeasy': 'PharmEasy',
      '1mg': 'Tata 1mg',
      'netmeds': 'Netmeds',
      'airtel': 'Airtel',
      'jio': 'Jio Recharge',
      'bescom': 'BESCOM Electricity',
      'tata power': 'Tata Power',
      'adani': 'Adani Electricity',
      'zerodha': 'Zerodha',
      'groww': 'Groww',
      'upstox': 'Upstox',
      'cred': 'CRED',
      'bookmyshow': 'BookMyShow',
      'pvr': 'PVR Cinemas',
      'inox': 'INOX',
      'makemytrip': 'MakeMyTrip',
      'goibibo': 'Goibibo',
      'indigo': 'IndiGo Airlines',
      'urban company': 'Urban Company',
      'cult.fit': 'Cult.fit',
      'cult fit': 'Cult.fit',
      'cafe coffee day': 'Cafe Coffee Day',
      'ccd ': 'Cafe Coffee Day',
      'interest received': 'Interest Received',
      'salary credited': 'Salary Credited',
      'mcdonald': "McDonald's",
      'cleartrip': 'Cleartrip',
      'practo': 'Practo',
      'spicejet': 'SpiceJet',
      'redbus': 'RedBus',
    };

    // Check longer/multi-word phrases first to prioritize specific matches (e.g. 'salary credited' over 'cred')
    final sortedEntries = knownBrands.entries.toList()
      ..sort((a, b) => b.key.length.compareTo(a.key.length));

    for (final entry in sortedEntries) {
      final key = entry.key;
      if (key.length <= 4 && !key.contains(' ')) {
        // Short single words must match word boundary to avoid false positives (e.g. 'cred' matching 'credit'/'credited')
        if (RegExp('\\b${RegExp.escape(key)}\\b').hasMatch(lowerRaw)) {
          return entry.value;
        }
      } else {
        if (lowerRaw.contains(key)) {
          return entry.value;
        }
      }
    }

    // 2. Pre-clean text: strip timestamps, status bar noise, currency, and bank prefixes
    String cleanedText = normalizeMerchant(text);

    // If string becomes empty or matches pure timestamp/status-bar/date pattern
    if (_isPureNoiseOrTime(cleanedText)) {
      return 'Transaction';
    }

    // 3. Tokenize using comprehensive delimiters including =, _, +, ;, ~, #, and Unicode horizontal glyphs
    final tokens = cleanedText.split(
      RegExp(r'[/:\-\*\|\s=_+,;~#\(\)\[\]\{\}<>\\^%☰≡―—–❚●▪■□▲▼►◄◆◇]+'),
    );
    final candidates = <String>[];

    const skipKeywords = {
      'upi',
      'imps',
      'neft',
      'rtgs',
      'pos',
      'ecom',
      'ach',
      'p2m',
      'p2a',
      'dr',
      'cr',
      'bil',
      'onl',
      'txn',
      'txns',
      'ref',
      'wdl',
      'rev',
      'ft',
      'ib',
      'inf',
      'trf',
      'cms',
      'transfer',
      'transferred',
      'payment',
      'payments',
      'paid',
      'sent',
      'received',
      'from',
      'to',
      'towards',
      'in',
      'ind',
      'bangalore',
      'bengaluru',
      'mumbai',
      'delhi',
      'hyderabad',
      'chennai',
      'pune',
      'kolkata',
      'noida',
      'gurgaon',
      'gurugram',
      'ahmedabad',
      'branch',
      'bank',
      'ltd',
      'pvt',
      'limited',
      'private',
      'account',
      'acct',
      'acc',
      'bal',
      'balance',
      'avl',
      'via',
      'vpa',
      'by',
      'at',
      'for',
      'reversal',
      'transaction',
      'transactions',
      'debit',
      'credit',
      'successful',
      'success',
      'failed',
      'pending',
      'completed',
      'status',
      'utr',
      'rrn',
      'order',
      'id',
      'receipt',
      'invoice',
      'bill',
      'tax',
      'gst',
      'cgst',
      'sgst',
      'igst',
      'total',
      'amount',
      'amt',
      'subtotal',
      'discount',
      'rupees',
      'rs',
      'inr',
      'share',
      'view',
      'details',
      'done',
      'back',
      'close',
      'cancel',
      'screenshot',
      'google',
      'pay',
      'phonepe',
      'paytm',
      'bhim',
      'cred',
      'notification',
      'welcome',
      'thanks',
      'thank',
      'you',
      'customer',
      'care',
      'help',
      'support',
      'date',
      'time',
      'am',
      'pm',
      'hrs',
      'hours',
      'gmt',
      'ist',
      'utc',
      'mins',
      'secs',
      'battery',
      'volte',
      'lte',
      '5g',
      '4g',
      '3g',
      '2g',
      'wifi',
      'kb',
      'mb',
      'gb',
      'kbs',
      'mbs',
      'kbps',
      'mbps',
    };

    for (final token in tokens) {
      final t = token.trim();
      if (t.isEmpty) continue;

      // Skip pure numeric, percentage, or reference hashes
      if (RegExp(r'^\d+%$').hasMatch(t)) continue; // 100%
      if (RegExp(r'^\d+$').hasMatch(t)) continue; // pure numbers
      if (RegExp(r'^[A-Z0-9]{12,}$', caseSensitive: false).hasMatch(t)) {
        continue; // long bank hashes
      }
      if (RegExp(r'^X+\d+$', caseSensitive: false).hasMatch(t)) {
        continue; // card mask e.g. XXXX1234
      }
      if (RegExp(r'^\d{1,2}[A-Z]{3}\d{2,4}$', caseSensitive: false).hasMatch(t)) {
        continue; // dates like 17AUG2026
      }
      if (RegExp(
        r'^\d{1,2}[=:\.\-~☰≡―—–]\d{2}(?:[=:\.\-~☰≡―—–]\d{2})?$',
        caseSensitive: false,
      ).hasMatch(t)) {
        continue; // time tokens e.g. 10==13, 10:13, 02≡55
      }

      final lowerT = t.toLowerCase();
      if (skipKeywords.contains(lowerT)) continue;
      if (lowerT.contains('@')) {
        continue; // Skip raw VPA handles like xyz@okhdfcbank
      }
      if (RegExp(
        r'^\d{1,2}(?:am|pm|hrs)$',
        caseSensitive: false,
      ).hasMatch(lowerT)) {
        continue; // 10am, 10pm
      }

      // Valid candidate token found - must have at least 2 letters
      if (t.length >= 2 && RegExp(r'[a-zA-Z]{2,}').hasMatch(t)) {
        candidates.add(t);
      }
    }

    if (candidates.isNotEmpty) {
      // Reconstruct clean merchant name from meaningful tokens (up to 4 words)
      String result = candidates.take(4).join(' ');
      result = result.replaceAll(RegExp(r'[^a-zA-Z0-9\s&\.\-]'), '').trim();
      if (result.isNotEmpty &&
          !_isPureNoiseOrTime(result) &&
          isValidDescription(result)) {
        return _toTitleCase(result);
      }
    }

    // 4. Fallback: normalize raw string
    final fallback = normalizeMerchant(text);
    if (fallback.isNotEmpty &&
        !_isPureNoiseOrTime(fallback) &&
        isValidDescription(fallback)) {
      return _toTitleCase(fallback);
    }

    return 'Transaction';
  }

  /// Check if a string is a valid, readable transaction description (not pure noise / numbers / row indices)
  static bool isValidDescription(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 2) return false;
    if (_isPureNoiseOrTime(trimmed)) return false;
    // Must contain at least 2 letters
    if (!RegExp(r'[a-zA-Z].*[a-zA-Z]').hasMatch(trimmed)) return false;
    // Must not be pure row indices or OCR equals like "06=" or "05 ☰"
    if (RegExp(
      r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return false;
    }
    return true;
  }

  /// Detect if a string is purely time, date, status-bar, row index, or OCR delimiter noise (e.g. "06=", "05", "10==13 am", "10:13 AM", "02≡55 pm", "5G 100%")
  static bool _isPureNoiseOrTime(String s) {
    final trimmed = s.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();

    // Check time patterns with standard or OCR-garbled delimiters (10:13 AM, 10==13 am, 02≡55 pm, 10.13 am, 10-13-am)
    // Also handles space-separated time after OCR glyph replacement (02 55 pm)
    if (RegExp(
      r'^\d{1,2}\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2}(?:\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?$',
      caseSensitive: false,
    ).hasMatch(lower)) {
      return true;
    }
    // Check standalone numbers, row numbers with delimiters like 06=, 05, 06-, 1., 01
    if (RegExp(
      r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*$',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return true;
    }
    if (RegExp(
      r'^(?:am|pm|hrs|\d{1,3}%|5g|4g|3g|lte|volte|wifi)$',
      caseSensitive: false,
    ).hasMatch(lower)) {
      return true;
    }
    if (RegExp(
      r'^(?:\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}|\d{4}[/\-.]\d{1,2}[/\-.]\d{1,2})$',
    ).hasMatch(lower)) {
      return true;
    }
    if (RegExp(r'^[^a-zA-Z0-9]+$').hasMatch(trimmed)) {
      return true;
    }
    // If it has fewer than 2 letters (e.g. "06=", "05", "X")
    if (!RegExp(r'[a-zA-Z].*[a-zA-Z]').hasMatch(trimmed)) {
      return true;
    }
    return false;
  }

  static String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          if (word.length == 1) return word.toUpperCase();
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  /// Clean raw bank/UPI transaction strings to extract the core merchant/payee name
  static String normalizeMerchant(String raw) {
    if (raw.isEmpty) return raw;
    String clean = raw;

    // 0. Remove table row serial numbers, line numbers (e.g., "01", "06", "06=", "05 ☰", "1.", "12 |", "06 =")
    clean = clean.replaceAll(
      RegExp(r'^\s*0*\d{1,3}\s*[:=.\-_|~]*\s*', caseSensitive: false),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(r'\b0*\d{1,3}\s*[:=.\-_|~]{1,3}\s*', caseSensitive: false),
      ' ',
    );

    // 0b. Remove OCR table border symbols, horizontal lines, hamburger menu icons
    clean = clean.replaceAll(RegExp(r'[☰≡―—–❚●▪■□▲▼►◄◆◇*#=_~|\\^/]+'), ' ');

    // 1. Remove timestamps with normal or OCR-garbled delimiters (e.g., "10:13 AM", "10==13 am", "02≡55 pm", "10.13 am")
    clean = clean.replaceAll(
      RegExp(
        r'\b\d{1,2}\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2}(?:\s*[:=.\-_~☰≡―—–]{0,3}\s*\d{2})?\s*(?:am|pm|hrs|hours)?\b',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(r'\b(?:am|pm|hrs|a\.m\.|p\.m\.)\b', caseSensitive: false),
      ' ',
    );

    // 2. Remove device status bar noise (battery, network icons, speeds)
    clean = clean.replaceAll(RegExp(r'\b\d{1,3}%\b'), ' ');
    clean = clean.replaceAll(
      RegExp(
        r'\b(?:5G|4G|3G|2G|LTE|VoLTE|WiFi|Wi-Fi|Kb/s|Mb/s|Gb/s|KB/s|MB/s|GB/s|kbps|mbps)\b',
        caseSensitive: false,
      ),
      ' ',
    );

    // 3. Remove dates
    clean = clean.replaceAll(
      RegExp(
        r'\b\d{1,2}[\s\-\/.]+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?[\s\-\/.]*\d{2,4}\b',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(
        r'\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Sept|Oct|Nov|Dec)[a-z]*\.?\s+\d{1,2}[,.]?\s+\d{2,4}\b',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(r'\b\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}\b'),
      ' ',
    );

    // 4. Remove UPI / VPA prefixes & codes
    clean = clean.replaceAll(
      RegExp(
        r'(?:UPI|IMPS|NEFT|RTGS|POS|TXN|REF|DR|CR|CHQ|NACH|BIL|ONL|WDL|REV|FT|IB|INF|TRF|CMS)[/:\-\s=]+',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(
        r'\b(?:transfer\s+to|paid\s+to|payment\s+to|sent\s+to|received\s+from|from|to)\b',
        caseSensitive: false,
      ),
      ' ',
    );
    clean = clean.replaceAll(
      RegExp(r'@[a-zA-Z0-9.\-_]+'),
      '',
    ); // Strip @okhdfcbank, @paytm, @ybl
    clean = clean.replaceAll(
      RegExp(r'\b\d{6,}\b'),
      '',
    ); // Strip long ref numbers
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();

    return clean.isNotEmpty ? clean : raw.trim();
  }

  static const Map<String, List<String>> _categoryKeywords = {
    "Food & Dining": [
      "swiggy",
      "zomato",
      "restaurant",
      "cafe",
      "food",
      "dining",
      "lunch",
      "dinner",
      "breakfast",
      "biryani",
      "pizza",
      "burger",
      "chai",
      "coffee",
      "tea",
      "snacks",
      "mess",
      "canteen",
      "dhaba",
      "hotel",
      "eatsure",
      "dominos",
      "kfc",
      "mcdonalds",
      "subway",
      "haldiram",
      "barbeque",
      "freshmen",
      "behrouz",
      "starbucks",
      "burger king",
      "pizza hut",
      "bistro",
      "diner",
      "coffee day",
      "ccd",
      "tim hortons",
      "taco bell",
      "oven story",
      "faasos",
      "box8",
      "wow momo",
      "deccan fast food center",
      "deccan fast food",
      "deccan",
      "bakery",
      "sweet",
      "mithai",
      "juice",
      "shake",
      "shawarma",
      "bar",
      "pub",
      "brewery",
      "eatery",
      "kitchen",
      "rasoi",
      "bhojanalaya",
    ],
    "Groceries": [
      "bigbasket",
      "grofers",
      "blinkit",
      "zepto",
      "dmart",
      "reliance fresh",
      "more megastore",
      "grocery",
      "groceries",
      "vegetables",
      "fruits",
      "kirana",
      "supermarket",
      "super market",
      "provision",
      "ration",
      "jiomart",
      "amazon fresh",
      "nature's basket",
      "spencer's",
      "daily needs",
      "milk",
      "dairy",
      "meat",
      "fish",
      "amul",
      "mother dairy",
      "country delight",
      "bb instant",
      "superstore",
      "hypercity",
      "instamart",
    ],
    "Transportation": [
      "uber",
      "ola",
      "rapido",
      "metro",
      "bus",
      "railway",
      "irctc",
      "petrol",
      "diesel",
      "fuel",
      "parking",
      "toll",
      "fastag",
      "auto",
      "cab",
      "taxi",
      "flight",
      "air",
      "indigo",
      "spicejet",
      "vistara",
      "air india",
      "redbus",
      "makemytrip",
      "cleartrip",
      "goibibo",
      "yatra",
      "ixigo",
      "blusmart",
      "blue smart",
      "indriver",
      "rly",
      "rail",
      "shell",
      "hpcl",
      "bpcl",
      "ioc",
      "indian oil",
      "bharat petroleum",
      "cng",
      "ev charging",
      "ather",
    ],
    "Shopping": [
      "amazon",
      "flipkart",
      "myntra",
      "ajio",
      "nykaa",
      "meesho",
      "snapdeal",
      "shopclues",
      "paytm mall",
      "tata cliq",
      "lifestyle",
      "westside",
      "pantaloons",
      "max",
      "h&m",
      "zara",
      "uniqlo",
      "decathlon",
      "croma",
      "reliance digital",
      "trends",
      "zudio",
      "nike",
      "adidas",
      "puma",
      "skechers",
      "levi's",
      "marks & spencer",
      "vijay sales",
      "poorvika",
      "sangeetha",
      "lenskart",
      "titan",
      "fastrack",
      "bata",
    ],
    "Entertainment": [
      "netflix",
      "prime video",
      "hotstar",
      "disney",
      "youtube",
      "spotify",
      "gaana",
      "jio saavn",
      "pvr",
      "inox",
      "bookmyshow",
      "cinema",
      "movie",
      "games",
      "pubg",
      "dream11",
      "fantasy",
      "subscription",
      "ott",
      "cinepolis",
      "apple music",
      "audible",
      "sony liv",
      "zee5",
      "gaming",
      "steam",
      "playstation",
      "xbox",
      "theatre",
      "amusement",
    ],
    "Utilities": [
      "electricity",
      "water",
      "gas",
      "broadband",
      "internet",
      "wifi",
      "jio",
      "airtel",
      "vi",
      "vodafone",
      "bsnl",
      "act fibernet",
      "tata sky",
      "dish tv",
      "dth",
      "mobile recharge",
      "postpaid",
      "prepaid",
      "phone bill",
      "bescom",
      "bwssb",
      "mahavitaran",
      "adani",
      "torrent power",
      "billdesk",
      "razorpay",
      "jio digital life",
      "jio digital",
      "cylinder",
      "indane",
      "hp gas",
      "bharat gas",
    ],
    "Healthcare": [
      "hospital",
      "clinic",
      "doctor",
      "pharma",
      "pharmacy",
      "medicine",
      "apollo",
      "medplus",
      "netmeds",
      "1mg",
      "pharmeasy",
      "tata 1mg",
      "diagnostic",
      "lab",
      "pathology",
      "consultation",
      "health",
      "medical",
      "dental",
      "eye",
      "practo",
      "cult.fit",
      "gym",
      "fitness",
      "dentist",
      "scan",
      "mri",
      "blood test",
    ],
    "Education": [
      "school",
      "college",
      "university",
      "course",
      "udemy",
      "coursera",
      "unacademy",
      "byju",
      "vedantu",
      "books",
      "stationery",
      "tuition",
      "coaching",
      "exam",
      "fees",
      "library",
      "kindle",
      "skillshare",
      "allen",
      "fiitjee",
      "class",
    ],
    "Investment": [
      "mutual fund",
      "sip",
      "zerodha",
      "groww",
      "upstox",
      "angel",
      "stocks",
      "shares",
      "trading",
      "demat",
      "nse",
      "bse",
      "investment",
      "fd",
      "fixed deposit",
      "ppf",
      "nps",
      "bonds",
      "gold",
      "sovereign",
      "smallcase",
      "kuvera",
      "indmoney",
      "coin",
      "kite",
      "etmoney",
    ],
    "Insurance": [
      "insurance",
      "lic",
      "hdfc life",
      "icici pru",
      "max life",
      "term",
      "health insurance",
      "motor insurance",
      "policy",
      "premium",
      "policybazaar",
      "digit",
      "acko",
      "navi",
      "star health",
      "care health",
    ],
    "EMI & Loans": [
      "emi",
      "loan",
      "installment",
      "credit card bill",
      "credit card payment",
      "card payment",
      "billdesk ccard",
      "hdfc loan",
      "sbi loan",
      "icici loan",
      "home loan",
      "car loan",
      "personal loan",
      "education loan",
      "gold loan",
      "bajaj finserv",
      "bajaj finance",
      "bnpl",
      "simpl",
      "lazypay",
      "kreditbee",
      "moneyview",
      "paylater",
      "zestmoney",
      "earlysalary",
      "stashfin",
    ],
    "Salary & Income": [
      "salary",
      "salary credited",
      "wages",
      "income",
      "payroll",
      "stipend",
      "inward remittance",
      "payment received",
      "freelance",
      "bonus",
      "incentive",
      "commission",
      "refund",
      "interest credited",
      "dividend credited",
      "dividend",
      "interest received",
      "cashback",
    ],
    "Transfer": [
      "self transfer",
      "fund transfer",
      "account transfer",
      "transferred to",
      "transfer to",
      "sent to",
      "p2p transfer",
      "money transfer",
      "wallet transfer",
      "wire transfer",
      "internal transfer",
      "own account",
    ],
    "Rent & Housing": [
      "rent",
      "house rent",
      "pg",
      "hostel",
      "accommodation",
      "maintenance",
      "society",
      "apartment",
      "flat",
      "deposit",
      "caution",
      "nobroker",
      "housing",
    ],
    "Personal Care": [
      "salon",
      "spa",
      "parlour",
      "haircut",
      "beauty",
      "cosmetics",
      "skincare",
      "grooming",
      "urban company",
      "looks",
      "javed habib",
      "barber",
      "massage",
    ],
    "Subscriptions": [
      "netflix",
      "spotify",
      "hotstar",
      "prime",
      "youtube premium",
      "subscription",
      "renewal",
      "recurring",
    ],
  };

  /// Get list of all supported categories
  static List<String> get categories => _categoryKeywords.keys.toList();

  static final Map<String, RegExp> _regexCache = {};

  /// Categorize transaction based on description
  static String categorize(String description) {
    if (description.isEmpty) return otherParams;

    final clean = normalizeMerchant(description).toLowerCase();

    // 1. Check custom user override rules first
    for (final entry in _customRules.entries) {
      if (clean.contains(entry.key)) {
        return entry.value;
      }
    }

    final descLower = description.toLowerCase();

    // If description itself is literally "transfer", return Transfer
    if (clean == 'transfer' || descLower == 'transfer') {
      return 'Transfer';
    }

    // 2. Exact keyword matching
    for (final entry in _categoryKeywords.entries) {
      final category = entry.key;
      final keywords = entry.value;

      for (final keyword in keywords) {
        if (keyword.length >= 4 || keyword.contains(' ')) {
          if (descLower.contains(keyword) || clean.contains(keyword)) {
            return category;
          }
        } else {
          final regex = _regexCache.putIfAbsent(
            keyword,
            () => RegExp('\\b${RegExp.escape(keyword)}\\b'),
          );
          if (regex.hasMatch(descLower) || regex.hasMatch(clean)) {
            return category;
          }
        }
      }
    }

    return otherParams;
  }

  /// Get icon for category
  static IconData getIcon(String category) {
    switch (category) {
      case "Food & Dining":
        return Icons.fastfood_rounded;
      case "Groceries":
        return Icons.shopping_cart_rounded;
      case "Transportation":
        return Icons.commute_rounded;
      case "Shopping":
        return Icons.local_mall_rounded;
      case "Entertainment":
        return Icons.local_play_rounded;
      case "Utilities":
        return Icons.bolt_rounded;
      case "Healthcare":
        return Icons.medical_information_rounded;
      case "Education":
        return Icons.school_rounded;
      case "Investment":
        return Icons.insights_rounded;
      case "Insurance":
        return Icons.verified_user_rounded;
      case "EMI & Loans":
        return Icons.account_balance_rounded;
      case "Salary & Income":
        return Icons.payments_rounded;
      case "Transfer":
        return Icons.swap_horizontal_circle_rounded;
      case "Rent & Housing":
        return Icons.home_work_rounded;
      case "Personal Care":
        return Icons.spa_rounded;
      default:
        return Icons.category_rounded;
    }
  }

  /// Get color for category
  static Color getColor(String category) {
    return Categories.getColor(category);
  }
}
