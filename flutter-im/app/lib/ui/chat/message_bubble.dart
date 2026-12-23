part of '../workspace.dart';

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({
    super.key,
    required this.message,
    required this.conversation,
  });
  final ChatMessage message;
  final Conversation conversation;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fontDelta = ref.watch(appSettingsProvider.select((s) => s.fontDelta));
    final mine = message.isMine;
    final senderId = message.senderId ?? conversation.id;
    String? resolvedSenderName;
    if (message.senderUserId != null) {
      final profileSnap = ref.watch(profileSnapshotProvider);
      final roomId = conversation.isGroup
          ? ref.read(liveRuntimeProvider.notifier).roomIdForSlot(conversation.id)
          : null;
      final lookupKey = ProfileViewLookupKey(
        userId: UserId(message.senderUserId!),
        context: roomId != null
            ? ProfileViewContext.room(roomId)
            : const ProfileViewContext.directConversation(),
      );
      resolvedSenderName =
          profileSnap.displayNameFor(lookupKey) ??
          ref.watch(userPresentationCacheProvider)[message.senderUserId!]
              ?.preferredName;
    }
    final mySessionName = ref
        .read(imSessionControllerProvider)
        .state
        .session
        ?.identity
        .displayName;
    final isGroup = conversation.isGroup;
    final String displayName = mine
        ? (resolvedSenderName ?? mySessionName ?? '我')
        : (resolvedSenderName ??
              (isGroup
                  ? '成员'
                  : ref.watch(contactDisplayNameProvider(senderId))));
    final mobile = _usesMobileWorkspace(MediaQuery.sizeOf(context).width);
    final avatarSize = mobile ? 44.0 : 36.0;
    final peerReadSeq =
        ref.watch(roomReadReceiptProvider)[conversation.id] ?? 0;
    final isReadByPeer =
        mine &&
        message.historySequence != null &&
        peerReadSeq >= message.historySequence!;
    final replyTarget = message.replyToMessageId != null
        ? ref
              .read(timelineStoreProvider(conversation.id))
              .message(message.replyToMessageId!)
        : null;
    final avatarUserId = message.senderUserId ??
        (mine
            ? ref
                  .read(imSessionControllerProvider)
                  .state
                  .session
                  ?.identity
                  .userId
                  .rawValue
                  .toUpperCase()
            : null);
    final avatar = Semantics(
      button: true,
      label: '查看$displayName的资料',
      child: InkWell(
        borderRadius: BorderRadius.circular(avatarSize * .3),
        onTap: () {
          if (mine) {
            _showMyProfile(context);
          } else if (isGroup) {
            final directSlot = avatarUserId != null
                ? ref
                      .read(liveRuntimeProvider.notifier)
                      .directSlotForUserId(avatarUserId)
                : null;
            if (directSlot != null) {
              _showContactProfile(context, directSlot);
            }
          } else {
            _showContactProfile(context, senderId);
          }
        },
        child: ExcludeSemantics(
          child: ChatAvatar(
            id: mine ? MyProfile.avatarId : (isGroup ? -1 : senderId),
            name: displayName,
            size: avatarSize,
            userId: avatarUserId,
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!mine) ...[avatar, const SizedBox(width: 10)],
          Flexible(
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                // Align with iOS `ConversationMessageRow`:
                // Only incoming group messages show sender name above the bubble.
                if (!mine && conversation.isGroup)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                  ),
                _MessageActionsRegion(
                  message: message,
                  child: message.type == MessageType.image
                      ? _MessageImage(
                          key: ValueKey('image-${message.id}'),
                          message: message,
                        )
                      : message.type == MessageType.video &&
                            message.video != null
                      ? VideoMessageBubble(
                          key: ValueKey('video-${message.id}'),
                          video: message.video!,
                        )
                      : message.type == MessageType.file &&
                            message.file != null
                      ? FileMessageBubble(
                          key: ValueKey('file-${message.id}'),
                          file: message.file!,
                          mine: mine,
                        )
                      : message.type == MessageType.voice &&
                            message.voice != null
                      ? VoiceMessageBubble(
                          key: ValueKey('voice-${message.id}'),
                          voice: message.voice!,
                          mine: mine,
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: mine
                                ? (mobile ? green : const Color(0xFFE1EED5))
                                : Colors.white,
                            border: Border.all(
                              color: mine
                                  ? (mobile ? green : const Color(0xFFD5E4C8))
                                  : line,
                            ),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(mine ? 12 : 3),
                              topRight: Radius.circular(mine ? 3 : 12),
                              bottomLeft: const Radius.circular(12),
                              bottomRight: const Radius.circular(12),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (message.replyToMessageId != null &&
                                  !message.isWithdrawn) ...[
                                Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (mobile && mine)
                                        ? Colors.white.withValues(alpha: 0.16)
                                        : mint,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border(
                                      left: BorderSide(
                                        width: 2.5,
                                        color: (mobile && mine)
                                            ? Colors.white70
                                            : green,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    replyTarget != null
                                        ? replyTarget.preview
                                        : '引用消息',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: (mobile && mine)
                                          ? Colors.white.withValues(alpha: 0.9)
                                          : muted,
                                    ),
                                  ),
                                ),
                              ],
                              _RichMessageText(
                                text: message.isWithdrawn
                                    ? '[消息已撤回]'
                                    : message.text,
                                isWithdrawn: message.isWithdrawn,
                                isMineOnGreen: mobile && mine,
                                baseStyle: TextStyle(
                                  fontSize: (mobile ? 16 : 12) + fontDelta,
                                  height: mobile ? 1.4 : 1.6,
                                  fontStyle: message.isWithdrawn
                                      ? FontStyle.italic
                                      : FontStyle.normal,
                                  color: message.isWithdrawn
                                      ? ((mobile && mine)
                                            ? Colors.white70
                                            : muted)
                                      : (mobile && mine ? Colors.white : ink),
                                ),
                              ),
                              if (message.isEdited && !message.isWithdrawn)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    '已编辑',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: (mobile && mine)
                                          ? Colors.white70
                                          : muted,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        clockLabel(message.timestamp),
                        style: const TextStyle(fontSize: 10, color: muted),
                      ),
                      if (mine) ...[
                        const SizedBox(width: 6),
                        Text(
                          isReadByPeer ? '已读' : '已送达',
                          style: TextStyle(
                            fontSize: 10,
                            color: isReadByPeer ? green : muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (mine) ...[
            const SizedBox(width: 10),
            avatar,
          ] else
            const SizedBox(width: 16),
        ],
      ),
    );
  }
}


class _RichMessageText extends StatelessWidget {
  const _RichMessageText({
    required this.text,
    required this.baseStyle,
    required this.isWithdrawn,
    required this.isMineOnGreen,
  });

  final String text;
  final TextStyle baseStyle;
  final bool isWithdrawn;
  final bool isMineOnGreen;

  static final RegExp _tokenRegex = RegExp(
    r'(https?:\/\/[^\s]+|@[^\s@]+)',
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) {
    if (isWithdrawn || !_tokenRegex.hasMatch(text)) {
      return Text(text, style: baseStyle);
    }
    final spans = <InlineSpan>[];
    var last = 0;
    for (final match in _tokenRegex.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      final token = match.group(0)!;
      final isUrl = token.toLowerCase().startsWith('http');
      spans.add(
        TextSpan(
          text: token,
          style: baseStyle.copyWith(
            color: isMineOnGreen
                ? (isUrl ? const Color(0xFFD6FFF2) : const Color(0xFFFFF3B0))
                : (isUrl ? const Color(0xFF0E6BA8) : green),
            fontWeight: isUrl ? FontWeight.w500 : FontWeight.w700,
            decoration: isUrl ? TextDecoration.underline : TextDecoration.none,
          ),
          recognizer: isUrl
              ? (TapGestureRecognizer()
                  ..onTap = () {
                    unawaited(Clipboard.setData(ClipboardData(text: token)));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已复制链接：$token')),
                    );
                  })
              : null,
        ),
      );
      last = match.end;
    }
    if (last < text.length) {
      spans.add(TextSpan(text: text.substring(last)));
    }
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
