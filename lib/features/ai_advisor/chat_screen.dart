import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../main.dart' show authService, themeModeNotifier, MainNavigationShell;
import '../../core/theme/vitt_theme.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/sovereign_theme.dart';
import '../../core/services/data_service.dart';
import '../../core/services/ai_agent_service.dart';
import '../../core/services/local_ai_service.dart';
import '../../core/services/database_helper.dart';

/// Professional AI Chat Screen - Clean Formal Design
/// Deep black dark mode with sharp accent colors
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _hfTokenController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  
  static const String _sebiDisclaimerKey = 'sebi_disclaimer_last_shown';
  static const Duration _sebiDisclaimerInterval = Duration(days: 365);

  // Per-session message limit tracking
  static int _userMessageCount = 0;
  static bool _contextCleared = false;
  
  // Chat History & Persistence State
  int? _activeSessionId;
  final List<ChatMessage> _messages = [];
  List<Map<String, dynamic>> _chatSessions = [];
  bool _loadingSessions = false;
  
  bool _isLoading = false;
  String? _executingToolName;
  bool _isDeepThinking = false;
  final Map<int, List<bool>> _checklistStates = {};

  // Streaming rebuild isolation — only the active bubble rebuilds, not the whole screen
  final ValueNotifier<String> _streamingTextNotifier = ValueNotifier('');
  final ValueNotifier<String?> _streamingThinkingNotifier = ValueNotifier(null);
  final ValueNotifier<bool> _streamingActiveNotifier = ValueNotifier(false);

  // Model Download States
  bool _modelFilePresent = false;
  bool _hardwareSupported = true;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _downloadError;
  
  // Custom model settings
  final String _selectedBackend = 'GPU'; // CPU or GPU
  final int _selectedMaxTokens = 256; // 256 or 512
  
  int get estimatedTokenUsage {
    int words = 0;
    for (final msg in _messages) {
      words += (msg.text.split(RegExp(r'\s+')).length);
    }
    return (words * 1.33).round();
  }
  
  // Check if user has sent at least one message (hide chips after first message)
  bool get _hasUserSentMessage => _messages.any((m) => m.isUser);

  /// Max messages per session based on device TPS tier
  int get _maxMessagesPerSession {
    final tps = localAIService.evaluatedTps;
    if (tps > 15) return 20;  // High-performance device
    if (tps > 5) return 10;   // Mid-range device
    return 5;                  // Low-end device
  }

  int get remainingMessages => _maxMessagesPerSession - _userMessageCount;

  @override
  void initState() {
    super.initState();
    _checkHardwareSupport();
    _checkModelStatus();
    _loadSessions();
    if (_messages.isEmpty) {
      _addWelcomeMessage();
    }
    _checkSebiDisclaimer();
  }

  Future<void> _checkSebiDisclaimer() async {
    final prefs = await SharedPreferences.getInstance();
    final lastShown = prefs.getInt(_sebiDisclaimerKey) ?? 0;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastShown;
    if (lastShown == 0 || elapsed > _sebiDisclaimerInterval.inMilliseconds) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showSebiDisclaimerDialog();
        });
      }
    }
  }

  Future<void> _checkHardwareSupport() async {
    try {
      const channel = MethodChannel('com.vitt/aicore');
      final result = await channel.invokeMethod<Map<dynamic, dynamic>>('checkDeviceHardwareSupport');
      if (result != null && mounted) {
        setState(() {
          _hardwareSupported = result['isSupported'] as bool? ?? false;
        });
      }
    } catch (e) {
      debugPrint('[ChatScreen] Error checking hardware support: $e');
    }
  }

  Future<void> _checkModelStatus() async {
    try {
      final present = await localAIService.isModelFilePresent();
      if (present) {
        await aiAgentService.initialize(
          preferredBackend: _selectedBackend,
          maxTokens: _selectedMaxTokens,
        );
        await localAIService.evaluateTokenGenerationSpeed();
      }
      if (mounted) {
        setState(() {
          _modelFilePresent = present;
        });
      }
    } catch (e) {
      debugPrint('[ChatScreen] Error checking model status: $e');
      if (mounted) {
        setState(() {
          _modelFilePresent = false;
        });
      }
    }
  }

  Future<void> _startModelDownload() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadError = null;
    });

    try {
      localAIService.downloadModel().listen(
        (progress) {
          if (mounted) {
            setState(() {
              _downloadProgress = progress;
            });
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() {
              _isDownloading = false;
              _downloadError = error.toString();
            });
          }
        },
        onDone: () async {
          await aiAgentService.initialize(
            preferredBackend: _selectedBackend,
            maxTokens: _selectedMaxTokens,
          );
          final tps = await localAIService.evaluateTokenGenerationSpeed();
          if (mounted) {
            setState(() {
              _isDownloading = false;
              _modelFilePresent = true;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Model loaded successfully! Generation speed: ${tps.toStringAsFixed(1)} tokens/sec.'),
                backgroundColor: Colors.green,
              ),
            );
          }
        },
        cancelOnError: true,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDownloading = false;
          _downloadError = e.toString();
        });
      }
    }
  }

  Widget _buildModelDownloaderUI(ThemeData theme, bool isDark) {
    return Container(
      color: SovereignTheme.parchment,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 16),
            // Icon
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [SovereignTheme.deepForest, SovereignTheme.deepForest.withValues(alpha: 0.7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: SovereignTheme.deepForest.withValues(alpha: 0.2),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.psychology_rounded,
                color: Colors.white,
                size: 34,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              "AI Assistant Setup",
              style: SovereignTheme.displaySerif(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: SovereignTheme.deepForest,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                "Download an on-device AI assistant for private, offline financial insights. All answers and data stay 100% on your phone.",
                style: SovereignTheme.bodySans(
                  fontSize: 14,
                  color: SovereignTheme.driftwood,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 28),

            // Section header
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Select AI Assistant",
                style: SovereignTheme.bodySans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: SovereignTheme.charcoal,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Model cards
            ...localAIService.supportedModels.map((model) {
              final isSelected = localAIService.selectedModel.id == model.id;
              final modelSizeGb = (model.sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1);
              final modelSizeMb = (model.sizeBytes / (1024 * 1024)).toStringAsFixed(0);
              final sizeLabel = model.sizeBytes >= 1073741824 ? '$modelSizeGb GB' : '$modelSizeMb MB';

              // Determine tag for each model
              String? tagLabel;
              Color? tagColor;
              IconData? tagIcon;
              if (model.id == 'gemma_4_e2b') {
                tagLabel = 'Best for most phones';
                tagColor = const Color(0xFF2E7D32);
                tagIcon = Icons.verified_rounded;
              } else if (model.id == 'qwen3_4b') {
                tagLabel = 'Smartest';
                tagColor = const Color(0xFF1565C0);
                tagIcon = Icons.auto_awesome_rounded;
              } else if (model.id == 'smollm2_360m') {
                tagLabel = 'Lightest';
                tagColor = const Color(0xFF6A1B9A);
                tagIcon = Icons.bolt_rounded;
              }

              return FutureBuilder<bool>(
                future: localAIService.isModelFilePresent(modelId: model.id),
                builder: (context, snapshot) {
                  final isDownloaded = snapshot.data == true;

                  return GestureDetector(
                    onTap: _isDownloading ? null : () async {
                      await localAIService.selectModel(model.id);
                      await _checkModelStatus();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? SovereignTheme.deepForest.withValues(alpha: 0.06)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? SovereignTheme.deepForest
                              : SovereignTheme.borderWarm.withValues(alpha: 0.5),
                          width: isSelected ? 2.0 : 1.0,
                        ),
                        boxShadow: isSelected ? [
                          BoxShadow(
                            color: SovereignTheme.deepForest.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 3),
                          ),
                        ] : [],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Radio indicator
                              Container(
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isSelected
                                      ? SovereignTheme.deepForest
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isSelected
                                        ? SovereignTheme.deepForest
                                        : Colors.grey.shade400,
                                    width: 2,
                                  ),
                                ),
                                child: isSelected
                                    ? const Icon(Icons.check, color: Colors.white, size: 14)
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      model.name,
                                      style: SovereignTheme.bodySans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: SovereignTheme.deepForest,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      model.description,
                                      style: SovereignTheme.bodySans(
                                        fontSize: 12,
                                        color: SovereignTheme.driftwood,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    sizeLabel,
                                    style: SovereignTheme.bodySans(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: SovereignTheme.charcoal,
                                    ),
                                  ),
                                  if (isDownloaded)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2E7D32).withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '✓ Ready',
                                          style: SovereignTheme.bodySans(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF2E7D32),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Tag + Delete row
                          Row(
                            children: [
                              if (tagLabel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: tagColor!.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(tagIcon, size: 13, color: tagColor),
                                      const SizedBox(width: 4),
                                      Text(
                                        tagLabel,
                                        style: SovereignTheme.bodySans(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: tagColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const Spacer(),
                              if (isDownloaded)
                                GestureDetector(
                                  onTap: () => _confirmDeleteModel(model),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.delete_outline_rounded, size: 14, color: Colors.red.shade600),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Delete',
                                          style: SovereignTheme.bodySans(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.red.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }),

            const SizedBox(height: 8),

            // Info cards
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: SovereignTheme.borderWarm.withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  _buildInfoRow(Icons.cloud_download_outlined, 'Size',
                    '${(localAIService.selectedModel.sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB download', isDark),
                  Divider(height: 20, color: SovereignTheme.borderWarm.withValues(alpha: 0.3)),
                  _buildInfoRow(Icons.phone_android_rounded, 'Privacy', 'Runs 100% on your phone', isDark),
                  Divider(height: 20, color: SovereignTheme.borderWarm.withValues(alpha: 0.3)),
                  _buildInfoRow(Icons.wifi_rounded, 'Tip', 'Wi-Fi recommended for download', isDark),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ─── Download / Progress / Error / Unsupported states ───
            if (_isDownloading) ...[
              // Active download progress
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: SovereignTheme.deepForest.withValues(alpha: 0.15)),
                  boxShadow: [
                    BoxShadow(
                      color: SovereignTheme.deepForest.withValues(alpha: 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Big percentage
                    Text(
                      '${(_downloadProgress * 100).toInt()}%',
                      style: SovereignTheme.displaySerif(
                        fontSize: 44,
                        fontWeight: FontWeight.bold,
                        color: SovereignTheme.deepForest,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Downloading AI...',
                      style: SovereignTheme.bodySans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: SovereignTheme.charcoal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${(localAIService.selectedModel.sizeBytes * _downloadProgress / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB of ${(localAIService.selectedModel.sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB',
                      style: SovereignTheme.bodySans(
                        fontSize: 12,
                        color: SovereignTheme.driftwood,
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Thick progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: _downloadProgress > 0 ? _downloadProgress : null,
                        minHeight: 12,
                        backgroundColor: SovereignTheme.borderWarm.withValues(alpha: 0.25),
                        valueColor: const AlwaysStoppedAnimation<Color>(SovereignTheme.deepForest),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 14, color: SovereignTheme.driftwood),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'You can keep using the app while this downloads.',
                            style: SovereignTheme.bodySans(fontSize: 11, color: SovereignTheme.driftwood),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else if (_downloadError != null) ...[
              // Error state
              Builder(
                builder: (context) {
                  final isAuthError = _downloadError!.contains('401') ||
                      _downloadError!.toLowerCase().contains('unauthorized') ||
                      _downloadError!.toLowerCase().contains('authentication');

                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(isAuthError ? Icons.lock_outline : Icons.error_outline_rounded,
                                color: Colors.red.shade600, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                isAuthError
                                    ? 'Login needed for this model'
                                    : 'Download failed. Please try again.',
                                style: SovereignTheme.bodySans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.red.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (isAuthError) ...[
                          const SizedBox(height: 12),
                          Text(
                            'This AI model needs a Hugging Face account. Accept the license on their site, then paste your token here:',
                            style: SovereignTheme.bodySans(fontSize: 12, color: SovereignTheme.driftwood, height: 1.4),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: TextField(
                              controller: _hfTokenController,
                              obscureText: true,
                              style: SovereignTheme.bodySans(fontSize: 14, color: SovereignTheme.deepForest),
                              decoration: InputDecoration(
                                hintText: 'Paste token here (hf_...)',
                                hintStyle: SovereignTheme.bodySans(fontSize: 13, color: Colors.grey.shade400),
                                prefixIcon: Icon(Icons.key_outlined, color: Colors.grey.shade500, size: 18),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => setState(() => _downloadError = null),
                              child: Text('Cancel', style: SovereignTheme.bodySans(color: Colors.grey.shade600)),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () async {
                                if (isAuthError) {
                                  final token = _hfTokenController.text.trim();
                                  if (token.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Please enter a valid token.'), backgroundColor: Colors.redAccent),
                                    );
                                    return;
                                  }
                                  final prefs = await SharedPreferences.getInstance();
                                  await prefs.setString('hf_api_token', token);
                                }
                                _startModelDownload();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              ),
                              child: Text(isAuthError ? 'Save & Retry' : 'Try Again'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ] else if (!_hardwareSupported) ...[
              // Hardware unsupported
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.memory_rounded, color: Colors.orange.shade700, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "Your phone doesn't have enough memory for AI features, but everything else works great!",
                            style: SovereignTheme.bodySans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.orange.shade800,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ] else ...[
              // Download button
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _startModelDownload,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: SovereignTheme.deepForest,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.download_rounded, size: 20),
                      const SizedBox(width: 10),
                      Text(
                        'Download & Set Up',
                        style: SovereignTheme.bodySans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteModel(LocalModel model) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove AI brain?'),
        content: const Text('This will free up storage space. You can download it again anytime.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Keep it', style: TextStyle(color: Colors.grey.shade600)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final success = await localAIService.deleteModel(modelId: model.id);
              if (success) {
                await _checkModelStatus();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${model.name} removed successfully.'),
                      backgroundColor: SovereignTheme.deepForest,
                    ),
                  );
                }
              }
            },
            child: Text('Delete', style: TextStyle(color: Colors.red.shade600, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String title, String value, bool isDark) {
    return Row(
      children: [
        Icon(
          icon,
          color: isDark ? VittColors.cyanGlow : VittColors.primary,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: isDark ? VittColors.jadeShadow : VittColors.textSecondary,
              fontSize: 14,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: isDark ? VittColors.pureFrost : VittColors.deepForest,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  void _addWelcomeMessage() {
    _messages.add(
      ChatMessage(
        text: """**Welcome to VITT AI Assistant 💰**

I'm your personal AI financial planner — helping you build wealth, track spending, and grow your money smartly.

I can help you:
• **Track & Optimize Spending** — categorize expenses, find savings
• **Build Wealth** — investment plans, SIP strategies, goal-based saving
• **Tax Planning & Deductions** — Old vs New regime optimization and tax deductions
• **Budgets & Goals** — smart budgets, emergency fund, debt payoff plans
• **Financial Health** — credit score tips, insurance, and net worth tracking

_Tell me your financial goal or ask anything about money — let's grow your wealth!_""",
        isUser: false,
        timestamp: DateTime.now(),
      ),
    );
  }

  void _showSebiDisclaimerDialog() {
    if (!mounted) return;
    _persistSebiDisclaimerShown();
  }

  Future<void> _persistSebiDisclaimerShown() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_sebiDisclaimerKey, DateTime.now().millisecondsSinceEpoch);
    if (!mounted) return;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDarkRaised : AppColors.surfaceLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: AppColors.warning.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.amber,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Regulatory Notice',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AI Assistant & SEBI Compliance',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Vitt acts strictly as a financial ledger tracking and educational analytics utility.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Important Disclaimer: I am an AI engine, not a SEBI-registered investment adviser. My responses are based on your transaction history and general wealth-planning principles. All AI processing runs entirely on-device via LiteRT-LM. Please consult a SEBI-registered professional for critical decisions.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? Colors.amber[200] : Colors.amber[900],
                    height: 1.4,
                    fontSize: 11.5,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                backgroundColor: theme.colorScheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Understood & Continue',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _hfTokenController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _streamingTextNotifier.dispose();
    _streamingThinkingNotifier.dispose();
    _streamingActiveNotifier.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    // Check per-session message limit
    if (_userMessageCount >= _maxMessagesPerSession) {
      _showSessionLimitDialog();
      return;
    }
    _userMessageCount++;

    // Ensure session exists
    if (_activeSessionId == null) {
      final title = text.length > 25 ? '${text.substring(0, 22)}...' : text;
      try {
        _activeSessionId = await databaseHelper.createChatSession(title);
        _loadSessions(); // Reload sessions in background
      } catch (e) {
        debugPrint('[ChatScreen] Error creating chat session: $e');
      }
    }

    final timestamp = DateTime.now();

    // Save user message to database
    if (_activeSessionId != null) {
      try {
        await databaseHelper.insertChatMessage(_activeSessionId!, {
          'role': 'user',
          'content': text,
          'timestamp': timestamp.toIso8601String(),
        });
      } catch (e) {
        debugPrint('[ChatScreen] Error inserting user message: $e');
      }
    }

    setState(() {
      // Insert at index 0 for reversed list (newest first)
      _messages.insert(0,
        ChatMessage(
          text: text,
          isUser: true,
          timestamp: timestamp,
        ),
      );
      _isLoading = true;
    });

    _messageController.clear();
    // No scrollToBottom needed - reversed list auto-scrolls

    // Insert placeholder assistant message that will be updated incrementally
    final streamingMessage = ChatMessage(
      text: "",
      isUser: false,
      timestamp: DateTime.now(),
      isStreaming: true,
    );

    setState(() {
      _messages.insert(0, streamingMessage);
    });

    try {
      final userId = authService.currentUserId;

      // Build conversation history chronologically (oldest to newest), excluding the newly added user and streaming messages
      final List<Map<String, String>> history;
      if (_contextCleared) {
        // User chose 'Continue Without Context' — send no history to model
        history = [];
        _contextCleared = false;
      } else {
        history = _messages
            .skip(2)
            .toList()
            .reversed
            .map(
              (m) => {
                'role': m.isUser ? 'user' : 'assistant',
                'content': m.text,
              },
            )
            .toList();
      }

      // Build RAG context from relevant past chat messages
      String chatHistoryRag = "";
      if (_activeSessionId != null) {
        try {
          final relevantMsgs = await databaseHelper.searchRelevantChatMessages(_activeSessionId!, text);
          if (relevantMsgs.isNotEmpty) {
            final buffer = StringBuffer();
            for (final msg in relevantMsgs.reversed) {
              final roleName = msg['role'] == 'user' ? 'User' : 'Assistant';
              buffer.writeln("$roleName: ${msg['content']}");
            }
            chatHistoryRag = buffer.toString();
          }
        } catch (e) {
          debugPrint('[ChatScreen] Error fetching chat history RAG: $e');
        }
      }

      // Get context from data service
      final contextStr = await dataService.getAiContext(userId);
      final Map<String, dynamic> context = {
        'financial_context': contextStr,
        'chat_history_rag': chatHistoryRag,
      };

      // Use AIAgentService (handles platform-specific routing)
      final agentResponse = await aiAgentService.chat(
        text,
        conversationHistory: history,
        userContext: context,
        userId: userId,
        isDeepThinking: _isDeepThinking,
        onToolCall: (toolName) {
          if (mounted) {
            setState(() {
              _executingToolName = toolName;
            });
          }
        },
        onProgress: (chunk, {thinking, bool isFinal = false}) {
          if (mounted) {
            // Update notifiers instead of setState — only the streaming bubble rebuilds
            _streamingTextNotifier.value = chunk;
            _streamingThinkingNotifier.value = thinking;
            _streamingActiveNotifier.value = !isFinal;
            streamingMessage.thinking = thinking;
            if (chunk.isNotEmpty || (thinking != null && thinking.isNotEmpty)) {
              setState(() { _isLoading = false; });
            }
          }
        },
      );

      if (mounted) {
        final finalThinking = _streamingThinkingNotifier.value ?? streamingMessage.thinking;
        // Reset streaming notifiers
        _streamingActiveNotifier.value = false;
        _streamingTextNotifier.value = '';
        _streamingThinkingNotifier.value = null;
        setState(() {
          _executingToolName = null;
          streamingMessage.text = agentResponse.response;
          streamingMessage.isStreaming = false;
          // Keep the thinking block visible!
          streamingMessage.thinking = finalThinking;
          streamingMessage.actionType = agentResponse.actionType;
          streamingMessage.actionData = agentResponse.actionData;
          streamingMessage.needsConfirmation = agentResponse.needsConfirmation;
          streamingMessage.isError = agentResponse.error != null;
          _isLoading = false;
        });

        // Save assistant response to database
        if (_activeSessionId != null) {
          try {
            await databaseHelper.insertChatMessage(_activeSessionId!, {
              'role': 'model',
              'content': agentResponse.response,
              'timestamp': DateTime.now().toIso8601String(),
              'action_type': agentResponse.actionType,
              'action_data': agentResponse.actionData,
              'is_error': agentResponse.error != null ? 1 : 0,
              'thinking': finalThinking,
            });
          } catch (e) {
            debugPrint('[ChatScreen] Error inserting bot response: $e');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        _streamingActiveNotifier.value = false;
        _streamingTextNotifier.value = '';
        _streamingThinkingNotifier.value = null;
        setState(() {
          streamingMessage.text = "I'm having trouble connecting to my brain. Details: $e";
          streamingMessage.isStreaming = false;
          streamingMessage.isError = true;
          _isLoading = false;
          _executingToolName = null;
        });

        // Save error response to database
        if (_activeSessionId != null) {
          try {
            await databaseHelper.insertChatMessage(_activeSessionId!, {
              'role': 'model',
              'content': "I'm having trouble connecting to my brain. Details: $e",
              'timestamp': DateTime.now().toIso8601String(),
              'is_error': 1,
            });
          } catch (err) {
            debugPrint('[ChatScreen] Error inserting error response: $err');
          }
        }
      }
    }
  }


  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  double _parseAmount(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      String cleaned = value.trim().toLowerCase()
          .replaceAll(RegExp(r'[₹$€£¥\s]'), '')
          .replaceAll('rs', '')
          .replaceAll('inr', '');

      if (!cleaned.contains('.')) {
        final commaIndex = cleaned.lastIndexOf(',');
        if (commaIndex != -1 && commaIndex == cleaned.length - 3) {
          cleaned = cleaned.replaceRange(commaIndex, commaIndex + 1, '.');
        }
      }

      cleaned = cleaned.replaceAll(RegExp(r',(?!\d{2}$)'), '');
      cleaned = cleaned.replaceAll(',', '');

      return double.tryParse(cleaned) ?? 0.0;
    }
    return 0.0;
  }

  void _handleConfirm(
    String? actionType,
    Map<String, dynamic>? actionData,
  ) async {
    if (actionType == null || actionData == null) return;

    setState(() => _isLoading = true);

    try {
      final userId = authService.currentUserId;
      bool success = false;

      // Execute action based on type
      // Keys match Python's prepare_* functions in flutter_bridge.py
      switch (actionType) {
        case 'checklist':
          final approvedItems = actionData['approved_items'] as List<dynamic>? ?? [];
          int successCount = 0;
          for (final item in approvedItems) {
            final type = item['type']?.toString();
            final data = Map<String, dynamic>.from(item['data'] ?? {});
            
            bool itemSuccess = false;
            switch (type) {
              case 'create_budget':
                final category = data['category']?.toString() ?? 'Other';
                final result = await dataService.createBudget(
                  userId: userId,
                  name: data['name']?.toString() ?? category,
                  amount: _parseAmount(data['amount']),
                  category: category,
                  period: data['period']?.toString() ?? 'monthly',
                );
                itemSuccess = result != null;
                break;
              case 'create_savings_goal':
                final result = await dataService.createGoal(
                  userId: userId,
                  name: data['name']?.toString() ?? 'Goal',
                  targetAmount: _parseAmount(data['target_amount']),
                  deadline: data['deadline']?.toString(),
                );
                itemSuccess = result != null;
                break;
              case 'create_scheduled_payment':
                final result = await dataService.createScheduledPayment(
                  userId: userId,
                  name: data['name']?.toString() ?? 'Payment',
                  amount: _parseAmount(data['amount']),
                  category: data['category']?.toString() ?? 'Bills',
                  dueDate: data['due_date']?.toString() ?? data['dueDate']?.toString() ?? DateFormat('yyyy-MM-dd').format(DateTime.now().add(const Duration(days: 1))),
                  frequency: data['frequency']?.toString() ?? 'monthly',
                );
                itemSuccess = result != null;
                break;
              case 'add_transaction':
                final result = await dataService.createTransaction(
                  userId: userId,
                  description: data['description']?.toString() ?? 'Transaction',
                  amount: _parseAmount(data['amount']),
                  type: data['type']?.toString() ?? 'expense',
                  category: data['category']?.toString() ?? 'General',
                  date: data['date']?.toString(),
                );
                itemSuccess = result != null;
                break;
            }
            if (itemSuccess) successCount++;
          }
          success = successCount > 0;
          break;
        case 'create_budget':
          final category = actionData['category']?.toString() ?? 'Other';
          final result = await dataService.createBudget(
            userId: userId,
            name: actionData['name']?.toString() ?? category,
            amount: _parseAmount(actionData['amount']),
            category: category,
            period: actionData['period']?.toString() ?? 'monthly',
          );
          success = result != null;
          break;
        case 'create_savings_goal':
          final result = await dataService.createGoal(
            userId: userId,
            name: actionData['name']?.toString() ?? 'Goal',
            targetAmount: _parseAmount(actionData['target_amount']),
            deadline: actionData['deadline']?.toString(),
          );
          success = result != null;
          break;
        case 'create_scheduled_payment':
          final result = await dataService.createScheduledPayment(
            userId: userId,
            name: actionData['name']?.toString() ?? 'Payment',
            amount: _parseAmount(actionData['amount']),
            category: actionData['category']?.toString() ?? 'Bills',
            dueDate: actionData['due_date']?.toString() ?? actionData['dueDate']?.toString() ?? DateFormat('yyyy-MM-dd').format(DateTime.now().add(const Duration(days: 1))),
            frequency: actionData['frequency']?.toString() ?? 'monthly',
          );
          success = result != null;
          break;
        case 'add_transaction':
           final result = await dataService.createTransaction(
              userId: userId,
              description: actionData['description']?.toString() ?? 'Transaction',
              amount: _parseAmount(actionData['amount']),
              type: actionData['type']?.toString() ?? 'expense',
              category: actionData['category']?.toString() ?? 'General',
              date: actionData['date']?.toString(),
           );
           success = result != null;
           break;
        case 'navigation':
          final screen = actionData['screen']?.toString() ?? 'dashboard';
          int index = 0;
          switch (screen.toLowerCase()) {
            case 'dashboard':
            case 'home':
              index = 0;
              break;
            case 'finance':
            case 'transactions':
              index = 1;
              break;
            case 'ai':
            case 'chat':
              index = 2;
              break;
            case 'analysis':
              index = 3;
              break;
            case 'market':
            case 'education':
              index = 4;
              break;
            default:
              index = 0;
          }
          MainNavigationShell.switchTab(context, index);
          success = true;
          break;
        case 'haptic':
          final type = actionData['type']?.toString() ?? 'medium';
          switch (type.toLowerCase()) {
            case 'light':
              HapticFeedback.lightImpact();
              break;
            case 'heavy':
              HapticFeedback.heavyImpact();
              break;
            default:
              HapticFeedback.mediumImpact();
          }
          success = true;
          break;
        case 'set_theme':
          final themeStr = actionData['theme']?.toString() ?? 'system';
          if (themeStr.toLowerCase() == 'dark') {
            themeModeNotifier.value = ThemeMode.dark;
          } else if (themeStr.toLowerCase() == 'light') {
            themeModeNotifier.value = ThemeMode.light;
          } else {
            themeModeNotifier.value = ThemeMode.system;
          }
          success = true;
          break;
        default:
          success = true;
      }

      if (mounted) {
        setState(() {
          _messages.insert(0,
            ChatMessage(
              text: success
                  ? '✅ Done! I\'ve completed that for you.'
                  : '❌ Sorry, there was an issue completing that action.',
              isUser: false,
              timestamp: DateTime.now(),
            ),
          );
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages.insert(0,
            ChatMessage(
              text: '❌ Error: $e',
              isUser: false,
              timestamp: DateTime.now(),
              isError: true,
            ),
          );
          _isLoading = false;
        });
      }
    }
  }

  void _handleCancel() {
    setState(() {
      _messages.insert(0,
        ChatMessage(
          text: 'No problem. Let me know if you need anything else.',
          isUser: false,
          timestamp: DateTime.now(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Widget bodyContent = Column(
      children: [
        if (_isDownloading)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: (isDark ? VittColors.cyanGlow : VittColors.primary).withValues(alpha: 0.12),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    value: _downloadProgress > 0 ? _downloadProgress : null,
                    color: isDark ? VittColors.cyanGlow : VittColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Setting up Offline AI Assistant (${(_downloadProgress * 100).toInt()}%)... Quick smart replies are active!',
                    style: GoogleFonts.plusJakartaSans(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: _buildChatArea(theme, isDark)),
        _buildInputArea(theme, isDark),
      ],
    );

    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: isDark
          ? VittColors.black
          : VittColors.background,
      appBar: _buildAppBar(theme, isDark),
      drawer: _buildDrawer(theme, isDark),
      body: SafeArea(
        bottom: false,
        child: bodyContent,
      ),
    );
  }

  void _showModelManagementSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.85,
          decoration: BoxDecoration(
            color: isDark ? SovereignTheme.darkSurface : SovereignTheme.cardWhite,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          clipBehavior: Clip.antiAlias,
          child: _buildModelDownloaderUI(theme, isDark),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, bool isDark) {
    final accent = isDark ? VittColors.cobaltGlow : VittColors.primary;
    final statusColor = _isLoading
        ? VittColors.warning
        : VittColors.success;
    final statusText = _isLoading
        ? 'Thinking...'
        : (_modelFilePresent ? 'Private AI Ready' : 'On-Device AI Active');

    return AppBar(
      backgroundColor: isDark ? VittColors.black : VittColors.white,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      leading: Builder(
        builder: (context) {
          if (Navigator.canPop(context)) {
            return IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.pop(context),
            );
          } else {
            return IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
            );
          }
        },
      ),
      title: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _showModelManagementSheet,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Vitt AI',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            statusText,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          onPressed: _showModelManagementSheet,
          tooltip: 'AI Engine Settings',
          icon: const Icon(Icons.tune_rounded, size: 20),
        ),
        IconButton(
          onPressed: () {
            themeModeNotifier.value = isDark ? ThemeMode.light : ThemeMode.dark;
          },
          icon: Icon(
            isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            size: 20,
          ),
        ),
        IconButton(
          onPressed: () => _showClearDialog(),
          icon: const Icon(Icons.refresh_outlined, size: 20),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  void _showClearDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Chat'),
        content: const Text('Are you sure you want to clear the conversation?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(context);
              if (_activeSessionId != null) {
                await databaseHelper.clearChatMessages(_activeSessionId!);
              }
              if (!mounted) return;
              setState(() {
                _messages.clear();
                _addWelcomeMessage();
                _userMessageCount = 0;
                _contextCleared = false;
              });
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _showSessionLimitDialog() {
    if (!mounted) return;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? VittColors.cyanGlow : VittColors.primary;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDarkRaised : AppColors.surfaceLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: accentColor.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.timer_outlined,
                  color: accentColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Session Limit Reached',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'You\'ve sent $_maxMessagesPerSession messages this session.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'To keep your device running smoothly and maintain response speed, sessions are limited based on your hardware capability.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? VittColors.pureFrost.withValues(alpha: 0.7) : Colors.black54,
                    height: 1.4,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          actions: [
            // Continue Without Context
            OutlinedButton(
              onPressed: () {
                Navigator.pop(context);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() {
                      _contextCleared = true;
                      _userMessageCount = 0;
                    });
                  }
                });
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                side: BorderSide(color: accentColor.withValues(alpha: 0.4)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Continue Without Context',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  color: isDark ? VittColors.pureFrost : VittColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            // Start New Session
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() {
                      _messages.clear();
                      _addWelcomeMessage();
                      _userMessageCount = 0;
                      _contextCleared = false;
                    });
                  }
                });
              },
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 44),
                backgroundColor: accentColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text(
                'Start New Session',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        );
      },
    );
  }


  Widget _buildChatArea(ThemeData theme, bool isDark) {
    return ListView.builder(
      reverse: true, // Gemini-style: newest at bottom, auto-handles keyboard
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      itemCount: _messages.length + (_isLoading ? 1 : 0),
      itemBuilder: (context, index) {
        // In reversed list, index 0 is the newest (bottom)
        // Show thinking indicator at the very bottom (index 0) when loading
        if (index == 0 && _isLoading) {
          return _buildThinkingIndicator(isDark, theme);
        }
        // Adjust index for messages: skip 1 if loading (thinking indicator takes slot 0)
        final messageIndex = _isLoading ? index - 1 : index;
        if (messageIndex < 0 || messageIndex >= _messages.length) {
          return const SizedBox.shrink();
        }
        final msg = _messages[messageIndex];
        // Isolate streaming rebuilds: only the active streaming bubble uses ValueListenableBuilder
        if (msg.isStreaming && _streamingActiveNotifier.value) {
          return ValueListenableBuilder<String>(
            valueListenable: _streamingTextNotifier,
            builder: (context, text, _) {
              return ValueListenableBuilder<String?>(
                valueListenable: _streamingThinkingNotifier,
                builder: (context, thinking, _) {
                  // Create a snapshot with live data for rendering
                  final liveMsg = ChatMessage(
                    text: text.isNotEmpty ? text : msg.text,
                    isUser: false,
                    timestamp: msg.timestamp,
                    isStreaming: true,
                    thinking: thinking ?? msg.thinking,
                  );
                  return _buildMessageBubble(liveMsg, theme, isDark);
                },
              );
            },
          );
        }
        return _buildMessageBubble(msg, theme, isDark);
      },
    );
  }

  List<String> _getCheckpoints() {
    final tool = _executingToolName;
    if (tool == null) {
      return [
        'Activating local neural network...',
        'Analyzing recent cash flows...',
        'Synthesizing financial advisor response...',
      ];
    }
    
    if (tool.contains('spending') || tool.contains('subscription') || tool.contains('categorize') || tool.contains('statement')) {
      return [
        'Accessing local transaction ledger...',
        'Categorizing credit & debit patterns...',
        'Detecting trends and budget velocity...',
        'Generating transaction analytics...',
      ];
    }
    
    if (tool.contains('calculate') || tool.contains('project') || tool.contains('dscr') || tool.contains('run_')) {
      return [
        'Initializing math delegate engine...',
        'Parsing compound calculations...',
        'Computing amortization tables...',
        'Compiling projection metrics...',
      ];
    }

    if (tool.contains('create_') || tool.contains('add_transaction')) {
      return [
        'Accessing secure application state...',
        'Configuring variables & schemas...',
        'Orchestrating UI alerts and payment reminders...',
        'Syncing budget and goal thresholds...',
      ];
    }

    if (tool.contains('search')) {
      return [
        'Querying local index files...',
        'Filtering local data records...',
        'Formatting localized datasets...',
      ];
    }
    
    return [
      'Running action: $tool...',
      'Processing tool return code...',
      'Finalizing answer...',
    ];
  }

  Widget _buildThinkingIndicator(bool isDark, ThemeData theme) {
    final checkpoints = _getCheckpoints();
    
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isDark ? VittColors.blackCard : VittColors.surfaceLight,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(4),
            topRight: const Radius.circular(18),
            bottomLeft: const Radius.circular(18),
            bottomRight: const Radius.circular(18),
          ),
          border: Border.all(
            color: isDark ? VittColors.blackBorder : VittColors.border.withValues(alpha: 0.3),
            width: 0.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Pulsing dots
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildPulsingDot(0),
                const SizedBox(width: 5),
                _buildPulsingDot(1),
                const SizedBox(width: 5),
                _buildPulsingDot(2),
              ],
            ),
            const SizedBox(height: 10),
            // Single status line
            TweenAnimationBuilder<int>(
              duration: Duration(seconds: checkpoints.length * 3),
              tween: IntTween(begin: 0, end: checkpoints.length - 1),
              builder: (context, index, child) {
                final currentIndex = index.clamp(0, checkpoints.length - 1);
                return Text(
                  checkpoints[currentIndex],
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                    fontSize: 12,
                  ),
                ).animate(key: ValueKey(currentIndex))
                 .fadeIn(duration: 300.ms)
                 .slideX(begin: 0.03, end: 0, duration: 300.ms);
              },
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 200.ms);
  }

  Widget _buildPulsingDot(int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark ? VittColors.cobaltGlow : VittColors.primary;
    
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: accent,
        shape: BoxShape.circle,
      ),
    )
    .animate(onPlay: (c) => c.repeat())
    .scale(
      begin: const Offset(0.6, 0.6),
      end: const Offset(1.2, 1.2),
      delay: Duration(milliseconds: index * 200),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
    )
    .then()
    .scale(
      begin: const Offset(1.2, 1.2),
      end: const Offset(0.6, 0.6),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
    );
  }


  Widget _buildMessageBubble(
    ChatMessage message,
    ThemeData theme,
    bool isDark,
  ) {
    final isUser = message.isUser;
    final screenWidth = MediaQuery.of(context).size.width;
    final accent = isDark ? VittColors.cobaltGlow : VittColors.primary;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (screenWidth * (isUser ? 0.75 : 0.88)).clamp(100.0, 600.0)),
        child: Container(
        margin: const EdgeInsets.only(bottom: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: isUser
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (!isUser && message.thinking != null && message.thinking!.isNotEmpty) ...[
              StatefulBuilder(
                builder: (context, setStateLocal) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10, left: 4),
                    constraints: BoxConstraints(
                      maxWidth: (MediaQuery.of(context).size.width * 0.85).clamp(100.0, 600.0),
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: isDark
                            ? [const Color(0xFF1E1C2A), const Color(0xFF141320)]
                            : [Colors.amber.shade50, Colors.amber.shade50.withValues(alpha: 0.3)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.amber.shade400.withValues(alpha: 0.25) : Colors.amber.shade700.withValues(alpha: 0.3),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withValues(alpha: 0.05),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            onTap: () {
                              if (!message.isStreaming) {
                                setStateLocal(() {
                                  message.isThinkingExpanded = !message.isThinkingExpanded;
                                });
                              }
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      message.isStreaming
                                          ? const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor: AlwaysStoppedAnimation<Color>(Colors.amber),
                                              ),
                                            )
                                          : Icon(
                                              Icons.psychology_rounded,
                                              size: 18,
                                              color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                                            ),
                                      const SizedBox(width: 8),
                                      Text(
                                        message.isStreaming ? "Smart Deep Analysis..." : "Detailed Reasoning Steps",
                                        style: theme.textTheme.labelMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          "DEEP REASONING",
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w700,
                                            color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                                          ),
                                        ),
                                      ),
                                      if (!message.isStreaming) ...[
                                        const SizedBox(width: 6),
                                        Icon(
                                          message.isThinkingExpanded 
                                              ? Icons.keyboard_arrow_up_rounded 
                                              : Icons.keyboard_arrow_down_rounded,
                                          size: 18,
                                          color: isDark ? Colors.amber.shade200 : Colors.amber.shade800,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (message.isThinkingExpanded || message.isStreaming)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.black.withValues(alpha: 0.3) : Colors.amber.shade100.withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  message.thinking!,
                                  style: GoogleFonts.firaCode(
                                    fontSize: 11,
                                    height: 1.4,
                                    color: isDark ? Colors.amber.shade100 : Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }
              ),
            ],
            // Message bubble
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isUser ? 16 : 14,
                vertical: isUser ? 12 : 14,
              ),
              decoration: BoxDecoration(
                color: isUser 
                    ? accent
                    : (isDark
                        ? VittColors.blackCard
                        : VittColors.surfaceLight),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(isUser ? 18 : 4),
                  topRight: const Radius.circular(18),
                  bottomLeft: const Radius.circular(18),
                  bottomRight: Radius.circular(isUser ? 4 : 18),
                ),
                border: message.isError
                    ? Border.all(color: VittColors.error.withValues(alpha: 0.5))
                    : (!isUser ? Border.all(
                        color: isDark 
                            ? VittColors.blackBorder 
                            : VittColors.border.withValues(alpha: 0.3),
                        width: 0.5,
                      ) : null),
              ),
              child: SelectionArea(
                child: _buildRichText(message.text, isUser, theme, isDark),
              ),
            ),
            // Product Cards for Shopping Results
            if (!isUser && _isShoppingAction(message.actionType) && message.actionData != null)
              _buildProductCards(message.actionData!, theme, isDark),
            // Action type indicator - minimalistic pill
            if (!isUser && message.actionType != null)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.12),
                      width: 0.5,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getActionIcon(message.actionType!),
                        size: 11,
                        color: accent,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _getActionLabel(message.actionType!),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // Confirmation buttons - cleaner style
            if (!isUser &&
                message.needsConfirmation &&
                message.actionType != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.actionType == 'checklist' && message.actionData != null && message.actionData!['items'] != null)
                      ...() {
                        final items = message.actionData!['items'] as List<dynamic>;
                        final messageIdx = _messages.indexOf(message);
                        _checklistStates[messageIdx] ??= List<bool>.filled(items.length, true);
                        final states = _checklistStates[messageIdx]!;

                        return items.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          final title = item['title']?.toString() ?? 'Action Item';
                          final amt = item['amount'] != null ? _parseAmount(item['amount']) : null;

                          return CheckboxListTile(
                            title: Text(
                              title,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13,
                                color: isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
                              ),
                            ),
                            subtitle: amt != null ? Text(
                              '₹${amt.toStringAsFixed(2)}',
                              style: theme.textTheme.bodySmall?.copyWith(color: accent),
                            ) : null,
                            value: states[idx],
                            onChanged: (val) {
                              setState(() {
                                states[idx] = val ?? false;
                              });
                            },
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: accent,
                          );
                        });
                      }(),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: _handleCancel,
                          style: TextButton.styleFrom(
                            foregroundColor: isDark
                                ? VittColors.textSecondaryDark
                                : VittColors.textSecondary,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: isDark ? VittColors.blackBorder : VittColors.border,
                              ),
                            ),
                          ),
                          child: const Text('Cancel', style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () {
                            if (message.actionType == 'checklist') {
                              final items = message.actionData!['items'] as List<dynamic>;
                              final messageIdx = _messages.indexOf(message);
                              final states = _checklistStates[messageIdx] ?? List<bool>.filled(items.length, true);
                              
                              final approvedItems = <Map<String, dynamic>>[];
                              for (int i = 0; i < items.length; i++) {
                                if (states[i]) {
                                  approvedItems.add(Map<String, dynamic>.from(items[i]));
                                }
                              }
                              _handleConfirm(
                                'checklist',
                                {'approved_items': approvedItems},
                              );
                            } else {
                              _handleConfirm(
                                message.actionType,
                                message.actionData,
                              );
                            }
                          },
                          icon: const Icon(Icons.check_rounded, size: 14),
                          label: Text(
                            message.actionType == 'checklist' ? 'Approve Selected' : 'Confirm',
                            style: const TextStyle(fontSize: 12),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            // Timestamp + Disclaimer
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
              child: isUser
                  ? Text(
                      _formatTime(message.timestamp),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? VittColors.textSecondaryDark.withValues(alpha: 0.6)
                            : VittColors.textSecondary.withValues(alpha: 0.6),
                        fontSize: 10,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatTime(message.timestamp),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? VittColors.textSecondaryDark.withValues(alpha: 0.6)
                                    : VittColors.textSecondary.withValues(alpha: 0.6),
                                fontSize: 10,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.verified_user_outlined,
                                  size: 11,
                                  color: VittColors.trueEmerald.withValues(alpha: 0.7),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'AI Insight',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: VittColors.trueEmerald.withValues(alpha: 0.8),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Disclaimer: Not a SEBI registered investment adviser. On-device AI via LiteRT-LM. Responses are educational.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark
                                ? VittColors.textSecondaryDark.withValues(alpha: 0.55)
                                : VittColors.textSecondary.withValues(alpha: 0.55),
                            fontSize: 9,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      ),
    ).animate().fadeIn(duration: 200.ms).slideY(begin: 0.03, end: 0);
  }

  /// Build rich text with clean formatting and premium visual cards
  Widget _buildRichText(String text, bool isUser, ThemeData theme, bool isDark) {
    final baseColor = isUser
        ? Colors.white
        : (isDark ? VittColors.textPrimaryDark : VittColors.textPrimary);
    final accentColor = isDark ? VittColors.cobaltGlow : VittColors.primary;
    
    // User messages: simple text
    if (isUser) {
      return Text(text, style: theme.textTheme.bodyMedium?.copyWith(
        color: Colors.white, height: 1.5,
      ));
    }

    String cleanText = _sanitizeAIResponse(text);
    final lines = cleanText.split('\n');
    final List<Widget> widgets = [];
    
    // Collect consecutive numbered lines for roadmap rendering
    List<String> roadmapBuffer = [];

    void flushRoadmap() {
      if (roadmapBuffer.isEmpty) return;
      widgets.add(_buildRoadmapCard(roadmapBuffer, theme, isDark, accentColor));
      roadmapBuffer = [];
    }
    
    for (int i = 0; i < lines.length; i++) {
      String line = lines[i].trim();
      if (line.isEmpty) {
        flushRoadmap();
        continue;
      }
      
      // Table detection
      if (_isTableLine(line)) {
        flushRoadmap();
        final List<String> tableLines = [];
        while (i < lines.length && _isTableLine(lines[i])) {
          tableLines.add(lines[i]);
          i++;
        }
        i--; // Adjust index because loop will increment it
        widgets.add(_buildTable(tableLines, theme, isDark, accentColor));
        continue;
      }
      
      // Detect numbered steps → collect for roadmap
      final numberedMatch = RegExp(r'^(\d+)[\.)\-]\s*').firstMatch(line);
      if (numberedMatch != null) {
        roadmapBuffer.add(line.substring(numberedMatch.end).trim());
        continue;
      }
      
      // If we had steps buffered but now hit a non-step line, flush
      flushRoadmap();

      // Section headers with icon accent
      if (_isSectionHeader(line)) {
        final headerText = _extractHeaderText(line);
        widgets.add(_buildSectionHeader(headerText, theme, isDark, accentColor, i > 0));
        continue;
      }
      
      // Tip / callout boxes (→ Tip: or 💡)
      if (line.startsWith('→ ') || line.toLowerCase().startsWith('tip:') || line.startsWith('💡')) {
        final tipText = line.replaceAll(RegExp(r'^[→💡]\s*'), '').replaceAll(RegExp(r'^[Tt]ip:\s*'), '').trim();
        widgets.add(_buildTipCallout(tipText, theme, isDark, accentColor));
        continue;
      }
      
      // Bullet points with emerald dot
      if (line.startsWith('• ') || line.startsWith('- ')) {
        final bulletText = line.substring(2).trim();
        widgets.add(_buildBulletPoint(bulletText, baseColor, accentColor, theme, isDark));
        continue;
      }
      
      // Highlight card for key metric lines (contain ₹ amount AND percentage)
      if (_isHighlightLine(line)) {
        widgets.add(_buildHighlightCard(line, theme, isDark, accentColor));
        continue;
      }
      
      // MSME business card detection: lines with "Name:"/"Enterprise:" patterns
      if (_isMsmeCardLine(line, i, lines)) {
        final cardLines = _collectMsmeCardLines(i, lines);
        if (cardLines.isNotEmpty) {
          widgets.add(_buildMsmeCard(cardLines, theme, isDark, accentColor));
          // Skip the lines we consumed
          i += cardLines.length - 1;
          continue;
        }
      }
      
      // Regular text
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 2),
        child: _buildFormattedText(line, baseColor, theme),
      ));
    }
    flushRoadmap();
    
    if (widgets.isEmpty) {
      return Text(cleanText, style: theme.textTheme.bodyMedium?.copyWith(
        color: baseColor, height: 1.5,
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );
  }

  bool _isTableLine(String line) {
    final trimmed = line.trim();
    final isSeparator = trimmed.startsWith('|') && trimmed.contains('-') && trimmed.endsWith('|') && trimmed.replaceAll(RegExp(r'[\s|:-]'), '').isEmpty;
    return (trimmed.startsWith('|') && trimmed.endsWith('|') && trimmed.length > 1) || isSeparator;
  }

  Widget _buildTable(List<String> tableLines, ThemeData theme, bool isDark, Color accent) {
    final List<List<String>> parsedRows = [];
    for (final line in tableLines) {
      final trimmed = line.trim();
      final isSeparator = trimmed.replaceAll(RegExp(r'[\s|:-]'), '').isEmpty;
      if (isSeparator) continue;
      
      final rawCols = trimmed.split('|');
      final List<String> cols = [];
      
      int startIdx = trimmed.startsWith('|') ? 1 : 0;
      int endIdx = trimmed.endsWith('|') ? rawCols.length - 1 : rawCols.length;
      
      for (int c = startIdx; c < endIdx; c++) {
        cols.add(rawCols[c].trim());
      }
      
      if (cols.isNotEmpty) {
        parsedRows.add(cols);
      }
    }
    
    if (parsedRows.isEmpty) return const SizedBox.shrink();
    
    final headers = parsedRows.first;
    final dataRows = parsedRows.skip(1).toList();
    
    final cellColor = isDark ? VittColors.textPrimaryDark : VittColors.textPrimary;
    final cardColor = isDark ? VittColors.blackCard : Colors.white;
    final borderColor = isDark ? VittColors.blackBorder : VittColors.border;
    
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          columnWidths: {
            for (int i = 0; i < headers.length; i++) i: const IntrinsicColumnWidth(),
          },
          border: TableBorder(
            horizontalInside: BorderSide(
              color: borderColor.withValues(alpha: 0.5),
              width: 0.5,
            ),
          ),
          children: [
            TableRow(
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.15 : 0.08),
              ),
              children: headers.map((headerText) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Text(
                    headerText,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? VittColors.pureFrost : VittColors.deepForest,
                      fontSize: 12,
                    ),
                  ),
                );
              }).toList(),
            ),
            ...dataRows.map((row) {
              return TableRow(
                children: List.generate(headers.length, (colIndex) {
                  final cellText = colIndex < row.length ? row[colIndex] : '';
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: _buildFormattedText(cellText, cellColor, theme),
                  );
                }),
              );
            }),
          ],
        ),
      ),
    );
  }

  /// Check if a line is a highlight-worthy metric (₹ amount + score/projection)
  bool _isHighlightLine(String line) {
    final hasAmount = line.contains('₹');
    final hasScore = RegExp(r'\d+/100|score|target|projection', caseSensitive: false).hasMatch(line);
    // Only highlight if it's a standalone metric line, not a bullet or header
    return hasAmount && hasScore && !line.startsWith('•') && !line.startsWith('-');
  }

  /// Premium highlight card for key metrics
  Widget _buildHighlightCard(String text, ThemeData theme, bool isDark, Color accent) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: isDark ? 0.12 : 0.06),
            accent.withValues(alpha: isDark ? 0.04 : 0.02),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.25 : 0.15),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.insights_rounded, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: _buildFormattedText(
              text.replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'\1'),
              isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
              theme,
            ),
          ),
        ],
      ),
    );
  }

  /// Tip / callout box with warm accent
  Widget _buildTipCallout(String text, ThemeData theme, bool isDark, Color accent) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: isDark ? 0.12 : 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.warning.withValues(alpha: isDark ? 0.3 : 0.4),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_rounded, size: 16,
            color: isDark ? AppColors.warning : AppColors.premium),
          const SizedBox(width: 10),
          Expanded(
            child: _buildFormattedText(
              text,
              isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
              theme,
            ),
          ),
        ],
      ),
    );
  }

  /// Premium section header with gradient background and icon
  Widget _buildSectionHeader(String text, ThemeData theme, bool isDark, Color accent, bool hasTopPadding) {
    final icon = _getSectionIcon(text);
    return Padding(
      padding: EdgeInsets.only(top: hasTopPadding ? 16 : 0, bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              accent.withValues(alpha: isDark ? 0.15 : 0.08),
              accent.withValues(alpha: 0.0),
            ],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            // Left vertical accent line indicator
            Container(
              width: 3,
              height: 24,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(icon, size: 14, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Get contextual icon for section headers
  IconData _getSectionIcon(String header) {
    final h = header.toLowerCase();
    if (h.contains('roadmap') || h.contains('step') || h.contains('plan') || h.contains('improvement')) return Icons.route_outlined;
    if (h.contains('vendor') || h.contains('platform') || h.contains('provider')) return Icons.storefront_outlined;
    if (h.contains('scheme') || h.contains('government') || h.contains('yojana')) return Icons.account_balance_outlined;
    if (h.contains('invest') || h.contains('mutual') || h.contains('sip') || h.contains('fund')) return Icons.trending_up_outlined;
    if (h.contains('saving') || h.contains('budget')) return Icons.savings_outlined;
    if (h.contains('insurance') || h.contains('policy')) return Icons.health_and_safety_outlined;
    if (h.contains('tax') || h.contains('deduction')) return Icons.receipt_long_outlined;
    if (h.contains('loan') || h.contains('emi') || h.contains('credit')) return Icons.credit_score_outlined;
    if (h.contains('tip') || h.contains('advice') || h.contains('suggest')) return Icons.lightbulb_outline;
    if (h.contains('warning') || h.contains('risk') || h.contains('caution') || h.contains('attention')) return Icons.warning_amber_outlined;
    if (h.contains('benefit') || h.contains('advantage') || h.contains('pro') || h.contains('right')) return Icons.star_outline;
    if (h.contains('how') || h.contains('process') || h.contains('apply')) return Icons.checklist_outlined;
    if (h.contains('score') || h.contains('projection') || h.contains('target')) return Icons.analytics_outlined;
    if (h.contains('msme') || h.contains('local') || h.contains('enterprise')) return Icons.store_outlined;
    if (h.contains('money') || h.contains('spending') || h.contains('where')) return Icons.pie_chart_outline;
    if (h.contains('doing') || h.contains('performance') || h.contains('summary')) return Icons.assessment_outlined;
    return Icons.label_outline;
  }

  /// Premium bullet point with emerald dot
  Widget _buildBulletPoint(String text, Color baseColor, Color accent, ThemeData theme, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 3, bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 7),
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _buildFormattedText(text, baseColor, theme),
          ),
        ],
      ),
    );
  }

  /// Visual roadmap card with timeline
  Widget _buildRoadmapCard(List<String> steps, ThemeData theme, bool isDark, Color accent) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark 
            ? VittColors.blackCard.withValues(alpha: 0.7)
            : VittColors.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.2 : 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: List.generate(steps.length, (i) {
          final isLast = i == steps.length - 1;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Timeline column with fixed-height connector
              SizedBox(
                width: 28,
                child: Column(
                  children: [
                    // Step number circle
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [accent, accent.withValues(alpha: 0.7)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    // Fixed-height connecting line (no IntrinsicHeight needed)
                    if (!isLast)
                      Container(
                        width: 1.5,
                        height: 24,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        color: accent.withValues(alpha: 0.25),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Step text
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 14, top: 2),
                  child: _buildFormattedText(
                    steps[i],
                    isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
                    theme,
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  /// Detect if a line is the start of an MSME business card entry
  bool _isMsmeCardLine(String line, int index, List<String> lines) {
    final lower = line.toLowerCase();
    // Check for "Name:" or "Enterprise:" at start of line, or numbered item with enterprise info
    if (lower.contains('enterprise:') || lower.contains('enterprise name:')) return true;
    
    // Check if this line has a name-like pattern and following lines have address/service
    if (RegExp(r'^\d+[\.\)]\s*\*?\*?[A-Z]').hasMatch(line)) {
      // Look ahead for service/address/location lines
      for (int j = index + 1; j < lines.length && j <= index + 5; j++) {
        final nextLower = lines[j].toLowerCase().trim();
        if (nextLower.contains('address:') || nextLower.contains('service:') || 
            nextLower.contains('location:') || nextLower.contains('pincode:') ||
            nextLower.contains('contact:') || nextLower.contains('activities:') ||
            nextLower.contains('district:') || nextLower.contains('registered:')) {
          return true;
        }
      }
    }
    return false;
  }

  /// Collect consecutive lines that belong to an MSME card
  List<String> _collectMsmeCardLines(int startIndex, List<String> lines) {
    final collected = <String>[];
    collected.add(lines[startIndex].trim());
    
    for (int j = startIndex + 1; j < lines.length; j++) {
      final line = lines[j].trim();
      if (line.isEmpty) break;
      
      final lower = line.toLowerCase();
      // Continue collecting if line contains card-related info
      if (lower.contains('address:') || lower.contains('service:') || 
          lower.contains('location:') || lower.contains('pincode:') ||
          lower.contains('contact:') || lower.contains('activities:') ||
          lower.contains('district:') || lower.contains('state:') ||
          lower.contains('registered:') || lower.contains('registration') ||
          lower.contains('email:') || lower.contains('category:') ||
          lower.contains('phone:') || lower.contains('mobile:') ||
          lower.startsWith('- ') || lower.startsWith('• ')) {
        collected.add(line);
      } else {
        break;
      }
    }
    
    return collected.length >= 2 ? collected : [];
  }

  /// Build a premium MSME business card
  Widget _buildMsmeCard(List<String> cardLines, ThemeData theme, bool isDark, Color accent) {
    // Parse card data from lines
    String name = '';
    String services = '';
    String address = '';
    String pincode = '';
    String district = '';
    String state = '';
    String regDate = '';
    String contact = '';
    String email = '';
    String category = '';
    
    for (final line in cardLines) {
      final lower = line.toLowerCase();
      if (name.isEmpty && (lower.contains('enterprise:') || lower.contains('enterprise name:') || lower.contains('name:'))) {
        name = _extractValue(line, ['enterprise name:', 'enterprise:', 'name:']);
      } else if (name.isEmpty && RegExp(r'^\d+[\.\)]\s*').hasMatch(line)) {
        // Numbered entry - extract the name part
        name = line.replaceAll(RegExp(r'^\d+[\.\)]\s*'), '').replaceAll(RegExp(r'\*+'), '').trim();
      } else if (lower.contains('service:') || lower.contains('activities:') || lower.contains('activity:')) {
        services = _extractValue(line, ['services:', 'service:', 'activities:', 'activity:']);
      } else if (lower.contains('address:') || lower.contains('location:')) {
        address = _extractValue(line, ['address:', 'location:']);
      } else if (lower.contains('pincode:') || lower.contains('pin:')) {
        pincode = _extractValue(line, ['pincode:', 'pin:']);
      } else if (lower.contains('district:')) {
        district = _extractValue(line, ['district:']);
      } else if (lower.contains('state:')) {
        state = _extractValue(line, ['state:']);
      } else if (lower.contains('registered:') || lower.contains('registration')) {
        regDate = _extractValue(line, ['registered:', 'registration date:', 'registration:']);
      } else if (lower.contains('contact:') || lower.contains('phone:') || lower.contains('mobile:')) {
        contact = _extractValue(line, ['contact:', 'phone:', 'mobile:']);
      } else if (lower.contains('email:')) {
        email = _extractValue(line, ['email:']);
      } else if (lower.contains('category:') && category.isEmpty) {
        category = _extractValue(line, ['category:']);
      } else if (services.isEmpty && (line.startsWith('- ') || line.startsWith('• '))) {
        services = line.substring(2).trim();
      }
    }
    
    // Build location string
    String location = '';
    if (district.isNotEmpty && state.isNotEmpty) {
      location = '$district, $state';
    } else if (address.isNotEmpty) {
      location = address;
    }
    if (pincode.isNotEmpty && !location.contains(pincode)) {
      location += location.isNotEmpty ? ' - $pincode' : pincode;
    }
    
    if (name.isEmpty) name = cardLines.first.replaceAll(RegExp(r'^\d+[\.\)]\s*'), '').trim();

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? VittColors.blackCard : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.08 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with enterprise name and verified badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  accent.withValues(alpha: isDark ? 0.15 : 0.08),
                  accent.withValues(alpha: 0.02),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.store_rounded, size: 18, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                // UDYAM verified badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: accent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified_rounded, size: 12, color: accent),
                      const SizedBox(width: 3),
                      Text(
                        'UDYAM',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: accent,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Details
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (services.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.handyman_outlined,
                    'Service',
                    services,
                    isDark,
                    theme,
                    accent,
                  ),
                if (location.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.location_on_outlined,
                    'Location',
                    location,
                    isDark,
                    theme,
                    accent,
                  ),
                if (contact.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.phone_outlined,
                    'Contact',
                    contact,
                    isDark,
                    theme,
                    accent,
                  ),
                if (email.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.email_outlined,
                    'Email',
                    email,
                    isDark,
                    theme,
                    accent,
                  ),
                if (category.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.badge_outlined,
                    'Category',
                    category,
                    isDark,
                    theme,
                    accent,
                  ),
                if (regDate.isNotEmpty)
                  _buildMsmeDetailRow(
                    Icons.calendar_today_outlined,
                    'Registered',
                    regDate,
                    isDark,
                    theme,
                    accent,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Detail row for MSME card
  Widget _buildMsmeDetailRow(IconData icon, String label, String value, bool isDark, ThemeData theme, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: accent.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
              fontWeight: FontWeight.w600,
              fontSize: 11,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isDark ? VittColors.textPrimaryDark : VittColors.textPrimary,
                fontSize: 11,
                height: 1.3,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// Extract value after a label from a line
  String _extractValue(String line, List<String> labels) {
    for (final label in labels) {
      final idx = line.toLowerCase().indexOf(label);
      if (idx != -1) {
        return line.substring(idx + label.length).trim().replaceAll(RegExp(r'^\*+|\*+$'), '');
      }
    }
    return line.replaceAll(RegExp(r'^\*+|\*+$'), '').trim();
  }

  /// Sanitize AI response - remove unnecessary characters and clean formatting
  String _sanitizeAIResponse(String text) {
    if (text.isEmpty) return text;
    
    // Remove <think>, <thinking>, and <thought> blocks (including their contents, even if unclosed)
    text = text.replaceAll(RegExp(r'<think>[\s\S]*?(?:</think>|$)', caseSensitive: false), '');
    text = text.replaceAll(RegExp(r'<thinking>[\s\S]*?(?:</thinking>|$)', caseSensitive: false), '');
    text = text.replaceAll(RegExp(r'<thought>[\s\S]*?(?:</thought>|$)', caseSensitive: false), '');
    
    // Remove "Thought:" or "Thinking:" prefix lines
    text = text.replaceAll(RegExp(r'^(?:Thought|Thinking|Reasoning)[:\s]*[\s\S]*?$', multiLine: true, caseSensitive: false), '');
    
    // If the response is a raw JSON, try to extract 'response' field
    try {
      final decoded = jsonDecode(text.trim());
      if (decoded is Map && decoded.containsKey('response')) {
        text = decoded['response']?.toString() ?? text;
      }
    } catch (_) {
      // Not JSON — that's expected for plain text responses
    }
    text = text.replaceAll(RegExp(r'^(?:Final Answer[:\s]*|Answer[:\s]*)', caseSensitive: false), '');
    text = text.replaceAll(RegExp(r'\n(?:Final Answer[:\s]*|Answer[:\s]*)', caseSensitive: false), '\n');
    // Remove triple asterisks
    text = text.replaceAll('***', '');
    // Clean up multiple newlines
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    // Remove stray single asterisks at line starts
    text = text.replaceAll(RegExp(r'^\*\s+', multiLine: true), '• ');
    // Clean JSON blocks if present
    text = text.replaceAll(RegExp(r'```json[\s\S]*?```'), '');
    text = text.replaceAll(RegExp(r'```[\s\S]*?```'), '');
    // Remove markdown code ticks
    text = text.replaceAll('`', '');
    // Remove "Here is the response:" type patterns
    text = text.replaceAll(RegExp(r'^Here (?:is|are) (?:the|your|my) (?:response|answer)[:\.]?\s*', caseSensitive: false), '');
    return text.trim();
  }


  /// Check if line is a section header (surrounded by **)
  bool _isSectionHeader(String line) {
    final trimmed = line.trim();
    return trimmed.startsWith('**') && trimmed.endsWith('**') && 
           trimmed.length > 4 && !trimmed.substring(2, trimmed.length - 2).contains('**');
  }

  /// Extract header text from **header**
  String _extractHeaderText(String line) {
    final trimmed = line.trim();
    if (trimmed.startsWith('**') && trimmed.endsWith('**')) {
      return trimmed.substring(2, trimmed.length - 2).trim();
    }
    return trimmed;
  }

  /// Build formatted text with bold/italic/URL support
  Widget _buildFormattedText(String text, Color baseColor, ThemeData theme) {
    final spans = _parseTextWithUrls(text, baseColor, theme);
    return Text.rich(
      TextSpan(children: spans),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: baseColor,
        height: 1.5,
      ),
    );
  }
  
  /// Parse text and make URLs clickable
  List<InlineSpan> _parseTextWithUrls(String text, Color baseColor, ThemeData theme) {
    final List<InlineSpan> spans = [];
    final urlPattern = RegExp(
      r'((?:https?|file)://[^\s\)\]]+)',
      caseSensitive: false,
    );
    
    int lastEnd = 0;
    for (final match in urlPattern.allMatches(text)) {
      // Add text before URL with formatting
      if (match.start > lastEnd) {
        spans.addAll(_parseInlineFormattingClean(
          text.substring(lastEnd, match.start),
          baseColor,
        ));
      }
      
      // Add clickable URL
      final url = match.group(0)!;
      final displayLabel = _getLinkDisplayLabel(url);
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          onTap: () => _launchUrl(url),
          child: Text(
            displayLabel,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: VittColors.primary,
              decoration: TextDecoration.underline,
              decorationColor: VittColors.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ));
      
      lastEnd = match.end;
    }
    
    // Add remaining text with formatting
    if (lastEnd < text.length) {
      spans.addAll(_parseInlineFormattingClean(
        text.substring(lastEnd),
        baseColor,
      ));
    }
    
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text, style: TextStyle(color: baseColor)));
    }
    
    return spans;
  }

  /// Get link display label
  String _getLinkDisplayLabel(String url) {
    final lowerUrl = url.toLowerCase();
    if (lowerUrl.startsWith('file://')) {
      return '📄 Open Local File';
    }
    return _shortenUrl(url);
  }
  
  /// Shorten URL for display
  String _shortenUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final host = uri.host.replaceFirst('www.', '');
      return host.length > 25 ? '${host.substring(0, 22)}...' : host;
    } catch (_) {
      return url.length > 30 ? '${url.substring(0, 27)}...' : url;
    }
  }

  /// Parse inline formatting and return clean text spans (no visible **)
  List<InlineSpan> _parseInlineFormattingClean(String text, Color baseColor) {
    final List<InlineSpan> spans = [];
    final pattern = RegExp(r'\*\*(.+?)\*\*|_(.+?)_');
    
    int lastEnd = 0;
    final matches = pattern.allMatches(text).toList();
    
    for (final match in matches) {
      // Add text before match
      if (match.start > lastEnd) {
        spans.add(TextSpan(
          text: text.substring(lastEnd, match.start),
          style: TextStyle(color: baseColor),
        ));
      }
      
      // Determine if bold or italic
      if (match.group(1) != null) {
        // Bold
        spans.add(TextSpan(
          text: match.group(1),
          style: TextStyle(color: baseColor, fontWeight: FontWeight.w600),
        ));
      } else if (match.group(2) != null) {
        // Italic
        spans.add(TextSpan(
          text: match.group(2),
          style: TextStyle(color: baseColor.withValues(alpha: 0.85), fontStyle: FontStyle.italic),
        ));
      }
      
      lastEnd = match.end;
    }
    
    // Add remaining text
    if (lastEnd < text.length) {
      spans.add(TextSpan(
        text: text.substring(lastEnd),
        style: TextStyle(color: baseColor),
      ));
    }
    
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text, style: TextStyle(color: baseColor)));
    }
    
    return spans;
  }


  List<InlineSpan> parseInlineFormatting(String text, Color baseColor) {
    final List<InlineSpan> spans = [];
    final boldPattern = RegExp(r'\*\*(.+?)\*\*');
    final italicPattern = RegExp(r'_(.+?)_');
    
    int lastEnd = 0;
    final matches = boldPattern.allMatches(text).toList();
    
    for (final match in matches) {
      // Add text before match
      if (match.start > lastEnd) {
        spans.add(TextSpan(
          text: text.substring(lastEnd, match.start),
          style: TextStyle(color: baseColor),
        ));
      }
      // Add bold text
      spans.add(TextSpan(
        text: match.group(1),
        style: TextStyle(color: baseColor, fontWeight: FontWeight.bold),
      ));
      lastEnd = match.end;
    }
    
    // Add remaining text
    if (lastEnd < text.length) {
      String remaining = text.substring(lastEnd);
      
      // Check for italics in remaining
      final italicMatches = italicPattern.allMatches(remaining).toList();
      int italicLastEnd = 0;
      
      for (final iMatch in italicMatches) {
        if (iMatch.start > italicLastEnd) {
          spans.add(TextSpan(
            text: remaining.substring(italicLastEnd, iMatch.start),
            style: TextStyle(color: baseColor),
          ));
        }
        spans.add(TextSpan(
          text: iMatch.group(1),
          style: TextStyle(color: baseColor.withValues(alpha: 0.8), fontStyle: FontStyle.italic),
        ));
        italicLastEnd = iMatch.end;
      }
      
      if (italicLastEnd < remaining.length) {
        spans.add(TextSpan(
          text: remaining.substring(italicLastEnd),
          style: TextStyle(color: baseColor),
        ));
      }
    }
    
    if (spans.isEmpty) {
      spans.add(TextSpan(text: text, style: TextStyle(color: baseColor)));
    }
    
    return spans;
  }

  IconData _getActionIcon(String actionType) {
    switch (actionType) {
      case 'shopping_search':
      case 'search_amazon':
      case 'search_flipkart':
        return Icons.shopping_cart_outlined;
      case 'search_myntra':
        return Icons.checkroom_outlined;
      case 'search_hotels':
        return Icons.hotel_outlined;
      case 'search_maps':
        return Icons.map_outlined;
      case 'search_news':
        return Icons.newspaper_outlined;
      case 'calculate_sip':
        return Icons.trending_up_outlined;
      case 'calculate_emi':
        return Icons.calculate_outlined;
      case 'create_budget':
        return Icons.account_balance_wallet_outlined;
      case 'create_savings_goal':
        return Icons.flag_outlined;
      case 'add_transaction':
        return Icons.receipt_long_outlined;
      case 'create_scheduled_payment':
        return Icons.event_repeat_outlined;
      default:
        return Icons.auto_awesome_outlined;
    }
  }

  String _getActionLabel(String actionType) {
    switch (actionType) {
      case 'shopping_search':
        return 'Shopping';
      case 'search_amazon':
        return 'Amazon';
      case 'search_flipkart':
        return 'Flipkart';
      case 'search_myntra':
        return 'Fashion';
      case 'search_hotels':
        return 'Hotels';
      case 'search_maps':
        return 'Nearby';
      case 'search_news':
        return 'News';
      case 'calculate_sip':
        return 'SIP Calc';
      case 'calculate_emi':
        return 'EMI Calc';
      case 'create_budget':
        return 'Budget';
      case 'create_savings_goal':
        return 'Goal';
      case 'add_transaction':
        return 'Transaction';
      case 'create_scheduled_payment':
        return 'Schedule Pay';
      default:
        return 'AI Action';
    }
  }

  /// Check if action is shopping-related (offline financial assistant)
  bool _isShoppingAction(String? actionType) => false;

  /// Build product/result cards from action data (offline financial assistant)
  Widget _buildProductCards(Map<String, dynamic> actionData, ThemeData theme, bool isDark) => const SizedBox.shrink();


  
  /// Add product to savings goal
  void addProductToSavingsGoal(String productName, double price) async {
    if (price <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not determine product price'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    
    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add to Savings Goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Create a savings goal for:'),
            const SizedBox(height: 8),
            Text(
              productName.length > 50 ? '${productName.substring(0, 50)}...' : productName,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Target: ₹${price.toStringAsFixed(0)}',
              style: TextStyle(
                color: VittColors.success,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add Goal'),
            style: FilledButton.styleFrom(
              backgroundColor: VittColors.success,
            ),
          ),
        ],
      ),
    );
    
    if (confirmed == true) {
      setState(() => _isLoading = true);
      
      try {
        final userId = authService.currentUserId;
        final goalName = productName.length > 30 
            ? '${productName.substring(0, 30)}...' 
            : productName;
        
        final result = await dataService.createGoal(
          userId: userId,
          name: goalName,
          targetAmount: price,
        );
        
        if (mounted) {
          setState(() {
            _messages.insert(0,
              ChatMessage(
                text: result != null
                    ? '🎯 **Savings Goal Created!**\n\n• **Goal:** $goalName\n• **Target:** ₹${price.toStringAsFixed(0)}\n\n_Track your progress in the Goals section!_'
                    : '❌ Failed to create savings goal. Please try again.',
                isUser: false,
                timestamp: DateTime.now(),
              ),
            );
            _isLoading = false;
          });
          
          if (result != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.white),
                    const SizedBox(width: 8),
                    Text('Savings goal created: ₹${price.toStringAsFixed(0)}'),
                  ],
                ),
                backgroundColor: VittColors.success,
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _messages.insert(0,
              ChatMessage(
                text: '❌ Error creating goal: $e',
                isUser: false,
                timestamp: DateTime.now(),
                isError: true,
              ),
            );
            _isLoading = false;
          });
        }
      }
    }
  }
  /// Launch URL helper
  void _launchUrl(String url) async {
    try {
      final lowerUrl = url.toLowerCase();
      if (lowerUrl.startsWith('file://')) {
        final path = url.replaceFirst(RegExp(r'^file:///?', caseSensitive: false), '/');
        await OpenFilex.open(path);
        return;
      }

      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        debugPrint('Cannot launch URL: $url');
      }
    } catch (e) {
      debugPrint('Error launching URL: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open link: $e')),
        );
      }
    }
  }

  String _formatTime(DateTime time) {
    final hour = time.hour > 12 ? time.hour - 12 : time.hour;
    final amPm = time.hour >= 12 ? 'PM' : 'AM';
    return '${hour == 0 ? 12 : hour}:${time.minute.toString().padLeft(2, '0')} $amPm';
  }

  Widget _buildInputArea(ThemeData theme, bool isDark) {
    final accent = isDark ? VittColors.cobaltGlow : VittColors.primary;
    
    return Container(
      padding: EdgeInsets.only(
        left: 12,
        right: 12,
        top: 6,
        bottom: MediaQuery.of(context).viewPadding.bottom + 4,
      ),
      decoration: BoxDecoration(
        color: isDark ? VittColors.black : VittColors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? VittColors.blackBorder : VittColors.border,
            width: 0.5,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
           // Quick action chips - only visible before first user message
          if (!_hasUserSentMessage)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  _buildQuickActionChip(
                    'Saving Tips',
                    Icons.savings_outlined,
                    isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildQuickActionChip(
                    'Budget Help',
                    Icons.dashboard_customize_outlined,
                    isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildQuickActionChip(
                    'Expense Audit',
                    Icons.receipt_long_outlined,
                    isDark,
                  ),
                ],
              ),
            ),
          // Input row
          Row(
            children: [
              // Text input - pill shape
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? VittColors.blackCard
                        : VittColors.surfaceLight,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: isDark 
                          ? VittColors.blackBorder 
                          : VittColors.border.withValues(alpha: 0.5),
                      width: 0.5,
                    ),
                  ),
                  child: TextField(
                    controller: _messageController,
                    focusNode: _focusNode,
                    textCapitalization: TextCapitalization.sentences,
                    maxLines: 2,
                    minLines: 1,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Ask about your finances...',
                      hintStyle: TextStyle(
                        color: isDark
                            ? VittColors.textSecondaryDark
                            : VittColors.textSecondary,
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      prefixIcon: IconButton(
                        icon: Icon(
                          _isDeepThinking ? Icons.psychology : Icons.psychology_outlined,
                          color: _isDeepThinking 
                              ? accent 
                              : (isDark ? Colors.white38 : Colors.black38),
                          size: 22,
                        ),
                        onPressed: () {
                          setState(() {
                            _isDeepThinking = !_isDeepThinking;
                          });
                        },
                        tooltip: "Smart Deep Analysis",
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Send button - flat circle
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _isLoading 
                      ? (isDark ? VittColors.blackBorder : VittColors.border)
                      : accent,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  onPressed: _isLoading ? null : _sendMessage,
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.arrow_upward_rounded,
                    color: _isLoading 
                        ? (isDark ? VittColors.textSecondaryDark : VittColors.textSecondary)
                        : Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Footer disclaimer
          Text(
            'AI may make mistakes. Verify important info.',
            style: TextStyle(
              fontSize: 10,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
          ),
        ],
      ),
    );
  }


  void showTaskSwitcher(bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? VittColors.blackCard : VittColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tasks',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: VittColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.chat_outlined, color: VittColors.primary),
              ),
              title: const Text('AI Chat'),
              subtitle: const Text('Current conversation'),
              trailing: const Icon(Icons.check_circle, color: VittColors.success),
              onTap: () => Navigator.pop(context),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: VittTheme.purple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.history_outlined, color: VittTheme.purple),
              ),
              title: const Text('Chat History'),
              subtitle: Text('${_messages.length} messages'),
              onTap: () {
                final screenCtx = context;
                Navigator.pop(context);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _showChatHistorySheet(screenCtx);
                });
              },
            ),
            SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionChip(String label, IconData icon, [bool? isDark]) {
    final dark = isDark ?? Theme.of(context).brightness == Brightness.dark;
    
    final accent = dark ? VittColors.cobaltGlow : VittColors.primary;
    
    final queryMap = {
      'Saving Tips': 'Give me practical tips on how to save money and build wealth effectively.',
      'Budget Help': 'Explain the 50/30/20 budgeting rule and how I can track my expenses.',
      'Expense Audit': 'How can I audit my recent transactions to find where I might be overspending?',
    };
    
    return ActionChip(
      avatar: Icon(icon, size: 14, color: accent),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: dark ? VittColors.textPrimaryDark : VittColors.textPrimary,
        ),
      ),
      backgroundColor: dark ? VittColors.blackCard : VittColors.surfaceLight,
      side: BorderSide(
        color: dark ? VittColors.blackBorder : VittColors.border,
        width: 0.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      onPressed: () {
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
        _messageController.text = queryMap[label] ?? label;
        _sendMessage();
      },
    );
  }

  void _showChatHistorySheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: isDark ? VittColors.black : Colors.white,
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.7,
          minChildSize: 0.3,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, scrollController) {
            return Column(
              children: [
                // Handle
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? VittColors.blackBorder : Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Chat History',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_messages.length} messages',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Messages list
                Expanded(
                  child: _messages.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 64,
                                color: isDark ? VittColors.blackBorder : Colors.grey[300],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No messages yet',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Start a conversation with AI Assistant',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final message = _messages[_messages.length - 1 - index];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: message.isUser
                                    ? VittColors.primary.withValues(alpha: 0.1)
                                    : VittTheme.regalGold.withValues(alpha: 0.15),
                                child: Icon(
                                  message.isUser ? Icons.person_rounded : Icons.smart_toy_rounded,
                                  color: message.isUser ? VittColors.primary : VittTheme.regalGold,
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                message.isUser ? 'You' : 'AI Assistant',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                message.text.length > 80
                                    ? '${message.text.substring(0, 80)}...'
                                    : message.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                _formatTime(message.timestamp),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                                ),
                              ),
                              onTap: () {
                                Navigator.pop(context);
                                // Scroll to this message
                                final targetIndex = _messages.length - 1 - index;
                                if (_scrollController.hasClients && targetIndex >= 0) {
                                  // Simple scroll to approximate position
                                  _scrollController.animateTo(
                                    targetIndex * 100.0,
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeOut,
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loadingSessions = true;
    });
    try {
      final sessions = await databaseHelper.getChatSessions();
      if (!mounted) return;
      setState(() {
        _chatSessions = sessions;
        _loadingSessions = false;
      });
    } catch (e) {
      debugPrint('[ChatScreen] Error loading chat sessions: $e');
      if (!mounted) return;
      setState(() {
        _loadingSessions = false;
      });
    }
  }

  Future<void> _loadSessionMessages(int sessionId) async {
    setState(() {
      _isLoading = true;
      _activeSessionId = sessionId;
      _messages.clear();
    });
    
    try {
      final dbMsgs = await databaseHelper.getChatMessages(sessionId);
      setState(() {
        for (final dbMsg in dbMsgs) {
          Map<String, dynamic>? actionData;
          if (dbMsg['action_data'] != null) {
            try {
              actionData = jsonDecode(dbMsg['action_data'] as String);
            } catch (e) {
              debugPrint('[ChatScreen] Error decoding action_data: $e');
            }
          }
          
          _messages.insert(0, ChatMessage(
            text: dbMsg['content'] as String,
            isUser: dbMsg['role'] == 'user',
            timestamp: DateTime.parse(dbMsg['timestamp'] as String),
            actionType: dbMsg['action_type'] as String?,
            actionData: actionData,
            isError: dbMsg['is_error'] == 1,
            thinking: dbMsg['thinking'] as String?,
          ));
        }
        
        if (_messages.isEmpty) {
          _addWelcomeMessage();
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('[ChatScreen] Error loading session messages: $e');
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showRenameDialog(int sessionId, String currentTitle) {
    final controller = TextEditingController(text: currentTitle);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Chat'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Enter new title',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final newTitle = controller.text.trim();
              if (newTitle.isNotEmpty) {
                await databaseHelper.renameChatSession(sessionId, newTitle);
                if (mounted && context.mounted) {
                  Navigator.pop(context);
                  _loadSessions();
                }
              }
            },
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _showDeleteSessionDialog(int sessionId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Chat'),
        content: const Text('Are you sure you want to permanently delete this chat?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await databaseHelper.deleteChatSession(sessionId);
              if (mounted && context.mounted) {
                Navigator.pop(context);
              }
              
              if (_activeSessionId == sessionId) {
                setState(() {
                  _activeSessionId = null;
                  _messages.clear();
                  _addWelcomeMessage();
                });
              }
              
              _loadSessions();
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(ThemeData theme, bool isDark) {
    final accent = isDark ? VittColors.cobaltGlow : VittColors.primary;
    final borderColor = isDark ? VittColors.blackBorder : VittColors.border;

    return Drawer(
      backgroundColor: isDark ? VittColors.black : VittColors.background,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 0.5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [accent, accent.withValues(alpha: 0.7)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.chat_bubble_outline,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chat History',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: isDark ? VittColors.pureFrost : VittColors.deepForest,
                          ),
                        ),
                        Text(
                          'Your saved sessions',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context); // Close drawer
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() {
                        _activeSessionId = null;
                        _messages.clear();
                        _addWelcomeMessage();
                      });
                    }
                  });
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Chat'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: accent,
                  side: BorderSide(color: accent),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loadingSessions
                  ? Center(child: CircularProgressIndicator(color: accent))
                  : _chatSessions.isEmpty
                      ? Center(
                          child: Text(
                            'No saved chats yet',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: isDark ? VittColors.textSecondaryDark : VittColors.textSecondary,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _chatSessions.length,
                          itemBuilder: (context, index) {
                            final session = _chatSessions[index];
                            final sessionId = session['id'] as int;
                            final title = session['title'] as String;
                            final isActive = _activeSessionId == sessionId;

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: InkWell(
                                onTap: () {
                                  Navigator.pop(context); // Close drawer
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    _loadSessionMessages(sessionId);
                                  });
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: isActive
                                        ? accent.withValues(alpha: 0.1)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isActive
                                          ? accent.withValues(alpha: 0.3)
                                          : Colors.transparent,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline,
                                        size: 16,
                                        color: isActive ? accent : (isDark ? Colors.white70 : Colors.black54),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodyMedium?.copyWith(
                                            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                                            color: isActive 
                                                ? (isDark ? VittColors.pureFrost : VittColors.deepForest)
                                                : (isDark ? Colors.white70 : Colors.black87),
                                          ),
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        icon: Icon(
                                          Icons.more_vert,
                                          size: 16,
                                          color: isDark ? Colors.white54 : Colors.black45,
                                        ),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 100),
                                        onSelected: (value) {
                                          if (value == 'rename') {
                                            _showRenameDialog(sessionId, title);
                                          } else if (value == 'delete') {
                                            _showDeleteSessionDialog(sessionId);
                                          }
                                        },
                                        itemBuilder: (context) => [
                                          const PopupMenuItem(
                                            value: 'rename',
                                            child: Row(
                                              children: [
                                                Icon(Icons.edit, size: 14),
                                                SizedBox(width: 8),
                                                Text('Rename', style: TextStyle(fontSize: 12)),
                                              ],
                                            ),
                                          ),
                                          const PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                Icon(Icons.delete, size: 14, color: Colors.red),
                                                SizedBox(width: 8),
                                                Text('Delete', style: TextStyle(fontSize: 12, color: Colors.red)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                _modelFilePresent ? Icons.check_circle_outline : Icons.cloud_download_outlined,
                color: _modelFilePresent ? SovereignTheme.darkEmerald : accent,
              ),
              title: Text(
                'AI Assistant Settings',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              subtitle: Text(
                _modelFilePresent ? 'Private Offline AI active' : 'Fast smart engine (Tap to manage)',
                style: GoogleFonts.plusJakartaSans(fontSize: 11),
              ),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () {
                Navigator.pop(context);
                _showModelManagementSheet();
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Chat message model
class ChatMessage {
  String text;
  final bool isUser;
  final DateTime timestamp;
  String? actionType;
  Map<String, dynamic>? actionData;
  bool needsConfirmation;
  bool isError;
  String? thinking;
  bool isStreaming;
  bool isThinkingExpanded;

  ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.actionType,
    this.actionData,
    this.needsConfirmation = false,
    this.isError = false,
    this.thinking,
    this.isStreaming = false,
    this.isThinkingExpanded = true,
  });
}
