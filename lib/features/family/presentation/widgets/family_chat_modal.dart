import 'package:flutter/material.dart';
import 'package:familycare/core/constants/app_colors.dart';
import 'package:familycare/core/utils/device_utils.dart';
import 'package:familycare/models/family_chat_message.dart';
import 'package:familycare/services/family_chat_service.dart';
import 'package:intl/intl.dart';

class FamilyChatModal {
  static void show(BuildContext context, {String? targetMember}) {
    DeviceUtils.hapticLight();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? AppColors.darkCard : AppColors.lightCard;
    final textColor = isDark ? AppColors.textLight : AppColors.textDark;
    final subtextColor = isDark
        ? AppColors.textMutedDark
        : AppColors.textMutedLight;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return _FamilyChatView(
          isDark: isDark,
          cardColor: cardColor,
          textColor: textColor,
          subtextColor: subtextColor,
          targetMember: targetMember,
        );
      },
    );
  }
}

class _FamilyChatView extends StatefulWidget {
  final bool isDark;
  final Color cardColor;
  final Color textColor;
  final Color subtextColor;
  final String? targetMember;

  const _FamilyChatView({
    required this.isDark,
    required this.cardColor,
    required this.textColor,
    required this.subtextColor,
    this.targetMember,
  });

  @override
  State<_FamilyChatView> createState() => _FamilyChatViewState();
}

class _FamilyChatViewState extends State<_FamilyChatView> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  final List<String> _quickPresets = [
    '💊 Took Medicine',
    '🩺 Logged Vitals',
    '💧 Drank Water',
    '❤️ Feeling Good',
    '🏥 Doctor Visit',
    '🚨 Need Help',
  ];

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendMessage({String? preset}) {
    final text = preset ?? _msgCtrl.text;
    if (text.trim().isEmpty) return;

    DeviceUtils.hapticLight();
    FamilyChatService.sendMessage(
      text,
      quickTag: preset,
      targetMember: widget.targetMember,
    );
    _msgCtrl.clear();
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.85;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.chatBgDark : AppColors.chatBgLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: widget.isDark ? AppColors.darkBorder : AppColors.lightBorder,
            width: 1.0,
          ),
        ),
      ),
      child: Column(
        children: [
          // Drag Handle
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: (widget.isDark ? Colors.white : Colors.black)
                  .withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 10),

          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: widget.cardColor,
              border: Border(
                bottom: BorderSide(
                  color: widget.isDark
                      ? AppColors.darkBorder
                      : AppColors.lightBorder,
                  width: 1.0,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.chatBubbleMeGradient,
                  ),
                  child: const Icon(
                    Icons.forum_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.targetMember != null
                            ? 'Chat with ${widget.targetMember}'
                            : 'Family Circle Chat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: widget.textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Private Household Messenger',
                        style: TextStyle(
                          fontSize: 12,
                          color: widget.subtextColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  color: widget.subtextColor,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),

          // Quick Preset Action Chips Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: widget.cardColor,
              border: Border(
                bottom: BorderSide(
                  color: widget.isDark
                      ? AppColors.darkBorder.withValues(alpha: 0.7)
                      : AppColors.lightBorder.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _quickPresets.map((preset) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      backgroundColor: widget.isDark
                          ? AppColors.darkCardSubtle
                          : const Color(0xFFF1F5F9),
                      side: BorderSide(
                        color: widget.isDark
                            ? AppColors.darkBorder
                            : AppColors.lightBorder,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      label: Text(
                        preset,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: widget.textColor,
                        ),
                      ),
                      onPressed: () => _sendMessage(preset: preset),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // Message Stream List
          Expanded(
            child: ValueListenableBuilder<List<FamilyChatMessage>>(
              valueListenable: FamilyChatService.messagesNotifier,
              builder: (context, messages, _) {
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      'No family messages yet. Say hello!',
                      style: TextStyle(
                        color: widget.subtextColor,
                        fontSize: 13,
                      ),
                    ),
                  );
                }

                _scrollToBottom();

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  itemCount: messages.length,
                  itemBuilder: (context, idx) {
                    final msg = messages[idx];
                    final isMe = msg.isMe;

                    return Align(
                      alignment: isMe
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          gradient: isMe ? AppColors.chatBubbleMeGradient : null,
                          color: isMe
                              ? null
                              : (widget.isDark
                                    ? AppColors.chatIncomingDark
                                    : AppColors.chatIncomingLight),
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(18),
                            topRight: const Radius.circular(18),
                            bottomLeft: Radius.circular(isMe ? 18 : 4),
                            bottomRight: Radius.circular(isMe ? 4 : 18),
                          ),
                          border: isMe
                              ? null
                              : Border.all(
                                  color: widget.isDark
                                      ? AppColors.chatIncomingBorderDark
                                      : AppColors.lightBorder,
                                ),
                          boxShadow: [
                            BoxShadow(
                              color: (isMe ? AppColors.primaryBlue : Colors.black)
                                  .withValues(
                                    alpha: isMe
                                        ? (widget.isDark ? 0.25 : 0.18)
                                        : (widget.isDark ? 0.22 : 0.04),
                                  ),
                              blurRadius: isMe ? 10 : 6,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMe) ...[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    msg.senderName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppColors.secondaryTeal,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '• ${msg.senderRole}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: widget.subtextColor,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (msg.quickTag != null) ...[
                              Container(
                                margin: const EdgeInsets.only(bottom: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? Colors.white.withValues(alpha: 0.2)
                                      : AppColors.secondaryTeal.withValues(
                                          alpha: 0.12,
                                        ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  msg.quickTag!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: isMe
                                        ? Colors.white
                                        : AppColors.secondaryTeal,
                                  ),
                                ),
                              ),
                            ],
                            Text(
                              msg.text,
                              style: TextStyle(
                                fontSize: 14,
                                color: isMe ? Colors.white : widget.textColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  DateFormat('h:mm a').format(msg.timestamp),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isMe
                                        ? Colors.white70
                                        : widget.subtextColor,
                                  ),
                                ),
                                if (isMe) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.done_all_rounded,
                                    size: 14,
                                    color: Colors.white70,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // Message Composer Bar
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isDark
                    ? AppColors.chatComposerDark
                    : AppColors.chatComposerLight,
                border: Border(
                  top: BorderSide(
                    color: widget.isDark
                        ? AppColors.darkBorder
                        : AppColors.lightBorder,
                    width: 1.0,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _msgCtrl,
                      style: TextStyle(color: widget.textColor, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Type a message to family...',
                        hintStyle: TextStyle(
                          color: widget.subtextColor,
                          fontSize: 13,
                        ),
                        filled: true,
                        fillColor: widget.isDark
                            ? AppColors.darkCardSubtle
                            : Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                            color: widget.isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                            color: widget.isDark
                                ? AppColors.darkBorder
                                : AppColors.lightBorder,
                          ),
                        ),
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.chatBubbleMeGradient,
                    ),
                    child: IconButton(
                      icon: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                      tooltip: 'Send Message',
                      onPressed: () => _sendMessage(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
