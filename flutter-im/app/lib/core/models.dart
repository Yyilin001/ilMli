import 'dart:typed_data';

enum MessageType { text, image, video, file, voice }

class ImageMessageData {
  const ImageMessageData({
    this.width = 1200,
    this.height = 900,
    this.localFileName,
    this.remoteMediaId,
    this.roomId,
    this.messageId,
    this.contentType = 'image/jpeg',
    this.byteCount = 0,
    this.thumbHashBytes,
  }) : assert(width > 0),
       assert(height > 0);
  final int width, height;
  final String? localFileName;
  final String? remoteMediaId;
  final String? roomId;
  final String? messageId;
  final String contentType;
  final int byteCount;
  final Uint8List? thumbHashBytes;
  double get aspectRatio => width / height;

  @override
  bool operator ==(Object other) =>
      other is ImageMessageData &&
      other.width == width &&
      other.height == height &&
      other.localFileName == localFileName &&
      other.remoteMediaId == remoteMediaId &&
      other.roomId == roomId &&
      other.messageId == messageId &&
      other.contentType == contentType &&
      other.byteCount == byteCount;
  @override
  int get hashCode => Object.hash(
    width,
    height,
    localFileName,
    remoteMediaId,
    roomId,
    messageId,
    contentType,
    byteCount,
  );
}

class VideoMessageData {
  const VideoMessageData({
    this.width = 1280,
    this.height = 720,
    required this.remoteMediaId,
    required this.roomId,
    required this.messageId,
    this.contentType = 'video/mp4',
    this.byteCount = 0,
    this.durationMs,
    this.thumbHashBytes,
  }) : assert(width > 0),
       assert(height > 0);

  final int width, height;
  final String remoteMediaId;
  final String roomId;
  final String messageId;
  final String contentType;
  final int byteCount;
  final int? durationMs;
  final Uint8List? thumbHashBytes;

  double get aspectRatio => width / height;
}

class FileMessageData {
  const FileMessageData({
    required this.remoteMediaId,
    required this.roomId,
    required this.messageId,
    required this.displayName,
    this.contentType = 'application/octet-stream',
    this.byteCount = 0,
  });

  final String remoteMediaId;
  final String roomId;
  final String messageId;
  final String displayName;
  final String contentType;
  final int byteCount;
}

class VoiceMessageData {
  const VoiceMessageData({
    required this.remoteMediaId,
    required this.roomId,
    required this.messageId,
    this.contentType = 'audio/mp4',
    this.byteCount = 0,
    this.durationMs,
  });

  final String remoteMediaId;
  final String roomId;
  final String messageId;
  final String contentType;
  final int byteCount;
  final int? durationMs;
}

const mockImages = [
  ImageMessageData(),
  ImageMessageData(width: 900, height: 1200),
  ImageMessageData(width: 1080, height: 1080),
];

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.text,
    required this.timestamp,
    this.isMine = false,
    this.senderId,
    this.historySequence,
    this.replyToMessageId,
    this.isEdited = false,
    this.isWithdrawn = false,
    this.senderUserId,
  }) : type = MessageType.text,
       image = null,
       _images = null,
       video = null,
       file = null,
       voice = null;

  const ChatMessage.image({
    required this.id,
    required this.conversationId,
    required this.timestamp,
    this.isMine = false,
    this.senderId,
    this.historySequence,
    ImageMessageData this.image = const ImageMessageData(),
    List<ImageMessageData>? images,
    this.text = '',
    this.replyToMessageId,
    this.isEdited = false,
    this.isWithdrawn = false,
    this.senderUserId,
  }) : type = MessageType.image,
       // ignore: prefer_initializing_formals
       _images = images,
       video = null,
       file = null,
       voice = null;

  const ChatMessage.video({
    required this.id,
    required this.conversationId,
    required this.timestamp,
    required VideoMessageData this.video,
    this.isMine = false,
    this.senderId,
    this.historySequence,
    this.replyToMessageId,
    this.isEdited = false,
    this.isWithdrawn = false,
    this.senderUserId,
  }) : type = MessageType.video,
       image = null,
       _images = null,
       file = null,
       voice = null,
       text = '';

  const ChatMessage.file({
    required this.id,
    required this.conversationId,
    required this.timestamp,
    required FileMessageData this.file,
    this.isMine = false,
    this.senderId,
    this.historySequence,
    this.replyToMessageId,
    this.isEdited = false,
    this.isWithdrawn = false,
    this.senderUserId,
  }) : type = MessageType.file,
       image = null,
       _images = null,
       video = null,
       voice = null,
       text = '';

  const ChatMessage.voice({
    required this.id,
    required this.conversationId,
    required this.timestamp,
    required VoiceMessageData this.voice,
    this.isMine = false,
    this.senderId,
    this.historySequence,
    this.replyToMessageId,
    this.isEdited = false,
    this.isWithdrawn = false,
    this.senderUserId,
  }) : type = MessageType.voice,
       image = null,
       _images = null,
       video = null,
       file = null,
       text = '';

  final String id;
  final int conversationId;
  final String text;
  final DateTime timestamp;
  final bool isMine;
  final int? senderId;
  final int? historySequence;
  final MessageType type;
  final ImageMessageData? image;
  final List<ImageMessageData>? _images;
  final VideoMessageData? video;
  final FileMessageData? file;
  final VoiceMessageData? voice;
  final String? replyToMessageId;
  final bool isEdited;
  final bool isWithdrawn;
  final String? senderUserId;

  /// All image attachments on this message (1 for single-image, up to 10 for multi-image).
  List<ImageMessageData> get images {
    final list = _images;
    if (list != null && list.isNotEmpty) return list;
    final single = image;
    return single != null ? <ImageMessageData>[single] : const <ImageMessageData>[];
  }

  String get preview => isWithdrawn
      ? '[消息已撤回]'
      : switch (type) {
          MessageType.image => images.length > 1
              ? (text.isNotEmpty ? '[图片×${images.length}] $text' : '[图片×${images.length}]')
              : (text.isNotEmpty ? '[图片] $text' : '[图片]'),
          MessageType.video => '[视频]',
          MessageType.voice => '[语音]',
          MessageType.file => '[文件] ${file?.displayName ?? ''}'.trim(),
          MessageType.text => text,
        };

  ChatMessage withHistorySequence(int sequence, {int? fallbackSenderId}) =>
      switch (type) {
        MessageType.image => ChatMessage.image(
          id: id,
          conversationId: conversationId,
          timestamp: timestamp,
          isMine: isMine,
          senderId: senderId ?? fallbackSenderId,
          historySequence: sequence,
          image: image!,
          images: _images,
          text: text,
          replyToMessageId: replyToMessageId,
          isEdited: isEdited,
          isWithdrawn: isWithdrawn,
          senderUserId: senderUserId,
        ),
        MessageType.video => ChatMessage.video(
          id: id,
          conversationId: conversationId,
          timestamp: timestamp,
          isMine: isMine,
          senderId: senderId ?? fallbackSenderId,
          historySequence: sequence,
          video: video!,
          replyToMessageId: replyToMessageId,
          isEdited: isEdited,
          isWithdrawn: isWithdrawn,
          senderUserId: senderUserId,
        ),
        MessageType.file => ChatMessage.file(
          id: id,
          conversationId: conversationId,
          timestamp: timestamp,
          isMine: isMine,
          senderId: senderId ?? fallbackSenderId,
          historySequence: sequence,
          file: file!,
          replyToMessageId: replyToMessageId,
          isEdited: isEdited,
          isWithdrawn: isWithdrawn,
          senderUserId: senderUserId,
        ),
        MessageType.voice => ChatMessage.voice(
          id: id,
          conversationId: conversationId,
          timestamp: timestamp,
          isMine: isMine,
          senderId: senderId ?? fallbackSenderId,
          historySequence: sequence,
          voice: voice!,
          replyToMessageId: replyToMessageId,
          isEdited: isEdited,
          isWithdrawn: isWithdrawn,
          senderUserId: senderUserId,
        ),
        MessageType.text => ChatMessage(
          id: id,
          conversationId: conversationId,
          text: text,
          timestamp: timestamp,
          isMine: isMine,
          senderId: senderId ?? fallbackSenderId,
          historySequence: sequence,
          replyToMessageId: replyToMessageId,
          isEdited: isEdited,
          isWithdrawn: isWithdrawn,
          senderUserId: senderUserId,
        ),
      };
}

/// Immutable values keep already-published UI snapshots consistent.
class Conversation {
  const Conversation({
    required this.id,
    required this.name,
    required this.preview,
    required this.updatedAt,
    this.unread = 0,
    this.pinned = false,
    this.muted = false,
    this.isGroup = false,
    this.sequence = 0,
    this.remark = '',
  });

  final int id;
  final String name;
  final String remark;
  String get displayName => remark.isEmpty ? name : remark;
  final String preview;
  final DateTime updatedAt;
  final int unread;
  final bool pinned;
  final bool muted;
  final bool isGroup;
  final int sequence;

  Conversation copyWith({
    String? remark,
    String? preview,
    DateTime? updatedAt,
    int? unread,
    bool? pinned,
    bool? muted,
    int? sequence,
  }) => Conversation(
    id: id,
    name: name,
    remark: remark ?? this.remark,
    preview: preview ?? this.preview,
    updatedAt: updatedAt ?? this.updatedAt,
    unread: unread ?? this.unread,
    pinned: pinned ?? this.pinned,
    muted: muted ?? this.muted,
    isGroup: isGroup,
    sequence: sequence ?? this.sequence,
  );
}

const mockTexts = [
  '刚更新了设计稿，来看看这个版本 👀',
  '收到，我这边已经准备好了。',
  '这个想法不错，我们可以继续细化一下。',
  '下午三点，一起同步一下进展？',
  '新版本体验很流畅，辛苦大家！',
  '文件已经整理好了，稍后一起过一遍。',
  '今天的任务已完成 ✅',
  '周末去哪里走走？我发现了一家不错的咖啡店 ☕',
  '没问题，就按这个方案推进。',
  '消息已送达，所有数据都在本地运行。',
  '我补充了几个细节，欢迎反馈。',
  '保持专注，也记得休息一下 🌿',
];
