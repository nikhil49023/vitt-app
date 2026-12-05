# VITT: personal finance app for Android

VITT is a privacy-first expense tracker for India, built by me as a solo project in Flutter and Dart.
It logs transactions from bank and UPI notifications (no SMS permission), keeps data in an encrypted
on-device database, and includes an AI coach that runs a small language model on the phone.

**Download:** [VITT v3.0.0 APK](https://github.com/nikhil49023/vitt-app/releases/latest) (Android, arm64, ~160 MB)

> The source code lives in a private repository. This repo hosts releases and a technical overview.
> Happy to walk through the code on a call.

## What it does

- **Auto expense logging:** reads banking/UPI notifications to record transactions; never requests `READ_SMS`
- **Budgets and goals:** category envelope budgets, savings goals, cashflow runway
- **Calculators:** SIP, step-up SIP, loan EMI, FD/RD
- **Split and khata:** group bill splits and personal IOUs
- **Receipt OCR:** Google ML Kit text recognition
- **On-device AI coach:** a small LLM runs locally, so financial data is not sent to a server

## How it is built

| Layer | Choice |
|---|---|
| App | Flutter 3.32, Dart 3.8 |
| Storage | SQLite via `sqflite_sqlcipher` (AES-256 encrypted) |
| Auth | `local_auth` biometric unlock, `flutter_secure_storage` |
| On-device AI | LiteRT-LM model runtime; local embeddings through a Rust FFI vector index |
| OCR | Google ML Kit |
| Charts / PDF | `fl_chart`, Syncfusion PDF export |
| Crash reporting | Firebase Crashlytics |

## Status

v3.0.0 is the current release, distributed as a direct APK. Privacy policy and terms are published at
[vitt-privacy](https://nikhil49023.github.io/vitt-privacy/) and [vitt-legal](https://nikhil49023.github.io/vitt-legal/).

Not financial advice; VITT is a tracking and education tool.
